import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

void main() {
  group('on a real mpv, live DASH', skip: skipWithoutFilms, () {
    late Directory films;
    const qualities = [
      (name: 'd', bitrate: 5500000, size: '640x360'),
      (name: 'b', bitrate: 1600000, size: '320x180'),
      (name: 'a', bitrate: 800000, size: '160x90'),
    ];
    const before = 41;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_smaller');
      await Directory(p.join(films.path, 'live')).create();
      const tone = [
        '-f',
        'lavfi',
        '-i',
        'sine=frequency=440:sample_rate=48000',
      ];
      await Future.wait([
        for (final (:name, :bitrate, :size) in qualities)
          makeWithFfmpeg(p.join(films.path, 'live'), [
            ...['-f', 'lavfi', '-i', 'testsrc2=size=$size:rate=25'],
            ...['-t', '100', '-c:v', 'libx264', '-preset', 'ultrafast'],
            ...['-pix_fmt', 'yuv420p', '-g', '50', '-keyint_min', '50'],
            ...['-sc_threshold', '0', '-b:v', '${bitrate - 100000}', '-an'],
            ...['-f', 'dash', '-seg_duration', '4', '-use_template', '1'],
            ...['-use_timeline', '0', '-init_seg_name', '$name-init.mp4'],
            ...['-media_seg_name', '$name-\$Number\$.m4s', '$name.mpd'],
          ]),
        makeWithFfmpeg(p.join(films.path, 'live'), [
          ...[...tone, '-t', '100', '-c:a', 'aac', '-ac', '2'],
          ...['-f', 'dash', '-seg_duration', '4', '-use_template', '1'],
          ...['-use_timeline', '0', '-init_seg_name', 'sound-init.mp4'],
          ...['-media_seg_name', r'sound-$Number$.m4s', 'sound.mpd'],
        ]),
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    void serve(FilmServer server) {
      final since = DateTime.fromMillisecondsSinceEpoch(
        (DateTime.now().millisecondsSinceEpoch ~/ 1000 - before) * 1000,
        isUtc: true,
      );
      String time(DateTime time) =>
          '${time.toUtc().toIso8601String().split('.').first}Z';
      // A list of what is there, as ffmpeg's own channels have it.
      String parts(String name) {
        final made = DateTime.now().difference(since).inMilliseconds ~/ 4000;
        final first = made - 6;
        return '<SegmentTemplate timescale="1" startNumber="${first + 1}" '
            'initialization="$name-init.mp4" media="$name-\$Number\$.m4s">'
            '<SegmentTimeline><S t="${first * 4}" d="4" r="5"/>'
            '</SegmentTimeline></SegmentTemplate>';
      }

      server.writes['/live/live.mpd'] = () => [
        '<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" ',
        'type="dynamic" minimumUpdatePeriod="PT4S" ',
        'profiles="urn:mpeg:dash:profile:isoff-live:2011" ',
        'availabilityStartTime="${time(since)}" ',
        'publishTime="${time(DateTime.now())}" minBufferTime="PT8S" ',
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

    // The engine takes the smaller quality before the first picture is a moment
    // old. mpv holds nothing then, and still names the length it had read before.
    // And the app opens as a film what nobody calls a channel, from its start.
    for (final (most, start) in [
      (null, null),
      (90, null),
      (null, Duration.zero),
      (90, Duration.zero),
    ]) {
      final how =
          '${most == null ? 'as mpv opens it' : 'with $most lines at most'}'
          '${start == null ? '' : ', opened as a film'}';
      test('$how, it is live once it shows', timeout: inRealTime, () async {
        LineSpeed.shared = LineSpeed()..recall(100000000);
        addTearDown(() => LineSpeed.shared = LineSpeed());
        final it = await evening(films);
        serve(it.server);
        await it.open(
          '/live/live.mpd',
          start: start,
          preferences: TrackPreferences(maxVideoHeight: most),
        );
        await it.until(
          'it is live',
          () => it.engine.current.isLive,
          atMost: 12,
        );
        expect(it.engine.current.atLiveEdge, isTrue);
        expect(it.engine.current.duration, Duration.zero);
        final position = it.position;
        await it.until(
          'it plays on',
          () => it.position > position + 6,
          atMost: 15,
        );
        expect(it.engine.current.videoHeight, most ?? 360);
        expect(it.engine.current.isLive, isTrue);
        expect(it.engine.current.duration, Duration.zero);
        expect(it.engine.current.state, PlaybackState.ready);
      });
    }
  });
}
