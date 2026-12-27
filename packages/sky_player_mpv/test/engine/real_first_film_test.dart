import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// The first film after an installation on a real mpv, in real time.
void main() {
  group('on a real mpv, the first film of all', skip: skipWithoutFilms, () {
    late Directory films;

    /// The bits a second that each says it needs, and how tall it is. A guess of
    /// 8 Mbit/s opens the film in the first.
    const qualities = [
      (name: 'low', bitrate: 3000000, size: '320x180'),
      (name: 'full', bitrate: 7000000, size: '640x360'),
    ];

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_first');
      await Future.wait([
        for (final (:name, :bitrate, :size) in qualities)
          makeWithFfmpeg(films.path, [
            ...['-f', 'lavfi', '-i', 'testsrc2=size=$size:rate=25'],
            ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
            ...['-t', '100', '-c:v', 'libx264', '-preset', 'ultrafast'],
            ...['-pix_fmt', 'yuv420p', '-g', '100', '-keyint_min', '100'],
            ...['-sc_threshold', '0', '-x264-params', 'nal-hrd=cbr'],
            // However little there is to see, a part has the size its quality
            // says.
            for (final what in [
              '-b:v',
              '-minrate',
              '-maxrate',
              '-bufsize',
            ]) ...[what, '${bitrate - 150000}'],
            ...['-c:a', 'aac', '-ac', '2', '-f', 'hls', '-hls_time', '4'],
            ...['-hls_playlist_type', 'vod'],
            ...['-hls_segment_filename', '$name-%d.ts', '$name.m3u8'],
          ]),
      ]);
      await File(p.join(films.path, 'master.m3u8')).writeAsString(
        [
          '#EXTM3U',
          for (final (:name, :bitrate, :size) in qualities) ...[
            '#EXT-X-STREAM-INF:BANDWIDTH=$bitrate,RESOLUTION=$size,'
                'CODECS="avc1.42c01e,mp4a.40.2"',
            '$name.m3u8',
          ],
          '',
        ].join('\n'),
      );
    });
    tearDownAll(() => films.delete(recursive: true));

    /// As the app has it, but short of the film's end.
    const budget = BufferBudget(
      maxBytes: 64 << 20,
      minBuffer: Duration(seconds: 40),
      maxBuffer: Duration(seconds: 40),
      startBuffer: Duration(seconds: 1),
      afterRebuffer: Duration(seconds: 3),
      backBuffer: Duration(seconds: 10),
      diskCacheBytes: 0,
    );

    /// Opens it over a line of [rate] bits a second, of which nobody knows yet, or
    /// as fast as this computer goes.
    Future<Evening> opened({int? rate}) async {
      LineSpeed.shared = LineSpeed();
      final it = await evening(films)
        ..server.rate = rate;
      await it.open('/master.m3u8', budget: budget);
      await it.until(
        'it plays',
        () => it.engine.current.state == PlaybackState.ready,
        atMost: 20,
      );
      expect(it.engine.current.videoHeight, 180, reason: '$it');
      // Behind its first picture it may fill the second that it starts with.
      final at = it.position;
      await it.until('it goes on', () => it.position > at + .3);
      it.states.clear();
      return it;
    }

    test(
      'goes up in its first seconds over a line that carries it, and nobody '
      "sees it; stays in a slow one's quality",
      timeout: inRealTime,
      () async {
        addTearDown(() => LineSpeed.shared = LineSpeed());
        // One as fast as this computer, and one of 20 Mbit/s: seven tenths of it
        // carry the better one, which needs 7.
        for (final rate in const [null, 20000000]) {
          final it = await opened(rate: rate);
          final line = LineSpeed.shared;
          addTearDown(() => printOnFailure('$it, ${line.bitsPerSecond}'));
          final since = it.clock.elapsed, from = it.position;
          Duration passed() => it.clock.elapsed - since;
          await it.until(
            'it plays the better one',
            () => it.engine.current.videoHeight == 360,
            atMost: 15,
          );
          // ignore: avoid_print
          print('MEASURED first film, line of $rate: 360 after ${passed()}');
          await Future<void>.delayed(const Duration(seconds: 12));
          expect(
            it.position,
            closeTo(from + passed().inMilliseconds / 1000, .5),
            reason: '$it',
          );
          expect(it.states, everyElement(PlaybackState.ready), reason: '$it');
          expect(it.engine.current.videoHeight, 360, reason: '$it');
        }
        // It carries the 3 Mbit/s of the first one well, but not the better one.
        final slow = await opened(rate: 8000000);
        await Future<void>.delayed(const Duration(seconds: 20));
        expect(slow.engine.current.videoHeight, 180, reason: '$slow');
        expect(slow.states, everyElement(PlaybackState.ready), reason: '$slow');
      },
    );

    test(
      'goes up, too, over a line that has become faster, with a small buffer',
      timeout: inRealTime,
      () async {
        // As slow as it was before the app was started.
        final line = LineSpeed.shared = LineSpeed()..recall(3500000);
        addTearDown(() => LineSpeed.shared = LineSpeed());
        final it = await evening(films)
          ..server.rate = 40000000;
        await it.open(
          '/master.m3u8',
          budget: const BufferBudget(
            maxBytes: 64 << 20,
            minBuffer: Duration(seconds: 8),
            maxBuffer: Duration(seconds: 8),
            startBuffer: Duration(seconds: 1),
            afterRebuffer: Duration(seconds: 3),
            backBuffer: Duration(seconds: 10),
            diskCacheBytes: 0,
          ),
        );
        await it.until('it plays', () => it.position > 1, atMost: 20);
        expect(it.engine.current.videoHeight, 180, reason: '$it');
        addTearDown(() => printOnFailure('${line.bitsPerSecond}'));
        await it.until(
          'it plays the better one',
          () => it.engine.current.videoHeight == 360,
          atMost: 45,
        );
        // It is no more than the line can do. The smallest of three measurements
        // counts, so it is less on a busy computer.
        expect(line.bitsPerSecond, inInclusiveRange(15000000, 45000000));
      },
    );
  });
}
