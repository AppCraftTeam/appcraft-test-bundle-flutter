import 'dart:io';

import 'package:appcraft_test_bundle_flutter/src/cli/run.dart';
import 'package:test/test.dart';

import 'support/events.dart';
import 'support/project.dart';

void main() {
  test(
    'consumer commands compile compatible files together within the requested subtree',
    () async {
      final project = Project();
      const config = 'test/flutter_test_config.dart';
      project.write(
        config,
        "import 'dart:io';\n${project.file(config).readAsStringSync()}"
            .replaceFirst(
              'await runZoned',
              "File('calls').writeAsStringSync('x', mode: FileMode.append); await runZoned",
            ),
      );
      const special =
          "$catalog"
          r"/fruit's #$5_test.dart";
      project.write(special, project.file(title).readAsStringSync());

      for (final args in [
        <String>[],
        [catalog],
      ]) {
        final expected = project.tests(args.isEmpty ? 'test' : catalog);
        final result = await project.cli(args);
        expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
        expect(result.stdout, contains('report.json'));
        expect(project.report['schemaVersion'], 1);
        expect(project.report['directory'], args.isEmpty ? 'test' : catalog);
        expect(project.report['exitCode'], 0);
        expect(project.files.map((file) => file['path']), expected);
        for (final file in project.files) {
          expect(file['result'], 'passed');
          if (file['path'] == locale) {
            expect((file['separate']! as Json)['reason'], 'excluded');
          } else {
            expect(file['separate'], isNull, reason: '$file');
            expect((file['bundle']! as Json)['status'], 'passed');
          }
        }
        final calls = project.file('calls');
        expect(calls.readAsStringSync(), args.isEmpty ? 'xx' : 'x');
        calls.deleteSync();
        project.checkCleanup();
      }
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );

  test(
    'empty directories produce a fresh report without invoking Flutter',
    () async {
      final project = Project();
      Directory(project.file('test/empty').path).createSync();
      final result = await project.cli(['test/empty', '--coverage']);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(
        result.stdout,
        matches(RegExp('no .*test|0 .*file', caseSensitive: false)),
      );
      expect(project.files, isEmpty);
      expect(Directory(project.file('coverage').path).existsSync(), isFalse);
      expect(project.report['bundle'], isNull);
      project.checkCleanup();
    },
  );

  test(
    'rejects invalid inputs and unsafe output paths before invoking Flutter',
    () async {
      final project = Project();
      final launcher = fakeFlutter(project, []);
      Link(project.file('test/link').path).createSync('domain');
      for (final path in ['test/missing', '../test', 'test/link', price]) {
        expect(
          await run(['run', path], root: project.root, flutter: launcher),
          1,
        );
      }
      final dir = Link(project.file('.dart_tool/$name').path)
        ..createSync('../test');
      expect(await run(['run'], root: project.root, flutter: launcher), 1);
      expect(project.file('test/report.json').existsSync(), isFalse);
      dir.deleteSync();
      project.write('original', 'keep');
      Link(
        project.file('.dart_tool/$name/report.json').path,
      ).createSync('../../original', recursive: true);
      expect(await run(['run'], root: project.root, flutter: launcher), 1);
      expect(project.file('original').readAsStringSync(), 'keep');
      expect(project.file('calls').existsSync(), isFalse);
    },
  );

  test('an ambiguous separate target never reaches Flutter', () async {
    const path = 'test/ambiguous/file?name_test.dart';
    final project = Project()
      ..write(path, 'void main() {}')
      ..write('test/bundle_exclude.txt', path);
    final launcher = fakeFlutter(project, [(0, separate(path))]);

    final code = await run(
      ['run', 'test/ambiguous'],
      root: project.root,
      flutter: launcher,
    );

    expect(project.file('calls').existsSync(), isFalse);
    expect(code, 1);
    expect(project.report['exitCode'], 1);
    expect(project.files.single['path'], path);
    expect(project.files.single['result'], 'unknown');
    expect((project.files.single['separate']! as Json)['exitCode'], isNull);
    project.checkCleanup();
  });
}
