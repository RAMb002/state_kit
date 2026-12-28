import 'failure.dart';
import 'version.dart';
import 'workspace.dart';

/// The next version of a package.
class Release {
  const Release({
    required this.package,
    required this.version,
    this.updates = const <String>[],
    this.reason,
  });

  final Package package;
  final Version version;

  /// Notes about breaking versions of the packages it depends on.
  final List<String> updates;

  /// Why it is part of the release of one chosen package.
  final String? reason;

  bool get isBreaking => version.isBreakingAfter(package.version);

  String get tag => '${package.name}-v$version';
}

/// The releases of the [packages] that have unreleased [notes], dependencies
/// first.
///
/// A `**Breaking:**` note makes a release breaking. A breaking release also
/// releases every package that depends on it with a breaking version, because
/// these packages expose its API. The keys of [notes] and [versions] are
/// package names. [versions] replaces calculated versions.
///
/// With [only], the notes of other packages stay unreleased, except for the
/// packages that have to go along:
/// - The ones that depend on a breaking release.
/// - The ones that a released package depends on, because its new code may
///   need theirs.
List<Release> planReleases(
  List<Package> packages, {
  required Map<String, String> notes,
  Map<String, Version> versions = const <String, Version>{},
  String? only,
}) {
  for (final String name in <String>[...versions.keys, ?only]) {
    if (!packages.any((package) => package.name == name)) {
      throw Failure('There is no package "$name".');
    }
  }
  if (only == null) return _plan(packages, notes, versions);
  if ((notes[only] ?? '').isEmpty) {
    throw Failure('$only has no notes under "## Unreleased".');
  }

  final Map<String, String> reasons = <String, String>{only: 'chosen'};
  Map<String, T> included<T>(Map<String, T> values) {
    return <String, T>{
      for (final MapEntry<String, T> entry in values.entries)
        if (reasons.containsKey(entry.key)) entry.key: entry.value,
    };
  }

  // Every package that goes along can bring others.
  while (true) {
    final int count = reasons.length;
    final List<Release> releases = _plan(
      packages,
      included(notes),
      included(versions),
      reasons: reasons,
    );
    for (final Release release in releases) {
      final String name = release.package.name;
      reasons.putIfAbsent(name, () => 'depends on a breaking release');
      for (final Package package in packages) {
        if ((notes[package.name] ?? '').isNotEmpty &&
            dependentsOf(package.name, packages).contains(name)) {
          reasons.putIfAbsent(package.name, () => '`$name` depends on it');
        }
      }
    }
    if (reasons.length > count) continue;

    for (final String name in versions.keys) {
      if (!reasons.containsKey(name)) {
        throw Failure('$name is not released together with $only.');
      }
    }
    return releases;
  }
}

List<Release> _plan(
  List<Package> packages,
  Map<String, String> notes,
  Map<String, Version> versions, {
  Map<String, String> reasons = const <String, String>{},
}) {
  final Map<String, Release> releases = <String, Release>{};
  for (final Package package in packages) {
    final String ownNotes = notes[package.name] ?? '';
    final List<String> updates = <String>[
      for (final Release release in releases.values)
        if (release.isBreaking &&
            package.dependencies.contains(release.package.name))
          '- **Breaking:** updated to `${release.package.name}` '
              '${release.version}.',
    ];
    final Version? chosen = versions[package.name];
    if (ownNotes.isEmpty && updates.isEmpty) {
      if (chosen == null) continue;
      throw Failure('${package.name} has no notes under "## Unreleased".');
    }

    final bool isBreaking =
        updates.isNotEmpty || ownNotes.contains('**Breaking');
    final Version version =
        chosen ?? package.version.next(isBreaking: isBreaking);
    if (version.compareTo(package.version) <= 0) {
      throw Failure(
        '${package.name} $version is not newer than ${package.version}.',
      );
    }
    if (isBreaking && !version.isBreakingAfter(package.version)) {
      throw Failure(
        '${package.name} has breaking changes, so its version must be '
        '${package.version.next(isBreaking: true)} or higher.',
      );
    }
    releases[package.name] = Release(
      package: package,
      version: version,
      updates: updates,
      reason: reasons[package.name],
    );
  }
  return releases.values.toList();
}

/// Reads versions such as `rate_kit=1.0.0 mutations=0.2.0`.
Map<String, Version> parseVersions(String text) {
  return <String, Version>{
    for (final String entry in text.split(RegExp(r'[\s,]+')))
      if (entry.isNotEmpty) _name(entry): Version.parse(entry.split('=').last),
  };
}

String _name(String entry) {
  final List<String> parts = entry.split('=');
  if (parts.length != 2 || parts.first.isEmpty) {
    throw Failure('"$entry" must look like rate_kit=1.0.0.');
  }
  return parts.first;
}

/// [pubspec] with [version] as the version of the package.
String setVersion(String pubspec, Version version) {
  return pubspec.replaceFirst(
    RegExp(r'^version:.*$', multiLine: true),
    'version: $version',
  );
}

/// [text] with `^version` as every constraint on [package].
///
/// It works for a pubspec and for the installation steps of a README.
String setConstraint(String text, String package, Version version) {
  return text.replaceAllMapped(
    RegExp('^([ \\t]+$package:[ ]*)\\^[\\d.]+', multiLine: true),
    (match) => '${match.group(1)}^$version',
  );
}
