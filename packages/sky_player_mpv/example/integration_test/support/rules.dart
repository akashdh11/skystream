import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv_example/test_server.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'trial.dart';

/// The port's rules on a real libmpv: calls in quick succession, and what the
/// servers of this world do. Each film is ten minutes long.
final rules = [
  for (final film in _films) ...[
    Check('of ten quick opens the last plays, $film', (it) async {
      for (var i = 1; i < 10; i++) {
        it.open(_films[i % 3], start: 20 * i).ignore();
        if (i.isEven) await waitFor(60);
      }
      it.open(film, start: 300).ignore();
      final took = await it.untilAt(300);
      await it.playsOn();
      expect(it.events.where(isAnEnd), isEmpty, reason: '$it');
      return {'picture': took};
    }),
    Check('of twenty quick seeks the last lands, $film', (it) async {
      await it.open(film);
      await it.untilAt(0);
      for (var i = 1; i <= 20; i++) {
        it.seek(25 * i).ignore();
        if (i % 4 == 0) await waitFor(30);
      }
      expect(it.position, 500);
      expect(it.now.state, PlaybackState.buffering);
      final took = await it.untilAt(500);
      await it.playsOn();
      expect(it.events.where(isAnEnd), isEmpty, reason: '$it');
      return {'landed': took};
    }),
    Check('an open during a seek leaves the seek behind, $film', (it) async {
      await it.open(film);
      await it.untilAt(0);
      it.seek(400).ignore();
      await waitFor(20);
      await it.open(_films[(_films.indexOf(film) + 1) % 3], start: 100);
      await it.untilAt(100);
      await it.playsOn();
      expect(it.position, lessThan(110));
      expect(it.events.where(isAnEnd), isEmpty, reason: '$it');
      return const {};
    }),
    // As the port has it: nothing is seekable while it opens.
    Check('a seek before the film is open does nothing, $film', (it) async {
      for (final wait in [0, 5, 40]) {
        it.open(film, start: 60).ignore();
        await waitFor(wait);
        final target = it.now.isSeekable ? 400 : 60;
        it.seek(400).ignore();
        await it.untilAt(target);
        await it.playsOn();
      }
      expect(it.events.where(isAnEnd), isEmpty, reason: '$it');
      return const {};
    }),
    Check('ten films one after the other leave no memory behind, $film', (
      it,
    ) async {
      final memory = <double>[];
      for (var i = 0; i < 10; i++) {
        await it.open(film, start: 50 * i);
        await it.untilAt(50 * i);
        await it.playsOn();
        memory.add(ProcessInfo.currentRss / (1 << 20));
      }
      // The first ones still fetch what every film needs.
      final grown = memory.last - memory[3];
      expect(grown, lessThan(150), reason: '$memory');
      return {'megabytes': memory.last.round(), 'grown': grown.round()};
    }),
    Check('a server that is silent for twenty seconds costs no film, $film', (
      it,
    ) async {
      await it.open(film, start: 60, budget: shortBudget);
      await it.untilAt(60);
      await it.playsOn();
      await askTestServer('/_control/stall?secs=20');
      await it.until('it stands', () => it.now.state != PlaybackState.ready);
      final at = it.position;
      final took = await it.until(
        'it plays again',
        () => it.now.state == PlaybackState.ready && it.position > at + 2,
        atMost: 40,
      );
      expect(it.position, lessThan(at + 6), reason: '$it');
      expect(it.failures.every((it) => it.recoverable), isTrue, reason: '$it');
      expect(it.events.whereType<Ended>(), isEmpty, reason: '$it');
      return {'stood': took};
    }),
    Check('an open does not wait for connections that died, $film', (it) async {
      final line = await Line.lay();
      await it.open('${line.address}/$film', start: 60);
      await it.untilAt(60);
      await it.playsOn();
      line.cut();
      await it.open('${line.address}/$film', start: 200);
      final took = await it.untilAt(200);
      await it.playsOn();
      expect(it.events.where(isAnEnd), isEmpty, reason: '$it');
      return {'picture': took};
    }),
    Check('a stop ends an open wherever it is, $film', (it) async {
      for (final wait in [0, 20, 80, 200, 500]) {
        it.open(film, start: 60).ignore();
        await waitFor(wait);
        await it.player.stop();
        expect(it.now.state, PlaybackState.idle, reason: '$it');
        it.forget();
        await waitFor(300);
        expect(it.states, everyElement(PlaybackState.idle), reason: '$it');
        expect(it.events, isEmpty, reason: '$it');
      }
      await it.open(film, start: 60);
      await it.untilAt(60);
      return const {};
    }),
    Check('dispose ends an open, $film', (it) async {
      it.open(film, start: 60).ignore();
      await waitFor(100);
      final clock = Stopwatch()..start();
      await it.end();
      final took = clock.elapsedMilliseconds;
      expect(took, lessThan(5000), reason: '$it');
      it.forget();
      await waitFor(300);
      expect(it.states, isEmpty);
      expect(it.events, isEmpty);
      return {'ms': took};
    }),
  ],

  // A server that takes its time. There FFmpeg's DASH hung oftenest (D15).
  Check('a hundred seeks in DASH, one after the other', minutes: 5, (it) async {
    await setHost({'ttfb': '100'});
    await it.open(_dash);
    await it.untilAt(0);
    final random = Random(1);
    final took = <double>[];
    for (var i = 0; i < 100; i++) {
      final target = 5 + random.nextInt(580);
      await it.seek(target);
      took.add(await it.untilAt(target, atMost: 15));
    }
    expect(it.events.where(isAnEnd), isEmpty, reason: '$it');
    return spread(took);
  }),
  Check('ten bursts of ten seeks in DASH', minutes: 3, (it) async {
    await setHost({'ttfb': '100'});
    await it.open(_dash);
    await it.untilAt(0);
    final random = Random(2);
    final took = <double>[];
    for (var burst = 0; burst < 10; burst++) {
      var target = 0;
      for (var i = 0; i < 10; i++) {
        target = 5 + random.nextInt(580);
        it.seek(target).ignore();
        await waitFor(random.nextInt(120));
      }
      took.add(await it.untilAt(target, atMost: 15));
    }
    expect(it.events.where(isAnEnd), isEmpty, reason: '$it');
    return spread(took);
  }),
  Check('twenty DASH films left after their first picture', minutes: 3, (
    it,
  ) async {
    await setHost({'ttfb': '100'});
    final took = <double>[];
    for (var i = 0; i < 20; i++) {
      await it.open(_dash, start: 25 * i);
      took.add(await it.untilAt(25 * i, atMost: 15));
    }
    await it.playsOn();
    expect(it.events.where(isAnEnd), isEmpty, reason: '$it');
    return spread(took);
  }),

  // What servers do.
  Check('a host that says nothing fails after half a minute', minutes: 2, (
    it,
  ) async {
    await askTestServer('/_control/stall?secs=90');
    await it.open(_mp4);
    final took = await it.until(
      'it fails',
      () => it.failures.isNotEmpty,
      atMost: 40,
    );
    expect(it.failures.single.kind, FailureKind.network, reason: '$it');
    expect(it.failures.single.recoverable, isFalse, reason: '$it');
    expect(took, inInclusiveRange(28, 33), reason: '$it');
    await askTestServer('/_control/reset');
    await it.open(_mp4, start: 30);
    await it.untilAt(30);
    return {'failed': took};
  }),
  Check('HLS with refused parts is an expired link', (it) async {
    await setHost({'errrate': '1', 'errstatus': '403', 'errpaths': '/seg'});
    await it.open(_hls);
    final took = await it.until('it fails', () => it.failures.isNotEmpty);
    expect(it.failures.single.kind, FailureKind.expired, reason: '$it');
    expect(it.failures.single.httpStatus, 403, reason: '$it');
    expect(it.states, isNot(contains(PlaybackState.ready)), reason: '$it');
    return {'failed': took};
  }),
  Check('one refused quality does not cost the film', (it) async {
    await setHost({'errrate': '1', 'errstatus': '404', 'errpaths': '/v1080/'});
    await it.open(_hls);
    final took = await it.untilAt(0);
    await it.playsOn();
    expect(it.failures, isEmpty, reason: '$it');
    return {'picture': took};
  }),
  Check('a plain list of films plays its first', (it) async {
    final server = await serve((request, response) async {
      response.write(
        '#EXTM3U\n#EXTINF:600,A film\n${testServer.resolve(_mp4)}\n',
      );
    });
    await it.open('$server/list.m3u8', start: 60);
    await it.untilAt(60);
    await it.playsOn();
    expect(it.failures, isEmpty, reason: '$it');
    return const {};
  }),
  Check('parts behind a picture play', (it) async {
    final server = await serve(_disguise);
    await it.open('$server/hls/v480/index.m3u8', start: 60);
    final took = await it.untilAt(60);
    await it.playsOn();
    expect(it.failures, isEmpty, reason: '$it');
    return {'picture': took};
  }),
  Check('parts that are only a picture are no film', (it) async {
    final server = await serve(
      (request, response) => _disguise(request, response, withFilm: false),
    );
    await it.open('$server/hls/v480/index.m3u8');
    await it.until('it fails', () => it.failures.isNotEmpty);
    expect(it.failures.single.kind, FailureKind.source, reason: '$it');
    expect(it.events.whereType<Ended>(), isEmpty, reason: '$it');
    return const {};
  }),
  for (final film in _films)
    Check('stop and open end the wait for a lost server, $film', minutes: 2, (
      it,
    ) async {
      Future<void> lose() async {
        await it.open(film, start: 60, budget: shortBudget);
        await it.untilAt(60);
        it.forget();
        await askTestServer('/_control/drop?secs=90');
        await it.until('the app is told', () => it.failures.isNotEmpty);
        expect(it.failures.single.recoverable, isTrue, reason: '$it');
      }

      await lose();
      await it.player.stop();
      expect(it.now.state, PlaybackState.idle, reason: '$it');
      await askTestServer('/_control/reset');
      await lose();
      await askTestServer('/_control/reset');
      final next = _films[(_films.indexOf(film) + 1) % 3];
      await it.open(next, start: 200);
      final took = await it.untilAt(200, atMost: 10);
      await it.playsOn();
      expect(it.failures, hasLength(1), reason: '$it');
      return {'picture': took};
    }),
  Check('stop and open end the tries for a channel', minutes: 2, (it) async {
    var isThere = true;
    final time = Stopwatch()..start();
    final server = await serve((request, response) async {
      if (!isThere) return response.write('<html>Sign in</html>');
      final first = time.elapsed.inSeconds ~/ 6;
      response.writeln(
        '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:6\n'
        '#EXT-X-MEDIA-SEQUENCE:$first',
      );
      for (var i = first; i < first + 5; i++) {
        final part = testServer.resolve(
          'hls/v480/seg${'$i'.padLeft(3, '0')}.ts',
        );
        response.writeln('#EXTINF:6.0,\n$part');
      }
    });
    Future<void> lose() async {
      isThere = true;
      it.forget();
      await it.open('$server/live.m3u8', isLive: true);
      await it.until('it plays', () => it.now.state == PlaybackState.ready);
      expect(it.now.isLive, isTrue);
      isThere = false;
      await it.until(
        'the app is told',
        () => it.failures.isNotEmpty,
        atMost: 50,
      );
      expect(it.failures.single.recoverable, isTrue, reason: '$it');
    }

    await lose();
    await it.player.stop();
    it.forget();
    await waitFor(6000);
    expect(it.now.state, PlaybackState.idle, reason: '$it');
    expect(it.events, isEmpty, reason: '$it');
    await lose();
    await it.open(_mp4, start: 200);
    final took = await it.untilAt(200, atMost: 10);
    await waitFor(6000);
    expect(it.position, greaterThan(205), reason: '$it');
    expect(it.failures, hasLength(1), reason: '$it');
    return {'picture': took};
  }),
];

const _mp4 = 'prog.mp4';
const _hls = 'hls/master.m3u8';
const _dash = 'dash/manifest.mpd';
const _films = [_mp4, _hls, _dash];

/// Hands on what the test server has, with a picture in front of each part and
/// a picture's name for it, as hosts do that pass films off as pictures.
Future<void> _disguise(
  HttpRequest request,
  HttpResponse response, {
  bool withFilm = true,
}) async {
  final path = request.uri.path;
  final isPart = path.endsWith('.png');
  final client = HttpClient();
  try {
    final asked = await client.getUrl(
      testServer.resolve(path.replaceFirst('.png', '.ts')),
    );
    final film = await asked.close();
    if (isPart) {
      response
        ..add(_picture)
        ..add(List.filled(8192 - _picture.length, 0));
      if (withFilm) await response.addStream(film);
    } else {
      final playlist = await utf8.decodeStream(film);
      response.write(playlist.replaceAll('.ts', '.png'));
    }
  } finally {
    client.close(force: true);
  }
}

/// A PNG of one pixel.
final _picture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9Q'
  'DwADhgGAWjR9awAAAABJRU5ErkJggg==',
);
