/// How a list of links scrolls (phase 4, 4A-R2, 4A-R6): what it is laid out
/// with, the list's own ([SourceList]).
///
/// @docImport 'package:skystream/common/sources/source_list.dart';
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:skystream/common/sources/source_places.dart';

/// Says, at a layout, how much room to keep over a head [height] high in a view
/// [view] high, and how far the list's offset has to move now: 0 for not at
/// all, as it answers once it has been moved.
typedef SourceSettle = ({double room, double move}) Function(
  double height,
  double view,
);

/// What scrolls over the links, and the place where the list's offset is
/// settled.
///
/// It is the list's first sliver and as high as its [child] wants to be, so
/// here, and in no build, it is known how far everything under it moves when
/// that height changes or links come and go. The viewport takes the move from
/// it ([SliverGeometry.scrollOffsetCorrection]) and lays the list out again in
/// the same frame, so nothing is ever drawn out of its place.
class SourceHead extends SingleChildRenderObjectWidget {
  const SourceHead({
    super.key,
    required this.places,
    required this.settle,
    super.child,
  });

  /// The links' places. Others lay the list out again, and [settle] is asked.
  final SourcePlaces places;

  final SourceSettle settle;

  @override
  RenderSourceHead createRenderObject(BuildContext context) =>
      RenderSourceHead(places: places, settle: settle);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSourceHead renderObject,
  ) => renderObject
    ..places = places
    ..settle = settle;
}

/// [SourceHead]'s render object: a box adapter that keeps room over its child.
class RenderSourceHead extends RenderSliverSingleBoxAdapter {
  RenderSourceHead({required this._places, required this.settle});

  SourcePlaces _places;
  set places(SourcePlaces value) {
    if (identical(_places, value)) return;
    _places = value;
    markNeedsLayout();
  }

  /// Asked at every layout, so another one needs none.
  SourceSettle settle;

  /// The room over the child.
  double _room = 0;

  @override
  void performLayout() {
    final constraints = this.constraints;
    assert(constraints.axisDirection == AxisDirection.down);
    child?.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    final height = child?.size.height ?? 0;
    final (:room, :move) = settle(height, constraints.viewportMainAxisExtent);
    if (move != 0) {
      geometry = SliverGeometry(scrollOffsetCorrection: move);
      return;
    }
    _room = room;
    final extent = room + height;
    final paintExtent = calculatePaintOffset(constraints, from: 0, to: extent);
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: paintExtent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      maxPaintExtent: extent,
      hitTestExtent: paintExtent,
      hasVisualOverflow:
          extent > constraints.remainingPaintExtent ||
          constraints.scrollOffset > 0,
    );
    if (child != null) setChildParentData(child!, constraints, geometry!);
  }

  @override
  void setChildParentData(
    RenderObject child,
    SliverConstraints constraints,
    SliverGeometry geometry,
  ) => (child.parentData! as SliverPhysicalParentData).paintOffset = Offset(
    0,
    _room - constraints.scrollOffset,
  );

  @override
  double childMainAxisPosition(RenderBox child) =>
      _room - constraints.scrollOffset;

  @override
  double? childScrollOffset(RenderObject child) => _room;
}

/// The links and what stands between them, built as they scroll in.
///
/// Flutter's own list of varied extents adds the heights up from the first
/// entry again for each child it lays out, on every frame of a scroll, and
/// guesses its length from the children it has built. This one reads both from
/// its [places].
class SourceRows extends SliverMultiBoxAdaptorWidget {
  const SourceRows({
    super.key,
    required super.delegate,
    required this.places,
    required this.room,
  });

  final SourcePlaces places;

  /// The room the list keeps past its last entry, read at every layout.
  final double Function() room;

  @override
  RenderSourceRows createRenderObject(BuildContext context) => RenderSourceRows(
    childManager: context as SliverMultiBoxAdaptorElement,
    places: places,
    room: room,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSourceRows renderObject,
  ) => renderObject
    ..places = places
    ..room = room;
}

/// [SourceRows]' render object.
class RenderSourceRows extends RenderSliverFixedExtentBoxAdaptor {
  RenderSourceRows({
    required super.childManager,
    required this._places,
    required this.room,
  });

  SourcePlaces _places;
  set places(SourcePlaces value) {
    if (identical(_places, value)) return;
    _places = value;
    markNeedsLayout();
  }

  double Function() room;

  /// A child's place, which is known also while it is laid out nowhere: a row
  /// that is kept for its focus may be asked for its place as the focus leaves
  /// it, out of view.
  @override
  double? childScrollOffset(RenderObject child) =>
      _places.startOf(indexOf(child as RenderBox));

  @override
  double? get itemExtent => null;

  @override
  ItemExtentBuilder get itemExtentBuilder => _stepOf;

  double? _stepOf(int index, SliverLayoutDimensions _) =>
      index < _places.length ? _places.stepOf(index) : null;

  @override
  double indexToLayoutOffset(double itemExtent, int index) =>
      _places.startOf(math.min(index, _places.length));

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset, double itemExtent) =>
      _places.indexAt(scrollOffset);

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset, double itemExtent) =>
      _places.indexAt(scrollOffset);

  @override
  double computeMaxScrollOffset(
    SliverConstraints constraints,
    double itemExtent,
  ) => _places.extent + room();

  @override
  double estimateMaxScrollOffset(
    SliverConstraints constraints, {
    int? firstIndex,
    int? lastIndex,
    double? leadingScrollOffset,
    double? trailingScrollOffset,
  }) => _places.extent + room();
}
