// Plan 3S (Task 3S-7, decision 17): SliverRowList, a page's rows, each at a
// height of its own, 0 for one that came back empty.
//
// - Its places are its heights' sums, known before a row is built: the page's
//   end is exact at every offset, and so is the place of what lies below.
// - It builds the rows in the view and its cache region, and no other. At the
//   list's start that is its first row though it is 0 high, and anywhere else
//   not the row above that ends exactly at the view's top.
// - A row 0 high is built with the rows round it, since that is when it asks.
// - Wholly past the view and its cache region it builds none, reports its whole
//   extent, and lets go of every row, as LazyFixedExtentList does.
// - Rows whose heights change take their new places at the next layout, and
//   heights that are the same lay nothing out.
// - Rows that are keyed keep their elements as others come, go and move (Task
//   3S-10).
// - Rows are drawn top down, and those that are raised over the others, each over
//   the one under it (the owner's word of 26 December 2026, point 5).
//
// Each case lays the list out between two boxes in a view 600 high, at a cache
// extent of 0 unless it says otherwise. Each row notes itself as it is built
// and let go.
import 'package:flutter/rendering.dart' show RenderSliver, ScrollCacheExtent;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/row_list.dart';

/// The height of the page's view.
const double _view = 600;

const _listKey = ValueKey<String>('list');
const _belowKey = ValueKey<String>('below');

/// The rows as they are built and let go.
final class _Rows {
  /// The rows built now.
  final built = <int>{};

  /// Each row the list's builder was asked for, in order.
  final asked = <int>[];
}

class _Row extends StatefulWidget {
  const _Row(this.index, this.rows, {super.key});

  final int index;
  final _Rows rows;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  @override
  void initState() {
    super.initState();
    widget.rows.built.add(widget.index);
  }

  @override
  void dispose() {
    widget.rows.built.remove(widget.index);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SizedBox.expand(key: ValueKey<int>(widget.index));
}

/// Notes the row [index] in [drawn] as it is drawn.
class _Drawn extends CustomPainter {
  _Drawn(this.index, this.drawn);

  final int index;
  final List<int> drawn;

  @override
  void paint(Canvas canvas, Size size) => drawn.add(index);

  @override
  bool shouldRepaint(_Drawn oldDelegate) => true;
}

/// A page scrolled by [controller]: a box [above] high, rows as high as
/// [heights], which note themselves in [rows], and a box [below] high.
Widget _page(
  ScrollController controller,
  _Rows rows,
  List<double> heights, {
  double above = 0,
  double below = 0,
  double cache = 0,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: CustomScrollView(
    controller: controller,
    scrollCacheExtent: ScrollCacheExtent.pixels(cache),
    slivers: [
      SliverToBoxAdapter(child: SizedBox(height: above)),
      SliverRowList(
        key: _listKey,
        heights: heights,
        itemBuilder: (_, index) {
          rows.asked.add(index);
          return _Row(index, rows);
        },
      ),
      SliverToBoxAdapter(
        key: _belowKey,
        child: SizedBox(height: below),
      ),
    ],
  ),
);

/// Sets the test's view to 400 × [_view] at a density of 1, put back at the
/// test's end; and gives a controller for a page, disposed then.
ScrollController _setUp(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(400, _view)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = ScrollController();
  addTearDown(controller.dispose);
  return controller;
}

RenderSliverRowList _list(WidgetTester tester) =>
    tester.renderObject<RenderSliverRowList>(
      find.byKey(_listKey, skipOffstage: false),
    );

/// Where the box below the list starts on the page.
double _belowStart(WidgetTester tester) => tester
    .renderObject<RenderSliver>(find.byKey(_belowKey, skipOffstage: false))
    .constraints
    .precedingScrollExtent;

/// Where the row [index], built now, has its top on screen, and its height.
(double, double) _placeOf(WidgetTester tester, int index) {
  final rect = tester.getRect(
    find.byKey(ValueKey<int>(index), skipOffstage: false),
  );
  return (rect.top, rect.height);
}

void main() {
  testWidgets('at every offset it builds the rows in the view alone, each in '
      "its place, and the page's end is exact", (tester) async {
    final controller = _setUp(tester);
    for (final (heights, cache) in const [
      ([250.0, 250.0, 250.0, 250.0, 250.0, 250.0], 0.0),
      ([250.0, 0.0, 236.5, 0.0, 0.0, 266.25, 250.0, 0.0], 0.0),
      ([0.0, 0.0, 100.0 / 3, 700.0, 0.0, 41.0, 300.0], 0.0),
      ([250.0, 0.0, 236.5, 0.0, 0.0, 266.25, 250.0, 0.0], 250.0),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      final rows = _Rows();
      await tester.pumpWidget(
        _page(controller, rows, heights, above: 180, below: 500, cache: cache),
      );
      final tops = [0.0];
      for (final height in heights) {
        tops.add(tops.last + height);
      }
      final end = 180 + tops.last + 500 - _view;
      for (var offset = 0.0; offset <= end; offset += 6.5) {
        controller.jumpTo(offset);
        await tester.pump();
        final why = '$heights, cache $cache, at $offset';
        // From the list's own start: what the view and its cache region hold.
        final from = offset - cache - 180, to = offset + _view + cache - 180;
        final expected = <int>{
          for (var row = 0; row < heights.length; row++)
            if (tops[row] < to &&
                (tops[row + 1] > from || row == 0 && from <= 0))
              // One 0 high at the view's very top ends there, as any row above.
              if (tops[row + 1] > from || from <= 0) row,
        };
        expect(rows.built, expected, reason: why);
        expect(controller.position.maxScrollExtent, moreOrLessEquals(end));
        expect(_belowStart(tester), moreOrLessEquals(180 + tops.last));
        for (final row in rows.built) {
          final (top, height) = _placeOf(tester, row);
          expect(top, moreOrLessEquals(180 + tops[row] - offset), reason: why);
          expect(height, moreOrLessEquals(heights[row]), reason: why);
        }
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('it gives the place of every row, built or not', (tester) async {
    final controller = _setUp(tester);
    await tester.pumpWidget(
      _page(controller, _Rows(), const [250, 0, 240, 0, 260], above: 900),
    );
    final list = _list(tester);
    expect(
      [for (var row = 0; row < 7; row++) list.topOf(row)],
      [0, 250, 250, 490, 490, 750, 750],
      reason: "past the last row it is the list's end",
    );
  });

  testWidgets('wholly past the view it builds none, and reports its whole '
      'extent; back there, it lets go of every row', (tester) async {
    final controller = _setUp(tester);
    final rows = _Rows();
    Widget page() =>
        _page(controller, rows, const [250, 0, 240], above: 700, below: 1000);
    await tester.pumpWidget(page());
    expect(rows.asked, isEmpty);
    expect(_list(tester).geometry!.scrollExtent, 490);
    expect(_belowStart(tester), 1190);
    expect(controller.position.maxScrollExtent, 1590);

    // Every row in the view: the list ran out of rows there, which the child
    // manager notes, to look one past the last at its next build.
    controller.jumpTo(650);
    await tester.pump();
    expect(rows.built, {0, 1, 2});
    controller.jumpTo(0);
    await tester.pump();
    expect(rows.built, isEmpty);
    rows.asked.clear();
    await tester.pumpWidget(page());
    expect(rows.asked, isEmpty, reason: 'built again, it looks for none');
    expect(controller.position.maxScrollExtent, 1590);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rows alone 0 high, one or all, take no room and are built', (
    tester,
  ) async {
    final controller = _setUp(tester);
    for (final heights in const [
      [0.0],
      [0.0, 0.0, 0.0],
      <double>[],
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      final rows = _Rows();
      await tester.pumpWidget(
        _page(controller, rows, heights, above: 100, below: 1000),
      );
      expect(rows.built, {for (var row = 0; row < heights.length; row++) row});
      expect(_belowStart(tester), 100, reason: '$heights');
      expect(controller.position.maxScrollExtent, 500);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('heights that change give the rows new places in the same '
      'frame, and the same heights lay nothing out', (tester) async {
    final controller = _setUp(tester);
    final rows = _Rows();
    await tester.pumpWidget(
      _page(controller, rows, const [250, 250, 250, 250], below: 1000),
    );
    controller.jumpTo(100);
    await tester.pump();
    expect(_placeOf(tester, 2), (400, 250));

    // Row 2 goes: what lies under it comes up, and the row further on is built.
    await tester.pumpWidget(
      _page(controller, rows, const [250, 0, 250, 250], below: 1000),
    );
    expect(rows.built, {0, 1, 2, 3});
    expect(_placeOf(tester, 1), (150, 0));
    expect(_placeOf(tester, 2), (150, 250));
    expect(_placeOf(tester, 3), (400, 250));
    expect(controller.position.maxScrollExtent, 1150);

    // It comes back, higher than it was.
    await tester.pumpWidget(
      _page(controller, rows, const [250, 300, 250, 250], below: 1000),
    );
    expect(rows.built, {0, 1, 2});
    expect(_placeOf(tester, 2), (450, 250));

    final list = _list(tester);
    // Another list of the same heights.
    list.heights = [250.0, 300.0, 250.0, 250.0];
    expect(list.debugNeedsLayout, isFalse);
    list.heights = const [250, 300, 250];
    expect(list.debugNeedsLayout, isTrue);
  });

  testWidgets('rows are drawn top down, and those that are raised after them, '
      'the last one first', (tester) async {
    _setUp(tester);
    final drawn = <int>[];
    // Each a list of its own: only a first drawing goes through the list, later ones
    // go to each row that changed.
    Widget page(bool Function(int index)? isRaised, double from) {
      final controller = ScrollController(initialScrollOffset: from);
      addTearDown(controller.dispose);
      return Directionality(
        textDirection: TextDirection.ltr,
        child: CustomScrollView(
          key: UniqueKey(),
          controller: controller,
          scrollCacheExtent: const ScrollCacheExtent.pixels(200),
          slivers: [
            SliverRowList(
              heights: const [100, 150, 200, 250, 300, 100],
              isRaised: isRaised,
              itemBuilder: (_, index) =>
                  CustomPaint(painter: _Drawn(index, drawn)),
            ),
          ],
        ),
      );
    }

    Future<List<int>> of(
      bool Function(int index)? isRaised, {
      double from = 0,
    }) async {
      drawn.clear();
      await tester.pumpWidget(page(isRaised, from));
      return [...drawn];
    }

    expect(await of(null), [0, 1, 2, 3], reason: 'those in view alone');
    expect(await of((index) => index == 1 || index == 2), [0, 3, 2, 1]);
    expect(await of((_) => false), [0, 1, 2, 3]);
    expect(await of((_) => true), [3, 2, 1, 0]);
    expect(await of((_) => true, from: 100), [
      3,
      2,
      1,
    ], reason: 'the first ends at the top of the view');
  });

  testWidgets('keyed rows keep their state as rows come, go and change places '
      'round them, and one that went is let go', (tester) async {
    final controller = _setUp(tester);
    final rows = _Rows();
    // Every row 100 high, each a row called by its number.
    Widget page(List<int> ids) => Directionality(
      textDirection: TextDirection.ltr,
      child: CustomScrollView(
        controller: controller,
        scrollCacheExtent: const ScrollCacheExtent.pixels(0),
        slivers: [
          SliverRowList(
            key: _listKey,
            heights: [for (final _ in ids) 100],
            findChildIndexCallback: (key) {
              final at = ids.indexWhere((id) => ValueKey('row $id') == key);
              return at < 0 ? null : at;
            },
            itemBuilder: (_, index) =>
                _Row(key: ValueKey('row ${ids[index]}'), ids[index], rows),
          ),
        ],
      ),
    );
    State stateOf(int id) =>
        tester.state(find.byKey(ValueKey('row $id'), skipOffstage: false));

    await tester.pumpWidget(page([1, 2, 3, 4, 5]));
    final two = stateOf(2), four = stateOf(4), five = stateOf(5);
    for (final (ids, places) in [
      // Two rows come above, and one between.
      ([8, 9, 1, 2, 7, 4, 5], {2: 300.0, 4: 500.0}),
      // They go again, and so does the first.
      ([2, 4, 5], {2: 0.0, 4: 100.0, 5: 200.0}),
      // Two change places.
      ([5, 4, 2], {5: 0.0, 4: 100.0, 2: 200.0}),
    ]) {
      await tester.pumpWidget(page(ids));
      for (final MapEntry(key: id, value: top) in places.entries) {
        expect(_placeOf(tester, id), (top, 100), reason: '$ids: row $id');
      }
      expect(stateOf(2), same(two), reason: '$ids');
      expect(stateOf(4), same(four), reason: '$ids');
      expect(rows.built, {for (final id in ids.take(6)) id}, reason: '$ids');
    }
    expect(stateOf(5), isNot(same(five)), reason: 'it was past the view once');
    expect(tester.takeException(), isNull);
  });
}
