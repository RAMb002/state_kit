import 'dart:io';

import 'package:test/test.dart';

import '../src/workspace.dart';

void main() {
  final List<String> packages = <String>[
    for (final Package package in readPackages(Directory.current)) package.name,
  ];

  test('the Checks workflow tests every package', () {
    expect(_list('checks', 'package'), unorderedEquals(packages));
  });

  test('the Release workflow can release every package', () {
    final List<String> choices = _list('release', 'options');

    expect(choices.first, 'all packages');
    expect(choices.skip(1), unorderedEquals(packages));
  });
}

/// The items of the list [key] in a workflow.
List<String> _list(String workflow, String key) {
  final String text = readText(File('.github/workflows/$workflow.yml'));
  final RegExpMatch list = RegExp(
    '^ {8}$key:\n((?: {10}- .+\n)+)',
    multiLine: true,
  ).firstMatch(text)!;
  return <String>[
    for (final String line in list.group(1)!.trim().split('\n'))
      line.trim().substring(2),
  ];
}
