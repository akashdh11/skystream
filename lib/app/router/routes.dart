import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Consumer;
import 'package:go_router/go_router.dart';
import 'package:nightfall/nightfall.dart'
    show FormFactor, KeyEntryFocus, NfMotion;
import 'package:sky_core/sky_core.dart' show AppDestination, PlayerLaunch;
import 'package:skystream/app/router/app_page.dart';
import 'package:skystream/app/router/grid_links.dart' show gridTargetOf;
import 'package:skystream/app/router/grid_route_host.dart';
import 'package:skystream/app/router/library_links.dart'
    show kLibraryOverTitlePath, libraryTabIn;
import 'package:skystream/app/router/player_route_host.dart';
import 'package:skystream/app/router/settings_location.dart';
import 'package:skystream/app/router/settings_route_host.dart';
import 'package:skystream/app/router/settings_spelling.dart';
import 'package:skystream/app/router/title_links.dart' show titleTargetOf;
import 'package:skystream/app/router/route_extra_codec.dart'
    show SettingsPushed, TitlePushed;
import 'package:skystream/app/router/title_route_host.dart';
import 'package:skystream/app/settings/settings_tree_provider.dart';
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/back_on_dismiss.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:skystream/app/shell/tab_memory.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;
import 'package:skystream/features/explore/explore.dart';
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/library/library.dart';
import 'package:skystream/features/search/search.dart';
import 'package:skystream/features/settings/settings.dart';

part 'routes.g.dart';

/// Where the player route sits. Other layers compare a location against this,
/// and a test pins it to `PlayerRoute.location`.
const String kPlayerPath = '/player';

/// Where the title route sits, a root route beside the shell: a title page's
/// location is this path with its target as the query (`titleLocation`).
const String kTitlePath = '/title';

/// Where a grid page sits under the root of each tab that has one, Home,
/// Search and Explore: a grid page's location is its tab's path, then this,
/// with its target as the query (`gridLocation`, Ruling 3B-3).
const String kGridPath = 'grid';

/// Where Explore's own search sits under Explore's root (plan 3S, decision
/// 26).
const String kExploreSearchPath = 'search';

/// The path of the collections' pages, under Library's: each has its id behind it.
const String kCollectionsPath = 'collection';

/// Where the pages of Settings sit under its list, one path a level (plan 6A,
/// R1): a section, a page of it, and a page of that one.
///
/// A parameter takes what a part of a `SettingsPlace` can be and nothing else.
/// go_router decodes a parameter as it matches a location, before any redirect,
/// and throws for an escape that is no text, `/settings/%FF`: here such a
/// location matches no page, and the redirect sends it on (`settingsLocation`).
const String kSettingsSectionPath = ':section([a-z0-9-]+)';
const String kSettingsPagePath = ':page([a-z0-9-]+)';
const String kSettingsSubPath = ':sub([a-z0-9-]+)';

/// The page of a route: a Material page ([AppPage]), with the arguments that
/// go_router's own Material builder passes, around what [builder] makes.
///
/// go_router 18.1.3 builds a route's page by the kind of app above it, and it
/// recognises this app's `MaterialApp`, which is `package:material_ui`'s (plan
/// 2U): a route that gives only a widget gets the same Material page, with the
/// theme's page transitions (spec §6; 1E Ruling 34). Every route but the player's,
/// which fades, still builds its page here, for what go_router's lacks: its answer
/// to a back gesture ([AppPage]), and, for a route of [NfRoutePage], its answer to
/// the dismiss key, `BackOnDismiss` (1E Ruling 54).
///
/// [builder] runs inside the page, as go_router's own builder does, so its
/// context is the page's and not the navigator's: `ModalRoute.of` finds the
/// page's own route.
///
/// [key] names the page: go_router's own key for [state], unless a route has
/// pages that share one ([NfRoutePage.keyOf]). What the system keeps of the page
/// while the app is closed goes by [restorationId], which is the key too, unless
/// the key is another one each time the app starts, as the shell's is.
AppPage _materialPage(
  GoRouterState state,
  WidgetBuilder builder, {
  ValueKey<String>? key,
  String? restorationId,
}) => AppPage(
  key: key ?? state.pageKey,
  name: state.name ?? state.path,
  arguments: _arguments(state),
  restorationId: restorationId ?? (key ?? state.pageKey).value,
  child: Builder(builder: builder),
);

/// The arguments go_router's own Material builder gives a page: the path
/// parameters, then the query's.
///
/// A link's query may not decode: a percent-escape that is no UTF-8, such as
/// `skystreamapp://open/library?x=%FF`, parses, and Android's filter admits it,
/// but Dart throws a `FormatException` as it decodes the query. Thrown here, it
/// would replace the navigator with an error, cold and warm. Such a page gets
/// the path parameters alone (1E Ruling 55).
Map<String, String> _arguments(GoRouterState state) {
  try {
    return <String, String>{
      ...state.pathParameters,
      ...state.uri.queryParameters,
    };
  } on FormatException {
    return <String, String>{...state.pathParameters};
  }
}

/// Gives a route data class its page: an [AppPage] around what `build`
/// makes (1E Ruling 34), under the page's own answer to the dismiss key, a
/// keyboard's Back (`BackOnDismiss`, 1E Ruling 54).
///
/// Every route data class mixes this in; the player's gives itself another page.
/// A class that forgets it still works, and go_router's page fades and can be swiped back,
/// but a back gesture closes it under a dialog too ([AppPage]), and Esc in a text
/// field on it goes nowhere. The
/// shell's own page is built by [AppShellRouteData] and does not have the
/// answer: the TV rail is part of it, and Esc there is `BackShortcuts`'.
mixin NfRoutePage on GoRouteData {
  /// The key of the route's page at [state], which its `TabPage` has too.
  ///
  /// go_router's own, unless the route is reached by `go` with a parameter: it
  /// keys such a page by its path with the parameter unfilled, so all of them
  /// would be one page, with one scroll and one focus memory.
  ValueKey<String> keyOf(GoRouterState state) => state.pageKey;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) =>
      _materialPage(
        state,
        (context) =>
            BackOnDismiss(child: KeyEntryFocus(child: build(context, state))),
        key: keyOf(state),
      );
}

/// The shell of the five tabs, with the tabs as its branches in the order of
/// `AppDestination`: Home, Search, Explore, Library and Settings. The player
/// is a route of its own, on the root navigator over the shell.
///
/// Each branch has a navigator of its own, so its stack of pages is kept while
/// another tab shows. The container mounts the navigator of the current tab
/// only (`CurrentTabContainer`).
@TypedStatefulShellRoute<AppShellRouteData>(
  branches: [
    TypedStatefulShellBranch<HomeBranchData>(
      routes: [
        TypedGoRoute<HomeRoute>(
          path: '/home',
          routes: [TypedGoRoute<HomeGridRoute>(path: kGridPath)],
        ),
      ],
    ),
    TypedStatefulShellBranch<SearchBranchData>(
      routes: [
        TypedGoRoute<SearchRoute>(
          path: '/search',
          routes: [TypedGoRoute<SearchGridRoute>(path: kGridPath)],
        ),
      ],
    ),
    TypedStatefulShellBranch<ExploreBranchData>(
      routes: [
        TypedGoRoute<ExploreRoute>(
          path: '/explore',
          routes: [
            TypedGoRoute<ExploreGridRoute>(path: kGridPath),
            TypedGoRoute<ExploreSearchRoute>(path: kExploreSearchPath),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<LibraryBranchData>(
      routes: [
        TypedGoRoute<LibraryRoute>(
          path: '/library',
          routes: [
            TypedGoRoute<CollectionRoute>(path: '$kCollectionsPath/:id'),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<SettingsBranchData>(
      routes: [
        TypedGoRoute<SettingsRoute>(
          path: '/settings',
          routes: [
            TypedGoRoute<SettingsSectionRoute>(
              path: kSettingsSectionPath,
              routes: [
                TypedGoRoute<SettingsPageRoute>(
                  path: kSettingsPagePath,
                  routes: [
                    TypedGoRoute<SettingsSubRoute>(path: kSettingsSubPath),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
)
class AppShellRouteData extends StatefulShellRouteData {
  const AppShellRouteData();

  /// The id under which the shell saves its state, with its branches' ids below
  /// it.
  static const String $restorationScopeId = 'shell';

  /// Builds the container of the tabs: the one that mounts the current tab's
  /// navigator and none other.
  static Widget $navigatorContainerBuilder(
    BuildContext context,
    StatefulNavigationShell navigationShell,
    List<Widget> children,
  ) =>
      CurrentTabContainer(navigationShell: navigationShell, children: children);

  @override
  Widget builder(
    BuildContext context,
    GoRouterState state,
    StatefulNavigationShell navigationShell,
  ) => AppShell(navigationShell: navigationShell);

  /// The shell's page, an [AppPage] as every route's is (1E Ruling 34).
  ///
  /// It is restored under the shell's own id. go_router's key for it is made of
  /// the route's `hashCode`, which is another one in each run of the app, and
  /// what the pages in the tabs keep, such as where a list stood, would not be
  /// found again below it.
  @override
  Page<void> pageBuilder(
    BuildContext context,
    GoRouterState state,
    StatefulNavigationShell navigationShell,
  ) => _materialPage(
    state,
    (context) => builder(context, state, navigationShell),
    restorationId: $restorationScopeId,
  );
}

/// The Home tab's branch.
class HomeBranchData extends StatefulShellBranchData {
  const HomeBranchData();

  static const String $restorationScopeId = 'branch-home';
}

/// The Search tab's branch.
class SearchBranchData extends StatefulShellBranchData {
  const SearchBranchData();

  static const String $restorationScopeId = 'branch-search';
}

/// The Explore tab's branch.
class ExploreBranchData extends StatefulShellBranchData {
  const ExploreBranchData();

  static const String $restorationScopeId = 'branch-explore';
}

/// The Library tab's branch.
class LibraryBranchData extends StatefulShellBranchData {
  const LibraryBranchData();

  static const String $restorationScopeId = 'branch-library';
}

/// The Settings tab's branch: its list, and the pages of its tree.
class SettingsBranchData extends StatefulShellBranchData {
  const SettingsBranchData();

  static const String $restorationScopeId = 'branch-settings';
}

// Every route under the shell builds its screen inside a TabPage with its page
// key, a pushed page's as well as a tab's root, so that the scroll of a list on
// it outlives a switch of tabs (TabMemory). The five tab roots say they are
// (`root: true`): a root keeps the shell's insets and hands the chrome its
// route's animation, and every other page is a pushed one, with zero insets
// (Rulings 3B-15 and 3B-16).

/// The Home tab's root.
class HomeRoute extends GoRouteData with $HomeRoute, NfRoutePage {
  const HomeRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: state.pageKey,
    root: true,
    tab: AppDestination.home,
    child: const HomeScreen(),
  );
}

/// The Search tab's root.
class SearchRoute extends GoRouteData with $SearchRoute, NfRoutePage {
  const SearchRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: state.pageKey,
    root: true,
    tab: AppDestination.search,
    child: const SearchScreen(),
  );
}

/// The Explore tab's root.
class ExploreRoute extends GoRouteData with $ExploreRoute, NfRoutePage {
  const ExploreRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: state.pageKey,
    root: true,
    tab: AppDestination.explore,
    child: const ExploreScreen(),
  );
}

/// The Library tab's root.
class LibraryRoute extends GoRouteData with $LibraryRoute, NfRoutePage {
  const LibraryRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: state.pageKey,
    root: true,
    tab: AppDestination.library,
    child: const LibraryScreen(),
  );
}

/// The page of one of the person's collections, `/library/collection/<id>`, pushed
/// on Library's navigator (`AppNavigator.openCollection`).
class CollectionRoute extends GoRouteData with $CollectionRoute, NfRoutePage {
  const CollectionRoute({required this.id});

  /// The collection's id.
  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: state.pageKey,
    child: CollectionPage(id: id),
  );
}

/// The Settings tab's root: the list of its sections, over the app's tree
/// (`settingsTreeProvider`), and in a window with room for two panes the page of
/// one of them beside it (`settingsTwoPanesProvider`).
///
/// There the page's place is in the query, `/settings?at=app/developer`, and the
/// tab has this one page (plan 6A, R1). It is read with
/// `settingsPlaceIn` and isn't a parameter of this class: go_router_builder
/// decodes a parameter as it builds the page, and a link's query may hold an
/// escape that is no text, which would throw there.
class SettingsRoute extends GoRouteData with $SettingsRoute, NfRoutePage {
  const SettingsRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: state.pageKey,
    root: true,
    child: Consumer(
      builder: (context, ref, _) {
        final twoPanes = ref.watch(settingsTwoPanesProvider)(
          FormFactor.of(context),
        );
        return SettingsScreen(
          tree: ref.watch(settingsTreeProvider),
          // The whole location, with the page beside the list or over it.
          open: settingsPlaceIn(state.uri),
          twoPanes: twoPanes,
          note: ref.watch(settingsNoteProvider),
          onGo: (place) =>
              context.go(settingsLocationOf(place, twoPanes: twoPanes)),
        );
      },
    ),
  );
}

/// A page of Settings' tree at its place, `/settings/<section>` and one part
/// more for each page opened from there (plan 6A, R1).
///
/// It is reached by `go`, and the pages it was opened from lie under it. An
/// address that the tree has nothing for never gets this far: the router sends
/// it to the nearest one it has (`settingsLocation`).
///
/// One path stands for many pages, so the page goes by its own location and not
/// by go_router's key ([keyOf]): two sections share no page, no scroll and no
/// focus memory. That holds because nobody pushes one; a page pushed twice
/// would have one key.
///
/// go_router_builder wants a class for each place in the table: this base
/// builds the page for all three.
sealed class SettingsPlaceRoute extends GoRouteData with NfRoutePage {
  const SettingsPlaceRoute();

  @override
  ValueKey<String> keyOf(GoRouterState state) =>
      ValueKey<String>(state.matchedLocation);

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: keyOf(state),
    child: switch (SettingsPlace.tryParse(
      state.matchedLocation.substring(kSettingsPath.length + 1),
    )) {
      final place? => Consumer(
        builder: (context, ref, _) => SettingsPlacePage(
          tree: ref.watch(settingsTreeProvider),
          place: place,
          onGo: (place) => context.go(settingsLocationOf(place)),
          note: ref.watch(settingsNoteProvider),
        ),
      ),
      null => const SizedBox.shrink(),
    },
  );
}

/// A section's own page, `/settings/general`.
final class SettingsSectionRoute extends SettingsPlaceRoute
    with $SettingsSectionRoute {
  const SettingsSectionRoute({required this.section});

  /// The section's id.
  final String section;
}

/// A page opened from a section's, `/settings/app/developer`.
final class SettingsPageRoute extends SettingsPlaceRoute
    with $SettingsPageRoute {
  const SettingsPageRoute({required this.section, required this.page});

  /// The section's id.
  final String section;

  /// The page's.
  final String page;
}

/// A page opened from that one, `/settings/app/developer/logs`.
final class SettingsSubRoute extends SettingsPlaceRoute with $SettingsSubRoute {
  const SettingsSubRoute({
    required this.section,
    required this.page,
    required this.sub,
  });

  /// The section's id.
  final String section;

  /// The id of the page it was opened from.
  final String page;

  /// The page's.
  final String sub;
}

/// A grid page, `<tab>/grid?…`: a whole list, as a View all, a catalog or a
/// search's section opens it, pushed on its tab's navigator with the target
/// in its query (Rulings 3B-3 and 3B-4). The page belongs to the tab, as any
/// page opened in it does (D3): the tab keeps it across a switch, and Back
/// returns to the page that opened it.
///
/// It is pushed, through `AppNavigator.openGrid`, with the extra `GridPushed`,
/// and never reached by `go`: a `go` keys a page by its path pattern, so two
/// grids would share one page and its memory (1E Rulings 40 and 41). A link or
/// a stray `go`, which carries no `GridPushed`, never gets this far: the router
/// sends it to its tab's root, with nothing pushed (`gridLinkRedirect`). A
/// restored grid page is a pushed one, and comes back from its location.
///
/// go_router_builder writes one mixin for each class it places, with that
/// place's location, so one class cannot sit under three tabs: each tab has a
/// class of its own, [HomeGridRoute], [SearchGridRoute] and
/// [ExploreGridRoute], and this base builds the page for all three. The routes
/// have no fields: the page reads its target from its query, as a restore has
/// it. A query with no target leaves the page (`GridRouteHost`).
sealed class GridRoute extends GoRouteData with NfRoutePage {
  const GridRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: state.pageKey,
    child: GridRouteHost(target: gridTargetOf(state)),
  );
}

/// Home's grid page, `/home/grid?…`.
final class HomeGridRoute extends GridRoute with $HomeGridRoute {
  const HomeGridRoute();
}

/// Search's grid page, `/search/grid?…`.
final class SearchGridRoute extends GridRoute with $SearchGridRoute {
  const SearchGridRoute();
}

/// Explore's grid page, `/explore/grid?…`.
final class ExploreGridRoute extends GridRoute with $ExploreGridRoute {
  const ExploreGridRoute();
}

/// Explore's own search, `/explore/search`, pushed on Explore's tab through
/// `AppNavigator.openExploreSearch` (plan 3S, decision 26). The page belongs to
/// the tab, as a grid page does: the tab keeps it across a switch, and Back
/// returns to Explore.
///
/// The location holds nothing of what a person types or finds: the page keeps
/// that in memory ([ExploreSearchPage]). So a link that lands here opens an
/// empty search over Explore, and a restored page starts empty.
final class ExploreSearchRoute extends GoRouteData
    with NfRoutePage, $ExploreSearchRoute {
  const ExploreSearchRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      TabPage(pageKey: state.pageKey, child: const ExploreSearchPage());
}

/// The player, `/player`, on the root navigator over the shell.
///
/// [$extra] is what the player opens with, and a route that is pushed has it.
/// A route that was restored has none: the router saves a launch as a marker
/// only (`AppRouteExtraCodec`), so the host builds no player for it and pops
/// back to the page under it (`PlayerRouteHost`). A link or a `go` to `/player`
/// without a launch never gets this far: the router sends it to the Default
/// Home Screen tab before any page is built (`buildAppRouter`, 1E Ruling 43).
///
/// A `go` with a launch does get this far, and it replaces the shell, which
/// stays mounted under the player's fade; a `go` back into a tab within that
/// time mounts the shell's one `GlobalKey` twice. So the player is pushed,
/// through `AppNavigator.openPlayer`, and never reached by `go`:
/// `PlayerRoute($extra: launch).go(context)` is not for use.
///
/// ## Its page
///
/// It fades in and out on every system, iOS and macOS too, and the page under it
/// stands still (the owner, 27 December 2026: from a title's page into its film
/// everything goes on where it is). A slide would carry the title's picture and
/// Back away, which the player has in the same place. With less motion it is there
/// at once, and gone at once.
@TypedGoRoute<PlayerRoute>(path: kPlayerPath)
class PlayerRoute extends GoRouteData with $PlayerRoute, NfRoutePage {
  const PlayerRoute({this.$extra});

  final PlayerLaunch? $extra;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    const motion = NfMotion();
    final length = NfMotion.reduced(context) ? Duration.zero : motion.pageFade;
    return CustomTransitionPage<void>(
      key: state.pageKey,
      name: state.name ?? state.path,
      arguments: _arguments(state),
      restorationId: state.pageKey.value,
      transitionDuration: length,
      reverseTransitionDuration: length,
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: animation.drive(CurveTween(curve: motion.standardCurve)),
        child: child,
      ),
      child: Builder(
        builder: (context) => BackOnDismiss(child: build(context, state)),
      ),
    );
  }

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      PlayerRouteHost(launch: $extra);
}

/// A title page, `/title?…`, on the root navigator over the shell, with the
/// target in its query (Ruling 2J-2).
///
/// It is pushed, through `AppNavigator.openTitle`, with the extra
/// `TitlePushed`, and never reached by `go`, for the player's reason: a `go`
/// to a route beside the shell replaces the shell (1E Ruling 43). A link or a
/// stray `go`, which carries no `TitlePushed`, never gets this far: the router
/// sends it to the Default Home Screen tab, and pushes its title over that tab
/// after the frame (`titleLinkRedirect`). A restored title page is a pushed
/// one, and comes back from its location.
///
/// The route has no fields: the page reads its target from its query, as a
/// restore has it. A query with no target leaves the page
/// (`TitleRouteHost`).
@TypedGoRoute<TitleRoute>(path: kTitlePath)
class TitleRoute extends GoRouteData with $TitleRoute, NfRoutePage {
  const TitleRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => TitleRouteHost(
    target: titleTargetOf(state),
    autoPlay: switch (state.extra) {
      TitlePushed(:final autoPlay) => autoPlay,
      _ => false,
    },
  );
}

/// A page of Settings over a title page, `/title-settings?at=…`, on the root
/// navigator, with its place in its query, or the list of the sections with
/// none (line 2 of the 3.0.1 list; Ruling 2J-3 as it was changed).
///
/// The Settings tab's own locations can't be pushed: each would bring the shell
/// with it a second time. So this is a route beside it. It is pushed, through
/// `AppNavigator.openSettings` and by each such page for the next one, with the
/// extra `SettingsPushed`, and never reached by `go`. A link or a stray `go`
/// lands on the same page in the Settings tab (`buildAppRouter`). A restored
/// one is a pushed page, and comes back from its location. What an extension page
/// opens beside itself is in the location, and no page more.
///
/// go_router's key names the page, another one for each push. The tab may have
/// the same page open below, with the same stops: the focus engine knows each by
/// its page's key, and so does what it remembers.
@TypedGoRoute<SettingsOverTitleRoute>(path: kSettingsOverTitlePath)
class SettingsOverTitleRoute extends GoRouteData
    with $SettingsOverTitleRoute, NfRoutePage {
  const SettingsOverTitleRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => SettingsRouteHost(
    place: settingsPlaceOverTitle(state.uri),
    note: switch (state.extra) {
      SettingsPushed(:final note) => note,
      _ => SettingsNote(),
    },
  );
}

/// Library over a title page, `/title-library?tab=…`, on the root navigator, with
/// the tab it opens on in its query (line 8 of titles' list for 3.0).
///
/// The Library tab's own location can't be pushed, as Settings' can't
/// ([SettingsOverTitleRoute]), so this is a route beside it. It is pushed,
/// through `AppNavigator.openLibrary`, with the extra `LibraryPushed`, and never
/// reached by `go`. A link or a stray `go` lands in the Library tab
/// (`libraryOverTitleRedirect`). A restored one is a pushed page, and comes back
/// from its location.
@TypedGoRoute<LibraryOverTitleRoute>(path: kLibraryOverTitlePath)
class LibraryOverTitleRoute extends GoRouteData
    with $LibraryOverTitleRoute, NfRoutePage {
  const LibraryOverTitleRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      LibraryOverPage(tab: libraryTabIn(state));
}

/// The page of a collection over Library over a title page,
/// `/title-library/collection/<id>`: what [CollectionRoute] is in the Library tab.
/// It is pushed and comes back as [LibraryOverTitleRoute] does.
@TypedGoRoute<CollectionOverTitleRoute>(
  path: '$kLibraryOverTitlePath/$kCollectionsPath/:id',
)
class CollectionOverTitleRoute extends GoRouteData
    with $CollectionOverTitleRoute, NfRoutePage {
  const CollectionOverTitleRoute({required this.id});

  /// The collection's id.
  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      CollectionPage(id: id);
}
