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

  group('planReleases with one package', () {
    List<Release> plan(
      String only,
      Map<String, String> notes, {
      String versions = '',
    }) {
      return planReleases(
        _packages,
        notes: notes,
        versions: parseVersions(versions),
        only: only,
      );
    }

    /// The tags with the reasons.
    Map<String, String?> reasons(
      String only,
      Map<String, String> notes, {
      String versions = '',
    }) {
      return <String, String?>{
        for (final Release release in plan(only, notes, versions: versions))
          release.tag: release.reason,
      };
    }

    test('leaves the notes of other packages unreleased', () {
      expect(
        reasons('kit', <String, String>{'kit': '- A.', 'app': '- B.'}),
        <String, String>{'kit-v1.5.0': 'chosen'},
      );
      expect(
        reasons('async', <String, String>{
          'async': '- A.',
          'rate': '- **Breaking:** b.',
          'kit': '- **Breaking:** c.',
        }),
        <String, String>{'async-v0.3.3': 'chosen'},
      );
    });

    test('a breaking release takes everything that depends on it along', () {
      final List<Release> releases = plan('rate', <String, String>{
        'rate': '- **Breaking:** a.',
        'app': '- B.',
      });

      expect(
        <String, String?>{
          for (final Release release in releases) release.tag: release.reason,
        },
        <String, String>{
          'rate-v0.1.0': 'chosen',
          'kit-v2.0.0': 'depends on a breaking release',
          'app-v0.7.0': 'depends on a breaking release',
        },
      );
      expect(releases[1].updates, <String>[
        '- **Breaking:** updated to `rate` 0.1.0.',
      ]);
    });

    test('takes new notes of its dependencies along', () {
      expect(
        reasons('kit', <String, String>{'kit': '- A.', 'async': '- B.'}),
        <String, String>{
          'async-v0.3.3': '`kit` depends on it',
          'kit-v1.5.0': 'chosen',
        },
      );
    });

    test('takes new notes along that it uses through another package', () {
      expect(
        reasons('app', <String, String>{'app': '- A.', 'core': '- B.'}),
        <String, String>{
          'core-v0.1.1': '`app` depends on it',
          'app-v0.6.1': 'chosen',
        },
      );
    });

    test('a breaking dependency takes its other users along', () {
      expect(
        reasons('kit', <String, String>{
          'kit': '- A.',
          'async': '- **Breaking:** b.',
        }),
        <String, String>{
          'async-v0.4.0': '`kit` depends on it',
          'kit-v2.0.0': 'chosen',
          'app-v0.7.0': 'depends on a breaking release',
        },
      );
    });

    test('a package that goes along brings its own dependencies', () {
      expect(
        reasons('rate', <String, String>{
          'rate': '- **Breaking:** a.',
          'core': '- **Breaking:** b.',
        }),
        <String, String>{
          'core-v0.2.0': '`kit` depends on it',
          'rate-v0.1.0': 'chosen',
          'async-v0.4.0': 'depends on a breaking release',
          'kit-v2.0.0': 'depends on a breaking release',
          'app-v0.7.0': 'depends on a breaking release',
        },
      );
    });

    test('uses chosen versions', () {
      const Map<String, String> notes = <String, String>{
        'rate': '- A.',
        'core': '- B.',
      };

      expect(reasons('rate', notes, versions: 'rate=0.0.9').keys, <String>[
        'rate-v0.0.9',
      ]);
      // A breaking version takes `kit` along, which also uses `core`.
      expect(
        reasons(
          'rate',
          notes,
          versions: 'rate=1.0.0 kit=3.0.0 core=0.1.5',
        ).keys,
        <String>['core-v0.1.5', 'rate-v1.0.0', 'kit-v3.0.0', 'app-v0.7.0'],
      );
    });

    test('rejects choices that cannot be right', () {
      const Map<String, String> notes = <String, String>{
        'rate': '- A.',
        'core': '- B.',
        'app': '',
      };

      expect(() => plan('typo', notes), failsWith('no package "typo"'));
      expect(() => plan('kit', notes), failsWith('kit has no notes'));
      expect(() => plan('app', notes), failsWith('app has no notes'));
      expect(
        () => plan('rate', notes, versions: 'core=0.2.0'),
        failsWith('core is not released together with rate.'),
      );
      expect(
        () => plan('rate', notes, versions: 'typo=0.2.0'),
        failsWith('no package "typo"'),
      );
      expect(
        () => plan('rate', notes, versions: 'rate=0.0.1'),
        failsWith('not newer than 0.0.1'),
      );
    });

    test('releases the fewest packages that work, in every situation', () {
      final List<String> names = <String>[
        for (final Package package in _packages) package.name,
      ];
      int count = 0;
      for (int state = 0; state < 243; state++) {
        // Every package has no notes, normal notes, or breaking notes.
        final Map<String, String> notes = <String, String>{};
        for (int i = 0, rest = state; i < names.length; i++, rest ~/= 3) {
          notes[names[i]] = <String>[
            '',
            '- A.',
            '- **Breaking:** b.',
          ][rest % 3];
        }
        final Map<String, Release> all = <String, Release>{
          for (final Release release in planReleases(_packages, notes: notes))
            release.package.name: release,
        };

        for (final String only in names) {
          if (notes[only]!.isEmpty) continue;
          count++;
          final List<Release> releases = plan(only, notes);
          final Set<String> expected = _smallestRelease(only, notes);

          expect(
            releases.map((release) => release.package.name),
            names.where(expected.contains),
            reason: '$only with $notes',
          );
          // Each one is released just as in a release of all packages.
          for (final Release release in releases) {
            final Release same = all[release.package.name]!;
            expect(release.version, same.version, reason: '$only with $notes');
            expect(release.updates, same.updates, reason: '$only with $notes');
            expect(release.reason, isNotNull);
          }
        }
      }
      expect(count, 810);
    });

    test('a release of all packages has no reasons', () {
      expect(
        planReleases(
          _packages,
          notes: <String, String>{'rate': '- **Breaking:** a.'},
        ).map((release) => release.reason),
        everyElement(isNull),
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

/// The smallest set with [only] that no one can install in a broken way, found
/// by trying every set of packages.
Set<String> _smallestRelease(String only, Map<String, String> notes) {
  bool works(Set<String> released) {
    final Set<String> breaking = <String>{
      for (final String name in released)
        if (notes[name]!.contains('Breaking') ||
            released.any(
              (other) =>
                  notes[other]!.contains('Breaking') &&
                  dependentsOf(other, _packages).contains(name),
            ))
          name,
    };
    return released.contains(only) &&
        breaking.every(
          (name) => released.containsAll(dependentsOf(name, _packages)),
        ) &&
        _packages.every(
          (package) =>
              released.contains(package.name) ||
              notes[package.name]!.isEmpty ||
              dependentsOf(
                package.name,
                _packages,
              ).intersection(released).isEmpty,
        );
  }

  final List<Set<String>> working = <Set<String>>[
    for (int set = 0; set < 32; set++)
      <String>{
        for (int i = 0; i < _packages.length; i++)
          if (set & (1 << i) != 0) _packages[i].name,
      },
  ].where(works).toList();
  return working.reduce((a, b) => a.length <= b.length ? a : b);
}
