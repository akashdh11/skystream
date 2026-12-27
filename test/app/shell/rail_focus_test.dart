// `RailFocus`, the focus of the TV rail, on a small shell of its own: its nodes,
// where focus goes when it enters the rail, the stop it comes back to, what it
// refuses when the rail is not in the tree, and what it waits to do after a
// frame. How the app's shell wires it to the page, the router and the Back
// ladder is tv_shell_focus_test.dart's.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEngineController,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FocusStop;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus, press, pumpNf;
import 'package:skystream/app/shell/rail_focus.dart';

void main() {
  group('RailFocus', () {
    late RailFocus rail;
    late ValueNotifier<bool> railShown;
    late ValueNotifier<bool> bShown;
    late ValueNotifier<bool> rowShown;

    setUp(() {
      rail = RailFocus();
      railShown = ValueNotifier<bool>(true);
      bShown = ValueNotifier<bool>(true);
      rowShown = ValueNotifier<bool>(true);
    });

    tearDown(() {
      rail.dispose();
      railShown.dispose();
      bShown.dispose();
      rowShown.dispose();
    });

    Future<void> pumpMini(
      WidgetTester tester, {
      FocusNode? probe,
      FocusNode? insideB,
    }) async {
      await pumpNf(
        tester,
        _MiniShell(
          rail: rail,
          railShown: railShown,
          bShown: bShown,
          probe: probe,
          insideB: insideB,
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
    }

    FocusEngineController engineOf(WidgetTester tester) =>
        FocusEngine.of(tester.element(find.byType(_MiniShell)));

    // Focus moves in a microtask after the request, and the harness's frame
    // applies what the microtask left: two pumps.
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump();
    }

    test('has a node for each destination, each its own', () {
      expect(rail.nodes.keys, AppDestination.values);
      expect(
        rail.nodes.values.toSet(),
        hasLength(AppDestination.values.length),
      );
      expect(
        () => rail.nodes[AppDestination.home] = FocusNode(),
        throwsUnsupportedError,
      );
      expect(rail.hasFocus, isFalse);
    });

    testWidgets(
      'a rail that is not in the tree is refused, and keeps no request for when it is',
      (tester) async {
        // Flutter keeps a request for focus on a node with no parent and applies
        // it when the node is next attached, which would put focus on the rail
        // when it comes back.
        railShown.value = false;
        await pumpMini(tester);
        expectFocus('a');
        expect(rail.enterFromContent(AppDestination.home), isFalse);
        rail.park(AppDestination.home);
        rail.focusItem(AppDestination.home);
        await settle(tester);
        await settle(tester);
        expectFocus('a');
        // The rail comes back, as it does when a pushed page goes.
        railShown.value = true;
        await tester.pumpAndSettle();
        expectFocus('a');
        expect(rail.hasFocus, isFalse);
      },
    );

    testWidgets(
      'Right returns to the very stop focus came from, not to the tab the page would enter on',
      (tester) async {
        await pumpMini(tester);
        await press(tester, 'R');
        expectFocus('b');
        expect(rail.enterFromContent(AppDestination.settings), isTrue);
        await settle(tester);
        expectFocus('rail.settings');
        expect(rail.returnToContent(engineOf(tester)), isTrue);
        await settle(tester);
        // The very stop: a request to enter the page would land on the selected
        // stop of its tabs group, `a`.
        expectFocus('b');
      },
    );

    testWidgets('focus inside a stop is the stop focus came from', (
      tester,
    ) async {
      final inside = FocusNode(debugLabel: 'inside b');
      addTearDown(inside.dispose);
      await pumpMini(tester, insideB: inside);
      await press(tester, 'R');
      inside.requestFocus();
      await settle(tester);
      expect(inside.hasPrimaryFocus, isTrue);
      expectFocus('b');
      expect(rail.enterFromContent(AppDestination.settings), isTrue);
      await settle(tester);
      expect(rail.returnToContent(engineOf(tester)), isTrue);
      await settle(tester);
      expectFocus('b');
    });

    testWidgets(
      'a stop that has gone is not returned to: the page is entered where it enters',
      (tester) async {
        await pumpMini(tester);
        await press(tester, 'R');
        expect(rail.enterFromContent(AppDestination.settings), isTrue);
        await settle(tester);
        bShown.value = false;
        await tester.pump();
        expectFocus('rail.settings');
        expect(rail.returnToContent(engineOf(tester)), isTrue);
        await settle(tester);
        expectFocus('a');
      },
    );

    testWidgets(
      'entering again with focus on the rail keeps the stop focus came from',
      (tester) async {
        await pumpMini(tester);
        await press(tester, 'R');
        expectFocus('b');
        expect(rail.enterFromContent(AppDestination.home), isTrue);
        await settle(tester);
        expect(rail.enterFromContent(AppDestination.settings), isTrue);
        await settle(tester);
        expectFocus('rail.settings');
        expect(rail.returnToContent(engineOf(tester)), isTrue);
        await settle(tester);
        expectFocus('b');
      },
    );

    testWidgets(
      'an item that cannot take focus is refused, and nothing is forgotten',
      (tester) async {
        await pumpMini(tester);
        await press(tester, 'R');
        expect(rail.enterFromContent(AppDestination.home), isTrue);
        await settle(tester);
        expectFocus('rail.home');
        rail.nodes[AppDestination.settings]!.canRequestFocus = false;
        expect(rail.enterFromContent(AppDestination.settings), isFalse);
        rail.focusItem(AppDestination.settings);
        await settle(tester);
        await settle(tester);
        expectFocus('rail.home');
        // The stop focus came from is still the one the way back leads to.
        expect(rail.returnToContent(engineOf(tester)), isTrue);
        await settle(tester);
        expectFocus('b');
      },
    );

    testWidgets('the stop focus came from is returned to once', (tester) async {
      await pumpMini(tester);
      await press(tester, 'R');
      expect(rail.enterFromContent(AppDestination.settings), isTrue);
      await settle(tester);
      expect(rail.returnToContent(engineOf(tester)), isTrue);
      await settle(tester);
      expectFocus('b');
      // Focus reaches the rail some other way, a pointer's tap say, and the
      // viewer goes back: the page is entered, not the stop of the first time.
      rail.nodes[AppDestination.home]!.requestFocus();
      await settle(tester);
      expectFocus('rail.home');
      expect(rail.returnToContent(engineOf(tester)), isTrue);
      await settle(tester);
      expectFocus('a');
    });

    testWidgets('parking on an item forgets the stop focus came from', (
      tester,
    ) async {
      await pumpMini(tester);
      await press(tester, 'R');
      expectFocus('b');
      expect(rail.enterFromContent(AppDestination.settings), isTrue);
      await settle(tester);
      rail.focusItem(AppDestination.home);
      await settle(tester);
      await settle(tester);
      expectFocus('rail.home');
      expect(rail.returnToContent(engineOf(tester)), isTrue);
      await settle(tester);
      expectFocus('a');
    });

    testWidgets(
      'focusItem applies the focus changes that are pending before it asks',
      (tester) async {
        final probe = FocusNode(debugLabel: 'probe');
        addTearDown(probe.dispose);
        var hadFocus = false;
        probe.addListener(() => hadFocus = hadFocus || probe.hasFocus);
        await pumpMini(tester, probe: probe);
        // Another callback of the same frame asks for focus after the rail
        // asked for its hand-off. That change is applied first, and the rail
        // item has the last word.
        rail.focusItem(AppDestination.home);
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => probe.requestFocus(),
        );
        await settle(tester);
        await settle(tester);
        expect(hadFocus, isTrue);
        expectFocus('rail.home');
      },
    );

    // A Back from a key asks for the park outside a frame, and an app at rest
    // draws none that nobody asked for (the hand-off is the kit's
    // `afterFrameFocus`, which asks for a frame only when it is told to).
    testWidgets(
      'focusItem asks for the frame it waits on: an app at rest parks without '
      'another request',
      (tester) async {
        await pumpMini(tester);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
        rail.focusItem(AppDestination.home);
        expect(tester.binding.hasScheduledFrame, isTrue);
        await settle(tester);
        expectFocus('rail.home');
      },
    );

    // R1 (plan 3H, Ruling 3H-13): the page's own rule may move the stop the
    // viewer left while focus is on the rail, as a row whose remembered card
    // is its title moves its memory to the title's new place as a sync lands
    // (`FocusMemory.replaceStop`), which keeps the route's lastFocused
    // current. The way back goes there when it is another stop of the noted
    // stop's group, the text before each one's last dot; else to the noted
    // stop, as before. The page lies in a navigator of its own, as a tab's
    // does, so the rail's stops are another route's.
    Future<({FocusEngineController engine, FocusMemory memory, Object page})>
    pumpRouted(WidgetTester tester) async {
      await pumpNf(
        tester,
        _RoutedShell(rail: rail, rowShown: rowShown),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      final content = tester.element(find.byType(_RoutedContent));
      final engine = FocusEngine.of(content);
      final page = FocusMemory.routeKeyOf(content);
      expect(engine.focusStop(page, 'row.0'), isTrue);
      await settle(tester);
      expectFocus('row.0');
      return (engine: engine, memory: FocusMemory.of(content), page: page);
    }

    testWidgets(
      "returnToContent goes to the route's lastFocused when it is another stop "
      "of the noted stop's group",
      (tester) async {
        final (:engine, :memory, :page) = await pumpRouted(tester);
        expect(rail.enterFromContent(AppDestination.settings), isTrue);
        await settle(tester);
        expectFocus('rail.settings');
        expect(memory.lastFocused(page), 'row.0', reason: 'the page kept it');
        // The row's rule, as its rows change under the rail: the title the
        // viewer left is now one on.
        memory.replaceStop(page, 'row.0', 'row.1', order: 1);
        expect(memory.lastFocused(page), 'row.1');
        expect(rail.returnToContent(engine, memory: memory), isTrue);
        await settle(tester);
        expectFocus('row.1');
      },
    );

    testWidgets(
      'returnToContent goes to the noted stop when lastFocused is of another '
      'group, or there is no memory',
      (tester) async {
        final (:engine, :memory, :page) = await pumpRouted(tester);
        // Another group's: focus came back to the page and reached the rail
        // again with no crossing, by a pointer's taps say, so the noted stop
        // stays.
        expect(rail.enterFromContent(AppDestination.settings), isTrue);
        await settle(tester);
        expect(engine.focusStop(page, 'other.0'), isTrue);
        await settle(tester);
        rail.nodes[AppDestination.home]!.requestFocus();
        await settle(tester);
        expectFocus('rail.home');
        expect(memory.lastFocused(page), 'other.0');
        expect(rail.returnToContent(engine, memory: memory), isTrue);
        await settle(tester);
        expectFocus('row.0');
        // No memory: the noted stop, though lastFocused is another stop of
        // its group.
        expect(rail.enterFromContent(AppDestination.settings), isTrue);
        await settle(tester);
        memory.replaceStop(page, 'row.0', 'row.1', order: 1);
        expect(memory.lastFocused(page), 'row.1');
        expect(rail.returnToContent(engine), isTrue);
        await settle(tester);
        expectFocus('row.0');
      },
    );

    // Ruling 3H-41: the noted stop has a dotted id, and its group has gone
    // with it while focus was on the rail, as a row a sync emptied. Only a
    // stop the page moved the memory to is entered by its group (Ruling
    // 3H-39): the noted stop itself is not, so the one press back enters the
    // page where it enters, and leaves no wait for the gone group.
    testWidgets(
      'a noted stop whose group has gone is not waited for: the page is '
      'entered where it enters, in the one press',
      (tester) async {
        final (:engine, :memory, :page) = await pumpRouted(tester);
        expect(rail.enterFromContent(AppDestination.settings), isTrue);
        await settle(tester);
        rowShown.value = false;
        await settle(tester);
        expectFocus('rail.settings');
        expect(
          memory.lastFocused(page),
          'row.0',
          reason: 'the way back picks the noted stop',
        );
        expect(rail.returnToContent(engine, memory: memory), isTrue);
        await settle(tester);
        expectFocus('other.0');
        // The row comes back: nothing waited for it, so focus stays.
        rowShown.value = true;
        await settle(tester);
        await settle(tester);
        expectFocus('other.0');
      },
    );

    testWidgets(
      'what focusItem waits to do is dropped when the rail focus is disposed',
      (tester) async {
        await pumpMini(tester);
        rail.focusItem(AppDestination.home);
        rail.dispose();
        await settle(tester);
        await settle(tester);
        expect(tester.takeException(), isNull);
        expectFocus('a');
        expect(rail.hasFocus, isFalse);
        expect(rail.enterFromContent(AppDestination.home), isFalse);
        expect(
          () => rail.nodes[AppDestination.home]!.addListener(() {}),
          throwsFlutterError,
          reason: 'the nodes went with it',
        );
        rail.dispose(); // a second time is harmless
      },
    );
  });
}

/// A rail item as the kit makes one: the stop [id] on [node], which the rail
/// focus owns.
class _RailItem extends StatelessWidget {
  const _RailItem(this.id, this.node);

  final String id;
  final FocusNode node;

  @override
  Widget build(BuildContext context) => FocusStop(
    id: id,
    focusNode: node,
    child: Focus(focusNode: node, child: const SizedBox(width: 40, height: 40)),
  );
}

/// A shell in small, beside each other: the rail focus's items for Home and
/// Settings in a rail group while [railShown], and the page, whose group is
/// `shell-content`: a tabs group with the stops `a`, its selected one, and `b`
/// while [bShown].
class _MiniShell extends StatelessWidget {
  const _MiniShell({
    required this.rail,
    required this.railShown,
    required this.bShown,
    this.probe,
    this.insideB,
  });

  final RailFocus rail;
  final ValueNotifier<bool> railShown;
  final ValueNotifier<bool> bShown;

  /// A node of the test's own, in the tree beside the page, for a test that
  /// asks for focus without a stop.
  final FocusNode? probe;

  /// A node inside the stop `b`, for a test that puts focus in a control inside
  /// a stop.
  final FocusNode? insideB;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      ValueListenableBuilder<bool>(
        valueListenable: railShown,
        builder: (context, shown, _) => shown
            ? FocusGroup(
                id: 'shell-rail',
                kind: FocusGroupKind.rail,
                child: Column(
                  children: [
                    for (final d in [
                      AppDestination.home,
                      AppDestination.settings,
                    ])
                      _RailItem('rail.${d.name}', rail.nodes[d]!),
                  ],
                ),
              )
            : const SizedBox.shrink(),
      ),
      if (probe != null)
        Focus(focusNode: probe, child: const SizedBox(width: 10, height: 10)),
      FocusGroup(
        id: 'shell-content',
        kind: FocusGroupKind.panel,
        child: FocusGroup(
          id: 'tabs',
          kind: FocusGroupKind.tabs,
          selectedStopId: 'a',
          child: ValueListenableBuilder<bool>(
            valueListenable: bShown,
            builder: (context, shown, _) => Row(
              children: [
                const TestStop('a', autofocus: true),
                if (shown)
                  TestStop(
                    'b',
                    child: insideB == null
                        ? null
                        : Focus(
                            focusNode: insideB,
                            child: const SizedBox(width: 10, height: 10),
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

/// A shell in small whose page lies in a navigator of its own, as the app's
/// tab does: the rail focus's items for Home and Settings in a rail group,
/// and the `shell-content` group round the navigator, whose one page is
/// [_RoutedContent].
class _RoutedShell extends StatelessWidget {
  const _RoutedShell({required this.rail, required this.rowShown});

  final RailFocus rail;

  /// Whether the page's row is mounted ([_RoutedContent.rowShown]).
  final ValueNotifier<bool> rowShown;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      FocusGroup(
        id: 'shell-rail',
        kind: FocusGroupKind.rail,
        child: Column(
          children: [
            for (final d in [AppDestination.home, AppDestination.settings])
              _RailItem('rail.${d.name}', rail.nodes[d]!),
          ],
        ),
      ),
      Expanded(
        child: FocusGroup(
          id: 'shell-content',
          kind: FocusGroupKind.panel,
          child: Navigator(
            onGenerateRoute: (settings) => PageRouteBuilder<void>(
              settings: settings,
              pageBuilder: (_, _, _) => _RoutedContent(rowShown: rowShown),
            ),
          ),
        ),
      ),
    ],
  );
}

/// The page of [_RoutedShell]: a row's stops, `row.0` and `row.1`, while
/// [rowShown], and another group's, `other.0`.
class _RoutedContent extends StatelessWidget {
  const _RoutedContent({required this.rowShown});

  /// Whether the row's group is mounted, with its stops: a row a sync
  /// emptied is not.
  final ValueNotifier<bool> rowShown;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ValueListenableBuilder<bool>(
        valueListenable: rowShown,
        builder: (context, shown, _) => shown
            ? const FocusGroup(
                id: 'row',
                kind: FocusGroupKind.row,
                child: Row(children: [TestStop('row.0'), TestStop('row.1')]),
              )
            : const SizedBox.shrink(),
      ),
      const FocusGroup(
        id: 'other',
        kind: FocusGroupKind.row,
        child: Row(children: [TestStop('other.0')]),
      ),
    ],
  );
}
