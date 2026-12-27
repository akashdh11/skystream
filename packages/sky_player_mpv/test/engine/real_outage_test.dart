import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

final _isRecoverable = isA<Failed>().having(
  (it) => it.recoverable,
  'recoverable',
  isTrue,
);

// What a server can do to a film, on a real mpv with our patch. In real time, so
// it takes some minutes.
void main() {
  group('on a real mpv', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_outage');
      await makeFilms(films.path);
      await makeTracks(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    test(
      'a server that is gone for ten seconds costs a wait',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/film.mp4', '/hls/film.m3u8', '/dash/film.mpd'])
            () async {
              final it = await evening(films);
              await it.open(path);
              await it.until('it plays', () => it.position > 8);
              await it.server.goAway();
              final gone = Future<void>.delayed(const Duration(seconds: 10));
              await it.until('it stands', () => it.told.isNotEmpty);
              await gone;
              expect(it.told, hasLength(1), reason: '$it');
              expect(it.told.single.recoverable, isTrue, reason: '$it');
              expect(it.engine.current.state, PlaybackState.buffering);
              final stoodAt = it.position;
              await it.server.comeBack();
              await it.until('it plays on', () => it.position > stoodAt + 14);
              expect(it.told, hasLength(1), reason: '$it');
              expect(it.leftOut, isEmpty, reason: '$it');
              expect(it.leaps, isEmpty, reason: '$it');
              expect(await it.offSync(), lessThan(0.2), reason: '$it');
            }(),
        ]);
      },
    );

    for (final path in ['/film.mp4', '/hls/film.m3u8']) {
      test(
        'what is loaded can be gone back to while the server is away: $path',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          await it.open(path);
          await it.until('it plays', () => it.position > 8);
          await it.server.goAway();
          Future<void> goesTo(num second) async {
            final clock = Stopwatch()..start();
            await it.engine.seekTo(
              Duration(milliseconds: (second * 1000).round()),
            );
            await it.until(
              'it plays there',
              () => it.position > second + 0.3 && it.position < second + 3,
            );
            expect(clock.elapsed.inMilliseconds, lessThan(1500), reason: '$it');
          }

          await goesTo(it.position - 4);
          await it.until('it stands', () => it.told.isNotEmpty);
          final stoodAt = it.position;
          await goesTo(stoodAt - 4);
          await it.until('it stands again', () => it.position > stoodAt - 0.5);
          await it.server.comeBack();
          await it.until('it plays on', () => it.position > stoodAt + 5);
          expect(it.told, everyElement(_isRecoverable), reason: '$it');
          expect(it.leftOut, isEmpty, reason: '$it');
        },
      );
    }

    // FFmpeg leaves out a part that mpv gives up, and never asks for it again. So
    // mpv waits for a server that has no time for others either.
    Future<void> isBusyForLong(String path, {int seconds = 45}) async {
      final it = await evening(films, status: HttpStatus.serviceUnavailable);
      await it.open(path);
      await it.until('it plays', () => it.position > 8);
      it.server.refuses = (_) => true;
      final busy = Future<void>.delayed(Duration(seconds: seconds));
      await it.until('it stands', () => it.told.isNotEmpty);
      final stoodAt = it.position;
      await busy;
      it.server.refuses = (_) => false;
      num last = stoodAt;
      num longest = 0;
      num furthestBack = 0;
      await it.until('it plays on', () {
        final step = it.position - last;
        if (step > longest) longest = step;
        if (step < furthestBack) furthestBack = step;
        last = it.position;
        return last > stoodAt + 14;
      });
      expect(it.timesGivenUp + it.partsGivenUp, 0, reason: '$it');
      expect(longest, lessThan(1), reason: '$it');
      expect(furthestBack, greaterThan(-1), reason: '$it');
      expect(it.told, everyElement(_isRecoverable), reason: '$it');
      expect(await it.offSync(), lessThan(0.2), reason: '$it');
    }

    test(
      'one that is busy for long costs no part of a film over HLS',
      timeout: inRealTime,
      () => isBusyForLong('/hls/film.m3u8'),
    );

    // From five seconds on mpv tells of the leap.
    test(
      'nor one with long parts, and it does not go back',
      timeout: inRealTime,
      () async {
        await Directory('${films.path}/long').create();
        await makeWithFfmpeg(films.path, [
          ...['-f', 'lavfi', '-i', 'testsrc2=size=160x90:rate=25'],
          ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
          ...['-t', '60', '-c:v', 'libx264', '-preset', 'ultrafast'],
          ...['-pix_fmt', 'yuv420p', '-g', '50', '-c:a', 'aac'],
          ...['-f', 'hls', '-hls_time', '6', '-hls_playlist_type', 'vod'],
          ...['-hls_segment_filename', 'long/%d.ts', 'long/film.m3u8'],
        ]);
        await isBusyForLong('/long/film.m3u8', seconds: 25);
      },
    );

    test(
      'nor of one over DASH',
      timeout: inRealTime,
      () => isBusyForLong('/dash/film.mpd'),
    );

    // FFmpeg gives a DASH up for good after a hundred refusals: five seconds of a
    // buffer of two minutes. Here the server still has what came first.
    test(
      'nor does it end a film that it leaves again right after that',
      timeout: inRealTime,
      () async {
        await Directory('${films.path}/again').create();
        await makeWithFfmpeg(films.path, [
          ...['-f', 'lavfi', '-i', 'testsrc2=size=160x90:rate=25'],
          ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
          ...['-t', '1200', '-c:v', 'libx264', '-preset', 'ultrafast'],
          ...['-pix_fmt', 'yuv420p', '-g', '50', '-keyint_min', '50'],
          ...['-sc_threshold', '0', '-c:a', 'aac', '-ac', '2'],
          ...['-f', 'dash', '-seg_duration', '6', '-use_timeline', '0'],
          ...['-init_seg_name', r'init$RepresentationID$.mp4'],
          ...['-media_seg_name', r'$RepresentationID$-$Number$.m4s'],
          'again/film.mpd',
        ]);
        const path = '/again/film.mpd';
        final it = await evening(
          films,
          status: HttpStatus.serviceUnavailable,
          delay: const Duration(milliseconds: 40),
        );
        it.server.refuses = (path) => numberOf(path) >= 3;
        await it.engine.open(
          RemoteSource(
            uri: it.server.address.resolve(path),
            mediaType: MediaType.dash,
          ),
          budget: const BufferBudget(
            maxBytes: 64 << 20,
            minBuffer: Duration(seconds: 30),
            maxBuffer: Duration(seconds: 120),
            startBuffer: Duration(seconds: 1),
            afterRebuffer: Duration(seconds: 1),
            backBuffer: Duration(seconds: 30),
            diskCacheBytes: 0,
          ),
        );
        await it.until('mpv gives a part up', () => it.partsGivenUp > 0);
        it.server.refuses = (_) => false;
        await it.until('it is beyond it', () => it.position > 25);
        final at = it.position;
        it.server.refuses = (path) => numberOf(path) >= 0;
        await Future<void>.delayed(const Duration(seconds: 5));
        it.server.refuses = (_) => false;
        await it.until('it plays on', () => it.position > at + 15, atMost: 30);
        expect(it.told, everyElement(_isRecoverable), reason: '$it');
        expect(await it.offSync(), lessThan(0.2), reason: '$it');
      },
    );

    test(
      'a server that is gone for good costs a minute',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/film.mp4', '/hls/film.m3u8', '/dash/film.mpd'])
            () async {
              final it = await evening(films);
              await it.open(path);
              await it.until('it plays', () => it.position > 8);
              await it.server.goAway();
              await it.until('it stands', () => it.told.isNotEmpty);
              final stoodAt = it.position;
              final since = it.clock.elapsed;
              await it.until(
                'it has failed',
                () => it.engine.current.state == PlaybackState.failed,
                atMost: 80,
              );
              final took = (it.clock.elapsed - since).inMilliseconds / 1000;
              expect(took, closeTo(60, 3), reason: '$it');
              expect(it.told, hasLength(2), reason: '$it');
              expect(it.told.last.kind, FailureKind.network, reason: '$it');
              expect(it.told.last.recoverable, isFalse, reason: '$it');
              expect(it.position, closeTo(stoodAt, 0.3), reason: '$it');
            }(),
        ]);
      },
    );

    // One film at a time from here on: FFmpeg's lines all go to the first mpv
    // of a process, whichever film they are about.
    test(
      'a link that runs out is told as soon as the film stands',
      timeout: inRealTime,
      () async {
        // Of two seconds each. The first number is 0 for HLS, 1 for DASH.
        bool isLate(String path) => numberOf(path) >= 20;
        for (final path in ['/hls/film.m3u8', '/dash/film.mpd']) {
          for (final isSought in [false, true]) {
            // From the first late part on it refuses what it had sent before, too.
            var hasRunOut = false;
            final it = await evening(
              films,
              delay: const Duration(milliseconds: 100),
              refuses: (path) => hasRunOut |= isLate(path),
            );
            await it.open(path, start: Duration(seconds: isSought ? 5 : 30));
            await it.until('it plays', () => it.engine.current.clock.playing);
            if (isSought) {
              await Future<void>.delayed(const Duration(seconds: 2));
              unawaited(it.engine.seekTo(const Duration(seconds: 100)));
            }
            await it.until('it is told', () => it.told.isNotEmpty);
            expect(it.told.single, isRefusedForNow, reason: '$it');
            expect(
              it.position,
              isSought ? 100 : closeTo(39, 1.6),
              reason: '$it',
            );
            expect(it.stoodNow, lessThan(2), reason: '$it');
            expect(
              it.states,
              isNot(contains(PlaybackState.ended)),
              reason: '$it',
            );
            await it.end();
          }
        }
      },
    );

    // Each part may be the last one that isn't there. So they are left out, and
    // only the standing picture tells.
    test(
      'a film of which every later part is refused, and no other, fails in '
      'less than twenty seconds',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/hls/film.m3u8', '/dash/film.mpd'])
            for (final isSought in [false, true])
              () async {
                final it = await evening(
                  films,
                  delay: const Duration(milliseconds: 100),
                  refuses: (path) => numberOf(path) >= 20,
                );
                await it.open(
                  path,
                  start: Duration(seconds: isSought ? 5 : 30),
                );
                await it.until(
                  'it plays',
                  () => it.engine.current.clock.playing,
                );
                if (isSought) {
                  await Future<void>.delayed(const Duration(seconds: 2));
                  unawaited(it.engine.seekTo(const Duration(seconds: 100)));
                }
                await it.until('it has failed', () => it.isOver);
                expect(it.told.last.kind, FailureKind.expired, reason: '$it');
                expect(it.told.last.httpStatus, 403, reason: '$it');
                expect(it.told.last.recoverable, isFalse, reason: '$it');
                expect(it.stoodFor, lessThan(20), reason: '$path $it');
                expect(
                  it.states,
                  isNot(contains(PlaybackState.ended)),
                  reason: '$it',
                );
                await it.end();
              }(),
        ]);
      },
    );

    // The sound is small: curl has much more of it than of the picture.
    for (final type in ['mp4', 'webm']) {
      test(
        'nor is one with a file for each track, $type',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          await it.open(
            '/tracks/$type.mpd',
            start: const Duration(seconds: 30),
          );
          await it.until('it plays', () => it.position > 33);
          it.server.refuses = (_) => true;
          await it.server.goAway();
          await it.server.comeBack();
          // It plays what it has, and stands for a minute.
          await it.until('it has ended', () => it.isOver, atMost: 90);
          expect(it.told, hasLength(2), reason: '$it');
          for (final failure in it.told) {
            expect(failure.kind, FailureKind.expired, reason: '$it');
            expect(failure.httpStatus, 403, reason: '$it');
            expect(failure.recoverable, failure != it.told.last);
          }
          expect(it.stoodFor, closeTo(60, 2), reason: '$it');
          expect(it.position, inInclusiveRange(36, 48), reason: '$it');
        },
      );
    }

    test(
      'one with a file for each track goes on when the server is well again',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        await it.open('/tracks/mp4.mpd', start: const Duration(seconds: 30));
        await it.until('it plays', () => it.position > 33);
        it.server
          ..status = HttpStatus.serviceUnavailable
          ..refuses = (_) => true;
        await it.server.goAway();
        await it.server.comeBack();
        await Future<void>.delayed(const Duration(seconds: 30));
        expect(it.told.single.recoverable, isTrue, reason: '$it');
        final at = it.position;
        expect(at, inInclusiveRange(36, 48), reason: '$it');
        it.server.refuses = (_) => false;
        await it.until('it plays on', () => it.position > at + 15);
        expect(it.told, hasLength(1), reason: '$it');
        expect(await it.offSync(), lessThan(0.2), reason: '$it');
      },
    );

    // mpv goes to the film's last picture when it gets nothing from a place. For
    // a film in one file: real_refusal_test.dart.
    test(
      'a place that the server refuses is not the end',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/hls/film.m3u8', '/dash/film.mpd'])
            () async {
              final it = await evening(films);
              await it.open(path);
              await it.until('it plays', () => it.position > 1);
              it.server.refuses = (_) => true;
              await it.engine.seekTo(const Duration(seconds: 90));
              // It is asked for a minute whether that was for a while.
              await it.until('it is over', () => it.isOver, atMost: 75);
              expect(it.told, hasLength(2), reason: '$path $it');
              for (final failure in it.told) {
                expect(failure.kind, FailureKind.expired, reason: '$path $it');
                expect(failure.httpStatus, 403, reason: '$path $it');
                expect(failure.recoverable, failure != it.told.last);
              }
              expect(it.stoodFor, closeTo(60, 3), reason: '$path $it');
              expect(it.position, closeTo(90, 1), reason: '$path $it');
              // There it goes on once the server lets it.
              it.server.refuses = (_) => false;
              await it.open(path, start: const Duration(seconds: 90));
              await it.until('it plays there', () => it.position > 91);
            }(),
        ]);
      },
    );

    test(
      'nor is one that the server is too busy for',
      timeout: inRealTime,
      () async {
        final it = await evening(films, status: HttpStatus.serviceUnavailable);
        await it.open('/film.mp4');
        await it.until('it plays', () => it.position > 1);
        it.server.refuses = (_) => true;
        await it.engine.seekTo(const Duration(seconds: 90));
        await Future<void>.delayed(const Duration(seconds: 27));
        expect(it.isOver, isFalse, reason: '$it');
        it.server.refuses = (_) => false;
        await it.until('it plays there', () => it.position > 91, atMost: 15);
        expect(it.told.single.recoverable, isTrue, reason: '$it');
      },
    );

    test(
      'a film from a server without ranges fails where it broke off',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        it.server.sends = 0.4;
        await it.open('/film.mp4');
        await it.until('it plays', () => it.position > 1);
        await it.engine.setRate(2);
        await it.until('it has ended', () => it.isOver);
        expect(it.told.single.kind, FailureKind.wholeFileOnly, reason: '$it');
        expect(it.told.single.recoverable, isFalse, reason: '$it');
        expect(it.position, closeTo(48, 4), reason: '$it');
      },
    );

    test('and says so at once when it is to begin in the middle', () async {
      final it = await evening(films);
      it.server.sends = 1;
      await it.open('/film.mp4', start: const Duration(seconds: 60));
      await it.until('it has ended', () => it.isOver, atMost: 10);
      expect(it.told.single.kind, FailureKind.wholeFileOnly, reason: '$it');
      expect(it.told.single.recoverable, isFalse, reason: '$it');
      // The same link plays from its beginning.
      await it.open('/film.mp4');
      await it.until('it plays', () => it.position > 1);
    });

    test(
      'nor is one over then that never said how long it is',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        it.server
          ..sends = 0.1
          ..tellsLength = false;
        await it.open('/channel.ts', isLive: false);
        await it.until('it has ended', () => it.isOver, atMost: 30);
        expect(it.told.single.kind, FailureKind.wholeFileOnly, reason: '$it');
        expect(it.told.single.recoverable, isFalse, reason: '$it');
        expect(it.position, closeTo(12, 1), reason: '$it');
      },
    );

    // mpv keeps no cookie of a server for the next request. The app plays such a
    // film through its own proxy once it has heard of the refusal, so it has to
    // come soon, and with its number. One after another: FFmpeg's lines go to one
    // mpv in a process, the newest.
    test(
      'a server that wants its cookie back is told of as one that refuses',
      timeout: inRealTime,
      () async {
        for (final (path, status) in [
          ('/dash/film.mpd', 401),
          ('/hls/film.m3u8', 403),
          // It counts as a film in one file until mpv has looked into it.
          ('/hls/film.php', 401),
        ]) {
          final it = await evening(
            films,
            status: status,
            delay: const Duration(milliseconds: 150),
          );
          it.server
            ..wantsItsCookie = true
            ..writes['/hls/film.php'] = File('${films.path}/hls/film.m3u8')
                .readAsStringSync;
          await it.open(path);
          await it.until('it is told', () => it.told.isNotEmpty, atMost: 5);
          expect(it.told.single.httpStatus, status, reason: '$it');
          expect(it.told.single.recoverable, isFalse, reason: '$it');
          await it.end();
        }
      },
    );

    test(
      'a server that sends back for its cookie until it comes has the film played',
      timeout: inRealTime,
      () async {
        for (final path in ['/film.mp4', '/hls/film.m3u8']) {
          final it = await evening(films);
          it.server.sendsBackForItsCookie = true;
          await it.open(path);
          await it.until('it plays', () => it.position > 1);
          await it.engine.seekTo(const Duration(seconds: 40));
          await it.until('it plays on there', () => it.position > 41);
          expect(it.told, isEmpty, reason: '$it');
          // One with a cookie of its own goes through the app's proxy, which can
          // send both as one. The app has to hear of it at once.
          await it.open(path, headers: const {'Cookie': 'own=1'});
          await it.until('it is told', () => it.told.isNotEmpty, atMost: 5);
          expect(it.told.single.kind, FailureKind.network, reason: '$it');
          expect(it.told.single.httpStatus, 302, reason: '$it');
          expect(it.told.single.recoverable, isFalse, reason: '$it');
          await it.end();
        }
      },
    );

    // Of the picture alone. All the sound is there, and mpv plays that on.
    test('a picture that gets no further is no film', timeout: inRealTime, () async {
      Future<void> play(
        String path, {
        required int start,
        required bool Function(String path) refuses,
        required int status,
        required double end,
      }) async {
        final it = await evening(films, status: status);
        it.server
          ..most = 6 << 20
          ..writes['/apart.m3u8'] = soundApart('');
        await it.open(path, start: Duration(seconds: start));
        await it.until('it plays', () => it.position > start + 1);
        it.server.refuses = refuses;
        await it.until('it has ended', () => it.isOver, atMost: 30);
        expect(it.told.single.httpStatus, status, reason: '$it');
        expect(it.told.single.recoverable, isFalse, reason: '$it');
        expect(it.position, closeTo(end, 2), reason: '$it');
        await it.end();
      }

      // In a file of its own that has gone. With 403 the server would be asked
      // for a minute: the file is there, since a part of it has come.
      await play(
        '/tracks/mp4.mpd',
        start: 30,
        refuses: (path) => path.endsWith('video.mp4'),
        status: 404,
        end: 45,
      );
      // In parts.
      await play(
        '/apart.m3u8',
        start: 34,
        refuses: (path) => path.startsWith('/picture') && numberOf(path) > 21,
        status: 404,
        end: 44,
      );
    });

    test(
      'a picture that breaks off goes on in another quality',
      timeout: inRealTime,
      () async {
        // A line that is known: on a guess the film would go up to the other
        // quality by itself, just before this one breaks off.
        LineSpeed.shared = LineSpeed()..recall(20000000);
        addTearDown(() => LineSpeed.shared = LineSpeed());
        final it = await evening(films, status: 404);
        await it.open('/tracks/two.mpd', start: const Duration(seconds: 30));
        await it.until('it plays', () => it.position > 32);
        final broken = it.server.asked.lastWhere(
          (path) => path.endsWith('video.mp4') || path.endsWith('again.mp4'),
        );
        it.server.refuses = (path) => path == broken;
        await it.server.goAway();
        await it.server.comeBack();
        await it.until(
          'the picture breaks off',
          () => it.log.contains(': partial file'),
        );
        final other = it.engine.tracks.firstWhere(
          (track) => track.ref.type == TrackType.video && !track.selected,
        );
        await it.engine.selectTrack(other.ref);
        final at = it.position;
        // mpv had five seconds of the old one.
        await it.until('it plays on', () => it.position > at + 10);
        expect(it.told, isEmpty, reason: '$it');
        expect(await it.offSync(), lessThan(0.2), reason: '$it');
      },
    );

    test(
      'a part that always breaks off costs one wait',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        it.server.cuts = (path) => path.endsWith('0-21.m4s');
        await it.open('/dash/film.mpd', start: const Duration(seconds: 37));
        // mpv gives a server that is there twenty seconds.
        await it.until('it is over the hole', () => it.position > 47);
        expect(it.told.single.recoverable, isTrue, reason: '$it');
        // Opened again it would wait for that part once more.
        expect(
          it.server.asked.where((path) => path == '/dash/film.mpd'),
          hasLength(1),
          reason: '$it',
        );
        expect(it.partsGivenUp, 1, reason: '$it');
        expect(await it.offSync(), lessThan(0.2), reason: '$it');
      },
    );

    test(
      'sound whose server is gone costs nothing once it is turned off',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        final sound = FilmServer(films.path);
        await sound.comeBack();
        addTearDown(sound.goAway);
        it.server.writes['/apart.m3u8'] = soundApart('${sound.address}/');
        await it.open('/apart.m3u8');
        await it.until('it plays', () => it.position > 5);
        await sound.goAway();
        await it.until('mpv waits', () => it.log.contains('Lost the server'));
        expect(it.engine.current.clock.playing, isTrue, reason: '$it');
        await it.engine.selectTrack(const TrackRef.off(TrackType.audio));
        final at = it.position;
        await it.until('it plays on', () => it.position > at + 20, atMost: 30);
        expect(it.told, isEmpty, reason: '$it');
      },
    );

    test(
      'a part that is gone leaves picture and sound together',
      timeout: inRealTime,
      () async {
        for (final path in ['/hls/film.m3u8', '/dash/film.mpd']) {
          final it = await evening(
            films,
            status: 404,
            refuses: (path) => numberOf(path) == 10,
          );
          await it.open(path, start: const Duration(seconds: 12));
          await it.until('it is over the hole', () => it.position > 28);
          expect(await it.offSync(), lessThan(0.2), reason: '$it');
          expect(it.told, isEmpty, reason: '$it');
          final first = it.states.indexOf(PlaybackState.ready);
          expect(
            it.states.skip(first).toSet().difference({
              PlaybackState.ready,
              PlaybackState.buffering,
            }),
            isEmpty,
          );
          await it.end();
        }
      },
    );

    test(
      'a channel whose server hangs up three times goes on',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        await it.open('/channel', isLive: true);
        await it.until('it plays', () => it.engine.current.clock.playing);
        await it.until(
          'the server was asked for a fourth time and it plays',
          () =>
              it.server.asked.where((path) => path == '/channel').length >= 4 &&
              it.engine.current.clock.playing,
          atMost: 100,
        );
        expect(it.told, isNotEmpty, reason: '$it');
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
        expect(it.states, isNot(contains(PlaybackState.ended)), reason: '$it');
        expect(it.engine.current.isLive, isTrue);
      },
    );
  });
}
