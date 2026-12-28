import 'dart:io';

import 'package:test/test.dart';

import 'api_fixture.dart';
import 'repository.dart';

void main() {
  final Directory temporary = Directory.systemTemp.createTempSync('program_');
  final String program = '${temporary.path}/breaking_changes.dill';
  late TestRepository repository;

  // Compiling it once makes every run faster.
  setUpAll(() {
    final ProcessResult result = Process.runSync(
      Platform.resolvedExecutable,
      <String>[
        'compile',
        'kernel',
        'tool/breaking_changes.dart',
        '--output=$program',
      ],
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
  });
  tearDownAll(() => temporary.deleteSync(recursive: true));

  setUp(() {
    repository = TestRepository()
      ..write('.gitignore', '.dart_tool/\n')
      ..write('packages/core/lib/core.dart', 'class A { void a() {} }\n')
      ..write(
        'packages/kit/lib/kit.dart',
        "export 'package:core/core.dart';\nclass B {}\n",
      )
      ..commit('feat: a')
      ..git(<String>['tag', '--force', 'core-v0.1.0'])
      ..git(<String>['tag', '--force', 'kit-v0.1.0'])
      ..write(
        '.dart_tool/package_config.json',
        packageConfig(<String>[
          for (final String name in <String>['core', 'rate', 'kit', 'app'])
            'packages/$name/lib/$name.dart',
        ]),
      )
      ..write('packages/core/README.md', 'New.\n')
      ..commit('docs: core');
  });
  tearDown(() => repository.delete());

  void breakCore() {
    repository
      ..write('packages/core/lib/core.dart', 'class A {}\n')
      ..commit('refactor: remove a');
  }

  void expectSuccess(List<String> lines) {
    final ProcessResult result = repository.runProgram(program);

    expect(result.exitCode, 0, reason: '${result.stderr}');
    for (final String line in lines) {
      expect(result.stdout, contains('$line\n'));
    }
  }

  void expectFailure(String message) {
    final ProcessResult result = repository.runProgram(program);

    expect(result.exitCode, 1);
    expect(result.stderr, contains(message));
    expect(repository.git(<String>['status', '--porcelain']), isEmpty);
  }

  test('fails for a breaking change without a breaking note', () {
    breakCore();
    repository
      ..addNotes('core', '- Improve a.')
      ..commit('docs: note');

    expectFailure(
      'core breaks code that uses core-v0.1.0:\n'
      '  - A.a() was removed.\n'
      '\n'
      'Undo these changes, or describe them under "## Unreleased" in the '
      'changelog of the package, in a note that starts with '
      '"- **Breaking:**".',
    );
  });

  test('a breaking note also covers the packages that depend on it', () {
    breakCore();
    repository
      ..write('packages/kit/lib/kit.dart', 'class C {}\n')
      ..addNotes('core', '- **Breaking:** remove a.')
      ..commit('docs: note');

    expectSuccess(<String>[
      'core: 0.2.0 may break code that uses 0.1.0.',
      'kit: 0.2.0 may break code that uses 0.1.0.',
      'rate: no change since 0.1.0.',
    ]);
  });

  test('allows new code', () {
    repository
      ..write(
        'packages/core/lib/core.dart',
        'class A { void a({int? b}) {} }\nclass C {}\n',
      )
      ..commit('feat: b');

    expectSuccess(<String>['core: compatible with core-v0.1.0.']);
  });

  test('ignores a package that was never released', () {
    breakCore();
    repository.git(<String>['tag', '--delete', 'core-v0.1.0']);

    expectSuccess(<String>['core: not released yet.']);
  });

  test('compares a release with the version before it', () {
    breakCore();
    repository
      ..write('packages/core/pubspec.yaml', 'name: core\nversion: 0.1.1\n')
      ..commit('chore: release core-v0.1.1')
      ..git(<String>['tag', 'core-v0.1.1']);
    expectFailure('core breaks code that uses core-v0.1.0:');

    repository
      ..git(<String>['tag', '--delete', 'core-v0.1.1'])
      ..write('packages/core/pubspec.yaml', 'name: core\nversion: 0.2.0\n')
      ..commit('chore: release core-v0.2.0')
      ..git(<String>['tag', 'core-v0.2.0']);
    expectSuccess(<String>['core: 0.2.0 may break code that uses 0.1.0.']);
  });

  test('compares with the highest version', () {
    repository
      ..write('packages/core/pubspec.yaml', 'name: core\nversion: 0.1.10\n')
      ..write('packages/core/lib/core.dart', 'class A {} class D {}\n')
      ..commit('chore: release')
      ..git(<String>['tag', 'core-v0.1.9', 'HEAD~1'])
      ..git(<String>['tag', 'core-v0.1.10'])
      ..write('packages/core/lib/core.dart', 'class A {}\n')
      ..commit('refactor: remove D');

    expectFailure(
      'core breaks code that uses core-v0.1.10:\n'
      '  - D was removed from core.dart.\n\n',
    );
  });

  test('fails for code with errors', () {
    repository
      ..write('packages/core/lib/core.dart', 'class A { Missing? a() {} }\n')
      ..commit('feat: b');

    expectFailure('core has errors.');
  });

  test('fails when it cannot compare', () {
    breakCore();
    File('${repository.root.path}/.dart_tool/package_config.json').deleteSync();
    expectFailure('Run "flutter pub get" first.');

    repository.write(
      '.git/shallow',
      '${repository.git(<String>['rev-parse', 'HEAD'])}\n',
    );
    expectFailure('Finding the last releases needs the full history.');
  });
}
