import 'dart:io';

import 'package:appcraft_test_bundle_flutter/src/cli/options.dart';
import 'package:appcraft_test_bundle_flutter/src/discovery/discovery.dart';
import 'package:test/test.dart';

import '../integration/support/project.dart';

void main() {
  test(
    'run defaults to test and accepts independent reporter and coverage flags',
    () {
      final defaults = RunOptions.parse(['run']);
      expect(defaults.directory, 'test');
      expect(defaults.coverage, isFalse);
      expect(defaults.reporter, isNull);

      for (final coverage in [true, false]) {
        for (final reporter in [true, false]) {
          final options = RunOptions.parse([
            'run',
            catalog,
            if (coverage) '--coverage',
            if (reporter) ...['--reporter', 'failures-only'],
          ]);
          expect(options.directory, catalog);
          expect(options.coverage, coverage);
          expect(options.reporter, reporter ? 'failures-only' : isNull);
        }
      }
    },
  );

  test('rejects invalid command, extra paths and unsupported flags', () {
    for (final args in <List<String>>[
      [],
      ['list'],
      ['run', 'test', 'test'],
      ['run', '--verbose'],
      ['run', '--reporter'],
      ['run', '--reporter', 'json'],
    ]) {
      expect(
        () => RunOptions.parse(args),
        throwsFormatException,
        reason: '$args',
      );
    }
  });

  test(
    'selects ordinary test files once and intersects exclusions with paths',
    () {
      final project = Project();
      const helper = 'test/helpers/deep/a_test.dart';
      project.write(helper, '');
      project.write('test/helpers/notes.dart', '');
      project.write(
        'test/bundle_exclude.txt',
        '# comment\n\n$helper # custom setup\n$title\n$title\n'
            'test/absent_test.dart\n',
      );
      Link(project.file('test/alias').path).createSync('helpers');
      Link(
        project.file('test/alias_test.dart').path,
      ).createSync('helpers/deep/a_test.dart');

      final selection = discoverTests(
        RunOptions.parse(['run'], root: project.root),
      );
      expect(selection.paths, [locale, price, helper, title]);
      expect(selection.exclusions, {helper: 'custom setup', title: null});

      final subtree = discoverTests(
        RunOptions.parse(['run', 'test/helpers'], root: project.root),
      );
      expect(subtree.paths, [helper]);
      expect(subtree.exclusions.keys, [helper]);
    },
  );

  test(
    'rejects path escapes, sibling prefixes, missing paths, files and links',
    () {
      final project = Project();
      project.write('test-other/a_test.dart', '');
      Link(project.file('test/link').path).createSync('presentation');
      for (final path in [
        'test-other',
        'test/../test-other',
        'test/missing',
        price,
        project.file('test').path,
        'test/link/catalog',
      ]) {
        expect(
          () => discoverTests(
            RunOptions.parse(['run', path], root: project.root),
          ),
          throwsFormatException,
          reason: path,
        );
      }
    },
  );

  test('refuses to read exclusions through a link', () {
    final project = Project();
    final list = project.file('test/bundle_exclude.txt')..deleteSync();
    Link(list.path).createSync('../pubspec.yaml');

    expect(
      () => discoverTests(RunOptions.parse(['run'], root: project.root)),
      throwsFormatException,
    );
  });
}
