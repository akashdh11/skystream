// ForegroundCountdown (task 1G-13, fix round 1): the foreground time that
// start-up counts to 20 s when no idle moment comes. The tests run under
// fakeAsync, as 1G-1's do.
import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueListenable, ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/background/foreground_countdown.dart';

/// A foreground signal that notifies on every [set], changed or not.
class _Signal extends ChangeNotifier implements ValueListenable<bool> {
  _Signal(this._value);

  bool _value;

  @override
  bool get value => _value;

  void set(bool value) {
    _value = value;
    notifyListeners();
  }
}

void main() {
  late ValueNotifier<bool> foreground;
  setUp(() => foreground = ValueNotifier(true));
  void wait(FakeAsync a, int ms) => a
    ..elapse(Duration(milliseconds: ms))
    ..flushMicrotasks();

  test('it calls back once, when the time is spent in the foreground', () {
    fakeAsync((a) {
      var done = 0;
      ForegroundCountdown(
        foreground: foreground,
        duration: const Duration(seconds: 20),
        onDone: () => done++,
        newStopwatch: clock.stopwatch,
      );
      wait(a, 19999);
      expect(done, 0);
      wait(a, 1);
      expect(done, 1);
      wait(a, 60000);
      foreground
        ..value = false
        ..value = true;
      wait(a, 60000);
      expect(done, 1, reason: 'once, and over');
      expect(a.pendingTimers, isEmpty);
    });
  });

  test('a stay in the background holds the count, and the return goes on with what was left', () {
    fakeAsync((a) {
      var done = 0;
      ForegroundCountdown(
        foreground: foreground,
        duration: const Duration(seconds: 20),
        onDone: () => done++,
        newStopwatch: clock.stopwatch,
      );
      wait(a, 15000);
      foreground.value = false;
      expect(a.pendingTimers, isEmpty, reason: 'no timer in the background');
      wait(a, 60 * 60 * 1000);
      expect(done, 0);
      foreground.value = true;
      wait(a, 4999);
      expect(done, 0);
      wait(a, 1);
      expect(done, 1);
    });
  });

  test('made in the background, it counts from the first return', () {
    fakeAsync((a) {
      foreground.value = false;
      var done = 0;
      ForegroundCountdown(
        foreground: foreground,
        duration: const Duration(seconds: 20),
        onDone: () => done++,
        newStopwatch: clock.stopwatch,
      );
      wait(a, 60000);
      expect(done, 0);
      foreground.value = true;
      wait(a, 19999);
      expect(done, 0);
      wait(a, 1);
      expect(done, 1);
    });
  });

  test('a notification that changes nothing leaves the count as it was', () {
    fakeAsync((a) {
      final signal = _Signal(true);
      var done = 0;
      final countdown = ForegroundCountdown(
        foreground: signal,
        duration: const Duration(seconds: 20),
        onDone: () => done++,
        newStopwatch: clock.stopwatch,
      );
      wait(a, 10000);
      signal.set(true); // a true again: the stay goes on, its timer as it was
      wait(a, 10000);
      expect(done, 1);
      signal.set(false);
      signal.set(false); // a false again: nothing more is held
      signal.set(true);
      expect(done, 1);
      countdown.dispose();
      signal.dispose();
    });
  });

  test('dispose stops it for good, and leaves no timer', () {
    fakeAsync((a) {
      var done = 0;
      ForegroundCountdown(
        foreground: foreground,
        duration: const Duration(seconds: 20),
        onDone: () => done++,
        newStopwatch: clock.stopwatch,
      ).dispose();
      expect(a.pendingTimers, isEmpty);
      foreground
        ..value = false
        ..value = true;
      wait(a, 60000);
      expect([done, a.pendingTimers.length], [0, 0]);
    });
  });

  // The final review's M6: each stay is timed on a monotonic stopwatch. The
  // count's stopwatch follows fakeAsync's own clock, which is never stepped,
  // while the code reads a wall clock that a test steps.
  test('a wall clock set back during a stay changes nothing: the stay counts its own length', () {
    fakeAsync((a) {
      var shift = Duration.zero;
      final monotonic = clock;
      withClock(Clock(() => monotonic.now().add(shift)), () {
        var done = 0;
        ForegroundCountdown(
          foreground: foreground,
          duration: const Duration(seconds: 20),
          onDone: () => done++,
          newStopwatch: monotonic.stopwatch,
        );
        wait(a, 5000);
        shift = const Duration(hours: -1); // set back during the stay
        foreground.value = false;
        foreground.value = true;
        wait(a, 14999);
        expect(done, 0);
        wait(a, 1);
        expect(done, 1, reason: 'the 5 s stay counted 5 s, not nothing');
      });
    });
  });

  test(
    'a wall clock that jumps ahead during a stay does not end the count early',
    () {
      fakeAsync((a) {
        var shift = Duration.zero;
        final monotonic = clock;
        withClock(Clock(() => monotonic.now().add(shift)), () {
          var done = 0;
          ForegroundCountdown(
            foreground: foreground,
            duration: const Duration(seconds: 20),
            onDone: () => done++,
            newStopwatch: monotonic.stopwatch,
          );
          wait(a, 5000);
          shift = const Duration(days: 365); // NTP on a stick that booted wrong
          foreground.value = false;
          foreground.value = true;
          wait(a, 0);
          expect(done, 0, reason: 'the 5 s stay counted 5 s, not a year');
          wait(a, 14999);
          expect(done, 0);
          wait(a, 1);
          expect(done, 1);
        });
      });
    },
  );
}
