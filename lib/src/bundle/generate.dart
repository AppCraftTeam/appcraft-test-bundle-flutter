import 'dart:convert';
import 'dart:io';

import 'plan.dart';

/// Writes a single test entry point one directory below test/.
void generateBundle(File target, List<FilePlan> files) {
  final source = StringBuffer('''
import 'package:flutter/painting.dart' show imageCache;
import 'package:flutter_test/flutter_test.dart' as flutter;
import 'package:test_api/scaffolding.dart' as api;
''');
  for (final (index, file) in files.indexed) {
    if (file.usesSkipMarker) continue;
    final uri = Uri(
      pathSegments: [
        '..',
        ...file.path.split('/').skip(1),
      ],
    );
    source.writeln('import ${_literal(uri.toString())} as file$index;');
  }

  final base = target.parent.uri.toString();
  source.writeln('''
flutter.GoldenFileComparator? comparatorFor(Uri original) {
  final current = flutter.goldenFileComparator;
  if (current is flutter.LocalFileComparator &&
      current.basedir == Uri.parse(${_literal(base)})) {
    // A project subclass may resolve keys relative to this temporary file.
    // Only the stock implementation can be recreated for the original URI.
    if (current.runtimeType != flutter.LocalFileComparator) return null;
    return flutter.LocalFileComparator(original);
  }
  return current;
}

void clearImages() {
  flutter.TestWidgetsFlutterBinding.ensureInitialized();
  imageCache
    ..clear()
    ..clearLiveImages();
}

void register(Uri original, Function declare) {
  final initial = flutter.goldenFileComparator;
  final comparator = comparatorFor(original);
  // No registration leaves this file eligible for an isolated run.
  if (comparator == null) return;
  clearImages();
  late flutter.GoldenFileComparator previous;
  api.setUpAll(() {
    previous = flutter.goldenFileComparator;
    final active =
        identical(previous, initial) ? comparator : comparatorFor(original);
    if (active == null) {
      throw StateError('Golden comparator requires the original test file');
    }
    flutter.goldenFileComparator = active;
    clearImages();
  });
  api.tearDownAll(() {
    flutter.goldenFileComparator = previous;
  });
  flutter.goldenFileComparator = comparator;
  try {
    final Object? result = Function.apply(declare, const []);
    if (result is Future) {
      throw StateError('Asynchronous test registration must run separately');
    }
    if (!identical(comparator, flutter.goldenFileComparator)) {
      throw StateError('Golden comparator changed during test registration');
    }
  } finally {
    flutter.goldenFileComparator = initial;
  }
}

void main() {
''');
  for (final (index, file) in files.indexed) {
    final root = target.parent.parent.parent;
    final test = root.uri.resolveUri(Uri.file(file.path));
    final args = file.arguments.entries
        .map((entry) => ', ${entry.key}: ${entry.value}')
        .join();
    // If run_skipped executes the marker, the runner must run the source file.
    final registration = file.usesSkipMarker
        ? "api.test('check library skip', () {});"
        : 'register(Uri.parse(${_literal(test.toString())}), file$index.main);';
    source.writeln('''
  api.group(${_literal(file.path)}, () {
    $registration
  }$args);
''');
  }
  source.writeln('}');
  target.writeAsStringSync(source.toString());
}

// JSON string escapes are also valid in Dart, except for interpolation.
String _literal(String value) => jsonEncode(value).replaceAll(r'$', r'\$');
