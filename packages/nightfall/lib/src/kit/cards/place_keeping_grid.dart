import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show clampDouble, precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show
        RenderSliverGrid,
        SliverConstraints,
        SliverGeometry,
        SliverGridDelegateWithFixedCrossAxisCount,
        SliverGridGeometry,
        SliverGridLayout;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        ScrollPosition,
        Scrollable,
        SliverGrid,
        SliverMultiBoxAdaptorElement;

/// A grid's delegate whose first cell may lie over [leadSpan] columns of the first
/// row, as wide as they are with the gaps between them. Every later cell then lies
/// that much further on.
class LeadGridDelegate extends SliverGridDelegateWithFixedCrossAxisCount {
  const LeadGridDelegate({
    required super.crossAxisCount,
    required super.mainAxisExtent,
    required super.mainAxisSpacing,
    required super.crossAxisSpacing,
    this.leadSpan = 1,
  }) : assert(leadSpan >= 1 && leadSpan <= crossAxisCount);

  /// How many columns the first cell lies over.
  final int leadSpan;

  /// How many places the later cells lie further on than in a plain grid.
  int get shift => leadSpan - 1;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final plain = super.getLayout(constraints);
    return shift == 0 ? plain : _LeadLayout(plain, shift);
  }

  @override
  bool shouldRelayout(SliverGridDelegateWithFixedCrossAxisCount oldDelegate) =>
      super.shouldRelayout(oldDelegate) ||
      oldDelegate is! LeadGridDelegate ||
      oldDelegate.leadSpan != leadSpan;
}

/// [plain], its first cell over [shift] places more and the others that much
/// further on.
class _LeadLayout extends SliverGridLayout {
  const _LeadLayout(this.plain, this.shift);

  final SliverGridLayout plain;
  final int shift;

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) =>
      math.max(0, plain.getMinChildIndexForScrollOffset(scrollOffset) - shift);

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) =>
      math.max(0, plain.getMaxChildIndexForScrollOffset(scrollOffset) - shift);

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    if (index > 0) return plain.getGeometryForChildIndex(index + shift);
    final first = plain.getGeometryForChildIndex(0);
    final last = plain.getGeometryForChildIndex(shift);
    // The first of them is at the right in a right-to-left page.
    final start = math.min(first.crossAxisOffset, last.crossAxisOffset);
    final end = math.max(first.crossAxisOffset, last.crossAxisOffset);
    return SliverGridGeometry(
      scrollOffset: first.scrollOffset,
      crossAxisOffset: start,
      mainAxisExtent: first.mainAxisExtent,
      crossAxisExtent: end - start + first.crossAxisExtent,
    );
  }

  @override
  double computeMaxScrollOffset(int childCount) =>
      plain.computeMaxScrollOffset(childCount == 0 ? 0 : childCount + shift);
}

/// A grid whose cells keep their place in view when it gets other columns or
/// rows of another height, as when its window is made wider, a phone is turned
/// or text grows.
///
/// The first cell of the first whole row in view stays as far below the top of
/// the view as it was, as far as the page goes. Until the page is scrolled, that
/// cell stays the one: a window dragged wide and back ends where it began. While
/// the page shows what is above the grid, it stays where it is.
///
/// The page's offset moves in the same frame, before anything is drawn, and
/// nobody is told of a scroll.
class PlaceKeepingGrid extends SliverGrid {
  /// [gridDelegate] gives the rows' height (`mainAxisExtent`).
  const PlaceKeepingGrid({
    super.key,
    required LeadGridDelegate super.gridDelegate,
    required super.delegate,
  });

  @override
  RenderSliverGrid createRenderObject(BuildContext context) =>
      _RenderPlaceKeepingGrid(
        childManager: context as SliverMultiBoxAdaptorElement,
        gridDelegate: gridDelegate,
        page: Scrollable.maybeOf(context)?.position,
      );

  @override
  void updateRenderObject(BuildContext context, RenderSliverGrid renderObject) {
    (renderObject as _RenderPlaceKeepingGrid).page = Scrollable.maybeOf(context)
        ?.position;
    super.updateRenderObject(context, renderObject);
  }
}

/// What a grid was laid out with: its columns, how many places its later cells lie
/// further on ([LeadGridDelegate.shift]), how far one row starts below the
/// one before it, how high it is, where it starts on the page, and how high the
/// view is.
typedef _Laid = ({
  int columns,
  int shift,
  double stride,
  double extent,
  double start,
  double view,
});

class _RenderPlaceKeepingGrid extends RenderSliverGrid {
  _RenderPlaceKeepingGrid({
    required super.childManager,
    required super.gridDelegate,
    required this.page,
  });

  ScrollPosition? page;

  /// What it was laid out with last.
  _Laid? _was;

  /// The cell that kept its place last, how far its row starts below the top of
  /// the view, and where the page stood then: once it stands elsewhere, the
  /// person has scrolled, and another cell is the one.
  ({int cell, double below, double at})? _kept;

  /// How high all is that stands under it. A page that fits the view doesn't say:
  /// its end is 0, however much room is left.
  double _under = 0;

  @override
  void performLayout() {
    final grid = gridDelegate as LeadGridDelegate;
    final count = childManager.childCount;
    final rows = count == 0
        ? 0
        : ((count + grid.shift) / grid.crossAxisCount).ceil();
    final stride = grid.mainAxisExtent! + grid.mainAxisSpacing;
    final now = (
      columns: grid.crossAxisCount,
      shift: grid.shift,
      stride: stride,
      extent: math.max(0.0, rows * stride - grid.mainAxisSpacing),
      start: constraints.precedingScrollExtent,
      view: constraints.viewportMainAxisExtent,
    );
    final was = _was;
    _was = now;
    if (was != null &&
        count > 0 &&
        was.extent > 0 &&
        (was.columns != now.columns || was.stride != now.stride)) {
      final move = _keepPlace(was, now, count);
      if (move.abs() > precisionErrorTolerance) {
        geometry = SliverGeometry(scrollOffsetCorrection: move);
        return;
      }
    }
    super.performLayout();
  }

  /// How far the page has to move for its cell to stay, from [was] to [now].
  double _keepPlace(_Laid was, _Laid now, int count) {
    final page = this.page;
    if (page == null || !page.hasPixels || !page.hasContentDimensions) return 0;
    final at = page.pixels, kept = _kept;
    if (page.maxScrollExtent case final end when end > 0) {
      _under = end - (was.start + was.extent - was.view);
    }
    final int cell;
    final double below;
    if (kept != null && (at - kept.at).abs() < precisionErrorTolerance) {
      (:cell, :below, at: _) = kept;
    } else {
      final past = at - was.start;
      if (past <= 0) return 0;
      var row = (past / was.stride - precisionErrorTolerance).ceil();
      // In a view lower than a row none may be whole: then it is the cut one.
      if (row * was.stride - past >= was.view) row--;
      cell = (row * was.columns - was.shift).clamp(0, count - 1);
      below = _rowOf(cell, was) * was.stride - past;
    }
    final to = clampDouble(
      now.start + _rowOf(cell, now) * now.stride - below,
      0,
      math.max(0, now.start + now.extent + _under - now.view),
    );
    _kept = (cell: cell, below: below, at: to);
    return to - at;
  }

  /// The row of [cell] in the grid laid out as [laid].
  static int _rowOf(int cell, _Laid laid) =>
      cell == 0 ? 0 : (cell + laid.shift) ~/ laid.columns;
}
