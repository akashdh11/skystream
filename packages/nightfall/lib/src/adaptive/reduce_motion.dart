import 'package:flutter/widgets.dart';

/// Whether the person has asked the platform for less motion.
///
/// It is true when Android's Remove animations is on, which Flutter reports as
/// `MediaQuery.disableAnimationsOf`, or when iOS's Reduce Motion is on, which
/// Flutter keeps out of `disableAnimations` and reports as
/// `MediaQuery.reduceMotionOf` and in the view's
/// `accessibilityFeatures.reduceMotion`. Code that moves things for show, such
/// as a scroll that glides, jumps or holds still when it is true.
///
/// It reads all three at [context]: the nearest [MediaQuery]'s two flags, and
/// the [View] the context draws into. A context with none of them reads as
/// false. It makes [context] depend on the media query's `disableAnimations`
/// and `reduceMotion` and on the view, so a widget that reads it in `build` is
/// rebuilt when Remove animations or Reduce Motion changes: the view's media
/// query follows both (Ruling 3C-14).
bool reduceMotionOf(BuildContext context) =>
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
    (MediaQuery.maybeReduceMotionOf(context) ?? false) ||
    (View.maybeOf(context)
            ?.platformDispatcher
            .accessibilityFeatures
            .reduceMotion ??
        false);
