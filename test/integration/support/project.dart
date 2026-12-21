import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

const name = 'appcraft_test_bundle_flutter';
const catalog = 'test/presentation/catalog';
const price = 'test/domain/price_test.dart';
const locale = 'test/domain/locale_test.dart';
const title = '$catalog/title_test.dart';

class Project {
  // A sibling of example/ keeps all relative paths in pub's metadata valid.
  final root = Directory.current.createTempSync('.fixture-');

  Project() {
    addTearDown(() => root.deleteSync(recursive: true));
    for (final path in [
      'pubspec.yaml',
      'pubspec.lock',
      '.dart_tool/package_config.json',
      '.dart_tool/package_graph.json',
      ..._files(Directory('example/lib')),
      ..._files(Directory('example/test')),
    ]) {
      final source = File('example/$path');
      if (source.existsSync()) {
        file(path).parent.createSync(recursive: true);
        source.copySync(file(path).path);
      }
    }
  }

  static Iterable<String> _files(Directory folder) => folder
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .map((file) => file.path.substring('example/'.length));

  File file(String path) => File('${root.path}/$path');

  void write(String path, String content) {
    file(path).parent.createSync(recursive: true);
    file(path).writeAsStringSync(content);
  }

  List<String> tests([String directory = 'test']) =>
      Directory(file(directory).path)
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((file) => file.path.endsWith('_test.dart'))
          .map((file) => file.path.substring(root.path.length + 1))
          .toList()
        ..sort();

  Json get report =>
      jsonDecode(
            file('.dart_tool/$name/report.json').readAsStringSync(),
          )
          as Json;

  List<Json> get files => (report['files']! as List<Object?>).cast<Json>();

  Future<ProcessResult> cli(List<String> args) => Process.run(
    'dart',
    ['run', name, 'run', ...args],
    workingDirectory: root.path,
  );

  Future<void> baseline(List<String> paths) async {
    final result = await Process.run(
      'flutter',
      ['test', '--no-pub', '--reporter', 'expanded', ...paths],
      workingDirectory: root.path,
    );
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
  }

  void checkCleanup() {
    final output = file('.dart_tool/$name/report.json');
    expect(output.parent.listSync().map((entry) => entry.path), [output.path]);
    expect(
      Directory(file('test').path)
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) => !file.path.endsWith('_test.dart'))
          .where((file) => !file.path.endsWith('flutter_test_config.dart')),
      isEmpty,
    );
  }
}
