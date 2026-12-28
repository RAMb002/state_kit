import 'dart:io';

import 'package:test/test.dart';

import '../src/workspace.dart';

void main() {
  test('the Release workflow writes nothing before it was approved', () {
    final Map<String, String> jobs = _jobs('.github/workflows/release.yml');

    expect(jobs.keys, <String>['plan', 'checks', 'push', 'publish']);
    expect(jobs['push'], contains('    needs: [plan, checks]\n'));
    expect(jobs['push'], contains('    environment: release\n'));
    expect(jobs['publish'], contains('    needs: [plan, push]\n'));
    for (final String name in <String>['plan', 'checks']) {
      expect(jobs[name], isNot(contains('git push')), reason: name);
      expect(jobs[name], isNot(contains(': write')), reason: name);
    }
  });

  test('the Release workflow passes its choices to the tool', () {
    final String text = readText(File('.github/workflows/release.yml'));

    expect(text, contains('        default: all packages\n'));
    expect(
      text,
      contains(
        '          PACKAGE: \${{ inputs.package }}\n'
        '          VERSIONS: \${{ inputs.versions }}\n'
        '        run: dart tool/release.dart "--package=\$PACKAGE" '
        '"\$VERSIONS"\n',
      ),
    );
  });

  test('deleting the sync branch does not break the badges', () {
    final String text = readText(File('.github/workflows/sync-dev.yml'));
    final String branch = RegExp(
      r'^ {10}BRANCH: (\S+)$',
      multiLine: true,
    ).firstMatch(text)!.group(1)!;

    expect(branch.length, greaterThan(11));
    expect(branch.substring(11), isNot(anyOf('main', 'dev')));
  });
}

/// The text of every job in the workflow at [path], by name.
Map<String, String> _jobs(String path) {
  final String jobs = readText(File(path)).split('\njobs:\n').last;
  return <String, String>{
    for (final String job in jobs.split(RegExp(r'^  (?=\w)', multiLine: true)))
      if (job.trim().isNotEmpty) job.split(':').first: job,
  };
}
