// The catalog lock (plan 2H-2, Ruling 2H-10): first in, first out, one
// holder at a time, and a holder that throws lets the next one in.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  test('actions run in the order they asked', () async {
    final lock = CatalogLock();
    final started = <int>[];
    final gates = [for (var i = 0; i < 4; i++) Completer<void>()];
    var holding = 0;
    var mostHeld = 0;

    final results = [
      for (var i = 0; i < 4; i++)
        lock.run(() async {
          started.add(i);
          mostHeld = ++holding > mostHeld ? holding : mostHeld;
          await gates[i].future;
          holding--;
          return i;
        }),
    ];

    await pumpEventQueue();
    expect(started, [0]);
    // Released out of order, the later ones still wait their turn.
    gates[3].complete();
    gates[2].complete();
    gates[1].complete();
    await pumpEventQueue();
    expect(started, [0]);

    gates[0].complete();
    expect(await Future.wait(results), [0, 1, 2, 3]);
    expect(started, [0, 1, 2, 3]);
    expect(mostHeld, 1);
  });

  test('a person waits for one step, not the pass', () async {
    final lock = CatalogLock();
    final events = <String>[];
    final release = [for (var i = 0; i < 3; i++) Completer<void>()];
    final firstStarted = Completer<void>();

    // A pass of three steps, each under the lock, with a `beforeStep`
    // between them that holds none.
    Future<void> pass() async {
      for (var i = 0; i < 3; i++) {
        await Future<void>.delayed(Duration.zero);
        await lock.run(() async {
          events.add('step $i');
          if (i == 0) firstStarted.complete();
          await release[i].future;
          events.add('step $i done');
        });
      }
    }

    final passing = pass();
    await firstStarted.future;
    final person = lock.run(() async => events.add('person'));
    await pumpEventQueue();
    expect(events, ['step 0'], reason: 'the person waits for the step');

    release[0].complete();
    await person;
    expect(events, ['step 0', 'step 0 done', 'person']);

    release[1].complete();
    release[2].complete();
    await passing;
    expect(events, [
      'step 0',
      'step 0 done',
      'person',
      'step 1',
      'step 1 done',
      'step 2',
      'step 2 done',
    ]);
  });

  test('a nested run throws instead of waiting for itself', () async {
    final lock = CatalogLock();
    final other = CatalogLock();

    // Asked for again by its own holder, the lock would wait for good.
    await expectLater(
      lock.run(() => lock.run(() async => 'inner')),
      throwsStateError,
    );
    // Another lock is no nesting; and the lock is free for the next caller.
    expect(await lock.run(() => other.run(() async => 'other')), 'other');
    expect(await lock.run(() async => 'next'), 'next');

    // Work its holder started that asks only once the holder has ended
    // waits its turn as any caller does.
    final ended = Completer<void>();
    late Future<String> later;
    await lock.run(() async {
      later = ended.future.then((_) => lock.run(() async => 'later'));
    });
    ended.complete();
    expect(await later, 'later');
  });

  test('a holder that throws lets the next one in', () async {
    final lock = CatalogLock();

    final failing = lock.run<void>(() async => throw StateError('step'));
    final next = lock.run(() async => 'next');
    final throwsAtOnce = lock.run<void>(() => throw ArgumentError('sync'));
    final last = lock.run(() async => 'last');

    await expectLater(failing, throwsStateError);
    expect(await next, 'next');
    await expectLater(throwsAtOnce, throwsArgumentError);
    expect(await last, 'last');
  });

  // A widget test makes a catalog in its fake time, and asks it in real time:
  // nothing in that fake time runs meanwhile.
  test(
    'a free lock is waited for in the zone of who asks, wherever it was made '
    'and held before',
    () async {
      Future<int> askedHere(CatalogLock lock) =>
          lock.run(() async => 1).timeout(const Duration(seconds: 5));

      late CatalogLock lock;
      FakeAsync().run((time) {
        lock = CatalogLock();
        time.flushMicrotasks();
      });
      expect(await askedHere(lock), 1);

      var ended = false;
      FakeAsync().run((time) {
        unawaited(lock.run(() async => ended = true));
        time.flushMicrotasks();
      });
      expect(ended, isTrue);
      expect(await askedHere(lock), 1);
    },
  );
}
