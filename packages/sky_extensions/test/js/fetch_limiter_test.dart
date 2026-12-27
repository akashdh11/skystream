// A slot's fetches in flight (Ruling 2E-82): at most 8 at once and 4 to one
// host, the waiters in arrival order with the first whose host has room
// going first, a cancelled waiter out at once, and the slot's close failing
// every waiter, both as ExtensionCancelled.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/bridge/fetch_limiter.dart';

void main() {
  test('the limits: 8 of a slot\'s fetches in flight, 4 to one host', () {
    expect(kSlotFetchesInFlight, 8);
    expect(kHostFetchesInFlight, 4);
    final limiter = FetchLimiter(_owner);
    expect(limiter.maxInFlight, 8);
    expect(limiter.maxPerHost, 4);
  });

  test('500 fetches to 500 hosts: at most 8 in flight at once, and every '
      'one runs', () async {
    final limiter = FetchLimiter(_owner);
    final fetches = _Fetches();
    final all = [
      for (var i = 0; i < 500; i++)
        limiter.run('h$i.test', CallScope(), fetches.next),
    ];
    await pumpEventQueue();
    expect(fetches.running, 8);
    expect(limiter.debugWaiting, 492);
    while (fetches.open.isNotEmpty) {
      fetches.finishFirst();
      await pumpEventQueue();
    }
    await Future.wait(all);
    expect(fetches.started, 500);
    expect(fetches.mostAtOnce, 8);
    expect(limiter.debugInFlight, 0);
  });

  test('20 fetches to one host: at most 4 at once', () async {
    final limiter = FetchLimiter(_owner);
    final fetches = _Fetches();
    final all = [
      for (var i = 0; i < 20; i++)
        limiter.run('one.test', CallScope(), fetches.next),
    ];
    await pumpEventQueue();
    expect(fetches.running, 4);
    while (fetches.open.isNotEmpty) {
      fetches.finishFirst();
      await pumpEventQueue();
    }
    await Future.wait(all);
    expect(fetches.started, 20);
    expect(fetches.mostAtOnce, 4);
  });

  test('waiters go in arrival order, and one whose host has room overtakes '
      "a full host's", () async {
    final limiter = FetchLimiter(_owner);
    final fetches = _Fetches();
    final order = <String>[];
    Future<void> fetch(String host, String name) =>
        limiter.run(host, CallScope(), () {
          order.add(name);
          return fetches.next(name);
        });
    // Four to a, four to b: the slot is full, and so is a.
    for (var i = 0; i < 4; i++) {
      unawaited(fetch('a', 'a$i'));
      unawaited(fetch('b', 'b$i'));
    }
    await pumpEventQueue();
    order.clear();
    // Then, in order: a, c, a, d.
    unawaited(fetch('a', 'w1'));
    unawaited(fetch('c', 'w2'));
    unawaited(fetch('a', 'w3'));
    unawaited(fetch('d', 'w4'));
    await pumpEventQueue();
    expect(order, isEmpty);
    // A place of b's: w1's host is full, so w2 goes first.
    fetches.finishWhere('b0');
    await pumpEventQueue();
    expect(order, ['w2']);
    fetches.finishWhere('b1');
    await pumpEventQueue();
    expect(order, ['w2', 'w4'], reason: 'w3 is held back by a, as w1 is');
    // A place of a's: the first waiter for a goes, then the next.
    fetches.finishWhere('a0');
    await pumpEventQueue();
    expect(order, ['w2', 'w4', 'w1']);
    fetches.finishWhere('a1');
    await pumpEventQueue();
    expect(order, ['w2', 'w4', 'w1', 'w3']);
    expect(limiter.debugWaiting, 0);
  });

  test('a waiter whose scope is cancelled leaves at once, as '
      'ExtensionCancelled, and never runs', () async {
    final limiter = FetchLimiter(_owner);
    final fetches = _Fetches();
    for (var i = 0; i < 8; i++) {
      unawaited(limiter.run('h$i', CallScope(), fetches.next));
    }
    final scope = CallScope();
    var ran = false;
    final waiting = limiter.run('late', scope, () async => ran = true);
    final after = limiter.run('later', CallScope(), fetches.next);
    await pumpEventQueue();
    expect(limiter.debugWaiting, 2);
    scope.cancel();
    await expectLater(waiting, throwsA(isA<ExtensionCancelled>()));
    expect(limiter.debugWaiting, 1, reason: 'it left the queue');
    // A place frees: the next waiter takes it, not the cancelled one.
    fetches.finishFirst();
    await pumpEventQueue();
    expect(ran, isFalse);
    expect(limiter.debugWaiting, 0);
    expect(fetches.running, 8);
    while (fetches.open.isNotEmpty) {
      fetches.finishFirst();
      await pumpEventQueue();
    }
    await after;
    // A scope cancelled already waits for nothing.
    await expectLater(
      limiter.run('x', CallScope()..cancel(), () async => ran = true),
      throwsA(isA<ExtensionCancelled>()),
    );
    expect(ran, isFalse);
  });

  test("the slot's close fails every waiter as ExtensionCancelled, and every "
      'later fetch; those in flight end on their own', () async {
    final limiter = FetchLimiter(_owner);
    final fetches = _Fetches();
    final running = [
      for (var i = 0; i < 8; i++) limiter.run('h$i', CallScope(), fetches.next),
    ];
    var ran = 0;
    final waiting = [
      for (var i = 0; i < 5; i++)
        limiter.run('w$i', CallScope(), () async => ran++),
    ];
    await pumpEventQueue();
    limiter.close();
    for (final waiter in waiting) {
      await expectLater(
        waiter,
        throwsA(
          isA<ExtensionCancelled>().having(
            (failure) => failure.extension,
            'extension',
            _owner,
          ),
        ),
      );
    }
    await expectLater(
      limiter.run('x', CallScope(), () async => ran++),
      throwsA(isA<ExtensionCancelled>()),
    );
    while (fetches.open.isNotEmpty) {
      fetches.finishFirst();
      await pumpEventQueue();
    }
    await Future.wait(running);
    expect(ran, 0);
    expect(limiter.debugInFlight, 0);
  });

  test('a place is given back however its fetch ends', () async {
    final limiter = FetchLimiter(_owner, maxInFlight: 1);
    await expectLater(
      limiter.run<void>('a', CallScope(), () async => throw StateError('x')),
      throwsStateError,
    );
    expect(limiter.debugInFlight, 0);
    expect(await limiter.run('a', CallScope(), () async => 'next'), 'next');
  });

  test('a waiter keeps nothing on its scope once it has run', () async {
    final limiter = FetchLimiter(_owner, maxInFlight: 1);
    final scope = CallScope();
    final fetches = _Fetches();
    final first = limiter.run('a', scope, fetches.next);
    final second = limiter.run('a', scope, fetches.next);
    await pumpEventQueue();
    expect(scope.debugChildCount, 1, reason: "the waiter's own scope");
    fetches.finishFirst();
    await pumpEventQueue();
    expect(scope.debugChildCount, 0);
    fetches.finishFirst();
    await Future.wait([first, second]);
  });
}

const _owner = ExtensionId(ExtensionSystem.skystream, 'com.limited');

/// Fetches that each run until the test finishes them, counting how many run
/// at once.
final class _Fetches {
  /// The fetches running, by name, in the order they started.
  final open = <(String, Completer<void>)>[];
  int started = 0;
  int running = 0;
  int mostAtOnce = 0;

  Future<void> next([String? name]) {
    final done = Completer<void>();
    open.add((name ?? '#$started', done));
    started++;
    running++;
    if (running > mostAtOnce) mostAtOnce = running;
    return done.future.whenComplete(() => running--);
  }

  void finishFirst() => open.removeAt(0).$2.complete();

  void finishWhere(String name) =>
      open.removeAt(open.indexWhere((entry) => entry.$1 == name)).$2.complete();
}
