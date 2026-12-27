import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// A live channel in four qualities on a real mpv, in real time.
void main() {
  group('on a real mpv, a channel in four qualities', skip: skipWithoutFilms, () {
    late Directory films;

    /// The bits a second that each says it needs, and how tall it is.
    const qualities = [
      (name: 'a', bitrate: 800000, size: '160x90'),
      (name: 'b', bitrate: 1600000, size: '320x180'),
      (name: 'c', bitrate: 3000000, size: '480x270'),
      (name: 'd', bitrate: 5500000, size: '640x360'),
    ];

    /// How far the channel was when a test began.
    const before = 41;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_live');
      await Directory(p.join(films.path, 'live')).create();
      final codec = [
        ...['-t', '240', '-c:v', 'libx264', '-preset', 'ultrafast'],
        ...['-pix_fmt', 'yuv420p', '-g', '50', '-keyint_min', '50'],
        ...['-sc_threshold', '0'],
      ];
      // However little there is to see, a part has the size its quality says.
      List<String> filled(int bitrate) {
        final bits = '${bitrate - 100000}';
        return [
          ...['-b:v', bits, '-minrate', bits, '-maxrate', bits],
          ...['-bufsize', bits, '-x264-params', 'nal-hrd=cbr'],
        ];
      }

      const tone = [
        '-f',
        'lavfi',
        '-i',
        'sine=frequency=440:sample_rate=48000',
      ];
      await Future.wait([
        for (final (:name, :bitrate, :size) in qualities) ...[
          makeWithFfmpeg(p.join(films.path, 'live'), [
            ...['-f', 'lavfi', '-i', 'testsrc2=size=$size:rate=25', ...tone],
            ...[
              ...codec,
              ...filled(bitrate),
              '-c:a',
              'aac',
              '-ac',
              '2',
              '-f',
              'hls',
            ],
            ...['-hls_time', '2', '-hls_playlist_type', 'vod'],
            ...['-hls_segment_filename', '$name-%d.ts', '$name.m3u8'],
          ]),
          makeWithFfmpeg(p.join(films.path, 'live'), [
            ...['-f', 'lavfi', '-i', 'testsrc2=size=$size:rate=25'],
            ...[
              ...codec,
              ...filled(bitrate),
              '-an',
              '-f',
              'dash',
              '-seg_duration',
              '2',
            ],
            ...['-use_template', '1', '-use_timeline', '0'],
            ...['-init_seg_name', '$name-init.mp4'],
            ...['-media_seg_name', '$name-\$Number\$.m4s', '$name.mpd'],
          ]),
        ],
        makeWithFfmpeg(p.join(films.path, 'live'), [
          ...[...tone, '-t', '240', '-c:a', 'aac', '-ac', '2'],
          ...['-f', 'dash', '-seg_duration', '2', '-use_template', '1'],
          ...['-use_timeline', '0', '-init_seg_name', 'sound-init.mp4'],
          ...['-media_seg_name', r'sound-$Number$.m4s', 'sound.mpd'],
        ]),
        for (final (:name, :bitrate, :size) in qualities.take(2))
          makeWithFfmpeg(p.join(films.path, 'live'), [
            ...['-f', 'lavfi', '-i', 'testsrc2=size=$size:rate=25'],
            ...[...codec, ...filled(bitrate), '-an', '-f', 'hls'],
            ...['-hls_time', '2', '-hls_playlist_type', 'vod'],
            ...['-hls_segment_filename', 'silent-$name-%d.ts'],
            'silent-$name.m3u8',
          ]),
        makeWithFfmpeg(p.join(films.path, 'live'), [
          ...[...tone, '-t', '240', '-c:a', 'aac', '-ac', '2', '-f', 'hls'],
          ...['-hls_time', '2', '-hls_playlist_type', 'vod'],
          ...['-hls_segment_filename', 'sound-%d.ts', 'sound.m3u8'],
        ]),
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// As the app has it. With less the reader rests, and nothing shows.
    const channel = BufferBudget(
      maxBytes: 64 << 20,
      minBuffer: Duration(seconds: 15),
      maxBuffer: Duration(seconds: 30),
      startBuffer: Duration(seconds: 1),
      afterRebuffer: Duration(seconds: 3),
      backBuffer: Duration(seconds: 30),
      diskCacheBytes: 0,
    );

    /// Its server has the parts of the last 24 seconds.
    void serve(FilmServer server) {
      final since = DateTime.fromMillisecondsSinceEpoch(
        (DateTime.now().millisecondsSinceEpoch ~/ 1000 - before) * 1000,
        isUtc: true,
      );
      int made({Duration late = Duration.zero}) =>
          (DateTime.now().difference(since) - late).inMilliseconds ~/ 2000;
      server.writes['/live/master.m3u8'] = () => [
        '#EXTM3U',
        for (final (:name, :bitrate, :size) in qualities) ...[
          '#EXT-X-STREAM-INF:BANDWIDTH=$bitrate,RESOLUTION=$size,'
              'CODECS="avc1.42c00d,mp4a.40.2"',
          '$name-live.m3u8',
        ],
        '',
      ].join('\n');
      server.writes['/live/beside.m3u8'] = () => [
        '#EXTM3U',
        '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="s",NAME="English",LANGUAGE="en",'
            'DEFAULT=YES,AUTOSELECT=YES,URI="sound-live.m3u8"',
        for (final (:name, :bitrate, :size) in qualities.take(2)) ...[
          '#EXT-X-STREAM-INF:BANDWIDTH=$bitrate,RESOLUTION=$size,'
              'CODECS="avc1.42c00d,mp4a.40.2",AUDIO="s"',
          'silent-$name-live.m3u8',
        ],
        '',
      ].join('\n');
      for (final name in [
        for (final (:name, bitrate: _, size: _) in qualities) name,
        for (final (:name, bitrate: _, size: _) in qualities.take(2))
          'silent-$name',
        'sound',
      ]) {
        // The sound is listed a little later than the picture.
        final late = Duration(milliseconds: name == 'sound' ? 1200 : 0);
        server.writes['/live/$name-live.m3u8'] = () {
          final first = made(late: late) - 12;
          return [
            '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2',
            '#EXT-X-MEDIA-SEQUENCE:$first',
            for (var i = first; i < first + 12; i++)
              '#EXTINF:2.0,\n$name-$i.ts',
            '',
          ].join('\n');
        };
      }
      String time(DateTime time) =>
          '${time.toUtc().toIso8601String().split('.').first}Z';
      String parts(String name) =>
          '<SegmentTemplate timescale="1" duration="2" startNumber="1" '
          'initialization="$name-init.mp4" media="$name-\$Number\$.m4s"/>';
      server.writes['/live/live.mpd'] = () => [
        '<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" ',
        'type="dynamic" minimumUpdatePeriod="PT2S" ',
        'profiles="urn:mpeg:dash:profile:isoff-live:2011" ',
        'availabilityStartTime="${time(since)}" ',
        'publishTime="${time(DateTime.now())}" minBufferTime="PT2S" ',
        'timeShiftBufferDepth="PT24S"><Period id="0" start="PT0S">',
        '<AdaptationSet contentType="video" mimeType="video/mp4">',
        for (final (:name, :bitrate, :size) in qualities)
          '<Representation id="$name" bandwidth="$bitrate" '
              'codecs="avc1.42c00d" width="${size.split('x').first}" '
              'height="${size.split('x').last}">${parts(name)}'
              '</Representation>',
        '</AdaptationSet><AdaptationSet contentType="audio" lang="en" ',
        'mimeType="audio/mp4"><Representation id="sound" bandwidth="128000" ',
        'codecs="mp4a.40.2" audioSamplingRate="48000">${parts('sound')}',
        '</Representation></AdaptationSet></Period></MPD>',
      ].join();
    }

    test('goes up once by itself, and plays on', timeout: inRealTime, () async {
      final evenings = <String, Evening>{};
      for (final path in ['master.m3u8', 'live.mpd']) {
        // Each has a line of its own. It carried the lowest one only, so far.
        final line = LineSpeed.shared = LineSpeed()..recall(1500000);
        addTearDown(() => printOnFailure('$path: ${line.bitsPerSecond}'));
        serve((evenings[path] = await evening(films)).server..rate = 60000000);
      }
      addTearDown(() => LineSpeed.shared = LineSpeed());
      await Future.wait([
        for (final MapEntry(key: path, value: it) in evenings.entries)
          () async {
            await it.open('/live/$path', isLive: true, budget: channel);
            await it.until(
              '$path plays',
              () => it.engine.current.state == PlaybackState.ready,
              atMost: 20,
            );
            expect(it.engine.current.videoHeight, 90, reason: '$path, $it');
            final since = it.clock.elapsed;
            // HLS shows how fast its line is, live DASH not as well.
            final isDash = path.endsWith('.mpd');
            bool isUp() => switch (it.engine.current.videoHeight) {
              final height? => isDash ? height > 90 : height == 360,
              null => false,
            };
            await it.until(
              '$path plays a better one',
              () => isUp() && it.engine.current.state == PlaybackState.ready,
              atMost: 90,
            );
            final better = it.engine.current.videoHeight;
            final after = (it.clock.elapsed - since).inSeconds;
            printOnFailure('$path: after $after s, stood ${it.stoodFor} s');
            expect(after, greaterThan(55), reason: '$path, $it');
            expect(it.stoodFor, lessThan(6), reason: '$path, $it');
            it.states.clear();
            final at = it.position;
            await Future<void>.delayed(const Duration(seconds: 30));
            expect(it.position, closeTo(at + 30, 1.5), reason: '$path, $it');
            expect(
              it.states,
              everyElement(PlaybackState.ready),
              reason: '$path, $it',
            );
            expect(it.engine.current.atLiveEdge, isTrue, reason: '$path, $it');
            expect(it.engine.current.videoHeight, better);
            expect(it.told, isEmpty, reason: '$path, $it');
          }(),
      ]);
    });

    // While FFmpeg waits for the sound, the part of the picture is loaded below
    // it. Then that comes at once, as if over a line of eleven.
    test(
      'stays as it is on a slow line, though its sound comes '
      'later',
      timeout: inRealTime,
      () async {
        final line = LineSpeed.shared = LineSpeed()..recall(1500000);
        addTearDown(() => LineSpeed.shared = LineSpeed());
        final it = await evening(films);
        serve(it.server..rate = 3000000);
        await it.open('/live/beside.m3u8', isLive: true, budget: channel);
        await it.until(
          'it plays',
          () => it.engine.current.state == PlaybackState.ready,
          atMost: 20,
        );
        await Future<void>.delayed(const Duration(seconds: 90));
        printOnFailure('${line.bitsPerSecond}, $it');
        expect(it.engine.current.videoHeight, 90);
        expect(it.engine.current.state, PlaybackState.ready);
        expect(line.bitsPerSecond, lessThan(4500000));
      },
    );
  });
}
