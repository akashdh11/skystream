@Tags(['alone'])
library;

import 'dart:io';
import 'dart:math' show max;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

/// Films in many files whose server has no time for a while. A part that is given
/// up is one that the film leaves out, and a whole outage would cost many.
void main() {
  group('on a real mpv', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_busy_parts');
      await makeFilms(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    const outage = Duration(seconds: 45);

    Future<void> losesNothing(
      void Function(FilmServer server) goesDown, {
      BufferBudget? budget,
      Future<bool> Function(HttpRequest request)? before,
    }) async {
      final it = await evening(films, status: 503);
      it.server.takes = before;
      await (budget == null
          ? it.open('/hls/film.m3u8')
          : it.open('/hls/film.m3u8', budget: budget));
      await it.until('it plays', () => it.position > 8);
      goesDown(it.server);
      await Future<void>.delayed(outage);
      it.server
        ..takes = null
        ..refuses = (_) => false;
      await it.until('it is far beyond', () => it.position > 65, atMost: 80);
      expect(it.leftOut, isEmpty, reason: '$it');
      expect(it.leaps, isEmpty, reason: '$it');
      expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
      expect(await it.offSync(), lessThan(0.2), reason: '$it');
    }

    void isBusy(FilmServer server) => server.refuses = (_) => true;
    void hangsUp(FilmServer server) => server.takes = _hangUp;

    test(
      'a server that is busy costs no part of a film with a buffer',
      timeout: inRealTime,
      () => losesNothing(isBusy, budget: farAhead),
    );
    test(
      'a server that cuts all connections costs no part, with a buffer',
      timeout: inRealTime,
      () => losesNothing(hangsUp, budget: farAhead),
    );
    test(
      'nor of a film that stands meanwhile',
      timeout: inRealTime,
      () => losesNothing(hangsUp),
    );

    test(
      'one that sends us to another that cuts all costs no part either',
      timeout: inRealTime,
      () async {
        final other = FilmServer(films.path);
        await other.comeBack();
        addTearDown(other.goAway);
        await losesNothing(
          (_) => hangsUp(other),
          before: (request) async {
            final path = request.uri.path;
            if (numberOf(path) < 0) return false;
            await request.response.redirect(other.address.resolve(path));
            return true;
          },
          budget: farAhead,
        );
      },
    );

    // Many send each part to another of their machines, and one of them can be
    // down that has never answered.
    test(
      'one that sends us to a machine that is not there costs no part',
      timeout: inRealTime,
      () async {
        final nobody = await _whereNobodyIs();
        final it = await evening(films);
        // FFmpeg by itself asks for a part four times, and all at once.
        var asks = 0;
        it.server.takes = (request) async {
          final path = request.uri.path;
          if (numberOf(path) != 18 || ++asks > 5) return false;
          await request.response.redirect(nobody.resolve(path));
          return true;
        };
        await it.open('/hls/film.m3u8', budget: farAhead);
        await it.until('it is beyond it', () => it.position > 45, atMost: 80);
        expect(asks, 6, reason: '$it');
        expect(it.leftOut, isEmpty, reason: '$it');
        expect(it.stoodFor, lessThan(1), reason: '$it');
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
      },
    );
    test(
      'a part that always leads to such a machine is left out alone',
      timeout: inRealTime,
      () async {
        final nobody = await _whereNobodyIs();
        final it = await evening(films);
        it.server.takes = (request) async {
          final path = request.uri.path;
          if (numberOf(path) != 18) return false;
          await request.response.redirect(nobody.resolve(path));
          return true;
        };
        await it.open('/hls/film.m3u8', budget: farAhead);
        await it.until('it is beyond it', () => it.position > 50, atMost: 90);
        expect(
          it.leftOut,
          everyElement(contains('Segment 18 ')),
          reason: '$it',
        );
        expect(it.stoodFor, lessThan(1), reason: '$it');
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
      },
    );

    // As one that has what others asked for, and can't get the rest.
    test(
      'a server that is busy for what is new costs one part at most',
      timeout: inRealTime,
      () async {
        final it = await evening(films, status: 503);
        await it.open('/hls/film.m3u8', budget: farAhead);
        await it.until('it plays', () => it.position > 8);
        final last = it.server.asked.map(numberOf).reduce(max);
        it.server.refuses = (path) => numberOf(path) > last;
        await Future<void>.delayed(outage);
        it.server.refuses = (_) => false;
        await it.until('it is far beyond', () => it.position > 75);
        expect(it.leftOut.toSet().length, lessThan(2), reason: '$it');
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
      },
    );

    // Of a part it only says that it has no time. What had come tells more.
    test(
      'one that says for how long is asked for nothing before that',
      timeout: inRealTime,
      () async {
        final it = await evening(films, status: 503);
        await it.open('/hls/film.m3u8', budget: farAhead);
        await it.until('it plays', () => it.position > 8);
        final last = it.server.asked.map(numberOf).reduce(max);
        final told = <Duration>[];
        it.server.refuses = (path) {
          final isThere = numberOf(path) <= last;
          if (isThere) told.add(it.server.now);
          it.server.retryAfter = isThere ? 12 : null;
          return true;
        };
        await Future<void>.delayed(outage);
        it.server.refuses = (_) => false;
        final at = it.server.refusedAt;
        final next = at.where((at) => at > told.first).skip(1).first;
        expect(
          (next - told.first).inSeconds,
          greaterThan(10),
          reason: '$at, $told, $it',
        );
        await it.until('it is far beyond', () => it.position > 65);
        expect(it.leftOut, isEmpty, reason: '$it');
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
      },
    );

    test(
      'a part that the server never has time for is left out alone',
      timeout: inRealTime,
      () async {
        final it = await evening(films, status: 503);
        it.server.refuses = (path) => numberOf(path) == 18;
        await it.open('/hls/film.m3u8', budget: farAhead);
        await it.until('it is beyond it', () => it.position > 50, atMost: 150);
        expect(it.leftOut, isNotEmpty, reason: '$it');
        expect(
          it.leftOut,
          everyElement(contains('Segment 18 ')),
          reason: '$it',
        );
        expect(it.stoodFor, lessThan(1), reason: '$it');
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
      },
    );

    // Half of it had come, so it is the last one that did.
    test(
      'a long part that breaks off and then gets no time costs itself alone',
      timeout: inRealTime,
      () async {
        await Directory('${films.path}/long').create();
        await makeWithFfmpeg(films.path, [
          ...['-f', 'lavfi', '-i', 'testsrc2=size=160x90:rate=25'],
          ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
          ...['-t', '96', '-c:v', 'libx264', '-preset', 'ultrafast'],
          ...['-pix_fmt', 'yuv420p', '-g', '50', '-c:a', 'aac'],
          ...['-f', 'hls', '-hls_time', '12', '-hls_playlist_type', 'vod'],
          ...['-hls_segment_filename', 'long/%d.ts', 'long/film.m3u8'],
        ]);
        final it = await evening(films, status: 503);
        int asks(String path) =>
            it.server.asked.where((asked) => asked == path).length;
        it.server
          ..cuts = ((path) => numberOf(path) == 3)
          ..refuses = (path) => numberOf(path) == 3 && asks(path) > 1;
        await it.open('/long/film.m3u8', budget: farAhead);
        await it.until('it is beyond it', () => it.position > 60, atMost: 90);
        expect(it.partsGivenUp, 1, reason: '$it');
        expect(it.stoodFor, lessThan(2), reason: '$it');
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
        expect(await it.offSync(), lessThan(0.2), reason: '$it');
      },
    );

    test(
      'two of them in a row do not end a film with a small buffer',
      timeout: inRealTime,
      () async {
        final it = await evening(films, status: 503);
        it.server.refuses = (path) => const {18, 19}.contains(numberOf(path));
        await it.open('/hls/film.m3u8', start: const Duration(seconds: 28));
        await it.until('it is beyond them', () => it.position > 45, atMost: 90);
        expect(it.partsGivenUp, 2, reason: '$it');
        expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
        expect(await it.offSync(), lessThan(0.2), reason: '$it');
      },
    );

    // Then the app looks for another source.
    test(
      'one that has no time ever again costs a minute',
      timeout: inRealTime,
      () async {
        final it = await evening(films, status: 503);
        await it.open('/hls/film.m3u8');
        await it.until('it plays', () => it.position > 8);
        it.server.refuses = (_) => true;
        await it.until('it is over', () => it.isOver, atMost: 100);
        expect(it.engine.current.state, PlaybackState.failed, reason: '$it');
        expect(it.told.last.recoverable, isFalse, reason: '$it');
        expect(it.stoodFor, closeTo(60, 3), reason: '$it');
        expect(it.leftOut, isEmpty, reason: '$it');
      },
    );

    // What it waited for has left the list by then.
    test(
      'a channel goes on at the place of its list when its server has time again',
      timeout: inRealTime,
      () async {
        final it = await evening(films, status: 404);
        final time = Stopwatch()..start();
        int newest() => time.elapsed.inSeconds ~/ 2 + 6;
        it.server
          ..writes['/live.m3u8'] = () {
            final last = newest();
            return [
              '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2',
              '#EXT-X-MEDIA-SEQUENCE:${last - 5}',
              for (var i = last - 5; i <= last; i++)
                '#EXTINF:2.0,\nlater/$i.ts',
              '',
            ].join('\n');
          }
          ..refuses = (path) => numberOf(path) < newest() - 7;
        await it.open('/live.m3u8', isLive: true);
        await it.until('it plays', () => it.engine.current.clock.playing);
        await Future<void>.delayed(const Duration(seconds: 6));
        it.server.takes = (request) async {
          request.response.statusCode = 503;
          await request.response.close();
          return true;
        };
        await Future<void>.delayed(const Duration(seconds: 40));
        it.server.takes = null;
        final before = it.server.asked.length;
        final back = time.elapsed;
        await it.until(
          'it plays',
          () => it.engine.current.clock.playing,
          atMost: 20,
        );
        final asked = it.server.asked.skip(before).map(numberOf);
        printOnFailure('back at $back, plays at ${time.elapsed}, asks $asked');
        expect(asked.last, greaterThan(newest() - 8), reason: '$it');
        await Future<void>.delayed(const Duration(seconds: 6));
        expect(it.isOver, isFalse, reason: '$it');
        expect(it.engine.current.clock.playing, isTrue, reason: '$it');
      },
    );

    // It is out for as long as the server takes to answer.
    test(
      'a jump while it asks whether all is busy goes on at its place',
      timeout: inRealTime,
      () async {
        final it = await evening(films, status: 503);
        await it.open('/hls/film.m3u8');
        await it.until('it plays', () => it.position > 8);
        final last = it.server.asked.map(numberOf).reduce(max);
        it.server.refuses = (_) => true;
        // Of what had come, only a byte is asked for once more.
        int asksForOld() =>
            it.server.asked.where((path) => numberOf(path) == last).length;
        final before = asksForOld();
        await Future<void>.delayed(const Duration(seconds: 15));
        it.server.delay = const Duration(seconds: 3);
        await it.until('it asks', () => asksForOld() > before);
        await it.engine.seekTo(const Duration(seconds: 90));
        await Future<void>.delayed(const Duration(seconds: 5));
        it.server
          ..delay = Duration.zero
          ..refuses = (_) => false;
        await it.until('it goes on there', () => it.position > 93);
        expect(it.leftOut, isEmpty, reason: '$it');
      },
    );
  });
}

/// An address on this computer at which nobody listens.
Future<Uri> _whereNobodyIs() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return Uri.parse('http://127.0.0.1:$port');
}

/// Takes the request, and breaks the connection off.
Future<bool> _hangUp(HttpRequest request) async {
  final socket = await request.response.detachSocket(writeHeaders: false);
  socket.destroy();
  return true;
}
