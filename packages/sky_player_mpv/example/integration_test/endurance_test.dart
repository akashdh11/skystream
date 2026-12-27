import 'package:integration_test/integration_test.dart';

import 'support/endurance.dart';
import 'support/trial.dart';

/// Whether a long evening uses something up, with this machine's window.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('endurance', endurance, newAppPlayer);
}
