/// A bar of a page that can stop at its top (plan 5A, 5A-R11 and 5A-R15).
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A box in a scroll view, [child], that scrolls away with the page, or, while it
/// [stays], stops [below] the top of the view and lets the rows after it go on
/// under it.
///
/// It is one element either way, so the bar keeps its focus and its place when
/// that changes: nothing on the page moves. While it stays it counts as a pinned
/// header, so a row that focus goes to comes into view beside it and never under
/// it.
class StayingBar extends SingleChildRenderObjectWidget {
  /// The bar [child].
  const StayingBar({
    super.key,
    required this.stays,
    this.below = 0,
    required this.color,
    required Widget super.child,
  });

  final bool stays;

  /// How far from the top of the view it stops, in dp.
  final double below;

  /// The page's own colour, which it lies on where rows go under it, up to the
  /// top of the view.
  final Color color;

  @override
  RenderSliver createRenderObject(BuildContext context) =>
      _RenderStayingBar(stays: stays, below: below, color: color);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderStayingBar)
    ..stays = stays
    ..below = below
    ..color = color;
}

class _RenderStayingBar extends RenderSliverSingleBoxAdapter {
  _RenderStayingBar({
    required this._stays,
    required this._below,
    required this._color,
  });

  bool _stays;
  set stays(bool value) {
    if (value == _stays) return;
    _stays = value;
    markNeedsLayout();
  }

  double _below;
  set below(double value) {
    if (value == _below) return;
    _below = value;
    if (_stays) markNeedsLayout();
  }

  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  /// Whether the page has gone on so far that the bar would lie higher than
  /// [_below], and stands there instead.
  bool _isStopped = false;

  @override
  void performLayout() {
    final constraints = this.constraints;
    child!.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    final extent = child!.size.height;
    // Where the sliver begins in the view, and there the child of one that
    // scrolls.
    final start =
        constraints.viewportMainAxisExtent - constraints.remainingPaintExtent;
    _isStopped = _stays && start - constraints.scrollOffset < _below;
    final shown = calculatePaintOffset(constraints, from: 0, to: extent);
    // Stopped, it takes all from the top of the view to its end, so that no row
    // shows over it, or is pressed there.
    final drawn = _isStopped
        ? math.min(_below + extent, constraints.remainingPaintExtent)
        : shown;
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintOrigin: _isStopped ? -start : 0,
      paintExtent: math.max(drawn, shown),
      layoutExtent: shown,
      maxPaintExtent: _isStopped ? _below + extent : extent,
      maxScrollObstructionExtent: _stays ? _below + extent : 0,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hasVisualOverflow: _isStopped || constraints.scrollOffset > 0,
    );
    (child!.parentData! as SliverPhysicalParentData).paintOffset = Offset(
      0,
      childMainAxisPosition(child!),
    );
  }

  @override
  double childMainAxisPosition(RenderBox child) =>
      _isStopped ? _below : -constraints.scrollOffset;

  @override
  bool hitTestSelf({
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) => _isStopped;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_isStopped) {
      context.canvas.drawRect(
        offset & Size(constraints.crossAxisExtent, _below + child!.size.height),
        Paint()..color = _color,
      );
    }
    super.paint(context, offset);
  }
}
