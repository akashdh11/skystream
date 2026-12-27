import 'package:integration_test/integration_test.dart';

import 'support/hosts.dart';
import 'support/trial.dart';

/// Films from servers of all kinds, with this machine's window and sound.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('hosts', hosts, newAppPlayer);
}
