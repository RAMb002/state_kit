import 'dart:io';

import 'package:test/test.dart';

import 'repository.dart';

const String _core = 'packages/core/README.md';
const String _kit = 'packages/kit/README.md';
const String _guide = 'packages/app/doc/guide.md';
const String _updateMessage = 'Updated the shared sections in:';

void main() {
  late TestRepository repository;

  /// Replaces [from] with [to] in the file at [path].
  void edit(String path, String from, String to) {
    final String text = repository.read(path);
    expect(text, contains(from));
    repository.write(path, text.replaceAll(from, to));
  }

  setUp(() {
    repository = TestRepository();
    repository
      ..write(
        _core,
        '# core\n\n## Usage\n\n'
        '<!-- #region usage -->\n\nVersion 1.\n\n<!-- #endregion -->\n',
      )
      ..write(
        _kit,
        '# kit\n\n<!-- #include core:usage -->\n<!-- #endinclude -->\n',
      )
      ..write(
        _guide,
        '# Guide\n\n<!-- #include core:usage -->\n<!-- #endinclude -->\n',
      );
    expect(repository.run('sync_readmes').exitCode, 0);
    repository.commit('docs: share a section');
  });

  tearDown(() => repository.delete());

  group('the command', () {
    test('updates every copy', () {
      edit(_core, 'Version 1.', 'Version 2.');

      final ProcessResult result = repository.run('sync_readmes');

      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(result.stdout, contains(_kit));
      expect(repository.read(_kit), contains('\n\nVersion 2.\n\n'));
      expect(repository.read(_guide), contains('\n\nVersion 2.\n\n'));
    });

    test('changes nothing when every copy is up to date', () {
      final ProcessResult result = repository.run('sync_readmes');

      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(result.stdout, contains('All shared sections are up to date.'));
      expect(repository.git(<String>['status', '--short']), isEmpty);
    });

    test('updates a new file, and skips a deleted one', () {
      const String path = 'packages/rate/doc/new.md';
      repository.write(
        path,
        '<!-- #include core:usage -->\n<!-- #endinclude -->\n',
      );
      File('${repository.root.path}/$_guide').deleteSync();

      final ProcessResult result = repository.run('sync_readmes');

      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(repository.read(path), contains('Version 1.'));
    });

    test('works in every folder of the repository', () {
      edit(_core, 'Version 1.', 'Version 2.');

      final ProcessResult result = Process.runSync(
        Platform.resolvedExecutable,
        <String>['${Directory.current.path}/tool/sync_readmes.dart'],
        workingDirectory: '${repository.root.path}/packages/kit',
      );

      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(repository.read(_guide), contains('Version 2.'));
    });

    test('--check fails without changing an outdated copy', () {
      expect(repository.run('sync_readmes', <String>['--check']).exitCode, 0);
      edit(_core, 'Version 1.', 'Version 2.');

      final ProcessResult result = repository.run('sync_readmes', <String>[
        '--check',
      ]);

      expect(result.exitCode, 1);
      expect(
        result.stderr,
        allOf(contains(_kit), contains(_guide), isNot(contains(_core))),
      );
      expect(repository.read(_kit), contains('Version 1.'));
    });

    test('updates files with Windows line endings', () {
      edit(_core, 'Version 1.', 'Version 2.');
      for (final String path in <String>[_core, _kit]) {
        repository.write(path, repository.read(path).replaceAll('\n', '\r\n'));
      }

      expect(repository.run('sync_readmes').exitCode, 0);

      expect(repository.read(_kit), contains('\n\nVersion 2.\n\n'));
    });
  });

  group('the hook', () {
    setUp(() {
      final String hook = '${Directory.current.path}/tool/hooks/pre-commit';
      repository.write(
        '.git/hooks/pre-commit',
        '#!/bin/sh\nexec sh "${hook.replaceAll(r'\', '/')}"\n',
      );
      if (!Platform.isWindows) {
        Process.runSync('chmod', <String>[
          '+x',
          '${repository.root.path}/.git/hooks/pre-commit',
        ]);
      }
    });

    /// Commits, and returns what the hook printed.
    String commit([List<String> arguments = const <String>[]]) {
      final ProcessResult result = repository.tryCommit(arguments);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return result.stderr as String;
    }

    /// Fails to commit, and returns what the hook printed.
    String failToCommit([List<String> arguments = const <String>[]]) {
      final String head = repository.git(<String>['rev-parse', 'HEAD']);
      final ProcessResult result = repository.tryCommit(arguments);
      expect(result.exitCode, isNot(0));
      expect(repository.git(<String>['rev-parse', 'HEAD']), head);
      return result.stderr as String;
    }

    String committed(String path) =>
        repository.git(<String>['show', 'HEAD:$path']);

    test('adds the updated copies to the same commit', () {
      edit(_core, 'Version 1.', 'Version 2.');
      repository.git(<String>['add', _core]);

      final String output = commit();

      expect(output, contains(_updateMessage));
      expect(committed(_kit), contains('\n\nVersion 2.\n\n'));
      expect(committed(_guide), contains('\n\nVersion 2.\n\n'));
      expect(repository.git(<String>['status', '--short']), isEmpty);
      expect(repository.run('sync_readmes', <String>['--check']).exitCode, 0);
    });

    test('works with "git commit --all"', () {
      edit(_core, 'Version 1.', 'Version 2.');

      commit(<String>['--all']);

      expect(committed(_kit), contains('Version 2.'));
      expect(repository.git(<String>['status', '--short']), isEmpty);
    });

    test('works in a worktree', () {
      final Directory worktree = Directory('${repository.root.path}/.git/tree');
      repository.git(<String>[
        'worktree',
        'add',
        '--quiet',
        worktree.path,
        '-b',
        'other',
      ]);
      final File core = File('${worktree.path}/$_core');
      core.writeAsStringSync(
        core.readAsStringSync().replaceAll('Version 1.', 'Version 2.'),
      );

      final ProcessResult result = repository.tryCommit(<String>[
        '--all',
      ], worktree);

      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(
        repository.git(<String>['show', 'other:$_kit']),
        contains('Version 2.'),
      );
      expect(repository.read(_kit), contains('Version 1.'));
      expect(repository.git(<String>['status', '--short']), isEmpty);
    });

    test('does not run when no document is part of the commit', () {
      edit(_core, 'Version 1.', 'Version 2.');
      commit(<String>['--all', '--no-verify']);
      repository
        ..write('packages/core/lib/core.dart', '// changed\n')
        ..write('packages/core/CHANGELOG.md', '# Changed\n')
        ..write('packages/core/example/doc/README.md', '# Changed\n')
        ..git(<String>['add', '--all']);

      expect(commit(), isNot(contains(_updateMessage)));
      expect(committed(_kit), contains('Version 1.'));
    });

    test('leaves a commit alone when every copy is up to date', () {
      edit(_kit, '# kit', '# The kit');

      expect(commit(<String>['--all']), isNot(contains(_updateMessage)));
      expect(committed(_kit), startsWith('# The kit\n'));
    });

    test('stops a commit that changes a copy, and keeps the change', () {
      edit(_kit, 'Version 1.', 'My change.');

      final String output = failToCommit(<String>['--all']);

      expect(
        output,
        contains('changes a copied section, "core:usage" in $_kit'),
      );
      expect(output, contains('Make the change in $_core instead'));
      expect(repository.read(_kit), contains('My change.'));
    });

    test('stops it as well when the original changes in another way', () {
      edit(_kit, 'Version 1.', 'My change.');
      edit(_core, 'Version 1.', 'Version 2.');

      expect(failToCommit(<String>['--all']), contains('copied section'));
      expect(repository.read(_kit), contains('My change.'));
      expect(repository.read(_guide), contains('Version 1.'));

      expect(repository.run('sync_readmes').exitCode, 0);
      commit(<String>['--all']);
      expect(committed(_kit), contains('Version 2.'));
    });

    test('accepts the same change in the original and one copy', () {
      edit(_kit, 'Version 1.', 'Version 2.');
      edit(_core, 'Version 1.', 'Version 2.');

      commit(<String>['--all']);

      expect(committed(_guide), contains('Version 2.'));
    });

    test('accepts it next to a copy that is outdated', () {
      repository
        ..write(
          _core,
          '${repository.read(_core)}\n## Stop\n\n'
          '<!-- #region stop -->\nStop 1.\n<!-- #endregion -->\n',
        )
        ..write(
          _kit,
          '${repository.read(_kit)}\n'
          '<!-- #include core:stop -->\n<!-- #endinclude -->\n',
        );
      commit(<String>['--all']);
      edit(_core, 'Version 1.', 'Version 2.');
      edit(_kit, 'Version 1.', 'Version 2.');
      edit(_core, 'Stop 1.', 'Stop 2.');

      commit(<String>['--all']);

      expect(committed(_kit), contains('Version 2.'));
      expect(committed(_kit), contains('Stop 2.'));
    });

    test('fills an include that is new', () {
      const String path = 'packages/rate/README.md';
      repository.write(
        path,
        '# rate\n\n<!-- #include core:usage -->\nText\n<!-- #endinclude -->\n',
      );

      commit(<String>['--all']);

      expect(committed(path), contains('Version 1.'));
      expect(committed(path), isNot(contains('Text')));
    });

    test('ignores document changes that are not part of the commit', () {
      edit(_core, 'Version 1.', 'Version 2.');
      repository.git(<String>['add', _core]);
      edit(_core, 'Version 2.', 'Not ready.');
      repository.write('packages/rate/README.md', '# Not ready\n');

      commit();

      expect(committed(_core), contains('Version 2.'));
      expect(committed(_kit), contains('Version 2.'));
      expect(committed('packages/rate/README.md'), isNot(contains('ready')));
      expect(repository.read(_core), contains('Not ready.'));
    });

    test('stops when a file it has to update has other changes', () {
      edit(_core, 'Version 1.', 'Version 2.');
      repository.git(<String>['add', _core]);
      edit(_kit, '# kit', '# Not ready');

      final String output = failToCommit();

      expect(output, contains('files with other changes'));
      expect(output, contains(_kit));
      expect(repository.read(_kit), startsWith('# Not ready\n'));
      expect(repository.read(_guide), contains('Version 1.'));
    });

    test('stops when a marker is wrong', () {
      edit(_core, '#region usage', '#region use');

      expect(
        failToCommit(<String>['--all']),
        contains('No region "usage" in $_core.'),
      );
    });
  });
}
