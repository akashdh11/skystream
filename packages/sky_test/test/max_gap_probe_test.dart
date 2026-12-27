import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// Holds this isolate for [milliseconds] without yielding to the event loop, so
/// no timer can fire meanwhile.
void stall(int milliseconds) {
  final clock = Stopwatch()..start();
  while (clock.elapsedMilliseconds < milliseconds) {}
}

/// Holds this isolate for [milliseconds] of its thread's own time. A busy
/// machine takes the thread's core away meanwhile, so [stall] uses less.
void compute(int milliseconds) {
  final start = threadClock().used;
  while ((threadClock().used - start).inMilliseconds < milliseconds) {}
}

/// Why a test of what the thread's clock leaves out cannot run, or false.
final _noThreadClock = Platform.isMacOS || Platform.isLinux
    ? false
    : 'the wall clock stands in for it here';

/// Runs [body] with every one-shot timer it makes firing at once, and notes in
/// [events] how long each was asked to wait: the pauses of [lowestMaxGap], seen
/// and not waited for. The probe's own periodic timer is left alone.
Future<T> withoutWaiting<T>(Future<T> Function() body, List<String> events) =>
    runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          events.add('pause ${duration.inMilliseconds}');
          return parent.createTimer(zone, Duration.zero, callback);
        },
      ),
    );

// A test that a gap is long stalls this isolate itself, so the stall is a lower
// bound that no machine load can undercut. A test that a gap is short either
// bounds it by the run's own elapsed time, or runs work that never yields to
// the event loop: no tick falls inside such a run, so its gap is the few
// microseconds between start() and stop(). Only a stall of the whole process at
// that instant could break it.
//
// The pause after a stalled run is tested through the timer it asks for, with
// withoutWaiting, so no test waits for it except the one that checks it is
// really waited for, by a lower bound.
void main() {
  group('MaxGapProbe', () {
    test('reports the longest stretch between two ticks', () async {
      final probe = MaxGapProbe.start();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      stall(60);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        probe.stop(),
        greaterThanOrEqualTo(const Duration(milliseconds: 60)),
      );
    });

    test('counts the time from the last tick to stop()', () async {
      final probe = MaxGapProbe.start();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      // No tick can follow: a stall at the very end of the work.
      stall(60);
      expect(
        probe.stop(),
        greaterThanOrEqualTo(const Duration(milliseconds: 60)),
      );
    });

    test('counts the time before the first tick', () {
      final probe = MaxGapProbe.start();
      stall(60);
      expect(
        probe.stop(),
        greaterThanOrEqualTo(const Duration(milliseconds: 60)),
      );
    });

    test('measures gaps, not the time it ran', () async {
      final probe = MaxGapProbe.start();
      final clock = Stopwatch()..start();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final elapsed = clock.elapsed;
      // A gap counted from the start would be at least the whole run.
      expect(probe.stop(), lessThan(elapsed));
    });

    test('notes when its largest gap began: at the tick before it', () async {
      final clock = Stopwatch()..start();
      final probe = MaxGapProbe.start();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final stalled = clock.elapsed;
      stall(120);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        probe.stop(),
        greaterThanOrEqualTo(const Duration(milliseconds: 120)),
      );
      // The last tick came before the stall, and the timer ticks every
      // millisecond while the isolate is free, so not long before it.
      expect(probe.largestGapStart, lessThanOrEqualTo(stalled));
      expect(
        probe.largestGapStart,
        greaterThan(stalled - const Duration(milliseconds: 50)),
      );
    });

    test('a largest gap before the first tick began at its start', () {
      final probe = MaxGapProbe.start();
      stall(60);
      probe.stop();
      expect(probe.largestGapStart, Duration.zero);
    });

    test('a largest gap up to stop() began at the last tick', () async {
      final clock = Stopwatch()..start();
      final probe = MaxGapProbe.start();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final stalled = clock.elapsed;
      // No tick can follow: a stall at the very end of the work.
      stall(120);
      probe.stop();
      expect(probe.largestGapStart, lessThanOrEqualTo(stalled));
      expect(
        probe.largestGapStart,
        greaterThan(stalled - const Duration(milliseconds: 50)),
      );
    });

    test('a second stop() returns the same gap', () async {
      final probe = MaxGapProbe.start();
      stall(20);
      final first = probe.stop();
      // The time after the first stop() is not counted, even when it is longer
      // than the gap already seen.
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(probe.stop(), first);
    });
  });

  group('largestHold', () {
    test('is what the isolate computed between two ticks', () async {
      final probe = MaxGapProbe.start();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      compute(60);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      probe.stop();
      expect(
        probe.largestHold,
        greaterThanOrEqualTo(const Duration(milliseconds: 60)),
      );
    });

    test('counts the time before the first tick and up to stop()', () {
      final probe = MaxGapProbe.start();
      compute(60);
      probe.stop();
      expect(
        probe.largestHold,
        greaterThanOrEqualTo(const Duration(milliseconds: 60)),
      );
    });

    test('leaves out a gap in which the thread does not run', () {
      final probe = MaxGapProbe.start();
      sleep(const Duration(milliseconds: 60));
      expect(
        probe.stop(),
        greaterThanOrEqualTo(const Duration(milliseconds: 60)),
      );
      expect(probe.largestHold, lessThan(kFrameBudget));
    }, skip: _noThreadClock);

    test('is never longer than the largest gap, though workers change '
        'threads', () async {
      // Two threads' clocks can lie any time apart: compared, they would give
      // a hold longer than the run, or hide one.
      final probes = await Future.wait([
        for (var worker = 0; worker < 4; worker++)
          Isolate.run(() async {
            final probe = MaxGapProbe.start();
            for (var i = 0; i < 20; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 2));
              compute(worker + 1);
            }
            return (gap: probe.stop(), hold: probe.largestHold);
          }),
      ]);
      for (final (:gap, :hold) in probes) {
        // A millisecond, for the time between the readings of the two clocks.
        expect(hold, lessThan(gap + const Duration(milliseconds: 1)));
      }
    });
  });

  group('lowestMaxGap', () {
    test(
      'runs the work again while every run stalls, up to six attempts',
      () async {
        var runs = 0;
        final gap = await withoutWaiting(
          () => lowestMaxGap(() async {
            runs++;
            stall(60);
          }),
          [],
        );
        expect(runs, 6);
        expect(gap, greaterThanOrEqualTo(const Duration(milliseconds: 60)));

        runs = 0;
        await withoutWaiting(
          () => lowestMaxGap(() async {
            runs++;
            stall(60);
          }, attempts: 2),
          [],
        );
        expect(runs, 2);
      },
    );

    test('returns the lowest gap, not the first or the last', () async {
      // The middle run has to see 240 ms of noise to look like the others.
      final stalls = [300, 60, 300];
      var run = 0;
      final gap = await withoutWaiting(
        () => lowestMaxGap(() async => stall(stalls[run++]), attempts: 3),
        [],
      );
      expect(run, 3);
      expect(gap, greaterThanOrEqualTo(const Duration(milliseconds: 60)));
      expect(gap, lessThan(const Duration(milliseconds: 300)));
    });

    test('stops at the first run under the frame budget', () async {
      // A loaded host can push a run that does not stall over the budget, so
      // every run after the first stalls nothing and the stop may come later
      // than the second; a probe that never stops early runs all eight.
      final stalls = [60, ...List.filled(7, 0)];
      var run = 0;
      final gap = await withoutWaiting(
        () => lowestMaxGap(() async => stall(stalls[run++]), attempts: 8),
        [],
      );
      expect(run, inInclusiveRange(2, 7));
      expect(gap, lessThan(kFrameBudget));
    });

    test('runs once when the first run is already under the budget', () async {
      var runs = 0;
      final gap = await lowestMaxGap(() async => runs++);
      expect(runs, 1);
      expect(gap, lessThan(kFrameBudget));
    });

    group('the pause after a run that stalled', () {
      test('is 200 ms, between a stalled run and the next', () async {
        // Two stalled runs, then work that does not stall.
        final events = <String>[];
        var run = 0;
        await withoutWaiting(
          () => lowestMaxGap(() async {
            events.add('run');
            stall(run++ < 2 ? 60 : 0);
          }),
          events,
        );

        expect(events.take(5), ['run', 'pause 200', 'run', 'pause 200', 'run']);
      });

      test('comes only between two runs: runs and pauses take turns', () async {
        // However the third run turns out on a busy machine, no pause is first,
        // none follows another, and the last event is a run.
        final events = <String>[];
        var run = 0;
        await withoutWaiting(
          () => lowestMaxGap(() async {
            events.add('run');
            stall(run++ < 2 ? 60 : 0);
          }),
          events,
        );

        for (var i = 0; i < events.length; i++) {
          expect(events[i], i.isEven ? 'run' : 'pause 200', reason: '$events');
        }
        expect(events.last, 'run');
      });

      test('does not follow the last run', () async {
        final events = <String>[];
        await withoutWaiting(
          () => lowestMaxGap(() async {
            events.add('run');
            stall(60);
          }, attempts: 3),
          events,
        );

        expect(events, ['run', 'pause 200', 'run', 'pause 200', 'run']);
      });

      test(
        'does not follow a run under the budget, or come before the first',
        () async {
          final events = <String>[];
          await withoutWaiting(
            () => lowestMaxGap(() async => events.add('run')),
            events,
          );

          expect(events, ['run']);
        },
      );

      test('is waited for: the next run starts 200 ms or more later', () async {
        final clock = Stopwatch()..start();
        final starts = <Duration>[];
        final ends = <Duration>[];
        var run = 0;
        await lowestMaxGap(() async {
          starts.add(clock.elapsed);
          stall(run++ == 0 ? 60 : 0);
          ends.add(clock.elapsed);
        }, attempts: 2);

        expect(starts, hasLength(2));
        // A lower bound, which machine load can only widen.
        expect(
          starts[1] - ends[0],
          greaterThanOrEqualTo(const Duration(milliseconds: 200)),
        );
      });
    });

    test(
      'an error in the work reaches the caller and stops the probe',
      () async {
        // Every periodic timer the run creates, to see that none outlives it.
        final timers = <Timer>[];
        addTearDown(() {
          for (final timer in timers) {
            timer.cancel();
          }
        });
        var runs = 0;
        await expectLater(
          runZoned(
            () => lowestMaxGap(() async {
              runs++;
              throw StateError('boom');
            }),
            zoneSpecification: ZoneSpecification(
              createPeriodicTimer: (self, parent, zone, period, callback) {
                final timer = parent.createPeriodicTimer(
                  zone,
                  period,
                  callback,
                );
                timers.add(timer);
                return timer;
              },
            ),
          ),
          throwsStateError,
        );
        expect(runs, 1);
        expect(timers, isNotEmpty);
        expect(timers.where((timer) => timer.isActive), isEmpty);
      },
    );

    test('rejects fewer than one attempt', () async {
      await expectLater(
        lowestMaxGap(() async {}, attempts: 0),
        throwsArgumentError,
      );
    });
  });

  // The loop is lowestMaxGap's own, tested above.
  group('lowestMaxHold', () {
    test('is over the frame budget when the work holds the isolate', () async {
      var runs = 0;
      final hold = await withoutWaiting(
        () => lowestMaxHold(() async {
          runs++;
          compute(50);
        }),
        [],
      );
      expect(runs, 6);
      expect(hold, greaterThanOrEqualTo(const Duration(milliseconds: 50)));
    });

    test('goes on until a run is under what is enough', () async {
      var runs = 0;
      final hold = await withoutWaiting(
        () => lowestMaxHold(() async {
          // The first compiles the rest.
          compute(++runs == 1 ? 10 : 0);
        }, enough: const Duration(milliseconds: 5)),
        [],
      );
      expect(runs, 2);
      expect(hold, lessThan(const Duration(milliseconds: 5)));
    }, skip: _noThreadClock);

    test('is under it when the machine keeps the work waiting', () async {
      var runs = 0;
      final hold = await lowestMaxHold(() async {
        runs++;
        sleep(const Duration(milliseconds: 60));
      });
      expect(runs, 1);
      expect(hold, lessThan(kFrameBudget));
    }, skip: _noThreadClock);
  });
}
