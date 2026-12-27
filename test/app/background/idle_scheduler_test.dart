import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/app/background/idle_scheduler.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' as tk show LogLevel;

void main() {
  late ValueNotifier<bool> foreground, player;
  late List<String> log;
  setUp(() {
    foreground = ValueNotifier(true);
    player = ValueNotifier(false);
    log = [];
  });
  // The scheduler logs a task that throws and a run it gives up through talker,
  // which prints them outside a release build; the printing is kept out of the
  // run, and the tests that look read talker's history.
  setUp(() {
    talker.cleanHistory();
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = originalDebugPrint);
  });
  AppIdleScheduler make() =>
      AppIdleScheduler(foreground: foreground, playerOnTop: player);
  IdleTask task(
    String id, {
    IdlePriority priority = IdlePriority.normal,
    DateTime? notBefore,
    Duration runLimit = IdleTask.defaultRunLimit,
    Future<void> Function(IdleContext)? run,
  }) => IdleTask(
    id: id,
    priority: priority,
    notBefore: notBefore,
    runLimit: runLimit,
    run: run ?? (_) async => log.add(id),
  );
  void wait(FakeAsync a, int ms) => a
    ..elapse(Duration(milliseconds: ms))
    ..flushMicrotasks();
  List<String> logged(tk.LogLevel level) => [
    for (final d in talker.history)
      if (d.logLevel == level) d.message ?? '',
  ];
  test(
    'a task waits for 2 s without input, then runs',
    () => fakeAsync((a) {
      final s = make()..schedule(task('a'));
      wait(a, 1999);
      expect(log, isEmpty);
      wait(a, 1);
      expect(log, ['a']);
      s.dispose();
    }),
  );
  test(
    'input restarts the 2 s count',
    () => fakeAsync((a) {
      final s = make()..schedule(task('a'));
      wait(a, 1500);
      s.reportActivity();
      wait(a, 1999);
      expect(log, isEmpty);
      wait(a, 1);
      expect(log, ['a']);
      s.dispose();
    }),
  );
  test(
    'one task at a time: high, then normal, then low, first come first served',
    () => fakeAsync((a) {
      final gate = Completer<void>();
      final s = make()
        ..schedule(task('low', priority: IdlePriority.low))
        ..schedule(task('n1'))
        ..schedule(
          task(
            'high',
            priority: IdlePriority.high,
            run: (_) async {
              log.add('high');
              await gate.future;
            },
          ),
        )
        ..schedule(task('n2'));
      wait(a, 2000);
      expect(log, ['high']);
      gate.complete();
      wait(a, 0);
      expect(log, ['high', 'n1', 'n2', 'low']);
      s.dispose();
    }),
  );
  test(
    'a running task is told to yield on input, and yieldNow waits for the next idle moment',
    () => fakeAsync((a) {
      late AppIdleScheduler s;
      s = make()
        ..schedule(
          task(
            'long',
            run: (ctx) async {
              log.add('step 1');
              s.reportActivity();
              expect(ctx.shouldYield, isTrue);
              await ctx.yieldNow();
              log.add('step 2');
            },
          ),
        );
      wait(a, 2000);
      expect(log, ['step 1']);
      wait(a, 1999);
      expect(log, ['step 1']);
      wait(a, 1);
      expect(log, ['step 1', 'step 2']);
      s.dispose();
    }),
  );
  test(
    'nothing starts in the background or under the player; the count restarts on return',
    () => fakeAsync((a) {
      foreground.value = false;
      final s = make()..schedule(task('a'));
      wait(a, 10000);
      foreground.value = true;
      wait(a, 1999);
      expect(log, isEmpty);
      wait(a, 1);
      expect(log, ['a']);
      player.value = true;
      s.schedule(task('b'));
      wait(a, 10000);
      expect(log, ['a']);
      player.value = false;
      wait(a, 2000);
      expect(log, ['a', 'b']);
      s.dispose();
    }),
  );
  test(
    'notBefore holds a task until its time even while idle',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(
          task('pass', notBefore: clock.now().add(const Duration(seconds: 30))),
        );
      wait(a, 29999);
      expect(log, isEmpty);
      wait(a, 1);
      expect(log, ['pass']);
      s.dispose();
    }),
  );
  test(
    'a task that is still early is passed over, whatever its priority, and runs at its time',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(
          task(
            'early',
            priority: IdlePriority.high,
            notBefore: clock.now().add(const Duration(seconds: 30)),
          ),
        )
        ..schedule(task('ready', priority: IdlePriority.low));
      wait(a, 2000);
      expect(log, ['ready']);
      wait(a, 27999);
      expect(log, ['ready']);
      wait(a, 1);
      expect(log, ['ready', 'early']);
      s.dispose();
    }),
  );
  test(
    'scheduling a pending id replaces it, and cancel removes it',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(task('a', run: (_) async => log.add('old')))
        ..schedule(task('a', run: (_) async => log.add('new')))
        ..schedule(task('b'))
        ..cancel('b');
      wait(a, 2000);
      expect(log, ['new']);
      s.dispose();
    }),
  );
  test(
    'a run that never ends is given up after its limit, and the queue goes on',
    () => fakeAsync((a) {
      IdleContext? hung;
      final s = make()
        ..schedule(
          IdleTask(
            id: 'hang',
            runLimit: const Duration(seconds: 30),
            run: (ctx) {
              hung = ctx;
              return Completer<void>().future;
            },
          ),
        )
        ..schedule(task('next'));
      wait(a, 2000 + 29999);
      expect(log, isEmpty);
      wait(a, 1);
      expect(
        [log, hung!.isCancelled],
        [
          ['next'],
          true,
        ],
      );
      s.dispose();
    }),
  );
  test(
    'time a run spends waiting in yieldNow does not count against its limit',
    () => fakeAsync((a) {
      late AppIdleScheduler s;
      s = make()
        ..schedule(
          IdleTask(
            id: 'long',
            runLimit: const Duration(seconds: 10),
            run: (ctx) async {
              s.reportActivity();
              await ctx.yieldNow(); // waits out the minute of input below
              log.add(ctx.isCancelled ? 'given up' : 'finished');
            },
          ),
        );
      wait(a, 2000);
      for (var i = 0; i < 30; i++) {
        wait(a, 1999);
        s.reportActivity();
      } // about 60 s of input, never 2 s quiet
      wait(a, 2000);
      expect(log, ['finished']);
      s.dispose();
    }),
  );
  test(
    'a task that throws does not stop the next one',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(task('bad', run: (_) async => throw StateError('x')))
        ..schedule(task('good'));
      wait(a, 2000);
      expect(log, ['good']);
      s.dispose();
    }),
  );
  // Its run ends inside the look that started it, before any future: the look
  // that its end asks for has to come all the same.
  test(
    'a task that throws at once, with no future, does not stop the next one either',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(task('bad', run: (_) => throw StateError('x')))
        ..schedule(task('good'));
      wait(a, 2000);
      expect(log, ['good']);
      expect(logged(tk.LogLevel.error), ['Idle task bad failed']);
      expect(a.pendingTimers, isEmpty);
      s.dispose();
    }),
  );
  test(
    'firstIdle completes once, at the first idle moment, with nothing scheduled',
    () => fakeAsync((a) {
      final s = make();
      var done = 0;
      s.firstIdle.then((_) => done++);
      wait(a, 1999);
      expect(done, 0);
      wait(a, 1);
      expect(done, 1);
      s.dispose();
    }),
  );
  test(
    'no timer is armed when nothing is pending and first idle has passed',
    () => fakeAsync((a) {
      final s = make();
      wait(a, 3000);
      s.reportActivity();
      expect(a.pendingTimers, isEmpty);
      s.dispose();
    }),
  );

  // The reviewer's tests: what the brief's 13 leave open.

  // The quiet timer respects the foreground.
  test(
    'going to the background during the 2 s count holds the task until the count has run again',
    () => fakeAsync((a) {
      final s = make()..schedule(task('a'));
      wait(a, 1000);
      foreground.value = false;
      wait(a, 5000);
      expect(log, isEmpty);
      foreground.value = true;
      wait(a, 1999);
      expect(log, isEmpty);
      wait(a, 1);
      expect(log, ['a']);
      s.dispose();
    }),
  );

  // Ruling 27: the limit is counted again from a return from yieldNow.
  test(
    'the limit is counted again from a return from yieldNow',
    () => fakeAsync((a) {
      IdleContext? hung;
      final s = make()
        ..schedule(
          task(
            'y',
            runLimit: const Duration(seconds: 30),
            run: (ctx) async {
              hung = ctx;
              await Future<void>.delayed(const Duration(seconds: 20));
              await ctx.yieldNow();
              await Completer<void>().future;
            },
          ),
        )
        ..schedule(task('next'));
      wait(a, 2000 + 20000 + 29999);
      expect([log, hung!.isCancelled], [<String>[], false]);
      wait(a, 1);
      expect(
        [log, hung!.isCancelled],
        [
          ['next'],
          true,
        ],
      );
      s.dispose();
    }),
  );

  // Ruling 27: the warning names the run, and its late end changes nothing.
  test(
    'a given-up run is named in a warning, and its late end changes nothing',
    () => fakeAsync((a) {
      final late = Completer<void>();
      final gate = Completer<void>();
      final s = make()
        ..schedule(
          task(
            'hang',
            runLimit: const Duration(seconds: 5),
            run: (_) => late.future,
          ),
        )
        ..schedule(
          task(
            'next',
            run: (_) async {
              log.add('next');
              await gate.future;
            },
          ),
        )
        ..schedule(task('third'));
      wait(a, 2000 + 5000);
      expect(log, ['next']);
      expect(logged(tk.LogLevel.warning), [
        'Idle task hang did not finish within 5 s; going on without it',
      ]);
      late.complete(); // the given-up run ends while `next` is running
      wait(a, 100);
      expect(log, ['next']); // `third` still waits for `next`
      gate.complete();
      wait(a, 0);
      expect(log, ['next', 'third']);
      s.dispose();
    }),
  );

  test(
    'a task that throws is logged with its id',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(task('bad', run: (_) async => throw StateError('x')));
      wait(a, 2000);
      expect(logged(tk.LogLevel.error), ['Idle task bad failed']);
      s.dispose();
    }),
  );

  // cancel marks a running task, and does not stop its limit.
  test(
    'cancel marks the running task cancelled; the queue waits for it, or for its limit',
    () => fakeAsync((a) {
      IdleContext? ctx0;
      final s = make()
        ..schedule(
          task(
            'x',
            runLimit: const Duration(seconds: 10),
            run: (ctx) {
              ctx0 = ctx;
              return Completer<void>().future;
            },
          ),
        )
        ..schedule(task('next'));
      wait(a, 2000);
      s.cancel('x');
      expect(ctx0!.isCancelled, isTrue);
      wait(a, 9999);
      expect(log, isEmpty);
      wait(a, 1);
      expect(log, ['next']);
      s.dispose();
    }),
  );

  test(
    'dispose cancels the run that is going and leaves no timer',
    () => fakeAsync((a) {
      final gate = Completer<void>();
      IdleContext? ctx0;
      final s = make()
        ..schedule(
          task(
            'run',
            run: (ctx) async {
              ctx0 = ctx;
              await gate.future;
            },
          ),
        )
        ..schedule(task('after'));
      wait(a, 2000);
      s.dispose();
      expect([ctx0!.isCancelled, a.pendingTimers], [true, isEmpty]);
      gate.complete();
      wait(a, 5000);
      expect([log, a.pendingTimers], [<String>[], isEmpty]);
    }),
  );

  test(
    'a quiet timer armed for a task that is then cancelled is dropped',
    () => fakeAsync((a) {
      final s = make();
      wait(a, 3000); // the first idle moment has passed
      s.reportActivity();
      s.schedule(task('a'));
      wait(a, 100);
      expect(a.pendingTimers, hasLength(1)); // the quiet timer, for the task
      s.cancel('a');
      wait(a, 0);
      expect(a.pendingTimers, isEmpty);
      s.dispose();
    }),
  );

  test('a clock set back while idle does not strand a run in yieldNow', () {
    fakeAsync((a) {
      var back = Duration.zero;
      withClock(
        Clock(() => DateTime(2026, 11, 5, 12).add(a.elapsed - back)),
        () {
          final s = make()
            ..schedule(
              task(
                'run',
                run: (ctx) async {
                  await Future<void>.delayed(const Duration(seconds: 1));
                  back += const Duration(minutes: 10);
                  expect(ctx.shouldYield, isTrue);
                  await ctx.yieldNow();
                  log.add('done');
                },
              ),
            );
          wait(a, 2000 + 1000 + 1999);
          expect(log, isEmpty);
          wait(a, 1);
          expect(log, ['done']);
          s.dispose();
        },
      );
    });
  });

  // What 1G-13's RecurringIdleTask relies on.
  test(
    'a task may schedule its own id from inside its run, with a notBefore',
    () => fakeAsync((a) {
      late AppIdleScheduler s;
      var runs = 0;
      late Future<void> Function(IdleContext) body;
      body = (ctx) async {
        runs++;
        if (runs < 3) {
          s.schedule(
            IdleTask(
              id: 'rec',
              notBefore: clock.now().add(const Duration(seconds: 60)),
              run: body,
            ),
          );
        }
      };
      s = make()..schedule(IdleTask(id: 'rec', run: body));
      wait(a, 2000);
      expect(runs, 1);
      wait(a, 59999);
      expect(runs, 1);
      wait(a, 1);
      expect(runs, 2);
      wait(a, 60000);
      expect([runs, a.pendingTimers], [3, isEmpty]);
      s.dispose();
    }),
  );

  // The look comes at the end of the turn, and goes by what is so then.
  test(
    'tasks scheduled in a row while the app is idle start by priority, and none inside the call that scheduled it',
    () => fakeAsync((a) {
      final s = make();
      wait(a, 3000);
      expect(s.isIdle, isTrue);
      s
        ..schedule(task('low', priority: IdlePriority.low))
        ..schedule(task('gone', priority: IdlePriority.high))
        ..schedule(task('high', priority: IdlePriority.high))
        ..cancel('gone');
      expect(log, isEmpty);
      wait(a, 0);
      expect(log, ['high', 'low']);
      s.dispose();
    }),
  );

  test(
    'input in the very turn that scheduled a task holds it for the next quiet moment',
    () => fakeAsync((a) {
      final s = make();
      wait(a, 3000);
      s
        ..schedule(task('a'))
        ..reportActivity();
      wait(a, 1999);
      expect(log, isEmpty);
      wait(a, 1);
      expect(log, ['a']);
      s.dispose();
    }),
  );

  test(
    'a cancelled run is let through yieldNow at once',
    () => fakeAsync((a) {
      late AppIdleScheduler s;
      s = make()
        ..schedule(
          task(
            'x',
            run: (ctx) async {
              s.reportActivity();
              s.cancel('x');
              await ctx.yieldNow();
              log.add('returned');
            },
          ),
        );
      wait(a, 2000);
      wait(a, 1);
      expect(log, ['returned']);
      s.dispose();
    }),
  );

  // The quiet timer does not start a task when the player came on top in the
  // instant it was armed.
  test(
    'the player opening in the very instant the app returns holds the task',
    () => fakeAsync((a) {
      foreground.value = false;
      final s = make()..schedule(task('a'));
      wait(a, 1000);
      foreground.value = true; // arms the quiet timer for 2 s
      player.value = true; // same instant
      wait(a, 5000);
      expect(log, isEmpty);
      player.value = false;
      wait(a, 2000);
      expect(log, ['a']);
      s.dispose();
    }),
  );

  // isIdle reads the clock: nothing refreshes a flag while nothing waits.
  test(
    'isIdle is exact even when no timer watches',
    () => fakeAsync((a) {
      final s = make();
      wait(a, 2000);
      expect(s.isIdle, isTrue);
      s.reportActivity();
      expect(s.isIdle, isFalse);
      expect(a.pendingTimers, isEmpty); // nothing waits, so nothing is armed
      wait(a, 1999);
      expect(s.isIdle, isFalse);
      wait(a, 1);
      expect(s.isIdle, isTrue);
      s.dispose();
    }),
  );

  // A notBefore timer that fires early on a clock set back is set again.
  test(
    'a clock set back holds a notBefore task until the clock reaches it',
    () {
      fakeAsync((a) {
        var back = Duration.zero;
        withClock(
          Clock(() => DateTime(2026, 11, 5, 12).add(a.elapsed - back)),
          () {
            final s = make()
              ..schedule(
                IdleTask(
                  id: 'later',
                  notBefore: clock.now().add(const Duration(seconds: 30)),
                  run: (_) async => log.add('later'),
                ),
              );
            wait(a, 10000);
            back += const Duration(minutes: 5);
            wait(a, 20000); // the timer fires; the clock says it is still early
            expect(log, isEmpty);
            wait(a, 299000);
            expect(log, isEmpty);
            wait(a, 2000);
            expect(log, ['later']);
            s.dispose();
          },
        );
      });
    },
  );

  test(
    'dispose leaves no timer of a notBefore task behind, and starts nothing scheduled in the same turn',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(
          task('far', notBefore: clock.now().add(const Duration(hours: 1))),
        );
      wait(a, 2000);
      expect(a.pendingTimers, hasLength(1)); // for its time
      s
        ..schedule(task('now'))
        ..dispose();
      expect(a.pendingTimers, isEmpty);
      wait(a, 5000);
      expect([log, a.pendingTimers], [isEmpty, isEmpty]);
    }),
  );

  test(
    'cancel leaves no timer of a notBefore task behind',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(
          task('far', notBefore: clock.now().add(const Duration(hours: 1))),
        )
        ..schedule(
          task('farther', notBefore: clock.now().add(const Duration(hours: 2))),
        );
      wait(a, 3000);
      expect(a.pendingTimers, hasLength(1)); // for the earlier one
      s.cancel('far');
      expect(a.pendingTimers, hasLength(1)); // for the later one
      s.cancel('farther');
      expect(a.pendingTimers, isEmpty);
      s.dispose();
    }),
  );

  // Backlog g6.
  test('a task whose notBefore had passed, and that a clock set back makes early again, runs when the clock reaches it', () {
    fakeAsync((a) {
      var back = Duration.zero;
      withClock(
        Clock(() => DateTime(2026, 11, 5, 12).add(a.elapsed - back)),
        () {
          player.value = true; // never idle while the player is up
          final s = make()
            ..schedule(
              task(
                'later',
                notBefore: clock.now().add(const Duration(seconds: 30)),
              ),
            );
          wait(a, 40000); // its notBefore passed at 30 s; the player held it
          back = const Duration(minutes: 5); // 11:55:40: early again
          player.value = false;
          wait(a, 2000); // idle at 42 s, and the task is 4 min 48 s early
          expect(log, isEmpty);
          wait(a, 288000 - 1);
          expect(log, isEmpty);
          wait(a, 1);
          expect(log, ['later'], reason: 'a timer was armed for it again');
          s.dispose();
        },
      );
    });
  });

  // A clock that is set back counts as input.
  test('a clock set back while the count is running restarts it', () {
    fakeAsync((a) {
      var back = Duration.zero;
      withClock(
        Clock(() => DateTime(2026, 11, 5, 12).add(a.elapsed - back)),
        () {
          final s = make()..schedule(task('a'));
          wait(a, 1000);
          back += const Duration(hours: 1);
          wait(a, 1000); // the quiet timer fires and finds the clock behind
          expect(log, isEmpty);
          wait(a, 1999);
          expect(log, isEmpty);
          wait(a, 1);
          expect(log, ['a']);
          s.dispose();
        },
      );
    });
  });

  test('a clock set back by less than the quiet time does not strand a run in yieldNow either', () {
    fakeAsync((a) {
      var back = Duration.zero;
      withClock(
        Clock(() => DateTime(2026, 11, 5, 12).add(a.elapsed - back)),
        () {
          final s = make()
            ..schedule(
              task(
                'run',
                run: (ctx) async {
                  await Future<void>.delayed(const Duration(seconds: 3));
                  back += const Duration(seconds: 4); // 5 s on, it reads 1 s
                  expect(ctx.shouldYield, isTrue);
                  await ctx.yieldNow();
                  log.add('done');
                },
              ),
            );
          wait(a, 2000 + 3000 + 999);
          expect(log, isEmpty);
          wait(a, 1);
          expect(log, ['done']);
          s.dispose();
        },
      );
    });
  });

  test(
    'the warning shows the limit in seconds, or in milliseconds when it is not whole seconds',
    () => fakeAsync((a) {
      final s = make()
        ..schedule(task('one', run: (_) => Completer<void>().future))
        ..schedule(
          task(
            'two',
            runLimit: const Duration(milliseconds: 1500),
            run: (_) => Completer<void>().future,
          ),
        );
      wait(a, 2000 + 120000); // the default limit, 2 minutes
      expect(logged(tk.LogLevel.warning), [
        'Idle task one did not finish within 120 s; going on without it',
      ]);
      wait(a, 1500);
      expect(logged(tk.LogLevel.warning), [
        'Idle task one did not finish within 120 s; going on without it',
        'Idle task two did not finish within 1500 ms; going on without it',
      ]);
      s.dispose();
    }),
  );
}
