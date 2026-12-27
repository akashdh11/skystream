import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:nightfall/nightfall.dart' show NfSpinner, NfSpinnerSize;
import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:skystream/app/router/player_presence.dart';
import 'package:skystream/app/router/player_screen_builder.dart';
import 'package:skystream/app/shell/desktop_title_bar.dart'
    show DesktopTitleBar;
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The colour of the player's page, and of the wait before it.
const Color _black = Color(0xFF000000);

/// Shows the player on `/player`.
///
/// The player stands in the app as every page does: its theme, its scrolling,
/// its focus and what it says of focus come from the app above the route, and
/// so do the texts, the `Navigator` with its `Overlay`, the
/// `ScaffoldMessenger` and the `ProviderScope`. One thing the host gives it:
/// `MediaQuery.fromView`, the size, the padding and the insets of the view and
/// not what the app above has taken of them, for a picture fills the window. The
/// text scale and the accessibility settings stay the app's. On Windows and Linux
/// the strip with the window's buttons is part of the padding at the top
/// (`DesktopTitleBar.keptClear`).
///
/// **Waiting.** Until `playerDataReadyProvider` completes, the page is black
/// with a spinner, and the player is not built. From 1G-14 the provider waits
/// for 1I's `dataReadyProvider` (`appOverrides`). A restored `/player` has no
/// launch and never reads it, so the wait matters only for a launch pushed
/// before the data layer is ready.
///
/// **Leaving.** With no launch (a restored `/player` has none, since the router
/// saves a launch as a marker only), or when the data has failed, the host
/// never builds the player. After its first frame it pops back to the page
/// under it when the router can pop, and otherwise goes to the Default Home
/// Screen tab. A link or a `go` to `/player` without a launch never reaches the
/// host: the router redirects it to that tab first (1E Ruling 43).
///
/// **Coming and going.** The host tells [playerPagesProvider] that it is in the
/// tree, from its first build to its last, with a player or with nothing to
/// open. Until it has gone, its exit included, no feature opens another player
/// ([PlayerPresence]).
///
/// The player is built once per host: a rebuild of the host does not build it
/// again, and once the data is ready it stays, whatever the data provider does.
class PlayerRouteHost extends ConsumerStatefulWidget {
  const PlayerRouteHost({super.key, required this.launch});

  /// What the player opens with, or null when there is nothing to open.
  final PlayerLaunch? launch;

  @override
  ConsumerState<PlayerRouteHost> createState() => _PlayerRouteHostState();
}

class _PlayerRouteHostState extends ConsumerState<PlayerRouteHost> {
  /// Told as this page comes and as it goes. Kept from the first: a `ref` can't
  /// be read once the page goes.
  late final PlayerPages _pages;

  /// Whether the host has already asked to leave, so that a rebuild before it
  /// has left does not ask again and pop a second page.
  bool _leaving = false;

  /// The player, built the first time the data is ready and never again.
  late final Widget _player = ref.read(playerScreenBuilderProvider)(
    widget.launch!,
  );

  @override
  void initState() {
    super.initState();
    _pages = ref.read(playerPagesProvider)..came();
  }

  /// The page leaves the tree. It says so here and not in [dispose], which
  /// Flutter skips, in a release build too, when anything inside the player
  /// fails in its own: a page that never went would keep every play from
  /// opening until the app is started again. By the time anybody hears it, the
  /// frame is over and the player inside is disposed, so its engine has been
  /// told to stop. It lets go on a thread of its own, which nothing here hears.
  @override
  void deactivate() {
    _pages.went();
    super.deactivate();
  }

  /// The page was only moved within the tree.
  @override
  void activate() {
    super.activate();
    _pages.came();
  }

  /// Leaves, once this frame is done: back to the page under the player when
  /// the router has one, else to the Default Home Screen tab.
  void _leaveAfterThisFrame() {
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final router = GoRouter.of(context);
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(ref.read(defaultHomeDestinationProvider).path);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final launch = widget.launch;
    if (launch == null) {
      _leaveAfterThisFrame();
      return const _PlayerWait();
    }
    final ready = ref.watch(playerDataReadyProvider);
    if (!ready.hasValue) {
      // A failure that is still being tried again would be loading, not yet an
      // answer.
      if (ready.hasError && !ready.isLoading) _leaveAfterThisFrame();
      return const _PlayerWait();
    }
    return MediaQuery.fromView(
      view: View.of(context),
      child: DesktopTitleBar.keptClear(child: _player),
    );
  }
}

/// The black page with a spinner that the host shows until the player can be
/// built. It is also what the host shows when there is nothing to play: it
/// asks to leave after its first frame, and stays mounted through the page's
/// exit.
class _PlayerWait extends StatelessWidget {
  const _PlayerWait();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const Key('player-wait'),
      color: _black,
      child: Center(
        child: NfSpinner(
          size: NfSpinnerSize.l,
          semanticLabel: AppLocalizations.of(context)!.loading,
        ),
      ),
    );
  }
}
