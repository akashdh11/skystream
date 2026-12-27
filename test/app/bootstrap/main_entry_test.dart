// Task 1G-14: lib/main.dart is the app's entry and nothing more. Start-up lives
// in `bootstrap()`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('main.dart is the entry, and nothing more', () {
    final lines = File('lib/main.dart')
        .readAsLinesSync()
        .where((l) => l.trim().isNotEmpty && !l.trim().startsWith('//'))
        .toList();
    expect(lines, [
      "import 'package:skystream/app/bootstrap/bootstrap.dart';",
      'void main() => bootstrap();',
    ]);
  });
}
