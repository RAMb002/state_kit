import 'dart:io';

import 'package:test/test.dart';

import 'repository.dart';

void main() {
  late TestRepository repository;

  setUp(() => repository = TestRepository());
  tearDown(() => repository.delete());

  test('keeps the notes that dev added after the release unreleased', () {
    repository
      ..addNotes('rate', '- Add a.')
      ..commit('feat: a')
      ..git(<String>['branch', 'dev'])
      ..run('release')
      ..commit('chore: release')
      ..git(<String>['switch', '--quiet', 'dev']);
    const String path = 'packages/rate/CHANGELOG.md';
    repository
      ..write(
        path,
        repository.read(path).replaceFirst('- Add a.', '- Add a.\n- Add b.'),
      )
      ..commit('feat: b');

    Process.runSync('git', <String>[
      'merge',
      '--no-commit',
      '--no-ff',
      'main',
    ], workingDirectory: repository.root.path);
    final ProcessResult result = repository.run('merge_changelogs');

    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
      repository.read(path),
      '## Unreleased\n\n- Add b.\n\n'
      '## 0.1.1\n\n- Add a.\n\n## 0.1.0\n\n- First version.\n',
    );
    expect(repository.git(<String>['ls-files', '--unmerged']), isEmpty);
    expect(
      repository.read('packages/rate/pubspec.yaml'),
      contains('version: 0.1.1'),
    );
  });

  test('resolves the conflict when dev adds the first note of a package', () {
    const String path = 'packages/kit/CHANGELOG.md';
    repository
      ..addNotes('core', '- **Breaking:** rename a.')
      ..commit('feat!: a')
      ..git(<String>['branch', 'dev'])
      ..run('release')
      ..commit('chore: release')
      ..git(<String>['switch', '--quiet', 'dev'])
      ..addNotes('kit', '- Add b.')
      ..commit('feat: b');
    Process.runSync('git', <String>[
      'merge',
      '--no-commit',
      '--no-ff',
      'main',
    ], workingDirectory: repository.root.path);
    expect(repository.git(<String>['ls-files', '--unmerged']), contains(path));

    final ProcessResult result = repository.run('merge_changelogs');

    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(repository.git(<String>['ls-files', '--unmerged']), isEmpty);
    expect(
      repository.git(<String>['show', ':$path']),
      '## Unreleased\n\n- Add b.\n\n'
      '## 0.2.0\n\n- **Breaking:** updated to `core` 0.2.0.\n\n'
      '## 0.1.0\n\n- First version.',
    );
  });

  test('leaves changelogs alone that main did not change', () {
    repository
      ..git(<String>['branch', 'dev'])
      ..write('README.md', 'New.\n')
      ..commit('docs: readme')
      ..git(<String>['switch', '--quiet', 'dev'])
      ..git(<String>['merge', '--no-commit', '--no-ff', 'main']);

    expect(repository.run('merge_changelogs').stdout, isEmpty);
    expect(
      repository.git(<String>['diff', '--cached', '--name-only']),
      'README.md',
    );
  });
}
