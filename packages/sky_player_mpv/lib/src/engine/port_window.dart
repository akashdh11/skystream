import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../window/mpv_window.dart';
import 'mpv_playback.dart';

/// mpv's window as the app has it: what it asks of the window takes a turn among
/// all else that it asks of the engine.
final class PortWindow implements EngineWindow {
  PortWindow(this._window, this._playback);

  final MpvWindow _window;
  final MpvPlayback _playback;

  @override
  Stream<EngineWindowEvent> get events => _window.events;

  @override
  bool get isVisible => _window.isVisible;

  @override
  bool get isFullscreen => _window.isFullscreen;

  @override
  bool get isMaximized => _window.isMaximized;

  @override
  bool get hasTitleBar => _window.hasTitleBar;

  @override
  Future<void> place({
    WindowFrame? frame,
    bool? fullscreen,
    bool? maximized,
    String? title,
  }) => _playback.inTurn(
    () => _window.place(
      frame: frame,
      fullscreen: fullscreen,
      maximized: maximized,
      title: title,
    ),
  );

  @override
  Future<void> show() => _playback.showWindow();

  @override
  Future<void> hide() => _playback.hide();

  @override
  Future<void> focus() => _playback.inTurn(_window.focus);

  @override
  Future<void> minimize() => _playback.inTurn(_window.minimize);

  @override
  Future<void> setMaximized(bool maximized) =>
      _playback.inTurn(() => _window.setMaximized(maximized));

  @override
  Future<void> setFullscreen(bool fullscreen) =>
      _playback.inTurn(() => _window.setFullscreen(fullscreen));

  @override
  Future<void> setStayOnTop(bool enabled) =>
      _playback.inTurn(() => _window.setStayOnTop(enabled));

  /// At once: it is about the button that is down now.
  @override
  Future<void> beginDrag() => _window.beginDrag();

  /// At once: it waits for nothing.
  @override
  Future<WindowFrame?> frame() => _window.frame();
}
