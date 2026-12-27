import 'package:integration_test/integration_test.dart';

import 'support/rules.dart';
import 'support/trial.dart';

/// The port's rules with the player this machine has, its window and its sound.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('rules', rules, newAppPlayer);
}
