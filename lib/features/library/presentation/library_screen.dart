/// Library's screen (plan 5A, 5A-R15, 5A-R20 and 5A-R21): the header with the
/// three tabs, the frame of the tab shown under it, and where a TV's focus
/// goes.
library;

import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        InitialFocus,
        InputModality,
        NavChrome,
        NfAction,
        NfContext,
        NfEmptyState,
        NfFitLine,
        NfIcons,
        NfPageHeader,
        NfTab,
        NfTabs,
        RevealPolicy,
        ScrollReveal,
        afterFrameFocus,
        reduceMotionOf,
        tvPx;
import 'package:riverpod_annotation/experimental/scope.dart';
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/setting_value.dart'
    show storedPrefProvider;
import 'package:skystream/common/sync/sync.dart' show openedWhatIsSynced;
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopBelow, stopIdOf;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/features/library/application/downloads_selection.dart'
    show DownloadsSelection;
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/presentation/bookmark_undo.dart';
import 'package:skystream/features/library/presentation/bookmarks_view.dart';
import 'package:skystream/features/library/presentation/downloads_host.dart';
import 'package:skystream/features/library/presentation/downloads_view.dart';
import 'package:skystream/features/library/presentation/history_view.dart';
import 'package:skystream/features/library/presentation/library_frame.dart';
import 'package:skystream/features/library/presentation/staying_bar.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The group round a frame's toolbar, whose own group lies in it.
const String _toolbarBand = 'library-toolbar.band';

/// The group round a state's button.
const String _stateGroup = 'library-state';

/// How long a tab may load before its rows' shapes show. What is read from
/// this device is mostly there sooner, and shapes that flash say less than
/// nothing.
const Duration _shapesAfter = Duration(milliseconds: 300);

/// How fast a finger has to leave the screen to turn the tab, in dp a second:
/// what Android's own pager takes for a fling.
const double _flingSpeed = 400;

/// Builds the frame of [tab] from what it watches with [ref], in the words and
/// the sizes of [context].
typedef LibraryFrameOf = LibraryFrame Function(
  LibraryTab tab,
  BuildContext context,
  WidgetRef ref,
);

/// What each tab shows.
@Dependencies([DownloadsSelection])
LibraryFrame _frameOf(LibraryTab tab, BuildContext context, WidgetRef ref) =>
    switch (tab) {
      LibraryTab.downloads => downloadsFrame(context, ref),
      LibraryTab.bookmarks => bookmarksFrame(context, ref),
      LibraryTab.history => historyFrame(context, ref),
    };

// The tab and the ticks are the app's own, or those of `LibraryOverPage`, which has
// a scope for them. The rule would have every route name them.
// ignore: riverpod_lint/provider_dependencies
/// Library: what the person has downloaded, bookmarked and watched, each under
/// its own tab.
///
/// ## The tab
///
/// It shows the one chosen in this run of the app ([libraryTabProvider]). The
/// first opening takes the first that has something in it, else Downloads
/// ([LibraryCounts.first]), and chooses it; until that is known, the header
/// shows with no tab selected and nothing under it.
///
/// A tab is chosen on the tabs, by `AppNavigator.openLibrary`, by a link, and
/// by a finger's fling sideways over what lies under the header, which goes to
/// the tab beside it. A fling changes the tab as a tap does: no page follows
/// the finger.
///
/// ## The page
///
/// One tab is mounted at a time, as the frame its function builds
/// ([LibraryFrame]). Its scroll view is keyed `PageStorageKey('library.<tab>')`,
/// so each tab comes back at its place after another tab, another tab of the
/// app or a page over Library. A [LibraryState] has a scroll view of its own,
/// so it never moves that place.
///
/// The header, the title and the tabs, is one element through every change of
/// them, so a tab keeps its focus. It lies
/// - on an upright phone, over the scroll view, always there;
/// - on a TV over Downloads, with the toolbar, over the scroll view too;
/// - else in the scroll view, and goes with it. On a TV the page stands at its
///   top whenever focus is in the header.
///
/// A toolbar in the scroll view goes with it too, but for the one of a tab whose
/// rows are being picked ([LibraryFrame.toolbarStays]).
///
/// Over another page of the app (`LibraryOverPage`) its title stands in the bar
/// that such a page has at the window's top, after a Back ([onBack]). The rest is
/// the same.
///
/// ## A TV's focus
///
/// It starts on the stop focused last, if that is still there, else on the
/// tab's first row, else on its tab. Rows that come later take it too, unless a
/// key has gone down meanwhile. Down and OK on a tab go in: to its toolbar,
/// else its first row, else its state's button. When what had focus goes with
/// the rows, or the tab is changed from outside, focus starts again as above.
class LibraryScreen extends ConsumerWidget {
  /// Library's screen.
  const LibraryScreen({super.key, this.onBack}) : frameOf = _frameOf;

  /// Library's screen with made-up tabs.
  @visibleForTesting
  const LibraryScreen.withFrames(this.frameOf, {super.key}) : onBack = null;

  /// What builds each tab's frame.
  final LibraryFrameOf frameOf;

  /// Goes back to the page that Library lies over, or null in its own tab. A TV
  /// shows no Back: its remote has one.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(libraryShownTabProvider);
    return DownloadsHost(
      child: BookmarkUndo(
        child: _LibraryPage(
          frame: tab == null ? null : frameOf(tab, context, ref),
          onBack: onBack,
        ),
      ),
    );
  }
}

/// The one page the tabs take turns on.
@Dependencies([LibraryTabNotifier])
class _LibraryPage extends ConsumerStatefulWidget {
  const _LibraryPage({required this.frame, required this.onBack});

  /// The frame of the tab shown, or null while it isn't known which that is.
  final LibraryFrame? frame;

  /// [LibraryScreen.onBack].
  final VoidCallback? onBack;

  @override
  ConsumerState<_LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<_LibraryPage> {
  /// The header's, which moves with it from one tab's scroll view to the next.
  final GlobalKey _header = GlobalKey(debugLabel: 'library.header');

  /// The key the focus memory names Library's route by: null until the page's
  /// first build.
  Object? _routeKey;

  /// Where focus goes once there is something for it, and how many keys had
  /// gone down when it began to wait: one more, and the person has moved on.
  ({int keys, VoidCallback go})? _waiting;

  /// Where focus was put after a change no key had asked for, and how many keys
  /// had gone down: one more, and it is the person who moves it.
  ({int keys, String stop})? _put;

  /// The tab chosen on this page, until its frame comes.
  LibraryTab? _chosenHere;

  /// Runs while a tab loads and its shapes don't show yet.
  Timer? _untilShapes;

  /// Whether a loading tab's shapes show.
  bool _showsShapes = false;

  /// Where the finger that may be about to fling went down.
  Offset _fingerDown = Offset.zero;

  @override
  void initState() {
    super.initState();
    _framed();
    _opened();
  }

  @override
  void didUpdateWidget(_LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.frame, now = widget.frame;
    if (before?.tab != now?.tab) _opened();
    if (before?.tab == now?.tab &&
        before?.state.runtimeType == now?.state.runtimeType) {
      return;
    }
    _framed();
    if (now != null) _settleFocus(before, now);
  }

  @override
  void dispose() {
    _untilShapes?.cancel();
    super.dispose();
  }

  /// Bookmarks and History show what the person's other devices have told.
  /// Downloads are this device's own.
  void _opened() {
    switch (widget.frame?.tab) {
      case LibraryTab.bookmarks || LibraryTab.history:
        openedWhatIsSynced(ref);
      case LibraryTab.downloads || null:
    }
  }

  /// Another tab shows, or the one that did has come into another state.
  void _framed() {
    final frame = widget.frame;
    _untilShapes?.cancel();
    _showsShapes = false;
    if (frame == null) return;
    if (frame.state is LibraryLoading) {
      _untilShapes = Timer(
        _shapesAfter,
        () => setState(() => _showsShapes = true),
      );
    }
    if (ref.read(libraryTabProvider) == null) {
      // The first opening has found its tab, which stays from here on.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(libraryTabProvider) == null) {
          ref.read(libraryTabProvider.notifier).choose(frame.tab);
        }
      });
    }
  }

  /// Hears the page's route. The first time the page has just come, and on a
  /// TV, while it has no rows yet, their coming is waited for: first focus
  /// itself can only find what is there in the page's first frame.
  void _noteRoute(ModalRoute<Object?>? route, Object routeKey) {
    final came = _routeKey == null;
    _routeKey = routeKey;
    final frame = widget.frame;
    if (came &&
        (frame == null || frame.state is LibraryLoading) &&
        InputModality.televisionOf(context)) {
      final last = FocusMemory.of(context).lastFocused(routeKey);
      _wait(() => _land(last));
    }
  }

  void _wait(VoidCallback go) =>
      _waiting = (keys: FocusEngine.of(context).keyDowns, go: go);

  /// Puts focus right after what is under the header has changed from [before]
  /// to [now], once the change is drawn and the kit's recovery has found
  /// another stop for focus that lost its own. It does nothing while focus is
  /// elsewhere, as on the rail or on a page over Library, or doesn't show, as
  /// after a touch.
  ///
  /// A tab chosen here takes no focus with it: a person who walks along the
  /// tabs may be on the next one by the time it shows.
  void _settleFocus(LibraryFrame? before, LibraryFrame now) {
    final held = FocusManager.instance.primaryFocus;
    final fromOutside = before?.tab != now.tab && _chosenHere != now.tab;
    _chosenHere = null;
    // On the tab that shows, or still where the page was given focus before
    // its first tab was known.
    final onTab =
        stopIdOf(held) ==
        libraryTabStop(before == null ? LibraryTab.values.first : now.tab);
    afterFrameFocus(() {
      if (!mounted || !focusShowsIn<_LibraryPageState>(this)) return;
      final engine = FocusEngine.of(context);
      final waiting = _waiting;
      _waiting = null;
      if (waiting != null && waiting.keys == engine.keyDowns) {
        waiting.go();
      } else if (onTab) {
        // Asked again though it may have it: that brings the page to its top
        // when the place it comes back at is further down.
        engine.focusStop(_routeKey!, libraryTabStop(now.tab));
      } else if (before != null &&
          (fromOutside ||
              !identical(held, FocusManager.instance.primaryFocus))) {
        final stop = _land();
        if (stop != null) _put = (keys: engine.keyDowns, stop: stop);
      }
    });
  }

  /// Focus has come to the tabs or to a state's button. As a page or a menu over
  /// Library goes, the kit's first focus decides a frame after [_settleFocus],
  /// by what had focus before that: the tab Flutter had given it back to, or the
  /// button beside the row that went. No key has asked for that, so focus goes
  /// back to where it was put, once.
  void _focusCame() {
    final put = _put;
    if (put == null ||
        put.stop == stopIdOf(FocusManager.instance.primaryFocus)) {
      return;
    }
    _put = null;
    if (put.keys == FocusEngine.of(context).keyDowns) _land();
  }

  /// Hears focus come to what is in [child], and never has it itself.
  Widget _heard({Key? key, required Widget child}) => Focus(
    key: key,
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onFocusChange: (focused) {
      if (focused) _focusCame();
    },
    child: child,
  );

  /// Puts focus where a tab is started: on [last], the stop the person left,
  /// else on the first row, else on the tab, and never on a state's button that
  /// they haven't left. While the rows are still to come it is the tab, and then
  /// the rows, unless a key goes down first.
  ///
  /// A person who left on a tab is put on the one that shows, which may be
  /// another by now: focus that rests on a tab chooses it.
  ///
  /// It says which stop it was, or null when there was none to take focus.
  String? _land([String? last]) {
    final frame = widget.frame;
    if (frame == null || frame.state is LibraryLoading) {
      _wait(() => _land(last));
    }
    if (frame == null) return null;
    final engine = FocusEngine.of(context);
    final onTabs = last?.startsWith('$libraryTabsGroup.') ?? false;
    final stops = [
      if (!onTabs) ...[last, if (frame.state == null) frame.entryStop],
      libraryTabStop(frame.tab),
    ];
    for (final stop in stops) {
      if (stop != null && engine.focusStop(_routeKey!, stop)) return stop;
    }
    return null;
  }

  /// Down or OK on a tab: goes into it, now or as soon as there is something to
  /// go into, unless a key goes down first. A tab that has nothing to go into
  /// keeps focus.
  void _goIn() {
    final frame = widget.frame;
    // The press has just chosen a tab that the next frame shows.
    if (frame == null || frame.tab != ref.read(libraryTabProvider)) {
      return _wait(_goIn);
    }
    if (frame.toolbar != null && _enter(_toolbarBand)) return;
    switch (frame.state) {
      case null:
        _land();
      case LibraryLoading():
        _wait(_goIn);
      case LibraryEmpty() || LibraryFailed():
        _enter(_stateGroup);
    }
  }

  /// Focuses a stop of the group [id], and says whether it has one.
  bool _enter(String id) {
    final engine = FocusEngine.of(context);
    if (engine.requestEntry(id)) return true;
    engine.cancelEntry();
    return false;
  }

  /// The tab [id] was chosen on the tabs. Before it is known which tab to show,
  /// focus that rests where a TV gave it chooses nothing: no key has gone down.
  void _choose(String id) {
    if (widget.frame == null &&
        _waiting?.keys == FocusEngine.of(context).keyDowns) {
      return;
    }
    final tab = LibraryTab.values.byName(id);
    if (tab != widget.frame?.tab) _chosenHere = tab;
    ref.read(libraryTabProvider.notifier).choose(tab);
  }

  /// A finger left the screen after moving sideways. A fling from under the
  /// header goes to the tab on the side it comes from; a slower one, one that
  /// went further up or down, and one past the last tab go nowhere.
  void _dragEnded(DragEndDetails details) {
    final frame = widget.frame;
    final header = _header.currentContext?.findRenderObject();
    if (frame == null || header is! RenderBox) return;
    final moved = details.globalPosition - _fingerDown;
    final speed = details.primaryVelocity ?? 0;
    if (speed.abs() < _flingSpeed ||
        moved.dx.abs() <= moved.dy.abs() ||
        _fingerDown.dy <=
            header.localToGlobal(Offset(0, header.size.height)).dy) {
      return;
    }
    final ltr = Directionality.of(context) == TextDirection.ltr;
    final next = frame.tab.index + (speed < 0 == ltr ? 1 : -1);
    if (next >= 0 && next < LibraryTab.values.length) {
      _choose(LibraryTab.values[next].name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.frame;
    final tab = frame?.tab, state = frame?.state, bar = frame?.toolbar;
    final tokens = context.nf;
    final places = _placesOf(context);
    final sides = librarySidesOf(context);
    // A toolbar and a media row draw some of the gutter in by themselves, and a
    // poster grid all of it.
    final wider = librarySidesOf(context, less: tokens.sizes.mediaRowPadding);
    final forGrid = librarySidesOf(context, less: tokens.spacing.gutter);
    final bottom =
        math.max(
          ShellInsets.of(context).bottom,
          MediaQuery.viewPaddingOf(context).bottom,
        ) +
        tokens.spacing.s24;

    final header = _heard(
      key: _header,
      child: _Header(
        tab: tab,
        onChosen: _choose,
        onEnter: _goIn,
        onBack: widget.onBack,
      ),
    );
    final toolbar = bar == null
        ? null
        : Padding(
            padding: wider.copyWith(top: places.toolbar),
            child: FocusGroup(
              id: _toolbarBand,
              kind: FocusGroupKind.band,
              entry: FocusEntry.first,
              bandReveal: const RevealPolicy.pageStart(),
              child: bar,
            ),
          );
    final toolbarStays =
        toolbar != null &&
        tab == LibraryTab.downloads &&
        tokens.device == DeviceClass.tv;
    final headerStays =
        toolbarStays ||
        FormFactor.of(context).navChrome == NavChrome.bottomPill;

    final rows = switch (state) {
      null => frame?.slivers ?? const <Widget>[],
      LibraryLoading(:final shapes) when _showsShapes => shapes,
      _ => const <Widget>[],
    };
    return RouteNote(
      onRoute: _noteRoute,
      child: InitialFocus(
        stopId:
            (state == null ? frame?.entryStop : null) ??
            libraryTabStop(tab ?? LibraryTab.values.first),
        child: GestureDetector(
          supportedDevices: const {PointerDeviceKind.touch},
          // A screen reader has the tabs themselves.
          excludeFromSemantics: true,
          onHorizontalDragDown: (details) =>
              _fingerDown = details.globalPosition,
          onHorizontalDragEnd: _dragEnded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (headerStays) header,
              if (toolbarStays) toolbar,
              Expanded(
                child: CustomScrollView(
                  // Only the rows have a place to keep.
                  key: tab != null && state == null
                      ? PageStorageKey<String>('library.${tab.name}')
                      : ValueKey<LibraryTab?>(tab),
                  slivers: [
                    if (!headerStays) SliverToBoxAdapter(child: header),
                    if (toolbar != null && !toolbarStays)
                      StayingBar(
                        stays: frame!.toolbarStays,
                        // Under the shell's pill, which a page that scrolls
                        // whole goes on behind.
                        below: headerStays ? 0 : ShellInsets.of(context).top,
                        color: tokens.colors.base,
                        child: toolbar,
                      ),
                    if (state case LibraryEmpty() || LibraryFailed())
                      FillRemainingSliver(
                        child: Padding(
                          padding: sides.copyWith(bottom: bottom),
                          child: Center(
                            child: _heard(
                              child: _StateView(tab: tab!, state: state!),
                            ),
                          ),
                        ),
                      )
                    else ...[
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: toolbar == null
                              ? places.rows
                              : places.rowsAfterToolbar,
                        ),
                      ),
                      if (state == null)
                        if (frame?.row case final row?)
                          SliverToBoxAdapter(child: row),
                      for (final sliver in rows)
                        SliverPadding(
                          padding: tab == LibraryTab.downloads
                              ? wider
                              : forGrid,
                          sliver: sliver,
                        ),
                      SliverToBoxAdapter(child: SizedBox(height: bottom)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The title and the three tabs, each with how much is in it.
///
/// It reads the numbers itself, so one that changes builds nothing else.
class _Header extends ConsumerWidget {
  const _Header({
    required this.tab,
    required this.onChosen,
    required this.onEnter,
    required this.onBack,
  });

  /// The tab selected, or null for none.
  final LibraryTab? tab;

  /// Called with the name of a tab that is chosen.
  final ValueChanged<String> onChosen;

  /// Called on a TV when Down or OK goes into the tab focus is on.
  final VoidCallback onEnter;

  /// [LibraryScreen.onBack].
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final places = _placesOf(context);
    NfTab tabOf(LibraryTab tab, String label) => NfTab(
      id: tab.name,
      label: label,
      count: ref.watch(
        libraryCountsProvider.select((counts) => counts.badgeOf(tab)),
      ),
    );
    final sides = librarySidesOf(context);
    final tabs = _Line(
      height: places.tabsHeight,
      child: _TabsInView(
        tab: tab,
        padding: sides,
        child: NfTabs(
          id: libraryTabsGroup,
          tabs: [
            tabOf(LibraryTab.downloads, l10n.downloads),
            tabOf(LibraryTab.bookmarks, l10n.bookmarks),
            tabOf(LibraryTab.history, l10n.libraryHistory),
          ],
          selected: tab?.name ?? '',
          onSelected: onChosen,
          onEnter: onEnter,
        ),
      ),
    );
    Widget band(Widget child) => FocusGroup(
      id: 'library-header',
      kind: FocusGroupKind.band,
      entry: FocusEntry.first,
      bandReveal: const RevealPolicy.pageStart(),
      child: child,
    );
    if (onBack != null && tokens.device != DeviceClass.tv) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: ShellInsets.sidesOf(context),
            child: NfPageHeader(
              isBar: true,
              title: l10n.library,
              onBack: onBack,
              backLabel: MaterialLocalizations.of(context).backButtonTooltip,
              backStopId: 'library-back',
            ),
          ),
          // On an upright phone the bar is as high as the title and its room are
          // in the tab.
          if (FormFactor.of(context).navChrome != NavChrome.bottomPill)
            SizedBox(height: places.tabs),
          band(tabs),
        ],
      );
    }
    final title = tokens.typography.titleL.copyWith(color: tokens.colors.text1);
    return band(
      Padding(
        padding: EdgeInsets.only(top: places.title),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: sides,
              child: _Line(
                height: places.titleHeight,
                child: Semantics(
                  container: true,
                  header: true,
                  headingLevel: 1,
                  // One long word in some languages: in large text it is drawn
                  // smaller where it would be cut, as the kit's titles are.
                  child: NfFitLine.label(
                    context,
                    title,
                    Text(
                      l10n.library,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: title,
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: places.tabs),
            tabs,
          ],
        ),
      ),
    );
  }
}

/// The tabs, [child], with [padding] at their sides, in all the width there is.
///
/// Where they need more, as on a narrow phone or with large text, they scroll
/// sideways and no label is cut. The one that is open comes into view when it
/// changes, and when the tabs get another width, as their numbers come.
class _TabsInView extends StatefulWidget {
  const _TabsInView({
    required this.tab,
    required this.padding,
    required this.child,
  });

  /// The tab that is open, or null for none.
  final LibraryTab? tab;

  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  State<_TabsInView> createState() => _TabsInViewState();
}

class _TabsInViewState extends State<_TabsInView> {
  /// Lies round the tabs, which know their own stops, to find one of them by
  /// it. It never has focus itself.
  final FocusNode _round = FocusNode(
    debugLabel: 'library.tabs',
    canRequestFocus: false,
    skipTraversal: true,
  );

  final ScrollController _scroll = ScrollController();

  @override
  void didUpdateWidget(_TabsInView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab == widget.tab) return;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _reveal(glide: oldWidget.tab != null),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    _round.dispose();
    super.dispose();
  }

  /// The tabs or the room for them have another width. A finger that moves them
  /// is left alone, and so is a glide to the tab just chosen, whose heavier
  /// label brought the change.
  bool _resized(ScrollMetricsNotification notification) {
    if (!_scroll.position.isScrollingNotifier.value) _reveal(glide: false);
    // It says nothing of the page's own scroll view.
    return true;
  }

  void _reveal({required bool glide}) {
    final tab = widget.tab;
    if (!mounted || tab == null) return;
    if (stopBelow(_round, libraryTabStop(tab))?.context case final target?) {
      ScrollReveal.reveal(
        target,
        // Also where all of it is in view: the first and the last one then have
        // the page's gutter beside them, and not the edge of the screen.
        const RevealPolicy.centre(),
        animate: glide && !reduceMotionOf(context),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: _resized,
        child: SingleChildScrollView(
          // Its own place in the page's storage, apart from the rows'.
          key: const PageStorageKey<String>(libraryTabsGroup),
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: widget.padding,
          child: Focus(
            focusNode: _round,
            includeSemantics: false,
            child: widget.child,
          ),
        ),
      );
}

/// A line of the header: [child] at its start, in the middle of its height,
/// which is [height] or what large text needs.
class _Line extends StatelessWidget {
  const _Line({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: height),
    child: Align(alignment: AlignmentDirectional.centerStart, child: child),
  );
}

/// What a tab says while it has no rows, and what can be done about it.
class _StateView extends ConsumerWidget {
  const _StateView({required this.tab, required this.state});

  final LibraryTab tab;
  final LibraryState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final (icon, empty, hint, failed) = switch (tab) {
      LibraryTab.downloads => (
        NfIcons.download,
        l10n.noDownloadsYet,
        l10n.libraryNoDownloadsHint,
        l10n.libraryDownloadsFailed,
      ),
      LibraryTab.bookmarks => (
        NfIcons.bookmark,
        l10n.libraryNoBookmarks,
        l10n.libraryNoBookmarksHint,
        l10n.libraryBookmarksFailed,
      ),
      LibraryTab.history => (
        NfIcons.history,
        l10n.libraryNoHistory,
        ref.watch(storedPrefProvider(PrefKeys.watchHistoryEnabled))
            ? l10n.libraryNoHistoryHint
            : l10n.historyOff,
        l10n.libraryHistoryFailed,
      ),
    };
    return FocusGroup(
      id: _stateGroup,
      kind: FocusGroupKind.band,
      bandReveal: const RevealPolicy.pageStart(),
      child: switch (state) {
        LibraryEmpty() => NfEmptyState(
          icon: icon,
          title: empty,
          body: hint,
          primary: tab == LibraryTab.bookmarks
              ? NfAction(
                  label: l10n.exploreTitles,
                  stopId: '$_stateGroup.explore',
                  onPressed: () => ref
                      .read(appNavigatorProvider)
                      .goTab(AppDestination.explore),
                )
              : null,
          claimFocus: false,
        ),
        LibraryFailed(:final onRetry) => NfEmptyState(
          icon: NfIcons.alert,
          error: true,
          title: failed,
          primary: NfAction(
            label: l10n.retry,
            stopId: '$_stateGroup.retry',
            onPressed: onRetry,
          ),
          claimFocus: false,
        ),
        LibraryLoading() => const SizedBox.shrink(),
      },
    );
  }
}

/// Where the boards have the parts of the page, in dp: the title from the top
/// of the page, each other part from the end of the one before it; and how high
/// the title's and the tabs' lines are at least.
typedef _Places = ({
  double title,
  double titleHeight,
  double tabs,
  double tabsHeight,
  double toolbar,
  double rowsAfterToolbar,
  double rows,
});

/// The places on the page of [context], by the chrome the shell has over it.
_Places _placesOf(BuildContext context) {
  final top = ShellInsets.of(context).top;
  return switch (FormFactor.of(context).navChrome) {
    NavChrome.bottomPill => (
      title: MediaQuery.viewPaddingOf(context).top + 8,
      titleHeight: 40,
      tabs: 8,
      tabsHeight: 48,
      toolbar: 12,
      rowsAfterToolbar: 8,
      rows: 16,
    ),
    NavChrome.landscapeTopPill => (
      title: top + 16,
      titleHeight: 30,
      tabs: 4,
      tabsHeight: 48,
      toolbar: 12,
      rowsAfterToolbar: 8,
      rows: 16,
    ),
    NavChrome.iconTopPill => (
      title: top + 24,
      titleHeight: 34,
      tabs: 12,
      tabsHeight: 48,
      toolbar: 16,
      rowsAfterToolbar: 16,
      rows: 24,
    ),
    NavChrome.labelledTopPill => (
      title: top + 24,
      titleHeight: 34,
      tabs: 12,
      tabsHeight: 44,
      toolbar: 16,
      rowsAfterToolbar: 16,
      rows: 28,
    ),
    NavChrome.tvRail => (
      title: tvPx(56),
      titleHeight: tvPx(48),
      tabs: tvPx(16),
      tabsHeight: tvPx(72),
      toolbar: tvPx(32),
      rowsAfterToolbar: tvPx(24),
      rows: tvPx(32),
    ),
  };
}
