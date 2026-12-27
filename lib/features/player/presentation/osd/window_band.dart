import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineWindow;

import '../../../../common/desktop/window_strip.dart';

/// How the film's window stands. Its [strip] is what the player keeps clear at its
/// top for the window's own buttons: null where the system draws a title bar, and
/// in full screen. Whether it [isOnTop] of the others is null where nothing can
/// hold it there.
typedef WindowLooks = ({WindowStrip? strip, bool isMaximized, bool? isOnTop});

/// A window that has a title bar of the system's.
const WindowLooks framedWindow = (
  strip: null,
  isMaximized: false,
  isOnTop: null,
);

/// What the app does for the film's window, since the viewer sees one window and
/// not two.
abstract interface class WindowActions {
  /// Whether it stays above the others, or null where nothing can hold it there.
  ValueListenable<bool>? get staysOnTop;
  void toggleStayOnTop();
  void toggleFullscreen();

  /// The app ends, as from its own window.
  void closeApp();
}

/// The film's window as its title bar has it, where the system draws none.
final class WindowBand extends ChangeNotifier
    implements ValueListenable<WindowLooks> {
  /// [up] tells when the window comes up, which is when it is certain whether
  /// the system has given it a title bar.
  WindowBand(this._window, this._app, {required this._up}) {
    _events = _window?.events.listen((_) => _look());
    _news = Listenable.merge([_up, _app.staysOnTop])..addListener(_look);
  }

  final EngineWindow? _window;
  final WindowActions _app;
  final Listenable _up;
  late final Listenable _news;
  StreamSubscription<Object>? _events;

  @override
  WindowLooks get value => _value;
  late WindowLooks _value = _now;

  WindowLooks get _now {
    final window = _window;
    final isBare =
        window != null && !window.hasTitleBar && !window.isFullscreen;
    return (
      strip: isBare ? WindowStrip.here : null,
      isMaximized: window?.isMaximized ?? false,
      isOnTop: _app.staysOnTop?.value,
    );
  }

  void _look() {
    final now = _now;
    if (now == _value) return;
    _value = now;
    notifyListeners();
  }

  /// The system moves the window until the button is let go.
  void drag() => unawaited(_window?.beginDrag());

  void toggleMaximized() =>
      unawaited(_window?.setMaximized(!_window.isMaximized));

  void press(WindowButton button) => switch (button) {
    WindowButton.pin => _app.toggleStayOnTop(),
    WindowButton.fullScreen => _app.toggleFullscreen(),
    WindowButton.minimize => unawaited(_window?.minimize()),
    WindowButton.maximize => toggleMaximized(),
    WindowButton.close => _app.closeApp(),
  };

  @override
  void dispose() {
    _news.removeListener(_look);
    unawaited(_events?.cancel());
    super.dispose();
  }
}
