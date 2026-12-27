import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

const a = ExtensionId(ExtensionSystem.skystream, 'a');
const one = LaneLimits(js: 1, cloudstream: 1, http: 1);

ExtensionCall<T> call<T>(
  ExtensionLane lane,
  CallPriority priority,
  Future<T> Function(CallContext) run, {
  Duration timeout = const Duration(minutes: 5),
  CallScope? scope,
}) => ExtensionCall<T>(
  extension: a,
  lane: lane,
  priority: priority,
  timeout: timeout,
  scope: scope ?? CallScope(),
  run: run,
);

final class Outcome {
  Object? value;
  bool get done => value != null;
}

/// Follows [f] and records how it ended in [Outcome.value].
Outcome track<T>(Future<T> f) {
  final o = Outcome();
  f.then<void>((_) => o.value = 'value', onError: (Object e) => o.value = e);
  return o;
}

Future<void> never(CallContext _) => Completer<void>().future;

void main() {
  test('a timeout counts from the start, not the wait, and ends '
      'ExtensionTimedOut', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final hold = Completer<void>();
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, (_) => hold.future),
        ),
      );
      CallContext? seen;
      final o = track(
        s.run(
          call(
            ExtensionLane.js,
            CallPriority.onScreen,
            timeout: const Duration(seconds: 5),
            (ctx) {
              seen = ctx;
              return Completer<void>().future;
            },
          ),
        ),
      );
      time.elapse(const Duration(seconds: 30));
      expect(o.done, isFalse);
      hold.complete();
      time.elapse(const Duration(seconds: 4));
      expect(o.done, isFalse);
      time.elapse(const Duration(seconds: 1));
      expect(o.value, isA<ExtensionTimedOut>());
      expect((o.value! as ExtensionTimedOut).after, const Duration(seconds: 5));
      expect(seen!.isCancelled, isTrue);
    });
  });

  test('a timeout cancels the call\'s own scope, never the caller\'s', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final caller = CallScope();
      final o = track(
        s.run(
          call(
            ExtensionLane.js,
            CallPriority.onScreen,
            scope: caller,
            timeout: const Duration(seconds: 1),
            never,
          ),
        ),
      );
      time.elapse(const Duration(seconds: 2));
      expect(o.value, isA<ExtensionTimedOut>());
      expect(caller.isCancelled, isFalse);
    });
  });

  test('a queued call whose scope is cancelled never starts and ends '
      'cancelled', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      unawaited(s.run(call(ExtensionLane.js, CallPriority.onScreen, never)));
      final scope = CallScope();
      var started = false;
      final o = track(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, scope: scope, (
            _,
          ) async {
            started = true;
          }),
        ),
      );
      time.flushMicrotasks();
      expect(s.stats.queued(ExtensionLane.js), 1);
      scope.cancel();
      time.flushMicrotasks();
      expect(o.value, isA<ExtensionCancelled>());
      expect(s.stats.queued(ExtensionLane.js), 0);
      time.elapse(const Duration(minutes: 1));
      expect(started, isFalse);
    });
  });

  test('a running call whose scope is cancelled ends cancelled at once; its '
      'slot waits for the run', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final scope = CallScope();
      final hold = Completer<void>();
      final first = track(
        s.run(
          call(
            ExtensionLane.js,
            CallPriority.onScreen,
            scope: scope,
            (_) => hold.future,
          ),
        ),
      );
      var next = false;
      unawaited(
        s.run(
          call(
            ExtensionLane.js,
            CallPriority.onScreen,
            (_) async => next = true,
          ),
        ),
      );
      time.flushMicrotasks();
      scope.cancel();
      time.flushMicrotasks();
      expect(first.value, isA<ExtensionCancelled>());
      expect(next, isFalse);
      expect(s.stats.running(ExtensionLane.js), 1);
      hold.complete();
      time.flushMicrotasks();
      expect(next, isTrue);
    });
  });

  test('a run that ignores its cancel gives its slot back after cancelGrace, '
      'with one warning', () {
    fakeAsync((time) {
      final lines = <String>[];
      final s = LaneScheduler(
        limits: one,
        log: (line, {warning = false}) {
          if (warning) lines.add(line);
        },
      );
      final scope = CallScope();
      unawaited(
        s
            .run(
              call(
                ExtensionLane.js,
                CallPriority.onScreen,
                scope: scope,
                never,
              ),
            )
            .catchError((_) {}),
      );
      var next = false;
      unawaited(
        s.run(
          call(
            ExtensionLane.js,
            CallPriority.onScreen,
            (_) async => next = true,
          ),
        ),
      );
      time.elapse(const Duration(seconds: 3));
      scope.cancel();
      time.elapse(const Duration(seconds: 9));
      expect(next, isFalse);
      expect(lines, isEmpty);
      time.elapse(const Duration(seconds: 1));
      expect(next, isTrue);
      time.elapse(const Duration(minutes: 1));
      expect(lines, hasLength(1));
      expect(time.pendingTimers, isEmpty);
      expect(lines, [
        'Extension skystream:a did not stop 10 s after its cancel; '
            'its slot is released',
      ]);
    });
  });

  test('a late return after the grace frees no second slot', () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: one,
        cancelGrace: const Duration(seconds: 2),
      );
      final scope = CallScope();
      final late = Completer<void>();
      unawaited(
        s
            .run(
              call(
                ExtensionLane.js,
                CallPriority.onScreen,
                scope: scope,
                (_) => late.future,
              ),
            )
            .catchError((_) {}),
      );
      final gateB = Completer<void>();
      var startedB = 0;
      var startedC = 0;
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, (_) {
            startedB++;
            return gateB.future;
          }),
        ),
      );
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, (_) async {
            startedC++;
          }),
        ),
      );
      time.flushMicrotasks();
      scope.cancel();
      time.elapse(const Duration(seconds: 2));
      expect(startedB, 1);
      expect(s.stats.running(ExtensionLane.js), 1);
      late.complete();
      time.flushMicrotasks();
      expect(s.stats.running(ExtensionLane.js), 1);
      expect(startedC, 0);
      gateB.complete();
      time.flushMicrotasks();
      expect(startedC, 1);
      expect(s.stats.running(ExtensionLane.js), 0);
    });
  });

  test(
    'a call made with a cancelled scope ends cancelled without queueing',
    () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: one);
        final scope = CallScope()..cancel();
        var started = false;
        final o = track(
          s.run(
            call(ExtensionLane.js, CallPriority.onScreen, scope: scope, (
              _,
            ) async {
              started = true;
            }),
          ),
        );
        expect(s.stats.queued(ExtensionLane.js), 0);
        time.flushMicrotasks();
        expect(o.value, isA<ExtensionCancelled>());
        expect(started, isFalse);
        expect(s.stats.running(ExtensionLane.js), 0);
      });
    },
  );

  test('while paused no background call starts; running calls go on; resume '
      'starts them', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final hold = Completer<void>();
      var runningDone = false;
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.background, (_) async {
            await hold.future;
            runningDone = true;
          }),
        ),
      );
      time.flushMicrotasks();
      s.pause();
      var started = false;
      final o = track(
        s.run(
          call(ExtensionLane.http, CallPriority.background, (_) async {
            started = true;
          }),
        ),
      );
      time.elapse(const Duration(minutes: 1));
      expect(started, isFalse);
      expect(s.stats.queued(ExtensionLane.http), 1);
      hold.complete();
      time.flushMicrotasks();
      expect(runningDone, isTrue);
      expect(started, isFalse);
      s.resume();
      time.flushMicrotasks();
      expect(started, isTrue);
      expect(o.value, 'value');
    });
  });

  test('a queued background call freed by the end of a run still waits while '
      'paused', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final hold = Completer<void>();
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, (_) => hold.future),
        ),
      );
      var started = false;
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.background, (_) async {
            started = true;
          }),
        ),
      );
      s.pause();
      hold.complete();
      time.flushMicrotasks();
      expect(started, isFalse);
      s.resume();
      time.flushMicrotasks();
      expect(started, isTrue);
    });
  });

  test('a person\'s call starts while paused', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      s.pause();
      final started = <String>[];
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, (_) async {
            started.add('onScreen');
          }),
        ),
      );
      unawaited(
        s.run(
          call(ExtensionLane.http, CallPriority.sources, (_) async {
            started.add('sources');
          }),
        ),
      );
      unawaited(
        s.run(
          call(ExtensionLane.cloudstream, CallPriority.background, (_) async {
            started.add('background');
          }),
        ),
      );
      time.flushMicrotasks();
      expect(started, ['onScreen', 'sources']);
    });
  });

  test(
    'a call cancelled while it waits is skipped when the drain reaches it',
    () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: one);
        final hold = Completer<void>();
        unawaited(
          s.run(
            call(ExtensionLane.js, CallPriority.onScreen, (_) => hold.future),
          ),
        );
        final scopeB = CallScope();
        var startedB = false;
        var startedC = false;
        final b = track(
          s.run(
            call(ExtensionLane.js, CallPriority.onScreen, scope: scopeB, (
              _,
            ) async {
              startedB = true;
            }),
          ),
        );
        unawaited(
          s.run(
            call(ExtensionLane.js, CallPriority.onScreen, (_) async {
              startedC = true;
            }),
          ),
        );
        time.flushMicrotasks();
        hold.complete();
        scopeB.cancel();
        time.flushMicrotasks();
        expect(startedB, isFalse);
        expect(b.value, isA<ExtensionCancelled>());
        expect(startedC, isTrue);
      });
    },
  );

  test('cancelling a scope that holds 10,000 queued calls ends every one '
      'cancelled', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final caller = CallScope();
      unawaited(s.run(call(ExtensionLane.js, CallPriority.onScreen, never)));
      var started = 0;
      final outcomes = [
        for (var i = 0; i < 10000; i++)
          track(
            s.run(
              call(
                ExtensionLane.js,
                CallPriority.onScreen,
                scope: caller,
                (_) async => started++,
              ),
            ),
          ),
      ];
      expect(caller.debugChildCount, 10000);
      caller.cancel();
      time.flushMicrotasks();
      expect(started, 0);
      expect(outcomes.every((o) => o.value is ExtensionCancelled), isTrue);
      expect(s.stats.queued(ExtensionLane.js), 0);
      expect(caller.debugChildCount, 0);
    });
  });

  test('a timed-out run that ignores its cancel gives its slot back '
      'cancelGrace after the timeout, with one warning', () {
    fakeAsync((time) {
      final lines = <String>[];
      final s = LaneScheduler(
        limits: one,
        log: (line, {warning = false}) {
          if (warning) lines.add(line);
        },
      );
      final first = track(
        s.run(
          call(
            ExtensionLane.js,
            CallPriority.onScreen,
            timeout: const Duration(seconds: 2),
            never,
          ),
        ),
      );
      var next = false;
      unawaited(
        s.run(
          call(
            ExtensionLane.js,
            CallPriority.onScreen,
            (_) async => next = true,
          ),
        ),
      );
      time.elapse(const Duration(seconds: 2));
      expect(first.value, isA<ExtensionTimedOut>());
      time.elapse(const Duration(seconds: 9));
      expect(next, isFalse);
      expect(lines, isEmpty);
      time.elapse(const Duration(seconds: 1));
      expect(next, isTrue);
      expect(lines, hasLength(1));
      expect(lines.single, contains('skystream:a did not stop 10 s'));
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('a call cancelled by a sibling inside the same drain is skipped by '
      'that drain', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      unawaited(s.run(call(ExtensionLane.js, CallPriority.onScreen, never)));
      final scopeC = CallScope();
      var startedC = false;
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, (_) async {
            // Synchronous: runs inside the drain that resize starts.
            scopeC.cancel();
          }),
        ),
      );
      final c = track(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, scope: scopeC, (
            _,
          ) async {
            startedC = true;
          }),
        ),
      );
      time.flushMicrotasks();
      s.resize(const LaneLimits(js: 3, cloudstream: 1, http: 1));
      // No flush yet: only the drain's own check can have stopped C.
      expect(startedC, isFalse);
      expect(s.stats.queued(ExtensionLane.js), 0);
      time.flushMicrotasks();
      expect(startedC, isFalse);
      expect(c.value, isA<ExtensionCancelled>());
    });
  });

  test('a run sees its own scope, a child of the caller\'s', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final caller = CallScope();
      CallScope? seen;
      final hold = Completer<void>();
      unawaited(
        s
            .run(
              call(ExtensionLane.js, CallPriority.onScreen, scope: caller, (
                ctx,
              ) {
                seen = ctx.scope;
                return hold.future;
              }),
            )
            .catchError((_) {}),
      );
      time.flushMicrotasks();
      expect(seen, isNot(same(caller)));
      expect(caller.debugChildCount, 1);
      caller.cancel();
      expect(seen!.isCancelled, isTrue);
      hold.complete();
    });
  });

  test('1,000 calls run to the end under one caller scope leave it no '
      'children', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final caller = CallScope();
      for (var i = 0; i < 1000; i++) {
        unawaited(
          s.run(
            call(
              ExtensionLane.js,
              CallPriority.onScreen,
              scope: caller,
              (_) async => i,
            ),
          ),
        );
      }
      time.flushMicrotasks();
      expect(s.stats.running(ExtensionLane.js), 0);
      expect(caller.debugChildCount, 0);
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('a timed-out call leaves no child under the caller scope', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final caller = CallScope();
      unawaited(
        s
            .run(
              call(
                ExtensionLane.js,
                CallPriority.onScreen,
                scope: caller,
                timeout: const Duration(seconds: 1),
                never,
              ),
            )
            .catchError((_) {}),
      );
      time.elapse(const Duration(seconds: 2));
      expect(caller.debugChildCount, 0);
      time.elapse(const Duration(seconds: 10));
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('1,000 calls queued under one long-lived scope, run to the end, leave '
      'it no children', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final caller = CallScope();
      final hold = Completer<void>();
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, (_) => hold.future),
        ),
      );
      for (var i = 0; i < 1000; i++) {
        unawaited(
          s.run(
            call(
              ExtensionLane.js,
              CallPriority.onScreen,
              scope: caller,
              (_) async => i,
            ),
          ),
        );
      }
      expect(s.stats.queued(ExtensionLane.js), 1000);
      expect(caller.debugChildCount, 1000);
      hold.complete();
      time.flushMicrotasks();
      expect(s.stats.queued(ExtensionLane.js), 0);
      expect(caller.debugChildCount, 0);
      expect(time.pendingTimers, isEmpty);
    });
  });

  test(
    'close leaves a long-lived scope no child of the calls it cancelled',
    () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: one);
        final caller = CallScope();
        unawaited(s.run(call(ExtensionLane.js, CallPriority.onScreen, never)));
        for (var i = 0; i < 50; i++) {
          unawaited(
            s
                .run(
                  call(
                    ExtensionLane.js,
                    CallPriority.onScreen,
                    scope: caller,
                    (_) async => i,
                  ),
                )
                .catchError((_) => 0),
          );
        }
        expect(caller.debugChildCount, 50);
        unawaited(s.close());
        time.flushMicrotasks();
        expect(caller.debugChildCount, 0);
      });
    },
  );

  test('a caller\'s cancel reaches a queued call and a running one', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final caller = CallScope();
      final running = track(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, scope: caller, never),
        ),
      );
      final queued = track(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, scope: caller, never),
        ),
      );
      time.flushMicrotasks();
      caller.cancel();
      time.flushMicrotasks();
      expect(running.value, isA<ExtensionCancelled>());
      expect(queued.value, isA<ExtensionCancelled>());
      expect(s.stats.queued(ExtensionLane.js), 0);
      time.elapse(const Duration(seconds: 10));
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('a normal return leaves no timer behind', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final o = track(
        s.run(call(ExtensionLane.js, CallPriority.onScreen, (_) async => 1)),
      );
      time.flushMicrotasks();
      expect(o.value, 'value');
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('a run that stops within the grace logs nothing', () {
    fakeAsync((time) {
      final lines = <String>[];
      final s = LaneScheduler(
        limits: one,
        log: (line, {warning = false}) => lines.add(line),
      );
      final scope = CallScope();
      final hold = Completer<void>();
      unawaited(
        s
            .run(
              call(
                ExtensionLane.js,
                CallPriority.onScreen,
                scope: scope,
                (_) => hold.future,
              ),
            )
            .catchError((_) {}),
      );
      time.flushMicrotasks();
      scope.cancel();
      time.elapse(const Duration(seconds: 4));
      hold.complete();
      time.flushMicrotasks();
      // The grace timer is cancelled at once, not left to fire as a no-op.
      expect(time.pendingTimers, isEmpty);
      time.elapse(const Duration(minutes: 1));
      expect(lines, isEmpty);
    });
  });

  test('a log that throws still lets the slot go at the grace', () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: one,
        log: (line, {warning = false}) => throw StateError('log fails'),
      );
      final scope = CallScope();
      unawaited(
        s
            .run(
              call(
                ExtensionLane.js,
                CallPriority.onScreen,
                scope: scope,
                never,
              ),
            )
            .catchError((_) {}),
      );
      var next = false;
      unawaited(
        s.run(
          call(
            ExtensionLane.js,
            CallPriority.onScreen,
            (_) async => next = true,
          ),
        ),
      );
      time.flushMicrotasks();
      scope.cancel();
      time.elapse(const Duration(seconds: 10));
      time.flushMicrotasks();
      expect(next, isTrue);
    });
  });

  test('a call with a cancelled scope is not queued, even in a full lane', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      unawaited(s.run(call(ExtensionLane.js, CallPriority.onScreen, never)));
      time.flushMicrotasks();
      final scope = CallScope()..cancel();
      final o = track(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, scope: scope, never),
        ),
      );
      expect(s.stats.queued(ExtensionLane.js), 0);
      time.flushMicrotasks();
      expect(o.value, isA<ExtensionCancelled>());
    });
  });

  group('background slots in a lane of 2', () {
    const two = LaneLimits(js: 2, cloudstream: 1, http: 1);

    test('paused: a person\'s call starts, no background one does; resume '
        'starts exactly one', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        s.pause();
        final started = <String>[];
        for (final name in ['b1', 'b2']) {
          unawaited(
            s.run(
              call(ExtensionLane.js, CallPriority.background, (_) {
                started.add(name);
                return Completer<void>().future;
              }),
            ),
          );
        }
        unawaited(
          s.run(
            call(ExtensionLane.js, CallPriority.onScreen, (_) {
              started.add('person');
              return Completer<void>().future;
            }),
          ),
        );
        time.flushMicrotasks();
        expect(started, ['person']);
        s.resume();
        time.flushMicrotasks();
        expect(started, ['person', 'b1']);
        expect(s.stats.running(ExtensionLane.js), 2);
      });
    });

    test('resume starts exactly one background call when the lane is free', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        s.pause();
        final started = <String>[];
        for (final name in ['b1', 'b2']) {
          unawaited(
            s.run(
              call(ExtensionLane.js, CallPriority.background, (_) {
                started.add(name);
                return Completer<void>().future;
              }),
            ),
          );
        }
        time.flushMicrotasks();
        expect(started, isEmpty);
        s.resume();
        time.flushMicrotasks();
        expect(started, ['b1']);
      });
    });

    test('a cancelled background call keeps its background slot through its '
        'grace', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        final scope = CallScope();
        unawaited(
          s
              .run(
                call(
                  ExtensionLane.js,
                  CallPriority.background,
                  scope: scope,
                  never,
                ),
              )
              .catchError((_) {}),
        );
        var secondBackground = false;
        var person = false;
        unawaited(
          s.run(
            call(ExtensionLane.js, CallPriority.background, (_) async {
              secondBackground = true;
            }),
          ),
        );
        time.flushMicrotasks();
        scope.cancel();
        unawaited(
          s.run(
            call(ExtensionLane.js, CallPriority.onScreen, (_) async {
              person = true;
            }),
          ),
        );
        time.elapse(const Duration(seconds: 9));
        expect(person, isTrue);
        expect(secondBackground, isFalse);
        time.elapse(const Duration(seconds: 1));
        expect(secondBackground, isTrue);
      });
    });
  });

  test('the grace warning names a Stremio extension by host, not key', () {
    fakeAsync((time) {
      final lines = <String>[];
      final s = LaneScheduler(
        limits: one,
        log: (line, {warning = false}) => lines.add(line),
      );
      final scope = CallScope();
      unawaited(
        s
            .run(
              ExtensionCall<void>(
                extension: const ExtensionId(
                  ExtensionSystem.stremio,
                  'https://addon.invalid/realdebrid=KEY123/manifest.json',
                ),
                lane: ExtensionLane.http,
                priority: CallPriority.onScreen,
                timeout: const Duration(minutes: 5),
                scope: scope,
                run: never,
              ),
            )
            .catchError((_) {}),
      );
      time.flushMicrotasks();
      scope.cancel();
      time.elapse(const Duration(seconds: 10));
      expect(lines.single, contains('stremio:addon.invalid did not stop'));
      expect(lines.single, isNot(contains('KEY123')));
    });
  });

  test('a sub-second grace prints in milliseconds', () {
    fakeAsync((time) {
      final lines = <String>[];
      final s = LaneScheduler(
        limits: one,
        cancelGrace: const Duration(milliseconds: 500),
        log: (line, {warning = false}) => lines.add(line),
      );
      final scope = CallScope();
      unawaited(
        s
            .run(
              call(
                ExtensionLane.js,
                CallPriority.onScreen,
                scope: scope,
                never,
              ),
            )
            .catchError((_) {}),
      );
      time.flushMicrotasks();
      scope.cancel();
      time.elapse(const Duration(seconds: 1));
      expect(lines.single, contains('did not stop 500 ms after'));
    });
  });

  test('10,000 queued calls cancelled behind 10,000 others all end cancelled '
      'and the others run in order', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final hold = Completer<void>();
      unawaited(
        s.run(
          call(ExtensionLane.js, CallPriority.onScreen, (_) => hold.future),
        ),
      );
      final order = <int>[];
      final others = <Outcome>[];
      for (var i = 0; i < 10000; i++) {
        others.add(
          track(
            s.run(
              call(ExtensionLane.js, CallPriority.onScreen, (_) async {
                order.add(i);
              }),
            ),
          ),
        );
      }
      final scope = CallScope();
      final victims = [
        for (var i = 0; i < 10000; i++)
          track(
            s.run(
              call(
                ExtensionLane.js,
                CallPriority.onScreen,
                scope: scope,
                never,
              ),
            ),
          ),
      ];
      time.flushMicrotasks();
      scope.cancel();
      time.flushMicrotasks();
      expect(victims.every((o) => o.value is ExtensionCancelled), isTrue);
      expect(s.stats.queued(ExtensionLane.js), 10000);
      hold.complete();
      time.flushMicrotasks();
      expect(order, [for (var i = 0; i < 10000; i++) i]);
      expect(others.every((o) => o.value == 'value'), isTrue);
    });
  });

  group('a held timeout', () {
    /// A call of 40 s whose [CallContext] is given back, with how it ends.
    (CallContext, Outcome) started(LaneScheduler s, {CallScope? scope}) {
      late final CallContext seen;
      final o = track(
        s.run(
          call(
            ExtensionLane.http,
            CallPriority.onScreen,
            timeout: const Duration(seconds: 40),
            scope: scope,
            (ctx) {
              seen = ctx;
              return Completer<void>().future;
            },
          ),
        ),
      );
      return (seen, o);
    }

    /// That [o] ends as timed out after [left] more, and not before.
    void endsAfter(FakeAsync time, Outcome o, Duration left) {
      time.elapse(left - const Duration(milliseconds: 1));
      expect(o.done, isFalse);
      time.elapse(const Duration(milliseconds: 1));
      expect(o.value, isA<ExtensionTimedOut>());
    }

    test('stands still, and goes on with what was left', () {
      fakeAsync((time) {
        final (context, o) = started(LaneScheduler(limits: one));
        time.elapse(const Duration(seconds: 25));
        context.holdTimeout(held: true);
        time.elapse(const Duration(minutes: 4));
        expect(o.done, isFalse);
        expect(context.isCancelled, isFalse);
        context.holdTimeout(held: false);
        endsAfter(time, o, const Duration(seconds: 15));
        expect(
          (o.value! as ExtensionTimedOut).after,
          const Duration(seconds: 40),
        );
        expect(context.isCancelled, isTrue);
      });
    });

    test('leaves ten seconds at least, or the whole of a shorter one', () {
      fakeAsync((time) {
        final (context, o) = started(LaneScheduler(limits: one));
        time.elapse(const Duration(seconds: 39));
        context.holdTimeout(held: true);
        time.elapse(const Duration(minutes: 1));
        context.holdTimeout(held: false);
        endsAfter(time, o, const Duration(seconds: 10));

        late final CallContext short;
        final ended = track(
          LaneScheduler(limits: one).run(
            call(
              ExtensionLane.http,
              CallPriority.onScreen,
              timeout: const Duration(seconds: 4),
              (ctx) {
                short = ctx;
                return Completer<void>().future;
              },
            ),
          ),
        );
        time.elapse(const Duration(seconds: 3));
        short
          ..holdTimeout(held: true)
          ..holdTimeout(held: false);
        endsAfter(time, ended, const Duration(seconds: 4));
      });
    });

    test('a clock that was set takes none of those ten seconds, and gives no '
        'more than there was', () {
      for (final moved in [
        const Duration(days: 365),
        const Duration(days: -365),
      ]) {
        fakeAsync((time) {
          var now = DateTime(2026, 12, 25);
          withClock(Clock(() => now), () {
            final (context, o) = started(LaneScheduler(limits: one));
            time.elapse(const Duration(seconds: 5));
            now = now.add(moved);
            context.holdTimeout(held: true);
            time.elapse(const Duration(seconds: 60));
            context.holdTimeout(held: false);
            endsAfter(time, o, Duration(seconds: moved.isNegative ? 40 : 10));
          });
        });
      }
    });

    test('goes on once the last of several has let go, and one let go twice '
        'counts for no other', () {
      fakeAsync((time) {
        final (context, o) = started(LaneScheduler(limits: one));
        context
          ..holdTimeout(held: false)
          ..holdTimeout(held: true)
          ..holdTimeout(held: true)
          ..holdTimeout(held: false);
        time.elapse(const Duration(seconds: 60));
        expect(o.done, isFalse);
        context.holdTimeout(held: false);
        endsAfter(time, o, const Duration(seconds: 40));
      });
    });

    test('is held for five minutes in all, then goes on by itself', () {
      fakeAsync((time) {
        final (context, o) = started(LaneScheduler(limits: one));
        context.holdTimeout(held: true);
        time.elapse(const Duration(minutes: 3));
        context
          ..holdTimeout(held: false)
          ..holdTimeout(held: true);
        // Two minutes of the second hold are left, and then the 40 s run.
        endsAfter(time, o, const Duration(seconds: 160));
      });
    });

    test('is not held a third time once the five minutes are spent', () {
      fakeAsync((time) {
        final (context, o) = started(LaneScheduler(limits: one));
        context.holdTimeout(held: true);
        time.elapse(const Duration(minutes: 5, seconds: 10));
        context
          ..holdTimeout(held: false)
          ..holdTimeout(held: true);
        endsAfter(time, o, const Duration(seconds: 30));
      });
    });

    test('a cancel ends the call at once, and nothing is left running', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: one);
        final scope = CallScope();
        final (context, o) = started(s, scope: scope);
        context.holdTimeout(held: true);
        time.elapse(const Duration(seconds: 1));
        scope.cancel();
        time.flushMicrotasks();
        expect(o.value, isA<ExtensionCancelled>());
        context
          ..holdTimeout(held: false)
          ..holdTimeout(held: true);
        time.elapse(const Duration(seconds: 10));
        expect(s.stats.running(ExtensionLane.http), 0);
        expect(time.pendingTimers, isEmpty);
      });
    });

    test('a call that ended leaves no timer behind', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: one);
        final end = Completer<void>();
        late final CallContext context;
        final o = track(
          s.run(
            call(ExtensionLane.http, CallPriority.onScreen, (ctx) {
              context = ctx;
              return end.future;
            }),
          ),
        );
        context.holdTimeout(held: true);
        end.complete();
        time.flushMicrotasks();
        expect(o.value, 'value');
        context.holdTimeout(held: false);
        expect(time.pendingTimers, isEmpty);
      });
    });
  });
}
