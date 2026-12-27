import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/features/title/title.dart';

/// Shows a title page on `/title`: the [TitleScreen] of [target].
///
/// **Leaving.** With no target the host builds no page. That is a pushed
/// `/title` whose query names no target, such as a restored location from
/// another version of the app: a link or a `go` without the push's marker
/// never reaches the host, since the router sends it to the Default Home
/// Screen tab first (`titleLinkRedirect`). After its first frame on top, the
/// host pops back to the page under it when the router can pop, and otherwise
/// goes to that tab, as `PlayerRouteHost` leaves. Until it has gone it shows
/// the app's base colour.
///
/// It leaves only once its page is the current one (Ruling 2J-26 (1)): the
/// router's `pop` takes the page on top, so a page under another, as a
/// restored stack can hold, would take that page instead of its own. It waits
/// there, and leaves when the page over it has gone and it is current: the
/// route tells its page so, which builds the host again.
class TitleRouteHost extends ConsumerStatefulWidget {
  const TitleRouteHost({
    super.key,
    required this.target,
    this.autoPlay = false,
  });

  /// The title the page shows, or null when its query names none.
  final TitleTarget? target;

  /// Whether the page was opened to play it (`TitlePushed.autoPlay`). The host is
  /// built with it for as long as the route is there: the page plays once.
  final bool autoPlay;

  @override
  ConsumerState<TitleRouteHost> createState() => _TitleRouteHostState();
}

class _TitleRouteHostState extends ConsumerState<TitleRouteHost> {
  /// Whether the host has already asked to leave, so that a rebuild before it
  /// has left does not ask again and pop a second page.
  bool _leaving = false;

  /// Leaves, once this frame is done: back to the page under the title when
  /// the router has one, else to the Default Home Screen tab. Called only
  /// while the host's page is current, so the page the router pops is its
  /// own.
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
    final target = widget.target;
    if (target == null) {
      // Read, and depended on, so the host is built again when its page comes
      // on top. A host on no route at all leaves as before.
      if (ModalRoute.isCurrentOf(context) ?? true) _leaveAfterThisFrame();
      return ColoredBox(
        color: context.nf.colors.base,
        child: const SizedBox.expand(),
      );
    }
    return TitleScreen(target: target, autoPlay: widget.autoPlay);
  }
}
