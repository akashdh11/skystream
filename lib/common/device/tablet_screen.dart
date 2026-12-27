import 'dart:ui' show PlatformDispatcher, Size;

/// Whether a handset is a tablet: its screen is 600 dp or more on the shorter
/// side. An iPad is one by its [iosModel], which is "iPad" on every one.
///
/// The screen counts and not the window: an app that was started in a narrow
/// one, or in half of the screen, is on a tablet all the same. The window stands
/// in only until the system has told the screen.
///
/// Whoever asks once keeps the answer: a foldable stays what it was then.
bool isTabletScreen({String? iosModel, PlatformDispatcher? dispatcher}) {
  if (iosModel != null && iosModel.startsWith('iPad')) return true;
  final system = dispatcher ?? PlatformDispatcher.instance;
  final screen = system.displays.firstOrNull;
  // Before the first frame there may be no view yet either.
  final view = system.implicitView ?? system.views.firstOrNull;
  final size = _inDp(screen?.size, screen?.devicePixelRatio);
  return (size.isEmpty
              ? _inDp(view?.physicalSize, view?.devicePixelRatio)
              : size)
          .shortestSide >=
      600;
}

/// Nothing for a screen or a window that reports a pixel ratio of zero.
Size _inDp(Size? pixels, double? ratio) =>
    pixels == null || ratio == null || ratio == 0 ? Size.zero : pixels / ratio;
