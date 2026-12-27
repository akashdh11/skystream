import 'package:integration_test/integration_test.dart';

import 'support/lists.dart';
import 'support/trial.dart';

/// What our own library does with a playlist, on this machine.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('lists', lists, newAppPlayer);
}
