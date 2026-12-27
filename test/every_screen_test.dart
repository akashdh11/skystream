// Plan 7C, Task 3: the same questions to every screen (`askScreens`), and no
// route without them. The settings are asked in `every_setting_test.dart`.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async' show StreamController, unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRoute, RouteBase;
import 'package:sky_core/sky_core.dart'
    show
        LibraryTab,
        MultimediaContentType,
        ProviderSectionGrid,
        SettingsPage,
        StremioTitle,
        TmdbKind;
import 'package:sky_data/sky_data.dart' show BookmarkStore, TitleCollection;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/app/router/routes.dart' show $appRoutes;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders;
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/explore/application/explore_catalogs.dart'
    show CatalogRowFailed, CatalogRowShown;
import 'package:skystream/features/library/application/downloads_list.dart'
    show ShowEntry;
import 'package:skystream/features/library/application/library_collections.dart'
    show collectionTitlesProvider, libraryCollectionsProvider;
import 'package:skystream/features/library/application/library_downloads.dart'
    show downloadsListProvider, openShowsProvider;
import 'package:skystream/features/library/presentation/download_row.dart'
    show DownloadLine;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import 'common/for_you/support/for_you_fakes.dart' show suggestion;
import 'common/home/support/home_fakes.dart' show alphaBase;
import 'features/explore/support/explore_catalogs_fakes.dart';
import 'features/explore/support/explore_fakes.dart';
import 'features/extensions/support/extension_page_fakes.dart'
    show pageOverrides;
import 'features/home/support/home_screen_fakes.dart';
import 'features/library/support/downloads.dart' show everyState;
import 'features/library/support/downloads_page.dart'
    show DownloadsPage, diskOfEveryState, episodes, openDownloads;
import 'features/library/support/library_harness.dart';
import 'features/library/support/shelf.dart' show filmAt;
import 'features/search/support/held_screen.dart' show madeUpProviders;
import 'features/search/support/held_search.dart';
import 'features/title/support/page_view_support.dart' show openTitle;
import 'features/title/support/sources_fakes.dart' show tmdbLoaded;
import 'support/app_golden.dart' show loadAppTestFonts;
import 'support/ask_screens.dart';
import 'support/grid_fakes.dart';
import 'support/pump_router_app.dart';
import 'support/readable.dart';
import 'support/search_fakes.dart';
import 'support/stremio_catalog_fakes.dart' show addonRefAt;

final _l10n = AppLocalizationsEn();

const String _longTitle = 'The Long Way Round the Lighthouse at Glass Harbor';

/// [overrides] without the app's navigator, which the router's harness gives.
List<Override> _overRouter(List<Override> overrides) => [
  for (final override in overrides)
    if (override.origin != appNavigatorProvider) override,
];

/// Home with a provider's rows and its hero, and "For you" over them.
final _homeWithRows = homeScreenOverrides(
  choice: HomeChosen(alphaBase.id),
  view: const AsyncData(HomeProviders([alphaBase])),
  feed: rowsFeed(posters: false),
  continueWatching: const [],
  forYou: [for (var id = 1; id <= 3; id++) suggestion(id, poster: '')],
);

/// Explore with TMDB's rows and its hero.
final _exploreWithRows = exploreScreenOverrides(
  state: exploreLive(
    tmdb: exploreModeFeed(
      ExploreMode.tmdb,
      hero: exploreTmdbHero(3),
      every: exploreTmdbRow(12),
    ),
  ),
);

/// [count] titles of an add-on, with no poster: nothing here fetches one.
List<BrowseItem> _addonTitles(int count) => [
  for (var at = 1; at <= count; at++)
    BrowseItem(
      title: 'Made-up title $at',
      target: StremioTitle(
        'movie',
        'tt$at',
        addonRef: addonRefAt('films.test'),
        name: 'Made-up title $at',
      ),
      type: MultimediaContentType.movie,
      year: 2020,
    ),
];

/// Explore with an add-on's rows: titles, one whose site wants a check, and one
/// that failed.
final _exploreWithAddons = exploreScreenOverrides(
  state: exploreStremioFeed,
  catalogs: catalogsState(
    rows: {
      0: CatalogRowShown(_addonTitles(12)),
      1: const CatalogRowFailed(FailureReason.needsCheck),
      2: const CatalogRowFailed(FailureReason.offline),
      3: CatalogRowShown(_addonTitles(6)),
    },
  ),
);

/// Search over two providers with titles, one with none and one that failed.
Future<void> _openResults(
  WidgetTester tester,
  FormFactorPreset preset, {
  bool arabic = false,
}) async {
  final providers = madeUpProviders(4);
  final views = StreamController<SearchableProviders>.broadcast();
  addTearDown(() => unawaited(views.close()));
  await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: directionOf(arabic: arabic),
    location: '/search',
    overrides: [
      ...searchOverrides(sources: FakeSearchSources(), views: views.stream),
      heldSearch,
      bookmarkStoreProvider.overrideWithValue(_NoBookmarks()),
      KeylessTmdb().override,
    ],
  );
  views.add(viewOf(providers));
  await tester.pump();
  await holdSearch(
    tester,
    heldQuery([
      heldSection(providers[0], SearchSectionStatus.results, hits: 12),
      heldSection(providers[1], SearchSectionStatus.results, hits: 3),
      heldSection(providers[2], SearchSectionStatus.none),
      heldSection(
        providers[3],
        SearchSectionStatus.failed,
        failure: FailureReason.offline,
      ),
    ]),
  );
}

/// The bookmarks, which nothing here asks for.
final class _NoBookmarks extends Fake implements BookmarkStore {}

/// A row's View all, over Home.
Future<void> _openGrid(
  WidgetTester tester,
  FormFactorPreset preset, {
  bool arabic = false,
}) async {
  final source = FakeGridSource();
  final app = await pumpGridRouterApp(
    tester,
    source,
    preset: preset,
    textDirection: directionOf(arabic: arabic),
  );
  unawaited(
    app.container
        .read(appNavigatorProvider)
        .openGrid(
          const ProviderSectionGrid('alpha', 'trending', name: 'Trending Now'),
        ),
  );
  await tester.pumpAndSettle();
  source.fetches.single.answer(gridItems(40), more: false);
  await settleGridPage(tester);
}

/// Library's Downloads: films in every state there is, and a show whose episodes
/// are on show.
Future<DownloadsPage> _openDownloads(
  WidgetTester tester,
  FormFactorPreset preset, {
  bool arabic = false,
}) async {
  final page = await openDownloads(
    tester,
    [...everyState(), ...episodes(3)],
    preset: preset,
    textDirection: directionOf(arabic: arabic),
    disk: diskOfEveryState(),
  );
  page.container
      .read(openShowsProvider.notifier)
      .toggle('https://made.test/Show');
  await tester.pumpAndSettle();
  // Else the questions would be asked of another page, and all be right.
  expect(find.byType(DownloadLine), findsWidgets);
  final list = page.container.read(downloadsListProvider).requireValue;
  expect(list.entries.whereType<ShowEntry>().single.isOpen, isTrue);
  return page;
}

/// Library over a title's page, on Downloads with rows.
Future<void> _openLibraryOverTitle(
  WidgetTester tester,
  FormFactorPreset preset, {
  bool arabic = false,
}) async {
  final page = await _openDownloads(tester, preset, arabic: arabic);
  final navigator = page.container.read(appNavigatorProvider);
  unawaited(navigator.openTitle(const StremioTitle('movie', 'tt1')));
  await tester.pumpAndSettle();
  navigator.openLibrary(LibraryTab.downloads);
  await tester.pumpAndSettle();
}

/// A page of Settings, over a title's. The list opens at its Extensions, and a
/// TV has its name at its head: a remote goes up to that.
Future<void> _openOverTitle(
  WidgetTester tester,
  FormFactorPreset preset,
  SettingsPage page, {
  bool arabic = false,
}) async {
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: directionOf(arabic: arabic),
    overrides: pageOverrides(),
  );
  final navigator = app.container.read(appNavigatorProvider);
  unawaited(navigator.openTitle(const StremioTitle('movie', 'tt1')));
  await tester.pumpAndSettle();
  navigator.openSettings(page);
  await tester.pumpAndSettle();
  if (page != SettingsPage.extensions || !preset.isTv) return;
  for (String? from; from != focusedStopId();) {
    from = focusedStopId();
    await press(tester, 'U');
    await tester.pumpAndSettle();
  }
}

/// Each screen, by its place.
final _screens = <String, Screen>{
  'Home with nothing installed': screen(
    'Home',
    (tester, preset, {arabic = false}) => pumpRouterApp(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      location: '/home',
    ),
    titled: false,
    inMiddle: true,
  ),
  'Home': screen(
    'Home',
    (tester, preset, {arabic = false}) => pumpRouterApp(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      location: '/home',
      overrides: _overRouter(_homeWithRows),
    ),
    titled: false,
  ),
  "A row's whole list": screen('Trending Now', _openGrid),
  // Its controls stand on the navigation's line, and its page is one message.
  'Explore without a TMDB key': screen(
    'Explore',
    (tester, preset, {arabic = false}) => pumpRouterApp(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      location: '/explore',
    ),
    titled: false,
    inMiddle: true,
  ),
  'Explore': screen(
    'Explore',
    (tester, preset, {arabic = false}) => pumpRouterApp(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      location: '/explore',
      overrides: _overRouter(_exploreWithRows),
    ),
    titled: false,
  ),
  "Explore with an add-on's catalogs": screen(
    'Explore',
    (tester, preset, {arabic = false}) => pumpRouterApp(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      location: '/explore',
      overrides: _overRouter(_exploreWithAddons),
    ),
    titled: false,
  ),
  'Search with nothing to search': screen(
    'Search',
    (tester, preset, {arabic = false}) => pumpRouterApp(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      location: '/search',
    ),
    titled: false,
  ),
  'Search': screen('Search', _openResults, titled: false),
  'Library': screen(
    'Library',
    (tester, preset, {arabic = false}) => pumpLibrary(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      counts: countsOf(downloads: 3, bookmarks: 3, history: true),
      real: true,
    ),
  ),
  'Downloads with rows': screen('Library', _openDownloads),
  'Library with nothing in it': screen(
    'Library',
    (tester, preset, {arabic = false}) => pumpLibrary(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      counts: countsOf(),
      real: true,
    ),
  ),
  "A film's page": screen(
    _longTitle,
    (tester, preset, {arabic = false}) => openTitle(
      tester,
      tmdbLoaded(title: _longTitle),
      preset: preset,
      locale: arabic ? arabicLocale : null,
      textScale: tester.platformDispatcher.textScaleFactor,
    ),
  ),
  "A series' page": screen(
    _longTitle,
    (tester, preset, {arabic = false}) => openTitle(
      tester,
      tmdbLoaded(
        kind: TmdbKind.tv,
        id: 1001,
        title: _longTitle,
        seasons: [1, 2],
      ),
      preset: preset,
      locale: arabic ? arabicLocale : null,
      textScale: tester.platformDispatcher.textScaleFactor,
    ),
  ),
  // Its other pages are the tab's own, which every_setting_test.dart asks.
  'Settings over a title': screen(
    'Settings',
    (tester, preset, {arabic = false}) =>
        _openOverTitle(tester, preset, SettingsPage.extensions, arabic: arabic),
  ),
  'An extension page over a title': screen(
    _l10n.settingsSkystream,
    (tester, preset, {arabic = false}) =>
        _openOverTitle(tester, preset, SettingsPage.skystream, arabic: arabic),
  ),
  'Library over a title': screen('Library', _openLibraryOverTitle),
  'A collection': screen(
    'Weekend',
    (tester, preset, {arabic = false}) => pumpRouterApp(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      location: '/library/collection/weekend',
      overrides: [
        libraryCollectionsProvider.overrideWith(
          (ref) => Stream.value([
            TitleCollection(
              id: 'weekend',
              name: 'Weekend',
              count: 3,
              first: const [],
            ),
          ]),
        ),
        collectionTitlesProvider.overrideWith(
          (ref, id) => Stream.value([
            for (var place = 0; place < 3; place++)
              (bookmark: filmAt(place), progress: null),
          ]),
        ),
      ],
    ),
  ),
  // It begins at its field, and no heading stands over that.
  'explore/search': screen(
    'Search',
    (tester, preset, {arabic = false}) => pumpRouterApp(
      tester,
      preset: preset,
      textDirection: directionOf(arabic: arabic),
      location: '/explore/search',
    ),
    titled: false,
  ),
};

void main() {
  // The letters of the test font are twice as wide as the app's.
  setUpAll(loadAppTestFonts);

  testWidgets('each tab says its name as it opens', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final (place, name) in [
          ('home', 'Home'),
          ('explore', 'Explore'),
          ('search', 'Search'),
          ('library', 'Library'),
          ('settings', 'Settings'),
        ]) {
          await pumpRouterApp(tester, preset: preset, location: '/$place');
          await tester.pump(const Duration(milliseconds: 600));
          expect(
            heardOf(tester).names.where((heard) => heard == name),
            hasLength(1),
            reason: '$place, ${preset.name}',
          );
          await tester.pumpWidget(const SizedBox());
        }
      }
    } finally {
      semantics.dispose();
    }
  });

  // Who adds a route adds its screen above, or says here who asks it.
  test('no route is missing', () {
    final places = <String>{};
    void walk(List<RouteBase> routes, String above) {
      for (final route in routes) {
        // Without the rule for what may stand in a part's place.
        final path = route is GoRoute
            ? route.path.replaceAll(RegExp(r'\([^)]*\)'), '')
            : '';
        final here = route is! GoRoute
            ? above
            : path.startsWith('/')
            ? path
            : '$above/$path';
        if (route is GoRoute) places.add(here);
        walk(route.routes, here);
      }
    }

    walk($appRoutes, '');
    expect(places, {
      '/home',
      '/search',
      '/explore',
      '/explore/search',
      '/library',
      '/title',
      '/title-settings',
      '/title-library',
      '/library/collection/:id',
      '/title-library/collection/:id',
      // One page for the three.
      '/home/grid',
      '/search/grid',
      '/explore/grid',
      // every_setting_test.dart.
      '/settings',
      '/settings/:section',
      '/settings/:section/:page',
      '/settings/:section/:page/:sub',
      // The player's own tests ask it: its words lie over a film.
      '/player',
    });
  });

  askScreens(
    _screens,
    opens: {
      'Home': ['home-pill'],
      'Explore': ['explore-source', 'explore-filters'],
      'Search': ['search-provider'],
      'Downloads with rows': ['library-downloads.task:way0.more'],
      'A collection': ['collection-more'],
    },
  );
}
