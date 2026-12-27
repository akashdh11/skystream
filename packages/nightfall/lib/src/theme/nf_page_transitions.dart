import 'package:material_ui/material_ui.dart'
    show
        Animatable,
        Animation,
        BuildContext,
        CurveTween,
        FadeTransition,
        ListenableBuilder,
        PageRoute,
        PageTransitionsBuilder,
        PredictiveBackPageTransitionsBuilder,
        Widget,
        kAlwaysCompleteAnimation,
        kAlwaysDismissedAnimation;

import '../tokens/nf_motion.dart' show NfMotion;

/// Nightfall's page transition off iOS and macOS: the incoming page fades in
/// over 200 ms on the standard curve, and the page underneath does not move.
///
/// This follows the owner's review decision, which overrides spec §6's "pages
/// fade in" row: iOS and macOS keep `CupertinoPageTransitionsBuilder`, so
/// swipe-back keeps working; Android phones and tablets fade and show Android's
/// predictive back during a back gesture ([predictiveBack]); Android TV,
/// Windows and Linux fade only.
///
/// The fade wraps the route's own animation and ignores the secondary one, so
/// a page that another page covers or uncovers stays as it is. A pop plays the
/// same fade in reverse over the same 200 ms.
class NfPageTransitionsBuilder extends PageTransitionsBuilder {
  /// The 200 ms fade, with Android's predictive back during a back gesture when
  /// [predictiveBack] is true.
  const NfPageTransitionsBuilder({this.predictiveBack = false});

  /// Whether a back gesture in progress shows the transition of
  /// [PredictiveBackPageTransitionsBuilder], in which the page follows the
  /// finger and shrinks to reveal the page underneath. The engine sends those
  /// gestures on Android 14 and later.
  ///
  /// Everything else, a pop by the back button included, fades.
  final bool predictiveBack;

  static const NfMotion _motion = NfMotion();

  // The incoming page's opacity: the route's animation on the standard curve.
  static final Animatable<double> _fadeIn = CurveTween(
    curve: _motion.standardCurve,
  );

  /// 200 ms, [NfMotion.pageFade]. A pop takes as long, since
  /// [reverseTransitionDuration] follows this.
  @override
  Duration get transitionDuration => _motion.pageFade;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!predictiveBack) {
      return FadeTransition(opacity: _fadeIn.animate(animation), child: child);
    }
    // The predictive-back builder is always mounted: it owns the (private)
    // detector that receives the engine's back gestures. Outside a gesture it
    // is given animations that never move, so the fade-and-slide it plays
    // there (Android's fade-forwards) never runs and only the fade around it
    // plays. During a gesture it takes the route's animations and the fade
    // holds at 1.
    //
    // The choice is made again whenever the navigator's gesture flag flips,
    // not only when the route's animations tick. A gesture can end with no
    // tick: a cancel at progress 0, which is how Android ends every cancel.
    // The detector would then rebuild alone, from the gesture's animations,
    // and mount its fade-forwards on the route's own animation, where it stays
    // wired, so a later pop would slide the page away (1C Ruling 42). Built
    // above the detector, this rebuilds first and hands the detector the
    // animations that never move.
    // The flag is the navigator's, so the page underneath takes the gesture
    // branch too, and holds still there: its own animation is complete.
    return ListenableBuilder(
      listenable: route.navigator!.userGestureInProgressNotifier,
      builder: (context, _) {
        final gesture = route.popGestureInProgress;
        return FadeTransition(
          opacity: gesture
              ? kAlwaysCompleteAnimation
              : _fadeIn.animate(animation),
          child: const PredictiveBackPageTransitionsBuilder()
              .buildTransitions<T>(
                route,
                context,
                gesture ? animation : kAlwaysCompleteAnimation,
                gesture ? secondaryAnimation : kAlwaysDismissedAnimation,
                child,
              ),
        );
      },
    );
  }
}
