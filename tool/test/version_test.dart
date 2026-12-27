import 'package:test/test.dart';

import '../src/failure.dart';
import '../src/version.dart';

void main() {
  Version version(String text) => Version.parse(text);

  test('parses and prints a version', () {
    expect('${version('1.20.3')}', '1.20.3');
  });

  test('rejects anything else', () {
    for (final String text in <String>['', '1', '1.2', '1.2.3-dev', 'v1.2.3']) {
      expect(() => version(text), throwsA(isA<Failure>()), reason: text);
    }
  });

  test('raises the patch version below 1.0.0', () {
    expect(version('0.1.0').next(isBreaking: false), version('0.1.1'));
    expect(version('0.0.1').next(isBreaking: false), version('0.0.2'));
  });

  test('raises the minor version for a breaking change below 1.0.0', () {
    expect(version('0.1.4').next(isBreaking: true), version('0.2.0'));
    expect(version('0.0.1').next(isBreaking: true), version('0.1.0'));
  });

  test('follows semantic versioning from 1.0.0', () {
    expect(version('1.2.3').next(isBreaking: false), version('1.3.0'));
    expect(version('1.2.3').next(isBreaking: true), version('2.0.0'));
  });

  test('is breaking when a caret constraint does not allow it', () {
    expect(version('0.1.9').isBreakingAfter(version('0.1.0')), isFalse);
    expect(version('0.2.0').isBreakingAfter(version('0.1.9')), isTrue);
    expect(version('0.0.2').isBreakingAfter(version('0.0.1')), isFalse);
    expect(version('1.9.0').isBreakingAfter(version('1.0.0')), isFalse);
    expect(version('2.0.0').isBreakingAfter(version('1.9.0')), isTrue);
    expect(version('1.0.0').isBreakingAfter(version('0.9.0')), isTrue);
  });

  test('compares numbers, not text', () {
    expect(version('0.10.0').compareTo(version('0.9.0')), isPositive);
    expect(version('1.0.0').compareTo(version('0.99.99')), isPositive);
    expect(version('1.0.1').compareTo(version('1.0.1')), isZero);
    expect(version('1.0.1').compareTo(version('1.0.2')), isNegative);
  });
}
