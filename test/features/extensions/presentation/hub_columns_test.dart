// Where a hub's lines lie in two columns on a large monitor (owner's point 5).
import 'package:flutter/rendering.dart'
    show
        AxisDirection,
        GrowthDirection,
        ScrollDirection,
        SliverConstraints,
        SliverGridLayout;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/extensions/presentation/hub_columns.dart';
import 'package:skystream/features/extensions/presentation/hub_layout.dart';

HubLine _line(int id, [HubLineKind kind = HubLineKind.row]) =>
    HubLine(kind, id: '$id');

SliverGridLayout _layoutOf(
  HubColumns places,
  double width, {
  AxisDirection across = AxisDirection.right,
}) => HubColumnsDelegate(places, gap: 16).getLayout(
  SliverConstraints(
    axisDirection: AxisDirection.down,
    growthDirection: GrowthDirection.forward,
    userScrollDirection: ScrollDirection.idle,
    scrollOffset: 0,
    precedingScrollExtent: 0,
    overlap: 0,
    remainingPaintExtent: 600,
    crossAxisExtent: width,
    crossAxisDirection: across,
    viewportMainAxisExtent: 600,
    remainingCacheExtent: 850,
    cacheOrigin: 0,
  ),
);

void main() {
  test('two stand beside each other, as high as the higher one, over a line '
      'while another pair follows', () {
    final places = HubColumns.of(
      [for (var i = 0; i < 5; i++) _line(i)],
      const [60, 80, 60, 60, 80],
      columns: 2,
      divider: 1,
    );
    expect(
      [for (final one in places.places) (one.top, one.height, one.column)],
      [(0, 81, 0), (0, 81, 1), (81, 61, 0), (81, 61, 1), (142, 80, 0)],
    );
    expect(
      [for (final one in places.places) one.isLast],
      [false, false, false, false, true],
    );
    expect(places.end, 222);
  });

  test('a caption has the whole width, and a new pair begins under it', () {
    final places = HubColumns.of(
      [_line(0), _line(1, HubLineKind.caption), _line(2), _line(3)],
      const [60, 30, 60, 60],
      columns: 2,
    );
    expect(
      [for (final one in places.places) (one.top, one.column)],
      [(0, 0), (60, null), (90, 0), (90, 1)],
    );
  });

  test('what each line takes the list on adds up to where it begins', () {
    final places = HubColumns.of(
      [_line(0, HubLineKind.caption), for (var i = 1; i < 6; i++) _line(i)],
      const [30, 60, 80, 60, 60, 60],
      columns: 2,
      divider: 1,
    );
    var top = 0.0;
    for (final (at, step) in places.steps.indexed) {
      expect(top, places.places[at].top, reason: '$at');
      top += step;
    }
    expect(top, places.end);
  });

  test('the grid has the columns and the gap, and finds the lines in view', () {
    final places = HubColumns.of(
      [for (var i = 0; i < 40; i++) _line(i)],
      List.filled(40, 60),
      columns: 2,
    );
    final layout = _layoutOf(places, 1016);
    final first = layout.getGeometryForChildIndex(0);
    final second = layout.getGeometryForChildIndex(1);
    expect((first.crossAxisOffset, first.crossAxisExtent), (0, 500));
    expect((second.crossAxisOffset, second.scrollOffset), (516, 0));
    // From 130 to 250 there are the pairs that begin at 120, 180 and 240.
    expect(layout.getMinChildIndexForScrollOffset(130), 4);
    expect(layout.getMaxChildIndexForScrollOffset(250), 9);
    expect(layout.getMinChildIndexForScrollOffset(120), 4);
    expect(layout.getMaxChildIndexForScrollOffset(240), 7);
    expect(layout.computeMaxScrollOffset(40), 1200);
    expect(layout.getMinChildIndexForScrollOffset(5000), 39);
  });

  test('a page that is read from the right has its first column there', () {
    final places = HubColumns.of(
      [_line(0, HubLineKind.caption), for (var i = 1; i < 4; i++) _line(i)],
      const [30, 60, 60, 60],
      columns: 2,
    );
    final layout = _layoutOf(places, 1016, across: AxisDirection.left);
    expect(
      [
        for (var i = 0; i < 4; i++)
          switch (layout.getGeometryForChildIndex(i)) {
            final at => (
              at.crossAxisOffset,
              at.crossAxisExtent,
              at.scrollOffset,
            ),
          },
      ],
      [(0, 1016, 0), (516, 500, 30), (0, 500, 30), (516, 500, 90)],
    );
  });

  test('there are two from 1,040 dp on', () {
    expect([1039.0, 1040.0, 1564.0].map(HubColumns.countIn), [1, 2, 2]);
  });
}
