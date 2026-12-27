// The app is plain Flutter, but this test reaches for a libmpv of its own.
// ignore_for_file: implementation_imports
@Timeout(Duration(minutes: 5))
library;

import 'package:flutter_test/flutter_test.dart';

import '../integration_test/support/rules.dart';
import '../integration_test/support/trial.dart';
import 'real_player.dart';

/// The same rules as `integration_test/rules_test.dart`, without a window and
/// without sound: for a Mac, and with the test server on it.
void main() {
  group('on a real mpv', skip: skipWithoutLibmpv, () {
    testAll('rules', rules, newRealPlayer);
  });
}
