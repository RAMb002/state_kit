// Merges the package changelogs during `git merge --no-commit`.
//
//   dart tool/merge_changelogs.dart
//
// The "Sync dev" workflow runs it on dev, while it merges main.

import 'dart:io';

import 'src/changelog.dart';
import 'src/failure.dart';
import 'src/git.dart';

void main() {
  runTool(() {
    final String base = git(<String>['merge-base', 'HEAD', 'MERGE_HEAD'])
        .trim();
    final List<String> paths = gitLines(<String>[
      'diff',
      '--name-only',
      base,
      'MERGE_HEAD',
      '--',
      'packages/*/CHANGELOG.md',
    ]);
    for (final String path in paths) {
      final Changelog merged = mergeChangelogs(
        base: _read(base, path),
        dev: _read('HEAD', path),
        main: _read('MERGE_HEAD', path),
      );
      File(path).writeAsStringSync('$merged');
      git(<String>['add', '--', path]);
      stdout.writeln('Merged $path.');
    }
  });
}

/// The changelog at [path] in [commit], which is empty if there is none.
Changelog _read(String commit, String path) {
  final bool exists = gitSucceeds(<String>['cat-file', '-e', '$commit:$path']);
  return Changelog.parse(exists ? gitFile(commit, path) : '');
}
