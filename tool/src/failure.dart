import 'dart:async';
import 'dart:io';

/// A problem to show without a stack trace.
class Failure implements Exception {
  const Failure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Runs [body], and exits with an error when it throws a [Failure].
Future<void> runTool(FutureOr<void> Function() body) async {
  try {
    await body();
  } on Failure catch (failure) {
    final bool isGitHub = Platform.environment['GITHUB_ACTIONS'] == 'true';
    final String message = isGitHub
        ? '::error::${failure.message.replaceAll('\n', '%0A')}'
        : failure.message;
    (isGitHub ? stdout : stderr).writeln(message);
    exitCode = 1;
  }
}
