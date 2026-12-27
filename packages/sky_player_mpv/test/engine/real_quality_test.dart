import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// Another quality of a film while it plays. Our mpv loads it from some seconds
// ahead of the picture, plays on what it has of the old one meanwhile, and goes
// over at a key picture (tool/patches/mpv-change-ahead.patch).

/// What a viewer has seen and heard while somebody looked.
final class _Watch {
  _Watch(this.it);

  final Evening it;
  bool _ends = false;
  late final Future<void> _done = _look();

  /// In seconds: how long the picture and the sound stood at most, and how far
  /// the time went at once at most, more than the clock did.
  double pictureStood = 0;
  double soundStood = 0;
  double leapt = 0;
  double soundLeapt = 0;

  /// When each height was first shown, and where the film was then.
  final Map<int, (double, double)> heights = {};

  Future<void> _look() async {
    final clock = Stopwatch()..start();
    final picture = _Hand();
    final sound = _Hand();
    var lookedAt = 0.0;
    while (!_ends) {
      Future<Object?> read(String name) =>
          it.client.getProperty(name).catchError((_) => null);
      final [time, heard, height] = await Future.wait([
        read('time-pos'),
        read('audio-pts'),
        read('video-params/h'),
      ]);
      final at = clock.elapsedMicroseconds / 1e6;
      // A look that came late says nothing of what happened meanwhile.
      final isLate = at - lookedAt > .12;
      lookedAt = at;
      picture.look(time as num?, at, isLate: isLate);
      sound.look(heard as num?, at, isLate: isLate);
      if (time != null && height is int) {
        heights[height] ??= (at, time.toDouble());
      }
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    pictureStood = picture.stood;
    leapt = picture.leapt;
    soundStood = sound.stood;
    soundLeapt = sound.leapt;
  }

  Future<void> start() async => _done.ignore();

  Future<void> end() {
    _ends = true;
    return _done;
  }

  @override
  String toString() {
    String s(double it) => it.toStringAsFixed(2);
    return 'picture stood ${s(pictureStood)}, sound ${s(soundStood)}, '
        'leapt ${s(leapt)}, sound ${s(soundLeapt)}, shown '
        '${heights.map((h, it) => MapEntry(h, '${s(it.$1)} at ${s(it.$2)}'))}';
  }
}

/// The time of the picture, or of the sound.
final class _Hand {
  double? _time;
  double _movedAt = 0;
  double stood = 0;
  double leapt = 0;

  void look(num? time, double at, {required bool isLate}) {
    if (isLate) _time = null;
    if (_time case final last?) {
      stood = max(stood, at - _movedAt);
      if (time == null || time == last) return;
      leapt = max(leapt, (time - last - (at - _movedAt)).abs());
    }
    if (time == null) return;
    _time = time.toDouble();
    _movedAt = at;
  }
}

void main() {
  group('on a real mpv, another quality', skip: skipWithoutFilms, () {
    late Directory films;

    /// The bits a second that each says it needs, and how tall it is.
    const qualities = [
      (name: 'a', bitrate: 400000, size: '160x90', height: 90),
      (name: 'b', bitrate: 1000000, size: '320x180', height: 180),
      (name: 'c', bitrate: 2500000, size: '640x360', height: 360),
    ];
    const length = 80;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_quality');
      final folder = p.join(films.path, 'film');
      await Directory(folder).create();
      const tone = [
        ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
      ];
      const sound = ['-c:a', 'aac', '-ac', '2', '-b:a', '96k'];
      const hls = ['-f', 'hls', '-hls_time', '4', '-hls_playlist_type', 'vod'];
      List<String> picture(String size, int bitrate) => [
        ...['-f', 'lavfi', '-i', 'testsrc2=size=$size:rate=25'],
      ];
      List<String> codec(int bitrate, {int seconds = length, int keys = 50}) {
        final bits = '${bitrate - 150000}';
        return [
          ...['-t', '$seconds', '-c:v', 'libx264', '-preset', 'veryfast'],
          ...['-pix_fmt', 'yuv420p', '-g', '$keys', '-keyint_min', '$keys'],
          ...['-bf', '2', '-sc_threshold', '0'],
          ...['-b:v', bits, '-minrate', bits, '-maxrate', bits],
          ...['-bufsize', bits, '-x264-params', 'nal-hrd=cbr'],
        ];
      }

      await Future.wait([
        for (final (:name, :bitrate, :size, height: _) in qualities)
          makeWithFfmpeg(folder, [
            ...[
              ...picture(size, bitrate),
              ...tone,
              ...codec(bitrate),
              ...sound,
            ],
            'whole-$name.mp4',
          ]),
        for (final (:name, :bitrate, :size, height: _) in qualities)
          makeWithFfmpeg(folder, [
            ...[...picture(size, bitrate), ...tone],
            ...[...codec(bitrate, seconds: 48, keys: 200), ...sound],
            ...['-f', 'hls', '-hls_time', '8', '-hls_playlist_type', 'vod'],
            ...['-hls_segment_filename', 'long-$name-%d.ts', 'long-$name.m3u8'],
          ]),
      ]);
      await Future.wait([
        for (final (:name, bitrate: _, size: _, height: _) in qualities) ...[
          makeWithFfmpeg(folder, [
            ...['-i', 'whole-$name.mp4', '-c', 'copy', ...hls],
            ...['-hls_segment_filename', '$name-%d.ts', '$name.m3u8'],
          ]),
          makeWithFfmpeg(folder, [
            ...['-i', 'whole-$name.mp4', '-map', '0:v', '-c', 'copy', ...hls],
            ...['-hls_segment_filename', 'silent-$name-%d.ts'],
            'silent-$name.m3u8',
          ]),
          makeWithFfmpeg(folder, [
            ...['-i', 'whole-$name.mp4', '-map', '0:v', '-c', 'copy'],
            '-movflags',
            '+frag_keyframe+empty_moov+default_base_moof+global_sidx',
            'video-$name.mp4',
          ]),
        ],
        makeWithFfmpeg(folder, [
          ...['-i', 'whole-a.mp4', '-map', '0:a', '-c', 'copy', ...hls],
          ...['-hls_segment_filename', 'sound-%d.ts', 'sound.m3u8'],
        ]),
        makeWithFfmpeg(folder, [
          ...['-i', 'whole-a.mp4', '-map', '0:a', '-c', 'copy'],
          ...['-frag_duration', '2000000', '-movflags'],
          '+empty_moov+default_base_moof+global_sidx',
          'audio.mp4',
        ]),
        makeWithFfmpeg(folder, [
          for (final (:name, bitrate: _, size: _, height: _) in qualities) ...[
            '-i',
            'whole-$name.mp4',
          ],
          ...['-map', '0:v', '-map', '1:v', '-map', '2:v', '-map', '0:a'],
          ...['-c', 'copy', '-f', 'dash', '-seg_duration', '4'],
          ...['-use_template', '1', '-use_timeline', '0'],
          ...['-adaptation_sets', 'id=0,streams=v id=1,streams=a'],
          ...['-init_seg_name', r'init$RepresentationID$.mp4'],
          ...['-media_seg_name', r'$RepresentationID$-$Number$.m4s'],
          'parts.mpd',
        ]),
      ]);
      void write(String name, List<String> lines) =>
          File(p.join(folder, name)).writeAsStringSync('${lines.join('\n')}\n');
      write('muxed.m3u8', [
        '#EXTM3U',
        for (final (:name, :bitrate, :size, height: _) in qualities) ...[
          '#EXT-X-STREAM-INF:BANDWIDTH=$bitrate,RESOLUTION=$size,'
              'CODECS="avc1.64001e,mp4a.40.2"',
          '$name.m3u8',
        ],
      ]);
      write('long.m3u8', [
        '#EXTM3U',
        for (final (:name, :bitrate, :size, height: _) in qualities) ...[
          '#EXT-X-STREAM-INF:BANDWIDTH=$bitrate,RESOLUTION=$size,'
              'CODECS="avc1.64001e,mp4a.40.2"',
          'long-$name.m3u8',
        ],
      ]);
      write('alone.m3u8', [
        '#EXTM3U',
        for (final (:name, :bitrate, :size, height: _) in qualities) ...[
          '#EXT-X-STREAM-INF:BANDWIDTH=$bitrate,RESOLUTION=$size,'
              'CODECS="avc1.64001e"',
          'silent-$name.m3u8',
        ],
      ]);
      write('apart.m3u8', [
        '#EXTM3U',
        '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="s",NAME="English",LANGUAGE="en",'
            'DEFAULT=YES,AUTOSELECT=YES,URI="sound.m3u8"',
        for (final (:name, :bitrate, :size, height: _) in qualities) ...[
          '#EXT-X-STREAM-INF:BANDWIDTH=$bitrate,RESOLUTION=$size,'
              'CODECS="avc1.64001e,mp4a.40.2",AUDIO="s"',
          'silent-$name.m3u8',
        ],
      ]);
      String one(String id, String file, String codec, String more) =>
          '<Representation id="$id" codecs="$codec" $more>'
          '<BaseURL>$file</BaseURL><SegmentBase indexRange="0-1000"/>'
          '</Representation>';
      write('files.mpd', [
        '<?xml version="1.0"?>',
        '<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" '
            'mediaPresentationDuration="PT${length}S" minBufferTime="PT2S" '
            'profiles="urn:mpeg:dash:profile:isoff-on-demand:2011"><Period>',
        '<AdaptationSet mimeType="video/mp4" contentType="video">',
        for (final (:name, :bitrate, :size, height: _) in qualities)
          one(
            name,
            'video-$name.mp4',
            'avc1.64001e',
            'bandwidth="$bitrate" width="${size.split('x').first}" '
                'height="${size.split('x').last}"',
          ),
        '</AdaptationSet>',
        '<AdaptationSet mimeType="audio/mp4" contentType="audio">',
        one('sound', 'audio.mp4', 'mp4a.40.2', 'bandwidth="96000"'),
        '</AdaptationSet></Period></MPD>',
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    TrackRef picture(Evening it, int height) => it.engine.tracks
        .firstWhere((t) => t.ref.type == TrackType.video && t.height == height)
        .ref;

    double heldUpTo(Evening it) =>
        it.engine.current.buffered.inMilliseconds / 1000;

    /// Plays [name] in its smallest quality, over a server that needs [delay]
    /// for each answer, until the film is loaded [ahead] seconds.
    Future<Evening> play(
      String name, {
      Duration delay = const Duration(milliseconds: 200),
      int rate = 40000000,
      double ahead = 25,
      Duration? start,
    }) async {
      // Nothing changes by itself.
      LineSpeed.shared = LineSpeed()..recall(500000);
      addTearDown(() => LineSpeed.shared = LineSpeed());
      final it = await evening(films);
      it.server.rate = rate;
      await it.open('/film/$name', budget: farAhead, start: start);
      await it.until(
        'it plays',
        () => it.position > (start?.inSeconds ?? 0) + .5,
      );
      await it.engine.selectTrack(picture(it, 90));
      await it.until(
        'it plays the smallest, loaded ahead',
        () =>
            it.engine.current.videoHeight == 90 &&
            it.engine.current.state == PlaybackState.ready &&
            heldUpTo(it) > it.position + ahead,
      );
      it.server.delay = delay;
      it.states.clear();
      return it;
    }

    void fine(_Watch watch) {
      final it = watch.it;
      final reason = '$watch\n${it.log}';
      expect(watch.pictureStood, lessThan(.25), reason: reason);
      expect(watch.soundStood, lessThan(.25), reason: reason);
      expect(watch.leapt, lessThan(.25), reason: reason);
      expect(watch.soundLeapt, lessThan(.25), reason: reason);
      expect(it.states, everyElement(PlaybackState.ready), reason: reason);
      expect(it.told, isEmpty, reason: reason);
      expect(it.leftOut, isEmpty, reason: reason);
    }

    const kinds = ['apart.m3u8', 'muxed.m3u8', 'parts.mpd', 'files.mpd'];
    for (final name in kinds) {
      for (final delay in const [200, 1000]) {
        test(
          'of $name comes unseen after $delay ms',
          timeout: inRealTime,
          () async {
            final it = await play(name, delay: Duration(milliseconds: delay));
            final watch = _Watch(it);
            await watch.start();
            await Future<void>.delayed(const Duration(milliseconds: 500));
            await it.engine.selectTrack(picture(it, 360));
            await it.until(
              'the new one shows',
              () => watch.heights.containsKey(360),
              atMost: 30,
            );
            await Future<void>.delayed(const Duration(seconds: 3));
            await watch.end();
            // ignore: avoid_print
            print('MEASURED $name, $delay ms: $watch');
            fine(watch);
            expect(it.engine.current.videoHeight, 360);
            expect(await it.offSync(), lessThan(.1), reason: '$it');
          },
        );
      }
    }

    // Parts of eight seconds with one key picture each. The other quality is
    // loaded from the key picture of the part, which is behind the film's place
    // when that is early in the part. Nobody may see that much again. In a pause
    // nothing more of the old one is read before the new one is there.
    const early = Duration(milliseconds: 9200);
    Future<void> looks(Evening it, Future<void> Function() then) async {
      final times = <double>[];
      var ends = false;
      Future<void> look() async {
        while (!ends) {
          final time = await it.client.getProperty('time-pos');
          if (time is num) times.add(time.toDouble());
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }

      final looking = look();
      await then();
      final from = it.position;
      await it.until('it goes on', () => it.position > from + 1.5);
      ends = true;
      await looking;
      var back = 0.0;
      for (var i = 1; i < times.length; i++) {
        back = max(back, times[i - 1] - times[i]);
      }
      expect(back, lessThan(.1), reason: 'went back $back s\n$it');
      expect(await it.offSync(), lessThan(.15), reason: '$it');
      expect(it.told, isEmpty, reason: '$it');
    }

    /// Early in the second part, with all the rest loaded, and paused.
    Future<Evening> pausedEarly() async {
      final it = await play('long.m3u8', delay: Duration.zero, ahead: 30);
      await it.engine.seekTo(early);
      await it.until('it is there', () => it.position > 9.3);
      await it.engine.pause();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(it.position, lessThan(10.5), reason: '$it');
      return it;
    }

    Future<void> rests() => Future<void>.delayed(const Duration(seconds: 1));

    final inAPause = <String, Future<void> Function(Evening it)>{
      'picked': (it) => it.engine.selectTrack(picture(it, 360)),
      'picked twice': (it) async {
        await it.engine.selectTrack(picture(it, 360));
        await rests();
        await it.engine.selectTrack(picture(it, 180));
      },
      'picked and left again': (it) async {
        await it.engine.selectTrack(picture(it, 360));
        await rests();
        await it.engine.selectTrack(picture(it, 90));
      },
      'picked after a seek': (it) async {
        await it.engine.seekTo(const Duration(milliseconds: 17500));
        await rests();
        await it.engine.selectTrack(picture(it, 360));
      },
      'picked before a seek': (it) async {
        await it.engine.selectTrack(picture(it, 360));
        await rests();
        await it.engine.seekTo(const Duration(milliseconds: 17500));
      },
      'left to the engine': (it) =>
          it.engine.selectTrack(const TrackRef.auto(TrackType.video)),
    };
    for (final MapEntry(key: what, value: change) in inAPause.entries) {
      test(
        '$what in a pause never shows a part again',
        timeout: inRealTime,
        () async {
          final it = await pausedEarly();
          await change(it);
          await rests();
          await looks(it, it.engine.play);
        },
      );
    }

    test(
      'that is there at once never shows a part again',
      timeout: inRealTime,
      () async {
        final it = await play(
          'long.m3u8',
          delay: Duration.zero,
          rate: 1 << 40,
          ahead: 30,
        );
        await it.engine.seekTo(early);
        await it.until('it is there', () => it.position > 9.3);
        await looks(it, () => it.engine.selectTrack(picture(it, 360)));
        await it.until(
          'the new one shows',
          () => it.engine.current.videoHeight == 360,
          atMost: 12,
        );
      },
    );

    /// Whether a second of the film goes by from here on, in this quality, and
    /// where the viewer wants it.
    Future<void> goesOn(
      Evening it,
      int height, {
      double? from,
      bool afterDeadLine = false,
    }) async {
      if (from != null) {
        await it.until('it is at $from', () => (it.position - from).abs() < 1);
      }
      final at = it.position;
      await it.until('it goes on', () => it.position > at + 1.5);
      expect(it.position, lessThan(at + 2.5), reason: '$it');
      await it.until(
        '$height shows',
        () => it.engine.current.videoHeight == height,
        atMost: 20,
      );
      expect(await it.offSync(), lessThan(.15), reason: '$it');
      // While it stands on a dead line, the engine says so and tries on.
      final told = it.told.where((it) => !(afterDeadLine && it.recoverable));
      expect(told, isEmpty, reason: '$it');
      expect(it.log, isNot(contains('error while decoding')), reason: '$it');
    }

    const slow = Duration(seconds: 1);
    for (final name in const ['apart.m3u8', 'muxed.m3u8', 'files.mpd']) {
      test('of $name and a seek meanwhile', timeout: inRealTime, () async {
        final it = await play(name, delay: slow);
        // Into what is held of the old one, and then far beyond.
        for (final (height, to) in const [(360, 12.0), (180, 60.0)]) {
          await it.engine.selectTrack(picture(it, height));
          await Future<void>.delayed(const Duration(milliseconds: 700));
          await it.engine.seekTo(Duration(seconds: to.round()));
          await goesOn(it, height, from: to);
        }
        // And back to where nothing is held of it.
        await it.engine.seekTo(const Duration(seconds: 3));
        await goesOn(it, 180, from: 3);
      });

      test('of $name in a pause', timeout: inRealTime, () async {
        final it = await play(name, delay: slow);
        await it.engine.pause();
        final at = it.position;
        await it.engine.selectTrack(picture(it, 360));
        await Future<void>.delayed(const Duration(seconds: 4));
        expect(it.position, closeTo(at, .2));
        final watch = _Watch(it);
        await it.engine.play();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await watch.start();
        await goesOn(it, 360);
        await Future<void>.delayed(const Duration(seconds: 2));
        await watch.end();
        fine(watch);
      });

      test('of $name and a third one', timeout: inRealTime, () async {
        final it = await play(name, delay: slow);
        final watch = _Watch(it);
        await watch.start();
        // The second change comes before the first one is there, the third goes
        // back to what still plays.
        for (final height in const [360, 180, 90, 360]) {
          await it.engine.selectTrack(picture(it, height));
          await Future<void>.delayed(const Duration(milliseconds: 1500));
        }
        await it.until(
          'the last one shows',
          () => it.engine.current.videoHeight == 360,
          atMost: 30,
        );
        await Future<void>.delayed(const Duration(seconds: 2));
        await watch.end();
        // ignore: avoid_print
        print('MEASURED $name, four changes: $watch');
        fine(watch);
        expect(it.engine.current.videoHeight, 360);
      });

      test('of $name while the line is dead', timeout: inRealTime, () async {
        final it = await play(name, ahead: 10, rate: 6000000);
        await it.engine.selectTrack(picture(it, 360));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final at = it.position;
        await it.server.goAway();
        // The old one plays out first.
        await it.until(
          'it stands',
          () => it.engine.current.state == PlaybackState.buffering,
        );
        expect(it.position, greaterThan(at + 6), reason: '$it');
        final stoodAt = it.position;
        await Future<void>.delayed(const Duration(seconds: 3));
        await it.server.comeBack();
        await it.until('it goes on', () => it.position > stoodAt + 2);
        expect(it.position, lessThan(stoodAt + 4), reason: '$it');
        await goesOn(it, 360, afterDeadLine: true);
      });

      if (name == 'files.mpd') continue;
      test(
        'of $name and back while the line is dead',
        timeout: inRealTime,
        () async {
          // Without a sound nothing else tells that the film isn't over.
          for (final name in [name, 'alone.m3u8']) {
            final it = await play(name, ahead: 12, rate: 6000000);
            await it.engine.selectTrack(picture(it, 360));
            await Future<void>.delayed(const Duration(milliseconds: 100));
            await it.server.goAway();
            await Future<void>.delayed(const Duration(seconds: 3));
            await it.engine.selectTrack(picture(it, 90));
            await it.until(
              'it stands',
              () => it.engine.current.state != PlaybackState.ready,
              atMost: 30,
            );
            final stoodAt = it.position;
            for (var i = 0; i < 12; i++) {
              final reason = '$name $it';
              expect(it.engine.current.state, PlaybackState.buffering);
              expect(await it.client.getProperty('eof-reached'), isFalse);
              expect(it.position, closeTo(stoodAt, .3), reason: reason);
              await Future<void>.delayed(const Duration(milliseconds: 250));
            }
            await it.server.comeBack();
            await it.until('it goes on', () => it.position > stoodAt + 2);
            expect(it.engine.current.videoHeight, 90, reason: '$name $it');
            await it.end();
          }
        },
      );

      test('of $name right before the end', timeout: inRealTime, () async {
        final it = await play(
          name,
          ahead: 0,
          start: const Duration(seconds: length - 7),
        );
        await it.until('five are left', () => it.position > length - 5);
        await it.engine.selectTrack(picture(it, 360));
        final clock = Stopwatch()..start();
        await it.until('it is over', () => it.isOver, atMost: 15);
        expect(clock.elapsed.inSeconds, lessThan(9), reason: '$it');
        expect(it.engine.current.state, PlaybackState.ended);
        expect(it.told, isEmpty, reason: '$it');
      });
    }
  });
}
