# appcraft_test_bundle_flutter

Compile compatible Flutter tests together and get a result for each source
file. If a file fails in the shared process or has no confirmed result, the CLI
runs it once in its own Flutter process. The JSON report keeps both attempts.

## Install

Use a Flutter SDK with Dart 3.11.3 or later in the Dart 3 series. Put both
`dart` and `flutter` on your PATH. Add the CLI to the Flutter package that
owns the tests, alongside `flutter_test`.

For version 0.1.0 from pub.dev, use the following `pubspec.yaml` entries.

```yaml
dev_dependencies:
  flutter_test:
    sdk: flutter
  appcraft_test_bundle_flutter: 0.1.0
```

To test a release candidate from Git before publication, pin the dependency
to an existing tag. Replace the illustrative `0.1.0-rc.1` with the tag you
want to verify.

```yaml
dev_dependencies:
  flutter_test:
    sdk: flutter
  appcraft_test_bundle_flutter:
    git:
      url: https://github.com/AppCraftTeam/appcraft-test-bundle-flutter.git
      ref: 0.1.0-rc.1
```

Run `flutter pub get` after updating dependencies. To try the CLI from a
checkout, run that command in [example](example/), which already references
the local package.

## Run

From the Flutter package root, use the same commands locally and in CI.

```sh
# All tests
dart run appcraft_test_bundle_flutter run

# One subtree
dart run appcraft_test_bundle_flutter run test/presentation/catalog

# Collect coverage and show only failures plus the summary
dart run appcraft_test_bundle_flutter run --coverage --reporter failures-only
```

Both flags work independently and together with either selection.

- `--coverage` collects coverage from the shared process. A nonempty LCOV
  file replaces `coverage/lcov.info` before any separate runs. Those runs
  never add to or overwrite the shared coverage. If there is no shared run
  or Flutter produces no coverage, the CLI reports this and leaves any
  previous LCOV file untouched.
- `--reporter failures-only` applies to every process. It keeps the console
  short and preserves the full JSON summary. By default Flutter chooses
  its console reporter.

## File selection and isolation

The default directory is `test/`. You can supply one relative directory
inside it. The CLI records every regular `*_test.dart` file recursively,
including files under `test/helpers/`, in sorted order before generating
any source. It skips symbolic links during traversal. An explicit path
through a link, an absolute path, a path outside `test/`, a missing directory
or a file argument is an error.

A file with `?` in its path can be imported in a bundle. If it needs a
separate run, Flutter could interpret the path as a test filter. The CLI
reports `unknown` with a null process exit code and exits with code 1
without launching that ambiguous target. Rename the file to run it separately.

Files in the shared process register tests in separate groups. The CLI
transfers supported literal forms of `@Tags`, `@Timeout`, `@Skip` and
`@TestOn`. It keeps the common `flutter_test_config.dart`, preserves custom
golden comparators and resolves default golden paths relative to each test
file. A custom comparator that depends on the temporary bundle directory
requires a separate process. The CLI clears the Flutter image cache and live
images before registering and running each group. By default, a library
marked with `@Skip` reports a skip without invoking its `main`. If
`run_skipped: true` in `dart_test.yaml` overrides that skip, the CLI records
the bundled result as `unknown` and runs the original file separately.

Files with a different nested configuration, an unsupported annotation or
an entry point that cannot be grouped safely run separately. To isolate
other files, for example tests that change global state, list them in
`test/bundle_exclude.txt`.

```text
# Paths are relative to the package root.
test/domain/locale_test.dart # isolated locale check
```

Use one path per line with `/` separators. Blank lines and comments are
ignored. The first `#` starts an optional explanation. Only selected files
are affected. An excluded file still runs once, even if every selected
file is excluded.

## Results and exit codes

The console reports counts of selected files, separate runs and final
outcomes. For each valid selection, including an empty one, the CLI writes
a UTF-8 summary to `.dart_tool/appcraft_test_bundle_flutter/report.json`.
Read it after each invocation because the next run replaces it.

In this example the bundled attempt failed and the file passed separately.

```json
{
  "schemaVersion": 1,
  "directory": "test",
  "bundle": {"exitCode": 1, "error": null},
  "files": [
    {
      "path": "test/catalog_test.dart",
      "bundle": {"status": "failed", "reason": null},
      "separate": {"reason": "failed", "status": "passed", "exitCode": 0},
      "result": "passed"
    }
  ],
  "exitCode": 0
}
```

- The root `bundle` is `null` if no shared process was needed. Its `error`
  describes a failure affecting the entire run. A missing or corrupt event
  stream, a compilation error or inconsistent results trigger separate
  runs for the entire selection. The retry reason is `bundleError`.
- Each entry in `files` has a unique package-relative `path`. A bundled
  `passed` or `skipped` status normally completes the file. A `failed`,
  `unfinished`, `notStarted` or `unknown` status requires a separate run.
  A skip requires explicit evidence from Flutter. When Flutter reports a
  group test count, the CLI checks visible completions across nested groups,
  including skips. Missing completions trigger a retry. An incomplete
  separate result is `unknown`, and a confirmed load failure is `failed`.
- A file with status `notBundled` has a reason of `excluded`,
  `incompatibleMain`, `incompatibleAnnotation` or `incompatibleConfig`.
  An optional `detail` contains the explanation from the exclusion file.
- `separate` is `null` when no separate run was needed. Otherwise it records
  the reason, status and process exit code. This attempt determines the
  file's final `result`. An unavailable process exit code is `null`.

| CLI exit code | Meaning |
| --- | --- |
| `0` | All final results are `passed` or `skipped`, or the existing directory contained no tests. |
| `1` | At least one final result is `failed` or `unknown`, or the command could not complete. |

Invalid arguments, unsupported flags and file system errors are reported
on stderr. If selection or writing the summary fails, an existing report
may belong to an earlier run.
