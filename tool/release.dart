// Prepares a release of every package with notes under "## Unreleased", or of
// one package and the ones that have to go along.
//
//   dart tool/release.dart
//   dart tool/release.dart --package=rate_kit
//   dart tool/release.dart "rate_kit=1.0.0 mutations=0.2.0"
//
// It updates versions, constraints, changelogs, and the installation steps of
// the READMEs, but does not commit anything. The Release workflow runs it.

import 'dart:io';

import 'src/changelog.dart';
import 'src/failure.dart';
import 'src/git.dart';
import 'src/release_plan.dart';
import 'src/version.dart';
import 'src/workspace.dart';

const String _packageOption = '--package=';

/// The choice of the Release workflow that releases everything.
const String _allPackages = 'all packages';

void main(List<String> args) {
  runTool(() {
    final String? only = _chosenPackage(args);
    final List<Package> packages = readPackages(Directory.current);
    final Map<String, Changelog> changelogs = readChangelogs(packages);
    final List<Release> releases = planReleases(
      packages,
      notes: changelogs.map(
        (name, changelog) => MapEntry(name, changelog.unreleasedNotes),
      ),
      versions: parseVersions(
        args.where((arg) => !arg.startsWith(_packageOption)).join(' '),
      ),
      only: only,
    );
    if (releases.isEmpty) {
      throw const Failure('No package has notes under "## Unreleased".');
    }

    _checkTags(packages, releases);
    _checkNotes(packages, releases, only: only);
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

/// The package of `--package=rate_kit`, or null to release every package.
String? _chosenPackage(List<String> args) {
  for (final String arg in args) {
    if (!arg.startsWith(_packageOption)) continue;
    final String name = arg.substring(_packageOption.length);
    return name == _allPackages ? null : name;
  }
  return null;
}

/// Fails when a released package needs a version that was never released.
void _checkTags(List<Package> packages, List<Release> releases) {
  final List<String> missing = <String>[
    for (final Package package in packages)
      if ((_isReleased(package, releases) ||
              _isUsed(package, packages, releases)) &&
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
///
/// With [only], it checks just the packages that this release uses.
void _checkNotes(
  List<Package> packages,
  List<Release> releases, {
  required String? only,
}) {
  final List<String> changed = <String>[
    for (final Package package in packages)
      if (!_isReleased(package, releases) &&
          (only == null || _isUsed(package, packages, releases)) &&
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

bool _isReleased(Package package, List<Release> releases) {
  return releases.any((release) => release.package == package);
}

/// Whether a released package depends on [package].
bool _isUsed(Package package, List<Package> packages, List<Release> releases) {
  final Set<String> dependents = dependentsOf(package.name, packages);
  return releases.any((release) => dependents.contains(release.package.name));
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
/// all READMEs at the latest versions.
///
/// A dependency may have been released alone before. The checks run with its
/// latest version, so a released package must require that one.
void _updateConstraints(List<Package> packages, List<Release> releases) {
  final Map<String, Version> versions = <String, Version>{
    for (final Package package in packages) package.name: package.version,
    for (final Release release in releases)
      release.package.name: release.version,
  };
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
      return versions.entries.fold(
        text,
        (text, entry) => setConstraint(text, entry.key, entry.value),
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
  final bool hasReasons = releases.any((release) => release.reason != null);
  final StringBuffer report = StringBuffer()
    ..writeln('| Package | Now | Next |${hasReasons ? ' Why |' : ''}')
    ..writeln('| --- | --- | --- |${hasReasons ? ' --- |' : ''}');
  for (final Release release in releases) {
    report.writeln(
      '| ${release.package.name} | ${release.package.version} '
      '| **${release.version}**${release.isBreaking ? ' (breaking)' : ''} |'
      '${hasReasons ? ' ${release.reason} |' : ''}',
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
