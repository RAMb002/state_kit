/// The coverage of one package, read from an lcov report.
class CoverageReport {
  const CoverageReport._(this.lcov, this.lineCount, this.uncovered);

  /// Reads the records of the package at [packagePath], such as
  /// `packages/rate_kit`.
  ///
  /// Flutter writes paths from the package, and Dart writes absolute paths.
  /// Both become paths from the repository root, because several packages have
  /// a file with the same path.
  factory CoverageReport.parse(String lcov, {required String packagePath}) {
    final StringBuffer output = StringBuffer();
    final List<String> uncovered = <String>[];
    int lineCount = 0;
    String? file;

    for (final String line in lcov.replaceAll('\r\n', '\n').split('\n')) {
      if (line.startsWith('SF:')) {
        file = _repositoryPath(line.substring(3), packagePath);
        if (file != null) output.writeln('SF:$file');
        continue;
      }
      if (file == null || line.isEmpty) continue;

      output.writeln(line);
      if (line.startsWith('DA:')) {
        final List<String> data = line.substring(3).split(',');
        lineCount++;
        if (data[1] == '0') uncovered.add('$file:${data[0]}');
      }
    }
    return CoverageReport._(output.toString(), lineCount, uncovered);
  }

  /// The report with paths from the repository root.
  final String lcov;

  final int lineCount;

  /// The lines that no test runs, as `file:line`.
  final List<String> uncovered;
}

String? _repositoryPath(String path, String packagePath) {
  final String normalized = '/${path.replaceAll(r'\', '/')}';
  if (normalized.startsWith('/lib/')) return '$packagePath$normalized';

  final int start = normalized.lastIndexOf('/$packagePath/lib/');
  return start == -1 ? null : normalized.substring(start + 1);
}
