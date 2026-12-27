import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;

/// Every store test opens more than one `AppDatabase` (a second, logged one,
/// or a reopened file), which drift warns about in every run's output.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  await testMain();
}
