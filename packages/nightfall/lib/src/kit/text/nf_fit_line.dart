import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/painting.dart' show TextBaseline, TextStyle;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxHitTestResult,
        Offset,
        PaintingContext,
        RenderBox,
        RenderObject,
        RenderProxyBox,
        Size,
        TransformLayer;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Matrix4,
        MediaQuery,
        SingleChildRenderObjectWidget,
        Widget;

import 'nf_letters_feet.dart' show NfLettersFeet;

/// A text on its one line, [child], drawn smaller where the line is longer than
/// the room: as large as fits, down to [least] of its size, and cut past that. It
/// is as high as at its whole size, and lies in the middle of that.
///
/// A section's title and a button's label stand in one in large text (plan 7C,
/// R5), and a page puts a heading of its own on one line into [label]. It answers
/// whatever sizes its parents ask of it, as its [child] does.
class NfFitLine extends SingleChildRenderObjectWidget {
  /// [child], at no less than [least] of its size.
  const NfFitLine({super.key, required this.least, required Widget super.child})
    : assert(least > 0 && least < 1);

  /// The least of its size that it is drawn at.
  final double least;

  /// [child], a text on one line in [style], drawn no smaller than at 100 %, and
  /// with the feet of its letters where it is cut ([NfLettersFeet]).
  static Widget label(BuildContext context, TextStyle style, Widget child) {
    final own = style.fontSize!;
    final set = MediaQuery.textScalerOf(context).scale(own);
    final line = NfLettersFeet(child: child);
    return set > own ? NfFitLine(least: own / set, child: line) : line;
  }

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFitLine(least);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderFitLine).least = least;
}

class _RenderFitLine extends RenderProxyBox {
  _RenderFitLine(this._least);

  double _least;
  set least(double value) {
    if (_least == value) return;
    _least = value;
    markNeedsLayout();
  }

  /// How large the line is drawn, by the last layout.
  double _scale = 1;

  /// What the line is laid out in for [constraints], and how large it is drawn.
  (BoxConstraints, double) _fit(BoxConstraints constraints) {
    final room = constraints.maxWidth;
    final line = child!.getMaxIntrinsicWidth(double.infinity);
    if (line <= room + precisionErrorTolerance) return (constraints, 1);
    final scale = math.max(_least, room / line);
    return (
      constraints.copyWith(
        minWidth: 0,
        // The line itself where it fits, free of the division's error.
        maxWidth: scale > _least ? line : room / _least,
      ),
      scale,
    );
  }

  static Size _drawn(BoxConstraints constraints, Size line, double scale) =>
      scale == 1
      ? line
      : constraints.constrain(Size(line.width * scale, line.height));

  /// From the line as it was laid out to the line as it is drawn.
  Matrix4 get _transform =>
      Matrix4.translationValues(0, child!.size.height * (1 - _scale) / 2, 0)
        ..scaleByDouble(_scale, _scale, 1, 1);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final (inner, scale) = _fit(constraints);
    return _drawn(constraints, child!.getDryLayout(inner), scale);
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final (inner, scale) = _fit(constraints);
    final own = child!.getDryBaseline(inner, baseline);
    if (own == null) return null;
    return child!.getDryLayout(inner).height * (1 - scale) / 2 + own * scale;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final own = super.computeDistanceToActualBaseline(baseline);
    if (own == null) return null;
    return child!.size.height * (1 - _scale) / 2 + own * _scale;
  }

  @override
  void performLayout() {
    final (inner, scale) = _fit(constraints);
    child!.layout(inner, parentUsesSize: true);
    size = _drawn(constraints, child!.size, scale);
    _scale = scale;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }
}
