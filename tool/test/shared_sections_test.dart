import 'package:test/test.dart';

import '../src/failure.dart';
import '../src/shared_sections.dart';

const String _core = 'packages/core/README.md';
const String _kit = 'packages/kit/README.md';

const String _source =
    '# core\n\n## Usage\n\n'
    '<!-- #region usage -->\n\nCall `run`.\n\n<!-- #endregion -->\n';

const String _link =
    'See [Usage](https://pub.dev/packages/core#usage) in the core '
    'documentation for details.';

String _include(String text, {String include = 'core:usage'}) {
  return '# kit\n\n<!-- #include $include -->$text<!-- #endinclude -->\n\nEnd.';
}

Map<String, String> _update(String source, String include) {
  return updateSharedSections(<String, String>{
    _core: source,
    _kit: _include('\n', include: include),
  });
}

/// The section that [source] shares as `usage`, as the kit shows it.
String _copy(String source, {String include = 'core:usage'}) {
  return copiesIn(_update(source, include)[_kit]!).single.text;
}

Matcher _throws(String message) {
  return throwsA(
    isA<Failure>().having((failure) => failure.message, 'message', message),
  );
}

void main() {
  group('updateSharedSections', () {
    test('copies a section, and links to the heading above it', () {
      expect(_update(_source, 'core:usage'), <String, String>{
        _kit: _include('\n\nCall `run`.\n\n$_link\n\n'),
      });
    });

    test('replaces an outdated copy', () {
      final Map<String, String> updated = updateSharedSections(<String, String>{
        _core: _source,
        _kit: _include('\n\nOld.\n\nText.\n'),
      });

      expect(updated[_kit], _include('\n\nCall `run`.\n\n$_link\n\n'));
    });

    test('returns only the documents that change', () {
      expect(
        updateSharedSections(<String, String>{
          _core: _source,
          _kit: _include('\n\nCall `run`.\n\n$_link\n\n'),
          'packages/app/doc/guide.md': _include('\n'),
          'packages/rate/README.md': '# rate',
        }).keys,
        <String>['packages/app/doc/guide.md'],
      );
    });

    test('updates every copy in a document', () {
      const String source =
          '$_source\n## Stop\n\n<!-- #region stop -->\nB\n<!-- #endregion -->';
      final Map<String, String> updated = updateSharedSections(<String, String>{
        _core: source,
        _kit:
            '${_include('\n')}\n${_include('\n', include: 'core:stop')}\n'
            '${_include('\n')}',
      });

      expect(copiesIn(updated[_kit]!).map((copy) => copy.section), <String>[
        'core:usage',
        'core:stop',
        'core:usage',
      ]);
      expect(
        copiesIn(updated[_kit]!).map((copy) => copy.text.split('\n')[1]),
        <String>['Call `run`.', 'B', 'Call `run`.'],
      );
    });

    test('copies a section of the root README without a link', () {
      expect(
        updateSharedSections(<String, String>{
          'README.md': '<!-- #region end -->\n[Top](#top)\n<!-- #endregion -->',
          _kit: _include('\n', include: 'root:end'),
        }),
        <String, String>{
          _kit: _include(
            '\n\n[Top](https://github.com/RAMb002/state_kit#top)\n\n',
            include: 'root:end',
          ),
        },
      );
    });

    test('points links inside the page at the source package', () {
      expect(
        _copy(_source.replaceFirst('`run`', '[a](#a), [b](https://b.dev)')),
        contains(
          'Call [a](https://pub.dev/packages/core#a), [b](https://b.dev).',
        ),
      );
    });

    test('replaces a word and its plural, but no part of a word or link', () {
      expect(
        _copy(
          _source.replaceFirst(
            'Call `run`.',
            'A notifier, notifiers, notifiered, my-notifier, `notifier`, '
                '[x](https://x.dev/notifier).',
          ),
          include: 'core:usage notifier=Cubit',
        ),
        contains(
          'A Cubit, Cubits, notifiered, my-notifier, `Cubit`, '
          '[x](https://x.dev/notifier).',
        ),
      );
    });

    test('links to the last heading, without emoji, outside code', () {
      expect(
        _copy(
          _source.replaceFirst(
            '## Usage\n',
            '## Old\n\n### 🚀 Set up: `run()` it\n\n```sh\n# comment\n```\n',
          ),
        ),
        contains(
          'See [Set up: `run()` it]'
          '(https://pub.dev/packages/core#set-up-run-it) in',
        ),
      );
    });

    test('fails for an include without its end', () {
      expect(
        () => updateSharedSections(<String, String>{
          _core: _source,
          _kit: '# kit\n<!-- #include core:usage -->\n',
        }),
        _throws('$_kit:2: #include without #endinclude.'),
      );
    });

    test('fails for the end of an include without its start', () {
      expect(
        () => updateSharedSections(<String, String>{
          _kit: '# kit\n<!-- #endinclude -->\n',
        }),
        _throws('$_kit:2: #endinclude without #include.'),
      );
    });

    test('fails for an unknown package or region', () {
      expect(
        () => _update(_source, 'cor:usage'),
        _throws('$_kit:3: No README for package "cor".'),
      );
      expect(
        () => _update(_source, 'core:usag'),
        _throws('$_kit:3: No region "usag" in $_core.'),
      );
    });

    test('fails when the word to replace is missing', () {
      expect(
        () => _update(_source, 'core:usage notifier=Cubit'),
        _throws('$_kit:3: The section has no word "notifier".'),
      );
    });

    test('fails for a region that is declared twice', () {
      expect(
        () => _update('$_source$_source', 'core:usage'),
        _throws('$_core:14: Region "usage" is declared twice.'),
      );
    });

    test('fails for a region without its end or a heading', () {
      expect(
        () => _update('## A\n<!-- #region usage -->\n', 'core:usage'),
        _throws('$_core:2: #region without #endregion.'),
      );
      expect(
        () => _update(
          '<!-- #region usage -->\nA\n<!-- #endregion -->',
          'core:usage',
        ),
        _throws('$_core:1: No heading above "usage".'),
      );
    });

    test('fails for a region or an include inside a region', () {
      for (final String marker in <String>[
        '<!-- #region other -->',
        '<!-- #include rate:usage -->',
      ]) {
        // The kit comes first, because an include in core fails on its own.
        final Map<String, String> documents = <String, String>{
          _kit: _include('\n'),
          _core: _source.replaceFirst('Call `run`.', marker),
        };

        expect(
          () => updateSharedSections(documents),
          _throws('$_core:7: Regions cannot nest or include.'),
        );
      }
    });

    test('fails for a relative link in a region', () {
      expect(
        () => _update(
          _source.replaceFirst('`run`', '[run](doc/run.md)'),
          'core:usage',
        ),
        _throws(
          '$_core:7: Relative link "doc/run.md" in a shared region. '
          'Use an absolute URL.',
        ),
      );
    });
  });

  group('copiesIn', () {
    test('finds every copy with its source', () {
      expect(
        copiesIn(
          '${_include('\nA\n')}\n'
          '${_include('\nB\n', include: 'root:end word=Word')}',
        ),
        <SharedCopy>[
          (section: 'core:usage', source: _core, text: 'A'),
          (section: 'root:end', source: 'README.md', text: 'B'),
        ],
      );
    });

    test('ignores an include without its end', () {
      expect(copiesIn('<!-- #include core:usage -->\nA'), isEmpty);
    });
  });
}
