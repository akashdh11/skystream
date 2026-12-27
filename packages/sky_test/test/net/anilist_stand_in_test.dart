import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// A JSON object, as dio parses one.
typedef _Json = Map<String, dynamic>;

/// The fields AniList's client asks of each title in a list (Ruling 3A-20).
const _listFields =
    'id title { romaji english native } coverImage { extraLarge large } '
    'bannerImage format status season seasonYear startDate { year } '
    'averageScore genres';

/// Ruling 3A-20's `Section`, as AniList's client sends it. The stand-in reads
/// only its name.
const _section =
    r'query Section($page: Int, $perPage: Int, $sort: [MediaSort], '
    r'$status: MediaStatus, $statusIn: [MediaStatus], $format: MediaFormat, '
    r'$season: MediaSeason, $seasonYear: Int, $genre: String, '
    r'$minScore: Int) { Page(page: $page, perPage: $perPage) { '
    'pageInfo { hasNextPage } media(type: ANIME, isAdult: false, '
    r'sort: $sort, status: $status, status_in: $statusIn, format: $format, '
    r'season: $season, seasonYear: $seasonYear, genre: $genre, '
    r'averageScore_greater: $minScore) { '
    '$_listFields } } }';

/// Ruling 3A-22's `Search`.
const _search =
    r'query Search($search: String, $page: Int, $perPage: Int) { '
    r'Page(page: $page, perPage: $perPage) { pageInfo { hasNextPage } '
    'media(type: ANIME, isAdult: false, sort: [SEARCH_MATCH], '
    r'search: $search) { '
    '$_listFields } } }';

/// Ruling 3A-22's `Details`.
const _details =
    r'query Details($id: Int) { Media(id: $id, type: ANIME) { '
    '$_listFields description episodes duration '
    'startDate { year month day } nextAiringEpisode { episode } } }';

/// An operation the stand-in does not serve.
const _viewer = 'query Viewer { Viewer { id name } }';

/// The titles of a page.
List<_Json> _mediaOf(_Json page) =>
    (page['media'] as List<dynamic>).cast<_Json>();

bool _hasNextPage(_Json page) =>
    (page['pageInfo'] as _Json)['hasNextPage'] as bool;

/// The ids of [titles], in order.
List<int> _idsOf(Iterable<_Json> titles) => [
  for (final title in titles) title['id'] as int,
];

_Json _titleOf(_Json media) => media['title'] as _Json;

int _scoreOf(_Json media) => media['averageScore'] as int;

List<String> _genresOf(_Json media) =>
    (media['genres'] as List<dynamic>).cast<String>();

/// AniList's seasons, in a year's order.
const _seasons = ['WINTER', 'SPRING', 'SUMMER', 'FALL'];

/// The season of each month, January first: the test's own reading of
/// Ruling 3A-21's calendar quarters.
const _seasonOfMonth = [
  'WINTER', 'WINTER', 'WINTER', //
  'SPRING', 'SPRING', 'SPRING', //
  'SUMMER', 'SUMMER', 'SUMMER', //
  'FALL', 'FALL', 'FALL', //
];

/// [date]'s quarter, as AniList's client asks it: its season and its year.
(String, int) _quarterOf(DateTime date) =>
    (_seasonOfMonth[date.month - 1], date.year);

/// The quarter before [quarter]: winter's is fall of the year before.
(String, int) _quarterBefore((String, int) quarter) {
  final (season, year) = quarter;
  final index = _seasons.indexOf(season);
  return index == 0 ? ('FALL', year - 1) : (_seasons[index - 1], year);
}

/// A title's quarter as a number that rises by one from each quarter to the
/// next.
int _rankOf(_Json media) =>
    (media['seasonYear'] as int) * 4 +
    _seasons.indexOf(media['season'] as String);

/// A `Details` answer's start date as one number: `YYYYMMDD`.
int _startOf(_Json media) {
  final start = media['startDate'] as _Json;
  return (start['year'] as int) * 10000 +
      (start['month'] as int) * 100 +
      (start['day'] as int);
}

/// Matches titles that come in the order [keys] give: by the first key, ties
/// by the next, and last by id, each rising.
Matcher _orderedBy(String order, List<num Function(_Json media)> keys) =>
    predicate<List<_Json>>((titles) {
      final all = [...keys, (_Json media) => media['id'] as int];
      for (var i = 1; i < titles.length; i++) {
        for (final key in all) {
          final step = key(titles[i - 1]).compareTo(key(titles[i]));
          if (step < 0) break;
          if (step > 0) return false;
        }
      }
      return true;
    }, order);

/// The operation a recorded GraphQL body names, by Ruling 3A-29's rule.
String? _operationOf(String body) =>
    RegExp(r'query (\w+)')
        .firstMatch((jsonDecode(body) as _Json)['query'] as String)
        ?.group(1);

void main() {
  late AniListStandIn standIn;
  late Dio dio;

  setUp(() async {
    standIn = await AniListStandIn.start();
    addTearDown(standIn.close);
    // A plain client that goes straight to the loopback server, whatever
    // http_proxy says, and hands back every status rather than throw on one.
    dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
      );
    // Registered second, so it runs first: the stand-in outlives its client.
    addTearDown(() => dio.close(force: true));
  });

  /// POSTs [query] with [variables] to the GraphQL address of [server] (the
  /// stand-in when null), as AniList's client does. With no [variables], the
  /// body has none.
  Future<Response<dynamic>> post(
    String query, [
    Map<String, Object?>? variables,
    AniListStandIn? server,
  ]) => dio.post<dynamic>(
    '${(server ?? standIn).graphQl}',
    data: {'query': query, 'variables': ?variables},
  );

  /// The `Page` a 200 answers [query] with.
  Future<_Json> pageOf(
    String query,
    Map<String, Object?> variables, {
    AniListStandIn? server,
  }) async {
    final answer = await post(query, variables, server);
    expect(answer.statusCode, HttpStatus.ok, reason: '$variables');
    return ((answer.data as _Json)['data'] as _Json)['Page'] as _Json;
  }

  /// Every title [query] answers with [variables], page after page of 20.
  Future<List<_Json>> everyTitle(
    String query, [
    Map<String, Object?> variables = const {},
    AniListStandIn? server,
  ]) async {
    final titles = <_Json>[];
    for (var page = 1; page <= 50; page++) {
      final answer = await pageOf(query, {
        ...variables,
        'page': page,
        'perPage': 20,
      }, server: server);
      titles.addAll(_mediaOf(answer));
      if (!_hasNextPage(answer)) return titles;
    }
    fail('hasNextPage never turned false for $variables');
  }

  /// The `Media` a 200 answers `Details` of [id] with.
  Future<_Json> details(int id) async {
    final answer = await post(_details, {'id': id});
    expect(answer.statusCode, HttpStatus.ok, reason: 'Details of $id');
    return ((answer.data as _Json)['data'] as _Json)['Media'] as _Json;
  }

  /// GETs ani.zip's mappings of [id] from [server] (the stand-in when null),
  /// at the address AniList's client builds: `<aniZip>/mappings`.
  Future<Response<dynamic>> mapping(Object id, {AniListStandIn? server}) =>
      dio.get<dynamic>(
        '${(server ?? standIn).aniZip}/mappings',
        queryParameters: {'anilist_id': '$id'},
      );

  test("Section pages by page and perPage, and its last page's hasNextPage is "
      'false', () async {
    // 120 titles by default, in pages of 20: six full pages, the sixth last.
    final ids = <int>[];
    for (var page = 1; page <= 6; page++) {
      final answer = await pageOf(_section, {'page': page, 'perPage': 20});
      expect(_mediaOf(answer), hasLength(20), reason: 'page $page');
      expect(_hasNextPage(answer), page < 6, reason: 'page $page');
      ids.addAll(_idsOf(_mediaOf(answer)));
    }
    expect(ids, [for (var id = 1; id <= 120; id++) id]);
    // A page past the last holds nothing, and has no next.
    final past = await pageOf(_section, {'page': 7, 'perPage': 20});
    expect(_mediaOf(past), isEmpty);
    expect(_hasNextPage(past), isFalse);
    // perPage sets the size: 50, 50, then a short last page of 20.
    final pages = [
      for (var page = 1; page <= 3; page++)
        await pageOf(_section, {'page': page, 'perPage': 50}),
    ];
    expect(pages.map((page) => _mediaOf(page).length), [50, 50, 20]);
    expect(pages.map(_hasNextPage), [true, true, false]);
    expect(
      _idsOf(_mediaOf(await pageOf(_section, {'page': 2, 'perPage': 7}))),
      [8, 9, 10, 11, 12, 13, 14],
    );
    // No page asked is the first. perPage over 50, or none, is 50, as AniList
    // caps it.
    expect(_idsOf(_mediaOf(await pageOf(_section, {'perPage': 20}))), [
      for (var id = 1; id <= 20; id++) id,
    ]);
    expect(
      _mediaOf(await pageOf(_section, {'page': 1, 'perPage': 51})),
      hasLength(50),
    );
    final capped = await pageOf(_section, {'page': 3});
    expect(_idsOf(_mediaOf(capped)), [for (var id = 101; id <= 120; id++) id]);
    expect(_hasNextPage(capped), isFalse);
    // The last page a 32-bit Int can ask holds nothing either.
    final farthest = await pageOf(_section, {
      'page': 2147483647,
      'perPage': 50,
    });
    expect(_mediaOf(farthest), isEmpty);
    expect(_hasNextPage(farthest), isFalse);

    // A catalogue of the size start is given: 41 titles end on a page of one,
    // and 40 on a full page that has no next.
    final odd = await AniListStandIn.start(anime: 41);
    addTearDown(odd.close);
    final second = await pageOf(_section, {
      'page': 2,
      'perPage': 20,
    }, server: odd);
    expect(_hasNextPage(second), isTrue);
    final lastOfOdd = await pageOf(_section, {
      'page': 3,
      'perPage': 20,
    }, server: odd);
    expect(_idsOf(_mediaOf(lastOfOdd)), [41]);
    expect(_hasNextPage(lastOfOdd), isFalse);
    final even = await AniListStandIn.start(anime: 40);
    addTearDown(even.close);
    final lastOfEven = await pageOf(_section, {
      'page': 2,
      'perPage': 20,
    }, server: even);
    expect(_mediaOf(lastOfEven), hasLength(20));
    expect(_hasNextPage(lastOfEven), isFalse);
    // A stand-in has at least one title.
    await expectLater(AniListStandIn.start(anime: 0), throwsRangeError);
  });

  test('Section filters by sort, status, statusIn, format, season, seasonYear, '
      'genre and minScore', () async {
    // Unfiltered and unsorted, Section answers every title by id: the
    // reference.
    final every = await everyTitle(_section);
    expect(_idsOf(every), [for (var id = 1; id <= 120; id++) id]);
    // Each figure a filter reads follows from the id, as the class doc says.
    const genres = ['Action', 'Comedy', 'Drama', 'Fantasy', 'Romance'];
    for (final media in every) {
      final id = media['id'] as int;
      expect(
        media['status'],
        const ['NOT_YET_RELEASED', 'RELEASING', 'FINISHED'][id % 3],
        reason: '$id',
      );
      expect(
        media['format'],
        const ['MOVIE', 'TV', 'ONA', 'OVA'][id % 4],
        reason: '$id',
      );
      expect(_scoreOf(media), 40 + id * 37 % 56, reason: '$id');
      expect(_genresOf(media), [
        genres[id % 5],
        genres[(id + 1) % 5],
      ], reason: '$id');
    }
    expect(every.map(_scoreOf).reduce((a, b) => a < b ? a : b), 40);
    expect(every.map(_scoreOf).reduce((a, b) => a > b ? a : b), 95);

    /// Checks that Section with [variables] answers exactly the titles of
    /// [every] that [keeps], in id order, and that it keeps some and drops
    /// some.
    Future<void> expectFilter(
      Map<String, Object?> variables,
      bool Function(_Json media) keeps,
    ) async {
      final kept = _idsOf(every.where(keeps));
      expect(kept, isNotEmpty, reason: '$variables keeps some');
      expect(kept.length, lessThan(every.length), reason: '$variables drops');
      expect(
        _idsOf(await everyTitle(_section, variables)),
        kept,
        reason: '$variables',
      );
    }

    for (final status in ['FINISHED', 'RELEASING', 'NOT_YET_RELEASED']) {
      await expectFilter({
        'status': status,
      }, (media) => media['status'] == status);
    }
    await expectFilter({
      'statusIn': ['FINISHED', 'RELEASING'],
    }, (media) => media['status'] != 'NOT_YET_RELEASED');
    await expectFilter({
      'statusIn': ['NOT_YET_RELEASED'],
    }, (media) => media['status'] == 'NOT_YET_RELEASED');
    // One value alone is a list of one, as GraphQL coerces it.
    await expectFilter({
      'statusIn': 'FINISHED',
    }, (media) => media['status'] == 'FINISHED');
    for (final format in ['MOVIE', 'TV', 'ONA', 'OVA']) {
      await expectFilter({
        'format': format,
      }, (media) => media['format'] == format);
    }
    final now = _quarterOf(DateTime.now());
    final (season, year) = now;
    await expectFilter({
      'season': season,
    }, (media) => media['season'] == season);
    await expectFilter({
      'seasonYear': year,
    }, (media) => media['seasonYear'] == year);
    await expectFilter({
      'season': season,
      'seasonYear': year,
    }, (media) => media['season'] == season && media['seasonYear'] == year);
    for (final genre in ['Action', 'Romance']) {
      await expectFilter({
        'genre': genre,
      }, (media) => _genresOf(media).contains(genre));
    }
    // minScore is averageScore_greater: a title's score must be above it.
    expect(every.where((media) => _scoreOf(media) == 70), isNotEmpty);
    await expectFilter({'minScore': 70}, (media) => _scoreOf(media) > 70);
    await expectFilter({'minScore': 69}, (media) => _scoreOf(media) > 69);
    // The filters together keep what each keeps. What no title holds keeps
    // none: a status none has, a genre in another case, an empty statusIn,
    // and a score none is above.
    await expectFilter(
      {
        'format': 'MOVIE',
        'genre': 'Action',
        'minScore': 50,
        'seasonYear': year,
        'statusIn': ['FINISHED', 'RELEASING', 'NOT_YET_RELEASED'],
      },
      (media) =>
          media['format'] == 'MOVIE' &&
          _genresOf(media).contains('Action') &&
          _scoreOf(media) > 50 &&
          media['seasonYear'] == year,
    );
    for (final variables in [
      {'status': 'CANCELLED'},
      {'genre': 'action'},
      {'statusIn': <String>[]},
      {'minScore': 95},
    ]) {
      final none = await pageOf(_section, variables);
      expect(_mediaOf(none), isEmpty, reason: '$variables');
      expect(_hasNextPage(none), isFalse, reason: '$variables');
    }

    // The sorts order the whole catalogue, each its own way.
    final starts = {
      for (final media in every)
        media['id'] as int: _startOf(await details(media['id'] as int)),
    };
    final orders = <String, Matcher>{
      'TRENDING_DESC': _orderedBy('the newest quarter first, then the score', [
        (media) => -_rankOf(media),
        (media) => -_scoreOf(media),
      ]),
      'POPULARITY_DESC': _orderedBy(
        'the oldest quarter first, then the score',
        [_rankOf, (media) => -_scoreOf(media)],
      ),
      'SCORE_DESC': _orderedBy('the highest score first', [
        (media) => -_scoreOf(media),
      ]),
      'START_DATE_DESC': _orderedBy('the latest start first', [
        (media) => -starts[media['id'] as int]!,
      ]),
    };
    final seen = [_idsOf(every)];
    for (final MapEntry(key: sort, value: order) in orders.entries) {
      final sorted = await everyTitle(_section, {
        'sort': [sort],
      });
      expect(_idsOf(sorted), unorderedEquals(_idsOf(every)), reason: sort);
      expect(sorted, order, reason: sort);
      for (final other in seen) {
        expect(_idsOf(sorted), isNot(other), reason: '$sort is its own order');
      }
      seen.add(_idsOf(sorted));
    }
    // One sort given alone, not in a list, is that sort, as GraphQL coerces
    // it. Several sort by each in turn.
    final byScore = _idsOf(
      await everyTitle(_section, {
        'sort': ['SCORE_DESC'],
      }),
    );
    expect(_idsOf(await everyTitle(_section, {'sort': 'SCORE_DESC'})), byScore);
    final byScoreThenAge = await everyTitle(_section, {
      'sort': ['SCORE_DESC', 'POPULARITY_DESC'],
    });
    expect(
      byScoreThenAge,
      _orderedBy('the score, then the oldest quarter', [
        (media) => -_scoreOf(media),
        _rankOf,
      ]),
    );
    expect(_idsOf(byScoreThenAge), isNot(byScore));
    // SEARCH_MATCH, and no sort at all, keep id order.
    for (final sort in [
      ['SEARCH_MATCH'],
      <String>[],
    ]) {
      expect(
        _idsOf(await everyTitle(_section, {'sort': sort})),
        _idsOf(every),
        reason: '$sort',
      );
    }

    // Each of Ruling 3A-20's six sections keeps what its filters keep, in its
    // sort's order, today's two seasons among them.
    final (lastSeason, lastYear) = _quarterBefore(now);
    final sections = <(String, Map<String, Object?>, bool Function(_Json))>[
      (
        'TRENDING_DESC',
        {
          'sort': ['TRENDING_DESC'],
        },
        (_) => true,
      ),
      (
        'START_DATE_DESC',
        {
          'sort': ['START_DATE_DESC'],
          'statusIn': ['FINISHED', 'RELEASING'],
        },
        (media) => media['status'] != 'NOT_YET_RELEASED',
      ),
      (
        'SCORE_DESC',
        {
          'sort': ['SCORE_DESC'],
          'season': season,
          'seasonYear': year,
        },
        (media) => media['season'] == season && media['seasonYear'] == year,
      ),
      (
        'SCORE_DESC',
        {
          'sort': ['SCORE_DESC'],
          'season': lastSeason,
          'seasonYear': lastYear,
        },
        (media) =>
            media['season'] == lastSeason && media['seasonYear'] == lastYear,
      ),
      (
        'SCORE_DESC',
        {
          'sort': ['SCORE_DESC'],
          'format': 'MOVIE',
        },
        (media) => media['format'] == 'MOVIE',
      ),
      (
        'POPULARITY_DESC',
        {
          'sort': ['POPULARITY_DESC'],
          'status': 'NOT_YET_RELEASED',
        },
        (media) => media['status'] == 'NOT_YET_RELEASED',
      ),
    ];
    for (final (sort, variables, keeps) in sections) {
      final titles = await everyTitle(_section, variables);
      expect(titles, isNotEmpty, reason: '$variables');
      expect(
        _idsOf(titles),
        unorderedEquals(_idsOf(every.where(keeps))),
        reason: '$variables',
      );
      expect(titles, orders[sort], reason: '$variables');
    }
  });

  test('a variable that is absent filters nothing', () async {
    final all = [for (var id = 1; id <= 120; id++) id];
    // No variables at all: the first page of every title, 50 to a page.
    final bare = await post(_section);
    expect(bare.statusCode, HttpStatus.ok);
    final page = ((bare.data as _Json)['data'] as _Json)['Page'] as _Json;
    expect(_idsOf(_mediaOf(page)), all.take(50).toList());
    expect(_hasNextPage(page), isTrue);
    // Each of Section's variables, absent or null, keeps every title.
    expect(_idsOf(await everyTitle(_section)), all);
    for (final name in [
      'sort',
      'status',
      'statusIn',
      'format',
      'season',
      'seasonYear',
      'genre',
      'minScore',
    ]) {
      expect(
        _idsOf(await everyTitle(_section, {name: null})),
        all,
        reason: '$name: null',
      );
    }
    // A variable the operation does not have is no filter: a misspelt one
    // keeps every title.
    expect(
      _idsOf(
        await everyTitle(_section, {
          'formats': 'MOVIE',
          'status_in': ['FINISHED'],
        }),
      ),
      all,
    );
    // Search without search, or with null, finds every title. So does one
    // whose search is misspelt, which only a round trip that asks for
    // matching titles alone can catch.
    expect(_idsOf(await everyTitle(_search)), all);
    expect(_idsOf(await everyTitle(_search, {'search': null})), all);
    expect(_idsOf(await everyTitle(_search, {'query': 'Sutandoin 11'})), all);
    // Details without id, or with null, answers the first title, as AniList's
    // Media does with no argument.
    for (final variables in [
      null,
      <String, Object?>{},
      <String, Object?>{'id': null},
    ]) {
      final answer = await post(_details, variables);
      expect(answer.statusCode, HttpStatus.ok, reason: '$variables');
      final media = ((answer.data as _Json)['data'] as _Json)['Media'] as _Json;
      expect(media['id'], 1, reason: '$variables');
    }
  });

  test('Search matches any title', () async {
    Future<List<int>> found(String search) async =>
        _idsOf(await everyTitle(_search, {'search': search}));
    final elevens = [11, for (var id = 110; id <= 119; id++) id];

    // A client's round trip: Sutandoin 11 finds 11 and 110 to 119, and no
    // other title (Ruling 3A-35, N4).
    expect(await found('Sutandoin 11'), elevens);
    // An English, a romaji or a native title, whatever the case, or a part of
    // one.
    expect(await found('Stand-in Anime 12'), [12, 120]);
    expect(await found('stand-in anime 12'), [12, 120]);
    expect(await found('SUTANDOIN 11'), elevens);
    expect(await found('テスト作品5'), [5, for (var id = 50; id <= 59; id++) id]);
    expect(await found('ndoin 10'), [
      10,
      for (var id = 100; id <= 109; id++) id,
    ]);
    expect(await found('作品10'), [10, for (var id = 100; id <= 109; id++) id]);
    // A title with no English one is not found by it: every seventh. Its
    // romaji and native titles still find it.
    expect(await found('Stand-in Anime 7'), [71, 72, 73, 74, 75, 76, 78, 79]);
    expect(await found('Sutandoin 7'), [
      7,
      for (var id = 70; id <= 79; id++) id,
    ]);
    expect(await found('テスト作品77'), [77]);
    // What no title holds is an empty page, with no next.
    final none = await pageOf(_search, {
      'search': 'no such title',
      'page': 1,
      'perPage': 20,
    });
    expect(_mediaOf(none), isEmpty);
    expect(_hasNextPage(none), isFalse);
    // Matches come in pages: Sutandoin 1 is in 1, 10 to 19 and 100 to 120,
    // 32 titles, a page of 20 and one of 12.
    final first = await pageOf(_search, {
      'search': 'Sutandoin 1',
      'page': 1,
      'perPage': 20,
    });
    expect(_mediaOf(first), hasLength(20));
    expect(_hasNextPage(first), isTrue);
    final second = await pageOf(_search, {
      'search': 'Sutandoin 1',
      'page': 2,
      'perPage': 20,
    });
    expect(_mediaOf(second), hasLength(12));
    expect(_hasNextPage(second), isFalse);
    // Search reads only search, page and perPage: Section's filters and sorts
    // change nothing.
    expect(
      _idsOf(
        await everyTitle(_search, {
          'search': 'Sutandoin 11',
          'format': 'MOVIE',
          'sort': ['SCORE_DESC'],
        }),
      ),
      elevens,
    );
    // Each match is the title Section gives.
    final every = {
      for (final media in await everyTitle(_section)) media['id']: media,
    };
    for (final media in await everyTitle(_search, {'search': 'Sutandoin 11'})) {
      expect(media, every[media['id']]);
    }
  });

  test(
    "Details answers an id, and a 404 with AniList's errors for an unknown one",
    () async {
      final one = await details(1);
      expect(one['id'], 1);
      expect(_titleOf(one), {
        'romaji': 'Sutandoin 1',
        'english': 'Stand-in Anime 1',
        'native': 'テスト作品1',
      });
      expect(
        one['description'],
        '<i>Stand-in Anime 1</i> is a made-up anime, served to tests &amp; '
        'nothing else.<br><br>It&#039;s テスト作品1 in Japanese.',
      );
      // A title with no English one names its romaji in its description.
      final seven = await details(7);
      expect(_titleOf(seven)['english'], isNull);
      expect(_titleOf(seven)['romaji'], 'Sutandoin 7');
      expect(seven['description'], startsWith('<i>Sutandoin 7</i> is'));

      // Each title's details are its list fields, the start date whole, and
      // the description, the episodes, the duration and the next episode,
      // which follow from its format and its status.
      const episodes = {'TV': 12, 'ONA': 10, 'OVA': 6, 'MOVIE': 1};
      const minutes = {'TV': 24, 'ONA': 15, 'OVA': 30, 'MOVIE': 100};
      const firstMonths = {'WINTER': 1, 'SPRING': 4, 'SUMMER': 7, 'FALL': 10};
      final every = await everyTitle(_section);
      expect(every, hasLength(120));
      for (final listed in every) {
        final id = listed['id'] as int;
        final media = await details(id);
        expect(
          media.keys,
          unorderedEquals([
            ...listed.keys,
            'description',
            'episodes',
            'duration',
            'nextAiringEpisode',
          ]),
          reason: '$id',
        );
        for (final MapEntry(:key, :value) in listed.entries) {
          if (key != 'startDate') expect(media[key], value, reason: '$id $key');
        }
        final count = episodes[listed['format']]!;
        expect(media['episodes'], count, reason: '$id');
        expect(media['duration'], minutes[listed['format']], reason: '$id');
        expect(media['nextAiringEpisode'], switch (listed['status']) {
          'RELEASING' => {'episode': count ~/ 2 + 1},
          'NOT_YET_RELEASED' => {'episode': 1},
          _ => null,
        }, reason: '$id');
        expect(media['startDate'], {
          'year': listed['seasonYear'],
          'month': firstMonths[listed['season']],
          'day': 1 + id % 28,
        }, reason: '$id');
        expect(listed['startDate'], {'year': listed['seasonYear']});
      }

      // An id the catalogue doesn't hold: 404, with AniList's errors and a
      // null Media, exactly.
      for (final id in [0, 121, -1, 5001]) {
        final answer = await dio.post<String>(
          '${standIn.graphQl}',
          data: {
            'query': _details,
            'variables': {'id': id},
          },
          options: Options(responseType: ResponseType.plain),
        );
        expect(answer.statusCode, HttpStatus.notFound, reason: '$id');
        expect(
          answer.data,
          '{"errors":[{"message":"Not Found.","status":404}],'
          '"data":{"Media":null}}',
          reason: '$id',
        );
        expect(
          answer.headers.value('content-type'),
          startsWith('application/json'),
        );
      }
      // A smaller catalogue holds fewer.
      final small = await AniListStandIn.start(anime: 41);
      addTearDown(small.close);
      final last = await post(_details, {'id': 41}, small);
      expect(last.statusCode, HttpStatus.ok);
      final past = await post(_details, {'id': 42}, small);
      expect(past.statusCode, HttpStatus.notFound);
      expect(past.data, {
        'errors': [
          {'message': 'Not Found.', 'status': 404},
        ],
        'data': {'Media': null},
      });
    },
  );

  test('an unknown operation is a 400', () async {
    for (final (query, what) in [
      (_viewer, 'an operation it does not serve'),
      (
        r'query section($page: Int) { Page(page: $page) { media { id } } }',
        'a name in another case',
      ),
      (
        r'query Sections($page: Int) { Page(page: $page) { media { id } } }',
        'a name that starts as one does',
      ),
      ('{ Page(perPage: 1) { pageInfo { hasNextPage } } }', 'no name'),
      (
        'mutation Section { SaveMediaListEntry(mediaId: 1) { id } }',
        'a mutation',
      ),
      ('', 'an empty query'),
    ]) {
      final answer = await post(query, {'page': 1});
      expect(answer.statusCode, HttpStatus.badRequest, reason: what);
      expect(answer.data, {
        'errors': [
          {'message': isA<String>(), 'status': 400},
        ],
        'data': null,
      }, reason: what);
    }
    expect(standIn.requests, hasLength(6));
    expect(
      standIn.requests.map((request) => request.status),
      everyElement(400),
    );
    // The three it serves still answer.
    for (final query in [_section, _search, _details]) {
      expect((await post(query, {})).statusCode, HttpStatus.ok);
    }
  });

  test('mappings answer the ids and two images, no TMDB id for every fifth, '
      'and a 404 for an unknown id', () async {
    final one = await mapping(1);
    expect(one.statusCode, HttpStatus.ok);
    // The JSON label both stand-ins share.
    expect(
      one.headers.value('content-type'),
      'application/json; charset=utf-8',
    );
    expect(one.data, {
      'mappings': {
        'anilist_id': 1,
        'themoviedb_id': 5001,
        'imdb_id': 'tt920000001',
      },
      'images': [
        {'coverType': 'Fanart', 'url': '${standIn.graphQl}fanart/1.jpg'},
        {'coverType': 'Clearlogo', 'url': '${standIn.graphQl}clearlogo/1.png'},
      ],
    });
    // Every title has one: TMDB's id is 5000 and its own, but for every
    // fifth, which has none.
    for (var id = 1; id <= 120; id++) {
      final answer = await mapping(id);
      expect(answer.statusCode, HttpStatus.ok, reason: '$id');
      final mappings = (answer.data as _Json)['mappings'] as _Json;
      expect(mappings['anilist_id'], id);
      if (id % 5 == 0) {
        expect(mappings, isNot(contains('themoviedb_id')), reason: '$id');
      } else {
        expect(mappings['themoviedb_id'], 5000 + id, reason: '$id');
      }
      expect(mappings['imdb_id'], 'tt92${'$id'.padLeft(7, '0')}');
      final images = ((answer.data as _Json)['images'] as List<dynamic>)
          .cast<_Json>();
      expect(images.map((image) => image['coverType']), [
        'Fanart',
        'Clearlogo',
      ]);
      expect(images.map((image) => image['url']), [
        '${standIn.graphQl}fanart/$id.jpg',
        '${standIn.graphQl}clearlogo/$id.png',
      ]);
    }
    // An id it doesn't know is a 404.
    for (final id in [0, 121, 5001, 999999999]) {
      final answer = await mapping(id);
      expect(answer.statusCode, HttpStatus.notFound, reason: '$id');
      expect(answer.data, {'error': isA<String>()}, reason: '$id');
    }
    // A smaller catalogue maps fewer.
    final small = await AniListStandIn.start(anime: 41);
    addTearDown(small.close);
    expect((await mapping(41, server: small)).statusCode, HttpStatus.ok);
    expect((await mapping(42, server: small)).statusCode, HttpStatus.notFound);
  });

  // Plan 3K (Task 3K-3; Ruling 3K-20): the stand-in maps to the TMDB
  // stand-in's ids, as a test sets them.
  test("tmdbIdOf sets each title's TMDB id, and null leaves it out", () async {
    final linked = await AniListStandIn.start(
      tmdbIdOf: (id) => id == 1 ? 1001 : null,
    );
    addTearDown(linked.close);
    Future<_Json> mappingsOf(int id, AniListStandIn server) async {
      final answer = await mapping(id, server: server);
      expect(answer.statusCode, HttpStatus.ok, reason: '$id');
      return (answer.data as _Json)['mappings'] as _Json;
    }

    // Its IMDb id stays the catalogue's own.
    expect(await mappingsOf(1, linked), {
      'anilist_id': 1,
      'themoviedb_id': 1001,
      'imdb_id': 'tt920000001',
    });
    expect(await mappingsOf(2, linked), {
      'anilist_id': 2,
      'imdb_id': 'tt920000002',
    });
    // Given, it decides every title's: a fifth one's too, which the
    // catalogue's own rule leaves out.
    final every = await AniListStandIn.start(tmdbIdOf: (id) => 2000 + id);
    addTearDown(every.close);
    expect(await mappingsOf(5, every), containsPair('themoviedb_id', 2005));
  });

  test("imdbIdOf sets each title's IMDb id, and null leaves it out", () async {
    final linked = await AniListStandIn.start(
      imdbIdOf: (id) => id == 1 ? 'tt910001001' : null,
    );
    addTearDown(linked.close);
    Future<_Json> mappingsOf(int id) async {
      final answer = await mapping(id, server: linked);
      expect(answer.statusCode, HttpStatus.ok, reason: '$id');
      return (answer.data as _Json)['mappings'] as _Json;
    }

    // Its TMDB id stays the catalogue's own.
    expect(await mappingsOf(1), {
      'anilist_id': 1,
      'themoviedb_id': 5001,
      'imdb_id': 'tt910001001',
    });
    expect(await mappingsOf(2), {'anilist_id': 2, 'themoviedb_id': 5002});
  });

  test("the catalogue has titles in this quarter's season and the last, by "
      "today's date", () async {
    final now = _quarterOf(DateTime.now());
    final last = _quarterBefore(now);
    for (final (season, year) in [now, last]) {
      final titles = await everyTitle(_section, {
        'sort': ['SCORE_DESC'],
        'season': season,
        'seasonYear': year,
      });
      expect(titles, isNotEmpty, reason: '$season $year');
    }
    // Ids 1 to 4 are this quarter's and 5 to 8 the last's, then four to a
    // quarter back two years, and round again: eight quarters, none to come.
    final every = await everyTitle(_section);
    final quarters = [
      for (final media in every)
        (media['season'] as String, media['seasonYear'] as int),
    ];
    expect(quarters.take(8), [now, now, now, now, last, last, last, last]);
    final eight = [now];
    while (eight.length < 8) {
      eight.add(_quarterBefore(eight.last));
    }
    expect(quarters.toSet(), eight.toSet());
    for (var i = 0; i < quarters.length; i++) {
      expect(quarters[i], eight[i ~/ 4 % 8], reason: 'id ${i + 1}');
    }
  });

  test('the quarters are the calendar\'s: January to March is winter, April to '
      'June spring, July to September summer, October to December fall', () async {
    /// The eight quarters of a stand-in started at [date], read from its first
    /// 32 titles: four in a row to a quarter, the date's own first.
    Future<List<(String, int)>> quartersAt(DateTime date) async {
      final server = await AniListStandIn.start(anime: 32, now: date);
      try {
        final media = _mediaOf(
          await pageOf(_section, {'page': 1, 'perPage': 32}, server: server),
        );
        final quarters = [
          for (final title in media)
            (title['season'] as String, title['seasonYear'] as int),
        ];
        expect(quarters, hasLength(32), reason: '$date');
        for (var i = 0; i < quarters.length; i++) {
          expect(quarters[i], quarters[i - i % 4], reason: '$date, ${i + 1}');
        }
        return [for (var i = 0; i < quarters.length; i += 4) quarters[i]];
      } finally {
        await server.close();
      }
    }

    expect(await quartersAt(DateTime(2026, 11, 25)), [
      ('FALL', 2026),
      ('SUMMER', 2026),
      ('SPRING', 2026),
      ('WINTER', 2026),
      ('FALL', 2025),
      ('SUMMER', 2025),
      ('SPRING', 2025),
      ('WINTER', 2025),
    ]);
    expect((await quartersAt(DateTime(2027, 1, 15))).take(3), [
      ('WINTER', 2027),
      ('FALL', 2026),
      ('SUMMER', 2026),
    ]);
    for (final (date, quarter) in [
      (DateTime(2026), ('WINTER', 2026)),
      (DateTime(2026, 3, 31, 23, 59), ('WINTER', 2026)),
      (DateTime(2026, 4), ('SPRING', 2026)),
      (DateTime(2026, 6, 30, 23, 59), ('SPRING', 2026)),
      (DateTime(2026, 7), ('SUMMER', 2026)),
      (DateTime(2026, 9, 30, 23, 59), ('SUMMER', 2026)),
      (DateTime(2026, 10), ('FALL', 2026)),
      (DateTime(2026, 12, 31, 23, 59), ('FALL', 2026)),
    ]) {
      expect((await quartersAt(date)).first, quarter, reason: '$date');
    }
    // The test's own reading agrees, month by month.
    for (var month = 1; month <= 12; month++) {
      final date = DateTime(2026, month, 15);
      expect((await quartersAt(date)).first, _quarterOf(date), reason: '$date');
    }
  });

  test("a stand-in started at a date answers that date's seasons, whatever "
      "today's date is", () async {
    // Two dates whose quarters share none: each stand-in answers its own date's,
    // so neither can have come from today's.
    for (final (date, quarters) in [
      (
        DateTime(2026, 11, 25),
        [
          ('FALL', 2026),
          ('SUMMER', 2026),
          ('SPRING', 2026),
          ('WINTER', 2026),
          ('FALL', 2025),
          ('SUMMER', 2025),
          ('SPRING', 2025),
          ('WINTER', 2025),
        ],
      ),
      (
        DateTime(2031, 8, 10),
        [
          ('SUMMER', 2031),
          ('SPRING', 2031),
          ('WINTER', 2031),
          ('FALL', 2030),
          ('SUMMER', 2030),
          ('SPRING', 2030),
          ('WINTER', 2030),
          ('FALL', 2029),
        ],
      ),
    ]) {
      final server = await AniListStandIn.start(now: date);
      addTearDown(server.close);
      final every = await everyTitle(_section, const {}, server);
      final seen = [
        for (final media in every)
          (media['season'] as String, media['seasonYear'] as int),
      ];
      expect(every, hasLength(120), reason: '$date');
      for (var i = 0; i < seen.length; i++) {
        expect(seen[i], quarters[i ~/ 4 % 8], reason: '$date, id ${i + 1}');
      }
      // E6's two seasons, the date's and the one before, have titles, as
      // topSeason and bestLastSeason ask them.
      for (final (season, year) in quarters.take(2)) {
        final titles = await everyTitle(_section, {
          'sort': ['SCORE_DESC'],
          'season': season,
          'seasonYear': year,
        }, server);
        expect(titles, isNotEmpty, reason: '$date: $season $year');
      }
    }
  });

  test('every request is recorded with its body and the status it was '
      'answered with, so a test reads its operation and variables', () async {
    final before = DateTime.now();
    final sectionVariables = {
      'page': 2,
      'perPage': 20,
      'sort': ['TRENDING_DESC'],
      'genre': 'Drama',
    };
    await post(_section, sectionVariables);
    await post(_details, {'id': 999});
    await post(_viewer, {'page': 1});
    await dio.get<dynamic>(
      '${standIn.aniZip}/mappings',
      queryParameters: {'anilist_id': '3'},
      options: Options(headers: {'X-Probe': 'one'}),
    );
    await mapping(999);
    standIn.failNext(HttpStatus.serviceUnavailable);
    await post(_search, {'search': 'Sutandoin 1', 'page': 1, 'perPage': 20});
    final after = DateTime.now();

    final requests = standIn.requests;
    expect(requests.map((request) => request.status), [
      200,
      404,
      400,
      200,
      404,
      503,
    ]);
    expect(requests.map((request) => request.method), [
      'POST',
      'POST',
      'POST',
      'GET',
      'GET',
      'POST',
    ]);
    expect(requests.map((request) => request.path), [
      '/',
      '/',
      '/',
      '/mappings',
      '/mappings',
      '/',
    ]);
    // A GraphQL request's body names its operation and holds its variables.
    final posted = [requests[0], requests[1], requests[2], requests[5]];
    expect(posted.map((request) => _operationOf(request.body!)), [
      'Section',
      'Details',
      'Viewer',
      'Search',
    ]);
    expect(
      posted.map(
        (request) => (jsonDecode(request.body!) as _Json)['variables'],
      ),
      [
        sectionVariables,
        {'id': 999},
        {'page': 1},
        {'search': 'Sutandoin 1', 'page': 1, 'perPage': 20},
      ],
    );
    expect((jsonDecode(requests[0].body!) as _Json)['query'], _section);
    expect(
      posted.map((request) => request.headers['content-type']),
      everyElement(startsWith('application/json')),
    );
    // A mapping's request has its id in the query, and no body.
    expect(requests[3].query, {'anilist_id': '3'});
    expect(requests[3].body, isNull);
    expect(requests[3].headers['x-probe'], 'one');
    expect(requests[4].query, {'anilist_id': '999'});
    expect(
      requests.expand((request) => request.headers.keys),
      everyElement(predicate<String>((name) => name == name.toLowerCase())),
    );
    for (final request in requests) {
      expect(request.at.isBefore(before), isFalse);
      expect(request.at.isAfter(after), isFalse);
    }
    for (var i = 1; i < requests.length; i++) {
      expect(requests[i].at.isBefore(requests[i - 1].at), isFalse);
    }
    // Each is a StandInRequest, whose text holds no value.
    expect(requests, everyElement(isA<StandInRequest>()));
    expect('${requests[0]}', 'POST / (): 200');
    expect('${requests[3]}', 'GET /mappings (anilist_id): 200');
    // A test cannot change the log.
    expect(() => standIn.requests.add(requests.first), throwsUnsupportedError);
    expect(() => requests[3].query['x'] = 'y', throwsUnsupportedError);
  });

  test(
    'failNext answers the next requests with its status and headers',
    () async {
      const busy = {
        'errors': [
          {'message': 'Too Many Requests.', 'status': 429},
        ],
        'data': null,
      };
      standIn.failNext(
        HttpStatus.tooManyRequests,
        times: 2,
        headers: {'retry-after': '2'},
        body: busy,
      );
      for (final (request, what) in [
        (() => post(_section, {'page': 1}), 'a Section'),
        (() => mapping(1), 'a mapping'),
      ]) {
        final failed = await request();
        expect(failed.statusCode, HttpStatus.tooManyRequests, reason: what);
        expect(failed.headers.value('retry-after'), '2', reason: what);
        expect(failed.data, busy, reason: what);
      }
      // Then the catalogue answers again.
      expect((await post(_section, {'page': 1})).statusCode, HttpStatus.ok);
      expect((await mapping(1)).statusCode, HttpStatus.ok);

      // Once by default, with no body, ahead of everything: an unknown
      // operation, a body that is not JSON and an unknown id each take one.
      standIn.failNext(HttpStatus.internalServerError, times: 3);
      for (final request in [
        () => post(_viewer, {}),
        () => dio.post<dynamic>('${standIn.graphQl}', data: 'not json'),
        () => mapping(999),
      ]) {
        final bare = await request();
        expect(bare.statusCode, HttpStatus.internalServerError);
        expect(bare.data, anyOf(isNull, isEmpty));
        expect(bare.headers.value('content-type'), isNull);
      }
      expect((await post(_viewer, {})).statusCode, HttpStatus.badRequest);
      standIn.failNext(HttpStatus.badGateway);
      final once = await dio.post<List<int>>(
        '${standIn.graphQl}',
        data: {
          'query': _details,
          'variables': {'id': 1},
        },
        options: Options(responseType: ResponseType.bytes),
      );
      expect(once.statusCode, HttpStatus.badGateway);
      expect(once.data, isEmpty);
      expect((await post(_details, {'id': 1})).statusCode, HttpStatus.ok);

      // A text body goes as it is written, and failures queue in the order
      // they were armed.
      standIn
        ..failNext(
          HttpStatus.badGateway,
          headers: {'content-type': 'text/html'},
          body: '<html>busy</html>',
        )
        ..failNext(HttpStatus.unauthorized);
      final page = await dio.post<String>(
        '${standIn.graphQl}',
        data: {'query': _section},
        options: Options(responseType: ResponseType.plain),
      );
      expect(page.statusCode, HttpStatus.badGateway);
      expect(page.headers.value('content-type'), startsWith('text/html'));
      expect(page.data, '<html>busy</html>');
      expect((await mapping(2)).statusCode, HttpStatus.unauthorized);
      expect((await mapping(2)).statusCode, HttpStatus.ok);

      // Each failure is in the log with the status it was answered with.
      expect(standIn.requests.map((request) => request.status), [
        429,
        429,
        200,
        200,
        500,
        500,
        500,
        400,
        502,
        200,
        502,
        401,
        200,
      ]);
      // A path with no route is the server's own 404: it takes no armed
      // failure, and is not recorded.
      standIn.failNext(HttpStatus.serviceUnavailable);
      final logged = standIn.requests.length;
      expect(
        (await dio.get<dynamic>('${standIn.graphQl}nothing')).statusCode,
        HttpStatus.notFound,
      );
      expect(standIn.requests, hasLength(logged));
      expect((await mapping(1)).statusCode, HttpStatus.serviceUnavailable);

      // A failure must answer at least once, with an HTTP status.
      expect(
        () => standIn.failNext(HttpStatus.internalServerError, times: 0),
        throwsRangeError,
      );
      expect(() => standIn.failNext(99), throwsRangeError);
      expect(() => standIn.failNext(600), throwsRangeError);
    },
  );

  test('a failure with a header dart:io refuses is answered 500 in its '
      "route's shape, and recorded", () async {
    // A name it can't take, a value it can't take: each answered 500 and
    // logged so, on either route, and the stand-in answers on. A sound
    // header armed before the refused one goes with it: the 500 carries
    // neither. A length that is no number is refused at arming (failNext's
    // case below).
    for (final refused in [
      {'bad name': 'x'},
      {'x-probe': 'a\nb'},
    ]) {
      final headers = {'retry-after': '2', ...refused};
      standIn
        ..failNext(HttpStatus.serviceUnavailable, headers: headers)
        ..failNext(HttpStatus.serviceUnavailable, headers: headers);
      final graphQl = await post(_section, {'page': 1});
      expect(graphQl.statusCode, HttpStatus.internalServerError);
      expect(graphQl.data, {
        'errors': [
          {'message': isA<String>(), 'status': 500},
        ],
        'data': null,
      }, reason: '$refused');
      expect(graphQl.headers.value('retry-after'), isNull, reason: '$refused');
      final aniZip = await mapping(1);
      expect(aniZip.statusCode, HttpStatus.internalServerError);
      expect(aniZip.data, {'error': isA<String>()}, reason: '$refused');
      expect(aniZip.headers.value('retry-after'), isNull, reason: '$refused');
      expect(
        standIn.requests.reversed.take(2).map((request) => request.status),
        [500, 500],
        reason: '$refused',
      );
    }
    expect((await post(_section, {'page': 1})).statusCode, HttpStatus.ok);
    expect((await mapping(1)).statusCode, HttpStatus.ok);
  });

  // Plan 3K (Task 3K-3; Ruling 3K-20, N1): a header that would break an
  // answer dart:io sends is refused when it is armed.
  test('failNext refuses an empty header name and the framing headers, in '
      'any case', () async {
    for (final headers in [
      {'': 'x'},
      {'Content-Length': '5'},
      {'transfer-encoding': 'gzip'},
      // One refused header refuses the whole failure, a sound one beside it.
      {'retry-after': '2', 'content-length': '5'},
    ]) {
      expect(
        () => standIn.failNext(HttpStatus.serviceUnavailable, headers: headers),
        throwsArgumentError,
        reason: '$headers',
      );
    }
    // Refused at arming, so nothing was armed: either route answers as the
    // catalogue does.
    expect((await post(_section, {'page': 1})).statusCode, HttpStatus.ok);
    expect((await mapping(1)).statusCode, HttpStatus.ok);
    expect(standIn.requests.map((request) => request.status), [200, 200]);
  });

  test('every title is a made-up one', () async {
    final answers = <Object?>[
      ...await everyTitle(_section),
      for (final sort in [
        'TRENDING_DESC',
        'START_DATE_DESC',
        'SCORE_DESC',
        'POPULARITY_DESC',
      ])
        ...await everyTitle(_section, {
          'sort': [sort],
        }),
      ...await everyTitle(_search, {'search': ''}),
      for (var id = 1; id <= 120; id++) await details(id),
    ];
    final titles = <_Json>[];
    void walk(Object? node) {
      if (node is Map<String, dynamic>) {
        if (node['title'] case final _Json title) titles.add(title);
        node.values.forEach(walk);
      } else if (node is List<dynamic>) {
        node.forEach(walk);
      }
    }

    answers.forEach(walk);
    expect(titles, hasLength(120 * 7));
    for (final title in titles) {
      expect(title['romaji'], startsWith('Sutandoin '));
      expect(title['native'], startsWith('テスト作品'));
      expect(title['english'], anyOf(isNull, startsWith('Stand-in Anime ')));
    }
    // Each in its exact form, and every seventh with no English one.
    for (final media in await everyTitle(_section)) {
      final id = media['id'] as int;
      expect(_titleOf(media), {
        'romaji': 'Sutandoin $id',
        'english': id % 7 == 0 ? null : 'Stand-in Anime $id',
        'native': 'テスト作品$id',
      });
    }
  });

  test('a malformed request is answered 400 and recorded, and the stand-in '
      'answers on', () async {
    /// The GraphQL bodies that are malformed, and what is wrong with each.
    final bodies = <(Object, String)>[
      ('not json', 'a body that is not JSON'),
      // JSON naming Section, but for one byte that is not UTF-8.
      (
        Uint8List.fromList([
          ...utf8.encode('{"query":"query Section'),
          0xFF,
          ...utf8.encode('"}'),
        ]),
        'a body not UTF-8',
      ),
      ('[1, 2]', 'JSON that is no object'),
      ('{"variables": {}}', 'no query'),
      ({'query': 5}, 'a query that is no string'),
      (
        {
          'query': _section,
          'variables': [1],
        },
        'variables that are a list',
      ),
      ({'query': _section, 'variables': 'page=1'}, 'variables that are text'),
      for (final (variables, what) in [
        ({'page': '1'}, 'page as text'),
        ({'page': 1.5}, 'page with a fraction'),
        ({'page': 0}, 'page 0'),
        ({'page': -1}, 'a page below 1'),
        ({'page': 2147483648}, 'a page past a 32-bit Int'),
        ({'perPage': true}, 'perPage as a bool'),
        ({'perPage': 0}, 'perPage 0'),
        ({'sort': 5}, 'a sort as a number'),
        (
          {
            'sort': ['HOT'],
          },
          'a sort AniList has not',
        ),
        (
          {
            'sort': ['SCORE_DESC', null],
          },
          'a null among the sorts',
        ),
        ({'status': 'AIRING'}, 'a status AniList has not'),
        (
          {
            'statusIn': [1],
          },
          'statusIn holding a number',
        ),
        ({'format': 'FILM'}, 'a format AniList has not'),
        ({'season': 'AUTUMN'}, 'a season AniList has not'),
        ({'seasonYear': '2026'}, 'seasonYear as text'),
        ({'genre': 7}, 'a genre as a number'),
        ({'minScore': '70'}, 'minScore as text'),
      ])
        ({'query': _section, 'variables': variables}, 'Section with $what'),
      (
        {
          'query': _search,
          'variables': {'search': 11},
        },
        'search as a number',
      ),
      (
        {
          'query': _search,
          'variables': {'perPage': -5},
        },
        'Search, perPage < 1',
      ),
      (
        {
          'query': _details,
          'variables': {'id': '1'},
        },
        'an id as text',
      ),
      (
        {
          'query': _details,
          'variables': {'id': 1.5},
        },
        'an id with a fraction',
      ),
    ];
    for (final (body, what) in bodies) {
      final answer = await dio.post<dynamic>('${standIn.graphQl}', data: body);
      expect(answer.statusCode, HttpStatus.badRequest, reason: what);
      expect(answer.data, {
        'errors': [
          {'message': isA<String>(), 'status': 400},
        ],
        'data': null,
      }, reason: what);
    }
    // A GraphQL request goes as a POST, and its address's query must be
    // text: one that is not UTF-8 is a 400 too.
    // A GET of the endpoint, even with a sound body, is refused.
    final get = await dio.get<dynamic>(
      '${standIn.graphQl}',
      data: {'query': _section, 'variables': <String, Object?>{}},
    );
    expect(get.statusCode, HttpStatus.badRequest);
    final badQuery = await dio.postUri<dynamic>(
      Uri.parse('${standIn.graphQl}?x=%FF'),
      data: {'query': _section},
    );
    expect(badQuery.statusCode, HttpStatus.badRequest);
    expect(badQuery.data, containsPair('data', null));

    // A mapping needs one anilist_id, a whole number, asked with a GET.
    for (final (address, what) in [
      ('/mappings', 'no anilist_id'),
      ('/mappings?anilist_id=', 'an empty one'),
      ('/mappings?anilist_id=abc', 'one that is no number'),
      ('/mappings?anilist_id=%205', 'one with a space'),
      ('/mappings?anilist_id=%2B5', 'one with a sign'),
      ('/mappings?anilist_id=-5', 'a negative one'),
      ('/mappings?anilist_id=5.0', 'one with a fraction'),
      ('/mappings?anilist_id=1&anilist_id=2', 'two of them'),
      ('/mappings?anilist_id=1&x=%FF', 'a query that is not UTF-8'),
    ]) {
      final answer = await dio.getUri<dynamic>(
        Uri.parse('${standIn.aniZip}$address'),
      );
      expect(answer.statusCode, HttpStatus.badRequest, reason: what);
      expect(answer.data, {'error': isA<String>()}, reason: what);
    }
    final posted = await dio.post<dynamic>(
      '${standIn.aniZip}/mappings',
      queryParameters: {'anilist_id': '1'},
    );
    expect(posted.statusCode, HttpStatus.badRequest);

    // Every one is recorded, with the status it was answered with. A query
    // that is not UTF-8 is recorded as none, and a body that is not UTF-8 as
    // text, its bad bytes replaced.
    final requests = standIn.requests;
    expect(requests, hasLength(bodies.length + 2 + 9 + 1));
    expect(requests.map((request) => request.status), everyElement(400));
    expect(requests[1].body, '{"query":"query Section\u{FFFD}"}');
    expect(requests[bodies.length].method, 'GET');
    expect(requests[bodies.length].body, isNotNull);
    expect(requests[bodies.length + 1].query, isEmpty);
    expect(requests[bodies.length + 1].method, 'POST');
    expect(requests[bodies.length + 2 + 8].query, isEmpty);
    expect(requests[bodies.length + 2 + 8].path, '/mappings');

    // The stand-in answers on.
    expect((await post(_section, {'page': 1})).statusCode, HttpStatus.ok);
    expect((await mapping(1)).statusCode, HttpStatus.ok);
  });

  test('graphQl and aniZip are on the loopback address, and every art address '
      'is a made-up one under it', () async {
    expect(
      '${standIn.graphQl}',
      matches(RegExp(r'^http://127\.0\.0\.1:\d+/$')),
    );
    expect('${standIn.aniZip}', matches(RegExp(r'^http://127\.0\.0\.1:\d+$')));
    expect(standIn.aniZip.port, standIn.graphQl.port);

    // The covers are at <base>cover/<id>.png (Ruling 3A-29), the banners and
    // ani.zip's art beside them.
    final media = await details(3);
    expect(media['coverImage'], {
      'extraLarge': '${standIn.graphQl}cover/3.png',
      'large': '${standIn.graphQl}cover/3-large.png',
    });
    expect(media['bannerImage'], '${standIn.graphQl}banner/3.jpg');
    final art = <String>[];
    for (final media in await everyTitle(_section)) {
      final cover = media['coverImage'] as _Json;
      art.addAll([
        cover['extraLarge'] as String,
        cover['large'] as String,
        media['bannerImage'] as String,
      ]);
    }
    for (final id in [1, 60, 120]) {
      final images =
          ((await mapping(id)).data as _Json)['images'] as List<dynamic>;
      art.addAll([
        for (final image in images.cast<_Json>()) image['url'] as String,
      ]);
    }
    expect(art, hasLength(120 * 3 + 3 * 2));
    expect(art.toSet(), hasLength(art.length));
    expect(art, everyElement(startsWith('${standIn.graphQl}')));
    // Nothing serves them: a request for one is the server's 404, which the
    // log does not keep.
    final before = standIn.requests.length;
    for (final address in [art.first, art.last]) {
      expect((await dio.get<dynamic>(address)).statusCode, HttpStatus.notFound);
    }
    expect(standIn.requests, hasLength(before));
  });

  // Plan 3F (Ruling 3F-26): a device suite gives the stand-in the poster
  // server's AniList root, which serves the art at the stand-in's own paths.
  test('with art, every art address sits under it; without, under graphQl, '
      'as before', () async {
    // A made-up root on the loopback, with no slash at its end, as
    // PosterServer's aniListArt has none: the stand-in adds one. Nothing
    // asks it here.
    final root = Uri.parse('http://127.0.0.1:9/anilist');
    final withArt = await AniListStandIn.start(anime: 8, art: root);
    addTearDown(withArt.close);

    /// Every art address [server] gives: each title's covers and banner
    /// from Section's pages, and ani.zip's fanart and clear logo.
    Future<List<String>> everyAddressOf(AniListStandIn server) async {
      final art = <String>[];
      final titles = await everyTitle(_section, const {}, server);
      for (final media in titles) {
        final cover = media['coverImage'] as _Json;
        art.addAll([
          cover['extraLarge'] as String,
          cover['large'] as String,
          media['bannerImage'] as String,
        ]);
      }
      for (final id in _idsOf(titles)) {
        final images =
            ((await mapping(id, server: server)).data as _Json)['images']
                as List<dynamic>;
        art.addAll([
          for (final image in images.cast<_Json>()) image['url'] as String,
        ]);
      }
      return art;
    }

    final art = await everyAddressOf(withArt);
    expect(art, hasLength(8 * 3 + 8 * 2));
    expect(art.toSet(), hasLength(art.length));
    expect(art, everyElement(startsWith('$root/')));
    expect(
      art.where((address) => address.startsWith('${withArt.graphQl}')),
      isEmpty,
      reason: 'none under graphQl',
    );
    // At the stand-in's own paths, under the root: Details' too.
    final answer = await post(_details, {'id': 3}, withArt);
    expect(answer.statusCode, HttpStatus.ok);
    final media = ((answer.data as _Json)['data'] as _Json)['Media'] as _Json;
    expect(media['coverImage'], {
      'extraLarge': '$root/cover/3.png',
      'large': '$root/cover/3-large.png',
    });
    expect(media['bannerImage'], '$root/banner/3.jpg');
    final images =
        ((await mapping(3, server: withArt)).data as _Json)['images']
            as List<dynamic>;
    expect(
      [for (final image in images.cast<_Json>()) image['url']],
      ['$root/fanart/3.jpg', '$root/clearlogo/3.png'],
    );
    // A root given with its slash at its end gets no second one.
    final slashed = await AniListStandIn.start(
      anime: 4,
      art: Uri.parse('$root/'),
    );
    addTearDown(slashed.close);
    expect(
      await everyAddressOf(slashed),
      everyElement(allOf(startsWith('$root/'), isNot(contains('anilist//')))),
    );

    // Without art, under graphQl, as before.
    final plain = await AniListStandIn.start(anime: 8);
    addTearDown(plain.close);
    final before = await everyAddressOf(plain);
    expect(before, hasLength(8 * 3 + 8 * 2));
    expect(before, everyElement(startsWith('${plain.graphQl}')));
    expect(
      before,
      contains('${plain.graphQl}cover/3.png'),
      reason: 'a cover at <graphQl>cover/<id>.png, as before',
    );
  });

  // Plan 4D (Task 4D-1): what the page of an anime that isn't linked to TMDB
  // asks, for the page's own tests and for the device suites.

  /// A stand-in that serves title pages from a day in spring 2027, closed when
  /// the case ends.
  Future<AniListStandIn> startPages() async {
    final pages = await AniListStandIn.start(
      now: DateTime(2027, 5, 20),
      titlePages: true,
    );
    addTearDown(pages.close);
    return pages;
  }

  test('titlePages changes neither a list nor a search nor the ids and images '
      'of a mapping, and is off unless asked', () async {
    expect(standIn.titlePages, isFalse);
    expect((await mapping(1)).data, isNot(contains('episodes')));
    final plain = await AniListStandIn.start(now: DateTime(2027, 5, 20));
    addTearDown(plain.close);
    final pages = await startPages();
    // What each gives, its art under its own address.
    String of(AniListStandIn server, Object? answer) =>
        jsonEncode(answer).replaceAll('${server.graphQl}', '<art>');
    for (final (query, variables) in [
      (_section, <String, Object?>{'page': 2, 'perPage': 20}),
      (_search, {'search': 'anime 1'}),
    ]) {
      expect(
        of(pages, await pageOf(query, variables, server: pages)),
        of(plain, await pageOf(query, variables, server: plain)),
      );
    }
    final mapped = (await mapping(1, server: pages)).data as _Json;
    expect(
      of(pages, {...mapped}..remove('episodes')),
      of(plain, (await mapping(1, server: plain)).data),
    );
  });

  test('with titlePages Details add the characters with their Japanese voices, '
      'the studio, the trailer, the country, the end and the streaming '
      'episodes', () async {
    final pages = await startPages();
    Future<_Json> media(int id) async {
      final answer = await post(_details, {'id': id}, pages);
      expect(answer.statusCode, HttpStatus.ok, reason: '$id');
      return ((answer.data as _Json)['data'] as _Json)['Media'] as _Json;
    }

    List<_Json> under(Object? holder, String list) =>
        ((holder! as _Json)[list] as List<dynamic>).cast<_Json>();

    final airing = await media(1);
    final edges = under(airing['characters'], 'edges');
    expect(edges, hasLength(30));
    expect(edges.first, {
      'role': 'MAIN',
      'node': {
        'name': {'full': 'Stand-in Character 1'},
        'image': {'large': '${pages.graphQl}character/1.png'},
      },
      'voiceActors': [
        {
          'name': {'full': 'Stand-in Voice 1'},
          'image': {'large': '${pages.graphQl}voice/1.png'},
        },
      ],
    });
    // The main ones first, as the query sorts them.
    expect(
      [for (final edge in edges) edge['role']],
      [
        for (var n = 1; n <= 2; n++) 'MAIN',
        for (var n = 3; n <= 10; n++) 'SUPPORTING',
        for (var n = 11; n <= 30; n++) 'BACKGROUND',
      ],
    );
    // Some have no picture, and some nobody who speaks them.
    expect(
      edges.where((edge) => (edge['node'] as _Json)['image'] == null),
      hasLength(6),
    );
    expect(
      edges.where((edge) => (edge['voiceActors'] as List<dynamic>).isEmpty),
      hasLength(4),
    );
    expect(under(airing['studios'], 'nodes'), [
      {'name': 'Stand-in Studio 1'},
    ]);
    expect(airing['trailer'], {'id': 'stand-in-1', 'site': 'youtube'});
    // It is on the air: the sixth came on Friday the 14th, and the seventh
    // comes the day after the stand-in's.
    expect(airing['nextAiringEpisode'], {
      'airingAt': DateTime.utc(2027, 5, 21, 15).millisecondsSinceEpoch ~/ 1000,
      'episode': 7,
    });
    expect(airing['endDate'], {'year': null, 'month': null, 'day': null});
    // In no promised order: the last first.
    expect(
      [
        for (final episode
            in (airing['streamingEpisodes'] as List<dynamic>).cast<_Json>())
          episode['title'],
      ],
      [for (var n = 6; n >= 1; n--) 'Episode $n - Stand-in Episode $n'],
    );

    final ended = await media(2);
    expect(ended['nextAiringEpisode'], isNull);
    expect(ended['endDate'], {'year': 2027, 'month': 5, 'day': 15});
    expect(ended['streamingEpisodes'], hasLength(10));
    final coming = await media(3);
    expect(coming['nextAiringEpisode'], containsPair('episode', 1));
    expect(coming['streamingEpisodes'], isEmpty);
    expect(
      [
        for (final id in [1, 2, 3, 4]) (await media(id))['countryOfOrigin'],
      ],
      ['JP', 'KR', 'CN', 'TW'],
    );
  });

  test('with titlePages ani.zip names the episodes that have aired and a '
      'special, every third with no English name', () async {
    final pages = await startPages();
    Future<_Json> episodesOf(int id) async =>
        ((await mapping(id, server: pages)).data as _Json)['episodes'] as _Json;

    final airing = await episodesOf(1);
    expect(airing.keys, ['1', '2', '3', '4', '5', '6', 'S1']);
    expect(airing['1'], {
      'title': {
        'en': 'Stand-in Episode 1',
        'x-jat': 'Sutandoin wa 1',
        'ja': 'テスト話1',
      },
      'image': '${pages.graphQl}episode/1-1.jpg',
      'overview': 'Episode 1 of Stand-in Anime 1, made up.',
      'rating': '7.50',
      'airDate': '2027-04-09',
      'airDateUtc': '2027-04-09T15:00:00Z',
      'runtime': 24,
      'length': 24,
    });
    expect(airing['3'], isNot(contains('overview')));
    expect(
      airing['3'],
      containsPair('summary', 'Episode 3 of Stand-in Anime 1, in short.'),
    );
    expect((airing['3'] as _Json)['title'], {
      'x-jat': 'Sutandoin wa 3',
      'ja': 'テスト話3',
    });
    // One that ended names them all, and one to come none.
    expect(await episodesOf(2), hasLength(10 + 1));
    expect(await episodesOf(3), isEmpty);
    expect((airing['6'] as _Json)['airDate'], '2027-05-14');
    // A title with no English name of its own is named in romaji there.
    expect(
      (await episodesOf(7))['1'],
      containsPair('overview', 'Episode 1 of Sutandoin 7, made up.'),
    );
  });

  test('with titlePages, whatever day it runs on, what has aired has aired and '
      'the next is still to come', () async {
    DateTime dayOf(Object? date) {
      final {'year': int year, 'month': int month, 'day': int day} =
          date! as _Json;
      return DateTime.utc(year, month, day);
    }

    for (final now in [
      // A quarter's first day, when none of its titles has begun, and its last.
      DateTime.utc(2027),
      DateTime.utc(2027, 3, 31, 23, 59),
      // The moment one airs, and the second before it.
      DateTime.utc(2027, 5, 21, 15),
      DateTime.utc(2027, 5, 21, 14, 59, 59),
    ]) {
      final pages = await AniListStandIn.start(now: now, titlePages: true);
      addTearDown(pages.close);
      // Three of this quarter and three of the seventh before it: 1 and 31 are
      // on the air, 2 and 29 have ended, and 3 and 30 are to come.
      for (final id in [1, 2, 3, 29, 30, 31]) {
        final answer = await post(_details, {'id': id}, pages);
        final media =
            ((answer.data as _Json)['data'] as _Json)['Media'] as _Json;
        final reason = '$id, ${media['status']}, on $now';
        final mapped = (await mapping(id, server: pages)).data as _Json;
        for (final episode in (mapped['episodes'] as _Json).values) {
          final aired = DateTime.parse(
            (episode as _Json)['airDateUtc'] as String,
          );
          expect(aired.isAfter(now), isFalse, reason: reason);
        }
        final next = media['nextAiringEpisode'] as _Json?;
        expect(next == null, media['status'] == 'FINISHED', reason: reason);
        if (next != null) {
          final at = next['airingAt'] as int;
          expect(at, greaterThan(now.millisecondsSinceEpoch ~/ 1000));
        }
        // One that ended long ago did so with its 12th episode, 11 weeks
        // after its first.
        if (id == 29) {
          expect(
            dayOf(media['endDate']).difference(dayOf(media['startDate'])),
            const Duration(days: 7 * 11),
          );
        }
      }
    }
  });
}
