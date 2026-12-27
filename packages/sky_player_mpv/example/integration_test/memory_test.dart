import 'package:integration_test/integration_test.dart';

import 'support/memory.dart';
import 'support/trial.dart';

/// What is left of a player once it is gone, with this machine's window.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('memory', memory, newAppPlayer);
}
