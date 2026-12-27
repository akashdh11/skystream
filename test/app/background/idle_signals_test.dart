// Task 1G-3: the signals that keep the idle scheduler from running work while
// the user is busy (pointer, key and scroll), and the providers that wire the
// app's scheduler to the lifecycle and the player; and the network's probe,
// whose provider lies beside the scheduler's.
import 'package:flutter/gestures.dart'
    show GestureBinding, PointerDeviceKind, PointerScrollEvent;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override, ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show IdleTask;
import 'package:skystream/app/background/app_idle_scheduler_provider.dart';
import 'package:skystream/app/background/idle_scheduler.dart'
    show AppIdleScheduler, ConnectivityCostProbe;
import 'package:skystream/app/background/idle_signals.dart';
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/common/background/idle_scheduler_provider.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show AppLifecycleController, appLifecycleControllerProvider;
import 'package:skystream/common/sync/sync.dart';

import '../support/fake_network_cost_probe.dart';
import '../support/lifecycle_walk.dart';

/// The app scheduler's container, over a player that is not on top, and nothing
/// else a test of the providers has to set up. [more] are overrides a test
/// adds.
class _App {
  _App(this.more);

  final List<Override> more;
  final player = ValueNotifier(false);
  late final container = ProviderContainer(
    overrides: [playerOnTopProvider.overrideWithValue(player), ...more],
  );
  bool _disposed = false;

  AppIdleScheduler get scheduler => container.read(appIdleSchedulerProvider);

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    container.dispose();
    player.dispose();
  }
}

/// A sync that counts what it is told of.
class _Sync extends Sync {
  int _touches = 0;

  @override
  SyncState build() => const SyncState();

  @override
  void touched() => _touches++;
}

/// A `testWidgets` over an [_App], whose container is disposed at the end of the
/// body, as the provider test above does: flutter_test checks for pending timers
/// before tear-downs run, and the scheduler arms one as it is built. The
/// lifecycle goes back to `resumed`, since the binding keeps its state from one
/// test to the next.
void _testApp(
  String description,
  Future<void> Function(WidgetTester tester, _App app) body, {
  List<Override> overrides = const [],
}) {
  testWidgets(description, (tester) async {
    final app = _App(overrides);
    try {
      await body(tester, app);
    } finally {
      app.dispose();
      walk(tester, [AppLifecycleState.resumed]);
    }
  });
}

void main() {
  Widget list(ScrollController c, {VoidCallback? onActivity}) =>
      IdleActivityScope(
        onActivity: onActivity ?? () {},
        child: ListView(
          controller: c,
          children: [for (var i = 0; i < 50; i++) const SizedBox(height: 80)],
        ),
      );
  testWidgets(
    'a tap and a key count as input, and so does a scroll with no pointer',
    (tester) async {
      var fromSignals = 0, fromScope = 0;
      final signals = FlutterIdleSignals(() => fromSignals++)..attach();
      addTearDown(signals.detach);
      final controller = ScrollController();
      await tester.pumpWidget(
        MaterialApp(home: list(controller, onActivity: () => fromScope++)),
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(
        fromSignals,
        greaterThanOrEqualTo(3),
      ); // pointer down, pointer up, key down
      controller.jumpTo(400);
      await tester.pump();
      expect(fromScope, greaterThan(0));
    },
  );
  testWidgets('the scope never stops a scroll notification', (tester) async {
    var above = 0;
    final controller = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationListener<ScrollNotification>(
          onNotification: (_) {
            above++;
            return false;
          },
          child: list(controller),
        ),
      ),
    );
    controller.jumpTo(400);
    await tester.pump();
    expect(above, greaterThan(0));
  });
  testWidgets('detaching removes every global hook', (tester) async {
    var count = 0;
    FlutterIdleSignals(() => count++)
      ..attach()
      ..detach();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.tapAt(const Offset(10, 10));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.binding.handlePopRoute();
    expect(count, 0);
  });
  testWidgets(
    'idleSchedulerProvider throws until overridden; the app scheduler is never idle under the player',
    (tester) async {
      final player = ValueNotifier(true);
      final container = ProviderContainer(
        overrides: [playerOnTopProvider.overrideWithValue(player)],
      );
      expect(() => container.read(idleSchedulerProvider), throwsA(anything));
      final scheduler = container.read(appIdleSchedulerProvider);
      await tester.pump(const Duration(seconds: 3));
      expect(scheduler.isIdle, isFalse);
      player.value = false;
      await tester.pump(const Duration(seconds: 2));
      expect(scheduler.isIdle, isTrue);
      container.dispose(); // in the body: flutter_test checks for pending timers before tear-downs run
    },
  );

  testWidgets(
    'the first press after five minutes reaches a sync that has begun',
    (tester) async {
      final sync = _Sync();
      final app = _App([syncProvider.overrideWith(() => sync)]);
      app.scheduler;
      Future<int> press(Duration after) async {
        await tester.pump(after);
        final before = sync._touches;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        return sync._touches - before;
      }

      const quiet = Duration(minutes: 5);
      expect(await press(quiet), 0);
      expect(app.container.read(syncProvider.exists), isFalse);
      app.container.listen(syncProvider, (_, _) {});
      expect(await press(const Duration(minutes: 4)), 0);
      expect(await press(quiet), 1);
      expect(await press(Duration.zero), 0);
      app.dispose();
    },
  );

  // Beyond the four above. Each test pins a clause they leave unchecked: delete
  // the clause and one of these fails.
  group('FlutterIdleSignals, further', () {
    testWidgets("a Back of the system's that comes without a key is seen, and "
        'goes on to the router', (tester) async {
      var seen = 0, pops = 0;
      final signals = FlutterIdleSignals(() => seen++)..attach();
      addTearDown(signals.detach);
      await tester.pumpWidget(
        MaterialApp(
          home: PopScope(
            canPop: false,
            onPopInvokedWithResult: (_, _) => pops++,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.binding.handlePopRoute();
      expect([seen, pops], [1, 1]);
    });

    testWidgets('the key hook never claims a key, and sees one that is taken', (
      tester,
    ) async {
      var seen = 0, taken = 0;
      final signals = FlutterIdleSignals(() => seen++)..attach();
      addTearDown(signals.detach);
      await tester.pumpWidget(
        MaterialApp(
          home: Focus(
            autofocus: true,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent) taken++;
              return event.logicalKey == LogicalKeyboardKey.keyB
                  ? KeyEventResult.handled
                  : KeyEventResult.ignored;
            },
            child: const SizedBox.expand(),
          ),
        ),
      );
      // Nothing takes an A: the hook must not have claimed it either, or the
      // platform would be told every key was handled.
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyA), isFalse);
      expect([seen, taken], [2, 1]); // down and up; the widget got the down
      // A B is taken by the widget, and the hook still sees it.
      seen = 0;
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyB), isTrue);
      expect([seen, taken], [2, 2]);
    });

    testWidgets('a tap that a widget takes is still seen, and still taken', (
      tester,
    ) async {
      var seen = 0, taps = 0;
      final signals = FlutterIdleSignals(() => seen++)..attach();
      addTearDown(signals.detach);
      await tester.pumpWidget(
        MaterialApp(
          home: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.tapAt(const Offset(10, 10));
      expect([seen, taps], [2, 1]); // down and up
    });

    testWidgets('a mouse moving over the window and a wheel count as input', (
      tester,
    ) async {
      var count = 0;
      final signals = FlutterIdleSignals(() => count++)..attach();
      addTearDown(signals.detach);
      await tester.pumpWidget(const MaterialApp(home: SizedBox.expand()));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 5));
      addTearDown(mouse.removePointer);
      count = 0; // the device being added counted, too: count from here
      await mouse.moveTo(const Offset(40, 40));
      expect(count, 1, reason: 'a hover');
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(40, 40),
          scrollDelta: Offset(0, 20),
        ),
      );
      expect(count, 2, reason: 'a wheel');
    });

    testWidgets(
      'a press is a key, a click, a touch or a Back, and nothing that '
      'goes on or moves',
      (tester) async {
        final presses = <String>[];
        var last = '';
        final signals = FlutterIdleSignals(
          () => last = 'seen',
          onPress: () => presses.add(last),
        )..attach();
        addTearDown(signals.detach);
        await tester.pumpWidget(const MaterialApp(home: SizedBox.expand()));

        Future<int> during(Future<void> Function() does) async {
          final before = presses.length;
          last = '';
          await does();
          expect(presses.skip(before), everyElement('seen'));
          return presses.length - before;
        }

        const key = LogicalKeyboardKey.arrowDown;
        expect(await during(() => tester.sendKeyDownEvent(key)), 1);
        expect(await during(() => tester.sendKeyRepeatEvent(key)), 0);
        expect(await during(() => tester.sendKeyUpEvent(key)), 0);
        expect(await during(() => tester.tapAt(const Offset(10, 10))), 1);
        expect(
          await during(
            () => tester.dragFrom(const Offset(50, 50), const Offset(0, 90)),
          ),
          1,
        );
        expect(await during(tester.binding.handlePopRoute), 1);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        expect(
          await during(() async {
            await mouse.addPointer(location: const Offset(5, 5));
            await mouse.moveTo(const Offset(40, 40));
          }),
          0,
        );
        expect(await during(() => mouse.down(const Offset(40, 40))), 1);
        expect(await during(mouse.up), 0);
      },
    );

    testWidgets(
      'attaching again adds nothing, and one detach ends both hooks',
      (tester) async {
        var count = 0;
        final router = GestureBinding.instance.pointerRouter;
        final before = router.debugGlobalRouteCount;
        final signals = FlutterIdleSignals(() => count++)
          ..attach()
          ..attach();
        expect(router.debugGlobalRouteCount, before + 1);
        signals.detach();
        expect(router.debugGlobalRouteCount, before);
        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        await tester.tapAt(const Offset(10, 10));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        expect(count, 0);
      },
    );

    testWidgets('detaching again, or never attached, does nothing; and it can '
        'attach again', (tester) async {
      var count = 0;
      final signals = FlutterIdleSignals(() => count++);
      signals.detach(); // never attached
      signals
        ..attach()
        ..detach()
        ..detach(); // detached already
      signals.attach();
      addTearDown(signals.detach);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.tapAt(const Offset(10, 10));
      expect(count, 2); // down and up
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(count, 4); // and the key's down and up
    });
  });

  // Backlog g10: what an on-screen keyboard types comes through the text input
  // channel alone, with no pointer and no key event. The signals follow the
  // focused field's controller.
  group('FlutterIdleSignals, the focused field', () {
    Widget fields(TextEditingController a, TextEditingController b) =>
        MaterialApp(
          home: Material(
            child: Column(
              children: [
                TextField(key: const ValueKey('a'), controller: a),
                TextField(key: const ValueKey('b'), controller: b),
              ],
            ),
          ),
        );

    testWidgets('typing in it is activity, with no pointer or key event', (
      tester,
    ) async {
      final a = TextEditingController();
      final b = TextEditingController();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      var count = 0;
      final signals = FlutterIdleSignals(() => count++)..attach();
      addTearDown(signals.detach);
      await tester.pumpWidget(fields(a, b));
      await tester.showKeyboard(find.byKey(const ValueKey('a')));
      count = 0;
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'du',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      await tester.pump();
      expect(a.text, 'du');
      expect(count, greaterThan(0));
    });

    testWidgets('typing holds the scheduler off idle, as a key would', (
      tester,
    ) async {
      final app = _App(const []);
      addTearDown(app.dispose);
      final a = TextEditingController();
      final b = TextEditingController();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      final scheduler = app.scheduler; // attaches the app's signals
      await tester.pumpWidget(fields(a, b));
      await tester.showKeyboard(find.byKey(const ValueKey('a')));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.enterText(find.byKey(const ValueKey('a')), 'dune');
      await tester.pump(const Duration(milliseconds: 1500));
      expect(scheduler.isIdle, isFalse, reason: 'typed 1.5 s ago');
      await tester.pump(const Duration(milliseconds: 600));
      expect(scheduler.isIdle, isTrue);
      app.dispose(); // in the body: the scheduler holds a timer
    });

    testWidgets('focus moving to another field moves the one listener there', (
      tester,
    ) async {
      final a = TextEditingController();
      final b = TextEditingController();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      var count = 0;
      final signals = FlutterIdleSignals(() => count++)..attach();
      addTearDown(signals.detach);
      await tester.pumpWidget(fields(a, b));
      await tester.showKeyboard(find.byKey(const ValueKey('a')));
      await tester.showKeyboard(find.byKey(const ValueKey('b')));
      await tester.pump();
      count = 0;
      a.text = 'not typed'; // the field that lost the focus
      expect(count, 0, reason: 'a is no longer listened to');
      // A focused field notifies more than once for one change of its text, as
      // EditableText settles the selection: one listener hears each of them.
      var notified = 0;
      b
        ..addListener(() => notified++)
        ..text = 'typed';
      expect(notified, greaterThan(0));
      expect(count, notified, reason: 'b is, by one listener');
    });

    testWidgets('a field that has the focus as it attaches is followed', (
      tester,
    ) async {
      final a = TextEditingController();
      final b = TextEditingController();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await tester.pumpWidget(fields(a, b));
      await tester.showKeyboard(find.byKey(const ValueKey('a')));
      var count = 0;
      final signals = FlutterIdleSignals(() => count++)..attach();
      addTearDown(signals.detach);
      var notified = 0;
      a
        ..addListener(() => notified++)
        ..text = 'typed';
      expect(notified, greaterThan(0));
      expect(count, notified);
    });

    // Reset Data puts the app's root back in place of the page that says
    // "Clearing…", and the button that was pressed can still have the focus.
    testWidgets('they attach while a tree takes the place of the focused one', (
      tester,
    ) async {
      final a = TextEditingController();
      final b = TextEditingController();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await tester.pumpWidget(
        KeyedSubtree(key: const ValueKey('old'), child: fields(a, b)),
      );
      await tester.showKeyboard(find.byKey(const ValueKey('a')));
      final had = FocusManager.instance.primaryFocus;

      var count = 0;
      final signals = FlutterIdleSignals(() => count++);
      addTearDown(signals.detach);
      await tester.pumpWidget(
        Builder(
          key: const ValueKey('new'),
          builder: (_) {
            expect(FocusManager.instance.primaryFocus, same(had));
            signals.attach();
            return fields(a, b);
          },
        ),
      );
      expect(tester.takeException(), isNull);

      count = 0;
      a.text = 'gone';
      expect(count, 0, reason: 'nobody types in the field that has gone');
      await tester.showKeyboard(find.byKey(const ValueKey('b')));
      count = 0;
      var notified = 0;
      b
        ..addListener(() => notified++)
        ..text = 'typed';
      expect(notified, greaterThan(0));
      expect(count, notified, reason: 'the new field is, by one listener');
    });

    testWidgets('detaching removes the listener from the field', (
      tester,
    ) async {
      final a = TextEditingController();
      final b = TextEditingController();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      var count = 0;
      final signals = FlutterIdleSignals(() => count++)..attach();
      await tester.pumpWidget(fields(a, b));
      await tester.showKeyboard(find.byKey(const ValueKey('a')));
      signals.detach();
      count = 0;
      a.text = 'typed';
      await tester.showKeyboard(find.byKey(const ValueKey('b')));
      b.text = 'typed';
      expect(count, 0);
    });
  });

  group('IdleActivityScope, further', () {
    testWidgets(
      'reports every notification of a scroll, whatever its kind, and holds '
      'none back',
      (tester) async {
        final above = <ScrollNotification>[];
        var fromScope = 0;
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                above.add(n);
                return false;
              },
              child: list(controller, onActivity: () => fromScope++),
            ),
          ),
        );
        controller.jumpTo(400);
        await tester.pump();
        expect(above.whereType<ScrollStartNotification>(), isNotEmpty);
        expect(above.whereType<ScrollUpdateNotification>(), isNotEmpty);
        expect(above.whereType<ScrollEndNotification>(), isNotEmpty);
        expect(fromScope, above.length);
      },
    );

    testWidgets('reports a scroll that a drag drives, from any depth', (
      tester,
    ) async {
      var fromScope = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: IdleActivityScope(
            onActivity: () => fromScope++,
            child: ListView(
              children: [
                // A list in a list: the notifications of the inner one bubble
                // through the outer one to the scope.
                SizedBox(
                  height: 200,
                  child: ListView(
                    key: const ValueKey('inner'),
                    children: [
                      for (var i = 0; i < 20; i++) const SizedBox(height: 80),
                    ],
                  ),
                ),
                for (var i = 0; i < 30; i++) const SizedBox(height: 80),
              ],
            ),
          ),
        ),
      );
      await tester.drag(
        find.byKey(const ValueKey('inner')),
        const Offset(0, -100),
      );
      await tester.pump();
      expect(fromScope, greaterThan(0));
    });
  });

  group('FakeNetworkCostProbe', () {
    test('answers what metered says, and starts unmetered', () async {
      final probe = FakeNetworkCostProbe();
      expect(await probe.isMetered(), isFalse);
      probe.metered = true;
      expect(await probe.isMetered(), isTrue);
    });

    test('change tells every listener before it returns', () {
      final probe = FakeNetworkCostProbe();
      var first = 0, second = 0;
      probe.changes.listen((_) => first++);
      probe.changes.listen((_) => second++);
      probe.change();
      expect([first, second], [1, 1]);
      probe.change();
      expect([first, second], [2, 2]);
    });

    test('listening follows the listeners, a later one is let in, and an event '
        'with nobody there is gone', () async {
      final probe = FakeNetworkCostProbe();
      expect(probe.listening, isFalse);
      probe.change(); // nobody listens: dropped, not kept for a later listener
      final first = probe.changes.listen((_) {});
      expect(probe.listening, isTrue);
      await first.cancel();
      expect(probe.listening, isFalse);
      var heard = 0;
      final second = probe.changes.listen((_) => heard++);
      expect([probe.listening, heard], [true, 0]);
      probe.change();
      expect(heard, 1);
      await second.cancel();
    });
  });

  group('the providers, further', () {
    test('idleSchedulerProvider throws an UnimplementedError that names the '
        'override', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      // Riverpod wraps what a provider throws in a ProviderException.
      expect(
        () => container.read(idleSchedulerProvider),
        throwsA(
          isA<ProviderException>().having(
            (e) => e.exception,
            'exception',
            isA<UnimplementedError>().having(
              (e) => e.message,
              'message',
              'idleSchedulerProvider is overridden by lib/app at start-up',
            ),
          ),
        ),
      );
    });

    test('idleSchedulerProvider is kept when nobody listens', () async {
      // Not overridden, so it throws: it is listened to with an error handler,
      // so that the error is not reported as unhandled.
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .listen(idleSchedulerProvider, (_, _) {}, onError: (_, _) {})
          .close();
      await container.pump();
      expect(container.read(idleSchedulerProvider.exists), isTrue);
    });

    _testApp(
      'idleSchedulerProvider, overridden with the app scheduler, runs a task '
      'that a feature schedules once the app is idle',
      (tester, app) async {
        final seam = app.container.read(idleSchedulerProvider);
        expect(seam, same(app.scheduler));
        var ran = false;
        seam.schedule(IdleTask(id: 'feature', run: (_) async => ran = true));
        await tester.pump(const Duration(milliseconds: 1999));
        expect(ran, isFalse);
        await tester.pump(const Duration(milliseconds: 1));
        expect(ran, isTrue);
      },
      // What start-up does, so that features reach the scheduler without
      // importing lib/app.
      overrides: [
        idleSchedulerProvider.overrideWith(
          (ref) => ref.watch(appIdleSchedulerProvider),
        ),
      ],
    );

    test('networkCostProbeProvider is one ConnectivityCostProbe, kept for the '
        'life of its container', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final probe = container.read(networkCostProbeProvider);
      expect(probe, isA<ConnectivityCostProbe>());
      await container.pump();
      expect(container.read(networkCostProbeProvider.exists), isTrue);
      expect(container.read(networkCostProbeProvider), same(probe));
    });

    _testApp('appIdleSchedulerProvider is one scheduler, kept for the life of '
        'its container', (tester, app) async {
      final scheduler = app.scheduler;
      await tester.pump(const Duration(milliseconds: 1));
      expect(app.container.read(appIdleSchedulerProvider.exists), isTrue);
      expect(app.scheduler, same(scheduler));
    });

    _testApp(
      'the app scheduler follows the lifecycle: out of the foreground it '
      'is never idle, and back in it counts again',
      (tester, app) async {
        final scheduler = app.scheduler;
        await tester.pump(const Duration(seconds: 3));
        expect(scheduler.isIdle, isTrue);
        // Losing focus is still the foreground, as on a desktop window.
        walk(tester, [AppLifecycleState.inactive]);
        expect(scheduler.isIdle, isTrue);
        walk(tester, [AppLifecycleState.hidden, AppLifecycleState.paused]);
        expect(scheduler.isIdle, isFalse);
        await tester.pump(const Duration(seconds: 5));
        expect(scheduler.isIdle, isFalse);
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        await tester.pump(const Duration(milliseconds: 1999));
        expect(scheduler.isIdle, isFalse);
        await tester.pump(const Duration(milliseconds: 1));
        expect(scheduler.isIdle, isTrue);
      },
    );

    _testApp(
      'a tap, a key and a scroll each hold the app scheduler off again',
      (tester, app) async {
        final scheduler = app.scheduler;
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: list(controller, onActivity: scheduler.reportActivity),
          ),
        );
        await tester.pump(const Duration(seconds: 3));
        expect(scheduler.isIdle, isTrue);
        await tester.tapAt(const Offset(10, 10));
        expect(scheduler.isIdle, isFalse, reason: 'a tap');
        await tester.pump(const Duration(seconds: 3));
        expect(scheduler.isIdle, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        expect(scheduler.isIdle, isFalse, reason: 'a key');
        await tester.pump(const Duration(seconds: 3));
        expect(scheduler.isIdle, isTrue);
        controller.jumpTo(400);
        expect(scheduler.isIdle, isFalse, reason: 'a scroll');
      },
    );

    _testApp('disposing the container detaches the signals and stops the '
        'scheduler', (tester, app) async {
      final router = GestureBinding.instance.pointerRouter;
      final before = router.debugGlobalRouteCount;
      final scheduler = app.scheduler;
      expect(router.debugGlobalRouteCount, before + 1);
      var ran = false;
      scheduler.schedule(IdleTask(id: 'later', run: (_) async => ran = true));
      app.dispose();
      expect(router.debugGlobalRouteCount, before);
      await tester.pump(const Duration(seconds: 5));
      expect(ran, isFalse);
    });

    // The scheduler watches its two signals (backlog g11). Each test rebuilds
    // one of them, through an override that makes a new one at each build, and
    // expects a new scheduler that follows the new signal, the old one stopped.
    // A scheduler that read its signal once would be kept, and would follow
    // the old one: a disposed lifecycle controller, or a player signal nobody
    // sets.
    testWidgets('a new player signal builds a new app scheduler, which '
        'follows it', (tester) async {
      final players = <ValueNotifier<bool>>[];
      final container = ProviderContainer(
        overrides: [
          playerOnTopProvider.overrideWith((ref) {
            final player = ValueNotifier(false);
            players.add(player);
            return player;
          }),
        ],
      );
      try {
        final first = container.read(appIdleSchedulerProvider);
        container.invalidate(playerOnTopProvider);
        final second = container.read(appIdleSchedulerProvider);
        expect(second, isNot(same(first)));
        expect(players, hasLength(2));
        await tester.pump(const Duration(seconds: 3));
        expect(second.isIdle, isTrue);
        players.first.value = true;
        expect(second.isIdle, isTrue, reason: 'the old signal is not its own');
        players.last.value = true;
        expect(second.isIdle, isFalse, reason: 'the player is on top');
        var oldRan = false;
        first.schedule(IdleTask(id: 'old', run: (_) async => oldRan = true));
        players.last.value = false;
        await tester.pump(const Duration(seconds: 3));
        expect(oldRan, isFalse, reason: 'the old scheduler was stopped');
      } finally {
        container.dispose();
        for (final player in players) {
          player.dispose();
        }
      }
    });

    testWidgets('a new lifecycle controller builds a new app scheduler, which '
        'follows it', (tester) async {
      final controllers = <AppLifecycleController>[];
      final player = ValueNotifier(false);
      final container = ProviderContainer(
        overrides: [
          appLifecycleControllerProvider.overrideWith((ref) {
            final controller = AppLifecycleController();
            controllers.add(controller);
            ref.onDispose(controller.dispose);
            return controller;
          }),
          playerOnTopProvider.overrideWithValue(player),
        ],
      );
      try {
        final first = container.read(appIdleSchedulerProvider);
        container.invalidate(appLifecycleControllerProvider);
        final second = container.read(appIdleSchedulerProvider);
        expect(second, isNot(same(first)));
        expect(controllers, hasLength(2));
        await tester.pump(const Duration(seconds: 3));
        expect(second.isIdle, isTrue);
        // The old controller was disposed with its provider: only the new one
        // still hears the platform.
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        expect(second.isIdle, isFalse, reason: 'out of the foreground');
        await tester.pump(const Duration(seconds: 3));
        expect(second.isIdle, isFalse);
      } finally {
        container.dispose();
        player.dispose();
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
      }
    });
  });
}
