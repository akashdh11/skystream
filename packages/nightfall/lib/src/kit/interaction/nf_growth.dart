import 'package:flutter/animation.dart' show Animation, Tween;
import 'package:flutter/painting.dart' show Alignment;
import 'package:flutter/rendering.dart'
    show Matrix4, PipelineOwner, RenderTransform;
import 'package:flutter/widgets.dart'
    show
        AnimatedScale,
        BuildContext,
        ImplicitlyAnimatedWidgetState,
        SingleChildRenderObjectWidget,
        TweenVisitor,
        Widget;

/// An [AnimatedScale] whose child reaches past its box by no more than [reach] at each
/// end, however wide it is: the growth of a focused button on a TV (IX-09).
///
/// A tenth of a wide button is more than the gap beside it, and it would lie over its
/// neighbour. So one that is too wide for [scale] grows by less, in both directions
/// alike. How wide it is comes from the layout, so a button that is stretched, or whose
/// words change while it has the focus, needs nothing told. It paints as an
/// [AnimatedScale] does, with no layer more, and builds nothing while it moves.
class NfGrowth extends AnimatedScale {
  const NfGrowth({
    super.key,
    required this.reach,
    required this.most,
    required super.scale,
    super.curve,
    required super.duration,
    super.child,
  }) : assert(most > 1, 'it grows');

  /// How far it may reach past its box at each end.
  final double reach;

  /// The largest [scale] it is given: that of the focus.
  final double most;

  @override
  ImplicitlyAnimatedWidgetState<AnimatedScale> createState() =>
      _NfGrowthState();
}

class _NfGrowthState extends ImplicitlyAnimatedWidgetState<AnimatedScale> {
  Tween<double>? _scale;
  late Animation<double> _now;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _scale = visitor(
      _scale,
      widget.scale,
      (dynamic value) => Tween<double>(begin: value as double),
    ) as Tween<double>?;
  }

  @override
  void didUpdateTweens() => _now = animation.drive(_scale!);

  @override
  Widget build(BuildContext context) {
    final growth = widget as NfGrowth;
    return _Grown(
      scale: _now,
      reach: growth.reach,
      most: growth.most,
      child: growth.child,
    );
  }
}

class _Grown extends SingleChildRenderObjectWidget {
  const _Grown({
    required this.scale,
    required this.reach,
    required this.most,
    super.child,
  });

  final Animation<double> scale;
  final double reach;
  final double most;

  @override
  _RenderGrown createRenderObject(BuildContext context) =>
      _RenderGrown(scale, reach, most);

  @override
  void updateRenderObject(BuildContext context, _RenderGrown renderObject) =>
      renderObject.update(scale, reach, most);
}

class _RenderGrown extends RenderTransform {
  _RenderGrown(this._scale, this._reach, this._most)
    : super(transform: Matrix4.identity(), alignment: Alignment.center);

  Animation<double> _scale;
  double _reach;
  double _most;

  void update(Animation<double> scale, double reach, double most) {
    if (scale != _scale) {
      if (attached) {
        _scale.removeListener(_grow);
        scale.addListener(_grow);
      }
      _scale = scale;
    }
    _reach = reach;
    _most = most;
    if (hasSize) _grow();
  }

  /// Sets the scale of this moment, by as much less as the box is too wide for.
  void _grow() {
    final wanted = size.width * (_most - 1) / 2;
    final share = wanted > _reach ? _reach / wanted : 1.0;
    final by = 1 + (_scale.value - 1) * share;
    transform = Matrix4.diagonal3Values(by, by, 1);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scale.addListener(_grow);
  }

  @override
  void detach() {
    _scale.removeListener(_grow);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    _grow();
  }
}
