import 'dart:convert';
import 'dart:io';

/// A temporary Git repository with these packages, released as 0.1.0:
///
/// core <- kit <- app, and rate.
class TestRepository {
  TestRepository() {
    git(<String>['init', '--quiet', '--initial-branch=main']);
    git(<String>['config', 'user.name', 'Test']);
    git(<String>['config', 'user.email', 'test@example.com']);
    git(<String>['config', 'core.autocrlf', 'false']);

    _addPackage('core');
    _addPackage('rate');
    _addPackage('kit', dependency: 'core');
    _addPackage('app', dependency: 'kit');
    commit('Release everything');
    for (final String name in <String>['core', 'rate', 'kit', 'app']) {
      git(<String>['tag', '$name-v0.1.0']);
    }
  }

  static final String _tools = '${Directory.current.path}/tool';

  final Directory root = Directory.systemTemp.createTempSync('release');

  void delete() => root.deleteSync(recursive: true);

  String read(String path) => File('${root.path}/$path').readAsStringSync();

  void write(String path, String text) {
    File('${root.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  /// Adds unreleased [notes] to the changelog of [package].
  void addNotes(String package, String notes) {
    final String path = 'packages/$package/CHANGELOG.md';
    write(path, '## Unreleased\n\n$notes\n\n${read(path)}');
  }

  void commit(String message) {
    git(<String>['add', '--all']);
    git(<String>['commit', '--quiet', '--message', message]);
  }

  /// Runs `git commit` with its hooks, in [folder] or in the repository.
  ProcessResult tryCommit(List<String> arguments, [Directory? folder]) {
    return Process.runSync(
      'git',
      <String>['commit', '--message', 'Test', ...arguments],
      workingDirectory: (folder ?? root).path,
      environment: <String, String>{'GITHUB_ACTIONS': 'false'},
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
  }

  String git(List<String> arguments) {
    final ProcessResult result = Process.runSync(
      'git',
      arguments,
      workingDirectory: root.path,
    );
    if (result.exitCode != 0) throw StateError('${result.stderr}');
    return (result.stdout as String).trim();
  }

  /// Runs a tool of this project in the repository.
  ProcessResult run(String tool, [List<String> arguments = const []]) {
    return runProgram('$_tools/$tool.dart', arguments);
  }

  /// Runs the Dart program at [path] in the repository.
  ProcessResult runProgram(String path, [List<String> arguments = const []]) {
    return Process.runSync(
      Platform.resolvedExecutable,
      <String>[path, ...arguments],
      workingDirectory: root.path,
      environment: <String, String>{
        'GITHUB_ACTIONS': 'false',
        'GITHUB_OUTPUT': '${root.path}/.git/output',
        'GITHUB_STEP_SUMMARY': '${root.path}/.git/summary',
      },
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
  }

  void _addPackage(String name, {String? dependency}) {
    final String dependencies = dependency == null
        ? ''
        : 'dependencies:\n  $dependency: ^0.1.0\n';
    write(
      'packages/$name/pubspec.yaml',
      'name: $name\nversion: 0.1.0\n$dependencies',
    );
    write('packages/$name/CHANGELOG.md', '## 0.1.0\n\n- First version.\n');
    write(
      'packages/$name/README.md',
      '```yaml\ndependencies:\n  $name: ^0.1.0\n```\n',
    );
    write('packages/$name/lib/$name.dart', '// $name\n');
    write(
      'packages/$name/example/pubspec.yaml',
      'name: example\ndependencies:\n  $name: ^0.1.0\n',
    );
  }
}
