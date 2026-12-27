// What a playing film can be told, and what it tells: the speed, the sound, the
// decoder, the film that comes next, its size and its numbers.
//
// Serve the media from the repository's root, with one more file in them:
//   ffmpeg -i tool/qoe/media/prog.mp4 -t 20 -map 0:v:0 -map 0:a:0 -c copy \
//     -aspect 64:27 -bsf:v h264_metadata=sample_aspect_ratio=4/3 tool/qoe/media/anamorphic.mp4
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/settings_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';
import 'support/memory.dart';

const _second = Duration(seconds: 1);

const _night = AudioCompressor(thresholdDb: -30, ratio: 4, makeupDb: 10);

/// The time this process has spent on any core.
Duration _cpuTime() {
  const ofThisProcess = 12; // CLOCK_PROCESS_CPUTIME_ID
  final read = DynamicLibrary.process()
      .lookupFunction<Uint64 Function(Int32), int Function(int)>(
        'clock_gettime_nsec_np',
      );
  return Duration(microseconds: read(ofThisProcess) ~/ 1000);
}

/// [at]: from this second on. Null: nobody says where, as with a channel.
Future<Rig> _playing(
  WidgetTester tester,
  PlaybackSource film, {
  int? at = 0,
}) async {
  final rig = Rig();
  await rig.show(tester);
  await rig.open(film, start: at == null ? null : _second * at);
  await rig.playsOn();
  return rig;
}

void main() {
  startDeviceTests();

  testWidgets('it plays as fast as it is told, also the next one', (
    tester,
  ) async {
    final origin = await Origin.start('rate');
    final rig = await _playing(tester, origin.film('prog.mp4'));
    Future<void> measure(double rate) async {
      // For a second after a start the place may be a little ahead: the engine
      // moves its own clock a quarter of a second later than it says.
      await rig.playsOn(seconds: 3);
      final (from, clock) = (rig.place, Stopwatch()..start());
      await Future<void>.delayed(_second * 4);
      final went =
          (rig.place - from).inMilliseconds / clock.elapsedMilliseconds;
      debugPrint('SETTINGS $rate: went at ${went.toStringAsFixed(3)}');
      expect(went, closeTo(rate, rate * 0.06));
      expect(rig.now.clock.rate, rate);
    }

    for (final rate in [1.5, 0.5, 2.0]) {
      await rig.engine.setRate(rate);
      await measure(rate);
    }
    await rig.engine.pause();
    await rig.until('it is paused', () => rig.now.paused && rig.isReady);
    // The software route says its place four times a second, so at twice the
    // speed the last word before the pause may be half a second old.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    // A speed is no wish to play.
    await rig.engine.setRate(1.5);
    await rig.staysPaused(rig.place);
    await rig.engine.play();
    await measure(1.5);
    await rig.open(origin.film('prog.mkv'));
    await rig.until('the next one opens', () => rig.now.state == .opening);
    await measure(1.5);
    // A delay has the engine open the film anew, and it hears of the new speed
    // in the midst of that.
    await rig.engine.setDelays(audio: const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await rig.engine.setRate(1);
    await measure(1);
    await rig.engine.setVolume(0.3);
    await rig.until('it is quieter', () => rig.now.volume == 0.3);
    expect(rig.failures, isEmpty);
  });

  group('without a new opening, and at its place:', () {
    /// [change] has the engine open the film anew, and nobody notices.
    Future<void> goesUnseen(
      Rig rig,
      Future<void> Function() change, {
      bool isPaused = false,
    }) async {
      final (place, before) = (rig.place, rig.heard.length);
      await change();
      await Future<void>.delayed(_second * 2);
      await rig.until('it is ready again', () => rig.isReady);
      final states = rig.since(before);
      debugPrint('SETTINGS states: ${states.map((it) => it.name)}');
      expect(states, isNot(contains(PlaybackState.opening)));
      for (final it in rig.heard.skip(before).whereType<PlayerSnapshot>()) {
        expect(it.duration, greaterThan(_second * 598));
        expect(it.clock.anchor, greaterThan(place - _second));
      }
      if (isPaused) {
        await rig.staysPaused(place);
      } else {
        await rig.playsOn();
        expect(rig.place, closeToTime(place + _second * 3, _second * 3));
      }
      expect(rig.failures, isEmpty);
    }

    testWidgets('a delay of the sound', (tester) async {
      final origin = await Origin.start('delay');
      final rig = await _playing(tester, origin.film('prog.mkv'));
      await rig.seekAndLand(_second * 100);
      await rig.playsOn();
      // As a slider sends them.
      await goesUnseen(rig, () async {
        for (final ms in [20, 60, 110, 150]) {
          await rig.engine.setDelays(audio: Duration(milliseconds: ms));
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      });
      await rig.engine.pause();
      await rig.until('it is paused', () => rig.now.paused && rig.isReady);
      await goesUnseen(rig, rig.engine.setDelays, isPaused: true);
      await rig.engine.play();
      await rig.playsOn();
    });

    testWidgets('from a server without ranges, where it waits', (tester) async {
      final origin = await Origin.start('noranges');
      await origin.tell('host', {'norange': 1});
      final rig = await _playing(tester, origin.film('prog.mkv'));
      await rig.playsOn(seconds: 5);
      final asked = (await origin.requests()).length;
      await goesUnseen(
        rig,
        () => rig.engine.setDelays(audio: const Duration(milliseconds: 100)),
      );
      expect(await origin.requests(), hasLength(asked));
    }, skip: !Platform.isIOS);

    testWidgets('another sound, right behind a delay', (tester) async {
      final origin = await Origin.start('delaysound');
      final rig = await _playing(tester, origin.film('prog.mkv'), at: 100);
      List<TrackInfo> sounds() => [
        for (final it in rig.engine.tracks)
          if (it.ref.type == TrackType.audio) it,
      ];
      await goesUnseen(rig, () async {
        await rig.engine.setDelays(audio: const Duration(milliseconds: 100));
        // As the delay goes to the engine.
        await Future<void>.delayed(const Duration(milliseconds: 190));
        await rig.engine.selectTrack(sounds().last.ref);
      });
      await rig.until('the other one plays', () => sounds().last.selected);
      await rig.playsOn(seconds: 3);
      expect(sounds().last.selected, isTrue);
    });

    testWidgets('a seek right behind a delay lands', (tester) async {
      final origin = await Origin.start('delayseek');
      final rig = await _playing(tester, origin.film('prog.mp4'));
      final before = rig.heard.length;
      await rig.engine.setDelays(audio: const Duration(milliseconds: -200));
      // Once before the engine opens it anew, and once in the midst of it.
      for (final (wait, to) in [(20, 200), (220, 300)]) {
        await Future<void>.delayed(Duration(milliseconds: wait));
        await rig.engine.seekTo(_second * to);
      }
      await rig.seekAndLand(_second * 400);
      await rig.playsOn(seconds: 2);
      expect(rig.place, closeToTime(_second * 403, _second * 4));
      expect(rig.since(before), isNot(contains(PlaybackState.opening)));
    });

    testWidgets('a compressor, on and off', (tester) async {
      final origin = await Origin.start('night');
      final rig = await _playing(tester, origin.film('prog.mp4'), at: 100);
      for (final compressor in [_night, null]) {
        await goesUnseen(
          rig,
          () => rig.engine.configure(EngineOptions(compressor: compressor)),
        );
        final sound = (await rig.engine.stats()).audioDecoder;
        debugPrint('SETTINGS compressor ${compressor != null}: $sound');
      }
    });

    testWidgets("the engine's own decoder, and back", (tester) async {
      final origin = await Origin.start('decoder');
      final rig = await _playing(tester, origin.film('prog.mp4'), at: 100);
      final usual = rig.now.route;
      for (final mode in [DecoderMode.swPlusHw, DecoderMode.auto]) {
        await goesUnseen(
          rig,
          () => rig.engine.configure(EngineOptions(decoderMode: mode)),
        );
        // On a Mac its picture may not show, so there it stays as it is.
        final isOwn = mode == DecoderMode.swPlusHw && Platform.isIOS;
        expect(rig.now.route, isOwn ? 'aether.software' : usual);
        final hasHardware = !isOwn && !isSimulator;
        expect((await rig.engine.stats()).hardwareVideo, hasHardware);
      }
    });
  });

  testWidgets('a film that was loaded ahead has its beginning', (tester) async {
    final rig = Rig();
    await rig.show(tester);

    /// Whether it asks for its beginning when it is opened.
    Future<bool> asksForTheStart(
      String name, {
      required bool isAhead,
      bool stops = false,
    }) async {
      var origin = await Origin.start('first$name');
      await rig.open(origin.film('prog.mkv'));
      await rig.playsOn();
      origin = await Origin.start(name);
      final film = origin.film('prog.mp4');
      if (isAhead) {
        await rig.engine.preload(film, budget: deviceBudget);
        await waitUntil('it is loaded ahead', () async {
          final all = await origin.requests();
          return all.any((it) => it.path.endsWith('prog.mp4'));
        });
        await Future<void>.delayed(_second * 2);
      }
      if (stops) {
        await rig.engine.stop();
        await rig.until('it is idle', () => rig.now.state == .idle);
      }
      final before = (await origin.requests()).length;
      await rig.open(film);
      await rig.until('it opens', () => rig.now.state == .opening);
      await rig.playsOn();
      final asked = (await origin.requests()).skip(before);
      return asked.any(
        (it) => it.path.endsWith('prog.mp4') && it.range.startsWith('bytes=0-'),
      );
    }

    expect(await asksForTheStart('fresh', isAhead: false), isTrue);
    expect(await asksForTheStart('ahead', isAhead: true), isFalse);
    expect(
      await asksForTheStart('gone', isAhead: true, stops: true),
      isTrue,
      reason: 'a stop lets go of it',
    );
  });

  testWidgets('it says how large it shows, and what decodes it', (
    tester,
  ) async {
    final origin = await Origin.start('size');
    final rig = await _playing(tester, origin.film('prog.mp4'));
    expect((rig.now.videoWidth, rig.now.videoHeight), (1920, 1080));
    final stats = await rig.engine.stats();
    debugPrint('SETTINGS $stats');
    expect(stats.videoDecoder, contains('H264'));
    expect(stats.audioDecoder, isNotEmpty);
    expect(stats.videoBitrate, greaterThan(100000));
    expect(stats.route, startsWith('aether.'));
    expect('$stats', isNot(contains('127.0.0.1')));
    expect(
      rig.heard.whereType<DecoderSelected>().map((it) => it.type).toSet(),
      {TrackType.video, TrackType.audio},
    );

    // Its pixels are a third wider than they are high.
    await rig.open(origin.film('anamorphic.mp4'));
    await rig.until('it is wider', () => rig.now.videoWidth == 2560);
    expect(rig.now.videoHeight, 1080);
  });

  testWidgets('a channel without a playlist is live, and has a window', (
    tester,
  ) async {
    final origin = await Origin.start('channel');
    final rig = await _playing(tester, origin.film('live.ts'), at: null);
    // Nobody has said that it is one, so it has to keep pace with the time for a
    // minute: a film over a slow line does so for some seconds.
    await rig.until('it is live', () => rig.now.isLive, limit: _second * 100);
    expect(rig.now.duration, Duration.zero);
    await rig.playsOn(seconds: 12, limit: _second * 40);
    final (start, end) = (rig.now.seekableStart, rig.now.seekableEnd);
    debugPrint('SETTINGS window: $start to $end, at ${rig.place}');
    expect(end! - start!, greaterThan(_second * 8));
    expect(rig.failures, isEmpty);
  });

  testWidgets('at rest it asks nothing, says nothing and does nothing', (
    tester,
  ) async {
    // Else the test draws each frame of the display anew, and a surface makes every
    // one dearer: more than all that is measured here.
    final binding = LiveTestWidgetsFlutterBinding.instance;
    final policy = binding.framePolicy;
    Future<Duration> spent(String name) async {
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.benchmark;
      final before = _cpuTime();
      await Future<void>.delayed(_second * 10);
      final time = _cpuTime() - before;
      binding
        ..framePolicy = policy
        ..scheduleForcedFrame();
      debugPrint('SETTINGS $name: ${time.inMilliseconds} ms of 10 s');
      return time;
    }

    final origin = await Origin.start('rest');
    final rig = Rig();
    await rig.show(tester);
    await Future<void>.delayed(_second * 2);
    // The test has work of its own.
    final idle = await spent('nothing open');
    await rig.open(origin.film('prog.mp4'));
    await rig.playsOn();
    await rig.engine.pause();
    await rig.until('it is paused', () => rig.now.paused && rig.isReady);
    for (final name in ['paused', 'stopped']) {
      // It may still load what it had begun.
      await Future<void>.delayed(_second * 15);
      final (heard, asked) = (rig.heard.length, await origin.requests());
      final more = await spent(name) - idle;
      expect(rig.heard.skip(heard), isEmpty, reason: name);
      expect(await origin.requests(), hasLength(asked.length), reason: name);
      expect(more, lessThan(const Duration(milliseconds: 200)), reason: name);
      await rig.engine.stop();
      await rig.until('it is idle', () => rig.now.state == .idle);
    }
  });

  testWidgets('ten films later it needs no more memory', (tester) async {
    final origin = await Origin.start('ten');
    final rig = Rig();
    await rig.show(tester);
    final sizes = <Memory>[];
    for (var i = 0; i < 10; i++) {
      await rig.open(origin.film(i.isEven ? 'prog.mp4' : 'prog.mkv'));
      await rig.playsOn();
      await rig.engine.stop();
      await rig.until('it is idle', () => rig.now.state == .idle);
      sizes.add(await Memory.now());
    }
    debugPrint('SETTINGS MB held after each, of its footprint: $sizes');
    expect(sizes.last.held, lessThan(sizes.first.held * 1.2));
    expect(rig.failures, isEmpty);
  });
}
