// Copies shared sections of package READMEs into the docs that reuse them.
//
// A package README marks a shareable section:
//
//   <!-- #region mutation-states -->
//   ...
//   <!-- #endregion -->
//
// Another package's README.md, or a Markdown file in its doc folder, reuses
// it:
//
//   <!-- #include mutations:mutation-states -->
//   <!-- #endinclude -->
//
// Running the tool replaces everything between the include markers with the
// section, and points its in-page links, such as `(#configuration)`, at the
// source package on pub.dev. It ends the section with a link to the heading
// above the region in the source README, such as
// "See [Mutation](https://pub.dev/packages/mutations#mutation) in the
// mutations documentation for details.".
//
// An include can replace a word of the section, also in its plural form:
//
//   <!-- #include state_widgets:state-widgets notifier=Cubit -->
//
// The name `root` stands for the README of the repository. Its sections are
// copied without the closing link:
//
//   <!-- #include root:contribute -->
//
//   dart run tool/sync_readmes.dart          Updates every include.
//   dart run tool/sync_readmes.dart --check  Fails when an include is stale.
//
// The hook in tool/hooks updates the includes with every commit.

import 'dart:io';

import 'src/failure.dart';
import 'src/git.dart';
import 'src/shared_sections.dart';
import 'src/workspace.dart';

void main(List<String> args) {
  runTool(() {
    Directory.current = git(<String>['rev-parse', '--show-toplevel']).trim();
    final Map<String, String> updated = updateSharedSections(<String, String>{
      for (final String path in gitLines(<String>[
        'ls-files',
        '--cached',
        '--others',
        '--exclude-standard',
        '--',
        ...documentPaths,
      ]))
        if (File(path).existsSync()) path: readText(File(path)),
    });
    if (updated.isEmpty) {
      stdout.writeln('All shared sections are up to date.');
      return;
    }

    final String paths = '  ${updated.keys.join('\n  ')}';
    if (args.contains('--check')) {
      throw Failure(
        'Outdated shared sections in:\n$paths\n'
        'Run "dart run tool/sync_readmes.dart" to update them.',
      );
    }
    updated.forEach((path, text) => File(path).writeAsStringSync(text));
    stdout.writeln('Updated:\n$paths');
  });
}
