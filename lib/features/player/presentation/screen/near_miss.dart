import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Takes a press that lands right below [child], as wide as that is, so that it
/// goes to nothing that lies behind. Where the child [isButton] it is the child's,
/// and else nothing happens.
///
/// Whoever lays it out has to ask it there, too: this is outside of its size.
class NearMiss extends SingleChildRenderObjectWidget {
  const NearMiss({
    super.key,
    required this.below,
    required this.isButton,
    required super.child,
  });

  /// How far down that goes, asked at each press.
  final ValueGetter<double> below;
  final bool isButton;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNearMiss(below, isButton: isButton);

  @override
  void updateRenderObject(BuildContext context, RenderBox renderObject) =>
      (renderObject as _RenderNearMiss)
        ..below = below
        ..isButton = isButton;
}

class _RenderNearMiss extends RenderProxyBox {
  _RenderNearMiss(this.below, {required this.isButton});

  ValueGetter<double> below;
  bool isButton;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
    final down = position.dy - size.height;
    if (position.dx < 0 ||
        position.dx >= size.width ||
        down < 0 ||
        down >= below()) {
      return false;
    }
    if (isButton) {
      final inside = Offset(position.dx, size.height / 2);
      return result.addWithRawTransform(
        transform: MatrixUtils.forceToPoint(inside),
        position: inside,
        hitTest: (result, position) => super.hitTest(result, position: inside),
      );
    }
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}

/// Round the seek bar, which goes on behind what is asked above it. A press there
/// is left to what is [offered], and a screen reader finds the seek bar below all
/// that is asked: with one place for both it would read them in another order,
/// and a double tap on the seek bar could press what lies over it.
class UnderAsked extends SingleChildRenderObjectWidget {
  const UnderAsked({
    super.key,
    required this.place,
    required this.line,
    this.offered,
    this.corner,
    required super.child,
  });

  /// Where the [child] is in the window.
  final Rect place;

  /// The middle of the seek bar's line there. Nothing that is asked reaches it.
  final double line;

  /// Where what is offered stands in the window. It lies behind the [child].
  final ValueListenable<Rect?>? offered;

  /// Where what is asked in the corner stands. It lies over the [child].
  final ValueListenable<Rect?>? corner;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderUnderAsked(this);

  @override
  void updateRenderObject(BuildContext context, RenderBox renderObject) =>
      (renderObject as _RenderUnderAsked).look = this;
}

class _RenderUnderAsked extends RenderProxyBox {
  _RenderUnderAsked(this._look);

  UnderAsked _look;
  set look(UnderAsked look) {
    if (attached) _unlisten();
    _look = look;
    if (attached) _listen();
    markNeedsSemanticsUpdate();
  }

  void _listen() {
    _look.offered?.addListener(markNeedsSemanticsUpdate);
    _look.corner?.addListener(markNeedsSemanticsUpdate);
  }

  void _unlisten() {
    _look.offered?.removeListener(markNeedsSemanticsUpdate);
    _look.corner?.removeListener(markNeedsSemanticsUpdate);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _listen();
  }

  @override
  void detach() {
    _unlisten();
    super.detach();
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      !(_look.offered?.value?.contains(position + _look.place.topLeft) ??
          false) &&
      super.hitTest(result, position: position);

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
  }

  @override
  Rect get semanticBounds {
    var top = _look.place.top;
    for (final asked in [_look.offered?.value, _look.corner?.value]) {
      if (asked == null || !asked.overlaps(_look.place)) continue;
      // What still goes to the corner of a window without controls is lower.
      if (asked.bottom < _look.line) top = math.max(top, asked.bottom);
    }
    return Rect.fromLTRB(0, top - _look.place.top, size.width, size.height);
  }
}
