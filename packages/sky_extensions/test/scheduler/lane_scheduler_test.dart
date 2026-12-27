import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

const a = ExtensionId(ExtensionSystem.skystream, 'a');

ExtensionCall<T> call<T>(
  ExtensionId extension,
  ExtensionLane lane,
  CallPriority priority,
  Future<T> Function(CallContext) run, {
  Duration timeout = const Duration(minutes: 5),
  CallScope? scope,
  Object? key,
}) => ExtensionCall<T>(
  extension: extension,
  lane: lane,
  priority: priority,
  timeout: timeout,
  scope: scope ?? CallScope(),
  run: run,
  exclusiveKey: key,
);

Completer<void> gate() => Completer<void>();

Future<int> throwsFromRun(CallContext _) async {
  throw StateError('x');
}

class _BadToString {
  @override
  String toString() => throw StateError('toString fails');
}

const one = LaneLimits(js: 1, cloudstream: 1, http: 1);

void main() {
  test('a lane runs at most its limit at once, and the next starts when one '
      'ends', () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: const LaneLimits(js: 2, cloudstream: 1, http: 4),
      );
      final gates = [for (var i = 0; i < 3; i++) gate()];
      final started = <int>[];
      for (var i = 0; i < 3; i++) {
        unawaited(
          s.run(
            call(a, ExtensionLane.js, CallPriority.onScreen, (_) async {
              started.add(i);
              await gates[i].future;
            }),
          ),
        );
      }
      time.flushMicrotasks();
      expect(started, [0, 1]);
      expect(s.stats.running(ExtensionLane.js), 2);
      expect(s.stats.queued(ExtensionLane.js), 1);
      gates[0].complete();
      time.flushMicrotasks();
      expect(started, [0, 1, 2]);
    });
  });

  test('lanes do not share slots', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final never = gate();
      unawaited(
        s.run(
          call(a, ExtensionLane.js, CallPriority.onScreen, (_) => never.future),
        ),
      );
      var started = false;
      unawaited(
        s.run(
          call(a, ExtensionLane.cloudstream, CallPriority.onScreen, (_) async {
            started = true;
          }),
        ),
      );
      time.flushMicrotasks();
      expect(started, isTrue);
    });
  });

  test('pending calls start by priority, then by arrival', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final first = gate();
      final order = <String>[];
      unawaited(
        s.run(
          call(a, ExtensionLane.js, CallPriority.onScreen, (_) => first.future),
        ),
      );
      for (final (name, p) in [
        ('bg1', CallPriority.background),
        ('src1', CallPriority.sources),
        ('on1', CallPriority.onScreen),
        ('src2', CallPriority.sources),
        ('on2', CallPriority.onScreen),
      ]) {
        unawaited(
          s.run(call(a, ExtensionLane.js, p, (_) async => order.add(name))),
        );
      }
      first.complete();
      time.flushMicrotasks();
      expect(order, ['on1', 'on2', 'src1', 'src2', 'bg1']);
    });
  });

  test(
    'background calls keep one slot free in a lane above 1 (Ruling 2B-1)',
    () {
      fakeAsync((time) {
        final s = LaneScheduler(
          limits: const LaneLimits(js: 2, cloudstream: 1, http: 1),
        );
        final never = gate();
        var started = 0;
        for (var i = 0; i < 3; i++) {
          unawaited(
            s.run(
              call(a, ExtensionLane.js, CallPriority.background, (_) {
                started++;
                return never.future;
              }),
            ),
          );
        }
        time.flushMicrotasks();
        expect(started, 1, reason: 'one of two slots, at most');
        var person = false;
        unawaited(
          s.run(
            call(a, ExtensionLane.js, CallPriority.onScreen, (_) async {
              person = true;
            }),
          ),
        );
        time.flushMicrotasks();
        expect(person, isTrue);
      });
    },
  );

  test('in a lane of 1, background takes the slot when nothing else waits', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      var started = 0;
      final never = gate();
      unawaited(
        s.run(
          call(a, ExtensionLane.cloudstream, CallPriority.background, (_) {
            started++;
            return never.future;
          }),
        ),
      );
      time.flushMicrotasks();
      expect(started, 1);
      expect(s.stats.running(ExtensionLane.cloudstream), 1);
    });
  });

  test('a value comes back as the run gave it; a run that throws ends '
      'ExtensionFailed', () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: const LaneLimits(js: 2, cloudstream: 1, http: 1),
      );
      int? value;
      Object? error;
      unawaited(
        s
            .run(
              call(a, ExtensionLane.js, CallPriority.onScreen, (_) async => 42),
            )
            .then((v) => value = v),
      );
      unawaited(
        s
            .run(
              call<int>(
                a,
                ExtensionLane.js,
                CallPriority.onScreen,
                (_) async => throw StateError('x'),
              ),
            )
            .then<void>((_) {}, onError: (Object e) => error = e),
      );
      time.flushMicrotasks();
      expect(value, 42);
      expect(error, isA<ExtensionFailed>());
      expect((error! as ExtensionFailed).extension, a);
      expect((error! as ExtensionFailed).message, contains('x'));
    });
  });

  test(
    'a synchronous throw from run ends ExtensionFailed and frees the slot',
    () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: one);
        Object? error;
        unawaited(
          s
              .run(
                call<int>(
                  a,
                  ExtensionLane.js,
                  CallPriority.onScreen,
                  (_) => throw StateError('sync'),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => error = e),
        );
        time.flushMicrotasks();
        expect(error, isA<ExtensionFailed>());
        expect(s.stats.running(ExtensionLane.js), 0);
      });
    },
  );

  test('a run that throws an ExtensionFailure ends with that failure, '
      'unchanged', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      const failure = ExtensionTimedOut(a, Duration(seconds: 3));
      Object? error;
      unawaited(
        s
            .run(
              call<int>(
                a,
                ExtensionLane.js,
                CallPriority.onScreen,
                (_) async => throw failure,
              ),
            )
            .then<void>((_) {}, onError: (Object e) => error = e),
      );
      time.flushMicrotasks();
      expect(error, same(failure));
    });
  });

  test('after close, queued calls end cancelled and a new call is refused as cancelled', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final never = gate();
      unawaited(
        s.run(
          call(a, ExtensionLane.js, CallPriority.onScreen, (_) => never.future),
        ),
      );
      Object? queuedError;
      unawaited(
        s
            .run(
              call(a, ExtensionLane.js, CallPriority.onScreen, (_) async => 1),
            )
            .then<void>((_) {}, onError: (Object e) => queuedError = e),
      );
      time.flushMicrotasks();
      unawaited(s.close());
      time.flushMicrotasks();
      expect(queuedError, isA<ExtensionCancelled>());
      Object? refused;
      unawaited(
        s
            .run(
              call(a, ExtensionLane.js, CallPriority.onScreen, (_) async => 1),
            )
            .then<void>((_) {}, onError: (Object e) => refused = e),
      );
      time.flushMicrotasks();
      expect(refused, isA<ExtensionCancelled>());
    });
  });

  test('resize: a raised limit starts queued calls at once; a lowered one '
      'stops none', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final gates = [for (var i = 0; i < 4; i++) gate()];
      var started = 0;
      for (var i = 0; i < 3; i++) {
        unawaited(
          s.run(
            call(a, ExtensionLane.js, CallPriority.onScreen, (_) {
              started++;
              return gates[i].future;
            }),
          ),
        );
      }
      time.flushMicrotasks();
      expect(started, 1);
      s.resize(const LaneLimits(js: 3, cloudstream: 1, http: 1));
      time.flushMicrotasks();
      expect(started, 3);
      expect(s.stats.running(ExtensionLane.js), 3);

      s.resize(one);
      unawaited(
        s.run(
          call(a, ExtensionLane.js, CallPriority.onScreen, (_) {
            started++;
            return gates[3].future;
          }),
        ),
      );
      time.flushMicrotasks();
      expect(s.stats.running(ExtensionLane.js), 3, reason: 'none stopped');
      expect(started, 3);
      gates[0].complete();
      time.flushMicrotasks();
      expect(started, 3, reason: '2 running, limit 1');
      gates[1].complete();
      time.flushMicrotasks();
      expect(started, 3, reason: '1 running, limit 1');
      gates[2].complete();
      time.flushMicrotasks();
      expect(started, 4);
    });
  });

  test('stats report running and queued per lane, and the limits', () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: const LaneLimits(js: 1, cloudstream: 2, http: 1),
      );
      final never = gate();
      for (var i = 0; i < 3; i++) {
        unawaited(
          s.run(
            call(
              a,
              ExtensionLane.js,
              CallPriority.onScreen,
              (_) => never.future,
            ),
          ),
        );
      }
      unawaited(
        s.run(
          call(
            a,
            ExtensionLane.http,
            CallPriority.sources,
            (_) => never.future,
          ),
        ),
      );
      time.flushMicrotasks();
      expect(s.stats.running(ExtensionLane.js), 1);
      expect(s.stats.queued(ExtensionLane.js), 2);
      expect(s.stats.running(ExtensionLane.http), 1);
      expect(s.stats.queued(ExtensionLane.cloudstream), 0);
      const next = LaneLimits(js: 2, cloudstream: 3, http: 4);
      s.resize(next);
      expect(s.stats.limits, next);
      time.flushMicrotasks();
      expect(s.stats.running(ExtensionLane.js), 2);
      expect(s.stats.queued(ExtensionLane.js), 1);
    });
  });

  test('a run that throws an object whose toString throws still ends '
      'ExtensionFailed and frees the slot', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      Object? error;
      var next = false;
      unawaited(
        s
            .run(
              call<int>(
                a,
                ExtensionLane.js,
                CallPriority.onScreen,
                (_) async => throw _BadToString(),
              ),
            )
            .then<void>((_) {}, onError: (Object e) => error = e),
      );
      unawaited(
        s.run(
          call(a, ExtensionLane.js, CallPriority.onScreen, (_) async {
            next = true;
          }),
        ),
      );
      time.flushMicrotasks();
      expect(error, isA<ExtensionFailed>());
      expect(next, isTrue);
    });
  });

  test('a run that lowers the limit in its synchronous part is honoured by '
      'the same drain', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: one);
      final never = gate();
      unawaited(
        s.run(
          call(a, ExtensionLane.js, CallPriority.onScreen, (_) => never.future),
        ),
      );
      var started = 0;
      for (var i = 0; i < 4; i++) {
        unawaited(
          s.run(
            call(a, ExtensionLane.js, CallPriority.onScreen, (_) {
              started++;
              s.resize(const LaneLimits(js: 2, cloudstream: 1, http: 1));
              return never.future;
            }),
          ),
        );
      }
      time.flushMicrotasks();
      expect(started, 0);
      // Raise to 4: the drain starts one queued call, whose synchronous part
      // lowers the limit to 2 (the blocker holds the other slot).
      s.resize(const LaneLimits(js: 4, cloudstream: 1, http: 1));
      time.flushMicrotasks();
      expect(started, 1, reason: 'the lowered limit is read inside the loop');
      expect(s.stats.running(ExtensionLane.js), 2);
      expect(s.stats.queued(ExtensionLane.js), 3);
    });
  });

  test('runs that complete at once do not recurse once per queued call', () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: const LaneLimits(js: 1, cloudstream: 1, http: 1),
      );
      var done = 0;
      for (var i = 0; i < 10000; i++) {
        unawaited(
          s
              .run(
                call(
                  a,
                  ExtensionLane.js,
                  CallPriority.onScreen,
                  (_) => SynchronousFuture<int>(i),
                ),
              )
              .then((_) => done++),
        );
      }
      time.flushMicrotasks();
      expect(done, 10000);
      expect(s.stats.running(ExtensionLane.js), 0);
    });
  });

  test("the caller gets the run's own stack trace", () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: const LaneLimits(js: 1, cloudstream: 1, http: 1),
      );
      StackTrace? stack;
      unawaited(
        s
            .run(
              call(a, ExtensionLane.js, CallPriority.onScreen, throwsFromRun),
            )
            .then<void>(
              (_) {},
              onError: (Object e, StackTrace st) => stack = st,
            ),
      );
      time.flushMicrotasks();
      expect(stack, isNotNull);
      expect(stack.toString(), contains('throwsFromRun'));
    });
  });

  group('background slots (Ruling 2B-1)', () {
    test('in a lane of 4, four background calls: three start, one waits', () {
      fakeAsync((time) {
        final s = LaneScheduler(
          limits: const LaneLimits(js: 4, cloudstream: 1, http: 1),
        );
        var started = 0;
        final never = gate();
        for (var i = 0; i < 4; i++) {
          unawaited(
            s.run(
              call(a, ExtensionLane.js, CallPriority.background, (_) {
                started++;
                return never.future;
              }),
            ),
          );
        }
        time.flushMicrotasks();
        expect(started, 3);
        expect(s.stats.queued(ExtensionLane.js), 1);
      });
    });

    test('with two person calls running in a lane of 4, two background calls '
        'still start', () {
      fakeAsync((time) {
        final s = LaneScheduler(
          limits: const LaneLimits(js: 4, cloudstream: 1, http: 1),
        );
        final never = gate();
        for (var i = 0; i < 2; i++) {
          unawaited(
            s.run(
              call(
                a,
                ExtensionLane.js,
                CallPriority.onScreen,
                (_) => never.future,
              ),
            ),
          );
        }
        var started = 0;
        for (var i = 0; i < 2; i++) {
          unawaited(
            s.run(
              call(a, ExtensionLane.js, CallPriority.background, (_) {
                started++;
                return never.future;
              }),
            ),
          );
        }
        time.flushMicrotasks();
        expect(started, 2);
        expect(s.stats.running(ExtensionLane.js), 4);
      });
    });

    test(
      'a resize from 2 to 4 with background calls queued starts two more',
      () {
        fakeAsync((time) {
          final s = LaneScheduler(
            limits: const LaneLimits(js: 2, cloudstream: 1, http: 1),
          );
          final never = gate();
          var started = 0;
          for (var i = 0; i < 5; i++) {
            unawaited(
              s.run(
                call(a, ExtensionLane.js, CallPriority.background, (_) {
                  started++;
                  return never.future;
                }),
              ),
            );
          }
          time.flushMicrotasks();
          expect(started, 1);
          s.resize(const LaneLimits(js: 4, cloudstream: 1, http: 1));
          time.flushMicrotasks();
          expect(started, 3);
        });
      },
    );

    test('a call that ends after close gives its slot back and starts '
        'nothing', () {
      fakeAsync((time) {
        final s = LaneScheduler(
          limits: const LaneLimits(js: 1, cloudstream: 1, http: 1),
        );
        final hold = gate();
        var started = 0;
        unawaited(
          s.run(
            call(a, ExtensionLane.js, CallPriority.onScreen, (_) {
              started++;
              return hold.future;
            }),
          ),
        );
        unawaited(
          s
              .run(
                call(a, ExtensionLane.js, CallPriority.onScreen, (_) async {
                  started++;
                }),
              )
              .then<void>((_) {}, onError: (Object _) {}),
        );
        time.flushMicrotasks();
        unawaited(s.close());
        hold.complete();
        time.flushMicrotasks();
        expect(started, 1);
        expect(s.stats.running(ExtensionLane.js), 0);
        expect(s.stats.queued(ExtensionLane.js), 0);
      });
    });
  });

  group('exclusive keys (Ruling 2D-34)', () {
    const two = LaneLimits(js: 2, cloudstream: 1, http: 1);
    const js = ExtensionLane.js;
    const onScreen = CallPriority.onScreen;
    const background = CallPriority.background;

    test('two calls with one key never overlap', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        final first = gate();
        final started = <int>[];
        unawaited(
          s.run(
            call(a, js, onScreen, key: 'k', (_) {
              started.add(1);
              return first.future;
            }),
          ),
        );
        unawaited(
          s.run(call(a, js, onScreen, key: 'k', (_) async => started.add(2))),
        );
        time.flushMicrotasks();
        expect(started, [1], reason: 'it waits for its key, with a slot free');
        expect(s.stats.running(js), 1);
        expect(s.stats.queued(js), 1);
        first.complete();
        time.flushMicrotasks();
        expect(started, [1, 2]);
      });
    });

    test('a call whose key is busy holds back no call with a free key, even '
        'one of lower priority', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        final hold = gate();
        final started = <String>[];
        unawaited(
          s.run(
            call(a, js, onScreen, key: 'k', (_) {
              started.add('k1');
              return hold.future;
            }),
          ),
        );
        unawaited(
          s.run(
            call(a, js, onScreen, key: 'k', (_) async => started.add('k2')),
          ),
        );
        unawaited(
          s.run(
            call(a, js, background, key: 'j', (_) async => started.add('j')),
          ),
        );
        time.flushMicrotasks();
        expect(started, ['k1', 'j']);
        hold.complete();
        time.flushMicrotasks();
        expect(started, ['k1', 'j', 'k2']);
      });
    });

    test("among a busy key's waiting calls, the more urgent starts first when "
        'the key frees', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        final hold = gate();
        final started = <String>[];
        unawaited(
          s.run(
            call(a, js, background, key: 'k', (_) {
              started.add('first');
              return hold.future;
            }),
          ),
        );
        unawaited(
          s.run(
            call(
              a,
              js,
              background,
              key: 'k',
              (_) async => started.add('background'),
            ),
          ),
        );
        unawaited(
          s.run(
            call(
              a,
              js,
              onScreen,
              key: 'k',
              (_) async => started.add('onScreen'),
            ),
          ),
        );
        time.flushMicrotasks();
        expect(started, ['first']);
        hold.complete();
        time.flushMicrotasks();
        expect(started, ['first', 'onScreen', 'background']);
      });
    });

    test('a call waiting for its key holds no slot', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        final hold = gate();
        unawaited(s.run(call(a, js, onScreen, key: 'k', (_) => hold.future)));
        for (var i = 0; i < 3; i++) {
          unawaited(s.run(call(a, js, onScreen, key: 'k', (_) async {})));
        }
        time.flushMicrotasks();
        expect(s.stats.running(js), 1);
        expect(s.stats.queued(js), 3);
        var free = false;
        unawaited(s.run(call(a, js, onScreen, (_) async => free = true)));
        time.flushMicrotasks();
        expect(free, isTrue, reason: 'the waiting calls held the free slot');
        hold.complete();
        time.flushMicrotasks();
        expect(s.stats.queued(js), 0);
      });
    });

    test("a paused scheduler still starts a person's call whose key frees", () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        final hold = gate();
        unawaited(s.run(call(a, js, onScreen, key: 'k', (_) => hold.future)));
        var next = false;
        unawaited(
          s.run(call(a, js, onScreen, key: 'k', (_) async => next = true)),
        );
        s.pause();
        time.flushMicrotasks();
        expect(next, isFalse);
        hold.complete();
        time.flushMicrotasks();
        expect(next, isTrue);
      });
    });

    test('a key is one across lanes, and its end wakes the other lane', () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: two);
        final hold = gate();
        unawaited(s.run(call(a, js, onScreen, key: 'k', (_) => hold.future)));
        var other = false;
        unawaited(
          s.run(
            call(
              a,
              ExtensionLane.cloudstream,
              onScreen,
              key: 'k',
              (_) async => other = true,
            ),
          ),
        );
        time.flushMicrotasks();
        expect(other, isFalse);
        hold.complete();
        time.flushMicrotasks();
        expect(other, isTrue);
      });
    });

    group('a key is free again once its call ends:', () {
      /// The first call of key `k` ends as [end] says; the second must start.
      void endsBy(
        String how,
        void Function(FakeAsync time, Completer<void> hold, CallScope scope)
        end, {
        Duration timeout = const Duration(minutes: 5),
      }) {
        test(how, () {
          fakeAsync((time) {
            final s = LaneScheduler(limits: two);
            final hold = gate();
            final scope = CallScope();
            unawaited(
              s
                  .run(
                    call(
                      a,
                      js,
                      onScreen,
                      key: 'k',
                      scope: scope,
                      timeout: timeout,
                      (context) {
                        // A run that stops on its cancel.
                        unawaited(
                          context.whenCancelled.then((_) {
                            if (!hold.isCompleted) hold.complete();
                          }),
                        );
                        return hold.future;
                      },
                    ),
                  )
                  .then<void>((_) {}, onError: (Object _) {}),
            );
            var next = false;
            unawaited(
              s.run(call(a, js, onScreen, key: 'k', (_) async => next = true)),
            );
            time.flushMicrotasks();
            expect(next, isFalse);
            end(time, hold, scope);
            time.flushMicrotasks();
            expect(next, isTrue);
          });
        });
      }

      endsBy('an answer', (time, hold, scope) => hold.complete());
      endsBy(
        'a failure',
        (time, hold, scope) => hold.completeError(StateError('x')),
      );
      endsBy(
        'a timeout',
        timeout: const Duration(seconds: 5),
        (time, hold, scope) => time.elapse(const Duration(seconds: 5)),
      );
      endsBy('a cancel', (time, hold, scope) => scope.cancel());

      test('a run that ignores its cancel, once the grace has passed', () {
        fakeAsync((time) {
          final s = LaneScheduler(limits: two);
          final scope = CallScope();
          unawaited(
            s
                .run(
                  call(
                    a,
                    js,
                    onScreen,
                    key: 'k',
                    scope: scope,
                    (_) => Completer<void>().future,
                  ),
                )
                .then<void>((_) {}, onError: (Object _) {}),
          );
          var next = false;
          unawaited(
            s.run(call(a, js, onScreen, key: 'k', (_) async => next = true)),
          );
          time.flushMicrotasks();
          scope.cancel();
          time.flushMicrotasks();
          expect(next, isFalse, reason: 'its run still holds the key');
          time.elapse(const Duration(seconds: 10));
          time.flushMicrotasks();
          expect(next, isTrue);
        });
      });
    });
  });
}
