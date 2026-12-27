import 'package:flutter/foundation.dart' show ValueListenable, VoidCallback;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'player_up_provider.g.dart';

/// Whether the player is up: from the push that opens it until its page has
/// gone from the tree, however it goes, its exit included.
///
/// `PlayerGate`, which every play goes through, reads it, and opens nothing
/// while it is true: a second player is a second engine, which a TV
/// stick with 1 GB may not survive. A key that reached a button under the
/// player, a button pressed twice before the player took focus, or one pressed
/// while the player leaves, then opens nothing (1E Rulings 46 and 61; 4A-4's
/// review). `AppNavigator.openPlayer` itself never refuses: the player's own
/// device suites open the player through it.
///
/// It does not say whether the player has the screen to itself. That ends as
/// the player begins to leave, and what stands down for full-screen video, the
/// toasts and the Back keys say, reads `lib/app`'s `playerOnTopProvider`.
///
/// `lib/app` supplies the answer: `navigationOverrides()` overrides this
/// provider with `playerPresenceProvider`. Until then no player is up, so a
/// feature's test plays without an override. A missing `navigationOverrides()`
/// is caught by `appNavigatorProvider`, which throws without it.
@Riverpod(keepAlive: true)
ValueListenable<bool> playerUp(Ref ref) => const _NoPlayer();

/// The answer before `lib/app` gives one: false, and never anything else, so
/// it keeps no listener.
class _NoPlayer implements ValueListenable<bool> {
  const _NoPlayer();

  @override
  bool get value => false;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
