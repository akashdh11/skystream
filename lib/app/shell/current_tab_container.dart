import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription, UncontrolledProviderScope;
import 'package:go_router/go_router.dart' show StatefulNavigationShell;
import 'package:nightfall/nightfall.dart' show ArtworkMemoryPolicy, FocusMemory;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/shell/tab_memory.dart';
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedDropped, HomeFeedState, homeFeedProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show ExploreFeedDropped, ExploreFeedState, exploreFeedProvider;

/// The container of the shell's tabs: it mounts the navigator of the current
/// tab and none other.
///
/// go_router's own container keeps every tab's navigator in an `IndexedStack`,
/// so a tab that is not showing still holds its widgets, its decoded images and
/// its focus stops. This one builds `children[navigationShell.currentIndex]`
/// only, so an inactive tab holds nothing. What goes with a tab as another is
/// chosen:
/// - its widgets and its focus stops, unmounted at the end of the frame that
///   switches;
/// - its decoded images (plan 3B, Ruling 3B-20). As the switch is built, before
///   the new tab resolves its art, the container calls
///   `ArtworkMemoryPolicy.trimUnshown()`, and the image cache lets go of all it
///   keeps, the old tab's entries among them. A picture that only the old tab
///   shows leaves the cache with its last `Image` as the tab unmounts. So by
///   the end of that frame the old tab's decodes are freed, the last of their
///   handles let go in the frame's post-frame callbacks. While frames are on,
///   the trim asks for no frame of its own: one is being drawn. With frames
///   off, a forced frame that builds a switch has the kit ask for one more
///   forced frame (`ArtworkMemoryPolicy.trimUnshown`), which is harmless.
///
/// **The trim's moment.** The new tab's loads start as it is built, after the
/// trim, and enter the emptied cache as usual. A picture both tabs show, which
/// the old tab still listens to, is still live when the new tab asks for it,
/// and goes back into the cache. A trim after the switch's frame would drop
/// the new tab's loads on their way, and they would never enter the cache: the
/// first screen after each switch would decode again on a scroll back. A
/// push, a pop, a return to the tab's own root and the first build trim
/// nothing; only a change of the current branch does, to a later tab or back
/// to an earlier one. Two residuals stay (Ruling 3B-58), both rare and each
/// one decode:
/// - **a load in flight:** a picture that the old tab was still loading at
///   the switch, and that the new tab shows too, is kept out of the cache
///   while it is shown, so it decodes once more on a scroll back;
/// - **Remove animations:** under Android's Remove animations (Reduce Motion
///   to Flutter), a shown picture stops listening after its first frame and
///   is no longer live, held only by its keep-alive handle. So a picture both
///   tabs show leaves the cache with the trim and is decoded again at the
///   switch. That new decode is cached, so the scroll back is unaffected.
///
/// What the tab keeps comes from outside it, and comes back when it is mounted
/// again:
/// - its route stack, in go_router's state for the branch, which builds the
///   same pages anew;
/// - the offset of its lists, in the [TabMemory] this container owns, through
///   [TabPage];
/// - its focus, in the focus engine's `FocusMemory`, which `InitialFocus` reads,
///   keyed by the same page key.
///
/// The memory is the container's own, and its element lives as long as the
/// shell, so the memory outlives every tab switch. The container tells it which
/// branch is current as the tab changes, so that a `TabPage` can tell a page
/// that is popped, which it forgets, from one that goes with its tab, which it
/// keeps (1E Ruling 41).
///
/// ## Home's place and Explore's, when a feed drops
///
/// A drop of Home's feed is the owner's reload (plan 3E, Ruling 3E-5; the
/// pre-flight's M10, its re-review's N5), so Home's own memory goes with its
/// lists, and Home comes back fresh: on a TV on the hero's art, the page at
/// its top. The container listens to `homeFeedProvider`, and when the feed
/// reads `HomeFeedDropped` it forgets the bucket and the focus memory of
/// Home's root page, the one `TabMemory.rootKeyOf` names for
/// `AppDestination.home`'s branch, as its root `TabPage` noted it
/// ([_CurrentTabContainerState._forgetRoot]). That holds for each of the
/// three ways the feed drops: at a critical warning while another tab is
/// current, at once; at one while Home shows, once Home is left; and at one
/// while a page covers Home, at once. No other page is forgotten, a page
/// pushed on Home's tab among them, and nothing is at a refresh or a
/// landing. A feature can't reach the shell's memory, so the shell forgets
/// it.
///
/// Explore's feed drops the same three ways (plan 3F, Ruling 3F-18), and the
/// container listens to `exploreFeedProvider` too: at `ExploreFeedDropped` it
/// forgets Explore's root page, its bucket, with each mode's offset, the
/// hero's slides and the rails' offsets, and its focus memory, as it does
/// Home's. Explore comes back fresh: at its top, on a TV on card 1 of row 1,
/// with its filters and languages kept, which the feed keeps through its
/// drop. Each feed's drop forgets its own tab's root alone.
///
/// The forget reaches a root page that is mounted at once: its `TabPage`
/// hears it and builds its screen afresh on the new bucket, under a page over
/// the shell, as a title page, too, so the screen is fresh when that page
/// goes (Ruling 3F-82, I2 and I3). Its new list, laid out at its top there,
/// puts the phone's pill back (`AppShell`, "Scroll"). A root that is not mounted
/// takes the new bucket when its tab is built again.
///
/// Each listener is weak (Ruling 3E-28): it builds no feed, resumes none and
/// keeps none active, so 3D's rule that nothing reads Home's feed while Home
/// is hidden holds, and Ruling 3F-13's leave, which comes as Explore's feed
/// has no listener left, does too. They are made with the provider container
/// above the container, found as a `TabPage` finds the kept lists, without
/// depending on it: the app keeps one container for its life. Where no
/// container is above, as in the shell's own tests, they listen to nothing
/// (N4). They are closed with the container.
///
/// It is what `StatefulShellRoute.navigatorContainerBuilder` builds:
/// `CurrentTabContainer(navigationShell: shell, children: children)`.
class CurrentTabContainer extends StatefulWidget {
  const CurrentTabContainer({
    super.key,
    required this.navigationShell,
    required this.children,
  });

  /// The shell, which knows which tab is current.
  final StatefulNavigationShell navigationShell;

  /// The navigators of all the tabs, as the shell builds them, in branch order.
  /// Only the current one is mounted.
  final List<Widget> children;

  @override
  State<CurrentTabContainer> createState() => _CurrentTabContainerState();
}

class _CurrentTabContainerState extends State<CurrentTabContainer> {
  /// One for the container's life, which is the shell's.
  final TabMemory _memory = TabMemory();

  /// The provider container above, whose feeds [_drops] hear, or null where
  /// there is none.
  UncontrolledProviderScope? _scope;

  /// The weak listeners of Home's feed and of Explore's, or none with no
  /// provider container above.
  List<ProviderSubscription<Object?>> _drops = const [];

  @override
  void initState() {
    super.initState();
    _memory.currentBranch = widget.navigationShell.currentIndex;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The nearest `UncontrolledProviderScope`'s container, which a
    // `ProviderScope` builds too, found without depending on it (N4).
    final scope = context
        .findAncestorWidgetOfExactType<UncontrolledProviderScope>();
    if (identical(scope?.container, _scope?.container)) return;
    _closeDrops();
    _scope = scope;
    final container = scope?.container;
    if (container == null) return;
    _drops = [
      container.listen<HomeFeedState>(homeFeedProvider, (_, next) {
        if (next is HomeFeedDropped) _forgetRoot(AppDestination.home);
      }, weak: true),
      container.listen<ExploreFeedState>(exploreFeedProvider, (_, next) {
        if (next is ExploreFeedDropped) _forgetRoot(AppDestination.explore);
      }, weak: true),
    ];
  }

  /// Closes the feeds' listeners.
  void _closeDrops() {
    for (final drops in _drops) {
      drops.close();
    }
    _drops = const [];
  }

  /// Forgets the root page of [destination]'s tab: its bucket, with its
  /// offsets and its hero's slide, and its focus memory (Rulings 3E-5 and
  /// 3F-18). A root page that is mounted builds its screen afresh
  /// (`TabPage`). A root not built yet has nothing to forget.
  void _forgetRoot(AppDestination destination) {
    final key = _memory.rootKeyOf(destination.branchIndex);
    if (key == null || !mounted) return;
    _memory.forget(key);
    FocusMemory.of(context).forget(key);
  }

  @override
  void dispose() {
    _closeDrops();
    super.dispose();
  }

  @override
  void didUpdateWidget(CurrentTabContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.navigationShell.currentIndex;
    // A switch frees the old tab's decodes here, before the build that shows
    // the new tab and resolves its art (Ruling 3B-20). Every other change of
    // location keeps the tab, and trims nothing.
    if (index != oldWidget.navigationShell.currentIndex) {
      ArtworkMemoryPolicy.trimUnshown();
    }
    // Said before the build that unmounts the tab that was showing, so that its
    // pages go while another branch is current, and `TabPage` forgets only the
    // pages that go while their own still is (1E Ruling 41).
    _memory.currentBranch = index;
  }

  @override
  Widget build(BuildContext context) => TabMemoryScope(
    memory: _memory,
    child: widget.children[widget.navigationShell.currentIndex],
  );
}
