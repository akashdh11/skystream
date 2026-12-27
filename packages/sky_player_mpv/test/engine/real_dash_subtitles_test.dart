import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'dash_channel.dart';
import 'real_evening.dart';

const _english = TrackPreferences(subtitleLanguages: ['en']);

// Subtitles over DASH that end, have gaps or are not there, and pictures that are
// refused, on a real mpv with our patches (the ffmpeg-dash-* from track-ends on).
void main() {
  group('on a real mpv, over DASH', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_subtitles');
      await DashChannel.make(films.path, 'short', video: 2, audio: 2);
      // The film: the channel's picture and sound, and a line every two seconds
      // for its first forty.
      final film = Directory(p.join(films.path, 'film'))..createSync();
      for (final it in Directory(p.join(films.path, 'short')).listSync()) {
        final name = p.basename(it.path);
        final part = RegExp(r'^text-(\d+)\.vtt$').firstMatch(name)?[1];
        if (part != null && int.parse(part) > 20) continue;
        await (it as File).copy(p.join(film.path, name));
      }
      // One with its picture and sound in parts of ten seconds.
      await DashChannel.make(films.path, 'long', video: 10, audio: 10);
      for (var i = 1; i <= 80; i++) {
        File(p.join(films.path, 'short', 'text-$i.vtt'))
            .copySync(p.join(films.path, 'long', 'text-$i.vtt'));
      }
    });
    tearDownAll(() => films.delete(recursive: true));

    Future<String> shown(Evening it) async =>
        await it.client.getProperty('sub-text') as String? ?? '';

    /// A channel's manifest names the parts of its last eight seconds.
    Future<void> goesOn(Names names, {bool lacksLanguage = false}) async {
      final it = await evening(films);
      final channel = DashChannel(
        it.server,
        'short',
        names: names,
        subtitles: names,
        renewsSubtitles: true,
        lacksLanguage: lacksLanguage,
        window: 8,
      );
      await it.open('/short/live.mpd', isLive: true, preferences: _english);
      await it.until('it plays', () => it.engine.current.clock.playing);
      await Future<void>.delayed(const Duration(seconds: 25));
      final reason = '${names.name}: ${channel.given}, ${channel.lacking}, $it';
      expect(await shown(it), startsWith('Line '), reason: reason);
      expect(channel.skipped(Kind.text), isEmpty, reason: reason);
      expect(channel.given[Kind.text]!.length, greaterThan(12), reason: reason);
      expect(it.stoodFor, lessThan(1), reason: reason);
      expect(it.told, isEmpty, reason: reason);
    }

    test(
      'the subtitles of a channel go on behind the parts it named first',
      timeout: inRealTime,
      () => Future.wait([
        goesOn(Names.timeline),
        goesOn(Names.list),
        // Its number among the subtitles that are there isn't its number in the
        // manifest.
        goesOn(Names.timeline, lacksLanguage: true),
      ]),
    );

    /// A film of so many [seconds] in parts of two seconds, with these subtitles
    /// by their language. In place of some files the server has [instead].
    Future<Evening> film(
      Map<String, String> subtitles, {
      String folder = 'film',
      int part = 2,
      int start = 0,
      int seconds = 160,
      Map<String, String> instead = const {},
      bool Function(String path)? refuses,
    }) async {
      final it = await evening(films, refuses: refuses, status: 404);
      for (final MapEntry(key: name, value: text) in instead.entries) {
        it.server.writes['/$folder/$name'] = () => text;
      }
      String track(String kind, String language, String what, String name) {
        final isText = kind == 'text';
        final init = isText ? '' : 'initialization="$name-init.mp4" ';
        return '<AdaptationSet contentType="$kind" lang="$language">'
            '<Representation id="$name" $what>'
            '<SegmentTemplate timescale="1" duration="${isText ? 2 : part}" '
            'startNumber="1" $init'
            'media="$name-\$Number\$.${isText ? 'vtt' : 'm4s'}"/>'
            '</Representation></AdaptationSet>';
      }

      const picture =
          'mimeType="video/mp4" bandwidth="3000000" codecs="avc1.42c015"';
      const sound =
          'mimeType="audio/mp4" bandwidth="128000" codecs="mp4a.40.2"';
      const text = 'mimeType="text/vtt" bandwidth="100"';
      it.server.writes['/$folder/film.mpd'] = () => [
        '<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" ',
        'type="static" mediaPresentationDuration="PT${seconds}S" ',
        'minBufferTime="PT2S" ',
        'profiles="urn:mpeg:dash:profile:isoff-live:2011"><Period>',
        track('video', 'en', picture, 'video'),
        track('audio', 'en', sound, 'audio'),
        for (final MapEntry(key: language, value: name) in subtitles.entries)
          track('text', language, text, name),
        '</Period></MPD>',
      ].join();
      await it.open(
        '/$folder/film.mpd',
        start: Duration(seconds: start),
        preferences: _english,
      );
      await it.until(
        'it plays',
        () => it.engine.current.clock.playing,
        atMost: 15,
      );
      return it;
    }

    /// It plays on from where it is for so many seconds, and nothing is said. It
    /// may be farther on than that by what is [missing].
    Future<void> playsOn(Evening it, int seconds, {int missing = 0}) async {
      final before = it.position;
      it.states.clear();
      await Future<void>.delayed(Duration(seconds: seconds));
      expect(
        it.position - before - seconds,
        inInclusiveRange(-1, missing + 1),
        reason: '$it',
      );
      expect(it.states, everyElement(PlaybackState.ready), reason: '$it');
      expect(it.told, isEmpty, reason: '$it');
    }

    /// Each line of the film [it] that shows until it is [over].
    Future<List<int>> lines(Evening it, bool Function() over) async {
      final seen = <int>{};
      while (!over()) {
        final line = RegExp(r'^Line (\d+)$').firstMatch(await shown(it))?[1];
        if (line != null) seen.add(int.parse(line));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return seen.toList();
    }

    // Line 3 and 4 are in the parts 4 and 5.
    for (final (name, there) in [
      ('missing', null),
      ('silent', 'WEBVTT\n\n'),
      ('no subtitles but a page', '<!doctype html><title>Not found</title>'),
    ]) {
      test(
        'the lines go on behind parts that are $name',
        timeout: inRealTime,
        () async {
          final it = await film(
            {'en': 'text'},
            folder: 'short',
            instead: there == null
                ? const {}
                : {'text-4.vtt': there, 'text-5.vtt': there},
            refuses: (path) =>
                there == null && path.contains(RegExp(r'text-[45]\.vtt')),
          );
          it.states.clear();
          final seen = await lines(it, () => it.position > 17);
          expect(seen, [0, 1, 2, 5, 6, 7, 8], reason: '$it');
          expect(it.states, everyElement(PlaybackState.ready), reason: '$it');
          expect(it.told, isEmpty, reason: '$it');
        },
      );
    }

    // A silent part and one that is missing go two ways in the reader.
    for (final (name, isThere) in [('silent', true), ('missing', false)]) {
      test(
        'the last lines come behind a $name part, though the picture has longer '
        'parts than they',
        timeout: inRealTime,
        () async {
          final it = await film(
            {'en': 'text'},
            folder: 'long',
            part: 10,
            start: 138,
            instead: isThere ? const {'text-78.vtt': 'WEBVTT\n\n'} : const {},
            refuses: (path) => !isThere && path.endsWith('text-78.vtt'),
          );
          final seen = await lines(it, () => it.isOver);
          expect(seen, [
            for (var i = 69; i < 80; i++)
              if (i != 77) i,
          ], reason: '$it');
          expect(it.told, isEmpty, reason: '$it');
        },
      );
    }

    // Such a film was a piece of something longer. Its lines are in parts, its
    // picture and its sound in a file each, and all their times begin at 100 s.
    for (final (name, isThere) in [('silent', true), ('missing', false)]) {
      test(
        'the lines go on behind $name parts in a film whose times begin later',
        timeout: inRealTime,
        () async {
          final folder = p.join(films.path, 'later-$name');
          await Directory(folder).create();
          for (final kind in ['video', 'audio']) {
            final parts =
                Directory(p.join(films.path, 'short'))
                    .listSync()
                    .where((it) => p.basename(it.path).startsWith('$kind-'))
                    .length -
                1;
            await makeWithFfmpeg(folder, [
              '-i',
              [
                'concat:../short/$kind-init.mp4',
                for (var i = 1; i <= parts; i++) '../short/$kind-$i.m4s',
              ].join('|'),
              ...['-c', 'copy'],
              ...['-output_ts_offset', '100', '-avoid_negative_ts'],
              ...['disabled', '-movflags'],
              '+frag_keyframe+empty_moov+default_base_moof+frag_discont',
              ...['-frag_duration', '2000000', '$kind.mp4'],
            ]);
          }
          String time(int at) =>
              '00:0${at ~/ 60}:'
              '${'${at % 60}'.padLeft(2, '0')}.000';
          bool isLost(int i) => i > 3 && i < 9;
          for (var i = 0; i < 80; i++) {
            if (isLost(i) && !isThere) continue;
            File(p.join(folder, 'text-$i.vtt')).writeAsStringSync(
              isLost(i)
                  ? 'WEBVTT\n\n'
                  : 'WEBVTT\n\n${time(100 + 2 * i)} --> '
                        '${time(102 + 2 * i)}\nLine $i\n',
            );
          }
          String track(String kind, String what) =>
              '<AdaptationSet contentType="$kind"><Representation id="$kind" '
              '$what><BaseURL>$kind.mp4</BaseURL><SegmentBase timescale="1000" '
              'presentationTimeOffset="100000"/></Representation>'
              '</AdaptationSet>';
          File(p.join(folder, 'film.mpd')).writeAsStringSync(
            [
              '<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011"',
              ' type="static" mediaPresentationDuration="PT160S" ',
              'minBufferTime="PT2S" ',
              'profiles="urn:mpeg:dash:profile:full:2011"><Period>',
              track(
                'video',
                'mimeType="video/mp4" bandwidth="3000000" codecs="avc1.42c015"',
              ),
              track(
                'audio',
                'mimeType="audio/mp4" bandwidth="128000" codecs="mp4a.40.2"',
              ),
              '<AdaptationSet contentType="text" lang="en"><Representation ',
              'id="text" mimeType="text/vtt" bandwidth="100"><SegmentTemplate ',
              'timescale="1" duration="2" startNumber="0" ',
              'presentationTimeOffset="100" media="text-\$Number\$.vtt"/>',
              '</Representation></AdaptationSet></Period></MPD>',
            ].join(),
          );
          final it = await evening(films);
          await it.open('/later-$name/film.mpd', preferences: _english);
          await it.until('it plays', () => it.engine.current.clock.playing);
          final seen = await lines(it, () => it.position > 25);
          expect(seen, [
            for (var i = 0; i < 13; i++)
              if (!isLost(i)) i,
          ], reason: '$it');
          await it.engine.seekTo(const Duration(seconds: 101));
          await it.until('it is there', () => it.position > 101.3);
          final behind = await lines(it, () => it.position > 107);
          expect(behind, containsAllInOrder([51, 52, 53]), reason: '$it');
          expect(it.told, isEmpty, reason: '$it');
        },
      );
    }

    int picture(String path) =>
        int.parse(RegExp(r'video-(\d+)\.').firstMatch(path)?[1] ?? '0');

    // The manifest says of its parts only how long they are, and from where on
    // the film counts in their own time.
    test(
      'a film whose times begin later goes where it is sent to',
      timeout: inRealTime,
      () async {
        await Directory(p.join(films.path, 'late')).create();
        await makeWithFfmpeg(films.path, [
          ...['-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=25'],
          ...['-t', '120', '-c:v', 'libx264', '-preset', 'ultrafast'],
          ...['-pix_fmt', 'yuv420p', '-g', '50', '-keyint_min', '50'],
          ...['-sc_threshold', '0', '-output_ts_offset', '100'],
          ...['-f', 'hls', '-hls_time', '2', '-hls_playlist_type', 'vod'],
          ...['-hls_segment_type', 'fmp4'],
          ...['-hls_fmp4_init_filename', 'init.mp4'],
          ...['-hls_segment_options', 'movflags=+frag_discont'],
          ...['-hls_segment_filename', 'late/video-%d.m4s', 'late/film.m3u8'],
        ]);
        File(p.join(films.path, 'late/film.mpd')).writeAsStringSync(
          [
            '<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011"',
            ' type="static" mediaPresentationDuration="PT120S" ',
            'minBufferTime="PT2S" ',
            'profiles="urn:mpeg:dash:profile:full:2011"><Period>',
            '<AdaptationSet contentType="video"><Representation id="v" ',
            'mimeType="video/mp4" bandwidth="300000" codecs="avc1.42c015">',
            '<SegmentTemplate timescale="1000" duration="2000" ',
            'startNumber="0" presentationTimeOffset="100000" ',
            'initialization="init.mp4" media="video-\$Number\$.m4s"/>',
            '</Representation></AdaptationSet></Period></MPD>',
          ].join(),
        );
        final it = await evening(films);
        await it.open(
          '/late/film.mpd',
          start: const Duration(seconds: 20),
          preferences: _english,
        );
        await it.until('it plays', () => it.engine.current.clock.playing);
        expect(it.position, closeTo(20, 2), reason: '$it');
        for (final to in [100, 50]) {
          await it.engine.seekTo(Duration(seconds: to));
          await it.until('it is there', () => (it.position - to - 2).abs() < 1);
        }
        expect(it.told, isEmpty, reason: '$it');
        final asked = it.server.asked.map(picture).toSet();
        // Straight there, and not by all that lies between.
        expect(asked, contains(50), reason: '$asked');
        expect(asked.where((part) => part > 0 && part < 10), isEmpty);
      },
    );

    test(
      'the film goes on where two parts of its picture are refused',
      timeout: inRealTime,
      () async {
        final it = await film(
          {'en': 'text'},
          folder: 'short',
          refuses: (path) => const {5, 6}.contains(picture(path)),
        );
        await playsOn(it, 20, missing: 4);
      },
    );

    // More than a hundred of them.
    test(
      'a film whose picture is refused from somewhere on says so, and does not '
      'ask for all its parts again and again',
      timeout: inRealTime,
      () async {
        final it = await film(
          {'en': 'text'},
          folder: 'short',
          seconds: 1000,
          refuses: (path) => picture(path) >= 8,
        );
        await it.until('it says so', () => it.told.isNotEmpty, atMost: 40);
        expect(it.told.single.httpStatus, 404, reason: '$it');
        final asked = it.server.asked.map(picture).where((it) => it >= 8);
        // FFmpeg gives up after a hundred, and mpv asks it for one part more.
        expect(asked.length, lessThan(110), reason: '$asked, $it');
      },
    );

    test(
      'a film goes on where its subtitles end',
      timeout: inRealTime,
      () async {
        final it = await film({'en': 'text'}, start: 30);
        await it.until('a line shows', () => it.position > 31);
        expect(await shown(it), 'Line 15', reason: '$it');
        await playsOn(it, 20);
        expect(await shown(it), isEmpty, reason: '$it');
        // A place that has none, and back to one that has.
        await it.engine.seekTo(const Duration(seconds: 100));
        await it.until('it is there', () => it.position > 101, atMost: 10);
        await playsOn(it, 5);
        await it.engine.seekTo(const Duration(seconds: 10));
        await it.until(
          'it is back',
          () => it.position > 11 && it.position < 20,
          atMost: 10,
        );
        await playsOn(it, 3);
        expect(await shown(it), startsWith('Line '), reason: '$it');
      },
    );

    test(
      'a film plays though its subtitles are not there',
      timeout: inRealTime,
      () => Future.wait([
        () async {
          final it = await film({'en': 'none'});
          await playsOn(it, 5);
          expect(
            it.engine.tracks.where((it) => it.ref.type == TrackType.text),
            isEmpty,
          );
        }(),
        () async {
          final it = await film({'de': 'none', 'en': 'text'});
          await playsOn(it, 5);
          expect(await shown(it), startsWith('Line '), reason: '$it');
        }(),
      ]),
    );
  });
}
