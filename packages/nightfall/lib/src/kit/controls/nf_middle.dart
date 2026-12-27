import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart'
    show BuildContext, Directionality, SingleChildRenderObjectWidget;

/// Lays [child] in the middle of its width, but no nearer to its start than [start] and
/// to its end than [end], and in the middle of its height. As wide as that needs, where
/// nothing makes it wider.
///
/// A `Padding` round a centred row shares out only what is left between two paddings, so
/// where these differ the row stands beside the middle however much room there is.
class NfMiddle extends SingleChildRenderObjectWidget {
  const NfMiddle({
    super.key,
    required this.start,
    required this.end,
    required super.child,
  });

  final double start;
  final double end;

  @override
  RenderShiftedBox createRenderObject(BuildContext context) =>
      _RenderMiddle(start, end, Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    RenderShiftedBox renderObject,
  ) => (renderObject as _RenderMiddle).update(
    start,
    end,
    Directionality.of(context),
  );
}

class _RenderMiddle extends RenderShiftedBox {
  _RenderMiddle(this._start, this._end, this._direction) : super(null);

  double _start;
  double _end;
  TextDirection _direction;

  void update(double start, double end, TextDirection direction) {
    if ((start, end, direction) == (_start, _end, _direction)) return;
    _start = start;
    _end = end;
    _direction = direction;
    markNeedsLayout();
  }

  double get _both => _start + _end;

  BoxConstraints _inner(BoxConstraints constraints) => constraints
      .deflate(
        EdgeInsetsDirectional.only(
          start: _start,
          end: _end,
        ).resolve(_direction),
      )
      .loosen();

  Size _sizeFor(BoxConstraints constraints, Size child) =>
      constraints.constrain(Size(child.width + _both, child.height));

  @override
  double computeMinIntrinsicWidth(double height) =>
      super.computeMinIntrinsicWidth(height) + _both;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      super.computeMaxIntrinsicWidth(height) + _both;

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(math.max(0, width - _both));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(math.max(0, width - _both));

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _sizeFor(constraints, child!.getDryLayout(_inner(constraints)));

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final inner = _inner(constraints);
    final own = child!.getDryBaseline(inner, baseline);
    if (own == null) return null;
    final laid = child!.getDryLayout(inner);
    return own + (_sizeFor(constraints, laid).height - laid.height) / 2;
  }

  @override
  void performLayout() {
    final child = this.child!
      ..layout(_inner(constraints), parentUsesSize: true);
    size = _sizeFor(constraints, child.size);
    final spare = size.width - child.size.width;
    final before = clampDouble(
      spare / 2,
      _start,
      math.max(_start, spare - _end),
    );
    (child.parentData! as BoxParentData).offset = Offset(
      _direction == TextDirection.ltr ? before : spare - before,
      (size.height - child.size.height) / 2,
    );
  }
}
