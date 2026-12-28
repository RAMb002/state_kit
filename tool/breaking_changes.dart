// Fails when a package breaks code that uses its last release, but its next
// version does not say so.
//
//   dart tool/breaking_changes.dart
//
// It compares the public API of every package with the last release in the
// history, and needs "flutter pub get" and the release tags.

import 'dart:io';

import 'src/api_changes.dart';
import 'src/changelog.dart';
import 'src/failure.dart';
import 'src/git.dart';
import 'src/public_api.dart';
import 'src/public_api_reader.dart';
import 'src/release_plan.dart';
import 'src/version.dart';
import 'src/workspace.dart';

void main() {
  runTool(() async {
    if (git(<String>['rev-parse', '--is-shallow-repository']).trim() ==
        'true') {
      throw const Failure('Finding the last releases needs the full history.');
    }

    final List<Package> packages = readPackages(Directory.current);
    final Map<String, String> tags = _tagsToCompare(packages);
    final Map<String, List<String>> changes = await _findChanges(
      packages,
      tags,
    );
    if (changes.isEmpty) return;

    throw Failure(
      <String>[
        for (final MapEntry<String, List<String>> entry in changes.entries)
          '${entry.key} breaks code that uses ${tags[entry.key]}:\n'
              '${entry.value.map((change) => '  - $change').join('\n')}\n',
        'Undo these changes, or describe them under "## Unreleased" in the '
            'changelog of the package, in a note that starts with '
            '"- **Breaking:**".',
      ].join('\n'),
    );
  });
}

/// The tags of the last releases that packages must stay compatible with.
Map<String, String> _tagsToCompare(List<Package> packages) {
  final List<Release> releases = planReleases(
    packages,
    notes: readChangelogs(packages)
        .map((name, changelog) => MapEntry(name, changelog.unreleasedNotes)),
  );
  final Map<String, String> tags = <String, String>{};
  for (final Package package in packages) {
    final Version? last = _lastRelease(package);
    if (last == null) {
      stdout.writeln('${package.name}: not released yet.');
      continue;
    }

    final String tag = '${package.name}-v$last';
    final Version next = releases
        .where((release) => release.package == package)
        .map((release) => release.version)
        .followedBy(<Version>[package.version])
        .first;
    if (next.isBreakingAfter(last)) {
      stdout.writeln('${package.name}: $next may break code that uses $last.');
    } else if (_isUnchanged(package, tag)) {
      stdout.writeln('${package.name}: no change since $last.');
    } else {
      tags[package.name] = tag;
    }
  }
  return tags;
}

/// The highest version with a tag before the current commit.
///
/// A release tags its own commit, and is checked before it is pushed.
Version? _lastRelease(Package package) {
  final List<Version> versions = <Version>[
    for (final String tag in gitLines(<String>[
      'tag',
      '--list',
      '${package.name}-v*',
      '--merged',
      'HEAD',
      '--no-contains',
      'HEAD',
    ]))
      Version.parse(tag.substring('${package.name}-v'.length)),
  ]..sort();
  return versions.lastOrNull;
}

bool _isUnchanged(Package package, String tag) {
  return gitSucceeds(<String>[
    'diff',
    '--quiet',
    tag,
    '--',
    '${package.path}/lib',
  ]);
}

/// The breaking changes of every package since its tag in [tags].
Future<Map<String, List<String>>> _findChanges(
  List<Package> packages,
  Map<String, String> tags,
) async {
  final Set<String> names = <String>{
    for (final Package package in packages) package.name,
  };
  final PublicApiReader reader = PublicApiReader(
    Directory.current,
    packages: names,
  );
  final Map<String, List<String>> changes = <String, List<String>>{};
  for (final MapEntry<String, List<String>> group in _groupByCommit(
    tags,
  ).entries) {
    await _withFilesOf(group.key, (root) async {
      final PublicApiReader released = PublicApiReader(root, packages: names);
      for (final String name in group.value) {
        final PublicApi api = await reader.read(name);
        if (!api.isValid) {
          throw Failure('$name has errors. Run "dart analyze" to see them.');
        }
        final List<String> found = breakingChanges(
          await released.read(name),
          api,
        );
        if (found.isEmpty) {
          stdout.writeln('$name: compatible with ${tags[name]}.');
        } else {
          changes[name] = found;
        }
      }
    });
  }
  return changes;
}

/// The packages in [tags] by the commit of their tag.
Map<String, List<String>> _groupByCommit(Map<String, String> tags) {
  final Map<String, List<String>> groups = <String, List<String>>{};
  tags.forEach((name, tag) {
    final String commit = git(<String>['rev-parse', '$tag^{commit}']).trim();
    groups.putIfAbsent(commit, () => <String>[]).add(name);
  });
  return groups;
}

/// Runs [body] with a temporary folder that has the files of [commit].
///
/// It uses its own Git index, so it does not touch the current files.
Future<void> _withFilesOf(
  String commit,
  Future<void> Function(Directory root) body,
) async {
  final File config = File('.dart_tool/package_config.json');
  if (!config.existsSync()) {
    throw const Failure('Run "flutter pub get" first.');
  }

  final Directory root = Directory.systemTemp.createTempSync('released_');
  try {
    final String path = root.path.replaceAll(r'\', '/');
    final Map<String, String> environment = <String, String>{
      'GIT_INDEX_FILE': '$path/.index',
    };
    git(<String>['read-tree', commit], environment: environment);
    git(<String>[
      'checkout-index',
      '--all',
      '--prefix=$path/',
    ], environment: environment);

    // Its paths to the packages are relative, so they lead to the old files.
    Directory('$path/.dart_tool').createSync();
    config.copySync('$path/${config.path}');
    await body(root);
  } finally {
    root.deleteSync(recursive: true);
  }
}
