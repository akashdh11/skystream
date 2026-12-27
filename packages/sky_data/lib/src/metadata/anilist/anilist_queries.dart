import 'anilist_models.dart'
    show AniListFilters, AniListSection, kAniListPageSize;
import 'anilist_seasons.dart';

// AniList's three operations, and the variables each takes (plan 3A, Rulings
// 3A-19 to 3A-22): pure, and inside the package (Ruling 3A-5). AniList, and
// the stand-in the client's tests ask, read an operation by its name, the
// first `query <Name>` in its text, and each variable by its exact name, so a
// variable an operation does not declare is ignored and its filter is lost.
// The package's tests check each text's declarations against its body and
// each builder's names and types against the declarations (M6, N4).

/// The fields of a title that a list and details ask alike: all but its start
/// date, which a list asks for by its year and details whole.
const String _titleFields =
    'id title { romaji english native } coverImage { extraLarge large } '
    'bannerImage format status season seasonYear averageScore genres';

/// What a list asks of each title (Ruling 3A-20): no description and no
/// episode count, which no card shows (R-SRCH-04, R-SRCH-08).
const String _listFields = '$_titleFields startDate { year }';

/// What details ask of a title (Ruling 3A-22; plan 4D, 4D-R4 and 4D-R12): the
/// main characters first, 30 at most, each with its Japanese voices, and the
/// studios that made it, not every company named with it.
const String _detailsFields =
    '$_titleFields startDate { year month day } endDate { year month day } '
    'description episodes duration nextAiringEpisode { airingAt episode } '
    'countryOfOrigin studios(isMain: true) { nodes { name } } '
    'trailer { id site } '
    'characters(sort: [ROLE, RELEVANCE], perPage: 30) { edges { role '
    'node { name { full } image { large } } '
    'voiceActors(language: JAPANESE) { name { full } image { large } } } } '
    'streamingEpisodes { title thumbnail }';

/// `Section`: a page of anime by its variables, every section's one query
/// (Ruling 3A-20), never an adult title. Its variables come from
/// [aniListSectionVariables], and each one not set filters nothing.
const String kAniListSectionQuery =
    r'query Section($page: Int, $perPage: Int, $sort: [MediaSort], '
    r'$status: MediaStatus, $statusIn: [MediaStatus], $format: MediaFormat, '
    r'$season: MediaSeason, $seasonYear: Int, $genre: String, '
    r'$minScore: Int) { Page(page: $page, perPage: $perPage) { '
    'pageInfo { hasNextPage } media(type: ANIME, isAdult: false, '
    r'sort: $sort, status: $status, status_in: $statusIn, format: $format, '
    r'season: $season, seasonYear: $seasonYear, genre: $genre, '
    r'averageScore_greater: $minScore) { '
    '$_listFields } } }';

/// `Search`: a page of the anime that match `search`, best match first, never
/// an adult title (Ruling 3A-22). Its variables come from
/// [aniListSearchVariables]. `search` is a non-null String (Ruling 3A-46), so
/// AniList refuses a request that leaves it out rather than answering every
/// title.
const String kAniListSearchQuery =
    r'query Search($search: String!, $page: Int, $perPage: Int) { '
    r'Page(page: $page, perPage: $perPage) { pageInfo { hasNextPage } '
    'media(type: ANIME, isAdult: false, sort: [SEARCH_MATCH], '
    r'search: $search) { '
    '$_listFields } } }';

/// `Details`: the anime `id`, with what a list asks and more (Ruling 3A-22).
/// Its one variable is `id`, a non-null Int (Ruling 3A-46), so AniList refuses
/// a request that leaves it out rather than answering some title.
const String kAniListDetailsQuery =
    r'query Details($id: Int!) { Media(id: $id, type: ANIME) { '
    '$_detailsFields } }';

/// The variables of `Section` for page [page] of [section], filtered by
/// [filters], on [now] (Rulings 3A-20, 3A-21). The client gives `clock.now()`,
/// in local time, at each call.
///
/// They are, in order:
/// - `page`, from 1, and `perPage`, [kAniListPageSize];
/// - the section's own, from Ruling 3A-20's table: its `sort`, then its
///   `statusIn`, `format` or `status`, or the season and `seasonYear` of a
///   season section, [AniListSection.topSeason] asking [now]'s quarter and
///   [AniListSection.bestLastSeason] the one before ([aniListSeasonOf],
///   [aniListSeasonBefore]);
/// - each filter that is set: `genre` by its name; `seasonYear`, the year, in
///   place of a season section's own, which keeps its season; and `minScore`
///   as it is.
///
/// A variable not set is left out, never sent as null (Ruling 3A-19).
Map<String, Object> aniListSectionVariables(
  AniListSection section,
  AniListFilters filters, {
  required int page,
  required DateTime now,
}) {
  final (season, year) = aniListSeasonOf(now);
  final quarter = switch (section) {
    AniListSection.topSeason => (season, year),
    AniListSection.bestLastSeason => aniListSeasonBefore(season, year),
    _ => null,
  };
  final seasonYear = filters.year ?? quarter?.$2;
  return Map.unmodifiable(<String, Object>{
    'page': page,
    'perPage': kAniListPageSize,
    ..._ownOf(section),
    'season': ?quarter?.$1.graphQl,
    'seasonYear': ?seasonYear,
    'genre': ?filters.genre,
    'minScore': ?filters.minScore,
  });
}

/// The variables of `Search` for page [page] of the titles that match [query]
/// (Ruling 3A-22; N4): `search`, [query] as it is given, `page`, from 1, and
/// `perPage`, [kAniListPageSize].
Map<String, Object> aniListSearchVariables(String query, {required int page}) =>
    Map.unmodifiable(<String, Object>{
      'search': query,
      'page': page,
      'perPage': kAniListPageSize,
    });

/// [section]'s own variables but its season: Ruling 3A-20's table, v2's
/// arguments (MF§1.2).
Map<String, Object> _ownOf(AniListSection section) => switch (section) {
  AniListSection.trending => const {
    'sort': ['TRENDING_DESC'],
  },
  AniListSection.airedRecently => const {
    'sort': ['START_DATE_DESC'],
    'statusIn': ['FINISHED', 'RELEASING'],
  },
  AniListSection.topSeason || AniListSection.bestLastSeason => const {
    'sort': ['SCORE_DESC'],
  },
  AniListSection.movies => const {
    'sort': ['SCORE_DESC'],
    'format': 'MOVIE',
  },
  AniListSection.comingSoon => const {
    'sort': ['POPULARITY_DESC'],
    'status': 'NOT_YET_RELEASED',
  },
};
