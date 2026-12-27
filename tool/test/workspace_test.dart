import 'dart:io';

import 'package:test/test.dart';

import '../src/failure.dart';
import '../src/version.dart';
import '../src/workspace.dart';

const String _pubspec = '''
name: kit
version: 0.3.1 # The current version.
environment:
  sdk: ^3.14.0

dependencies:
  # A comment.
  core: ^0.1.0

  flutter:
    sdk: flutter
dev_dependencies:
  test: ^1.0.0
topics:
  - state
''';

void main() {
  const Version version = Version(0, 1, 0);

  test('reads a pubspec', () {
    final Package package = Package.parse(_pubspec);

    expect(package.name, 'kit');
    expect('${package.version}', '0.3.1');
    expect(package.dependencies, <String>{'core', 'flutter'});
    expect(package.path, 'packages/kit');
    expect(package.tag, 'kit-v0.3.1');
  });

  test('a package can have no dependencies', () {
    final Package package = Package.parse('name: core\nversion: 1.0.0\n');

    expect(package.dependencies, isEmpty);
  });

  test('rejects a pubspec without a version', () {
    expect(() => Package.parse('name: core\n'), throwsA(isA<Failure>()));
  });

  test('a section has no comments, empty lines, or other sections', () {
    expect(
      pubspecSection(_pubspec, 'dependencies'),
      '  core: ^0.1.0\n  flutter:\n    sdk: flutter',
    );
    expect(pubspecSection(_pubspec, 'missing'), isEmpty);
  });

  test('sorts packages after their dependencies', () {
    const Package app = Package(
      name: 'app',
      version: version,
      dependencies: <String>{'kit'},
    );
    const Package kit = Package(
      name: 'kit',
      version: version,
      dependencies: <String>{'core', 'provider'},
    );
    const Package core = Package(name: 'core', version: version);

    expect(sortByDependencies(<Package>[app, kit, core]), <Package>[
      core,
      kit,
      app,
    ]);
  });

  test('finds direct and indirect dependents', () {
    const List<Package> packages = <Package>[
      Package(name: 'core', version: version),
      Package(name: 'rate', version: version),
      Package(name: 'kit', version: version, dependencies: <String>{'core'}),
      Package(
        name: 'app',
        version: version,
        dependencies: <String>{'kit', 'core'},
      ),
    ];

    expect(dependentsOf('core', packages), <String>{'kit', 'app'});
    expect(dependentsOf('kit', packages), <String>{'app'});
    expect(dependentsOf('rate', packages), isEmpty);
  });

  test('rejects packages that depend on each other', () {
    expect(
      () => sortByDependencies(const <Package>[
        Package(name: 'a', version: version, dependencies: <String>{'b'}),
        Package(name: 'b', version: version, dependencies: <String>{'a'}),
      ]),
      throwsA(isA<Failure>()),
    );
  });

  group('readPackages', () {
    late Directory root;

    setUp(() => root = Directory.systemTemp.createTempSync('workspace'));
    tearDown(() => root.deleteSync(recursive: true));

    void add(String path, String text) {
      File('${root.path}/packages/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
    }

    test('skips folders without a pubspec', () {
      add('core/pubspec.yaml', 'name: core\r\nversion: 1.0.0\r\n');
      add('core_vscode/package.json', '{}');

      expect(readPackages(root).single.name, 'core');
    });

    test('rejects a folder with another name than its package', () {
      add('old_name/pubspec.yaml', 'name: new_name\nversion: 1.0.0\n');

      expect(() => readPackages(root), throwsA(isA<Failure>()));
    });
  });

  test('reads the packages of this repository', () {
    final List<String> names = <String>[
      for (final Package package in readPackages(Directory.current))
        package.name,
    ];

    expect(names, hasLength(greaterThanOrEqualTo(8)));
    expect(
      names.indexOf('change_notifier_kit'),
      lessThan(names.indexOf('provider_kit')),
    );
  });
}
