/// A sliver that fills what is left of its view (plan 3E's Home body; plan
/// 3G, Rulings 3G-84 and 3G-92): Home's body, and Search's state.
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show Axis, RenderSliverSingleBoxAdapter, SliverGeometry;
import 'package:flutter/widgets.dart';

/// A sliver that fills the room the slivers before it leave in its view, as
/// `SliverFillRemaining(hasScrollBody: false)` does, and grows past it with
/// what it holds, the view then scrolling.
///
/// It lays its child out once, with that room as its least extent, and takes
/// the extent the child takes. `SliverFillRemaining` asks its child's
/// intrinsic height first and then holds the child to it, and a box capped in
/// width, as the kit's empty state caps its lines (`NfEmptyState`), answers
/// that question at the sliver's wider width: at large text a line or two
/// short, so a state would overflow the extent it was given.
///
/// Given [leading], what its screen counts above it, a debug build checks
/// that the extent the slivers before it draw is [leading]: an extent counted
/// but not drawn, or drawn but not counted, is reported as an error, and the
/// child laid out all the same. Search's state counts on it, as its list's
/// anchor does once sections stand (Ruling 3G-84).
///
/// One that doesn't [fills] takes what its child takes and no more: for a page
/// whose same child stands over other slivers first, and alone later.
class FillRemainingSliver extends SingleChildRenderObjectWidget {
  /// The sliver over [child], with [leading], the extent its screen counts
  /// above it, to check in a debug build, or null for no check.
  const FillRemainingSliver({
    super.key,
    this.leading,
    this.fills = true,
    required Widget super.child,
  });

  /// The extent the screen counts above the sliver, which a debug build
  /// checks against the extent drawn there; null for no check.
  final double? leading;

  /// Whether it takes the room that is left.
  final bool fills;

  @override
  RenderFillRemainingSliver createRenderObject(BuildContext context) =>
      RenderFillRemainingSliver(leading: leading, fills: fills);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderFillRemainingSliver renderObject,
  ) => renderObject
    ..leading = leading
    ..fills = fills;
}

/// The render object of a [FillRemainingSliver].
class RenderFillRemainingSliver extends RenderSliverSingleBoxAdapter {
  /// The sliver, with [leading] to check in a debug build.
  RenderFillRemainingSliver({double? leading, bool fills = true})
    : _leading = leading,
      _fills = fills;

  double? _leading;

  /// The extent the screen counts above the sliver, or null for no check.
  double? get leading => _leading;

  set leading(double? value) {
    if (value == _leading) return;
    _leading = value;
    markNeedsLayout();
  }

  bool _fills;

  /// Whether it takes the room that is left.
  bool get fills => _fills;
  set fills(bool value) {
    if (value == _fills) return;
    _fills = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    assert(() {
      // What the slivers before it drew, against what the screen counts:
      // reported, and the child laid out all the same.
      final leading = _leading;
      final drawn = constraints.precedingScrollExtent;
      if (leading != null && (drawn - leading).abs() > 0.01) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: FlutterError(
              'The slivers before a FillRemainingSliver draw $drawn, and its '
              'screen counts $leading above it.',
            ),
            library: 'widgets library',
          ),
        );
      }
      return true;
    }());
    final room = _fills
        ? math.max(
            0.0,
            constraints.viewportMainAxisExtent -
                constraints.precedingScrollExtent,
          )
        : 0.0;
    var extent = room;
    final child = this.child;
    if (child != null) {
      child.layout(
        constraints.asBoxConstraints(minExtent: room),
        parentUsesSize: true,
      );
      extent = switch (constraints.axis) {
        Axis.vertical => child.size.height,
        Axis.horizontal => child.size.width,
      };
    }
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: calculatePaintOffset(constraints, from: 0, to: extent),
      maxPaintExtent: extent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hasVisualOverflow:
          extent > constraints.remainingPaintExtent ||
          constraints.scrollOffset > 0,
    );
    if (child != null) setChildParentData(child, constraints, geometry!);
  }
}
