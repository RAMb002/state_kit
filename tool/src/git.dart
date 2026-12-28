import 'dart:convert';
import 'dart:io';

import 'failure.dart';

/// The output of a git command.
String git(
  List<String> arguments, {
  Map<String, String> environment = const <String, String>{},
}) {
  final ProcessResult result = _run(arguments, environment);
  if (result.exitCode != 0) {
    throw Failure('git ${arguments.join(' ')} failed: ${result.stderr}');
  }
  return result.stdout as String;
}

/// Whether a git command succeeds.
bool gitSucceeds(List<String> arguments) => _run(arguments).exitCode == 0;

/// The non-empty output lines of a git command.
List<String> gitLines(List<String> arguments) {
  return const LineSplitter()
      .convert(git(arguments))
      .where((line) => line.isNotEmpty)
      .toList();
}

/// The file at [path] in [commit] with `\n` line endings.
String gitFile(String commit, String path) {
  return git(<String>['show', '$commit:$path']).replaceAll('\r\n', '\n');
}

/// The staged file at [path] with `\n` line endings.
String stagedFile(String path) => gitFile('', path);

ProcessResult _run(
  List<String> arguments, [
  Map<String, String> environment = const <String, String>{},
]) {
  return Process.runSync(
    'git',
    arguments,
    environment: environment,
    stdoutEncoding: utf8,
  );
}
