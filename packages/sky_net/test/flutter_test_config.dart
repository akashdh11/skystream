import 'dart:async';
import 'dart:io' show IOOverrides;

import 'package:sky_test/loopback.dart' show LoopbackOnly;

/// What `flutter test` runs around every test file of the package: no plain
/// socket leaves this machine, those of the DNS service's own connections
/// neither (plan 6B, Task 6B-5b). A test may still put its own in the place.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  IOOverrides.global = LoopbackOnly();
  await testMain();
}
