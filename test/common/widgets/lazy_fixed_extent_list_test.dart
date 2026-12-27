// Plan 3H (Task 3H-7a; Rulings 3H-21 and 3H-22; the pre-flight's C1, its fix
// re-review's N1 and N5, and its second fix re-review's S2): the lazy list of
// fixed extents for TV-low, LazyFixedExtentList, which Home made and plan 3G
// moved to lib/common/widgets/ (Ruling 3G-13).
//
// - Flutter 3.50.1's fixed-extent list builds its first child at layout
//   wherever it lies (`sliver_fixed_extent_list.dart:367-381`), so a rail
//   pushed wholly past the view is built all the same (C1). The lazy list
//   builds nothing while it lies wholly past the cache region, its remaining
//   cache extent within precisionErrorTolerance of 0, as the framework's own
//   index math rounds (N5), reports the extent the framework's list reports
//   there, and lets go of every child once it lies there again. Anywhere else
//   it lays out as the framework's.
// - A count changed while it lies wholly past the view (Ruling 3H-37, I1): it
//   reports the new count's whole extent at once, as the framework's list
//   does when it had run out of children, and builds nothing.
// - `anchor` (N1): a list made with it moves the page by its whole extent at
//   its first layout, once, so the slivers below it keep their place on
//   screen; at an extent of 0 it moves nothing, and asserts nothing (S2).
//
// Each case lays the list out in a CustomScrollView of fixed boxes, at a cache
// extent of 0, as TV-low's page has it, unless it says otherwise, in a view
// 600 high, and reads it against the framework's list laid out in the same
// place. Each child notes itself as it is built and let go.
import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show RenderSliver, RenderSliverFixedExtentList, ScrollCacheExtent;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/lazy_fixed_extent_list.dart';

/// The list's key.
const _listKey = ValueKey<String>('list');

/// The key of the box at [index] below the list.
ValueKey<String> _belowKey(int index) => ValueKey<String>('below.$index');

/// The height of the page's view.
const double _view = 600;

/// The list's children as they are built and let go.
final class _Items {
  /// The indices of the children built now.
  final built = <int>{};

  /// The index of each child let go, in order.
  final letGo = <int>[];

  /// The index of each child the delegate's builder was asked for, in order.
  final asked = <int>[];
}

/// A child of the list, at [index], noting itself in [items] as it is built
/// and let go.
class _Item extends StatefulWidget {
  const _Item({required this.index, required this.items});

  final int index;
  final _Items items;

  @override
  State<_Item> createState() => _ItemState();
}

class _ItemState extends State<_Item> {
  @override
  void initState() {
    super.initState();
    widget.items.built.add(widget.index);
  }

  @override
  void dispose() {
    widget.items.built.remove(widget.index);
    widget.items.letGo.add(widget.index);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// The list: the lazy one when [lazy], made with [anchor], else the
/// framework's; [count] children [extent] long, each noting itself in
/// [items], with no automatic keep-alive, as Home's lists have it. Its
/// builder notes in [items] each child it is asked for.
Widget _list({
  required bool lazy,
  required _Items items,
  int count = 3,
  double extent = 100,
  bool anchor = false,
}) {
  final delegate = SliverChildBuilderDelegate(
    (_, index) {
      items.asked.add(index);
      return _Item(index: index, items: items);
    },
    childCount: count,
    addAutomaticKeepAlives: false,
  );
  return lazy
      ? LazyFixedExtentList(
          key: _listKey,
          delegate: delegate,
          itemExtent: extent,
          anchor: anchor,
        )
      : SliverFixedExtentList(
          key: _listKey,
          delegate: delegate,
          itemExtent: extent,
        );
}

/// A page scrolled by [controller] at a cache extent of [cache]: boxes
/// [above] high, then [list] when given, then boxes [below] high.
Widget _page({
  required ScrollController controller,
  Widget? list,
  List<double> above = const [],
  List<double> below = const [],
  double cache = 0,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: CustomScrollView(
    controller: controller,
    scrollCacheExtent: ScrollCacheExtent.pixels(cache),
    slivers: [
      for (final (index, height) in above.indexed)
        SliverToBoxAdapter(
          key: ValueKey<String>('above.$index'),
          child: SizedBox(height: height),
        ),
      ?list,
      for (final (index, height) in below.indexed)
        SliverToBoxAdapter(
          key: _belowKey(index),
          child: SizedBox(height: height),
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

/// The list as the page lays it out.
RenderSliverFixedExtentList _laidOut(WidgetTester tester) =>
    tester.renderObject<RenderSliverFixedExtentList>(
      find.byKey(_listKey, skipOffstage: false),
    );

/// Where the box at [index] below the list starts on the page.
double _belowStart(WidgetTester tester, int index) => tester
    .renderObject<RenderSliver>(
      find.byKey(_belowKey(index), skipOffstage: false),
    )
    .constraints
    .precedingScrollExtent;

/// Where the box at [index] below the list's top lies on screen.
double _belowTop(WidgetTester tester, int index) => tester
    .getTopLeft(
      find.descendant(
        of: find.byKey(_belowKey(index), skipOffstage: false),
        matching: find.byType(SizedBox, skipOffstage: false),
      ),
    )
    .dy;

/// What a case reads of a page: the children the list has built, its
/// extent, where each box below it starts, and the page's extent.
typedef _Reading = ({
  Set<int> built,
  double extent,
  List<double> belowStarts,
  double pageExtent,
});

/// Lays the page out with the lazy list when [lazy], else the framework's,
/// scrolled to [at], and reads it.
Future<_Reading> _read(
  WidgetTester tester,
  ScrollController controller, {
  required bool lazy,
  required List<double> above,
  required List<double> below,
  int count = 3,
  double extent = 100,
  double at = 0,
  double cache = 0,
}) async {
  // A page of its own: nothing carries over from the last.
  await tester.pumpWidget(const SizedBox.shrink());
  final items = _Items();
  await tester.pumpWidget(
    _page(
      controller: controller,
      list: _list(lazy: lazy, items: items, count: count, extent: extent),
      above: above,
      below: below,
      cache: cache,
    ),
  );
  if (at != 0) {
    controller.jumpTo(at);
    await tester.pump();
  }
  return _readNow(tester, controller, items: items, below: below.length);
}

/// Reads the page as it is laid out now, with [below] boxes below the list,
/// whose children note themselves in [items].
_Reading _readNow(
  WidgetTester tester,
  ScrollController controller, {
  required _Items items,
  required int below,
}) => (
  built: {...items.built},
  extent: _laidOut(tester).geometry!.scrollExtent,
  belowStarts: [
    for (var index = 0; index < below; index++) _belowStart(tester, index),
  ],
  pageExtent: controller.position.maxScrollExtent,
);

/// Lays the page out with the lazy list when [lazy], else the framework's, of
/// [from] children 100 long, starting 700 down the page, wholly past the
/// view, a box 50 high below it; then builds the list again with [to]
/// children, a new delegate, and reads the page (Ruling 3H-37).
Future<_Reading> _recount(
  WidgetTester tester,
  ScrollController controller, {
  required bool lazy,
  required int from,
  required int to,
}) async {
  // A page of its own: nothing carries over from the last.
  await tester.pumpWidget(const SizedBox.shrink());
  final items = _Items();
  Widget page(int count) => _page(
    controller: controller,
    list: _list(lazy: lazy, items: items, count: count),
    above: const [700],
    below: const [50],
  );
  await tester.pumpWidget(page(from));
  await tester.pumpWidget(page(to));
  return _readNow(tester, controller, items: items, below: 1);
}

void main() {
  testWidgets('wholly past the view it builds no child, and the page\'s '
      "extent and every later sliver's offset are the framework list's", (
    tester,
  ) async {
    final controller = _setUp(tester);
    // Fractional extents: the list's extent is what the framework's gives,
    // to the last bit.
    const above = [700.0], below = [50.0, 1000.0 / 3];
    const extent = 1000.0 / 7;
    final lazy = await _read(
      tester,
      controller,
      lazy: true,
      above: above,
      below: below,
      count: 5,
      extent: extent,
    );
    final framework = await _read(
      tester,
      controller,
      lazy: false,
      above: above,
      below: below,
      count: 5,
      extent: extent,
    );
    expect(lazy.built, isEmpty, reason: 'it lies wholly past the view');
    expect(framework.built, {0}, reason: 'the framework builds its first (C1)');
    expect(lazy.extent, framework.extent, reason: "the list's extent");
    expect(lazy.extent, moreOrLessEquals(5 * extent));
    expect(lazy.belowStarts, framework.belowStarts, reason: 'each box below');
    expect(lazy.pageExtent, framework.pageExtent, reason: "the page's extent");
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolled into view it builds what the framework\'s list '
      'builds, and nothing past the view', (tester) async {
    final controller = _setUp(tester);
    const above = [700.0], below = [1000.0];
    // The view runs from 250 to 850 on the page, the list from 700: its
    // first child shows whole, its second in part, and the rest lie past
    // the view.
    final lazy = await _read(
      tester,
      controller,
      lazy: true,
      above: above,
      below: below,
      count: 6,
      at: 250,
    );
    final framework = await _read(
      tester,
      controller,
      lazy: false,
      above: above,
      below: below,
      count: 6,
      at: 250,
    );
    expect(lazy.built, framework.built);
    expect(lazy.built, {0, 1}, reason: 'in view, and nothing past it');
    expect(lazy.extent, framework.extent);
    expect(lazy.pageExtent, framework.pageExtent);
  });

  testWidgets('scrolled back until it lies wholly past the view again, it '
      'lets go of every child', (tester) async {
    final controller = _setUp(tester);
    final built = <bool, Set<int>>{};
    for (final lazy in [true, false]) {
      await tester.pumpWidget(const SizedBox.shrink());
      final items = _Items();
      await tester.pumpWidget(
        _page(
          controller: controller,
          list: _list(lazy: lazy, items: items, count: 6),
          above: const [700],
          below: const [1000],
        ),
      );
      controller.jumpTo(250);
      await tester.pump();
      expect(items.built, {0, 1}, reason: 'lazy: $lazy, in view');
      items.letGo.clear();
      // Back at the page's top: the list lies wholly past the view again.
      controller.jumpTo(0);
      await tester.pump();
      built[lazy] = {...items.built};
      if (lazy) {
        expect(items.built, isEmpty, reason: 'nothing built');
        expect(items.letGo.toSet(), {0, 1}, reason: 'each child let go');
      }
    }
    expect(built[false], {0}, reason: 'the framework keeps its first');

    // The lazy list of two children, which all fit in the view: laid out there
    // it runs out of children, which the child manager notes, to look one
    // child past the last it holds at its next build. Wholly past the view
    // again, built again with a new delegate, it builds nothing all the same
    // (Ruling 3H-37).
    await tester.pumpWidget(const SizedBox.shrink());
    final items = _Items();
    Widget page() => _page(
      controller: controller,
      list: _list(lazy: true, items: items, count: 2),
      above: const [700],
      below: const [1000],
    );
    await tester.pumpWidget(page());
    // The view runs from 400 to 1000 on the page, the list from 700 to 900.
    controller.jumpTo(400);
    await tester.pump();
    expect(items.built, {0, 1}, reason: 'every child in view');
    controller.jumpTo(0);
    await tester.pump();
    expect(items.built, isEmpty, reason: 'wholly past the view again');
    items.asked.clear();
    await tester.pumpWidget(page());
    expect(items.asked, isEmpty, reason: 'built again past the view: none');
    expect(items.built, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolled wholly above the view it builds none, as the '
      "framework's", (tester) async {
    final controller = _setUp(tester);
    // The list runs from 700 to 1000 on the page, the view from 1100.
    for (final lazy in [true, false]) {
      final read = await _read(
        tester,
        controller,
        lazy: lazy,
        above: const [700],
        below: const [1000],
        at: 1100,
      );
      expect(read.built, isEmpty, reason: 'lazy: $lazy');
      expect(read.extent, 300, reason: 'lazy: $lazy');
    }
  });

  testWidgets('at itemExtent 0 its one child is built at no extent while it '
      'lies in view', (tester) async {
    final controller = _setUp(tester);
    for (final lazy in [true, false]) {
      final read = await _read(
        tester,
        controller,
        lazy: lazy,
        above: const [200],
        below: const [100],
        count: 1,
        extent: 0,
      );
      expect(read.built, {0}, reason: 'lazy: $lazy');
      expect(read.extent, 0, reason: 'lazy: $lazy');
      expect(
        tester.getSize(find.byType(_Item, skipOffstage: false)).height,
        0,
        reason: 'lazy: $lazy: at no extent',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('at a cache extent of 250 px, a list partly inside the cache '
      "region builds as the framework's", (tester) async {
    final controller = _setUp(tester);
    // The view ends at 600 on the page, its cache region at 850, and the
    // list starts at 700: its first child lies whole in the region, its
    // second in part.
    final lazy = await _read(
      tester,
      controller,
      lazy: true,
      above: const [700],
      below: const [1000],
      count: 6,
      cache: 250,
    );
    final framework = await _read(
      tester,
      controller,
      lazy: false,
      above: const [700],
      below: const [1000],
      count: 6,
      cache: 250,
    );
    expect(lazy.built, framework.built);
    expect(lazy.built, {0, 1});
    expect(lazy.extent, framework.extent);
    expect(lazy.pageExtent, framework.pageExtent);
  });

  testWidgets('at the region\'s very edge after fractional extents above it, a '
      'remaining cache extent within precisionErrorTolerance of 0 builds '
      'nothing', (tester) async {
    final controller = _setUp(tester);
    // Seven boxes of a seventh of the view each fill it to a rounding error
    // short: the list starts at the region's very edge with a sliver of it
    // left, above 0 but within the tolerance.
    final above = [for (var i = 0; i < 7; i++) _view / 7];
    final lazy = await _read(
      tester,
      controller,
      lazy: true,
      above: above,
      below: const [100],
    );
    final remaining = _laidOut(tester).constraints.remainingCacheExtent;
    expect(remaining, greaterThan(0), reason: 'a rounding error is left');
    expect(remaining, lessThan(precisionErrorTolerance));
    final framework = await _read(
      tester,
      controller,
      lazy: false,
      above: above,
      below: const [100],
    );
    expect(lazy.built, isEmpty, reason: 'nothing built at the edge');
    expect(framework.built, {0});
    expect(lazy.extent, framework.extent);
    expect(lazy.belowStarts, framework.belowStarts);
    expect(lazy.pageExtent, framework.pageExtent);
  });

  // Ruling 3H-37 (Task 3H-7a's review, I1): the rails' list's count changes
  // as Home's rows land, while a row above it may hold it wholly past the
  // view. The framework's list holds its first child there (C1): from a
  // count of 0 or 1 it ran out of children, so its build looks one past them
  // and lays it out again; from any other it keeps the extent of its last
  // layout until it lays out again. The lazy list, holding no child, is laid
  // out again at each build, and reports the count it has now.
  testWidgets('wholly past the view, its child count changed from 1 to 5 or '
      "from 0 to 3, the page's extent and every later sliver's offset are "
      "the framework list's; from 3 to 5, 5 to 3 or 5 to 1, it reports the "
      "new count's whole extent", (tester) async {
    final controller = _setUp(tester);
    // The list starts 700 down the page, a box 50 high below it.
    for (final (from, to) in [(1, 5), (0, 3)]) {
      final why = '$from to $to';
      final lazy = await _recount(
        tester,
        controller,
        lazy: true,
        from: from,
        to: to,
      );
      final framework = await _recount(
        tester,
        controller,
        lazy: false,
        from: from,
        to: to,
      );
      expect(lazy.built, isEmpty, reason: '$why: nothing built');
      expect(lazy.extent, framework.extent, reason: "$why: the list's extent");
      expect(lazy.extent, to * 100, reason: why);
      expect(lazy.belowStarts, framework.belowStarts, reason: '$why: the box');
      expect(lazy.pageExtent, framework.pageExtent, reason: "$why: the page's");
    }
    for (final (from, to) in [(3, 5), (5, 3), (5, 1)]) {
      final why = '$from to $to';
      final lazy = await _recount(
        tester,
        controller,
        lazy: true,
        from: from,
        to: to,
      );
      expect(lazy.built, isEmpty, reason: '$why: nothing built');
      expect(lazy.extent, to * 100, reason: "$why: the list's extent");
      expect(lazy.belowStarts, [700 + to * 100], reason: '$why: the box');
      expect(
        lazy.pageExtent,
        700 + to * 100 + 50 - _view,
        reason: "$why: the page's extent",
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('made with anchor, it moves the page by its whole extent at its '
      'first layout, once, the slivers below keeping their place on screen; '
      'made without, nothing moves', (tester) async {
    final controller = _setUp(tester);
    for (final anchor in [true, false]) {
      final why = anchor ? 'with anchor' : 'without';
      await tester.pumpWidget(const SizedBox.shrink());
      final items = _Items();
      Widget page({Widget? list}) => _page(
        controller: controller,
        list: list,
        above: const [300],
        below: const [400, 2000],
      );
      await tester.pumpWidget(page());
      controller.jumpTo(100);
      await tester.pump();
      final top = _belowTop(tester, 0);
      expect(top, 200, reason: why);
      // The list comes in above the box: two children 120 long, 240 in all.
      await tester.pumpWidget(
        page(
          list: _list(
            lazy: true,
            items: items,
            count: 2,
            extent: 120,
            anchor: anchor,
          ),
        ),
      );
      if (anchor) {
        expect(controller.offset, 100 + 240, reason: 'by its whole extent');
        expect(_belowTop(tester, 0), top, reason: 'the box below in place');
      } else {
        expect(controller.offset, 100, reason: why);
        expect(_belowTop(tester, 0), top + 240, reason: 'the box pushed down');
      }
      // Laid out again, scrolled and built again: it moves nothing more,
      // made with anchor or not.
      final before = controller.offset;
      controller.jumpTo(before + 10);
      await tester.pump();
      expect(controller.offset, before + 10, reason: '$why: once');
      await tester.pumpWidget(
        page(
          list: _list(
            lazy: true,
            items: items,
            count: 2,
            extent: 120,
            anchor: true,
          ),
        ),
      );
      expect(
        controller.offset,
        before + 10,
        reason: '$why: at its first layout alone',
      );
      // Scrolled once more, it lays out again: an anchor given after its
      // first layout moves nothing then either (Ruling 3H-37).
      controller.jumpTo(before + 20);
      await tester.pump();
      expect(
        controller.offset,
        before + 20,
        reason: '$why: a late anchor moves nothing',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('made with anchor at an extent of 0, it lays out with no '
      'assertion and moves nothing (S2)', (tester) async {
    final controller = _setUp(tester);
    Widget page({Widget? list}) => _page(
      controller: controller,
      list: list,
      above: const [300],
      below: const [400, 2000],
    );
    await tester.pumpWidget(page());
    controller.jumpTo(100);
    await tester.pump();
    final top = _belowTop(tester, 0);
    await tester.pumpWidget(
      page(
        list: _list(
          lazy: true,
          items: _Items(),
          count: 1,
          extent: 0,
          anchor: true,
        ),
      ),
    );
    expect(tester.takeException(), isNull, reason: 'no assertion');
    expect(controller.offset, 100, reason: 'nothing moved');
    expect(_belowTop(tester, 0), top);
  });
}
