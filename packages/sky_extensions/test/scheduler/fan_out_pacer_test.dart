// The search fan-out's pacer (plan 2J-6; Rulings 2J-5 and 2J-23, I5 and
// M1): one LaneGate per lane with keepOneFree off, so at most a lane's whole
// limit of a search's calls is inside, the limit read from the scheduler at
// each admit. Waiters hold nothing and go in arrival order, and nothing is
// admitted while it is paused. Over a real LaneScheduler (I5).

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

ExtensionId owner(String name) =>
    ExtensionId(ExtensionSystem.skystream, 'com.test.$name');

void main() {
  late LaneScheduler scheduler;

  /// A pacer over a real scheduler of these lane limits.
  FanOutPacer pacer({int js = 2, int cloudstream = 1, int http = 4}) {
    scheduler = LaneScheduler(
      limits: LaneLimits(js: js, cloudstream: cloudstream, http: http),
    );
    addTearDown(scheduler.close);
    return FanOutPacer(scheduler);
  }

  /// Whether [entered] has gone through, after the queued work ran.
  Future<bool> through(Future<void>? entered) async {
    if (entered == null) return true;
    var done = false;
    entered.then((_) => done = true, onError: (Object _) {}).ignore();
    await pumpEventQueue();
    return done;
  }

  test("at most the lane's slots are inside; the next enters as one "
      'leaves', () async {
    final p = pacer(js: 2);
    final started = <String>[];
    final done = <String, Completer<void>>{};

    /// A search call as the fan-out makes one: it enters the pacer on the js
    /// lane, then runs on the scheduler until the test ends it, and leaves
    /// as it ends.
    Future<void> search(String name) async {
      final entered = p.enter(ExtensionLane.js, owner(name), CallScope());
      if (entered != null) await entered;
      try {
        await scheduler.run(
          ExtensionCall<void>(
            extension: owner(name),
            lane: ExtensionLane.js,
            priority: CallPriority.onScreen,
            timeout: const Duration(minutes: 1),
            scope: CallScope(),
            run: (_) {
              started.add(name);
              return (done[name] = Completer<void>()).future;
            },
          ),
        );
      } finally {
        p.leave(ExtensionLane.js);
      }
    }

    final calls = [
      for (final name in ['a', 'b', 'c', 'd']) search(name),
    ];
    await pumpEventQueue();
    expect(started, ['a', 'b']);
    expect(p.debugInside(ExtensionLane.js), 2);
    expect(p.debugWaiting(ExtensionLane.js), 2);
    // The waiters hold nothing: none is queued in the scheduler.
    expect(scheduler.stats.running(ExtensionLane.js), 2);
    expect(scheduler.stats.queued(ExtensionLane.js), 0);

    done['b']!.complete();
    await pumpEventQueue();
    expect(started, ['a', 'b', 'c']);
    expect(p.debugWaiting(ExtensionLane.js), 1);
    expect(scheduler.stats.queued(ExtensionLane.js), 0);

    done['a']!.complete();
    await pumpEventQueue();
    expect(started, ['a', 'b', 'c', 'd']);
    expect(p.debugWaiting(ExtensionLane.js), 0);

    done['c']!.complete();
    done['d']!.complete();
    await Future.wait(calls);
    expect(p.debugInside(ExtensionLane.js), 0);

    // Each lane is its own: cloudstream's one slot, http's four.
    expect(p.enter(ExtensionLane.cloudstream, owner('e'), CallScope()), isNull);
    final cloudstream = p.enter(
      ExtensionLane.cloudstream,
      owner('f'),
      CallScope(),
    );
    expect(await through(cloudstream), isFalse);
    for (var i = 0; i < 4; i++) {
      expect(p.enter(ExtensionLane.http, owner('h$i'), CallScope()), isNull);
    }
    final http = p.enter(ExtensionLane.http, owner('h4'), CallScope());
    expect(await through(http), isFalse);
    expect(p.debugInside(ExtensionLane.js), 0);
    p.leave(ExtensionLane.cloudstream);
    expect(await through(cloudstream), isTrue);
    p.leave(ExtensionLane.http);
    expect(await through(http), isTrue);
  });

  test('a pause admits nothing, and resume admits again', () async {
    final p = pacer(js: 2, http: 4);
    expect(p.paused, isFalse);
    expect(p.enter(ExtensionLane.js, owner('a'), CallScope()), isNull);
    p.pause();
    expect(p.paused, isTrue);
    // Every lane's gate: each has room, and nothing enters.
    final js = p.enter(ExtensionLane.js, owner('b'), CallScope());
    final http = p.enter(ExtensionLane.http, owner('c'), CallScope());
    expect(await through(js), isFalse);
    expect(await through(http), isFalse);
    // The piece inside goes on, and its leave admits nothing either.
    p.leave(ExtensionLane.js);
    expect(await through(js), isFalse);
    expect(p.debugInside(ExtensionLane.js), 0);
    expect(p.debugWaiting(ExtensionLane.js), 1);
    expect(p.debugWaiting(ExtensionLane.http), 1);

    p.resume();
    expect(p.paused, isFalse);
    expect(await through(js), isTrue);
    expect(await through(http), isTrue);
    p
      ..leave(ExtensionLane.js)
      ..leave(ExtensionLane.http);
    expect(p.debugInside(ExtensionLane.js), 0);
    expect(p.debugInside(ExtensionLane.http), 0);
  });

  test("a waiter's scope cancel takes it out, failing ExtensionCancelled "
      'with its owner', () async {
    final p = pacer(cloudstream: 1);
    expect(p.enter(ExtensionLane.cloudstream, owner('a'), CallScope()), isNull);
    final scope = CallScope();
    final waiting = p.enter(ExtensionLane.cloudstream, owner('b'), scope);
    final next = p.enter(ExtensionLane.cloudstream, owner('c'), CallScope());
    expect(p.debugWaiting(ExtensionLane.cloudstream), 2);

    scope.cancel();
    await expectLater(
      waiting,
      throwsA(
        isA<ExtensionCancelled>().having(
          (failure) => failure.extension,
          'extension',
          owner('b'),
        ),
      ),
    );
    expect(p.debugWaiting(ExtensionLane.cloudstream), 1);
    // It took nothing: the next waiter enters as the first leaves.
    p.leave(ExtensionLane.cloudstream);
    expect(await through(next), isTrue);
    expect(p.debugInside(ExtensionLane.cloudstream), 1);
    p.leave(ExtensionLane.cloudstream);

    // So while paused, and a scope cancelled already is refused at once.
    p.pause();
    final paused = CallScope();
    final held = p.enter(ExtensionLane.cloudstream, owner('d'), paused);
    paused.cancel();
    await expectLater(held, throwsA(isA<ExtensionCancelled>()));
    await expectLater(
      p.enter(ExtensionLane.cloudstream, owner('e'), scope),
      throwsA(
        isA<ExtensionCancelled>().having(
          (failure) => failure.extension,
          'extension',
          owner('e'),
        ),
      ),
    );
    p.resume();
    expect(p.debugInside(ExtensionLane.cloudstream), 0);
    expect(p.debugWaiting(ExtensionLane.cloudstream), 0);
  });

  test('the limit is read at each admit', () async {
    final p = pacer(cloudstream: 1);
    expect(p.enter(ExtensionLane.cloudstream, owner('a'), CallScope()), isNull);
    final b = p.enter(ExtensionLane.cloudstream, owner('b'), CallScope());
    final c = p.enter(ExtensionLane.cloudstream, owner('c'), CallScope());
    expect(await through(b), isFalse);

    // A resize from 1 to 2: the next admit lets one more in.
    scheduler.resize(const LaneLimits(js: 2, cloudstream: 2, http: 4));
    p.leave(ExtensionLane.cloudstream);
    expect(await through(b), isTrue);
    expect(await through(c), isTrue);
    expect(p.debugInside(ExtensionLane.cloudstream), 2);

    // And from 2 back to 1: a leave admits none until one is left.
    final d = p.enter(ExtensionLane.cloudstream, owner('d'), CallScope());
    scheduler.resize(const LaneLimits(js: 2, cloudstream: 1, http: 4));
    p.leave(ExtensionLane.cloudstream);
    expect(await through(d), isFalse);
    p.leave(ExtensionLane.cloudstream);
    expect(await through(d), isTrue);
    p.leave(ExtensionLane.cloudstream);
    expect(p.debugInside(ExtensionLane.cloudstream), 0);
  });
}
