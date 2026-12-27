import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

/// The focus node a stop owns: the one its box sits below.
FocusNode _nodeOf(WidgetTester tester, String id) =>
    Focus.of(tester.element(find.byKey(TestStop.boxKey(id))));

void main() {
  testWidgets('a stop is registered under its id, and says what its order is', (
    tester,
  ) async {
    await pumpNf(tester, const TestStop('play', order: 4));
    final node = _nodeOf(tester, 'play');
    expect(FocusStop.idOf(node), 'play');
    expect(node.debugLabel, 'play');
    expect(tester.widget<FocusStop>(find.byType(FocusStop)).order, 4);
    await pumpNf(tester, const TestStop('pause'));
    expect(tester.widget<FocusStop>(find.byType(FocusStop)).order, isNull);
  });

  testWidgets('the box is 100 by 100 unless it is given a size', (
    tester,
  ) async {
    await pumpNf(
      tester,
      const Column(
        children: [
          TestStop('square'),
          TestStop('wide', size: Size(240, 40)),
        ],
      ),
    );
    expect(
      tester.getSize(find.byKey(TestStop.boxKey('square'))),
      const Size(100, 100),
    );
    expect(
      tester.getSize(find.byKey(TestStop.boxKey('wide'))),
      const Size(240, 40),
    );
    expect(TestStop.boxKey('wide'), isNot(TestStop.boxKey('square')));
    expect(TestStop.boxKey('wide'), TestStop.boxKey('wide'));
  });

  testWidgets('the child is drawn inside the box', (tester) async {
    await pumpNf(tester, const TestStop('play', child: Text('Play')));
    expect(
      find.descendant(
        of: find.byKey(TestStop.boxKey('play')),
        matching: find.text('Play'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('only a stop given autofocus takes focus when it appears', (
    tester,
  ) async {
    await pumpNf(
      tester,
      const Column(
        children: [TestStop('first'), TestStop('second', autofocus: true)],
      ),
    );
    expect(focusedStopId(), 'second');
    expect(_nodeOf(tester, 'first').hasFocus, isFalse);
  });

  testWidgets(
    'a focused stop is drawn focusedScale times as big around its centre, and its layout box stays',
    (tester) async {
      await pumpNf(
        tester,
        const Center(
          child: TestStop('play', focusedScale: 1.1, size: Size(100, 40)),
        ),
      );
      final box = find.byKey(TestStop.boxKey('play'));
      final node = _nodeOf(tester, 'play');
      final before = tester.getRect(box);
      final layout = node.rect;
      node.requestFocus();
      await tester.pumpAndSettle();
      final focused = tester.getRect(box);
      expect(focused.center, before.center);
      expect(focused.width, closeTo(110, 1e-9));
      expect(focused.height, closeTo(44, 1e-9));
      expect(node.rect, layout);
      node.unfocus();
      await tester.pumpAndSettle();
      expect(tester.getRect(box), before);
    },
  );

  testWidgets('a focused stop is drawn as it is unless it has a focusedScale', (
    tester,
  ) async {
    await pumpNf(
      tester,
      const Center(child: TestStop('play', autofocus: true)),
    );
    expect(
      tester.getRect(find.byKey(TestStop.boxKey('play'))).size,
      const Size(100, 100),
    );
  });

  testWidgets('OK, Enter and Space each call onActivate once', (tester) async {
    var calls = 0;
    await pumpNf(
      tester,
      TestStop('play', autofocus: true, onActivate: () => calls++),
    );
    for (final (i, key) in [
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
    ].indexed) {
      await tester.sendKeyEvent(key);
      expect(calls, i + 1, reason: key.keyLabel);
    }
  });

  testWidgets('a stop with no onActivate leaves the key to the actions above', (
    tester,
  ) async {
    var above = 0;
    await pumpNf(
      tester,
      Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              above++;
              return null;
            },
          ),
        },
        child: const TestStop('play', autofocus: true),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(above, 1);
  });
}
