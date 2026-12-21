import 'dart:io';

import '../bundle/generate.dart';
import '../bundle/plan.dart';
import '../cli/options.dart';
import '../discovery/paths.dart';
import '../report/events.dart';

/// Runs each attempt with a fresh event stream and no shell interpolation.
final class FlutterRunner {
  FlutterRunner(this.options, this.executable, this.workspace);

  final RunOptions options;
  final String executable;
  final String workspace;

  Future<RunReport> bundle(List<FilePlan> files) =>
      withWorkspace(options.root, 'test', (source) async {
        final target = '$source/bundle.dart';
        generateBundle(checkedFile(options.root, target), files);
        final paths = files.map((file) => file.path).toList();
        if (!options.coverage) {
          return _launch(target, paths, bundled: true);
        }
        checkedDirectory(options.root, 'coverage', create: true);
        const destination = 'coverage/lcov.info';
        checkedFile(options.root, destination);
        return withWorkspace(options.root, 'coverage', (directory) async {
          final coverage = '$directory/lcov.info';
          final report = await _launch(
            target,
            paths,
            bundled: true,
            coverage: coverage,
          );
          final file = checkedFile(options.root, coverage);
          if (file.existsSync() && file.lengthSync() > 0) {
            file.renameSync(checkedFile(options.root, destination).path);
          } else {
            stderr.writeln('Flutter produced no new coverage.');
          }
          return report;
        });
      });

  Future<RunReport> separate(String path) =>
      _launch(path, [path], bundled: false);

  Future<RunReport> _launch(
    String target,
    List<String> paths, {
    required bool bundled,
    String? coverage,
  }) => withWorkspace(
    options.root,
    workspace,
    (directory) => _attempt(
      target,
      paths,
      bundled: bundled,
      coverage: coverage,
      events: '$directory/events.json',
    ),
  );

  Future<RunReport> _attempt(
    String target,
    List<String> paths, {
    required bool bundled,
    required String? coverage,
    required String events,
  }) async {
    checkedFile(options.root, target);
    hasNestedConfig(options.root, target);
    final arguments = [
      'test',
      '--no-pub',
      '--file-reporter',
      'json:${checkedFile(options.root, events).path}',
      if (coverage != null) ...[
        '--coverage',
        '--coverage-path',
        coverage,
      ],
      if (options.reporter case final reporter?) ...[
        '--reporter',
        reporter,
      ],
      target,
    ];
    RunReport unavailable(String message) {
      stderr.writeln('Cannot start Flutter for $target: $message');
      return RunReport(
        bundled: bundled,
        file: File('${options.root.path}/$events'),
        done: false,
        statuses: {for (final path in paths) path: 'unknown'},
        exitCode: null,
        error: message,
      );
    }

    if (target.contains('?')) {
      return unavailable('A question mark makes the test path ambiguous.');
    }
    try {
      final process = await Process.start(
        executable,
        arguments,
        workingDirectory: options.root.path,
        mode: ProcessStartMode.inheritStdio,
      );
      final code = await process.exitCode;
      return await readEvents(
        checkedFile(options.root, events),
        paths: paths,
        bundled: bundled,
        exitCode: code,
        root: options.root,
        target: target,
      );
    } on ProcessException catch (error) {
      return unavailable(error.message);
    }
  }
}
