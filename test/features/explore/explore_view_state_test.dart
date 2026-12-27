// Plan 3F, Task 3F-8 (Ruling 3F-14; Rulings 3F-10, 3F-15 and 3F-16):
// Explore's view state, as exploreViewStateOf makes it of the feed's live
// state. The chips: the shown mode's genre, year and rating, then the
// Language chip in TMDB mode while the language isn't en-US, named
// from the table, or the Title Lang chip in Anime mode always, with no ×;
// none while TMDB mode needs a key (Ruling 3F-64).
// The page failed as Ruling 3F-55 says, rows not asked yet counting for
// nothing. The stop a TV enters Explore on, by the hero's state, the rows' or
// the page's (plan 3S). A slide's year (plan 3S) and its rating. Value
// equality. And no view state's toString holds an address or a key.
// Since plan 3S (decisions 15 to 18), a row that came back empty or is gone
// counts for nothing either; the two rows that are gone while Movies & Shows
// is narrowed; the hero's line; why it has no slide, and whether it has
// something to press; and the room each row takes.
//
// Every title, id, host and address is made up. The one key is the fakes'
// made-up TMDB key: never printed, and compared with each text by truth
// value alone.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show AniListMedia, AniListTitleLanguage, TmdbListItem;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';

import 'support/explore_fakes.dart';

/// TMDB's genre the cases filter by, made up.
const _action = ExploreGenre('28', 'Made-up Action');

/// AniList's genre the cases filter by, by its own name.
const _anime = ExploreGenre('Action', 'Action');

/// The language [kExploreLanguages] lists under [code].
ExploreLanguage _listed(String code) =>
    kExploreLanguages.firstWhere((language) => language.code == code);

/// The view of a feed in [mode] whose hero is [hero], its first rows [rows]
/// and every other row [every].
ExploreViewState _page(
  ExploreMode mode,
  ExploreHeroLoad hero,
  List<ExploreRowLoad> rows, {
  ExploreRowLoad every = const ExploreRowIdle(),
}) => exploreViewStateOf(
  exploreLive(
    mode: mode,
    tmdb: exploreModeFeed(
      ExploreMode.tmdb,
      hero: hero,
      every: every,
      rows: rows.asMap(),
    ),
    anime: exploreModeFeed(
      ExploreMode.anime,
      generation: 2,
      hero: hero,
      every: every,
      rows: rows.asMap(),
    ),
  ),
);

/// What a text must not hold: an address, or a part of one, or a key.
const _addressNeedles = [
  '://',
  'http',
  '127.0.0.1',
  '/t/p/',
  '/poster/',
  '/backdrop/',
  '/logo/',
  '.png',
  '.svg',
  '.jpg',
  'api_key',
];

void main() {
  test('the chips: genre, year and rating; Language only off en-US in TMDB '
      'mode; Title Lang always in Anime mode', () {
    const filters = ExploreFilters(genre: _action, year: 2020, rating: 7);
    // TMDB mode in en-US: the three filters, no Language chip.
    final atDefault = exploreViewStateOf(
      exploreLive(tmdb: exploreModeFeed(ExploreMode.tmdb, filters: filters)),
    );
    expect(atDefault.filters, filters);
    expect(atDefault.chips, const [
      ExploreGenreChip(_action),
      ExploreYearChip(2020),
      ExploreRatingChip(7),
    ]);

    // Off en-US: the Language chip last, its English name from the table.
    final kannada = exploreViewStateOf(
      exploreLive(
        language: 'kn-IN',
        tmdb: exploreModeFeed(ExploreMode.tmdb, filters: filters),
      ),
    );
    expect(kannada.chips, [
      const ExploreGenreChip(_action),
      const ExploreYearChip(2020),
      const ExploreRatingChip(7),
      ExploreLanguageChip(_listed('kn-IN')),
    ]);
    final language = kannada.chips.last as ExploreLanguageChip;
    expect(language.language.name, 'Kannada');
    // With no filter, the Language chip alone.
    expect(exploreViewStateOf(exploreLive(language: 'pt-BR')).chips, [
      ExploreLanguageChip(_listed('pt-BR')),
    ]);
    // A code the table doesn't list has none, and no name stands in.
    expect(exploreViewStateOf(exploreLive(language: 'xx-XX')).chips, isEmpty);
    // While TMDB mode needs a key, missing or refused, no chip, though the
    // filters and the language are held: with no key nothing is filtered,
    // and Filters is hidden (Ruling 3F-64). A usable key gives all four.
    ExploreViewState heldWith(ExploreKeyState keyState) => exploreViewStateOf(
      exploreLive(
        language: 'fr-FR',
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          filters: filters,
          key: keyState,
        ),
      ),
    );
    for (final keyState in [ExploreKeyState.missing, ExploreKeyState.refused]) {
      final held = heldWith(keyState);
      expect(held.body, isA<ExploreNeedsKey>(), reason: keyState.name);
      expect(held.filters, filters, reason: keyState.name);
      expect(held.language, 'fr-FR', reason: keyState.name);
      expect(held.chips, isEmpty, reason: keyState.name);
    }
    expect(heldWith(ExploreKeyState.usable).chips, [
      const ExploreGenreChip(_action),
      const ExploreYearChip(2020),
      const ExploreRatingChip(7),
      ExploreLanguageChip(_listed('fr-FR')),
    ]);

    // Anime mode: the Title Lang chip always, last, and no Language chip
    // whatever the language. TMDB's filters stay TMDB's.
    final anime = exploreViewStateOf(
      exploreLive(
        mode: ExploreMode.anime,
        language: 'kn-IN',
        tmdb: exploreModeFeed(ExploreMode.tmdb, filters: filters),
      ),
    );
    expect(anime.filters, const ExploreFilters());
    expect(anime.chips, const [
      ExploreTitleLanguageChip(AniListTitleLanguage.english),
    ]);
    final filtered = exploreViewStateOf(
      exploreLive(
        mode: ExploreMode.anime,
        titleLanguage: AniListTitleLanguage.romaji,
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          filters: const ExploreFilters(genre: _anime, year: 2021, rating: 8),
        ),
      ),
    );
    expect(filtered.chips, const [
      ExploreGenreChip(_anime),
      ExploreYearChip(2021),
      ExploreRatingChip(8),
      ExploreTitleLanguageChip(AniListTitleLanguage.romaji),
    ]);
  });

  // Plan 3S, decision 13.
  test('exploreEntryStopOf is the hero while it shows a slide, is still to '
      'land or has a Retry or a Clear; else the first row that is not empty, '
      "on its card 1 or its Retry; and with no such row, the header's "
      'Search', () {
    const empty = ExploreRowEmpty();
    // A reason that keeps the page: a lone offline failure, the rest not asked
    // yet, is the offline page (Ruling 3F-55), whose stop the case of rows not
    // asked yet reads.
    const failed = ExploreRowFailed(FailureReason.other);
    for (final mode in kExploreFeedModes) {
      final name = mode.name;
      final (hero, shown) = switch (mode) {
        ExploreMode.tmdb => (exploreTmdbHero(2), exploreTmdbRow(3)),
        _ => (exploreAnimeHero(2), exploreAnimeRow(3)),
      };
      final loads = [const ExploreRowIdle(), const ExploreRowLoading(), shown];

      // The hero, whatever the rows are.
      for (final hero in [
        const ExploreHeroIdle(),
        const ExploreHeroLoading(),
        hero,
        // With no slide, the card that says why has one thing to press.
        const ExploreHeroNone(ExploreNoSlides.failed),
        const ExploreHeroNone(ExploreNoSlides.nothingMatches),
      ]) {
        for (final first in [...loads, empty, failed]) {
          expect(
            exploreEntryStopOf(_page(mode, hero, [first])),
            'explore-hero.art',
            reason: '$name: $hero, $first',
          );
        }
      }

      // No slide to show, and nothing to press.
      String entry(List<ExploreRowLoad> rows) =>
          exploreEntryStopOf(_page(mode, const ExploreHeroNone(), rows));
      for (final first in loads) {
        expect(entry([first]), 'explore-$name.0.0', reason: '$first');
      }
      expect(entry([failed]), 'explore-$name.0.retry');
      expect(entry([shown, failed, empty]), 'explore-$name.0.0');
      expect(entry([empty]), 'explore-$name.1.0');
      expect(entry([empty, failed, shown]), 'explore-$name.1.retry');
      expect(entry([empty, empty, shown]), 'explore-$name.2.0');
      expect(
        exploreEntryStopOf(
          _page(mode, const ExploreHeroNone(), const [], every: empty),
        ),
        'explore-search',
      );
    }
  });

  test('exploreEntryStopOf is explore-state.anime with no key, and '
      'explore-state.retry when the page failed', () {
    final missing = exploreViewStateOf(
      exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.missing),
      ),
    );
    expect(missing.body, const ExploreNeedsKey(refused: false));
    expect(exploreEntryStopOf(missing), 'explore-state.anime');

    final refused = exploreViewStateOf(
      exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.refused),
      ),
    );
    expect(refused.body, const ExploreNeedsKey(refused: true));
    expect(exploreEntryStopOf(refused), 'explore-state.anime');

    final failed = exploreViewStateOf(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          every: const ExploreRowFailed(FailureReason.other),
        ),
      ),
    );
    expect(failed.body, const ExploreFailed(FailureReason.other));
    expect(exploreEntryStopOf(failed), 'explore-state.retry');

    final animeFailed = exploreViewStateOf(
      exploreLive(
        mode: ExploreMode.anime,
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          every: const ExploreRowFailed(FailureReason.offline),
        ),
      ),
    );
    expect(animeFailed.body, const ExploreFailed(FailureReason.offline));
    expect(exploreEntryStopOf(animeFailed), 'explore-state.retry');
  });

  test("rows not asked yet don't count: the asked rows all failed is "
      'ExploreFailed when one was offline, else the page', () {
    const offline = ExploreRowFailed(FailureReason.offline);
    const other = ExploreRowFailed(FailureReason.other);

    // The view of [mode]'s feed whose rows are [rows] by index, every other
    // row not asked yet.
    ExploreViewState viewOf(
      Map<int, ExploreRowLoad> rows, {
      ExploreMode mode = ExploreMode.tmdb,
    }) => exploreViewStateOf(switch (mode) {
      ExploreMode.tmdb => exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, rows: rows),
      ),
      _ => exploreLive(
        mode: ExploreMode.anime,
        anime: exploreModeFeed(ExploreMode.anime, generation: 2, rows: rows),
      ),
    });

    // (a) Rows 1-3 failed offline, the rest not asked yet: the offline page,
    // entered at its Retry, in either mode.
    for (final mode in kExploreFeedModes) {
      final view = viewOf({0: offline, 1: offline, 2: offline}, mode: mode);
      expect(
        view.body,
        const ExploreFailed(FailureReason.offline),
        reason: mode.name,
      );
      expect(
        exploreEntryStopOf(view),
        'explore-state.retry',
        reason: mode.name,
      );
    }
    // (b) Rows 1-3 failed other: the page, whose rows not asked yet read as
    // loading, and ask as their slots are built.
    final lasting = viewOf({0: other, 1: other, 2: other}).body;
    expect(lasting, isA<ExplorePage>());
    expect(
      [for (final row in (lasting as ExplorePage).rows) row.status],
      [
        for (var row = 0; row < 3; row++) ExploreRowStatus.failed,
        for (var row = 3; row < 8; row++) ExploreRowStatus.loading,
      ],
    );
    // (c) Row 1 failed other, rows 2-3 offline: offline.
    expect(
      viewOf({0: other, 1: offline, 2: offline}).body,
      const ExploreFailed(FailureReason.offline),
    );
    // (d) Rows 1-2 failed offline, row 3 loading: the page.
    expect(
      viewOf({0: offline, 1: offline, 2: const ExploreRowLoading()}).body,
      isA<ExplorePage>(),
    );
    // (e) Row 1 shown, rows 2-3 failed offline: the page.
    expect(
      viewOf({0: exploreTmdbRow(2), 1: offline, 2: offline}).body,
      isA<ExplorePage>(),
    );
    // (f) Row 1 empty, rows 2-3 failed offline: offline, as an empty row
    // goes, and doesn't count (plan 3S, decision 17).
    expect(
      viewOf({0: const ExploreRowEmpty(), 1: offline, 2: offline}).body,
      const ExploreFailed(FailureReason.offline),
    );
    // (g) Every row not asked yet: the page.
    expect(viewOf({}).body, isA<ExplorePage>());
  });

  test("rows that came back empty or are gone don't count when the page "
      'decides that every row failed', () {
    const other = ExploreRowFailed(FailureReason.other);
    const empty = ExploreRowEmpty();
    // Under a genre only films have: rows 3, 7 and 8 are empty, and rows 2 and
    // 5 gone, never asked.
    ExploreBody bodyOf(
      Map<int, ExploreRowLoad> films, {
      ExploreFilters filters = const ExploreFilters(genre: _action),
      String language = kExploreDefaultLanguage,
    }) => exploreViewStateOf(
      exploreLive(
        language: language,
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          filters: filters,
          rows: {2: empty, 6: empty, 7: empty, ...films},
        ),
      ),
    ).body;

    const failed = {0: other, 3: other, 5: other};
    expect(bodyOf(failed), const ExploreFailed(FailureReason.other));
    // Narrowed by a language alone, the same.
    expect(
      bodyOf(failed, filters: const ExploreFilters(), language: 'hi-IN'),
      const ExploreFailed(FailureReason.other),
    );
    // A film row that loads, or isn't asked yet, keeps the page.
    for (final load in const [ExploreRowLoading(), ExploreRowIdle()]) {
      expect(bodyOf({...failed, 5: load}), isA<ExplorePage>(), reason: '$load');
    }
    // Not narrowed, rows 2 and 5 are there, and are still to be asked.
    expect(bodyOf(failed, filters: const ExploreFilters()), isA<ExplorePage>());
    // Nothing matches: no row failed, and the page's hero says it.
    expect(bodyOf({0: empty, 3: empty, 5: empty}), isA<ExplorePage>());

    // In Anime too: an empty row beside five that failed.
    expect(
      exploreViewStateOf(
        exploreLive(
          mode: ExploreMode.anime,
          anime: exploreModeFeed(
            ExploreMode.anime,
            generation: 2,
            every: other,
            rows: {4: empty},
          ),
        ),
      ).body,
      const ExploreFailed(FailureReason.other),
    );
  });

  test('while a filter or a language narrows Movies & Shows, rows 2 and 5 are '
      'gone, and in Anime none is', () {
    List<int> goneOf(ExploreViewState view) => [
      for (final row in (view.body as ExplorePage).rows)
        if (row.status == ExploreRowStatus.empty) row.index,
    ];

    final plain = exploreViewStateOf(exploreLive());
    expect(plain.narrowed, isFalse);
    expect(goneOf(plain), isEmpty);

    for (final narrowed in [
      exploreLive(language: 'kn-IN'),
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          filters: const ExploreFilters(rating: 9),
        ),
      ),
    ]) {
      final view = exploreViewStateOf(narrowed);
      expect(view.narrowed, isTrue);
      expect(goneOf(view), [1, 4]);
      expect((view.body as ExplorePage).rows, hasLength(8));
    }

    final anime = exploreViewStateOf(
      exploreLive(
        mode: ExploreMode.anime,
        language: 'kn-IN',
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          filters: const ExploreFilters(genre: _anime),
        ),
      ),
    );
    expect(anime.narrowed, isFalse);
    expect(goneOf(anime), isEmpty);
  });

  test('the hero has its titles, and says why it has none', () {
    ExploreHeroView heroOf(ExploreHeroLoad load) =>
        (exploreViewStateOf(
                  exploreLive(
                    tmdb: exploreModeFeed(ExploreMode.tmdb, hero: load),
                  ),
                ).body
                as ExplorePage)
            .hero;

    final slides = exploreTmdbHero(2).slides;
    final shown = heroOf(ExploreHeroShown(slides));
    expect(shown.slides, hasLength(2));
    expect(shown.noSlides, isNull);
    expect(shown.hasAction, isTrue);
    // A failure has Retry and the filters Clear; where there is nothing, there
    // is nothing to press.
    for (final (why, action) in const [
      (ExploreNoSlides.failed, true),
      (ExploreNoSlides.nothingMatches, true),
      (ExploreNoSlides.nothingHere, false),
    ]) {
      final hero = heroOf(ExploreHeroNone(why));
      expect(hero.loading, isFalse, reason: '$why');
      expect(hero.slides, isEmpty, reason: '$why');
      expect(hero.noSlides, why);
      expect(hero.hasAction, action, reason: '$why');
    }
    for (final load in const [ExploreHeroIdle(), ExploreHeroLoading()]) {
      expect(heroOf(load), const ExploreHeroView(loading: true));
      expect(heroOf(load).noSlides, isNull);
      expect(heroOf(load).hasAction, isFalse);
    }

    // It is part of what a hero is.
    expect(
      heroOf(const ExploreHeroNone(ExploreNoSlides.failed)),
      isNot(heroOf(const ExploreHeroNone())),
    );
  });

  test('a row takes the room of its posters in every state but one: a row that '
      'came back empty is gone', () {
    // Plan 3S, decision 17.
    for (final status in ExploreRowStatus.values) {
      expect(
        ExploreRowView(index: 0, status: status).shape,
        status == ExploreRowStatus.empty
            ? ExploreRowShape.gone
            : ExploreRowShape.posters,
        reason: status.name,
      );
    }
  });

  test('equal states are equal, and a changed row is not', () {
    // Each feed made afresh, so that no part is shared.
    ExploreFeedLive feed({
      ExploreRowLoad row4 = const ExploreRowLoading(),
      ExploreHeroLoad? hero,
      int generation = 7,
    }) => exploreLive(
      language: 'kn-IN',
      tmdb: exploreModeFeed(
        ExploreMode.tmdb,
        generation: generation,
        filters: const ExploreFilters(genre: _action, year: 2020),
        hero: hero ?? exploreTmdbHero(3),
        rows: {
          0: exploreTmdbRow(4),
          1: const ExploreRowEmpty(),
          2: const ExploreRowFailed(FailureReason.offline),
          3: row4,
        },
      ),
    );

    final a = exploreViewStateOf(feed());
    final b = exploreViewStateOf(feed());
    expect(identical(a, b), isFalse);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.body, isA<ExplorePage>());

    // A row that landed.
    expect(exploreViewStateOf(feed(row4: exploreTmdbRow(2))), isNot(a));
    // A row that landed other titles.
    expect(
      exploreViewStateOf(feed(row4: exploreTmdbRow(2, from: 50))),
      isNot(exploreViewStateOf(feed(row4: exploreTmdbRow(2)))),
    );
    // A row that failed for another reason.
    expect(
      exploreViewStateOf(
        feed(row4: const ExploreRowFailed(FailureReason.offline)),
      ),
      isNot(
        exploreViewStateOf(
          feed(row4: const ExploreRowFailed(FailureReason.other)),
        ),
      ),
    );
    // Another hero, and another generation.
    expect(exploreViewStateOf(feed(hero: exploreTmdbHero(2))), isNot(a));
    expect(exploreViewStateOf(feed(generation: 8)), isNot(a));

    // Anime's titles in another language are other titles.
    ExploreViewState anime(AniListTitleLanguage titles) => exploreViewStateOf(
      exploreLive(
        mode: ExploreMode.anime,
        titleLanguage: titles,
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          rows: {0: exploreAnimeRow(3)},
        ),
      ),
    );
    expect(
      anime(AniListTitleLanguage.english),
      anime(AniListTitleLanguage.english),
    );
    final page = anime(AniListTitleLanguage.romaji).body as ExplorePage;
    expect(page.rows.first.items.first.title, 'Meido appu 1');
    expect(
      anime(AniListTitleLanguage.romaji),
      isNot(anime(AniListTitleLanguage.english)),
    );
  });

  test("no view state's toString holds an address or a key", () {
    // Art whose addresses hold every needle, and the made-up key in a query.
    const art = 'https://image.tmdb.explore.test/t/p/w500';
    final film = TmdbListItem(
      kind: TmdbKind.movie,
      id: 1,
      title: 'Made-up film 1',
      posterUrl: '$art/poster/1.jpg?api_key=$exploreMadeUpTmdbKey',
      backdropUrl: '$art/backdrop/1.png',
      releaseDate: DateTime.utc(2024, 5, 1),
      voteAverage: 7.5,
    );
    const media = AniListMedia(
      id: 2,
      titleEnglish: 'Made-up anime 2',
      coverUrl: 'http://127.0.0.1/poster/2.jpg',
      bannerUrl: 'http://127.0.0.1/backdrop/2.jpg',
      format: 'MOVIE',
      genres: ['Action'],
    );
    final tmdb = exploreViewStateOf(
      exploreLive(
        language: 'kn-IN',
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          filters: const ExploreFilters(genre: _action, year: 2020, rating: 6),
          hero: ExploreHeroShown([
            ExploreTmdbSlide(
              item: film,
              logoUrl: '$art/logo/1.svg?api_key=$exploreMadeUpTmdbKey',
              genres: const ['Made-up drama'],
            ),
          ]),
          rows: {
            0: ExploreRowShown([ExploreTmdbItem(film)]),
            1: const ExploreRowFailed(FailureReason.offline),
            2: const ExploreRowEmpty(),
          },
        ),
      ),
    );
    final anime = exploreViewStateOf(
      exploreLive(
        mode: ExploreMode.anime,
        titleLanguage: AniListTitleLanguage.native,
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          filters: const ExploreFilters(genre: _anime),
          hero: const ExploreHeroShown([
            ExploreAniListSlide(
              media: media,
              logoUrl: 'https://art.anizip.explore.test/logo/2.png',
              fanartUrl: 'https://art.anizip.explore.test/fanart/2.jpg',
            ),
          ]),
          rows: {
            0: const ExploreRowShown([ExploreAniListItem(media)]),
          },
        ),
      ),
    );
    final needsKey = exploreViewStateOf(
      exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.refused),
      ),
    );
    final failed = exploreViewStateOf(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          every: const ExploreRowFailed(FailureReason.offline),
        ),
      ),
    );
    // The view does carry the addresses, for the screen to draw.
    final tmdbPage = tmdb.body as ExplorePage;
    expect(tmdbPage.hero.slides.single.logoUrl, isNotNull);
    expect(tmdbPage.rows.first.items.single.posterUrl, isNotNull);
    expect(
      (anime.body as ExplorePage).hero.slides.single.backdropUrl,
      isNotNull,
    );

    final texts = <String>[];
    for (final view in [tmdb, anime, needsKey, failed]) {
      texts
        ..add('$view')
        ..add('${view.body}')
        ..addAll([for (final chip in view.chips) '$chip']);
      if (view.body case ExplorePage(:final hero, :final rows)) {
        texts
          ..add('$hero')
          ..addAll([for (final slide in hero.slides) '$slide'])
          ..addAll([for (final row in rows) '$row']);
      }
    }
    var holding = 0;
    for (final text in texts) {
      if (text.contains(exploreMadeUpTmdbKey) ||
          _addressNeedles.any(text.contains)) {
        holding++;
      }
    }
    expect(texts.length, greaterThan(30), reason: 'every part was read');
    expect(holding, 0, reason: 'a toString held an address or the key');
  });

  test("a TMDB slide's rating is its vote average above 0, and none at 0 "
      'or with no vote (SRCH-24)', () {
    // Where the rule lives (Ruling 3F-72, M2): the hero draws what the
    // view gives it.
    TmdbListItem film(int id, double? vote) => TmdbListItem(
      kind: TmdbKind.movie,
      id: id,
      title: 'Made-up film $id',
      voteAverage: vote,
    );
    final view = exploreViewStateOf(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          hero: ExploreHeroShown([
            ExploreTmdbSlide(item: film(1, 7.5)),
            ExploreTmdbSlide(item: film(2, 0)),
            ExploreTmdbSlide(item: film(3, null)),
            ExploreTmdbSlide(item: film(4, 0.1)),
          ]),
        ),
      ),
    );
    final slides = (view.body as ExplorePage).hero.slides;
    expect([for (final slide in slides) slide.rating], [7.5, null, null, 0.1]);
  });

  test("a slide's year is its card's: a TMDB title's release, an anime's "
      "season, else its start, and none while it isn't released (SRCH-27)", () {
    List<int?> yearsOf(ExploreFeedLive feed) => [
      for (final slide
          in (exploreViewStateOf(feed).body as ExplorePage).hero.slides)
        slide.year,
    ];
    TmdbListItem film(int id, DateTime? release) => TmdbListItem(
      kind: TmdbKind.movie,
      id: id,
      title: 'Made-up film $id',
      releaseDate: release,
    );
    expect(
      yearsOf(
        exploreLive(
          tmdb: exploreModeFeed(
            ExploreMode.tmdb,
            hero: ExploreHeroShown([
              ExploreTmdbSlide(item: film(1, DateTime.utc(2019, 12, 31))),
              ExploreTmdbSlide(item: film(2, null)),
            ]),
          ),
        ),
      ),
      [2019, null],
    );
    AniListMedia media(int id, {int? season, int? start, String? status}) =>
        AniListMedia(
          id: id,
          titleEnglish: 'Made-up anime $id',
          seasonYear: season,
          startYear: start,
          status: status,
        );
    expect(
      yearsOf(
        exploreLive(
          mode: ExploreMode.anime,
          anime: exploreModeFeed(
            ExploreMode.anime,
            generation: 2,
            hero: ExploreHeroShown([
              ExploreAniListSlide(media: media(1, season: 2024, start: 2023)),
              ExploreAniListSlide(media: media(2, start: 2023)),
              ExploreAniListSlide(
                media: media(3, season: 2027, status: 'NOT_YET_RELEASED'),
              ),
              ExploreAniListSlide(media: media(4)),
            ]),
          ),
        ),
      ),
      [2024, 2023, null, null],
    );
  });

  test('an Anime slide has no rating, whatever AniList scores it '
      '(R-SRCH-01)', () {
    // Where the rule lives (Ruling 3F-72, M2).
    AniListMedia media(int id, int? score) => AniListMedia(
      id: id,
      titleEnglish: 'Made-up anime $id',
      averageScore: score,
      genres: const ['Action'],
    );
    final view = exploreViewStateOf(
      exploreLive(
        mode: ExploreMode.anime,
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          hero: ExploreHeroShown([
            ExploreAniListSlide(media: media(1, 80)),
            ExploreAniListSlide(media: media(2, 1)),
            ExploreAniListSlide(media: media(3, null)),
          ]),
        ),
      ),
    );
    final slides = (view.body as ExplorePage).hero.slides;
    expect([for (final slide in slides) slide.rating], [null, null, null]);
  });
}
