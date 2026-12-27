// The ways in which a film may be packed: what plays, and on which route.
//
// Make the films first, from the origin's prog.mp4, then serve them from the
// repository's root:
//   bash packages/sky_player_darwin/tool/acceptance/formats.sh
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/formats_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
//
// Each prints one line "FORMATS …" with what played it.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);

const _films = [
  'formats/h264_aac.mov',
  'formats/h264_aac.flv',
  'formats/h264_ac3.ts',
  'formats/h264_mp3.avi',
  'formats/hevc_hev1.mp4',
  'formats/hevc_main10.mkv',
  'formats/vp9_opus.webm',
  'formats/vp8_opus.webm',
  'formats/av1_opus.mkv',
  'formats/xvid_mp3.avi',
  'formats/mpeg2_mp2.mpg',
  'formats/wmv2_wma.wmv',
  // H.264 with ten bits, as anime often has it.
  'accept/hi10p.mkv',
  'accept/hlg.mp4',
  'accept/samples/Test-Jellyfin-1080p-HEVC-HDR10-5M.mp4',
  'accept/samples/Test-Jellyfin-1080p-AV1-HDR10-5M.mp4',
  'accept/samples/Test-Jellyfin-1080p-DV-P5.mp4',
  'accept/samples/Test-Jellyfin-1080p-DV-P8.1.mp4',
  'accept/samples/Test-Jellyfin-1080p-DV-P8.4.mp4',
];

void main() {
  startDeviceTests();

  for (final path in _films) {
    testWidgets('$path plays, and seeks', (tester) async {
      final origin = await Origin.start('formats');
      final rig = Rig();
      await rig.show(tester);
      final waiting = Stopwatch()..start();
      await rig.open(origin.film(path));
      await rig.playsOn();
      final started = waiting.elapsedMilliseconds;
      expect(rig.now.videoWidth, greaterThan(0));
      await rig.engine.seekTo(_second * 12);
      await rig.playsOn();
      expect(rig.place, closeToTime(_second * 13.5, _second * 2));
      final stats = await rig.engine.stats();
      debugPrint(
        'FORMATS $path: ${rig.now.route}, ${stats.videoDecoder}, '
        '${rig.now.videoWidth} x ${rig.now.videoHeight}, $started ms, '
        '${rig.failures.map((it) => '${it.kind.name}: ${it.message}')}',
      );
      expect(rig.failures.where((it) => !it.recoverable), isEmpty);
      if (Platform.isMacOS) expect(rig.now.route, isNot('aether.software'));
    });
  }
}
