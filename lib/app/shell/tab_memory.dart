import 'package:flutter/foundation.dart' show internal;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show UncontrolledProviderScope;
import 'package:nightfall/nightfall.dart' show FocusMemory, RevealInsets;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/shell/destination_ui.dart' show DestinationUi;
import 'package:skystream/app/shell/tab_root_cover.dart';
import 'package:skystream/common/browse/kept_lists.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the shell keeps of a page while its tab is not on show: one
/// [PageStorageBucket] for each page, found by the page's key.
///
/// A tab that is not current has no widgets, so a list on it would lose the
/// offset it was scrolled to. A scrollable with a `PageStorageKey` saves its
/// offset in the page storage and reads it back when it is built again, but a
/// route's own bucket dies with the route, and a tab that is mounted again
/// builds its routes anew. [TabPage] puts one of these buckets in its place, and
/// go_router gives a page the same key each time it builds it, which is how the
/// page finds its bucket. Focus is remembered the same way, by the same key, in
/// the focus engine's `FocusMemory`.
///
/// A page's memory ends with the page (1E Ruling 41). A [TabPage] calls
/// [forget] when its page is popped or replaced while its tab is the current
/// one, and a switch of tabs ends no page, so it forgets nothing. A page that is
/// pushed has a new key for each push, so memory kept for the pages that are
/// gone would only push the pages that are there out of the memory.
///
/// It keeps at most 32 buckets, and the one used least recently goes first: a
/// limit for the pages that nobody ended, those of the tabs that are not
/// showing.
///
/// It also knows each tab's root page by its key, as a root [TabPage] notes it
/// when it is built ([noteRoot], [rootKeyOf]): so the shell can forget a root
/// page that it does not show, as it forgets Home's when Home's feed drops
/// (plan 3E, Ruling 3E-5; the pre-flight's M10). A page pushed on a tab notes
/// nothing.
///
/// A root page that is mounted hears the forget of its own key (Ruling 3F-82,
/// I2 and I3): its [TabPage] builds its screen afresh on the new bucket, as
/// the shell forgets Home's root or Explore's under a page over the shell.
/// A forget tells no other page.
///
/// A `CurrentTabContainer` owns one for as long as its shell is in the tree.
class TabMemory {
  /// An empty memory.
  TabMemory();

  /// How many buckets the memory keeps.
  static const int _limit = 32;

  /// The buckets, least recently used first. A key is a [LocalKey], which
  /// compares by value where it is a `ValueKey`, as go_router's page keys are.
  final Map<LocalKey, PageStorageBucket> _buckets =
      <LocalKey, PageStorageBucket>{};

  /// The key of each branch's root page, by the branch's index, as its root
  /// [TabPage] last noted it.
  final Map<int, LocalKey> _roots = <int, LocalKey>{};

  /// What each mounted root page does at a forget of its key, by the key
  /// ([hearForget]).
  final Map<LocalKey, Set<VoidCallback>> _hearers =
      <LocalKey, Set<VoidCallback>>{};

  /// The index of the branch that is current now, which the container tells the
  /// memory as the tab changes, before it unmounts the tab that was showing.
  ///
  /// A [TabPage] reads it when it is mounted, to know its branch, and when it
  /// goes: a page that goes while its branch is still the current one was popped
  /// or replaced, and one that goes while another is current went with its tab.
  @internal
  int? currentBranch;

  /// The bucket for the page that [pageKey] names: the one it had, or a new
  /// one. The page counts as used now. A new bucket that makes 33 drops the one
  /// used least recently, with whatever it held.
  PageStorageBucket bucketFor(LocalKey pageKey) {
    final bucket = _buckets.remove(pageKey) ?? PageStorageBucket();
    // Put back last: it is now the one used most recently.
    _buckets[pageKey] = bucket;
    if (_buckets.length > _limit) _buckets.remove(_buckets.keys.first);
    return bucket;
  }

  /// Forgets the page that [pageKey] names: its bucket goes, with the offsets
  /// in it, and the page opened again starts afresh. A root page of that key
  /// that is mounted is told, and builds its screen afresh ([TabPage]); no
  /// other page is. It forgets nothing for a page that has no bucket.
  void forget(LocalKey pageKey) {
    _buckets.remove(pageKey);
    final hearers = _hearers[pageKey];
    if (hearers == null) return;
    for (final hear in List.of(hearers)) {
      hear();
    }
  }

  /// Has [onForget] run at each forget of [pageKey], until
  /// [stopHearingForget]: a root [TabPage] hears its own key while it is
  /// mounted, and nothing else calls it.
  void hearForget(LocalKey pageKey, VoidCallback onForget) {
    (_hearers[pageKey] ??= <VoidCallback>{}).add(onForget);
  }

  /// Ends what [hearForget] began.
  void stopHearingForget(LocalKey pageKey, VoidCallback onForget) {
    final hearers = _hearers[pageKey];
    if (hearers == null) return;
    hearers.remove(onForget);
    if (hearers.isEmpty) _hearers.remove(pageKey);
  }

  /// Notes [pageKey] as the key of the root page of the branch at index
  /// [branch], the tab's first page, in place of whatever was noted for that
  /// branch before. A root [TabPage] calls it as it is built; a page pushed on
  /// a tab never does.
  void noteRoot(int branch, LocalKey pageKey) {
    _roots[branch] = pageKey;
  }

  /// The key of the root page of the branch at index [branch], as its root
  /// [TabPage] last noted it ([noteRoot]), or null while none has been built.
  /// It stays known while the branch is not current, its page unmounted, and
  /// while the page has no bucket: forgetting a page leaves its note.
  LocalKey? rootKeyOf(int branch) => _roots[branch];

  /// The memory of the `CurrentTabContainer` above [context], or null when
  /// [context] is not in a shell: on a route over it, say, such as the player's.
  ///
  /// It makes [context] depend on nothing: a container keeps one memory for as
  /// long as it is in the tree, and what is below it goes with it.
  static TabMemory? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabMemoryScope>()?.memory;
}

/// Puts a [TabMemory] in the tree, for [TabMemory.maybeOf] to find.
///
/// `CurrentTabContainer` is the one that does.
class TabMemoryScope extends InheritedWidget {
  const TabMemoryScope({super.key, required this.memory, required super.child});

  /// The memory of the tabs below.
  final TabMemory memory;

  @override
  bool updateShouldNotify(TabMemoryScope oldWidget) =>
      !identical(memory, oldWidget.memory);
}

/// A page of a tab, whose page storage outlives the tab's being unmounted, and
/// ends with the page.
///
/// It wraps [child] in a [PageStorage] whose bucket is the one [TabMemory]
/// keeps for [pageKey], so a scrollable below it with a `PageStorageKey` gets
/// its offset back when its tab is built again. Every tab route wraps its screen
/// in one, with `state.pageKey`, a pushed page's included.
///
/// **When the page ends** (1E Ruling 41), popped or replaced while its tab is
/// still the current one, it forgets the page's bucket (`TabMemory.forget`), its
/// focus memory (`FocusMemory.forget`) and its kept list (`KeptLists.forget`,
/// plan 3E, Ruling 3E-2: a grid's loaded list, kept by the same key), so the
/// page opened again starts at the top, on its initial stop and with its list
/// loaded afresh, and the pages that are gone never push the pages that are
/// there out of the memory. A switch of tabs unmounts the page while another
/// tab is current, ends no page, and forgets nothing. What it needs to tell is
/// read when it is built, and not when it goes: a State may not look anything
/// up in `dispose`. The kept lists are the app's, read from the provider
/// container above the page; with no container above, as in the shell's own
/// tests, no list is forgotten. The page goes when its route is disposed,
/// after its exit animation, about 200 ms after the pop (1E Ruling 45). That
/// leaves two edges, both cosmetic:
/// - a page with the same key that is opened again before then still finds what
///   the old one left, and shows its old offset; the old one's going takes it
///   away from the new;
/// - a switch of tabs within that time makes the popped page look, when it goes,
///   as if it went with its tab, so it forgets nothing: its bucket, its focus
///   memory and its kept list stay until the caps take them.
///
/// Outside a shell, with no [TabMemory] above, it is [child] as it is, and the
/// route's own page storage stands. In a shell it needs the app's focus engine
/// above it, as the app has.
///
/// Two pages with one key share a bucket, as go_router takes them for one page:
/// it keeps one route for a key. Its key for a page reached by `go` is the
/// route's path with the parameters unfilled, so `/item/1` and `/item/2` are one
/// page to it, and to this memory; a page that is pushed gets a key of its own.
/// A route whose pages are not one gives each a key instead, as Settings' does
/// (`NfRoutePage.keyOf`).
///
/// ## A tab's root, and the pages pushed on it
///
/// [root] is true for the first page of a tab, its root, and false for a page
/// pushed on it (Rulings 3B-15 and 3B-16). The route table says which: the five
/// tab roots pass true, and every other page keeps the default.
/// - **Its key.** In a shell, a root notes its page key for its branch each
///   time it is built (`TabMemory.noteRoot`), so the shell can find its memory
///   while the tab is not showing (plan 3E, Ruling 3E-5: Home's root, which
///   the shell forgets when Home's feed drops). A page that is not a root
///   notes nothing.
/// - **Insets.** The shell publishes its chrome's footprint, `ShellInsets`, to
///   every page of the tab, whether or not the tab is at its root. A page that
///   is not a root has no chrome over it, so in a shell it puts zero insets
///   over its child, inside its `PageStorage`: from its first frame, and with
///   no change to the root page's, which never change on a push or a pop. A
///   root leaves the shell's insets as they are.
/// - **The cover.** A root hands the secondary animation of its route, with
///   the gesture flag of the navigator that holds the route, to the shell's
///   `TabRootCover`, which the chrome fades with as pages are pushed over the
///   root and popped (Rulings 3B-16 and 3B-52). It does so as it is built, and
///   again each time its route changes its status, which tells the cover
///   nothing new, and it takes both back as it goes; a page that is not a
///   root never touches the cover. Outside a shell there is no cover, and the
///   root reads nothing of its route.
/// - **Its lists.** The phone's pill follows the lists of a root, and of no
///   page pushed on it: the shell looks for the page a list lies in, and reads
///   its [root] (`AppShell`, "Scroll"; plan 3S, Task 3S-14).
/// - **A forget.** In a shell, a root hears the forget of its own key while
///   it is mounted (`TabMemory.forget`), as the shell forgets Home's root or
///   Explore's when its feed drops (Rulings 3E-5 and 3F-18), and builds its
///   child afresh on the new bucket: under a page over the shell too, such as
///   a title page, so the screen is fresh, at its start, when that page goes,
///   and nothing it shows or saves after is the old screen's (Ruling 3F-82,
///   I2 and I3). Its child is keyed by the bucket it took when it was mounted
///   or last forgotten, so a bucket that the memory's limit let go, which the
///   next build replaces, builds no new screen. A root that is not mounted
///   takes the new bucket when it is built again, and a forget of one root
///   reaches no other page. A forget comes outside a build, from a feed's
///   listener, or as a page goes, when the rebuild waits for the frame's end.
///
/// A route's page keeps one value of [root]. A page rebuilt with another one
/// follows it: it takes the cover or lets it go, and starts or stops hearing
/// its forget. Its child is then built anew, under the zero insets or without
/// them.
class TabPage extends StatefulWidget {
  const TabPage({
    super.key,
    required this.pageKey,
    this.root = false,
    this.tab,
    required this.child,
  });

  /// The key of the page: the route's, `NfRoutePage.keyOf`, which is go_router's
  /// `state.pageKey` for all but a few.
  final LocalKey pageKey;

  /// Whether the page is its tab's root: the first page of the tab, and not a
  /// page pushed on it.
  final bool root;

  /// The tab by whose name a screen reader calls the page as it opens, or null
  /// for a page that names itself.
  ///
  /// The name stands on the whole page. On a heading it would come late: a tab
  /// that is opened again where it was scrolled to has none in the tree.
  final AppDestination? tab;

  /// The screen.
  final Widget child;

  @override
  State<TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<TabPage> {
  /// The memory of the shell the page is in, or null outside one.
  TabMemory? _memory;

  /// The focus memory of the app's focus engine: read with [_memory], and null
  /// with it.
  FocusMemory? _focusMemory;

  /// The app's kept lists, from the provider container above the page: read
  /// with [_memory], and null with it or where no container is above.
  KeptLists? _keptLists;

  /// The branch the page is in: the one that was current when the page was
  /// mounted, since only the current branch is mounted.
  int? _branch;

  /// The shell's cover, which a root hands its route's secondary animation:
  /// null for a page that is not a root, and outside a shell.
  TabRootCover? _cover;

  /// The memory whose forgets of a key this page hears, and the key: a
  /// root's own, in a shell; null for a page that is not a root, and outside
  /// a shell ([_followForget]).
  (TabMemory, LocalKey)? _hearing;

  /// The bucket a root's child is keyed by: the one it took when it was
  /// mounted or last forgotten. Null until the next build takes it.
  PageStorageBucket? _keyedBy;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final memory = TabMemory.maybeOf(context);
    if (!identical(memory, _memory)) {
      _memory = memory;
      _branch = memory?.currentBranch;
      _focusMemory = memory == null ? null : FocusMemory.of(context);
      _keptLists = memory == null ? null : _keptListsAbove();
      _keyedBy = null;
    }
    _followCover();
    _followForget();
  }

  /// The app's kept lists, from the provider container above the page, or
  /// null where there is none. The container is the nearest
  /// `UncontrolledProviderScope`'s, which a `ProviderScope` builds too, found
  /// without depending on it: the app keeps one container for its life.
  KeptLists? _keptListsAbove() => context
      .findAncestorWidgetOfExactType<UncontrolledProviderScope>()
      ?.container
      .read(keptListsProvider);

  @override
  void didUpdateWidget(TabPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.root != oldWidget.root) _followCover();
    if (widget.pageKey != oldWidget.pageKey) _keyedBy = null;
    _followForget();
  }

  /// Hears the forget of this page's key, if the page is a root in a shell,
  /// and stops hearing the key it heard before, if any.
  void _followForget() {
    final memory = _memory;
    final hearing = widget.root && memory != null
        ? (memory, widget.pageKey)
        : null;
    final heard = _hearing;
    if (heard == hearing) return;
    if (heard != null) heard.$1.stopHearingForget(heard.$2, _forgotten);
    _hearing = hearing;
    if (hearing != null) hearing.$1.hearForget(hearing.$2, _forgotten);
  }

  /// The memory forgot this root's page: its child is built afresh, keyed by
  /// the new bucket, at the next build. A forget heard while the tree builds,
  /// lays out or paints, as a page that goes forgets its key, waits for the
  /// frame's end.
  void _forgotten() {
    if (!mounted) return;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) {
        if (mounted) setState(() => _keyedBy = null);
      }, debugLabel: 'TabPage.forgotten');
      return;
    }
    setState(() => _keyedBy = null);
  }

  /// Hands the shell's cover the secondary animation of this page's route and
  /// its navigator's gesture flag, if the page is a root, and lets go of the
  /// cover if it is not.
  ///
  /// A root reads its route with `ModalRoute.of`, which makes this run again at
  /// each change of the route's status; the cover is told only of a change of
  /// holder or animation, so those say nothing (Ruling 3B-33, M4).
  void _followCover() {
    final cover = widget.root ? TabRootCoverScope.maybeOf(context) : null;
    if (!identical(cover, _cover)) {
      _cover?.detach(this);
      _cover = cover;
    }
    if (cover == null) return;
    final route = ModalRoute.of(context);
    final animation = route?.secondaryAnimation;
    final navigator = route?.navigator;
    if (animation != null && navigator != null) {
      cover.attach(
        this,
        animation,
        gestures: navigator.userGestureInProgressNotifier,
      );
    }
  }

  @override
  void dispose() {
    // First: the page's own forget below is not for it to hear.
    final heard = _hearing;
    if (heard != null) heard.$1.stopHearingForget(heard.$2, _forgotten);
    _hearing = null;
    // It clears the cover only while this page holds it, and says nothing: the
    // tree is locked now.
    _cover?.detach(this);
    final memory = _memory;
    // The container has told the memory the branch that is current now. If it
    // is the page's own, the page was popped or replaced; if it is another, the
    // page goes because its tab was switched away from.
    if (memory != null && memory.currentBranch == _branch) {
      memory.forget(widget.pageKey);
      _focusMemory?.forget(widget.pageKey);
      _keptLists?.forget(widget.pageKey);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _kept();
    final tab = widget.tab;
    if (tab == null) return page;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: tab.label(AppLocalizations.of(context)!),
      child: page,
    );
  }

  /// The page with what is kept for it.
  Widget _kept() {
    final memory = _memory;
    if (memory == null) return widget.child;
    final branch = _branch;
    // A root notes its key for its branch, as it is built (plan 3E, Ruling
    // 3E-5).
    if (widget.root && branch != null) memory.noteRoot(branch, widget.pageKey);
    final bucket = memory.bucketFor(widget.pageKey);
    return PageStorage(
      bucket: bucket,
      child: widget.root
          // Keyed by the bucket it took at its mount or its last forget: a
          // forget builds the screen afresh (Ruling 3F-82, I2).
          ? KeyedSubtree(
              key: ObjectKey(_keyedBy ??= bucket),
              child: widget.child,
            )
          : ShellInsets(
              insets: EdgeInsetsDirectional.zero,
              // No pill lies over it, so the whole page counts as in view.
              child: RevealInsets(child: widget.child),
            ),
    );
  }
}
