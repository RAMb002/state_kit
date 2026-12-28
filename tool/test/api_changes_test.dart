import 'package:test/test.dart';

import '../src/api_changes.dart';
import '../src/public_api.dart';
import 'api_fixture.dart';

void main() {
  final List<(String, String)> sources = <(String, String)>[];
  late Map<String, PublicApi> before;
  late Map<String, PublicApi> after;

  // Every test has its own package, and one run reads all of them.
  setUpAll(() async {
    Future<Map<String, PublicApi>> read(
      String Function((String, String) source) select,
    ) {
      return readApis(
        <String, String>{
          for (final (int index, (String, String) source) in sources.indexed)
            'packages/case_$index/lib/kit.dart':
                "import 'package:meta/meta.dart';\n${select(source)}",
        },
        packages: <String>{
          for (int index = 0; index < sources.length; index++) 'case_$index',
        },
      );
    }

    before = await read((source) => source.$1);
    after = await read((source) => source.$2);
  });

  void breaks(String description, String older, String newer, Object changes) {
    final String package = 'case_${sources.length}';
    sources.add((older, newer));
    test(description, () {
      expect(before[package]!.isValid, isTrue);
      expect(after[package]!.isValid, isTrue);
      expect(breakingChanges(before[package]!, after[package]!), changes);
    });
  }

  void allows(String description, String older, String newer) {
    breaks(description, older, newer, isEmpty);
  }

  group('names:', () {
    breaks('a removed class', 'class A {} class B {}', 'class A {}', <String>[
      'B was removed from kit.dart.',
    ]);
    breaks(
      'a removed function',
      'void a() {} void b() {}',
      'void a() {}',
      <String>['b was removed from kit.dart.'],
    );
    breaks(
      'a removed typedef',
      'typedef A = int; int a = 0;',
      'int a = 0;',
      <String>['A was removed from kit.dart.'],
    );
    breaks(
      'a variable that becomes final',
      'int a = 0;',
      'final int a = 0;',
      <String>['a= was removed from kit.dart.'],
    );
    breaks(
      'a class that becomes internal',
      'class A {} class B {}',
      '@internal class A {} class B {}',
      <String>['A was removed from kit.dart.'],
    );
    allows('new names', 'class A {}', '''
      class A {}
      class B extends A {}
      mixin C {}
      enum D { a }
      extension E on A {}
      typedef F = A;
      void g() {}
      int h = 0;
    ''');
    allows(
      'private and internal names',
      'class A {} class _B {} @internal class C {} '
          '@visibleForTesting void d() {}',
      'class A {}',
    );
  });

  group('definitions:', () {
    breaks('another kind', 'class A {}', 'mixin A {}', <String>[
      'A changed: class A → mixin A.',
      'A can no longer be extended.',
      'A() was removed.',
    ]);
    breaks(
      'a function that becomes a getter',
      'int a() => 0;',
      'int get a => 0;',
      <String>['a changed: function a → getter a.'],
    );
    breaks('new type parameters', 'class A {}', 'class A<T> {}', <String>[
      'A changed: class A → class A<T>.',
    ]);
    breaks(
      'a stricter type parameter',
      'class A<T> {}',
      'class A<T extends Object> {}',
      <String>['A changed: class A<T> → class A<T extends Object>.'],
    );
    breaks(
      'another extended type',
      'extension A on int { int get a => 0; }',
      'extension A on num { int get a => 0; }',
      <String>['A changed: extension A on int → extension A on num.'],
    );
    breaks(
      'another record type',
      'extension A on (int, int) {}',
      'extension A on (int, {int b}) {}',
      <String>[
        'A changed: extension A on (int, int) → '
            'extension A on (int, {int b}).',
      ],
    );
    breaks(
      'another typedef',
      'typedef A<T> = void Function(T);',
      'typedef A<T> = void Function(T, int);',
      <String>[
        'A changed: typedef A<T> = void Function(T) → '
            'typedef A<T> = void Function(T, int).',
      ],
    );
    breaks(
      'another representation of an extension type',
      'extension type const A(int value) {}',
      'extension type const A(num value) {}',
      <String>[
        'A changed: extension type A(int) → extension type A(num).',
        'A() has another type for value: int → num.',
        'A.value has another type: int → num.',
      ],
    );
    allows(
      'a typedef in place of its own type',
      'void a(void Function(int) b) {}',
      'typedef B = void Function(int); void a(B b) {}',
    );
  });

  group('modifiers:', () {
    breaks('final', 'class A {}', 'final class A {}', <String>[
      'A can no longer be extended.',
      'A can no longer be implemented.',
      'A() can no longer be called by a subclass.',
    ]);
    breaks('base', 'class A {}', 'base class A {}', <String>[
      'A can no longer be implemented.',
    ]);
    breaks('interface', 'class A {}', 'interface class A {}', <String>[
      'A can no longer be extended.',
      'A() can no longer be called by a subclass.',
    ]);
    breaks('abstract', 'class A {}', 'abstract class A {}', <String>[
      'A() can no longer be called to create an object.',
    ]);
    breaks('sealed', 'abstract class A {}', 'sealed class A {}', <String>[
      'A can no longer be extended.',
      'A can no longer be implemented.',
      'A() was removed.',
    ]);
    breaks(
      'no longer sealed',
      'sealed class A {}',
      'abstract class A {}',
      <String>['A can no longer be used in a switch without a default case.'],
    );
    breaks(
      'no longer a mixin class',
      'mixin class A {}',
      'class A {}',
      <String>['A can no longer be mixed in.'],
    );
    breaks('base on a mixin', 'mixin A {}', 'base mixin A {}', <String>[
      'A can no longer be implemented.',
    ]);
    allows('fewer restrictions', 'final class A {}', 'class A {}');
    allows(
      'an abstract class that still creates objects',
      'class A { factory A() => A._(); A._(); }',
      'abstract class A { factory A() = _A; } '
          'class _A implements A { _A(); }',
    );
  });

  group('supertypes:', () {
    breaks(
      'a removed superclass',
      'class A { int a = 0; } class B extends A {}',
      'class A { int a = 0; } class B {}',
      <String>['B is no longer a A.'],
    );
    breaks(
      'a removed interface behind a private class',
      'abstract class A {} abstract class _B implements A {} '
          'class C extends _B {}',
      'abstract class A {} abstract class _B {} class C extends _B {}',
      <String>['C is no longer a A.'],
    );
    breaks(
      'another type argument',
      'class A implements Comparable<int> { int compareTo(int b) => 0; }',
      'class A implements Comparable<num> { int compareTo(num b) => 0; }',
      <String>[
        'A is no longer a Comparable<int>.',
        'A.compareTo() has another type for b: int → num.',
      ],
    );
    allows(
      'another private superclass',
      'class _A { int a = 0; } class B extends _A {}',
      'class _C { int a = 0; } class B extends _C {}',
    );
  });

  group('cases:', () {
    breaks('a new enum value', 'enum A { a }', 'enum A { a, b }', <String>[
      'A has a new case that switches must handle: b.',
    ]);
    breaks('a removed enum value', 'enum A { a, b }', 'enum A { a }', <String>[
      'A.b was removed.',
    ]);
    breaks(
      'a new case of a sealed class',
      'sealed class A {} class B extends A {}',
      'sealed class A {} class B extends A {} class C implements A {}',
      <String>['A has a new case that switches must handle: C.'],
    );
    breaks(
      'a new private case of a sealed class',
      'sealed class A {} class B extends A {}',
      'sealed class A {} class B extends A {} class _C extends A {}',
      <String>['A has a new case that switches must handle: _C.'],
    );
    allows(
      'a new case next to a private case',
      'sealed class A {} class _B extends A {}',
      'sealed class A {} class _B extends A {} class C extends A {}',
    );
    allows(
      'a new subclass of a case',
      'sealed class A {} class B extends A {}',
      'sealed class A {} class B extends A {} class C extends B {}',
    );
    allows(
      'another constructor of an enum',
      'enum A { a(0); const A(this.b); final int b; }',
      'enum A { a(b: 0); const A({required this.b}); final int b; }',
    );
  });

  group('members:', () {
    breaks(
      'a removed method',
      'class A { void a() {} void b() {} }',
      'class A { void a() {} }',
      <String>['A.b() was removed.'],
    );
    breaks(
      'a removed field',
      'class A { final int a = 0; }',
      'class A {}',
      <String>['A.a was removed.'],
    );
    breaks(
      'a field that becomes final',
      'class A { int a = 0; }',
      'class A { final int a = 0; }',
      <String>['A.a= was removed.'],
    );
    breaks(
      'a removed operator',
      'class A { A operator +(A b) => b; }',
      'class A {}',
      <String>['A.+() was removed.'],
    );
    breaks(
      'a removed member of an extension',
      'extension A on int { int a() => 0; static int b = 0; }',
      'extension A on int {}',
      <String>['A.b was removed.', 'A.b= was removed.', 'A.a() was removed.'],
    );
    breaks(
      'a removed member of a private superclass',
      'class _A { void a() {} } class B extends _A {}',
      'class _A {} class B extends _A {}',
      <String>['B.a() was removed.'],
    );
    breaks(
      'another type argument of a private superclass',
      'class _A<T> { T? a; } class B extends _A<int> {}',
      'class _A<T> { T? a; } class B extends _A<num> {}',
      <String>[
        'B.a has another type: int? → num?.',
        'B.a= has another type for value: int? → num?.',
      ],
    );
    breaks(
      'a removed member of a public superclass, once',
      'class A { void a() {} } class B extends A {} class C extends B {}',
      'class A {} class B extends A {} class C extends B {}',
      <String>['A.a() was removed.'],
    );
    breaks(
      'a method that becomes a getter',
      'class A { int a() => 0; }',
      'class A { int get a => 0; }',
      <String>['A.a() was removed.'],
    );
    breaks(
      'a method that becomes static',
      'class A { void a() {} }',
      'class A { static void a() {} }',
      <String>['A.a() can no longer be called on an object.'],
    );
    breaks(
      'a method that is no longer static',
      'class A { static void a() {} }',
      'class A { void a() {} }',
      <String>['A.a() can no longer be called on the class.'],
    );
    breaks(
      'a constant that becomes final',
      'const int a = 0; class A { static const int b = 0; }',
      'final int a = 0; class A { static final int b = 0; }',
      <String>['a can no longer be const.', 'A.b can no longer be const.'],
    );
    breaks(
      'another type',
      'class A { int a() => 0; void b() {} } int c = 0;',
      'class A { String a() => ""; Future<void> b() async {} } num c = 0;',
      <String>[
        'A.a() has another type: int → String.',
        'A.b() has another type: void → Future<void>.',
        'c has another type: int → num.',
        'c= has another type for value: int → num.',
      ],
    );
    breaks(
      'a type that becomes nullable',
      'int a() => 0;',
      'int? a() => 0;',
      <String>['a has another type: int → int?.'],
    );
    breaks(
      'other type parameters',
      'void a() {} void b<T>() {}',
      'void a<T>() {} void b<T extends Object>() {}',
      <String>[
        'a has other type parameters: none → <T>.',
        'b has other type parameters: <T> → <T extends Object>.',
      ],
    );
    allows(
      'new members',
      'class A {}',
      'class A { A.b(); A(); int a = 0; void b() {} static void c() {} }',
    );
    allows(
      'a member that moves to a superclass',
      'class A {} class B extends A { void a() {} }',
      'class A { void a() {} } class B extends A {}',
    );
    allows(
      'a member that moves to a private mixin',
      'class A { void a() {} }',
      'mixin _B { void a() {} } class A with _B {}',
    );
    allows(
      'a removed override',
      'class A { @override String toString() => ""; }',
      'class A {}',
    );
    allows('a type that is no longer nullable', 'int? a = 0;', '''
      int get a => 0;
      set a(int? value) {}
    ''');
    allows(
      'private and internal members',
      'class A { void _a() {} @internal void b() {} '
          '@visibleForTesting void c() {} }',
      'class A {}',
    );
    allows(
      'other code with the same API',
      'class A { int a() { return 1; } }',
      '/// New.\nclass A { int a() => _a(); int _a() => 2; }',
    );
  });

  group('constructors:', () {
    breaks(
      'a removed constructor',
      'class A { A(); A.b(); }',
      'class A { A(); }',
      <String>['A.b() was removed.'],
    );
    breaks(
      'no longer const',
      'class A { const A(); }',
      'class A { A(); }',
      <String>['A() can no longer be const.'],
    );
    breaks(
      'a constructor that becomes a factory',
      'class A { A(); A._(); }',
      'class A { factory A() => A._(); A._(); }',
      <String>[
        'A can no longer be extended.',
        'A() can no longer be called by a subclass.',
      ],
    );
    breaks(
      'an implicit constructor that gets a required parameter',
      'class A {}',
      'class A { A(int b); }',
      <String>['A() now requires b.'],
    );
    breaks(
      'a private named parameter',
      'class A { A({this._a}); final int? _a; int? get b => _a; }',
      'class A { A({required this._a}); final int? _a; int? get b => _a; }',
      <String>['A() now requires a.'],
    );
    breaks(
      'a default in the constructor that a factory redirects to',
      'class A { const factory A({int a}) = _A; } '
          'class _A implements A { const _A({int a = 1}); }',
      'class A { const factory A({int a}) = _A; } '
          'class _A implements A { const _A({int a = 2}); }',
      <String>['A() has another default for a: 1 → 2.'],
    );
    breaks(
      'a default of a super parameter',
      'class _A { _A({int a = 1}); } class B extends _A { B({super.a}); }',
      'class _A { _A({int a = 2}); } class B extends _A { B({super.a}); }',
      <String>['B() has another default for a: 1 → 2.'],
    );
    allows(
      'a constructor that nobody can call',
      'sealed class A { A(int a); } final class B extends A { B() : super(0); }',
      'sealed class A { A(); } final class B extends A { B(); }',
    );
  });

  group('parameters:', () {
    breaks(
      'a removed parameter',
      'void a({int? b}) {} void c([int? d]) {}',
      'void a() {} void c() {}',
      <String>[
        'a no longer has the parameter b.',
        'c no longer has the parameter d.',
      ],
    );
    breaks(
      'a renamed named parameter',
      'void a({int? b}) {}',
      'void a({int? c}) {}',
      <String>['a no longer has the parameter b.'],
    );
    breaks(
      'a positional parameter that becomes named',
      'void a(int b) {}',
      'void a({required int b}) {}',
      <String>['a no longer has the parameter b.', 'a now requires b.'],
    );
    breaks(
      'new required parameters',
      'void a() {} void b() {}',
      'void a(int c) {} void b({required int d}) {}',
      <String>['a now requires c.', 'b now requires d.'],
    );
    breaks(
      'an optional parameter that becomes required',
      'void a([int? b]) {} void c({int? d}) {}',
      'void a(int? b) {} void c({required int? d}) {}',
      <String>['a now requires b.', 'c now requires d.'],
    );
    breaks(
      'another type',
      'void a(int b, {int? c}) {}',
      'void a(String b, {int c = 0}) {}',
      <String>[
        'a has another type for b: int → String.',
        'a has another type for c: int? → int.',
        'a has another default for c: null → 0.',
      ],
    );
    breaks(
      'another default',
      '''
        const Duration _c = Duration(seconds: 1);
        void a([bool b = true]) {}
        void d({String e = 'x', double f = 1.5, Duration g = _c}) {}
      ''',
      '''
        const Duration _c = Duration(seconds: 2);
        void a([bool b = false]) {}
        void d({String e = 'y', double f = 2.5, Duration g = _c}) {}
      ''',
      <Object>[
        'a has another default for b: true → false.',
        'd has another default for e: x → y.',
        'd has another default for f: 1.5 → 2.5.',
        allOf(
          startsWith('d has another default for g: Duration'),
          contains('1000000'),
          contains('2000000'),
        ),
      ],
    );
    allows('new optional parameters', 'void a() {} void b() {}', '''
      void a([int? c]) {}
      void b({int d = 0}) {}
    ''');
    allows(
      'a parameter that becomes optional',
      'void a(int b, {required int c}) {}',
      'void a(int b, {int c = 0}) {}',
    );
    allows(
      'a parameter that accepts null',
      'void a(int b, void Function() c) {}',
      'void a(int? b, void Function()? c) {}',
    );
    allows(
      'a renamed positional parameter',
      'void a(int b) {}',
      'void a(int c) {}',
    );
    allows(
      'the same default from another constant',
      'void a([int b = 1]) {}',
      'const int _c = 1; void a([int b = _c]) {}',
    );
  });

  group('classes that users extend:', () {
    breaks(
      'a new abstract member',
      'abstract interface class A {}',
      'abstract interface class A { int get a; }',
      <String>['A.a must now be added by every subtype.'],
    );
    breaks(
      'a new abstract member of a mixin',
      'mixin A {}',
      'mixin A { void a(); }',
      <String>['A.a() must now be added by every subtype.'],
    );
    breaks(
      'a member that becomes abstract',
      'abstract class A { void a() {} }',
      'abstract class A { void a(); }',
      <String>['A.a() must now be added by every subtype.'],
    );
    breaks(
      'a new interface with abstract members',
      'abstract class A {}',
      'abstract class A implements Comparable<int> {}',
      <String>['A.compareTo() must now be added by every subtype.'],
    );
    breaks(
      'a new abstract member of a public superclass, once',
      'abstract class A {} abstract class B extends A {}',
      'abstract class A { void a(); } abstract class B extends A {}',
      <String>['A.a() must now be added by every subtype.'],
    );
    breaks(
      'a new optional parameter',
      'abstract class A { void a() {} static void b() {} }',
      'abstract class A { void a({int? c}) {} static void b({int? c}) {} }',
      <String>[
        'A.a() has the new parameter c, which overriding methods must add.',
      ],
    );
    breaks(
      'a new optional parameter of a protected method',
      'class A { @protected void a() {} void b() {} }',
      'class A { @protected void a([int? c]) {} void b([int? c]) {} }',
      <String>[
        'A.a() has the new parameter c, which overriding methods must add.',
      ],
    );
    breaks(
      'a parameter that becomes optional',
      'abstract class A { void a({required int b}); }',
      'abstract class A { void a({int b = 0}); }',
      <String>[
        'A.a() has the optional parameter b, which overriding methods must '
            'make optional too.',
      ],
    );
    breaks(
      'types that overriding methods no longer match',
      'abstract class A { int? a(int b); }',
      'abstract class A { int a(int? b); }',
      <String>[
        'A.a() has another type: int? → int.',
        'A.a() has another type for b: int → int?.',
      ],
    );
    allows(
      'a new abstract member of a class that nobody can extend',
      'sealed class A {} final class B extends A {}',
      'sealed class A { int get a; } '
          'final class B extends A { final int a = 0; }',
    );
    allows(
      'a new member with code',
      'abstract class A {} mixin B {}',
      'abstract class A { void a() {} } mixin B { void b() {} }',
    );
  });
}
