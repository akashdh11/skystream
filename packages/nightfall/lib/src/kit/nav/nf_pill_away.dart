import 'dart:ui' show Offset;

import 'package:flutter/animation.dart'
    show
        Animation,
        AnimationBehavior,
        AnimationController,
        CurveTween,
        kAlwaysCompleteAnimation;
import 'package:flutter/widgets.dart'
    show
        AnimatedWidget,
        BuildContext,
        ExcludeFocus,
        ExcludeSemantics,
        FadeTransition,
        FractionalTranslation,
        IgnorePointer,
        SingleTickerProviderStateMixin,
        State,
        StatefulWidget,
        Widget;

import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext;

/// How far a hidden pill slides up, as a multiple of its own height: 1.75, the
/// 90 dp the board moves the 52 dp landscape header.
const double _awayShift = 1.75;

/// Takes [child], a pill at the top of the window, out of the way and brings it
/// back (KC-NAV): the shell's own (`NfTopPill`) and the page's beside it
/// (`NfPagePill`), so that both go and come as one.
///
/// [hidden], it slides up by 1.75 of its height and fades over 240 ms, and comes
/// back the same way. Under Reduce Motion it only fades. What is hidden takes no
/// tap, no focus and no screen reader: it is gone, not just clear.
///
/// It draws [child] in a layer of its own, so a hover on it leaves the page
/// behind it alone.
class NfPillAway extends StatefulWidget {
  /// [child], out of the way while [hidden].
  const NfPillAway({super.key, required this.hidden, required this.child});

  /// Whether [child] is out of the way.
  final bool hidden;

  /// The pill.
  final Widget child;

  @override
  State<NfPillAway> createState() => _NfPillAwayState();
}

class _NfPillAwayState extends State<NfPillAway>
    with SingleTickerProviderStateMixin {
  /// How much of the pill is there: 1 when it shows and 0 when it is hidden.
  /// At rest it is asked for no frame.
  ///
  /// Android's Remove animations runs a controller at a twentieth of its time,
  /// the framework's own rule, which would cut the 240 ms fade to 12 ms. The fade
  /// is the one motion Reduce Motion keeps, so the controller opts out of that
  /// rule.
  late final AnimationController _shown = AnimationController(
    vsync: this,
    value: widget.hidden ? 0 : 1,
    animationBehavior: AnimationBehavior.preserve,
  );

  Animation<double>? _eased;

  @override
  void didUpdateWidget(NfPillAway oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hidden == widget.hidden) return;
    // A slide is a motion Reduce Motion drops; the fade it leaves is not.
    _shown.duration = context.nf.motion.standard;
    if (widget.hidden) {
      _shown.reverse();
    } else {
      _shown.forward();
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hidden = widget.hidden;
    final eased = _eased ??= _shown.drive(
      CurveTween(curve: context.nf.motion.standardCurve),
    );
    return ExcludeSemantics(
      excluding: hidden,
      child: ExcludeFocus(
        excluding: hidden,
        child: IgnorePointer(
          ignoring: hidden,
          // Under Reduce Motion the pill is carried by an animation that stays
          // where it is shown, and builds no SlideTransition (1C Ruling 18). The
          // widget is the same either way, so turning Reduce Motion on or off
          // leaves the tree as it is, and the pill's focus and its items' state
          // in it.
          child: _Away(
            shown: NfMotion.reduced(context) ? kAlwaysCompleteAnimation : eased,
            // The fade's render object is a repaint boundary, so the pill
            // repaints in a layer of its own, as the bottom pill's
            // `RepaintBoundary` makes it: a hover or a slide leaves the page
            // behind it alone.
            child: FadeTransition(opacity: eased, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// Carries [child] up out of the way as [shown] goes from 1 to 0, [_awayShift]
/// of its own height, and back: what a `SlideTransition` does, as a widget that
/// is there whether or not the slide is, so that the tree does not change shape
/// with Reduce Motion.
class _Away extends AnimatedWidget {
  const _Away({required Animation<double> shown, required this.child})
    : super(listenable: shown);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shown = listenable as Animation<double>;
    return FractionalTranslation(
      translation: Offset(0, -_awayShift * (1 - shown.value)),
      child: child,
    );
  }
}
