import 'dart:io';

import 'failure.dart';
import 'version.dart';

/// A package in the `packages` folder.
class Package {
  const Package({
    required this.name,
    required this.version,
    this.dependencies = const <String>{},
  });

  factory Package.parse(String pubspec) {
    return Package(
      name: _value(pubspec, 'name'),
      version: Version.parse(_value(pubspec, 'version')),
      dependencies: _names(pubspecSection(pubspec, 'dependencies')),
    );
  }

  final String name;
  final Version version;
  final Set<String> dependencies;

  /// The path from the repository root.
  String get path => 'packages/$name';

  String get tag => '$name-v$version';
}

/// The packages of the repository at [root], dependencies first.
List<Package> readPackages(Directory root) {
  final List<Package> packages = <Package>[];
  for (final FileSystemEntity folder in Directory(
    '${root.path}/packages',
  ).listSync()) {
    final File pubspec = File('${folder.path}/pubspec.yaml');
    if (!pubspec.existsSync()) continue;

    final Package package = Package.parse(readText(pubspec));
    final String folderName = folder.uri.pathSegments.lastWhere(
      (segment) => segment.isNotEmpty,
    );
    if (folderName != package.name) {
      throw Failure(
        'The folder packages/$folderName must be named after its package, '
        '${package.name}.',
      );
    }
    packages.add(package);
  }
  return sortByDependencies(packages);
}

/// [packages] with every package after the ones it depends on.
List<Package> sortByDependencies(List<Package> packages) {
  final List<Package> remaining = packages.toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  final List<Package> sorted = <Package>[];

  while (remaining.isNotEmpty) {
    final Set<String> waiting = <String>{
      for (final Package package in remaining) package.name,
    };
    final int next = remaining.indexWhere(
      (package) => package.dependencies.intersection(waiting).isEmpty,
    );
    if (next == -1) {
      throw Failure('These packages depend on each other: $waiting.');
    }
    sorted.add(remaining.removeAt(next));
  }
  return sorted;
}

/// The names of the packages that depend on [name], directly or through others.
Set<String> dependentsOf(String name, List<Package> packages) {
  final Set<String> dependents = <String>{};
  void add(String dependency) {
    for (final Package package in packages) {
      if (package.dependencies.contains(dependency) &&
          dependents.add(package.name)) {
        add(package.name);
      }
    }
  }

  add(name);
  return dependents;
}

/// The lines below the top-level [key] of a pubspec, without comments.
String pubspecSection(String pubspec, String key) {
  final List<String> lines = pubspec.split('\n');
  final int start = lines.indexWhere((line) => line.startsWith('$key:'));
  if (start == -1) return '';
  return lines
      .skip(start + 1)
      .where((line) => line.trim().isNotEmpty)
      .where((line) => !line.trimLeft().startsWith('#'))
      .takeWhile((line) => line.startsWith(' '))
      .join('\n');
}

/// The text of [file] with `\n` line endings.
String readText(File file) => file.readAsStringSync().replaceAll('\r\n', '\n');

String _value(String pubspec, String key) {
  final RegExpMatch? match = RegExp(
    '^$key:[ ]*([^ #\n]+)',
    multiLine: true,
  ).firstMatch(pubspec);
  if (match == null) throw Failure('A pubspec.yaml has no "$key".');
  return match.group(1)!;
}

Set<String> _names(String section) {
  return <String>{
    for (final RegExpMatch match in RegExp(
      r'^  (\w+):',
      multiLine: true,
    ).allMatches(section))
      match.group(1)!,
  };
}
