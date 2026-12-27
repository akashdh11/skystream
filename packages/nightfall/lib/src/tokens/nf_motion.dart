import 'package:flutter/animation.dart' show Cubic, Curve, Curves;
import 'package:flutter/foundation.dart' show immutable;
import 'package:material_ui/material_ui.dart' show ThemeExtension;
import 'package:flutter/widgets.dart' show BuildContext;

import '../adaptive/reduce_motion.dart' show reduceMotionOf;
import '../focus/reveal_policy.dart'
    show kFocusRevealCurve, kFocusRevealDuration;

/// Nightfall's motion: how long each movement, state change and arrival takes,
/// and the curves they ride (System-Foundations).
///
/// There are three curves for movement, [standardCurve], [enterCurve] and
/// [exitCurve], and none of them overshoots: Nightfall has no bounce and no
/// elastic. The state changes ride shorter timings of their own.
@immutable
class NfMotion extends ThemeExtension<NfMotion> {
  const NfMotion();

  /// Whether the person asked the platform for less motion, which turns slides,
  /// rises and scales into fades or nothing.
  ///
  /// It is [reduceMotionOf]: Android's Remove animations or iOS's Reduce
  /// Motion, the second of which Flutter keeps out of
  /// `MediaQuery.disableAnimationsOf`. As [reduceMotionOf] advises, read it
  /// when a motion starts, in the build or the callback that starts it, and
  /// not once in `initState`: iOS's flag changes with nobody told, so a value
  /// read earlier may be stale.
  static bool reduced(BuildContext context) => reduceMotionOf(context);

  /// Standard movement: 240 ms, for sheets and panels coming in, the nav
  /// capsule sliding between items, and the focus scroll.
  ///
  /// It is [kFocusRevealDuration], so a reveal by the focus engine and the
  /// kit's standard motion are one value.
  Duration get standard => kFocusRevealDuration;

  /// An entrance: 400 ms, for the hero's cross-fade from one slide to the
  /// next. Only the incoming slide animates.
  Duration get enter => const Duration(milliseconds: 400);

  /// A page fading in: 200 ms. Only the incoming page animates.
  Duration get pageFade => const Duration(milliseconds: 200);

  /// A dismissal: 120 ms, for an overlay or a toast leaving.
  Duration get exit => const Duration(milliseconds: 120);

  /// The hover and focus layers coming and going: 50 ms, linear.
  Duration get stateLayer => const Duration(milliseconds: 50);

  /// A focus ring growing in: 150 ms, on [standardCurve] (IX-04).
  Duration get focusRing => const Duration(milliseconds: 150);

  /// A TV control growing to ×1.1 on focus and a TV caption brightening:
  /// 150 ms (IX-09, IX-14).
  Duration get tvScale => const Duration(milliseconds: 150);

  /// An image fading in on its first decode: 120 ms. It never fades again.
  Duration get imageFade => const Duration(milliseconds: 120);

  /// A section's content fading in once it has loaded: 150 ms.
  Duration get sectionFade => const Duration(milliseconds: 150);

  /// The pressed layer coming in: 200 ms.
  Duration get pressedLayer => const Duration(milliseconds: 200);

  /// A TV control settling to ×1.0 and the pressed white while OK is held:
  /// 100 ms (IX-09).
  Duration get okHeld => const Duration(milliseconds: 100);

  /// Artwork growing under a pointer: 200 ms, on [artHoverCurve].
  Duration get artHover => const Duration(milliseconds: 200);

  /// The TV rail's label hint fading in: 150 ms.
  Duration get railHint => const Duration(milliseconds: 150);

  /// A toast entering: 400 ms (FB-TOAST).
  Duration get toastEnter => const Duration(milliseconds: 400);

  /// How long a toast stays after a pointer that was holding it leaves:
  /// 1.5 s (FB-TOAST).
  Duration get toastLinger => const Duration(milliseconds: 1500);

  /// One turn of a spinner: 800 ms (FB-SPINNER).
  Duration get spinnerTurn => const Duration(milliseconds: 800);

  /// The curve of standard movement, `cubic-bezier(0.2, 0, 0, 1)`: it starts
  /// quickly and settles gently. The focus ring and an incoming page ride it
  /// too.
  ///
  /// It is [kFocusRevealCurve], the curve of the focus engine's reveal.
  Curve get standardCurve => kFocusRevealCurve;

  /// The curve of entrances, `cubic-bezier(0, 0, 0, 1)`: fast at first, then
  /// settling.
  Curve get enterCurve => const Cubic(0.0, 0.0, 0.0, 1.0);

  /// The curve of dismissals, `cubic-bezier(0.3, 0, 1, 1)`: it speeds up as the
  /// thing leaves.
  Curve get exitCurve => const Cubic(0.3, 0.0, 1.0, 1.0);

  /// The curve of artwork growing under a pointer: ease in and out.
  Curve get artHoverCurve => Curves.easeInOut;

  @override
  NfMotion copyWith() => this;

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns this set before halfway and [other] from there.
  @override
  NfMotion lerp(NfMotion? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
