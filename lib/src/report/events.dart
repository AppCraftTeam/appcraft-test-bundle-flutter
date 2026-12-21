import 'dart:convert';
import 'dart:io';

/// Observations from a single Flutter process.
final class RunReport {
  const RunReport({
    required this.bundled,
    required this.file,
    required this.done,
    required this.statuses,
    required this.exitCode,
    this.error,
  });

  final bool bundled;
  final File file;
  final bool done;

  /// Observed status for each expected path, even if the run was interrupted.
  final Map<String, String> statuses;
  final int? exitCode;

  /// An error that affects the entire run.
  final String? error;
}

/// Resolves test events against the files selected before compilation.
Future<RunReport> readEvents(
  File file, {
  required List<String> paths,
  required bool bundled,
  required int exitCode,
  Directory? root,
  String? target,
}) async {
  final events = _Events(
    paths,
    root: root ?? Directory.current,
    target: bundled ? target : paths.single,
    bundled: bundled,
  );
  try {
    final lines = file
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      final Object? event = jsonDecode(line);
      events.add(event);
    }
  } on FormatException {
    events.error = 'Invalid Flutter event stream';
  } on FileSystemException {
    events.error = 'Cannot read Flutter event stream';
  }
  return events.finish(file, exitCode);
}

typedef _Group = ({int suite, int? parent, String? path});

final class _Events {
  _Events(
    List<String> paths, {
    required this.root,
    required this.target,
    required this.bundled,
  }) : statuses = {for (final path in paths) path: 'notStarted'};

  final Directory root;
  final String? target;
  final bool bundled;
  final Map<String, String> statuses;
  final _suites = <int>{};
  final _groups = <int, _Group>{};

  // Keep the ID mapping after testDone: asynchronous errors may arrive later.
  final _tests = <int, String?>{};
  // An open test points to its innermost group. Loading has no group.
  final _open = <int, int?>{};
  final _remaining = <int, int>{};
  bool _started = false;
  bool _done = false;
  bool? _success;
  String? error;

  void add(Object? event) {
    if (_done) throw const FormatException('Events after done');
    if (!_started) {
      if (event case {
        'type': 'start',
        'protocolVersion': final String version,
      } when version.startsWith('0.1.')) {
        _started = true;
        return;
      }
      throw const FormatException('Missing or unsupported Flutter start event');
    }
    switch (event) {
      case {
        'type': 'suite',
        'suite': {'id': final int id, 'path': final String path},
      }:
        if (!_suites.add(id)) throw const FormatException('Duplicate suite');
        if (target case final testFile?) {
          final expected = root.uri.resolveUri(Uri.file(testFile));
          if (root.uri.resolveUri(Uri.file(path)) != expected) {
            throw const FormatException('Unexpected suite path');
          }
        }
      case {
        'type': 'group',
        'group': {
          'id': final int id,
          'suiteID': final int suite,
          'parentID': final int? parent,
          'name': final String name,
        },
      }:
        _group(id, suite, parent, name);
        if (event case {'group': {'testCount': final count}}) {
          if (count is! int || count < 0) {
            throw const FormatException('Invalid group test count');
          }
          _remaining[id] = count;
        }
      case {
        'type': 'testStart',
        'test': {
          'id': final int id,
          'suiteID': final int suite,
          'groupIDs': final List<Object?> groups,
        },
      }:
        _start(id, suite, groups);
      case {'type': 'error', 'testID': final int id}:
        _fail(id);
      case {
        'type': 'testDone',
        'testID': final int id,
        'result': final String result,
        'hidden': final bool hidden,
        'skipped': final bool skipped,
      }:
        if (!_open.containsKey(id)) {
          throw const FormatException('Unexpected end');
        }
        final group = _open.remove(id);
        if (!hidden) _countCompletion(group);
        if (result == 'failure' || result == 'error') {
          _fail(id);
        } else if (result != 'success') {
          throw const FormatException('Unexpected test result');
        } else if (!hidden) {
          final path = _tests[id];
          if (path == null) {
            error = 'Test outside the selected files';
          } else if (statuses[path] != 'failed' && statuses[path] != 'passed') {
            statuses[path] = skipped ? 'skipped' : 'passed';
          }
        }
      case {'type': 'done', 'success': final bool? success}:
        _done = true;
        _success = success;
      case {'type': 'allSuites' || 'print' || 'debug'}:
        break;
      default:
        throw const FormatException('Unexpected event');
    }
  }

  void _group(int id, int suite, int? parent, String name) {
    if (!_suites.contains(suite) || _groups.containsKey(id)) {
      throw const FormatException('Invalid group');
    }
    String? path;
    if (parent != null) {
      final ancestor = _groups[parent];
      if (ancestor == null || ancestor.suite != suite) {
        throw const FormatException('Invalid group parent');
      }
      // Only a direct child of the root can designate a source file.
      path = ancestor.parent == null && statuses.containsKey(name)
          ? name
          : ancestor.path;
    }
    if (!bundled) path = statuses.keys.single;
    _groups[id] = (suite: suite, parent: parent, path: path);
  }

  void _start(int id, int suite, List<Object?> ids) {
    if (!_suites.contains(suite) || _tests.containsKey(id)) {
      throw const FormatException('Invalid test');
    }
    int? parent;
    String? path;
    for (final groupId in ids) {
      final group = _groups[groupId];
      if (groupId is! int ||
          group == null ||
          group.suite != suite ||
          group.parent != parent) {
        throw const FormatException('Invalid test groups');
      }
      parent = groupId;
      path = group.path;
    }
    _tests[id] = path;
    _open[id] = parent;
  }

  // Flutter includes nested tests in each ancestor's testCount. A visible
  // skip counts as a completion, while hidden setup and teardown do not.
  void _countCompletion(int? group) {
    while (group != null) {
      final remaining = _remaining[group];
      if (remaining != null) _remaining[group] = remaining - 1;
      group = _groups[group]!.parent;
    }
  }

  void _fail(int id) {
    final path = _tests[id];
    if (path != null) {
      statuses[path] = 'failed';
    } else if (!bundled && _tests.containsKey(id)) {
      // The exact suite path was verified before this load operation.
      statuses[statuses.keys.single] = 'failed';
    } else {
      error = 'Flutter failure outside a selected test group';
    }
  }

  RunReport finish(File file, int exitCode) {
    for (final id in _open.keys) {
      final path = _tests[id];
      if (path == null) {
        error ??= 'Unfinished Flutter operation';
      } else if (statuses[path] != 'failed') {
        statuses[path] = 'unfinished';
      }
    }
    var unmatchedTotal = false;
    for (final entry in _remaining.entries) {
      if (entry.value == 0) continue;
      final path = _groups[entry.key]!.path;
      if (path == null) {
        unmatchedTotal = true;
      } else if (statuses[path] != 'failed') {
        statuses[path] = 'unfinished';
      }
    }
    if (unmatchedTotal &&
        statuses.values.every((s) => s == 'passed' || s == 'skipped')) {
      error ??= 'Flutter test count differs from completed tests';
    }
    final failed = statuses.containsValue('failed');
    if (!_done || _success == null || exitCode < 0) {
      error ??= 'Incomplete Flutter event stream';
    } else if (_success != (exitCode == 0) || _success == failed) {
      error ??= 'Flutter exit code and test results disagree';
    }
    if (!bundled) {
      final path = statuses.keys.single;
      final status = statuses[path];
      final known = status == 'passed' || status == 'skipped';
      if (!failed && (error != null || !known)) {
        statuses[path] = 'unknown';
      }
    }
    return RunReport(
      bundled: bundled,
      file: file,
      done: _done,
      statuses: statuses,
      exitCode: exitCode,
      error: error,
    );
  }
}
