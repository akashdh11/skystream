@Tags(['alone'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

/// A film whose qualities are on two servers, of which one is dead, or dies.
void main() {
  group('on a real mpv, a film', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_two');
      await makeFilms(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// The film [it] plays, and the other server that has all of it, too.
    Future<(Evening, FilmServer)> two() async {
      final it = await evening(films);
      final other = FilmServer(films.path);
      await other.comeBack();
      addTearDown(other.goAway);
      return (it, other);
    }

    /// Lists the qualities by the bits a second they need.
    String master(List<(int, Uri)> qualities) => [
      '#EXTM3U',
      for (final (rate, uri) in qualities)
        '#EXT-X-STREAM-INF:BANDWIDTH=$rate,RESOLUTION='
            '${rate > 2000000 ? '480x272' : '160x96'},'
            'CODECS="avc1.42c015,mp4a.40.2"\n$uri',
      '',
    ].join('\n');

    /// The playlist of the film with its parts in the folder [parts].
    String list(Uri parts) =>
        File('${films.path}/hls/film.m3u8')
            .readAsLinesSync()
            .map((line) {
              return line.isEmpty || line.startsWith('#')
                  ? line
                  : '${parts.resolve(line)}';
            })
            .join('\n');

    /// The film with the sound apart, and all of it on each of [servers].
    String apart(List<Uri> servers) => [
      '#EXTM3U',
      for (final (n, uri) in servers.indexed)
        '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="$n",NAME="b",DEFAULT=YES,'
            'AUTOSELECT=YES,URI="${uri.resolve('/sound/film.m3u8')}"',
      for (final (n, uri) in servers.indexed)
        '#EXT-X-STREAM-INF:BANDWIDTH=${3000000 ~/ (n + 1)},AUDIO="$n",'
            'CODECS="avc1.42c00b,mp4a.40.2"\n'
            '${uri.resolve('/picture/film.m3u8')}',
      '',
    ].join('\n');

    /// A film for DASH with a picture from each of [pictures] and the sound from
    /// each of [sounds].
    String manifest(List<Uri> pictures, List<Uri> sounds) {
      String one(int id, String codecs, int rate, Uri uri, int number) =>
          '<Representation id="$number" bandwidth="$rate" codecs="$codecs">'
          '<BaseURL>$uri</BaseURL><SegmentTemplate timescale="1" duration="2" '
          'initialization="init$id.mp4" media="$id-\$Number\$.m4s" '
          'startNumber="1"/></Representation>';

      return [
        '<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" ',
        'type="static" mediaPresentationDuration="PT120S" minBufferTime="PT2S" ',
        'profiles="urn:mpeg:dash:profile:isoff-live:2011"><Period>',
        '<AdaptationSet contentType="video" mimeType="video/mp4">',
        for (final (n, uri) in pictures.indexed)
          one(0, 'avc1.42c015', 3000000 ~/ (n + 1), uri, n),
        '</AdaptationSet>',
        for (final (n, uri) in sounds.indexed) ...[
          '<AdaptationSet contentType="audio" mimeType="audio/mp4" lang="en">',
          one(1, 'mp4a.40.2', 128000, uri, 9 + n),
          '</AdaptationSet>',
        ],
        '</Period></MPD>',
      ].join();
    }

    /// Opens the film, which then plays within so many seconds.
    Future<void> plays(Evening it, String path, {required num within}) async {
      final time = Stopwatch()..start();
      await it.open(path);
      await it.until('it plays', () => it.position > 1, atMost: 40);
      printOnFailure('$it');
      expect(it.told.whereType<Failed>(), isEmpty);
      expect(time.elapsedMilliseconds / 1000, lessThan(within));
    }

    for (final isSilent in [false, true]) {
      final how = isSilent ? 'is silent' : 'is gone';
      final within = isSilent ? 14 : 6;
      Future<void> die(FilmServer server) async {
        if (!isSilent) return server.goAway();
        server.forgets = (_) => true;
      }

      group('opens with the quality that is there if the server', () {
        test('of the other\'s playlist $how', timeout: inRealTime, () async {
          final (it, other) = await two();
          final uri = other.address.resolve('/hls/film.m3u8');
          await die(other);
          it.server.writes['/two.m3u8'] = () => master([
            (3000000, uri),
            (900000, it.server.address.resolve('/hls/film.m3u8')),
          ]);
          await plays(it, '/two.m3u8', within: within);
        });

        test('of the other\'s parts $how', timeout: inRealTime, () async {
          final (it, other) = await two();
          final own = it.server.address;
          final parts = other.address.resolve('/hls/');
          await die(other);
          it.server.writes['/a.m3u8'] = () => list(parts);
          it.server.writes['/b.m3u8'] = () => list(own.resolve('/hls/'));
          it.server.writes['/two.m3u8'] = () => master([
            (4000000, own.resolve('/a.m3u8')),
            (3000000, own.resolve('/a.m3u8?2')),
            (900000, own.resolve('/b.m3u8')),
          ]);
          await plays(it, '/two.m3u8', within: within);
        });

        test('of the other $how: /two.mpd', timeout: inRealTime, () async {
          final (it, other) = await two();
          final own = it.server.address.resolve('/dash/');
          final parts = other.address.resolve('/dash/');
          await die(other);
          it.server.writes['/two.mpd'] = () =>
              manifest([parts, parts, own], [own]);
          await plays(it, '/two.mpd', within: within);
        });
      });
    }

    for (final path in ['/two.m3u8', '/two.mpd']) {
      test(
        'opens without the qualities of a server that cuts each call: $path',
        timeout: inRealTime,
        () async {
          final (it, other) = await two();
          final own = it.server.address;
          other.takes = (request) async {
            (await request.response.detachSocket(writeHeaders: false))
                .destroy();
            return true;
          };
          it.server.writes['/a.m3u8'] = () =>
              list(other.address.resolve('/hls/'));
          it.server.writes['/b.m3u8'] = () => list(own.resolve('/hls/'));
          it.server.writes['/two.m3u8'] = () => master([
            (4000000, own.resolve('/a.m3u8')),
            (3500000, own.resolve('/a.m3u8?2')),
            (3000000, own.resolve('/a.m3u8?3')),
            (900000, own.resolve('/b.m3u8')),
          ]);
          final dead = other.address.resolve('/dash/');
          it.server.writes['/two.mpd'] = () => manifest(
            [dead, dead, own.resolve('/dash/')],
            [own.resolve('/dash/')],
          );
          await plays(it, path, within: 6);
          // Not once for each part of each quality.
          expect(other.asked, hasLength(lessThan(12)), reason: '$it');
        },
      );
    }

    test(
      'whose only server cuts three calls in a row plays all the same',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        final own = it.server.address;
        var cut = 0;
        it.server.takes = (request) async {
          if (!request.uri.path.endsWith('.ts') || ++cut > 3) return false;
          (await request.response.detachSocket(writeHeaders: false)).destroy();
          return true;
        };
        it.server.writes['/two.m3u8'] = () => master([
          (3000000, own.resolve('/hls/film.m3u8')),
          (900000, own.resolve('/hls/film.m3u8?2')),
        ]);
        await plays(it, '/two.m3u8', within: 15);
      },
    );

    for (final path in ['/two.m3u8', '/two.mpd']) {
      test(
        'opens without a quality whose parts are refused: $path',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          final own = it.server.address;
          it.server.writes['/a.m3u8'] = () => list(own.resolve('/nowhere/'));
          it.server.writes['/b.m3u8'] = () => list(own.resolve('/hls/'));
          it.server.writes['/two.m3u8'] = () => master([
            (3000000, own.resolve('/a.m3u8')),
            (900000, own.resolve('/b.m3u8')),
          ]);
          it.server.writes['/two.mpd'] = () => manifest(
            [own.resolve('/nowhere/'), own.resolve('/dash/')],
            [own.resolve('/dash/')],
          );
          await plays(it, path, within: 6);
          expect(
            it.server.asked.where((it) => it.contains('nowhere')),
            hasLength(lessThan(4)),
          );
        },
      );
    }

    // Each server has all of the film. It plays from the other one, and that ends.
    for (final (what, path, write) in [
      (
        'HLS',
        '/two.m3u8',
        (Uri other, Uri own) => master([
          (3000000, other.resolve('/hls/film.m3u8')),
          (900000, own.resolve('/hls/film.m3u8')),
        ]),
      ),
      (
        'HLS in one quality',
        '/two.m3u8',
        (Uri other, Uri own) => master([
          (900000, other.resolve('/hls/film.m3u8')),
          (900000, own.resolve('/hls/film.m3u8')),
        ]),
      ),
      (
        'HLS with the sound apart',
        '/two.m3u8',
        (Uri other, Uri own) => apart([other, own]),
      ),
      (
        'DASH with one sound',
        '/two.mpd',
        (Uri other, Uri own) => manifest(
          [other.resolve('/dash/'), own.resolve('/dash/')],
          [own.resolve('/dash/')],
        ),
      ),
      (
        'DASH with a sound on each',
        '/two.mpd',
        (Uri other, Uri own) => manifest(
          [other.resolve('/dash/'), own.resolve('/dash/')],
          [other.resolve('/dash/'), own.resolve('/dash/')],
        ),
      ),
      (
        'DASH of which only the sound is lost',
        '/two.mpd',
        (Uri other, Uri own) => manifest(
          [own.resolve('/dash/')],
          [other.resolve('/dash/'), own.resolve('/dash/')],
        ),
      ),
    ]) {
      test(
        'goes on from the other server when its own one ends: $what',
        timeout: inRealTime,
        () => Future.wait([
          for (final (how, end)
              in <(String, Future<void> Function(FilmServer))>[
                ('is gone', (server) => server.goAway()),
                (
                  'falls silent',
                  (server) async => server.forgets = (_) => true,
                ),
                ('refuses all', (server) async => server.refuses = (_) => true),
              ])
            () async {
              final (it, other) = await two();
              it.server.writes[path] = () =>
                  write(other.address, it.server.address);
              await it.open(path, budget: _ahead);
              await it.until('it plays', () => it.position > 6, atMost: 40);
              expect(other.asked, isNotEmpty);
              final (at, stood) = (it.position, it.stoodFor);
              await end(other);
              await it.until(
                'it goes on when the server $how',
                () => it.position > at + 30,
                atMost: 90,
              );
              final reason = 'The server $how. $it';
              expect(it.isOver, isFalse, reason: reason);
              expect(it.stoodFor - stood, lessThan(1), reason: reason);
              expect(await it.offSync(), lessThan(.2), reason: reason);
            }(),
        ]),
      );
    }
  });
}

/// Enough for a film to go over to another server before it has to stand.
const _ahead = BufferBudget(
  maxBytes: 96 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 15),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 1),
  backBuffer: Duration(seconds: 5),
  diskCacheBytes: 0,
);
