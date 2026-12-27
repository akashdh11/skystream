// Plan 3S, Task 3S-10 (decisions 10 to 12, 14, 17 and 19 to 24): Explore's
// Stremio page by touch and with a pointer, the whole screen over made-up
// catalogs. A TV's is explore_stremio_tv_test.
//
// - A row is its catalog's: posters with their title alone, or landscape cards,
//   and skeletons of the same size. Its title, its page, Retry and Verify.
// - The rows in view stay where they are as rows above them go, come back and
//   turn wide, as an add-on is switched on or removed, and as the notice comes
//   and goes; a row keeps its element through it.
// - A fling asks for none of the rows it passes, and a pull asks for all.
// - The header: Manage add-ons in Filters' place, no Search while nothing takes
//   one; the line that says what the rows come from; the notice; the hero.
// - Each state that takes the page's place, and the no-key state's way here.
// - Hindi and Kannada, and 200 % text, on the narrowest phone; right to left.
//
// Every add-on, title and address is made up. Nothing is fetched.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfArtwork,
        NfPagePill,
        NfPosterCard,
        NfSkeleton,
        NfWideCard;
import 'package:sky_core/sky_core.dart' show SettingsPage, StremioCatalogGrid;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, skipGoldens;
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/widgets/addon_icon.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';
import 'package:skystream/features/explore/presentation/explore_chip_row.dart';
import 'package:skystream/features/explore/presentation/explore_header.dart';
import 'package:skystream/features/explore/presentation/explore_hero.dart';
import 'package:skystream/features/explore/presentation/explore_notice.dart';
import 'package:skystream/features/explore/presentation/explore_rows.dart';
import 'package:skystream/features/explore/presentation/explore_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import '../../support/app_golden.dart';
import '../../support/drawn_order.dart';
import '../../support/stremio_catalog_fakes.dart';
import 'support/explore_catalogs_fakes.dart';
import 'support/explore_fakes.dart';
import 'support/stremio_page.dart';

final _en = lookupAppLocalizations(const Locale('en'));

const _empty = CatalogRowEmpty();
const _failed = CatalogRowFailed(FailureReason.timeout);
const _check = CatalogRowFailed(FailureReason.needsCheck, host: 'films.test');

/// The windows of each form of the header, but a TV's.
const _windows = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.tabletLandscape,
  FormFactorPreset.desktop,
];

/// Each state in the page's place, with its words and its button's stop.
final _states =
    <
      ({
        String name,
        ExploreCatalogsState state,
        String title,
        String? body,
        String? button,
        String? stop,
      })
    >[
      (
        name: 'no_addons',
        state: catalogsState(addons: []),
        title: _en.exploreNoAddons,
        body: _en.exploreNoAddonsHint,
        button: _en.gridManageAddons,
        stop: 'explore-state.addons',
      ),
      (
        name: 'no_catalogs',
        state: catalogsState(
          addons: [
            addonAt('links.test', resources: ['stream']),
          ],
        ),
        title: _en.exploreNoCatalogs,
        body: _en.exploreNoCatalogsHint,
        button: _en.gridManageAddons,
        stop: 'explore-state.addons',
      ),
      (
        name: 'all_empty',
        state: catalogsState(every: _empty),
        title: _en.exploreCatalogsEmpty,
        body: null,
        button: _en.retry,
        stop: 'explore-state.retry',
      ),
      (
        name: 'failed',
        state: catalogsState(
          every: const CatalogRowFailed(FailureReason.offline),
        ),
        title: _en.exploreLoadFailed,
        body: _en.extensionFailedOffline,
        button: _en.retry,
        stop: 'explore-state.retry',
      ),
      (
        name: 'off',
        state: const ExploreCatalogsState(catalogs: BrowsableCatalogsOff()),
        title: _en.extensionsOffThisLaunch,
        body: null,
        button: null,
        stop: null,
      ),
    ];

/// The foot of the header where it stays at the page's top, from the view's
/// top.
double _headerFoot(WidgetTester tester) =>
    tester.getRect(find.byType(ExploreHeader)).bottom;

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    "in large text the big picture keeps its height as the add-ons' line comes",
    (tester) async {
      for (final preset in _windows) {
        for (final textScale in [1.0, 1.5, 2.0]) {
          final why = '${preset.name} at $textScale';
          final page = await pumpStremioPage(
            tester,
            catalogs: const ExploreCatalogsState(
              catalogs: BrowsableCatalogsWaiting(),
            ),
            preset: preset,
            textScale: textScale,
          );
          double height() => tester.getSize(find.byType(ExploreHero)).height;
          final before = height();
          await page.show(catalogsState());
          expect(page.view.chips, isNotEmpty, reason: why);
          expect(height(), before, reason: why);
        }
      }
    },
  );

  // -- A row ---------------------------------------------------------------------

  testWidgets("a row is its catalog's: posters with their title alone, or "
      'landscape cards, and skeletons of the same size; a card and the heading '
      'open what they name', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
    ]) {
      final why = preset.name;
      final page = await pumpStremioPage(
        tester,
        preset: preset,
        catalogs: catalogsState(
          addons: [addonWith('films.test', 5)],
          rows: {0: catalogRow(6), 1: catalogRow(6, from: 20, landscape: true)},
          wide: {3},
        ),
      );
      final [films, wide, loading, loadingWide, _] = page.ids;
      double heightOf(String id) => tester.getSize(page.slot(id)).height;

      await page.bringTo(films, 150);
      expect(
        page.inRow(films, find.text('Catalog 1 · Movies')),
        findsOneWidget,
        reason: why,
      );
      final card = tester.widget<NfPosterCard>(
        page.inRow(films, find.byType(NfPosterCard)).first,
      );
      expect(card.title, 'Made-up title 1', reason: why);
      expect(card.subtitle, isNull, reason: '$why: no year');
      expect(card.hoverLine, isNull, reason: why);
      final posters = heightOf(films);
      await tester.tap(page.inRow(films, find.text('Catalog 1 · Movies')));
      expect(page.navigator.grids, [
        StremioCatalogGrid(
          addonRefAt('films.test'),
          'movie',
          'c1',
          name: 'Catalog 1 · Movies',
        ),
      ], reason: why);
      await tester.tap(page.inRow(films, find.byType(NfPosterCard)).first);
      expect(page.navigator.targets, [
        catalogItems(1).single.target,
      ], reason: why);

      await page.bringTo(wide, 150);
      final landscape = tester.widget<NfWideCard>(
        page.inRow(wide, find.byType(NfWideCard)).first,
      );
      expect(landscape.title, 'Made-up title 20', reason: why);
      expect(
        tester
            .widget<NfArtwork>(page.inRow(wide, find.byType(NfArtwork)).first)
            .url,
        'https://img.test/20.jpg',
        reason: "$why: the catalog's own picture, which is the wide one",
      );
      final cards = heightOf(wide);
      expect(cards, isNot(posters), reason: why);

      // As it loads each has the room and the shapes of what will land.
      await page.bringTo(loading, 150);
      expect(heightOf(loading), posters, reason: why);
      await page.bringTo(loadingWide, 150);
      expect(heightOf(loadingWide), cards, reason: why);
      Size skeleton(String id) =>
          tester.getSize(page.inRow(id, find.byType(NfSkeleton)).first);
      expect(
        skeleton(loadingWide).width,
        greaterThan(skeleton(loadingWide).height),
        reason: why,
      );
      expect(
        skeleton(loading).width,
        lessThan(skeleton(loading).height),
        reason: why,
      );
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets(
    'a failed row says why and has Retry; Verify beside it only where '
    'the person can clear a check',
    (tester) async {
      final page = await pumpStremioPage(
        tester,
        catalogs: catalogsState(
          addons: [addonWith('films.test', 5)],
          rows: {
            0: _failed,
            1: _check,
            2: const CatalogRowFailed(FailureReason.needsCheck),
            3: catalogRow(3),
          },
        ),
      );
      final [slow, check, bare, _, _] = page.ids;
      for (final (id, line, verify) in [
        (slow, _en.extensionFailedTimeout, false),
        (check, _en.extensionFailedCheck, true),
        (bare, _en.extensionFailedCheck, false),
      ]) {
        await page.bringTo(id, 150);
        expect(page.inRow(id, find.text(line)), findsOneWidget);
        expect(
          page.inRow(id, find.text(_en.clearanceVerify)),
          verify ? findsOneWidget : findsNothing,
          reason: line,
        );
        page.catalogs.calls.clear();
        await tester.tap(findStop('explore-stremio.$id.retry'));
        expect(page.catalogs.calls, ['retryRow $id']);
      }
      await page.bringTo(check, 150);
      await tester.tap(findStop('explore-stremio.$check.verify'));
      expect(page.checks.verifyCalls, ['films.test']);
    },
  );

  // -- What a person looks at stays ----------------------------------------------

  testWidgets(
    'the rows in view stay where they are, in the frame of the change, '
    'as rows above them go, come back and turn wide, and as an add-on comes '
    'and goes; each keeps its element',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        final films = addonWith('films.test', 12);
        final shows = addonWith('shows.test', 3, name: 'Made-up Shows');
        ExploreCatalogsState state([
          Map<int, CatalogRowLoad> rows = const {},
          bool both = false,
        ]) => catalogsState(
          addons: [if (both) shows, films],
          every: catalogRow(6),
          rows: rows,
        );
        final page = await pumpStremioPage(
          tester,
          preset: preset,
          catalogs: state(),
        );
        final ids = page.ids;
        final seen = ids[6];
        await page.bringTo(seen, 260);
        final element = tester.element(page.slot(seen));
        for (final (what, next) in [
          ('a row above goes', state({1: _empty})),
          ('two more go', state({0: _empty, 1: _empty, 3: _empty})),
          ('they come back', state()),
          ('one turns wide', state({2: catalogRow(6, landscape: true)})),
          ('an add-on is switched on', state(const {}, true)),
          ('one of its rows goes', state({1: _empty}, true)),
          ('it is removed', state()),
          ('a row below goes', state({8: _empty})),
        ]) {
          final why = '${preset.name}: $what';
          final tops = await page.show(next, watched: seen);
          expect(tops, everyElement(moreOrLessEquals(260)), reason: why);
          expect(tester.element(page.slot(seen)), same(element), reason: why);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('a row that the header cuts through goes: the next one takes its '
      "place under the header; and at the page's top nothing moves", (
    tester,
  ) async {
    ExploreCatalogsState state([Map<int, CatalogRowLoad> rows = const {}]) =>
        catalogsState(
          addons: [addonWith('films.test', 12)],
          every: catalogRow(6),
          rows: rows,
        );
    final page = await pumpStremioPage(tester, catalogs: state());
    final ids = page.ids;
    // Row 5's foot shows under the header.
    await page.bringTo(ids[5], _headerFoot(tester) + 40);
    final tops = await page.show(state({4: _empty}), watched: ids[5]);
    expect(tops, everyElement(moreOrLessEquals(_headerFoot(tester))));

    page.position.jumpTo(0);
    await tester.pump();
    await page.show(state({0: _empty, 1: _empty}));
    expect(page.position.pixels, 0);
    expect(
      tester.getRect(page.slot(ids[2])).top,
      tester.getRect(page.slot(ids[0])).top,
      reason: 'it has the first place now',
    );
  });

  testWidgets(
    'the notice that no add-on finds a stream stands between the hero '
    'and the rows; it comes and goes without moving a row in view',
    (tester) async {
      ExploreCatalogsState state({required bool streams}) => catalogsState(
        addons: [addonWith('films.test', 8, streams: streams)],
        every: catalogRow(6),
      );
      for (final preset in _windows) {
        final why = preset.name;
        final page = await pumpStremioPage(
          tester,
          preset: preset,
          catalogs: state(streams: false),
        );
        final ids = page.ids;
        await page.bringTo(ids[0], 250);
        final notice = tester.getRect(find.byType(ExploreNotice));
        final text = tester.getRect(find.text(_en.exploreNoStreams));
        final first = tester.getRect(page.slot(ids[0]));
        expect(notice.bottom, moreOrLessEquals(first.top), reason: why);
        expect(text.top, greaterThan(notice.top), reason: why);
        expect(text.bottom, lessThanOrEqualTo(notice.bottom), reason: why);
        expect(
          text.top,
          greaterThan(tester.getRect(find.byType(ExploreHero)).bottom - 40),
          reason: '$why: clear of the words of the hero',
        );

        await page.bringTo(ids[4], 200);
        for (final streams in [true, false]) {
          final tops = await page.show(
            state(streams: streams),
            watched: ids[4],
          );
          expect(tops, everyElement(moreOrLessEquals(200)), reason: why);
        }
        page.position.jumpTo(0);
        await tester.pump();
        await page.show(state(streams: true));
        expect(find.byType(ExploreNotice), findsNothing, reason: why);
        expect(page.position.pixels, 0, reason: why);
        expect(tester.takeException(), isNull, reason: why);
      }
    },
  );

  // -- What the page asks for ----------------------------------------------------

  testWidgets('a fling past 60 rows asks for none of those it passes, and for '
      'those it comes to rest on', (tester) async {
    final page = await pumpStremioPage(
      tester,
      catalogs: catalogsState(addons: [addonWith('films.test', 60)]),
    );
    final before = [...page.catalogs.asked];
    expect(before, page.built, reason: 'at rest the first ones ask at once');
    final passed = <String>{};
    await tester.fling(page.pageView, const Offset(0, -500), 7000);
    var frames = 0;
    while (page.position.isScrollingNotifier.value && frames < 1000) {
      await tester.pump(const Duration(milliseconds: 16));
      passed.addAll(page.built);
      expect(page.catalogs.asked, before, reason: 'frame ${++frames}');
    }
    await tester.pump(const Duration(milliseconds: 150));
    expect(passed.length, greaterThan(page.built.length + 5));
    expect(
      page.catalogs.asked.skip(before.length),
      unorderedEquals([
        for (final id in page.built)
          if (!before.contains(id)) id,
      ]),
    );
    // A row that never asked has nothing to give up.
    final gone = [
      for (final call in page.catalogs.calls)
        if (call.startsWith('slotGone ')) call.substring('slotGone '.length),
    ];
    expect(before.toSet().containsAll(gone), isTrue);
  });

  testWidgets('a pull asks for the page again, and over a state it is its '
      'Retry', (tester) async {
    var page = await pumpStremioPage(
      tester,
      catalogs: catalogsState(every: catalogRow(6)),
    );
    page.catalogs.calls.clear();
    await tester.fling(page.pageView, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(page.catalogs.calls, contains('refresh'));

    page = await pumpStremioPage(
      tester,
      catalogs: catalogsState(every: _empty),
    );
    await tester.fling(page.pageView, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(page.catalogs.calls, contains('retry'));
    expect(page.catalogs.calls, isNot(contains('refresh')));
  });

  // -- The header, its line and the hero --------------------------------------------

  testWidgets('the header has Manage add-ons in the place of Filters, and no '
      'Search while no add-on takes one or serves streams', (tester) async {
    for (final preset in _windows) {
      final why = preset.name;
      for (final searches in [true, false]) {
        final page = await pumpStremioPage(
          tester,
          preset: preset,
          catalogs: catalogsState(
            addons: [addonWith('films.test', 4, streams: false)],
            every: catalogRow(6),
            searches: searches,
          ),
        );
        expect(
          find.descendant(
            of: findStop('explore-source'),
            matching: find.text(_en.stremioAddons),
          ),
          findsOneWidget,
          reason: why,
        );
        expect(findStop('explore-filters'), findsNothing, reason: why);
        expect(
          findStop('explore-search'),
          searches ? findsOneWidget : findsNothing,
          reason: why,
        );
        await tester.tap(findStop('explore-addons'));
        expect(page.navigator.pages, [SettingsPage.stremio], reason: why);

        // A tablet's and a desktop's page has no line for what is no filter.
        final line = find.text('Made-up Films · 4 catalogs');
        if (preset.device != DeviceClass.phone) {
          expect(line, findsNothing, reason: why);
        } else if (preset == FormFactorPreset.phoneLandscape && !searches) {
          // On a line of its own, at the page's start.
          final pill = tester.getRect(find.byType(NfPagePill));
          final chip = tester.getRect(line);
          expect(chip.top, greaterThanOrEqualTo(pill.bottom), reason: why);
          expect(chip.left, inInclusiveRange(20, 60), reason: why);
        }
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets(
    'the line says what the rows come from, the add-on by its icon and '
    'name while it is the one, and stays as rows go',
    (tester) async {
      final films = addonWith(
        'films.test',
        4,
        logo: 'https://films.test/icon.png',
      );
      final page = await pumpStremioPage(
        tester,
        catalogs: catalogsState(addons: [films], every: catalogRow(6)),
      );
      Finder icon() => find.descendant(
        of: find.byType(ExploreChipRow),
        matching: find.byType(AddonIcon),
      );
      expect(find.text('Made-up Films · 4 catalogs'), findsOneWidget);
      expect(tester.widget<AddonIcon>(icon()).url, films.manifest!.logo);
      await page.show(
        catalogsState(
          addons: [films],
          every: catalogRow(6),
          rows: {0: _empty, 2: _empty},
        ),
      );
      expect(find.text('Made-up Films · 4 catalogs'), findsOneWidget);

      await page.show(
        catalogsState(
          addons: [
            films,
            addonWith('shows.test', 1, name: 'Made-up Shows'),
          ],
          every: catalogRow(6),
        ),
      );
      expect(find.text('2 add-ons · 5 catalogs'), findsOneWidget);
      expect(icon(), findsNothing);
    },
  );

  testWidgets("on a page from right to left an add-on's name comes first and "
      'its count after it, each in its own order', (tester) async {
    final films = addonWith('films.test', 4);
    final page = await pumpStremioPage(
      tester,
      catalogs: catalogsState(addons: [films], every: catalogRow(6)),
      locale: const Locale('ar'),
    );
    List<String> drawn(List<String> parts) => fromTheRight(
      tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(ExploreChipRow),
          matching: find.textContaining(parts.last, findRichText: true),
        ),
      ),
      parts,
    );
    final ar = lookupAppLocalizations(const Locale('ar'));
    // From the right, as such a page is read.
    final four = countParts(ar.exploreCatalogCount(4));
    expect(drawn(['Made-up Films', four.$1, four.$2]), [
      'Made-up Films',
      ...figureAndWord(four),
    ]);
    await page.show(
      catalogsState(
        addons: [
          films,
          addonWith('shows.test', 1, name: 'Made-up Shows'),
          addonWith('more.test', 1, name: 'More made up'),
        ],
        every: catalogRow(6),
      ),
    );
    // Three, for Arabic says two in one word, without a figure.
    final three = countParts(ar.exploreAddonCount(3));
    final six = countParts(ar.exploreCatalogCount(6));
    expect(drawn([three.$1, three.$2, six.$1, six.$2]), [
      ...figureAndWord(three),
      ...figureAndWord(six),
    ]);
  });

  testWidgets("the hero shows the catalog's titles, with the add-on's name and "
      'no rating; with none it says why, and a failure has Retry', (
    tester,
  ) async {
    final page = await pumpStremioPage(
      tester,
      catalogs: catalogsState(rows: {0: catalogRow(6)}),
    );
    Finder inHero(Finder finder) =>
        find.descendant(of: find.byType(ExploreHero), matching: finder);
    expect(inHero(find.text('Made-up title 1')), findsWidgets);
    expect(inHero(find.text('Made-up Films')), findsWidgets);
    expect(inHero(find.textContaining('★')), findsNothing);
    expect(page.catalogs.calls, contains('wantHero'));

    await page.show(
      catalogsState(
        rows: {0: _failed, 1: catalogRow(3)},
        hero: const CatalogHeroNone(),
      ),
    );
    page.catalogs.calls.clear();
    await tester.tap(inHero(find.text(_en.retry)));
    expect(page.catalogs.calls, ['retry']);
  });

  // -- The states ------------------------------------------------------------------

  testWidgets('each state in the place of the page says what is missing, with '
      'the one button that helps, and no line, notice or hero', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      for (final (:name, :state, :title, :body, :button, :stop) in _states) {
        final why = '${preset.name}: $name';
        final page = await pumpStremioPage(
          tester,
          preset: preset,
          catalogs: state,
        );
        expect(find.text(title), findsOneWidget, reason: why);
        if (body != null) expect(find.text(body), findsOneWidget, reason: why);
        for (final part in [
          ExploreChipRow,
          ExploreNotice,
          ExploreHero,
          ExploreRowSlot,
        ]) {
          expect(
            find.byType(part).hitTestable(),
            findsNothing,
            reason: '$why: $part',
          );
        }
        page.catalogs.calls.clear();
        if (stop == null) {
          expect(find.text(_en.retry), findsNothing, reason: why);
        } else {
          expect(
            find.descendant(of: findStop(stop), matching: find.text(button!)),
            findsOneWidget,
            reason: why,
          );
          await tester.tap(findStop(stop));
          expect(
            [...page.catalogs.calls, ...page.navigator.pages],
            [stop.endsWith('retry') ? 'retry' : SettingsPage.stremioDiscover],
            reason: why,
          );
        }
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets('Movies & Shows without a key offers Stremio beside Anime', (
    tester,
  ) async {
    final page = await pumpStremioPage(
      tester,
      catalogs: catalogsState(),
      feed: exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.missing),
      ),
    );
    expect(find.text(_en.exploreAnime), findsOneWidget);
    await tester.tap(findStop('explore-state.stremio'));
    expect(page.feed.calls, contains('setMode stremio'));
  });

  // -- Languages and text sizes --------------------------------------------------------

  testWidgets('in English, Hindi, Kannada and right to left, at 100 and 200 % '
      'text, nothing runs over on the narrowest phone', (tester) async {
    for (final code in ['en', 'hi', 'kn', 'ar']) {
      final l10n = lookupAppLocalizations(Locale(code));
      for (final scale in [1.0, 2.0]) {
        Future<StremioPage> pump(ExploreCatalogsState state) => pumpStremioPage(
          tester,
          catalogs: state,
          size: const Size(320, 640),
          textScale: scale,
          locale: Locale(code),
        );
        final why = '$code at $scale';
        final page = await pump(
          catalogsState(
            addons: [
              addonWith(
                'films.test',
                4,
                name: 'A made-up add-on of quite some name',
                streams: false,
              ),
            ],
            rows: {0: _check, 1: catalogRow(3, landscape: true)},
          ),
        );
        expect(tester.takeException(), isNull, reason: why);
        await page.bringTo(page.ids[0], 300);
        expect(find.text(l10n.exploreNoStreams), findsOneWidget, reason: why);
        final text = tester.getRect(find.text(l10n.exploreNoStreams));
        expect(text.left, greaterThanOrEqualTo(0), reason: why);
        expect(text.right, lessThanOrEqualTo(320), reason: why);
        for (final stop in ['retry', 'verify']) {
          final box = tester.getRect(
            findStop('explore-stremio.${page.ids[0]}.$stop'),
          );
          expect(box.left, greaterThanOrEqualTo(0), reason: '$why: $stop');
          expect(box.right, lessThanOrEqualTo(320), reason: '$why: $stop');
        }
        await page.bringTo(page.ids[1], 200);
        expect(tester.takeException(), isNull, reason: why);
        for (final state in _states) {
          await pump(state.state);
          expect(tester.takeException(), isNull, reason: '$why: ${state.name}');
        }
      }
    }
  });

  // -- The goldens -------------------------------------------------------------------

  ExploreCatalogsState page({bool streams = true}) => catalogsState(
    addons: [
      addonWith('films.test', 6, streams: streams),
      addonWith('shows.test', 2, name: 'Made-up Shows'),
    ],
    every: catalogRow(9),
    rows: {
      0: catalogRow(9),
      1: catalogRow(9, from: 20, landscape: true),
      2: _check,
    },
  );

  for (final (name, preset) in [
    ('phone', FormFactorPreset.phonePortrait),
    ('sideways', FormFactorPreset.phoneLandscape),
    ('tablet', FormFactorPreset.tabletPortrait),
    ('desktop', FormFactorPreset.desktop),
    ('tv', FormFactorPreset.tv),
  ]) {
    testWidgets("golden: Stremio's page on a $name", (tester) async {
      await pumpStremioPage(tester, preset: preset, catalogs: page());
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(ExploreScreen),
        matchesGoldenFile('goldens/explore_stremio_$name.png'),
      );
    }, skip: skipGoldens);
  }

  for (final (name, preset) in [
    ('phone', FormFactorPreset.phonePortrait),
    ('tv', FormFactorPreset.tv),
  ]) {
    testWidgets("golden: Stremio's rows and notice on a $name", (tester) async {
      final shown = await pumpStremioPage(
        tester,
        preset: preset,
        catalogs: catalogsState(
          addons: [addonWith('films.test', 6, streams: false)],
          every: catalogRow(9),
          rows: {
            0: _check,
            1: catalogRow(9, from: 20, landscape: true),
            2: const CatalogRowLoading(),
          },
          wide: {2},
        ),
      );
      await shown.bringTo(shown.ids[0], preset.isTv ? 130 : 230);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(ExploreScreen),
        matchesGoldenFile('goldens/explore_stremio_rows_$name.png'),
      );
    }, skip: skipGoldens);

    for (final state in _states) {
      testWidgets("golden: Stremio's page, ${state.name}, on a $name", (
        tester,
      ) async {
        await pumpStremioPage(tester, preset: preset, catalogs: state.state);
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(ExploreScreen),
          matchesGoldenFile('goldens/explore_stremio_${state.name}_$name.png'),
        );
      }, skip: skipGoldens);
    }
  }
}
