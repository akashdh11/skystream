// The lane gate (Rulings 2G-33, 2E-8 and 2E-64): at most max(1, limit - 1)
// pieces of work past it, the most urgent waiter first; and, with
// onePerOwner, at most one piece of an owner, and none while the owner is
// held. Off by default, as Stremio's walks have it. The search fan-out's
// pacer (Ruling 2J-23, M1) turns keepOneFree off, for the lane's whole limit,
// and pauses it while the search screen is covered.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/src/model/extension_failure.dart';
import 'package:sky_extensions/src/scheduler/call.dart';
import 'package:sky_extensions/src/scheduler/call_scope.dart';
import 'package:sky_extensions/src/scheduler/lane_gate.dart';
import 'package:sky_extensions/src/scheduler/lane_scheduler.dart';
import 'package:sky_extensions/src/scheduler/lanes.dart';

ExtensionId owner(String name) =>
    ExtensionId(ExtensionSystem.nuvio, '0123456789ab/$name');

void main() {
  late LaneScheduler scheduler;

  /// A gate over a js lane of [limit], so a room of max(1, limit - 1), or of
  /// [limit] with [keepOneFree] off.
  LaneGate gate(int limit, {bool onePerOwner = false, bool? keepOneFree}) {
    scheduler = LaneScheduler(
      limits: LaneLimits(js: limit, cloudstream: 1, http: 1),
    );
    addTearDown(scheduler.close);
    return keepOneFree == null
        ? LaneGate(scheduler, ExtensionLane.js, onePerOwner: onePerOwner)
        : LaneGate(
            scheduler,
            ExtensionLane.js,
            onePerOwner: onePerOwner,
            keepOneFree: keepOneFree,
          );
  }

  /// Whether [entered] has gone through, after the queued work ran.
  Future<bool> through(Future<void>? entered) async {
    if (entered == null) return true;
    var done = false;
    entered.then((_) => done = true, onError: (Object _) {}).ignore();
    await pumpEventQueue();
    return done;
  }

  test('off by default: two pieces of one owner go through side by side, '
      'the most urgent waiter first', () async {
    final g = gate(3);
    expect(g.onePerOwner, isFalse);
    final a = owner('a');
    expect(g.enter(a, CallPriority.sources, CallScope()), isNull);
    expect(g.enter(a, CallPriority.sources, CallScope()), isNull);
    final background = g.enter(
      owner('b'),
      CallPriority.background,
      CallScope(),
    );
    final sources = g.enter(owner('c'), CallPriority.sources, CallScope());
    expect(await through(background), isFalse);
    expect(await through(sources), isFalse);
    g.leave();
    expect(await through(sources), isTrue);
    expect(await through(background), isFalse);
    g.leave();
    expect(await through(background), isTrue);
    g
      ..leave()
      ..leave();
    expect(g.debugInside, 0);
    expect(g.debugWaiting, 0);
  });

  group('keepOneFree and the pause (Ruling 2J-23, M1)', () {
    test("keepOneFree false lets the lane's whole limit through", () async {
      // On, the default: a lane of 3 lets 2 through.
      final kept = gate(3);
      expect(kept.keepOneFree, isTrue);
      expect(
        kept.enter(owner('a'), CallPriority.onScreen, CallScope()),
        isNull,
      );
      expect(
        kept.enter(owner('b'), CallPriority.onScreen, CallScope()),
        isNull,
      );
      final keptThird = kept.enter(
        owner('c'),
        CallPriority.onScreen,
        CallScope(),
      );
      expect(await through(keptThird), isFalse);

      // Off: all 3, and the fourth goes as one leaves.
      final g = gate(3, keepOneFree: false);
      expect(g.keepOneFree, isFalse);
      for (final name in ['a', 'b', 'c']) {
        expect(
          g.enter(owner(name), CallPriority.onScreen, CallScope()),
          isNull,
        );
      }
      expect(g.debugInside, 3);
      final fourth = g.enter(owner('d'), CallPriority.onScreen, CallScope());
      expect(await through(fourth), isFalse);
      expect(g.debugWaiting, 1);
      g.leave();
      expect(await through(fourth), isTrue);
      expect(g.debugInside, 3);
      expect(g.debugWaiting, 0);
    });

    test('a paused gate lets nothing through, and resume admits the waiters '
        'in order', () async {
      final g = gate(3);
      final order = <String>[];
      void enter(String name) {
        final entered = g.enter(owner(name), CallPriority.sources, CallScope());
        if (entered == null) {
          order.add(name);
        } else {
          entered.then((_) => order.add(name)).ignore();
        }
      }

      enter('inside');
      expect(g.paused, isFalse);
      g.pause();
      expect(g.paused, isTrue);
      // There is room for one more, and nothing goes through.
      enter('a');
      enter('b');
      enter('c');
      await pumpEventQueue();
      expect(order, ['inside']);
      expect(g.debugWaiting, 3);
      // The piece inside goes on; its leave lets nothing through either.
      g.leave();
      await pumpEventQueue();
      expect(order, ['inside']);
      expect(g.debugInside, 0);

      g.resume();
      expect(g.paused, isFalse);
      await pumpEventQueue();
      // A room of 2: the first two to come.
      expect(order, ['inside', 'a', 'b']);
      expect(g.debugWaiting, 1);
      g.leave();
      await pumpEventQueue();
      expect(order, ['inside', 'a', 'b', 'c']);
      g
        ..leave()
        ..leave();
      expect(g.debugInside, 0);
      expect(g.debugWaiting, 0);
    });
  });

  group('onePerOwner (Ruling 2E-64)', () {
    test("at most one piece of an owner past the gate: the next waiter of "
        'an owner with none inside goes ahead of it, and it follows when its '
        'owner leaves', () async {
      final g = gate(4, onePerOwner: true);
      final a = owner('a');
      expect(g.enter(a, CallPriority.sources, CallScope()), isNull);
      // a has a piece inside: its second waits, though there is room.
      final secondA = g.enter(a, CallPriority.onScreen, CallScope());
      expect(await through(secondA), isFalse);
      // Another owner's piece goes through at once.
      expect(g.enter(owner('b'), CallPriority.sources, CallScope()), isNull);
      expect(g.debugInside, 2);
      expect(g.debugWaiting, 1);
      g.leave(a);
      expect(await through(secondA), isTrue);
      expect(g.debugInside, 2);
      g
        ..leave(a)
        ..leave(owner('b'));
      expect(g.debugInside, 0);
      expect(g.debugMarks, 0);
    });

    test('the most urgent waiter whose owner has none inside goes first; a '
        "busy owner's more urgent waiter is passed over", () async {
      final g = gate(2, onePerOwner: true);
      final a = owner('a');
      final b = owner('b');
      final c = owner('c');
      expect(g.enter(a, CallPriority.sources, CallScope()), isNull);
      final urgentA = g.enter(a, CallPriority.onScreen, CallScope());
      final quietB = g.enter(b, CallPriority.background, CallScope());
      final sourcesC = g.enter(c, CallPriority.sources, CallScope());
      g.leave(a);
      // a's own waiter is the most urgent, and its owner is now free.
      expect(await through(urgentA), isTrue);
      expect(await through(sourcesC), isFalse);
      g.leave(a);
      expect(await through(sourcesC), isTrue);
      expect(await through(quietB), isFalse);
      g.leave(c);
      expect(await through(quietB), isTrue);
      g.leave(b);
      expect(g.debugInside, 0);
      expect(g.debugMarks, 0);
    });

    test(
      'a hold marks its owner busy and takes no place: its waiters wait, '
      "other owners' go through, and the release lets its waiter on",
      () async {
        final g = gate(2, onePerOwner: true);
        final a = owner('a');
        g.hold(a);
        expect(g.debugInside, 0);
        final waitingA = g.enter(a, CallPriority.onScreen, CallScope());
        expect(await through(waitingA), isFalse);
        expect(g.enter(owner('b'), CallPriority.sources, CallScope()), isNull);
        g.leave(owner('b'));
        expect(await through(waitingA), isFalse);
        g.release(a);
        expect(await through(waitingA), isTrue);
        // A hold beside a piece inside: both count, and both go.
        g.hold(a);
        expect(g.debugMarks, 2);
        g
          ..release(a)
          ..leave(a);
        expect(g.debugInside, 0);
        expect(g.debugMarks, 0);
      },
    );

    test('a cancelled waiter leaves at once with ExtensionCancelled, and '
        'takes nothing', () async {
      final g = gate(2, onePerOwner: true);
      final a = owner('a');
      expect(g.enter(a, CallPriority.sources, CallScope()), isNull);
      final scope = CallScope();
      final waiting = g.enter(a, CallPriority.sources, scope);
      expect(g.debugWaiting, 1);
      scope.cancel();
      await expectLater(waiting, throwsA(isA<ExtensionCancelled>()));
      expect(g.debugWaiting, 0);
      g.leave(a);
      expect(g.debugInside, 0);
      expect(g.debugMarks, 0);
      // A cancelled scope is refused at once.
      final refused = g.enter(a, CallPriority.sources, scope);
      await expectLater(refused, throwsA(isA<ExtensionCancelled>()));
      expect(g.debugInside, 0);
    });
  });
}
