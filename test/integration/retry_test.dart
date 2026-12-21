import 'package:appcraft_test_bundle_flutter/src/cli/run.dart';
import 'package:test/test.dart';

import 'support/events.dart';
import 'support/project.dart';

void main() {
  test(
    'a successful retry keeps real bundle coverage and failures-only output',
    () async {
      final project = Project();
      project.file(locale).deleteSync();
      project.write('test/domain/retry_test.dart', '''
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recovers in a fresh process', () {
    final marker = File('first-attempt');
    if (!marker.existsSync()) {
      marker.createSync();
      fail('initial failure');
    }
    File('coverage/lcov.info').copySync('before-retry.info');
  });
}
''');
      final result = await project.cli([
        '--coverage',
        '--reporter',
        'failures-only',
      ]);
      final output = '${result.stdout}${result.stderr}';
      expect(result.exitCode, 0, reason: output);
      expect(output, contains('initial failure'));
      expect(output, contains('report.json'));
      expect(output, isNot(contains('cart price includes both items')));
      final retry = project.files.singleWhere(
        (file) => file['path'] == 'test/domain/retry_test.dart',
      );
      expect((retry['bundle']! as Json)['status'], 'failed');
      expect(retry['separate'], {
        'reason': 'failed',
        'status': 'passed',
        'exitCode': 0,
      });
      expect(retry['result'], 'passed');
      final coverage = project.file('coverage/lcov.info').readAsStringSync();
      expect(coverage, contains('lib/cart.dart'));
      expect(coverage, project.file('before-retry.info').readAsStringSync());
      project.checkCleanup();
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'a persistent failure returns one, with both attempts and no third run',
    () async {
      final project = Project();
      final failed = events([
        suite(),
        rootGroup,
        groupEvent(2, title),
        start(3, [1, 2]),
        error(3),
        finish(3, fail: true),
        done(success: false),
      ]);
      final flutter = fakeFlutter(project, [
        (1, failed),
        (1, separate(title, failed: true)),
      ]);

      final code = await run(
        ['run', catalog, '--reporter', 'failures-only'],
        root: project.root,
        flutter: flutter,
      );
      expect(code, 1);
      expect(project.report['exitCode'], code);
      expect(project.files.single['result'], 'failed');
      expect(project.files.single['separate'], {
        'reason': 'failed',
        'status': 'failed',
        'exitCode': 1,
      });
      final calls = project.file('calls').readAsLinesSync();
      expect(calls, hasLength(2));
      expect(calls, everyElement(contains('failures-only')));
      expect(calls, everyElement(isNot(contains('--coverage'))));
      project.checkCleanup();
    },
  );

  test(
    'all exclusions run separately and preserve previous coverage',
    () async {
      final project = Project()
        ..write('test/bundle_exclude.txt', '$locale\n$price\n')
        ..write('coverage/lcov.info', 'previous');
      final flutter = fakeFlutter(project, [
        (0, separate(locale)),
        (0, separate(price)),
      ]);

      final code = await run(
        ['run', 'test/domain', '--coverage'],
        root: project.root,
        flutter: flutter,
      );
      expect(code, 0);
      expect(project.report['bundle'], isNull);
      expect(project.files.map((file) => file['path']), [locale, price]);
      for (final file in project.files) {
        expect(file['bundle'], {'status': 'notBundled', 'reason': 'excluded'});
        expect((file['separate']! as Json)['reason'], 'excluded');
      }
      expect(project.file('coverage/lcov.info').readAsStringSync(), 'previous');
    },
  );

  test('unattributed errors retry the entire selection exactly once', () async {
    final started = [
      suite(),
      rootGroup,
      groupEvent(2, price),
      start(3, [1, 2]),
      finish(3),
    ];
    final compileError = events([
      suite(),
      start(2, []),
      error(2),
      finish(2, fail: true),
      done(success: false),
    ]);
    for (final response in <(int, String?)>[
      (0, null),
      (0, '${events(started)}\n{broken'),
      (9, events(started)),
      (1, compileError),
    ]) {
      final project = Project()..write('test/bundle_exclude.txt', '');
      final flutter = fakeFlutter(project, [
        response,
        (0, separate(locale)),
        (0, separate(price)),
      ]);

      final code = await run(
        ['run', 'test/domain', '--coverage'],
        root: project.root,
        flutter: flutter,
      );
      expect(code, 0, reason: '$response');
      expect((project.report['bundle']! as Json)['error'], isNotNull);
      expect(project.files.map((file) => file['path']), [locale, price]);
      for (final file in project.files) {
        expect((file['separate']! as Json)['reason'], 'bundleError');
        expect(file['result'], 'passed');
      }
      expect(project.file('calls').readAsLinesSync(), hasLength(3));
      expect(
        project.file('coverage/lcov.info').readAsStringSync(),
        'attempt 1\n',
      );
      project.checkCleanup();
    }
  });

  test(
    'missing results cannot be replaced with a previous successful report',
    () async {
      final project = Project()..write('test/bundle_exclude.txt', '');
      final partial = events([
        suite(),
        rootGroup,
        groupEvent(2, price),
        start(3, [1, 2]),
        finish(3),
        done(),
      ]);
      final flutter = fakeFlutter(project, [
        (0, partial),
        (0, separate(locale)),
        (0, partial),
        (0, null),
      ]);
      Future<int> execute() =>
          run(['run', 'test/domain'], root: project.root, flutter: flutter);
      expect(await execute(), 0);
      expect(project.files.first['result'], 'passed');

      expect(await execute(), 1);
      expect(project.files.first['result'], 'unknown');
      expect(
        (project.files.first['separate']! as Json)['reason'],
        'notStarted',
      );
      expect(project.files.last['separate'], isNull);
      expect(project.file('calls').readAsLinesSync(), hasLength(4));
      project.checkCleanup();
    },
  );

  test(
    'missing Flutter leaves both attempts unknown, with no process codes',
    () async {
      final project = Project();
      final code = await run(
        ['run', catalog],
        root: project.root,
        flutter: project.file('missing').path,
      );
      expect(code, 1);
      expect((project.report['bundle']! as Json)['exitCode'], isNull);
      expect(project.files.single['separate'], {
        'reason': 'bundleError',
        'status': 'unknown',
        'exitCode': null,
      });
      expect(project.files.single['result'], 'unknown');
      project.checkCleanup();
    },
  );
}
