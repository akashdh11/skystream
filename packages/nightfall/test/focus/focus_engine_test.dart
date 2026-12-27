import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/focus/focus_engine.dart'
    show focusPolicyOf, focusRegistryOf;
import 'package:sky_test/sky_test.dart';

Widget _grid() => ListView(
  children: [
    for (var r = 0; r < 3; r++)
      Row(
        children: [
          for (var c = 0; c < 3; c++)
            Padding(
              padding: const EdgeInsets.all(10),
              child: TestStop('r${r}c$c', autofocus: r == 0 && c == 0),
            ),
        ],
      ),
  ],
);

void main() {
  testWidgets('moves by the band and beam rules and stays at every edge', (
    tester,
  ) async {
    await pumpNf(tester, _grid(), preset: FormFactorPreset.tv);
    await press(tester, 'R');
    expectFocus('r0c1');
    await press(tester, 'D');
    expectFocus('r1c1');
    await press(tester, 'RR');
    expectFocus('r1c2');
    await press(tester, 'DD');
    expectFocus('r2c2');
    final offset = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    await press(tester, 'DR');
    expectFocus('r2c2');
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      offset,
    );
  });
  testWidgets('a press measures each box of the route once', (tester) async {
    await pumpNf(tester, _grid(), preset: FormFactorPreset.tv);
    await press(tester, 'D');
    expect(
      FocusEngine.of(tester.element(find.byType(ListView)))
          .debugLastPress
          .visited,
      9,
    );
  });
  testWidgets('stops that grow when focused keep the same moves', (
    tester,
  ) async {
    await pumpNf(
      tester,
      Column(
        children: [
          Row(
            children: [
              for (var c = 0; c < 2; c++)
                TestStop(
                  'a$c',
                  autofocus: c == 0,
                  focusedScale: 1.1,
                  size: const Size(120, 180),
                ),
            ],
          ),
          Row(
            children: [
              for (var c = 0; c < 2; c++)
                TestStop('b$c', focusedScale: 1.1, size: const Size(120, 180)),
            ],
          ),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    await press(tester, 'RD');
    expectFocus('b1');
    await press(tester, 'UL');
    expectFocus('a0');
  });
  testWidgets(
    'a dialog is its own route: arrows never reach the page behind it',
    (tester) async {
      await pumpNf(tester, _grid(), preset: FormFactorPreset.tv);
      unawaited(
        Navigator.of(tester.element(find.byType(ListView))).push(
          RawDialogRoute<void>(
            pageBuilder: (_, _, _) => const Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TestStop('ok', autofocus: true, size: Size(60, 40)),
                  TestStop('cancel', size: Size(60, 40)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await press(tester, 'RRDD');
      expectFocus('cancel');
    },
  );
  testWidgets('a field with its keyboard put away hands Down to the engine', (
    tester,
  ) async {
    final field = FocusNode(onKeyEvent: remoteTextFieldKeys);
    addTearDown(field.dispose);
    // TextField needs a Material ancestor (1D Ruling 23).
    await pumpNf(
      tester,
      Material(
        child: Column(
          children: [
            FocusStop(
              id: 'field',
              focusNode: field,
              child: TextField(focusNode: field, autofocus: true),
            ),
            const TestStop('below', size: Size(100, 40)),
          ],
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await press(tester, 'D');
    expectFocus('below');
  });
  testWidgets(
    'a node that is not a stop still moves by Flutter\'s own search',
    (tester) async {
      await pumpNf(
        tester,
        Column(
          children: [
            TextButton(
              autofocus: true,
              onPressed: () {},
              child: const Text('one'),
            ),
            TextButton(onPressed: () {}, child: const Text('two')),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      expect(
        FocusManager.instance.primaryFocus!.context!
            .findAncestorWidgetOfExactType<TextButton>()!
            .child,
        isA<Text>().having((t) => t.data, 'data', 'two'),
      );
    },
  );
  testWidgets('a focus inside a stop moves as that stop', (tester) async {
    final inner = FocusNode(debugLabel: 'inner');
    addTearDown(inner.dispose);
    await pumpNf(
      tester,
      Column(
        children: [
          TestStop(
            'card',
            size: const Size(200, 80),
            child: Focus(focusNode: inner, child: const SizedBox.expand()),
          ),
          const TestStop('below', size: Size(200, 80)),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    inner.requestFocus();
    await tester.pump();
    expectFocus('card');
    await press(tester, 'D');
    expectFocus('below');
    expect(
      FocusEngine.of(tester.element(find.byKey(TestStop.boxKey('below'))))
          .debugLastPress
          .visited,
      2,
      reason: 'the engine moved it, not Flutter\'s search',
    );
  });

  // The tests below pin what the brief states in prose and the seven above
  // leave open.

  testWidgets(
    'every route below the engine gets its policy: the first, a pushed one and a nested navigator\'s',
    (tester) async {
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('home', autofocus: true, size: Size(100, 40)),
            SizedBox(
              height: 200,
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => const TestStop('nested', size: Size(100, 40)),
                ),
              ),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final policy = _enginePolicy(tester);
      expect(policy, isA<SpatialTraversalPolicy>());
      expect(
        FocusTraversalGroup.maybeOfNode(_nodeOf(tester, 'home')),
        same(policy),
      );
      expect(
        FocusTraversalGroup.maybeOfNode(_nodeOf(tester, 'nested')),
        same(policy),
      );
      unawaited(
        Navigator.of(tester.element(find.byKey(TestStop.boxKey('home')))).push(
          MaterialPageRoute<void>(
            builder: (_) => const TestStop('pushed', size: Size(100, 40)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        FocusTraversalGroup.maybeOfNode(_nodeOf(tester, 'pushed')),
        same(policy),
      );
    },
  );

  testWidgets(
    'the engine publishes the policy it installs, for the groups below it to install as well',
    (tester) async {
      await pumpNf(
        tester,
        const TestStop('a', autofocus: true),
        preset: FormFactorPreset.tv,
      );
      final below = tester.element(find.byKey(TestStop.boxKey('a')));
      expect(focusPolicyOf(below), same(_enginePolicy(tester)));
      await tester.pumpWidget(const SizedBox(key: ValueKey('bare')));
      expect(
        focusPolicyOf(tester.element(find.byKey(const ValueKey('bare')))),
        isNull,
      );
    },
  );

  testWidgets(
    'with focus on a route\'s own scope, an arrow focuses the stop that registered first',
    (tester) async {
      // The stops register in the order they are built, which here is not the
      // order they stand in: the first sits between the other two.
      await pumpNf(
        tester,
        const Stack(
          children: [
            Positioned(top: 100, child: TestStop('first', size: Size(100, 40))),
            Positioned(top: 0, child: TestStop('top', size: Size(100, 40))),
            Positioned(
              top: 200,
              child: TestStop('bottom', size: Size(100, 40)),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
      expect(focusedStopId(), isNull);
      // Flutter's own search would take the highest stop going down, and would
      // go on down from the first.
      await press(tester, 'D');
      expectFocus('first');
    },
  );

  testWidgets(
    'a stop that cannot take focus, or is left out of traversal, is passed over and not measured',
    (tester) async {
      await pumpNf(
        tester,
        const Column(
          children: [
            TestStop('top', autofocus: true, size: Size(100, 40)),
            ExcludeFocus(child: TestStop('busy', size: Size(100, 40))),
            ExcludeFocusTraversal(
              child: TestStop('skipped', size: Size(100, 40)),
            ),
            TestStop('bottom', size: Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      expectFocus('bottom');
      expect(
        FocusEngine.of(tester.element(find.byKey(TestStop.boxKey('top'))))
            .debugLastPress
            .visited,
        2,
      );
    },
  );

  testWidgets(
    'an exact tie going down takes the end side: the right, and in right-to-left the left',
    (tester) async {
      // The row keeps left to right whatever the direction around it, so only
      // the tie rule changes.
      const page = Column(
        children: [
          TestStop('top', autofocus: true, size: Size(100, 40)),
          Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            children: [
              TestStop('left', size: Size(100, 40)),
              TestStop('right', size: Size(100, 40)),
            ],
          ),
        ],
      );
      for (final (direction, expected) in [
        (TextDirection.ltr, 'right'),
        (TextDirection.rtl, 'left'),
      ]) {
        await pumpNf(
          tester,
          page,
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        await press(tester, 'D');
        expectFocus(expected);
      }
    },
  );

  testWidgets(
    'with no Directionality above, the end of a tie is the right, as in left-to-right',
    (tester) async {
      // Nothing here needs a Directionality: the column centres its children
      // and the row says its own direction.
      await tester.pumpWidget(
        const FocusEngine(
          child: Column(
            children: [
              TestStop('top', autofocus: true, size: Size(100, 40)),
              Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.ltr,
                children: [
                  TestStop('left', size: Size(100, 40)),
                  TestStop('right', size: Size(100, 40)),
                ],
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(
        tester
            .element(find.byType(Column))
            .getInheritedWidgetOfExactType<Directionality>(),
        isNull,
      );
      FocusManager.instance.primaryFocus!.focusInDirection(
        TraversalDirection.down,
      );
      await tester.pump();
      expectFocus('right');
    },
  );

  testWidgets('stops that are in no route move among themselves', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: FocusEngine(
          child: Column(
            children: [
              TestStop('a', autofocus: true, size: Size(100, 40)),
              TestStop('b', size: Size(100, 40)),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expectFocus('a');
    expect(
      FocusManager.instance.primaryFocus!.focusInDirection(
        TraversalDirection.down,
      ),
      isTrue,
    );
    await tester.pump();
    expectFocus('b');
    expect(
      FocusEngine.of(tester.element(find.byType(Column)))
          .debugLastPress
          .visited,
      2,
    );
  });

  testWidgets(
    'the policy takes every press it moves for, and says so when focus stays',
    (tester) async {
      await pumpNf(
        tester,
        const Column(
          children: [
            TestStop('a', autofocus: true, size: Size(100, 40)),
            TestStop('b', size: Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final node = FocusManager.instance.primaryFocus!;
      final policy = FocusTraversalGroup.maybeOfNode(node)!;
      for (final direction in [
        TraversalDirection.up,
        TraversalDirection.left,
        TraversalDirection.right,
      ]) {
        expect(
          policy.inDirection(node, direction),
          isTrue,
          reason: '$direction',
        );
        await tester.pump();
        expectFocus('a');
      }
      expect(policy.inDirection(node, TraversalDirection.down), isTrue);
      await tester.pump();
      expectFocus('b');
    },
  );

  testWidgets(
    'a move is part of a run when a key repeat made it, or it came less than 150 ms after the last',
    (tester) async {
      await pumpNf(
        tester,
        Column(
          children: [
            for (var i = 0; i < 8; i++)
              TestStop('s$i', autofocus: i == 0, size: const Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final engine = FocusEngine.of(tester.element(find.byType(Column)));
      await press(tester, 'D', between: const Duration(milliseconds: 149));
      expect(engine.isRepeating, isFalse, reason: 'the first move');
      await press(tester, 'D', between: const Duration(milliseconds: 150));
      expect(engine.isRepeating, isTrue, reason: '149 ms after the first');
      await press(tester, 'D', between: const Duration(milliseconds: 400));
      expect(engine.isRepeating, isFalse, reason: '150 ms after the second');
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(engine.isRepeating, isFalse, reason: 'a key going down');
      await tester.sendKeyRepeatEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        engine.isRepeating,
        isTrue,
        reason: 'a key repeat, however long after the last move',
      );
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      await tester.pump(const Duration(milliseconds: 400));
      FocusManager.instance.primaryFocus!.focusInDirection(
        TraversalDirection.up,
      );
      expect(engine.isRepeating, isFalse, reason: 'a move once the key is up');
      await tester.pump();
      expectFocus('s4');
    },
  );

  testWidgets('the key watch never handles a key, and goes with its engine', (
    tester,
  ) async {
    await tester.pumpWidget(
      const FocusEngine(child: Focus(autofocus: true, child: SizedBox())),
    );
    await tester.pump();
    // Nothing below the engine uses these keys, so none is handled.
    expect(
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown),
      isFalse,
    );
    expect(
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown),
      isFalse,
    );
    expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown), isFalse);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyA), isFalse);

    final engine = FocusEngine.of(tester.element(find.byType(SizedBox)));
    final policy = _enginePolicy(tester);
    await tester.pumpWidget(const Focus(autofocus: true, child: SizedBox()));
    await tester.pump();
    // A watch left behind would see this repeat, and the old engine's next
    // press, its first, would count as part of a run.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
    policy.inDirection(
      FocusManager.instance.primaryFocus!,
      TraversalDirection.down,
    );
    expect(engine.isRepeating, isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
  });

  testWidgets('after the engine moves, Flutter\'s own search starts afresh', (
    tester,
  ) async {
    final top = FocusNode(debugLabel: 'top');
    final middle = FocusNode(debugLabel: 'middle');
    addTearDown(top.dispose);
    addTearDown(middle.dispose);
    await pumpNf(
      tester,
      Column(
        children: [
          TextButton(
            focusNode: top,
            onPressed: () {},
            child: const Text('top'),
          ),
          TextButton(
            focusNode: middle,
            autofocus: true,
            onPressed: () {},
            child: const Text('middle'),
          ),
          const TestStop('stop', size: Size(100, 40)),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    // Flutter's search, from a button in no stop, which remembers its path.
    await press(tester, 'D');
    expectFocus('stop');
    // The engine's: no stop lies above, so focus stays.
    await press(tester, 'U');
    expectFocus('stop');
    middle.requestFocus();
    await tester.pump();
    // Flutter's search again: on up from the middle button, not back down the
    // path it remembered.
    await press(tester, 'U');
    expect(top.hasPrimaryFocus, isTrue);
  });

  testWidgets(
    'the policy focuses through its requestFocusCallback, asking Flutter\'s alignment for the direction',
    (tester) async {
      await pumpNf(
        tester,
        const Column(
          children: [
            TestStop('top', size: Size(100, 40)),
            TestStop('a', autofocus: true, size: Size(100, 40)),
            TestStop('b', size: Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final requested = <(String?, ScrollPositionAlignmentPolicy?)>[];
      final policy = SpatialTraversalPolicy(
        focusRegistryOf(tester.element(find.byKey(TestStop.boxKey('a'))))!,
        requestFocusCallback: (
          node, {
          alignmentPolicy,
          alignment,
          duration,
          curve,
        }) => requested.add((FocusStop.idOf(node), alignmentPolicy)),
      );
      final node = FocusManager.instance.primaryFocus!;
      expect(policy.inDirection(node, TraversalDirection.down), isTrue);
      expect(policy.inDirection(node, TraversalDirection.up), isTrue);
      expect(policy.inDirection(node, TraversalDirection.left), isTrue);
      expect(requested, [
        ('b', ScrollPositionAlignmentPolicy.keepVisibleAtEnd),
        ('top', ScrollPositionAlignmentPolicy.keepVisibleAtStart),
      ]);
      await tester.pump();
      expectFocus('a');
    },
  );

  testWidgets('a stop moved to out of view is scrolled into it', (
    tester,
  ) async {
    await pumpNf(
      tester,
      ListView(
        children: [
          for (var i = 0; i < 10; i++)
            TestStop('row$i', autofocus: i == 0, size: const Size(400, 100)),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    // Row 6 lies at 600 to 700, below the 540 dp of the view.
    await press(tester, 'DDDDDD');
    expectFocus('row6');
    final row6 = tester.getRect(find.byKey(TestStop.boxKey('row6')));
    expect(row6.top >= 0 && row6.bottom <= 540, isTrue, reason: '$row6');
    await press(tester, 'UUUUUU');
    expectFocus('row0');
    expect(tester.getRect(find.byKey(TestStop.boxKey('row0'))).top, 0);
  });

  testWidgets(
    'a stop in a route hidden behind an opaque one has no box to measure, and its press stays',
    (tester) async {
      await pumpNf(
        tester,
        Navigator(
          pages: const [
            MaterialPage<void>(
              key: ValueKey('below'),
              child: Column(
                children: [
                  TestStop('a1', size: Size(100, 40)),
                  TestStop('a2', size: Size(100, 40)),
                ],
              ),
            ),
            MaterialPage<void>(
              key: ValueKey('top'),
              child: TestStop('b', size: Size(100, 40)),
            ),
          ],
          onDidRemovePage: (_) {},
        ),
        preset: FormFactorPreset.tv,
      );
      final a1 = find.byKey(TestStop.boxKey('a1'), skipOffstage: false);
      Focus.of(tester.element(a1)).requestFocus();
      await tester.pump();
      expectFocus('a1');
      await press(tester, 'D');
      expectFocus('a1');
      expect(
        FocusEngine.of(tester.element(a1)).debugLastPress.visited,
        0,
        reason: 'nothing below the opaque route has been laid out',
      );
    },
  );

  testWidgets('a focus inside nested stops moves as the nearest of them', (
    tester,
  ) async {
    await pumpNf(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: TestStop(
          'outer',
          size: Size(300, 100),
          child: Row(
            children: [TestStop('inner', autofocus: true), TestStop('next')],
          ),
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    expectFocus('inner');
    // From the outer stop nothing lies to the right; from the inner one, the
    // next one does.
    await press(tester, 'R');
    expectFocus('next');
  });

  // The tests below pin rules the review asked for (1D Ruling 26).

  testWidgets(
    'Left and Up from a dialog, toward the page behind it, stay in the dialog',
    (tester) async {
      await pumpNf(tester, _grid(), preset: FormFactorPreset.tv);
      unawaited(
        Navigator.of(tester.element(find.byType(ListView))).push(
          RawDialogRoute<void>(
            pageBuilder: (_, _, _) => const Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TestStop('ok', autofocus: true, size: Size(60, 40)),
                  TestStop('cancel', size: Size(60, 40)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The page's bottom row (250 to 350) shares the band of 'ok' (250 to
      // 290), so one root for both routes would move there.
      await press(tester, 'L');
      expectFocus('ok');
      await press(tester, 'U');
      expectFocus('ok');
    },
  );

  testWidgets('a tie in every measure goes to the stop registered first', (
    tester,
  ) async {
    await pumpNf(
      tester,
      const Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: TestStop('top', autofocus: true, size: Size(100, 40)),
          ),
          Positioned(
            left: 0,
            top: 100,
            child: TestStop('first', size: Size(100, 40)),
          ),
          Positioned(
            left: 0,
            top: 100,
            child: TestStop('second', size: Size(100, 40)),
          ),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    await press(tester, 'D');
    expectFocus('first');
  });

  testWidgets(
    'with focus on a route\'s own scope, a first stop that cannot take focus is passed over',
    (tester) async {
      await pumpNf(
        tester,
        const Column(
          children: [
            ExcludeFocus(child: TestStop('busy', size: Size(100, 40))),
            TestStop('next', size: Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
      await press(tester, 'D');
      expectFocus('next');
    },
  );

  testWidgets(
    'a route whose first stop sits in a nested focus scope still knows its own scope',
    (tester) async {
      // As in the test of a route's own scope above, the first stop is not the
      // highest, so Flutter's own search would go elsewhere.
      await pumpNf(
        tester,
        const Stack(
          children: [
            Positioned(
              top: 100,
              child: FocusScope(child: TestStop('first', size: Size(100, 40))),
            ),
            Positioned(top: 0, child: TestStop('top', size: Size(100, 40))),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final routeScope = FocusManager.instance.primaryFocus!;
      expect(routeScope, isA<FocusScopeNode>());
      final first = tester.element(find.byKey(TestStop.boxKey('first')));
      expect(FocusScope.of(first), isNot(same(routeScope)));
      final registry = focusRegistryOf(first)!;
      expect(
        registry.rootWithScope(routeScope),
        same(registry.rootOf(ModalRoute.of(first))),
      );
      await press(tester, 'D');
      expectFocus('first');
    },
  );

  testWidgets(
    'on entering a route, Flutter\'s own search starts afresh as well',
    (tester) async {
      final top = FocusNode(debugLabel: 'top');
      final button = FocusNode(debugLabel: 'button');
      addTearDown(top.dispose);
      addTearDown(button.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            TextButton(
              focusNode: top,
              onPressed: () {},
              child: const Text('top'),
            ),
            TextButton(
              focusNode: button,
              autofocus: true,
              onPressed: () {},
              child: const Text('button'),
            ),
            const TestStop('stop', size: Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      // Flutter's search, from a button in no stop, which remembers its path.
      await press(tester, 'D');
      expectFocus('stop');
      // Focus goes back to the route's own scope, and an arrow enters the
      // route: the engine's way.
      FocusManager.instance.primaryFocus!.unfocus(
        disposition: UnfocusDisposition.scope,
      );
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
      await press(tester, 'D');
      expectFocus('stop');
      button.requestFocus();
      await tester.pump();
      // Flutter's search again: on up from the button, not back down the path
      // it remembered.
      await press(tester, 'U');
      expect(top.hasPrimaryFocus, isTrue);
    },
  );

  // A press from a stop with no box (Ruling 3B-30; 1D's d18). A group round
  // the navigator, as the app's rail is, hears every press that reaches the
  // edge rule: a press used up before it moved never does.

  testWidgets(
    'a press from a focused stop kept alive offscreen reveals it and stays, and the next press moves from its box',
    (tester) async {
      // Left to right, where the reveal of a single press glides, and right
      // to left under Reduce Motion, where it jumps.
      for (final (direction, reduceMotion) in const [
        (TextDirection.ltr, false),
        (TextDirection.rtl, true),
      ]) {
        final why = reduceMotion ? '$direction, Reduce Motion' : '$direction';
        final edges = <TraversalDirection>[];
        await pumpNf(
          tester,
          ListView(
            children: [
              for (var i = 0; i < 30; i++)
                _KeptAlive(
                  TestStop(
                    'c$i',
                    autofocus: i == 0,
                    size: const Size(400, 100),
                  ),
                ),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
          reduceMotion: reduceMotion,
          around: (navigator) => _edgeSpy(edges, navigator),
        );
        expectFocus('c0');
        // A pointer drag scrolls c0 out of the view and its cache. The list
        // keeps it, and Flutter gives a child it keeps alive offscreen a zero
        // paint transform, through which it measures as no box (1D Ruling
        // 54).
        await tester.drag(find.byType(ListView), const Offset(0, -1000));
        await tester.pumpAndSettle();
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position;
        expect(position.pixels, greaterThan(400), reason: why);
        final context = tester.element(find.byType(ListView));
        final registry = focusRegistryOf(context)!;
        final c0 = registry.rootOf(ModalRoute.of(context))!.stopWithId('c0')!;
        // An entry, so the presses below keep their own timing.
        registry.beginEntry();
        expect(registry.boxOf(c0), isNull, reason: 'kept alive offscreen');
        expect(c0.node.context!.mounted, isTrue, reason: why);
        expectFocus('c0');

        await press(tester, 'D');
        expectFocus('c0');
        expect(
          FocusEngine.of(context).debugLastPress,
          FocusPressStats(visited: 1, reveals: 1, jumped: reduceMotion),
          reason: '$why: one reveal of the stop it measured',
        );
        if (reduceMotion) expect(position.pixels, 0, reason: '$why: a jump');
        await tester.pumpAndSettle();
        expect(position.pixels, 0, reason: why);
        expectFocus('c0');
        expect(
          edges,
          isEmpty,
          reason: '$why: the press never reached the edge rule',
        );

        await press(tester, 'D');
        expectFocus('c1');
        expect(edges, isEmpty, reason: why);
      }
    },
  );

  testWidgets('a press from a stop whose context has gone is lost, as before', (
    tester,
  ) async {
    // A press from the primary focus always comes from a stop in the tree, so
    // the policy is asked directly, for a stop whose node is attached to no
    // Focus: it has no context to reveal or to measure.
    final edges = <TraversalDirection>[];
    await pumpNf(
      tester,
      const Column(
        children: [
          TestStop('a', autofocus: true, size: Size(100, 40)),
          TestStop('b', size: Size(100, 40)),
        ],
      ),
      preset: FormFactorPreset.tv,
      around: (navigator) => _edgeSpy(edges, navigator),
    );
    final context = tester.element(find.byKey(TestStop.boxKey('a')));
    final registry = focusRegistryOf(context)!;
    final shell = registry.rootOf(null)!.groupWithId('shell')!;
    final gone = FocusNode();
    addTearDown(gone.dispose);
    final holder = Object();
    registry.register(
      node: gone,
      id: 'gone',
      route: ModalRoute.of(context),
      context: context,
      holder: holder,
      group: shell,
    );
    addTearDown(() => registry.release(gone, holder));
    expect(gone.context, isNull);

    final policy = focusPolicyOf(context)!;
    for (final direction in TraversalDirection.values) {
      expect(policy.inDirection(gone, direction), isTrue, reason: '$direction');
      await tester.pump();
      expect(
        FocusEngine.of(context).debugLastPress,
        const FocusPressStats(visited: 0, reveals: 0, jumped: false),
        reason: '$direction',
      );
    }
    expect(edges, isEmpty, reason: 'a lost press never reaches the edge rule');
    expectFocus('a');
  });

  // d20 (Ruling 3B-31; Ruling 3B-33, M7): a request to enter a group whose
  // remembered stop a scroll unmounted waits for that stop alone.

  testWidgets(
    "an entry by requestEntry that meets an unmounted remembered card leaves one waiting entry, not the engine's group wait as well",
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(30);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      final asked = <int>[];
      await pumpNf(
        tester,
        _lazyCards(controller, count, asked),
        preset: FormFactorPreset.tv,
      );
      // c12 focused, then `above`, then a scroll back that unmounts c12.
      await press(tester, 'D${'R' * 12}');
      expectFocus('c12');
      await press(tester, 'U');
      controller.jumpTo(0);
      await tester.pump();
      expect(find.byKey(TestStop.boxKey('c12')), findsNothing);
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('above'))),
      );

      // The request brings c12 back, waits, and lands once the frame has
      // mounted it.
      expect(engine.requestEntry('cards'), isFalse);
      expect(asked, [12]);
      await tester.pump();
      expectFocus('c12');

      // Again, and the cards go in the frame the entry waits for: the one
      // entry waits its frame, finds no first stop either, and ends.
      await press(tester, 'U');
      expectFocus('above');
      controller.jumpTo(0);
      await tester.pump();
      expect(engine.requestEntry('cards'), isFalse);
      expect(asked, [12, 12]);
      count.value = 0;
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      expect(asked, [12, 12], reason: 'nothing asks again, frame by frame');
      expectFocus('above');
      // Cards that mount later take nothing: no group wait was left beside
      // it to land on them.
      count.value = 30;
      await tester.pump();
      await tester.pump();
      expect(asked, [12, 12]);
      expectFocus('above');
    },
  );

  // Beyond the brief: cancelEntry drops whatever entry waits, the one that
  // waits for a stop brought back included.
  testWidgets(
    'cancelEntry drops an entry waiting for a remembered card brought back',
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(30);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      final asked = <int>[];
      await pumpNf(
        tester,
        _lazyCards(controller, count, asked),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D${'R' * 12}');
      await press(tester, 'U');
      controller.jumpTo(0);
      await tester.pump();
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('above'))),
      );
      expect(engine.requestEntry('cards'), isFalse);
      engine.cancelEntry();
      await tester.pump();
      await tester.pump();
      expect(asked, [12]);
      expect(
        find.byKey(TestStop.boxKey('c12')),
        findsOneWidget,
        reason: 'brought back all the same',
      );
      expectFocus('above');
    },
  );

  // Beyond the brief: the entry waits for one frame, which it asks for, so it
  // ends on a screen at rest, where nothing else would draw one.
  testWidgets(
    'an entry waiting for a card brought back asks for the frame it waits for, and ends on a screen at rest',
    (tester) async {
      final count = ValueNotifier<int>(6);
      addTearDown(count.dispose);
      final asked = <int>[];
      await pumpNf(
        tester,
        _rowOfCards(count, asked),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DRRRRU');
      expectFocus('above');
      // c4 leaves, and the screen comes to rest.
      count.value = 2;
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('above'))),
      );
      // The group's revealOrder scrolls nothing: the wait alone asks.
      expect(engine.requestEntry('cards'), isFalse);
      expect(
        [asked, tester.binding.hasScheduledFrame],
        [
          [4],
          isTrue,
        ],
      );
      await tester.pump();
      expectFocus('c0');
    },
  );

  // Beyond the brief: a route covered while the entry waits keeps the focus
  // that its cover took, and the entry lands nothing behind it.
  testWidgets(
    'an entry waiting for a card brought back lands nothing once a dialog covers its route',
    (tester) async {
      final count = ValueNotifier<int>(6);
      addTearDown(count.dispose);
      final asked = <int>[];
      await pumpNf(
        tester,
        _rowOfCards(count, asked),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DRRRRU');
      count.value = 2;
      await tester.pump();
      // Down asks for c4, which mounts again in the frame the entry waits
      // for; a dialog opens in that same frame.
      await tester.sendKeyEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      count.value = 6;
      unawaited(
        Navigator.of(tester.element(find.byKey(TestStop.boxKey('above')))).push(
          RawDialogRoute<void>(
            pageBuilder: (_, _, _) => const Center(
              child: TestStop('ok', autofocus: true, size: Size(60, 40)),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(asked, [4]);
      expectFocus('ok');
      await tester.pumpAndSettle();
      expectFocus('ok');
    },
  );

  // Beyond the brief: an entry never lands outside the group it entered (1D
  // Ruling 3), the one that waits for a stop included.
  testWidgets(
    "an entry waiting for a card brought back lands on it only in its own group: a stop of that id mounting in another gives way to the group's first",
    (tester) async {
      final moved = ValueNotifier<bool?>(false);
      addTearDown(moved.dispose);
      final asked = <int>[];
      const c4 = TestStop('c4', order: 4, size: Size(80, 80));
      // c4 sits in `cards` while [moved] is false, in no group while it is
      // null, and in `other` while it is true.
      await pumpNf(
        tester,
        ValueListenableBuilder<bool?>(
          valueListenable: moved,
          builder: (_, at, _) => Column(
            children: [
              const TestStop('above', autofocus: true, size: Size(100, 40)),
              FocusGroup(
                id: 'cards',
                kind: FocusGroupKind.row,
                revealOrder: asked.add,
                child: Row(
                  children: [
                    for (var i = 0; i < 4; i++)
                      TestStop('c$i', order: i, size: const Size(80, 80)),
                    if (at == false) c4,
                  ],
                ),
              ),
              FocusGroup(
                id: 'other',
                kind: FocusGroupKind.row,
                child: Row(
                  children: [
                    const TestStop('o0', order: 0, size: Size(80, 80)),
                    if (at == true) c4,
                  ],
                ),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DRRRRU');
      expectFocus('above');
      moved.value = null;
      await tester.pump();
      // Down asks `cards` for c4, which mounts in `other` in the frame the
      // entry waits for.
      await tester.sendKeyEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      moved.value = true;
      await tester.pump();
      expect(asked, [4]);
      expectFocus('c0');
    },
  );

  // Fix round 1 (Ruling 3B-38, I1): an entry that waits for a card is
  // checked after a frame of its own, the next one, whatever else is checked
  // after the frame it began in (the review's probe R7).
  testWidgets(
    'a request that brings a card back after a frame lands on it once the next frame has laid it out, though a group wait is checked after that same frame',
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(30);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      final asked = <int>[];
      await pumpNf(
        tester,
        _lazyCards(
          controller,
          count,
          asked,
          after: const FocusGroup(
            id: 'empty',
            kind: FocusGroupKind.row,
            child: SizedBox(width: 10, height: 10),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D${'R' * 12}');
      await press(tester, 'U');
      controller.jumpTo(0);
      await tester.pump();
      expect(find.byKey(TestStop.boxKey('c12')), findsNothing);
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('above'))),
      );
      // A request for a group with no stop waits, checked after each frame.
      expect(engine.requestEntry('empty'), isFalse);
      // After the next frame, a hand-off through afterFrameFocus asks for
      // `cards` in the microtasks after the frame after it, where the group
      // wait is checked again.
      bool? said;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => afterFrameFocus(
          () => said = engine.requestEntry('cards'),
          requestFrame: true,
        ),
      );
      tester.binding.scheduleFrame();
      final offsets = _offsetsOf(controller);
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      // The request brought c12 back, and its entry landed once a frame had
      // laid it out: the row keeps its jump.
      expect(
        [said, asked, focusedStopId(), offsets],
        [
          false,
          [12],
          'c12',
          [1200.0],
        ],
      );
    },
  );

  // Fix round 1 (Ruling 3B-38, I1): of entries waiting for cards, only the
  // latest is landed, by its own check.
  testWidgets(
    "of two entries waiting for cards, the later lands: the earlier one's check, due after the same frame, leaves it to its own",
    (tester) async {
      final a = ScrollController();
      final b = ScrollController();
      final count = ValueNotifier<int>(30);
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      addTearDown(count.dispose);
      final askedA = <int>[];
      final askedB = <int>[];
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('above', autofocus: true, size: Size(100, 40)),
            _lazyRow('a', 'a', a, count, askedA),
            _lazyRow('b', 'b', b, count, askedB),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      // Each row remembers its card 12; both scroll back and let it go.
      await press(tester, 'D${'R' * 12}D${'R' * 12}UU');
      expectFocus('above');
      a.jumpTo(0);
      b.jumpTo(0);
      await tester.pump();
      expect(
        [
          find.byKey(TestStop.boxKey('a12')),
          find.byKey(TestStop.boxKey('b12')),
        ],
        [findsNothing, findsNothing],
      );
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('above'))),
      );
      // Down asks `a` for a12, and its check is due after the next frame. A
      // request for `b`, made in that frame's microtasks before the check,
      // asks `b` for b12 and takes the entry's place.
      bool? said;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => scheduleMicrotask(() => said = engine.requestEntry('b')),
      );
      await tester.sendKeyEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      final offsetsB = _offsetsOf(b);
      await tester.pump();
      await tester.pump();
      // a12's check left b12's entry alone, which landed after the frame
      // that laid it out: `b` keeps its jump.
      expect(
        [said, askedA, askedB, focusedStopId(), offsetsB],
        [
          false,
          [12],
          [12],
          'b12',
          [1200.0],
        ],
      );
    },
  );

  // Fix round 1 (Ruling 3B-38, M1): a group with nothing to enter brings
  // nothing back, so a request waits for its content, as for any group (the
  // review's probe R8).
  testWidgets(
    'a request to enter a row that is reloading waits for its cards, then brings back its remembered card and lands on it',
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(30);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      final asked = <int>[];
      await pumpNf(
        tester,
        _lazyCards(controller, count, asked),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D${'R' * 12}');
      await press(tester, 'U');
      controller.jumpTo(0);
      await tester.pump();
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('above'))),
      );
      // The row reloads, empty, and the request waits.
      count.value = 0;
      await tester.pump();
      expect(engine.requestEntry('cards'), isFalse);
      await tester.pump();
      await tester.pump();
      expect([asked, focusedStopId()], [isEmpty, 'above']);
      // The cards come. After that frame the request enters the row, which
      // brings c12 back; it lands after the frame that lays c12 out.
      count.value = 30;
      await tester.pump();
      expect(
        [asked, focusedStopId()],
        [
          [12],
          'above',
        ],
      );
      await tester.pump();
      expect([focusedStopId(), controller.offset], ['c12', 1200]);
    },
  );

  // Fix round 1 (Ruling 3B-38, M4): an entry that waits for a card takes the
  // place of a request still waiting (the review's probe R10).
  testWidgets(
    "an entry that waits for a card takes the place of a request still waiting: a stop that mounts later in that request's group takes nothing",
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(30);
      final filled = ValueNotifier<bool>(false);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      addTearDown(filled.dispose);
      final asked = <int>[];
      await pumpNf(
        tester,
        _lazyCards(
          controller,
          count,
          asked,
          after: FocusGroup(
            id: 'later',
            kind: FocusGroupKind.row,
            child: ValueListenableBuilder<bool>(
              valueListenable: filled,
              builder: (_, f, _) => f
                  ? const TestStop('l0', order: 0, size: Size(80, 40))
                  : const SizedBox(width: 10, height: 40),
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D${'R' * 12}');
      await press(tester, 'U');
      controller.jumpTo(0);
      await tester.pump();
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('above'))),
      );
      // A request for `later`, which has no stop yet, waits.
      expect(engine.requestEntry('later'), isFalse);
      // Down brings c12 back, its entry taking the request's place, and lands.
      await press(tester, 'D');
      expect(
        [asked, focusedStopId()],
        [
          [12],
          'c12',
        ],
      );
      // `later` fills, and nothing moves focus there.
      filled.value = true;
      await tester.pump();
      await tester.pump();
      expectFocus('c12');
    },
  );

  // Plan 3B, Ruling 3B-44: an app's own wait to give focus ends on the
  // engine's count of keys, as the engine's waits do.
  testWidgets(
    'keyDowns counts each key going down, Back, OK and Menu included, but never a repeat, nor a volume or mute key',
    (tester) async {
      await pumpNf(
        tester,
        const TestStop('a', autofocus: true),
        preset: FormFactorPreset.tv,
      );
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('a'))),
      );
      final start = engine.keyDowns;
      // OK held: one key going down, whatever its repeats.
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.select,
        platform: 'android',
      );
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(
          LogicalKeyboardKey.select,
          platform: 'android',
        );
      }
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.select,
        platform: 'android',
      );
      expect(engine.keyDowns, start + 1);
      // The keys that set the device count for nothing (1D Ruling 52).
      for (final key in [
        LogicalKeyboardKey.audioVolumeUp,
        LogicalKeyboardKey.audioVolumeDown,
        LogicalKeyboardKey.audioVolumeMute,
      ]) {
        await tester.sendKeyEvent(key, platform: 'android');
      }
      expect(engine.keyDowns, start + 1);
      // An arrow and Menu count, and so does Back: its key alone, as a remote
      // sends it, with no route to pop.
      await press(tester, 'DM');
      expect(engine.keyDowns, start + 3);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.goBack,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.escape,
      );
      expect(engine.keyDowns, start + 4);
    },
  );

  testWidgets("a Back that the system sends without a key counts as one, before the app's "
      'router hears of it', (tester) async {
    late FocusEngineController engine;
    final heard = <int>[];
    final router = _TakesBack(
      onBack: () => heard.add(engine.keyDowns),
      child: Builder(
        builder: (context) {
          engine = FocusEngine.of(context);
          return const TestStop('a', autofocus: true);
        },
      ),
    );
    addTearDown(router.dispose);
    await pumpNfRouter(
      tester,
      (_) => RouterConfig<Object>(
        routerDelegate: router,
        backButtonDispatcher: RootBackButtonDispatcher(),
      ),
      preset: FormFactorPreset.tv,
    );
    final start = engine.keyDowns;
    await press(tester, 'B', systemBack: true);
    expect(heard, [start + 1]);
    expect(engine.keyDowns, start + 1);
  });

  // Plan 3B, Ruling 3B-54 (R2-M1, as Ruling 3B-67 rules it): an app's own wait
  // reads a route as the engine's waits do: current, and so is every route
  // around it. It reads the route itself, so a route with no stop, which the
  // registry keeps no root for, answers as one with stops does.
  testWidgets(
    "isShown tells a route the viewer moves in, as the engine's waits read it: not under a page of its navigator, nor under a dialog or a page sliding in on the navigator around it, with a stop on the route or none",
    (tester) async {
      for (final stop in [true, false]) {
        await pumpNf(
          tester,
          Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => stop
                  ? const TestStop('inner', autofocus: true)
                  : const SizedBox.expand(key: ValueKey('inner')),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(
          stop
              ? find.byKey(TestStop.boxKey('inner'))
              : find.byKey(const ValueKey('inner')),
        );
        final why = stop ? 'a stop on the route' : 'no stop on the route';
        final engine = FocusEngine.of(context);
        final route = ModalRoute.of(context)!;
        expect(engine.isShown(route), isTrue, reason: why);
        expect(engine.isShown(null), isTrue, reason: 'in no route');
        const over = Center(child: TestStop('over', autofocus: true));

        // A page over it on its own navigator: not current there.
        final navigator = Navigator.of(context);
        unawaited(
          navigator.push(MaterialPageRoute<void>(builder: (_) => over)),
        );
        await tester.pump();
        expect(engine.isShown(route), isFalse, reason: '$why, its page');
        navigator.pop();
        await tester.pumpAndSettle();
        expect(engine.isShown(route), isTrue, reason: why);

        // A dialog on the navigator around it: the route stays current in its
        // own, and is not shown.
        final root = Navigator.of(context, rootNavigator: true);
        unawaited(
          root.push(RawDialogRoute<void>(pageBuilder: (_, _, _) => over)),
        );
        await tester.pumpAndSettle();
        expect(route.isCurrent, isTrue, reason: why);
        expect(engine.isShown(route), isFalse, reason: '$why, a dialog');
        root.pop();
        await tester.pumpAndSettle();
        expect(engine.isShown(route), isTrue, reason: why);

        // A page sliding in on the navigator around it, once a frame has seen
        // it: the route under it still shows.
        unawaited(root.push(MaterialPageRoute<void>(builder: (_) => over)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(route.isCurrent, isTrue, reason: why);
        expect(engine.isShown(route), isFalse, reason: '$why, a page');
        await tester.pumpAndSettle();
        root.pop();
        await tester.pumpAndSettle();
        expect(engine.isShown(route), isTrue, reason: why);
      }
    },
  );

  // Plan 3T, Task 3T-1 (Ruling 3T-5): requestEntryNear enters a group as a
  // press from a stop enters a nearest group. U3's two columns ask it for the
  // line, or the key, at the height focus leaves from (TVN-15). Each case
  // runs in both directions; the end side is Right in left-to-right text and
  // Left in right-to-left.

  testWidgets(
    "requestEntryNear enters a group as a press from the stop that way enters a nearest group, whatever the group's own entry",
    (tester) async {
      // Keys k0 to k2 down the start side, and t0 to t2 down the end side in
      // `target`, a panel entered by [entry].
      Widget page(FocusEntry entry) => Row(
        children: [
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TestStop('k0', size: Size(100, 100)),
              TestStop('k1', size: Size(100, 100)),
              TestStop('k2', autofocus: true, size: Size(100, 100)),
            ],
          ),
          const SizedBox(width: 40),
          FocusGroup(
            id: 'target',
            kind: FocusGroupKind.panel,
            entry: entry,
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TestStop('t0', size: Size(100, 100)),
                TestStop('t1', size: Size(100, 100)),
                TestStop('t2', size: Size(100, 100)),
              ],
            ),
          ),
        ],
      );
      for (final direction in TextDirection.values) {
        final end = _endOf(direction);
        // The end side, pressed from k2, enters a nearest group on t2, the
        // stop in k2's band.
        await pumpNf(
          tester,
          page(FocusEntry.nearest),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        await press(tester, _keyOf(end));
        expect(focusedStopId(), 't2', reason: '${direction.name}: the press');
        // A group whose own entry is its first, t0, or the stop it
        // remembers, t1: requestEntryNear lands on t2 all the same.
        for (final (entry, own) in const [
          (FocusEntry.first, 't0'),
          (FocusEntry.remembered, 't1'),
        ]) {
          final why = '${direction.name}, ${entry.name}';
          await pumpNf(
            tester,
            page(entry),
            preset: FormFactorPreset.tv,
            textDirection: direction,
          );
          final engine = FocusEngine.of(
            tester.element(find.byKey(TestStop.boxKey('k2'))),
          );
          await _focusOn(tester, 't1');
          await _focusOn(tester, 'k2');
          expect(engine.requestEntry('target'), isTrue, reason: why);
          await tester.pump();
          expect(focusedStopId(), own, reason: '$why: its own entry');
          await _focusOn(tester, 'k2');
          expect(
            engine.requestEntryNear(
              'target',
              from: _nodeOf(tester, 'k2'),
              direction: end,
            ),
            isTrue,
            reason: why,
          );
          await tester.pump();
          expect(focusedStopId(), 't2', reason: why);
        }
      }
    },
  );

  testWidgets(
    "below the group's own level, requestEntryNear enters a nested group by that group's own rule: a remembered group on its remembered stop, a first group on its first",
    (tester) async {
      // A row of three stops, `<id>0` to `<id>2` from the start, entered by
      // [entry].
      Widget row(String id, FocusEntry entry) => FocusGroup(
        id: id,
        kind: FocusGroupKind.row,
        entry: entry,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              TestStop('$id$i', size: const Size(100, 100)),
          ],
        ),
      );
      for (final direction in TextDirection.values) {
        // `target`, a panel at the start side, holds the rows r, f and n
        // under one another; k0 to k2 down the end side, one at each row's
        // height, ask from the end, where each row's nearest stop is its
        // last.
        await pumpNf(
          tester,
          Row(
            children: [
              FocusGroup(
                id: 'target',
                kind: FocusGroupKind.panel,
                entry: FocusEntry.first,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    row('r', FocusEntry.remembered),
                    row('f', FocusEntry.first),
                    row('n', FocusEntry.nearest),
                  ],
                ),
              ),
              const SizedBox(width: 40),
              const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TestStop('k0', autofocus: true, size: Size(100, 100)),
                  TestStop('k1', size: Size(100, 100)),
                  TestStop('k2', size: Size(100, 100)),
                ],
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('k0'))),
        );
        // The remembered row last had r1, its middle stop.
        await _focusOn(tester, 'r1');
        for (final (key, expected) in const [
          ('k0', 'r1'), // remembered: its remembered stop
          ('k1', 'f0'), // first: its first
          ('k2', 'n2'), // nearest: by the same press, its nearest
        ]) {
          final why = '${direction.name}, from $key';
          await _focusOn(tester, key);
          expect(
            engine.requestEntryNear(
              'target',
              from: _nodeOf(tester, key),
              direction: _startOf(direction),
            ),
            isTrue,
            reason: why,
          );
          await tester.pump();
          expect(focusedStopId(), expected, reason: why);
        }
      }
    },
  );

  testWidgets(
    "with no child that way, requestEntryNear takes the child whose centre lies nearest the stop's",
    (tester) async {
      // `from` sits at the end side above `target`'s row, over t2: no child
      // lies at its end side, nor above it.
      for (final direction in TextDirection.values) {
        await pumpNf(
          tester,
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TestStop('from', autofocus: true, size: Size(100, 100)),
                SizedBox(height: 40),
                FocusGroup(
                  id: 'target',
                  kind: FocusGroupKind.panel,
                  entry: FocusEntry.first,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 100,
                    children: [
                      TestStop('t0', size: Size(100, 100)),
                      TestStop('t1', size: Size(100, 100)),
                      TestStop('t2', size: Size(100, 100)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('from'))),
        );
        for (final side in [_endOf(direction), TraversalDirection.up]) {
          final why = '${direction.name}, ${side.name}';
          await _focusOn(tester, 'from');
          expect(
            engine.requestEntryNear(
              'target',
              from: _nodeOf(tester, 'from'),
              direction: side,
            ),
            isTrue,
            reason: why,
          );
          await tester.pump();
          expect(focusedStopId(), 't2', reason: why);
        }
      }
    },
  );

  testWidgets(
    "requestEntryNear answers false and focuses nothing when the group has no stop that can take focus, or isn't built",
    (tester) async {
      final built = ValueNotifier<bool>(false);
      addTearDown(built.dispose);
      for (final direction in TextDirection.values) {
        built.value = false;
        await pumpNf(
          tester,
          Row(
            children: [
              const TestStop('from', autofocus: true, size: Size(100, 100)),
              // Stops that can't take focus.
              const FocusGroup(
                id: 'unfocusable',
                kind: FocusGroupKind.panel,
                child: ExcludeFocus(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TestStop('x0', size: Size(100, 100)),
                      TestStop('x1', size: Size(100, 100)),
                    ],
                  ),
                ),
              ),
              // No stop at all.
              const FocusGroup(
                id: 'empty',
                kind: FocusGroupKind.panel,
                child: SizedBox(width: 100, height: 100),
              ),
              // A group not built yet.
              ValueListenableBuilder<bool>(
                valueListenable: built,
                builder: (_, b, _) => b
                    ? const FocusGroup(
                        id: 'later',
                        kind: FocusGroupKind.panel,
                        child: TestStop('l0', size: Size(100, 100)),
                      )
                    : const SizedBox(width: 100, height: 100),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('from'))),
        );
        expect(stopNode('x0')!.canRequestFocus, isFalse);
        // `later` last: a request after it would take the place of any wait
        // for it, and the check below would see none (plan 3T, Ruling 3T-29).
        for (final id in ['unfocusable', 'empty', 'missing', 'later']) {
          final why = '${direction.name}: $id';
          expect(
            engine.requestEntryNear(
              id,
              from: _nodeOf(tester, 'from'),
              direction: _endOf(direction),
            ),
            isFalse,
            reason: why,
          );
          await tester.pump();
          expect(focusedStopId(), 'from', reason: why);
        }
        // It never waits: `later`, built now, takes nothing.
        built.value = true;
        for (var i = 0; i < 3; i++) {
          await tester.pump();
        }
        expect(find.byKey(TestStop.boxKey('l0')), findsOneWidget);
        expect(focusedStopId(), 'from', reason: '${direction.name}: no wait');
      }
    },
  );

  testWidgets(
    'asked from an onEdge, requestEntryNear is part of that press and keeps its pace',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      late FocusEngineController engine;
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final end = _endOf(direction);
        await pumpNf(
          tester,
          _keyBesideRows(
            controller,
            onEdge: (d) =>
                d == end &&
                engine.requestEntryNear(
                  'target',
                  from: FocusManager.instance.primaryFocus!,
                  direction: d,
                ),
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('k'))),
        );
        // r4 and r5 lie across k's band, r5 nearer its centre line.
        controller.jumpTo(250);
        await tester.pump();
        // One press: its edge rule's entry glides r5 to the centre, and the
        // press counts k's box and the ten rows'.
        await tester.sendKeyEvent(_arrowOf(end), platform: 'android');
        await tester.pump();
        expect(focusedStopId(), 'r5', reason: why);
        expect(
          [engine.debugLastPress, engine.isRepeating],
          [
            const FocusPressStats(visited: 11, reveals: 1, jumped: false),
            isFalse,
          ],
          reason: '$why: one press',
        );
        expect(
          controller.position.activity,
          isNot(isA<IdleScrollActivity>()),
          reason: '$why: it glides',
        );
        await tester.pumpAndSettle();
        expect(controller.offset, 550 - 270, reason: why);
        // Back to k, and the end side again 50 ms on, a run: the entry
        // jumps, as the run does.
        await press(tester, _keyOf(_startOf(direction)));
        expect(focusedStopId(), 'k', reason: why);
        controller.jumpTo(250);
        await tester.pump();
        await tester.sendKeyEvent(_arrowOf(end), platform: 'android');
        await tester.pump();
        expect(focusedStopId(), 'r5', reason: why);
        expect(
          [engine.debugLastPress, engine.isRepeating, controller.offset],
          [
            const FocusPressStats(visited: 11, reveals: 1, jumped: true),
            isTrue,
            550 - 270,
          ],
          reason: '$why: a run',
        );
        expect(
          controller.position.activity,
          isA<IdleScrollActivity>(),
          reason: '$why: it jumped',
        );
      }
    },
  );

  testWidgets(
    "requestEntryNear's direction is the screen's side in right-to-left too",
    (tester) async {
      // `from` lies between t0 and t1, in their band: t0 at the start of
      // `target`'s row, t1 at its end.
      for (final direction in TextDirection.values) {
        await pumpNf(
          tester,
          const Stack(
            children: [
              Center(
                child: FocusGroup(
                  id: 'target',
                  kind: FocusGroupKind.panel,
                  entry: FocusEntry.first,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 200,
                    children: [
                      TestStop('t0', size: Size(100, 100)),
                      TestStop('t1', size: Size(100, 100)),
                    ],
                  ),
                ),
              ),
              Center(
                child: TestStop('from', autofocus: true, size: Size(100, 100)),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('from'))),
        );
        // The stop on the screen's left: t0 in left-to-right, t1 in
        // right-to-left.
        final left =
            tester.getCenter(find.byKey(TestStop.boxKey('t0'))).dx <
                tester.getCenter(find.byKey(TestStop.boxKey('t1'))).dx
            ? 't0'
            : 't1';
        expect(left, direction == TextDirection.ltr ? 't0' : 't1');
        for (final (side, expected) in [
          (TraversalDirection.left, left),
          (TraversalDirection.right, left == 't0' ? 't1' : 't0'),
        ]) {
          final why = '${direction.name}, ${side.name}';
          await _focusOn(tester, 'from');
          expect(
            engine.requestEntryNear(
              'target',
              from: _nodeOf(tester, 'from'),
              direction: side,
            ),
            isTrue,
            reason: why,
          );
          await tester.pump();
          expect(focusedStopId(), expected, reason: why);
        }
      }
    },
  );

  testWidgets(
    "from a stop under a right-to-left Directionality, requestEntryNear builds its press with that text direction, so Left picks and breaks a tie as the stop's own press Left would",
    (tester) async {
      // `upper` and `lower` tie for Left from `from`: each lies 30 dp across
      // from's band and 30 dp off its centre line, at one gap. The row keeps
      // left to right in either page, so only the stop's own Directionality
      // moves the tie: Left toward the end takes the lower, toward the start
      // the upper.
      for (final page in TextDirection.values) {
        for (final (stop, expected) in const [
          (TextDirection.rtl, 'lower'),
          (TextDirection.ltr, 'upper'),
        ]) {
          final why = 'a ${page.name} page, the stop ${stop.name}';
          await pumpNf(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.ltr,
                children: [
                  const FocusGroup(
                    id: 'target',
                    kind: FocusGroupKind.panel,
                    entry: FocusEntry.nearest,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TestStop('upper', size: Size(100, 60)),
                        TestStop('lower', size: Size(100, 60)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 40),
                  Directionality(
                    textDirection: stop,
                    child: const TestStop(
                      'from',
                      autofocus: true,
                      size: Size(100, 60),
                    ),
                  ),
                ],
              ),
            ),
            preset: FormFactorPreset.tv,
            textDirection: page,
          );
          final engine = FocusEngine.of(
            tester.element(find.byKey(TestStop.boxKey('from'))),
          );
          // The stop's own press of Left, into the group as a nearest one.
          await press(tester, 'L');
          expect(focusedStopId(), expected, reason: '$why: the press');
          await _focusOn(tester, 'from');
          expect(
            engine.requestEntryNear(
              'target',
              from: _nodeOf(tester, 'from'),
              direction: TraversalDirection.left,
            ),
            isTrue,
            reason: why,
          );
          await tester.pump();
          expect(focusedStopId(), expected, reason: why);
        }
      }
    },
  );

  // Ruling 3T-25 (the fix re-review's correction to Ruling 3T-5): a nested
  // group entered by its memory brings its remembered stop back, as a
  // press's entry does, and the answer is true, the press being used.
  testWidgets(
    "requestEntryNear into a group whose nested group's remembered stop isn't mounted brings it back, lands on it once mounted, and answers true; an onEdge that returns that answer hands the press on to no outer group",
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(30);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      late FocusEngineController engine;
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final asked = <int>[];
        final answers = <bool>[];
        final edges = <TraversalDirection>[];
        // `above` in a panel whose Down asks requestEntryNear and answers as
        // it does; under it `target` holds the lazy row `cards`. The group
        // round the navigator notes each press the edge rule hands it.
        await pumpNf(
          tester,
          Column(
            children: [
              FocusGroup(
                id: 'keys',
                kind: FocusGroupKind.panel,
                onEdge: (d) {
                  if (d != TraversalDirection.down) return false;
                  final answer = engine.requestEntryNear(
                    'target',
                    from: FocusManager.instance.primaryFocus!,
                    direction: d,
                  );
                  answers.add(answer);
                  return answer;
                },
                child: const TestStop(
                  'above',
                  autofocus: true,
                  size: Size(100, 40),
                ),
              ),
              FocusGroup(
                id: 'target',
                kind: FocusGroupKind.list,
                entry: FocusEntry.first,
                child: _lazyRow('cards', 'c', controller, count, asked),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
          around: (navigator) => _edgeSpy(edges, navigator),
        );
        engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('above'))),
        );
        // Down enters the row on c0; c12 is focused along it, and Up goes
        // back. A scroll back lets c12 go.
        await press(tester, 'D${_keyOf(_endOf(direction)) * 12}U');
        expect(
          [focusedStopId(), answers],
          [
            'above',
            [true],
          ],
          reason: why,
        );
        controller.jumpTo(0);
        await tester.pump();
        expect(find.byKey(TestStop.boxKey('c12')), findsNothing, reason: why);

        // Down: the row is asked for c12, and the entry waits for the frame.
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowDown,
          platform: 'android',
        );
        expect(
          [asked, answers, focusedStopId()],
          [
            [12],
            [true, true],
            'above',
          ],
          reason: why,
        );
        await tester.pump();
        expect(focusedStopId(), 'c12', reason: '$why: once mounted');
        expect(edges, isEmpty, reason: '$why: no outer group was asked');
      }
    },
  );

  // Beyond the brief: a request outside a press is an entry of its own, and a
  // request takes the place of an entry still waiting, as requestEntry's does.

  testWidgets(
    'outside a press, requestEntryNear is an entry of its own: it measures the boxes where they lie now, and its reveal jumps',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      late FocusEngineController engine;
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final end = _endOf(direction);
        await pumpNf(
          tester,
          _keyBesideRows(
            controller,
            onEdge: (d) =>
                d == end &&
                engine.requestEntryNear(
                  'target',
                  from: FocusManager.instance.primaryFocus!,
                  direction: d,
                ),
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('k'))),
        );
        // A press measures the rows with r7 across k's band, and enters it.
        controller.jumpTo(450);
        await tester.pump();
        await press(tester, _keyOf(end));
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'r7', reason: why);
        // Back to k with no press, and the rows move: r3 lies across k's
        // band now.
        await _focusOn(tester, 'k');
        controller.jumpTo(100);
        await tester.pump();
        expect(
          engine.requestEntryNear(
            'target',
            from: _nodeOf(tester, 'k'),
            direction: end,
          ),
          isTrue,
          reason: why,
        );
        await tester.pump();
        expect(focusedStopId(), 'r3', reason: why);
        expect(
          [
            engine.debugLastPress,
            engine.isRepeating,
            controller.offset,
            controller.position.activity,
          ],
          [
            const FocusPressStats(visited: 11, reveals: 1, jumped: true),
            isFalse,
            350 - 270,
            isA<IdleScrollActivity>(),
          ],
          reason: why,
        );
      }
    },
  );

  testWidgets(
    'requestEntryNear takes the place of an entry still waiting: a group that mounts later takes nothing',
    (tester) async {
      final built = ValueNotifier<bool>(false);
      addTearDown(built.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('from', autofocus: true, size: Size(100, 40)),
            const FocusGroup(
              id: 'target',
              kind: FocusGroupKind.panel,
              child: TestStop('t0', size: Size(100, 40)),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: built,
              builder: (_, b, _) => b
                  ? const FocusGroup(
                      id: 'later',
                      kind: FocusGroupKind.panel,
                      child: TestStop('l0', size: Size(100, 40)),
                    )
                  : const SizedBox(width: 100, height: 40),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('from'))),
      );
      expect(engine.requestEntry('later'), isFalse, reason: 'it waits');
      expect(
        engine.requestEntryNear(
          'target',
          from: _nodeOf(tester, 'from'),
          direction: TraversalDirection.down,
        ),
        isTrue,
      );
      await tester.pump();
      expectFocus('t0');
      built.value = true;
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      expect(find.byKey(TestStop.boxKey('l0')), findsOneWidget);
      expectFocus('t0');
    },
  );

  // Plan 3T, Task 3T-1, fix round 1 (Ruling 3T-29): the route guard, the
  // drop of a wait for a card brought back, and the documented branches.

  testWidgets(
    "requestEntryNear answers false and focuses nothing when from's stop and the group are on different routes, as a page and a navigator nested in it are",
    (tester) async {
      // The rows lie at one place on the screen either way. On a navigator
      // nested in the page, the engine measures them in that route's own
      // space, which k's box, in the page's, can't be compared with.
      Widget rows() => const Align(
        alignment: AlignmentDirectional.topStart,
        child: FocusGroup(
          id: 'target',
          kind: FocusGroupKind.panel,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TestStop('t0', size: Size(400, 100)),
              TestStop('t1', size: Size(400, 100)),
              TestStop('t2', size: Size(400, 100)),
            ],
          ),
        ),
      );
      for (final direction in TextDirection.values) {
        for (final nested in [false, true]) {
          final why = '${direction.name}, ${nested ? 'nested' : 'one route'}';
          await pumpNf(
            tester,
            Row(
              children: [
                const TestStop('k', autofocus: true, size: Size(100, 100)),
                const SizedBox(width: 40),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 200),
                    child: nested
                        ? Navigator(
                            onGenerateRoute: (_) =>
                                MaterialPageRoute<void>(builder: (_) => rows()),
                          )
                        : rows(),
                  ),
                ),
              ],
            ),
            preset: FormFactorPreset.tv,
            textDirection: direction,
          );
          await tester.pumpAndSettle();
          final engine = FocusEngine.of(
            tester.element(find.byKey(TestStop.boxKey('k'))),
          );
          await _focusOn(tester, 'k');
          // k lies across t0's band: 220 to 320 against 200 to 300.
          final answer = engine.requestEntryNear(
            'target',
            from: _nodeOf(tester, 'k'),
            direction: _endOf(direction),
          );
          await tester.pump();
          expect(
            [answer, focusedStopId()],
            nested ? [false, 'k'] : [true, 't0'],
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'requestEntryNear drops an entry still waiting for a card brought back: once the card mounts, focus stays where requestEntryNear put it',
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(30);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final asked = <int>[];
        await pumpNf(
          tester,
          Column(
            children: [
              const FocusGroup(
                id: 'other',
                kind: FocusGroupKind.panel,
                child: TestStop('o0', size: Size(100, 40)),
              ),
              const TestStop('from', autofocus: true, size: Size(100, 40)),
              _lazyRow('cards', 'c', controller, count, asked),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('from'))),
        );
        // The row remembers c12, and lets it go once scrolled back.
        controller.jumpTo(1200);
        await tester.pump();
        await _focusOn(tester, 'c12');
        await _focusOn(tester, 'from');
        controller.jumpTo(0);
        await tester.pump();
        expect(find.byKey(TestStop.boxKey('c12')), findsNothing, reason: why);
        // requestEntry asks the row for c12, and its entry waits for the
        // frame that mounts it.
        expect(engine.requestEntry('cards'), isFalse, reason: why);
        expect(asked, [12], reason: why);
        // Before that frame, requestEntryNear focuses `other`'s stop.
        expect(
          engine.requestEntryNear(
            'other',
            from: _nodeOf(tester, 'from'),
            direction: TraversalDirection.up,
          ),
          isTrue,
          reason: why,
        );
        await tester.pump();
        expect(
          find.byKey(TestStop.boxKey('c12')),
          findsOneWidget,
          reason: '$why: c12 came back',
        );
        expect(focusedStopId(), 'o0', reason: '$why: the wait was dropped');
      }
    },
  );

  testWidgets(
    'requestEntryNear lands on the selected tab of a tabs group it enters, as any entry does',
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        // `tabs`, entered by the nearest, would take tab2 by its rule, the
        // tab nearest `from`; tab0 is its selected tab.
        await pumpNf(
          tester,
          const Row(
            children: [
              FocusGroup(
                id: 'target',
                kind: FocusGroupKind.panel,
                child: FocusGroup(
                  id: 'tabs',
                  kind: FocusGroupKind.tabs,
                  entry: FocusEntry.nearest,
                  selectedStopId: 'tab0',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TestStop('tab0', size: Size(100, 100)),
                      TestStop('tab1', size: Size(100, 100)),
                      TestStop('tab2', size: Size(100, 100)),
                    ],
                  ),
                ),
              ),
              SizedBox(width: 40),
              TestStop('from', autofocus: true, size: Size(100, 100)),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('from'))),
        );
        expect(
          engine.requestEntryNear(
            'target',
            from: _nodeOf(tester, 'from'),
            direction: _startOf(direction),
          ),
          isTrue,
          reason: why,
        );
        await tester.pump();
        expect(focusedStopId(), 'tab0', reason: why);
      }
    },
  );

  testWidgets(
    'an Up or Down requestEntryNear never enters a rail nested in the group, as a key press never does; sideways it does',
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        // `inner`, entered on its first, holds a rail first and s0 after it.
        await pumpNf(
          tester,
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TestStop('from', autofocus: true, size: Size(100, 100)),
                SizedBox(height: 40),
                FocusGroup(
                  id: 'target',
                  kind: FocusGroupKind.panel,
                  child: FocusGroup(
                    id: 'inner',
                    kind: FocusGroupKind.panel,
                    entry: FocusEntry.first,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FocusGroup(
                          id: 'rail',
                          kind: FocusGroupKind.rail,
                          child: TestStop('r0', size: Size(100, 100)),
                        ),
                        TestStop('s0', size: Size(100, 100)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('from'))),
        );
        // A key's Down passes over the rail.
        await press(tester, 'D');
        expect(focusedStopId(), 's0', reason: '$why: a key press');
        for (final (side, expected) in [
          (TraversalDirection.down, 's0'),
          (_endOf(direction), 'r0'),
        ]) {
          await _focusOn(tester, 'from');
          expect(
            engine.requestEntryNear(
              'target',
              from: _nodeOf(tester, 'from'),
              direction: side,
            ),
            isTrue,
            reason: '$why: ${side.name}',
          );
          await tester.pump();
          expect(focusedStopId(), expected, reason: '$why: ${side.name}');
        }
      }
    },
  );

  testWidgets(
    'requestEntryNear builds its press from the stop that from is in, and answers false for a from in no stop',
    (tester) async {
      final inside = FocusNode(debugLabel: 'inside k');
      final loose = FocusNode(debugLabel: 'in no stop');
      addTearDown(inside.dispose);
      addTearDown(loose.dispose);
      for (final direction in TextDirection.values) {
        final why = direction.name;
        // k, at t1's height, holds a node of its own, as a field's stop
        // holds its text's; `loose` is in no stop.
        await pumpNf(
          tester,
          Row(
            children: [
              const FocusGroup(
                id: 'target',
                kind: FocusGroupKind.panel,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TestStop('t0', size: Size(100, 100)),
                    TestStop('t1', size: Size(100, 100)),
                  ],
                ),
              ),
              const SizedBox(width: 40),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 100),
                  TestStop(
                    'k',
                    autofocus: true,
                    child: Focus(
                      focusNode: inside,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
              Focus(
                focusNode: loose,
                child: const SizedBox(width: 100, height: 100),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('k'))),
        );
        expect(
          engine.requestEntryNear(
            'target',
            from: inside,
            direction: _startOf(direction),
          ),
          isTrue,
          reason: '$why: from inside k',
        );
        await tester.pump();
        expect(focusedStopId(), 't1', reason: '$why: from inside k');
        expect(
          engine.requestEntryNear(
            'target',
            from: loose,
            direction: _startOf(direction),
          ),
          isFalse,
          reason: '$why: from in no stop',
        );
        await tester.pump();
        expect(focusedStopId(), 't1', reason: '$why: from in no stop');
      }
    },
  );

  testWidgets(
    "from a stop with no box, as one a lazy list keeps alive offscreen, requestEntryNear enters the group's first at each level and reveals nothing of that stop; into a group with no stop that can take focus it answers false",
    (tester) async {
      // A row of three stops, `<id>0` to `<id>2` from the start, entered by
      // the nearest.
      Widget row(String id) => FocusGroup(
        id: id,
        kind: FocusGroupKind.row,
        entry: FocusEntry.nearest,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              TestStop('$id$i', size: const Size(100, 100)),
          ],
        ),
      );
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final start = _startOf(direction);
        // `target` holds the rows n and m at the top of the start side; the
        // list at the end side holds c0 on, c1 at m's height.
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FocusGroup(
                id: 'target',
                kind: FocusGroupKind.panel,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [row('n'), row('m')],
                ),
              ),
              const FocusGroup(
                id: 'unfocusable',
                kind: FocusGroupKind.panel,
                child: ExcludeFocus(
                  child: TestStop('x0', size: Size(100, 100)),
                ),
              ),
              const SizedBox(width: 40),
              Expanded(
                child: ListView(
                  children: [
                    for (var i = 0; i < 30; i++)
                      _KeptAlive(
                        TestStop(
                          'c$i',
                          autofocus: i == 1,
                          size: const Size(400, 100),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: direction,
        );
        final context = tester.element(find.byType(ListView));
        final engine = FocusEngine.of(context);
        // With its box, c1 lies across m's band, and m's nearest stop is its
        // last, at the end side.
        expect(
          engine.requestEntryNear(
            'target',
            from: _nodeOf(tester, 'c1'),
            direction: start,
          ),
          isTrue,
          reason: why,
        );
        await tester.pump();
        expect(focusedStopId(), 'm2', reason: '$why: with its box');
        // A drag scrolls c1 out of the view and its cache. The list keeps it
        // alive, and it measures as no box (1D Ruling 54).
        await tester.drag(find.byType(ListView), const Offset(0, -1000));
        await tester.pumpAndSettle();
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position;
        final offset = position.pixels;
        expect(offset, greaterThan(400), reason: why);
        final registry = focusRegistryOf(context)!;
        final c1 = registry.rootOf(ModalRoute.of(context))!.stopWithId('c1')!;
        registry.beginEntry();
        expect(registry.boxOf(c1), isNull, reason: '$why: kept alive');
        expect(c1.node.context!.mounted, isTrue, reason: why);
        expect(
          engine.requestEntryNear(
            'unfocusable',
            from: c1.node,
            direction: start,
          ),
          isFalse,
          reason: '$why: no stop that can take focus',
        );
        // With no box, the first at each level: n, then n's first.
        expect(
          engine.requestEntryNear('target', from: c1.node, direction: start),
          isTrue,
          reason: why,
        );
        await tester.pump();
        expect(
          [focusedStopId(), position.pixels],
          ['n0', offset],
          reason: '$why: with no box',
        );
      }
    },
  );
}

/// The screen's side that is the end in [direction]: Right in left-to-right
/// text, Left in right-to-left.
TraversalDirection _endOf(TextDirection direction) =>
    direction == TextDirection.ltr
    ? TraversalDirection.right
    : TraversalDirection.left;

/// The screen's side that is the start in [direction].
TraversalDirection _startOf(TextDirection direction) =>
    direction == TextDirection.ltr
    ? TraversalDirection.left
    : TraversalDirection.right;

/// The D-pad driver's letter for the arrow of [side].
String _keyOf(TraversalDirection side) => switch (side) {
  TraversalDirection.up => 'U',
  TraversalDirection.down => 'D',
  TraversalDirection.left => 'L',
  TraversalDirection.right => 'R',
};

/// The arrow key of [side].
LogicalKeyboardKey _arrowOf(TraversalDirection side) => switch (side) {
  TraversalDirection.up => LogicalKeyboardKey.arrowUp,
  TraversalDirection.down => LogicalKeyboardKey.arrowDown,
  TraversalDirection.left => LogicalKeyboardKey.arrowLeft,
  TraversalDirection.right => LogicalKeyboardKey.arrowRight,
};

/// Gives focus to the test stop [id] as the app would, with no press, and
/// draws the frame.
Future<void> _focusOn(WidgetTester tester, String id) async {
  _nodeOf(tester, id).requestFocus();
  await tester.pump();
}

/// A panel `keys` holding `k`, 100 dp square, whose `onEdge` is [onEdge], at
/// the start side of a list `target` that centres the stop it reveals: rows
/// `r0` to `r9`, 400 × 100 dp, in a scroll view that [controller] drives,
/// over the rest of the width and the screen's 540 dp. k lies across 220 to
/// 320, its centre line at 270.
Widget _keyBesideRows(
  ScrollController controller, {
  bool Function(TraversalDirection direction)? onEdge,
}) => Row(
  children: [
    FocusGroup(
      id: 'keys',
      kind: FocusGroupKind.panel,
      onEdge: onEdge,
      child: const TestStop('k', autofocus: true, size: Size(100, 100)),
    ),
    const SizedBox(width: 40),
    Expanded(
      child: FocusGroup(
        id: 'target',
        kind: FocusGroupKind.list,
        reveal: const RevealPolicy.centre(),
        child: SingleChildScrollView(
          controller: controller,
          child: Column(
            children: [
              for (var i = 0; i < 10; i++)
                TestStop('r$i', size: const Size(400, 100)),
            ],
          ),
        ),
      ),
    ),
  ],
);

/// A stop `above`, focused at first, over a row group `cards` of [count]
/// cards in a plain row, `c0` on, each with its index for its order. The
/// group's revealOrder notes each order in [asked] and scrolls nothing: a
/// card it is asked for comes back only when the test mounts it.
Widget _rowOfCards(ValueNotifier<int> count, List<int> asked) => Column(
  children: [
    const TestStop('above', autofocus: true, size: Size(100, 40)),
    FocusGroup(
      id: 'cards',
      kind: FocusGroupKind.row,
      revealOrder: asked.add,
      child: ValueListenableBuilder<int>(
        valueListenable: count,
        builder: (_, n, _) => Row(
          children: [
            for (var i = 0; i < n; i++)
              TestStop('c$i', order: i, size: const Size(80, 80)),
          ],
        ),
      ),
    ),
  ],
);

/// A stop `above`, focused at first, over a row group `cards` of [count]
/// cards 100 dp square, `c0` on, each with its index for its order, which a
/// list lays out lazily with nothing past its view. The group's revealOrder
/// notes each order in [asked] and jumps [controller] to put that card at the
/// start of the view, short of the list's end. [after], when given, sits
/// under the row.
Widget _lazyCards(
  ScrollController controller,
  ValueNotifier<int> count,
  List<int> asked, {
  Widget? after,
}) => Column(
  children: [
    const TestStop('above', autofocus: true, size: Size(100, 40)),
    _lazyRow('cards', 'c', controller, count, asked),
    ?after,
  ],
);

/// A row group [id] of [count] cards 100 dp square, `<prefix>0` on, each
/// with its index for its order, which a list lays out lazily with nothing
/// past its view. The group's revealOrder notes each order in [asked] and
/// jumps [controller] to put that card at the start of the view, short of
/// the list's end.
Widget _lazyRow(
  String id,
  String prefix,
  ScrollController controller,
  ValueNotifier<int> count,
  List<int> asked,
) => FocusGroup(
  id: id,
  kind: FocusGroupKind.row,
  revealOrder: (order) {
    asked.add(order);
    final position = controller.position;
    position.jumpTo(math.min(order * 100.0, position.maxScrollExtent));
  },
  child: SizedBox(
    height: 100,
    child: ValueListenableBuilder<int>(
      valueListenable: count,
      builder: (_, n, _) => ListView.builder(
        controller: controller,
        scrollDirection: Axis.horizontal,
        scrollCacheExtent: const ScrollCacheExtent.pixels(0),
        itemExtent: 100,
        itemCount: n,
        itemBuilder: (_, i) =>
            TestStop('$prefix$i', order: i, size: const Size(100, 100)),
      ),
    ),
  ),
);

/// Every offset [controller] takes from now on, in turn, until the test ends.
List<double> _offsetsOf(ScrollController controller) {
  final offsets = <double>[];
  void note() => offsets.add(controller.offset);
  controller.addListener(note);
  addTearDown(() => controller.removeListener(note));
  return offsets;
}

/// Keeps [child] alive in a lazy list once it scrolls out of the list's
/// cache, as a field's text or a card's preview is kept.
class _KeptAlive extends StatefulWidget {
  const _KeptAlive(this.child);

  final Widget child;

  @override
  State<_KeptAlive> createState() => _KeptAliveState();
}

class _KeptAliveState extends State<_KeptAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// A panel group `shell` round [navigator] whose `onEdge` adds each direction
/// it is asked for to [edges], and moves nothing.
Widget _edgeSpy(List<TraversalDirection> edges, Widget navigator) => FocusGroup(
  id: 'shell',
  kind: FocusGroupKind.panel,
  onEdge: (direction) {
    edges.add(direction);
    return false;
  },
  child: navigator,
);

/// The node of the test stop [id].
FocusNode _nodeOf(WidgetTester tester, String id) =>
    Focus.of(tester.element(find.byKey(TestStop.boxKey(id))));

/// The policy the engine installs: that of the first traversal group below
/// it, its own.
FocusTraversalPolicy _enginePolicy(WidgetTester tester) => tester
    .widget<FocusTraversalGroup>(
      find
          .descendant(
            of: find.byType(FocusEngine),
            matching: find.byType(FocusTraversalGroup),
          )
          .first,
    )
    .policy;

/// A router whose one page is [child], and which takes every Back.
class _TakesBack extends RouterDelegate<Object> with ChangeNotifier {
  _TakesBack({required this.onBack, required this.child});

  final VoidCallback onBack;
  final Widget child;

  @override
  Future<bool> popRoute() {
    onBack();
    return SynchronousFuture<bool>(true);
  }

  @override
  Future<void> setNewRoutePath(Object configuration) =>
      SynchronousFuture<void>(null);

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [MaterialPage<void>(child: child)],
    onDidRemovePage: (_) {},
  );
}
