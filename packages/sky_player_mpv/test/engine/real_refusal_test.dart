@Tags(['alone'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

/// Some file hosts count what is asked of them, as each jump does, and refuse
/// everything for up to a minute once it was too much.
void main() {
  group('on a real mpv', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_refusal');
      await makeFilms(films.path);
      // Its list of places is at its end, so that a jump asks for that first.
      await makeWithFfmpeg(films.path, [
        ...['-i', 'film.mp4', '-c', 'copy', 'film.mkv'],
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// A film that has played for some seconds and is there for forty more, when
    /// its server cuts it off and refuses it with [status].
    Future<Evening> refused({int status = 403, int? retryAfter}) async {
      final it = await evening(films, status: status);
      await it.open('/film.mp4', budget: farAhead);
      await it.until('it plays', () => it.position > 5);
      it.server
        ..retryAfter = retryAfter
        ..refuses = (_) => true;
      await it.server.goAway();
      await it.server.comeBack();
      await it.until('it is refused', () => it.server.refusedAt.isNotEmpty);
      return it;
    }

    /// The seconds between what the server has refused.
    List<double> pauses(Evening it) => [
      for (var i = 1; i < it.server.refusedAt.length; i++)
        (it.server.refusedAt[i] - it.server.refusedAt[i - 1]).inMilliseconds /
            1000,
    ];

    test(
      'a server that refuses for half a minute costs nothing while there is '
      'more of the film',
      timeout: inRealTime,
      () async {
        final it = await refused();
        await it.until('it is told', () => it.told.isNotEmpty, atMost: 2);
        expect(it.told.single, isRefusedForNow, reason: '$it');
        await Future<void>.delayed(const Duration(seconds: 28));
        it.server.refuses = (_) => false;
        expect(pauses(it), [
          for (final pause in [0.5, 1, 5, 10]) closeTo(pause, 0.4),
        ], reason: '$it');
        await it.until('it is beyond what it had', () => it.position > 70);
        expect(it.hasStood, isFalse, reason: '$it');
        expect(it.told, hasLength(1), reason: '$it');
        expect(await it.offSync(), lessThan(0.2), reason: '$it');
      },
    );

    test(
      'a film in parts, too, waits for a server that refuses all of it',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/hls/film.m3u8', '/dash/film.mpd'])
            () async {
              final it = await evening(films);
              await it.open(path, budget: farAhead);
              await it.until('it plays', () => it.position > 5);
              it.server.refuses = (_) => true;
              await it.until('it is told', () => it.told.isNotEmpty);
              expect(it.told.single, isRefusedForNow, reason: '$path $it');
              await Future<void>.delayed(const Duration(seconds: 25));
              // Three for the part, one that tells what it is, and at 8 and 18 s.
              expect(
                it.server.refusedAt.length,
                inInclusiveRange(5, 8),
                reason: '$path $it',
              );
              it.server.refuses = (_) => false;
              await it.until('it is beyond it', () => it.position > 70);
              expect(it.leftOut, isEmpty, reason: '$path $it');
              expect(it.leaps, isEmpty, reason: '$path $it');
              expect(it.hasStood, isFalse, reason: '$path $it');
              expect(it.told, hasLength(1), reason: '$path $it');
              expect(await it.offSync(), lessThan(0.2), reason: '$path $it');
            }(),
        ]);
      },
    );

    test(
      'a second jump while it refuses waits as the first one did',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/film.mp4', '/hls/film.m3u8', '/dash/film.mpd'])
            () async {
              final it = await evening(films);
              await it.open(path);
              await it.until('it plays', () => it.position > 1);
              it.server.refuses = (_) => true;
              await it.engine.seekTo(const Duration(seconds: 60));
              await it.until('it is told', () => it.told.isNotEmpty);
              await Future<void>.delayed(const Duration(seconds: 3));
              await it.engine.seekTo(const Duration(seconds: 90));
              await Future<void>.delayed(const Duration(seconds: 1));
              final asked = it.server.refusedAt.length;
              await Future<void>.delayed(const Duration(seconds: 11));
              // Every five seconds, and not only when it is time by the table.
              expect(
                it.server.refusedAt.length - asked,
                inInclusiveRange(2, 4),
                reason: '$path $it',
              );
              expect(it.position, closeTo(90, 1), reason: '$path $it');
              it.server.refuses = (_) => false;
              await it.until('it is there', () => it.position > 92, atMost: 12);
              expect(it.isOver, isFalse, reason: '$path $it');
              expect(await it.offSync(), lessThan(0.2), reason: '$path $it');
            }(),
        ]);
      },
    );

    test(
      'a jump that it refuses lands once it lets us in again',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/film.mkv', '/film.mp4', '/channel.ts'])
            () async {
              final it = await evening(films);
              await it.open(path);
              await it.until('it plays', () => it.position > 1);
              it.server.refuses = (_) => true;
              await it.engine.seekTo(const Duration(seconds: 90));
              await Future<void>.delayed(const Duration(seconds: 18));
              expect(it.told.single, isRefusedForNow, reason: '$path $it');
              expect(it.engine.current.state, PlaybackState.buffering);
              expect(it.position, closeTo(90, 1), reason: '$path $it');
              // At once, and every five seconds.
              expect(it.server.refusedAt.length, inInclusiveRange(4, 7));
              it.server.refuses = (_) => false;
              await it.until('it is there', () => it.position > 92, atMost: 12);
              expect(it.isOver, isFalse, reason: '$path $it');
              expect(it.told, hasLength(1), reason: '$path $it');
              expect(await it.offSync(), lessThan(0.2), reason: '$path $it');
            }(),
        ]);
      },
    );

    test(
      'nobody asks for a film that is paused, and it is asked for at once when '
      'it goes on',
      timeout: inRealTime,
      () async {
        final it = await refused();
        await Future<void>.delayed(const Duration(seconds: 2));
        await it.engine.pause();
        await Future<void>.delayed(const Duration(seconds: 1));
        final asked = it.server.refusedAt.length;
        await Future<void>.delayed(const Duration(seconds: 25));
        expect(it.server.refusedAt, hasLength(asked), reason: '$it');
        it.server.refuses = (_) => false;
        final all = it.server.asked.length;
        await it.engine.play();
        await it.until(
          'it is asked for',
          () => it.server.asked.length > all,
          atMost: 1,
        );
        await it.until(
          'it is beyond what it had',
          () => it.position > 70,
          atMost: 75,
        );
        expect(it.hasStood, isFalse, reason: '$it');
        expect(it.told.single, isRefusedForNow, reason: '$it');
      },
    );

    // An MKV has its index at the end, and asks for it at the first far jump.
    for (final path in ['/film.mkv', '/film.mp4']) {
      test(
        'a server that takes one connection, and counts it for a second after '
        'its end, costs a jump in $path no more than that',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          final film = await File('${films.path}$path').readAsBytes();
          Socket? taken;
          var refused = 0;
          Duration? last;
          it.server.takes = (request) async {
            final response = request.response;
            if (taken != null ||
                last != null && it.server.now - last! < _second) {
              refused++;
              response.statusCode = 403;
              await response.close();
              return true;
            }
            final from = int.parse(
              RegExp(r'\d+').firstMatch('${request.headers['range']}')![0]!,
            );
            response
              ..statusCode = 206
              ..persistentConnection = false
              ..contentLength = film.length - from;
            response.headers.set(
              'Content-Range',
              'bytes $from-${film.length - 1}/${film.length}',
            );
            // Only the socket tells when the player has left it.
            final socket = taken = await response.detachSocket();
            void isGone() {
              if (taken != socket) return;
              taken = null;
              last = it.server.now;
              socket.destroy();
            }

            socket
              ..listen((_) {}, onDone: isGone, onError: (_) => isGone())
              ..done.ignore();
            for (
              var at = from;
              at < film.length && taken == socket;
              at += 1 << 15
            ) {
              socket.add(film.sublist(at, min(film.length, at + (1 << 15))));
              await Future<void>.delayed(const Duration(milliseconds: 8));
            }
            isGone();
            return true;
          };
          await it.open(path);
          await it.until('it plays', () => it.position > 5);
          for (final place in [100, 60]) {
            final before = refused;
            final clock = Stopwatch()..start();
            await it.engine.seekTo(Duration(seconds: place));
            await it.until(
              'it is at $place',
              () =>
                  it.engine.current.state == PlaybackState.ready &&
                  it.position > place + 0.2,
              atMost: 20,
            );
            // ignore: avoid_print
            print(
              'MEASURED $path to $place: ${clock.elapsedMilliseconds} ms, '
              '${refused - before} refused',
            );
            expect(refused, greaterThan(before), reason: '$it');
            expect(clock.elapsedMilliseconds, lessThan(4500), reason: '$it');
          }
          expect(it.isOver, isFalse, reason: '$it');
        },
      );
    }

    for (final (path, what) in [
      for (final path in ['/film.mkv', '/film.mp4']) (path, path),
      ('/hls/film.m3u8', 'every address of an HLS film'),
      ('/hls/film.m3u8', '.ts'),
      ('/dash/film.mpd', '.m4s'),
    ]) {
      test(
        'a page in place of $what is told soon, as a link that is gone',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          it.server.rate = 6000000;
          await it.open(path);
          await it.until('it plays', () => it.position > 3);
          it.server.sendsPage = (path) =>
              what.startsWith('every') || path.endsWith(what);
          final clock = Stopwatch()..start();
          await it.engine.seekTo(const Duration(seconds: 100));
          await it.until('it has failed', () => it.isOver, atMost: 70);
          // ignore: avoid_print
          print('MEASURED a page for $path: ${clock.elapsedMilliseconds} ms');
          expect(clock.elapsedMilliseconds, lessThan(8000), reason: '$it');
          expect(it.told.last.kind, FailureKind.expired, reason: '$it');
          expect(it.told.last.recoverable, isFalse, reason: '$it');
          expect(it.position, closeTo(100, 1), reason: '$it');
        },
      );
    }

    for (final (path, what) in [
      ('/hls/film.m3u8', '.ts'),
      ('/dash/film.mpd', '.m4s'),
    ]) {
      for (final start in [0, 100]) {
        test(
          'pages in place of $what from the start at $start are no film that is '
          'over',
          timeout: inRealTime,
          () async {
            final it = await evening(films);
            it.server.sendsPage = (path) => path.endsWith(what);
            await it.open(path, start: Duration(seconds: start));
            await it.until('it has failed', () => it.isOver, atMost: 70);
            expect(it.told.last.recoverable, isFalse, reason: '$it');
            expect(it.position, closeTo(start, 1), reason: '$it');
          },
        );
      }
    }

    for (final path in ['/film.mkv', '/hls/film.m3u8', '/dash/film.mpd']) {
      test(
        'a page that stands in place of $path for two seconds costs no film',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          it.server.rate = 6000000;
          await it.open(path);
          await it.until('it plays', () => it.position > 3);
          it.server.sendsPage = (_) => true;
          await it.engine.seekTo(const Duration(seconds: 100));
          await Future<void>.delayed(const Duration(seconds: 2));
          it.server.sendsPage = (_) => false;
          await it.until('it is there', () => it.position > 102, atMost: 15);
          expect(it.isOver, isFalse, reason: '$it');
        },
      );
    }

    test(
      'a film whose link is dead fails after a minute of standing, and its '
      'picture stays until it opens again',
      timeout: inRealTime,
      () async {
        // In its last tenth it could pass for one that is over.
        await Future.wait([
          for (final start in [30, 96])
            () async {
              final it = await evening(films);
              await it.open('/film.mp4', start: Duration(seconds: start));
              await it.until('it plays', () => it.position > start + 3);
              final width = await it.widthShown;
              expect(width, greaterThan(100));
              it.server.refuses = (_) => true;
              await it.server.goAway();
              await it.server.comeBack();
              await it.until('it has failed', () => it.isOver, atMost: 90);
              expect(it.told.first, isRefusedForNow, reason: '$it');
              expect(it.told.last.kind, FailureKind.expired, reason: '$it');
              expect(it.told.last.httpStatus, 403, reason: '$it');
              expect(it.told.last.recoverable, isFalse, reason: '$it');
              expect(it.told, hasLength(2), reason: '$it');
              expect(it.engine.current.state, PlaybackState.failed);
              expect(it.stoodFor, closeTo(60, 2), reason: '$it');
              await Future<void>.delayed(const Duration(seconds: 1));
              final asked = it.server.asked.length;
              await Future<void>.delayed(const Duration(seconds: 4));
              expect(it.server.asked, hasLength(asked), reason: '$it');
              expect(await it.widthShown, width, reason: '$it');
              it.server
                ..refuses = ((_) => false)
                ..delay = const Duration(seconds: 1);
              final position = it.engine.current.clock.now;
              await it.open('/film.mp4', start: position, keepPicture: true);
              await Future<void>.delayed(const Duration(milliseconds: 500));
              expect(it.engine.current.state, PlaybackState.opening);
              expect(await it.widthShown, width, reason: '$it');
              await it.until(
                'it plays on',
                () =>
                    it.engine.current.state == PlaybackState.ready &&
                    it.position > position.inSeconds + 1,
              );
              await it.engine.stop();
              expect(await it.widthShown, isNull, reason: '$it');
            }(),
        ]);
      },
    );

    test(
      'one that is refused before its first picture fails at once',
      () async {
        final it = await evening(films);
        it.server.refuses = (_) => it.server.asked.length > 1;
        await it.open('/film.mp4', start: const Duration(seconds: 90));
        await it.until('it has failed', () => it.isOver, atMost: 5);
        expect(it.server.refusedAt, isNotEmpty, reason: '$it');
        expect(it.told.single.kind, FailureKind.expired, reason: '$it');
        expect(it.told.single.recoverable, isFalse, reason: '$it');
      },
    );

    test(
      'a film plays on over new connections, from the byte that is missing',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in [
            ...['/film.mp4', '/film.mkv', '/channel.ts'],
            ...['/hls/film.m3u8', '/dash/film.mpd'],
          ])
            () async {
              final it = await evening(films);
              await it.open(path);
              await it.until('it plays', () => it.position > 3);
              final asked = it.server.asked.length;
              for (var i = 0; i < 8; i++) {
                await it.client.command(const ['curl-ask', 'anew']);
                await Future<void>.delayed(Duration(milliseconds: 90 << i));
              }
              await it.until('it is far beyond', () => it.position > 40);
              expect(it.hasStood, isFalse, reason: '$path $it');
              if (path.startsWith('/film')) {
                expect(it.server.asked.length, greaterThan(asked + 3));
              }
              expect(it.told, isEmpty, reason: '$path $it');
              expect(it.leaps, isEmpty, reason: '$path $it');
              expect(it.leftOut, isEmpty, reason: '$path $it');
              expect(await it.offSync(), lessThan(0.2), reason: '$path $it');
            }(),
        ]);
      },
    );

    test(
      'a server that is silent over IPv6 once, and refuses all over IPv4, costs '
      'nothing',
      timeout: inRealTime,
      () async {
        await Future.wait([
          for (final path in ['/film.mkv', '/hls/film.m3u8'])
            () async {
              final it = await evening(films, isOnBoth: true);
              it.server.most = path == '/film.mkv' ? 1 << 20 : null;
              await it.open(path, budget: farAhead);
              await it.until('it plays', () => it.position > 3);
              it.server
                ..silentOver = InternetAddressType.IPv6
                ..refusesOver = InternetAddressType.IPv4;
              await it.until(
                'it is refused',
                () => it.server.refusedAt.isNotEmpty,
              );
              it.server.silentOver = null;
              await it.until('it is far beyond', () => it.position > 60);
              // Once is enough to know better.
              expect(it.server.refusedAt, hasLength(1), reason: '$path $it');
              expect(it.stoodFor, lessThan(0.5), reason: '$path $it');
              expect(it.leftOut, isEmpty, reason: '$path $it');
              expect(it.leaps, isEmpty, reason: '$path $it');
              expect(await it.offSync(), lessThan(0.2), reason: '$path $it');
            }(),
        ]);
      },
    );

    test(
      'one that can only come as a whole keeps its connection',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        it.server.sendsWhole = true;
        await it.open('/film.mp4');
        await it.until('it plays', () => it.position > 3);
        final asked = it.server.asked.length;
        for (var i = 0; i < 4; i++) {
          await it.client.command(const ['curl-ask', 'anew']);
          await Future<void>.delayed(const Duration(seconds: 2));
        }
        await it.until('it is beyond', () => it.position > 20);
        expect(it.server.asked, hasLength(asked), reason: '$it');
        expect(it.hasStood, isFalse, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
      },
    );

    test(
      'a busy server is left alone for as long as it says',
      timeout: inRealTime,
      () async {
        final it = await refused(status: 503, retryAfter: 12);
        await Future<void>.delayed(const Duration(seconds: 10));
        expect(it.server.refusedAt, hasLength(1), reason: '$it');
        it.server.refuses = (_) => false;
        await it.until('it is beyond what it had', () => it.position > 70);
        expect(it.hasStood, isFalse, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
      },
    );
  });
}

const _second = Duration(seconds: 1);
