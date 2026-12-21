import 'dart:async';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await runZoned(testMain, zoneValues: {#catalogTitle: 'Catalog'});
}
