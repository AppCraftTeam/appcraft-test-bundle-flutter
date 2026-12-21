import 'dart:io';

/// Parameters of a single run in a Flutter package.
final class RunOptions {
  const RunOptions({
    required this.root,
    this.directory = 'test',
    this.coverage = false,
    this.reporter,
  });

  final Directory root;
  final String directory;
  final bool coverage;
  final String? reporter;

  factory RunOptions.parse(List<String> args, {Directory? root}) {
    if (args.isEmpty || args.first != 'run') {
      throw const FormatException(
        'Usage: dart run appcraft_test_bundle_flutter run [test/directory] '
        '[--coverage] [--reporter failures-only]',
      );
    }
    String? directory;
    String? reporter;
    var coverage = false;
    for (var i = 1; i < args.length; i++) {
      final arg = args[i];
      if (arg == '--coverage' && !coverage) {
        coverage = true;
      } else if (arg == '--reporter' && reporter == null) {
        if (++i == args.length || args[i] != 'failures-only') {
          throw const FormatException('Expected --reporter failures-only.');
        }
        reporter = args[i];
      } else if (directory == null && !arg.startsWith('-')) {
        final path = arg.replaceAll(Platform.pathSeparator, '/');
        final parts = path.split('/').where((part) => part != '.').toList();
        if (parts.lastOrNull == '') parts.removeLast();
        if (parts.isEmpty ||
            parts.first != 'test' ||
            parts.contains('..') ||
            parts.contains('') ||
            path.contains('\x00')) {
          throw FormatException('Expected a directory under test/: $arg');
        }
        directory = parts.join('/');
      } else {
        throw FormatException('Unexpected argument: $arg');
      }
    }
    return RunOptions(
      root: Directory((root ?? Directory.current).resolveSymbolicLinksSync()),
      directory: directory ?? 'test',
      coverage: coverage,
      reporter: reporter,
    );
  }
}
