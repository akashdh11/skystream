/// The player, for the widgets of one player's screen: what it shows, what can
/// be done to it, and its bars, lock and Back.
///
/// Scoped: each screen puts its own [PlayerSession] and [PlayerUiController]
/// into a `ProviderScope` around what it draws, and two players on top of each
/// other never see one another's. A route the player opens beside its screen,
/// such as the panel, is given the same scope: see `inPlayerScopeOf`.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'player_controller.dart';
import 'player_session.dart';
import 'player_ui_controller.dart';
import 'player_view_state.dart';

part 'player_providers.g.dart';

/// The session of the screen above. An error anywhere else.
@Riverpod(dependencies: [])
PlayerSession playerSession(Ref ref) =>
    throw StateError('No player above: playerSessionProvider has no value.');

/// Back, the lock and the bars of the screen above. An error anywhere else.
@Riverpod(dependencies: [])
PlayerUiController playerUiController(Ref ref) => throw StateError(
  'No player above: playerUiControllerProvider has no value.',
);

/// What the player shows: [PlayerSession.viewState].
@Riverpod(dependencies: [playerSession])
class PlayerViewStateNotifier extends _$PlayerViewStateNotifier {
  @override
  PlayerViewState build() {
    final view = ref.watch(playerSessionProvider).viewState;
    void follow() => state = view.value;
    view.addListener(follow);
    ref.onDispose(() => view.removeListener(follow));
    return view.value;
  }
}

/// What can be done to the player.
@Riverpod(dependencies: [playerSession])
PlayerController playerController(Ref ref) =>
    PlayerController(ref.watch(playerSessionProvider));
