import 'package:test/test.dart';

import '../src/api_changes.dart';
import '../src/public_api.dart';
import 'api_fixture.dart';

const Set<String> _packages = <String>{'core', 'kit'};

void main() {
  Future<List<String>> changesOfKit(
    Map<String, String> older,
    Map<String, String> newer,
  ) async {
    final Map<String, PublicApi> before = await readApis(
      older,
      packages: _packages,
    );
    final Map<String, PublicApi> after = await readApis(
      newer,
      packages: _packages,
    );
    expect(after['kit']!.isValid, isTrue);
    return breakingChanges(before['kit']!, after['kit']!);
  }

  test('finds a removed library', () async {
    final List<String> changes = await changesOfKit(
      <String, String>{
        'packages/core/lib/core.dart': 'class A {}',
        'packages/kit/lib/kit.dart': 'class B {}',
        'packages/kit/lib/testing.dart': 'class C {}',
        'packages/kit/lib/src/code.dart': 'class D {}',
      },
      <String, String>{
        'packages/core/lib/core.dart': 'class A {}',
        'packages/kit/lib/kit.dart': 'class B {}',
      },
    );

    expect(changes, <String>['testing.dart was removed.']);
  });

  test('finds names that a package no longer exports from another', () async {
    const String core = 'class A {} class B {}';
    final List<String> changes = await changesOfKit(
      <String, String>{
        'packages/core/lib/core.dart': core,
        'packages/kit/lib/kit.dart': "export 'package:core/core.dart';",
      },
      <String, String>{
        'packages/core/lib/core.dart': core,
        'packages/kit/lib/kit.dart':
            "export 'package:core/core.dart' hide B; class C {}",
      },
    );

    expect(changes, <String>['B was removed from kit.dart.']);
  });

  test('leaves changes of another package to that package', () async {
    const String kit = "export 'package:core/core.dart';";
    final List<String> changes = await changesOfKit(
      <String, String>{
        'packages/core/lib/core.dart': 'class A { void a() {} }',
        'packages/kit/lib/kit.dart': kit,
      },
      <String, String>{
        'packages/core/lib/core.dart': 'class A {}',
        'packages/kit/lib/kit.dart': kit,
      },
    );

    expect(changes, isEmpty);
  });

  test('compares a class that moved to another package', () async {
    final List<String> changes = await changesOfKit(
      <String, String>{
        'packages/core/lib/core.dart': 'class B {}',
        'packages/kit/lib/kit.dart': 'class A { void a() {} void b() {} }',
      },
      <String, String>{
        'packages/core/lib/core.dart': 'class A { void a() {} }',
        'packages/kit/lib/kit.dart': "export 'package:core/core.dart';",
      },
    );

    expect(changes, <String>['A.b() was removed.']);
  });

  test('finds a class that now comes from a package of others', () async {
    final List<String> changes = await changesOfKit(
      <String, String>{
        'packages/core/lib/core.dart': 'class B {}',
        'packages/kit/lib/kit.dart': 'class A {}',
      },
      <String, String>{
        'packages/core/lib/core.dart': 'class B {}',
        'packages/kit/lib/kit.dart': "export 'package:other/other.dart';",
        'others/other/lib/other.dart': 'class A {}',
      },
    );

    expect(changes, <String>['A now comes from another package.']);
  });

  test('finds exports of a package that no longer exists', () async {
    final List<String> changes = await changesOfKit(
      <String, String>{
        'packages/core/lib/core.dart': 'class B {}',
        'packages/kit/lib/kit.dart': "export 'src/index.dart';",
        'packages/kit/lib/src/index.dart':
            "export 'package:gone/gone.dart'; class A {}",
      },
      <String, String>{
        'packages/core/lib/core.dart': 'class B {}',
        'packages/kit/lib/kit.dart': 'class A {}',
      },
    );

    expect(changes, <String>[
      'Everything in package:gone/gone.dart was removed from kit.dart.',
    ]);
  });

  test('ignores a move between files of the package', () async {
    final List<String> changes = await changesOfKit(
      <String, String>{
        'packages/core/lib/core.dart': 'class B {}',
        'packages/kit/lib/kit.dart': "export 'src/a.dart';",
        'packages/kit/lib/src/a.dart': 'class A {}',
      },
      <String, String>{
        'packages/core/lib/core.dart': 'class B {}',
        'packages/kit/lib/kit.dart': "part 'src/b.dart';",
        'packages/kit/lib/src/b.dart': "part of '../kit.dart'; class A {}",
      },
    );

    expect(changes, isEmpty);
  });

  test('notices types that cannot be read', () async {
    final Map<String, PublicApi> apis = await readApis(<String, String>{
      'packages/core/lib/core.dart': 'Missing? a;',
      'packages/kit/lib/kit.dart': 'int a = 0;',
    }, packages: _packages);

    expect(apis['core']!.isValid, isFalse);
    expect(apis['kit']!.isValid, isTrue);
  });
}
