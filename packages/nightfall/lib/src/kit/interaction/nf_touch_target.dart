import 'dart:math' as math;
import 'dart:ui' show Canvas, Offset, Path, Rect, Size, TextDirection;

import 'package:flutter/foundation.dart'
    show DiagnosticPropertiesBuilder, DoubleProperty;
import 'package:flutter/painting.dart'
    show EdgeInsets, EdgeInsetsGeometry, ShapeBorder;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxParentData,
        RenderBox,
        RenderShiftedBox,
        TextBaseline;
import 'package:flutter/widgets.dart'
    show BuildContext, SingleChildRenderObjectWidget, SizedBox, Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfTokens;

/// The touch target of a control (1C Rulings 66, 73, 76 and 79): a box 48 dp
/// high with the control's surface in the middle of it.
///
/// The surface of an S or M button, of a chip, of a heading that opens a page or
/// of an icon button is 28 to 40 dp across, and a thumb needs 48.
/// `androidTapTargetGuideline` and `iOSTapTargetGuideline` read the size of a
/// control's node for a screen reader, so the target is a real size: a box that
/// takes room in the layout, which the `NfInteractive` round it gives to its ink
/// well and to its semantics node. A hit test that reached further than the box
/// would fail the guidelines, and would lose the taps where a parent is tight.
/// The box lies inside the `NfInteractive`, in its builder, round the surface.
///
/// ## Size
///
/// - **The surface** is laid out [height] high, and [width] wide if it has a
///   width of its own, whatever its host says: a host that is under 48 dp high
///   never squashes it. A surface in a host of 32 dp keeps its 32 dp pill, or
///   its 32 dp disc, and gets a box of 32 dp, and an M of 40 dp in a host of 36
///   overflows its box by 2 dp at each side, and is not cut.
/// - **The box** is [target] high, or as high as its host lets it be if that is
///   less. A host that forces a height gets it: the surface stays in the middle
///   of a taller box. It is never shorter than the host's own minimum.
/// - **The width** of a surface with none of its own, a button or a chip, is at
///   least [target], and as wide as its box. A label of two letters is under 48
///   dp wide by itself, and its target would be a box of 48 with a narrower
///   surface in it, which the ink and the ring could follow only by being told
///   the surface's width after the layout. So the surface is the width of the
///   box, and the ink and the ring need room above and below it only. A tight
///   width is filled.
/// - **A surface with a width of its own**, the disc of an icon button, keeps it,
///   and lies in the middle of a box that is [target] wide, or as wide as the
///   surface if that is more, where its host lets it be.
///
/// A host that wants a 48 dp target gives its control 48 dp of height: a row of
/// chips, a toolbar, the actions of a dialog. A host that gives less is not an
/// error, and the control then has the target it was given.
///
/// The ink, the layer and the focus ring of the `NfInteractive` follow the
/// surface inside the box, through [NfTouchTarget.shape].
///
/// A button and a chip have the target on a phone and a tablet. A desktop has a
/// pointer and a TV has a remote, and they have none: [wrap] puts a plain box of
/// the surface's size there. An icon button has it on a desktop too, as the
/// board draws its box off a TV (`onDesktop`).
///
/// Internal to the kit's controls: the barrel does not export it.
class NfTouchTarget extends SingleChildRenderObjectWidget {
  /// A box round [child], a surface [height] high, that is [target] high where
  /// its host lets it be. The surface is [width] wide, or as wide as the box if
  /// that is null.
  const NfTouchTarget({
    super.key,
    required this.height,
    this.width,
    required this.target,
    required Widget child,
  }) : super(child: child);

  /// How high the surface is.
  final double height;

  /// How wide the surface is, or null for a surface that is as wide as its box
  /// and at least [target] wide: a button or a chip.
  final double? width;

  /// How high the box is where its host lets it be, and how wide the surface is
  /// at the least: 48 dp, `NfSizes.touchTarget`.
  final double target;

  /// Whether a surface [height] high lies in a touch target on this device: on a
  /// phone and a tablet, when it is shorter than the target, and on a desktop
  /// too if [onDesktop] says so, as an icon button's does. A TV has none, and a
  /// surface of 48 dp or more is a target already.
  static bool applies(
    NfTokens tokens,
    double height, {
    bool onDesktop = false,
  }) {
    final shorter = height < tokens.sizes.touchTarget;
    return switch (tokens.device) {
      DeviceClass.phone || DeviceClass.tablet => shorter,
      DeviceClass.desktop => onDesktop && shorter,
      DeviceClass.tv => false,
    };
  }

  /// [surface], which is [height] high, and [width] wide if that is not null, in
  /// the touch target of this device, or in a plain box of its size where there
  /// is none (see [applies]).
  static Widget wrap(
    NfTokens tokens, {
    required double height,
    double? width,
    required Widget surface,
    bool onDesktop = false,
  }) {
    if (!applies(tokens, height, onDesktop: onDesktop)) {
      return SizedBox(width: width, height: height, child: surface);
    }
    return NfTouchTarget(
      height: height,
      width: width,
      target: tokens.sizes.touchTarget,
      child: surface,
    );
  }

  /// The shape to give the `NfInteractive` round a surface [height] high, and
  /// [width] wide if that is not null, that is drawn as [outline]: the outline of
  /// the surface in the touch target where there is one (see [applies]), and
  /// [outline] itself where there is none.
  static ShapeBorder shape(
    NfTokens tokens,
    ShapeBorder outline,
    double height, {
    double? width,
    bool onDesktop = false,
  }) {
    if (!applies(tokens, height, onDesktop: onDesktop)) return outline;
    return NfSurfaceBorder(outline, height: height, width: width);
  }

  @override
  RenderNfTouchTarget createRenderObject(BuildContext context) =>
      RenderNfTouchTarget(height: height, width: width, target: target);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderNfTouchTarget renderObject,
  ) {
    renderObject
      ..height = height
      ..width = width
      ..target = target;
  }
}

/// The render object of [NfTouchTarget]: a box round a child of a fixed height,
/// and of a fixed width if it has one.
class RenderNfTouchTarget extends RenderShiftedBox {
  /// A box that is [target] high round a child [height] high, [width] wide if
  /// that is not null.
  RenderNfTouchTarget({
    required this._height,
    required this._width,
    required this._target,
    RenderBox? child,
  }) : super(child);

  /// How high the child is.
  double _height;
  set height(double value) {
    if (_height == value) return;
    _height = value;
    markNeedsLayout();
  }

  /// How wide the child is, or null for as wide as the box.
  double? _width;
  set width(double? value) {
    if (_width == value) return;
    _width = value;
    markNeedsLayout();
  }

  /// How high the box is where its host lets it be, and how wide the child is at
  /// the least.
  double _target;
  set target(double value) {
    if (_target == value) return;
    _target = value;
    markNeedsLayout();
  }

  // What the child is asked to be: its own height and, if it has one, its own
  // width; else as wide as the target or more where the host allows it, and as
  // wide as a tight host says.
  BoxConstraints _childConstraints(BoxConstraints constraints) {
    final width = _width;
    if (width != null) {
      return BoxConstraints.tightFor(width: width, height: _height);
    }
    return BoxConstraints(
      minWidth: math.min(
        math.max(constraints.minWidth, _target),
        constraints.maxWidth,
      ),
      maxWidth: constraints.maxWidth,
      minHeight: _height,
      maxHeight: _height,
    );
  }

  // The box: as wide as the child, or as the target if that is more, and as tall
  // as the target where the host lets it be. A child with no width of its own is
  // at least as wide as the target already, where the host allows it.
  Size _boxSize(BoxConstraints constraints, Size child) {
    return constraints.constrain(
      Size(math.max(child.width, _target), math.max(_height, _target)),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final width = _width;
    if (width != null) return math.max(width, _target);
    return math.max(child?.getMinIntrinsicWidth(_height) ?? 0.0, _target);
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final width = _width;
    if (width != null) return math.max(width, _target);
    return math.max(child?.getMaxIntrinsicWidth(_height) ?? 0.0, _target);
  }

  @override
  double computeMinIntrinsicHeight(double width) => math.max(_height, _target);

  @override
  double computeMaxIntrinsicHeight(double width) => math.max(_height, _target);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    final childSize = child.getDryLayout(_childConstraints(constraints));
    return _boxSize(constraints, childSize);
  }

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final child = this.child;
    if (child == null) return null;
    final childConstraints = _childConstraints(constraints);
    final result = child.getDryBaseline(childConstraints, baseline);
    if (result == null) return null;
    final childSize = child.getDryLayout(childConstraints);
    final size = _boxSize(constraints, childSize);
    return result + (size.height - childSize.height) / 2;
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_childConstraints(constraints), parentUsesSize: true);
    size = _boxSize(constraints, child.size);
    // In the middle of the box. Where the host gives less than the child's
    // height the offset is negative, and the child overflows evenly.
    final parentData = child.parentData! as BoxParentData;
    parentData.offset = Offset(
      (size.width - child.size.width) / 2,
      (size.height - child.size.height) / 2,
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(DoubleProperty('height', _height))
      ..add(DoubleProperty('width', _width, ifNull: 'expand'))
      ..add(DoubleProperty('target', _target));
  }
}

/// The outline of a surface that lies in a touch target (1C Rulings 73 and 79):
/// [outline] at the surface's [height], in the middle of whatever box it is
/// given, and as wide as that box, or [width] wide if the surface has a width of
/// its own.
///
/// It is the shape that the `NfInteractive` of a button, a chip or an icon
/// button takes for its ink, its state layer and its focus ring, so that they
/// follow the surface and not the 48 dp box round it.
///
/// A touch target is as tall as its host allows, up to 48 dp, so how much room
/// there is round the surface is known only once it is laid out, and not when
/// the control is built. The shape needs no more than the rect it is asked
/// about. `NfInteractive` asks for the outline of its own box, which lies at the
/// origin, and the focus ring asks for that box grown on every side by the width
/// of its bands: a rect that starts at -g is the box grown by g. The surface is
/// in the middle of that box, and it grows by g as well, so the ring lies
/// concentric round it at every height of the box, from a host of 32 dp to one of
/// 64. That is how it reads the rect: the box at the origin, grown evenly, which
/// is what both ask. A rect that is not that is a mistake.
class NfSurfaceBorder extends ShapeBorder {
  /// [outline] drawn [height] high in the middle of a box, and [width] wide, or
  /// as wide as the box if that is null.
  const NfSurfaceBorder(this.outline, {required this.height, this.width});

  /// The outline that is drawn in the surface's rect: a stadium for a button or
  /// a chip, a circle for an icon button.
  final ShapeBorder outline;

  /// How high the surface is.
  final double height;

  /// How wide the surface is, or null for as wide as the box.
  final double? width;

  Rect _surface(Rect rect) {
    assert(
      rect.left == rect.top,
      'asked for a box at the origin, grown evenly, and not for $rect',
    );
    final grown = -rect.left;
    final half = height / 2 + grown;
    final middle = rect.center;
    final width = this.width;
    return Rect.fromLTRB(
      width == null ? rect.left : middle.dx - (width / 2 + grown),
      middle.dy - half,
      width == null ? rect.right : middle.dx + (width / 2 + grown),
      middle.dy + half,
    );
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      outline.getInnerPath(_surface(rect), textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      outline.getOuterPath(_surface(rect), textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => NfSurfaceBorder(
    outline.scale(t),
    height: height * t,
    width: width == null ? null : width! * t,
  );

  @override
  bool operator ==(Object other) =>
      other is NfSurfaceBorder &&
      other.outline == outline &&
      other.height == height &&
      other.width == width;

  @override
  int get hashCode => Object.hash(NfSurfaceBorder, outline, height, width);
}
