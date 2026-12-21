import 'events.dart';

/// A file's participation in a bundled or separate run.
final class Attempt {
  const Attempt({
    required this.status,
    this.reason,
    this.detail,
    this.exitCode,
  });

  final String status;
  final String? reason;
  final String? detail;
  final int? exitCode;
}

/// Final outcome and all attempts for one selected file.
final class FileResult {
  const FileResult({
    required this.path,
    required this.bundle,
    this.separate,
    required this.result,
  });

  final String path;
  final Attempt bundle;
  final Attempt? separate;
  final String result;
}

/// Outcomes for the entire selection, in path order.
final class Summary {
  const Summary({
    required this.directory,
    required this.bundle,
    required this.files,
    required this.exitCode,
  });

  final String directory;
  final RunReport? bundle;
  final List<FileResult> files;
  final int exitCode;
}

extension on Attempt {
  Map<String, Object?> toJson({required bool separate}) => {
    'status': status,
    'reason': reason,
    if (detail != null) 'detail': detail,
    if (separate) 'exitCode': exitCode,
  };
}

/// The versioned representation written to report.json.
extension SummaryJson on Summary {
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'directory': directory,
    'bundle': bundle == null
        ? null
        : {
            'exitCode': bundle!.exitCode,
            'error': bundle!.error,
          },
    'files': [
      for (final file in files)
        {
          'path': file.path,
          'bundle': file.bundle.toJson(separate: false),
          'separate': file.separate?.toJson(separate: true),
          'result': file.result,
        },
    ],
    'exitCode': exitCode,
  };
}
