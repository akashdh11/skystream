@Tags(['alone'])
library;

import 'dart:io';
import 'dart:math' show max;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

/// real_refusal_test.dart for films in many files, and for channels: there a
/// refusal may also be about one of them alone.
void main() {
  group('on a real mpv', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_refused_parts');
      await makeFilms(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    // As one of a channel that is asked for a moment before it is there.
    for (final status in [403, 404]) {
      test(
        'a part that is refused twice with $status is not lost',
        timeout: inRealTime,
        () async {
          await Future.wait([
            for (final path in ['/hls/film.m3u8', '/dash/film.mpd'])
              () async {
                final it = await evening(films, status: status);
                // Picture and sound have a part of this number each over DASH.
                final asks = <String, int>{};
                it.server.refuses = (path) =>
                    numberOf(path) == 10 &&
                    asks.update(path, (count) => count + 1, ifAbsent: () => 1) <
                        3;
                await it.open(path, start: const Duration(seconds: 12));
                await it.until('it is beyond it', () => it.position > 28);
                expect(asks.values, everyElement(3), reason: '$path $it');
                expect(it.leftOut, isEmpty, reason: '$path $it');
                expect(it.leaps, isEmpty, reason: '$path $it');
                expect(it.isOver, isFalse, reason: '$path $it');
                expect(await it.offSync(), lessThan(0.2), reason: '$path $it');
              }(),
          ]);
        },
      );
    }

    // Some servers say 403 of what isn't there.
    for (final status in [403, 404]) {
      test(
        'parts that are all refused with $status hold up a film once in a while',
        timeout: inRealTime,
        () async {
          final it = await evening(films, status: status);
          it.server.writes['/apart.m3u8'] = soundApart('');
          final asks = <String, int>{};
          it.server.refuses = (path) {
            final isRefused = path.startsWith('/sound') && numberOf(path) > 5;
            if (isRefused) {
              asks.update(path, (count) => count + 1, ifAbsent: () => 1);
            }
            return isRefused;
          };
          await it.open('/apart.m3u8');
          await it.until('it plays', () => it.position > 1);
          await Future<void>.delayed(const Duration(seconds: 25));
          // Each three seconds for the first one alone.
          expect(asks['/sound/6.ts'], 3, reason: '$it');
          expect(asks.length, greaterThan(9), reason: '$it');
          expect(it.position, greaterThan(24), reason: '$it');
          expect(it.hasStood, isFalse, reason: '$it');
        },
      );
    }

    // A part that isn't there says nothing of those behind it.
    for (final (path, status) in [
      ('/hls/film.m3u8', 403),
      ('/hls/film.m3u8', 404),
      ('/dash/film.mpd', 404),
    ]) {
      test(
        'a refusal right after a part that is missing with $status costs no '
        'other part, $path',
        timeout: inRealTime,
        () async {
          final it = await evening(films, status: status);
          bool isMissing(String path) => numberOf(path) == 8;
          it.server.refuses = isMissing;
          await it.open(path, budget: farAhead);
          await it.until(
            'the part is left out',
            () => it.server.asked.any((path) => numberOf(path) == 12),
          );
          await Future<void>.delayed(const Duration(seconds: 6));
          final left = it.leftOut.length;
          it.server
            ..status = 403
            ..refuses = (_) => true;
          await Future<void>.delayed(const Duration(seconds: 10));
          it.server
            ..status = status
            ..refuses = isMissing;
          await it.until('it is far beyond', () => it.position > 75);
          expect(it.leftOut, hasLength(left), reason: '$it');
          expect(it.stoodFor, lessThan(1), reason: '$it');
          expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
        },
      );
    }

    // It is asked for when the server begins to refuse everything. Whether it is
    // there shows only once the server is well again.
    test(
      'a missing part that meets a refusal costs no more than itself',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        var until = Duration.zero;
        it.server.refuses = (path) {
          final isMissing = numberOf(path) == 10;
          if (isMissing && until == Duration.zero) {
            until = it.server.now + const Duration(seconds: 6);
          }
          return isMissing || it.server.now < until;
        };
        await it.open('/hls/film.m3u8', budget: farAhead);
        await it.until('it is beyond it', () => it.position > 30, atMost: 60);
        expect(it.leftOut, hasLength(1), reason: '$it');
        expect(it.stoodFor, lessThan(1), reason: '$it');
        expect(it.told.single, isRefusedForNow, reason: '$it');
        // The part, one that had come, and that one alone until it comes again.
        expect(it.server.refusedAt.length, lessThan(9), reason: '$it');
      },
    );

    test(
      'a film whose sound is not there goes on after a refusal',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        it.server.writes['/apart.m3u8'] = soundApart('');
        bool isMissing(String path) =>
            path.startsWith('/sound') && numberOf(path) > 5;
        var until = Duration.zero;
        it.server.refuses = (path) {
          if (isMissing(path) && numberOf(path) == 12) {
            if (until == Duration.zero) {
              until = it.server.now + const Duration(seconds: 6);
            }
          }
          return isMissing(path) || it.server.now < until;
        };
        await it.open('/apart.m3u8', budget: farAhead);
        await it.until('it is far beyond', () => it.position > 50, atMost: 80);
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
        expect(it.stoodFor, lessThan(12), reason: '$it');
      },
    );

    test(
      'another sound in its language takes the place of one that is refused',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        String sound(String name, String language, String folder) =>
            '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="$name",'
            'LANGUAGE="$language",DEFAULT=${name == 'a' ? 'YES' : 'NO'},'
            'AUTOSELECT=YES,URI="$folder/film.m3u8"\n';
        it.server.writes['/apart.m3u8'] = () =>
            '#EXTM3U\n${sound('a', 'en', 'sound')}${sound('b', 'de', 'german')}'
            '${sound('c', 'en', 'again')}'
            '#EXT-X-STREAM-INF:BANDWIDTH=500000,AUDIO="a",'
            'CODECS="avc1.42c00b,mp4a.40.2"\npicture/film.m3u8\n';
        for (final folder in ['german', 'again']) {
          for (final file in [
            'film.m3u8',
            for (var n = 0; n < 60; n++) '$n.ts',
          ]) {
            it.server.names['/$folder/$file'] = '/sound/$file';
          }
        }
        it.server.refuses = (path) =>
            path.startsWith('/sound') && numberOf(path) > 5 ||
            path.startsWith('/again') && numberOf(path) > 25;
        await it.open('/apart.m3u8', budget: farAhead);
        String? playing() => it.engine.tracks
            .where((it) => it.selected && it.ref.type == TrackType.audio)
            .firstOrNull
            ?.label;
        await it.until('it plays', () => it.position > 2);
        expect(playing(), 'a');
        await it.until('another one plays', () => playing() == 'c');
        // Six parts of two seconds each were there.
        expect(it.position, inInclusiveRange(11.5, 14), reason: '$it');
        await it.until('it plays on', () => it.position > 40);
        expect(playing(), 'c');
        expect(it.stoodFor, lessThan(1), reason: '$it');
        expect(await it.offSync(), lessThan(.2), reason: '$it');
        expect(it.missedSound, 0);
        // That one ends after 52 seconds, and the third is in another language.
        await it.until('it says so', () => it.missedSound > 0);
        expect(it.position, inInclusiveRange(51.5, 54), reason: '$it');
        await it.until('it plays on', () => it.position > 60);
        expect(it.missedSound, 1);
        expect(it.isOver, isFalse, reason: '$it');
      },
    );

    test(
      'a refusal costs no part when what had come gets no answer either',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        await it.open('/hls/film.m3u8', budget: farAhead);
        await it.until('it plays', () => it.position > 2);
        final next = it.server.asked.map(numberOf).reduce(max) + 1;
        it.server
          ..statusOf = ((path) =>
              numberOf(path) < next ? HttpStatus.serviceUnavailable : null)
          ..refuses = (_) => true;
        await Future<void>.delayed(const Duration(seconds: 12));
        it.server.refuses = (_) => false;
        await it.until('it is far beyond', () => it.position > 75, atMost: 80);
        expect(it.server.refusedAt, isNotEmpty, reason: '$it');
        expect(it.leftOut, isEmpty, reason: '$it');
        expect(it.hasStood, isFalse, reason: '$it');
      },
    );

    test(
      'a server that has only the picture and refuses it costs nothing',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        it.server.writes['/apart.m3u8'] = soundApart('');
        await it.open('/apart.m3u8', budget: farAhead);
        await it.until('it plays', () => it.position > 5);
        it.server.refuses = (path) => path.startsWith('/picture');
        await Future<void>.delayed(const Duration(seconds: 12));
        it.server.refuses = (_) => false;
        await it.until('it is far beyond', () => it.position > 75);
        expect(it.server.refusedAt, isNotEmpty, reason: '$it');
        // Two for each time it was asked: the part, and one that had come.
        expect(it.server.refusedAt.length, lessThan(14), reason: '$it');
        expect(it.leftOut, isEmpty, reason: '$it');
        expect(it.hasStood, isFalse, reason: '$it');
        expect(it.told.single, isRefusedForNow, reason: '$it');
      },
    );

    // Only a channel's list is asked for again. One of a film that is named twice
    // doesn't make it a channel, whose parts may go.
    test(
      'a film whose list is named twice waits for a server that refuses it',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        it.server.writes['/twice.m3u8'] = () =>
            '#EXTM3U\n'
            '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="1",DEFAULT=YES,'
            'AUTOSELECT=YES,URI="sound/film.m3u8"\n'
            '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="b",NAME="1",DEFAULT=YES,'
            'AUTOSELECT=YES,URI="sound/film.m3u8"\n'
            '#EXT-X-STREAM-INF:BANDWIDTH=300000,AUDIO="a",'
            'CODECS="avc1.42c00b,mp4a.40.2"\npicture/film.m3u8\n'
            '#EXT-X-STREAM-INF:BANDWIDTH=310000,AUDIO="b",'
            'CODECS="avc1.42c00b,mp4a.40.2"\npicture/film.m3u8\n';
        await it.open('/twice.m3u8', budget: farAhead);
        await it.until('it plays', () => it.position > 5);
        it.server.refuses = (path) => path.endsWith('.ts');
        await it.until('it is refused', () => it.server.refusedAt.isNotEmpty);
        await Future<void>.delayed(const Duration(seconds: 10));
        it.server.refuses = (_) => false;
        await it.until('it is far beyond', () => it.position > 75, atMost: 90);
        expect(it.leftOut, isEmpty, reason: '$it');
        expect(it.hasStood, isFalse, reason: '$it');
        expect(it.told.single, isRefusedForNow, reason: '$it');
      },
    );

    // As a store of files does that says no word about what it doesn't have.
    for (final isApart in [false, true]) {
      test(
        'a channel whose old parts are refused goes on after its server was '
        'away, ${isApart ? 'with the sound apart' : 'in one list'}',
        timeout: inRealTime,
        () async {
          // How far the next part is when the server goes, in seconds.
          await Future.wait([
            for (final phase in [0.0, 0.5, 1.0, 1.5])
              () async {
                final it = await evening(films);
                final server = it.server;
                int edge() => 10 + server.now.inMilliseconds ~/ 2000;
                String list(String folder) {
                  final last = edge();
                  return [
                    '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2',
                    '#EXT-X-MEDIA-SEQUENCE:${last - 4}',
                    for (var i = last - 4; i <= last; i++)
                      '#EXTINF:2.0,\n/$folder/$i.ts',
                    '',
                  ].join('\n');
                }

                server.refuses = (path) =>
                    numberOf(path) >= 0 &&
                    (numberOf(path) < edge() - 4 || numberOf(path) > edge());
                server.writes.addAll({
                  '/apart.m3u8': soundApart(''),
                  '/picture/film.m3u8': () => list('picture'),
                  '/sound/film.m3u8': () => list('sound'),
                  '/live.m3u8': () => list('hls'),
                });
                await it.open(isApart ? '/apart.m3u8' : '/live.m3u8');
                await it.until('it plays', () => it.position > 1);
                await Future<void>.delayed(
                  Duration(milliseconds: 6000 + (phase * 1000).round()),
                );
                await server.goAway();
                await Future<void>.delayed(const Duration(seconds: 25));
                await server.comeBack();
                final before = it.states.length;
                await it.until(
                  'it goes on',
                  () =>
                      it.states.skip(before).contains(PlaybackState.ready) ||
                      it.isOver,
                  atMost: 8,
                );
                expect(it.isOver, isFalse, reason: '$phase $it');
              }(),
          ]);
        },
      );
    }

    test(
      'a channel that has only just begun goes on after its server was away',
      timeout: inRealTime,
      () async {
        // Its list was read twice: by mpv itself, and once anew.
        final it = await evening(films, delay: const Duration(seconds: 1));
        final server = it.server;
        int edge() => 10 + server.now.inMilliseconds ~/ 2000;
        server.refuses = (path) =>
            numberOf(path) >= 0 &&
            (numberOf(path) < edge() - 4 || numberOf(path) > edge());
        server.writes['/live.m3u8'] = () {
          final last = edge();
          return [
            '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2',
            '#EXT-X-MEDIA-SEQUENCE:${last - 4}',
            for (var i = last - 4; i <= last; i++) '#EXTINF:2.0,\n/hls/$i.ts',
            '',
          ].join('\n');
        };
        await it.open('/live.m3u8', isLive: true);
        await it.until('it plays', () => it.position > 0.2);
        await it.until(
          'a part is on its way behind the first new list',
          () =>
              server.asked.where((path) => path == '/live.m3u8').length == 2 &&
              server.asked.last.endsWith('.ts'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await server.goAway();
        server.delay = Duration.zero;
        await Future<void>.delayed(const Duration(seconds: 20));
        await server.comeBack();
        final before = it.states.length;
        await it.until(
          'it goes on',
          () =>
              it.states.skip(before).contains(PlaybackState.ready) || it.isOver,
          atMost: 8,
        );
        expect(it.isOver, isFalse, reason: '$it');
      },
    );

    // In DASH a whole track can be one file. mpv holds it like a part.
    group('a film with a file for each track', () {
      setUpAll(() => makeTracks(films.path));

      test(
        'goes on after a server that takes its old connection for one that is '
        'still there',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          await it.open('/tracks/mp4.mpd', budget: farAhead);
          await it.until('it plays', () => it.position > 5);
          it.server.refuses = (path) => path == '/tracks/video.mp4';
          await it.server.goAway();
          await it.server.comeBack();
          await it.until('it is refused', () => it.server.refusedAt.isNotEmpty);
          await Future<void>.delayed(const Duration(seconds: 8));
          it.server.refuses = (_) => false;
          await it.until(
            'it is far beyond',
            () => it.position > 75,
            atMost: 90,
          );
          expect(it.hasStood, isFalse, reason: '$it');
          expect(it.told.single, isRefusedForNow, reason: '$it');
          expect(await it.offSync(), lessThan(0.2), reason: '$it');
        },
      );

      test(
        'is asked for soon after a second jump too, and not in a pause',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          await it.open('/tracks/mp4.mpd');
          await it.until('it plays', () => it.position > 1);
          it.server.refuses = (_) => true;
          await it.engine.seekTo(const Duration(seconds: 60));
          await it.until('it is told', () => it.told.isNotEmpty);
          await Future<void>.delayed(const Duration(seconds: 3));
          final since = it.server.now;
          await it.engine.seekTo(const Duration(seconds: 90));
          await it.until(
            'it is asked again',
            () => it.server.refusedAt.last > since,
            atMost: 8,
          );
          await it.engine.pause();
          await Future<void>.delayed(const Duration(seconds: 1));
          final refused = it.server.refusedAt.length;
          await Future<void>.delayed(const Duration(seconds: 24));
          expect(it.server.refusedAt, hasLength(refused), reason: '$it');
          it.server.refuses = (_) => false;
          await it.engine.play();
          await it.until('it goes on', () => it.position > 91, atMost: 6);
          expect(it.told.single, isRefusedForNow, reason: '$it');
        },
      );
    });

    test(
      'a channel in one file goes on after a server that hangs up and refuses '
      'the next connection for a while',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        await it.open('/channel', isLive: true);
        await it.until('it plays', () => it.position > 1);
        it.server.refuses = (_) => true;
        await it.until('it is refused', () => it.server.refusedAt.isNotEmpty);
        await Future<void>.delayed(const Duration(seconds: 4));
        final asks = it.server.refusedAt.length;
        expect(asks, inInclusiveRange(2, 4), reason: '$it');
        it.server.refuses = (_) => false;
        final before = it.states.length;
        await it.until(
          'it goes on',
          () => it.states.skip(before).contains(PlaybackState.ready),
          atMost: 10,
        );
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
        expect(it.told.last, isRefusedForNow, reason: '$it');
      },
    );
  });
}
