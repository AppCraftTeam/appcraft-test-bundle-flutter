import 'dart:io';

/// Rejects links at every step before entering or creating a directory.
Directory checkedDirectory(
  Directory root,
  String path, {
  bool create = false,
}) {
  var current = root;
  for (final part in path.split('/')) {
    if (part.isEmpty || part == '.' || part == '..') {
      throw FormatException('Invalid directory: $path');
    }
    current = Directory('${current.path}/$part');
    if (create && _type(current) == .notFound) current.createSync();
    if (_type(current) != .directory) {
      throw FormatException('Expected a directory without links: $path');
    }
    _checkBounds(root, current);
  }
  return current;
}

/// Checks an existing file or the destination of a new output file.
File checkedFile(Directory root, String path) {
  final index = path.lastIndexOf('/');
  if (index >= 0) checkedDirectory(root, path.substring(0, index));
  final file = File('${root.path}/$path');
  final type = _type(file);
  if (type != .notFound) {
    if (type != .file) {
      throw FormatException('Expected a regular file without links: $path');
    }
    _checkBounds(root, file);
  }
  return file;
}

FileSystemEntityType _type(FileSystemEntity entity) =>
    FileSystemEntity.typeSync(entity.path, followLinks: false);

void _checkBounds(Directory root, FileSystemEntity entity) {
  final resolved = entity.resolveSymbolicLinksSync();
  if (!resolved.startsWith(root.uri.toFilePath())) {
    throw FormatException('Path outside the package: ${entity.path}');
  }
}

/// Creates a unique package-relative directory and cleans it up on all exits.
Future<T> withWorkspace<T>(
  Directory root,
  String parent,
  Future<T> Function(String path) action,
) async {
  final base = checkedDirectory(root, parent);
  final temporary = base.createTempSync('bundle-');
  final name = temporary.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
  final path = '$parent/$name';
  try {
    return await action(path);
  } finally {
    checkedDirectory(root, path).deleteSync(recursive: true);
  }
}

/// Checks the same config and package boundaries that Flutter will visit.
/// The generated entry point inherits everything from test/ upwards.
bool hasNestedConfig(Directory root, String path) {
  var directory = path.substring(0, path.lastIndexOf('/'));
  while (directory.isNotEmpty) {
    final config = checkedFile(root, '$directory/flutter_test_config.dart');
    if (config.existsSync() ||
        checkedFile(root, '$directory/pubspec.yaml').existsSync()) {
      return directory != 'test';
    }
    if (directory == 'test') break;
    directory = directory.substring(0, directory.lastIndexOf('/'));
  }
  checkedFile(root, 'flutter_test_config.dart');
  checkedFile(root, 'pubspec.yaml');
  return false;
}
