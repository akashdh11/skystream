// Explore over the add-ons, as a person comes back to it (plan 3S, Task 3S-10):
// from another tab and from a title's page, on a phone and on a TV.
//
// - The page, the row and the card stand where they were left.
// - Rows are known by their catalog's name here, not by their place. So when an
//   add-on above has gone meanwhile, focus is on the same card; when its own
//   row has, on the row that took its place.
//
// Every case runs the app's real router (pumpRouterApp) over catalogs that the
// case holds. No title has a picture; every name and address is made up.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfPosterCard, NfRail;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DeviceFacts, MultimediaContentType, StremioTitle;
import 'package:sky_extensions/sky_extensions.dart' show StremioAddon;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart'
    show ExplorePage;
import 'package:skystream/features/explore/explore.dart' show ExploreScreen;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../support/pump_router_app.dart';
import '../../support/stremio_catalog_fakes.dart' show addonRefAt;
import '../home/support/home_screen_fakes.dart' show tvLowFacts, tvMidFacts;
import 'support/explore_catalogs_fakes.dart';
import 'support/explore_fakes.dart' show FixedExploreCatalogs, FixedExploreFeed;

final _first = addonWith('first.test', 2);
final _films = addonWith('films.test', 8);

CatalogRowLoad _row(int count) => CatalogRowShown(
  List.unmodifiable([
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
  ]),
);

ExploreCatalogsState _of(
  List<StremioAddon> addons, [
  Map<int, CatalogRowLoad> rows = const {},
]) => catalogsState(addons: addons, every: _row(12), rows: rows);

final Finder _page = find
    .descendant(
      of: find.byType(ExploreScreen),
      matching: find.byType(Scrollable),
    )
    .first;

Finder _rail(String id) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == id,
  description: 'rail $id',
);

Finder _along(String id) =>
    find.descendant(of: _rail(id), matching: find.byType(Scrollable)).first;

/// Explore over [_first] and [_films].
final class _Explore {
  _Explore(this.tester, this.app)
    : rows = [
        for (final row
            in (app.container.read(exploreControllerProvider).body
                    as ExplorePage)
                .rows)
          'explore-stremio.${row.id}',
      ];

  final WidgetTester tester;
  final RouterHarness app;

  /// The rows' rails, top to bottom, as the page began.
  final List<String> rows;

  FixedExploreCatalogs get catalogs =>
      app.container.read(exploreCatalogsProvider.notifier)
          as FixedExploreCatalogs;

  /// The page's offset, the offset of the rail [id], and its top on the screen.
  (double, double, double) place(String id) => (
    tester.state<ScrollableState>(_page).position.pixels,
    tester.state<ScrollableState>(_along(id)).position.pixels,
    tester.getTopLeft(_rail(id)).dy,
  );

  /// To Search and back to Explore, with [meanwhile] done between the two.
  Future<void> awayAndBack({ExploreCatalogsState? meanwhile}) async {
    final navigator = app.container.read(appNavigatorProvider)
      ..goTab(AppDestination.search);
    await tester.pumpAndSettle();
    expect(find.byType(ExploreScreen), findsNothing);
    if (meanwhile != null) {
      catalogs.emit(meanwhile);
      await tester.pumpAndSettle();
    }
    navigator.goTab(AppDestination.explore);
    await tester.pumpAndSettle();
  }

  /// Back from the title's page that has just been opened.
  Future<void> backFromTitle() async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TitleScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(TitleScreen), findsNothing);
  }
}

Future<_Explore> _start(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  DeviceFacts? facts,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: '/explore',
    overrides: [
      exploreFeedProvider.overrideWith(
        () => FixedExploreFeed(exploreStremioFeed),
      ),
      exploreCatalogsProvider.overrideWith(
        () => FixedExploreCatalogs(_of([_first, _films])),
      ),
      if (facts != null) deviceFactsProvider.overrideWithValue(facts),
    ],
  );
  await tester.pumpAndSettle();
  return _Explore(tester, app);
}

void main() {
  testWidgets(
    'on a phone the page and a row scrolled along are where they were, '
    'after another tab and after a title',
    (tester) async {
      final explore = await _start(tester);
      final row = explore.rows[5];
      while (_rail(row).evaluate().isEmpty ||
          tester.getTopLeft(_rail(row)).dy > 400) {
        final position = tester.state<ScrollableState>(_page).position;
        final before = position.pixels;
        position.jumpTo(before + 100);
        await tester.pumpAndSettle();
        expect(
          position.pixels,
          isNot(before),
          reason: 'the row is on the page',
        );
      }
      await tester.drag(_along(row), const Offset(-300, 0));
      await tester.pumpAndSettle();
      final place = explore.place(row);
      expect(place.$2, isPositive);

      await explore.awayAndBack();
      expect(explore.place(row), place);

      await tester.tap(
        find
            .descendant(of: _rail(row), matching: find.byType(NfPosterCard))
            .hitTestable()
            .first,
      );
      await explore.backFromTitle();
      expect(explore.place(row), place);
    },
  );

  testWidgets(
    'on a TV focus is on the card it was left on, also when an add-on '
    'above went meanwhile; and on the next row when its own did',
    (tester) async {
      for (final facts in [tvLowFacts, tvMidFacts]) {
        final why = '${facts.totalRamMb} MB';
        final explore = await _start(
          tester,
          preset: FormFactorPreset.tv,
          facts: facts,
        );
        final row = explore.rows[4];
        final next = explore.rows[5];
        for (
          var downs = 0;
          downs < 14 && !(focusedStopId() ?? '').startsWith('$row.');
          downs++
        ) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
        }
        await press(tester, 'RRRRRR');
        await tester.pumpAndSettle();
        expect(focusedStopId(), '$row.6', reason: why);
        final place = explore.place(row);

        await explore.awayAndBack();
        expect(focusedStopId(), '$row.6', reason: '$why: another tab');
        expect(explore.place(row), place, reason: '$why: another tab');

        await press(tester, 'O');
        await explore.backFromTitle();
        expect(focusedStopId(), '$row.6', reason: '$why: a title');
        expect(explore.place(row), place, reason: '$why: a title');

        await explore.awayAndBack(meanwhile: _of([_films]));
        expect(
          focusedStopId(),
          '$row.6',
          reason: '$why: the add-on above went',
        );
        expect(explore.place(row).$3, place.$3, reason: '$why: on its line');

        await explore.awayAndBack(
          meanwhile: _of([_films], {2: const CatalogRowEmpty()}),
        );
        expect(focusedStopId(), '$next.0', reason: '$why: its row went');

        await explore.awayAndBack(meanwhile: _of([_first]));
        expect(focusedStopId(), isNotNull, reason: '$why: its add-on went');
      }
    },
  );
}
