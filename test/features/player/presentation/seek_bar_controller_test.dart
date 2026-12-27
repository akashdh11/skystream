// What a finger or a mouse on the seek bar asks of the engine: one seek for a
// drag, and pictures, or the film itself, while it goes on.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';

const _hour = Duration(hours: 1);
const _budget = BufferBudget(
  maxBytes: 1 << 20,
  minBuffer: Duration(seconds: 10),
  maxBuffer: Duration(seconds: 30),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 2),
  backBuffer: Duration.zero,
  diskCacheBytes: 0,
);

RemoteSource _source(String name) => RemoteSource(
  uri: Uri.parse('https://example.com/$name.mp4'),
  mediaType: MediaType.progressive,
);

/// The three kinds of engine there are.
const _withPictures = FakePlayerEngine.everything;
final _followed = FakePlayerEngine.everything.copyWith(seekPreviews: false);
final _plain = FakePlayerEngine.everything.copyWith(
  seekPreviews: false,
  scrubbing: false,
);

/// A notifier that tells how many listen to it.
class _Watched<T> extends ValueNotifier<T> {
  _Watched(super._value);

  int listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }
}

/// A paused film of an hour, ten minutes in, with a bar that is on the screen.
class _Rig {
  _Rig(
    FakeAsync async,
    EngineCapabilities capabilities, {
    SeekFacts facts = const SeekFacts(device: DeviceClass.phone),
    PlayerSnapshot Function(PlayerSnapshot ready)? as,
  }) : engine = FakePlayerEngine(capabilities: capabilities) {
    playback = PlaybackNotifier(engine);
    bar = SeekBarController(playback, facts: facts)..addListener(tell);
    unawaited(engine.configure(const EngineOptions(seekPreviews: true)));
    unawaited(
      engine.open(
        _source('film'),
        budget: _budget,
        autoPlay: false,
        start: const Duration(minutes: 10),
      ),
    );
    engine.becomeReady(duration: _hour);
    if (as != null) engine.emit(as(engine.current));
    async.flushMicrotasks();
    engine.calls.clear();
    told = 0;
  }

  final FakePlayerEngine engine;
  late final PlaybackNotifier playback;
  late final SeekBarController bar;

  /// How often the bar told of a change.
  int told = 0;
  void tell() => told++;

  List<String> get calls => engine.calls;

  /// The seek that is under way has landed.
  void land() => engine.becomeReady();

  void dispose() {
    bar.dispose();
    playback.dispose();
    unawaited(engine.dispose());
  }
}

/// Runs [body] in fake time with a rig on [capabilities].
void _run(
  EngineCapabilities capabilities,
  void Function(FakeAsync async, _Rig rig) body, {
  SeekFacts facts = const SeekFacts(device: DeviceClass.phone),
  PlayerSnapshot Function(PlayerSnapshot ready)? as,
}) => fakeAsync((async) {
  final rig = _Rig(async, capabilities, facts: facts, as: as);
  body(async, rig);
  rig.dispose();
  async.flushMicrotasks();
  expect(async.pendingTimers, isEmpty);
});

void main() {
  test('a tap seeks once, and the thumb is there at once', () {
    _run(_plain, (async, rig) {
      rig.bar.seekTo(0.5);
      async.flushMicrotasks();
      expect(rig.calls, ['seek:1800000']);
      expect(rig.bar.value.place, 0.5);
    });
  });

  test('a drag moves the thumb and the clock, and seeks once at its end', () {
    _run(_plain, (async, rig) {
      rig.bar.scrubStart(0.2);
      expect(rig.bar.value.position, const Duration(minutes: 12));
      for (final place in [0.3, 0.4, 0.75]) {
        rig.bar.scrubTo(place);
        async.elapse(const Duration(seconds: 1));
      }
      expect(rig.bar.value.scrub.on, isTrue);
      expect(rig.bar.value.position, const Duration(minutes: 45));
      expect(rig.calls, isEmpty, reason: 'the finger is still down');

      rig.bar.scrubEnd();
      async.flushMicrotasks();
      expect(rig.calls, ['seek:2700000']);
      expect(rig.bar.value.scrub.on, isFalse);
      expect(rig.bar.value.place, 0.75);

      // The recogniser tells of an end after a cancel too.
      rig.bar.scrubEnd();
      expect(rig.calls, hasLength(1));
    });
  });

  test('a cancelled drag seeks nowhere', () {
    _run(_plain, (async, rig) {
      rig.bar
        ..scrubStart(0.2)
        ..scrubTo(0.8)
        ..scrubCancel()
        ..scrubEnd();
      async.flushMicrotasks();
      expect(rig.calls, isEmpty);
      expect(rig.bar.value.position, const Duration(minutes: 10));
    });
  });

  test('another film under the finger ends the drag, and gets no seek', () {
    for (final kind in [_plain, _followed, _withPictures]) {
      _run(kind, (async, rig) {
        rig.bar.scrubStart(0.5);
        async.flushMicrotasks();
        unawaited(
          rig.engine.open(_source('next'), budget: _budget, autoPlay: false),
        );
        async.flushMicrotasks();
        expect(rig.bar.value.scrub.on, isFalse);
        rig.calls.clear();
        rig.bar
          ..scrubTo(0.6)
          ..scrubEnd();
        rig.engine.becomeReady(duration: _hour);
        async.elapse(const Duration(seconds: 2));
        expect(rig.calls, isEmpty);
        expect(rig.bar.value.place, 0);
      });
    }
  });

  group('the film follows the finger', () {
    test('where the engine can and has no pictures: one seek at a time, the '
        'newest next, and an exact one at the end', () {
      _run(_followed, (async, rig) {
        rig.bar.scrubStart(0.2);
        rig.bar
          ..scrubTo(0.3)
          ..scrubTo(0.4)
          ..scrubTo(0.5);
        async.flushMicrotasks();
        expect(rig.calls, ['scrubbing:true', 'seek:720000:keyframe']);

        rig.land();
        async.flushMicrotasks();
        expect(rig.calls.skip(2), ['seek:1800000:keyframe']);
        rig.land();
        async.flushMicrotasks();
        expect(rig.calls, hasLength(3), reason: 'the finger rests');

        rig.bar
          ..scrubTo(0.6)
          ..scrubTo(0.7);
        async.flushMicrotasks();
        rig.calls.clear();
        // One is under way, one waits: neither comes after the last.
        rig.bar.scrubEnd();
        async.flushMicrotasks();
        rig.land();
        async.elapse(const Duration(seconds: 1));
        expect(rig.calls, ['scrubbing:false', 'seek:2520000']);
        expect(rig.bar.value.place, 0.7);
      });
    });

    test('also under a swipe over the picture, with no bar on the screen', () {
      _run(_followed, (async, rig) {
        rig.bar
          ..removeListener(rig.tell)
          ..scrubStart(0.2)
          ..scrubTo(0.3);
        async.flushMicrotasks();
        rig.land();
        async.flushMicrotasks();
        expect(rig.calls.skip(1), [
          'seek:720000:keyframe',
          'seek:1080000:keyframe',
        ]);
        rig.bar.scrubEnd();
        async.flushMicrotasks();
        expect(rig.calls.last, 'seek:1080000');
      });
    });

    test('and goes back when the drag is cancelled', () {
      _run(_followed, (async, rig) {
        rig.bar
          ..scrubStart(0.2)
          ..scrubTo(0.9);
        async.flushMicrotasks();
        rig.calls.clear();
        rig.bar.scrubCancel();
        async.flushMicrotasks();
        rig.land();
        async.flushMicrotasks();
        expect(rig.calls, ['scrubbing:false', 'seek:600000']);
      });
    });

    test('nowhere else: no other engine is told of a drag', () {
      for (final kind in [_plain, _withPictures]) {
        _run(kind, (async, rig) {
          rig.bar
            ..scrubStart(0.2)
            ..scrubTo(0.4);
          async.flushMicrotasks();
          rig.bar.scrubEnd();
          async.flushMicrotasks();
          expect(rig.calls.where((call) => !call.startsWith('preview')), [
            'seek:1440000',
          ]);
        });
      }
    });

    test('as the engine is when the drag starts', () {
      _run(_plain, (async, rig) {
        rig.engine.changeCapabilities(_followed);
        rig.bar.scrubStart(0.2);
        // Another route inside the engine, in the middle of the drag.
        rig.engine.changeCapabilities(_plain);
        rig.bar.scrubEnd();
        async.flushMicrotasks();
        expect(rig.calls, [
          'scrubbing:true',
          'seek:720000:keyframe',
          'scrubbing:false',
          'seek:720000',
        ]);
      });
    });
  });

  group('pictures', () {
    final picture = Uint8List.fromList([1]);

    test('are asked for one at a time, the newest place next', () {
      _run(_withPictures, (async, rig) {
        final answers = <Completer<Uint8List?>>[];
        rig.engine.pictureAt = (_) {
          answers.add(Completer());
          return answers.last.future;
        };
        rig.bar
          ..scrubStart(0.2, pictureWidth: 720)
          ..scrubTo(0.3)
          ..scrubTo(0.4)
          ..scrubTo(0.5);
        async.flushMicrotasks();
        expect(rig.calls, ['preview:720000:720']);
        expect(rig.bar.value.scrub.picture, isNull);

        answers[0].complete(picture);
        async.flushMicrotasks();
        expect(rig.calls.skip(1), ['preview:1800000:720']);
        // It stays, for want of a better one, and shows that it is old.
        expect(
          rig.bar.value.scrub.picture,
          SeekPicture(picture, const Duration(minutes: 12)),
        );
        expect(rig.bar.value.scrub.pictureIsOld, isTrue);

        final newer = Uint8List.fromList([2]);
        answers[1].complete(newer);
        async.elapse(const Duration(seconds: 5));
        expect(rig.bar.value.scrub.picture!.bytes, same(newer));
        expect(rig.bar.value.scrub.pictureIsOld, isFalse);
        expect(rig.calls, hasLength(2), reason: 'there is one of this place');
      });
    });

    test('are asked for again while there is none yet, and not after', () {
      _run(_withPictures, (async, rig) {
        rig.engine.pictureAt = (_) => null;
        rig.bar.scrubStart(0.2, pictureWidth: 480);
        async.flushMicrotasks();
        expect(rig.calls, hasLength(1));
        async.elapse(SeekBarController.askAgain);
        expect(rig.calls, ['preview:720000:480', 'preview:720000:480']);
        rig.bar.scrubTo(0.3);
        async.flushMicrotasks();
        expect(rig.calls.last, 'preview:1080000:480');
        rig.bar.scrubCancel();
        rig.calls.clear();
        async.elapse(const Duration(seconds: 5));
        expect(rig.calls, isEmpty);
      });
    });

    test('for the last drag aren\'t shown in this one', () {
      _run(_withPictures, (async, rig) {
        final coming = Completer<Uint8List?>();
        rig.engine.pictureAt = (_) => coming.future;
        rig.bar.scrubStart(0.2, pictureWidth: 480);
        async.flushMicrotasks();
        rig.bar
          ..scrubEnd()
          ..scrubStart(0.8, pictureWidth: 480);
        rig.engine.pictureAt = (_) => null;
        coming.complete(picture);
        async.flushMicrotasks();
        expect(rig.bar.value.scrub.picture, isNull);
        expect(rig.calls.last, 'preview:2880000:480');
      });
    });

    test('are for phones and tablets, and can be switched off', () {
      for (final (device, wanted, asked) in const [
        (DeviceClass.phone, true, true),
        (DeviceClass.tablet, true, true),
        (DeviceClass.phone, false, false),
        (DeviceClass.desktop, true, false),
        (DeviceClass.tv, true, false),
      ]) {
        _run(
          _withPictures,
          facts: SeekFacts(device: device, pictures: wanted),
          (async, rig) {
            rig.engine.pictureAt = (_) => picture;
            rig.bar.scrubStart(0.2, pictureWidth: 480);
            async.flushMicrotasks();
            expect(rig.calls, hasLength(asked ? 1 : 0), reason: '$device');
            rig.bar.scrubCancel();
          },
        );
      }
    });
  });

  group('a live stream', () {
    const live = SeekFacts(device: DeviceClass.phone, live: true);

    test('without a window: nothing seeks', () {
      _run(
        _followed,
        facts: live,
        as: (ready) => ready.copyWith(isLive: true),
        (async, rig) {
          rig.bar
            ..seekTo(0.5)
            ..scrubStart(0.2)
            ..scrubTo(0.4)
            ..scrubEnd();
          async.elapse(const Duration(seconds: 2));
          expect(rig.calls, isEmpty);
          expect(rig.bar.value.scrub.on, isFalse);
        },
      );
    });

    test('is sought in by the window as it is when the finger lifts', () {
      PlayerSnapshot at(PlayerSnapshot now, {required int from}) =>
          now.copyWith(
            isLive: true,
            seekableStart: Duration(minutes: from),
            seekableEnd: Duration(minutes: from + 20),
            clock: now.clock.stoppedAt(const Duration(minutes: 10)),
          );
      _run(
        _plain,
        facts: live,
        // It was paused so long that the window has left its place behind.
        as: (ready) => at(ready, from: 30),
        (async, rig) {
          expect(rig.bar.value.place, 0);
          rig.bar.scrubStart(0.5);
          rig.engine.emit(at(rig.engine.current, from: 31));
          async.flushMicrotasks();
          expect(rig.bar.value.place, 0.5);
          rig.bar.scrubEnd();
          async.flushMicrotasks();
          expect(rig.calls, [
            'seek:${const Duration(minutes: 41).inMilliseconds}',
          ]);
        },
      );
    });
  });

  test('a bar that nobody looks at listens to nothing', () {
    fakeAsync((async) {
      final fraction = _Watched(0.0);
      final engine = FakePlayerEngine(capabilities: _plain);
      final playback = PlaybackNotifier(engine);
      SeekBarController bar(SeekFacts facts) =>
          SeekBarController(playback, facts: facts, bufferedFraction: fraction);
      const facts = SeekFacts(device: DeviceClass.phone);
      final shown = bar(facts);
      expect(fraction.listeners, 0);
      var told = 0;
      void listener() => told++;
      shown.addListener(listener);
      expect(fraction.listeners, 1);

      // What was loaded shows once there is a film to show it in.
      engine
        ..emit(
          engine.current.copyWith(state: PlaybackState.ready, duration: _hour),
        )
        ..changeCapabilities(_plain);
      async.flushMicrotasks();
      expect(told, 1);
      fraction.value = 0.4;
      expect(shown.value.loaded, [(0.0, 0.4)]);
      expect(told, 2);

      shown.removeListener(listener);
      expect(fraction.listeners, 0);
      fraction.value = 0.5;
      expect(told, 2);
      expect(shown.value.loaded, [(0.0, 0.5)], reason: 'asked, it still knows');

      shown.dispose();
      playback.dispose();
      async.flushMicrotasks();
    });
  });

  test('it tells of a change, and not of a report that changes nothing', () {
    _run(_plain, (async, rig) {
      rig.engine.emit(rig.engine.current.copyWith(volume: 0.5));
      async.flushMicrotasks();
      expect(rig.told, 0);
      rig.bar.facts = const SeekFacts(device: DeviceClass.phone);
      expect(rig.told, 0);
      rig.bar.facts = const SeekFacts(
        device: DeviceClass.phone,
        step: Duration(seconds: 30),
      );
      expect(rig.told, 1);
      expect(rig.bar.value.step, const Duration(seconds: 30));
    });
  });

  group('of a film whose source can only go to some places', () {
    const ten = Duration(minutes: 10);

    test('a step is back at once, also while the film loads', () {
      _run(_plain, (async, rig) {
        var refused = 0;
        rig.bar.onRefused = () => refused++;
        rig.playback.canGoTo = (_, _) => false;
        rig.bar.stepTo(0.5);
        async.flushMicrotasks();
        expect((rig.bar.value.position, refused), (ten, 1));

        rig.engine.emit(
          rig.engine.current.copyWith(state: PlaybackState.buffering),
        );
        async.flushMicrotasks();
        rig.bar.stepTo(0.5);
        async.flushMicrotasks();
        expect((rig.bar.value.position, refused), (ten, 2));
        expect(rig.calls, isEmpty);
      });
    });

    test('a step stays where it goes until the source has answered', () {
      for (final goes in [true, false]) {
        _run(_plain, (async, rig) {
          final answer = Completer<bool>();
          rig.playback.canGoTo = (_, _) => answer.future;
          rig.bar.stepTo(0.5);
          async.elapse(const Duration(seconds: 2));
          expect(rig.bar.value.position, const Duration(minutes: 30));
          expect(rig.calls, isEmpty);
          answer.complete(goes);
          async.flushMicrotasks();
          expect(rig.calls, [if (goes) 'seek:1800000']);
          rig.land();
          async.elapse(const Duration(seconds: 1));
          expect(rig.bar.value.position, goes ? ten * 3 : ten);
        });
      }
    });

    test('so does a tap, and the end of a drag', () {
      for (final goes in [true, false]) {
        for (final act in <void Function(SeekBarController bar)>[
          (bar) => bar.seekTo(0.5),
          (bar) => bar
            ..scrubStart(0.2)
            ..scrubTo(0.5)
            ..scrubEnd(),
        ]) {
          _run(_plain, (async, rig) {
            final answer = Completer<bool>();
            rig.playback.canGoTo = (_, _) => answer.future;
            act(rig.bar);
            async.elapse(const Duration(seconds: 2));
            expect(rig.calls, isEmpty);
            expect(rig.bar.value.place, 0.5);
            expect(rig.bar.value.scrub.on, isFalse);
            answer.complete(goes);
            async.flushMicrotasks();
            expect(rig.calls, [if (goes) 'seek:1800000']);
            expect(rig.bar.value.position, Duration(minutes: goes ? 30 : 10));
          });
        }
      }
    });

    test('of two steps that wait for its answer the last one counts', () {
      _run(_plain, (async, rig) {
        var refused = 0;
        rig.bar.onRefused = () => refused++;
        final answer = Completer<bool>();
        rig.playback.canGoTo = (_, _) => answer.future;
        rig.bar.stepTo(0.5);
        async.elapse(const Duration(milliseconds: 100));
        rig.bar.stepTo(0.75);
        async.elapse(const Duration(seconds: 1));
        answer.complete(true);
        async.flushMicrotasks();
        expect(rig.calls, ['seek:2700000']);
        rig.land();
        async.elapse(const Duration(seconds: 1));
        expect(refused, 0);
      });
    });

    test('the film follows a finger again where it can', () {
      _run(_followed, (async, rig) {
        rig.playback.canGoTo = (at, _) => at < const Duration(minutes: 12);
        rig.bar.scrubStart(0.5);
        async.flushMicrotasks();
        rig.bar.scrubTo(0.18);
        async.flushMicrotasks();
        expect(rig.calls.where((call) => call.startsWith('seek')), [
          'seek:648000:keyframe',
        ]);
      });
    });

    test('a finger that was nowhere it can go leaves the film alone', () {
      _run(_followed, (async, rig) {
        rig.playback.canGoTo = (_, _) => false;
        rig.bar
          ..scrubStart(0.5)
          ..scrubTo(0.6);
        async.flushMicrotasks();
        rig.playback.canGoTo = null;
        rig.bar.scrubCancel();
        async.flushMicrotasks();
        expect(rig.calls.where((call) => call.startsWith('seek')), isEmpty);
      });
    });
  });
}
