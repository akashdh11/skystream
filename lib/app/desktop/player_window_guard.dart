import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueListenable,
        ValueNotifier,
        defaultTargetPlatform,
        visibleForTesting;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/app/desktop/app_binding.dart'
    show AppBehindFilmBinding;
import 'package:skystream/app/desktop/desktop_window.dart'
    show requestCancelableExit, windowInFrontOfApp;
import 'package:skystream/app/desktop/flutter_window.dart';
import 'package:skystream/app/desktop/two_windows.dart';
import 'package:skystream/app/desktop/window_state.dart'
    show alwaysOnTopProvider;
import 'package:skystream/app/shell/desktop_platform.dart'
    show staysOnTopWorks, waylandSession;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/player.dart'
    show FilmWindow, filmWindowProvider;
import 'package:window_manager/window_manager.dart' show windowManager;

part 'player_window_guard.g.dart';

/// The guard of the app's window, for as long as the app runs. The app's root
/// listens to it. Null but on Windows and Linux: nowhere else does an engine
/// have a window of its own. And null while [filmWindowProvider] is off.
@Riverpod(keepAlive: true)
PlayerWindowGuard? playerWindowGuard(Ref ref) {
  final system = switch (defaultTargetPlatform) {
    TargetPlatform.windows => WindowSystem.windows,
    TargetPlatform.linux =>
      waylandSession ? WindowSystem.wayland : WindowSystem.x11,
    _ => null,
  };
  final films = ref.watch(filmWindowProvider);
  if (system == null || films == null) return null;
  final guard = PlayerWindowGuard(
    films,
    system: system,
    // Asked for when a film opens, and not here: this comes before the first
    // frame, and the saved settings are read after it.
    followStayOnTop: (changed) =>
        ref.listen(alwaysOnTopProvider, (_, pinned) => changed(pinned)),
    toggleStayOnTop: () => ref.read(alwaysOnTopProvider.notifier).toggle(),
  );
  ref.onDispose(guard.dispose);
  return guard;
}

/// Makes the app's window and the player's behave like one, where the engine
/// shows the film in a window of its own (Windows and Linux; NP-00 §2.5).
///
/// When which of them shows is [TwoWindows]' work, and how the app's stands
/// [FlutterWindow]'s. This hands every open player its [TwoWindows], and does
/// what else belongs to a hidden window of the app's:
/// - the app counts as in front all the while ([AppBehindFilmBinding]);
/// - a second start of the app brings the player's window forward
///   ([windowInFrontOfApp]);
/// - Stay on Top is one setting for both windows.
///
/// **Until such a player opens it only follows the app's window:** how that
/// stood before it filled the screen is known to nobody else. It asks the window
/// manager when the window has changed, and never by itself.
class PlayerWindowGuard implements AppWindow {
  PlayerWindowGuard(
    this._films, {
    required WindowSystem system,
    required ProviderSubscription<bool> Function(void Function(bool) changed)
    followStayOnTop,
    required this._toggleStayOnTop,
    @visibleForTesting
    Future<AppExitResponse> Function() requestExit = requestCancelableExit,
  }) : _system = system,
       _requestExit = requestExit,
       _followStayOnTop = followStayOnTop,
       _window = FlutterWindow() {
    _films.addListener(_filmChanged);
    _filmChanged();
  }

  final ValueListenable<FilmWindow?> _films;
  final WindowSystem _system;
  final ProviderSubscription<bool> Function(void Function(bool changed))
  _followStayOnTop;
  final Future<void> Function() _toggleStayOnTop;
  final Future<AppExitResponse> Function() _requestExit;

  final FlutterWindow _window;

  /// From the first such player on, and for as long as the app runs.
  ProviderSubscription<bool>? _onTop;
  final _pinned = ValueNotifier(false);

  void dispose() {
    _films.removeListener(_filmChanged);
    _onTop?.close();
    _pinned.dispose();
    _window.dispose();
  }

  void _filmChanged() {
    final film = _films.value;
    // One that has gone has called [FilmWindow.leave], and its keeper goes on
    // until the app's window is back.
    if (film == null) return;
    final onTop = _onTop ??= _followStayOnTop(_stayOnTopChanged);
    _pinned.value = onTop.read();
    film.keeper ??= TwoWindows(
      this,
      film.engine,
      system: _system,
      onError: (error) => _log('a window did not follow', error),
    );
  }

  /// Whoever changed it has told the app's window and saved it
  /// (`AlwaysOnTop.toggle`). The player's hears of it here.
  void _stayOnTopChanged(bool pinned) {
    _pinned.value = pinned;
    if (_films.value case final film? when staysOnTopWorks(_platform)) {
      unawaited(_try(() => film.window.setStayOnTop(pinned)));
    }
  }

  static TargetPlatform get _platform => defaultTargetPlatform;

  /// A second start of the app asks for the window that is in front.
  Future<bool> _focusFilm() async {
    final film = _films.value;
    if (film == null || !film.isInFront) return false;
    return _try(film.window.focus);
  }

  AppBehindFilmBinding? get _binding => switch (WidgetsBinding.instance) {
    final AppBehindFilmBinding binding => binding,
    _ => null, // A test's.
  };

  /// Makes [call] and says whether it went well.
  static Future<bool> _try(Future<void> Function() call) async {
    try {
      await call();
      return true;
    } on Object catch (error) {
      _log('a window did not follow', error);
      return false;
    }
  }

  static void _log(String what, Object error) =>
      talker.warning('Player window: $what (${error.runtimeType})');

  // The app's window, as [TwoWindows] asks for it.

  @override
  Future<WindowStand> stand() => _window.stand();

  @override
  Future<bool> staysOnTop() async =>
      staysOnTopWorks(_platform) && _onTop!.read();

  @override
  ValueListenable<bool>? get onTop =>
      staysOnTopWorks(_platform) ? _pinned : null;

  @override
  Future<void> toggleOnTop() => _toggleStayOnTop();

  @override
  Future<bool> close() async => await _requestExit() == AppExitResponse.exit;

  @override
  double get scale => _window.scale;

  @override
  Future<void> hide() {
    // First: the system says at once that the app is out of sight.
    _binding?.isBehindFilm = true;
    windowInFrontOfApp = _focusFilm;
    return _window.hide();
  }

  @override
  Future<void> show(WindowStand stand) async {
    await _window.show(stand);
    _binding?.isBehindFilm = false;
    windowInFrontOfApp = null;
    // The viewer can have changed it while the film was in front.
    if (staysOnTopWorks(_platform)) {
      await _try(() async => windowManager.setAlwaysOnTop(await staysOnTop()));
    }
  }
}
