import 'package:integration_test/integration_test.dart';

import 'support/acceptance.dart';
import 'support/trial.dart';

/// What every engine has to pass, with this machine's window and sound.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('acceptance', acceptance, newAppPlayer);
}
