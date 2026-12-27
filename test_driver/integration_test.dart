import 'package:integration_test/integration_test_driver.dart';

/// Longer than any set of rows: `tool/qoe/run.sh` stops a run that hangs.
Future<void> main() => integrationDriver(timeout: const Duration(hours: 2));
