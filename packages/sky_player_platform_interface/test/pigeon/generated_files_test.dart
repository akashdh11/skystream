import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the generated files are what the schema makes', () {
    final folder = Directory.systemTemp.createTempSync('sky_player_pigeon');
    addTearDown(() => folder.deleteSync(recursive: true));
    void dart(List<String> arguments) {
      final result = Process.runSync('dart', arguments);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    }

    // The schema names its outputs from this package's folder.
    const inDart = 'lib/src/pigeon/messages.g.dart';
    final here = '${folder.path}/sky_player_platform_interface';
    dart([
      'run',
      'pigeon',
      '--input=pigeons/messages.dart',
      '--base_path=$here',
    ]);
    dart(['format', '$here/$inDart']);
    for (final path in [
      inDart,
      '../sky_player_android/android/src/main/kotlin/dev/akash/skyplayer/pigeon/Messages.g.kt',
      '../sky_player_darwin/darwin/sky_player_darwin/Sources/sky_player_darwin/pigeon/Messages.g.swift',
    ]) {
      expect(
        File('$here/$path').readAsStringSync() == File(path).readAsStringSync(),
        isTrue,
        reason: '$path is old. The README says how to write it again.',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
