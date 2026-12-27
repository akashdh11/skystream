// Plan 3K (Task 3K-2; Rulings 3K-3, 3K-6 and 3K-8; Review Focus 2 and 3): a
// TMDB title's details as the app's item, keyed by its history key, with its
// art, its ids and source `tmdb`, and no provider or episodes; the seasons its
// page lists, the specials last, without an announced season or one past the keys'
// range; and the cancel token a call's scope cancels, made for each request.
// Task 3K-3 (Ruling 3K-9; M8): an AniList title's own item, addressed
// `anilist:<id>` with no id to play by, and the first guess at its TMDB title
// from its format and ani.zip's mapping.
// Task 3K-4a (Ruling 3K-7; M5; Review Focus 2): a TMDB season's episodes,
// each keyed by its history key, with its name, numbers, still and air date;
// an episode numbered past the keys' range is left out, never thrown.
//
// Plan 3F (Task 3F-5; Ruling 3F-5, with Ruling 3F-33's I3 and M21): 3K's
// gate, whether an AniList entry's id fits the TMDB title it opens as. A
// film fits when AniList's format is a film, or its episodes are known and
// exactly 1; a series when it has one regular season, that season's count
// is known and more than 0, AniList's is known, and TMDB's is no more.
// Anything unknown, or a count of 0, fails closed (Ruling 3F-52).
//
// Pure: no client, no network. Every address is synthetic.
import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AniListDetails,
        AniListTitleLanguage,
        AniZipMapping,
        MetadataCancelled,
        TmdbEpisode,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/metadata_titles.dart';

/// Where the tests' art is: a made-up images root, as the client composes
/// art on its endpoints'.
const _images = 'https://images.test/t/p';

/// Film 1's details, with every field TMDB gives.
final _film = TmdbTitleDetails(
  kind: TmdbKind.movie,
  id: 1,
  title: 'Stand-in Film 1',
  overview: 'Stand-in Film 1 is a made-up film, served to tests.',
  posterUrl: '$_images/w500/poster/m1.png',
  backdropUrl: '$_images/w1280/backdrop/m1.png',
  logoUrl: '$_images/w500/logo/m1-en.png',
  genres: const ['Stand-in Action', 'Stand-in Comedy'],
  releaseDate: DateTime.utc(2007, 6, 12),
  voteAverage: 8.7,
  imdbId: 'tt900000001',
);

/// Series 1001's details, listing [seasons].
TmdbTitleDetails _series(List<TmdbSeasonSummary> seasons) => TmdbTitleDetails(
  kind: TmdbKind.tv,
  id: 1001,
  title: 'Stand-in Series 1001',
  imdbId: 'tt910001001',
  seasons: seasons,
);

/// Season [number], as a series' details list it, of [episodes] episodes,
/// or of a count TMDB left out for null.
TmdbSeasonSummary _season(int number, int? episodes) =>
    TmdbSeasonSummary(number: number, episodeCount: episodes);

/// Where the tests' AniList art is: a made-up host.
const _aniListArt = 'https://anilist.test';

/// AniList's details of title 7, which has no English title, of [format],
/// with [averageScore], as the client reads them.
AniListDetails _anime7({
  String? format = 'TV',
  int? averageScore = 81,
  String? titleEnglish,
  String? titleRomaji = 'Sutandoin 7',
}) => AniListDetails(
  id: 7,
  titleEnglish: titleEnglish,
  titleRomaji: titleRomaji,
  titleNative: 'テスト作品7',
  coverUrl: '$_aniListArt/cover/7.png',
  bannerUrl: '$_aniListArt/banner/7.jpg',
  format: format,
  startYear: 2025,
  averageScore: averageScore,
  genres: const ['Comedy', 'Drama'],
  description: 'Sutandoin 7 is a made-up anime, served to tests.',
);

/// ani.zip's mapping of the AniList title [anilistId], to TMDB's [tmdbId].
AniZipMapping _mapping(int anilistId, {int? tmdbId}) =>
    AniZipMapping(anilistId: anilistId, tmdbId: tmdbId);

/// AniList's details of title 9, of [format], with [episodes], or with a
/// count AniList doesn't give for null: what 3K's gate reads of them.
AniListDetails _entry({String? format, int? episodes}) => AniListDetails(
  id: 9,
  titleRomaji: 'Sutandoin 9',
  format: format,
  episodes: episodes,
);

void main() {
  test("a TMDB film's item: its key as its address, its art, its ids, year, "
      'score and genres, and source tmdb', () {
    final item = tmdbItemOf(_film);
    expect(item.title, 'Stand-in Film 1');
    expect(item.url, 'tmdb:movie:1');
    expect(item.posterUrl, '$_images/w500/poster/m1.png');
    expect(item.bannerUrl, '$_images/w1280/backdrop/m1.png');
    expect(item.logoUrl, '$_images/w500/logo/m1-en.png');
    expect(
      item.description,
      'Stand-in Film 1 is a made-up film, served to tests.',
    );
    expect(item.contentType, MultimediaContentType.movie);
    expect(item.tmdbId, 1);
    expect(item.imdbId, 'tt900000001');
    expect(item.year, 2007);
    expect(item.score, 8.7);
    expect(item.tags, ['Stand-in Action', 'Stand-in Comedy']);
    expect(item.source, 'tmdb');
    // No provider stamp, no headers, and no episodes: nothing for the
    // player to resolve by, or to step through.
    expect(item.provider, isNull);
    expect(item.headers, isNull);
    expect(item.episodes, isNull);
    expect(item.syncData, isNull);
  });

  test("a series' item is a series, with no episodes", () {
    final item = tmdbItemOf(_series([_season(1, 3), _season(2, 3)]));
    expect(item.title, 'Stand-in Series 1001');
    expect(item.url, 'tmdb:tv:1001');
    expect(item.contentType, MultimediaContentType.series);
    expect(item.tmdbId, 1001);
    expect(item.imdbId, 'tt910001001');
    expect(item.source, 'tmdb');
    // Its seasons are the origin's: the item never carries an episode list.
    expect(item.episodes, isNull);
    expect(item.provider, isNull);
  });

  test('one that TMDB calls a title for adults is one', () {
    for (final isAdult in [true, false]) {
      final item = tmdbItemOf(
        TmdbTitleDetails(
          kind: TmdbKind.movie,
          id: 2,
          title: 'Stand-in Film 2',
          isAdult: isAdult,
        ),
      );
      expect(item.isAdult, isAdult);
    }
  });

  test('what TMDB leaves out stays out: no poster is an empty address, no '
      'genres are none', () {
    final item = tmdbItemOf(
      const TmdbTitleDetails(
        kind: TmdbKind.movie,
        id: 2,
        title: 'Stand-in Film 2',
      ),
    );
    expect(item.url, 'tmdb:movie:2');
    expect(item.posterUrl, '');
    expect(item.tags, isNull);
    expect(item.imdbId, isNull);
    expect(item.score, isNull);
    expect(item.description, isNull);
    expect(item.bannerUrl, isNull);
    expect(item.logoUrl, isNull);
    expect(item.year, isNull);
    expect(item.source, 'tmdb');
  });

  test("a series' seasons: from 1, ascending, each once, then the specials, "
      "without a season with no episodes, or one past the keys' range", () {
    expect(
      tmdbSeasonsOf(
        _series([
          _season(2, 3),
          _season(0, 5),
          _season(1, null),
          _season(3, 0),
          _season(100000, 2),
        ]),
      ),
      [1, 2, 0],
    );
    // A season listed twice is listed once, and the largest a key holds
    // stays; a number below the specials' never reaches the page either.
    expect(
      tmdbSeasonsOf(
        _series([
          _season(99999, 1),
          _season(2, 3),
          _season(-1, 2),
          _season(1, 4),
          _season(2, 3),
        ]),
      ),
      [1, 2, 99999],
    );
    expect(tmdbSeasonsOf(_series(const [])), isEmpty);
    // A film's none, even from details that list some.
    expect(tmdbSeasonsOf(_film), isEmpty);
    expect(
      tmdbSeasonsOf(
        TmdbTitleDetails(
          kind: TmdbKind.movie,
          id: 1,
          title: 'Stand-in Film 1',
          seasons: [_season(1, 3)],
        ),
      ),
      isEmpty,
    );
  });

  test("a season's episodes: their keys, names, numbers, stills and air "
      'dates', () {
    final episodes = tmdbEpisodesOf(
      TmdbSeasonDetails(
        tvId: 1001,
        number: 1,
        name: 'Stand-in Season 1',
        episodes: [
          TmdbEpisode(
            season: 1,
            number: 1,
            name: 'Stand-in Episode 1',
            overview: 'Episode 1 of Stand-in Series 1001, made up.',
            stillUrl: '$_images/w300/still/t1001s1e1.png',
            airDate: DateTime.utc(2007, 6, 12),
          ),
          // TMDB gives this one no name, and nothing else either.
          const TmdbEpisode(season: 1, number: 2),
        ],
      ),
    );
    // In TMDB's order, each keyed by its history key, which the player
    // writes its row under.
    expect(
      [for (final episode in episodes) episode.url],
      ['tmdb:tv:1001:1:1', 'tmdb:tv:1001:1:2'],
    );
    // No name is an empty one: the page names that row by its number.
    expect(
      [for (final episode in episodes) episode.name],
      ['Stand-in Episode 1', ''],
    );
    expect([for (final episode in episodes) episode.season], [1, 1]);
    expect([for (final episode in episodes) episode.episode], [1, 2]);
    final [first, second] = episodes;
    expect(first.posterUrl, '$_images/w300/still/t1001s1e1.png');
    expect(first.airedAt, DateTime.utc(2007, 6, 12));
    expect(first.description, 'Episode 1 of Stand-in Series 1001, made up.');
    // What TMDB leaves out stays out: no still, air date or overview.
    expect(second.posterUrl, isNull);
    expect(second.airedAt, isNull);
    expect(second.description, isNull);
    // Nothing a provider's episode carries: no headers, and no streams.
    for (final episode in episodes) {
      expect(episode.headers, isNull, reason: episode.url);
      expect(episode.streams, isNull, reason: episode.url);
    }

    // An episode that names a season of its own is keyed and numbered by
    // it, as the player writes its row by the episode it plays.
    final own = tmdbEpisodesOf(
      const TmdbSeasonDetails(
        tvId: 1001,
        number: 1,
        episodes: [TmdbEpisode(season: 2, number: 1)],
      ),
    ).single;
    expect(own.url, 'tmdb:tv:1001:2:1');
    expect(own.season, 2);
    expect(own.episode, 1);
  });

  test("an episode carries its season's lowest number, which tells a tracker "
      'whether TMDB numbers the seasons straight through', () {
    List<int?> startsOf(int season, List<TmdbEpisode> episodes) => [
      for (final episode in tmdbEpisodesOf(
        TmdbSeasonDetails(tvId: 1001, number: season, episodes: episodes),
      ))
        episode.seasonStart,
    ];

    // Straight through, and in no order TMDB promises.
    expect(
      startsOf(2, const [
        TmdbEpisode(season: 2, number: 64),
        TmdbEpisode(season: 2, number: 62),
        TmdbEpisode(season: 2, number: 63),
      ]),
      [62, 62, 62],
    );
    // From 1 in each season, as most shows are.
    expect(
      startsOf(2, const [
        TmdbEpisode(season: 2, number: 1),
        TmdbEpisode(season: 2, number: 2),
      ]),
      [1, 1],
    );
    // An episode of another season than the one asked: this answer doesn't
    // list that season, so where it starts isn't known.
    expect(
      startsOf(2, const [
        TmdbEpisode(season: 3, number: 9),
        TmdbEpisode(season: 2, number: 1),
      ]),
      [null, 1],
    );
  });

  test("an episode numbered outside the keys' range is left out, and the rest "
      'kept', () {
    // Episode 100000 of season 1, and episode 2 of season 100000: no key
    // holds either, among a season whose two other episodes stay.
    const season = TmdbSeasonDetails(
      tvId: 1001,
      number: 1,
      episodes: [
        TmdbEpisode(season: 1, number: 1, name: 'Stand-in Episode 1'),
        TmdbEpisode(season: 1, number: 100000),
        TmdbEpisode(season: 100000, number: 2),
        TmdbEpisode(season: 1, number: 2, name: 'Stand-in Episode 2'),
      ],
    );
    expect(() => tmdbEpisodesOf(season), returnsNormally);
    final kept = tmdbEpisodesOf(season);
    expect(
      [for (final episode in kept) episode.url],
      ['tmdb:tv:1001:1:1', 'tmdb:tv:1001:1:2'],
    );
    expect(
      [for (final episode in kept) episode.name],
      ['Stand-in Episode 1', 'Stand-in Episode 2'],
    );

    // The range's edges, each as a season and as a number: 0 and 99,999
    // are kept, and -1 is left out.
    const edges = TmdbSeasonDetails(
      tvId: 1001,
      number: 0,
      episodes: [
        TmdbEpisode(season: 0, number: 0),
        TmdbEpisode(season: -1, number: 1),
        TmdbEpisode(season: 0, number: -1),
        TmdbEpisode(season: 99999, number: 99999),
      ],
    );
    expect(() => tmdbEpisodesOf(edges), returnsNormally);
    expect(
      [for (final episode in tmdbEpisodesOf(edges)) episode.url],
      ['tmdb:tv:1001:0:0', 'tmdb:tv:1001:99999:99999'],
    );
  });

  test("withScopeToken cancels its call's token with its scope, and leaves "
      'the scope when the call ends', () async {
    final scope = CallScope();
    final answer = Completer<String>();
    late CancelToken given;
    final call = withScopeToken(scope, (token) {
      given = token;
      return answer.future;
    });
    // Made at once, with a token of its own, under a child of the scope.
    expect(given.isCancelled, isFalse);
    expect(scope.debugChildCount, 1);

    // The scope cancelled while the call is awaited: its token is.
    scope.cancel();
    await pumpEventQueue();
    expect(given.isCancelled, isTrue);
    answer.complete('answered late');
    expect(await call, 'answered late');
    expect(scope.debugChildCount, 0);

    // A call that ends, answered or failed, leaves its scope, which keeps no
    // finished child; and a later cancel reaches nothing of it.
    final page = CallScope();
    late CancelToken answered;
    expect(
      await withScopeToken(page, (token) async {
        answered = token;
        return 1;
      }),
      1,
    );
    expect(page.debugChildCount, 0);
    await expectLater(
      withScopeToken<int>(page, (token) async => throw StateError('failed')),
      throwsStateError,
    );
    expect(page.debugChildCount, 0);
    page.cancel();
    await pumpEventQueue();
    expect(answered.isCancelled, isFalse);
  });

  test('withScopeToken calls nothing for a cancelled scope', () async {
    final scope = CallScope()..cancel();
    var called = false;
    await expectLater(
      withScopeToken(scope, (token) async {
        called = true;
        return 1;
      }),
      throwsA(isA<MetadataCancelled>()),
    );
    expect(called, isFalse);
    expect(scope.debugChildCount, 0);
  });

  test("an AniList title's own item: AniList's title by English, then romaji, "
      'then native; its cover, banner, description, start year, score out of '
      '10 and genres; an anime, or a film by its format; addressed '
      'anilist:<id>', () {
    final item = aniListItemOf(_anime7(), AniListTitleLanguage.english);
    expect(item.title, 'Sutandoin 7');
    expect(item.url, 'anilist:7');
    expect(item.posterUrl, '$_aniListArt/cover/7.png');
    expect(item.bannerUrl, '$_aniListArt/banner/7.jpg');
    expect(
      item.description,
      'Sutandoin 7 is a made-up anime, served to tests.',
    );
    expect(item.year, 2025);
    expect(item.score, 8.1);
    expect(item.tags, ['Comedy', 'Drama']);
    expect(item.contentType, MultimediaContentType.anime);
    // Nothing plays it: no id a source is asked by, no history key, no
    // provider and no episodes.
    expect(item.tmdbId, isNull);
    expect(item.imdbId, isNull);
    expect(item.provider, isNull);
    expect(item.episodes, isNull);
    expect(item.syncData, isNull);
    expect(item.logoUrl, isNull);

    expect(
      aniListItemOf(
        _anime7(format: 'MOVIE'),
        AniListTitleLanguage.english,
      ).contentType,
      MultimediaContentType.movie,
    );
    // Any other format, or none, is an anime.
    for (final format in ['OVA', 'ONA', 'SPECIAL', null]) {
      expect(
        aniListItemOf(
          _anime7(format: format),
          AniListTitleLanguage.english,
        ).contentType,
        MultimediaContentType.anime,
        reason: '$format',
      );
    }
    // English first, else romaji, else native.
    expect(
      aniListItemOf(
        _anime7(titleEnglish: 'Stand-in Anime 7'),
        AniListTitleLanguage.english,
      ).title,
      'Stand-in Anime 7',
    );
    expect(
      aniListItemOf(
        _anime7(titleRomaji: null),
        AniListTitleLanguage.english,
      ).title,
      'テスト作品7',
    );
    // What AniList leaves out stays out: no cover is an empty address, no
    // score none, no genres no tags.
    final bare = aniListItemOf(
      const AniListDetails(id: 8, titleRomaji: 'Sutandoin 8'),
      AniListTitleLanguage.english,
    );
    expect(bare.url, 'anilist:8');
    expect(bare.posterUrl, '');
    expect(bare.score, isNull);
    expect(bare.tags, isNull);
    expect(bare.year, isNull);
    expect(bare.bannerUrl, isNull);
    expect(bare.description, isNull);
    expect(bare.contentType, MultimediaContentType.anime);
    expect(
      aniListItemOf(
        _anime7(averageScore: 0),
        AniListTitleLanguage.english,
      ).score,
      0,
    );
  });

  test('tmdbTitleOfAniList: a film for MOVIE, a series for any other format or '
      "none, by ani.zip's TMDB id", () {
    final mapping = _mapping(1, tmdbId: 4);
    expect(
      tmdbTitleOfAniList(1, 'MOVIE', mapping),
      const TmdbTitle(TmdbKind.movie, 4),
    );
    for (final format in ['TV', 'OVA', null]) {
      expect(
        tmdbTitleOfAniList(1, format, mapping),
        const TmdbTitle(TmdbKind.tv, 4),
        reason: '$format',
      );
    }
    // The format exactly, as AniList writes it.
    expect(
      tmdbTitleOfAniList(1, 'movie', mapping),
      const TmdbTitle(TmdbKind.tv, 4),
    );
    // The largest id a key holds is a guess like any other.
    expect(
      tmdbTitleOfAniList(1, 'TV', _mapping(1, tmdbId: 999999999)),
      const TmdbTitle(TmdbKind.tv, 999999999),
    );
  });

  test('tmdbTitleOfAniList: none for a mapping with no TMDB id, an id outside '
      "the keys' range, or another title's mapping", () {
    for (final (what, mapping) in [
      ('no TMDB id', _mapping(1)),
      ('TMDB id 0', _mapping(1, tmdbId: 0)),
      ('TMDB id 1000000000', _mapping(1, tmdbId: 1000000000)),
      ('TMDB id -1', _mapping(1, tmdbId: -1)),
      ("title 2's mapping", _mapping(2, tmdbId: 4)),
    ]) {
      for (final format in ['MOVIE', 'TV']) {
        expect(
          () => tmdbTitleOfAniList(1, format, mapping),
          returnsNormally,
          reason: '$what, $format',
        );
        expect(
          tmdbTitleOfAniList(1, format, mapping),
          isNull,
          reason: '$what, $format',
        );
      }
    }
  });

  // Plan 3F (Task 3F-5; Ruling 3F-5): 3K's gate. An AniList id reaches the
  // player only with a TMDB title it fits, and an unknown count, or one of
  // 0, fails closed (Ruling 3F-52).

  test("aniListIdFits is true for a TMDB film when AniList's format is a "
      'film, or its episodes are known and exactly 1', () {
    // AniList's own format a film: whatever its count, or none.
    for (final episodes in [1, null, 3]) {
      expect(
        aniListIdFits(_entry(format: 'MOVIE', episodes: episodes), _film),
        isTrue,
        reason: 'MOVIE, $episodes episodes',
      );
    }
    // Any other format, or none, with exactly 1 episode known. A count of 0
    // is no evidence of a match, so it fits no film (plan 3F, Ruling 3F-52).
    for (final format in ['TV', 'OVA', 'ONA', 'SPECIAL', null]) {
      expect(
        aniListIdFits(_entry(format: format, episodes: 1), _film),
        isTrue,
        reason: '$format, 1 episode',
      );
      expect(
        aniListIdFits(_entry(format: format, episodes: 0), _film),
        isFalse,
        reason: '$format, 0 episodes',
      );
    }
  });

  test('aniListIdFits is false for a TMDB film linked to an AniList series of '
      'more episodes, or of an unknown count', () {
    // M21: an AniList series mapped to a compilation film would have episode
    // 1 written to it.
    for (final (format, episodes) in [
      ('TV', 12),
      ('OVA', 6),
      ('ONA', 2),
      (null, 2),
      ('TV', null),
      ('OVA', null),
      (null, null),
    ]) {
      expect(
        aniListIdFits(_entry(format: format, episodes: episodes), _film),
        isFalse,
        reason: '$format, $episodes episodes',
      );
    }
  });

  test('aniListIdFits is true for a series of one regular season whose '
      "episodes are no more than AniList's", () {
    // As many as AniList's, or fewer, as while TMDB's season still airs.
    for (final (tmdb, aniList) in [(12, 12), (10, 12), (1, 1)]) {
      expect(
        aniListIdFits(
          _entry(format: 'TV', episodes: aniList),
          _series([_season(1, tmdb)]),
        ),
        isTrue,
        reason: 'TMDB $tmdb, AniList $aniList',
      );
    }
  });

  test('aniListIdFits is false for a series of two regular seasons, a season '
      'entry linked to the whole series', () {
    // Its id would go on every season's episodes: whatever AniList counts,
    // the whole series' among them, and whatever its format.
    final two = _series([_season(1, 12), _season(2, 12)]);
    for (final format in ['TV', 'MOVIE']) {
      for (final episodes in [12, 24, null]) {
        expect(
          aniListIdFits(_entry(format: format, episodes: episodes), two),
          isFalse,
          reason: '$format, $episodes episodes',
        );
      }
    }
    expect(
      aniListIdFits(
        _entry(format: 'TV', episodes: 36),
        _series([_season(1, 12), _season(2, 12), _season(3, 12)]),
      ),
      isFalse,
      reason: 'three seasons',
    );
    // A season announced with no episodes yet is numbered 1 or more too.
    expect(
      aniListIdFits(
        _entry(format: 'TV', episodes: 12),
        _series([_season(1, 12), _season(2, 0)]),
      ),
      isFalse,
      reason: 'a second season announced',
    );
  });

  test('specials, season 0, are not counted', () {
    final entry = _entry(format: 'TV', episodes: 12);
    // One regular season beside the specials fits, whatever their count.
    for (final specials in [3, 40]) {
      expect(
        aniListIdFits(entry, _series([_season(0, specials), _season(1, 12)])),
        isTrue,
        reason: '$specials specials',
      );
    }
    // Two regular seasons beside them are two.
    expect(
      aniListIdFits(
        entry,
        _series([_season(0, 3), _season(1, 6), _season(2, 6)]),
      ),
      isFalse,
    );
    // The specials alone are no regular season, and nor is no season at all.
    expect(aniListIdFits(entry, _series([_season(0, 12)])), isFalse);
    expect(aniListIdFits(entry, _series(const [])), isFalse);
  });

  test('aniListIdFits is false for one season with more episodes than '
      "AniList's, and false when either count is unknown", () {
    // I3: an airing later part, whose count AniList doesn't give while TMDB
    // keeps it inside one long season, would take the id of the part before.
    for (final (tmdb, aniList) in [
      (13, 12),
      (24, 12),
      (24, null),
      (12, null),
      (null, 12),
      (null, null),
    ]) {
      expect(
        aniListIdFits(
          _entry(format: 'TV', episodes: aniList),
          _series([_season(1, tmdb)]),
        ),
        isFalse,
        reason: 'TMDB $tmdb, AniList $aniList',
      );
    }
    // A lone season of no episodes yet, a count of 0, is no evidence of a
    // match either, whatever AniList counts (plan 3F, Ruling 3F-52).
    expect(
      aniListIdFits(
        _entry(format: 'TV', episodes: 12),
        _series([_season(1, 0)]),
      ),
      isFalse,
      reason: "S1(0) with AniList's 12",
    );
  });
}
