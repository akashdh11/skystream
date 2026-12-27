import 'package:flutter/widgets.dart' show Widget;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/player/player.dart' show PlayerScreen;

part 'player_screen_builder.g.dart';

/// Builds the player for [launch].
typedef PlayerScreenBuilder = Widget Function(PlayerLaunch launch);

/// How the player route host builds the player: `PlayerScreen`, opened with
/// what [PlayerLaunch] holds, as v2's `PlayerRoute` opened it.
///
/// A seam for the tests of the route host and of the router, which swap in a
/// stand-in player and need no engine. It is a provider and not a widget
/// parameter because the route table builds the host, and the table has nothing
/// to pass but the launch.
@Riverpod(keepAlive: true)
PlayerScreenBuilder playerScreenBuilder(Ref ref) =>
    (launch) => PlayerScreen(
      item: launch.item,
      videoUrl: launch.videoUrl,
      episode: launch.episode,
      preloadedStreams: launch.preloadedStreams,
      isPicked: launch.isPicked,
      isSavedCopy: launch.isSavedCopy,
      moreEpisodes: launch.moreEpisodes,
      picture: launch.picture,
      logo: launch.logo,
      start: launch.start,
    );

/// Completes when the data the player reads is ready; the player route host
/// shows a black page with a spinner until then.
///
/// The player's storage adapters read the stores' views synchronously, and a
/// view throws until the data layer is ready. A launch pushed before the data
/// layer is ready waits here. A restored `/player` has no launch and never
/// reads it (1E Ruling 43). Here it resolves at once; start-up overrides it
/// with a wait for the data layer's `dataReadyProvider` (1G-14's
/// `appOverrides`).
///
/// It never retries (`retry: neverRetry`), so a failure reaches the host at once
/// and the host leaves instead of waiting for Riverpod's next attempt. A widget
/// file may not declare a provider, so this provider lives here and not beside
/// the host.
@Riverpod(keepAlive: true, retry: neverRetry)
Future<void> playerDataReady(Ref ref) async {}
