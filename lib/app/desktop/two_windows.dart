import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/player.dart' show FilmWindowKeeper;

/// Whose windows they are. Each tells something else of them.
enum WindowSystem { windows, x11, wayland }

/// How a window stands. The frame is where it is, or goes back to while it fills
/// the screen, and null when nobody knows.
typedef WindowStand = ({WindowFrame? frame, bool fullscreen, bool maximized});

/// The app's own window. [AppWindow] is what [TwoWindows] needs of it, so that
/// its tests need no screen.
abstract interface class AppWindow {
  Future<WindowStand> stand();

  /// Whether it stays above the others.
  Future<bool> staysOnTop();

  /// The same, told as it changes, or null where nothing can hold it there.
  ValueListenable<bool>? get onTop;
  Future<void> toggleOnTop();

  /// How many pixels of its frame make a logical one.
  double get scale;
  Future<void> hide();

  /// Brings it to the front, standing like that. Without a frame it stays where
  /// it was. It shows also when it can't be made to stand like that.
  Future<void> show(WindowStand stand);

  /// Asks the app to end, and answers whether it does.
  Future<bool> close();
}

/// Lets the viewer see one window where there are two: the player's, which the
/// engine makes, comes up where the app's is, and the app's hides behind it. It
/// is back as soon as the player's is gone: after [leave], and also when that
/// has crashed.
///
/// [begin] goes before every `PlayerEngine.open`, [leave] ends it, for good or
/// for a question to the viewer. [closeApp] ends both, and the app.
///
/// Taken over from `packages/sky_player_mpv/example/lib/two_windows.dart`, where
/// it was tried on Windows, Wayland and X11. What differs is marked "Not in the
/// example".
final class TwoWindows implements FilmWindowKeeper {
  TwoWindows(
    this._app,
    this._engine, {
    required this.system,
    required this.onError,
    this.every = const Duration(seconds: 2),
    this.growsFor = const Duration(milliseconds: 300),
  });

  final AppWindow _app;
  final PlayerEngine _engine;
  final WindowSystem system;

  /// Hears of a change of the app's window that failed. It is tried again.
  final void Function(Object error) onError;

  /// How often it looks for a player's window that has gone without a word.
  final Duration every;

  /// How long the app stays behind the player's window on Windows, which has a
  /// new window grow into its place: the desktop would show around it. Not in
  /// the example.
  final Duration growsFor;

  EngineWindow get _player => _engine.window!;

  /// How the app's window stood last, before it was hidden.
  WindowStand? _before;

  /// Where the player was put. Null when it may have gone elsewhere since.
  WindowStand? _placed;

  /// Whether the viewer had the film in full screen, and not the app, as the
  /// player's window went. It gets that back when it comes up again: after a
  /// question, a crash or another source. Not in the example.
  bool _filmHadFullscreen = false;

  /// Whether the player's window takes the place of the app's when it is up.
  bool get takesPlace => _takesPlace;
  bool _takesPlace = false;

  /// Can be listened to, which is not so in the example.
  @override
  ValueListenable<bool> get isAppAway => _isAppAway;
  final _isAppAway = ValueNotifier<bool>(false);

  /// Counts the calls of [begin] and [leave]: the last one holds.
  int _turn = 0;
  Timer? _watch;
  List<StreamSubscription<Object>> _heard = const [];
  Future<void> _leaving = Future.value();

  /// Tells the player where the app is, and watches its window from now on. The
  /// app stays until that comes up, which is with the picture. For another film
  /// in a player that is up already, only the title changes.
  ///
  /// False when [leave] was called meanwhile: open nothing then.
  ///
  /// It never throws: a film without its place is better than none. Not so in
  /// the example.
  @override
  Future<bool> begin({String? title}) async {
    final turn = ++_turn;
    // The window from before would count as the new one.
    await _leaving;
    if (title != null) await _try(() => _player.place(title: title));
    if (turn != _turn) return false;
    if (_takesPlace) {
      await settle();
      return turn == _turn;
    }
    _placed = null;
    await _try(_placePlayer);
    await _try(() async => _player.setStayOnTop(await _app.staysOnTop()));
    if (turn != _turn) return false;
    _takesPlace = true;
    _stopWatching();
    // It comes up right before the snapshot that says `ready`.
    _heard = [
      _engine.snapshots.listen((_) => unawaited(settle())),
      _player.events.listen((_) => unawaited(settle())),
    ];
    _watch = Timer.periodic(every, (_) => unawaited(settle()));
    await settle();
    // Another [show] or a [leave] may have come meanwhile.
    return turn == _turn;
  }

  @override
  ValueListenable<bool>? get staysOnTop => _app.onTop;

  @override
  Future<void> toggleStayOnTop() => _try(_app.toggleOnTop);

  /// Whether the app is ending. Its window stays away then. Not in the example.
  bool _isClosing = false;

  @override
  Future<bool> closeApp() async {
    if (_isClosing) return true;
    _isClosing = true;
    unawaited(leave());
    var closes = false;
    await _try(() async => closes = await _app.close());
    if (closes) return true;
    _isClosing = false;
    await settle();
    return false;
  }

  Future<void> _try(Future<void> Function() change) async {
    try {
      await change();
    } on Object catch (error) {
      onError(error);
    }
  }

  /// Puts the player where the app is, unless it is there already.
  Future<void> _placePlayer() async {
    final app = _before = await _app.stand();
    final stand = (
      frame: app.frame,
      fullscreen: app.fullscreen || _filmHadFullscreen,
      maximized: app.maximized,
    );
    if (stand == _placed) return;
    await _player.place(
      frame: stand.frame,
      fullscreen: stand.fullscreen,
      maximized: stand.maximized,
    );
    _placed = stand;
  }

  /// Brings the app back, and only then hides the player's window: when the
  /// window in front goes, Windows brings any other to the front, maybe that of
  /// another program.
  ///
  /// It ends when the player's window is gone. That can take seconds, and nobody
  /// has to wait for it. The app is back when [settle] ends.
  @override
  Future<void> leave() {
    _turn++;
    _takesPlace = false;
    return _leaving = _leave();
  }

  Future<void> _leave() async {
    await settle();
    // Not in the example: without the second try there would be no window at all
    // until the watch looks again.
    if (_isAppAway.value) await settle();
    await _try(_player.hide);
  }

  Future<void>? _following;

  /// Hides the app's window or brings it back, whichever is due, and ends when
  /// that is done.
  @override
  Future<void> settle() => _following ??= _change();

  Future<void> _change() async {
    // So that [_following] is set by the time this ends.
    await null;
    var hasGrown = system != WindowSystem.windows;
    try {
      // While one change is made, the next can become due.
      while (!_isClosing &&
          (_takesPlace && _player.isVisible) != _isAppAway.value) {
        if (_isAppAway.value) {
          await _bringBack();
          _isAppAway.value = false;
          _placed = null;
        } else {
          // The viewer can move the app while the film opens, up to now.
          await _placePlayer();
          // Not in the example: left or lost meanwhile, it needn't go at all.
          if (!_takesPlace || !_player.isVisible) continue;
          if (!hasGrown) {
            await Future<void>.delayed(growsFor);
            hasGrown = true;
            continue;
          }
          // Also if that fails: nobody knows then whether it is still there, and
          // to show it once too often does no harm.
          _isAppAway.value = true;
          await _app.hide();
        }
      }
      if (!_takesPlace) {
        _stopWatching();
      } else if (!_isAppAway.value) {
        await _placePlayer();
      }
    } on Object catch (error) {
      // The watch tries it again.
      onError(error);
    } finally {
      _following = null;
    }
  }

  Future<void> _bringBack() async {
    final before = _before!;
    final maximized = _player.isMaximized;
    final fullscreen = _player.isFullscreen;
    final fillsScreen = maximized || fullscreen;
    _filmHadFullscreen = fullscreen && !before.fullscreen;
    WindowFrame? frame;
    try {
      // mpv can hang, and the app comes back all the same.
      frame = await _player.frame().timeout(const Duration(seconds: 1));
    } on Object {
      frame = null;
    }
    await _app.show((
      frame: frame ?? (fillsScreen ? null : _sizedLikePlayer(before.frame)),
      maximized: maximized,
      // Full screen chosen for the film ends with it, and whoever has left it in
      // the player wanted to leave it.
      fullscreen: before.fullscreen && fullscreen,
    ));
  }

  /// Linux says how large the player is but not where. Its scale is the true one
  /// on Wayland, where the app counts in whole ones; X11 has one for both.
  WindowFrame? _sizedLikePlayer(WindowFrame? frame) {
    final osd = _engine.osd;
    if (frame == null || osd == null || osd.size.value.isEmpty) return null;
    final size = switch (system) {
      // It says where the player is, unless that has crashed.
      WindowSystem.windows => null,
      WindowSystem.x11 => osd.size.value,
      WindowSystem.wayland => osd.size.value * (_app.scale / osd.scale.value),
    };
    if (size == null) return null;
    return WindowFrame(
      x: frame.x,
      y: frame.y,
      width: size.width.round(),
      height: size.height.round(),
    );
  }

  void _stopWatching() {
    _watch?.cancel();
    for (final it in _heard) {
      unawaited(it.cancel());
    }
    _heard = const [];
  }
}
