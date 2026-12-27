// When it goes wrong: a link that runs out, a server that goes away, hosts as
// they are, and a source that the first engine refuses (A10, A11, A16).
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/recovery_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/doors.dart';
import 'support/films.dart';
import 'support/harness.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();
const _second = Duration(seconds: 1);
const _minutes = Timeout(Duration(minutes: 4));
const _software = 'aether.software';

/// One film for each way it can play, each ten minutes long. A Mac never takes
/// AetherEngine's software route.
final _ways = [
  if (!isSimulator) ('aether.loopback', 'prog.mp4', MediaType.progressive),
  if (Platform.isIOS) (_software, 'prog.mp4', MediaType.progressive),
  ('aether.bypass', 'hls/master.m3u8', MediaType.hls),
  ('mpv', 'dash/manifest.mpd', MediaType.dash),
];

/// Where a file plays by itself.
final _ofFiles = isSimulator ? _software : 'aether.loopback';

/// The subtitle that shows now, or nothing.
String _lineOf(Rig rig) =>
    rig.heard.whereType<CuesChanged>().lastOrNull?.cues.firstOrNull?.text ?? '';

void main() {
  startDeviceTests();

  Future<Rig> open(
    WidgetTester tester,
    Origin origin,
    String path,
    MediaType type, {
    TrackPreferences wishes = const TrackPreferences(),
    BufferBudget budget = deviceBudget,
    String? route,
  }) async {
    final rig = Rig();
    await rig.show(tester);
    if (route == _software) {
      await rig.engine.configure(
        const EngineOptions(decoderMode: DecoderMode.swPlusHw),
      );
    }
    await rig.engine.open(
      RemoteSource(uri: origin.media(path), mediaType: type),
      budget: budget,
      preferences: wishes,
    );
    await rig.playsOn(seconds: 2);
    return rig;
  }

  Iterable<Failed> last(Rig rig) => rig.failures.where((it) => !it.recoverable);

  /// At the end of an outage. A film that has fallen over to mpv plays on too, and
  /// then says nothing about [route].
  void expectStillOn(String route, Rig rig) => expect(
    rig.now.route,
    route,
    reason: 'failures: ${rig.failures.toList()}',
  );

  for (final (route, path, type) in _ways) {
    group('$route:', () {
      testWidgets('A10 on $route: a link that has run out', (tester) async {
        final origin = await Origin.start('a10');
        final rig = await open(tester, origin, path, type, route: route);
        expect(rig.now.route, route);
        await origin.tell('status', {'code': 403, 'secs': 600});
        await rig.engine.seekTo(_second * 420);
        final watch = Stopwatch()..start();
        // The app looks for a new link from now on, and the server may let us
        // in again before that.
        await rig.until('it is told', () => rig.failures.isNotEmpty);
        debugPrint('RECOVERY $route: told after ${watch.elapsed}');
        expect(rig.failures.first.kind, FailureKind.expired);
        expect(rig.failures.first.recoverable, isTrue);
        expect(watch.elapsed, lessThan(_second * 15));
        await rig.untilFailed(limit: _second * 100);
        debugPrint('RECOVERY $route: expired after ${watch.elapsed}');
        expect(watch.elapsed, greaterThan(_second * 55));
        expect(last(rig).single.kind, FailureKind.expired);
        expect(last(rig).single.httpStatus, 403);

        // The app opens the renewed link at the place.
        await origin.tell('reset');
        await rig.open(
          RemoteSource(uri: origin.media(path), mediaType: type),
          start: _second * 420,
        );
        await rig.playsOn();
        expect(rig.place, closeToTime(_second * 422, _second * 3));
        expectStillOn(route, rig);
      }, timeout: _minutes);

      // Ten seconds are over before the third try, forty come after it.
      for (final secs in [2, 10, 40]) {
        testWidgets('A16 on $route: away for $secs seconds', (tester) async {
          final origin = await Origin.start('a16');
          final rig = await open(tester, origin, path, type, route: route);
          await origin.tell('drop', {'secs': secs});
          await rig.engine.seekTo(_second * 420);
          final watch = Stopwatch()..start();
          await rig.playsOn(limit: _second * (secs + 45));
          debugPrint('RECOVERY $route: $secs s, on after ${watch.elapsed}');
          // It is asked for every two seconds, and a film opens within three.
          expect(watch.elapsed, lessThan(_second * (secs + 6)));
          // So short a one is over before a film could be opened anew.
          if (secs == 2 && type == MediaType.progressive) {
            expect(rig.failures, isEmpty);
          }
          expect(rig.place, closeToTime(_second * 422, _second * 4));
          expect(last(rig), isEmpty);
          expectStillOn(route, rig);
        }, timeout: _minutes);
      }

      // The engines' own readers ask for it eight times in half a minute, and a
      // channel's part may be there a moment later. Of a film in one file it is
      // the last word, and the app waits for that to look for a new link.
      if (type == MediaType.progressive) {
        for (final status in [404, 410]) {
          testWidgets('gone behind a jump, $status, it says so at once', (
            tester,
          ) async {
            final origin = await Origin.start('gone');
            final rig = await open(tester, origin, path, type, route: route);
            await origin.tell('status', {'code': status, 'secs': 600});
            final since = (await origin.requests()).length;
            await rig.engine.seekTo(_second * 420);
            final watch = Stopwatch()..start();
            await rig.untilFailed(limit: _second * 40);
            final asked = (await origin.requests()).skip(since).length;
            debugPrint(
              'RECOVERY $route: $status, told after ${watch.elapsed}, '
              'asked $asked times',
            );
            expect(watch.elapsed, lessThan(_second * 5));
            expect(last(rig).single.httpStatus, status);
          }, timeout: _minutes);
        }
      }

      // Many servers say 403 for a while to a line that has asked too often.
      testWidgets('refused for 20 seconds, it goes on by itself', (
        tester,
      ) async {
        final origin = await Origin.start('door');
        final rig = await open(tester, origin, path, type, route: route);
        await origin.tell('status', {'code': 403, 'secs': 20});
        final since = (await origin.requests()).length;
        await rig.engine.seekTo(_second * 420);
        final watch = Stopwatch()..start();
        await rig.playsOn(limit: _second * 45);
        final asked = (await origin.requests()).skip(since);
        final refused = [
          for (final it in asked)
            if (it.status == 403) it.path,
        ];
        // At the first no FFmpeg runs through the parts that are left, within a
        // moment. What is asked for after that is the film as a whole.
        final parts = refused.where((it) => it.endsWith('.m4s')).length;
        debugPrint(
          'RECOVERY $route: refused ${refused.length} times, $parts of them '
          'parts of mpv, on after ${watch.elapsed}',
        );
        // Five tries by then.
        expect(refused.length - parts, lessThan(14));
        expect(rig.place, closeToTime(_second * 422, _second * 4));
        expect(rig.failures.map((it) => it.kind).toSet(), {
          FailureKind.expired,
        });
        expect(last(rig), isEmpty);
        expectStillOn(route, rig);
      }, timeout: _minutes);

      testWidgets('away for a moment, nobody notices', (tester) async {
        final origin = await Origin.start('moment');
        final rig = await open(tester, origin, path, type, route: route);
        await rig.until(
          'it has loaded ahead',
          () => rig.now.buffered > rig.place + _second * 14,
        );
        final (from, before) = (rig.place, rig.heard.length);
        await origin.tell('drop', {'secs': 10});
        await Future<void>.delayed(_second * 12);
        expect(rig.since(before).toSet(), {PlaybackState.ready});
        expect(rig.place, closeToTime(from + _second * 12, _second));
        expect(rig.failures, isEmpty);
        expectStillOn(route, rig);
      }, timeout: _minutes);

      // It answers each request, so the readers go on with the next part long
      // before it has any again.
      testWidgets('its server is busy for long, and nothing is left out', (
        tester,
      ) async {
        final origin = await Origin.start('busy');
        // Little is loaded, so the film comes to what was refused.
        const budget = BufferBudget(
          maxBytes: 64 << 20,
          minBuffer: Duration(seconds: 10),
          maxBuffer: Duration(seconds: 15),
          startBuffer: Duration(seconds: 1),
          afterRebuffer: Duration(seconds: 3),
          backBuffer: Duration(seconds: 30),
          diskCacheBytes: 64 << 20,
        );
        final rig = await open(
          tester,
          origin,
          path,
          type,
          budget: budget,
          route: route,
        );
        await origin.tell('status', {'code': 503, 'secs': 45});
        // A film in one file is asked for once: what is under way ends too. It
        // sends a burst for each ten seconds, and a drop ends only what sends.
        final secs = type == MediaType.progressive ? 12 : 1;
        await origin.tell('drop', {'secs': secs});
        final watch = Stopwatch()..start();
        var (place, at) = (rig.place, watch.elapsed);
        var loaded = place;
        final leaps = <String>[];
        // To its end plays what was loaded, and then what the server sends anew.
        while (watch.elapsed < _second * 130 &&
            (place < _second * 75 || place < loaded + _second * 6)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          final (now, then) = (rig.place, watch.elapsed);
          if (now > place + (then - at) + _second) leaps.add('$place to $now');
          (place, at) = (now, then);
          if (then < _second * 40) loaded = rig.now.buffered;
        }
        debugPrint(
          'RECOVERY $route: busy, at $place after ${watch.elapsed}, had $loaded',
        );
        expect(leaps, isEmpty);
        expect(place, greaterThan(_second * 74));
        expect(place, greaterThan(loaded + _second * 5));
        final asked = await origin.requests();
        expect(asked.map((it) => it.status), contains(503));
        expect(last(rig), isEmpty);
        expectStillOn(route, rig);
      }, timeout: _minutes);

      testWidgets('away in a pause, it stays paused', (tester) async {
        final origin = await Origin.start('pause');
        final rig = await open(tester, origin, path, type, route: route);
        await rig.engine.pause();
        await origin.tell('drop', {'secs': 15});
        await rig.engine.seekTo(_second * 420);
        // AetherEngine's own decoder says at once that it is there, and only
        // then that it has nothing yet. So this looks at it afterwards.
        await Future<void>.delayed(_second * 15);
        await rig.until(
          'it is there',
          () => rig.isReady && rig.place > _second * 400,
          limit: _second * 45,
        );
        await rig.staysPaused(_second * 420);
        await rig.engine.play();
        await rig.playsOn();
        expect(last(rig), isEmpty);
        expectStillOn(route, rig);
      }, timeout: _minutes);
    });
  }

  // Nothing of the film is left out while it waits.
  for (final (route, path, type) in _ways.where(
    (it) => it.$3 == MediaType.progressive,
  )) {
    testWidgets('$route: a server that answers late', (tester) async {
      final origin = await Origin.start('late');
      final rig = await open(tester, origin, path, type, route: route);
      await origin.tell('host', {'ttfb': 6000});
      final before = rig.heard.length;
      await rig.engine.seekTo(_second * 420);
      await rig.playsOn(limit: _second * 60);
      expect(rig.place, closeToTime(_second * 421, _second * 1.5));
      final moving = rig.heard
          .skip(before)
          .whereType<PlayerSnapshot>()
          .where((it) => it.clock.playing);
      expect(moving.first.clock.anchor, closeToTime(_second * 420, _second));
      expect(rig.failures, isEmpty);
      expectStillOn(route, rig);
    }, timeout: _minutes);
  }

  /// A DASH film on mpv without those [parts] of its picture, six seconds each.
  Future<(Rig, Door)> openWithout(
    WidgetTester tester,
    String parts, {
    required Duration start,
  }) async {
    final door = await Door.open(await Origin.start('part'));
    door.lacks = RegExp('chunk-stream[012]-0*[$parts]\\.m4s').hasMatch;
    final rig = Rig();
    await rig.show(tester);
    await rig.open(
      RemoteSource(
        uri: door.uri('dash/manifest.mpd'),
        mediaType: MediaType.dash,
      ),
      start: start,
    );
    return (rig, door);
  }

  // mpv would stand before it for the whole six seconds, and say that it plays.
  // The line about it comes before mpv has said how far its buffer goes, or with
  // a word that is some parts old.
  for (final start in [_second * 10, Duration.zero]) {
    testWidgets('mpv: a part of the picture that nobody has is passed over, '
        'from $start', (tester) async {
      final (rig, door) = await openWithout(tester, '4', start: start);
      await rig.until('it is just before it', () => rig.place >= _second * 17);
      final time = Stopwatch()..start();
      await rig.until('it is behind it', () => rig.place >= _second * 26);
      debugPrint('RECOVERY part, $start: 17 s to 26 s in ${time.elapsed}');
      expect(time.elapsed, lessThan(_second * 7));
      expect(rig.failures, isEmpty);
      expect(door.knocks.where((it) => door.lacks(it.path)), isNotEmpty);
      expect(rig.now.route, 'mpv');
      await rig.dispose();
    });
  }

  testWidgets('mpv: two parts that nobody has are passed over, one behind '
      'the other', (tester) async {
    final (rig, _) = await openWithout(tester, '46', start: _second * 10);
    await rig.until('it is just before them', () => rig.place >= _second * 17);
    final time = Stopwatch()..start();
    await rig.until('it is behind them', () => rig.place >= _second * 38);
    debugPrint('RECOVERY two parts: 17 s to 38 s in ${time.elapsed}');
    // Nine seconds of film, and three for each of them.
    expect(time.elapsed, lessThan(_second * 15));
    expect(rig.failures, isEmpty);
    expect(rig.now.route, 'mpv');
    await rig.dispose();
  });

  // mpv tells of it at once, and for a moment longer it says where the buffer
  // from before the jump ended.
  testWidgets('mpv: a part that nobody has is passed over right behind a jump '
      'back', (tester) async {
    final (rig, door) = await openWithout(tester, '4', start: _second * 60);
    await rig.playsOn();
    expect(door.knocks.where((it) => door.lacks(it.path)), isEmpty);
    await rig.seekAndLand(_second * 15);
    await rig.until('it is just before it', () => rig.place >= _second * 17);
    final time = Stopwatch()..start();
    await rig.until('it is behind it', () => rig.place >= _second * 26);
    debugPrint('RECOVERY part behind a jump: 17 s to 26 s in ${time.elapsed}');
    expect(time.elapsed, lessThan(_second * 7));
    expect(rig.failures, isEmpty);
    expect(rig.now.route, 'mpv');
    await rig.dispose();
  });

  testWidgets('the second sound is still there behind an outage', (
    tester,
  ) async {
    final origin = await Origin.start('sound');
    final rig = await open(tester, origin, 'prog.mkv', MediaType.progressive);
    TrackInfo? sound() => rig.heard
        .whereType<TracksChanged>()
        .last
        .tracks
        .where((it) => it.ref.type == TrackType.audio && it.selected)
        .firstOrNull;
    final other = rig.heard.whereType<TracksChanged>().last.tracks.firstWhere(
      (it) => it.ref.type == TrackType.audio && !it.selected,
    );
    await rig.engine.selectTrack(other.ref);
    await rig.until('the other one plays', () => sound()?.ref == other.ref);
    await rig.playsOn();
    await origin.tell('drop', {'secs': 40});
    await rig.engine.seekTo(_second * 420);
    await rig.playsOn(limit: _second * 90);
    expect(sound()?.ref, other.ref);
    expect(rig.place, closeToTime(_second * 422, _second * 4));
    expectStillOn(_ofFiles, rig);
  }, timeout: _minutes);

  for (final (route, path, type) in _ways) {
    testWidgets('A11 on $route: back by half a minute asks nobody', (
      tester,
    ) async {
      final origin = await Origin.start('a11');
      final rig = await open(tester, origin, path, type, route: route);
      await rig.playsOn(seconds: 33, limit: _second * 50);
      await rig.engine.pause();
      await rig.until('it is paused', () => rig.now.paused && rig.isReady);
      // What it had begun to load ahead comes to its end first.
      await Future<void>.delayed(_second * 12);
      final asked = (await origin.requests()).length;
      // The bypass keeps next to nothing behind the picture.
      if (route != 'aether.bypass') {
        final (to, watch) = (rig.place - _second * 30, Stopwatch()..start());
        await rig.seekAndLand(to);
        debugPrint('RECOVERY $route: back in ${watch.elapsedMilliseconds} ms');
        expect(watch.elapsedMilliseconds, lessThan(500));
        expect(await origin.requests(), hasLength(asked));
      }
      // It may hold more than it says, but never less.
      await Future<void>.delayed(_second * 2);
      final from = rig.now.bufferedFrom;
      debugPrint('RECOVERY $route: at ${rig.place}, held from $from');
      if (route == _software) {
        expect(from, isNull);
      } else {
        // All of it has just been played.
        if (route != 'aether.bypass') {
          expect(rig.place - from!, greaterThan(_second * 4));
        }
        if (rig.place - from! > _second * 2) {
          await rig.seekAndLand(from + _second);
          expect(await origin.requests(), hasLength(asked));
        }
      }
      expectStillOn(route, rig);
    }, timeout: _minutes);
  }

  // It is refused in the middle of the film. What is refused while a film
  // still opens AVPlayer gives up at once, and plays nothing of what it has.
  const littleAhead = BufferBudget(
    maxBytes: 64 << 20,
    minBuffer: Duration(seconds: 5),
    maxBuffer: Duration(seconds: 8),
    startBuffer: Duration(seconds: 1),
    afterRebuffer: Duration(seconds: 3),
    backBuffer: Duration(seconds: 30),
    diskCacheBytes: 64 << 20,
  );

  // Twenty-four to thirty seconds. The app goes on behind it, or fetches a new
  // link, by the status and the place that it gets here.
  /// AVPlayer goes back by a part just before it gives up. The bar only follows
  /// where the part really plays again, after half a second in its old place.
  void expectNoShortStepBack(Rig rig) {
    PlaybackClock? before;
    var standsSince = 0;
    for (final it in rig.snapshots) {
      final clock = it.clock;
      if (before == null || before.playing) standsSince = clock.anchorMicros;
      if (before != null &&
          before.anchor > _second * 23 &&
          clock.anchor < _second * 22) {
        final stood = Duration(microseconds: clock.anchorMicros - standsSince);
        debugPrint('RECOVERY back to ${clock.anchor} after $stood');
        expect(stood, greaterThan(_second * 0.4));
      }
      before = clock;
    }
  }

  group('a part that is missing:', () {
    const part = r'/seg004\.ts';
    for (final (name, path, lost, status, start) in [
      (
        'in every quality',
        'hls/master.m3u8',
        r'/v\d+'
            '$part',
        404,
        12,
      ),
      (
        'in every quality, the link',
        'hls/master.m3u8',
        r'/v\d+'
            '$part',
        403,
        12,
      ),
      ('of the sound', 'hls/master.m3u8', '/aud_eng$part', 404, 12),
      ('of the sound, the link', 'hls/master.m3u8', '/aud_eng$part', 403, 12),
      ('of the only quality', 'hls/v720/index.m3u8', part, 404, 12),
      ('of the only quality, the link', 'hls/v720/index.m3u8', part, 403, 0),
    ]) {
      testWidgets('$name, $status', (tester) async {
        final origin = await Origin.start('gap');
        await origin.tell('host', {
          'errrate': 1,
          'errstatus': status,
          'errpaths': lost,
        });
        final rig = Rig();
        await rig.show(tester);
        await rig.engine.open(
          RemoteSource(uri: origin.media(path), mediaType: MediaType.hls),
          start: _second * start,
          budget: littleAhead,
        );
        final watch = Stopwatch();
        await rig.until('it has failed', () {
          if (rig.place > _second * 23) watch.start();
          return last(rig).isNotEmpty;
        }, limit: _second * 110);
        debugPrint(
          'RECOVERY $name, $status: ${watch.elapsed} behind 0:23, '
          'at ${rig.place}',
        );
        expect(last(rig).single.httpStatus, status);
        expect(
          last(rig).single.kind,
          status == 403 ? FailureKind.expired : FailureKind.network,
        );
        expect(rig.now.state, PlaybackState.failed);
        expect(rig.place, closeToTime(_second * 24, _second));
        // Where it is refused, a new link or a server that lets us in again may
        // still come.
        final wait = _second * (status == 403 ? 60 : 0);
        expect(watch.elapsed, greaterThanOrEqualTo(wait - _second * 5));
        expect(watch.elapsed, lessThan(wait + _second * 5));
        expectNoShortStepBack(rig);
        expectStillOn('aether.bypass', rig);
      }, timeout: _minutes);
    }

    // The old film stands at the gap until the new one is there, and that takes
    // a while here.
    testWidgets('the app goes on behind it', (tester) async {
      final origin = await Origin.start('gap');
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths':
            r'/v\d+'
            '$part',
        'ttfb': 1500,
      });
      final source = RemoteSource(
        uri: origin.media('hls/master.m3u8'),
        mediaType: MediaType.hls,
      );
      final rig = Rig();
      await rig.show(tester);
      await rig.engine.open(source, start: _second * 12, budget: littleAhead);
      await rig.untilFailed(limit: _second * 60);
      final place = rig.place;
      await rig.engine.open(
        source,
        start: place + _second * 12,
        budget: littleAhead,
      );
      await rig.playsOn(limit: _second * 40);
      expect(rig.place, greaterThan(_second * 35));
      expect(last(rig), hasLength(1));
      expectStillOn('aether.bypass', rig);
    }, timeout: _minutes);

    testWidgets('a film that begins in it', (tester) async {
      final origin = await Origin.start('gap');
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths':
            r'/v\d+'
            '$part',
      });
      final rig = Rig();
      await rig.show(tester);
      final watch = Stopwatch()..start();
      await rig.engine.open(
        RemoteSource(
          uri: origin.media('hls/master.m3u8'),
          mediaType: MediaType.hls,
        ),
        start: _second * 26,
        budget: littleAhead,
      );
      await rig.untilFailed(limit: _second * 60);
      debugPrint(
        'RECOVERY begins in it: ${watch.elapsed}, at ${rig.place}, '
        '${last(rig).toList()}',
      );
      expect(last(rig).single.httpStatus, 404);
      expect(rig.place, closeToTime(_second * 26, _second * 2));
      expect(watch.elapsed, lessThan(_second * 8));
    }, timeout: _minutes);

    testWidgets('a seek into it', (tester) async {
      final origin = await Origin.start('gap');
      final rig = await open(
        tester,
        origin,
        'hls/master.m3u8',
        MediaType.hls,
        budget: littleAhead,
      );
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths': r'/v\d+/seg05\d\.ts',
      });
      final watch = Stopwatch()..start();
      await rig.engine.seekTo(_second * 320);
      await rig.untilFailed(limit: _second * 60);
      debugPrint(
        'RECOVERY a seek into it: ${watch.elapsed}, at ${rig.place}, '
        '${rig.failures.toList()}',
      );
      expect(rig.failures.single.httpStatus, 404);
      expect(rig.place, closeToTime(_second * 320, _second * 2));
      expect(watch.elapsed, lessThan(_second * 10));
    }, timeout: _minutes);

    // AVPlayer mostly asks again for what it needs there. But if its text is chosen
    // in the wrong moment it asks for each kind of part once, and never again.
    testWidgets('of picture, sound and text, and a film that begins there', (
      tester,
    ) async {
      final origin = await Origin.start('hole');
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths': r'/seg05\d\.',
      });
      final rig = Rig();
      await rig.show(tester);
      final said = <String, Duration>{};
      for (final text in ['', 'en']) {
        for (final at in [300, 306, 312, 318, 324, 335, 345]) {
          rig.heard.clear();
          final watch = Stopwatch()..start();
          await rig.engine.open(
            RemoteSource(
              uri: origin.media('hls/master.m3u8'),
              mediaType: MediaType.hls,
            ),
            start: _second * at,
            budget: littleAhead,
            preferences: TrackPreferences(
              subtitleLanguages: [if (text.isNotEmpty) text],
            ),
          );
          await rig.untilFailed(limit: _second * 40);
          said['$at $text'] = watch.elapsed;
          expect(last(rig).single.httpStatus, 404, reason: '$at $text');
          expect(rig.place, closeToTime(_second * at, _second * 2));
        }
      }
      debugPrint('RECOVERY hole, begins there: $said');
      expect(said.values, everyElement(lessThan(_second * 4)));
    }, timeout: const Timeout(Duration(minutes: 10)));

    for (final text in ['', 'en']) {
      testWidgets('of picture, sound and text, and a seek there '
          '${text.isEmpty ? 'without' : 'with'} its text', (tester) async {
        final origin = await Origin.start('hole');
        final rig = Rig();
        await rig.show(tester);
        await rig.engine.open(
          RemoteSource(
            uri: origin.media('hls/master.m3u8'),
            mediaType: MediaType.hls,
          ),
          budget: littleAhead,
          preferences: TrackPreferences(
            subtitleLanguages: [if (text.isNotEmpty) text],
          ),
        );
        await rig.playsOn(seconds: 2);
        await origin.tell('host', {
          'errrate': 1,
          'errstatus': 404,
          'errpaths': r'/seg05\d\.',
        });
        final watch = Stopwatch()..start();
        await rig.engine.seekTo(_second * 335);
        await rig.untilFailed(limit: _second * 70);
        debugPrint(
          'RECOVERY hole, a seek there, text "$text": ${watch.elapsed}, at '
          '${rig.place}, ${rig.failures.toList()}',
        );
        expect(last(rig).single.httpStatus, 404);
        expect(rig.place, closeToTime(_second * 335, _second * 2));
        expect(watch.elapsed, lessThan(_second * 6));
      }, timeout: _minutes);
    }

    // Which of them it begins with is up to AVPlayer.
    testWidgets('of one quality, and a film that begins there', (tester) async {
      final origin = await Origin.start('hole');
      final rig = Rig();
      await rig.show(tester);
      final refused = <int, int>{};
      for (final height in [1080, 720, 480]) {
        await origin.tell('host', {
          'errrate': 1,
          'errstatus': 404,
          'errpaths': '/v$height/seg05\\d\\.',
          'ttfb': 700,
        });
        rig.heard.clear();
        await rig.engine.open(
          RemoteSource(
            uri: origin.media('hls/master.m3u8'),
            mediaType: MediaType.hls,
          ),
          start: _second * 335,
          budget: littleAhead,
        );
        await rig.playsOn(limit: _second * 40);
        expect(rig.failures, isEmpty, reason: '$height');
        expect(rig.place, closeToTime(_second * 337, _second * 4));
        refused[height] = (await origin.requests())
            .where((it) => it.status == 404 && it.path.contains('/v$height/'))
            .length;
      }
      debugPrint('RECOVERY hole of one, times refused: $refused');
      expect(refused.values, contains(greaterThan(0)));
    }, timeout: _minutes);

    testWidgets('whoever seeks back in time hears nothing of it', (
      tester,
    ) async {
      final origin = await Origin.start('gap');
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths':
            r'/v\d+'
            '$part',
      });
      final rig = Rig();
      await rig.show(tester);
      await rig.engine.open(
        RemoteSource(
          uri: origin.media('hls/master.m3u8'),
          mediaType: MediaType.hls,
        ),
        start: _second * 12,
        budget: littleAhead,
      );
      await rig.until(
        'it stands at the gap',
        () =>
            rig.place > _second * 23 &&
            rig.now.state == PlaybackState.buffering,
        limit: _second * 45,
      );
      await rig.engine.seekTo(_second * 3);
      await rig.playsOn(seconds: 6);
      expect(rig.place, lessThan(_second * 15));
      expect(rig.failures, isEmpty);
      expectStillOn('aether.bypass', rig);
    }, timeout: _minutes);

    // AVPlayer plays on without it, and asks for it again and again.
    testWidgets('of the text, and then the film waits', (tester) async {
      final origin = await Origin.start('gap');
      final rig = await open(
        tester,
        origin,
        'hls/master.m3u8',
        MediaType.hls,
        budget: littleAhead,
      );
      final text = rig.engine.tracks.firstWhere(
        (it) => it.ref.type == TrackType.text && it.label == 'English',
      );
      await rig.engine.selectTrack(text.ref);
      await rig.until(
        'the text is chosen',
        () => rig.engine.tracks.any((it) => it.selected && it.ref == text.ref),
      );
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths': r'/sub_eng/seg00[4-9]\.vtt',
      });
      await rig.until(
        'it is behind the gap',
        () => rig.place > _second * 33,
        limit: _second * 60,
      );
      await origin.tell('stall', {'secs': 14});
      await rig.until(
        'it stands',
        () => rig.now.state == PlaybackState.buffering,
        limit: _second * 40,
      );
      await rig.playsOn(seconds: 2);
      final refused = (await origin.requests()).where((it) => it.status == 404);
      debugPrint('RECOVERY the text: refused ${refused.length} times');
      expect(refused.length, greaterThan(2));
      expect(last(rig), isEmpty);
      expectStillOn('aether.bypass', rig);
    }, timeout: _minutes);

    testWidgets('of the quality that plays, and another one has it', (
      tester,
    ) async {
      final origin = await Origin.start('gap');
      final rig = await open(
        tester,
        origin,
        'hls/master.m3u8',
        MediaType.hls,
        budget: littleAhead,
      );
      // AVPlayer begins low, and has gone over to the better one by then.
      await rig.until('it stays at one', () => rig.place > _second * 8);
      final quality = RegExp(r'/v\d+/');
      final asked = (await origin.requests()).map((it) => it.path);
      final plays = quality.stringMatch(asked.lastWhere(quality.hasMatch))!;
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths': plays + part.substring(1),
      });
      await rig.until(
        'it is behind the gap',
        () => rig.place > _second * 33,
        limit: _second * 45,
      );
      final refused = (await origin.requests()).where((it) => it.status == 404);
      debugPrint('RECOVERY $plays: refused ${refused.length} times');
      expect(refused, isNotEmpty);
      expect(rig.failures, isEmpty);

      // Now it stands for another reason, and that refusal is an old one.
      await origin.tell('stall', {'secs': 14});
      await rig.until(
        'it stands',
        () => rig.now.state == PlaybackState.buffering,
      );
      await rig.playsOn(seconds: 2);
      expect(last(rig), isEmpty);
      expectStillOn('aether.bypass', rig);
    }, timeout: _minutes);

    testWidgets('of the only quality, and AVPlayer leaves it out', (
      tester,
    ) async {
      final origin = await Origin.start('gap');
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths': part,
      });
      final rig = await open(
        tester,
        origin,
        'hls/v720/index.m3u8',
        MediaType.hls,
      );
      await rig.until(
        'it is behind the gap',
        () => rig.place > _second * 33,
        limit: _second * 45,
      );
      expect(rig.failures, isEmpty);
      expectStillOn('aether.bypass', rig);
    }, timeout: _minutes);
  });

  // AVPlayer waits half a minute for a text that the server hasn't got, and then
  // ends the film: with a 403 at once.
  group('a text that is missing:', () {
    const parts = r'/sub_eng/seg\d+\.vtt';
    const list = r'/sub_eng/index';
    TrackInfo? textOf(Rig rig) => rig.engine.tracks
        .where((it) => it.ref.type == TrackType.text && it.selected)
        .firstOrNull;
    TrackInfo english(Rig rig) => rig.engine.tracks.firstWhere(
      (it) => it.ref.type == TrackType.text && it.label == 'English',
    );
    for (final (lost, status, wishes, shows) in [
      (parts, 404, ['en'], null),
      (parts, 403, ['en'], null),
      (parts, 404, ['en', 'es'], 'Spanish'),
      (parts, 403, ['en', 'es'], 'Spanish'),
      (list, 404, ['en'], null),
      (list, 403, ['en'], null),
      // Its server is only in trouble.
      (parts, 503, ['en'], null),
    ]) {
      testWidgets('${lost == list ? 'its list' : 'its parts'}, $status, by the '
          'wish $wishes', (tester) async {
        final origin = await Origin.start('text');
        await origin.tell('host', {
          'errrate': 1,
          'errstatus': status,
          'errpaths': lost,
        });
        final rig = Rig();
        await rig.show(tester);
        final watch = Stopwatch()..start();
        await rig.engine.open(
          RemoteSource(
            uri: origin.media('hls/master.m3u8'),
            mediaType: MediaType.hls,
          ),
          budget: deviceBudget,
          preferences: TrackPreferences(subtitleLanguages: wishes),
        );
        await rig.playsOn(seconds: 1);
        debugPrint('RECOVERY text $lost, $status: plays in ${watch.elapsed}');
        expect(watch.elapsed, lessThan(_second * 8));
        // Without its list it plays at first, and ends after a while.
        await rig.until(
          'it plays on',
          () => rig.place > _second * (lost == list ? 24 : 10),
          limit: _second * 60,
        );
        // Where AVPlayer had begun before the text was chosen, it notices only
        // behind what it had loaded by then that a part is missing: that is a
        // minute, as `deviceBudget` has it.
        await rig.until(
          'the text is off, or the next one shows',
          () =>
              textOf(rig)?.label == shows &&
              (shows == null || _lineOf(rig).startsWith('SPA')),
          limit: _second * 90,
        );
        expect(rig.failures, isEmpty);
        expectStillOn('aether.bypass', rig);
      }, timeout: _minutes);
    }

    testWidgets('its link has run out in the middle of the film', (
      tester,
    ) async {
      final origin = await Origin.start('text');
      final rig = await open(
        tester,
        origin,
        'hls/master.m3u8',
        MediaType.hls,
        budget: littleAhead,
      );
      await rig.engine.selectTrack(english(rig).ref);
      await rig.until('a line shows', () => _lineOf(rig).startsWith('ENG'));
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 403,
        'errpaths': r'/sub_eng/',
      });
      await rig.until(
        'it plays on',
        () => rig.place > _second * 50,
        limit: _second * 100,
      );
      expect(textOf(rig), isNull);
      expect(rig.failures, isEmpty);
      expectStillOn('aether.bypass', rig);
    }, timeout: _minutes);

    // The film's own part is missing here, and AVPlayer says the same of both.
    for (final status in [404, 403]) {
      testWidgets('it is there, and the picture is not, $status', (
        tester,
      ) async {
        final origin = await Origin.start('text');
        final rig = await open(
          tester,
          origin,
          'hls/master.m3u8',
          MediaType.hls,
          budget: littleAhead,
          wishes: const TrackPreferences(subtitleLanguages: ['en']),
        );
        await origin.tell('host', {
          'errrate': 1,
          'errstatus': status,
          'errpaths': r'/v\d+/seg004\.ts',
        });
        // A server that says 403 may let us in again within a minute.
        await rig.untilFailed(limit: _second * (status == 403 ? 110 : 60));
        expect(last(rig).single.httpStatus, status);
        expect(rig.place, closeToTime(_second * 24, _second));
        expect(textOf(rig)?.label, 'English');
      }, timeout: _minutes);
    }

    testWidgets('one part of it, and then the line is slow', (tester) async {
      final origin = await Origin.start('text');
      final rig = await open(
        tester,
        origin,
        'hls/master.m3u8',
        MediaType.hls,
        budget: littleAhead,
      );
      await rig.engine.selectTrack(english(rig).ref);
      await rig.until('a line shows', () => _lineOf(rig).startsWith('ENG'));
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths': r'/sub_eng/seg004\.vtt',
      });
      await rig.until(
        'it is refused',
        () => rig.place > _second * 20,
        limit: _second * 60,
      );
      await origin.tell('stall', {'secs': 10});
      await rig.until(
        'it stands',
        () => rig.now.state == PlaybackState.buffering,
        limit: _second * 40,
      );
      await rig.until(
        'it plays on',
        () => rig.place > _second * 45,
        limit: _second * 60,
      );
      debugPrint('RECOVERY a hole in the text: ${textOf(rig)?.label}');
      expect(textOf(rig)?.label, 'English');
      expect(last(rig), isEmpty);
      expectStillOn('aether.bypass', rig);
    }, timeout: _minutes);

    testWidgets('behind a seek, and once more when it is there again', (
      tester,
    ) async {
      final origin = await Origin.start('text');
      final rig = await open(tester, origin, 'hls/master.m3u8', MediaType.hls);
      await rig.engine.selectTrack(english(rig).ref);
      await rig.until('a line shows', () => _lineOf(rig).startsWith('ENG'));
      await origin.tell('host', {
        'errrate': 1,
        'errstatus': 404,
        'errpaths': parts,
      });
      final watch = Stopwatch()..start();
      // Twice: the button for ten seconds more is pressed quickly.
      unawaited(rig.engine.seekTo(_second * 290));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await rig.engine.seekTo(_second * 300);
      await rig.until(
        'it plays there',
        () => rig.place > _second * 306,
        limit: _second * 60,
      );
      debugPrint(
        'RECOVERY text behind a seek: 6 s later after ${watch.elapsed}, '
        '${textOf(rig)?.label}',
      );
      expect(watch.elapsed, lessThan(_second * 14));
      expect(rig.failures, isEmpty);

      await origin.tell('host', {'errrate': 0});
      await rig.engine.selectTrack(const TrackRef.off(TrackType.text));
      await rig.until('it is off', () => textOf(rig) == null);
      await rig.engine.selectTrack(english(rig).ref);
      await rig.until(
        'its lines are back',
        () => textOf(rig) != null && _lineOf(rig).startsWith('ENG'),
        limit: _second * 90,
      );
      expect(rig.failures, isEmpty);
      expectStillOn('aether.bypass', rig);
    }, timeout: _minutes);
  });

  group('a text that is missing behind a seek, and the viewer', () {
    // AVPlayer waits for the old one all the same.
    for (final next in ['Spanish', null]) {
      testWidgets(next == null ? 'takes it off' : 'takes another', (
        tester,
      ) async {
        final origin = await Origin.start('text');
        final rig = await open(
          tester,
          origin,
          'hls/master.m3u8',
          MediaType.hls,
          wishes: const TrackPreferences(subtitleLanguages: ['en']),
        );
        await rig.until('a line shows', () => _lineOf(rig).startsWith('ENG'));
        await origin.tell('host', {
          'errrate': 1,
          'errstatus': 404,
          'errpaths': r'/sub_eng/seg\d+\.vtt',
        });
        final watch = Stopwatch()..start();
        await rig.engine.seekTo(_second * 300);
        await Future<void>.delayed(_second);
        final waits = rig.now.state == PlaybackState.buffering;
        await rig.engine.selectTrack(
          next == null
              ? const TrackRef.off(TrackType.text)
              : rig.engine.tracks.firstWhere((it) => it.label == next).ref,
        );
        await rig.until(
          'it plays there',
          () => rig.place > _second * 306,
          limit: _second * 60,
        );
        debugPrint(
          'RECOVERY $next in a seek (waits: $waits): 6 s later after '
          '${watch.elapsed}',
        );
        expect(watch.elapsed, lessThan(_second * 14));
        if (next != null) {
          await rig.until(
            'its lines show',
            () => _lineOf(rig).startsWith('SPA'),
            limit: _second * 40,
          );
        }
        expect(rig.failures, isEmpty);
        expectStillOn('aether.bypass', rig);
      }, timeout: _minutes);
    }
  });

  group('a host', () {
    for (final (name, path, host) in [
      ('without ranges', 'prog.mp4', {'norange': 1}),
      ('with one connection at a time', 'prog.mp4', {'maxconns': 1}),
      ('whose ETag changes', 'prog.mp4', {'etagflip': 1}),
      ('that answers in chunks', 'prog.mp4', {'chunked': 1}),
      (
        'that refuses every fifth part',
        'hls/master.m3u8',
        {'errrate': 0.2, 'errstatus': 503, 'errpaths': r'\.(ts|m4s)$'},
      ),
    ]) {
      testWidgets(name, (tester) async {
        final origin = await Origin.start('host');
        await origin.tell('host', host);
        final type = path.endsWith('m3u8')
            ? MediaType.hls
            : MediaType.progressive;
        final rig = await open(tester, origin, path, type);
        final canSeek = rig.now.isSeekable;
        debugPrint('RECOVERY $name: ${rig.now.route}, seeks: $canSeek');
        if (canSeek) {
          for (final by in [60, -30, 120]) {
            await rig.seekAndLand(rig.place + _second * by);
            await rig.playsOn(seconds: 2);
          }
          await rig.seekAndLand(rig.now.duration - _second * 8);
          await rig.until(
            'it ends',
            () => rig.now.state == PlaybackState.ended,
            limit: _second * 60,
          );
        } else {
          await rig.playsOn(seconds: 10);
        }
        expect(last(rig), isEmpty);
        expectStillOn(type == MediaType.hls ? 'aether.bypass' : _ofFiles, rig);
      }, timeout: _minutes);
    }

    // It holds a part of the film, and plays that to its end first.
    for (final onMpv in [false, true]) {
      testWidgets('without ranges, and a film that breaks off can only begin '
          'again, ${onMpv ? 'mpv' : 'AetherEngine'}', (tester) async {
        final origin = await Origin.start('again');
        await origin.tell('host', {'norange': 1});
        // Faster, and all of the film is there before anything breaks.
        await origin.tell('rate', {'kbps': 30000});
        await _diagnostics.sendAllToMpv(onMpv);
        addTearDown(() => _diagnostics.sendAllToMpv(false));
        final rig = Rig();
        await rig.show(tester);
        final film = origin.film('accept/prog_20m.mp4');
        await rig.open(film);
        await rig.playsOn(seconds: 5);
        final route = rig.now.route;
        await origin.tell('drop', {'secs': 5});
        await rig.untilFailed(limit: _second * 120);
        debugPrint(
          'RECOVERY breaks off on $route: at ${rig.place}, '
          '${rig.failures.toList()}',
        );
        expect(last(rig).single.kind, FailureKind.wholeFileOnly);
        expect(rig.place, greaterThan(_second * 4));
        expect(rig.states, isNot(contains(PlaybackState.ended)));

        await rig.open(film);
        await rig.playsOn(seconds: 2);
        expect(rig.place, lessThan(_second * 30));
        expect(last(rig), hasLength(1));
        expectStillOn(route, rig);
      }, timeout: _minutes);
    }

    // There AetherEngine hands AVPlayer a playlist that grows, and AVPlayer
    // begins such a one near its end. The lighter a film is, the more of it is
    // there by then. Nobody can go back in it.
    testWidgets('without ranges, and a light film begins at its beginning', (
      tester,
    ) async {
      final origin = await Origin.start('light');
      await origin.tell('host', {'norange': 1});
      for (var i = 0; i < 5; i++) {
        final rig = Rig();
        await rig.show(tester);
        await _diagnostics.watchPictures();
        await rig.open(origin.film('formats/light.mp4'));
        await rig.playsOn(seconds: 2);
        final shown = await _diagnostics.pictures();
        expect(shown?.farthest, lessThan(_second * 4), reason: 'it is hidden');
        final places = rig.snapshots.map((it) => it.clock.anchor);
        debugPrint('RECOVERY light: ${places.toList()} on ${rig.now.route}');
        expect(places, everyElement(lessThan(_second * 4)));
        expect(rig.now.isSeekable, isFalse);
        expect(rig.failures, isEmpty);
        expectStillOn(_ofFiles, rig);
        // Hidden until then, it has to be seen again.
        await _diagnostics.watchPictures();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final seen = await _diagnostics.pictures();
        expect(seen?.picture, isTrue);
        expect(seen?.longestBlack, Duration.zero);
        await rig.dispose();
      }
    });

    // Behind another film, and in a pause, the engine says 0:00 until it plays,
    // wherever AVPlayer has begun.
    testWidgets('without ranges, and a light film begins at its beginning '
        'behind another one and in a pause', (tester) async {
      final origin = await Origin.start('light again');
      await origin.tell('host', {'norange': 1});
      final rig = Rig();
      await rig.show(tester);
      for (final plays in [true, true, true, false, false, true]) {
        final before = rig.snapshots.length;
        await _diagnostics.watchPictures();
        await rig.open(origin.film('formats/light.mp4'), autoPlay: plays);
        if (!plays) {
          await rig.until('it is ready', () => rig.isReady);
          await Future<void>.delayed(_second);
          await rig.engine.play();
        }
        await rig.playsOn(seconds: 2);
        final places = rig.snapshots.skip(before).map((it) => it.clock.anchor);
        final shown = await _diagnostics.pictures();
        debugPrint(
          'RECOVERY light, plays at once $plays: ${places.toList()}, '
          'shown up to ${shown?.farthest}',
        );
        expect(places, everyElement(lessThan(_second * 4)));
        expect(shown?.farthest, lessThan(_second * 8), reason: 'it is hidden');
        await _diagnostics.watchPictures();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect((await _diagnostics.pictures())?.longestBlack, Duration.zero);
        expect(rig.failures, isEmpty);
        expectStillOn(_ofFiles, rig);
      }
    });
  });

  // AetherEngine gives the source up after some 40 s of refusals.
  if (!isSimulator) {
    const muchAhead = BufferBudget(
      maxBytes: 256 << 20,
      minBuffer: Duration(seconds: 15),
      maxBuffer: Duration(seconds: 90),
      startBuffer: _second,
      afterRebuffer: Duration(seconds: 3),
      backBuffer: Duration(seconds: 60),
      diskCacheBytes: 512 << 20,
    );

    testWidgets('a link that has run out, and all that is loaded plays', (
      tester,
    ) async {
      final origin = await Origin.start('rest');
      final rig = await open(
        tester,
        origin,
        'as/expires=8,expirescut=1/prog.mkv',
        MediaType.progressive,
        budget: muchAhead,
      );
      await rig.until(
        'the app hears of it',
        () => rig.failures.any((it) => it.kind == FailureKind.expired),
        limit: _second * 60,
      );
      final (loaded, told) = (rig.now.buffered, rig.place);
      // More than that comes yet: what the engine's reader has in hand.
      await rig.until(
        'it stands',
        () => rig.now.state == PlaybackState.buffering || last(rig).isNotEmpty,
        limit: _second * 330,
      );
      debugPrint(
        'RECOVERY rest: told at $told with $loaded loaded, stands at '
        '${rig.place}, ${rig.failures.toList()}',
      );
      expect(loaded - told, greaterThan(_second * 50));
      expect(rig.place, greaterThan(loaded - _second * 8));
      // At the refusal, and once more when the picture stands.
      expect(
        rig.failures.map((it) => it.kind),
        everyElement(FailureKind.expired),
      );
      expect(last(rig), isEmpty, reason: 'it is asked for a minute more');
    }, timeout: const Timeout(Duration(minutes: 8)));

    // Of these the engine says nothing by itself. The film still loads then: with
    // all that it wants in hand its reader asks for nothing, and nobody can know.
    for (final gone in ['page', '404']) {
      testWidgets('$gone in its place, and what is loaded plays', (
        tester,
      ) async {
        final origin = await Origin.start('gone');
        await origin.tell('rate', {'kbps': 20000});
        final rig = await open(
          tester,
          origin,
          gone == 'page' ? 'as/page=8/prog.mkv' : 'prog.mkv',
          MediaType.progressive,
          budget: muchAhead,
        );
        await Future<void>.delayed(_second * 8);
        if (gone != 'page') {
          await origin.tell('status', {'code': int.parse(gone), 'secs': 600});
        }
        // The line that is open would go on for the whole film.
        await origin.tell('drop', {'secs': 1});
        final watch = Stopwatch()..start();
        await rig.until(
          'the app hears of it',
          () => rig.failures.isNotEmpty,
          limit: _second * 30,
        );
        debugPrint(
          'RECOVERY $gone: told after ${watch.elapsed}, at ${rig.place} with '
          '${rig.now.buffered} loaded, ${rig.failures.toList()}',
        );
        expect(rig.failures.single.kind, FailureKind.expired);
        expect(rig.failures.single.recoverable, isTrue);
        expect(rig.now.state, PlaybackState.ready, reason: 'it plays on');
        final (from, asked) = (rig.place, (await origin.requests()).length);
        await Future<void>.delayed(_second * 10);
        expect(rig.place, closeToTime(from + _second * 10, _second * 2));
        expect(rig.failures, hasLength(1));
        debugPrint(
          'RECOVERY $gone: asked ${(await origin.requests()).length - asked} '
          'times in the next 10 s',
        );
        // Behind a jump nothing is left to play.
        watch.reset();
        await rig.engine.seekTo(_second * 500);
        await rig.untilFailed(limit: _second * 70);
        debugPrint(
          'RECOVERY $gone: given up ${watch.elapsed} behind a jump, '
          '${last(rig).toList()}',
        );
        expect(watch.elapsed, lessThan(_second * 9));
        expect(
          last(rig).single.kind,
          gone == 'page' ? FailureKind.expired : FailureKind.network,
        );
      }, timeout: _minutes);
    }

    // By then the engine takes no jump any more, so the film opens anew there.
    testWidgets('refused for long, let in again, and a jump', (tester) async {
      final origin = await Origin.start('again');
      // Over a faster line the reader soon has minutes in hand, and asks nobody.
      await origin.tell('rate', {'kbps': 60000});
      final rig = await open(
        tester,
        origin,
        'prog.mkv',
        MediaType.progressive,
        budget: muchAhead,
      );
      await Future<void>.delayed(_second * 6);
      // The line that is open would go on for the whole film.
      await origin.tell('status', {'code': 403, 'secs': 600});
      await origin.tell('drop', {'secs': 1});
      await rig.until(
        'the app hears of it',
        () => rig.failures.any((it) => it.kind == FailureKind.expired),
        limit: _second * 60,
      );
      final watch = Stopwatch()..start();
      await rig.until(
        'the engine has given it up',
        () => watch.elapsed > _second * 45,
        limit: _second * 60,
      );
      expect(rig.now.state, PlaybackState.ready, reason: 'it plays on');
      await origin.tell('reset');
      final to = rig.place + _second * 20;
      await rig.engine.seekTo(to);
      watch.reset();
      await rig.playsOn(limit: _second * 20);
      debugPrint(
        'RECOVERY jump: to $to, there after ${watch.elapsed}, at '
        '${rig.place}, ${rig.failures.toList()}',
      );
      expect(rig.place, closeToTime(to + _second * 2, _second * 3));
      expect(last(rig), isEmpty);
    }, timeout: _minutes);
  }

  group('what the first engine refuses', () {
    testWidgets('opens on mpv once, and at its place', (tester) async {
      final origin = await Origin.start('fallback');
      final door = await Door.open(origin);
      final rig = Rig();
      await rig.show(tester);
      await rig.open(
        RemoteSource(
          uri: door.uri('dash/manifest.mpd', as: 'watch'),
          mediaType: MediaType.progressive,
        ),
        start: _second * 60,
      );
      await rig.playsOn();
      expect(rig.now.route, 'mpv');
      expect(rig.place, closeToTime(_second * 62, _second * 3));
      expect(rig.failures.map((it) => it.recoverable), [true]);
      expect(rig.states, isNot(contains(PlaybackState.failed)));
    });

    // Behind its last byte AetherEngine would ask for more hundreds of times a
    // second, and a server may shut us out for that.
    testWidgets('a film that is shorter than its server says', (tester) async {
      final origin = await Origin.start('longer');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(
        RemoteSource(
          uri: origin.media('as/length=+1M/prog.mkv'),
          mediaType: MediaType.progressive,
        ),
      );
      await rig.playsOn(seconds: 2);
      final started = (await origin.requests()).length;
      await rig.engine.seekTo(_second * 420);
      final watch = Stopwatch()..start();
      await rig.playsOn(seconds: 2);
      final asked = (await origin.requests()).length;
      debugPrint(
        'RECOVERY shorter: ${rig.now.route}, at ${rig.place} after '
        '${watch.elapsed}, asked $started times, then ${asked - started}',
      );
      expect(rig.now.route, 'mpv');
      expect(rig.place, closeToTime(_second * 422, _second * 3));
      expect(asked, lessThan(40));
      expect(last(rig), isEmpty);
      expect(rig.states, isNot(contains(PlaybackState.failed)));
    });

    // The film is lost there: what plays next is another mirror, and never the
    // next episode.
    for (final (onMpv, resumes) in [
      (true, true),
      (true, false),
      (false, true),
      (false, false),
    ]) {
      testWidgets('an MP4 from a server that makes up its ranges has no end, '
          '${onMpv ? 'mpv' : 'AetherEngine'}, '
          '${resumes ? 'resumed' : 'behind a seek'}', (tester) async {
        final origin = await Origin.start('made-up');
        final door = await Door.open(origin);
        door.piece = 4 << 20;
        await _diagnostics.sendAllToMpv(onMpv);
        addTearDown(() => _diagnostics.sendAllToMpv(false));
        final rig = Rig();
        await rig.show(tester);
        await rig.open(
          RemoteSource(
            uri: door.uri('prog.mp4'),
            mediaType: MediaType.progressive,
          ),
          start: resumes ? _second * 500 : null,
        );
        final waiting = Stopwatch()..start();
        var sent = _second * 500;
        if (!resumes) {
          // AetherEngine compares the first bytes that it reads twice. Playing
          // through AVPlayer it does so before the seek, and stops there.
          await rig.until(
            'it has played 2 s, or is over',
            () => last(rig).isNotEmpty || rig.plays && rig.place >= _second * 2,
          );
          if (last(rig).isEmpty) {
            waiting.reset();
            await rig.engine.seekTo(sent);
          } else {
            expect((onMpv, _ofFiles), (false, 'aether.loopback'));
            sent = Duration.zero;
          }
        }
        await rig.until(
          'it is over, or plays on',
          () => last(rig).isNotEmpty || rig.states.last == PlaybackState.ended,
          limit: _second * 90,
        );
        debugPrint(
          'RECOVERY made up, mpv $onMpv, resumed $resumes: ${rig.now.route}, '
          'at ${rig.place}, after ${waiting.elapsedMilliseconds} ms, '
          '${rig.failures.toList()}',
        );
        expect(rig.states, isNot(contains(PlaybackState.ended)));
        expect(last(rig), hasLength(1));
        // The next mirror opens there. If AetherEngine finds out only behind the
        // seek, it stands at the picture that comes whole before that place, and
        // this film has one each ten seconds.
        final before = onMpv || resumes ? _second * 5 : _second * 11;
        expect(rig.place, greaterThan(sent - before));
        expect(rig.place, lessThan(sent + _second * 5));
        // By itself AetherEngine's software route would play on without a picture
        // for 13 s or more.
        if (rig.now.route == _software) {
          expect(last(rig).single.message, contains('sourceFabricatesRanges'));
          expect(waiting.elapsed, lessThan(_second * 8));
        }
      });
    }

    testWidgets('and mpv too, has failed once', (tester) async {
      final origin = await Origin.start('nobody');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(origin.film('subs_eng.srt'));
      await rig.untilFailed();
      await Future<void>.delayed(_second * 3);
      expect(last(rig), hasLength(1));
      expect(
        rig.states.where((it) => it == PlaybackState.failed),
        hasLength(1),
      );
      debugPrint('RECOVERY nobody: ${rig.failures.toList()}');
      await rig.open(origin.film('prog.mkv'));
      await rig.playsOn();
    });
  });
}
