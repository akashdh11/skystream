import 'package:flutter_test/flutter_test.dart';

import '../integration_test/support/window.dart';
import '../integration_test/support/trial.dart';
import 'real_player.dart';

/// What of `integration_test/window_test.dart` needs no window: for a Mac, and
/// with the test server on it.
void main() {
  group('on a real mpv', skip: skipWithoutLibmpv, () {
    testAll('window', windows, newRealPlayer, hasScreen: false);
  });
}
