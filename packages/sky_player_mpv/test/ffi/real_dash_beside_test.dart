import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';

import 'real_mpv.dart';

// FFmpeg's reader for DASH takes the XML library down for the whole process
// behind each list it has read. Ours doesn't
// (tool/patches/ffmpeg-dash-xml-cleanup.patch).
void main() {
  test(
    'DASH lists that are read side by side end nothing',
    skip: skipWithoutLibmpv,
    () async {
      final folder = await Directory.systemTemp.createTemp('sky_beside');
      addTearDown(() => folder.delete(recursive: true));
      final list = File('${folder.path}/nothing.mpd');
      // It is read to its end, and there is nothing in it to play.
      await list.writeAsString('''
<?xml version="1.0" encoding="UTF-8"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static"
    mediaPresentationDuration="PT10S" minBufferTime="PT2S"
    profiles="urn:mpeg:dash:profile:isoff-live:2011">
  <Period id="0"><AdaptationSet contentType="video"/></Period>
</MPD>
''');

      final clock = Stopwatch()..start();
      Future<int> reads() async {
        final client = await startMpv();
        final ends = StreamIterator(
          client.events.where((e) => e is MpvEndFile),
        );
        var count = 0;
        while (clock.elapsed < const Duration(seconds: 8)) {
          await client.command(['loadfile', list.path]);
          expect(await ends.moveNext(), isTrue);
          count++;
        }
        await ends.cancel();
        return count;
      }

      final counts = await Future.wait([for (var i = 0; i < 8; i++) reads()]);
      expect(counts, everyElement(greaterThan(20)));
    },
  );
}
