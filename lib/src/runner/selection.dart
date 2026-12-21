import '../bundle/plan.dart';
import '../cli/options.dart';
import '../discovery/discovery.dart';
import '../report/summary.dart';
import 'flutter.dart';

/// Executes the original selection, keeping one result per selected path.
Future<Summary> runSelection(
  RunOptions options,
  Selection selection,
  FlutterRunner runner,
) async {
  final plans = [
    for (final path in selection.paths)
      if (selection.exclusions.containsKey(path))
        FilePlan(
          path,
          reason: 'excluded',
          detail: selection.exclusions[path],
        )
      else
        planFile(options.root, path),
  ];
  final compatible = [
    for (final plan in plans)
      if (plan.reason == null) plan,
  ];
  final bundle = compatible.isEmpty ? null : await runner.bundle(compatible);
  final files = <FileResult>[];
  for (final plan in plans) {
    final path = plan.path;
    final status = bundle?.statuses[path] ?? 'notBundled';
    // A passing marker confirms only that Flutter ignored the skip.
    final markerRan = plan.usesSkipMarker && status == 'passed';
    final attempt = Attempt(
      status: markerRan ? 'unknown' : status,
      reason: plan.reason,
      detail: plan.detail,
    );
    final reason = bundle?.error == null
        ? _retryReason(attempt)
        : 'bundleError';
    Attempt? separate;
    if (reason != null) {
      final report = await runner.separate(path);
      separate = Attempt(
        reason: reason,
        status: report.statuses[path]!,
        exitCode: report.exitCode,
      );
    }
    files.add(
      FileResult(
        path: path,
        bundle: attempt,
        separate: separate,
        result: separate?.status ?? attempt.status,
      ),
    );
  }
  return Summary(
    directory: options.directory,
    bundle: bundle,
    files: files,
    exitCode: files.every((file) => _successful(file.result)) ? 0 : 1,
  );
}

String? _retryReason(Attempt attempt) =>
    _successful(attempt.status) ? null : attempt.reason ?? attempt.status;

bool _successful(String status) => status == 'passed' || status == 'skipped';
