import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:sky_core/sky_core.dart' show GridTarget;
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/features/browse/browse.dart';

/// Shows a grid page on `<tab>/grid`: the [GridPage] of [target].
///
/// **Leaving.** With no target the host builds no page. That is a pushed grid
/// location whose query names no grid, such as a restored location from
/// another version of the app: a link or a `go` without the push's marker
/// never reaches the host, since the router sends it to its tab's root first
/// (`gridLinkRedirect`). After its first frame on top, the host pops back to
/// the page under it when the router can pop, and otherwise goes to the
/// Default Home Screen tab, as `TitleRouteHost` leaves. Until it has gone it
/// shows the app's base colour.
///
/// It leaves only once its page is the router's top page, as `TitleRouteHost`
/// does (Ruling 2J-26 (1)): the router's `pop` takes the page on top, so a page
/// under another would take that page instead of its own. A grid page sits in
/// its tab's navigator, where it stays current while a title page or the
/// player covers the shell from the app's own navigator, and the tab's pages
/// are not built again when that route goes. So the host asks the router,
/// not its own navigator: it waits while another page is on top, follows the
/// router's changes, and leaves once the page over it has gone.
class GridRouteHost extends ConsumerStatefulWidget {
  const GridRouteHost({super.key, required this.target});

  /// The list the page shows, or null when its query names none.
  final GridTarget? target;

  @override
  ConsumerState<GridRouteHost> createState() => _GridRouteHostState();
}

class _GridRouteHostState extends ConsumerState<GridRouteHost> {
  /// Whether the host has already asked to leave, so that a rebuild or a
  /// change of the router before it has left does not ask again and pop a
  /// second page.
  bool _leaving = false;

  /// The key of the host's page, as its last build read it, or null for a
  /// host on no route.
  LocalKey? _pageKey;

  /// The router whose changes the host follows while it waits to leave, or
  /// null when it shows a page.
  GoRouter? _router;

  @override
  void dispose() {
    _stopFollowing();
    super.dispose();
  }

  /// Follows [router]'s changes, when it does not already.
  void _follow(GoRouter router) {
    if (identical(router, _router)) return;
    _stopFollowing();
    _router = router..routerDelegate.addListener(_routerChanged);
  }

  void _stopFollowing() {
    _router?.routerDelegate.removeListener(_routerChanged);
    _router = null;
  }

  /// The router has another page on top, or the same one again: the host
  /// leaves once its own page is that one, as when the page over it has gone.
  void _routerChanged() {
    final router = _router;
    if (router == null || !mounted || !_onTop(router)) return;
    _leaveAfterThisFrame();
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Whether the host's page is [router]'s top page, the one its `pop` takes.
  /// A host on no route at all always is.
  bool _onTop(GoRouter router) {
    final pageKey = _pageKey;
    return pageKey == null || router.state.pageKey == pageKey;
  }

  /// Leaves, once this frame is done: back to the page under the grid when
  /// the router has one, else to the Default Home Screen tab. Asked only
  /// while the host's page is the router's top page, and asked again of the
  /// router after the frame, so the page the router pops is the host's own: a
  /// page pushed over it in the meantime puts the host back to waiting.
  void _leaveAfterThisFrame() {
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final router = GoRouter.of(context);
      if (!_onTop(router)) {
        _leaving = false;
        return;
      }
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(ref.read(defaultHomeDestinationProvider).path);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    if (target != null) {
      _stopFollowing();
      return GridPage(target: target);
    }
    final settings = ModalRoute.settingsOf(context);
    _pageKey = settings is Page<Object?> ? settings.key : null;
    final router = GoRouter.of(context);
    _follow(router);
    if (_onTop(router)) _leaveAfterThisFrame();
    return ColoredBox(
      color: context.nf.colors.base,
      child: const SizedBox.expand(),
    );
  }
}
