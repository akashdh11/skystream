// Task 2B-10: the long-task watchdog (D4). A timer-gap probe: the clock under
// test is fake_async's own plus a stretch the test adds, which is how a blocked
// isolate looks to a timer that fires late.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/diagnostics/long_task_watchdog.dart';

const _tick = Duration(milliseconds: 50);

void main() {
  test('a gap of 250 ms over the tick is one warning, with its length', () {
    fakeAsync((time) {
      final lines = <String>[];
      var blocked = Duration.zero;
      final watchdog = LongTaskWatchdog(
        warn: lines.add,
        elapsed: () => time.elapsed + blocked,
      )..start();
      time.elapse(const Duration(milliseconds: 200));
      expect(lines, isEmpty);
      blocked += const Duration(milliseconds: 400); // the isolate was busy
      time.elapse(_tick); // the next tick sees it
      expect(lines.single, 'Long task: the UI isolate was busy 400 ms');
      watchdog.stop();
    });
  });

  test('long tasks within 10 s are counted into the next line', () {
    fakeAsync((time) {
      final lines = <String>[];
      var blocked = Duration.zero;
      final watchdog = LongTaskWatchdog(
        warn: lines.add,
        elapsed: () => time.elapsed + blocked,
      )..start();
      void block(int ms) {
        blocked += Duration(milliseconds: ms);
        time.elapse(_tick);
      }

      block(300);
      block(500);
      block(700);
      expect(lines, ['Long task: the UI isolate was busy 300 ms']);
      time.elapse(const Duration(seconds: 10));
      block(600);
      expect(lines, hasLength(2));
      expect(
        lines.last,
        'Long task: the UI isolate was busy 600 ms (2 more since)',
      );
      watchdog.stop();
    });
  });

  test('a gap under the threshold is not a long task', () {
    fakeAsync((time) {
      final lines = <String>[];
      var blocked = Duration.zero;
      final watchdog = LongTaskWatchdog(
        warn: lines.add,
        elapsed: () => time.elapsed + blocked,
      )..start();
      blocked += const Duration(milliseconds: 200);
      time.elapse(_tick);
      expect(lines, isEmpty);
      watchdog.stop();
    });
  });

  test('stop cancels the timer', () {
    fakeAsync((time) {
      final lines = <String>[];
      var blocked = Duration.zero;
      final watchdog = LongTaskWatchdog(
        warn: lines.add,
        elapsed: () => time.elapsed + blocked,
      )..start();
      expect(watchdog.running, isTrue);
      watchdog.stop();
      expect(watchdog.running, isFalse);
      expect(time.pendingTimers, isEmpty);
      blocked += const Duration(milliseconds: 400);
      time.elapse(const Duration(seconds: 1));
      expect(lines, isEmpty);
    });
  });

  test('start twice does nothing more, and the stopwatch default runs', () {
    fakeAsync((time) {
      final watchdog = LongTaskWatchdog(warn: (_) {})
        ..start()
        ..start();
      expect(time.pendingTimers, hasLength(1));
      time.elapse(const Duration(seconds: 1));
      watchdog.stop();
    });
  });

  test('a lateness of exactly 250 ms is logged, 249 ms is not', () {
    fakeAsync((time) {
      final lines = <String>[];
      var blocked = Duration.zero;
      final watchdog = LongTaskWatchdog(
        warn: lines.add,
        elapsed: () => time.elapsed + blocked,
      )..start();
      blocked += const Duration(milliseconds: 249);
      time.elapse(_tick);
      expect(lines, isEmpty);
      blocked += const Duration(milliseconds: 250);
      time.elapse(_tick);
      expect(lines, ['Long task: the UI isolate was busy 250 ms']);
      watchdog.stop();
    });
  });

  test('a pause, a long stretch and a resume log no long task', () {
    fakeAsync((time) {
      final lines = <String>[];
      final watchdog = LongTaskWatchdog(
        warn: lines.add,
        elapsed: () => time.elapsed,
      )..start();
      watchdog.pause();
      expect(watchdog.running, isFalse);
      time.elapse(const Duration(minutes: 5)); // the app was suspended
      watchdog.resume();
      expect(watchdog.running, isTrue);
      time.elapse(_tick);
      expect(lines, isEmpty);
      watchdog.stop();
    });
  });

  test('a long task after a resume is still caught', () {
    fakeAsync((time) {
      final lines = <String>[];
      var blocked = Duration.zero;
      final watchdog = LongTaskWatchdog(
        warn: lines.add,
        elapsed: () => time.elapsed + blocked,
      )..start();
      watchdog.pause();
      time.elapse(const Duration(minutes: 5));
      watchdog.resume();
      blocked += const Duration(milliseconds: 400);
      time.elapse(_tick);
      expect(lines.single, 'Long task: the UI isolate was busy 400 ms');
      watchdog.stop();
    });
  });

  test(
    'pause keeps a pending count, and resume without a pause is a no-op',
    () {
      fakeAsync((time) {
        final lines = <String>[];
        var blocked = Duration.zero;
        final watchdog = LongTaskWatchdog(
          warn: lines.add,
          elapsed: () => time.elapsed + blocked,
        )..resume();
        expect(watchdog.running, isFalse);
        watchdog.start();
        for (var i = 0; i < 2; i++) {
          blocked += const Duration(milliseconds: 300);
          time.elapse(_tick);
        }
        watchdog.pause();
        time.elapse(const Duration(seconds: 20));
        watchdog.resume();
        expect(lines, hasLength(1));
        blocked += const Duration(milliseconds: 300);
        time.elapse(_tick);
        expect(lines.last, endsWith('300 ms (1 more since)'));
        watchdog.stop();
      });
    },
  );

  test('stop reports the long tasks counted and not yet reported', () {
    fakeAsync((time) {
      final lines = <String>[];
      var blocked = Duration.zero;
      final watchdog = LongTaskWatchdog(
        warn: lines.add,
        elapsed: () => time.elapsed + blocked,
      )..start();
      for (var i = 0; i < 3; i++) {
        blocked += const Duration(milliseconds: 300);
        time.elapse(_tick);
      }
      expect(lines, hasLength(1));
      watchdog.stop();
      expect(lines, hasLength(2));
      expect(lines.last, 'Long task: 2 more since');
      watchdog.stop();
      expect(lines, hasLength(2));
    });
  });
}
