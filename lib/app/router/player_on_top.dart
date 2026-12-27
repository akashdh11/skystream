import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/app/router/app_router.dart';
import 'package:skystream/app/router/routes.dart' show kPlayerPath;

part 'player_on_top.g.dart';

/// Whether the player is the page on top of the router: true while it is, so
/// that what must not get in the way of full-screen video can stand down. The
/// toasts do, the idle work does, and so do the keys that go back (Esc and
/// Alt+←), because the player has keys of its own.
///
/// It turns false as the player begins to leave. Whether there still is one is
/// `PlayerPresence`'s to say, which a play asks before it opens another.
///
/// ## What counts
///
/// The page on top is the top match of the router, the one whose state
/// `GoRouter.state` gives. The player is pushed (`AppNavigator.openPlayer`), and
/// go_router leaves the match list's own location on the page that did the
/// pushing, so the pushed `/player` is read off the top match's state and not
/// off the list. A dialog or a panel over the player is a route of the
/// navigator and not a match, so the player is still on top under one, as the
/// player's own panels need.
///
/// ## False until there is a page
///
/// The router starts with no match at all, and `GoRouter.state` throws on the
/// empty list. Until the router has parsed its first location the answer is
/// false. This is asked from above the router (the toast host reads it before
/// the first route is parsed), so it has to be.
///
/// ## Changes come a moment later
///
/// The router tells its delegate's listeners wherever it changes: when the
/// `Router` parses its first location in `didChangeDependencies`, while the app
/// is being built, or when a page is removed in the middle of a build. A widget
/// that listens here and calls `setState` must not be told then, and nothing
/// says whether a build is going on: the first build of the app runs outside any
/// frame. So the value is set in a microtask, which runs once the code that
/// changed the router, a build included, has returned. The router is read then,
/// and the value follows what it shows by that time. A change is therefore seen
/// a moment late, which a stand-down does not mind.
class PlayerOnTop extends ValueNotifier<bool> {
  /// Reads [router] now, and again after each of its changes, until [dispose].
  PlayerOnTop(this._router) : super(_isPlayerOnTop(_router)) {
    _router.routerDelegate.addListener(_routerChanged);
  }

  final GoRouter _router;

  bool _disposed = false;

  static bool _isPlayerOnTop(GoRouter router) {
    // `state` reads `currentConfiguration.last`, which throws on the empty
    // match list the delegate starts life with (v2's `playerRouteIsOnTop`).
    if (router.routerDelegate.currentConfiguration.isEmpty) return false;
    return router.state.matchedLocation == kPlayerPath;
  }

  void _routerChanged() => scheduleMicrotask(() {
    if (!_disposed) value = _isPlayerOnTop(_router);
  });

  @override
  void dispose() {
    _disposed = true;
    _router.routerDelegate.removeListener(_routerChanged);
    super.dispose();
  }
}

/// The app's one [PlayerOnTop], as the listenable the consumers read: the toast
/// host and the idle scheduler stand down while it is true, and so do the Back
/// shortcuts' keys. The mouse's button goes back there as well.
///
/// It is kept alive with the router it reads and disposed with the container.
@Riverpod(keepAlive: true)
ValueListenable<bool> playerOnTop(Ref ref) {
  final onTop = PlayerOnTop(ref.watch(appRouterProvider));
  ref.onDispose(onTop.dispose);
  return onTop;
}
