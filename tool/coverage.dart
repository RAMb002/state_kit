// Fails unless the tests of a package cover every line of its code.
//
//   dart tool/coverage.dart <package>
//
// It reads coverage/lcov.info of the package, and rewrites its paths to start
// at the repository root, as Codecov expects.

import 'dart:io';

import 'src/coverage_report.dart';
import 'src/failure.dart';
import 'src/workspace.dart';

void main(List<String> args) {
  runTool(() {
    if (args.length != 1) {
      throw const Failure('Usage: dart tool/coverage.dart <package>');
    }

    final String package = args.single;
    final File file = File('packages/$package/coverage/lcov.info');
    if (!file.existsSync()) throw Failure('${file.path} does not exist.');

    final CoverageReport report = CoverageReport.parse(
      readText(file),
      packagePath: 'packages/$package',
    );
    file.writeAsStringSync(report.lcov);

    if (report.lineCount == 0) throw Failure('$package has no coverage.');
    if (report.uncovered.isNotEmpty) {
      throw Failure(
        '$package: ${report.uncovered.length} of ${report.lineCount} lines '
        'are not covered by a test.\n${report.uncovered.join('\n')}',
      );
    }
    stdout.writeln('$package: all ${report.lineCount} lines are covered.');
  });
}
