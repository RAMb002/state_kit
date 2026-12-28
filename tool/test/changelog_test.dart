import 'dart:io';

import 'package:test/test.dart';

import '../src/changelog.dart';
import '../src/version.dart';
import '../src/workspace.dart';

const Version _version = Version(0, 2, 0);

void main() {
  test('reads the intro, the unreleased notes, and every version', () {
    final Changelog changelog = Changelog.parse(
      '# Changelog\n\n## Unreleased\n\n- Add a.\n  More.\n\n## 0.1.0\n\n- First.',
    );

    expect(changelog.unreleasedNotes, '- Add a.\n  More.');
    expect(changelog.notes('0.1.0'), '- First.');
  });

  test(
    'has no unreleased notes without the heading, or below an empty one',
    () {
      expect(Changelog.parse('## 0.1.0\n\n- First.').unreleasedNotes, isEmpty);
      expect(
        Changelog.parse('## Unreleased\n\n## 0.1.0\n\n- A.').unreleasedNotes,
        isEmpty,
      );
      expect(Changelog.parse('').unreleasedNotes, isEmpty);
    },
  );

  test('prints every changelog of this repository unchanged', () {
    for (final Package package in readPackages(Directory.current)) {
      final String text = readText(File('${package.path}/CHANGELOG.md'));

      expect('${Changelog.parse(text)}'.trim(), text.trim());
    }
  });

  group('release', () {
    test('turns the unreleased notes into the notes of the version', () {
      final Changelog changelog = Changelog.parse(
        '## Unreleased\n\n- Add a.\n- Add b.\n\n## 0.1.0\n\n- First.\n',
      );

      expect(
        '${changelog.release(_version)}',
        '## 0.2.0\n\n- Add a.\n- Add b.\n\n## 0.1.0\n\n- First.\n',
      );
    });

    test('adds the updates below the notes', () {
      final Changelog changelog = Changelog.parse('## Unreleased\n\n- Add a.');

      expect(
        '${changelog.release(_version, updates: <String>['- Update b.'])}',
        '## 0.2.0\n\n- Add a.\n- Update b.\n',
      );
    });

    test('works without unreleased notes', () {
      final Changelog changelog = Changelog.parse('## 0.1.0\n\n- First.\n');

      expect(
        '${changelog.release(_version, updates: <String>['- Update b.'])}',
        '## 0.2.0\n\n- Update b.\n\n## 0.1.0\n\n- First.\n',
      );
    });
  });

  group('mergeChangelogs', () {
    const String base = '## Unreleased\n\n- Add a.\n\n## 0.1.0\n\n- First.\n';
    const String released = '## 0.2.0\n\n- Add a.\n\n## 0.1.0\n\n- First.\n';

    String merge({
      String base = base,
      required String dev,
      required String main,
    }) {
      return '${mergeChangelogs(base: Changelog.parse(base), dev: Changelog.parse(dev), main: Changelog.parse(main))}';
    }

    test('adds an empty unreleased heading after a release', () {
      expect(merge(dev: base, main: released), '## Unreleased\n\n$released');
    });

    test('keeps notes added to dev after the release unreleased', () {
      expect(
        merge(
          dev: base.replaceFirst('- Add a.', '- Add a.\n- Add b.\n  Details.'),
          main: released,
        ),
        '## Unreleased\n\n- Add b.\n  Details.\n\n$released',
      );
    });

    test('keeps notes added above the released ones', () {
      expect(
        merge(
          dev: base.replaceFirst('- Add a.', '- Add b.\n- Add a.'),
          main: released,
        ),
        '## Unreleased\n\n- Add b.\n\n$released',
      );
    });

    test('takes the first unreleased notes of dev', () {
      expect(
        merge(
          base: '## 0.1.0\n\n- First.\n',
          dev: '## Unreleased\n\n- Add b.\n\n## 0.1.0\n\n- First.\n',
          main: '## 0.1.0\n\n- First, fixed.\n',
        ),
        '## Unreleased\n\n- Add b.\n\n## 0.1.0\n\n- First, fixed.\n',
      );
    });

    test('takes notes written on main', () {
      expect(
        merge(
          dev: base.replaceFirst('- Add a.', '- Add a.\n- Add b.'),
          main: base.replaceFirst('- Add a.', '- Add a.\n- Add c.'),
        ),
        base.replaceFirst('- Add a.', '- Add a.\n- Add b.\n- Add c.'),
      );
    });

    test('does not bring back a note that dev removed', () {
      expect(
        merge(
          dev: '## Unreleased\n\n- Add b.\n\n## 0.1.0\n\n- First.\n',
          main: base.replaceFirst('- First.', '- First, fixed.'),
        ),
        '## Unreleased\n\n- Add b.\n\n## 0.1.0\n\n- First, fixed.\n',
      );
    });

    test('keeps edits of old versions from both branches', () {
      const String old = '## 0.2.0\n\n- Two.\n\n## 0.1.0\n\n- One.\n';

      expect(
        merge(
          base: old,
          dev: old.replaceFirst('One', 'One on dev'),
          main: old.replaceFirst('Two', 'Two on main'),
        ),
        '## Unreleased\n\n## 0.2.0\n\n- Two on main.\n\n'
        '## 0.1.0\n\n- One on dev.\n',
      );
    });

    test('keeps a version that only dev has', () {
      expect(
        merge(
          base: '## 0.1.0\n\n- First.\n',
          dev: '## 0.2.0\n\n- By hand.\n\n## 0.1.0\n\n- First.\n',
          main: '## 0.1.0\n\n- First, fixed.\n',
        ),
        '## Unreleased\n\n## 0.2.0\n\n- By hand.\n\n'
        '## 0.1.0\n\n- First, fixed.\n',
      );
    });

    test('merging again changes nothing', () {
      final String once = merge(
        dev: base.replaceFirst('- Add a.', '- Add a.\n- Add b.'),
        main: released,
      );

      expect(merge(dev: once, main: released), once);
      expect(merge(base: released, dev: once, main: released), once);
    });
  });
}
