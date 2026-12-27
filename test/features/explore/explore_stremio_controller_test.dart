// Plan 3S, Task 3S-10 (decisions 14, 20 and 24): Explore's controller in
// Stremio mode. It hears the add-ons' catalogs while that mode shows, and only
// then; its actions reach the catalogs, never the feed; and a row, Manage
// add-ons and Verify open what they name.
//
// The feed and the catalogs are held at what a case gives (FixedExploreFeed,
// FixedExploreCatalogs), but in the case of the choice kept, which runs over
// the real feed and preferences in memory. Every add-on, title and address is
// made up.
import 'dart:async' show Completer, unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show SettingsPage, StremioCatalogGrid;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/net/device_network.dart'
    show deviceNetworkProvider;
import 'package:skystream/features/explore/application/explore_catalogs.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';

import '../../app/support/test_preferences.dart';
import '../../common/home/support/home_fakes.dart' show FakeHostChecks;
import '../../support/fake_connection.dart';
import '../../support/stremio_catalog_fakes.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import '../title/support/network_fakes.dart';
import 'support/explore_catalogs_fakes.dart';
import 'support/explore_fakes.dart';

/// Explore in Stremio mode unless [feed] says otherwise, over [catalogs], and
/// listened to as the screen does.
ProviderContainer _show({
  ExploreFeedLive? feed,
  ExploreCatalogsState? catalogs,
  FakeNavigator? navigator,
  FakeHostChecks? checks,
  FakeNetwork? network,
}) {
  final container = ProviderContainer(
    overrides: [
      ...exploreScreenOverrides(
        state: feed ?? exploreStremioFeed,
        catalogs: catalogs ?? catalogsState(rows: {0: catalogRow(3)}),
        navigator: navigator,
      ),
      if (checks != null) hostChecksProvider.overrideWithValue(checks),
      if (network != null) deviceNetworkProvider.overrideWithValue(network),
    ],
  );
  addTearDown(container.dispose);
  container.listen(exploreControllerProvider, (_, _) {});
  return container;
}

/// Lets what the device answers, and what follows from it, come through.
Future<void> _settle(WidgetTester tester) async {
  for (var turn = 0; turn < 10; turn++) {
    await tester.pump(Duration.zero);
  }
}

ExploreController _controller(ProviderContainer container) =>
    container.read(exploreControllerProvider.notifier);

ExploreViewState _view(ProviderContainer container) =>
    container.read(exploreControllerProvider);

FixedExploreFeed _feed(ProviderContainer container) =>
    container.read(exploreFeedProvider.notifier) as FixedExploreFeed;

FixedExploreCatalogs _catalogs(ProviderContainer container) =>
    container.read(exploreCatalogsProvider.notifier) as FixedExploreCatalogs;

void main() {
  testWidgets('it hears the catalogs in Stremio mode alone: another mode never '
      'reads them, a pick of it shows them, and one away is a leave', (
    tester,
  ) async {
    final container = _show(feed: exploreLive());
    expect(container.read(exploreCatalogsProvider.exists), isFalse);
    expect(_view(container).mode, ExploreMode.tmdb);

    _feed(container).emit(exploreStremioFeed);
    await tester.pump();
    expect(_view(container).mode, ExploreMode.stremio);
    expect((_view(container).body as ExplorePage).rows, hasLength(4));
    final catalogs = _catalogs(container);
    expect(catalogs.calls, isEmpty);

    // A row lands: heard.
    catalogs.emit(catalogsState(rows: {0: catalogRow(3), 1: catalogRow(5)}));
    await tester.pump();
    expect((_view(container).body as ExplorePage).rows[1].items, hasLength(5));

    // Away: the holder is told, and what it says is not heard.
    _feed(container).emit(exploreLive(mode: ExploreMode.anime));
    await tester.pump();
    expect(_view(container).mode, ExploreMode.anime);
    expect(catalogs.calls, ['onCancel']);
    final anime = _view(container);
    catalogs.emit(catalogsState(every: catalogRow(1)));
    await tester.pump();
    expect(_view(container), same(anime));

    // Back: as it stands now, in the first view of the mode.
    final views = <ExploreViewState>[];
    container.listen(exploreControllerProvider, (_, next) => views.add(next));
    _feed(container).emit(exploreStremioFeed);
    await tester.pump();
    expect(catalogs.calls, ['onCancel', 'onResume']);
    expect(views, hasLength(1));
    expect(
      [
        for (final row in (views.single.body as ExplorePage).rows)
          row.items.length,
      ],
      [1, 1, 1, 1],
    );
  });

  /// A row that shows titles, one that couldn't connect, an empty one and one
  /// that failed otherwise.
  ExploreCatalogsState someUnreached() => catalogsState(
    rows: {
      0: catalogRow(3),
      1: const CatalogRowFailed(FailureReason.offline),
      2: const CatalogRowEmpty(),
      3: const CatalogRowFailed(FailureReason.other),
    },
  );

  // An add-on whose server is gone would else have the empty rows of all the
  // others come and go each time Explore opens.
  testWidgets('what loads by itself, as Explore opens or the network is back, '
      'is the rows alone that could not connect', (tester) async {
    final device = FakeConnection()..use();
    final state = someUnreached();
    final again = ['retryRow ${state.rows[1].id}'];
    var container = _show(catalogs: state);
    await _settle(tester);
    expect(_catalogs(container).calls, again);

    device.offline = true;
    final network = FakeNetwork()..say(isUp: false);
    container = _show(catalogs: catalogsState(), network: network);
    final catalogs = _catalogs(container)..emit(state);
    await _settle(tester);
    expect(catalogs.calls, isEmpty);
    network.say(isUp: true);
    await _settle(tester);
    expect(catalogs.calls, again);
  });

  testWidgets('where a page covers Explore before the device has answered, it '
      'loads by itself as Explore shows again', (tester) async {
    final device = FakeConnection()
      ..holds = true
      ..use();
    final state = someUnreached();
    final container = ProviderContainer(
      overrides: exploreScreenOverrides(
        state: exploreStremioFeed,
        catalogs: state,
      ),
    );
    addTearDown(container.dispose);
    final only = container.listen(exploreControllerProvider, (_, _) {});
    final catalogs = _catalogs(container);
    await _settle(tester);
    only.pause();
    device.land(offline: false);
    await _settle(tester);
    expect(catalogs.calls, ['onCancel']);
    only.resume();
    await _settle(tester);
    expect(catalogs.calls, [
      'onCancel',
      'onResume',
      'retryRow ${state.rows[1].id}',
    ]);
  });

  testWidgets('a leave of Explore is a leave of the catalogs too, and the '
      'return hears them again', (tester) async {
    // Every listener pauses, as under a page over Explore.
    final container = ProviderContainer(
      overrides: exploreScreenOverrides(
        state: exploreStremioFeed,
        catalogs: catalogsState(),
      ),
    );
    addTearDown(container.dispose);
    final only = container.listen(exploreControllerProvider, (_, _) {});
    final held = _catalogs(container);
    only.pause();
    await tester.pump();
    expect(held.calls, ['onCancel']);
    held.emit(catalogsState(every: catalogRow(2)));
    only.resume();
    await tester.pump();
    expect(held.calls, ['onCancel', 'onResume']);
    expect(
      (_view(container).body as ExplorePage).rows.first.items,
      hasLength(2),
    );
  });

  testWidgets('its actions reach the catalogs, and never the feed', (
    tester,
  ) async {
    final container = _show();
    final controller = _controller(container);
    final catalogs = _catalogs(container);
    final id = (_view(container).body as ExplorePage).rows[2].id;
    controller.wantHero();
    final gone = controller.catalogSlotBuilt(id);
    gone();
    controller
      ..retryHero()
      ..retryCatalog(id)
      ..retry();
    await controller.refresh();
    expect(catalogs.calls, [
      'wantHero',
      'slotBuilt $id',
      'slotGone $id',
      'retry',
      'retryRow $id',
      'retry',
      'refresh',
    ]);
    // Nothing to clear, and no × to press.
    controller
      ..clearFilters()
      ..removeChip(_view(container).chips.single);
    expect(_feed(container).calls, isEmpty);
  });

  testWidgets('a pull waits for the catalogs, 6 s at the most', (tester) async {
    final container = _show();
    final catalogs = _catalogs(container)..refreshing = Completer<void>();
    var over = false;
    _controller(container).refresh().then((_) => over = true).ignore();
    await tester.pump(const Duration(milliseconds: 5999));
    expect(over, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(over, isTrue);
    // What still ran ends, and nobody waits for it.
    catalogs.refreshing!.complete();
    await tester.pump();

    over = false;
    catalogs.refreshing = Completer<void>();
    _controller(container).refresh().then((_) => over = true).ignore();
    await tester.pump(const Duration(seconds: 1));
    catalogs.refreshing!.complete();
    await tester.pump();
    expect(over, isTrue, reason: 'over with what it asked');
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets("a pull over a state of Stremio's page is its Retry", (
    tester,
  ) async {
    for (final state in [
      catalogsState(every: const CatalogRowEmpty()),
      catalogsState(every: const CatalogRowFailed(FailureReason.offline)),
      catalogsState(addons: []),
    ]) {
      final container = _show(catalogs: state);
      await _controller(container).refresh();
      expect(_catalogs(container).calls, ['retry'], reason: '$state');
    }
  });

  testWidgets("a row's View all opens its catalog's page, named by its title "
      'alone; a card opens its title; Manage add-ons their settings; Verify '
      "asks for the site's check", (tester) async {
    final navigator = FakeNavigator();
    final checks = FakeHostChecks()..verifyAnswer = (_) async => true;
    final container = _show(
      navigator: navigator,
      checks: checks,
      catalogs: catalogsState(
        // Two add-ons with a catalog of the same name: the rows name them.
        addons: [
          addonWith('films.test', 1),
          addonWith('shows.test', 1, name: 'Made-up Shows'),
        ],
        rows: {0: catalogRow(3)},
      ),
    );
    final controller = _controller(container);
    final rows = (_view(container).body as ExplorePage).rows;
    expect(rows[1].catalog!.shared, isTrue, reason: 'the premise');
    await controller.openCatalog(rows[1].catalog!);
    expect(navigator.grids, [
      StremioCatalogGrid(
        addonRefAt('shows.test'),
        'movie',
        'c1',
        name: 'Catalog 1 · Movies',
      ),
    ]);
    expect(
      (navigator.grids.single as StremioCatalogGrid).name,
      'Catalog 1 · Movies',
      reason: 'the page names the add-on itself',
    );
    // By its place a row of this mode opens nothing.
    await controller.openViewAll(0);
    expect(navigator.grids, hasLength(1));

    final item = rows.first.items.first;
    await controller.open(TitleSeed(item));
    expect(navigator.targets, [item.target]);
    controller.openAddons();
    controller.openAddons(toPick: true);
    expect(navigator.pages, [
      SettingsPage.stremio,
      SettingsPage.stremioDiscover,
    ]);
    expect(await controller.verify('films.test'), isTrue);
    expect(checks.verifyCalls, ['films.test']);
  });

  testWidgets("a check's page is shown only while the person is on Explore", (
    tester,
  ) async {
    final checks = FakeHostChecks();
    final container = ProviderContainer(
      overrides: [
        ...exploreScreenOverrides(
          state: exploreStremioFeed,
          catalogs: catalogsState(),
        ),
        hostChecksProvider.overrideWithValue(checks),
      ],
    );
    addTearDown(container.dispose);
    final screen = container.listen(exploreControllerProvider, (_, _) {});
    unawaited(_controller(container).verify('films.test'));
    final isWanted = checks.verifyWanted['films.test']!;
    expect(isWanted(), isTrue);
    screen.pause();
    expect(isWanted(), isFalse, reason: 'a page covers Explore');
    screen.resume();
    expect(isWanted(), isTrue);
    screen.close();
    await tester.pump();
    expect(isWanted(), isFalse, reason: 'left');
  });

  testWidgets('the choice of Stremio is kept: the next launch starts there, '
      'and asks TMDB and AniList for nothing', (tester) async {
    final preferences = await testPreferences();
    ProviderContainer launch(ExploreScript script) {
      final container = ProviderContainer(
        overrides: [
          ...exploreClientOverrides(script),
          preferencesProvider.overrideWithValue(preferences),
          exploreCatalogsProvider.overrideWith(
            () => FixedExploreCatalogs(catalogsState()),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(exploreControllerProvider, (_, _) {});
      return container;
    }

    final first = launch(ExploreScript());
    expect(_view(first).mode, ExploreMode.tmdb);
    _controller(first).setMode(ExploreMode.stremio);
    await tester.pump();
    expect(_view(first).mode, ExploreMode.stremio);
    expect(preferences.peek(PrefKeys.exploreMode), 'stremio');
    first.dispose();

    final script = ExploreScript();
    final next = launch(script);
    expect(_view(next).mode, ExploreMode.stremio);
    expect((_view(next).body as ExplorePage).rows, hasLength(4));
    _controller(next).wantHero();
    await tester.pump(const Duration(seconds: 1));
    expect(script.asked, isEmpty);
    expect(_catalogs(next).calls, ['wantHero']);
  });
}
