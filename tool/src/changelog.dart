import 'dart:io';

import 'version.dart';
import 'workspace.dart';

/// A changelog with a `## ` heading for every version.
class Changelog {
  const Changelog._(this._intro, this._sections);

  factory Changelog.parse(String text) {
    final List<String> parts = text.split(RegExp(r'^## ', multiLine: true));
    return Changelog._(parts.first.trim(), <String, String>{
      for (final String part in parts.skip(1))
        part.split('\n').first.trim(): part
            .substring(part.split('\n').first.length)
            .trimRight(),
    });
  }

  /// The heading of the notes for the next release.
  static const String unreleased = 'Unreleased';

  /// The text above the first heading.
  final String _intro;

  /// The text below every heading, as it was written, newest version first.
  final Map<String, String> _sections;

  /// The notes below the heading [title], or an empty text.
  String notes(String title) => (_sections[title] ?? '').trim();

  String get unreleasedNotes => notes(unreleased);

  /// This changelog with the unreleased notes and [updates] as the notes of
  /// [version].
  Changelog release(Version version, {List<String> updates = const []}) {
    return Changelog._(_intro, <String, String>{
      '$version': _section(<String>[
        if (unreleasedNotes.isNotEmpty) unreleasedNotes,
        ...updates,
      ]),
      for (final MapEntry<String, String> section in _sections.entries)
        if (section.key != unreleased) section.key: section.value,
    });
  }

  @override
  String toString() {
    final List<String> parts = <String>[
      if (_intro.isNotEmpty) _intro,
      for (final MapEntry<String, String> section in _sections.entries)
        '## ${section.key}${section.value}',
    ];
    return '${parts.join('\n\n')}\n';
  }
}

File changelogFile(Package package) => File('${package.path}/CHANGELOG.md');

/// The changelogs of [packages] by the name of the package.
Map<String, Changelog> readChangelogs(List<Package> packages) {
  return <String, Changelog>{
    for (final Package package in packages)
      package.name: Changelog.parse(readText(changelogFile(package))),
  };
}

/// Merges the changelogs of [dev] and [main], which come from [base].
///
/// Notes that were added to dev after the release stay unreleased. Git would
/// put them below the version that was released without them.
Changelog mergeChangelogs({
  required Changelog base,
  required Changelog dev,
  required Changelog main,
}) {
  final Set<String> released = <String>{
    for (final String title in main._sections.keys)
      if (title != Changelog.unreleased && !base._sections.containsKey(title))
        ..._bullets(main.notes(title)),
  };
  final List<String> known = <String>[
    ..._bullets(base.unreleasedNotes),
    ..._bullets(dev.unreleasedNotes),
  ];
  final List<String> pending = <String>[
    ..._bullets(dev.unreleasedNotes).where((note) => !released.contains(note)),
    ..._bullets(main.unreleasedNotes).where((note) => !known.contains(note)),
  ];

  bool isOnlyInDev(String title) {
    return !base._sections.containsKey(title) &&
        !main._sections.containsKey(title);
  }

  bool isEditedInDev(String title) {
    return dev._sections.containsKey(title) &&
        dev.notes(title) != base.notes(title);
  }

  return Changelog._(dev._intro == base._intro ? main._intro : dev._intro, {
    Changelog.unreleased: _section(pending),
    for (final MapEntry<String, String> section in dev._sections.entries)
      if (section.key != Changelog.unreleased && isOnlyInDev(section.key))
        section.key: section.value,
    for (final MapEntry<String, String> section in main._sections.entries)
      if (section.key != Changelog.unreleased)
        section.key: isEditedInDev(section.key)
            ? dev._sections[section.key]!
            : section.value,
  });
}

/// The text below a heading with [notes].
String _section(List<String> notes) {
  return notes.isEmpty ? '' : '\n\n${notes.join('\n')}';
}

/// The bullets of [text], each with its following lines.
List<String> _bullets(String text) {
  return text
      .split(RegExp(r'\n(?=- |#)'))
      .map((note) => note.trim())
      .where((note) => note.isNotEmpty)
      .toList();
}
