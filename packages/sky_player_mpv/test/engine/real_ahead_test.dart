@Tags(['alone'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

/// The next film is opened while one still plays. It needs our own mpv.
void main() {
  group('on a real mpv', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_ahead');
      await makeFilms(films.path);
      await makeTracks(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// A film that plays, and the server that has the next one.
    Future<(Evening, FilmServer)> play([
      Map<String, String> headers = const {},
    ]) async {
      final it = await evening(films);
      final other = FilmServer(films.path);
      await other.comeBack();
      addTearDown(other.goAway);
      await it.open('/film.mp4', headers: headers);
      await it.until('it plays', () => it.position > 1);
      return (it, other);
    }

    /// [path] of [server] under another name than the film has that plays: with
    /// the same one the engine waits until it has read all of that.
    RemoteSource sourceOf(
      FilmServer server,
      String path, {
      Map<String, String> headers = const {},
      String host = 'localhost',
    }) {
      final uri = server.address.resolve(path).replace(host: host);
      return RemoteSource(
        uri: uri,
        mediaType: inferMediaType(uri: uri),
        headers: headers,
      );
    }

    Future<void> openNext(
      Evening it,
      RemoteSource source, {
      BufferBudget budget = farAhead,
      TrackPreferences preferences = const TrackPreferences(),
    }) => it.engine.open(
      source,
      start: Duration.zero,
      budget: budget,
      preferences: preferences,
    );

    /// How long the next film takes to its first picture, in seconds.
    Future<double> next(Evening it, RemoteSource source) async {
      final (time, before) = (Stopwatch()..start(), it.states.length);
      await openNext(it, source);
      await it.until(
        'the next one plays',
        () => it.states.skip(before).contains(PlaybackState.ready),
        atMost: 30,
      );
      return time.elapsedMilliseconds / 1000;
    }

    for (final path in [
      '/film.mp4',
      '/hls/film.m3u8',
      '/apart.m3u8',
      '/dash/film.mpd',
      '/tracks/two.mpd',
    ]) {
      test(
        'the next film is there at once, however late its server answers: $path',
        timeout: inRealTime,
        () async {
          final (it, other) = await play();
          other
            ..delay = const Duration(seconds: 1)
            ..writes['/apart.m3u8'] = soundApart('');
          final source = sourceOf(other, path);
          await it.engine.preload(source, budget: farAhead);
          await it.until('it is asked', () => other.asked.isNotEmpty);
          // The film that plays may need the only one that a server allows.
          await it.until(
            'it needs no connection',
            () => other.connections == 0,
            atMost: 25,
          );
          final asked = [...other.asked];
          expect(
            asked.map(numberOf).fold(0, (a, b) => a > b ? a : b),
            lessThan(9),
            reason: '$asked',
          );
          final before = it.states.length;
          final time = await next(it, source);
          stdout.writeln('AHEAD $path $time');
          expect(time, lessThan(path == '/tracks/two.mpd' ? 5 : 1.5));
          await it.until('it is beyond that', () => it.position > 14);
          expect(
            it.states.skip(before).where((it) => it == PlaybackState.buffering),
            // The last one goes up to its better quality, and mpv asks for all of
            // it anew then. That stands with this server, opened ahead or not.
            hasLength(lessThan(path == '/tracks/two.mpd' ? 3 : 2)),
            reason: '$it',
          );
          expect(it.told, isEmpty, reason: '$it');
          expect(await it.offSync(), lessThan(0.2), reason: '$it');
          // It reads as far ahead as a film that was opened just so, from a
          // server that is quicker than the film.
          other.delay = Duration.zero;
          await it.until(
            'it has forty seconds',
            () =>
                (it.engine.current.buffered - it.engine.current.clock.now)
                    .inSeconds >
                38,
            atMost: 40,
          );
          await it.engine.seekTo(const Duration(seconds: 90));
          await it.until('it is there', () => it.position > 91);
          expect(it.told, isEmpty, reason: '$it');
        },
      );
    }

    test(
      'neither server hears what the other is told',
      timeout: inRealTime,
      () async {
        final (it, other) = await play({
          'User-Agent': 'the first',
          'Referer': 'http://first.test/',
          'Cookie': 'first=1',
          'X-First': '1',
        });
        final source = sourceOf(other, '/film.mp4', headers: {'X-Next': '1'});
        final first = it.server.heard.length;
        await it.engine.preload(source, budget: farAhead);
        await it.until('it is asked', () => other.asked.isNotEmpty);
        await it.engine.seekTo(const Duration(seconds: 60));
        await it.until('it is there', () => it.position > 61);
        await next(it, source);
        await it.until('it is beyond it', () => it.position > 12);
        final (mine, others) = (it.server.heard.skip(first), other.heard);
        expect(mine, contains('user-agent: the first'));
        expect(mine.where((it) => it.contains('next')), isEmpty);
        expect(others, contains('x-next: 1'));
        expect(others.where((it) => it.contains('first')), isEmpty);
      },
    );

    for (final (name, breaks, mends) in [
      (
        'refuses it',
        (FilmServer it) => it.refuses = (_) => true,
        (FilmServer it) => it.refuses = (_) => false,
      ),
      (
        'does not have it',
        (FilmServer it) => it
          ..status = 404
          ..refuses = (_) => true,
        (FilmServer it) => it.refuses = (_) => false,
      ),
      (
        'does not answer',
        (FilmServer it) => it.delay = const Duration(minutes: 5),
        (FilmServer it) => it.delay = Duration.zero,
      ),
      (
        'sends a page in its place',
        (FilmServer it) => it.sendsPage = (_) => true,
        (FilmServer it) => it.sendsPage = (_) => false,
      ),
      (
        'breaks off',
        (FilmServer it) => it.cuts = (_) => true,
        (FilmServer it) => it.cuts = (_) => false,
      ),
    ]) {
      test(
        'the film plays on when the next one has a server that $name',
        timeout: inRealTime,
        () async {
          final (it, other) = await play();
          breaks(other);
          final source = sourceOf(other, '/film.mp4');
          final before = it.states.length;
          await it.engine.preload(source, budget: farAhead);
          await it.until('it is asked', () => other.asked.isNotEmpty);
          await Future<void>.delayed(const Duration(seconds: 6));
          expect(it.told, isEmpty, reason: '$it');
          expect(
            it.states.skip(before),
            everyElement(PlaybackState.ready),
            reason: '$it',
          );
          mends(other);
          await next(it, source);
          await it.until('it goes on', () => it.position > 3);
          expect(it.told, isEmpty, reason: '$it');
        },
      );
    }

    test(
      'what is not opened in the end costs nothing',
      timeout: inRealTime,
      () async {
        final (it, other) = await play();
        other.delay = const Duration(seconds: 3);
        final time = Stopwatch()..start();
        // Another one, while mpv waits for the first answer of this one.
        await it.engine.preload(sourceOf(other, '/film.mp4'), budget: farAhead);
        await it.until('it is asked', () => other.asked.isNotEmpty);
        await it.engine.preload(
          sourceOf(other, '/hls/film.m3u8'),
          budget: farAhead,
        );
        await it.until(
          'the other one is asked',
          () => other.asked.contains('/hls/film.m3u8'),
          atMost: 2,
        );
        // Another film.
        await next(it, sourceOf(it.server, '/hls/film.m3u8'));
        await it.until('nobody asks', () => other.connections == 0, atMost: 4);
        await it.engine.preload(sourceOf(other, '/film.mp4'), budget: farAhead);
        await it.engine.stop();
        await it.until('nobody asks', () => other.connections == 0, atMost: 4);
        await next(it, sourceOf(it.server, '/hls/film.m3u8'));
        await it.engine.preload(sourceOf(other, '/film.mp4'), budget: farAhead);
        time.reset();
        await it.end();
        expect(time.elapsedMilliseconds, lessThan(1500));
        await it.until('nobody asks', () => other.connections == 0, atMost: 4);
      },
    );

    test(
      'a film that was opened ahead waits for its server like any other',
      timeout: inRealTime,
      () async {
        final (it, other) = await play();
        final source = sourceOf(other, '/film.mp4');
        await it.engine.preload(source, budget: farAhead);
        await it.until('it is asked', () => other.asked.isNotEmpty);
        await it.until('it rests', () => other.connections == 0, atMost: 25);
        await next(it, source);
        await it.until('it plays', () => it.position > 2);
        other.refuses = (_) => true;
        await it.engine.seekTo(const Duration(seconds: 70));
        await it.until('it is told', () => it.told.isNotEmpty);
        expect(it.told.single, isRefusedForNow, reason: '$it');
        await Future<void>.delayed(const Duration(seconds: 7));
        other.refuses = (_) => false;
        await it.until('it goes on', () => it.position > 72, atMost: 15);
        // And once more with a film that comes the usual way.
        await next(it, sourceOf(it.server, '/hls/film.m3u8'));
        await it.until('it plays', () => it.position > 3);
        expect(it.told, hasLength(1), reason: '$it');
      },
    );

    // What is there is played before the rest comes, and nothing runs then.
    for (final (path, rate) in [
      ('/two.m3u8', 3000000),
      ('/film.mp4', 14000000),
      ('/tracks/two.mpd', 24000000),
    ]) {
      test(
        'the next film goes on over a line that is hardly enough: $path',
        timeout: inRealTime,
        () async {
          final (it, other) = await play();
          other
            ..rate = rate
            ..writes['/two.m3u8'] = () =>
                '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=500000\nhls/film.m3u8\n'
                '#EXT-X-STREAM-INF:BANDWIDTH=900000\npicture/film.m3u8\n';
          final source = sourceOf(other, path);
          await it.engine.preload(source, budget: farAhead);
          await it.until('it is asked', () => other.asked.isNotEmpty);
          // This server doesn't notice when a slow answer isn't wanted any more.
          await Future<void>.delayed(const Duration(seconds: 8));
          await next(it, source);
          await it.until('it goes on', () => it.position > 12, atMost: 30);
          expect(it.told, isEmpty, reason: '$it');
        },
      );
    }

    test(
      'a server that takes the second request for a second viewer loses nothing',
      timeout: inRealTime,
      () async {
        for (final wait in [2500, 6000]) {
          final (it, other) = await play();
          other.delay = const Duration(seconds: 9);
          var asked = 0;
          other.refuses = (_) => ++asked == 2;
          final source = sourceOf(other, '/film.mp4');
          await it.engine.preload(source, budget: farAhead);
          await it.until('it is asked', () => other.asked.isNotEmpty);
          await Future<void>.delayed(Duration(milliseconds: wait));
          final time = await next(it, source);
          stdout.writeln('AHEAD late, after $wait ms: $time');
          expect(it.told, isEmpty, reason: '$it');
        }
      },
    );

    test(
      'a server that can only send all of a film loses nothing',
      timeout: inRealTime,
      () async {
        final (it, other) = await play();
        final film = File('${films.path}/film.mp4');
        var lines = 0;
        // It ends a connection that takes nothing for ten seconds.
        other.takes = (request) async {
          final line = await request.response.detachSocket(writeHeaders: false);
          lines++;
          unawaited(line.done.then((_) {}, onError: (_) {}));
          line
            ..listen((_) {}, onError: (_) {})
            ..write('HTTP/1.1 200 OK\r\nContent-Length: ${film.lengthSync()}')
            ..write('\r\nContent-Type: video/mp4\r\n\r\n');
          try {
            await for (final some in film.openRead()) {
              line.add(some);
              await line.flush().timeout(const Duration(seconds: 10));
            }
            await line.close();
          } on Object {
            line.destroy();
          }
          lines--;
          return true;
        };
        final source = sourceOf(other, '/film.mp4');
        await it.engine.preload(source, budget: farAhead);
        await it.until('it is asked', () => other.asked.isNotEmpty);
        await it.until('it has let go', () => lines == 0, atMost: 8);
        final time = await next(it, source);
        stdout.writeln('AHEAD whole $time');
        await it.until('it plays on', () => it.position > 25, atMost: 40);
        expect(it.told, isEmpty, reason: '$it');
      },
    );

    for (final path in ['/hls/film.m3u8', '/dash/film.mpd']) {
      test(
        'neither does one that sends the parts of a film only as a whole: $path',
        timeout: inRealTime,
        () async {
          final (it, other) = await play();
          other
            ..sendsWhole = true
            // A part is still on its way when enough of the film is there.
            ..rate = 30000000;
          final source = sourceOf(other, path);
          await it.engine.preload(source, budget: farAhead);
          await it.until('it is asked', () => other.asked.length > 1);
          await it.until(
            'it needs no connection',
            () => other.connections == 0,
            atMost: 25,
          );
          final time = await next(it, source);
          stdout.writeln('AHEAD whole parts $path $time');
          expect(time, lessThan(1.5));
          await it.until('it is beyond that', () => it.position > 14);
          final parts = other.asked.where((it) => numberOf(it) >= 0).toList();
          expect(parts.toSet(), hasLength(parts.length), reason: '$parts');
          expect(it.told, isEmpty, reason: '$it');
        },
      );
    }

    test(
      'a part that is not there yet has all its time from the change on',
      timeout: inRealTime,
      () async {
        final (it, other) = await play();
        other.statusOf = (path) =>
            path == '/hls/3.ts' ? HttpStatus.serviceUnavailable : null;
        other.refuses = (path) => path == '/hls/3.ts';
        final source = sourceOf(other, '/hls/film.m3u8');
        await it.engine.preload(source, budget: farAhead);
        await it.until('it is asked', () => other.refusedAt.isNotEmpty);
        await Future<void>.delayed(const Duration(seconds: 23));
        await next(it, source);
        await Future<void>.delayed(const Duration(seconds: 5));
        other.refuses = (_) => false;
        await it.until('it goes on', () => it.position > 12, atMost: 30);
        expect(it.leftOut, isEmpty, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
      },
    );

    test(
      'many films, each opened ahead of the last one',
      timeout: inRealTime,
      () async {
        final (it, other) = await play();
        for (var n = 0; n < 40; n++) {
          final path = ['/film.mp4', '/hls/film.m3u8', '/dash/film.mpd'][n % 3];
          final source = sourceOf(
            other,
            path,
            host: n.isEven ? 'localhost' : '127.0.0.1',
          );
          final asked = other.asked.length;
          await it.engine.preload(source, budget: farAhead);
          await it.until('it begins', () => other.asked.length > asked);
          // Also in the middle of it.
          await Future<void>.delayed(Duration(milliseconds: 40 * (n % 7)));
          await next(it, source);
        }
        expect(it.told, isEmpty, reason: '$it');
        await it.engine.stop();
        await it.until('nobody asks', () => other.connections == 0, atMost: 4);
      },
    );
  });
}
