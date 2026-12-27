import 'dart:async' show Completer, TimeoutException, unawaited;

import 'package:flutter/foundation.dart'
    show
        ChangeNotifier,
        TargetPlatform,
        ValueListenable,
        ValueNotifier,
        defaultTargetPlatform;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:window_manager/window_manager.dart'
    show WindowListener, windowManager;

/// The app's window, for whoever moves it into full screen or out of it: the
/// player's own button and keys, the title bar's button and F11, Full screen mode,
/// and the way back from a film's window. One for the whole app, since what one of
/// them asks for has to wait for the other's.
final fullScreenWindow = FullScreenWindow();

/// The window as it goes into full screen and out of it: one change after the
/// other, and always to the last one asked for.
///
/// A change that comes while the window still moves waits, and one that is taken
/// back meanwhile is never asked for. macOS needs that: `toggleFullScreen` only
/// starts an animation, and AppKit can't take a second one while the first runs.
/// So there the window counts as moving until it says that it is through, unless
/// it stands there already, of which it says nothing. No change holds the next
/// one for longer than [_moveLimit]. An animation that takes longer is still
/// running then and the next change is lost on it, so that one is asked for again
/// as the animation ends.
///
/// It tells its listeners of each change that is through. The window itself
/// doesn't always: `window_manager` 0.5.2 reports full screen on Windows only for
/// a window that is maximised, and from any other neither the way in nor the way
/// out.
class FullScreenWindow extends ChangeNotifier with WindowListener {
  static const Duration _moveLimit = Duration(seconds: 2);

  late bool _wanted;
  bool _moving = false;

  /// The last change begun on macOS, for the window to say it is through.
  ({bool fullScreen, Completer<void> through})? _change;

  /// Whether a change was given up on macOS that may still be running.
  bool _oneRunsOn = false;

  final _ahead = ValueNotifier<bool?>(null);

  /// Where macOS is taking the window: true for full screen. Null once it is
  /// there, and always null where a window is there as soon as it is asked.
  ///
  /// The window itself says where it is only as its animation ends. Who asks in
  /// that second for the way back would not know that there is one.
  ValueListenable<bool?> get ahead => _ahead;

  /// Whether the window is in full screen, or on its way there. It throws what
  /// the window manager throws.
  Future<bool> stands() async =>
      _moving ? _wanted : await windowManager.isFullScreen();

  /// Puts the window into full screen, or out of it. It never fails: a window
  /// manager that refuses is logged by the type of its error.
  Future<void> put({required bool fullScreen}) async {
    _wanted = fullScreen;
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      _ahead.value = fullScreen;
    }
    if (_moving) return; // the run under way looks again when it is through
    _moving = true;
    windowManager.addListener(this);
    bool asked;
    do {
      asked = _wanted;
      await _move(asked);
    } while (_wanted != asked);
    windowManager.removeListener(this);
    _moving = false;
    _ahead.value = null;
    notifyListeners();
  }

  Future<void> _move(bool fullScreen) async {
    try {
      await (defaultTargetPlatform == TargetPlatform.macOS
              ? _animate(fullScreen)
              : windowManager.setFullScreen(fullScreen))
          .timeout(_moveLimit);
    } on Object catch (error) {
      if (error is TimeoutException) _oneRunsOn = true;
      _log(error);
    }
  }

  void _log(Object error) => talker.warning(
    'Full screen: the window did not follow (${error.runtimeType})',
  );

  /// macOS: [_move], until the animation is through.
  Future<void> _animate(bool fullScreen) async {
    final change = _change = (
      fullScreen: fullScreen,
      through: Completer<void>(),
    );
    if (await windowManager.isFullScreen() == fullScreen) return;
    if (_change != change) return; // given up meanwhile, for a later one
    await windowManager.setFullScreen(fullScreen);
    await change.through.future;
  }

  @override
  void onWindowEnterFullScreen() => _isThrough(fullScreen: true);

  @override
  void onWindowLeaveFullScreen() => _isThrough(fullScreen: false);

  /// The word may come late, from a change that was given up. The one that waits
  /// now came while that still ran, and is asked for again, unless it has been
  /// taken back since. A person's own doing says the same word, and is left alone.
  void _isThrough({required bool fullScreen}) {
    final change = _change;
    if (change == null || change.through.isCompleted) return;
    if (change.fullScreen == fullScreen ||
        (_oneRunsOn && _wanted == fullScreen)) {
      change.through.complete();
    } else if (_oneRunsOn) {
      unawaited(
        windowManager.setFullScreen(change.fullScreen).catchError(_log),
      );
    }
    _oneRunsOn = false;
  }
}
