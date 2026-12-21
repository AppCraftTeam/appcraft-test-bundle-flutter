import 'dart:convert';
import 'dart:io';

import 'project.dart';

String events(List<Json> entries, {int starts = 1}) => [
  for (var i = 0; i < starts; ++i)
    {'type': 'start', 'protocolVersion': '0.1.1'},
  ...entries,
].map(jsonEncode).join('\n');

Json suite([String path = 'test/generated.dart']) => {
  'type': 'suite',
  'suite': {'id': 0, 'path': File(path).absolute.path, 'platform': 'vm'},
};

Json groupEvent(int id, String path, {int? parent = 1, int? count}) => {
  'type': 'group',
  'group': {
    'id': id,
    'name': path,
    'parentID': parent,
    'suiteID': 0,
    'testCount': ?count,
  },
};

Json get rootGroup => groupEvent(1, '', parent: null);

Json start(int id, List<int> groups) => {
  'type': 'testStart',
  'test': {'id': id, 'name': 'case $id', 'groupIDs': groups, 'suiteID': 0},
};

Json finish(
  int id, {
  bool skip = false,
  bool hidden = false,
  bool fail = false,
}) => {
  'type': 'testDone',
  'testID': id,
  'result': fail ? 'failure' : 'success',
  'hidden': hidden,
  'skipped': skip,
};

Json error(int id) => {'type': 'error', 'testID': id, 'error': 'failure'};
Json done({bool success = true}) => {'type': 'done', 'success': success};

String separate(String path, {bool failed = false}) => events([
  suite(path),
  rootGroup,
  start(2, [1]),
  if (failed) error(2),
  finish(2, fail: failed),
  done(success: !failed),
]);

/// A script receives the real Flutter arguments and emits one response per call.
/// Missing event data simulates a process that never wrote its report.
String fakeFlutter(Project project, List<(int, String?)> responses) {
  for (final (index, response) in responses.indexed) {
    project.write('code-${index + 1}', '${response.$1}');
    if (response.$2 case final String data) {
      project.write(
        'data-${index + 1}',
        data.replaceAll(Directory.current.path, project.root.path),
      );
    }
  }
  project.write('flutter', r'''#!/bin/sh
set -eu
echo "$*" >> calls
n=$(wc -l < calls | tr -d ' ')
coverage=0
path=coverage/lcov.info
while test "$#" -gt 0; do
  arg=$1
  shift
  case "$arg" in
    *.dart) target=$arg ;;
    *json:*) report=${arg#*json:} ;;
    --coverage) coverage=1 ;;
    --coverage-path) path=$1; shift ;;
  esac
done
if test "$coverage" = 1; then
  mkdir -p coverage
  echo "attempt $n" > "$path"
fi
if test -f "data-$n"; then
  sed "s|test/generated.dart|$target|g" "data-$n" > "$report"
fi
exit "$(cat "code-$n")"
''');
  final path = project.file('flutter').path;
  Process.runSync('chmod', ['+x', path]);
  return path;
}
