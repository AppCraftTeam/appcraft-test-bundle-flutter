import 'dart:io';

import '../cli/options.dart';
import 'paths.dart';

/// The original selection, captured before generating any test files.
final class Selection {
  Selection({
    required List<String> paths,
    required Map<String, String?> exclusions,
  }) : paths = List.unmodifiable(paths),
       exclusions = Map.unmodifiable(exclusions);

  /// Sorted paths relative to the package root.
  final List<String> paths;

  /// Selected files that must run separately, with optional explanations.
  final Map<String, String?> exclusions;
}

/// Records the exact set of test files before creating any temporary files.
Selection discoverTests(RunOptions options) {
  final root = options.root;
  final directory = checkedDirectory(root, options.directory);
  final entries = directory.listSync(
    recursive: true,
    followLinks: false,
  );
  final paths = <String>{};
  for (final file in entries.whereType<File>()) {
    if (file.path.endsWith('_test.dart')) {
      final path = file.path.substring(root.uri.toFilePath().length);
      final relative = path.replaceAll(Platform.pathSeparator, '/');
      hasNestedConfig(root, relative);
      paths.add(relative);
    }
  }

  final exclusions = <String, String?>{};
  final list = checkedFile(root, 'test/bundle_exclude.txt');
  if (list.existsSync()) {
    for (final line in list.readAsLinesSync()) {
      final hash = line.indexOf('#');
      final path = (hash < 0 ? line : line.substring(0, hash)).trim();
      if (!paths.contains(path)) continue;
      final detail = hash < 0 ? '' : line.substring(hash + 1).trim();
      exclusions[path] = detail.isEmpty ? null : detail;
    }
  }

  return Selection(
    paths: paths.toList()..sort(),
    exclusions: exclusions,
  );
}
