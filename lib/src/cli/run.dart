import 'dart:convert';
import 'dart:io';

import '../discovery/discovery.dart';
import '../discovery/paths.dart';
import '../report/summary.dart';
import '../runner/flutter.dart';
import '../runner/selection.dart';
import 'options.dart';

const _output = '.dart_tool/appcraft_test_bundle_flutter';
const _report = '$_output/report.json';

/// Runs the command without terminating the calling process.
Future<int> run(
  List<String> args, {
  Directory? root,
  String flutter = 'flutter',
}) async {
  try {
    final options = RunOptions.parse(args, root: root);
    final selection = discoverTests(options);
    checkedDirectory(options.root, _output, create: true);
    checkedFile(options.root, _report);
    return await withWorkspace(options.root, _output, (workspace) async {
      final summary = await runSelection(
        options,
        selection,
        FlutterRunner(options, flutter, workspace),
      );
      final temporary = checkedFile(options.root, '$workspace/report.json');
      temporary.writeAsStringSync(jsonEncode(summary.toJson()));
      temporary.renameSync(checkedFile(options.root, _report).path);
      _printSummary(summary, options);
      return summary.exitCode;
    });
  } on Exception catch (error) {
    stderr.writeln('Test bundle: $error');
    return 1;
  }
}

void _printSummary(Summary summary, RunOptions options) {
  if (summary.files.isEmpty) stdout.writeln('No tests found.');
  if (options.coverage && summary.bundle == null) {
    stdout.writeln('No bundled tests. No new coverage was generated.');
  }
  if (summary.bundle?.error case final error?) {
    stderr.writeln('Bundle: $error. Retrying all selected files separately.');
  }
  var separate = 0;
  final counts = <String, int>{};
  for (final file in summary.files) {
    if (file.separate != null) separate++;
    counts[file.result] = (counts[file.result] ?? 0) + 1;
    if (file.result == 'failed' || file.result == 'unknown') {
      stderr.writeln('${file.path}: ${file.result} on separate run.');
    } else if (file.bundle.status == 'failed') {
      stderr.writeln(
        '${file.path}: failed in bundle, ${file.result} separately.',
      );
    }
  }
  stdout.writeln(
    '${summary.files.length} files selected, $separate separate runs, '
    '${counts['passed'] ?? 0} passed, ${counts['skipped'] ?? 0} skipped, '
    '${counts['failed'] ?? 0} failed, ${counts['unknown'] ?? 0} unknown.\n'
    'Report: $_report',
  );
}
