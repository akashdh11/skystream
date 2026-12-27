import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/trial.dart';
import 'support/two_windows.dart';

/// The app's window and the player's, on a machine with a screen.
void main() {
  // The app's window comes up with its first frame, so this app draws, and its
  // frames come as they do outside a test.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  runApp(const ColoredBox(color: Color(0xff2f6f4f)));
  testAll('two windows', twoWindows, newAppPlayer);
}
