import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';

void main() {
  // The tables' `system` column holds these texts (extension_tables.dart:3-8);
  // the extension code writes them from ExtensionSystem.name.
  test('each system name is one of the texts the extension tables hold', () {
    final source = File('lib/src/db/tables/extension_tables.dart')
        .readAsStringSync();
    for (final system in ExtensionSystem.values) {
      expect(source, contains('`${system.name}`'), reason: system.name);
    }
  });
}
