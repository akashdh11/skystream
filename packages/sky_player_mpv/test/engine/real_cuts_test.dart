import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

void main() {
  group(
    'on a real mpv, a film with advertisements',
    skip: skipWithoutFilms,
    () {
      late Directory films;

      setUpAll(() async {
        films = await Directory.systemTemp.createTemp('sky_cuts');
        await Future.wait([
          for (final (name, seconds, rate, channels, size, clock) in [
            ('film', 60, 48000, 2, '320x180', 0),
            ('same', 16, 48000, 2, '320x180', 0),
            ('rate', 8, 44100, 2, '160x90', 0),
            ('mono', 8, 48000, 1, '160x90', 0),
            ('ahead', 10, 48000, 2, '320x180', 100),
          ])
            () async {
              await Directory(p.join(films.path, name)).create();
              await makeWithFfmpeg(films.path, [
                ...['-f', 'lavfi', '-i', 'testsrc2=size=$size:rate=25'],
                ...[
                  '-f',
                  'lavfi',
                  '-i',
                  'sine=frequency=440:sample_rate=$rate',
                ],
                ...[
                  '-t',
                  '$seconds',
                  '-c:v',
                  'libx264',
                  '-preset',
                  'ultrafast',
                ],
                ...['-pix_fmt', 'yuv420p', '-g', '50', '-keyint_min', '50'],
                ...['-sc_threshold', '0', '-c:a', 'aac', '-ac', '$channels'],
                ...['-output_ts_offset', '$clock'],
                ...['-f', 'hls', '-hls_time', '2', '-hls_playlist_type', 'vod'],
                ...['-hls_segment_filename', '$name/%d.ts', '$name/film.m3u8'],
              ]);
            }(),
        ]);
      });
      tearDownAll(() => films.delete(recursive: true));

      /// A film of so many [seconds], and [parts] of advertisement behind its first
      /// twenty, of two seconds each.
      String list(String ad, {int parts = 4, int seconds = 40}) => [
        '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2',
        '#EXT-X-PLAYLIST-TYPE:VOD\n#EXT-X-MEDIA-SEQUENCE:0',
        for (var i = 0; i < 10; i++) '#EXTINF:2.0,\nfilm/$i.ts',
        '#EXT-X-DISCONTINUITY',
        for (var i = 0; i < parts; i++) '#EXTINF:2.0,\n$ad/$i.ts',
        '#EXT-X-DISCONTINUITY',
        for (var i = 10; i < seconds ~/ 2; i++) '#EXTINF:2.0,\nfilm/$i.ts',
        '#EXT-X-ENDLIST\n',
      ].join('\n');

      // The sound that is due next has another format in the last two, so mpv
      // closes its output and opens a new one.
      for (final ad in ['same', 'rate', 'mono']) {
        test('goes on over them: $ad', timeout: inRealTime, () async {
          final it = await evening(films);
          it.server.writes['/film.m3u8'] = () => list(ad);
          await it.open('/film.m3u8', start: const Duration(seconds: 14));
          // Each part has a clock of its own, so the position leaps at a cut.
          var played = 0.0;
          var at = 14.0;
          await it.until('it has played for 18 seconds', () {
            final step = it.position - at;
            at += step;
            if (step > 0 && step < 1) played += step;
            return played > 18;
          }, atMost: 45);
          expect(it.told, isEmpty, reason: '$it');
        });
      }

      Future<PlaybackState> playOut(Evening it) async {
        PlaybackState state() => it.engine.current.state;
        await it.until(
          'it is over or has failed',
          () => const {
            PlaybackState.ended,
            PlaybackState.failed,
          }.contains(state()),
          atMost: 40,
        );
        return state();
      }

      // For the app an end that comes before the length is a broken file. Who
      // begins behind an advertisement is off by as much as that takes.
      for (final (name, ad, parts, start) in [
        ('a fifth of it', 'same', 8, 16),
        ('behind them', 'same', 3, 42),
        ('on a clock that is ahead', 'ahead', 5, 14),
      ]) {
        test('is over at its length, $name', timeout: inRealTime, () async {
          final it = await evening(films);
          it.server.writes['/film.m3u8'] = () =>
              list(ad, parts: parts, seconds: 60);
          await it.engine.setRate(2);
          await it.open('/film.m3u8', start: Duration(seconds: start));
          // On no clock does it seem to be at its end before it is.
          var (at, leap) = (it.position, 0.0);
          final looks = Timer.periodic(const Duration(milliseconds: 100), (_) {
            if (it.engine.current.state == PlaybackState.ended) return;
            leap = max(leap, it.position - at);
            at = it.position;
          });
          addTearDown(looks.cancel);
          expect(await playOut(it), PlaybackState.ended, reason: '$it');
          expect(leap, lessThan(25), reason: '$it');
          final PlayerSnapshot(:clock, :duration) = it.engine.current;
          expect(clock.now, duration, reason: '$it');
          expect(duration.inSeconds, 60 + 2 * parts);
          expect(it.told, isEmpty, reason: '$it');
        });
      }

      bool isLate(String path) =>
          path.startsWith('/film/') &&
          (int.tryParse(p.basenameWithoutExtension(path)) ?? 0) >= 10;

      test(
        'is not over where pages come in place of its parts',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          it.server
            ..writes['/film.m3u8'] = (() => list('same', parts: 0))
            ..sendsPage = isLate;
          await it.engine.setRate(2);
          await it.open('/film.m3u8', start: const Duration(seconds: 12));
          expect(await playOut(it), PlaybackState.failed, reason: '$it');
          expect(it.told.single.kind, FailureKind.source, reason: '$it');
        },
      );

      test(
        'that is refused halfway stays so after a jump back in the buffer',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          it.server
            ..writes['/film.m3u8'] = (() => list('same', parts: 0))
            ..refuses = isLate;
          await it.open('/film.m3u8');
          await it.until(
            'mpv has tried all of them',
            () => it.leftOut.length == 10,
          );

          await it.engine.setRate(2);
          await it.engine.seekTo(Duration.zero);
          expect(await playOut(it), PlaybackState.failed, reason: '$it');
          expect(it.told.single.kind, FailureKind.expired, reason: '$it');
        },
      );
    },
  );
}
