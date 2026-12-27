import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

const a = ExtensionId(ExtensionSystem.skystream, 'a');
const b = ExtensionId(ExtensionSystem.skystream, 'b');
const c = ExtensionId(ExtensionSystem.skystream, 'c');
const wide = LaneLimits(js: 3, cloudstream: 1, http: 1);

ExtensionCall<String> call(
  ExtensionId id,
  Future<String> Function(CallContext) run, {
  CallScope? scope,
  ExtensionLane lane = ExtensionLane.js,
}) => ExtensionCall<String>(
  extension: id,
  lane: lane,
  priority: CallPriority.onScreen,
  timeout: const Duration(minutes: 5),
  scope: scope ?? CallScope(),
  run: run,
);

String show(CallResult<String> r) => switch (r) {
  CallValue(:final value) => value,
  CallError(:final extension) => 'error ${extension.id}',
};

Future<String> after(int seconds, String v) =>
    Future.delayed(Duration(seconds: seconds), () => v);

void main() {
  test('results arrive in the order the calls end, failures included', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      final got = <String>[];
      var closed = false;
      s
          .runAll([
            call(b, (_) => after(3, 'b')),
            call(a, (_) => after(1, 'a')),
            call(
              c,
              (_) => Future.delayed(
                const Duration(seconds: 2),
                () => throw StateError('x'),
              ),
            ),
          ])
          .listen((r) => got.add(show(r)), onDone: () => closed = true);
      time.elapse(const Duration(seconds: 3));
      expect(got, ['a', 'error c', 'b']);
      expect(closed, isTrue);
    });
  });

  test('a cancelled call is not emitted, and the stream still closes', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      final scope = CallScope();
      final got = <String>[];
      var closed = false;
      s
          .runAll([
            call(a, (_) => after(5, 'a'), scope: scope),
            call(b, (_) => after(2, 'b')),
          ])
          .listen((r) => got.add(show(r)), onDone: () => closed = true);
      time.elapse(const Duration(seconds: 1));
      scope.cancel();
      time.elapse(const Duration(seconds: 10));
      expect(got, ['b']);
      expect(closed, isTrue);
    });
  });

  test('cancelling the subscription cancels the calls it has not seen end', () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: const LaneLimits(js: 1, cloudstream: 1, http: 1),
      );
      final seen = <String, CallContext>{};
      final got = <String>[];
      final sub = s
          .runAll([
            call(a, (ctx) {
              seen['a'] = ctx;
              return after(1, 'a');
            }),
            call(b, (ctx) {
              seen['b'] = ctx;
              return after(100, 'b');
            }),
            call(c, (ctx) {
              seen['c'] = ctx;
              return after(100, 'c');
            }),
          ])
          .listen((r) => got.add(show(r)));
      time.elapse(const Duration(seconds: 2));
      expect(got, ['a']);
      expect(seen.keys, containsAll(['a', 'b']));
      sub.cancel();
      time.flushMicrotasks();
      expect(seen['a']!.isCancelled, isFalse);
      expect(seen['b']!.isCancelled, isTrue);
      // c was queued behind b and never started.
      expect(seen.containsKey('c'), isFalse);
      time.elapse(const Duration(minutes: 1));
      expect(got, ['a']);
      expect(seen.containsKey('c'), isFalse);
    });
  });

  test('an empty list closes at once', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      var closed = false;
      s.runAll<String>([]).listen(null, onDone: () => closed = true);
      time.flushMicrotasks();
      expect(closed, isTrue);
    });
  });

  test("the stream's cancel leaves the caller scopes uncancelled", () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      final s1 = CallScope();
      final s2 = CallScope();
      final sub = s
          .runAll([
            call(a, (_) => after(100, 'a'), scope: s1),
            call(b, (_) => after(100, 'b'), scope: s2),
          ])
          .listen((_) {});
      time.elapse(const Duration(seconds: 1));
      sub.cancel();
      time.elapse(const Duration(seconds: 1));
      expect(s1.isCancelled, isFalse);
      expect(s2.isCancelled, isFalse);
    });
  });

  test('after the stream closes no call scope is left on a caller scope', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      final long = CallScope();
      var closed = false;
      s
          .runAll([
            call(a, (_) => after(1, 'a'), scope: long),
            call(
              b,
              (_) => Future.delayed(
                const Duration(seconds: 2),
                () => throw StateError('x'),
              ),
              scope: long,
            ),
          ])
          .listen((_) {}, onDone: () => closed = true);
      time.elapse(const Duration(seconds: 3));
      expect(closed, isTrue);
      expect(long.debugChildCount, 0);
    });
  });

  test(
    'a pre-cancelled caller scope drops that call; the rest are emitted',
    () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: wide);
        final dead = CallScope()..cancel();
        final got = <String>[];
        var closed = false;
        s
            .runAll([
              call(a, (_) => after(1, 'a'), scope: dead),
              call(b, (_) => after(2, 'b')),
            ])
            .listen((r) => got.add(show(r)), onDone: () => closed = true);
        time.elapse(const Duration(seconds: 3));
        expect(got, ['b']);
        expect(closed, isTrue);
      });
    },
  );

  test('close() mid-stream drops queued calls and emits running ones', () {
    fakeAsync((time) {
      final s = LaneScheduler(
        limits: const LaneLimits(js: 1, cloudstream: 1, http: 1),
      );
      final got = <String>[];
      var closed = false;
      s
          .runAll([
            call(a, (_) => after(2, 'a')),
            call(b, (_) => after(2, 'b')),
          ])
          .listen((r) => got.add(show(r)), onDone: () => closed = true);
      time.elapse(const Duration(seconds: 1));
      s.close();
      time.elapse(const Duration(seconds: 5));
      expect(got, ['a']);
      expect(closed, isTrue);
    });
  });

  test(
    'a closed scheduler closes the stream with no results and no errors',
    () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: wide);
        s.close();
        final errors = <Object>[];
        var values = 0;
        var closed = false;
        s
            .runAll([
              for (var i = 0; i < 60; i++) call(a, (_) => after(1, 'a')),
            ])
            .listen(
              (_) => values++,
              onError: errors.add,
              onDone: () => closed = true,
            );
        time.flushMicrotasks();
        expect(errors, isEmpty);
        expect(values, 0);
        expect(closed, isTrue);
      });
    },
  );

  test('a scheduler closed while runAll submits refuses the rest as '
      'cancelled', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      final errors = <Object>[];
      final got = <String>[];
      var closed = false;
      s
          .runAll([
            call(a, (_) {
              s.close();
              return Future.value('first');
            }),
            for (var i = 0; i < 59; i++) call(a, (_) => after(1, 'later')),
          ])
          .listen(
            (r) => got.add(show(r)),
            onError: errors.add,
            onDone: () => closed = true,
          );
      time.elapse(const Duration(seconds: 2));
      expect(errors, isEmpty);
      expect(got, ['first']);
      expect(closed, isTrue);
    });
  });

  test(
    'a paused subscription gets buffered results and the close on resume',
    () {
      fakeAsync((time) {
        final s = LaneScheduler(limits: wide);
        final got = <String>[];
        var closed = false;
        final sub = s
            .runAll([
              call(a, (_) => after(1, 'a')),
              call(b, (_) => after(2, 'b')),
            ])
            .listen((r) => got.add(show(r)), onDone: () => closed = true);
        sub.pause();
        time.elapse(const Duration(seconds: 3));
        expect(got, isEmpty);
        expect(closed, isFalse);
        sub.resume();
        time.flushMicrotasks();
        expect(got, ['a', 'b']);
        expect(closed, isTrue);
      });
    },
  );

  test('cancelling while paused cancels the unfinished calls', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      final seen = <String, CallContext>{};
      final sub = s
          .runAll([
            call(a, (ctx) {
              seen['a'] = ctx;
              return after(1, 'a');
            }),
            call(b, (ctx) {
              seen['b'] = ctx;
              return after(100, 'b');
            }),
          ])
          .listen((_) {});
      time.elapse(const Duration(seconds: 2));
      sub.pause();
      sub.cancel();
      time.flushMicrotasks();
      expect(seen['a']!.isCancelled, isFalse);
      expect(seen['b']!.isCancelled, isTrue);
    });
  });

  test('a late completion after a cancel adds nothing and raises nothing', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      final got = <String>[];
      final errors = <Object>[];
      final sub = s
          .runAll([
            call(a, (_) => after(5, 'a')),
            call(
              b,
              (_) => Future.delayed(
                const Duration(seconds: 6),
                () => throw StateError('late'),
              ),
            ),
          ])
          .listen((r) => got.add(show(r)), onError: errors.add);
      time.elapse(const Duration(seconds: 1));
      sub.cancel();
      time.elapse(const Duration(seconds: 20));
      expect(got, isEmpty);
      expect(errors, isEmpty);
    });
  });

  test('a timed-out call is a CallError with ExtensionTimedOut', () {
    fakeAsync((time) {
      final s = LaneScheduler(limits: wide);
      final got = <CallResult<String>>[];
      s
          .runAll([
            ExtensionCall<String>(
              extension: a,
              lane: ExtensionLane.js,
              priority: CallPriority.onScreen,
              timeout: const Duration(seconds: 2),
              scope: CallScope(),
              run: (_) => Completer<String>().future,
            ),
          ])
          .listen(got.add);
      time.elapse(const Duration(seconds: 3));
      expect(got, hasLength(1));
      expect((got.single as CallError).failure, isA<ExtensionTimedOut>());
    });
  });
}
