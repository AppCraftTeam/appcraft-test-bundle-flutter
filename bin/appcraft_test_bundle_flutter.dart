import 'dart:io';

import 'package:appcraft_test_bundle_flutter/src/cli/run.dart';

/// Runs Flutter tests in the current package.
Future<void> main(List<String> arguments) async {
  exitCode = await run(arguments);
}
