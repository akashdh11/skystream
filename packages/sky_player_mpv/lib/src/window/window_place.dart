import 'dart:math';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../ffi/win32_window.dart';

/// A place for mpv's window on Windows: what mpv is told, and where the window
/// then has to be, its invisible borders included.
typedef WindowPlace = ({int screen, String geometry, WindowFrame outer});

/// What Windows puts around the content of mpv's window.
///
/// Windows makes three sides of a frame invisible, all but a thin line, and lets
/// the viewer take hold of them there. The app's window has such borders on
/// Windows 10 and 11.
enum WindowsBorder {
  /// The system's title bar, and the invisible borders.
  full,

  /// No title bar but one line at the top, and the invisible borders: mpv's
  /// `title-bar=no` on Windows 11.
  thin,

  /// Nothing at all: the same on Windows 10.
  none;

  /// The one mpv's window has.
  static WindowsBorder of({
    required bool hasTitleBar,
    required bool isWindows11,
  }) => hasTitleBar
      ? full
      : isWindows11
      ? thin
      : none;
}

/// The monitor that shows most of [frame], as an index of [monitors]. Null when
/// none shows any of it.
int? monitorOf(WindowFrame frame, List<Win32Monitor> monitors) {
  int? best;
  var most = 0;
  for (final (index, monitor) in monitors.indexed) {
    final shown = _overlap(frame, monitor.area);
    if (shown > most) {
      best = index;
      most = shown;
    }
  }
  return best;
}

/// What to tell mpv, so that its window covers [frame], a window of the app's.
/// Null when no monitor shows that: Windows keeps a minimised window far off the
/// desktop, and small.
///
/// mpv counts a place from the monitor's work area, and there from the visible
/// edge of the window. A size it takes for the content alone: w32_common.c,
/// `window_resize`.
///
/// A window that [fillsScreen], maximised or in full screen, may have no other
/// frame than that. It would go back to a window as big as the screen, so then
/// it gets [middleOf] it.
WindowPlace? placeOnWindows(
  WindowFrame frame, {
  required List<Win32Monitor> monitors,
  required WindowsBorder border,
  required bool fillsScreen,
}) {
  final screen = monitorOf(frame, monitors);
  if (screen == null) return null;
  final Win32Monitor(:workArea, :borders, :line) = monitors[screen];
  final normal = fillsScreen && _covers(frame, workArea)
      ? middleOf(workArea)
      : frame;
  final unseen = _unseen(monitors[screen]);
  final outer = border == WindowsBorder.none ? _shrink(normal, unseen) : normal;
  final content = _shrink(outer, switch (border) {
    WindowsBorder.full => borders,
    WindowsBorder.thin => (
      left: borders.left,
      top: line,
      right: borders.right,
      bottom: borders.bottom,
    ),
    WindowsBorder.none => (left: 0, top: 0, right: 0, bottom: 0),
  });
  final x =
      outer.x - workArea.x + (border == WindowsBorder.none ? 0 : unseen.left);
  final y = outer.y - workArea.y;
  return (
    screen: screen,
    geometry: '${content.width}x${content.height}+$x+$y',
    outer: outer,
  );
}

/// The way back: the frame for a window of the app's that covers mpv's, which
/// is at [outer].
WindowFrame frameOnWindows(
  WindowFrame outer, {
  required List<Win32Monitor> monitors,
  required WindowsBorder border,
}) {
  if (border != WindowsBorder.none) return outer;
  final screen = monitorOf(outer, monitors);
  if (screen == null) return outer;
  final (:left, :top, :right, :bottom) = _unseen(monitors[screen]);
  return _shrink(outer, (
    left: -left,
    top: -top,
    right: -right,
    bottom: -bottom,
  ));
}

/// mpv's geometry for [frame] on X11. The window manager puts its title bar
/// around that place, not around the content.
///
/// A window that [isUp] gets the size only, and stays where it is. mpv would
/// count its place from the corner of the monitor it is on, and nobody here can
/// say which one that is: x11_common.c, `vo_x11_update_screeninfo`.
String placeOnX11(WindowFrame frame, {required bool isUp}) {
  final size = '${frame.width}x${frame.height}';
  return isUp ? size : '$size+${frame.x}+${frame.y}';
}

/// mpv's geometry for [frame] on Wayland, where a program can't say where its
/// window goes.
///
/// mpv counts the pixels of the screen, whose true scale is [scale]. The app
/// knows whole scales only and goes by the next one up: at 125 % its frame counts
/// 1.6 times too many.
String sizeOnWayland(WindowFrame frame, double scale) {
  final part = scale / scale.ceil();
  return '${(frame.width * part).round()}x${(frame.height * part).round()}';
}

/// The way back on Linux, where mpv says how big its window is but not where it
/// is: [frame] in that size. [scale] is that of [sizeOnWayland], and 1 on X11.
WindowFrame frameOnLinux(
  WindowFrame frame, {
  required int width,
  required int height,
  required double scale,
}) {
  final part = scale / scale.ceil();
  return WindowFrame(
    x: frame.x,
    y: frame.y,
    width: (width / part).round(),
    height: (height / part).round(),
  );
}

/// Two thirds of [screen], in its middle: a place for a window that so far has
/// only been as big as the screen.
WindowFrame middleOf(WindowFrame screen) => WindowFrame(
  x: screen.x + screen.width ~/ 6,
  y: screen.y + screen.height ~/ 6,
  width: screen.width * 2 ~/ 3,
  height: screen.height * 2 ~/ 3,
);

/// What is invisible of the frame that Windows draws on [monitor].
WindowEdges _unseen(Win32Monitor monitor) {
  final Win32Monitor(:borders, :line) = monitor;
  return (
    left: borders.left - line,
    top: 0,
    right: borders.right - line,
    bottom: borders.bottom - line,
  );
}

WindowFrame _shrink(WindowFrame frame, WindowEdges by) => WindowFrame(
  x: frame.x + by.left,
  y: frame.y + by.top,
  width: frame.width - by.left - by.right,
  height: frame.height - by.top - by.bottom,
);

bool _covers(WindowFrame frame, WindowFrame area) =>
    _overlap(frame, area) == area.width * area.height;

/// How many pixels two rectangles share.
int _overlap(WindowFrame a, WindowFrame b) {
  final left = max(a.x, b.x);
  final right = min(a.x + a.width, b.x + b.width);
  final top = max(a.y, b.y);
  final bottom = min(a.y + a.height, b.y + b.height);
  return right > left && bottom > top ? (right - left) * (bottom - top) : 0;
}
