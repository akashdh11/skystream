import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/src/path_case.dart';

void main() {
  test('Android, Windows and macOS take "On" and "on" for one file, Linux and '
      'iOS do not', () {
    for (final system in ['android', 'windows', 'macos']) {
      expect(pathsIgnoreCase(system), isTrue, reason: system);
    }
    for (final system in ['linux', 'ios']) {
      expect(pathsIgnoreCase(system), isFalse, reason: system);
    }
  });

  test('without a system it answers for the one it runs on', () {
    expect(pathsIgnoreCase(), pathsIgnoreCase(Platform.operatingSystem));
  });
}
