import 'failure.dart';

final RegExp _regionStart = RegExp(r'^<!-- #region ([\w-]+) -->$');
final RegExp _regionEnd = RegExp(r'^<!-- #endregion -->$');
final RegExp _includeStart = RegExp(
  r'^<!-- #include ([\w-]+):([\w-]+)(?: (\w+)=(\w+))? -->$',
);
final RegExp _includeEnd = RegExp(r'^<!-- #endinclude -->$');
final RegExp _anchorLink = RegExp(r'\]\(#([^)]+)\)');
final RegExp _relativeLink = RegExp(r'\]\((?!https?://|#|mailto:)([^)]+)\)');
final RegExp _heading = RegExp(r'^#{1,6} (.+)$');
final RegExp _fence = RegExp(r'^\s*(```|~~~)');

/// The name that stands for the README of the repository in an include.
const String _rootName = 'root';

const String _repositoryUrl = 'https://github.com/RAMb002/state_kit';

/// The documents that can share sections, as arguments of a git command.
const List<String> documentPaths = <String>[
  'README.md',
  ':(glob)packages/*/README.md',
  ':(glob)packages/*/doc/*.md',
];

/// A copy of a [section], such as `mutations:mutation`, from [source].
typedef SharedCopy = ({String section, String source, String text});

/// The copies of shared sections in a [document].
List<SharedCopy> copiesIn(String document) {
  final List<String> lines = document.split('\n');
  final List<SharedCopy> copies = <SharedCopy>[];
  for (int index = 0; index < lines.length; index++) {
    final RegExpMatch? include = _includeStart.firstMatch(lines[index]);
    if (include == null) continue;

    final int end = lines.indexWhere(_includeEnd.hasMatch, index + 1);
    if (end == -1) break;

    copies.add((
      section: '${include.group(1)}:${include.group(2)}',
      source: _sourcePath(include.group(1)!),
      text: lines.sublist(index + 1, end).join('\n'),
    ));
    index = end;
  }
  return copies;
}

/// The [documents] that have outdated copies, with every copy updated.
///
/// The keys are paths from the repository root.
Map<String, String> updateSharedSections(Map<String, String> documents) {
  final Map<String, String> updated = <String, String>{};
  for (final MapEntry<String, String> document in documents.entries) {
    final String text = _update(document.key, documents);
    if (text != document.value) updated[document.key] = text;
  }
  return updated;
}

/// The document at [path] with every include replaced by the current section.
String _update(String path, Map<String, String> documents) {
  final List<String> lines = documents[path]!.split('\n');
  final List<String> output = <String>[];

  for (int index = 0; index < lines.length; index++) {
    final RegExpMatch? include = _includeStart.firstMatch(lines[index]);
    if (include == null) {
      if (_includeEnd.hasMatch(lines[index])) {
        throw _failure(path, index, '#endinclude without #include.');
      }
      output.add(lines[index]);
      continue;
    }

    final int end = lines.indexWhere(_includeEnd.hasMatch, index + 1);
    if (end == -1) {
      throw _failure(path, index, '#include without #endinclude.');
    }

    final String package = include.group(1)!;
    if (!documents.containsKey(_sourcePath(package))) {
      throw _failure(path, index, 'No README for package "$package".');
    }
    final String? section = _section(package, include.group(2)!, documents);
    if (section == null) {
      throw _failure(
        path,
        index,
        'No region "${include.group(2)}" in ${_sourcePath(package)}.',
      );
    }

    final String? word = include.group(3);
    final String text = word == null
        ? section
        : _replaceWord(section, word, include.group(4)!);
    if (word != null && text == section) {
      throw _failure(path, index, 'The section has no word "$word".');
    }
    output.addAll(<String>[lines[index], '', text, '', lines[end]]);
    index = end;
  }

  return output.join('\n');
}

/// The [region] of [package]'s README, with in-page links pointing at it.
///
/// A region of a package ends with a link to the heading above it.
String? _section(String package, String region, Map<String, String> documents) {
  final String path = _sourcePath(package);
  final List<String> lines = documents[path]!.split('\n');
  final List<int> starts = <int>[
    for (int index = 0; index < lines.length; index++)
      if (_regionStart.firstMatch(lines[index])?.group(1) == region) index,
  ];
  if (starts.isEmpty) return null;
  if (starts.length > 1) {
    throw _failure(path, starts[1], 'Region "$region" is declared twice.');
  }

  final int start = starts.single;
  final int end = lines.indexWhere(_regionEnd.hasMatch, start + 1);
  if (end == -1) throw _failure(path, start, '#region without #endregion.');

  for (int index = start + 1; index < end; index++) {
    final String line = lines[index];
    if (_regionStart.hasMatch(line) || _includeStart.hasMatch(line)) {
      throw _failure(path, index, 'Regions cannot nest or include.');
    }
    final RegExpMatch? relative = _relativeLink.firstMatch(line);
    if (relative != null) {
      throw _failure(
        path,
        index,
        'Relative link "${relative.group(1)}" in a shared region. '
        'Use an absolute URL.',
      );
    }
  }

  final bool isRoot = package == _rootName;
  final String url = isRoot
      ? _repositoryUrl
      : 'https://pub.dev/packages/$package';
  final String text = lines
      .sublist(start + 1, end)
      .join('\n')
      .trim()
      .replaceAllMapped(_anchorLink, (match) => ']($url#${match.group(1)})');
  if (isRoot) return text;

  final String? heading = _headingAbove(lines, start);
  if (heading == null) {
    throw _failure(path, start, 'No heading above "$region".');
  }
  return '$text\n\n'
      'See [$heading]($url#${_anchor(heading)}) in the $package documentation '
      'for details.';
}

String _sourcePath(String package) {
  return package == _rootName ? 'README.md' : 'packages/$package/README.md';
}

/// [section] with [replacement] instead of [word], except in links.
String _replaceWord(String section, String word, String replacement) {
  return section.replaceAll(
    RegExp('(?<![\\w#/-])$word(?=s?(?![\\w/-]))'),
    replacement,
  );
}

/// The text of the last heading before [line], outside code blocks, without
/// emoji.
String? _headingAbove(List<String> lines, int line) {
  String? heading;
  bool isInCode = false;
  for (int index = 0; index < line; index++) {
    if (_fence.hasMatch(lines[index])) {
      isInCode = !isInCode;
      continue;
    }
    final RegExpMatch? match = isInCode
        ? null
        : _heading.firstMatch(lines[index]);
    if (match != null) {
      heading = match.group(1)!.replaceAll(RegExp(r'[^\x00-\x7F]'), '').trim();
    }
  }
  return heading;
}

/// The anchor GitHub and pub.dev give a heading of [text].
String _anchor(String text) {
  return text
      .toLowerCase()
      .replaceAll(RegExp(r'[^\w\- ]'), '')
      .replaceAll(' ', '-');
}

Failure _failure(String path, int index, String message) {
  return Failure('$path:${index + 1}: $message');
}
