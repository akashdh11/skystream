import 'dart:math' as math;
import 'dart:ui' as ui show Gradient;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../tokens/nf_tokens.dart' show NfContext;
import 'hero_scrim.dart' show HeroScrimStop;
import 'soft_curve.dart' show softCurve;

/// How much of the colour is left so far down the screen under the picture's foot:
/// gone after one.
final List<HeroScrimStop> _runsOut = softCurve(const [
  (at: 0, alpha: 1),
  (at: .2, alpha: .78),
  (at: .5, alpha: .4),
  (at: 1, alpha: 0),
]);

/// The page's own black under a title's picture, with a soft [color] of that
/// picture in it (the owner, 27 December 2026): whole beside the picture and at its
/// [foot], where the picture goes into it, and black again a screen further down.
///
/// It lies under all of the page, fills the room it is given, and goes with what
/// [scroll] scrolls, down too where the page is pulled past its start. The picture
/// over it (`NfTitleBackdrop`, `NfTitleHero`) has the same colour as its `ground`.
///
/// A scroll or a change of the colour draws it again and builds nothing. In the
/// page's own black it draws nothing at all, and a scroll is nothing to it. It hears no pointer and says nothing
/// to a screen reader.
class NfTitleGround extends LeafRenderObjectWidget {
  /// The ground of a page whose picture ends [foot] down it.
  const NfTitleGround({
    super.key,
    required this.color,
    required this.foot,
    required this.scroll,
  });

  /// The colour under the picture, or the page's own black for none
  /// (`artworkTintOf`).
  final ValueListenable<Color> color;

  final double foot;

  /// What the page scrolls by.
  final ScrollController scroll;

  /// The colour of such a ground so far [below] the picture's foot, in a page that
  /// is [height] high: for what stays while the page scrolls, and has to look as the
  /// page behind it does there.
  static Color colorAt(
    double below, {
    required Color color,
    required Color base,
    required double height,
  }) {
    final at = height <= 0 ? 1.0 : (below / height).clamp(0.0, 1.0);
    final next = _runsOut.indexWhere((it) => it.at >= at);
    final to = _runsOut[next];
    if (next == 0) return Color.lerp(base, color, to.alpha)!;
    final from = _runsOut[next - 1];
    final part = (at - from.at) / (to.at - from.at);
    return Color.lerp(
      base,
      color,
      from.alpha + (to.alpha - from.alpha) * part,
    )!;
  }

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTitleGround(
    color: color,
    base: context.nf.colors.base,
    foot: foot,
    scroll: scroll,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderTitleGround)
        ..color = color
        ..base = context.nf.colors.base
        ..foot = foot
        ..scroll = scroll;
}

class _RenderTitleGround extends RenderBox {
  _RenderTitleGround({
    required this._color,
    required this._base,
    required this._foot,
    required this._scroll,
  });

  ValueListenable<Color> _color;
  set color(ValueListenable<Color> value) {
    if (identical(value, _color)) return;
    if (attached) _color.removeListener(_onColor);
    _color = value;
    if (attached) _color.addListener(_onColor);
    _onColor();
  }

  void _onColor() {
    _shader = null;
    _hear();
    markNeedsPaint();
  }

  bool _isHearing = false;

  /// Hears the scroll while there is something to draw, and only then.
  void _hear() {
    final hears = attached && _color.value != _base;
    if (hears == _isHearing) return;
    _isHearing = hears;
    hears
        ? _scroll.addListener(markNeedsPaint)
        : _scroll.removeListener(markNeedsPaint);
  }

  Color _base;
  set base(Color value) {
    if (value == _base) return;
    _base = value;
    _onColor();
  }

  double _foot;
  set foot(double value) {
    if (value == _foot) return;
    _foot = value;
    markNeedsPaint();
  }

  ScrollController _scroll;
  set scroll(ScrollController value) {
    if (identical(value, _scroll)) return;
    if (_isHearing) _scroll.removeListener(markNeedsPaint);
    _scroll = value;
    if (_isHearing) _scroll.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _color.addListener(_onColor);
    _hear();
  }

  @override
  void detach() {
    _color.removeListener(_onColor);
    super.detach();
    _hear();
  }

  /// Drawn anew with every step of a scroll, and the page over it is not.
  @override
  bool get isRepaintBoundary => true;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performResize() {
    super.performResize();
    _shader = null;
  }

  /// The colour from the picture's foot down, made once. Over the foot it is as at
  /// the foot.
  Shader? _shader;

  Shader _makeShader() => ui.Gradient.linear(
    Offset.zero,
    Offset(0, size.height),
    // Mixed, not see-through: a weak TV then has nothing to blend.
    [
      for (final (at: _, :alpha) in _runsOut)
        Color.lerp(_base, _color.value, alpha)!,
    ],
    [for (final (:at, alpha: _) in _runsOut) at],
  );

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_color.value == _base || size.isEmpty) return;
    // As the pictures have it: in the frame in which the page's scroll view takes
    // the controller over, the last to come is the page's.
    final position = _scroll.positions.lastOrNull;
    final scrolled = position == null || !position.hasPixels
        ? 0.0
        : position.pixels;
    final foot = _foot - scrolled;
    final end = math.min(size.height, foot + size.height);
    if (end <= 0) return;
    context.canvas
      ..save()
      ..translate(offset.dx, offset.dy + foot)
      ..drawRect(
        Rect.fromLTRB(0, -foot, size.width, end - foot),
        Paint()..shader = _shader ??= _makeShader(),
      )
      ..restore();
  }
}
