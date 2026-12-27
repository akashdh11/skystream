import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

import '../support/kit_harness.dart';

const Duration _minute = Duration(seconds: 60);

/// A minute less a millisecond, and the millisecond.
const Duration _justUnder = Duration(milliseconds: 59999);
const Duration _aMoment = Duration(milliseconds: 1);

const Key _pageKey = ValueKey('page');

/// Pumps an empty page in the kit's harness, whose input modality scope is the
/// one `idleFor` finds, and returns a context on the page.
Future<BuildContext> _page(WidgetTester tester) async {
  await pumpKit(tester, const SizedBox.expand(key: _pageKey));
  return tester.element(find.byKey(_pageKey));
}

/// The input-idle signal, `InputModalityScope.idleFor` (plan 3C, Ruling 3C-12):
/// true once a duration has passed with no pointer or key event the scope saw,
/// read in fake time.
void main() {
  testWidgets(
    'idleFor turns true 60 s after the last event, and not a moment before',
    (tester) async {
      final idle = InputModalityScope.idleFor(await _page(tester), _minute);
      expect(idle.value, isFalse);
      await tester.pump(const Duration(seconds: 30));
      // The last event, half a minute in: the minute starts again from it.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(_justUnder);
      expect(idle.value, isFalse, reason: '59,999 ms after the last event');
      await tester.pump(_aMoment);
      expect(idle.value, isTrue, reason: '60 s after the last event');
    },
  );

  testWidgets(
    'a pointer move, a hover, a scroll signal, a key that steers nothing and a '
    "Back of the system's each turn it false and restart the 60 s",
    (tester) async {
      final idle = InputModalityScope.idleFor(await _page(tester), _minute);

      /// Waits for a minute without an event, then sends [event] with [send].
      Future<void> expectRestartedBy(
        String event,
        Future<void> Function() send,
      ) async {
        await tester.pump(_minute);
        expect(idle.value, isTrue, reason: 'a minute before $event');
        await send();
        expect(idle.value, isFalse, reason: event);
        await tester.pump(_justUnder);
        expect(idle.value, isFalse, reason: '59,999 ms after $event');
        await tester.pump(_aMoment);
        expect(idle.value, isTrue, reason: '60 s after $event');
      }

      final finger = await tester.startGesture(const Offset(100, 100));
      await expectRestartedBy(
        'a pointer move',
        () => finger.moveBy(const Offset(20, 0)),
      );
      await finger.up();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(40, 40));
      await expectRestartedBy(
        'a hover',
        () => mouse.moveTo(const Offset(60, 60)),
      );
      await expectRestartedBy(
        'a scroll signal',
        () => tester.sendEventToBinding(
          const PointerScrollEvent(
            position: Offset(60, 60),
            scrollDelta: Offset(0, 50),
          ),
        ),
      );
      await expectRestartedBy(
        'a key that steers nothing',
        () => tester.sendKeyEvent(LogicalKeyboardKey.keyA),
      );
      await expectRestartedBy(
        "a Back of the system's",
        tester.binding.handlePopRoute,
      );
    },
  );

  testWidgets('a key repeat counts as an event', (tester) async {
    final idle = InputModalityScope.idleFor(await _page(tester), _minute);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await tester.pump(_minute);
    expect(idle.value, isTrue, reason: 'a minute held, and no repeat');
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyA);
    expect(idle.value, isFalse, reason: 'the repeat');
    await tester.pump(_justUnder);
    expect(idle.value, isFalse, reason: '59,999 ms after the repeat');
    await tester.pump(_aMoment);
    expect(idle.value, isTrue, reason: '60 s after the repeat');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    expect(idle.value, isFalse, reason: 'the key coming up');
  });

  testWidgets(
    'two calls with one duration give one listenable, and two durations keep two timers',
    (tester) async {
      const first = ValueKey('first');
      const second = ValueKey('second');
      await pumpKit(
        tester,
        const Column(
          children: [
            Expanded(child: SizedBox.expand(key: first)),
            Expanded(child: SizedBox.expand(key: second)),
          ],
        ),
      );
      final minute = InputModalityScope.idleFor(
        tester.element(find.byKey(first)),
        _minute,
      );
      // One per duration per scope, whichever context below it asks.
      expect(
        InputModalityScope.idleFor(tester.element(find.byKey(second)), _minute),
        same(minute),
      );
      final half = InputModalityScope.idleFor(
        tester.element(find.byKey(first)),
        const Duration(seconds: 30),
      );
      expect(half, isNot(same(minute)));
      await tester.pump(const Duration(seconds: 30));
      expect((half.value, minute.value), (true, false), reason: 'at 30 s');
      await tester.pump(const Duration(seconds: 30));
      expect((half.value, minute.value), (true, true), reason: 'at 60 s');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(
        (half.value, minute.value),
        (false, false),
        reason: 'one event ends both',
      );
      await tester.pump(const Duration(seconds: 30));
      expect(
        (half.value, minute.value),
        (true, false),
        reason: '30 s after it',
      );
    },
  );

  testWidgets(
    "the scope's timers are cancelled when it leaves the tree, and no pending timer is left",
    (tester) async {
      final page = await _page(tester);
      final minute = InputModalityScope.idleFor(page, _minute);
      final half = InputModalityScope.idleFor(
        page,
        const Duration(seconds: 30),
      );
      // The harness, and the scope with it, leaves the tree.
      await tester.pumpWidget(const SizedBox());
      // A timer left running would turn a listenable true after the scope had
      // disposed it, which throws.
      await tester.pump(const Duration(minutes: 2));
      expect((half.value, minute.value), (false, false));
      // The listenables went with the scope.
      expect(() => minute.addListener(() {}), throwsFlutterError);
      expect(() => half.addListener(() {}), throwsFlutterError);
      // flutter_test fails the test if a Timer is still pending at its end.
    },
  );

  testWidgets('idleFor makes no dependency: an idle flip rebuilds nothing', (
    tester,
  ) async {
    var builds = 0;
    late ValueListenable<bool> idle;
    await pumpKit(
      tester,
      Builder(
        builder: (context) {
          builds++;
          idle = InputModalityScope.idleFor(context, _minute);
          return const SizedBox.expand();
        },
      ),
    );
    await tester.pumpAndSettle();
    final built = builds;
    // A minute of fake time with no frame drawn, so a frame that turning idle
    // asked for would still be scheduled.
    await tester.binding.delayed(_minute);
    expect(idle.value, isTrue);
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: 'turning idle asks for no frame',
    );
    await tester.pump();
    expect(builds, built, reason: 'turning idle');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(idle.value, isFalse);
    await tester.pump();
    expect(builds, built, reason: 'a key that steers nothing ending it');
    // Ruling 3C-41 (m-1): events that also change the modality, so a
    // dependency on it would rebuild the caller. An arrow shows focus, and a
    // pointer press hides it; the strategy follows the scope.
    await tester.pump(_minute);
    expect(idle.value, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(idle.value, isFalse);
    await tester.pump();
    expect(
      FocusManager.instance.highlightStrategy,
      FocusHighlightStrategy.alwaysTraditional,
      reason: 'the arrow shows focus',
    );
    expect(builds, built, reason: 'a steering key ending it');
    await tester.pump(_minute);
    expect(idle.value, isTrue);
    await tester.tapAt(const Offset(10, 10));
    expect(idle.value, isFalse);
    await tester.pump();
    expect(
      FocusManager.instance.highlightStrategy,
      FocusHighlightStrategy.alwaysTouch,
      reason: 'the press hides focus',
    );
    expect(builds, built, reason: 'a pointer press ending it');
  });

  testWidgets('with no scope, idleFor gives a listenable that stays false', (
    tester,
  ) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      Builder(
        builder: (c) {
          ctx = c;
          return const SizedBox.expand();
        },
      ),
    );
    final idle = InputModalityScope.idleFor(ctx, _minute);
    var heard = 0;
    void listener() => heard++;
    idle.addListener(listener);
    addTearDown(() => idle.removeListener(listener));
    expect(idle.value, isFalse);
    await tester.pump(const Duration(minutes: 2));
    expect(idle.value, isFalse, reason: 'two minutes without an event');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump(const Duration(minutes: 2));
    expect((idle.value, heard), (false, 0));
  });
}
