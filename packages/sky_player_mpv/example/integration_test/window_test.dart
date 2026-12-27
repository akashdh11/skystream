import 'package:integration_test/integration_test.dart';

import 'support/trial.dart';
import 'support/window.dart';

/// The player's window, on a machine with a screen.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('window', windows, newAppPlayer);
}
