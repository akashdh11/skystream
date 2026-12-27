// The gate a CloudStream call's load waits at (plan 2F, Rulings 2F-93, 2F-99
// and 2F-101), alone: the rules its runtime tests can't show, since the
// runtime's loads all fit alike. Its plugins here are names; a load of each
// takes the room [_Room.sizes] gives it. Time is fake_async's: every wait is
// bounded by a timer.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallScope;
import 'package:sky_extensions/src/cloudstream/cloudstream_load_gate.dart';

/// How long a wait here may last, unless a test says otherwise.
const _bound = Duration(minutes: 1);

/// The room under the cap, and what started in it.
final class _Room {
  _Room(this.free, {this.sizes = const {}});

  int free;
  final Map<String, int> sizes;

  /// The plugins that still need a load.
  final needs = <String>{};

  /// The loads started, in order.
  final started = <String>[];

  /// How each wait ended, by plugin, once it has.
  final outcomes = <String, CloudStreamGateWait>{};

  /// Whether a start is running: one inside another would be a nested pump.
  bool starting = false;

  late final CloudStreamLoadGate<String> gate = CloudStreamLoadGate<String>(
    needsLoad: needs.contains,
    fits: (plugin) => free >= (sizes[plugin] ?? 1),
    start: (plugin) {
      expect(starting, isFalse, reason: 'a pump nested in a pump');
      starting = true;
      started.add(plugin);
      needs.remove(plugin);
      free -= sizes[plugin] ?? 1;
      // Making room unloads, and an unload pumps the gate.
      gate.pump();
      starting = false;
    },
  );

  /// A call's load of [plugin] at the gate, at [priority].
  void wait(
    String plugin, {
    CallPriority priority = CallPriority.onScreen,
    CallScope? scope,
    Duration bound = _bound,
  }) {
    needs.add(plugin);
    gate
        .wait(plugin, priority, scope ?? CallScope(), bound)
        .then((how) => outcomes[plugin] = how);
  }
}

void main() {
  test('the most urgent load goes first: one that does not fit holds back '
      'every one behind it, though a later one would fit', () {
    fakeAsync((async) {
      final room = _Room(1, sizes: {'big': 2})
        ..wait('big')
        ..wait('small', priority: CallPriority.background);
      async.flushMicrotasks();
      expect(room.started, isEmpty, reason: 'small would fit, behind big');
      room
        ..free = 2
        ..gate.pump();
      async.flushMicrotasks();
      expect(room.started, ['big']);
      expect(room.outcomes, {'big': CloudStreamGateWait.go});
      room
        ..free = 1
        ..gate.pump();
      async.flushMicrotasks();
      expect(room.started, ['big', 'small']);
      expect(room.outcomes['small'], CloudStreamGateWait.go);
    });
  });

  test('a call whose plugin needs no load any more goes on at the next pump, '
      'even behind a load that does not fit, and starts none', () {
    fakeAsync((async) {
      final room = _Room(0)
        ..wait('first')
        ..wait('loaded', priority: CallPriority.background);
      async.flushMicrotasks();
      room
        // Loaded another way meanwhile: a screen's load, say.
        ..needs.remove('loaded')
        ..gate.pump();
      async.flushMicrotasks();
      expect(room.outcomes, {'loaded': CloudStreamGateWait.go});
      expect(room.started, isEmpty);
    });
  });

  test('a new load is admitted at once only while no call waits, though it '
      'would fit; a cancelled wait leaves the gate, and frees the way', () {
    fakeAsync((async) {
      final room = _Room(5, sizes: {'big': 10});
      expect(room.gate.admits('a'), isTrue);
      final scope = CallScope();
      room.wait('big', scope: scope);
      async.flushMicrotasks();
      expect(room.gate.admits('a'), isFalse, reason: 'big waits first');
      scope.cancel();
      async.flushMicrotasks();
      expect(room.outcomes, {'big': CloudStreamGateWait.cancelled});
      expect(room.gate.admits('a'), isTrue);
      expect(room.started, isEmpty);
    });
  });

  test('a pump asked for while one runs, as making room asks, goes round once '
      'more, never nested', () {
    fakeAsync((async) {
      final room = _Room(0)
        ..wait('a')
        ..wait('b');
      async.flushMicrotasks();
      room
        ..free = 2
        ..gate.pump();
      async.flushMicrotasks();
      expect(room.started, ['a', 'b']);
      expect(room.outcomes, {
        'a': CloudStreamGateWait.go,
        'b': CloudStreamGateWait.go,
      });
    });
  });

  test('a wait no pump admits ends at its bound, the call\'s own timeout: it '
      'leaves the gate, and room that comes after starts nothing for it '
      '(Ruling 2F-101)', () {
    fakeAsync((async) {
      final room = _Room(0)
        ..wait('late', bound: const Duration(seconds: 390))
        ..wait(
          'later',
          priority: CallPriority.background,
          bound: const Duration(hours: 2),
        );
      async.elapse(const Duration(seconds: 389));
      expect(room.outcomes, isEmpty);
      async.elapse(const Duration(seconds: 1));
      expect(room.outcomes, {'late': CloudStreamGateWait.timedOut});
      room
        ..free = 1
        ..gate.pump();
      async.flushMicrotasks();
      expect(room.started, ['later'], reason: 'late left the gate');
      expect(room.outcomes['later'], CloudStreamGateWait.go);
    });
  });
}
