/// A page's rows, each at a height of its own (plan 3S, decision 17).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show listEquals, precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show
        ItemExtentBuilder,
        PaintingContext,
        RenderSliverFixedExtentBoxAdaptor,
        SliverConstraints,
        SliverGeometry;
import 'package:flutter/widgets.dart';

/// The rows of a page, one under the other, each as high as [heights] says and
/// built only while it is in the view or its cache region.
///
/// A row may be 0 high, as one that came back empty: it takes no room and draws
/// nothing, and is built with the rows round it all the same, so that it can
/// still ask for its titles again.
///
/// Every place is known before a row is built, from [heights] alone, so a kept
/// offset comes back exactly, and the page's end never moves as rows are built.
/// Flutter's `SliverVariedExtentList` guesses its end from the rows it has
/// built, builds the row above that ends exactly at the view's top, and builds
/// its first row wherever it lies: on a TV of the low RAM class that is a rail
/// and its posters decoded for nothing (`LazyFixedExtentList` says more).
///
/// Where rows come, go and change places, the builder keys each, and
/// `findChildIndexCallback` tells the row of a key: a row then keeps its
/// element, and all it holds, at its new place.
class SliverRowList extends SliverMultiBoxAdaptorWidget {
  /// The rows that [itemBuilder] builds, one for each of [heights].
  SliverRowList({
    super.key,
    required this.heights,
    required NullableIndexedWidgetBuilder itemBuilder,
    ChildIndexGetter? findChildIndexCallback,
    this.isRaised,
  }) : super(
         delegate: SliverChildBuilderDelegate(
           itemBuilder,
           childCount: heights.length,
           findChildIndexCallback: findChildIndexCallback,
           addAutomaticKeepAlives: false,
         ),
       );

  /// How high each row is, in dp, top down.
  final List<double> heights;

  /// Which rows are drawn over the others, each over the one under it. It is
  /// asked each time the list is laid out: a row that is drawn further down than
  /// its place, on its way up to it, would lie under the rows there else. Null
  /// for none.
  final bool Function(int index)? isRaised;

  @override
  RenderSliverRowList createRenderObject(BuildContext context) =>
      RenderSliverRowList(
        childManager: context as SliverMultiBoxAdaptorElement,
        heights: heights,
        isRaised: isRaised,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderSliverRowList renderObject,
  ) => renderObject
    ..heights = heights
    ..isRaised = isRaised;
}

/// The render object of a [SliverRowList]: Flutter's list of known extents, with
/// the places its own ([topOf]).
class RenderSliverRowList extends RenderSliverFixedExtentBoxAdaptor {
  /// The render object of a list of [childManager]'s rows, as high as [heights].
  RenderSliverRowList({
    required super.childManager,
    required List<double> heights,
    this._isRaised,
  }) : _heights = heights,
       _tops = _topsOf(heights);

  /// [SliverRowList.isRaised].
  bool Function(int index)? _isRaised;
  set isRaised(bool Function(int index)? value) {
    if (value == _isRaised) return;
    _isRaised = value;
    markNeedsPaint();
  }

  /// How high each row is.
  List<double> get heights => _heights;
  List<double> _heights;
  set heights(List<double> value) {
    if (listEquals(value, _heights)) return;
    _heights = value;
    _tops = _topsOf(value);
    markNeedsLayout();
  }

  /// Where each row starts, from the list's own start, and last the list's end.
  List<double> _tops;

  static List<double> _topsOf(List<double> heights) {
    var top = 0.0;
    return [0, for (final height in heights) top += height];
  }

  /// Where the row [index] starts, from the list's own start: the list's end for
  /// any past its last.
  double topOf(int index) => _tops[math.min(index, _heights.length)];

  @override
  double? get itemExtent => null;

  @override
  ItemExtentBuilder get itemExtentBuilder =>
      (index, _) => _heights[index];

  @override
  double indexToLayoutOffset(double itemExtent, int index) => topOf(index);

  /// The first row that ends past [scrollOffset]; at the list's start its first
  /// row, though it may be 0 high; and past its end no row, the rows' number.
  @override
  int getMinChildIndexForScrollOffset(double scrollOffset, double itemExtent) {
    if (scrollOffset < precisionErrorTolerance) return 0;
    var index = 0;
    while (index < _heights.length &&
        _tops[index + 1] <= scrollOffset + precisionErrorTolerance) {
      index++;
    }
    return index;
  }

  /// The last row that starts before [scrollOffset].
  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset, double itemExtent) {
    var index = _heights.length - 1;
    while (index > 0 &&
        _tops[index] >= scrollOffset - precisionErrorTolerance) {
      index--;
    }
    return math.max(0, index);
  }

  @override
  double computeMaxScrollOffset(
    SliverConstraints constraints,
    double itemExtent,
  ) => _tops.last;

  @override
  double estimateMaxScrollOffset(
    SliverConstraints constraints, {
    int? firstIndex,
    int? lastIndex,
    double? leadingScrollOffset,
    double? trailingScrollOffset,
  }) => _tops.last;

  @override
  void paint(PaintingContext context, Offset offset) {
    final isRaised = _isRaised;
    if (isRaised == null) return super.paint(context, offset);
    void draw(RenderBox row) {
      final top = childMainAxisPosition(row);
      if (top >= constraints.remainingPaintExtent ||
          top + paintExtentOf(row) <= 0) {
        return;
      }
      context.paintChild(
        row,
        offset + Offset(childCrossAxisPosition(row), top),
      );
    }

    for (var row = firstChild; row != null; row = childAfter(row)) {
      if (!isRaised(indexOf(row))) draw(row);
    }
    for (var row = lastChild; row != null; row = childBefore(row)) {
      if (isRaised(indexOf(row))) draw(row);
    }
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    if (constraints.remainingCacheExtent >= precisionErrorTolerance) {
      super.performLayout();
      return;
    }
    // Wholly past the view and its cache region: no row, and none kept from
    // nearer. The child manager looks one row past the last it holds at its next
    // build when it is told it ran out of rows; so it is told that it didn't.
    childManager
      ..didStartLayout()
      ..setDidUnderflow(false);
    collectGarbage(childCount, 0);
    final extent = _tops.last;
    geometry = SliverGeometry(
      scrollExtent: extent,
      maxPaintExtent: extent,
      paintExtent: calculatePaintOffset(constraints, from: 0, to: extent),
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
    );
    childManager.didFinishLayout();
  }
}
