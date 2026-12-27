import 'package:meta/meta.dart';

import 'value_type.dart';

/// A window's outer rectangle, its title bar and borders included, in physical
/// pixels of the whole desktop.
@immutable
final class WindowFrame with ValueType {
  const WindowFrame({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final int x;
  final int y;
  final int width;
  final int height;

  @override
  List<Object?> get fields => [x, y, width, height];
}

@immutable
sealed class EngineWindowEvent with ValueType {
  const EngineWindowEvent();
}

/// The viewer asked to close the window. The app decides what happens.
final class WindowCloseRequested extends EngineWindowEvent {
  const WindowCloseRequested();

  @override
  List<Object?> get fields => const [];
}

/// [EngineWindow.isFullscreen] changed, whoever did it.
final class WindowFullscreenChanged extends EngineWindowEvent {
  const WindowFullscreenChanged(this.fullscreen);
  final bool fullscreen;

  @override
  List<Object?> get fields => [fullscreen];
}

/// [EngineWindow.isMaximized] changed, whoever did it.
final class WindowMaximizedChanged extends EngineWindowEvent {
  const WindowMaximizedChanged(this.maximized);
  final bool maximized;

  @override
  List<Object?> get fields => [maximized];
}

/// The window stopped existing without being asked to, for example because
/// the engine crashed. What was open has failed with it, as `Failed` tells.
final class WindowLost extends EngineWindowEvent {
  const WindowLost();

  @override
  List<Object?> get fields => const [];
}

/// The window of an engine that shows video in a window of its own.
///
/// It comes up with the first picture of what `PlayerEngine.open` opened, or
/// with its sound when there is no picture, right before the snapshot that says
/// `ready`. From then on it stays, through every `open` and `stop`, until
/// [hide] or the end of the engine.
///
/// While it is hidden it keeps what [place], [setFullscreen], [setMaximized] and
/// [setStayOnTop] say, for when it comes up. After [hide] or [WindowLost] it
/// comes up as it was, but never minimized. Where the system doesn't say where a
/// window is, as on Linux, that is the place it was given last.
abstract interface class EngineWindow {
  /// Says where the window is, whether it fills the screen, and its title. Null
  /// leaves a thing as it is. Before the first call it is where the system puts
  /// it, neither fullscreen nor maximized.
  ///
  /// [frame] also says what a fullscreen or maximized window goes back to, and
  /// which screen it fills when it comes up. One that is up stays on its screen.
  Future<void> place({
    WindowFrame? frame,
    bool? fullscreen,
    bool? maximized,
    String? title,
  });

  /// Brings the window up now, without waiting for a picture. Ends when it is up
  /// or can't come up: [isVisible] says which. A minimized one stays minimized.
  Future<void> show();

  /// Hides the window and stops what is open, as `PlayerEngine.stop` does, also
  /// when no window was up. To go on, `open` it again at its place.
  ///
  /// This can take seconds: the app's own window shouldn't wait for it.
  Future<void> hide();

  /// Brings the window to the front, a minimized one too, and gives it the
  /// keyboard, where the system lets a program do that. Wayland doesn't. A
  /// hidden window stays hidden.
  Future<void> focus();

  /// [focus] brings it back, where it can. A hidden window can't be minimized.
  Future<void> minimize();
  Future<void> setMaximized(bool maximized);
  Future<void> setFullscreen(bool fullscreen);

  /// Keeps the window above the others.
  Future<void> setStayOnTop(bool enabled);

  /// Lets the pointer move the window until its button is let go. Call it
  /// while the button is down, for a title bar the app draws itself.
  Future<void> beginDrag();

  /// Whether the window is up. A minimized one is.
  bool get isVisible;
  bool get isFullscreen;

  /// It can be true together with [isFullscreen]: once the window leaves
  /// fullscreen, it is maximized.
  bool get isMaximized;

  /// Whether the system draws a title bar. Where it doesn't, the app draws the
  /// buttons to minimize, maximize and close. Certain once the window is up.
  bool get hasTitleBar;

  /// Where the window is, or goes back to while it fills the screen, just as
  /// [place] takes it. Null while it is hidden or minimized, and when the system
  /// does not say, as on Linux.
  Future<WindowFrame?> frame();
  Stream<EngineWindowEvent> get events;
}
