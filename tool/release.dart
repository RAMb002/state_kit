// Prepares a release of every package with notes under "## Unreleased".
//
//   dart tool/release.dart
//   dart tool/release.dart "rate_kit=1.0.0 mutations=0.2.0"
//
// It updates versions, constraints, changelogs, and the installation steps of
// the READMEs, but does not commit anything. The Release workflow runs it.

import 'dart:io';

import 'src/changelog.dart';
import 'src/failure.dart';
import 'src/git.dart';
import 'src/release_plan.dart';
import 'src/workspace.dart';

void main(List<String> args) {
  runTool(() {
    final List<Package> packages = readPackages(Directory.current);
    final Map<String, Changelog> changelogs = readChangelogs(packages);
    final List<Release> releases = planReleases(
      packages,
      notes: changelogs.map(
        (name, changelog) => MapEntry(name, changelog.unreleasedNotes),
      ),
      versions: parseVersions(args.join(' ')),
    );
    if (releases.isEmpty) {
      throw const Failure('No package has notes under "## Unreleased".');
    }

    _checkTags(packages, releases);
    _checkNotes(packages, releases);
    for (final Release release in releases) {
      final Changelog changelog = changelogs[release.package.name]!.release(
        release.version,
        updates: release.updates,
      );
      changelogFile(release.package).writeAsStringSync('$changelog');
      _edit(
        File('${release.package.path}/pubspec.yaml'),
        (text) => setVersion(text, release.version),
      );
      changelogs[release.package.name] = changelog;
    }
    _updateConstraints(packages, releases);
    _report(releases, changelogs);
  });
}

/// Fails when a released package needs a version that was never released.
void _checkTags(List<Package> packages, List<Release> releases) {
  final Set<String> releasedNames = <String>{
    for (final Release release in releases) release.package.name,
  };
  final List<String> missing = <String>[
    for (final Package package in packages)
      if ((releasedNames.contains(package.name) ||
              dependentsOf(
                package.name,
                packages,
              ).any(releasedNames.contains)) &&
          !_hasTag(package.tag))
        package.tag,
  ];
  if (missing.isEmpty) return;

  throw Failure(
    'These versions have no tag: ${missing.join(', ')}. Publish the first '
    'version of a package by hand, and push its tag.',
  );
}

/// Fails when a package changed since its last release, but has no notes.
void _checkNotes(List<Package> packages, List<Release> releases) {
  final List<String> changed = <String>[
    for (final Package package in packages)
      if (!releases.any((release) => release.package == package) &&
          _hasTag(package.tag) &&
          _isChanged(package))
        package.name,
  ];
  if (changed.isEmpty) return;

  throw Failure(
    'These packages changed since their last release, but have no notes under '
    '"## Unreleased": ${changed.join(', ')}.',
  );
}

bool _hasTag(String tag) {
  return gitSucceeds(<String>['rev-parse', '--verify', 'refs/tags/$tag']);
}

/// Whether the code or a dependency of [package] changed since its release.
bool _isChanged(Package package) {
  final bool isSameCode = gitSucceeds(<String>[
    'diff',
    '--quiet',
    package.tag,
    'HEAD',
    '--',
    '${package.path}/lib',
  ]);
  if (!isSameCode) return true;

  final String path = '${package.path}/pubspec.yaml';
  final String before = gitFile(package.tag, path);
  final String after = gitFile('HEAD', path);
  return <String>[
    'environment',
    'dependencies',
  ].any((key) => pubspecSection(before, key) != pubspecSection(after, key));
}

/// Points the released packages, all examples, and the installation steps of
/// all READMEs at the new versions.
void _updateConstraints(List<Package> packages, List<Release> releases) {
  final List<File> files = <File>[
    for (final Release release in releases)
      File('${release.package.path}/pubspec.yaml'),
    for (final Package package in packages) ...<File>[
      File('${package.path}/example/pubspec.yaml'),
      File('${package.path}/README.md'),
    ],
  ];
  for (final File file in files.where((file) => file.existsSync())) {
    _edit(file, (text) {
      return releases.fold(
        text,
        (text, release) =>
            setConstraint(text, release.package.name, release.version),
      );
    });
  }
}

void _edit(File file, String Function(String text) change) {
  final String text = readText(file);
  final String changed = change(text);
  if (changed != text) file.writeAsStringSync(changed);
}

/// Prints the releases, and passes them to the workflow.
void _report(List<Release> releases, Map<String, Changelog> changelogs) {
  final StringBuffer report = StringBuffer()
    ..writeln('| Package | Now | Next |')
    ..writeln('| --- | --- | --- |');
  for (final Release release in releases) {
    report.writeln(
      '| ${release.package.name} | ${release.package.version} '
      '| **${release.version}**${release.isBreaking ? ' (breaking)' : ''} |',
    );
  }
  for (final Release release in releases) {
    report
      ..writeln('\n### ${release.package.name} ${release.version}\n')
      ..writeln(changelogs[release.package.name]!.notes('${release.version}'));
  }

  stdout.write(report);
  final Map<String, String> environment = Platform.environment;
  _append(environment['GITHUB_STEP_SUMMARY'], '$report');
  _append(
    environment['GITHUB_OUTPUT'],
    'tags=${releases.map((release) => release.tag).join(' ')}\n',
  );
}

void _append(String? path, String text) {
  if (path == null) return;
  File(path).writeAsStringSync(text, mode: FileMode.append);
}
