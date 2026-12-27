// The idle scheduler and a recurring task under a seeded fuzz (plan 1G's final
// wave, W2): random schedules and cancels, input, the foreground, the player,
// and a wall clock that steps forward and back, all on fake time.
//
// - **Each run is checked as it starts:** one run at a time, unless the one
//   before was given up at its run limit; never before its notBefore by the
//   scheduler's clock; never a task that was cancelled or replaced; and only
//   while the app is idle.
// - **The timers are checked whenever the queue is empty:** nothing pending,
//   no run going and the first idle moment past, and then the scheduler holds
//   no timer. A quarter of the seeds dispose it with work still queued, and no
//   timer outlives that.
// - **At the end the app is left alone,** in front and past every notBefore,
//   and every task still scheduled must have run, and every run that hung must
//   have been given up.
//
// The recurring task's runs are checked against its floor on the monotonic
// clock, which no step of the wall clock moves (1G's final review, M6).
//
// It is deterministic: the seeds are 0 to 299. A failure names its seed. Run
// that seed alone with `--dart-define=FUZZ_SEED=<seed>`.
import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/app/background/idle_scheduler.dart';
import 'package:skystream/app/background/recurring_idle_task.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// How many seeds each fuzz runs.
const int _seeds = 300;

/// The one seed to run, when it is given with `--dart-define=FUZZ_SEED=<n>`.
const int _onlySeed = int.fromEnvironment('FUZZ_SEED', defaultValue: -1);

/// How many random steps each seed takes before the app is left alone.
const int _steps = 60;

void main() {
  // The scheduler logs a run that throws and a run it gives up through talker,
  // which prints outside a release build.
  setUp(() {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() {
      debugPrint = printing;
      talker.cleanHistory();
    });
  });

  test('the idle scheduler keeps its rules over $_seeds seeded runs', () {
    final failures = <String>[];
    for (var seed = 0; seed < _seeds; seed++) {
      if (_onlySeed >= 0 && seed != _onlySeed) continue;
      if (!_fuzzScheduler(seed, failures)) break; // a loop: no point going on
    }
    expect(failures, isEmpty, reason: _report(failures));
  });

  test('a recurring task keeps its floor on the monotonic clock over $_seeds '
      'seeded runs', () {
    final failures = <String>[];
    for (var seed = 0; seed < _seeds; seed++) {
      if (_onlySeed >= 0 && seed != _onlySeed) continue;
      if (!_fuzzFloor(seed, failures)) break; // a loop: no point going on
    }
    expect(failures, isEmpty, reason: _report(failures));
  });
}

/// The most microtasks and timers one instant of fake time may make before the
/// fuzz calls it a loop. A seed makes a few hundred in one at most.
const int _perInstantCap = 100000;

/// Runs [body] in a zone that counts the microtasks and the timers it makes in
/// each instant of [async]'s fake time, and returns whether all stayed within
/// [_perInstantCap].
///
/// A scheduler that loops inside itself, through microtasks or timers that
/// come due at once, never lets fake time move on, and would hold the run, and
/// CI's job, to the job's limit. Past the cap, [seed] fails, naming the
/// instant, and from then on every microtask is dropped and every timer is set
/// a year out, so that the loop ends and the seed with it.
bool _capped(
  FakeAsync async,
  int seed,
  List<String> failures,
  void Function() body,
) {
  Duration? instant;
  var made = 0;
  var looping = false;
  bool over() {
    if (looping) return true;
    if (async.elapsed != instant) {
      instant = async.elapsed;
      made = 0;
    }
    if (++made <= _perInstantCap) return false;
    looping = true;
    failures.add(
      'seed $seed @${async.elapsed.inMilliseconds} ms: over $_perInstantCap '
      'microtasks and timers at one instant, so something loops',
    );
    return true;
  }

  runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      scheduleMicrotask: (self, parent, zone, microtask) {
        if (!over()) parent.scheduleMicrotask(zone, microtask);
      },
      createTimer: (self, parent, zone, duration, callback) =>
          parent.createTimer(
            zone,
            over() ? const Duration(days: 365) : duration,
            callback,
          ),
    ),
  );
  return !looping;
}

String _report(List<String> failures) =>
    '${failures.length} broken, the first: ${failures.firstOrNull}. Run its '
    'seed alone with --dart-define=FUZZ_SEED=<seed>.';

/// What a task does when it runs.
enum _Body {
  /// Returns at once.
  quick,

  /// Returns after a while, which may be past its run limit.
  late,

  /// Never returns, so the scheduler has to give it up at its run limit.
  hangs,

  /// Yields to the app once, then returns.
  yields,

  /// Throws.
  throws,
}

/// One run, as the fuzz saw it start.
final class _Run {
  _Run(
    this.id,
    this.generation,
    this.context,
    this.startedAt,
    this.task,
    this.body,
  );

  final String id;
  final int generation;
  final IdleContext context;

  /// When it started, on the monotonic clock.
  final Duration startedAt;
  final IdleTask task;
  final _Body body;
  bool ended = false;

  /// Whether the scheduler may have let it go at [now]: its run limit has
  /// passed since it started. A run that yields spends no time of its own
  /// outside `yieldNow`, which does not count, so it is never given up.
  bool pastItsLimit(Duration now) =>
      body != _Body.yields && now - startedAt >= task.runLimit;
}

/// One seed; false when it ran into a loop ([_capped]).
bool _fuzzScheduler(int seed, List<String> failures) {
  final random = Random(seed);
  var withinCap = true;
  fakeAsync((async) {
    final monotonic = clock;
    var shift = Duration.zero; // the wall clock reads the monotonic one + this
    withinCap = _capped(async, seed, failures, () {
      withClock(Clock(() => monotonic.now().add(shift)), () {
        void fail(String what) => failures.add(
          'seed $seed @${async.elapsed.inMilliseconds} ms: $what',
        );

        final foreground = ValueNotifier(true);
        final player = ValueNotifier(false);
        // The fuzz's own timers that are going: late runs.
        var ownTimers = 0;

        final scheduler = AppIdleScheduler(
          foreground: foreground,
          playerOnTop: player,
        );
        var firstIdle = false;
        unawaited(scheduler.firstIdle.then((_) => firstIdle = true));

        /// The generation of each id that waits in the queue, its notBefore, and
        /// the furthest back the wall clock has stood since it was scheduled.
        final pending = <String, int>{};
        final notBefores = <String, DateTime?>{};
        final furthestBack = <String, Duration>{};
        final runs = <_Run>[];
        var generation = 0;

        /// The last input, or change of the foreground or the player, on the
        /// monotonic clock, and whether the wall clock has stepped since: a step
        /// moves the scheduler's own count, which is on the wall clock.
        var lastInput = async.elapsed;
        var steppedSinceInput = false;
        void input() {
          lastInput = async.elapsed;
          steppedSinceInput = false;
        }

        void setSignal(ValueNotifier<bool> signal, bool value) {
          if (signal.value == value) return;
          signal.value = value;
          input();
        }

        IdleTask task(
          String id,
          int gen,
          DateTime? notBefore,
          IdlePriority priority,
          Duration runLimit,
          _Body body,
          Duration lateBy,
        ) {
          late final IdleTask made;
          made = IdleTask(
            id: id,
            priority: priority,
            notBefore: notBefore,
            runLimit: runLimit,
            run: (context) async {
              final now = async.elapsed;
              if (pending[id] == gen) {
                pending.remove(id);
              } else {
                fail('$id #$gen started, but it was cancelled or replaced');
              }
              if (notBefore != null && clock.now().isBefore(notBefore)) {
                fail('$id started before its notBefore');
              }
              if (!foreground.value) fail('$id started in the background');
              if (player.value) fail('$id started under the player');
              if (!steppedSinceInput &&
                  now - lastInput < AppIdleScheduler.kQuietPeriod) {
                fail('$id started within 2 s of input');
              }
              for (final other in runs) {
                if (other.ended) continue;
                if (!other.pastItsLimit(now)) {
                  fail(
                    '$id started while ${other.id} #${other.generation} ran, '
                    'within its limit',
                  );
                } else if (!other.context.isCancelled) {
                  fail(
                    '${other.id} #${other.generation} passed its limit and '
                    'was not given up',
                  );
                }
              }
              final run = _Run(id, gen, context, now, made, body);
              runs.add(run);
              try {
                switch (body) {
                  case _Body.quick:
                    break;
                  case _Body.late:
                    ownTimers++;
                    await Future<void>.delayed(lateBy);
                    ownTimers--;
                  case _Body.hangs:
                    await Completer<void>().future;
                  case _Body.yields:
                    await context.yieldNow();
                  case _Body.throws:
                    throw StateError('the task failed');
                }
              } finally {
                run.ended = true;
              }
            },
          );
          return made;
        }

        /// With the queue empty, no run going, the first idle moment past and
        /// no timer of the fuzz's own out, the scheduler holds no timer.
        void checkIdleScheduler(String when) {
          async.flushMicrotasks();
          final now = async.elapsed;
          if (pending.isNotEmpty ||
              runs.any((run) => !run.ended && !run.pastItsLimit(now)) ||
              !firstIdle ||
              ownTimers > 0) {
            return;
          }
          if (async.pendingTimers.isNotEmpty) {
            fail(
              '$when: the queue is empty and the scheduler holds '
              '${async.pendingTimers.length} timer(s), of '
              '${[for (final t in async.pendingTimers) t.duration]}',
            );
          }
        }

        // How many ids this seed uses, one to five: with one, a lone task meets
        // the clock's steps with no other task's start to look at the queue.
        final ids = 1 + random.nextInt(5);
        for (var step = 0; step < _steps; step++) {
          switch (random.nextInt(13)) {
            case 0 || 1 || 2:
              final id = 't${random.nextInt(ids)}';
              final gen = ++generation;
              final notBefore = random.nextBool()
                  ? null
                  : clock.now().add(
                      Duration(seconds: random.nextInt(140) - 20),
                    );
              final body = _Body.values[random.nextInt(_Body.values.length)];
              pending[id] = gen;
              notBefores[id] = notBefore;
              furthestBack[id] = shift;
              scheduler.schedule(
                task(
                  id,
                  gen,
                  notBefore,
                  IdlePriority.values[random.nextInt(
                    IdlePriority.values.length,
                  )],
                  const [
                    Duration(seconds: 1),
                    Duration(seconds: 3),
                    Duration(minutes: 2),
                  ][random.nextInt(3)],
                  body,
                  Duration(milliseconds: 1 + random.nextInt(4000)),
                ),
              );
            case 3:
              final id = 't${random.nextInt(ids)}';
              pending.remove(id);
              scheduler.cancel(id);
            case 4:
              scheduler.reportActivity();
              input();
            case 5:
              setSignal(foreground, !foreground.value);
            case 6:
              setSignal(player, !player.value);
            case 7:
              shift += Duration(seconds: random.nextInt(7200) - 3600);
              steppedSinceInput = true;
              for (final id in pending.keys) {
                if (shift < furthestBack[id]!) furthestBack[id] = shift;
              }
            case 8:
              checkIdleScheduler('step $step');
            default:
              async.elapse(Duration(milliseconds: random.nextInt(5000)));
          }
        }

        // A quarter of the seeds dispose the scheduler with work still queued,
        // and perhaps a run going: once the fuzz's own waits are over, none of
        // the scheduler's timers is left.
        if (random.nextInt(4) == 0) {
          scheduler.dispose();
          async.elapse(const Duration(seconds: 5));
          if (async.pendingTimers.isNotEmpty) {
            fail(
              '${async.pendingTimers.length} timer(s) outlived dispose, of '
              '${[for (final t in async.pendingTimers) t.duration]}',
            );
          }
          foreground.dispose();
          player.dispose();
          return;
        }

        // Left alone: in front, the player down and past every notBefore, then
        // long enough for the five ids to run one after another, each given up
        // at a run limit of 2 min at worst.
        //
        // Past every notBefore is later than the wall clock alone says. The timer
        // for a notBefore is armed on the monotonic clock for what is left by the
        // wall clock, and a step forward leaves an armed timer as it is: the task
        // then waits for it, or for the next look, though its notBefore has come.
        // So it may wait until the wall clock's furthest step back while it was
        // pending says, which is what a timer armed then would wait for.
        setSignal(foreground, true);
        setSignal(player, false);
        const allRun = Duration(minutes: 15);
        var settle = allRun;
        for (final id in pending.keys) {
          final notBefore = notBefores[id];
          if (notBefore == null) continue;
          final ahead =
              notBefore
                  .subtract(furthestBack[id]!)
                  .difference(monotonic.now()) +
              allRun;
          if (ahead > settle) settle = ahead;
        }
        async.elapse(settle);
        async.flushMicrotasks();
        for (final MapEntry(key: id, value: gen) in pending.entries) {
          fail('$id #$gen never ran after it was last scheduled');
        }
        for (final run in runs) {
          if (run.body == _Body.hangs && !run.context.isCancelled) {
            fail('${run.id} #${run.generation} hung and was never given up');
          }
        }
        checkIdleScheduler('at the end');
        scheduler.dispose();
        async.flushMicrotasks();
        if (async.pendingTimers.isNotEmpty) {
          fail('${async.pendingTimers.length} timer(s) outlived dispose');
        }
        foreground.dispose();
        player.dispose();
      });
    });
  });
  return withinCap;
}

/// The scheduler as a recurring task sees it, which tells [onRunaway] when
/// more than 100 tasks are scheduled at one instant of fake time: a task that
/// keeps its floor schedules itself a few times at most there.
final class _CountingScheduler implements IdleScheduler {
  _CountingScheduler(this._scheduler, this._now, this.onRunaway);

  final IdleScheduler _scheduler;
  final Duration Function() _now;
  final void Function() onRunaway;
  Duration? _at;
  int _count = 0;

  @override
  void schedule(IdleTask task) {
    final now = _now();
    if (now != _at) {
      _at = now;
      _count = 0;
    }
    if (++_count > 100) return onRunaway();
    _scheduler.schedule(task);
  }

  @override
  void cancel(String id) => _scheduler.cancel(id);
}

/// One seed; false when it ran into a loop ([_capped]).
bool _fuzzFloor(int seed, List<String> failures) {
  final random = Random(seed);
  var withinCap = true;
  fakeAsync((async) {
    final monotonic = clock;
    var shift = Duration.zero;
    withinCap = _capped(async, seed, failures, () {
      withClock(Clock(() => monotonic.now().add(shift)), () {
        void fail(String what) => failures.add(
          'seed $seed @${async.elapsed.inMilliseconds} ms: $what',
        );

        const floor = Duration(minutes: 5);
        final foreground = ValueNotifier(true);
        final player = ValueNotifier(false);
        final scheduler = AppIdleScheduler(
          foreground: foreground,
          playerOnTop: player,
        );

        /// When each run started and ended, on the monotonic clock.
        final starts = <Duration>[];
        Duration? lastEnd;
        // A task that has lost its floor schedules itself again at once, through
        // microtasks, which nothing on fake time ends: past the cap the scheduler
        // is stopped, and the fault kept, so the fuzz fails instead of spinning.
        var ranAway = false;
        final counting = _CountingScheduler(scheduler, () => async.elapsed, () {
          if (!ranAway) {
            fail('it scheduled itself again and again at one instant');
          }
          ranAway = true;
          scheduler.dispose();
        });
        final chore = RecurringIdleTask(
          scheduler: counting,
          foreground: foreground,
          id: 'chore',
          priority: IdlePriority.low,
          floor: floor,
          run: (_) async {
            final now = async.elapsed;
            final end = lastEnd;
            if (end != null && now - end < floor) {
              fail(
                'ran ${(now - end).inMilliseconds} ms after its last run ended, '
                'within its floor of 5 min',
              );
            }
            starts.add(now);
            if (random.nextBool()) {
              await Future<void>.delayed(
                Duration(milliseconds: random.nextInt(3000)),
              );
            }
            lastEnd = async.elapsed;
          },
          newStopwatch: monotonic.stopwatch,
        )..start();

        for (var step = 0; step < _steps; step++) {
          switch (random.nextInt(8)) {
            case 0:
              scheduler.reportActivity();
            case 1:
              foreground.value = !foreground.value;
            case 2:
              player.value = !player.value;
            case 3:
              shift += Duration(seconds: random.nextInt(7200) - 3600);
            default:
              async.elapse(Duration(seconds: random.nextInt(600)));
          }
        }

        // Left alone, it comes back within a floor and the quiet period, wherever
        // the wall clock now reads.
        foreground.value = true;
        player.value = false;
        final before = starts.length;
        async.elapse(floor + const Duration(seconds: 10));
        if (starts.length == before) {
          fail(
            'it did not come back within its floor once the app was left '
            'alone',
          );
        }

        chore.dispose();
        scheduler.dispose();
        async.elapse(const Duration(seconds: 5)); // a run's own wait ends
        if (async.pendingTimers.isNotEmpty) {
          fail('${async.pendingTimers.length} timer(s) outlived dispose');
        }
        foreground.dispose();
        player.dispose();
      });
    });
  });
  return withinCap;
}
