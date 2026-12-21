import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'support/project.dart';

void main() {
  test(
    'bundle preserves golden paths, skips, cache isolation and nested configuration',
    () async {
      const folder = 'test/compatibility';
      const nested = '$folder/nested';
      const skipped = '$folder/skip_test.dart';
      const nestedFile = '$nested/config_test.dart';
      final project = Project()
        ..write('$folder/a_test.dart', _seedCache)
        ..write('$folder/b_test.dart', _checkCache)
        ..write('$folder/golden_test.dart', _golden)
        ..write(skipped, _skipped)
        ..write('$nested/flutter_test_config.dart', _nestedConfig)
        ..write(nestedFile, _nestedTest);
      project.file('$folder/pixel.png').writeAsBytesSync(base64Decode(_pixel));

      final expected = project.tests(folder);
      final skipMarker = project.file('skipped-main');
      await project.baseline(expected);
      expect(skipMarker.existsSync(), isFalse);
      final result = await project.cli([folder]);

      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(project.files.map((file) => file['path']), expected);
      final cacheCheck = project.files.singleWhere(
        (file) => file['path'] == '$folder/b_test.dart',
      );
      expect(
        {
          'skipped main invoked': skipMarker.existsSync(),
          'cache retry': cacheCheck['separate'],
        },
        {'skipped main invoked': false, 'cache retry': null},
        reason: '${result.stdout}',
      );
      for (final file in project.files) {
        final path = file['path'];
        expect(
          file['result'],
          path == skipped ? 'skipped' : 'passed',
          reason: '$file',
        );
        if (path == nestedFile) {
          expect((file['separate']! as Json)['reason'], 'incompatibleConfig');
        } else {
          expect(file['separate'], isNull, reason: '$file\n${result.stdout}');
        }
      }
      project.checkCleanup();
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );

  test(
    'run_skipped executes a failing test in a skipped library just like Flutter',
    () async {
      const failure = 'failure from the original skipped library';
      final project = Project()
        ..write('dart_test.yaml', 'run_skipped: true\n')
        ..write(title, '''
@Skip()
library;

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('original test', () => fail('$failure'));
}
''');

      final baseline = await Process.run(
        'flutter',
        ['test', '--no-pub', '--reporter', 'expanded', title],
        workingDirectory: project.root.path,
      );
      final baselineOutput = '${baseline.stdout}${baseline.stderr}';
      expect(baseline.exitCode, isNot(0), reason: baselineOutput);
      expect(baselineOutput, contains(failure));

      final result = await project.cli([catalog]);

      final output = '${result.stdout}${result.stderr}';
      expect(
        result.exitCode,
        1,
        reason: 'Flutter output\n$baselineOutput\nCLI output\n$output',
      );
      expect(output, contains(failure));
      expect(project.files.single['path'], title);
      expect(project.files.single['result'], 'failed');
      project.checkCleanup();
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'a custom LocalFileComparator subclass handles the same golden key',
    () async {
      final project = Project()
        ..write('test/flutter_test_config.dart', _customConfig)
        ..write(title, _golden);
      final log = project.file('compared');
      await project.baseline([title]);
      final expected = log.readAsStringSync();
      expect(expected, 'pixel.png');
      log.deleteSync();

      final result = await project.cli([catalog]);

      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(log.readAsStringSync(), expected);
      expect(project.files.single['separate'], isNull);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
  test(
    'a custom comparator inheriting the Flutter base runs in the original file',
    () async {
      final project = Project()
        ..write('test/flutter_test_config.dart', _relativeConfig)
        ..write(title, _golden);
      final log = project.file('compared');
      await project.baseline([title]);
      final expected = log.readAsStringSync();
      expect(expected, endsWith('/$catalog/pixel.png'));
      log.deleteSync();

      final result = await project.cli([catalog]);

      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(log.readAsStringSync(), expected);
      expect((project.files.single['separate']! as Json)['status'], 'passed');
      project.checkCleanup();
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

// A fixed 1x1 PNG checks path resolution independently of rendering and fonts.
const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

const _golden =
    '''
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final registered = goldenFileComparator;
  test('pixel reference', () async {
    if (registered.runtimeType == LocalFileComparator) {
      final base = (registered as LocalFileComparator).basedir;
      expect(base.path, endsWith('/test/compatibility/'));
    }
    final bytes = base64Decode('$_pixel');
    expect(await goldenFileComparator.compare(bytes, Uri.parse('pixel.png')), isTrue);
  });
}
''';

const _customConfig = '''
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

class ProjectComparator extends LocalFileComparator {
  ProjectComparator() : super(Uri.file('test/config.dart'));

  @override
  Future<bool> compare(Uint8List bytes, Uri golden) async {
    File('compared').writeAsStringSync(golden.toString());
    return golden.path == 'pixel.png';
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  goldenFileComparator = ProjectComparator();
  await testMain();
}
''';

const _relativeConfig = '''
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

class RelativeComparator extends LocalFileComparator {
  RelativeComparator(Uri base) : super(base.resolve('config.dart'));

  @override
  Future<bool> compare(Uint8List bytes, Uri golden) async {
    File('compared').writeAsStringSync(
      basedir.resolveUri(golden).path,
      mode: FileMode.append,
    );
    return true;
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final base = (goldenFileComparator as LocalFileComparator).basedir;
  goldenFileComparator = RelativeComparator(base);
  await testMain();
}
''';

const _nestedConfig = '''
import 'dart:async';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await runZoned(testMain, zoneValues: {#scope: 'nested'});
}
''';

const _nestedTest = '''
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final scope = Zone.current[#scope];
  test('uses the nearest config', () => expect(scope, 'nested'));
}
''';

const _seedCache = '''
@Tags(['catalog'])
@Timeout(Duration(seconds: 8))
@TestOn('vm')
library;

import 'dart:async';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  void load(String key) {
    final stream = imageCache.putIfAbsent(key, () =>
        OneFrameImageStreamCompleter(Completer<ImageInfo>().future))!;
    stream.addListener(ImageStreamListener((image, sync) {}));
  }
  load('registration');
  final registered = imageCache.statusForKey('registration');
  test('leave a live image and a pending load', () {
    expect(registered.live, isTrue);
    expect(registered.pending, isTrue);
    load('shared');
    expect(imageCache.statusForKey('shared').live, isTrue);
    expect(imageCache.statusForKey('shared').pending, isTrue);
  });
}
''';

const _checkCache = '''
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final registered = imageCache.statusForKey('registration');
  test('another group starts without cached images', () {
    expect(registered.untracked, isTrue);
    expect(imageCache.statusForKey('shared').untracked, isTrue);
  });
}
''';

const _skipped = '''
@Skip('not available')
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  File('skipped-main').createSync();
  test('skipped at library scope', () => fail('should not run'));
}
''';
