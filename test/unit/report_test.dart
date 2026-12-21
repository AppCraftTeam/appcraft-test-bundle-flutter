import 'package:appcraft_test_bundle_flutter/src/report/events.dart';
import 'package:test/test.dart';

import '../integration/support/events.dart';
import '../integration/support/project.dart';

void main() {
  Future<RunReport> read(
    List<Json> entries, {
    int code = 0,
    bool bundled = true,
    int starts = 1,
  }) {
    final project = Project()..write('events', events(entries, starts: starts));
    return readEvents(
      project.file('events'),
      paths: bundled ? [price, title, locale] : [price],
      bundled: bundled,
      target: bundled ? 'test/generated.dart' : price,
      exitCode: code,
    );
  }

  test(
    'tracks nested, interleaved groups by ID and ignores hidden successes',
    () async {
      final report = await read([
        suite(),
        start(9, []),
        finish(9, hidden: true),
        rootGroup,
        groupEvent(2, price),
        groupEvent(3, title),
        groupEvent(4, locale),
        groupEvent(5, title, parent: 2),
        start(6, [1, 2, 5]),
        start(7, [1, 3]),
        finish(7, skip: true),
        start(8, [1, 4]),
        finish(8, hidden: true),
        {...finish(6), 'newField': true},
        done(),
      ]);
      expect(report.error, isNull);
      expect(report.statuses, {
        price: 'passed',
        title: 'skipped',
        locale: 'notStarted',
      });
    },
  );

  test(
    'late and hidden errors override test success without losing attribution',
    () async {
      final report = await read([
        suite(),
        rootGroup,
        groupEvent(2, price),
        groupEvent(3, title),
        start(4, [1, 2]),
        finish(4),
        start(5, [1, 3]),
        finish(5, hidden: true),
        error(4),
        error(5),
        done(success: false),
      ], code: 1);
      expect(report.error, isNull);
      expect(report.statuses, {
        price: 'failed',
        title: 'failed',
        locale: 'notStarted',
      });
    },
  );

  test(
    'an interruption preserves observations and invalidates the run',
    () async {
      final report = await read([
        suite(),
        rootGroup,
        groupEvent(2, price),
        groupEvent(3, title),
        start(4, [1, 2]),
        finish(4),
        start(5, [1, 3]),
      ], code: 9);
      expect(report.error, isNotNull);
      expect(report.statuses, {
        price: 'passed',
        title: 'unfinished',
        locale: 'notStarted',
      });
    },
  );

  test('a successful exit does not complete an open test', () async {
    final report = await read([
      suite(),
      rootGroup,
      groupEvent(2, price),
      start(3, [1, 2]),
      done(),
    ]);
    expect(report.statuses[price], 'unfinished');
  });

  test(
    'separate success requires a matching suite, done and consistent exit',
    () async {
      for (final (path, code, end) in [
        (title, 0, done()),
        (price, 0, null),
        (price, 1, done()),
        (price, 0, done(success: false)),
      ]) {
        final report = await read(
          [
            suite(path),
            rootGroup,
            start(2, [1]),
            finish(2),
            ?end,
          ],
          code: code,
          bundled: false,
        );
        expect(report.statuses[price], 'unknown', reason: '$path $code $end');
      }
    },
  );

  test(
    'a valid stream starts exactly once and belongs to the expected bundle',
    () async {
      for (final (count, path) in [
        (0, 'test/generated.dart'),
        (2, 'test/generated.dart'),
        (1, 'test/other.dart'),
      ]) {
        final report = await read([
          suite(path),
          rootGroup,
          groupEvent(2, price),
          start(3, [1, 2]),
          finish(3),
          done(),
        ], starts: count);
        expect(report.error, isNotNull, reason: '$count start events in $path');
      }
    },
  );

  test('a signal invalidates the run even after a localized failure', () async {
    final report = await read([
      suite(),
      rootGroup,
      groupEvent(2, price),
      groupEvent(3, title),
      start(4, [1, 2]),
      finish(4),
      start(5, [1, 3]),
      error(5),
      finish(5, fail: true),
      done(success: false),
    ], code: -9);
    expect(report.statuses[price], 'passed');
    expect(report.statuses[title], 'failed');
    expect(report.error, isNotNull);
  });

  test(
    'partial nested group counts invalidate only the incomplete file',
    () async {
      final report = await read([
        suite(),
        groupEvent(1, '', parent: null, count: 3),
        groupEvent(2, price, count: 2),
        groupEvent(3, 'inner', parent: 2, count: 2),
        start(4, [1, 2, 3]),
        finish(4, hidden: true),
        start(5, [1, 2, 3]),
        finish(5),
        groupEvent(6, title, count: 1),
        start(7, [1, 6]),
        finish(7, skip: true),
        done(),
      ]);
      expect(report.statuses[price], anyOf('unfinished', 'unknown'));
      expect(report.statuses[title], 'skipped');
      expect(report.error, isNull);
    },
  );

  test('partial separate results cannot establish success', () async {
    final report = await read([
      suite(price),
      groupEvent(1, '', parent: null, count: 2),
      start(2, [1]),
      finish(2),
      done(),
    ], bundled: false);
    expect(report.statuses[price], 'unknown');
  });

  test(
    'a separate load failure belongs to its file before groups are registered',
    () async {
      final report = await read(
        [
          suite(price),
          start(1, []),
          error(1),
          finish(1, fail: true),
          done(success: false),
        ],
        code: 1,
        bundled: false,
      );
      expect(report.statuses[price], 'failed');
    },
  );
}
