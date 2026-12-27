import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show TargetPlatform, visibleForTesting;

/// Whether [platform] is one of the three desktops: Windows, Linux and macOS.
///
/// The shell treats them alike where a keyboard and a mouse are the person's
/// hands: F11 toggles full screen on all three (`DesktopTitleBar`), and the
/// mouse's back button goes back on all three (`BackShortcuts`). Android, iOS
/// and Fuchsia are not desktops. A new platform is a compile error here, for
/// someone to place.
///
/// It reads no platform of its own. A caller passes `defaultTargetPlatform` at
/// the moment it needs the answer, so that the platform a test sets applies (1E
/// Ruling 50).
bool isDesktopPlatform(TargetPlatform platform) => switch (platform) {
  TargetPlatform.windows ||
  TargetPlatform.linux ||
  TargetPlatform.macOS => true,
  TargetPlatform.android ||
  TargetPlatform.iOS ||
  TargetPlatform.fuchsia => false,
};

/// Whether the app draws the fine line round its window itself on [platform]: on
/// Linux, where the window has none, and on Windows before 11, which gives such a
/// window none either. Windows 11 draws it.
bool drawsWindowEdge(TargetPlatform platform) => switch (platform) {
  TargetPlatform.linux => true,
  TargetPlatform.windows => windowsBuild < _windows11,
  _ => false,
};

/// The first build of Windows 11.
const int _windows11 = 22000;

/// The build of Windows that the app runs on, read once, unless a test sets
/// [debugWindowsBuild]. Where it can't be read it is that of Windows 11.
int get windowsBuild => debugWindowsBuild ?? _windowsBuild;

/// What [windowsBuild] reads in a test, or null for the system's. A test that sets
/// it puts it back.
@visibleForTesting
int? debugWindowsBuild;

final int _windowsBuild = Platform.isWindows
    ? windowsBuildIn(Platform.operatingSystemVersion)
    : _windows11;

/// The build that [version] names, as Dart writes the version of Windows:
/// `"Windows 10 Pro" 10.0 (Build 19045)`.
@visibleForTesting
int windowsBuildIn(String version) =>
    int.tryParse(RegExp(r'Build (\d+)').firstMatch(version)?.group(1) ?? '') ??
    _windows11;

/// Whether the desktop lets the app keep its window above the others (Stay on
/// Top) on [platform]: Windows and macOS do, and so does Linux under X11, but
/// not Linux in a Wayland session ([waylandSession]).
///
/// Wayland lets no client keep its window above others, so on GNOME's Wayland
/// session, Ubuntu's default, a pin would save the setting and change nothing,
/// and after a restart it would be drawn off while the setting is on (plan 1G's
/// final wave, W3's D4). There the title bar shows no pin, and start-up does
/// not put the window to the saved setting, which is kept for an X11 session.
bool staysOnTopWorks(TargetPlatform platform) =>
    platform != TargetPlatform.linux || !waylandSession;

/// Whether the app runs in a Wayland session, read once from the process's
/// environment ([isWaylandEnvironment]), unless a test sets
/// [debugWaylandSession].
bool get waylandSession => debugWaylandSession ?? _waylandSession;

/// What [waylandSession] reads in a test, or null for the environment. A test
/// that sets it puts it back.
@visibleForTesting
bool? debugWaylandSession;

final bool _waylandSession = isWaylandEnvironment(Platform.environment);

/// Whether [environment] makes a Wayland session, as GTK 3 picks its backend:
/// `WAYLAND_DISPLAY` is set, and `GDK_BACKEND`, a list that GTK tries in order,
/// does not put `x11` first. The Linux runner leaves the choice to GTK: it
/// allows every backend.
@visibleForTesting
bool isWaylandEnvironment(Map<String, String> environment) {
  final display = environment['WAYLAND_DISPLAY'];
  if (display == null || display.isEmpty) return false;
  final backends = [
    for (final backend in (environment['GDK_BACKEND'] ?? '').split(','))
      if (backend.trim().isNotEmpty) backend.trim(),
  ];
  return backends.isEmpty || backends.first != 'x11';
}
