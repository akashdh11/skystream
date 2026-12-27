// Plan 3S, Task 3S-10 (decisions 17, 22 and 24): Explore's view state in
// Stremio mode, as exploreViewStateOf makes it of the feed's choice and of the
// add-ons' catalogs. The page, and each state that takes its place, with the
// stop a TV enters it on; the chip, the notice and the header's Search; the
// rows by their catalogs' ids, and the room each takes; the hero. No filter,
// chip or toString of the other modes, and no address in a toString.
//
// The bands and the stops of explore_bands.dart over such a view are here too,
// since they are read from it alone. Every add-on, title and address is made
// up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/metadata/explore_feed.dart'
    show ExploreNoSlides;
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_bands.dart';

import '../../support/stremio_catalog_fakes.dart';
import 'support/explore_catalogs_fakes.dart';

const _offline = CatalogRowFailed(FailureReason.offline);
const _other = CatalogRowFailed(FailureReason.other);
const _check = CatalogRowFailed(FailureReason.needsCheck, host: 'films.test');

ExploreViewState _viewOf(ExploreCatalogsState? state) =>
    exploreViewStateOf(exploreStremioFeed, state);

ExplorePage _pageOf(ExploreCatalogsState state) =>
    _viewOf(state).body as ExplorePage;

void main() {
  test('until the add-ons are known the page waits: its hero loads, it has no '
      'row, no chip and no notice, and Search stays', () {
    for (final state in [
      null,
      const ExploreCatalogsState(catalogs: BrowsableCatalogsWaiting()),
    ]) {
      final view = _viewOf(state);
      expect(view.mode, ExploreMode.stremio);
      expect(
        view.body,
        const ExplorePage(
          hero: ExploreHeroView(loading: true),
          rows: [],
          feedGeneration: 0,
        ),
        reason: '$state',
      );
      expect(view.chips, isEmpty, reason: '$state');
      expect(view.noStreams, isFalse, reason: '$state');
      expect(view.searches, isTrue, reason: '$state');
      expect(exploreEntryStopOf(view), 'explore-hero.art', reason: '$state');
      expect(exploreHeroLoads(view), isTrue, reason: '$state');
    }
  });

  test('each state in the place of the page, its entry stop, and no chip or '
      'notice over it', () {
    for (final (state, body, stop) in [
      (
        catalogsState(addons: []),
        const ExploreNoCatalogs(ExploreNoRows.noAddons),
        'explore-state.addons',
      ),
      (
        // An add-on that only finds streams.
        catalogsState(
          addons: [
            addonAt('links.test', resources: ['stream']),
          ],
        ),
        const ExploreNoCatalogs(ExploreNoRows.noCatalogs),
        'explore-state.addons',
      ),
      (
        // One that only lists, with nothing that can be browsed.
        catalogsState(addons: [addonWith('films.test', 0, streams: false)]),
        const ExploreNoCatalogs(ExploreNoRows.noCatalogs),
        'explore-state.addons',
      ),
      (
        catalogsState(every: const CatalogRowEmpty()),
        const ExploreNoCatalogs(ExploreNoRows.allEmpty),
        'explore-state.retry',
      ),
      (
        const ExploreCatalogsState(catalogs: BrowsableCatalogsOff()),
        const ExploreNoCatalogs(ExploreNoRows.off),
        'explore-source',
      ),
      (
        catalogsState(every: _other),
        const ExploreFailed(FailureReason.other),
        'explore-state.retry',
      ),
      (
        // One row was offline, and one nobody has asked.
        catalogsState(
          every: _other,
          rows: {1: _offline, 3: const CatalogRowIdle()},
        ),
        const ExploreFailed(FailureReason.offline),
        'explore-state.retry',
      ),
    ]) {
      final view = _viewOf(state);
      expect(view.body, body);
      expect(exploreEntryStopOf(view), stop, reason: '$body');
      expect(exploreHasStop(view, stop), isTrue, reason: '$body');
      expect(view.chips, isEmpty, reason: '$body');
      expect(view.noStreams, isFalse, reason: '$body');
      expect(exploreNextBandOf(view, exploreHeaderBand, 1), isNull);
    }
  });

  test('the page failed by the rule of the other modes: a row that loads, '
      'shows or was not asked keeps it, an empty one counts for nothing', () {
    for (final (rows, failed) in [
      ({0: const CatalogRowLoading()}, false),
      ({0: catalogRow(3)}, false),
      ({0: const CatalogRowIdle()}, false),
      ({0: const CatalogRowEmpty()}, true),
    ]) {
      expect(
        _viewOf(catalogsState(every: _other, rows: rows)).body,
        failed ? const ExploreFailed(FailureReason.other) : isA<ExplorePage>(),
        reason: '$rows',
      );
    }
  });

  test('a row that the person can bring back by clearing a check keeps the '
      'page, though every row failed', () {
    final view = _viewOf(catalogsState(every: _other, rows: {2: _check}));
    final page = view.body as ExplorePage;
    expect(page.rows[2].host, 'films.test');
    expect(page.rows[2].reason, FailureReason.needsCheck);
    expect(page.hero.noSlides, isNull, reason: 'it is still waited for');
    final verify = 'explore-stremio.${page.rows[2].id}.verify';
    expect(exploreHasStop(view, verify), isTrue);
    expect(
      exploreHasStop(view, 'explore-stremio.${page.rows[1].id}.verify'),
      isFalse,
      reason: 'its site wants none',
    );
    // A check with no host is one the person can do nothing about.
    expect(
      _viewOf(
        catalogsState(every: const CatalogRowFailed(FailureReason.needsCheck)),
      ).body,
      const ExploreFailed(FailureReason.needsCheck),
    );
  });

  test("the rows: the catalogs' order, each called by its catalog's id, with "
      'its state, its titles and the room it takes', () {
    final state = catalogsState(
      addons: [addonWith('films.test', 6)],
      rows: {
        0: catalogRow(3),
        1: catalogRow(2, from: 11, landscape: true),
        2: const CatalogRowEmpty(),
        3: _check,
        4: const CatalogRowIdle(),
      },
      wide: {5},
    );
    final rows = _pageOf(state).rows;
    expect(
      [for (final row in rows) row.id],
      [for (final row in state.rows) row.catalog.id],
    );
    expect({for (final row in rows) row.id}, hasLength(6));
    expect([for (final row in rows) row.index], [0, 1, 2, 3, 4, 5]);
    expect(
      [for (final row in rows) (row.status, row.shape)],
      [
        (ExploreRowStatus.shown, ExploreRowShape.titled),
        (ExploreRowStatus.shown, ExploreRowShape.wide),
        (ExploreRowStatus.empty, ExploreRowShape.gone),
        (ExploreRowStatus.failed, ExploreRowShape.titled),
        (ExploreRowStatus.loading, ExploreRowShape.titled),
        (ExploreRowStatus.loading, ExploreRowShape.wide),
      ],
    );
    expect(rows[0].items, catalogItems(3));
    expect(rows[1].items, catalogItems(2, from: 11, landscape: true));

    // An add-on switched on above it moves a row, and changes nothing else.
    final moved = _pageOf(
      catalogsState(
        addons: [
          addonWith('shows.test', 2, name: 'Made-up Shows'),
          addonWith('films.test', 6),
        ],
        rows: {2: catalogRow(3)},
      ),
    ).rows[2];
    expect(moved.id, rows[0].id);
    expect(moved.index, 2);
    expect(moved.items, rows[0].items);
  });

  test('the hero: its titles by their background, else their poster, with the '
      "add-on's name and no rating; why it has none", () {
    final [first, second] = catalogItems(2);
    final items = [
      first,
      second,
      BrowseItem(
        title: 'Made-up title 3',
        target: second.target,
        posterUrl: 'https://img.test/3.jpg',
      ),
    ];
    final state = catalogsState(rows: {1: CatalogRowShown(items)});
    final hero = _pageOf(state).hero;
    expect(hero.loading, isFalse);
    expect(hero.slides, hasLength(3));
    final slide = hero.slides.first;
    expect(slide.target, items.first.target);
    expect(slide.title, 'Made-up title 1');
    expect(slide.type, MultimediaContentType.movie);
    expect(slide.backdropUrl, 'https://img.test/1-wide.jpg');
    expect(slide.genres, ['Drama', 'Mystery']);
    expect(slide.year, 2020);
    expect(slide.rating, isNull);
    expect(slide.provider, 'Made-up Films');
    expect(hero.slides.last.backdropUrl, 'https://img.test/3.jpg');
    expect(hero.slides.last.type, MultimediaContentType.other);

    // No title with a picture: a failure when a row failed, else nothing here.
    ExploreNoSlides? none(Map<int, CatalogRowLoad> rows) =>
        _pageOf(catalogsState(rows: rows, hero: const CatalogHeroNone()))
            .hero
            .noSlides;
    expect(none({0: _other}), ExploreNoSlides.failed);
    expect(none({0: catalogRow(2)}), ExploreNoSlides.nothingHere);
  });

  test('the entry: the hero, else the first row that is not empty by its id, '
      "else Search, or the source where the header has no Search", () {
    ExploreViewState bare(
      Map<int, CatalogRowLoad> rows, {
      CatalogRowLoad every = const CatalogRowLoading(),
      bool searches = true,
    }) => _viewOf(
      catalogsState(
        addons: [addonWith('films.test', 4, streams: false)],
        every: every,
        rows: rows,
        hero: const CatalogHeroNone(),
        searches: searches,
      ),
    );
    final page = bare({0: const CatalogRowEmpty(), 1: catalogRow(3)});
    final second = (page.body as ExplorePage).rows[1].id;
    expect(exploreEntryStopOf(page), 'explore-stremio.$second.0');
    expect(exploreRowOneOf(page), 1);
    // The hero of a page with a failed row has its Retry.
    expect(
      exploreEntryStopOf(bare({0: _other, 1: catalogRow(3)})),
      'explore-hero.art',
    );

    expect(bare({0: catalogRow(1)}).searches, isTrue);
    final none = bare({0: catalogRow(1)}, searches: false);
    expect(none.searches, isFalse, reason: 'nothing to ask, and no streams');
    expect(exploreHasStop(none, 'explore-search'), isFalse);
    expect(exploreHasStop(none, 'explore-source'), isTrue);
    expect(exploreHasStop(none, 'explore-addons'), isTrue);
    expect(exploreHasStop(none, 'explore-filters'), isFalse);
  });

  test('Search shows while an add-on takes a search or serves streams; the '
      'notice while none serves streams', () {
    for (final (streams, searches) in [
      (true, true),
      (true, false),
      (false, true),
      (false, false),
    ]) {
      final view = _viewOf(
        catalogsState(
          addons: [addonWith('films.test', 2, streams: streams)],
          searches: searches,
        ),
      );
      final why = 'streams $streams, searches $searches';
      expect(view.searches, streams || searches, reason: why);
      expect(view.noStreams, !streams, reason: why);
    }
    expect(
      _viewOf(const ExploreCatalogsState(catalogs: BrowsableCatalogsOff()))
          .searches,
      isFalse,
    );
  });

  test('the chip counts every catalog, an empty one too, and names the add-on '
      'while it is the one', () {
    final one = _viewOf(
      catalogsState(
        addons: [addonWith('films.test', 4, logo: 'https://films.test/i.png')],
        rows: {0: const CatalogRowEmpty(), 1: catalogRow(2)},
      ),
    );
    expect(one.chips, const [
      ExploreAddonsChip(
        addons: 1,
        catalogs: 4,
        name: 'Made-up Films',
        icon: 'https://films.test/i.png',
      ),
    ]);
    final two = _viewOf(
      catalogsState(
        addons: [
          addonWith('films.test', 4),
          addonAt('links.test', resources: ['stream']),
          addonWith('shows.test', 2, name: 'Made-up Shows'),
        ],
      ),
    );
    expect(two.chips, const [
      ExploreAddonsChip(addons: 2, catalogs: 6),
    ], reason: 'an add-on with no catalog brings no row');
  });

  test('a stop of a row is told by its name: gone with its add-on, kept as the '
      'row moves, and held by what the row shows', () {
    final films = addonWith('films.test', 2);
    final shows = addonWith('shows.test', 2, name: 'Made-up Shows');
    final both = _viewOf(
      catalogsState(
        addons: [shows, films],
        rows: {0: catalogRow(2), 2: catalogRow(3), 3: _other},
      ),
    );
    final rows = (both.body as ExplorePage).rows;
    final card = 'explore-stremio.${rows[2].id}.1';
    expect(exploreRowOfStop(card, ExploreMode.stremio), rows[2].id);
    expect(exploreRowOfStop(card, ExploreMode.tmdb), isNull);
    expect(exploreRowOfStop('explore-search', ExploreMode.stremio), isNull);
    expect(exploreHasStop(both, card), isTrue);
    expect(exploreHasStop(both, 'explore-tmdb.0.1'), isFalse);

    // The add-on above it goes: the row is the first now.
    final alone = _viewOf(
      catalogsState(addons: [films], rows: {0: catalogRow(3)}),
    );
    expect(exploreHasStop(alone, card), isTrue);
    expect(exploreRowBandOf(alone, rows[2].id), 0);
    expect(exploreRowBandOf(alone, rows[0].id), isNull);
    expect(
      exploreHasStop(alone, 'explore-stremio.${rows[0].id}.0'),
      isFalse,
      reason: 'its add-on is gone',
    );
    final failed = (both.body as ExplorePage).rows[3];
    expect(
      exploreFirstStopOf(ExploreMode.stremio, failed),
      'explore-stremio.${failed.id}.retry',
    );
  });

  test('two views of equal catalogs are equal, and one part that differs tells '
      'them apart', () {
    ExploreCatalogsState state({
      CatalogRowLoad? row,
      bool streams = true,
      bool searches = true,
      Set<int> wide = const {},
    }) => catalogsState(
      addons: [addonWith('films.test', 2, streams: streams)],
      rows: {0: row ?? catalogRow(2)},
      searches: searches,
      wide: wide,
    );
    final view = _viewOf(state());
    expect(_viewOf(state()), view);
    expect(_viewOf(state()).hashCode, view.hashCode);
    for (final (what, other) in [
      ('a title more', state(row: catalogRow(3))),
      ('no streams', state(streams: false)),
      ('landscape', state(wide: {1})),
      ('a check to clear', state(row: _check)),
    ]) {
      expect(_viewOf(other), isNot(view), reason: what);
    }
    expect(
      _viewOf(state(row: _check)),
      isNot(
        _viewOf(state(row: const CatalogRowFailed(FailureReason.needsCheck))),
      ),
      reason: 'the host alone',
    );
  });

  test("no toString of it holds an address, an add-on's name or a title", () {
    final view = _viewOf(
      catalogsState(
        addons: [
          addonWith(
            'films.test',
            4,
            logo: 'https://films.test/$kMadeUpAddonKey/icon.png',
            streams: false,
          ),
        ],
        rows: {0: catalogRow(3), 1: _check, 2: const CatalogRowEmpty()},
      ),
    );
    final page = view.body as ExplorePage;
    final texts = [
      '$view',
      '$page',
      '${page.hero}',
      for (final slide in page.hero.slides) '$slide',
      for (final row in page.rows) '$row',
      for (final chip in view.chips) '$chip',
    ];
    expect(texts, hasLength(greaterThan(9)), reason: 'every part was read');
    for (final needle in [
      kMadeUpAddonKey,
      '://',
      '.test',
      '.jpg',
      '.png',
      'Made-up',
      'Catalog 1',
    ]) {
      expect([
        for (final text in texts)
          if (text.contains(needle)) needle,
      ], isEmpty);
    }
  });
}
