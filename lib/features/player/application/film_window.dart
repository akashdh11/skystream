/// The window in which the open player's engine shows its film, where it has one
/// of its own: on Windows and Linux.
library;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineWindow, PlayerEngine;

/// Who minds the app's own window beside the film's, so that the viewer sees one
/// of the two. The player knows nothing of the app's: `lib/app/desktop` does.
abstract interface class FilmWindowKeeper {
  /// Goes before every open: the film's window learns where to come up, and
  /// takes the place of the app's when it does. False when [leave] was called
  /// meanwhile: open nothing then. It never throws.
  Future<bool> begin({String? title});

  /// The app's window comes back, and then the film's goes, and what is open
  /// stops with it. It ends when that one is gone, which can take seconds. It
  /// never throws.
  Future<void> leave();

  /// Ends when the window that is due is in front, or couldn't be brought there:
  /// after [leave], the app's.
  Future<void> settle();

  /// Whether the app's window is hidden behind the film's: from right before it
  /// goes until it is back.
  ValueListenable<bool> get isAppAway;

  /// Whether both windows stay above all others, or null where nothing can hold
  /// them there.
  ValueListenable<bool>? get staysOnTop;
  Future<void> toggleStayOnTop();

  /// The viewer closes the window that they see, and the app with it. The film's
  /// goes at once, as after [leave], and the app's doesn't come back. The app is
  /// asked to end as by its own window. False when it doesn't: then its window is
  /// back. It never throws.
  Future<bool> closeApp();
}

/// What an open player says of its engine's window, for whoever minds the app's
/// beside it. They make themselves its [keeper] as they hear of it.
final class FilmWindow {
  FilmWindow(this.engine);

  final PlayerEngine engine;

  /// Without one the film's window comes and goes, and nobody touches the app's.
  FilmWindowKeeper? keeper;

  EngineWindow get window => engine.window!;

  /// Whether the film is what the viewer has in front of them.
  bool get isInFront => _mayShow && window.isVisible;

  /// Between [begin] and [leave]. A window on its way out can still say that it
  /// is up.
  bool _mayShow = false;
  Future<void>? _going;

  /// [FilmWindowKeeper.begin].
  Future<bool> begin({String? title}) async {
    _mayShow = true;
    if (keeper case final keeper?) return keeper.begin(title: title);
    // What opened sooner would go with the window.
    await _going;
    return _mayShow;
  }

  /// [FilmWindowKeeper.leave]: the viewer is needed in the app's window, or has
  /// left the player.
  Future<void> leave() {
    _mayShow = false;
    return _going = keeper?.leave() ?? window.hide();
  }

  /// [FilmWindowKeeper.settle].
  Future<void> settle() => keeper?.settle() ?? Future.value();
}

/// The [FilmWindow] of the player that is open. Null without one, and with an
/// engine that has no window of its own.
///
/// A value to listen to and not a state of the provider's: the player comes and
/// goes in the middle of a build, when no provider may change.
///
/// The provider itself answers null where the app's window is to stay in sight
/// beside the film's, as for tests that look at the app's: then nobody minds
/// either of them, and the player does as with an engine that has no window.
final filmWindowProvider = Provider<ValueNotifier<FilmWindow?>?>((ref) {
  final film = ValueNotifier<FilmWindow?>(null);
  ref.onDispose(film.dispose);
  return film;
});
