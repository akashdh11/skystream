import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';

void main() {
  final lines = File('test/architecture/legacy_paths.txt')
      .readAsLinesSync()
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .toList();
  test(
    'every listed path exists: a task that deletes a file removes its line',
    () {
      final missing = lines.where((l) => !File(l).existsSync()).toList();
      expect(
        missing,
        isEmpty,
        reason: 'remove these lines: ${missing.join(', ')}',
      );
    },
  );
  test(
    'the list is sorted and has no duplicates',
    () => expect(
      lines,
      [
        ...{...lines},
      ]..sort(),
    ),
  );
  test('only v2 roots appear, never player, generated or new-only paths', () {
    for (final l in lines) {
      expect(
        l,
        matches(RegExp(r'^(lib|test|integration_test|test_driver)/.+\.dart$')),
        reason: l,
      );
      expect(CodeScope.isGenerated(l), isFalse, reason: l);
      expect(
        l,
        isNot(
          matches(
            RegExp(
              r'^(lib/app/|lib/common/|lib/features/player/|test/architecture/|'
              r'test/features/player/|test/tooling/|integration_test/perf/|'
              r'integration_test/player/)',
            ),
          ),
        ),
        reason: l,
      ); // test/platform/ holds the v2 test native_plugin_surface_test.dart
    }
  });
}
