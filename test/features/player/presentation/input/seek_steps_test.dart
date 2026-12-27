// Steps of a seek: how they add up, what is told of them, and that the engine
// never gets two seeks at a time.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/input/seek_steps.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';

/// A film of an hour that stands at half past, with a bar that somebody sees.
class _Film {
  _Film(
    this.async, {
    Duration step = const Duration(seconds: 10),
    Duration at = const Duration(minutes: 30),
    Duration? window,
    (int, int)? making,
    bool seen = true,
  }) {
    bar = SeekBarController(
      playback,
      facts: SeekFacts(
        device: DeviceClass.phone,
        step: step,
        live: window != null,
      ),
    );
    if (seen) bar.addListener(() {});
    steps = SeekSteps(bar, readout);
    engine.emit(
      PlayerSnapshot(
        state: PlaybackState.ready,
        paused: true,
        clock: PlaybackClock.zero.stoppedAt(at),
        duration: window == null && making == null
            ? const Duration(hours: 1)
            : Duration.zero,
        isLive: window != null,
        isSeekable: true,
        seekableStart: switch (making) {
          (final from, _)? => Duration(seconds: from),
          null => window == null ? null : Duration.zero,
        },
        seekableEnd: switch (making) {
          (_, final to)? => Duration(seconds: to),
          null => window,
        },
      ),
    );
    async.flushMicrotasks();
  }

  final FakeAsync async;
  final engine = FakePlayerEngine();
  late final playback = PlaybackNotifier(engine);
  final readout = PlayerReadout();
  late final SeekBarController bar;
  late final SeekSteps steps;

  Object? get said => switch (readout.value) {
    SaidSeek(:final sum) => sum.inSeconds,
    final other => other,
  };

  List<String> get calls => engine.calls;

  void land() {
    engine.becomeReady();
    async.flushMicrotasks();
  }

  void dispose() {
    bar.dispose();
    readout.dispose();
    playback.dispose();
    unawaited(engine.dispose());
    async.flushMicrotasks();
    expect(async.pendingTimers, isEmpty);
  }
}

void _run(
  void Function(_Film film) body, {
  Duration step = const Duration(seconds: 10),
  Duration at = const Duration(minutes: 30),
  Duration? window,
  (int, int)? making,
  bool seen = true,
}) => fakeAsync((async) {
  final film = _Film(
    async,
    step: step,
    at: at,
    window: window,
    making: making,
    seen: seen,
  );
  body(film);
  film.dispose();
});

void main() {
  test('a step is the viewer\'s own, and one of zero is 10 s', () {
    _run(step: const Duration(seconds: 30), (film) {
      film.steps.steps(-1);
      film.async.flushMicrotasks();
      expect(film.calls, ['seek:1770000']);
      expect(film.said, -30);
    });
    _run(step: Duration.zero, (film) {
      film.steps.steps(1);
      film.async.flushMicrotasks();
      expect(film.calls, ['seek:1810000']);
    });
  });

  test("steps to where the source can't go aren't told", () {
    _run((film) {
      film.playback.canGoTo = (_, _) => false;
      film.steps.steps(1);
      film.async.flushMicrotasks();
      expect(film.calls, isEmpty);
      expect(film.said, isNull);
      film.readout.say(const SaidRate(2));
      film.steps.bar.stepTo(1);
      film.async.flushMicrotasks();
      expect(film.said, const SaidRate(2));
      film.playback.canGoTo = null;
      film.steps.steps(1);
      film.async.flushMicrotasks();
      expect(film.said, 10, reason: 'counted from anew');
    });
  });

  test('a step alone goes exactly there, in one seek', () {
    _run((film) {
      film.steps.steps(1);
      film.async.elapse(SeekBarController.settled * 3);
      film.land();
      film.async.elapse(const Duration(seconds: 2));
      expect(film.calls, ['seek:1810000']);
    });
  });

  for (final seen in [true, false]) {
    test('steps add up, with one seek at a time '
        '(${seen ? 'the bar is up' : 'no bar'})', () {
      _run(seen: seen, (film) {
        for (var i = 0; i < 4; i++) {
          film.steps.steps(1);
          film.async.elapse(const Duration(milliseconds: 100));
        }
        expect(film.calls, [
          'seek:1810000',
          'seek:1820000:keyframe',
        ], reason: 'the second broke off the first, and is still under way');
        expect(film.said, 40);
        expect(
          film.bar.value.position,
          const Duration(minutes: 30, seconds: 40),
        );

        film.land();
        film.async.flushMicrotasks();
        expect(film.calls.skip(2), ['seek:1840000:keyframe']);
        film.land();
        expect(film.said, 40);
        film.async.elapse(SeekBarController.settled);
        expect(film.calls.skip(3), ['seek:1840000']);
        film.land();
        film.async.elapse(const Duration(seconds: 2));
        expect(film.calls, hasLength(4));
        expect(film.said, isNull);
        expect(
          film.bar.value.position,
          const Duration(minutes: 30, seconds: 40),
        );
      });
    });
  }

  test('whoever has arrived doesn\'t wait for a place left behind', () {
    _run((film) {
      film.steps.steps(1);
      film.steps.steps(1);
      film.async.elapse(const Duration(milliseconds: 499));
      expect(film.calls, ['seek:1810000', 'seek:1820000:keyframe']);
      film.async.elapse(const Duration(milliseconds: 1));
      expect(film.calls.skip(2), ['seek:1820000']);
      film.async.elapse(const Duration(seconds: 5));
      expect(film.calls, hasLength(3));
      film.land();
      film.steps.steps(1);
      film.async.flushMicrotasks();
      expect(film.calls.last, 'seek:1830000');
    });
  });

  test('a turn starts a count of its own, from where the last step went', () {
    _run((film) {
      film.steps
        ..steps(1)
        ..steps(1)
        ..steps(-1);
      expect(film.said, -10);
      film.async.elapse(const Duration(milliseconds: 500));
      expect(film.calls.last, 'seek:1810000');
    });
  });

  test('a step after the count has gone counts from the start', () {
    _run((film) {
      film.steps.steps(1);
      film.async.flushMicrotasks();
      film.land();
      film.async.elapse(PlayerReadout.stays);
      expect(film.said, isNull);
      film.steps.steps(1);
      expect(film.said, 10);
      film.async.flushMicrotasks();
      expect(film.calls.last, 'seek:1820000');
    });
  });

  test('a tap on the bar takes over from the steps', () {
    _run((film) {
      film.steps
        ..steps(1)
        ..steps(1);
      film.bar.seekTo(0.25);
      film.async.elapse(const Duration(seconds: 1));
      expect(film.calls, [
        'seek:1810000',
        'seek:1820000:keyframe',
        'seek:900000',
      ]);
      expect(film.bar.value.position, const Duration(minutes: 15));
    });
  });

  test('a step after a pause of the hand goes on from the picture that is '
      'there', () {
    _run((film) {
      film.steps
        ..steps(1)
        ..steps(1);
      film.async.flushMicrotasks();
      film.land();
      film.async.elapse(const Duration(milliseconds: 300));
      film.steps.steps(1);
      film.async.flushMicrotasks();
      expect(film.calls.last, 'seek:1830000:keyframe');
      film.land();
      film.async.elapse(SeekBarController.settled);
      expect(film.calls.last, 'seek:1830000');
      expect(film.calls, hasLength(4));
    });
  });

  test('a source that has to be asked is sought exactly, or not at all', () {
    _run((film) {
      film.playback.canGoTo = (_, mode) => mode == SeekMode.exact;
      film.steps
        ..steps(1)
        ..steps(1);
      film.async.elapse(SeekBarController.settled);
      expect(film.calls, ['seek:1810000', 'seek:1820000']);
      expect(film.said, 20);
    });
  });

  test(
    'it stops at both ends, and says nothing of a step that goes nowhere',
    () {
      _run(at: const Duration(seconds: 4), (film) {
        film.steps.steps(-1);
        film.async.flushMicrotasks();
        expect(film.calls, ['seek:0']);
        film.land();
        film.async.elapse(PlayerReadout.stays);
        film.steps.steps(-1);
        film.async.flushMicrotasks();
        expect(film.calls, hasLength(1));
        expect(film.said, isNull);
      });
    },
  );

  // The end would start the next episode while the key is still down.
  test('a key that is held stops before the end, and goes there anew', () {
    _run(at: const Duration(minutes: 59, seconds: 25), (film) {
      for (var i = 0; i < 9; i++) {
        film.steps.steps(1, held: true);
        film.async.elapse(PlayerReadout.stays);
        film.land();
      }
      expect(film.calls, ['seek:3575000', 'seek:3585000']);
      film.steps
        ..steps(1)
        ..steps(1);
      film.async.elapse(PlayerReadout.stays);
      film.land();
      film.async.flushMicrotasks();
      expect(film.bar.value.position, const Duration(hours: 1));
    });
  });

  test('a key that is held goes back to the start, and on to live', () {
    _run(at: const Duration(seconds: 4), (film) {
      film.steps.steps(-1, held: true);
      film.async.flushMicrotasks();
      expect(film.calls, ['seek:0']);
    });
    _run(
      window: const Duration(minutes: 40),
      at: const Duration(minutes: 39, seconds: 20),
      (film) {
        film.steps.steps(1, held: true);
        film.async.flushMicrotasks();
        expect(film.calls, ['seek:2370000']);
      },
    );
  });

  test('in a live window they stay inside it', () {
    _run(window: const Duration(minutes: 40), at: const Duration(minutes: 20), (
      film,
    ) {
      film.steps
        ..steps(-1)
        ..steps(-1);
      film.async.elapse(const Duration(milliseconds: 500));
      expect(film.calls, [
        'seek:1190000',
        'seek:1180000:keyframe',
        'seek:1180000',
      ]);
    });
  });

  for (final seen in [true, false]) {
    test('in a film in the making they stay inside what is there '
        '(${seen ? 'the bar is up' : 'no bar'})', () {
      _run(making: (6, 1200), at: const Duration(minutes: 19), seen: seen, (
        film,
      ) {
        film.steps
          ..steps(-1)
          ..steps(-1);
        film.async.elapse(const Duration(milliseconds: 500));
        film.land();
        expect(film.said, -20);
        expect(film.calls, [
          'seek:1130000',
          'seek:1120000:keyframe',
          'seek:1120000',
        ]);
        film.async.elapse(const Duration(seconds: 2));
        film.calls.clear();
        for (var i = 0; i < 12; i++) {
          film.steps.steps(1, held: true);
          film.async.elapse(const Duration(milliseconds: 100));
        }
        film.async.elapse(const Duration(seconds: 1));
        film.land();
        film.async.elapse(const Duration(seconds: 1));
        expect(film.calls.last, 'seek:1200000');
        film.calls.clear();
        film.steps.steps(1);
        film.async.elapse(const Duration(seconds: 1));
        expect(film.calls, isEmpty);
      });
    });
  }

  for (final isLive in [false, true]) {
    test('in a film in the making they go to the same time '
        'once ${isLive ? 'it is a channel' : 'it has a length'}', () {
      _run(making: (0, 2400), at: const Duration(minutes: 31), (film) {
        film.steps
          ..steps(-1)
          ..steps(-1);
        film.async.elapse(const Duration(milliseconds: 100));
        expect(film.calls, ['seek:1850000', 'seek:1840000:keyframe']);
        film.engine.emit(
          PlayerSnapshot(
            state: PlaybackState.ready,
            paused: true,
            clock: PlaybackClock.zero.stoppedAt(const Duration(seconds: 1838)),
            duration: isLive ? Duration.zero : const Duration(minutes: 100),
            isLive: isLive,
            isSeekable: true,
            seekableStart: isLive ? Duration.zero : null,
            seekableEnd: isLive ? const Duration(minutes: 41) : null,
          ),
        );
        film.async.elapse(const Duration(seconds: 2));
        expect(film.calls, [
          'seek:1850000',
          'seek:1840000:keyframe',
          'seek:1840000',
        ]);
        expect(film.bar.value.position, const Duration(seconds: 1840));

        // From here on as in any other.
        film.calls.clear();
        film.land();
        film.steps.steps(1);
        film.async.elapse(const Duration(seconds: 2));
        expect(film.calls, ['seek:1850000']);
      });
    });
  }

  test('a tap on the line of a film in the making goes nowhere', () {
    _run(making: (0, 1200), at: const Duration(minutes: 10), (film) {
      film.bar
        ..seekTo(0.5)
        ..scrubStart(0.5);
      film.async.elapse(const Duration(seconds: 1));
      expect(film.bar.value.scrub.on, isFalse);
      expect(film.calls, isEmpty);
    });
  });

  test('a film that has ended at the last one is left there', () {
    _run(at: const Duration(minutes: 59, seconds: 45), (film) {
      film.steps
        ..steps(1)
        ..steps(1);
      film.async.flushMicrotasks();
      film.engine.end();
      film.async.elapse(const Duration(seconds: 2));
      expect(film.calls, ['seek:3595000', 'seek:3600000:keyframe']);
    });
  });

  test('another film ends them', () {
    _run((film) {
      film.steps
        ..steps(1)
        ..steps(1);
      film.async.flushMicrotasks();
      film.engine.emit(const PlayerSnapshot(state: PlaybackState.opening));
      film.async.elapse(const Duration(seconds: 1));
      expect(film.calls, ['seek:1810000', 'seek:1820000:keyframe']);
    });
  });
}
