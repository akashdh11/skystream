// Plan 3S, Task 3S-5 (decisions 15, 16 and 18): what the hero of Explore's
// feed shows, of which lists, and why it shows nothing.
// - Unfiltered, the day's trending. Narrowed by a genre, a year or a rating,
//   films and series in turn from the lists of rows 1 and 3, and when both are
//   empty from those of rows 4 and 8. Narrowed by a language alone, the same
//   two while they give three titles, else the day's trending.
// - Each list is asked once, for its row and the hero together, whichever of
//   the two asks first; and no list that no row asks, but trending.
// - Rows 2 and 5 are never asked while a filter or a language narrows the
//   page.
// - With no slide: a failure wins, then nothing that matches, then nothing.
//
// Every case runs over the stand-ins on the loopback, through the app's own
// providers (support/explore_app.dart). TMDB's holds films 1 to 60 and series
// 1001 to 1030, the lower ids the more popular.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';

import 'support/explore_app.dart';

const _tmdb = ExploreMode.tmdb;
const _anime = ExploreMode.anime;

/// A genre only films have, one only series have, and one no title has.
const _filmGenre = ExploreGenre('101', 'Stand-in Action');
const _seriesGenre = ExploreGenre('201', 'Stand-in Animation');
const _noGenre = ExploreGenre('999', 'Stand-in Nothing');

/// The six rows Movies & Shows has while it is narrowed.
const _sixLists = [
  'popularMovies',
  'popularTv',
  'nowPlayingMovies',
  'topRatedMovies',
  'topRatedTv',
  'airingTodayTv',
];

void main() {
  late ExploreStandIns standIns;
  setUp(() async => standIns = await ExploreStandIns.start());

  /// Movies & Shows with [filters] in [language], nothing asked yet.
  Future<ExploreApp> narrowed(
    ExploreFilters filters, {
    String language = kExploreDefaultLanguage,
  }) async {
    final app = await standIns.open({'explore_language': language});
    app.feed.applyFilters(_tmdb, filters);
    return app;
  }

  /// [app]'s hero, once it has landed.
  Future<ExploreHeroLoad> heroOf(ExploreApp app) async {
    app.feed.wantHero(_tmdb);
    expect(app.tmdb.hero, const ExploreHeroLoading());
    await app.untilLanded();
    return app.tmdb.hero;
  }

  test("unfiltered, the hero shows the day's trending, and asks no row's "
      'list', () async {
    final app = await standIns.open();
    await heroOf(app);
    expect(app.slidesOf(), [
      'film 1',
      'series 1001',
      'film 2',
      'series 1002',
      'film 3',
    ]);
    expect(app.lists, ['trendingAll']);
    expect(app.asks, hasLength(6), reason: 'the list, and five details');
    expect(app.tmdb.rows, everyElement(const ExploreRowIdle()));
  });

  test("filters set and cleared again ask for the day's trending anew, as a "
      "new generation's rows are asked", () async {
    final app = await standIns.open();
    await heroOf(app);
    app.feed
      ..applyFilters(_tmdb, const ExploreFilters(year: 2007))
      ..applyFilters(_tmdb, const ExploreFilters());
    app.forgetAsks();
    await heroOf(app);
    expect(app.lists, ['trendingAll']);
  });

  test('why there is no slide is part of what a hero is', () {
    expect(
      const ExploreHeroNone(ExploreNoSlides.failed),
      isNot(const ExploreHeroNone()),
    );
  });

  for (final rowsFirst in [false, true]) {
    test('under a genre only series have, the hero shows series, and each of '
        'the six lists is asked once, '
        '${rowsFirst ? 'the rows' : 'the hero'} first', () async {
      final app = await narrowed(const ExploreFilters(genre: _seriesGenre));
      final rows = [for (var row = 0; row < 8; row++) row];
      if (rowsFirst) {
        app.build(rows);
        await until(() => app.tmdb.rows[7] is! ExploreRowIdle);
        await app.untilLanded();
      }
      app.feed.wantHero(_tmdb);
      if (!rowsFirst) app.build(rows);
      await until(() => app.tmdb.hero is ExploreHeroShown);
      await app.untilLanded();

      expect(app.slidesOf(), [
        'series 1003',
        'series 1004',
        'series 1007',
        'series 1008',
        'series 1011',
      ]);
      expect(app.tmdb.rows[0], const ExploreRowEmpty());
      expect(app.titlesOf(2), hasLength(14));
      // Rows 2 and 5, whose lists would be row 3's once more: unasked.
      expect(app.tmdb.rows[1], const ExploreRowIdle());
      expect(app.tmdb.rows[4], const ExploreRowIdle());
      expect(app.lists, unorderedEquals(_sixLists));
      expect(app.asks, hasLength(6 + kExploreHeroSlides));
      expect(app.wire.calls, unorderedEquals(app.asks));
    });
  }

  test('under a genre only films have, the hero shows films', () async {
    final app = await narrowed(const ExploreFilters(genre: _filmGenre));
    await heroOf(app);
    expect(app.slidesOf(), ['film 3', 'film 4', 'film 7', 'film 8', 'film 11']);
    // The two lists it needs are rows 1 and 3, which show what came.
    expect(app.lists, unorderedEquals(['popularMovies', 'popularTv']));
    expect(app.titlesOf(0), hasLength(20));
    expect(app.tmdb.rows[2], const ExploreRowEmpty());
  });

  test('films and series take turns, the longer list alone at the '
      'end', () async {
    final app = await narrowed(const ExploreFilters(year: 2007));
    await heroOf(app);
    expect(app.slidesOf(), [
      'film 1',
      'series 1001',
      'film 21',
      'series 1021',
      'film 41',
    ]);
  });

  test('a rating only the lists by date match: the hero takes films and '
      'series in turn from rows 4 and 8', () async {
    final app = await narrowed(const ExploreFilters(rating: 9));
    // What TMDB gives when nothing that matches has votes enough.
    app.wire
      ..answer('popularMovies', page([]))
      ..answer('popularTv', page([]))
      ..answer('nowPlayingMovies', page([5]))
      ..answer('airingTodayTv', page([1002, 1004, 1006], series: true));
    await heroOf(app);
    expect(app.slidesOf(), [
      'film 5',
      'series 1002',
      'series 1004',
      'series 1006',
    ]);
    expect(app.lists, [
      'popularMovies',
      'popularTv',
      'nowPlayingMovies',
      'airingTodayTv',
    ]);
    expect(app.titlesOf(3), ['film 5']);
  });

  test('one title that matches is the hero, in a language too', () async {
    const filters = ExploreFilters(year: 2001, rating: 9);
    final app = await narrowed(filters);
    await heroOf(app);
    expect(app.slidesOf(), ['film 43']);
    expect(app.lists, ['popularMovies', 'popularTv']);

    // A language beside a filter changes nothing of the rule: nothing falls
    // back on titles that don't match.
    final hindi = await narrowed(filters, language: 'hi-IN');
    hindi.wire.answer('popularMovies', page([6]));
    expect(await heroOf(hindi), isA<ExploreHeroShown>());
    expect(hindi.slidesOf(), ['film 6']);
    expect(hindi.lists, ['popularMovies', 'popularTv']);
  });

  test('a language alone shows its popular films and series in turn', () async {
    final app = await narrowed(const ExploreFilters(), language: 'hi-IN');
    await heroOf(app);
    expect(app.slidesOf(), [
      'film 3',
      'series 1003',
      'film 6',
      'series 1006',
      'film 9',
    ]);
    expect(app.lists, ['popularMovies', 'popularTv']);
  });

  test("a language with two titles shows the day's trending of every "
      'language, and its rows keep the two', () async {
    final app = await narrowed(const ExploreFilters(), language: 'kn-IN');
    app.wire
      ..answer('popularMovies', page([5]))
      ..answer('popularTv', page([1002], series: true));
    await heroOf(app);
    expect(app.slidesOf(), [
      'film 1',
      'series 1001',
      'film 2',
      'series 1002',
      'film 3',
    ]);
    expect(app.lists, ['popularMovies', 'popularTv', 'trendingAll']);
    expect(app.titlesOf(0), ['film 5']);
    expect(app.titlesOf(2), ['series 1002']);
  });

  test('one list that fails leaves the titles of the other', () async {
    for (final language in ['en-US', 'hi-IN']) {
      final app = await narrowed(
        ExploreFilters(year: language == 'en-US' ? 2007 : null),
        language: language,
      );
      app.wire.answer('popularTv', const <String, Object?>{}, status: 404);
      await heroOf(app);
      expect(
        app.slidesOf(),
        language == 'en-US'
            ? ['film 1', 'film 21', 'film 41']
            : ['film 3', 'film 6', 'film 9', 'film 12', 'film 15'],
        reason: language,
      );
      expect(app.lists, ['popularMovies', 'popularTv'], reason: language);
      expect(
        app.tmdb.rows[2],
        const ExploreRowFailed(FailureReason.other),
        reason: language,
      );
    }
  });

  test('nothing matches a filter once all four lists are empty', () async {
    final app = await narrowed(const ExploreFilters(genre: _noGenre));
    expect(
      await heroOf(app),
      const ExploreHeroNone(ExploreNoSlides.nothingMatches),
    );
    expect(app.asks, [
      'popularMovies',
      'popularTv',
      'nowPlayingMovies',
      'airingTodayTv',
    ]);
  });

  test('a list that failed beside one that is empty is a failure, and wins '
      'over nothing that matches', () async {
    // Of rows 1 and 3: the lists by date aren't asked.
    final popular = await narrowed(const ExploreFilters(genre: _filmGenre));
    popular.wire.answer(
      'popularMovies',
      const <String, Object?>{},
      status: 404,
    );
    expect(
      await heroOf(popular),
      const ExploreHeroNone(ExploreNoSlides.failed),
    );
    expect(popular.asks, ['popularMovies', 'popularTv']);

    // Of rows 4 and 8.
    final newest = await narrowed(const ExploreFilters(genre: _noGenre));
    newest.wire.answer('airingTodayTv', const <String, Object?>{}, status: 404);
    expect(await heroOf(newest), const ExploreHeroNone(ExploreNoSlides.failed));
    expect(newest.asks, hasLength(4));
  });

  test('a language where nothing comes, trending neither, has nothing here: '
      'no filter is to blame', () async {
    final app = await narrowed(const ExploreFilters(), language: 'kn-IN');
    app.wire.answer('trendingAll', page([]));
    expect(await heroOf(app), const ExploreHeroNone());
    expect(app.asks, ['popularMovies', 'popularTv', 'trendingAll']);

    // Trending fails: a failure, which a Retry may mend.
    final failed = await narrowed(const ExploreFilters(), language: 'kn-IN');
    failed.wire.answer('trendingAll', const <String, Object?>{}, status: 404);
    expect(await heroOf(failed), const ExploreHeroNone(ExploreNoSlides.failed));

    // But what the language has is better than nothing.
    final few = await narrowed(const ExploreFilters(), language: 'kn-IN');
    few.wire
      ..answer('popularMovies', page([5]))
      ..answer('trendingAll', const <String, Object?>{}, status: 404);
    expect(await heroOf(few), isA<ExploreHeroShown>());
    expect(few.slidesOf(), ['film 5']);
  });

  test('unfiltered, an empty trending is nothing here, and one that fails a '
      "failure, which the hero's Retry asks again", () async {
    final empty = await standIns.open();
    empty.wire.answer('trendingAll', page([]));
    expect(
      await heroOf(empty),
      const ExploreHeroNone(ExploreNoSlides.nothingHere),
    );
    empty.feed.retryHero(_tmdb);
    await settle();
    expect(empty.asks, hasLength(1), reason: 'no Retry for what is empty');
    expect(empty.tmdb.hero, const ExploreHeroNone());

    final app = await standIns.open();
    app.wire.answer('trendingAll', const <String, Object?>{}, status: 404);
    expect(await heroOf(app), const ExploreHeroNone(ExploreNoSlides.failed));
    app.wire.restore('trendingAll');
    app.feed.retryHero(_tmdb);
    expect(app.tmdb.hero, const ExploreHeroLoading());
    await app.untilLanded();
    expect(app.slidesOf(), hasLength(kExploreHeroSlides));
    expect(app.lists, ['trendingAll', 'trendingAll']);
  });

  test("the hero's Retry asks the lists that failed, and their rows load with "
      'it', () async {
    final app = await narrowed(const ExploreFilters(genre: _seriesGenre));
    app.wire.answer('popularTv', const <String, Object?>{}, status: 404);
    expect(await heroOf(app), const ExploreHeroNone(ExploreNoSlides.failed));

    app.wire.restore('popularTv');
    app.feed.retryHero(_tmdb);
    expect(app.tmdb.hero, const ExploreHeroLoading());
    expect(app.tmdb.rows[2], const ExploreRowLoading());
    expect(app.tmdb.rows[0], const ExploreRowEmpty(), reason: 'it answered');
    await app.untilLanded();
    expect(app.slidesOf().first, 'series 1003');
    expect(app.titlesOf(2), hasLength(14));
    expect(app.lists, ['popularMovies', 'popularTv', 'popularTv']);
  });

  test("a row's Retry brings the hero on that had nothing for its "
      'failure', () async {
    final app = await narrowed(const ExploreFilters(genre: _seriesGenre));
    app.wire.answer('popularTv', const <String, Object?>{}, status: 404);
    expect(await heroOf(app), const ExploreHeroNone(ExploreNoSlides.failed));

    app.wire.restore('popularTv');
    app.feed.retryRow(_tmdb, 2);
    expect(app.tmdb.hero, const ExploreHeroLoading());
    await app.untilLanded();
    expect(app.slidesOf().first, 'series 1003');
    expect(app.lists, ['popularMovies', 'popularTv', 'popularTv']);
  });

  test("the Retry of a row the hero doesn't read leaves the hero's failure "
      'as it is', () async {
    final app = await narrowed(const ExploreFilters(genre: _seriesGenre));
    for (final list in ['popularTv', 'topRatedTv']) {
      app.wire.answer(list, const <String, Object?>{}, status: 404);
    }
    expect(await heroOf(app), const ExploreHeroNone(ExploreNoSlides.failed));
    app.build([6]);
    await until(() => app.tmdb.rows[6] is ExploreRowFailed);

    app.wire.restore('topRatedTv');
    app.feed.retryRow(_tmdb, 6);
    expect(app.tmdb.rows[6], const ExploreRowLoading());
    expect(app.tmdb.hero, const ExploreHeroNone(ExploreNoSlides.failed));
    await until(() => app.tmdb.rows[6] is ExploreRowShown);
    expect(app.tmdb.hero, const ExploreHeroNone(ExploreNoSlides.failed));
  });

  test('titles that come while the slides of fewer are on their way take their '
      'place', () async {
    final app = await narrowed(const ExploreFilters(year: 2007));
    app.wire
      ..answer('popularTv', const <String, Object?>{}, status: 404)
      ..hold('movie 21');
    app.feed.wantHero(_tmdb);
    await until(() => app.wire.calls.contains('movie 21'));

    app.wire.restore('popularTv');
    app.feed.retryRow(_tmdb, 2);
    await until(() => app.wire.count('movie 21') == 2);
    await until(() => app.wire.cancelled.isNotEmpty);
    expect(app.wire.cancelled, ['movie 21']);
    expect(app.tmdb.hero, const ExploreHeroLoading());
    app.wire.release('movie 21');
    await app.untilLanded();
    expect(app.slidesOf(), [
      'film 1',
      'series 1001',
      'film 21',
      'series 1021',
      'film 41',
    ]);
  });

  test("the page's Retry brings back a narrowed hero with its rows", () async {
    final app = await narrowed(const ExploreFilters(year: 2007));
    for (final list in ['popularMovies', 'popularTv']) {
      app.wire.answer(list, const <String, Object?>{}, status: 404);
    }
    expect(await heroOf(app), const ExploreHeroNone(ExploreNoSlides.failed));

    app.wire
      ..restore('popularMovies')
      ..restore('popularTv');
    app.feed.retry(_tmdb);
    await app.untilLanded();
    expect(app.slidesOf(), hasLength(5));
    expect(app.lists, hasLength(4), reason: 'each list twice, not more');
  });

  test('in Anime, a genre with no title matches nothing, and without one there '
      'is nothing here', () async {
    final app = await standIns.open({'explore_mode': 'anime'});
    app.feed
      ..applyFilters(
        _anime,
        const ExploreFilters(genre: ExploreGenre('Mecha', 'Mecha')),
      )
      ..wantHero(_anime);
    await app.untilLanded(_anime);
    expect(
      app.anime.hero,
      const ExploreHeroNone(ExploreNoSlides.nothingMatches),
    );
    expect(app.anime.rows[0], const ExploreRowEmpty());

    app.feed.applyFilters(_anime, const ExploreFilters());
    app.wire.answer('section trending', {
      'data': {
        'Page': {
          'pageInfo': {'hasNextPage': false},
          'media': <Object?>[],
        },
      },
    });
    app.feed.wantHero(_anime);
    await app.untilLanded(_anime);
    expect(app.anime.hero, const ExploreHeroNone());

    // Another genre, as AniList's client remembers the empty page.
    app.wire.restore('section trending');
    app.feed
      ..applyFilters(
        _anime,
        const ExploreFilters(genre: ExploreGenre('Action', 'Action')),
      )
      ..wantHero(_anime);
    await app.untilLanded(_anime);
    expect(app.anime.hero, isA<ExploreHeroShown>());
  });
}
