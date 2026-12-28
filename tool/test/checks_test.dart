import 'dart:io';

import 'package:test/test.dart';

import '../src/workspace.dart';

void main() {
  test('the Checks workflow tests every package', () {
    final String workflow = readText(File('.github/workflows/checks.yml'));
    final RegExpMatch list = RegExp(
      r'^ {8}package:\n((?: {10}- \w+\n)+)',
      multiLine: true,
    ).firstMatch(workflow)!;

    expect(
      <String>[
        for (final String line in list.group(1)!.trim().split('\n'))
          line.trim().substring(2),
      ],
      unorderedEquals(<String>[
        for (final Package package in readPackages(Directory.current))
          package.name,
      ]),
    );
  });
}
