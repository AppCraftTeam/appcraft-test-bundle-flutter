import 'dart:io';

import '../discovery/paths.dart';
import 'annotations.dart';
import 'scanner.dart';

/// Group arguments for a test file or the reason to run it separately.
final class FilePlan {
  const FilePlan(
    this.path, {
    this.reason,
    this.detail,
    this.arguments = const {},
  });

  final String path;
  final String? reason;
  final String? detail;

  /// Named group parameters mapped to validated Dart expressions.
  final Map<String, String> arguments;

  /// The bundle checks whether Flutter honors the skip without loading the file.
  bool get usesSkipMarker => arguments.containsKey('skip');
}

/// Plans a file conservatively, without dropping unsupported sources.
FilePlan planFile(Directory root, String path) {
  if (hasNestedConfig(root, path)) {
    return FilePlan(path, reason: 'incompatibleConfig');
  }

  final List<String> tokens;
  try {
    final source = checkedFile(root, path).readAsStringSync();
    tokens = SourceScanner(source).scan();
  } on FormatException {
    return FilePlan(path, reason: 'incompatibleMain');
  }
  if (!_hasMain(tokens)) {
    return FilePlan(path, reason: 'incompatibleMain');
  }
  for (var i = 0; i + 1 < tokens.length; i++) {
    if (tokens[i] == 'goldenFileComparator' && tokens[i + 1] == '=') {
      return FilePlan(path, reason: 'incompatibleConfig');
    }
  }
  try {
    return FilePlan(
      path,
      arguments: LibraryAnnotations(tokens).groupArguments(),
    );
  } on FormatException {
    return FilePlan(path, reason: 'incompatibleAnnotation');
  }
}

bool _hasMain(List<String> tokens) {
  final ends = <String>[];
  var found = false;
  final synchronous = <String>{};
  String? delegate;
  const brackets = {
    '(': ')',
    '{': '}',
    '[': ']',
  };
  for (final (index, token) in tokens.indexed) {
    if (brackets[token] case final end?) {
      ends.add(end);
    } else if (brackets.containsValue(token)) {
      if (ends.isEmpty || ends.removeLast() != token) return false;
    } else if (ends.isEmpty && index + 3 < tokens.length) {
      final before = index == 0 ? null : tokens[index - 1];
      if (tokens[index + 1] != '(' || tokens[index + 2] != ')') continue;
      final body = tokens[index + 3];
      if (token != 'main') {
        if (before == 'void' && body == '{') synchronous.add(token);
        continue;
      }
      if (before != null &&
          before != 'void' &&
          before != '}' &&
          before != ';') {
        continue;
      }
      if (found) return false;
      found = true;
      if (body == '{') continue;

      // A forwarded Future would let the group close before registration.
      // Accept only a direct call to a local synchronous void declaration.
      if (tokens.skip(index + 3).take(6).toList() case [
        '=',
        '>',
        final name,
        '(',
        ')',
        ';',
      ]) {
        delegate = name;
      } else {
        return false;
      }
    }
  }
  return found &&
      ends.isEmpty &&
      (delegate == null || synchronous.contains(delegate));
}
