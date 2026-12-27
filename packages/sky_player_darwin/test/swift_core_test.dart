import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the Swift core passes its own tests',
    () async {
      final run = await Process.run(
        'swift',
        ['test'],
        workingDirectory: 'darwin/sky_player_darwin',
        environment: {'SKY_PLAYER_CORE_ONLY': '1'},
      );
      expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
    },
    // The first run compiles the core.
    timeout: const Timeout(Duration(minutes: 10)),
    skip: Platform.isMacOS ? null : 'Swift needs a Mac',
  );
}
