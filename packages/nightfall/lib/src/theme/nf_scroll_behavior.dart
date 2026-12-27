import 'package:material_ui/material_ui.dart'
    show
        BouncingScrollPhysics,
        BuildContext,
        ClampingScrollPhysics,
        MaterialScrollBehavior,
        RangeMaintainingScrollPhysics,
        ScrollDecelerationRate,
        ScrollPhysics,
        ScrollableDetails,
        TargetPlatform,
        Widget;

/// Nightfall's scrolling: the platform's own bounce on iOS and macOS (a review
/// decision), and clamping everywhere else. Nothing stretches or glows at an
/// edge on any platform (spec §6, Appendix A §1.5).
///
/// It is the only place that picks scroll physics: the app passes it to
/// `MaterialApp.scrollBehavior`. It keeps Material's scrollbars, which a
/// desktop shows on vertical lists.
class NfScrollBehavior extends MaterialScrollBehavior {
  const NfScrollBehavior();

  // The physics Flutter gives each platform by default, written out so that
  // this class alone decides them: iOS's bounce, macOS's bounce with its faster
  // deceleration, and clamping on Android, Windows, Linux and Fuchsia.
  static const ScrollPhysics _bounce = BouncingScrollPhysics(
    parent: RangeMaintainingScrollPhysics(),
  );
  static const ScrollPhysics _bounceDesktop = BouncingScrollPhysics(
    decelerationRate: ScrollDecelerationRate.fast,
    parent: RangeMaintainingScrollPhysics(),
  );
  static const ScrollPhysics _clamp = ClampingScrollPhysics(
    parent: RangeMaintainingScrollPhysics(),
  );

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      switch (getPlatform(context)) {
        TargetPlatform.iOS => _bounce,
        TargetPlatform.macOS => _bounceDesktop,
        TargetPlatform.android ||
        TargetPlatform.fuchsia ||
        TargetPlatform.linux ||
        TargetPlatform.windows => _clamp,
      };

  /// The scrollable alone: no stretch and no glow at an edge, on every
  /// platform. Material would stretch on Android.
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
