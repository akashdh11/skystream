import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

void main() {
  group('on a real mpv, a film', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_length');
      await makeFilms(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// Parts of two seconds from [folder] for so many [seconds].
    String list(String folder, int seconds) => [
      '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2',
      '#EXT-X-PLAYLIST-TYPE:VOD\n#EXT-X-MEDIA-SEQUENCE:0',
      for (var i = 0; i < seconds ~/ 2; i++) '#EXTINF:2.0,\n$folder/$i.ts',
      '#EXT-X-ENDLIST\n',
    ].join('\n');

    // Some services put the subtitles of a whole film into one part, and say that
    // it lasts 99,999 seconds. libVLC took that for the length of the film.
    test(
      'over HLS is as long as its picture, whatever its subtitles say',
      () async {
        final it = await evening(films);
        it.server.writes.addAll({
          '/film.m3u8': () =>
              '#EXTM3U\n'
              '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Sound",'
              'LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,URI="sound.m3u8"\n'
              '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="Text",'
              'LANGUAGE="en",URI="text.m3u8"\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=500000,AUDIO="a",SUBTITLES="s",'
              'CODECS="avc1.42c00b,mp4a.40.2"\npicture.m3u8\n',
          '/picture.m3u8': () => list('picture', 60),
          '/sound.m3u8': () => list('sound', 90),
          '/text.m3u8': () =>
              '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:99999\n'
              '#EXT-X-PLAYLIST-TYPE:VOD\n#EXTINF:99999,\ntext.vtt\n'
              '#EXT-X-ENDLIST\n',
          '/text.vtt': () =>
              'WEBVTT\n\n00:00:01.000 --> 00:00:50.000\nA line\n\n'
              '00:01:20.000 --> 00:01:25.000\nA line behind the end\n',
        });
        final lengths = <int>{};
        it.engine.snapshots.listen((now) {
          if (now.duration > Duration.zero) lengths.add(now.duration.inSeconds);
        });

        await it.open('/film.m3u8');
        await it.until('it plays', () => it.position > 1);
        final text = it.engine.tracks.firstWhere(
          (it) => it.ref.type == TrackType.text,
        );
        await it.engine.selectTrack(text.ref);
        await it.until('it has asked for the subtitles', () {
          return it.server.asked.contains('/text.vtt');
        });
        await it.until('it plays on', () => it.position > 4);
        expect(it.engine.current.duration, const Duration(seconds: 60));

        // From here on mpv holds sound that lies behind the film's end.
        await it.engine.seekTo(const Duration(seconds: 54));
        await it.until('it plays there', () => it.position > 56);
        expect(it.engine.current.duration, const Duration(seconds: 60));
        expect(lengths, {60}, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
      },
    );

    // FFmpeg writes the time at which an MKV ends where its length belongs.
    test(
      'whose clock does not begin at zero is only as long as it is',
      () async {
        await makeWithFfmpeg(films.path, [
          ...['-i', 'film.mp4', '-c', 'copy', '-output_ts_offset', '1000'],
          'later.mkv',
        ]);
        final it = await evening(films);
        await it.open('/later.mkv');
        await it.until('it plays', () => it.position > 1);
        expect(it.position, lessThan(10));
        expect(it.engine.current.duration.inSeconds, closeTo(120, 1));
        await it.engine.seekTo(const Duration(seconds: 110));
        await it.until('it plays there', () => it.position > 111);
        await it.until(
          'it ends',
          () => it.engine.current.state == PlaybackState.ended,
          atMost: 20,
        );
        expect(it.engine.current.duration.inSeconds, closeTo(120, 1));
        expect(it.told, isEmpty, reason: '$it');
      },
    );
  });
}
