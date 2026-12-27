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
}

/// The text of every job in the workflow at [path], by name.
Map<String, String> _jobs(String path) {
  final String jobs = readText(File(path)).split('\njobs:\n').last;
  return <String, String>{
    for (final String job in jobs.split(RegExp(r'^  (?=\w)', multiLine: true)))
      if (job.trim().isNotEmpty) job.split(':').first: job,
  };
}
