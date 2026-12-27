import 'package:flutter_test/flutter_test.dart';

import '../integration_test/support/lists.dart';
import '../integration_test/support/trial.dart';
import 'real_player.dart';

/// The same as `integration_test/lists_test.dart`, without a window and
/// without sound: for a Mac, and with the test server on it.
void main() {
  group('on a real mpv', skip: skipWithoutLibmpv, () {
    testAll('lists', lists, newRealPlayer, hasScreen: false);
  });
}
