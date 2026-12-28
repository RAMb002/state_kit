import 'package:test/test.dart';

import '../src/failure.dart';
import '../src/release_plan.dart';
import '../src/version.dart';
import '../src/workspace.dart';

/// core <- async <- kit <- app, and rate <- kit.
const List<Package> _packages = <Package>[
  Package(name: 'core', version: Version(0, 1, 0)),
  Package(name: 'rate', version: Version(0, 0, 1)),
  Package(
    name: 'async',
    version: Version(0, 3, 2),
    dependencies: <String>{'core'},
  ),
  Package(
    name: 'kit',
    version: Version(1, 4, 1),
    dependencies: <String>{'async', 'rate'},
  ),
  Package(
    name: 'app',
    version: Version(0, 6, 0),
    dependencies: <String>{'kit'},
  ),
];

void main() {
  List<String> tags(Map<String, String> notes, {String versions = ''}) {
    return <String>[
      for (final Release release in planReleases(
        _packages,
        notes: notes,
        versions: parseVersions(versions),
      ))
        release.tag,
    ];
  }

  Matcher failsWith(String text) {
    return throwsA(
      isA<Failure>().having((f) => f.message, 'message', contains(text)),
    );
  }

  group('planReleases', () {
    test('releases nothing without notes', () {
      expect(tags(<String, String>{}), isEmpty);
      expect(tags(<String, String>{'core': ''}), isEmpty);
    });

    test('releases only the package with notes', () {
      expect(tags(<String, String>{'core': '- Add a.'}), <String>[
        'core-v0.1.1',
      ]);
      expect(tags(<String, String>{'rate': '- Fix a.'}), <String>[
        'rate-v0.0.2',
      ]);
    });

    test('releases dependencies first', () {
      expect(tags(<String, String>{'app': '- A.', 'core': '- B.'}), <String>[
        'core-v0.1.1',
        'app-v0.6.1',
      ]);
    });

    test('a breaking release breaks everything that depends on it', () {
      final List<Release> releases = planReleases(
        _packages,
        notes: <String, String>{
          'async': '- **Breaking:** rename a.',
          'app': '- Add b.',
        },
      );

      expect(releases.map((release) => release.tag), <String>[
        'async-v0.4.0',
        'kit-v2.0.0',
        'app-v0.7.0',
      ]);
      expect(releases.first.updates, isEmpty);
      expect(releases[1].updates, <String>[
        '- **Breaking:** updated to `async` 0.4.0.',
      ]);
      expect(releases[2].updates, <String>[
        '- **Breaking:** updated to `kit` 2.0.0.',
      ]);
    });

    test('names every breaking dependency', () {
      final List<Release> releases = planReleases(
        _packages,
        notes: <String, String>{
          'async': '- **Breaking:** a.',
          'rate': '- **Breaking:** b.',
        },
      );

      expect(
        releases
            .singleWhere((release) => release.package.name == 'kit')
            .updates,
        <String>[
          '- **Breaking:** updated to `rate` 0.1.0.',
          '- **Breaking:** updated to `async` 0.4.0.',
        ],
      );
    });

    test('uses a chosen version', () {
      expect(
        tags(<String, String>{'rate': '- A.'}, versions: 'rate=0.0.5'),
        <String>['rate-v0.0.5'],
      );
    });

    test('a chosen version can be breaking too', () {
      expect(
        tags(<String, String>{'rate': '- A.'}, versions: 'rate=1.0.0'),
        <String>['rate-v1.0.0', 'kit-v2.0.0', 'app-v0.7.0'],
      );
    });

    test('rejects versions that cannot be right', () {
      const Map<String, String> notes = <String, String>{
        'async': '- **Breaking:** a.',
      };

      expect(
        () => tags(notes, versions: 'async=0.3.2'),
        failsWith('not newer than 0.3.2'),
      );
      expect(
        () => tags(notes, versions: 'async=0.2.0'),
        failsWith('not newer than 0.3.2'),
      );
      expect(
        () => tags(notes, versions: 'async=0.3.3'),
        failsWith('must be 0.4.0 or higher'),
      );
      expect(
        () => tags(notes, versions: 'kit=1.5.0'),
        failsWith('must be 2.0.0 or higher'),
      );
      expect(
        () => tags(notes, versions: 'core=0.2.0'),
        failsWith('core has no notes'),
      );
      expect(
        () => tags(notes, versions: 'typo=0.2.0'),
        failsWith('no package "typo"'),
      );
    });
  });

  test('parseVersions reads spaces and commas', () {
    expect(parseVersions(' a=1.0.0, b=0.2.0\nc=0.0.1 '), <String, Version>{
      'a': const Version(1, 0, 0),
      'b': const Version(0, 2, 0),
      'c': const Version(0, 0, 1),
    });
    expect(parseVersions('  '), isEmpty);
  });

  test('parseVersions rejects anything else', () {
    for (final String text in <String>[
      'a',
      'a=',
      '=1.0.0',
      'a=1',
      'a=b=1.0.0',
    ]) {
      expect(() => parseVersions(text), throwsA(isA<Failure>()), reason: text);
    }
  });

  test('setVersion changes only the version of the package', () {
    expect(
      setVersion(
        'name: a\nversion: 0.1.0\ndependencies:\n  version: ^0.1.0\n',
        const Version(0, 2, 0),
      ),
      'name: a\nversion: 0.2.0\ndependencies:\n  version: ^0.1.0\n',
    );
  });

  test('setConstraint changes only the constraints on the package', () {
    expect(
      setConstraint(
        'core: ^0.1.0\n  core: ^0.1.0\n  core_extra: ^0.1.0\n'
            '  my_core: ^0.1.0\n  core:\n    path: a\n  core: ^0.1.0 # note\n',
        'core',
        const Version(0, 2, 0),
      ),
      'core: ^0.1.0\n  core: ^0.2.0\n  core_extra: ^0.1.0\n'
      '  my_core: ^0.1.0\n  core:\n    path: a\n  core: ^0.2.0 # note\n',
    );
  });
}
