import 'dart:async' show unawaited;

import 'package:go_router/go_router.dart' show GoRouter;
import 'package:nightfall/nightfall.dart' show FormFactor;
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        AppNavigator,
        ExtensionSystem,
        GridTarget,
        LibraryTab,
        PlayerLaunch,
        SettingsPage,
        TitleTarget;
import 'package:skystream/app/router/grid_links.dart' show gridLocation;
import 'package:skystream/app/router/library_links.dart'
    show kLibraryOverTitlePath, libraryOverTitleLocationOf;
import 'package:skystream/app/router/route_extra_codec.dart'
    show GridPushed, LibraryPushed, SettingsPushed, TitlePushed;
import 'package:skystream/app/router/routes.dart'
    show
        LibraryRoute,
        kCollectionsPath,
        kExploreSearchPath,
        kPlayerPath,
        kTitlePath;
import 'package:skystream/app/router/settings_location.dart'
    show
        kSettingsOverTitlePath,
        settingsLocationOf,
        settingsOverTitleLocationOf;
import 'package:skystream/app/router/settings_over_title.dart'
    show settingsOverTitleShows;
import 'package:skystream/app/router/settings_spelling.dart'
    show SettingsTwoPanes;
import 'package:skystream/app/router/title_links.dart' show titleLocation;
import 'package:skystream/app/shell/shell_branch_switcher.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/extensions/extensions.dart'
    show ExtensionHubPage, StremioPage, debridRowId;
import 'package:skystream/features/settings/settings.dart' show SettingsNote;

/// The app's [AppNavigator] on go_router: what a feature's `goTab`,
/// `openPlayer`, `openTitle`, `openGrid`, `openSettings` and `openLibrary`
/// become, so that a feature names no route and no router.
///
/// `navigationOverrides()` supplies it to `appNavigatorProvider`.
class GoRouterAppNavigator implements AppNavigator {
  GoRouterAppNavigator(
    this._router,
    this._switcher,
    this._note,
    this._twoPanes,
    this._chooseLibraryTab,
  );

  final GoRouter _router;
  final ShellBranchSwitcher _switcher;

  /// What [openSettings] leaves for Settings.
  final SettingsNote _note;

  /// Which windows show Settings in two panes.
  final SettingsTwoPanes _twoPanes;

  /// Chooses the tab Library shows.
  final void Function(LibraryTab tab) _chooseLibraryTab;

  /// Chooses the tab as a tap on it does ([ShellBranchSwitcher.goTab]): another
  /// tab comes back with its pages, and the tab showing goes back to its first
  /// page.
  @override
  void goTab(AppDestination d) => _switcher.goTab(d, _router);

  /// Goes to the tab's own location, which switches the shell to it. A tab has
  /// one location, so a `go` is allowed.
  @override
  void openTab(AppDestination d) => _router.go(d.path);

  /// Pushes the player over the shell, with [launch] as the route's extra. The
  /// future completes when the player is popped, and stays pending if a `go`
  /// removes it: go_router's `push` completes only for a pop of its own route,
  /// and a `go`, a tab chosen or a link replaces the stack without one.
  ///
  /// The player is pushed and never reached by `go`. A `go` to a route beside
  /// the shell replaces the shell by it: the shell stays mounted under the
  /// player's fade, and a `go` back into a tab within that time mounts the
  /// shell's one `GlobalKey` twice. A push leaves the shell and every tab's
  /// pages as they are, so closing the player returns to the page that opened
  /// it (1E Ruling 43). The launch has to travel as the extra: a `/player`
  /// without one is sent to the Default Home Screen tab.
  @override
  Future<void> openPlayer(PlayerLaunch launch) =>
      _router.push<void>(kPlayerPath, extra: launch);

  /// Pushes [target]'s title page over the shell, on the root navigator, with
  /// the target in its location and [TitlePushed] as its extra (Ruling 2J-2),
  /// which carries [autoPlay] (Ruling 3B-6). The future completes when the
  /// page is popped, and stays pending if a `go` removes it, as
  /// [openPlayer]'s does.
  ///
  /// The page is pushed and never reached by `go`, for the player's reason. A
  /// push also keys each page anew, so a title opened again is a page of its
  /// own (1E Ruling 40). The marker has to travel as the extra: a `/title`
  /// without it is sent to the Default Home Screen tab, and its title is
  /// pushed over that tab.
  ///
  /// The flag rides the marker and never the location, which is
  /// `titleLocation(target)` whatever it is (Ruling 3B-33, M5): a page the app
  /// brings back is rebuilt from its location and a marker saved without the
  /// flag (`AppRouteExtraCodec`), so it never plays.
  @override
  Future<void> openTitle(TitleTarget target, {bool autoPlay = false}) =>
      _router.push<void>(
        titleLocation(target),
        extra: TitlePushed(autoPlay: autoPlay),
      );

  /// Pushes [target]'s grid page on the tab showing, in that tab's navigator,
  /// with the target in its location (`gridLocation`) and [GridPushed] as its
  /// extra (Ruling 3B-5). The future completes when the page is popped, and
  /// stays pending if a `go` removes it, as [openPlayer]'s does.
  ///
  /// Where the push goes is read from the router's top route, its
  /// `matchedLocation`:
  /// - `/title`, `/player`, or a page of Settings or Library over a title: a
  ///   route covers the shell, and the grid's tab is not the one on show;
  /// - otherwise the page belongs to the tab of that location, and only Home,
  ///   Search and Explore have a grid route.
  ///
  /// Anywhere else nothing is pushed: the refusal is logged as a warning by
  /// its reason and the target's kind, never a field of the target, which a
  /// later kind may fill with a provider's own ids (rule 3), and the future
  /// is complete at once. A grid may be pushed on a grid of the same tab.
  ///
  /// A target that its own location can't carry back, one that
  /// `GridTarget.fromQuery(target.toQuery())` reads as no grid, as a provider
  /// section with a blank provider or section, is refused the same way,
  /// wherever the push would go: its page would read its location as no grid
  /// and leave at once (Ruling 3B-66, M5).
  ///
  /// An overlay is the caller's to close before it opens a grid: the kit's
  /// menus pop with their value first, and a route with no page is not the
  /// router's to see.
  @override
  Future<void> openGrid(GridTarget target) {
    final matched = _router.state.matchedLocation;
    final tab = AppDestination.fromPath(matched);
    final refused = GridTarget.fromQuery(target.toQuery()) == null
        ? 'its location names no grid'
        : switch (matched) {
            kTitlePath => 'a title page covers the shell',
            kPlayerPath => 'the player covers the shell',
            kSettingsOverTitlePath => 'a page of Settings covers the shell',
            kLibraryOverTitlePath => 'Library covers the shell',
            _ when matched.startsWith('$kLibraryOverTitlePath/') =>
              'Library covers the shell',
            _ => switch (tab) {
              AppDestination.home ||
              AppDestination.search ||
              AppDestination.explore => null,
              AppDestination.library ||
              AppDestination.settings => '${tab.name} has no grid',
            },
          };
    if (refused != null) {
      talker.warning('openGrid refused: $refused (${target.runtimeType})');
      return Future<void>.value();
    }
    return _router.push<void>(
      gridLocation(tab, target),
      extra: const GridPushed(),
    );
  }

  /// Pushes Explore's search on Explore's navigator, over Explore's own page.
  /// The location in hand says whether that page is on top: with any other on
  /// it, the search itself among them, nothing is pushed.
  @override
  Future<void> openExploreSearch() {
    final explore = AppDestination.explore.path;
    if (_router.state.matchedLocation != explore) return Future<void>.value();
    return _router.push<void>('$explore/$kExploreSearchPath');
  }

  @override
  Future<void> openCollection(String id) {
    final library = _router.state.matchedLocation;
    final isOverTitle = library == kLibraryOverTitlePath;
    if (!isOverTitle && library != AppDestination.library.path) {
      return Future<void>.value();
    }
    return _router.push<void>(
      '$library/$kCollectionsPath/${Uri.encodeComponent(id)}',
      extra: isOverTitle ? const LibraryPushed() : null,
    );
  }

  /// Opens [page], over the title page when there is one (Ruling 2J-3 as it was
  /// changed on 27 December 2026): the title stays below as it is, and Back
  /// closes the page. Under the player it is a `go` as from everywhere else, and
  /// drops both.
  ///
  /// Elsewhere it goes to [page]'s place in the Settings branch, which switches
  /// the shell to Settings. A page under Settings has one location, whoever opens
  /// it, so `go` is allowed (1E Ruling 40).
  ///
  /// A `go` to a place builds the branch's stack of the pages that lead to it,
  /// so Back climbs to Settings (Ruling 3B-7). In a window with two panes the
  /// place is a page beside the list: the location says so from the start, and
  /// the note ([SettingsNote]) brings the focus into that page.
  @override
  void openSettings(SettingsPage page) {
    final isOverTitle = _isOverTitle;
    // A page over a title stands alone in every window.
    final twoPanes = !isOverTitle && _twoPanesHere;
    final place = switch (page) {
      SettingsPage.root => null,
      // The four systems stand in Settings' own list, each with what is in it,
      // and the note brings the first of them into sight. Beside a page that
      // list is there anyway, and the first system's page with it.
      SettingsPage.extensions when !twoPanes => null,
      SettingsPage.extensions ||
      SettingsPage.skystream ||
      SettingsPage.addRepository => SettingsPlace.tryParse('skystream'),
      SettingsPage.profiles => SettingsPlace.tryParse('profiles'),
      SettingsPage.accounts ||
      SettingsPage.accountsDebrid => SettingsPlace.tryParse('accounts'),
      SettingsPage.backup => SettingsPlace.tryParse('backup'),
      SettingsPage.remote => SettingsPlace.tryParse('remote'),
      SettingsPage.integrations => SettingsPlace.tryParse('integrations'),
      SettingsPage.network => SettingsPlace.tryParse('network'),
      SettingsPage.cloudstream => SettingsPlace.tryParse('cloudstream'),
      SettingsPage.nuvio => SettingsPlace.tryParse('nuvio'),
      SettingsPage.stremio ||
      SettingsPage.stremioDiscover => SettingsPlace.tryParse('stremio'),
    };
    void leaveIn(SettingsNote note) => note.leave(
      place,
      section: page == SettingsPage.extensions && place == null
          ? ExtensionSystem.skystream.name
          : null,
      row: switch (page) {
        SettingsPage.accountsDebrid => debridRowId,
        SettingsPage.addRepository => ExtensionHubPage.addRow,
        SettingsPage.stremio => StremioPage.addonsRow,
        SettingsPage.stremioDiscover => StremioPage.discoverRow,
        _ => null,
      },
    );
    if (isOverTitle) return _openOverTitle(place, leaveIn);
    leaveIn(_note);
    _router.go(settingsLocationOf(place, twoPanes: twoPanes));
  }

  /// Pushes the page at [place], or the list for null, with a note of its own,
  /// which [leaveIn] writes: the Settings tab's stays as it is. The page that is
  /// on top already isn't laid over itself, and is only told.
  void _openOverTitle(
    SettingsPlace? place,
    void Function(SettingsNote note) leaveIn,
  ) {
    if (_router.state.extra case SettingsPushed(:final note)
        when settingsOverTitleShows(_router, place)) {
      return leaveIn(note);
    }
    final note = SettingsNote();
    leaveIn(note);
    unawaited(
      _router.push<void>(
        settingsOverTitleLocationOf(place),
        extra: SettingsPushed(note),
      ),
    );
  }

  /// Whether a title page is over the shell, with no player on top.
  bool get _isOverTitle =>
      _router.routerDelegate.currentConfiguration.matches.any(
        (match) => match.matchedLocation == kTitlePath,
      ) &&
      _router.state.matchedLocation != kPlayerPath;

  /// Whether the window shows Settings in two panes now.
  bool get _twoPanesHere {
    final context = _router.routerDelegate.navigatorKey.currentContext;
    final formFactor = context == null ? null : FormFactor.peek(context);
    return formFactor != null && _twoPanes(formFactor);
  }

  /// Opens Library on [tab], over the title page when there is one, as
  /// [openSettings] opens its page: the title stays below as it is, the Library
  /// tab stays as it was left, and Back closes the page. Under the player it is a
  /// `go` as from everywhere else, and drops both.
  ///
  /// Elsewhere it chooses [tab] and goes to Library's location, which switches
  /// the shell to it. As with [openTab], a `go` is allowed.
  @override
  void openLibrary(LibraryTab tab) {
    if (_isOverTitle) {
      return unawaited(
        _router.push<void>(
          libraryOverTitleLocationOf(tab),
          extra: const LibraryPushed(),
        ),
      );
    }
    _chooseLibraryTab(tab);
    _router.go(const LibraryRoute().location);
  }
}
