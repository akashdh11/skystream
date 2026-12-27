import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/app/router/player_on_top.dart';

part 'player_presence.g.dart';

/// Whether a page of the player is in the tree, as the pages themselves say:
/// each `PlayerRouteHost` tells that it [came], and that it [went].
///
/// They are counted, since one may come while another still leaves.
///
/// A page comes and goes in the middle of a build, when a widget that listens
/// here and calls `setState` must not be told. So the value is set in a
/// microtask, as [PlayerOnTop] sets its own, and for the reason it gives.
class PlayerPages extends ValueNotifier<bool> {
  PlayerPages() : super(false);

  int _inTree = 0;

  bool _disposed = false;

  /// One more page of the player is in the tree.
  void came() => _count(1);

  /// A page that [came] is in the tree no longer.
  void went() => _count(-1);

  void _count(int change) {
    _inTree += change;
    scheduleMicrotask(() {
      if (!_disposed) value = _inTree > 0;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The app's one [PlayerPages], which every `PlayerRouteHost` reads.
@Riverpod(keepAlive: true)
PlayerPages playerPages(Ref ref) {
  final pages = PlayerPages();
  ref.onDispose(pages.dispose);
  return pages;
}

/// Whether there is a player: from the push that opens it until its page has
/// gone from the tree, however it goes. A play asks this before it opens one
/// (`playerUpProvider`).
///
/// ## Not whether it is on top
///
/// [PlayerOnTop] is false as soon as the player begins to leave, so that the
/// toasts and the Back keys are the next page's at once. The player is still
/// there: its page stays in the tree for its exit, 200 ms with Nightfall's fade
/// and 500 ms on iOS and macOS, and its engine with it. A player opened
/// meanwhile would be a second engine beside it, which a TV stick may not
/// survive (4A-4's review, finding 2).
///
/// ## Made of both
///
/// It is true while the player is on top or a page of it is in the tree
/// ([PlayerPages]). The first says so from the push on, a frame before there is
/// a page; the second for as long as there is one.
///
/// Both tell of a change a moment after it, never in the middle of a build, and
/// this follows them.
class PlayerPresence extends ValueNotifier<bool> {
  /// Follows [_onTop], the router's [PlayerOnTop], and [_pages] until
  /// [dispose].
  PlayerPresence(this._onTop, this._pages)
    : super(_onTop.value || _pages.value) {
    _onTop.addListener(_follow);
    _pages.addListener(_follow);
  }

  final ValueListenable<bool> _onTop;
  final ValueListenable<bool> _pages;

  void _follow() => value = _onTop.value || _pages.value;

  @override
  void dispose() {
    _onTop.removeListener(_follow);
    _pages.removeListener(_follow);
    super.dispose();
  }
}

/// The app's one [PlayerPresence], as the listenable that `playerUpProvider`
/// answers with (`navigationOverrides()`).
///
/// It is kept alive with the router, and disposed with the container.
@Riverpod(keepAlive: true)
ValueListenable<bool> playerPresence(Ref ref) {
  final presence = PlayerPresence(
    ref.watch(playerOnTopProvider),
    ref.watch(playerPagesProvider),
  );
  ref.onDispose(presence.dispose);
  return presence;
}
