// What plays on mpv: DASH, on demand and live, and what a ClearKey locks.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/mpv_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/doors.dart';
import 'support/films.dart' show Films;
import 'support/harness.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();

RemoteSource _dash(
  Origin origin, {
  String path = 'dash/manifest.mpd',
  Map<String, String> headers = const {},
  Map<String, String> keys = const {},
  bool? isLive,
}) => RemoteSource(
  uri: origin.media(path),
  mediaType: MediaType.dash,
  headers: headers,
  clearKeys: keys,
  drm: keys.isEmpty ? DrmScheme.none : DrmScheme.clearKey,
  isLiveHint: isLive,
);

/// The keys of [film], as `mkaccept.sh` made them. No failure may print them.
Future<Map<String, String>> _keys(Origin origin, String film) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(origin.media('accept/keys.json'));
    final text = await utf8.decodeStream(await request.close());
    final all = jsonDecode(text) as Map<String, Object?>;
    return (all[film]! as Map<String, Object?>).cast();
  } finally {
    client.close(force: true);
  }
}

extension on Rig {
  bool get plays => now.state == PlaybackState.ready && !now.paused;

  Future<void> untilItPlays() => until('it plays', () => plays);

  /// Its state says nothing of that: it plays behind a hidden layer too.
  Future<void> untilItIsSeen() => waitUntil('its picture is seen', () async {
    await _diagnostics.watchPictures();
    return (await _diagnostics.pictures())!.picture;
  });

  /// Plays on for [time], and at no moment is there anything to wait for.
  Future<void> playsFor(Duration time) async {
    final from = now.clock.now;
    final first = heard.length;
    await until(
      'it has played for $time',
      () => now.clock.now >= from + time,
      limit: time + const Duration(seconds: 5),
    );
    expect(
      heard.skip(first).whereType<PlayerSnapshot>().map((it) => it.state),
      everyElement(PlaybackState.ready),
    );
  }
}

Future<Rig> _show(WidgetTester tester) async {
  final rig = Rig();
  await rig.show(tester);
  return rig;
}

void main() {
  startDeviceTests();

  tearDown(() => _diagnostics.sendAllToMpv(false));

  group('DASH', () {
    testWidgets('A06: it plays, a seek lands, and it ends', (tester) async {
      final origin = await Origin.start('a06');
      final rig = await _show(tester);
      await rig.open(_dash(origin));
      await rig.untilItPlays();
      // Only here: a stop makes the next film's picture show in any case, and
      // this is the first film that mpv has in this app.
      await rig.untilItIsSeen();
      expect(rig.now.route, 'mpv');
      expect(rig.now.isSeekable, isTrue);
      await rig.playsFor(const Duration(seconds: 3));

      final length = rig.now.duration;
      for (final part in [0.6, 0.2, 0.9]) {
        await rig.seekAndLand(length * part);
        await rig.playsFor(const Duration(seconds: 1));
      }
      await rig.seekAndLand(length - const Duration(seconds: 2));
      await rig.until('it ends', () => rig.now.state == PlaybackState.ended);
      expect(rig.failures, isEmpty);
    });

    testWidgets('it begins where it was asked to, and stands if it should', (
      tester,
    ) async {
      final origin = await Origin.start('start');
      final rig = await _show(tester);
      const start = Duration(seconds: 41);
      await rig.open(_dash(origin), start: start, autoPlay: false);
      await rig.until(
        'its first picture is there',
        () => rig.now.state == PlaybackState.ready,
      );
      expect(rig.now.paused, isTrue);
      expect(rig.now.clock.now, start);
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(rig.now.clock.now, start);
      await rig.engine.play();
      await rig.playsFor(const Duration(seconds: 1));
    });

    testWidgets('A07: a live channel plays for a minute', (tester) async {
      final origin = await Origin.start('a07');
      await origin.broadcast(
        'dash-ladder',
        playlist: 'manifest.mpd',
        parts: '<S ',
        secs: 150,
      );
      final rig = await _show(tester);
      await rig.open(_dash(origin, path: 'live/manifest.mpd', isLive: true));
      await rig.untilItPlays();
      expect(rig.now.isLive, isTrue);
      expect(rig.now.isSeekable, isFalse);
      expect(rig.now.duration, Duration.zero);

      final from = rig.now.clock.now;
      await rig.until(
        'it has played for a minute',
        () => rig.now.clock.now - from >= const Duration(minutes: 1),
        limit: const Duration(seconds: 70),
      );
      expect(rig.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    testWidgets('A12: it keeps to its budget', (tester) async {
      final origin = await Origin.start('a12');
      final rig = await _show(tester);
      await rig.open(_dash(origin, path: 'accept/dash_20m/manifest.mpd'));
      await rig.untilItPlays();
      var most = 0;
      final watch = Stopwatch()..start();
      while (watch.elapsed < const Duration(minutes: 3)) {
        most = max(most, (await rig.engine.stats()).bufferedBytes!);
        // The film may be shorter than three minutes.
        if (rig.now.state == PlaybackState.ended) {
          await rig.engine.seekTo(Duration.zero);
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      expect(most, greaterThan(16 << 20));
      expect(most, lessThanOrEqualTo(deviceBudget.maxBytes + (16 << 20)));
      expect(rig.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 4)));

    testWidgets('where memory is short half of it has to do', (tester) async {
      final origin = await Origin.start('short');
      final rig = await _show(tester);
      await rig.open(_dash(origin, path: 'accept/dash_20m/manifest.mpd'));
      await rig.untilItPlays();
      Future<int> held() async => (await rig.engine.stats()).bufferedBytes!;
      final half = deviceBudget.maxBytes ~/ 2;
      await waitUntil(
        'it holds more than half',
        () async => await held() > half + (8 << 20),
      );
      await _diagnostics.runLowOnMemory();
      await waitUntil(
        'half of it is left',
        () async => await held() <= half + (4 << 20),
        limit: const Duration(seconds: 60),
      );
      for (var i = 0; i < 10; i++) {
        await rig.playsFor(const Duration(seconds: 1));
        expect(await held(), lessThanOrEqualTo(half + (8 << 20)));
      }
      expect(rig.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    testWidgets('seeks in bursts all come to an end', (tester) async {
      final origin = await Origin.start('burst');
      await origin.tell('host', {'ttfb': 100});
      final rig = await _show(tester);
      await rig.open(_dash(origin));
      await rig.untilItPlays();
      final random = Random(1);
      Duration somewhere() =>
          rig.now.duration * (0.05 + 0.85 * random.nextDouble());
      for (var i = 0; i < 10; i++) {
        await rig.seekAndLand(somewhere());
        for (var j = 0; j < 9; j++) {
          await rig.engine.seekTo(somewhere());
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        await rig.seekAndLand(somewhere());
      }
      await rig.playsFor(const Duration(seconds: 2));
      expect(rig.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    testWidgets('one film after another, each left at its first picture', (
      tester,
    ) async {
      final origin = await Origin.start('zapping');
      await origin.tell('host', {'ttfb': 100});
      final rig = await _show(tester);
      for (var i = 0; i < 10; i++) {
        await rig.open(_dash(origin), start: Duration(seconds: 5 * i));
        await rig.untilItPlays();
        expect(rig.now.clock.now.inSeconds, closeTo(5 * i, 1));
      }
      await rig.engine.stop();
      expect(rig.now.state, PlaybackState.idle);
      expect(rig.failures, isEmpty);

      // Nothing goes on behind it, once what was on its way has come.
      await Future<void>.delayed(const Duration(seconds: 1));
      final asked = (await origin.requests()).length;
      final said = rig.heard.length;
      await Future<void>.delayed(const Duration(seconds: 3));
      expect((await origin.requests()).length, asked);
      expect(rig.heard.length, said);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  group('ClearKey', () {
    for (final (name, film) in [
      ('A08: one key opens picture and sound', 'dash_ck1'),
      ('A09: picture and sound have a key each', 'dash_ck2'),
    ]) {
      testWidgets(name, (tester) async {
        final origin = await Origin.start(film);
        final keys = await _keys(origin, film);
        final rig = await _show(tester);
        await rig.open(
          _dash(origin, path: 'accept/$film/manifest.mpd', keys: keys),
        );
        await rig.untilItPlays();
        await rig.playsFor(const Duration(seconds: 5));
        await rig.seekAndLand(const Duration(seconds: 60));
        await rig.playsFor(const Duration(seconds: 2));
        expect(rig.failures, isEmpty);
      });
    }

    // The end is read minutes before it shows, and FFmpeg n9.1 found nothing
    // any more behind it: the film ended at a jump back.
    testWidgets('it goes back from an end that is loaded', (tester) async {
      final origin = await Origin.start('back');
      final rig = await _show(tester);
      await rig.open(
        _dash(
          origin,
          path: 'accept/dash_ck1/manifest.mpd',
          keys: await _keys(origin, 'dash_ck1'),
        ),
        start: const Duration(seconds: 100),
      );
      await rig.untilItPlays();
      await rig.until(
        'its end is loaded',
        () => rig.now.buffered >= rig.now.duration - const Duration(seconds: 1),
      );
      await rig.seekAndLand(const Duration(seconds: 20));
      await rig.playsFor(const Duration(seconds: 5));
      expect(rig.failures, isEmpty);
    });

    testWidgets('a wrong key is a failure that names no key', (tester) async {
      final origin = await Origin.start('wrong');
      final keys = await _keys(origin, 'dash_ck1');
      final wrong = {for (final id in keys.keys) id: '0' * 32};
      final rig = await _show(tester);
      await rig.open(
        _dash(origin, path: 'accept/dash_ck1/manifest.mpd', keys: wrong),
      );
      await rig.until('it fails', () => rig.failures.isNotEmpty);
      final failure = rig.failures.single;
      expect(failure.kind, FailureKind.drm);
      expect(failure.recoverable, isFalse);
      expect(failure.message, isNot(matches(RegExp('[0-9a-fA-F]{32}|://'))));
    });
  });

  group('the server', () {
    testWidgets('gets the headers with each request', (tester) async {
      final origin = await Origin.start('headers');
      await origin.tell('require', {'header': 'Referer', 'value': 'film.test'});
      final rig = await _show(tester);
      await rig.open(
        _dash(
          origin,
          headers: const {
            'Referer': 'http://film.test/',
            'User-Agent': 'SkyTest/1',
            'Cookie': 'one=1; two=2',
          },
        ),
      );
      await rig.untilItPlays();
      // The film of the test before may still have had one on its way.
      final requests = [
        for (final it in await origin.requests())
          if (it.path.startsWith('/dash/')) it,
      ];
      expect(requests.length, greaterThan(3));
      expect(
        requests,
        everyElement(
          isA<OriginRequest>()
              .having((it) => it.why, 'why', isNull)
              .having((it) => it.userAgent, 'user agent', 'SkyTest/1')
              .having((it) => it.cookieNames, 'cookies', ['one', 'two']),
        ),
      );
    });

    testWidgets('A16: is away for ten seconds, and the film goes on', (
      tester,
    ) async {
      final origin = await Origin.start('a16');
      final rig = await _show(tester);
      await rig.open(_dash(origin));
      await rig.untilItPlays();
      await origin.tell('drop', {'secs': 10});
      // Nothing of this place is loaded yet.
      final target = rig.now.duration * 0.7;
      await rig.engine.seekTo(target);
      await rig.until(
        'it plays behind the outage',
        () => rig.plays && rig.now.clock.now > target,
        limit: const Duration(seconds: 40),
      );
      // Where a load has failed meanwhile, its picture was hidden.
      await rig.untilItIsSeen();
      await rig.playsFor(const Duration(seconds: 2));
      expect(rig.failures.where((it) => !it.recoverable), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets('lets the link run out, and that is what the app hears', (
      tester,
    ) async {
      final origin = await Origin.start('expired');
      final rig = await _show(tester);
      await rig.open(_dash(origin));
      await rig.untilItPlays();
      await origin.tell('status', {'code': 403, 'secs': 600});
      await rig.engine.seekTo(rig.now.duration * 0.7);
      final watch = Stopwatch()..start();
      await rig.until(
        'it fails for good',
        () => rig.failures.any((it) => !it.recoverable),
        limit: const Duration(seconds: 100),
      );
      expect(watch.elapsed, greaterThan(const Duration(seconds: 55)));
      expect(rig.failures.map((it) => it.kind).toSet(), {FailureKind.expired});
      expect(rig.failures.first.recoverable, isTrue);
      expect(rig.failures.last.httpStatus, 403);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  // A list that comes from another server than it was asked of names its parts
  // there. The first server's secret is none of that one's business.
  testWidgets('Authorization goes no further than the server it is for', (
    tester,
  ) async {
    final origin = await Origin.start('hop');
    expect(await _diagnostics.sendAllToMpv(true), isTrue);
    bool isList(String path) => path.endsWith('.m3u8') || path.endsWith('.mpd');
    final rig = await _show(tester);
    for (final (path, type) in [
      ('dash/manifest.mpd', MediaType.dash),
      ('hls/master.m3u8', MediaType.hls),
    ]) {
      for (final (what, sendsOn) in <(String, bool Function(String))>[
        ('all of it', (_) => true),
        ('the lists', isList),
        ('the parts', (path) => !isList(path)),
      ]) {
        final first = await Door.open(origin);
        final second = await Door.open(origin);
        first
          ..next = second
          ..sendsOn = sendsOn;
        await rig.open(
          RemoteSource(
            uri: first.uri(path),
            mediaType: type,
            headers: Door.headers,
            isLiveHint: false,
          ),
        );
        await rig.untilItPlays();
        await rig.playsFor(const Duration(seconds: 2));
        expect(rig.now.route, 'mpv');
        for (final (door, has) in [(first, true), (second, false)]) {
          final reason = '$what of $path, ${has ? 'the first' : 'the second'}';
          expect(door.knocks, isNotEmpty, reason: reason);
          expect(
            door.knocks.where(
              (it) => it.headers.contains('Authorization') != has,
            ),
            isEmpty,
            reason: reason,
          );
        }
      }
    }
    expect(rig.failures, isEmpty);
  });

  testWidgets('a plain file plays there too', (tester) async {
    final origin = await Origin.start('plain');
    expect(await _diagnostics.sendAllToMpv(true), isTrue);
    final rig = await _show(tester);
    await rig.open(
      RemoteSource(
        uri: origin.media('prog.mkv'),
        mediaType: MediaType.progressive,
      ),
    );
    await rig.untilItPlays();
    expect(rig.now.route, 'mpv');
    await rig.playsFor(const Duration(seconds: 2));
    await rig.seekAndLand(rig.now.duration * 0.5);
    await rig.playsFor(const Duration(seconds: 1));
  });
}
