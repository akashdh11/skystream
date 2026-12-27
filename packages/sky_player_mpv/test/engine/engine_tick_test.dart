import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';
import 'fake_clock.dart';

const film = 'https://host.example/film.mkv';

void main() {
  group('a slow mpv:', () => tickTests(isQuick: false));
  group('a quick mpv:', () => tickTests(isQuick: true));

  test('a tick before mpv has said all of it decides nothing', () {
    onFakeClock((clock) {
      final mpv = _Drawling();
      final engine = MpvPlayerEngine(
        MpvEngineConfig(
          clientFactory: (_) async => mpv,
          host: const MpvHostInfo(
            // Without a window it asks for nothing else.
            platform: MpvPlatform.macos,
            programFolder: '/app',
          ),
        ),
      );
      final events = <PlayerEvent>[];
      engine.events.listen(events.add);
      unawaited(engine.open(sourceOf(film), budget: BufferBudget.test));
      clock.settle();
      mpv.tell(const MpvStartFile(1));
      mpv.tell(
        const MpvEndFile(
          entryId: 1,
          reason: MpvEndFileReason.error,
          error: MpvError.loadingFailed,
        ),
      );
      clock.pass(seconds(1));
      expect(clock.timers, 1, reason: 'The tick runs all the while.');
      expect(events, isEmpty);

      mpv.tell(
        const MpvLogMessage(
          prefix: 'curl',
          level: 'error',
          text: 'HTTP error 403',
        ),
      );
      mpv.tell(const MpvSettled());
      clock.settle();
      expect((events.single as Failed).message, 'HTTP error 403');
      unawaited(engine.dispose());
      clock.settle();
      expect(clock.timers, 0);
    });
  });
}

/// An mpv whose every word comes when the test says so. The fake one says all of
/// a batch in no time.
final class _Drawling extends Fake implements MpvClient {
  final _events = StreamController<MpvEvent>.broadcast();

  void tell(MpvEvent event) => _events.add(event);

  @override
  Map<String, int> get refusedOptions => const {};

  @override
  Stream<MpvEvent> get events => _events.stream;

  @override
  Future<Object?> commandNamed(String name, Map<String, Object?> args) async =>
      {'playlist_entry_id': 1};

  @override
  Future<Object?> command(List<Object?> command) async => null;

  @override
  Future<void> setProperty(String name, Object value) async {}

  @override
  Future<Object?> getProperty(String name) async => null;

  @override
  void observeProperty(String name) {}

  @override
  Future<void> destroy() async {}
}

void tickTests({required bool isQuick}) {
  void withFilm(void Function(EngineUnderTest it) body, {double time = 10}) =>
      EngineUnderTest.run(isQuick: isQuick, (it) {
        it.play(film, time: time);
        body(it);
      });

  group('while it plays', () {
    test('at most four snapshots a second go out', () {
      withFilm((it) {
        it.told.clear();
        for (var i = 0; i < 40; i++) {
          // A stream changes something all the time.
          it
            ..tell((fake) => fake.properties['duration'] = 600.0 + i)
            ..tell((fake) => fake.change('audio-params', {'samplerate': i}))
            ..pass(seconds(0.05));
        }
        expect(it.snapshots, hasLength(inInclusiveRange(7, 8)));
        expect(it.position, closeTo(12, 0.05));
        expect(it.current.duration.inSeconds, greaterThan(630));
      });
    });

    test('the clock follows the film', () {
      withFilm((it) {
        // mpv falls behind a little.
        it.tell((fake) => fake.properties['time-pos'] = 9.8);
        it.pass(seconds(0.25));
        expect(it.position, closeTo(10.05, 0.06));
      });
    });

    test('a pause is reported at once, and so is its end', () {
      withFilm((it) {
        it
          ..pass(seconds(0.1))
          ..ask((engine) => engine.pause());
        expect(it.current.paused, isTrue);
        expect(it.current.clock.playing, isFalse);
        expect(it.position, closeTo(10.1, 0.01));
        expect(it.state, PlaybackState.ready);
        it.ask((engine) => engine.play());
        expect(it.current.paused, isFalse);
      });
    });

    test('another speed is reported at once', () {
      withFilm((it) {
        it
          ..pass(seconds(0.1))
          ..ask((engine) => engine.setRate(2));
        expect(it.current.clock.rate, 2);
      });
    });

    test('what mpv does not say by itself is asked for', () {
      withFilm((it) {
        // Its connection has died, and it says nothing of that.
        it.fake.requests.clear();
        it.pass(seconds(1));
        for (final property in ['time-pos', 'demuxer-cache-state']) {
          expect(
            it.fake.requests.where((it) => it == 'get $property'),
            hasLength(4),
          );
        }
      });
    });

    test('questions do not pile up while mpv is slow', () {
      withFilm((it) {
        final letGo = it.fake.hold('time-pos');
        it.fake.requests.clear();
        it.pass(seconds(3));
        expect(
          it.fake.requests.where((it) => it == 'get time-pos'),
          hasLength(1),
        );
        letGo();
        it.pass(seconds(1));
        expect(
          it.fake.requests.where((it) => it == 'get time-pos').length,
          greaterThan(3),
        );
      });
    });

    test('a stall shows, and its end', () {
      withFilm((it) {
        it.tell(
          (fake) => fake
            ..change('paused-for-cache', true)
            ..change('core-idle', true),
        );
        expect(it.state, PlaybackState.buffering);
        expect(it.current.clock.playing, isFalse);
        it.tell(
          (fake) => fake
            ..change('paused-for-cache', false)
            ..change('core-idle', false),
        );
        expect(it.state, PlaybackState.ready);
        expect(it.current.clock.playing, isTrue);
      });
    });
  });

  group('while it is paused', () {
    test('no snapshots go out once it is buffered and still', () {
      withFilm((it) {
        it
          ..ask((engine) => engine.pause())
          ..pass(seconds(1));
        // The buffer still fills.
        it.told.clear();
        for (var end = 21.0; end < 25; end++) {
          it
            ..tell(
              (fake) => fake.properties['demuxer-cache-state'] = cacheOf(end),
            )
            ..pass(seconds(0.25));
        }
        expect(it.snapshots, hasLength(4));
        expect(it.current.buffered, seconds(24));

        // It is full. Then mpv is left alone, too.
        it
          ..tell(
            (fake) => fake.properties['demuxer-cache-state'] = cacheOf(
              24,
              idle: true,
            ),
          )
          ..pass(seconds(1))
          ..told.clear();
        it.fake.requests.clear();
        it.pass(seconds(60));
        expect(it.told, isEmpty);
        expect(it.fake.requests, isEmpty);
        expect(it.clock.timers, 0);

        // What happens then shows at once, and the film gets its looks again.
        it.tell((fake) => fake.change('video-params/dw', 640));
        expect(it.current.videoWidth, 640);
        it.ask((engine) => engine.play());
        expect(it.current.clock.playing, isTrue);
        it.pass(seconds(1));
        expect(it.position, closeTo(11, 0.1));
      });
    });

    test('a seek wakes it', () {
      withFilm((it) {
        it
          ..tell(
            (fake) => fake.properties['demuxer-cache-state'] = cacheOf(
              20,
              idle: true,
            ),
          )
          ..ask((engine) => engine.pause())
          ..pass(seconds(2));
        expect(it.clock.timers, 0);
        // mpv drops it, which only the clock can tell.
        it
          ..seek(300)
          ..pass(seconds(2));
        expect(it.state, PlaybackState.ready);
        expect(it.position, 10);
        expect(it.current.paused, isTrue);
      });
    });
  });

  test('a film that opens is looked after although mpv says nothing', () {
    EngineUnderTest.run(isQuick: isQuick, (it) {
      it
        ..open(film)
        ..start();
      it.fake.requests.clear();
      it.pass(seconds(1));
      expect(it.fake.requests, contains('get demuxer-cache-state'));
      expect(it.state, PlaybackState.opening);
      expect(it.losses, isEmpty);
    });
  });
}
