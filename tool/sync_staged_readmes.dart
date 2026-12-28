// Updates the shared README sections of the commit that is being made.
//
// The hook tool/hooks/pre-commit runs it. It reads the staged documents, and
// adds the updated copies to the commit. It stops the commit when it changes a
// copy instead of the original, because the update would undo that change.

import 'dart:io';

import 'src/failure.dart';
import 'src/git.dart';
import 'src/shared_sections.dart';

void main() {
  runTool(() {
    final Map<String, String> staged = <String, String>{
      for (final String path in gitLines(<String>[
        'ls-files',
        '--',
        ...documentPaths,
      ]))
        path: stagedFile(path),
    };
    final Map<String, String> updated = updateSharedSections(staged);
    if (updated.isEmpty) return;

    for (final MapEntry<String, String> document in updated.entries) {
      _requireOriginals(
        document.key,
        before: staged[document.key]!,
        after: document.value,
      );
    }
    _requireNoOtherChanges(updated.keys);

    updated.forEach((path, text) => File(path).writeAsStringSync(text));
    git(<String>['add', '--', ...updated.keys]);
    stdout.writeln(
      'Updated the shared sections in:\n  ${updated.keys.join('\n  ')}',
    );
  });
}

/// Fails when the commit changes a copy in the document at [path] that the
/// update from [before] to [after] would replace.
void _requireOriginals(
  String path, {
  required String before,
  required String after,
}) {
  if (!gitSucceeds(<String>['cat-file', '-e', 'HEAD:$path'])) return;

  final List<SharedCopy> committed = copiesIn(gitFile('HEAD', path));
  final List<SharedCopy> current = copiesIn(after);
  for (final SharedCopy copy in copiesIn(before)) {
    final bool isNew = !committed.any((old) => old.section == copy.section);
    if (isNew || current.contains(copy) || committed.contains(copy)) continue;

    throw Failure(
      'This commit changes a copied section, "${copy.section}" in $path.\n'
      'Make the change in ${copy.source} instead, run '
      '"dart run tool/sync_readmes.dart", and add the files to the commit.',
    );
  }
}

/// Fails when a document at one of [paths] has changes that are not staged,
/// because the update would add them to the commit.
void _requireNoOtherChanges(Iterable<String> paths) {
  final List<String> changed = gitLines(<String>[
    'diff',
    '--name-only',
    '--',
    ...paths,
  ]);
  if (changed.isEmpty) return;

  throw Failure(
    'This commit has to update shared sections in files with other changes. '
    'Add these files to the commit, or stash their changes:\n'
    '  ${changed.join('\n  ')}',
  );
}
