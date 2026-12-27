import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show Scaffold, Theme;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show
        Consumer,
        ConsumerState,
        ConsumerStatefulWidget,
        ConsumerWidget,
        ProviderListenableSelect,
        WidgetRef;
import 'package:go_router/go_router.dart'
    show GoRouter, StatefulNavigationShell;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        NavChrome,
        NfBottomPill,
        NfContext,
        NfMotion,
        NfNavBadge,
        NfNavItem,
        NfPageTransitionsBuilder,
        NfToastClearance,
        NfTopPill,
        NfTopPillStyle,
        NfTvRail,
        RevealInsets,
        afterFrameFocus,
        tvPx;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/desktop/full_screen_mode.dart'
    show leaveFullScreenByEsc;
import 'package:skystream/app/router/settings_location.dart'
    show settingsPlaceIn;
import 'package:skystream/app/router/settings_spelling.dart'
    show settingsLocationHere, settingsTwoPanesProvider;
import 'package:skystream/app/settings/settings_tree_provider.dart'
    show settingsNoteProvider;
import 'package:skystream/app/shell/chrome_scroll_state.dart';
import 'package:skystream/app/shell/destination_ui.dart';
import 'package:skystream/app/shell/page_top.dart';
import 'package:skystream/app/shell/rail_focus.dart';
import 'package:skystream/app/shell/settings_keys.dart';
import 'package:skystream/app/shell/shell_back_controller.dart';
import 'package:skystream/app/shell/shell_bar_backing.dart';
import 'package:skystream/app/shell/shell_branch_switcher.dart';
import 'package:skystream/app/shell/shell_wordmark.dart';
import 'package:skystream/app/shell/tab_memory.dart' show TabPage;
import 'package:skystream/app/shell/tab_root_cover.dart';
import 'package:skystream/common/extensions/debrid_settings.dart'
    show debridWaits;
import 'package:skystream/common/extensions/extension_attention.dart'
    show extensionAttentionProvider;
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/common/navigation/landscape_pill.dart'
    show topPillShift;
import 'package:skystream/common/navigation/page_pill.dart';
import 'package:skystream/common/navigation/pill_line_start.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/features/remote/remote.dart'
    show RemoteBar, filmThereProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Where the TV page's content starts, in board pixels. The page keeps its own
/// gutter from the start edge, so the rail's footprint is the rest.
const double _tvContentStart = 176;

/// The shell of the app's five tabs: the page that holds the navigators of the
/// tabs, and the navigation chrome over them.
///
/// ## Layout
///
/// The shell is a `Scaffold`, which is how it is told from the start-up
/// screens, which have none: finding one means the shell is up. Its body is a
/// `Stack` of two layers:
/// - **the content**, always the first child: [navigationShell], which builds
///   the container of the tabs and with it the navigator of the tab on show.
///   Its wrappers never change, so swapping the chrome (a window dragged across
///   a breakpoint, a phone turned on its side) never remounts the page: its
///   state, its scroll and its focus stay. Only what reads [ShellInsets] is
///   rebuilt, as it is told that the footprint changed;
/// - **the chrome**, over it, for `FormFactor.navChrome`, and at rest only at a
///   branch root: where the top page of the shell's own branch is the tab's own
///   path. A page that was pushed on the tab, the developer page or a grid say,
///   shows none at rest on any form factor, and its insets are zero. A route
///   pushed over the shell, the player say, leaves the chrome, the rail and the
///   insets as they are under it (1E Ruling 57), and rebuilds none of the
///   chrome: the shell keeps the layer it built while the tab, the chrome of the
///   form factor and the scroll state are the same ([_chromeLayer]).
///
/// The chromes are the kit's, and the shell places them:
/// - **the phone pill** (`NfBottomPill`) keeps its own room above the window's
///   bottom edge (`NfSizes.bottomLift`), so the shell adds none. It lists Home,
///   Explore, Library and Settings, with Search as the button beside it, and
///   shrinks as the page scrolls down ([ChromeScrollState.shrunk]);
/// - **a top pill** (`NfTopPill`: icon, labelled or landscape, by the window)
///   lies on the line of the bar at a page's top (`NfSizes.barMiddle`): its middle
///   is 52 dp below the view's top padding, and 70 dp below the window's top on
///   Windows and Linux, under the window's own buttons. It lists the four, then
///   Search. The
///   landscape pill hides as the page scrolls down
///   ([ChromeScrollState.hidden]). The app's wordmark stands at the start of
///   the same row while the page is at its top ([ShellWordmark]);
/// - **the status bar's backing** ([ShellBarBacking]), where the view has a bar,
///   lies under either pill while the page is off its top;
/// - **the TV rail** (`NfTvRail`) fills the layer and places its own body 20 dp
///   from the start. It lists Search first, then the four.
///
/// ## A push and a pop (e14)
///
/// The chrome belongs to the tab's root page, and follows it as a page is
/// pushed over it and popped (Rulings 3B-16 and 3B-17):
/// - **a pill** fades with the secondary animation of the root page's route,
///   which the root page hands the shell with its navigator's gesture flag
///   ([TabRootCover]): out as a page comes in, in as one goes, and with a back
///   gesture, iOS's swipe and Android's predictive back alike, which drive
///   that same animation. It moves as one with the page (Ruling 3B-52): on the
///   kit's curve where the page fades, with the slide where Cupertino's
///   transition slides it, in a line under a gesture, and from where the drag
///   left it at a predictive back commit. It is back, at the start of its
///   fade, from the pop's first frame. While it fades over a pushed page it
///   takes no tap and no focus, and at rest on a pushed page none of it is
///   built and nothing asks for a frame ([_ChromeFade]);
/// - **the TV rail** does not fade. It is there exactly at a branch root: it
///   goes on the push's first frame and comes back on the pop's, since the
///   rail's focus nodes are in the tree only while the rail is (`RailFocus`).
///
/// The root page's insets never change through any of it (below).
///
/// ## Insets
///
/// The page is told how much of it the chrome covers, as [ShellInsets]: the
/// whole footprint it must clear, from the window's edge, with the system bar
/// beside the chrome in it. A page adds nothing of its own for that bar.
/// - The phone pill: its 60 dp and what it stands above the window's edge,
///   which the kit says for each platform (`NfSizes.bottomLift`). 81 dp on iOS
///   (21 and 60), over a home indicator or not. Elsewhere the bottom safe inset,
///   8 dp at the least, and the 60: 84 over Android's gesture line of 24 dp, 108
///   over its three buttons of 48, and 68 where there is neither. Less the
///   keyboard's height while the keyboard is up, and never below 0 (below).
/// - A top pill: from the view's top padding to its foot, 80 dp for the labelled
///   one, which is as high as the bar at a page's top, and 78 for the icon and
///   the landscape pill, which are 4 dp lower and have the same middle
///   (`NfSizes.barMiddle`).
/// - The TV rail: 40 dp at the start, which with the page's own 48 dp gutter
///   brings its content to the board's 176 px.
/// - A page that was pushed: none.
///
/// The shell publishes the footprint to every page of the tab, at its root or
/// not, and a page that was pushed puts zero over it (`TabPage`, Ruling 3B-15).
/// So the root page's insets never change on a push or a pop, nothing under
/// the chrome is laid out again at either end of one, and a pushed page's are
/// zero from its first frame.
///
/// The footprint holds still while the page scrolls: a pill that shrinks or
/// hides leaves the room it had.
///
/// ## The keyboard
///
/// Off a TV, while the on-screen keyboard is up (the view's bottom inset is more
/// than 0), the phone pill stays where it is and the keyboard covers it, as it
/// covers Material's navigation bar (1E Ruling 47). The page still lies above
/// the keyboard, as the `Scaffold` shortens its body for it, so the page keeps
/// room only for the part of the pill that the keyboard leaves uncovered: its
/// bottom inset is the pill's footprint less the keyboard's height, never less
/// than 0. It shrinks with the body as the keyboard rises, and does not drop in
/// a step ahead of it; a keyboard that covers the pill whole leaves none. The
/// pill is not shortened with the body, which would lift it above the keyboard:
/// its layer reaches below the body, as far as puts the pill where it was
/// ([_keyboardRoom]). Top pills do not move for the keyboard.
///
/// The insets are read in one small widget ([_ShellLayers]), which is handed the
/// content and the chrome as they were built, so a frame of the keyboard builds
/// neither again.
///
/// On a TV the `Scaffold` is not shortened (`resizeToAvoidBottomInset: false`).
/// Text entry there is always an overlay on the root navigator, over the shell,
/// so the rail and the page keep their places, and nothing under it is laid out
/// again at each frame of the keyboard (1E Ruling 60).
///
/// ## Toasts
///
/// A top pill registers the room it takes with the toast host, measured from
/// the top of the window: its footprint, and 0 while the landscape pill is
/// hidden, which is where the pill will stand once it has moved (1C Rulings 142
/// and 147). The bottom pill registers itself, as the overlays do. The rail owns
/// no top or bottom edge, and Phase 1 has no TV header.
///
/// ## Scroll
///
/// The shell owns a [ChromeScrollState] for as long as it is in the tree, which
/// is why it has a `State`, and hands it what the lists of the tab's root page
/// tell: their scrolls, and their new measures, which a list tells after a
/// layout that changed them, its first included (`ScrollMetricsNotification`).
/// A page may stand at its top with no scroll to say so: it shows another list,
/// its list got too short to scroll, or it was forgotten as its feed dropped,
/// and built afresh (`CurrentTabContainer`). The list's measures say so, and the
/// pill comes back, as at a scroll that ends there (plan 3S, Task 3S-14).
///
/// Which page a list is of is read from the list, by the [TabPage] it lies in,
/// and not from the location, which changes before the pages do. A page that
/// was pushed has no chrome to move, and what its list does, as the page leaves
/// too, must not leave the pill of the tab under it in a state that tab never
/// had. And a root page that is forgotten under a pushed page is laid out there,
/// while the location names the page over it.
///
/// The distance the state takes is the kit's (`NfSizes.shrinkAfter`). It is
/// reset when the tab changes, as the tab on show is another page. Only the two
/// pills that follow the scroll listen to it: the phone pill, which shrinks,
/// and the landscape pill, which hides.
///
/// ## Focus
///
/// The content is the `shell-content` group of the focus engine, a panel, and the
/// navigation is in a group beside it: the TV's rail in `shell-rail`, a rail, and a
/// pill in `shell-pill`, a panel. The engine's edge rule asks the groups around the
/// one that a press leaves, and the `onEdge` of these is where the arrows cross from
/// the page to the navigation and back. Each wraps the kit's own group (`shell.rail`,
/// `nav`) by design: two groups, each named in its owner's convention, the app's
/// kebab-case and the kit's dotted levels (plan 3B, Ruling 3B-19).
///
/// The arrows reach the navigation at the side of the page that it is at: Up a pill
/// at the top, Down one at the bottom, and Left the rail, or Right from right to
/// left. They go to the tab on show, and the way back leads to where they were. So
/// it is for a keyboard and for a phone that steers a computer alike, which has
/// arrows, OK and Back alone (the owner, 28 December 2026). A page that was pushed
/// has no navigation, so the press stays. A pill is one stop of Tab besides, and
/// OK on it changes the tab and leaves the focus on it, for the next one.
///
/// ## The TV rail
///
/// [TvShellFocus] holds the policy and the shell wires it. On a TV:
/// - the start direction (Left, or Right in right-to-left) at the page's edge
///   enters the rail on the current item, and the end direction at the rail's
///   edge returns to the stop focus came from. Up and Down walk the rail and
///   stop at its ends. A page that was pushed has no rail, so the press stays;
/// - OK on the current item goes back into the page without touching the tab:
///   the rail is only there at a branch root, where the tab is at its first page
///   already. OK on another item switches the tab;
/// - the first frame, and every change of the tab on show whatever made it (the
///   rail's OK, the router, a link, the app navigator), moves focus into the
///   page, or parks it on the tab's own item in the rail when the tab has no
///   stop: the first-focus rule, which runs once the frame that drew the tab is
///   done (`TvShellFocus.firstFocus`). A tab that the rail parks itself, as the
///   Back ladder parks on the default tab's item, keeps that park;
/// - when the shell's route is on show again, as a route over it closes (the
///   player, a dialog), and focus is on no stop, the same rule runs once the
///   frame is done (`TvShellFocus.regainFocus`), so focus is never nowhere
///   (1E Ruling 57);
/// - when the chrome turns into the rail, as it does when start-up adopts a
///   TV's facts that came after its bound (Ruling P1), the same rule runs, if
///   focus is on no stop, as for the first frame.
///
/// ## Settings, turned and resized
///
/// A place in Settings is spelled one way where the list and a page are side by
/// side, and another where they aren't (plan 6A, R1). Links, tab switches and
/// what else goes through the router's redirect are respelled there. A window
/// that crosses from one layout to the other passes no redirect, and nor does
/// the system's Back as it closes the player or a title page. So the shell looks
/// when its layout changes and when its route is on show again, and goes to the
/// other spelling once the frame is done. While anything lies over it, an open
/// picker too, it waits: a new location would drop whatever was pushed (R3). Who
/// goes by keys is on the same row then ([SettingsKeys]), and on the same section
/// of the list, which has one spelling in both layouts.
///
/// ## Choosing a tab
///
/// A choice in the chrome goes to the tab, [ShellBranchSwitcher.goTab]: another
/// tab comes back with the pages it had, and the tab showing goes back to its
/// first page, and from there to the top of it ([goToPageTop]). On the TV rail
/// the tab showing is not chosen: OK on its item returns to the page.
///
/// ## Back
///
/// The whole shell is a `PopScope`, which the router asks last: an overlay, a
/// mode of a page, a page pushed on the tab and a pane of Settings are routes and
/// `PopScope`s below it, and each takes a Back before the shell is asked. What
/// is left is [ShellBackController]'s:
/// - on a TV, the ladder from the page to the rail's item, to the Default Home
///   Screen tab, and out, and the `PopScope` never lets a Back through to the
///   system;
/// - on an Android phone or tablet, a Back at the root of another tab goes to
///   the default tab, and the `PopScope` lets a Back through at the default
///   tab's root, unless the tab says that it holds one. The framework then tells
///   Android that it handles no Back, and Android shows its predictive
///   back-to-home animation as it leaves.
///
/// The default tab is the setting, watched, so a change in Settings moves the
/// root that the system leaves from at once. A keyboard's Back reaches the shell
/// through the [BackDispatcher], which says where the Back came from.
///
/// ## The switcher
///
/// Every build registers [navigationShell] with the [ShellBranchSwitcher]
/// (`shellBranchSwitcherProvider`), which switches tabs for the app navigator
/// and for the chrome. The router makes a new shell widget whenever its
/// location changes, and the switcher must read the current tab from the
/// latest one.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  /// The shell route's widget: the tabs, one navigator for each.
  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// How the page under the chrome is scrolling. It lives as long as the shell,
  /// and is made again only if the kit's distance for the shrink changes.
  ChromeScrollState? _scrollState;
  ChromeScrollState get _scroll => _scrollState!;

  /// What the shell does with focus, and the nodes of the navigation's items: a
  /// TV's rail and the pills use the same ones. It lives as long as the shell.
  final TvShellFocus _tv = TvShellFocus();
  RailFocus get _rail => _tv.rail;

  /// What Back does once nothing else has taken it. It changes tabs as a tap on
  /// the tab does, and moves focus on the TV's rail.
  late final ShellBackController _back = ShellBackController(
    rail: _rail,
    goTab: _goTab,
    leaveFullScreen: leaveFullScreenByEsc,
  );

  /// The secondary animation of the tab's root route, which the root page
  /// hands over as it is built and the chrome fades with ([_ChromeFade]). It
  /// lives as long as the shell, round its tabs.
  final TabRootCover _cover = TabRootCover();

  /// Who has the start of a top pill's line: the shell's wordmark, unless a
  /// page takes it. It lives as long as the shell, round its tabs.
  final PillLineStart _lineStart = PillLineStart();

  /// Whether the shell's route was the one on show when the shell last looked,
  /// and null before it first did.
  bool? _routeWasCurrent;

  /// Whether the chrome was the TV rail when the shell last looked, and null
  /// before it first did.
  bool? _wasTvRail;

  /// Whether Settings had two panes when the shell last looked, and null before
  /// it first did.
  bool? _hadTwoPanes;

  /// Where the keys are in Settings, from one layout to the other.
  late final SettingsKeys _settingsKeys;

  @override
  void initState() {
    super.initState();
    _settingsKeys = SettingsKeys(ref.read(settingsNoteProvider));
    _focusFirst();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shrinkAfter = context.nf.sizes.shrinkAfter;
    if (_scrollState?.shrinkAfter != shrinkAfter) {
      _scrollState?.dispose();
      _scrollState = ChromeScrollState(shrinkAfter: shrinkAfter);
    }
    // Subscribes to the route's being on show, and to nothing else of it. A
    // route over the shell that closes, the player or a dialog, makes it so
    // again, and may leave focus on no stop (1E Ruling 57).
    final routeIsCurrent = ModalRoute.isCurrentOf(context) ?? true;
    // A chrome that turns into the rail, when start-up adopts a TV's late
    // facts (Ruling P1), has a page whose focus a phone left on no stop.
    final formFactor = FormFactor.of(context);
    final tvRail = formFactor.navChrome == NavChrome.tvRail;
    final onShowAgain = routeIsCurrent && _routeWasCurrent == false;
    if (onShowAgain || (tvRail && _wasTvRail == false)) {
      _focusFirst(onlyIfLost: true);
    }
    final twoPanes = ref.read(settingsTwoPanesProvider)(formFactor);
    final otherPanes = _hadTwoPanes != null && _hadTwoPanes != twoPanes;
    if (onShowAgain) _settingsKeys.comeBack(context);
    if (otherPanes) {
      _settingsKeys.note(
        context,
        here: _here,
        // What closes has the focus until the frame is done.
        isCovered: !routeIsCurrent || onShowAgain,
      );
    }
    if (onShowAgain || (routeIsCurrent && otherPanes)) _respellSettings();
    _routeWasCurrent = routeIsCurrent;
    _wasTvRail = tvRail;
    _hadTwoPanes = twoPanes;
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The tab on show is another page: the chrome starts it at rest. This runs
    // before the build that shows the tab, so no frame draws the old tab's
    // state.
    final from = oldWidget.navigationShell.currentIndex;
    final to = widget.navigationShell.currentIndex;
    if (from != to) {
      _scroll.changePage(from: from, to: to);
      _focusFirst();
    }
  }

  @override
  void dispose() {
    _scrollState?.dispose();
    _tv.dispose();
    _cover.dispose();
    _lineStart.dispose();
    _tabHoldsBack.dispose();
    _settingsKeys.dispose();
    super.dispose();
  }

  /// Runs the TV's first-focus rule once the frame that draws the tab is done:
  /// at the first frame, and whenever another tab is on show, whatever changed
  /// it. The tab, not the location, for the router makes a new shell widget at
  /// every change of location.
  ///
  /// Off a TV a tab that was changed on the pill leaves the focus there, on the tab
  /// now on show, and the pages see to the rest themselves (`KeyEntryFocus`).
  ///
  /// With [onlyIfLost], as the shell's route is on show again, the rule runs
  /// only when focus is on no stop ([TvShellFocus.regainFocus]): the stop that
  /// had focus in the shell's route has it back by then, if there was one.
  ///
  /// A tab that the rail is parking itself, as the Back ladder parks on the
  /// default tab's item, keeps that park: [RailFocus.parkPending] is true from
  /// the call that asks for it until its frame, which is after the tab changed.
  ///
  /// Every caller is in a build, so the frame it waits on is already on its way
  /// and it asks for none.
  void _focusFirst({bool onlyIfLost = false}) {
    if (_rail.parkPending) return;
    final wasOnPill = _rail.hasFocus;
    afterFrameFocus(() {
      if (!mounted) return;
      final current = _current;
      if (FormFactor.of(context).navChrome != NavChrome.tvRail) {
        if (wasOnPill && !onlyIfLost) _rail.park(current);
        return;
      }
      final atBranchRoot = _atBranchRoot(current);
      if (onlyIfLost) {
        _tv.regainFocus(context, current: current, atBranchRoot: atBranchRoot);
      } else {
        _tv.firstFocus(context, current: current, atBranchRoot: atBranchRoot);
      }
    });
  }

  /// Takes the page to its start for an Up that nothing on it takes, while it has
  /// scrolled the pills at its top away, which then take no focus. The press goes
  /// again once they are back. Says whether it did.
  bool _bringPillBack(TraversalDirection direction) {
    if (direction != TraversalDirection.up ||
        !_scroll.hides.value ||
        !_atBranchRoot(_current)) {
      return false;
    }
    final focused = FocusManager.instance.primaryFocus;
    final page = focused?.context == null
        ? null
        : Scrollable.maybeOf(focused!.context!, axis: Axis.vertical)?.position;
    if (page == null || page.pixels <= page.minScrollExtent) return false;
    page.jumpTo(page.minScrollExtent);
    afterFrameFocus(() {
      if (focused!.hasPrimaryFocus) focused.focusInDirection(direction);
    }, requestFrame: true);
    return true;
  }

  /// Goes to the location of Settings that the layout spells, once the frame is
  /// done, when Settings is on show in the other spelling
  /// (`settingsLocationHere`).
  ///
  /// Everything is read as it stands then: a page may have been pushed over the
  /// shell since, or another tab be on show. Only where the keys are is from
  /// before ([_settingsKeys]).
  ///
  /// The caller is in a build, so the frame it waits on is already on its way
  /// and it asks for none.
  void _respellSettings() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !(ModalRoute.isCurrentOf(context) ?? true)) return;
      final here = _here;
      final to = settingsLocationHere(
        here,
        formFactor: FormFactor.of(context),
        read: ref.read,
      );
      if (to != null) GoRouter.of(context).go(to);
      _settingsKeys.goOnIn(
        context,
        from: here,
        to: to == null ? here : Uri.parse(to),
      );
    });
  }

  /// The location in force, under whatever was pushed over it.
  Uri get _here => GoRouter.of(context).routerDelegate.currentConfiguration.uri;

  /// The tab on show, by the latest shell the router made.
  AppDestination get _current =>
      AppDestination.fromBranchIndex(widget.navigationShell.currentIndex);

  /// Goes to the tab [d] ([ShellBranchSwitcher.goTab]): for a press in the chrome
  /// ([_pressTab]), and as the Back ladder's way to the Default Home Screen tab.
  void _goTab(AppDestination d) =>
      ref.read(shellBranchSwitcherProvider).goTab(d, GoRouter.of(context));

  /// A press of the tab [d] in a pill. The open tab at its first page goes to the
  /// top of it ([goToPageTop]). Any other press chooses the tab ([_goTab]), and
  /// so does one of the open tab while there is something to go back from: a page
  /// pushed on it, or one opened in Settings' pane, which only the location's
  /// query tells of. The page of a section is not one: it is what stands beside
  /// the list with nothing open.
  ///
  /// It is read at the press, since the chrome outlives the build it was made in
  /// ([_chromeLayer]).
  void _pressTab(AppDestination d) {
    if (d == _current &&
        _atBranchRoot(d) &&
        settingsPlaceIn(_here)?.parent == null) {
      return goToPageTop(Navigator.of(context, rootNavigator: true));
    }
    _goTab(d);
  }

  /// Whether the tab on show has something to close with a Back, as its navigator
  /// said last ([ShellBackController.systemCanPop]).
  final ValueNotifier<bool> _tabHoldsBack = ValueNotifier(false);

  bool _onNavigation(NavigationNotification tab) {
    _tabHoldsBack.value = tab.canHandlePop;
    return false;
  }

  /// A Back that nothing else took: the router tried the tab's navigator and the
  /// routes over the shell, and reached the shell's own [PopScope]. Said once,
  /// for the pop that did not happen.
  ///
  /// Everything is read as it stands now, and nothing is kept from the build: the
  /// ladder looks at where focus is at this moment.
  void _onPopInvoked(bool didPop, Object? result) {
    if (didPop) return;
    _back.handle(
      formFactor: FormFactor.of(context),
      current: _current,
      defaultHome: ref.read(defaultHomeDestinationProvider),
      source: ref.read(backDispatcherProvider).source,
    );
  }

  /// Hands [_scroll] a list's scroll, if the list is of the tab's root page. A
  /// list inside another never counts ([ChromeScrollState]), so a frame of a
  /// rail's scroll is spared the walk up to its page.
  bool _onScroll(ScrollNotification scroll) {
    if (scroll.depth != 0) return false;
    final page = scroll.context?.findAncestorWidgetOfExactType<TabPage>();
    if (page != null && page.root) _scroll.handle(scroll);
    return false;
  }

  /// Hears a list's new measures as a scroll that moved nothing. They come once
  /// the frame that laid the list out is done, so never during a build.
  bool _onMeasures(ScrollMetricsNotification measures) =>
      _onScroll(measures.asScrollUpdate());

  /// Whether the tab [current] shows its own root: the top page of the shell's
  /// own branch is the tab's path, and not a page pushed on the tab, such as
  /// /settings/general, whether it was pushed or reached by `go`.
  ///
  /// It is read from the shell's own match, and not from the router's top
  /// page: a route pushed over the shell, the player or Phase 4's title pages,
  /// is the router's top page, and leaves the tab as it is under it. So the
  /// chrome, the TV rail and [ShellInsets] stay as they are under such a route,
  /// with nothing torn down as it opens and nothing laid out again as it closes
  /// (1E Ruling 57). The router makes a new [AppShell] for every change of
  /// location, so `build` reads the branch in force.
  bool _atBranchRoot(AppDestination current) {
    final branch = widget.navigationShell.shellRouteContext.match.matches;
    return branch.last.matchedLocation == current.path;
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.navigationShell;
    // Read, not watched: the switcher is the same object for the life of the
    // app. Registering the shell is a side effect of building, not an input.
    ref.read(shellBranchSwitcherProvider).attach(shell);

    final current = _current;
    final atRoot = _atBranchRoot(current);
    final formFactor = FormFactor.of(context);
    final chrome = formFactor.navChrome;
    final textDirection = Directionality.of(context);
    // Watched: the setting changes while the app runs, and the tab it names is
    // the one whose root the system may leave from.
    final defaultHome = ref.watch(defaultHomeDestinationProvider);

    // The content and the chrome are built here and handed to [_ShellLayers]
    // as they are. This build reads nothing of the keyboard, so a frame of it
    // never builds either again.
    final content = NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMeasures,
        child: FocusGroup(
          id: 'shell-content',
          kind: FocusGroupKind.panel,
          // The press at the page's edge towards the navigation enters it, where
          // it is there: over a page that was pushed there is none, and the press
          // stays.
          onEdge: (direction) =>
              _tv.enterNavigation(
                direction,
                chrome: chrome,
                textDirection: textDirection,
                current: _current,
              ) ||
              _bringPillBack(direction),
          // The tab's root page hands the cover its route's animation, a page
          // may take the start of a top pill's line, and its own pill at the end
          // of it hides with the shell's.
          child: TabRootCoverScope(
            cover: _cover,
            child: PillLineStartScope(
              place: _lineStart,
              child: ShellPillScope(
                hides: chrome == NavChrome.landscapeTopPill
                    ? _scroll.hides
                    : null,
                child: NotificationListener<NavigationNotification>(
                  onNotification: _onNavigation,
                  child: shell,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return ValueListenableBuilder(
      valueListenable: _tabHoldsBack,
      builder: (context, tabHoldsBack, layers) => PopScope(
        canPop: _back.systemCanPop(
          formFactor: formFactor,
          current: current,
          defaultHome: defaultHome,
          atBranchRoot: atRoot,
          tabHoldsBack: tabHoldsBack,
        ),
        onPopInvokedWithResult: _onPopInvoked,
        child: layers!,
      ),
      child: _ShellLayers(
        chrome: chrome,
        // On a TV text entry is an overlay on the root navigator, over the
        // shell, and nothing under it is laid out again for the keyboard.
        shortenForKeyboard: !formFactor.isTv,
        content: content,
        // The TV rail is there exactly at a root (Ruling 3B-17); a pill fades
        // with the root page, and is there at rest only at a root (Ruling
        // 3B-16).
        layer: chrome == NavChrome.tvRail
            ? (atRoot ? _chromeLayer(chrome, current) : null)
            : _ChromeFade(
                cover: _cover,
                atRoot: atRoot,
                child: _chromeLayer(chrome, current),
              ),
      ),
    );
  }

  /// What the chrome layer last built was built from, and the layer.
  ({NavChrome chrome, AppDestination current, ChromeScrollState scroll})?
  _layerInputs;
  Widget? _layer;

  /// The chrome layer for [chrome] with [current] marked: the one built last,
  /// while it is what the layer is made from, and a new one when it is not.
  ///
  /// The router makes a new [AppShell] for every change of location, and a
  /// route over the shell, the player or Phase 4's title pages, is one. The
  /// chrome is the same under it, and a widget handed to the tree again as the
  /// same object is not rebuilt: so opening the player over a tab rebuilds no
  /// chrome, nor closing it (1E Ruling 57's chrome, e26).
  ///
  /// The layer is made from what this shell owns: the chrome of the form factor,
  /// the tab on show, and the scroll state that what follows it listens to
  /// (made anew only if the kit's distance changes). Nothing else is kept in
  /// it: what the chrome reads from its surroundings, the strings, the view's
  /// padding and the theme, it reads in its own context ([_chrome]), so a change
  /// of language or of padding reaches it without this shell.
  Widget _chromeLayer(NavChrome chrome, AppDestination current) {
    final inputs = (chrome: chrome, current: current, scroll: _scroll);
    if (_layerInputs != inputs) {
      _layerInputs = inputs;
      _layer = _chrome(chrome, current);
    }
    return _layer!;
  }

  /// The chrome layer: [chrome], with [current] marked. [_ShellLayers] places it.
  ///
  /// It reads the strings, the view's top padding, the theme and whether an
  /// extension or debrid waits for the person (the dot on Settings) in a
  /// `Consumer` of its own, which is rebuilt when they change, and not in this
  /// shell: [_chromeLayer] keeps the layer through the shell's rebuilds, and what
  /// was read in the shell would be kept with it. The room a top pill registers
  /// with the toast host is read there from the view's top padding alone.
  ///
  /// The phone pill, the landscape pill, the wordmark and the status bar's
  /// backing listen to the scroll state: nothing else moves with it.
  Widget _chrome(NavChrome chrome, AppDestination current) {
    final tvRail = chrome == NavChrome.tvRail;
    // A choice is a tap on the tab, the current one included: it goes back to
    // its first page, and from there to the top of it.
    void select(String id) => _pressTab(AppDestination.values.byName(id));
    return Consumer(
      builder: (context, ref, _) {
        final l10n = AppLocalizations.of(context)!;
        // Followed as a yes or a no: from two things to three nothing is built.
        final extensionWaits = ref.watch(
          extensionAttentionProvider.select((waits) => waits.isNotEmpty),
        );
        final needsPerson = ref.watch(debridWaits) || extensionWaits;
        final hasBar =
            chrome == NavChrome.bottomPill && ref.watch(_hasRemoteBar);
        // A top pill's footprint is the room it registers with the toast host,
        // and its header row is as high as the pill. The other chromes register
        // nothing from here.
        final (headerTop, topFootprint) = switch (chrome) {
          NavChrome.landscapeTopPill ||
          NavChrome.iconTopPill ||
          NavChrome.labelledTopPill => _topPillLine(context, chrome),
          NavChrome.bottomPill || NavChrome.tvRail => (0.0, 0.0),
        };
        NfNavItem item(AppDestination d) => NfNavItem(
          id: d.name,
          icon: d.icon,
          selectedIcon: d.selectedIcon,
          label: d.label(l10n),
          badge: d == AppDestination.settings && needsPerson
              ? NfNavBadge(semanticLabel: l10n.extSettingsNeedsAttention)
              : null,
          // The shell's, by which the page's edge finds the tab on show.
          focusNode: _rail.nodes[d],
        );
        final order = navOrder(chrome);
        // The items of a pill, which has Search apart from them, and the rail's,
        // which has it among them.
        final items = [
          for (final d in order)
            if (tvRail || d != AppDestination.search) item(d),
        ];
        // The rail is the exception: it shows at a branch root only, where the
        // tab showing is at its first page already, so OK on its item goes back
        // into the page. Another tab gets its focus from the first-focus rule,
        // as it does whatever changed the tab.
        void selectOnRail(String id) {
          if (id == current.name) {
            _rail.returnToContent(
              FocusEngine.of(context),
              memory: FocusMemory.of(context),
            );
          } else {
            select(id);
          }
        }

        // A pill is in a group of the shell's as the rail is, for the way back into
        // the page.
        Widget inGroup(Widget pill) => FocusGroup(
          id: 'shell-pill',
          kind: FocusGroupKind.panel,
          onEdge: (direction) => _tv.leavePill(
            direction,
            chrome: chrome,
            engine: FocusEngine.of(context),
          ),
          child: pill,
        );

        // The status bar's backing, over the page and under all the rest.
        final backing = Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ShellBarBacking(tab: current, offTop: _scroll.offTop),
        );

        // The wordmark stands at the start of a top pill's row, on the line of
        // the pages' own content, its middle on the pill's.
        Widget withWordmark(Widget pill) {
          final start =
              ShellInsets.sidesOf(context).start + context.nf.spacing.gutter;
          return Stack(
            fit: StackFit.expand,
            children: [
              backing,
              PositionedDirectional(
                top: headerTop,
                start: start,
                height: topFootprint - headerTop,
                child: Center(
                  widthFactor: 1,
                  child: ShellWordmark(
                    tab: current,
                    start: start,
                    leftTop: _scroll.leftTop,
                    lineStart: _lineStart,
                  ),
                ),
              ),
              pill,
            ],
          );
        }

        // A top pill lies centred in its header row, or a little nearer to its
        // start where a page's own pill needs the room ([topPillShift]). It
        // registers the room it takes from the top of the window with the toast
        // host, at the value it is moving to: nothing while it is hidden, and
        // never a value that changes on every frame (1C Rulings 142 and 147).
        Widget topPill(NfTopPillStyle style, {required bool hidden}) => Align(
          alignment: AlignmentDirectional.topCenter,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              top: headerTop,
              end: 2 * topPillShift(context),
            ),
            child: NfToastClearance(
              top: hidden ? 0 : topFootprint,
              child: inGroup(
                NfTopPill(
                  items: items,
                  currentId: current.name,
                  onSelect: select,
                  search: item(AppDestination.search),
                  style: style,
                  hidden: hidden,
                ),
              ),
            ),
          ),
        );

        return switch (chrome) {
          // Placed at the bottom centre by the pill itself, in the room it is
          // given.
          NavChrome.bottomPill => Stack(
            fit: StackFit.expand,
            children: [
              backing,
              ListenableBuilder(
                listenable: _scroll,
                builder: (_, _) => inGroup(
                  NfBottomPill(
                    above: hasBar ? const RemoteBar() : null,
                    items: items,
                    currentId: current.name,
                    onSelect: select,
                    search: item(AppDestination.search),
                    compact: _scroll.shrunk,
                  ),
                ),
              ),
            ],
          ),
          NavChrome.iconTopPill => withWordmark(
            topPill(NfTopPillStyle.icon, hidden: false),
          ),
          NavChrome.labelledTopPill => withWordmark(
            topPill(NfTopPillStyle.labelled, hidden: false),
          ),
          NavChrome.landscapeTopPill => withWordmark(
            ListenableBuilder(
              listenable: _scroll,
              builder: (_, _) =>
                  topPill(NfTopPillStyle.landscape, hidden: _scroll.hidden),
            ),
          ),
          // The outer group is the one the engine's edge rule asks after the
          // kit's own `shell.rail`. A rail hands the edge rule the end direction
          // alone, and that way is back to the page.
          NavChrome.tvRail => FocusGroup(
            id: 'shell-rail',
            kind: FocusGroupKind.rail,
            onEdge: (_) => _rail.returnToContent(
              FocusEngine.of(context),
              memory: FocusMemory.of(context),
            ),
            child: NfTvRail(
              items: items,
              currentId: current.name,
              onSelect: selectOnRail,
            ),
          ),
        };
      },
    );
  }
}

/// The shell's `Scaffold` with its two layers, [content] under the chrome
/// [layer], and the one place that reads the view's insets.
///
/// A frame of the keyboard changes the insets, and whatever reads them is
/// rebuilt for it. A keyboard rises and falls over about fifteen frames, and the
/// shell's own build would make a new phone pill for each of them, some 220
/// elements. So the shell reads nothing of the keyboard: it builds [content] and
/// [layer] once and hands them to this widget, which computes the footprint for
/// [ShellInsets] and the place of the layer from the insets, and puts the two
/// together. A frame of the keyboard rebuilds this widget and the pages that
/// read [ShellInsets], and no more.
///
/// It reads the insets above its `Scaffold`: the `Scaffold` shortens its body for
/// the keyboard and takes the keyboard out of the media that the body sees.
///
/// The footprint is the chrome's whether or not the tab is at its root: a page
/// pushed on the tab puts zero over it (Ruling 3B-15). [layer] is null on a TV
/// away from a branch root, where the rail is not there; off a TV it is the
/// pill's fade, which builds nothing at rest on a pushed page.
class _ShellLayers extends ConsumerWidget {
  const _ShellLayers({
    required this.chrome,
    required this.shortenForKeyboard,
    required this.content,
    required this.layer,
  });

  /// The chrome of the form factor.
  final NavChrome chrome;

  /// Whether the `Scaffold` shortens its body for the keyboard: off a TV. A
  /// TV's text entry is an overlay on the root navigator, and the shell's rail
  /// and page keep their places under it.
  final bool shortenForKeyboard;

  /// The tabs, the first layer.
  final Widget content;

  /// The chrome, drawn over [content], or null for none: on a TV, away from a
  /// branch root.
  final Widget? layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layer = this.layer;
    final footprint = _footprint(
      context,
      chrome,
      hasBar: chrome == NavChrome.bottomPill && ref.watch(_hasRemoteBar),
    );
    return Scaffold(
      // A tap on iOS's status bar is `StatusBarPageTop`'s, for every page alike.
      primary: false,
      resizeToAvoidBottomInset: shortenForKeyboard,
      body: Stack(
        children: [
          // Published to every page of the tab, at its root or not: a page
          // pushed on the tab puts zero over it (`TabPage`), so the root
          // page's insets never change on a push or a pop (Ruling 3B-15). The
          // focus engine is told of it too, so a stop it brings into view is
          // never left under a pill (3I-3).
          ShellInsets(
            insets: footprint,
            child: RevealInsets(
              top: footprint.top,
              bottom: footprint.bottom,
              child: content,
            ),
          ),
          if (layer != null)
            switch (chrome) {
              // Reaches below the body that the `Scaffold` shortens for the
              // keyboard, as far as puts the pill where it was.
              NavChrome.bottomPill => Positioned(
                left: 0,
                top: 0,
                right: 0,
                bottom: -_keyboardRoom(context),
                child: layer,
              ),
              _ => Positioned.fill(child: layer),
            },
        ],
      ),
    );
  }
}

/// A pill, the chrome off a TV, faded as the tab's root page is covered and
/// uncovered, as one with the page (Rulings 3B-16 and 3B-52, e14).
///
/// It follows the secondary animation of the tab's root route, which the root
/// page hands the shell's [cover]: the animation of the page pushed over the
/// root, which the push, the pop and a back gesture drive. With it the cover
/// holds the gesture flag of the navigator that holds the root route. The fade
/// listens to the cover, to that animation's status and to the flag, and
/// builds [child]:
/// - **shown** at a root, and away from one while the animation runs, or while
///   a back gesture holds it short of its end: a push on its way, a pop, a
///   gesture held or the settle after it, and an iOS swipe held at the far
///   edge. A gesture holds it short of its end only when the animation had
///   left its start, not dismissed, as the gesture began: the gesture is then
///   on the page over the root. A page whose route the root's does not
///   transition to, a full-screen dialog's, leaves the animation dismissed
///   and still, and has no pill over it (the review's M4, case 1), nor has a
///   page pushed over it under a gesture, which leaves the animation
///   dismissed as it was (the 3B-7 re-review's N2); nor has a page under a
///   gesture on a page further up, which leaves the root's animation at its
///   end;
/// - **faded** in a `FadeTransition` whose opacity moves as one with the page,
///   by the transition that draws the page:
///   - **where it fades the page** (the kit's `NfPageTransitionsBuilder` off a
///     gesture: Android, Windows and Linux), the pill is as clear as the page
///     is not, `1 − standardCurve(v)`, on the curve of the kit's page fade;
///   - **where it slides the page** (Cupertino's, on iOS and macOS), the pill
///     follows the slide: `1 − fastEaseInToSlowEaseOut(v)` going in, the
///     flipped curve coming out, the direction latched per run as the page's
///     own `CurvedAnimation` latches it;
///   - **under a back gesture,** and the settle after it, both transitions
///     follow the finger in a line, and so does the pill: `1 − v`;
///   - **at a predictive back commit,** Flutter starts the route again from its
///     end as it pops, and the page fades out on the commit's own curve. The
///     pill comes in from where the drag left it, p, as
///     `p + (1 − p) · commitFade(1 − v)`, with no drop (the review's I1).
///
///   At rest at a root the opacity is 1, and nothing animates;
/// - **away from a root** in `IgnorePointer` and `ExcludeFocus` too, so a pill
///   fading over a pushed page takes no tap and no focus;
/// - and **nothing** otherwise: at rest on a pushed page no chrome is mounted,
///   and nothing asks for a frame.
///
/// The transition that draws the page is the theme's: the builder its
/// `pageTransitionsTheme` gives the theme's platform, as the routes choose it.
/// The kit's builder fades the page; the theme's other one slides it, which in
/// the kit's theme is Cupertino's, on iOS and macOS (`NfTheme.build`). The app
/// names no Cupertino type: `cupertino_ui` is the kit's dependency, not its.
/// Each opacity is a function of the route's value, and on Cupertino of the
/// run's direction too, so a transition turned back part way, or a pop that a
/// push takes over, moves the pill on with no jump. One path hands over to
/// the next only where both give the same opacity: at the route's ends, where
/// a gesture starts and finishes, or at a commit, which starts from the drag's
/// opacity.
///
/// **A commit** is known by the route's statuses under a gesture: Flutter's
/// `TransitionRoute` pops the route, which reverses it from where the drag
/// left it, then starts it again from its end, which completes it, and
/// reverses it once more (`FL/widgets/routes.dart:600-606`). So reverse, then
/// completed, then reverse is a commit, at any progress: one sent with none,
/// as a fast flick may send it, leaves the value at its end, and no jump of
/// the value would tell it (the 3B-7 re-review's N1). An iOS swipe let go
/// past half way pops the route too, but reverses it from where it is to
/// dismissed, with no completed status, so it stays on the gesture's line; a
/// gesture let go short of its pop runs the route forward to completed, with
/// no reverse before it. The pop puts the tab at its root in the same moment,
/// so by the fade's next build the flag is on, the tab is at its root and the
/// commit is known.
///
/// While it is shown, what it builds keeps its shape, so the chrome is not
/// built anew as a push starts or a pop ends: only its opacity moves, which
/// paints nothing again. Under Reduce Motion it goes as fast as the route goes.
///
/// ## Assumed: every page over a tab's root is one the router made
///
/// A page route pushed by hand on a branch's navigator is not expected. The
/// router would still match the tab's root under it, so the pill would be
/// built there at opacity 0 and with no guard. Plan 3B-8's `raw-page-route`
/// ban keeps such routes out of `lib/` (the review's M4, case 2).
///
/// ## A change heard during a build
///
/// The cover and the animation mostly change while the tree is being built: a
/// root page takes the cover as its tab is built, and a navigator that updates
/// its pages starts or reverses a route's animation as the shell is built. This
/// widget lies beside the tabs, not below them, so it may not be marked to
/// build then. In each of those builds the router has changed what it shows,
/// so the shell builds this widget again after the tabs, in the same pass, and
/// it looks again in `didUpdateWidget`. A change heard in a build also looks
/// again once that frame is done, and builds then only if the last build is
/// out of date: the chrome shown where it is not to be, or the other way
/// round, or faded with an opacity it no longer has. That is the case when
/// the tabs are built after this widget in a frame, as they are under a
/// `LayoutBuilder`. A change outside a build, a gesture or the animation's end
/// in a tick, rebuilds it at once.
class _ChromeFade extends StatefulWidget {
  const _ChromeFade({
    required this.cover,
    required this.atRoot,
    required this.child,
  });

  /// The shell's cover: the secondary animation of the tab's root route, and
  /// the gesture flag of its navigator.
  final TabRootCover cover;

  /// Whether the tab shows its root: the shell's own branch has no page over
  /// it, though one may still be leaving.
  final bool atRoot;

  /// The chrome layer, which the shell keeps.
  final Widget child;

  @override
  State<_ChromeFade> createState() => _ChromeFadeState();
}

class _ChromeFadeState extends State<_ChromeFade> {
  /// The page's opacity where the page transition fades it, of the route's
  /// value: the kit's page fade, on `NfMotion.standardCurve`. It is what the
  /// kit's builder reads for its fade (`NfPageTransitionsBuilder._fadeIn`),
  /// which has no public name.
  static final Animatable<double> _pageFade = CurveTween(
    curve: const NfMotion().standardCurve,
  );

  /// The curve the page fades out on after a predictive back commit, of 1
  /// minus the route's value: `Curves.easeInOutCubicEmphasized` over the first
  /// 400 ms of the commit's 450 (material_ui 1.11.0,
  /// `predictive_back_page_transitions_builder.dart:376-381`, `:546`).
  static const Curve _commitFade = Interval(
    0,
    400 / 450,
    curve: Curves.easeInOutCubicEmphasized,
  );

  /// The animation it follows: the cover's, as it last looked.
  Animation<double>? _animation;

  /// The gesture flag it follows: the cover's, as it last looked.
  ValueListenable<bool>? _gestures;

  /// Whether the theme's page transition slides the page, as Cupertino's
  /// does, rather than fading it, as the kit's does.
  bool _slides = false;

  /// The slide's curve over [_animation], made while the page slides, which
  /// latches each run's direction.
  CurvedAnimation? _slide;

  /// Whether a back gesture is in progress, by the flag as it last heard it.
  bool _inGesture = false;

  /// Whether the animation had left its start, not dismissed, as the gesture
  /// in progress began: the gesture is on the page over the root, whose
  /// animation the root's is (Ruling 3B-71, R2). One dismissed then, a
  /// full-screen dialog's page's say, is no gesture's. A predictive back
  /// whose start event carries progress sets the route part way before the
  /// flag is raised, so "completed" would miss it.
  bool _leftStart = false;

  /// The route's value when it began to reverse under the gesture, as it pops:
  /// where the drag left it. Null before.
  double? _reversedAt;

  /// Whether the route, reversed under the gesture, then completed: Flutter
  /// starting it again from its end, as a commit does before it reverses
  /// once more.
  bool _restarted = false;

  /// The pill's opacity at a predictive back commit: where the drag left it.
  /// Null outside a commit.
  double? _commitFrom;

  /// The chrome's opacity while it is shown, by the path the page is drawn on
  /// now ([_shape]).
  Animation<double>? _opacity;

  /// Whether the last build showed the chrome.
  bool _builtShown = false;

  /// The opacity the last build faded the chrome with, while it showed it.
  Animation<double>? _builtOpacity;

  /// Whether a look once the frame is done is already asked for.
  bool _lookAfterFrame = false;

  @override
  void initState() {
    super.initState();
    widget.cover.addListener(_coverChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The routes draw a page with the builder the theme gives its platform
    // (`_PageTransitionsThemeTransitions`). Off the kit's, the page slides.
    final theme = Theme.of(context);
    final slides =
        theme.pageTransitionsTheme.builders[theme.platform]
            is! NfPageTransitionsBuilder;
    if (slides != _slides) {
      _slides = slides;
      _slide?.dispose();
      _slide = null;
      _shape();
    }
    _follow();
  }

  @override
  void didUpdateWidget(_ChromeFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.cover, oldWidget.cover)) {
      oldWidget.cover.removeListener(_coverChanged);
      widget.cover.addListener(_coverChanged);
    }
    // A root page may have taken the cover earlier in this build.
    _follow();
  }

  @override
  void dispose() {
    widget.cover.removeListener(_coverChanged);
    _unfollow();
    super.dispose();
  }

  /// Whether the chrome is to be shown: at a root, and away from one while the
  /// animation runs, or while a back gesture holds it short of its end. The
  /// flag is the navigator's, so a gesture on a page further up, which leaves
  /// the root's animation at its end, shows nothing, and so does one over a
  /// full-screen dialog's page, which leaves it dismissed and still: a gesture
  /// holds it short of its end only once it had left its start ([_leftStart]).
  bool get _shown {
    if (widget.atRoot) return true;
    final animation = _animation;
    if (animation == null) return false;
    return animation.isAnimating ||
        (_inGesture && _leftStart && !animation.isCompleted);
  }

  /// Follows the animation and the flag the cover holds now, if they are not
  /// the ones it followed.
  void _follow() {
    final animation = widget.cover.animation;
    final gestures = widget.cover.gestures;
    if (identical(animation, _animation) && identical(gestures, _gestures)) {
      return;
    }
    _unfollow();
    _animation = animation;
    _gestures = gestures;
    animation?.addStatusListener(_statusChanged);
    gestures?.addListener(_gestureChanged);
    _hearGesture();
    _shape();
  }

  /// Stops following the animation and the flag, and forgets a gesture.
  void _unfollow() {
    _animation?.removeStatusListener(_statusChanged);
    _gestures?.removeListener(_gestureChanged);
    _slide?.dispose();
    _slide = null;
    _inGesture = false;
    _forgetGesture();
  }

  /// Takes up the flag: as a gesture begins, it notes whether the animation
  /// had left its start, and as it ends, it forgets what it knew of it.
  void _hearGesture() {
    final inGesture = _gestures?.value ?? false;
    if (inGesture == _inGesture) return;
    _inGesture = inGesture;
    if (inGesture) {
      _leftStart = !(_animation?.isDismissed ?? true);
    } else {
      _forgetGesture();
    }
  }

  /// Forgets what it knew of a gesture: where the animation stood as it
  /// began, and what the route's statuses told: where it reversed, whether it
  /// started again, and a commit.
  void _forgetGesture() {
    _leftStart = false;
    _reversedAt = null;
    _restarted = false;
    _commitFrom = null;
  }

  /// Makes [_opacity] for the path the page is drawn on now.
  void _shape() {
    final animation = _animation;
    final from = _commitFrom;
    if (animation == null) {
      _opacity = null;
    } else if (from != null) {
      _opacity = Tween<double>(begin: from, end: 1)
          .chain(CurveTween(curve: _commitFade))
          .animate(ReverseAnimation(animation));
    } else if (_inGesture) {
      _opacity = ReverseAnimation(animation);
    } else if (_slides) {
      _opacity = ReverseAnimation(
        _slide ??= CurvedAnimation(
          parent: animation,
          curve: Curves.fastEaseInToSlowEaseOut,
          reverseCurve: Curves.fastEaseInToSlowEaseOut.flipped,
        ),
      );
    } else {
      _opacity = ReverseAnimation(_pageFade.animate(animation));
    }
  }

  void _coverChanged() {
    _follow();
    _lookAgain();
  }

  void _gestureChanged() {
    _hearGesture();
    _shape();
    _lookAgain();
  }

  /// Follows the route's statuses: under a gesture, reverse, then completed,
  /// then reverse is a predictive back commit, and the pill comes in from
  /// where the drag left it.
  void _statusChanged(AnimationStatus status) {
    if (_inGesture && _commitFrom == null) {
      final reversedAt = _reversedAt;
      switch (status) {
        // The route begins to reverse as the gesture pops it; it reverses
        // again, after Flutter started it again from its end, at a commit.
        case AnimationStatus.reverse:
          if (reversedAt == null) {
            _reversedAt = _animation!.value;
          } else if (_restarted) {
            _commitFrom = 1 - reversedAt;
            _shape();
          }
        case AnimationStatus.completed:
          if (reversedAt != null) _restarted = true;
        case AnimationStatus.forward || AnimationStatus.dismissed:
          break;
      }
    }
    _lookAgain();
  }

  /// Whether the last build is out of date: it showed the chrome and the
  /// chrome is not to be shown now, or the other way round, or it fades the
  /// chrome with an opacity it no longer has.
  bool get _stale =>
      _shown != _builtShown || (_shown && !identical(_opacity, _builtOpacity));

  /// Builds again when the last build is out of date ([_stale]): at once
  /// outside a build, and once the frame is done during one.
  void _lookAgain() {
    if (!_stale) return;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      setState(() {});
      return;
    }
    if (_lookAfterFrame) return;
    _lookAfterFrame = true;
    scheduler.addPostFrameCallback((_) {
      _lookAfterFrame = false;
      if (mounted && _stale) setState(() {});
    }, debugLabel: 'ChromeFade.lookAgain');
  }

  @override
  Widget build(BuildContext context) {
    final shown = _builtShown = _shown;
    _builtOpacity = shown ? _opacity : null;
    if (!shown) return const SizedBox.shrink();
    final away = !widget.atRoot;
    return FadeTransition(
      opacity: _opacity ?? kAlwaysCompleteAnimation,
      child: IgnorePointer(
        ignoring: away,
        child: ExcludeFocus(excluding: away, child: widget.child),
      ),
    );
  }
}

/// The room [chrome] takes from the page, from the window's edge: what the
/// page must clear (the class documentation of [AppShell] has the figures).
///
/// The bottom pill's is what the keyboard leaves of it: the room it takes with
/// no keyboard, less the keyboard's height, and never less than 0. The page is
/// above the keyboard and the pill is under it, so the page clears only the part
/// of the pill that sticks out above the keyboard (1E Ruling 47). The header of
/// a top pill lies below `viewPadding`. Only the bottom pill reads the
/// keyboard's insets.
/// With [hasBar] the bar over the bottom pill ([RemoteBar]) counts with it.
EdgeInsetsDirectional _footprint(
  BuildContext context,
  NavChrome chrome, {
  required bool hasBar,
}) {
  final sizes = context.nf.sizes;
  return switch (chrome) {
    NavChrome.bottomPill => EdgeInsetsDirectional.only(
      bottom: math.max(
        0.0,
        sizes.bottomLift(_safeBottom(context)) +
            sizes.bottomPill.height +
            (hasBar ? sizes.bottomGap + RemoteBar.heightOf(context) : 0) -
            MediaQuery.viewInsetsOf(context).bottom,
      ),
    ),
    NavChrome.landscapeTopPill ||
    NavChrome.iconTopPill ||
    NavChrome.labelledTopPill => EdgeInsetsDirectional.only(
      top: _topPillLine(context, chrome).$2,
    ),
    // The page keeps its own gutter from the start edge, and starts at the
    // board's content line.
    NavChrome.tvRail => EdgeInsetsDirectional.only(
      start: tvPx(_tvContentStart) - context.nf.spacing.gutter,
    ),
  };
}

/// Whether something plays on the device that this phone steers, which the bar over
/// the bottom pill shows. Only a phone's chrome asks.
final _hasRemoteBar = filmThereProvider.select((film) => film != null);

/// How far down the window the top pill of [chrome] starts, and where it ends:
/// its middle is on the line of the bar at every page's top.
(double, double) _topPillLine(BuildContext context, NavChrome chrome) {
  final sizes = context.nf.sizes;
  final safe = MediaQuery.viewPaddingOf(context).top;
  final middle = safe + sizes.barMiddle(chrome, safe: safe);
  final height = chrome == NavChrome.labelledTopPill
      ? sizes.topPillLabelled
      : sizes.topPillIcon;
  return (middle - height / 2, middle + height / 2);
}

/// The bottom safe inset as it is with no keyboard.
///
/// The pill reads the inset from `MediaQuery.padding`, and the engine takes from
/// it the safe inset that the keyboard covers and leaves that inset in
/// `viewPadding`: the inset is the larger of the two. (The engine never reports
/// a `padding` beyond `viewPadding`, but a test's fake may, and then `padding`
/// is the inset.)
double _safeBottom(BuildContext context) => math.max(
  MediaQuery.paddingOf(context).bottom,
  MediaQuery.viewPaddingOf(context).bottom,
);

/// How far the chrome layer reaches below the body that the `Scaffold` shortens
/// for the keyboard.
///
/// The keyboard takes `viewInsets.bottom` from the body, and from
/// `MediaQuery.padding` the safe inset it covers, and the pill goes by that
/// padding: with less of it the pill's own lift (`NfSizes.bottomLift`) is less,
/// or the same, as on iOS. So the layer is as much taller as the keyboard is
/// high, less what the lift has lost, and the pill stays where it was. It is 0
/// with no keyboard.
double _keyboardRoom(BuildContext context) {
  final lift = context.nf.sizes.bottomLift;
  final lost =
      lift(_safeBottom(context)) - lift(MediaQuery.paddingOf(context).bottom);
  return math.max(0.0, MediaQuery.viewInsetsOf(context).bottom - lost);
}
