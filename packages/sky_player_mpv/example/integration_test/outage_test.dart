import 'package:integration_test/integration_test.dart';

import 'support/outage.dart';
import 'support/trial.dart';

/// Servers and connections that fail, with this machine's window and sound.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('outage', outages, newAppPlayer);
}
