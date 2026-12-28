import 'dart:io';

import 'package:test/test.dart';

import 'repository.dart';

void main() {
  late TestRepository repository;

  setUp(() => repository = TestRepository());
  tearDown(() => repository.delete());

  void expectFailure(
    String message, {
    String versions = '',
    String package = 'all packages',
  }) {
    final ProcessResult result = repository.run('release', <String>[
      '--package=$package',
      versions,
    ]);

    expect(result.exitCode, 1);
    expect(result.stderr, contains(message));
    expect(
      repository.git(<String>['status', '--porcelain']),
      isEmpty,
      reason: 'A failed release must not change a file.',
    );
  }

  test('updates everything that contains the version', () {
    repository
      ..addNotes('rate', '- Add a.')
      ..commit('feat: add a');

    final ProcessResult result = repository.run('release');

    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
      repository.read('packages/rate/pubspec.yaml'),
      'name: rate\nversion: 0.1.1\n',
    );
    expect(
      repository.read('packages/rate/CHANGELOG.md'),
      '## 0.1.1\n\n- Add a.\n\n## 0.1.0\n\n- First version.\n',
    );
    expect(
      repository.read('packages/rate/README.md'),
      contains('  rate: ^0.1.1\n'),
    );
    expect(
      repository.read('packages/rate/example/pubspec.yaml'),
      contains('  rate: ^0.1.1\n'),
    );
    expect(repository.read('.git/output'), 'tags=rate-v0.1.1\n');
    expect(
      repository.read('.git/summary'),
      allOf(
        contains('| rate | 0.1.0 | **0.1.1** |'),
        contains('### rate 0.1.1\n\n- Add a.'),
      ),
    );
  });

  test('changes only the released package', () {
    repository
      ..addNotes('core', '- Fix a.')
      ..commit('fix: a');

    repository.run('release');

    expect(
      repository.git(<String>['diff', '--name-only']).split('\n'),
      <String>[
        'packages/core/CHANGELOG.md',
        'packages/core/README.md',
        'packages/core/example/pubspec.yaml',
        'packages/core/pubspec.yaml',
      ],
    );
  });

  test('a breaking release updates every package that depends on it', () {
    repository
      ..addNotes('core', '- **Breaking:** rename a.')
      ..commit('feat!: rename a');

    repository.run('release');

    expect(
      repository.read('.git/output'),
      'tags=core-v0.2.0 kit-v0.2.0 app-v0.2.0\n',
    );
    expect(
      repository.read('packages/kit/pubspec.yaml'),
      'name: kit\nversion: 0.2.0\ndependencies:\n  core: ^0.2.0\n',
    );
    expect(
      repository.read('packages/app/pubspec.yaml'),
      'name: app\nversion: 0.2.0\ndependencies:\n  kit: ^0.2.0\n',
    );
    expect(
      repository.read('packages/app/CHANGELOG.md'),
      startsWith('## 0.2.0\n\n- **Breaking:** updated to `kit` 0.2.0.\n\n'),
    );
    expect(
      repository.git(<String>['diff', '--name-only', '--', 'packages/rate']),
      isEmpty,
    );
  });

  test('packages released together require each other', () {
    repository
      ..addNotes('core', '- Add a.')
      ..addNotes('kit', '- Use a.')
      ..commit('feat: a');

    repository.run('release');

    expect(
      repository.read('packages/kit/pubspec.yaml'),
      contains('  core: ^0.1.1\n'),
    );
  });

  test('releases a chosen version', () {
    repository
      ..addNotes('rate', '- Stable.')
      ..commit('feat: stable');

    repository.run('release', <String>['rate=1.0.0']);

    expect(repository.read('.git/output'), 'tags=rate-v1.0.0\n');
  });

  test(
    'a released package requires the latest version of its dependencies',
    () {
      repository
        ..write('packages/core/pubspec.yaml', 'name: core\nversion: 0.1.1\n')
        ..addNotes('kit', '- Use a.')
        ..commit('chore: release core-v0.1.1')
        ..git(<String>['tag', 'core-v0.1.1']);

      repository.run('release');

      expect(
        repository.read('packages/kit/pubspec.yaml'),
        'name: kit\nversion: 0.1.1\ndependencies:\n  core: ^0.1.1\n',
      );
    },
  );

  group('with one package', () {
    ProcessResult release(String package, [String versions = '']) {
      final ProcessResult result = repository.run('release', <String>[
        '--package=$package',
        versions,
      ]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return result;
    }

    test('leaves everything else for a later release', () {
      repository
        ..addNotes('core', '- Add a.')
        ..addNotes('kit', '- **Breaking:** b.')
        ..addNotes('rate', '- Add c.')
        ..write('packages/kit/lib/kit.dart', '// changed\n')
        ..commit('feat: a, b, c');

      release('core');

      expect(repository.read('.git/output'), 'tags=core-v0.1.1\n');
      expect(
        repository.read('.git/summary'),
        startsWith(
          '| Package | Now | Next | Why |\n'
          '| --- | --- | --- | --- |\n'
          '| core | 0.1.0 | **0.1.1** | chosen |\n\n',
        ),
      );
      expect(
        repository.git(<String>['diff', '--name-only']).split('\n'),
        <String>[
          'packages/core/CHANGELOG.md',
          'packages/core/README.md',
          'packages/core/example/pubspec.yaml',
          'packages/core/pubspec.yaml',
        ],
      );

      repository
        ..commit('chore: release core-v0.1.1')
        ..git(<String>['tag', 'core-v0.1.1'])
        ..write('.git/output', '');
      release('all packages');

      expect(
        repository.read('.git/output'),
        'tags=kit-v0.2.0 app-v0.2.0 rate-v0.1.1\n',
      );
      expect(
        repository.read('packages/kit/pubspec.yaml'),
        contains('  core: ^0.1.1\n'),
      );
    });

    test('shows why other packages go along', () {
      repository
        ..addNotes('core', '- Add a.')
        ..addNotes('kit', '- **Breaking:** b.')
        ..addNotes('rate', '- Add c.')
        ..commit('feat: a, b, c');

      release('kit', 'core=0.1.4');

      expect(
        repository.read('.git/output'),
        'tags=core-v0.1.4 kit-v0.2.0 app-v0.2.0\n',
      );
      expect(
        repository.read('.git/summary'),
        startsWith(
          '| Package | Now | Next | Why |\n'
          '| --- | --- | --- | --- |\n'
          '| core | 0.1.0 | **0.1.4** | `kit` depends on it |\n'
          '| kit | 0.1.0 | **0.2.0** (breaking) | chosen |\n'
          '| app | 0.1.0 | **0.2.0** (breaking) '
          '| depends on a breaking release |\n\n',
        ),
      );
      expect(
        repository.read('packages/rate/CHANGELOG.md'),
        startsWith('## Unreleased\n\n- Add c.\n'),
      );
    });

    test('"all packages" releases everything', () {
      repository
        ..addNotes('core', '- Add a.')
        ..addNotes('rate', '- Add b.')
        ..commit('feat: a, b');

      release('all packages');

      expect(repository.read('.git/output'), 'tags=core-v0.1.1 rate-v0.1.1\n');
      expect(
        repository.read('.git/summary'),
        startsWith('| Package | Now | Next |\n| --- | --- | --- |\n'),
      );
    });

    test('ignores forgotten notes of packages that it does not use', () {
      repository
        ..addNotes('core', '- Add a.')
        ..write('packages/rate/lib/rate.dart', '// changed\n')
        ..write('packages/kit/lib/kit.dart', '// changed\n')
        ..commit('feat: a');

      release('core');

      expect(repository.read('.git/output'), 'tags=core-v0.1.1\n');
    });

    test('fails when a package that it uses has no notes', () {
      repository
        ..addNotes('app', '- Add a.')
        ..write('packages/core/lib/core.dart', '// changed\n')
        ..commit('feat: a');

      expectFailure('no notes under "## Unreleased": core.', package: 'app');
    });

    test('fails when a package that goes along was never released', () {
      repository
        ..addNotes('core', '- **Breaking:** a.')
        ..commit('feat!: a')
        ..git(<String>['tag', '--delete', 'app-v0.1.0']);

      expectFailure('These versions have no tag: app-v0.1.0.', package: 'core');
    });

    test('fails when there is nothing to release', () {
      repository
        ..addNotes('core', '- Add a.')
        ..commit('feat: a');

      expectFailure('rate has no notes', package: 'rate');
      expectFailure('There is no package "typo"', package: 'typo');
      expectFailure('There is no package ""', package: '');
    });
  });

  test('fails without notes', () {
    expectFailure('No package has notes');
  });

  test('fails for an unknown package', () {
    expectFailure('There is no package "typo"', versions: 'typo=1.0.0');
  });

  test('fails when changed code has no notes', () {
    repository
      ..addNotes('rate', '- Add a.')
      ..write('packages/core/lib/core.dart', '// changed\n')
      ..commit('feat: a');

    expectFailure('no notes under "## Unreleased": core.');
  });

  test('fails when a changed dependency has no notes', () {
    repository
      ..addNotes('rate', '- Add a.')
      ..write(
        'packages/kit/pubspec.yaml',
        'name: kit\nversion: 0.1.0\ndependencies:\n  core: ">=0.1.0 <0.3.0"\n',
      )
      ..commit('feat: a');

    expectFailure('no notes under "## Unreleased": kit.');
  });

  test('changed tests, documentation, and descriptions need no notes', () {
    repository
      ..addNotes('rate', '- Add a.')
      ..write('packages/core/test/a_test.dart', '// test\n')
      ..write('packages/core/README.md', 'New.\n')
      ..write(
        'packages/core/pubspec.yaml',
        'name: core\ndescription: New.\nversion: 0.1.0\n',
      )
      ..commit('docs: core');

    expect(repository.run('release').exitCode, 0);
  });

  test('fails when a dependency was never released', () {
    repository
      ..addNotes('kit', '- Add a.')
      ..commit('feat: a')
      ..git(<String>['tag', '--delete', 'core-v0.1.0']);

    expectFailure('These versions have no tag: core-v0.1.0.');
  });

  test('ignores an unreleased package that it does not use', () {
    repository
      ..addNotes('kit', '- Add a.')
      ..commit('feat: a')
      ..git(<String>['tag', '--delete', 'rate-v0.1.0']);

    expect(repository.run('release').exitCode, 0);
  });
}
