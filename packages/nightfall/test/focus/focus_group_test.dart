import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

/// Keeps [child] alive in a lazy list once it scrolls out of the list's
/// cache, as a card that holds a preview or a field's text is kept.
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

/// A header that stays at the top of its page.
class _Stays extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 60;

  @override
  double get maxExtent => 60;

  @override
  bool shouldRebuild(_Stays oldDelegate) => false;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      const FocusGroup(
        id: 'header',
        kind: FocusGroupKind.band,
        staysOver: true,
        child: Align(
          alignment: Alignment.centerLeft,
          child: TestStop('search', size: Size(100, 40)),
        ),
      );
}

class _Rows extends StatelessWidget {
  const _Rows();
  @override
  Widget build(BuildContext context) => FocusGroup(
    id: 'page',
    kind: FocusGroupKind.list,
    child: Column(
      children: [
        for (final (i, r) in ['a', 'b'].indexed)
          FocusGroup(
            id: 'row-$r',
            kind: FocusGroupKind.row,
            order: i,
            child: Row(
              children: [
                for (var c = 0; c < 5; c++)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: TestStop(
                      '$r$c',
                      order: c,
                      autofocus: r == 'a' && c == 3,
                      size: const Size(80, 120),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// A page (a panel whose `onEdge` notes each direction in [edges] and moves
/// nothing) of a grid of [count] cards `g<i>`, three a row with card 1
/// focused, over a stop `below` as wide as the grid (plan 3B, Ruling 3B-44).
Widget _gridOverStop(int count, List<String> edges) => FocusGroup(
  id: 'page',
  kind: FocusGroupKind.panel,
  onEdge: (d) {
    edges.add(d.name);
    return false;
  },
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FocusGroup(
        id: 'grid',
        kind: FocusGroupKind.grid,
        child: SizedBox(
          width: 330,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < count; i++)
                TestStop('g$i', order: i, autofocus: i == 0),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      const TestStop('below', size: Size(330, 40)),
    ],
  ),
);

/// The scroll of [_lazyCards]' list and its count of cards, 30, disposed
/// when the test ends.
(ScrollController, ValueNotifier<int>) _lazyState() {
  final controller = ScrollController();
  final count = ValueNotifier<int>(30);
  addTearDown(controller.dispose);
  addTearDown(count.dispose);
  return (controller, count);
}

/// A stop `above`, focused at first, over a row group `cards` of [count]
/// cards 100 dp square, `c0` on, each with its index for its order. A list
/// lays them out lazily with nothing past its view, so a scroll unmounts the
/// cards it takes out of view. [revealOrder], when given, is the group's.
///
/// With [busy], the cards it names cannot take focus, though they stay
/// mounted; with [showAbove], `above` leaves the tree while it is false.
Widget _lazyCards(
  ScrollController controller,
  ValueNotifier<int> count, {
  void Function(int order)? revealOrder,
  ValueNotifier<Set<int>>? busy,
  ValueNotifier<bool>? showAbove,
}) {
  const above = TestStop('above', autofocus: true, size: Size(100, 40));
  return Column(
    children: [
      if (showAbove == null)
        above
      else
        ValueListenableBuilder<bool>(
          valueListenable: showAbove,
          builder: (_, shown, _) => shown ? above : const SizedBox(height: 40),
        ),
      FocusGroup(
        id: 'cards',
        kind: FocusGroupKind.row,
        revealOrder: revealOrder,
        child: SizedBox(
          height: 100,
          child: ListenableBuilder(
            listenable: Listenable.merge([count, ?busy]),
            builder: (_, _) => ListView.builder(
              controller: controller,
              scrollDirection: Axis.horizontal,
              scrollCacheExtent: const ScrollCacheExtent.pixels(0),
              itemExtent: 100,
              itemCount: count.value,
              itemBuilder: (_, i) {
                final card = TestStop(
                  'c$i',
                  order: i,
                  size: const Size(100, 100),
                );
                return busy == null
                    ? card
                    : ExcludeFocus(
                        excluding: busy.value.contains(i),
                        child: card,
                      );
              },
            ),
          ),
        ),
      ),
    ],
  );
}

/// A revealOrder for [_lazyCards] that notes each order it is asked for in
/// [asked], and jumps [controller] to put that card at the start of the view,
/// short of the list's end.
void Function(int order) _jumpToCard(
  ScrollController controller,
  List<int> asked,
) => (order) {
  asked.add(order);
  final position = controller.position;
  position.jumpTo(math.min(order * 100.0, position.maxScrollExtent));
};

/// In [_lazyCards], focuses c12, past the first screen, goes back up to
/// `above`, and scrolls the list back to its start, which unmounts c12: the
/// group remembers c12 at order 12, and no stop by that id is mounted.
Future<void> _rememberC12(
  WidgetTester tester,
  ScrollController controller,
) async {
  await press(tester, 'D${'R' * 12}');
  expectFocus('c12');
  await press(tester, 'U');
  expectFocus('above');
  controller.jumpTo(0);
  await tester.pump();
  expect(find.byKey(TestStop.boxKey('c12')), findsNothing);
}

void main() {
  testWidgets(
    'a row is entered on its remembered card, else its first; its end stays',
    (tester) async {
      await pumpNf(tester, const _Rows(), preset: FormFactorPreset.tv);
      await press(tester, 'D');
      expectFocus('b0');
      await press(tester, 'RR');
      expectFocus('b2');
      await press(tester, 'U');
      expectFocus('a3');
      await press(tester, 'D');
      expectFocus('b2');
      await press(tester, 'RRRR');
      expectFocus('b4');
    },
  );
  testWidgets(
    'Left at a row\'s start asks the nearest onEdge, its own or an ancestor\'s',
    (tester) async {
      final edges = <String>[];
      await pumpNf(
        tester,
        FocusGroup(
          id: 'outer',
          kind: FocusGroupKind.panel,
          onEdge: (d) {
            edges.add(d.name);
            return false;
          },
          child: FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            child: Row(
              children: [
                for (var c = 0; c < 3; c++)
                  TestStop(
                    'c$c',
                    order: c,
                    autofocus: c == 0,
                    size: const Size(80, 80),
                  ),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'L');
      expectFocus('c0');
      expect(edges, ['left']);
    },
  );
  testWidgets(
    'a right-to-left row: Right is the start edge, Left moves toward the end',
    (tester) async {
      final edges = <String>[];
      await pumpNf(
        tester,
        FocusGroup(
          id: 'outer',
          kind: FocusGroupKind.panel,
          onEdge: (d) {
            edges.add(d.name);
            return true;
          },
          child: FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            child: Row(
              children: [
                for (var c = 0; c < 3; c++)
                  TestStop(
                    'c$c',
                    order: c,
                    autofocus: c == 0,
                    size: const Size(80, 80),
                  ),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
        textDirection: TextDirection.rtl,
      );
      await press(tester, 'L');
      expectFocus('c1');
      await press(tester, 'RR');
      expectFocus('c0');
      expect(edges, ['right']);
    },
  );
  testWidgets(
    'a grid keeps the column and a short last row lands on its last card',
    (tester) async {
      await pumpNf(
        tester,
        FocusGroup(
          id: 'grid',
          kind: FocusGroupKind.grid,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 330,
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < 7; i++)
                    TestStop('g$i', order: i, autofocus: i == 1),
                ],
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      expectFocus('g4');
      await press(tester, 'D');
      expectFocus('g6');
    },
  );
  testWidgets(
    'list bands are entered nearest, so a trailing column keeps its column',
    (tester) async {
      await pumpNf(
        tester,
        FocusGroup(
          id: 'list',
          kind: FocusGroupKind.list,
          child: Column(
            children: [
              for (var i = 0; i < 3; i++)
                FocusGroup(
                  id: 'band$i',
                  kind: FocusGroupKind.band,
                  entry: FocusEntry.nearest,
                  order: i,
                  child: Row(
                    children: [
                      TestStop('body$i', order: 0, size: const Size(300, 60)),
                      TestStop(
                        'switch$i',
                        order: 1,
                        autofocus: i == 0,
                        size: const Size(60, 60),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DD');
      expectFocus('switch2');
    },
  );
  testWidgets(
    'the rail moves by order and its ends stay; Up and Down from outside never enter it',
    (tester) async {
      Widget page(String focused) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FocusGroup(
            id: 'rail',
            kind: FocusGroupKind.rail,
            child: Column(
              children: [
                for (var i = 0; i < 3; i++)
                  TestStop(
                    'rail$i',
                    order: i,
                    autofocus: focused == 'rail$i',
                    size: const Size(40, 40),
                  ),
              ],
            ),
          ),
          // rail0 is above-left and rail2 below-left of it: plain geometry would take them.
          Padding(
            padding: const EdgeInsets.only(top: 60),
            child: TestStop(
              'content',
              autofocus: focused == 'content',
              size: const Size(200, 40),
            ),
          ),
        ],
      );
      await pumpNf(tester, page('content'), preset: FormFactorPreset.tv);
      await press(tester, 'UD');
      expectFocus('content');
      await pumpNf(tester, page('rail1'), preset: FormFactorPreset.tv);
      await press(tester, 'UU');
      expectFocus('rail0');
      await press(tester, 'DDD');
      expectFocus('rail2');
    },
  );
  testWidgets(
    'lazily built children registered out of order still move by order',
    (tester) async {
      final show = ValueNotifier<bool>(false);
      addTearDown(show.dispose);
      await pumpNf(
        tester,
        FocusGroup(
          id: 'row',
          kind: FocusGroupKind.row,
          child: ValueListenableBuilder<bool>(
            valueListenable: show,
            builder: (_, s, _) => Row(
              children: [
                if (s) const TestStop('c0', order: 0, size: Size(60, 60)),
                const TestStop(
                  'c1',
                  order: 1,
                  autofocus: true,
                  size: Size(60, 60),
                ),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      show.value = true;
      await tester.pump();
      await press(tester, 'L');
      expectFocus('c0');
    },
  );
  testWidgets(
    'memory follows the route\'s page key, so it survives the route being rebuilt',
    (tester) async {
      final onTab = ValueNotifier<bool>(true);
      addTearDown(onTab.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: onTab,
          builder: (_, tab, _) => Navigator(
            pages: [
              MaterialPage<void>(
                key: ValueKey(tab ? '/tab' : '/other'),
                child: tab ? const _Rows() : const SizedBox(),
              ),
            ],
            onDidRemovePage: (_) {},
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DRR');
      expectFocus('b2');
      onTab.value = false;
      await tester.pumpAndSettle();
      onTab.value = true;
      await tester
          .pumpAndSettle(); // a new route object under the same page key
      expect(
        FocusEngine.of(tester.element(find.byType(Navigator).last))
            .focusStop(const ValueKey('/tab'), 'a0'),
        isTrue,
      );
      await tester.pump();
      await press(tester, 'D');
      expectFocus('b2');
    },
  );
  testWidgets('a tabs group is one Tab stop, entered on its selected stop', (
    tester,
  ) async {
    await pumpNf(
      tester,
      Column(
        children: [
          const TestStop('before'),
          FocusGroup(
            id: 'tabs',
            kind: FocusGroupKind.tabs,
            selectedStopId: 't2',
            child: Row(
              children: [
                for (var i = 1; i <= 3; i++) TestStop('t$i', order: i),
              ],
            ),
          ),
          const TestStop('after'),
        ],
      ),
      preset: FormFactorPreset.desktop,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expectFocus('before');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expectFocus('t2');
    await press(tester, 'R');
    expectFocus('t3');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expectFocus('after');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expectFocus(
      't2',
    ); // back on the selected stop, not on the one Right reached
  });
  testWidgets('a part of the page with an order round it comes first by Tab, '
      'wherever the page has scrolled to and wherever the part lies', (
    tester,
  ) async {
    // A page's own pill beside the navigation's, under which the page scrolls.
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Widget pill(String id, double order) => FocusTraversalOrder(
      order: NumericFocusOrder(order),
      child: FocusGroup(
        id: id,
        kind: FocusGroupKind.band,
        child: Row(
          children: [for (var i = 1; i <= 2; i++) TestStop('$id$i', order: i)],
        ),
      ),
    );
    await pumpNf(
      tester,
      Stack(
        children: [
          ListView(
            controller: scroll,
            children: [
              for (var i = 0; i < 12; i++) TestStop('row$i', order: i),
            ],
          ),
          Positioned(top: 200, right: 0, width: 300, child: pill('b', 1)),
          Positioned(top: 260, right: 0, width: 300, child: pill('a', 0)),
        ],
      ),
      preset: FormFactorPreset.desktop,
    );
    Future<List<String?>> walk(int steps) async => [
      for (var i = 0; i < steps; i++)
        await () async {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          return focusedStopId();
        }(),
    ];
    expect(await walk(5), ['a1', 'a2', 'b1', 'b2', 'row0']);
    // Back from the page's first.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expectFocus('b2');
    scroll.jumpTo(60);
    await tester.pump();
    expect((await walk(1)).single, startsWith('row'));
  });

  testWidgets(
    'Up passes a header that stays over the page as long as a row lies '
    'further up, and reaches it from the first',
    (tester) async {
      // A card starts well under its row's top, its heading, and there the row above
      // ends: once the heading is under the header, that is nearer than the row above.
      Widget page({required bool staysOver, required double scrolled}) => Stack(
        children: [
          for (final (i, id) in const ['a', 'b', 'c'].indexed)
            Positioned(
              top: 60 + 200.0 * i - scrolled,
              left: 0,
              width: 400,
              height: 200,
              child: FocusGroup(
                id: id,
                kind: FocusGroupKind.row,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: TestStop('$id-card', autofocus: id == 'b'),
                ),
              ),
            ),
          Positioned(
            top: 0,
            left: 0,
            width: 400,
            child: FocusGroup(
              id: 'header',
              kind: FocusGroupKind.band,
              staysOver: staysOver,
              child: const TestStop('search', size: Size(100, 60)),
            ),
          ),
        ],
      );
      for (final (staysOver, scrolled, stop) in const [
        (false, 230.0, 'search'),
        (true, 230.0, 'a-card'),
        (true, 0.0, 'a-card'),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await pumpNf(
          tester,
          page(staysOver: staysOver, scrolled: scrolled),
          preset: FormFactorPreset.desktop,
        );
        expectFocus('b-card');
        await press(tester, 'U');
        expectFocus(stop);
      }
      await press(tester, 'U');
      expectFocus('search');
      await press(tester, 'D');
      expectFocus('a-card');
    },
  );

  testWidgets(
    'Up from a page scrolled far down goes up to a row that its list has '
    'yet to build, not to the header that stays; from the first row it reaches '
    'the header in one press',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      // Eight rows are still loading, with nothing to focus: the next above them lies
      // further up than the list builds.
      await pumpNf(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            height: 420,
            child: CustomScrollView(
              controller: scroll,
              slivers: [
                SliverPersistentHeader(pinned: true, delegate: _Stays()),
                SliverFixedExtentList.builder(
                  itemExtent: 200,
                  itemCount: 14,
                  itemBuilder: (context, i) => i > 1 && i < 10
                      ? const SizedBox()
                      : FocusGroup(
                          id: 'row$i',
                          kind: FocusGroupKind.row,
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: TestStop('card$i'),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      final page = tester.element(find.byType(CustomScrollView));
      Future<void> far() async {
        scroll.jumpTo(2000);
        await tester.pump();
        expect(
          FocusEngine.of(page)
              .focusStop(FocusMemory.routeKeyOf(page), 'card10'),
          isTrue,
        );
        await tester.pumpAndSettle();
        expect(findStop('card1'), findsNothing);
      }

      await far();
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('card1');
      expect(tester.getRect(findStop('card1')).top, greaterThanOrEqualTo(60));
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('card0');
      scroll.jumpTo(0);
      await tester.pump();
      await press(tester, 'U');
      expectFocus('search');

      // A key held, or another one, does nothing before the frame that the first
      // waits for: the page goes no further than the row.
      await far();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
      final once = scroll.offset;
      expect(once, lessThan(2000));
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(scroll.offset, once);
      await tester.pumpAndSettle();
      expectFocus('card1');
    },
  );

  testWidgets('an arrow into a tabs group lands on its selected stop', (
    tester,
  ) async {
    // 1D Ruling 31
    await pumpNf(
      tester,
      Column(
        children: [
          FocusGroup(
            id: 'tabs',
            kind: FocusGroupKind.tabs,
            selectedStopId: 't2',
            child: Row(
              children: [
                for (var i = 1; i <= 3; i++) TestStop('t$i', order: i),
              ],
            ),
          ),
          const TestStop('content', autofocus: true),
        ],
      ),
      preset: FormFactorPreset.desktop,
    );
    await press(tester, 'U');
    expectFocus('t2');
    await press(tester, 'R');
    expectFocus('t3');
    await press(tester, 'D');
    expectFocus('content');
    await press(tester, 'U');
    expectFocus('t2'); // the selected tab, not t3 where Right left it
  });
  testWidgets('a group around a sliver is found by geometry', (tester) async {
    // 1D Ruling 34
    await pumpNf(
      tester,
      CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(
            child: TestStop('header', autofocus: true, size: Size(200, 60)),
          ),
          FocusGroup(
            id: 'grid',
            kind: FocusGroupKind.grid,
            child: SliverGrid.count(
              crossAxisCount: 4,
              children: [for (var i = 0; i < 8; i++) TestStop('g$i', order: i)],
            ),
          ),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    await press(tester, 'D');
    expectFocus('g0');
  });

  // The tests below pin what the brief states in prose and the nine above
  // leave open, and the carries from the 1D-8 review.

  group('order', () {
    testWidgets(
      'a row moves by the order its stops registered in, not by where they are',
      (tester) async {
        // The row lays its stops out from the right, so b is left of a.
        await pumpNf(
          tester,
          const FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            child: Row(
              textDirection: TextDirection.rtl,
              mainAxisSize: MainAxisSize.min,
              children: [
                TestStop('a', autofocus: true, size: Size(60, 60)),
                TestStop('b', size: Size(60, 60)),
                TestStop('c', size: Size(60, 60)),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'R');
        expectFocus('b');
        await press(tester, 'RR');
        expectFocus('c');
        await press(tester, 'LL');
        expectFocus('a');
      },
    );

    testWidgets('a stop given another order moves to its new place', (
      tester,
    ) async {
      final orderOfY = ValueNotifier<int>(1);
      addTearDown(orderOfY.dispose);
      await pumpNf(
        tester,
        FocusGroup(
          id: 'row',
          kind: FocusGroupKind.row,
          child: ValueListenableBuilder<int>(
            valueListenable: orderOfY,
            builder: (_, order, _) => Row(
              children: [
                const TestStop('x', order: 0, autofocus: true),
                TestStop('y', order: order),
                const TestStop('z', order: 2),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      orderOfY.value = 3;
      await tester.pump();
      await press(tester, 'R');
      expectFocus('z');
      await press(tester, 'R');
      expectFocus('y');
    });

    testWidgets(
      'stops with an order come first, and those without follow in the order they registered',
      (tester) async {
        await pumpNf(
          tester,
          const FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            child: Row(
              children: [
                TestStop('more', size: Size(60, 60)),
                TestStop('a', order: 0, autofocus: true, size: Size(60, 60)),
                TestStop('b', order: 1, size: Size(60, 60)),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'RR');
        expectFocus('more');
        await press(tester, 'R');
        expectFocus('more');
        await press(tester, 'LLL');
        expectFocus('a');
      },
    );

    testWidgets(
      'lazily built stops registered against their order move by it',
      (tester) async {
        // Keys keep each stop its own element, so c0 registers after c1.
        final show = ValueNotifier<bool>(false);
        addTearDown(show.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            child: ValueListenableBuilder<bool>(
              valueListenable: show,
              builder: (_, shown, _) => Row(
                children: [
                  if (shown)
                    const TestStop(
                      'c0',
                      key: ValueKey('c0'),
                      order: 0,
                      size: Size(60, 60),
                    ),
                  const TestStop(
                    'c1',
                    key: ValueKey('c1'),
                    order: 1,
                    autofocus: true,
                    size: Size(60, 60),
                  ),
                  const TestStop(
                    'c2',
                    key: ValueKey('c2'),
                    order: 2,
                    size: Size(60, 60),
                  ),
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        show.value = true;
        await tester.pump();
        await press(tester, 'L');
        expectFocus('c0');
        await press(tester, 'RR');
        expectFocus('c2');
      },
    );
  });

  group('leaving a group', () {
    testWidgets(
      'a chips group moves as a row: by order, staying at its end, asking the edge rule at its start',
      (tester) async {
        final edges = <String>[];
        // The chips are laid out from the right, so c1 is left of c0.
        await pumpNf(
          tester,
          FocusGroup(
            id: 'panel',
            kind: FocusGroupKind.panel,
            onEdge: (d) {
              edges.add(d.name);
              return false;
            },
            child: const Column(
              children: [
                TestStop('above', size: Size(100, 40)),
                FocusGroup(
                  id: 'chips',
                  kind: FocusGroupKind.chips,
                  child: Row(
                    textDirection: TextDirection.rtl,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TestStop(
                        'c0',
                        order: 0,
                        autofocus: true,
                        size: Size(60, 40),
                      ),
                      TestStop('c1', order: 1, size: Size(60, 40)),
                      TestStop('c2', order: 2, size: Size(60, 40)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'R');
        expectFocus('c1');
        await press(tester, 'RR');
        expectFocus('c2');
        expect(edges, isEmpty);
        await press(tester, 'LLL');
        expectFocus('c0');
        expect(edges, ['left']);
        await press(tester, 'U');
        expectFocus('above');
      },
    );

    // Plan 3F (Ruling 3F-62): a row-like group may leave at its forward end,
    // as Explore's segments hand Right from the last segment to Filters; by
    // default focus stays there, as every other screen has it.
    testWidgets(
      'a row-like group keeps focus at its end by default; one that leaves at '
      'its end hands the press to the group around it, which moves on by its '
      'own kind, in both directions, and its start still asks the edge rule',
      (tester) async {
        for (final kind in [
          FocusGroupKind.row,
          FocusGroupKind.band,
          FocusGroupKind.tabs,
          FocusGroupKind.chips,
        ]) {
          for (final direction in TextDirection.values) {
            for (final leaves in [false, true]) {
              final why =
                  '${kind.name}, ${direction.name}, '
                  '${leaves ? 'leaving at its end' : 'by default'}';
              final rtl = direction == TextDirection.rtl;
              final end = rtl ? 'L' : 'R';
              final start = rtl ? 'R' : 'L';
              final edges = <String>[];
              await pumpNf(
                tester,
                FocusGroup(
                  id: 'panel',
                  kind: FocusGroupKind.panel,
                  onEdge: (d) {
                    edges.add(d.name);
                    return false;
                  },
                  child: Center(
                    child: FocusGroup(
                      id: 'line',
                      kind: FocusGroupKind.band,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FocusGroup(
                            id: 'group',
                            kind: kind,
                            leavesAtEnd: leaves,
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TestStop(
                                  's0',
                                  order: 0,
                                  autofocus: true,
                                  size: Size(60, 40),
                                ),
                                TestStop('s1', order: 1, size: Size(60, 40)),
                              ],
                            ),
                          ),
                          const TestStop('after', size: Size(60, 40)),
                        ],
                      ),
                    ),
                  ),
                ),
                preset: FormFactorPreset.tv,
                textDirection: direction,
              );
              expect(focusedStopId(), 's0', reason: why);
              await press(tester, end);
              expect(focusedStopId(), 's1', reason: why);
              await press(tester, end);
              expect(
                focusedStopId(),
                leaves ? 'after' : 's1',
                reason: '$why: at its end',
              );
              expect(edges, isEmpty, reason: '$why: no edge rule at its end');
              if (leaves) {
                // The line around it, a band, keeps focus at its own end.
                await press(tester, end);
                expect(
                  focusedStopId(),
                  'after',
                  reason: "$why: the line's end",
                );
                // Back into the group, on the stop it left.
                await press(tester, start);
                expect(focusedStopId(), 's1', reason: '$why: back in');
              }
              await press(tester, start);
              expect(focusedStopId(), 's0', reason: why);
              await press(tester, start);
              expect(focusedStopId(), 's0', reason: '$why: at its start');
              expect(edges, [
                if (rtl) 'right' else 'left',
              ], reason: '$why: the edge rule at its start');
            }
          }
        }
      },
    );

    testWidgets(
      'right to left, a grid hands Right from its first column to the edge rule, and keeps focus at its last',
      (tester) async {
        final edges = <String>[];
        await pumpNf(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.panel,
            onEdge: (d) {
              edges.add(d.name);
              return false;
            },
            child: FocusGroup(
              id: 'grid',
              kind: FocusGroupKind.grid,
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: SizedBox(
                  width: 330,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (var i = 0; i < 6; i++)
                        TestStop('g$i', order: i, autofocus: i == 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
          textDirection: TextDirection.rtl,
        );
        await press(tester, 'R');
        expectFocus('g0');
        expect(edges, ['right']);
        await press(tester, 'LLL');
        expectFocus('g2');
        await press(tester, 'D');
        expectFocus('g5');
        expect(edges, ['right'], reason: 'the end of a row keeps focus');
      },
    );

    testWidgets(
      'right to left, a rail hands Left, its end, to the edge rule, and keeps focus on Right',
      (tester) async {
        final edges = <String>[];
        await pumpNf(
          tester,
          FocusGroup(
            id: 'panel',
            kind: FocusGroupKind.panel,
            onEdge: (d) {
              edges.add(d.name);
              return false;
            },
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FocusGroup(
                  id: 'rail',
                  kind: FocusGroupKind.rail,
                  child: Column(
                    children: [
                      TestStop(
                        'r0',
                        order: 0,
                        autofocus: true,
                        size: Size(40, 40),
                      ),
                      TestStop('r1', order: 1, size: Size(40, 40)),
                    ],
                  ),
                ),
                TestStop('content', size: Size(200, 40)),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
          textDirection: TextDirection.rtl,
        );
        await press(tester, 'L');
        expectFocus('r0');
        expect(edges, ['left']);
        await press(tester, 'R');
        expectFocus('r0');
        expect(edges, ['left']);
      },
    );

    testWidgets(
      'right to left, a list leaves by its start, Right, and by its end, Left',
      (tester) async {
        await pumpNf(
          tester,
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TestStop('start-side', size: Size(100, 40)),
              FocusGroup(
                id: 'list',
                kind: FocusGroupKind.list,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TestStop(
                      'i0',
                      order: 0,
                      autofocus: true,
                      size: Size(100, 40),
                    ),
                    TestStop('i1', order: 1, size: Size(100, 40)),
                  ],
                ),
              ),
              TestStop('end-side', size: Size(100, 40)),
            ],
          ),
          preset: FormFactorPreset.tv,
          textDirection: TextDirection.rtl,
        );
        await press(tester, 'R');
        expectFocus('start-side');
        await press(tester, 'L');
        expectFocus('i0');
        await press(tester, 'L');
        expectFocus('end-side');
      },
    );

    testWidgets(
      'Up from a row in a panel leaves it, and the panel picks by geometry; the panel itself traps',
      (tester) async {
        final edges = <String>[];
        await pumpNf(
          tester,
          FocusGroup(
            id: 'panel',
            kind: FocusGroupKind.panel,
            onEdge: (d) {
              edges.add(d.name);
              return false;
            },
            child: Column(
              children: [
                const TestStop('top', size: Size(100, 40)),
                FocusGroup(
                  id: 'row',
                  kind: FocusGroupKind.row,
                  child: Row(
                    children: [
                      for (var c = 0; c < 2; c++)
                        TestStop(
                          'c$c',
                          order: c,
                          autofocus: c == 1,
                          size: const Size(80, 80),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'U');
        expectFocus('top');
        await press(tester, 'U');
        expectFocus('top');
        expect(edges, ['up']);
        await press(tester, 'D');
        expectFocus('c1');
      },
    );

    testWidgets(
      'a panel that finds nothing asks its onEdge and never lets the press out',
      (tester) async {
        final edges = <String>[];
        await pumpNf(
          tester,
          Row(
            children: [
              FocusGroup(
                id: 'panel',
                kind: FocusGroupKind.panel,
                onEdge: (d) {
                  edges.add(d.name);
                  return false;
                },
                child: const TestStop(
                  'inside',
                  autofocus: true,
                  size: Size(80, 80),
                ),
              ),
              const TestStop('outside', size: Size(80, 80)),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'R');
        expectFocus('inside');
        expect(edges, ['right']);
      },
    );

    testWidgets('the first onEdge that moves focus ends the edge rule', (
      tester,
    ) async {
      final asked = <String>[];
      await pumpNf(
        tester,
        FocusGroup(
          id: 'outer',
          kind: FocusGroupKind.panel,
          onEdge: (_) {
            asked.add('outer');
            return true;
          },
          child: FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            onEdge: (_) {
              asked.add('row');
              return true;
            },
            child: const TestStop('c0', order: 0, autofocus: true),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'L');
      expect(asked, ['row']);
    });

    testWidgets(
      'a list leaves by its start and end, and by Down from its last child, for the group around it',
      (tester) async {
        await pumpNf(
          tester,
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FocusGroup(
                    id: 'list',
                    kind: FocusGroupKind.list,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TestStop(
                          'i0',
                          order: 0,
                          autofocus: true,
                          size: Size(100, 40),
                        ),
                        TestStop('i1', order: 1, size: Size(100, 40)),
                      ],
                    ),
                  ),
                  TestStop('beside', size: Size(100, 40)),
                ],
              ),
              TestStop('under', size: Size(100, 40)),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'R');
        expectFocus('beside');
        await press(tester, 'L');
        expectFocus('i0');
        await press(tester, 'DD');
        expectFocus('under');
      },
    );

    testWidgets(
      'a rail hands its end to the edge rule, and keeps focus at its start',
      (tester) async {
        final edges = <String>[];
        await pumpNf(
          tester,
          FocusGroup(
            id: 'panel',
            kind: FocusGroupKind.panel,
            onEdge: (d) {
              edges.add(d.name);
              return false;
            },
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FocusGroup(
                  id: 'rail',
                  kind: FocusGroupKind.rail,
                  child: Column(
                    children: [
                      TestStop(
                        'r0',
                        order: 0,
                        autofocus: true,
                        size: Size(40, 40),
                      ),
                      TestStop('r1', order: 1, size: Size(40, 40)),
                    ],
                  ),
                ),
                TestStop('content', size: Size(200, 40)),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'R');
        expectFocus('r0');
        await press(tester, 'L');
        expectFocus('r0');
        expect(edges, ['right']);
      },
    );

    // Plan 3B, Ruling 3B-44: Down from a grid's last row leaves the grid, as
    // Up from its first row does; with nothing below, focus stays and the
    // edge rule hears Down.
    testWidgets(
      "a grid hands its first column's start to the edge rule, and leaves by Up from its first row and by Down from its last: with nothing below, Down keeps focus and the edge rule hears it",
      (tester) async {
        final edges = <String>[];
        await pumpNf(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.panel,
            onEdge: (d) {
              edges.add(d.name);
              return false;
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TestStop('above', size: Size(100, 40)),
                FocusGroup(
                  id: 'grid',
                  kind: FocusGroupKind.grid,
                  child: SizedBox(
                    width: 330,
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var i = 0; i < 6; i++)
                          TestStop('g$i', order: i, autofocus: i == 0),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'L');
        expectFocus('g0');
        expect(edges, ['left']);
        await press(tester, 'RRR');
        expectFocus('g2');
        expect(edges, ['left'], reason: "a row's end keeps focus, unasked");
        await press(tester, 'DD');
        expectFocus('g5');
        expect(
          edges,
          ['left', 'down'],
          reason:
              'Down from the last row, with nothing below, asks the edge rule',
        );
        await press(tester, 'UU');
        expectFocus('above');
        expect(edges, ['left', 'down'], reason: 'Up found the stop above');
      },
    );

    for (final direction in TextDirection.values) {
      for (final (count, row) in [(6, 'full'), (5, 'short')]) {
        testWidgets(
          "${direction.name}: a grid's Down from each card of its $row last row leaves the grid for the stop below it, and Up comes back to the card it left",
          (tester) async {
            final edges = <String>[];
            await pumpNf(
              tester,
              _gridOverStop(count, edges),
              preset: FormFactorPreset.tv,
              textDirection: direction,
            );
            // The next card of a row lies to the end: the right, or the left
            // in right to left.
            final next = direction == TextDirection.ltr ? 'R' : 'L';
            await press(tester, 'D');
            expectFocus('g3');
            for (var i = 3; i < count; i++) {
              if (i > 3) {
                await press(tester, next);
                expectFocus('g$i');
              }
              await press(tester, 'D');
              expectFocus('below');
              await press(tester, 'U');
              expectFocus('g$i');
            }
            expect(edges, isEmpty, reason: 'the stop below took each press');
          },
        );
      }
    }

    testWidgets(
      "a grid's Down from the row above a short last row, in a column the row lacks, takes the row's last card, with a stop below the grid",
      (tester) async {
        await pumpNf(
          tester,
          _gridOverStop(5, <String>[]),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'RR');
        expectFocus('g2');
        await press(tester, 'D');
        expectFocus('g4');
        await press(tester, 'D');
        expectFocus('below');
      },
    );

    testWidgets(
      'a grid\'s Down goes to the next row even when its card there lies far across, as a short row\'s does',
      (tester) async {
        // The beam rule would skip the next row's card for the one two rows
        // down, in the column.
        await pumpNf(
          tester,
          const FocusGroup(
            id: 'grid',
            kind: FocusGroupKind.grid,
            child: Stack(
              children: [
                Positioned(
                  left: 110,
                  top: 0,
                  child: TestStop('top', order: 0, autofocus: true),
                ),
                Positioned(
                  left: 800,
                  top: 110,
                  child: TestStop('next-row', order: 1),
                ),
                Positioned(
                  left: 110,
                  top: 220,
                  child: TestStop('in-column', order: 2),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('next-row');
      },
    );

    testWidgets(
      'Up from outside never enters a rail, even one that lies that way',
      (tester) async {
        // The rail ends at 120; the stop sits below it and to its right.
        await pumpNf(
          tester,
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FocusGroup(
                id: 'rail',
                kind: FocusGroupKind.rail,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TestStop('rail0', order: 0, size: Size(40, 40)),
                    TestStop('rail1', order: 1, size: Size(40, 40)),
                    TestStop('rail2', order: 2, size: Size(40, 40)),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: 200),
                child: TestStop(
                  'content',
                  autofocus: true,
                  size: Size(200, 40),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'U');
        expectFocus('content');
      },
    );

    testWidgets('Up and Down from outside pass over a rail in a list', (
      tester,
    ) async {
      await pumpNf(
        tester,
        const FocusGroup(
          id: 'list',
          kind: FocusGroupKind.list,
          child: Column(
            children: [
              FocusGroup(
                id: 'row-a',
                kind: FocusGroupKind.row,
                order: 0,
                child: TestStop('a0', order: 0, autofocus: true),
              ),
              FocusGroup(
                id: 'rail',
                kind: FocusGroupKind.rail,
                order: 1,
                child: TestStop('r0', order: 0),
              ),
              FocusGroup(
                id: 'row-b',
                kind: FocusGroupKind.row,
                order: 2,
                child: TestStop('b0', order: 0),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      expectFocus('b0');
      await press(tester, 'U');
      expectFocus('a0');
    });

    testWidgets(
      'the edge rule reaches the group around a nested navigator, but a press never crosses into another route',
      (tester) async {
        final edges = <String>[];
        await pumpNf(
          tester,
          Row(
            children: [
              const TestStop('outside', size: Size(80, 80)),
              Expanded(
                child: FocusGroup(
                  id: 'shell-content',
                  kind: FocusGroupKind.panel,
                  onEdge: (d) {
                    edges.add(d.name);
                    return false;
                  },
                  child: Column(
                    children: [
                      Expanded(
                        child: Navigator(
                          pages: const [
                            MaterialPage<void>(
                              key: ValueKey('/tab'),
                              child: FocusGroup(
                                id: 'row',
                                kind: FocusGroupKind.row,
                                child: Row(
                                  children: [
                                    TestStop(
                                      'c0',
                                      order: 0,
                                      autofocus: true,
                                      size: Size(80, 80),
                                    ),
                                    TestStop(
                                      'c1',
                                      order: 1,
                                      size: Size(80, 80),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          onDidRemovePage: (_) {},
                        ),
                      ),
                      // In the group around the navigator, but in its route.
                      const TestStop('below', size: Size(80, 40)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('c0');
        // A plain search would go Left to the stop outside.
        await press(tester, 'L');
        expectFocus('c0');
        // Down leaves the row. The nested route's root finds nothing below,
        // for the stop below is in another route, and at its edge it asks the
        // groups around the route.
        await press(tester, 'D');
        expectFocus('c0');
        expect(edges, ['left', 'down']);
      },
    );

    testWidgets('a group in the route behind a dialog is never a candidate', (
      tester,
    ) async {
      await pumpNf(tester, const _Rows(), preset: FormFactorPreset.tv);
      final page = tester.element(find.byKey(TestStop.boxKey('a0')));
      unawaited(
        Navigator.of(page).push(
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
      await press(tester, 'ULD');
      expectFocus('ok');
    });
  });

  group('entering a group', () {
    testWidgets(
      'Down into a group never lands in a rail inside it, by its first child or by its memory',
      (tester) async {
        for (final entry in [FocusEntry.first, FocusEntry.remembered]) {
          await pumpNf(
            tester,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TestStop('top', autofocus: true, size: Size(400, 40)),
                FocusGroup(
                  id: 'body',
                  kind: FocusGroupKind.panel,
                  entry: entry,
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FocusGroup(
                        id: 'rail',
                        kind: FocusGroupKind.rail,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TestStop('r0', order: 0, size: Size(40, 40)),
                            TestStop('r1', order: 1, size: Size(40, 40)),
                          ],
                        ),
                      ),
                      TestStop('content', size: Size(200, 40)),
                    ],
                  ),
                ),
              ],
            ),
            preset: FormFactorPreset.tv,
          );
          // The panel's first child is the rail.
          await press(tester, 'D');
          expectFocus('content');
          // Now the panel remembers a stop in the rail.
          Focus.of(tester.element(find.byKey(TestStop.boxKey('r1'))))
              .requestFocus();
          await tester.pump();
          Focus.of(tester.element(find.byKey(TestStop.boxKey('top'))))
              .requestFocus();
          await tester.pump();
          await press(tester, 'D');
          expectFocus('content');
        }
      },
    );

    testWidgets(
      'a remembered stop that is no longer mounted gives way to the first',
      (tester) async {
        final showB2 = ValueNotifier<bool>(true);
        addTearDown(showB2.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            child: Column(
              children: [
                const FocusGroup(
                  id: 'row-a',
                  kind: FocusGroupKind.row,
                  order: 0,
                  child: TestStop('a0', order: 0, autofocus: true),
                ),
                FocusGroup(
                  id: 'row-b',
                  kind: FocusGroupKind.row,
                  order: 1,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: showB2,
                    builder: (_, shown, _) => Row(
                      children: [
                        const TestStop('b0', key: ValueKey('b0'), order: 0),
                        const TestStop('b1', key: ValueKey('b1'), order: 1),
                        if (shown)
                          const TestStop('b2', key: ValueKey('b2'), order: 2),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'DRRU');
        expectFocus('a0');
        showB2.value = false;
        await tester.pump();
        await press(tester, 'D');
        expectFocus('b0');
      },
    );

    testWidgets(
      'a remembered stop that has moved out of the group gives way to the first',
      (tester) async {
        final roamer = GlobalKey();
        final inRowA = ValueNotifier<bool>(false);
        addTearDown(inRowA.dispose);
        Widget row(String r, int order, {required bool withRoamer}) =>
            FocusGroup(
              id: 'row-$r',
              kind: FocusGroupKind.row,
              order: order,
              child: Row(
                children: [
                  TestStop('${r}0', order: 0, autofocus: r == 'a'),
                  if (withRoamer) TestStop('x', key: roamer, order: 1),
                ],
              ),
            );
        await pumpNf(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            child: ValueListenableBuilder<bool>(
              valueListenable: inRowA,
              builder: (_, moved, _) => Column(
                children: [
                  row('a', 0, withRoamer: moved),
                  row('b', 1, withRoamer: !moved),
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'DR');
        expectFocus('x');
        await press(tester, 'U');
        expectFocus('a0');
        // The stop row b remembers is still mounted, now in row a.
        inRowA.value = true;
        await tester.pump();
        await press(tester, 'D');
        expectFocus('b0');
      },
    );

    testWidgets('a group entered first ignores what it remembers', (
      tester,
    ) async {
      await pumpNf(
        tester,
        FocusGroup(
          id: 'page',
          kind: FocusGroupKind.list,
          child: Column(
            children: [
              for (final (i, r) in ['a', 'b'].indexed)
                FocusGroup(
                  id: 'row-$r',
                  kind: FocusGroupKind.row,
                  entry: r == 'b' ? FocusEntry.first : FocusEntry.remembered,
                  order: i,
                  child: Row(
                    children: [
                      for (var c = 0; c < 3; c++)
                        TestStop(
                          '$r$c',
                          order: c,
                          autofocus: r == 'a' && c == 1,
                          size: const Size(80, 80),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DRR');
      expectFocus('b2');
      await press(tester, 'U');
      expectFocus('a1');
      await press(tester, 'D');
      expectFocus('b0');
    });

    testWidgets(
      'a group entered nearest with nothing in the direction of the press takes the child whose centre is nearest',
      (tester) async {
        // band1 sits beside band0, not below it, and its child nearer to x0
        // comes second in its order.
        await pumpNf(
          tester,
          const FocusGroup(
            id: 'list',
            kind: FocusGroupKind.list,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FocusGroup(
                  id: 'band0',
                  kind: FocusGroupKind.band,
                  order: 0,
                  child: TestStop(
                    'x0',
                    order: 0,
                    autofocus: true,
                    size: Size(60, 60),
                  ),
                ),
                FocusGroup(
                  id: 'band1',
                  kind: FocusGroupKind.band,
                  entry: FocusEntry.nearest,
                  order: 1,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TestStop('y1', order: 1, size: Size(60, 60)),
                      TestStop('y0', order: 0, size: Size(60, 60)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('y1');
      },
    );

    testWidgets(
      'a card kept alive offscreen has no box, so it never wins a nearest entry, though it comes first (1D Ruling 54)',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        // As above, the cards sit beside x0, not below it, and the first of
        // them in their order, c0, will be kept alive offscreen.
        await pumpNf(
          tester,
          FocusGroup(
            id: 'list',
            kind: FocusGroupKind.list,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FocusGroup(
                  id: 'band0',
                  kind: FocusGroupKind.band,
                  order: 0,
                  child: TestStop(
                    'x0',
                    order: 0,
                    autofocus: true,
                    size: Size(60, 60),
                  ),
                ),
                Expanded(
                  child: FocusGroup(
                    id: 'cards',
                    kind: FocusGroupKind.band,
                    entry: FocusEntry.nearest,
                    order: 1,
                    child: SizedBox(
                      height: 60,
                      child: ListView(
                        controller: controller,
                        scrollDirection: Axis.horizontal,
                        scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                        children: [
                          for (var i = 0; i < 20; i++)
                            _KeptAlive(
                              TestStop(
                                'c$i',
                                order: i,
                                size: const Size(100, 60),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        // c0 to c4 scroll out of the view and its cache, and stay mounted.
        // Flutter lays them out no longer and gives them a zero paint
        // transform, through which they measure as NaN. c5, first in view, is
        // the card whose centre is nearest x0's.
        controller.jumpTo(510);
        await tester.pump();
        expect(
          find.byKey(TestStop.boxKey('c0'), skipOffstage: false),
          findsOneWidget,
        );
        await press(tester, 'D');
        expectFocus('c5');
      },
    );

    group('on a stop it names', () {
      /// A header of a source, a search and a filters button, entered by
      /// [entry] on [named], over a card that has focus and lies right under
      /// the source.
      Widget header({
        FocusEntry entry = FocusEntry.first,
        String? named = 'search',
        bool search = true,
        bool searchTakesFocus = true,
      }) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FocusGroup(
            id: 'header',
            kind: FocusGroupKind.band,
            entry: entry,
            entryStopId: named,
            child: Row(
              children: [
                const TestStop('source', size: Size(100, 40)),
                if (search)
                  ExcludeFocus(
                    excluding: !searchTakesFocus,
                    child: const TestStop('search', size: Size(200, 40)),
                  ),
                const TestStop('filters', size: Size(100, 40)),
              ],
            ),
          ),
          const TestStop('card', autofocus: true, size: Size(100, 40)),
        ],
      );

      Future<void> pump(WidgetTester tester, Widget page) =>
          pumpNf(tester, page, preset: FormFactorPreset.tv);

      testWidgets('an arrow lands on it, past the child that stands first and '
          'lies nearer, and moves on in the order', (tester) async {
        await pump(tester, header());
        await press(tester, 'U');
        expectFocus('search');
        await press(tester, 'L');
        expectFocus('source');
        await press(tester, 'RR');
        expectFocus('filters');
        // First is first: what it remembers counts for nothing.
        await press(tester, 'DU');
        expectFocus('search');
      });

      testWidgets('so does a request to enter it, with no press', (
        tester,
      ) async {
        await pump(tester, header());
        final engine = FocusEngine.of(tester.element(find.byType(Row).first));
        expect(engine.requestEntry('header'), isTrue);
        await tester.pump();
        expectFocus('search');
      });

      testWidgets('while it is there and can take focus, else on the first '
          'child', (tester) async {
        await pump(tester, header(search: false));
        await press(tester, 'U');
        expectFocus('source');
        await pump(tester, header(searchTakesFocus: false));
        await press(tester, 'DU');
        expectFocus('source');
        await pump(tester, header(named: null));
        await press(tester, 'DU');
        expectFocus('source');
      });

      testWidgets('and a remembered stop goes before it', (tester) async {
        await pump(tester, header(entry: FocusEntry.remembered));
        await press(tester, 'U');
        expectFocus('search');
        await press(tester, 'RDU');
        expectFocus('filters');
      });

      testWidgets('and Tab goes through the group in its order', (
        tester,
      ) async {
        await pump(tester, header());
        await press(tester, 'U');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expectFocus('filters');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expectFocus('source');
      });
    });

    group('and another band lies over its top', () {
      /// A page: a hero 300 high, its button at the foot, a header over its top
      /// 60, of which the hero says [covered], and a row under it.
      Widget page({required double covered}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 400,
            height: 300,
            child: Stack(
              children: [
                Positioned.fill(
                  child: FocusGroup(
                    id: 'hero',
                    kind: FocusGroupKind.band,
                    coveredTop: covered,
                    child: const Align(
                      alignment: Alignment.bottomLeft,
                      child: TestStop('hero.info', size: Size(100, 40)),
                    ),
                  ),
                ),
                const FocusGroup(
                  id: 'header',
                  kind: FocusGroupKind.band,
                  child: Padding(
                    padding: EdgeInsets.only(top: 20),
                    child: TestStop(
                      'source',
                      autofocus: true,
                      size: Size(100, 40),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            child: TestStop('card', size: Size(100, 40)),
          ),
        ],
      );

      testWidgets('Down from that band comes to it, and Up goes back, once it '
          'says how much is covered', (tester) async {
        await pumpNf(
          tester,
          page(covered: 60),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'D');
        expectFocus('hero.info');
        await press(tester, 'D');
        expectFocus('card');
        await press(tester, 'UU');
        expectFocus('source');
      });

      testWidgets('else Down passes it by, as its box starts above that band', (
        tester,
      ) async {
        await pumpNf(
          tester,
          page(covered: 0),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'D');
        expectFocus('card');
        await pumpNf(
          tester,
          page(covered: 60),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'UU');
        await press(tester, 'D');
        expectFocus('hero.info');
      });

      testWidgets('more than all of it leaves no box above its foot', (
        tester,
      ) async {
        await pumpNf(
          tester,
          page(covered: 900),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'DD');
        expectFocus('card');
        await press(tester, 'U');
        expectFocus('hero.info');
      });
    });

    testWidgets('a child group is entered by its own rule', (tester) async {
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('top', size: Size(100, 40)),
            FocusGroup(
              id: 'rows',
              kind: FocusGroupKind.list,
              entry: FocusEntry.first,
              child: Column(
                children: [
                  for (final (i, r) in ['a', 'b'].indexed)
                    FocusGroup(
                      id: 'row-$r',
                      kind: FocusGroupKind.row,
                      order: i,
                      child: Row(
                        children: [
                          for (var c = 0; c < 3; c++)
                            TestStop(
                              '$r$c',
                              order: c,
                              autofocus: r == 'a' && c == 2,
                              size: const Size(80, 80),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DUU');
      expectFocus('top');
      // The list is entered on its first row, and the row on its remembered
      // card.
      await press(tester, 'D');
      expectFocus('a2');
    });
  });

  group('tabs', () {
    testWidgets(
      'a group entered on its memory lands on the selected tab when that memory is in a tabs group inside it',
      (tester) async {
        // 1D Ruling 36 (the review's probe PA).
        await pumpNf(
          tester,
          Column(
            children: [
              FocusGroup(
                id: 'top',
                kind: FocusGroupKind.row,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FocusGroup(
                      id: 'tabs',
                      kind: FocusGroupKind.tabs,
                      selectedStopId: 't2',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 1; i <= 3; i++)
                            TestStop('t$i', order: i),
                        ],
                      ),
                    ),
                    const TestStop('search'),
                  ],
                ),
              ),
              const TestStop('content', autofocus: true),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        final seen = <String?>[];
        for (final key in ['U', 'R', 'D', 'U']) {
          await press(tester, key);
          seen.add(focusedStopId());
        }
        expect(seen, ['t2', 't3', 'content', 't2']);
      },
    );

    testWidgets(
      'with only the route\'s scope focused, an arrow into a route whose first stop is in a tabs group lands on its selected stop',
      (tester) async {
        // 1D Ruling 36 (the review's probe PG).
        await pumpNf(
          tester,
          Column(
            children: [
              FocusGroup(
                id: 'tabs',
                kind: FocusGroupKind.tabs,
                selectedStopId: 't2',
                child: Row(
                  children: [
                    for (var i = 1; i <= 3; i++) TestStop('t$i', order: i),
                  ],
                ),
              ),
              const TestStop('content'),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
        await press(tester, 'D');
        expectFocus('t2');
      },
    );

    testWidgets(
      'a group entered on its first child lands on the selected tab of a tabs group that comes first in it',
      (tester) async {
        await pumpNf(
          tester,
          Column(
            children: [
              const TestStop('above', autofocus: true),
              FocusGroup(
                id: 'top',
                kind: FocusGroupKind.row,
                entry: FocusEntry.first,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FocusGroup(
                      id: 'tabs',
                      kind: FocusGroupKind.tabs,
                      selectedStopId: 't2',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 1; i <= 3; i++)
                            TestStop('t$i', order: i),
                        ],
                      ),
                    ),
                    const TestStop('search'),
                  ],
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('t2');
        await press(tester, 'RU');
        expectFocus('above');
        await press(tester, 'D');
        expectFocus('t2');
      },
    );

    testWidgets(
      'Tab into a tabs group whose memory is in a tabs group inside it lands on the inner selected stop',
      (tester) async {
        // 1D Ruling 36 for Tab: the outer group has no selected stop, so Tab
        // takes its remembered stop, which the inner group replaces.
        await pumpNf(
          tester,
          Column(
            children: [
              const TestStop('before'),
              FocusGroup(
                id: 'outer',
                kind: FocusGroupKind.tabs,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TestStop('o1', order: 0),
                    FocusGroup(
                      id: 'inner',
                      kind: FocusGroupKind.tabs,
                      order: 1,
                      selectedStopId: 'i1',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 1; i <= 2; i++)
                            TestStop('i$i', order: i, autofocus: i == 2),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const TestStop('after'),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        expectFocus('i2');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('after');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        expectFocus('i1');
      },
    );

    testWidgets(
      'when tabs groups nest, the outermost one\'s selected stop wins',
      (tester) async {
        await pumpNf(
          tester,
          Column(
            children: [
              FocusGroup(
                id: 'top',
                kind: FocusGroupKind.row,
                child: FocusGroup(
                  id: 'outer',
                  kind: FocusGroupKind.tabs,
                  selectedStopId: 'o1',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const TestStop('o1', order: 0),
                      FocusGroup(
                        id: 'inner',
                        kind: FocusGroupKind.tabs,
                        order: 1,
                        selectedStopId: 'i1',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 1; i <= 2; i++)
                              TestStop('i$i', order: i),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const TestStop('content', autofocus: true),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        // Focus a stop of the inner tabs group, so that the row and both tabs
        // groups remember it.
        Focus.of(tester.element(find.byKey(TestStop.boxKey('i2'))))
            .requestFocus();
        await tester.pump();
        await press(tester, 'D');
        expectFocus('content');
        await press(tester, 'U');
        expectFocus('o1');
      },
    );

    testWidgets(
      'with no selected stop, Tab enters a tabs group on its first stop, then on its remembered one',
      (tester) async {
        await pumpNf(
          tester,
          Column(
            children: [
              const TestStop('before'),
              FocusGroup(
                id: 'tabs',
                kind: FocusGroupKind.tabs,
                child: Row(
                  children: [
                    for (var i = 1; i <= 3; i++) TestStop('t$i', order: i),
                  ],
                ),
              ),
              const TestStop('after'),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('t1');
        await press(tester, 'RR');
        expectFocus('t3');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('after');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        expectFocus('t3');
      },
    );

    testWidgets(
      'arrows reach the stops of a tabs group from outside, on its selected stop',
      (tester) async {
        await pumpNf(
          tester,
          Column(
            children: [
              const TestStop('before', autofocus: true),
              FocusGroup(
                id: 'tabs',
                kind: FocusGroupKind.tabs,
                selectedStopId: 't2',
                child: Row(
                  children: [
                    for (var i = 1; i <= 3; i++) TestStop('t$i', order: i),
                  ],
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        // Not its first stop, which the group's entry rule would take.
        await press(tester, 'D');
        expectFocus('t2');
      },
    );

    testWidgets(
      'a tabs group whose selected stop is not mounted in it, or cannot take focus, is entered by its entry rule',
      (tester) async {
        for (final (selected, why) in [
          ('gone', 'not mounted'),
          ('before', 'outside the group'),
          ('t2', 'unable to take focus'),
        ]) {
          await pumpNf(
            tester,
            Column(
              children: [
                const TestStop('before', autofocus: true),
                FocusGroup(
                  id: 'tabs',
                  kind: FocusGroupKind.tabs,
                  selectedStopId: selected,
                  child: const Row(
                    children: [
                      TestStop('t1', order: 1),
                      ExcludeFocus(child: TestStop('t2', order: 2)),
                      TestStop('t3', order: 3),
                    ],
                  ),
                ),
              ],
            ),
            preset: FormFactorPreset.tv,
          );
          await press(tester, 'D');
          expectFocus('t1');
          await press(tester, 'RU');
          expect(focusedStopId(), 'before', reason: why);
          await press(tester, 'D');
          expect(focusedStopId(), 't3', reason: '$why: the remembered stop');
        }
      },
    );

    testWidgets(
      'Tab into a tabs group that comes first, with nothing focused, lands on its selected stop',
      (tester) async {
        await pumpNf(
          tester,
          Column(
            children: [
              FocusGroup(
                id: 'tabs',
                kind: FocusGroupKind.tabs,
                selectedStopId: 't2',
                child: Row(
                  children: [
                    for (var i = 1; i <= 3; i++) TestStop('t$i', order: i),
                  ],
                ),
              ),
              const TestStop('after'),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(focusedStopId(), isNull);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('t2');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('after');
      },
    );

    testWidgets(
      'with a stop in a group nested in a tabs group, Tab and Shift+Tab still leave the tabs group',
      (tester) async {
        // 1D Ruling 33: Flutter splits Tab's members at the nested group.
        await pumpNf(
          tester,
          const Column(
            children: [
              TestStop('before'),
              FocusGroup(
                id: 'tabs',
                kind: FocusGroupKind.tabs,
                selectedStopId: 't1',
                child: Row(
                  children: [
                    TestStop('t1', order: 0),
                    FocusGroup(
                      id: 'more',
                      kind: FocusGroupKind.chips,
                      order: 1,
                      child: Row(
                        children: [
                          TestStop('t2', order: 0, autofocus: true),
                          TestStop('t3', order: 1),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              TestStop('after'),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        expectFocus('t2');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('after');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        expectFocus('t1'); // the selected stop
        await press(tester, 'RR');
        expectFocus('t3');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        expectFocus('before');
      },
    );

    testWidgets(
      'a focus in no stop, in a group nested in a tabs group, also leaves the tabs group by Tab',
      (tester) async {
        final plain = FocusNode(debugLabel: 'plain');
        addTearDown(plain.dispose);
        await pumpNf(
          tester,
          Column(
            children: [
              const TestStop('before'),
              FocusGroup(
                id: 'tabs',
                kind: FocusGroupKind.tabs,
                selectedStopId: 't1',
                child: Row(
                  children: [
                    const TestStop('t1', order: 0),
                    FocusGroup(
                      id: 'more',
                      kind: FocusGroupKind.chips,
                      order: 1,
                      child: Focus(
                        focusNode: plain,
                        autofocus: true,
                        child: const SizedBox(width: 100, height: 100),
                      ),
                    ),
                  ],
                ),
              ),
              const TestStop('after'),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(plain.hasPrimaryFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('after');
      },
    );

    testWidgets(
      'a tabs group whose stops all sit in a nested group is still one Tab stop',
      (tester) async {
        await pumpNf(
          tester,
          const Column(
            children: [
              TestStop('before', autofocus: true),
              FocusGroup(
                id: 'tabs',
                kind: FocusGroupKind.tabs,
                selectedStopId: 't2',
                child: FocusGroup(
                  id: 'inner',
                  kind: FocusGroupKind.chips,
                  child: Row(
                    children: [
                      TestStop('t1', order: 0),
                      TestStop('t2', order: 1),
                      TestStop('t3', order: 2),
                    ],
                  ),
                ),
              ),
              TestStop('after'),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('t2');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus('after');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        expectFocus('t2');
      },
    );
  });

  group('slivers', () {
    testWidgets(
      'a group around a sliver just below the view, laid out in its cache, is found by Down, and the reveal brings it in',
      (tester) async {
        // 1D Ruling 34. The list fills the 540 dp of the view, so the grid
        // starts at its bottom edge: laid out in the cache region, not painted.
        await pumpNf(
          tester,
          CustomScrollView(
            slivers: [
              SliverList.list(
                children: [
                  for (var i = 0; i < 9; i++)
                    TestStop(
                      's$i',
                      autofocus: i == 8,
                      size: const Size(400, 60),
                    ),
                ],
              ),
              FocusGroup(
                id: 'grid',
                kind: FocusGroupKind.grid,
                child: SliverGrid.count(
                  crossAxisCount: 4,
                  children: [
                    for (var i = 0; i < 8; i++) TestStop('g$i', order: i),
                  ],
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expect(tester.getRect(find.byKey(TestStop.boxKey('s8'))).bottom, 540);
        await press(tester, 'D');
        expectFocus('g0');
        await tester.pumpAndSettle(); // a single press glides (1D-10)
        final g0 = tester.getRect(find.byKey(TestStop.boxKey('g0')));
        expect(g0.top >= 0 && g0.bottom <= 540, isTrue, reason: '$g0');
      },
    );

    testWidgets(
      'a group around a sliver scrolled off above the view, laid out in its cache, is found by Up',
      (tester) async {
        final controller = ScrollController(initialScrollOffset: 240);
        addTearDown(controller.dispose);
        // The grid is one row of 240 dp, all of it above the view; the first
        // stop of the list is at the view's top edge.
        await pumpNf(
          tester,
          CustomScrollView(
            controller: controller,
            slivers: [
              FocusGroup(
                id: 'grid',
                kind: FocusGroupKind.grid,
                child: SliverGrid.count(
                  crossAxisCount: 4,
                  children: [
                    for (var i = 0; i < 4; i++) TestStop('g$i', order: i),
                  ],
                ),
              ),
              SliverList.list(
                children: [
                  for (var i = 0; i < 20; i++)
                    TestStop(
                      's$i',
                      autofocus: i == 0,
                      size: const Size(400, 60),
                    ),
                ],
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expect(tester.getRect(find.byKey(TestStop.boxKey('s0'))).top, 0);
        await press(tester, 'U');
        expectFocus('g0');
        await tester.pumpAndSettle(); // a single press glides (1D-10)
        expect(controller.offset, 0, reason: 'the reveal brought it in');
      },
    );

    testWidgets(
      'across a horizontal scroll view, Right finds a group around a sliver just past the view',
      (tester) async {
        await pumpNf(
          tester,
          CustomScrollView(
            scrollDirection: Axis.horizontal,
            slivers: [
              SliverList.list(
                children: [
                  for (var i = 0; i < 12; i++)
                    TestStop(
                      's$i',
                      autofocus: i == 11,
                      size: const Size(80, 80),
                    ),
                ],
              ),
              FocusGroup(
                id: 'more',
                kind: FocusGroupKind.row,
                child: SliverList.list(
                  children: [
                    for (var i = 0; i < 4; i++)
                      TestStop('m$i', order: i, size: const Size(80, 80)),
                  ],
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expect(tester.getRect(find.byKey(TestStop.boxKey('s11'))).right, 960);
        await press(tester, 'R');
        expectFocus('m0');
        final m0 = tester.getRect(find.byKey(TestStop.boxKey('m0')));
        expect(m0.left >= 0 && m0.right <= 960, isTrue, reason: '$m0');
      },
    );

    testWidgets(
      'in a reversed scroll view, Up finds a group around a sliver just past the top',
      (tester) async {
        await pumpNf(
          tester,
          CustomScrollView(
            reverse: true,
            slivers: [
              SliverList.list(
                children: [
                  for (var i = 0; i < 9; i++)
                    TestStop(
                      's$i',
                      autofocus: i == 8,
                      size: const Size(400, 60),
                    ),
                ],
              ),
              FocusGroup(
                id: 'grid',
                kind: FocusGroupKind.grid,
                child: SliverGrid.count(
                  crossAxisCount: 4,
                  children: [
                    for (var i = 0; i < 8; i++) TestStop('g$i', order: i),
                  ],
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expect(tester.getRect(find.byKey(TestStop.boxKey('s8'))).top, 0);
        await press(tester, 'U');
        expectFocus('g0');
        await tester.pumpAndSettle(); // a single press glides (1D-10)
        final g0 = tester.getRect(find.byKey(TestStop.boxKey('g0')));
        expect(g0.top >= 0 && g0.bottom <= 540, isTrue, reason: '$g0');
      },
    );
  });

  group('memory', () {
    testWidgets('no memory is written for a group in another route', (
      tester,
    ) async {
      await pumpNf(
        tester,
        FocusGroup(
          id: 'shell-content',
          kind: FocusGroupKind.panel,
          child: Navigator(
            pages: const [
              MaterialPage<void>(
                key: ValueKey('/tab'),
                child: FocusGroup(
                  id: 'row',
                  kind: FocusGroupKind.row,
                  child: Row(
                    children: [
                      TestStop('c0', order: 0, autofocus: true),
                      TestStop('c1', order: 1),
                    ],
                  ),
                ),
              ),
            ],
            onDidRemovePage: (_) {},
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final inner = tester.element(find.byKey(TestStop.boxKey('c0')));
      final outer = tester.element(find.byType(Navigator).last);
      final memory = FocusMemory.of(inner);
      final innerRoute = FocusMemory.routeKeyOf(inner);
      final outerRoute = FocusMemory.routeKeyOf(outer);
      expect(innerRoute, const ValueKey('/tab'));
      expect(outerRoute, isNot(innerRoute));
      expect(memory.lastStop(innerRoute, 'row'), 'c0');
      expect(memory.lastStop(innerRoute, 'shell-content'), isNull);
      expect(memory.lastStop(outerRoute, 'shell-content'), isNull);
    });

    testWidgets(
      'every focus change is remembered, whoever made it, for each group around the stop in its route',
      (tester) async {
        await pumpNf(
          tester,
          const Column(
            children: [
              TestStop('loose', size: Size(80, 40)),
              _Rows(),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(find.byKey(TestStop.boxKey('a0')));
        final memory = FocusMemory.of(context);
        final route = FocusMemory.routeKeyOf(context);
        expect(memory.lastStop(route, 'row-a'), 'a3', reason: 'autofocus');
        Focus.of(tester.element(find.byKey(TestStop.boxKey('b4'))))
            .requestFocus();
        await tester.pump();
        expect(memory.lastStop(route, 'row-b'), 'b4');
        expect(memory.lastStop(route, 'page'), 'b4');
        expect(memory.lastStop(route, 'row-a'), 'a3');
        expect(memory.lastFocused(route), 'b4');
        Focus.of(tester.element(find.byKey(TestStop.boxKey('loose'))))
            .requestFocus();
        await tester.pump();
        expect(memory.lastFocused(route), 'loose');
        expect(memory.lastStop(route, 'page'), 'b4');
        Focus.of(tester.element(find.byKey(TestStop.boxKey('b4'))))
            .requestFocus();
        await tester.pump();
        await press(tester, 'U');
        expectFocus('a3');
        await press(tester, 'D');
        expectFocus('b4');
      },
    );

    test(
      'it keeps 64 page keys, and the one used least recently goes first',
      () {
        final memory = FocusMemory();
        for (var i = 0; i < 64; i++) {
          memory.remember(ValueKey('/p$i'), 'row', 's$i');
        }
        // Reading /p0 uses it, so /p1 is now the one used least recently.
        expect(memory.lastStop(const ValueKey('/p0'), 'row'), 's0');
        memory.remember(const ValueKey('/p64'), 'row', 's64');
        expect(memory.lastStop(const ValueKey('/p1'), 'row'), isNull);
        expect(memory.lastStop(const ValueKey('/p0'), 'row'), 's0');
        expect(memory.lastStop(const ValueKey('/p64'), 'row'), 's64');
        for (var i = 2; i < 64; i++) {
          expect(memory.lastStop(ValueKey('/p$i'), 'row'), 's$i');
        }
      },
    );

    test('a route with no page key is remembered by the route itself, apart from every other', () {
      final memory = FocusMemory();
      final first = MaterialPageRoute<void>(builder: (_) => const SizedBox());
      final second = MaterialPageRoute<void>(builder: (_) => const SizedBox());
      memory.remember(first, 'row', 'a');
      memory.rememberFocused(first, 'a');
      for (var i = 0; i < 70; i++) {
        memory.remember(ValueKey('/p$i'), 'row', 's$i');
      }
      expect(memory.lastStop(first, 'row'), 'a');
      expect(memory.lastFocused(first), 'a');
      expect(memory.lastStop(second, 'row'), isNull);
      expect(memory.lastFocused(second), isNull);
    });

    test(
      'forget ends what is remembered for one page key, and for no other',
      () {
        final memory = FocusMemory();
        for (final key in const [ValueKey('/a'), ValueKey('/b')]) {
          memory.remember(key, 'row', 'stop${key.value}');
          memory.remember(key, 'page', 'stop${key.value}');
          memory.rememberFocused(key, 'last${key.value}');
        }
        memory.forget(const ValueKey('/a'));
        expect(memory.lastStop(const ValueKey('/a'), 'row'), isNull);
        expect(memory.lastStop(const ValueKey('/a'), 'page'), isNull);
        expect(memory.lastFocused(const ValueKey('/a')), isNull);
        expect(memory.lastStop(const ValueKey('/b'), 'row'), 'stop/b');
        expect(memory.lastStop(const ValueKey('/b'), 'page'), 'stop/b');
        expect(memory.lastFocused(const ValueKey('/b')), 'last/b');
      },
    );

    test('a page key that is forgotten starts afresh, and forgetting it frees a place among the 64', () {
      final memory = FocusMemory();
      for (var i = 0; i < 64; i++) {
        memory.remember(ValueKey('/p$i'), 'row', 's$i');
      }
      memory.forget(const ValueKey('/p3'));
      // Sixty-three keys are left, so the 65th pushes nobody out.
      memory.remember(const ValueKey('/p64'), 'row', 's64');
      for (var i = 0; i < 65; i++) {
        expect(
          memory.lastStop(ValueKey('/p$i'), 'row'),
          i == 3 ? isNull : 's$i',
          reason: '/p$i',
        );
      }
      memory.remember(const ValueKey('/p3'), 'row', 'again');
      expect(memory.lastStop(const ValueKey('/p3'), 'row'), 'again');
      expect(memory.lastFocused(const ValueKey('/p3')), isNull);
    });

    test('forget leaves a route with no page key alone, and a key never remembered is harmless', () {
      final memory = FocusMemory();
      final route = MaterialPageRoute<void>(builder: (_) => const SizedBox());
      memory.remember(route, 'row', 'a');
      memory.rememberFocused(route, 'a');
      memory.remember(const ValueKey('/kept'), 'row', 'k');
      // What is remembered for a route object goes with the route.
      memory.forget(route);
      memory.forget(const ValueKey('/never'));
      expect(memory.lastStop(route, 'row'), 'a');
      expect(memory.lastFocused(route), 'a');
      expect(memory.lastStop(const ValueKey('/kept'), 'row'), 'k');
    });

    // Plan 3B, Ruling 3B-39: a grid page whose filter changes starts its
    // grid's memory afresh, and keeps the rest of the page's.
    test("forgetGroup ends one group's last stop and its order on one route, and nothing else", () {
      final memory = FocusMemory();
      const page = ValueKey('/grid');
      const other = ValueKey('/other');
      final route = MaterialPageRoute<void>(builder: (_) => const SizedBox());
      for (final key in [page, other, route]) {
        memory
          ..remember(key, 'grid', 'grid.40', order: 40)
          ..remember(key, 'grid-filters', 'grid-filters.2', order: 2)
          ..rememberFocused(key, 'grid-filters.2');
      }
      List<Object?> kept(Object key) => [
        memory.lastStop(key, 'grid'),
        memory.lastOrder(key, 'grid'),
        memory.lastStop(key, 'grid-filters'),
        memory.lastOrder(key, 'grid-filters'),
        memory.lastFocused(key),
      ];
      memory
        ..forgetGroup(page, 'grid')
        ..forgetGroup(route, 'grid');
      expect(kept(page), [null, null, 'grid-filters.2', 2, 'grid-filters.2']);
      expect(kept(route), [null, null, 'grid-filters.2', 2, 'grid-filters.2']);
      expect(kept(other), [
        'grid.40',
        40,
        'grid-filters.2',
        2,
        'grid-filters.2',
      ]);
      // A group, a page key or a route never remembered is harmless, and
      // the group remembered again starts from there.
      memory
        ..forgetGroup(page, 'never')
        ..forgetGroup(const ValueKey('/never'), 'grid')
        ..forgetGroup(
          MaterialPageRoute<void>(builder: (_) => const SizedBox()),
          'grid',
        )
        ..remember(page, 'grid', 'grid.3', order: 3);
      expect(kept(page), ['grid.3', 3, 'grid-filters.2', 2, 'grid-filters.2']);
      expect(memory.lastStop(const ValueKey('/never'), 'grid'), isNull);
    });

    // Plan 3E, Ruling 3E-64(a): a row whose children moved under ids by
    // index, as a list newest first, points what its route remembers of the
    // child the viewer left at that child's new id.
    test('replaceStop moves what a route remembers of one stop to another: its '
        "last focused stop, and each group's, with the order beside it where "
        'one was kept; nothing else', () {
      final memory = FocusMemory();
      const page = ValueKey('/home');
      const other = ValueKey('/other');
      final route = MaterialPageRoute<void>(builder: (_) => const SizedBox());
      for (final key in [page, other, route]) {
        memory
          ..remember(key, 'row', 'row.2', order: 2)
          ..remember(key, 'row.band', 'row.2')
          ..remember(key, 'grid', 'grid.5', order: 5)
          ..rememberFocused(key, 'row.2');
      }
      List<Object?> kept(Object key) => [
        memory.lastFocused(key),
        memory.lastStop(key, 'row'),
        memory.lastOrder(key, 'row'),
        memory.lastStop(key, 'row.band'),
        memory.lastOrder(key, 'row.band'),
        memory.lastStop(key, 'grid'),
        memory.lastOrder(key, 'grid'),
      ];
      memory
        ..replaceStop(page, 'row.2', 'row.0', order: 0)
        ..replaceStop(route, 'row.2', 'row.0', order: 0);
      expect(kept(page), ['row.0', 'row.0', 0, 'row.0', null, 'grid.5', 5]);
      expect(kept(route), ['row.0', 'row.0', 0, 'row.0', null, 'grid.5', 5]);
      expect(kept(other), ['row.2', 'row.2', 2, 'row.2', null, 'grid.5', 5]);
      // The route's last focused stop moves only when it is the one
      // replaced.
      memory
        ..rememberFocused(page, 'grid.5')
        ..replaceStop(page, 'row.0', 'row.3', order: 3);
      expect(kept(page), ['grid.5', 'row.3', 3, 'row.3', null, 'grid.5', 5]);
      // A stop remembered nowhere, a key never remembered, and a stop
      // replaced by itself change nothing.
      memory
        ..replaceStop(page, 'row.9', 'row.1', order: 1)
        ..replaceStop(const ValueKey('/never'), 'row.3', 'row.1', order: 1)
        ..replaceStop(page, 'row.3', 'row.3', order: 7);
      expect(kept(page), ['grid.5', 'row.3', 3, 'row.3', null, 'grid.5', 5]);
      expect(memory.lastFocused(const ValueKey('/never')), isNull);
      expect(memory.lastStop(const ValueKey('/never'), 'row'), isNull);
    });

    testWidgets(
      'a route\'s key is its page\'s ValueKey, else the route itself; a context in no route has a key the engine knows',
      (tester) async {
        late BuildContext keyed, otherKey;
        await pumpNf(
          tester,
          Navigator(
            pages: [
              MaterialPage<void>(
                key: const ValueKey('/a'),
                child: Builder(
                  builder: (c) {
                    keyed = c;
                    return const SizedBox();
                  },
                ),
              ),
              MaterialPage<void>(
                key: const ObjectKey('/b'),
                child: Builder(
                  builder: (c) {
                    otherKey = c;
                    return const SizedBox();
                  },
                ),
              ),
            ],
            onDidRemovePage: (_) {},
          ),
          preset: FormFactorPreset.tv,
        );
        expect(FocusMemory.routeKeyOf(keyed), const ValueKey('/a'));
        expect(FocusMemory.routeKeyOf(otherKey), same(ModalRoute.of(otherKey)));
        late BuildContext pushed;
        unawaited(
          Navigator.of(otherKey).push(
            MaterialPageRoute<void>(
              builder: (c) {
                pushed = c;
                return const TestStop('pushed', size: Size(80, 40));
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(FocusMemory.routeKeyOf(pushed), same(ModalRoute.of(pushed)));
        expect(
          FocusEngine.of(pushed)
              .focusStop(FocusMemory.routeKeyOf(pushed), 'pushed'),
          isTrue,
        );
        await tester.pump();
        expectFocus('pushed');

        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: FocusEngine(
              child: Column(
                children: [
                  TestStop('a', autofocus: true, size: Size(80, 40)),
                  TestStop('b', size: Size(80, 40)),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        final bare = tester.element(find.byKey(TestStop.boxKey('a')));
        expect(ModalRoute.of(bare), isNull);
        expect(
          FocusEngine.of(bare).focusStop(FocusMemory.routeKeyOf(bare), 'b'),
          isTrue,
        );
        await tester.pump();
        expectFocus('b');
      },
    );

    testWidgets(
      'FocusMemory.of finds the memory of the engine above, and throws with none',
      (tester) async {
        await pumpNf(
          tester,
          const Column(
            children: [
              TestStop('a', autofocus: true, size: Size(80, 40)),
              TestStop('b', size: Size(80, 40)),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final a = tester.element(find.byKey(TestStop.boxKey('a')));
        final memory = FocusMemory.of(a);
        expect(
          FocusMemory.of(tester.element(find.byKey(TestStop.boxKey('b')))),
          same(memory),
        );
        expect(memory.lastFocused(FocusMemory.routeKeyOf(a)), 'a');

        await tester.pumpWidget(const SizedBox(key: ValueKey('bare')));
        expect(
          () => FocusMemory.of(
            tester.element(find.byKey(const ValueKey('bare'))),
          ),
          throwsA(
            isA<FlutterError>().having(
              (e) => e.message,
              'message',
              contains('No FocusEngine found above this context.'),
            ),
          ),
        );
      },
    );

    testWidgets(
      'focusStop says false, and moves nothing, for a route or a stop it does not know, or a stop that cannot take focus',
      (tester) async {
        await pumpNf(
          tester,
          const Column(
            children: [
              TestStop('a', autofocus: true, size: Size(80, 40)),
              ExcludeFocus(child: TestStop('busy', size: Size(80, 40))),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final a = tester.element(find.byKey(TestStop.boxKey('a')));
        final engine = FocusEngine.of(a);
        final route = FocusMemory.routeKeyOf(a);
        expect(engine.focusStop(const ValueKey('/nowhere'), 'a'), isFalse);
        expect(engine.focusStop(route, 'gone'), isFalse);
        expect(engine.focusStop(route, 'busy'), isFalse);
        await tester.pump();
        expectFocus('a');
      },
    );

    testWidgets("the memory keeps the focused stop's order beside its id", (
      tester,
    ) async {
      await pumpNf(
        tester,
        const Column(
          children: [
            TestStop('loose', size: Size(80, 40)),
            _Rows(),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('a0')));
      final memory = FocusMemory.of(context);
      final route = FocusMemory.routeKeyOf(context);
      List<Object?> kept(String group) => [
        memory.lastStop(route, group),
        memory.lastOrder(route, group),
      ];
      // a3 took focus first: its order beside its id, in the row it is in.
      expect(kept('row-a'), ['a3', 3]);
      // A stop's order is its place among its own group's children
      // (FocusStop.order), so the list round the rows keeps the id alone.
      expect(kept('page'), ['a3', null]);
      Focus.of(tester.element(find.byKey(TestStop.boxKey('b4'))))
          .requestFocus();
      await tester.pump();
      expect(
        [kept('row-b'), kept('page'), kept('row-a')],
        [
          ['b4', 4],
          ['b4', null],
          ['a3', 3],
        ],
      );

      // A stop remembered with no order leaves none beside its id, not the
      // one remembered before it; and forget ends both.
      const key = ValueKey('/p');
      final keyed = FocusMemory()..remember(key, 'row', 's1', order: 1);
      expect(
        [keyed.lastStop(key, 'row'), keyed.lastOrder(key, 'row')],
        ['s1', 1],
      );
      keyed.remember(key, 'row', 'plain');
      expect(
        [keyed.lastStop(key, 'row'), keyed.lastOrder(key, 'row')],
        ['plain', null],
      );
      expect(
        [
          keyed.lastOrder(key, 'other'),
          keyed.lastOrder(const ValueKey('/q'), 'row'),
        ],
        [null, null],
      );
      keyed
        ..remember(key, 'row', 's2', order: 2)
        ..forget(key);
      expect(
        [keyed.lastStop(key, 'row'), keyed.lastOrder(key, 'row')],
        [null, null],
      );
    });
  });

  // d20 (Ruling 3B-31): a group whose remembered stop a scroll has unmounted
  // brings it back through its revealOrder, and the entry lands on it once a
  // frame has mounted it.
  group('a remembered stop brought back', () {
    testWidgets(
      'a remembered group whose stop a scroll unmounted asks revealOrder for its order, and lands on it once it mounts',
      (tester) async {
        final (controller, count) = _lazyState();
        final asked = <int>[];
        await pumpNf(
          tester,
          _lazyCards(
            controller,
            count,
            revealOrder: _jumpToCard(controller, asked),
          ),
          preset: FormFactorPreset.tv,
        );
        await _rememberC12(tester, controller);
        expect(asked, isEmpty);
        await press(tester, 'D');
        // The group's list jumped to put c12 at its start, and once that
        // frame had mounted it, focus landed there.
        expect(
          [asked, controller.offset],
          [
            [12],
            1200,
          ],
        );
        expectFocus('c12');
      },
    );

    testWidgets(
      'with no revealOrder, entry falls back to the first stop, as before',
      (tester) async {
        final (controller, count) = _lazyState();
        await pumpNf(
          tester,
          _lazyCards(controller, count),
          preset: FormFactorPreset.tv,
        );
        await _rememberC12(tester, controller);
        await press(tester, 'D');
        expect([focusedStopId(), controller.offset], ['c0', 0]);
        // Nothing waits: later frames leave focus where it is.
        await tester.pump();
        await tester.pump();
        expectFocus('c0');
      },
    );

    testWidgets('a key that goes down while the entry waits drops it', (
      tester,
    ) async {
      final (controller, count) = _lazyState();
      final asked = <int>[];
      await pumpNf(
        tester,
        _lazyCards(
          controller,
          count,
          revealOrder: _jumpToCard(controller, asked),
        ),
        preset: FormFactorPreset.tv,
      );
      await _rememberC12(tester, controller);
      // Down brings c12 back and waits for the frame; Menu goes down before
      // that frame, and the viewer has acted.
      await tester.sendKeyEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      await tester.sendKeyEvent(
        LogicalKeyboardKey.contextMenu,
        platform: 'android',
      );
      await tester.pump();
      await tester.pump();
      expect(asked, [12]);
      expect(
        find.byKey(TestStop.boxKey('c12')),
        findsOneWidget,
        reason: 'brought back into what the list lays out',
      );
      expectFocus('above');
    });

    testWidgets(
      "an order past the list's end falls back to the first stop after the frame",
      (tester) async {
        final (controller, count) = _lazyState();
        final asked = <int>[];
        await pumpNf(
          tester,
          _lazyCards(
            controller,
            count,
            revealOrder: _jumpToCard(controller, asked),
          ),
          preset: FormFactorPreset.tv,
        );
        await _rememberC12(tester, controller);
        // Five cards are left: c12 lies past the list's end, and nothing can
        // bring it back.
        count.value = 5;
        await tester.pump();
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowDown,
          platform: 'android',
        );
        FocusManager.instance.applyFocusChangesIfNeeded();
        // Nothing moved, and nothing would draw a frame, so the press asks
        // for the frame that the entry waits for.
        expect(
          [asked, focusedStopId(), tester.binding.hasScheduledFrame],
          [
            [12],
            'above',
            isTrue,
          ],
        );
        await tester.pump();
        expectFocus('c0');
      },
    );

    testWidgets(
      'the press that entered moves nothing in its frame, and never reaches onEdge',
      (tester) async {
        final (controller, count) = _lazyState();
        final asked = <int>[];
        final edges = <TraversalDirection>[];
        await pumpNf(
          tester,
          _lazyCards(
            controller,
            count,
            revealOrder: _jumpToCard(controller, asked),
          ),
          preset: FormFactorPreset.tv,
          // A group round the navigator, as the app's rail is, hears every
          // press that reaches the edge rule.
          around: (navigator) => FocusGroup(
            id: 'shell',
            kind: FocusGroupKind.panel,
            onEdge: (direction) {
              edges.add(direction);
              return false;
            },
            child: navigator,
          ),
        );
        await _rememberC12(tester, controller);
        expect(edges, isEmpty);
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowDown,
          platform: 'android',
        );
        FocusManager.instance.applyFocusChangesIfNeeded();
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('above'))),
        );
        // The press asked for no focus and scrolled nothing of its own: the
        // jump is the group's.
        expect(
          [focusedStopId(), asked, engine.debugLastPress.reveals],
          [
            'above',
            [12],
            0,
          ],
        );
        String? inItsFrame;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => inItsFrame = focusedStopId(),
        );
        await tester.pump();
        expect([inItsFrame, focusedStopId(), edges], ['above', 'c12', isEmpty]);
      },
    );

    // Beyond the brief: the ruling brings back a remembered stop that is not
    // registered. One still mounted but unable to take focus is not brought
    // back, and the entry is as before.
    testWidgets(
      'a remembered stop that is mounted but cannot take focus is not brought back: entry goes to the first at once',
      (tester) async {
        final (controller, count) = _lazyState();
        final busy = ValueNotifier<Set<int>>(const {});
        addTearDown(busy.dispose);
        final asked = <int>[];
        await pumpNf(
          tester,
          _lazyCards(
            controller,
            count,
            revealOrder: _jumpToCard(controller, asked),
            busy: busy,
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D${'R' * 12}');
        expectFocus('c12');
        await press(tester, 'U');
        expectFocus('above');
        // c12 turns busy where it is, still mounted.
        busy.value = const {12};
        await tester.pump();
        expect(find.byKey(TestStop.boxKey('c12')), findsOneWidget);
        // The first card the list lays out, which lays out nothing past its
        // view.
        final first = 'c${controller.offset ~/ 100}';
        await press(tester, 'D');
        expect([focusedStopId(), asked], [first, isEmpty]);
      },
    );

    // Beyond the brief: the focus recovery moves focus before the next frame
    // paints (1D Ruling 4), so it brings nothing back.
    testWidgets(
      "the focus recovery brings nothing back: a lost stop hands focus to the group's first at once",
      (tester) async {
        final (controller, count) = _lazyState();
        final showAbove = ValueNotifier<bool>(true);
        addTearDown(showAbove.dispose);
        final asked = <int>[];
        await pumpNf(
          tester,
          _lazyCards(
            controller,
            count,
            revealOrder: _jumpToCard(controller, asked),
            showAbove: showAbove,
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D${'R' * 12}');
        await press(tester, 'U');
        expectFocus('above');
        // The list goes to its far end: c12, and every card focused on the
        // way to it, are let go, so Flutter's own landing finds none of them.
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pump();
        expect(find.byKey(TestStop.boxKey('c12')), findsNothing);
        // The first card the list lays out, which lays out nothing past its
        // view.
        final first = 'c${controller.offset ~/ 100}';
        // `above` leaves the tree with focus on it, and the recovery enters
        // the group that took its place.
        showAbove.value = false;
        await tester.pump();
        expect([focusedStopId(), asked], [first, isEmpty]);
        // No entry was left waiting to move focus on.
        await tester.pump();
        await tester.pump();
        expect([focusedStopId(), asked], [first, isEmpty]);
      },
    );
  });

  testWidgets(
    'without an engine a group builds its child and groups it for Tab only',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            child: Row(
              children: [
                TestStop('a', order: 0, size: Size(80, 40)),
                TestStop('b', order: 1, size: Size(80, 40)),
              ],
            ),
          ),
        ),
      );
      expect(find.byKey(TestStop.boxKey('b')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expectFocus('b');
    },
  );
}
