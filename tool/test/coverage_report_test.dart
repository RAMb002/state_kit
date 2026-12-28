import 'package:test/test.dart';

import '../src/coverage_report.dart';

void main() {
  CoverageReport parse(String lcov) {
    return CoverageReport.parse(lcov, packagePath: 'packages/rate_kit');
  }

  test('paths from the package become paths from the repository', () {
    expect(
      parse('SF:lib/src/a.dart\nDA:1,2\nend_of_record\n').lcov,
      'SF:packages/rate_kit/lib/src/a.dart\nDA:1,2\nend_of_record\n',
    );
  });

  test('absolute and Windows paths do too', () {
    for (final String path in <String>[
      '/home/runner/work/repo/repo/packages/rate_kit/lib/src/a.dart',
      r'D:\work\repo\packages\rate_kit\lib\src\a.dart',
      r'lib\src\a.dart',
    ]) {
      expect(
        parse('SF:$path\r\nDA:1,2\r\nend_of_record\r\n').lcov,
        'SF:packages/rate_kit/lib/src/a.dart\nDA:1,2\nend_of_record\n',
        reason: path,
      );
    }
  });

  test('other packages are left out', () {
    final CoverageReport report = parse(
      'SF:/repo/packages/state_core/lib/a.dart\nDA:1,0\nend_of_record\n'
      'SF:/repo/packages/rate_kit/lib/a.dart\nDA:7,1\nend_of_record\n',
    );

    expect(report.lineCount, 1);
    expect(report.uncovered, isEmpty);
    expect(report.lcov, isNot(contains('state_core')));
  });

  test('finds every line that no test runs', () {
    final CoverageReport report = parse(
      'SF:lib/a.dart\nDA:1,3\nDA:2,0\nDA:10,10\nend_of_record\n'
      'SF:lib/b.dart\nDA:5,0\nend_of_record\n',
    );

    expect(report.lineCount, 4);
    expect(report.uncovered, <String>[
      'packages/rate_kit/lib/a.dart:2',
      'packages/rate_kit/lib/b.dart:5',
    ]);
  });

  test('an empty report has no lines', () {
    expect(parse('').lineCount, 0);
  });

  test('a report with repository paths stays the same', () {
    final String once = parse('SF:lib/a.dart\nDA:1,1\nend_of_record\n').lcov;

    expect(parse(once).lcov, once);
  });
}
