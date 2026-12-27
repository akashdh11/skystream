import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Where each of some things stands, once it is known how large they are, in the
/// order of [sizes]: null for one that isn't to be there just now. One that has
/// nothing to show has no size.
typedef PlaceBySize = List<Rect?> Function(List<Size> sizes);

/// Fills the player's window and puts [children] in it as [place] says. One that
/// has no place isn't drawn, takes no touch and isn't read out. It keeps its
/// state, and is there again as soon as it has a place.
class PlacedBySize extends MultiChildRenderObjectWidget {
  const PlacedBySize({
    super.key,
    required this.most,
    required this.place,
    this.onPlaced,
    required super.children,
  });

  /// The room each of them has.
  final BoxConstraints most;
  final PlaceBySize place;

  /// Hears after each frame that has placed them what [place] has said.
  final ValueChanged<List<Rect?>>? onPlaced;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPlacedBySize(this);

  @override
  void updateRenderObject(BuildContext context, RenderBox renderObject) =>
      (renderObject as _RenderPlacedBySize).widget = this;

  @override
  MultiChildRenderObjectElement createElement() => _PlacedElement(this);
}

class _PlacedElement extends MultiChildRenderObjectElement {
  _PlacedElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) => children
      .where((child) {
        final data = child.renderObject?.parentData;
        return data is _PlaceData && data.there;
      })
      .forEach(visitor);
}

class _PlaceData extends ContainerBoxParentData<RenderBox> {
  bool there = false;
}

class _RenderPlacedBySize extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PlaceData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PlaceData> {
  _RenderPlacedBySize(this._widget);

  PlacedBySize _widget;
  set widget(PlacedBySize widget) {
    _widget = widget;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! _PlaceData) child.parentData = _PlaceData();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    final children = getChildrenAsList();
    for (final child in children) {
      child.layout(_widget.most, parentUsesSize: true);
    }
    final places = _widget.place([for (final child in children) child.size]);
    for (final (index, child) in children.indexed) {
      final data = child.parentData! as _PlaceData;
      data
        ..there = places[index] != null
        ..offset = places[index]?.topLeft ?? Offset.zero;
    }
    markNeedsSemanticsUpdate();
    final tell = _widget.onPlaced;
    if (tell == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached) tell(places);
    });
  }

  Iterable<(RenderBox, Offset)> get _there sync* {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _PlaceData;
      if (data.there) yield (child, data.offset);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final (child, at) in _there) {
      context.paintChild(child, offset + at);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _there.any(
        (placed) => result.addWithPaintOffset(
          offset: placed.$2,
          position: position,
          hitTest: (result, position) =>
              placed.$1.hitTest(result, position: position),
        ),
      );

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    for (final (child, _) in _there) {
      visitor(child);
    }
  }
}
