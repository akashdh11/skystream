import 'package:integration_test/integration_test.dart';

import 'support/films.dart';
import 'support/trial.dart';

/// Rarer kinds of films, with this machine's window and sound.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testAll('films', films, newAppPlayer);
}
