import 'dart:math' as math;
import 'dart:ui' show Clip, Offset, Rect, Size, TextDirection, lerpDouble;

import 'package:flutter/animation.dart' show Animation;
import 'package:flutter/foundation.dart'
    show
        DiagnosticPropertiesBuilder,
        DoubleProperty,
        EnumProperty,
        IntProperty,
        precisionErrorTolerance;
import 'package:flutter/painting.dart' show EdgeInsetsDirectional;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxHitTestResult,
        ClipRectLayer,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        DebugOverflowIndicatorMixin,
        LayerHandle,
        PaintingContext,
        PipelineOwner,
        RenderBox,
        RenderBoxContainerDefaultsMixin,
        RenderObject,
        RenderObjectVisitor,
        TextBaseline,
        TransformLayer;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Matrix4,
        MultiChildRenderObjectWidget,
        ParentDataWidget,
        Widget;

/// A row of the items of a navigation pill, with the current item's capsule
/// behind them (KC-NAV). Internal to the kit's navigation: the barrel does not
/// export it.
///
/// It lays [nodes] out from start to end like a `Row`: each as high and as
/// wide as it asks, [gap] apart, centred across. The capsule is the first child.
/// It is laid out as big as the item of the node at index [selected], and put
/// where that item is, so wherever the items are and however wide a label makes
/// them, the capsule is exactly the current item's box. A [selected] of null, or
/// past the last node, puts the capsule nowhere.
///
/// ## Slots
///
/// A node of a pill is the item's whole slot (1C Ruling 94): the pill's full
/// height and its share of the width, with the padding, the gaps and the
/// separator split between neighbours, so that the slots lie edge to edge and
/// no point inside the pill is in none. The item lies inside its slot, in from
/// each edge by what the pill keeps round it, and the node says by how much
/// with an [NfNavSlot]. The capsule goes at the item and not at the slot. A node
/// with no [NfNavSlot] is its own item.
///
/// ## The slide
///
/// When [selected] changes, the capsule does not move in the layout: it is at
/// its new place at once, and its painting carries it back to where it was drawn
/// and lets it go over [slide], 0 to 1. At 0 it is drawn where it was last
/// drawn, at 1 where it belongs, and it takes the width of the node it arrives
/// at on the way, as it does the place. Only a transform changes in the
/// meantime, so the slide lays nothing out and builds nothing: the row repaints
/// on each tick of [slide], and at rest it is never asked for a frame. A slide
/// that is already over, or a capsule with nowhere to start from, as the first
/// one has, is drawn in place.
///
/// ## Too little room
///
/// A row that has less room than its nodes ask for is cut at its edge, and in a
/// debug build reports the overflow as a `Row` does.
///
/// The capsule is decoration. It takes no hit and has no semantics.
class NfNavRow extends MultiChildRenderObjectWidget {
  /// A row of [nodes] with [capsule] behind the one at index [selected].
  NfNavRow({
    super.key,
    required this.textDirection,
    required this.gap,
    required this.selected,
    required this.slide,
    required Widget capsule,
    required List<Widget> nodes,
  }) : super(children: [capsule, ...nodes]);

  /// Which end is the start.
  final TextDirection textDirection;

  /// The space between two nodes.
  final double gap;

  /// The index among the nodes of the one the capsule marks, or null for none.
  final int? selected;

  /// How far the capsule has come from where it was drawn: 0 to 1, eased.
  final Animation<double> slide;

  @override
  RenderNfNavRow createRenderObject(BuildContext context) => RenderNfNavRow(
    textDirection: textDirection,
    gap: gap,
    selected: selected,
    slide: slide,
  );

  @override
  void updateRenderObject(BuildContext context, RenderNfNavRow renderObject) {
    renderObject
      ..textDirection = textDirection
      ..gap = gap
      ..selected = selected
      ..slide = slide;
  }
}

/// What the row keeps for a child: where it is, and how far its item lies in
/// from the edges of the child.
class NfNavRowParentData extends ContainerBoxParentData<RenderBox> {
  /// How far the item lies in from each edge of the child, which is its slot. A
  /// child that is its own item has none.
  EdgeInsetsDirectional inset = EdgeInsetsDirectional.zero;
}

/// What a node of an [NfNavRow] says about itself: it is the slot of an item
/// that lies [inset] in from its edges (1C Ruling 94).
///
/// The row puts the capsule where the item is, which is the slot with [inset]
/// taken off it, from the start in the row's text direction.
class NfNavSlot extends ParentDataWidget<NfNavRowParentData> {
  /// The slot [child] of an item that lies [inset] in from its edges.
  const NfNavSlot({super.key, required this.inset, required super.child});

  /// How far the item lies in from each edge of the slot.
  final EdgeInsetsDirectional inset;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as NfNavRowParentData;
    if (data.inset == inset) return;
    data.inset = inset;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => NfNavRow;
}

/// The render object of [NfNavRow].
class RenderNfNavRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, NfNavRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, NfNavRowParentData>,
        DebugOverflowIndicatorMixin {
  /// A row that reads from [textDirection]'s start, with [gap] between its
  /// nodes and the capsule at [selected], carried by [slide].
  RenderNfNavRow({
    required this._textDirection,
    required this._gap,
    required this._selected,
    required this._slide,
  });

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  int? _selected;
  set selected(int? value) {
    if (_selected == value) return;
    // The capsule starts from where it was drawn last, the middle of a slide
    // that has not finished included.
    _from = _shown;
    _selected = value;
    markNeedsLayout();
  }

  Animation<double> _slide;
  set slide(Animation<double> value) {
    if (identical(_slide, value)) return;
    if (attached) _slide.removeListener(markNeedsPaint);
    _slide = value;
    if (attached) _slide.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  /// Where the capsule belongs, in the row's own coordinates: the box of the
  /// selected node as the last layout left it, or null for none.
  Rect? _target;

  /// Where the capsule was drawn when [selected] last changed, or null if it was
  /// drawn nowhere.
  Rect? _from;

  /// Where the capsule was drawn in the last paint, or null if nowhere.
  Rect? _shown;

  /// How far the nodes reach past the row's edge, which is the room it was given.
  double _overflow = 0;
  bool get _hasOverflow => _overflow > precisionErrorTolerance;

  final LayerHandle<TransformLayer> _transformLayer =
      LayerHandle<TransformLayer>();
  final LayerHandle<ClipRectLayer> _clipRectLayer =
      LayerHandle<ClipRectLayer>();

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! NfNavRowParentData) {
      child.parentData = NfNavRowParentData();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _slide.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _slide.removeListener(markNeedsPaint);
    super.detach();
  }

  // The nodes are the children after the capsule.
  RenderBox? get _firstNode {
    final capsule = firstChild;
    return capsule == null ? null : childAfter(capsule);
  }

  // A node may be as wide as it asks, and as high as the row allows.
  BoxConstraints _nodeConstraints(BoxConstraints constraints) =>
      BoxConstraints(maxHeight: constraints.maxHeight);

  double _intrinsicWidth(double Function(RenderBox node) of) {
    var width = 0.0;
    var count = 0;
    for (var node = _firstNode; node != null; node = childAfter(node)) {
      width += of(node);
      count++;
    }
    return width + _gap * math.max(0, count - 1);
  }

  double _intrinsicHeight(double Function(RenderBox node) of) {
    var height = 0.0;
    for (var node = _firstNode; node != null; node = childAfter(node)) {
      height = math.max(height, of(node));
    }
    return height;
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _intrinsicWidth((node) => node.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _intrinsicWidth((node) => node.getMaxIntrinsicWidth(height));

  // The nodes are laid out at any width, so their height is asked at none.
  @override
  double computeMinIntrinsicHeight(double width) =>
      _intrinsicHeight((node) => node.getMinIntrinsicHeight(double.infinity));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _intrinsicHeight((node) => node.getMaxIntrinsicHeight(double.infinity));

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final nodeConstraints = _nodeConstraints(constraints);
    var width = 0.0;
    var height = 0.0;
    var count = 0;
    for (var node = _firstNode; node != null; node = childAfter(node)) {
      final size = node.getDryLayout(nodeConstraints);
      width += size.width;
      height = math.max(height, size.height);
      count++;
    }
    return constraints.constrain(
      Size(width + _gap * math.max(0, count - 1), height),
    );
  }

  // Nothing here draws text, and the row has no baseline of its own.
  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) => null;

  @override
  void performLayout() {
    final capsule = firstChild;
    if (capsule == null) {
      size = constraints.smallest;
      _target = null;
      _overflow = 0;
      return;
    }
    final nodeConstraints = _nodeConstraints(constraints);
    var width = 0.0;
    var height = 0.0;
    var count = 0;
    for (var node = _firstNode; node != null; node = childAfter(node)) {
      node.layout(nodeConstraints, parentUsesSize: true);
      width += node.size.width;
      height = math.max(height, node.size.height);
      count++;
    }
    final natural = width + _gap * math.max(0, count - 1);
    size = constraints.constrain(Size(natural, height));
    _overflow = math.max(0.0, natural - size.width);
    // From the start, which is the right in right-to-left text.
    final leftToRight = _textDirection == TextDirection.ltr;
    var x = leftToRight ? 0.0 : size.width;
    var index = 0;
    Rect? target;
    for (var node = _firstNode; node != null; node = childAfter(node)) {
      final width = node.size.width;
      if (!leftToRight) x -= width;
      final offset = Offset(x, (size.height - node.size.height) / 2);
      final data = node.parentData! as NfNavRowParentData;
      data.offset = offset;
      // The capsule marks the item, which lies in its slot.
      if (index == _selected) {
        target = data.inset
            .resolve(_textDirection)
            .deflateRect(offset & node.size);
      }
      x = leftToRight ? x + width + _gap : x - _gap;
      index++;
    }
    _target = target;
    // A minimised window has no size on Windows, and the item then less than its
    // inset.
    capsule.layout(
      BoxConstraints.tight(
        Size(math.max(0, target?.width ?? 0), math.max(0, target?.height ?? 0)),
      ),
    );
    (capsule.parentData! as NfNavRowParentData).offset =
        target?.topLeft ?? Offset.zero;
  }

  /// Where the capsule is drawn at this moment, or null for nowhere.
  Rect? _currentRect() {
    final target = _target;
    if (target == null) return null;
    final from = _from;
    final progress = _slide.value;
    if (from == null || progress >= 1) return target;
    return Rect.fromLTWH(
      lerpDouble(from.left, target.left, progress)!,
      lerpDouble(from.top, target.top, progress)!,
      lerpDouble(from.width, target.width, progress)!,
      lerpDouble(from.height, target.height, progress)!,
    );
  }

  // The transform that carries the capsule, laid out at [target], to [shown].
  Matrix4 _transform(Rect shown, Rect target) {
    if (shown.size == target.size) {
      return Matrix4.translationValues(
        shown.left - target.left,
        shown.top - target.top,
        0,
      );
    }
    return Matrix4.identity()
      ..translateByDouble(shown.left, shown.top, 0, 1)
      ..scaleByDouble(
        target.width == 0 ? 1 : shown.width / target.width,
        target.height == 0 ? 1 : shown.height / target.height,
        1,
        1,
      )
      ..translateByDouble(-target.left, -target.top, 0, 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_hasOverflow) {
      _clipRectLayer.layer = null;
      _paintContents(context, offset);
      return;
    }
    // There is nothing to cut if there is no room at all.
    if (size.isEmpty) return;
    _clipRectLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      _paintContents,
      clipBehavior: Clip.hardEdge,
      oldLayer: _clipRectLayer.layer,
    );
    assert(() {
      // A child rect that reaches as far as the nodes do, which is used for
      // where and by how much the row overflows, and never for drawing.
      final reach = Rect.fromLTWH(0, 0, size.width + _overflow, 0);
      paintOverflowIndicator(context, offset, Offset.zero & size, reach);
      return true;
    }());
  }

  // The capsule behind the nodes, and the nodes.
  void _paintContents(PaintingContext context, Offset offset) {
    final capsule = firstChild;
    if (capsule == null) return;
    final target = _target;
    final shown = _currentRect();
    _shown = shown;
    if (target != null && shown != null) {
      final laidOut = offset + target.topLeft;
      if (shown == target) {
        _transformLayer.layer = null;
        context.paintChild(capsule, laidOut);
      } else if (shown.size == target.size) {
        _transformLayer.layer = null;
        context.paintChild(capsule, offset + shown.topLeft);
      } else {
        _transformLayer.layer = context.pushTransform(
          needsCompositing,
          offset,
          _transform(shown, target),
          (inner, _) => inner.paintChild(capsule, laidOut),
          oldLayer: _transformLayer.layer,
        );
      }
    } else {
      _transformLayer.layer = null;
    }
    for (var node = _firstNode; node != null; node = childAfter(node)) {
      final data = node.parentData! as NfNavRowParentData;
      context.paintChild(node, offset + data.offset);
    }
  }

  @override
  void dispose() {
    _clipRectLayer.layer = null;
    _transformLayer.layer = null;
    super.dispose();
  }

  // What the row cuts at its edge is the nodes, when they overflow.
  @override
  Rect? describeApproximatePaintClip(RenderObject child) =>
      _hasOverflow ? Offset.zero & size : null;

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final target = _target;
    final shown = _currentRect();
    if (identical(child, firstChild) && target != null && shown != null) {
      transform.multiply(_transform(shown, target));
    }
    final offset = (child.parentData! as NfNavRowParentData).offset;
    transform.translateByDouble(offset.dx, offset.dy, 0, 1);
  }

  // The capsule is behind the nodes and takes no hit.
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final capsule = firstChild;
    for (var node = lastChild; node != null && node != capsule;) {
      final data = node.parentData! as NfNavRowParentData;
      final hit = result.addWithPaintOffset(
        offset: data.offset,
        position: position,
        hitTest: (result, transformed) =>
            node!.hitTest(result, position: transformed),
      );
      if (hit) return true;
      node = data.previousSibling;
    }
    return false;
  }

  // The capsule says nothing to a screen reader.
  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    for (var node = _firstNode; node != null; node = childAfter(node)) {
      visitor(node);
    }
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(EnumProperty<TextDirection>('textDirection', _textDirection))
      ..add(DoubleProperty('gap', _gap))
      ..add(IntProperty('selected', _selected, ifNull: 'none'));
  }
}
