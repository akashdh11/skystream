// A box of a page that changes its height, and what then stays where it is
// (plan 4D, Task 4D-4): what is read under it, and what has the focus.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/title/presentation/held_extent_sliver.dart';

const double _over = 300;
const double _row = 100;

void main() {
  late ScrollController scroll;
  late ValueNotifier<double> height;
  late FocusNode overIt, inIt;
  late List<FocusNode> rows;

  setUp(() {
    scroll = ScrollController();
    height = ValueNotifier(50);
    overIt = FocusNode();
    inIt = FocusNode();
    rows = List.generate(20, (_) => FocusNode());
    for (final one in [scroll, height, overIt, inIt, ...rows]) {
      addTearDown(one.dispose);
    }
  });

  Widget stop(FocusNode node, double height) => Focus(
    focusNode: node,
    child: SizedBox(height: height, width: double.infinity),
  );

  /// A page in a window 600 high: 300 of something ([over]), the box, and twenty
  /// rows.
  Future<void> pump(
    WidgetTester tester, {
    required bool holdsFocus,
    double over = _over,
  }) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: CustomScrollView(
        controller: scroll,
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: stop(overIt, over)),
          HeldExtentSliver(
            holdsFocus: holdsFocus,
            child: ValueListenableBuilder(
              valueListenable: height,
              builder: (_, height, _) =>
                  height == 0 ? const SizedBox.shrink() : stop(inIt, height),
            ),
          ),
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (_, index) => stop(rows[index], _row),
          ),
        ],
      ),
    ),
  );

  double topOf(WidgetTester tester, int row) => tester
      .getTopLeft(
        find.byWidgetPredicate(
          (widget) => widget is Focus && widget.focusNode == rows[row],
        ),
      )
      .dy;

  /// The box becomes [to] high. Gives how far [row] moved, in the frame that
  /// shows it.
  Future<double> grow(
    WidgetTester tester,
    double to, {
    required int row,
  }) async {
    final before = topOf(tester, row);
    height.value = to;
    await tester.pump();
    expect(tester.takeException(), isNull);
    return topOf(tester, row) - before;
  }

  for (final holdsFocus in [false, true]) {
    testWidgets('scrolled out over the top, it moves nothing: the offset goes '
        'with it (holds the focus: $holdsFocus)', (tester) async {
      await pump(tester, holdsFocus: holdsFocus);
      scroll.jumpTo(700);
      await tester.pump();
      expect(await grow(tester, 124, row: 5), 0);
      expect(scroll.offset, 774);
      expect(await grow(tester, 0, row: 5), 0);
      expect(scroll.offset, 650);
    });
  }

  testWidgets('in view it moves what is under it, as any box does', (
    tester,
  ) async {
    await pump(tester, holdsFocus: false);
    rows[1].requestFocus();
    scroll.jumpTo(100);
    await tester.pump();
    expect(await grow(tester, 124, row: 1), 74);
    expect(await grow(tester, 0, row: 1), -124);
    expect(scroll.offset, 100);
  });

  testWidgets('in view, what has the focus under it stays when it is to be '
      'held', (tester) async {
    await pump(tester, holdsFocus: true);
    rows[1].requestFocus();
    scroll.jumpTo(200);
    await tester.pump();
    expect(await grow(tester, 124, row: 1), 0);
    expect(scroll.offset, 274);
    expect(await grow(tester, 0, row: 1), 0);
    expect(scroll.offset, 150);
  });

  testWidgets('and not when the focus is over it, in it, or nowhere', (
    tester,
  ) async {
    await pump(tester, holdsFocus: true);
    scroll.jumpTo(200);
    await tester.pump();
    expect(await grow(tester, 60, row: 1), 10);
    overIt.requestFocus();
    await tester.pump();
    expect(await grow(tester, 70, row: 1), 10);
    inIt.requestFocus();
    await tester.pump();
    expect(await grow(tester, 80, row: 1), 10);
    // It goes with the focus in it.
    expect(await grow(tester, 0, row: 1), -80);
    expect(scroll.offset, 200);
  });

  testWidgets('never moves the page over its start', (tester) async {
    height.value = 124;
    await pump(tester, holdsFocus: true);
    rows[1].requestFocus();
    scroll.jumpTo(20);
    await tester.pump();
    expect(await grow(tester, 0, row: 1), -104);
    expect(scroll.offset, 0);
  });

  // The viewport can't tell it that the page has moved then, and would move it as
  // far again and again.
  testWidgets('far under the view it moves nothing, with the focus further '
      'down', (tester) async {
    await pump(tester, holdsFocus: true, over: 2000);
    scroll.jumpTo(1900);
    await tester.pump();
    rows[1].requestFocus();
    await tester.pump();
    scroll.jumpTo(0);
    height.value = 124;
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(scroll.offset, 0);
    scroll.jumpTo(1900);
    await tester.pump();
    expect(topOf(tester, 1), 2000 + 124 + _row - 1900);
  });

  testWidgets('nor while the page is pulled far past its start', (
    tester,
  ) async {
    await pump(tester, holdsFocus: true);
    rows[1].requestFocus();
    await tester.pump();
    scroll.jumpTo(-3000);
    height.value = 124;
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(scroll.offset, -3000);
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
  });

  testWidgets('at the end of the page nothing jumps either', (tester) async {
    height.value = 124;
    await pump(tester, holdsFocus: true);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(await grow(tester, 0, row: 18), 0);
    expect(scroll.offset, scroll.position.maxScrollExtent);
  });

  group('slivers that come late', () {
    /// The same page, with a list in the box's place that has [height].
    Future<void> pumpLate(WidgetTester tester) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: CustomScrollView(
          controller: scroll,
          slivers: [
            SliverToBoxAdapter(child: stop(overIt, _over)),
            SliverMainAxisGroup(
              slivers: [
                ValueListenableBuilder(
                  valueListenable: height,
                  builder: (_, height, _) => HeldSliver(
                    sliver: height == 0
                        ? const SliverToBoxAdapter()
                        : SliverMainAxisGroup(
                            slivers: [
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 10),
                              ),
                              SliverFixedExtentList.builder(
                                itemExtent: height - 10,
                                itemCount: 1,
                                itemBuilder: (_, _) => stop(inIt, height - 10),
                              ),
                            ],
                          ),
                  ),
                ),
                HeldSliver(
                  sliver: SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, index) => stop(rows[index], _row),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    testWidgets('move nothing that has the focus under them', (tester) async {
      height.value = 0;
      await pumpLate(tester);
      rows[1].requestFocus();
      scroll.jumpTo(200);
      await tester.pump();
      expect(await grow(tester, 124, row: 1), 0);
      expect(scroll.offset, 324);
      expect(await grow(tester, 0, row: 1), 0);
      expect(scroll.offset, 200);
    });

    testWidgets('move nothing once they are over the top', (tester) async {
      height.value = 0;
      await pumpLate(tester);
      scroll.jumpTo(700);
      await tester.pump();
      expect(await grow(tester, 124, row: 5), 0);
      expect(scroll.offset, 824);
    });

    testWidgets('move what is under them while the page is read above', (
      tester,
    ) async {
      height.value = 0;
      await pumpLate(tester);
      expect(await grow(tester, 124, row: 1), 124);
      overIt.requestFocus();
      await tester.pump();
      expect(await grow(tester, 50, row: 1), -74);
      expect(scroll.offset, 0);
    });
  });
}
