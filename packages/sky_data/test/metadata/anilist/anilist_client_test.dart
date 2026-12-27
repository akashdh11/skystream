// AniList's client (plan 3A, Rulings 3A-6, 3A-7, 3A-9 to 3A-11, 3A-19, 3A-22
// and 3A-23): its requests, the reading of its answers, a failure mapped and
// logged by its kind alone, a cancel token of each call's own, and its two
// memos with their bounds. Over the app's HTTP client (`metadataDio`), its
// network a scripted adapter, or AniList's stand-in on the loopback for one
// round trip, so nothing leaves the process. The timing of the two queues is
// `anilist_gate_test.dart`'s.
//
// After every case, each request that reached the network is checked to have
// carried the clearance's opt-out and no HTTP cache policy, an AniList request
// to have been a POST to AniList marked safe to send twice and asking for
// JSON, an ani.zip request a GET of its mappings, and the HTTP cache to have
// been written nothing: AniList's and ani.zip's answers live in memory alone
// (D1; Review Focus 2).
import 'dart:async';
import 'dart:convert' show jsonDecode;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogLevel, MemoryPressureLevel;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListDetails,
        AniListEndpoints,
        AniListFailure,
        AniListFilters,
        AniListMedia,
        AniListNotFound,
        AniListOffline,
        AniListPage,
        AniListRateLimited,
        AniListRefused,
        AniListSeason,
        AniListSection,
        AniListUnreadable,
        AniZipMapping,
        MetadataCancelled;
import 'package:sky_data/src/metadata/anilist/anilist_queries.dart'
    show
        aniListSearchVariables,
        aniListSectionVariables,
        kAniListDetailsQuery,
        kAniListSearchQuery,
        kAniListSectionQuery;
import 'package:sky_data/src/metadata/bounded_memo.dart' show stringWeight;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart'
    show AniListStandIn, ScriptedAdapter, ScriptedAnswer;

import '../support/metadata_rig.dart';

/// The client's own endpoints, which the scripted cases keep.
const String _graphQl = 'https://graphql.anilist.co';
const String _aniZip = 'https://api.ani.zip';

/// Every rig the running case made, checked after it.
final List<_Rig> _rigs = [];

/// A client over the app's HTTP client, whose network is a scripted adapter,
/// whose cache is a recording store, whose clearance is a recording hook, and
/// whose log keeps its lines.
///
/// Its gaps are the client's defaults, unless [zeroGaps]: a case that asks
/// many times outside fake time takes none, so as not to wait them out (N5).
final class _Rig {
  _Rig({this._zeroGaps = false}) {
    _rigs.add(this);
  }

  final bool _zeroGaps;
  final ScriptedAdapter adapter = ScriptedAdapter();
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(cache: store, adapter: adapter, hook: hook);
  late final AniListClient client = _zeroGaps
      ? AniListClient(
          dio: () => dio,
          log: log.call,
          minGap: Duration.zero,
          aniZipGap: Duration.zero,
        )
      : AniListClient(dio: () => dio, log: log.call);

  /// Queues [body] as a 200.
  void answer(Object body) => adapter.enqueue(ScriptedAnswer.json(body));

  /// Queues a failed connection for a send and both of sky_net's retries.
  void offline() {
    for (var n = 0; n < 3; n++) {
      adapter.enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
    }
  }
}

/// Every request [rig] sent carried the clearance's opt-out and no HTTP cache
/// policy; each was AniList's POST, marked safe to send twice and asking for
/// JSON, or ani.zip's GET of a mapping; and nothing reached the HTTP cache.
void _expectEveryRequestOffTheClearanceAndTheDisk(_Rig rig) {
  for (final call in rig.adapter.calls) {
    final what = '${call.method} ${call.uri.path}';
    expect(call.extra, containsPair('clearance.enabled', false), reason: what);
    expect(call.extra, isNot(contains(SkyNetExtra.cache)), reason: what);
    switch (call.method) {
      case 'POST':
        expect(call.uri, Uri.parse(_graphQl), reason: what);
        expect(
          call.extra,
          containsPair(SkyNetExtra.idempotent, true),
          reason: what,
        );
        expect(
          call.headers[Headers.acceptHeader],
          Headers.jsonContentType,
          reason: what,
        );
      case 'GET':
        expect(
          call.uri.replace(queryParameters: const {}).toString(),
          '$_aniZip/mappings?',
          reason: what,
        );
        expect(call.uri.queryParametersAll.keys, ['anilist_id'], reason: what);
      default:
        fail('$what: neither a POST to AniList nor a GET of a mapping');
    }
  }
  for (final extra in rig.hook.extras) {
    expect(extra, containsPair('clearance.enabled', false));
  }
  expect(
    rig.store.writes,
    isEmpty,
    reason: "AniList's and ani.zip's answers are kept in memory alone",
  );
}

/// A title as a list gives one: [id] and a romaji title.
Map<String, Object?> _item(int id) => {
  'id': id,
  'title': {'romaji': 'Made-up $id'},
};

/// What the client reads of [_item].
AniListMedia _media(int id) => AniListMedia(id: id, titleRomaji: 'Made-up $id');

/// A page of [media] as AniList answers one.
Map<String, Object?> _page(List<Object?> media, {bool hasNextPage = false}) => {
  'data': {
    'Page': {
      'pageInfo': {'hasNextPage': hasNextPage},
      'media': media,
    },
  },
};

/// Title [id]'s details as AniList answers them.
Map<String, Object?> _details(int id) => {
  'data': {
    'Media': {
      ..._item(id),
      'description': 'A made-up <b>anime</b> &amp; more.',
      'episodes': 12,
    },
  },
};

/// What the client reads of [_details].
AniListDetails _detailsRead(int id) => AniListDetails(
  id: id,
  titleRomaji: 'Made-up $id',
  description: 'A made-up anime & more.',
  episodes: 12,
);

/// ani.zip's mapping of [id], every field set.
Map<String, Object?> _mapping(int id) => {
  'mappings': {
    'anilist_id': id,
    'themoviedb_id': 90000 + id,
    'imdb_id': 'tt91${'$id'.padLeft(5, '0')}',
  },
  'images': [
    {'coverType': 'Fanart', 'url': 'https://art.example/fanart/$id.jpg'},
    {'coverType': 'Clearlogo', 'url': 'https://art.example/logo/$id.png'},
  ],
};

/// What the client reads of [_mapping].
AniZipMapping _mappingRead(int id) => AniZipMapping(
  anilistId: id,
  tmdbId: 90000 + id,
  imdbId: 'tt91${'$id'.padLeft(5, '0')}',
  logoUrl: 'https://art.example/logo/$id.png',
  fanartUrl: 'https://art.example/fanart/$id.jpg',
);

/// An answer of [status] in AniList's error shape.
ScriptedAnswer _status(
  int status, {
  Map<String, List<String>> headers = const {},
}) => ScriptedAnswer.json(
  {
    'errors': [
      {'message': 'A made-up failure.', 'status': status},
    ],
    'data': null,
  },
  status: status,
  headers: headers,
);

/// What [call] came to under fake time, given time for a gap and for sky_net's
/// retries, under 2 s of back-off in all.
Object? _settled(FakeAsync async, Future<Object?> Function() call) =>
    settle(async, call, time: const Duration(seconds: 5));

/// A caller's cancel token that counts the reads of its `whenCancel`. Each
/// read hangs a listener on the token, which keeps what it reaches for as long
/// as the token lives (3A-2's re-review).
final class _CountingToken extends CancelToken {
  int whenCancelReads = 0;

  @override
  Future<DioException> get whenCancel {
    whenCancelReads++;
    return super.whenCancel;
  }
}

/// What a network that keeps nothing ([ForgetfulAdapter]) answers: AniList's
/// `Details` with a title, its other operations with an empty page, and
/// ani.zip with an empty mapping.
Object _forgotten(RequestOptions options) => switch (options.data) {
  {'query': final String query} when query.startsWith('query Details') =>
    _details(1),
  Map<String, Object?>() => _page(const []),
  _ => const <String, Object?>{},
};

/// The cancel token of each request [dio] lets in from a caller, noted at the
/// head of its chain, in order: the token the client gave dio for the call.
///
/// sky_net's own sends, which go through the chain again, are left out: a
/// retry, and the one call that coalesced GETs share, sent with a token of
/// coalescing's own.
List<CancelToken?> _tokensAtTheHead(Dio dio) {
  final tokens = <CancelToken?>[];
  dio.interceptors.insert(
    0,
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final extra = options.extra;
        if (extra[SkyNetExtra.internal] != true &&
            extra[SkyNetExtra.attempt] == null) {
          tokens.add(options.cancelToken);
        }
        handler.next(options);
      },
    ),
  );
  return tokens;
}

// The round trip's oracle: AniListStandIn's catalogue as its doc lays it out,
// counted from the day the clock is fixed at and the stand-in starts from.

/// A day in spring 2027. The suite was written in autumn 2026, so a client
/// that read the real date rather than `clock.now()` would ask another season
/// for a while at least.
final DateTime _standInDay = DateTime(2027, 5, 20, 10);

/// [_standInDay]'s quarter as a number rising by one a quarter: the year times
/// four and the season's place, winter 0 to fall 3.
final int _todayRank = _standInDay.year * 4 + (_standInDay.month - 1) ~/ 3;

/// The stand-in's title [id], each figure as its doc derives it from the id.
final class _Catalogued {
  _Catalogued(this.id);

  final int id;

  /// Ids 1 to 4 are today's quarter, 5 to 8 the one before, back seven
  /// quarters, and then round again.
  int get rank => _todayRank - (id - 1) ~/ 4 % 8;

  AniListSeason get season => AniListSeason.values[rank % 4];
  int get seasonYear => rank ~/ 4;
  int get score => 40 + id * 37 % 56;
  String get status =>
      const ['NOT_YET_RELEASED', 'RELEASING', 'FINISHED'][id % 3];
  String get format => const ['MOVIE', 'TV', 'ONA', 'OVA'][id % 4];
  List<String> get genres {
    const names = ['Action', 'Comedy', 'Drama', 'Fantasy', 'Romance'];
    return [names[id % 5], names[(id + 1) % 5]];
  }

  String? get english => id % 7 == 0 ? null : 'Stand-in Anime $id';
  int get _month => 1 + 3 * (rank % 4);
  int get _day => 1 + id % 28;

  /// Its start date as a number that sorts as the dates do.
  int get started => seasonYear * 10000 + _month * 100 + _day;

  AniListMedia media(String base) => AniListMedia(
    id: id,
    titleEnglish: english,
    titleRomaji: 'Sutandoin $id',
    titleNative: 'テスト作品$id',
    coverUrl: '${base}cover/$id.png',
    bannerUrl: '${base}banner/$id.jpg',
    format: format,
    status: status,
    season: season,
    seasonYear: seasonYear,
    startYear: seasonYear,
    averageScore: score,
    genres: genres,
  );

  AniListDetails details(String base) {
    final episodes = const {'TV': 12, 'ONA': 10, 'OVA': 6, 'MOVIE': 1}[format]!;
    return AniListDetails(
      id: id,
      titleEnglish: english,
      titleRomaji: 'Sutandoin $id',
      titleNative: 'テスト作品$id',
      coverUrl: '${base}cover/$id.png',
      bannerUrl: '${base}banner/$id.jpg',
      format: format,
      status: status,
      season: season,
      seasonYear: seasonYear,
      startYear: seasonYear,
      averageScore: score,
      genres: genres,
      description:
          '${english ?? 'Sutandoin $id'} is a made-up anime, served to tests '
          "& nothing else.\n\nIt's テスト作品$id in Japanese.",
      episodes: episodes,
      durationMinutes: const {
        'TV': 24,
        'ONA': 15,
        'OVA': 30,
        'MOVIE': 100,
      }[format],
      nextEpisode: switch (status) {
        'RELEASING' => episodes ~/ 2 + 1,
        'NOT_YET_RELEASED' => 1,
        _ => null,
      },
      startDate: DateTime.utc(seasonYear, _month, _day),
    );
  }

  AniZipMapping mapping(String base) => AniZipMapping(
    anilistId: id,
    tmdbId: id % 5 == 0 ? null : 5000 + id,
    imdbId: 'tt92${'$id'.padLeft(7, '0')}',
    logoUrl: '${base}clearlogo/$id.png',
    fanartUrl: '${base}fanart/$id.jpg',
  );
}

/// The ids on page [page] of the stand-in's 120 titles that [keep] keeps, in
/// the order [order] gives them, ties by id, 20 to a page; and whether a page
/// follows it.
(List<int>, bool) _expected(
  bool Function(_Catalogued title) keep,
  List<int> Function(_Catalogued title) order, {
  required int page,
}) {
  final titles =
      [
        for (var id = 1; id <= 120; id++)
          if (keep(_Catalogued(id))) _Catalogued(id),
      ]..sort((a, b) {
        final (first, second) = (order(a), order(b));
        for (var i = 0; i < first.length; i++) {
          final compared = first[i].compareTo(second[i]);
          if (compared != 0) return compared;
        }
        return a.id.compareTo(b.id);
      });
  final skipped = (page - 1) * 20;
  return (
    [for (final title in titles.skip(skipped).take(20)) title.id],
    skipped + 20 < titles.length,
  );
}

/// The sections the round trip asks, each with what the stand-in keeps for
/// its variables and the order its sort gives, by the stand-in's doc.
final List<
  (
    AniListSection,
    AniListFilters,
    int,
    bool Function(_Catalogued),
    List<int> Function(_Catalogued),
  )
>
_sectionCases = [
  // Trending: the newest quarter first, then the highest score.
  (
    AniListSection.trending,
    const AniListFilters(),
    1,
    (t) => true,
    (t) => [-t.rank, -t.score],
  ),
  (
    AniListSection.trending,
    const AniListFilters(),
    2,
    (t) => true,
    (t) => [-t.rank, -t.score],
  ),
  // Aired recently: finished or releasing, the latest start first.
  (
    AniListSection.airedRecently,
    const AniListFilters(),
    1,
    (t) => t.status != 'NOT_YET_RELEASED',
    (t) => [-t.started],
  ),
  // The season sections: today's quarter, and the one before, by score.
  (
    AniListSection.topSeason,
    const AniListFilters(),
    1,
    (t) => t.rank == _todayRank,
    (t) => [-t.score],
  ),
  (
    AniListSection.bestLastSeason,
    const AniListFilters(),
    1,
    (t) => t.rank == _todayRank - 1,
    (t) => [-t.score],
  ),
  // Movies, by score.
  (
    AniListSection.movies,
    const AniListFilters(),
    1,
    (t) => t.format == 'MOVIE',
    (t) => [-t.score],
  ),
  // Coming soon: not yet released, the oldest quarter first, then the score.
  (
    AniListSection.comingSoon,
    const AniListFilters(),
    1,
    (t) => t.status == 'NOT_YET_RELEASED',
    (t) => [t.rank, -t.score],
  ),
  // A genre and a score filter a section.
  (
    AniListSection.movies,
    const AniListFilters(genre: 'Drama', minScore: 70),
    1,
    (t) => t.format == 'MOVIE' && t.genres.contains('Drama') && t.score > 70,
    (t) => [-t.score],
  ),
  // A year keeps a season section's season, in that year.
  (
    AniListSection.topSeason,
    const AniListFilters(year: 2026),
    1,
    (t) => t.season == AniListSeason.spring && t.seasonYear == 2026,
    (t) => [-t.score],
  ),
];

void main() {
  setUp(() {
    holdToLoopback();
    _rigs.clear();
  });
  tearDown(() async {
    // A send nothing awaited reaches the adapter only after the case's last
    // await: let it, so the checks below see it.
    await pumpEventQueue();
    for (final rig in _rigs) {
      _expectEveryRequestOffTheClearanceAndTheDisk(rig);
    }
  });

  group('the requests', () {
    test('a section sends kAniListSectionQuery with aniListSectionVariables, '
        'as a POST that skips the clearance and may be retried', () {
      // Two days in two quarters: a client that read the real date, not
      // clock.now(), would ask another season on one of them at least.
      for (final day in [
        DateTime(2027, 5, 20, 10),
        DateTime(2027, 8, 20, 10),
      ]) {
        fakeAsync((async) {
          final rig = _Rig();
          const asks = <(AniListSection, AniListFilters, int)>[
            (AniListSection.trending, AniListFilters(), 1),
            (AniListSection.airedRecently, AniListFilters(genre: 'Action'), 2),
            (AniListSection.topSeason, AniListFilters(), 1),
            (AniListSection.bestLastSeason, AniListFilters(minScore: 70), 3),
            (AniListSection.movies, AniListFilters(year: 2024), 1),
            (
              AniListSection.comingSoon,
              AniListFilters(genre: 'Romance', year: 2028, minScore: 60),
              2,
            ),
          ];
          for (final (section, filters, page) in asks) {
            rig.answer(_page([_item(page)]));
            expect(
              _settled(
                async,
                () => rig.client.section(section, filters: filters, page: page),
              ),
              AniListPage(
                items: [_media(page)],
                page: page,
                hasNextPage: false,
              ),
            );
          }

          expect(rig.adapter.calls, hasLength(asks.length));
          for (final (n, (section, filters, page)) in asks.indexed) {
            final call = rig.adapter.calls[n];
            final what = '${section.name} on $day';
            expect(call.method, 'POST', reason: what);
            expect(call.uri, Uri.parse(_graphQl), reason: what);
            expect(
              call.headers[Headers.acceptHeader],
              'application/json',
              reason: what,
            );
            expect(call.data, {
              'query': kAniListSectionQuery,
              'variables': aniListSectionVariables(
                section,
                filters,
                page: page,
                now: day,
              ),
            }, reason: what);
            expect(
              (call.data as Map<String, Object?>)['variables'],
              isNot(containsValue(null)),
              reason: '$what: a variable not set is left out',
            );
            expect(
              call.extra,
              containsPair('clearance.enabled', false),
              reason: what,
            );
            expect(
              call.extra,
              containsPair(SkyNetExtra.idempotent, true),
              reason: what,
            );
          }

          // Safe to send twice: sky_net sends a POST that met a 500 again, and
          // the retry answers.
          rig.adapter
            ..enqueue(_status(500))
            ..enqueue(ScriptedAnswer.json(_page([_item(99)])));
          expect(
            _settled(
              async,
              () => rig.client.section(AniListSection.trending, page: 99),
            ),
            AniListPage(items: [_media(99)], page: 99, hasNextPage: false),
          );
          expect(rig.adapter.calls, hasLength(asks.length + 2));
          expect(rig.log.entries, isEmpty);
        }, initialTime: day);
      }
    });

    test('search sends kAniListSearchQuery with aniListSearchVariables; an '
        'empty query asks nothing', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer(_page([_item(11)], hasNextPage: true))
          ..answer(_page([_item(12)]));
        expect(
          _settled(async, () => rig.client.search('Sutandoin 11')),
          AniListPage(items: [_media(11)], page: 1, hasNextPage: true),
        );
        // A query goes trimmed, as TMDB's search sends one, and otherwise as it
        // is given, whatever its script.
        const query = '  進撃の巨人 & #1? 🎬 ';
        expect(
          _settled(async, () => rig.client.search(query, page: 4)),
          AniListPage(items: [_media(12)], page: 4, hasNextPage: false),
        );

        expect(rig.adapter.calls, hasLength(2));
        expect(rig.adapter.calls[0].data, {
          'query': kAniListSearchQuery,
          'variables': aniListSearchVariables('Sutandoin 11', page: 1),
        });
        expect(rig.adapter.calls[1].data, {
          'query': kAniListSearchQuery,
          'variables': aniListSearchVariables(query.trim(), page: 4),
        });
        // N4: the query goes as `search`, the name Search declares, or AniList
        // would answer every title.
        Object? variablesOf(int call) =>
            (rig.adapter.calls[call].data as Map<String, Object?>)['variables'];
        expect(variablesOf(0), containsPair('search', 'Sutandoin 11'));
        expect(variablesOf(1), containsPair('search', '進撃の巨人 & #1? 🎬'));

        // An empty query, or one of spaces alone, is an empty page of the page
        // asked, and asks nothing.
        for (final empty in ['', ' ', ' \t\n ']) {
          expect(
            _settled(async, () => rig.client.search(empty, page: 3)),
            const AniListPage(items: [], page: 3, hasNextPage: false),
            reason: '"$empty"',
          );
        }
        expect(rig.adapter.calls, hasLength(2));
        expect(rig.log.entries, isEmpty);
      });
    });

    test('a search query is trimmed before it is sent or kept: "naruto" and '
        '"naruto " make one request; its case is kept', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer(_page([_item(21)]))
          ..answer(_page([_item(22)]));
        final page = AniListPage(
          items: [_media(21)],
          page: 1,
          hasNextPage: false,
        );
        expect(_settled(async, () => rig.client.search('naruto')), page);
        // The same search, from the memo, its key the trimmed query's.
        expect(settle(async, () => rig.client.search('naruto ')), page);
        expect(settle(async, () => rig.client.search(' \tnaruto  ')), page);
        expect(rig.adapter.calls, hasLength(1));

        // Case is not folded: how AniList matches it is not recorded.
        expect(
          _settled(async, () => rig.client.search('Naruto')),
          AniListPage(items: [_media(22)], page: 1, hasNextPage: false),
        );
        expect(
          [
            for (final call in rig.adapter.calls)
              (call.data as Map<String, Object?>)['variables'],
          ],
          [
            aniListSearchVariables('naruto', page: 1),
            aniListSearchVariables('Naruto', page: 1),
          ],
        );
        expect(rig.client.cachedEntries, 2);
      });
    });

    test('details sends kAniListDetailsQuery with the id asked', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer(_details(4242))
          ..answer(_details(77));
        expect(
          _settled(async, () => rig.client.details(4242)),
          _detailsRead(4242),
        );
        expect(_settled(async, () => rig.client.details(77)), _detailsRead(77));
        expect(
          [for (final call in rig.adapter.calls) call.data],
          [
            {
              'query': kAniListDetailsQuery,
              'variables': {'id': 4242},
            },
            {
              'query': kAniListDetailsQuery,
              'variables': {'id': 77},
            },
          ],
        );
      });
    });

    test('an ani.zip request is a GET of /mappings with anilist_id, skipping '
        'the clearance', () {
      fakeAsync((async) {
        final rig = _Rig()..answer(_mapping(4242));
        expect(
          _settled(async, () => rig.client.mapping(4242)),
          _mappingRead(4242),
        );
        final call = rig.adapter.calls.single;
        expect(call.method, 'GET');
        expect(call.uri, Uri.parse('$_aniZip/mappings?anilist_id=4242'));
        expect(call.data, isNull);
        expect(call.extra, containsPair('clearance.enabled', false));
        expect(call.extra, isNot(contains(SkyNetExtra.cache)));
        expect(
          rig.hook.extras.single,
          containsPair('clearance.enabled', false),
        );
        expect(rig.store.writes, isEmpty);
        expect(rig.log.entries, isEmpty);
      });
    });

    test('over AniListStandIn: a section, a search, a details and a mapping '
        'read whole over a real socket', () async {
      final standIn = await AniListStandIn.start(now: _standInDay);
      addTearDown(standIn.close);
      final hook = RecordingClearanceHook();
      final store = RecordingHttpCacheStore();
      final log = RecordingLog();
      final dio = metadataDio(cache: store, hook: hook);
      addTearDown(() => dio.close(force: true));
      final client = AniListClient(
        dio: () => dio,
        endpoints: AniListEndpoints(
          graphQl: '${standIn.graphQl}',
          aniZip: '${standIn.aniZip}',
        ),
        log: log.call,
        minGap: Duration.zero,
        aniZipGap: Duration.zero,
      );
      final base = '${standIn.graphQl}';

      await withClock(Clock.fixed(_standInDay), () async {
        // Each section's titles and their order: a variable AniList and the
        // stand-in ignore, misspelt or undeclared, would change them.
        for (final (section, filters, page, keep, order) in _sectionCases) {
          final (ids, more) = _expected(keep, order, page: page);
          expect(ids, isNotEmpty);
          expect(
            await client.section(section, filters: filters, page: page),
            AniListPage(
              items: [for (final id in ids) _Catalogued(id).media(base)],
              page: page,
              hasNextPage: more,
            ),
            reason: '${section.name}, $filters, page $page',
          );
        }

        // N4: only the titles that hold the query, 11 and 110 to 119.
        expect(
          await client.search('Sutandoin 11'),
          AniListPage(
            items: [
              for (final id in [11, for (var id = 110; id <= 119; id++) id])
                _Catalogued(id).media(base),
            ],
            page: 1,
            hasNextPage: false,
          ),
        );

        // A title other than 1, which the stand-in gives for a missing id;
        // and one past the catalogue.
        expect(await client.details(42), _Catalogued(42).details(base));
        expect(await failureOf(client.details(121)), isA<AniListNotFound>());

        expect(await client.mapping(42), _Catalogued(42).mapping(base));
        expect(
          await client.mapping(40),
          _Catalogued(40).mapping(base),
          reason: 'every fifth title has no TMDB id',
        );
        expect(
          await client.mapping(121),
          const AniZipMapping(anilistId: 121),
          reason: "ani.zip's 404 is an empty mapping",
        );
      });

      // What reached the stand-in.
      final aniList = [
        for (final request in standIn.requests)
          if (request.path == '/') request,
      ];
      expect(aniList, hasLength(_sectionCases.length + 3));
      for (final request in aniList) {
        expect(request.method, 'POST');
        expect(request.headers['content-type'], startsWith('application/json'));
        expect(request.headers['accept'], 'application/json');
      }
      expect(
        [for (final request in aniList) request.status],
        [for (var n = 0; n < _sectionCases.length + 2; n++) 200, 404],
      );
      final asked = [
        for (final request in aniList.skip(_sectionCases.length))
          jsonDecode(request.body!),
      ];
      expect(asked, [
        {
          'query': kAniListSearchQuery,
          'variables': {'search': 'Sutandoin 11', 'page': 1, 'perPage': 20},
        },
        {
          'query': kAniListDetailsQuery,
          'variables': {'id': 42},
        },
        {
          'query': kAniListDetailsQuery,
          'variables': {'id': 121},
        },
      ]);
      final aniZip = [
        for (final request in standIn.requests)
          if (request.path == '/mappings') request,
      ];
      expect([for (final r in aniZip) r.method], ['GET', 'GET', 'GET']);
      expect(
        [for (final r in aniZip) r.query],
        [
          {'anilist_id': '42'},
          {'anilist_id': '40'},
          {'anilist_id': '121'},
        ],
      );
      expect([for (final r in aniZip) r.status], [200, 200, 404]);
      expect(standIn.requests, hasLength(aniList.length + aniZip.length));

      expect(hook.extras, hasLength(standIn.requests.length));
      for (final extra in hook.extras) {
        expect(extra, containsPair('clearance.enabled', false));
      }
      expect(store.writes, isEmpty);
      expect(log.lines, ['anilist: details failed (notFound)']);
    });
  });

  group('answers', () {
    test('a null Media or a 404 is notFound', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer({
            'data': {'Media': null},
          });
        rig.adapter.enqueue(
          ScriptedAnswer.json({
            'errors': [
              {'message': 'Not Found.', 'status': 404},
            ],
            'data': {'Media': null},
          }, status: 404),
        );
        expect(
          _settled(async, () => rig.client.details(4242)),
          isA<AniListNotFound>(),
        );
        expect(
          _settled(async, () => rig.client.details(4243)),
          isA<AniListNotFound>(),
        );
        expect(rig.adapter.calls, hasLength(2), reason: 'a 404 is not retried');
        expect(rig.log.lines, [
          'anilist: details failed (notFound)',
          'anilist: details failed (notFound)',
        ]);

        // A title not found is not kept: asked again, it is asked again.
        rig.answer(_details(4242));
        expect(
          _settled(async, () => rig.client.details(4242)),
          _detailsRead(4242),
        );
        expect(rig.adapter.calls, hasLength(3));
        expect(rig.client.cachedEntries, 1);
      });
    });

    test('a 404 from ani.zip is an empty mapping, kept: a second ask sends '
        'nothing', () {
      fakeAsync((async) {
        final rig = _Rig();
        rig.adapter.enqueue(
          ScriptedAnswer.json({'error': 'A made-up miss.'}, status: 404),
        );
        expect(
          _settled(async, () => rig.client.mapping(4242)),
          const AniZipMapping(anilistId: 4242),
        );
        expect(
          _settled(async, () => rig.client.mapping(4242)),
          const AniZipMapping(anilistId: 4242),
        );
        expect(rig.adapter.calls, hasLength(1));
        expect(rig.client.cachedEntries, 1);
        expect(rig.log.entries, isEmpty, reason: 'no mapping is no failure');
      });
    });

    test('an answer of the wrong shape is unreadable, logged with its parse '
        "error's type", () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer({
            'data': {
              'Page': {'media': 'none'},
            },
          })
          // GraphQL's errors with no data, though the status is 200.
          ..answer({
            'errors': [
              {'message': 'A made-up failure.', 'status': 400},
            ],
            'data': null,
          })
          ..answer({
            'data': {
              'Media': {
                'id': '4242',
                'title': {'romaji': 'Made-up'},
              },
            },
          })
          ..answer(['no', 'object']);
        expect(
          _settled(async, () => rig.client.section(AniListSection.trending)),
          isA<AniListUnreadable>(),
        );
        expect(
          _settled(async, () => rig.client.search('Sutandoin')),
          isA<AniListUnreadable>(),
        );
        expect(
          _settled(async, () => rig.client.details(4242)),
          isA<AniListUnreadable>(),
        );
        expect(
          _settled(async, () => rig.client.mapping(4242)),
          isA<AniListUnreadable>(),
        );
        // A page of HTML, as a proxy might give.
        rig.adapter.enqueue(
          ScriptedAnswer.bytes(
            '<html><body>A made-up page.</body></html>'.codeUnits,
            headers: {
              'content-type': ['text/html'],
            },
          ),
        );
        expect(
          _settled(
            async,
            () => rig.client.section(AniListSection.movies, page: 2),
          ),
          isA<AniListUnreadable>(),
        );
        expect(rig.log.entries, const [
          (
            LogLevel.warning,
            'anilist: section failed (unreadable: FormatException)',
          ),
          (
            LogLevel.warning,
            'anilist: search failed (unreadable: FormatException)',
          ),
          (
            LogLevel.warning,
            'anilist: details failed (unreadable: FormatException)',
          ),
          (
            LogLevel.warning,
            'ani.zip: mapping failed (unreadable: FormatException)',
          ),
          (
            LogLevel.warning,
            'anilist: section failed (unreadable: FormatException)',
          ),
        ]);
        expect(rig.client.cachedEntries, 0, reason: 'none is kept');

        // GraphQL's errors beside the data: the data is read.
        rig.answer({
          'errors': [
            {'message': 'A made-up warning.'},
          ],
          ..._page([_item(7)], hasNextPage: true),
        });
        expect(
          _settled(
            async,
            () => rig.client.section(AniListSection.trending, page: 2),
          ),
          AniListPage(items: [_media(7)], page: 2, hasNextPage: true),
        );

        // A query AniList refuses, a 400, is unreadable with no parse error.
        rig.adapter.enqueue(_status(400));
        expect(
          _settled(async, () => rig.client.search('Sutandoin', page: 2)),
          isA<AniListUnreadable>(),
        );
        expect(rig.log.lines.last, 'anilist: search failed (unreadable)');
        expect(rig.log.lines, hasLength(6));
      });
    });
  });

  group('failures', () {
    test('a 401 is refused, a 404 notFound, a 500 three times offline, a '
        'connection error offline', () {
      fakeAsync((async) {
        final rig = _Rig();
        rig.adapter.enqueue(_status(401));
        expect(
          _settled(async, () => rig.client.section(AniListSection.trending)),
          isA<AniListRefused>(),
        );
        rig.adapter.enqueue(_status(404));
        expect(
          _settled(async, () => rig.client.search('Sutandoin')),
          isA<AniListNotFound>(),
        );
        for (var n = 0; n < 3; n++) {
          rig.adapter.enqueue(_status(500));
        }
        expect(
          _settled(async, () => rig.client.details(4242)),
          isA<AniListOffline>(),
        );
        rig.offline();
        expect(
          _settled(async, () => rig.client.mapping(4242)),
          isA<AniListOffline>(),
        );
        // A refused certificate is no answer either, and is not retried.
        rig.adapter.enqueue(
          ScriptedAnswer.error(DioExceptionType.badCertificate),
        );
        expect(
          _settled(async, () => rig.client.details(4243)),
          isA<AniListOffline>(),
        );

        // The 401 and the 404 once; the 500 sent with sky_net's two retries,
        // a POST marked safe to send twice; the mapping's connection too.
        expect(
          [for (final call in rig.adapter.calls) call.method],
          ['POST', 'POST', 'POST', 'POST', 'POST', 'GET', 'GET', 'GET', 'POST'],
        );
        expect(rig.log.lines, [
          'anilist: section failed (refused)',
          'anilist: search failed (notFound)',
          'anilist: details failed (offline)',
          'ani.zip: mapping failed (offline)',
          'anilist: details failed (offline)',
        ]);
        expect(rig.client.cachedEntries, 0);
      });
    });

    // TMDB's 403 that is no bot check reads offline in TMDB's client alone
    // (plan 3F, Rulings 3F-7 and 3F-35): the shared triage's row 4 still
    // reads AniList's and ani.zip's as refused.
    test("AniList's 403 that is no bot check still maps by the shared row", () {
      fakeAsync((async) {
        final rig = _Rig();
        rig.adapter.enqueue(_status(403));
        expect(
          _settled(async, () => rig.client.section(AniListSection.trending)),
          isA<AniListRefused>(),
        );
        rig.adapter.enqueue(_status(403));
        expect(
          _settled(async, () => rig.client.mapping(4242)),
          isA<AniListRefused>(),
        );

        expect(rig.adapter.calls, hasLength(2), reason: 'neither is retried');
        expect(rig.log.lines, [
          'anilist: section failed (refused)',
          'ani.zip: mapping failed (refused)',
        ]);
      });
    });

    test('a 429 of 30 s is rateLimited and holds the gate', () {
      fakeAsync((async) {
        final rig = _Rig();
        rig.adapter.enqueue(
          _status(
            429,
            headers: {
              'retry-after': ['30'],
            },
          ),
        );
        // No time passes: sky_net waits no 30 s, and the failure comes at once.
        expect(
          settle(async, () => rig.client.section(AniListSection.trending)),
          isA<AniListRateLimited>().having(
            (failure) => failure.retryAfter,
            'retryAfter',
            const Duration(seconds: 30),
          ),
        );
        expect(rig.adapter.calls, hasLength(1));

        // 5 s on, AniList's queue is held 25 s more: past its 10 s, so the
        // next request fails at once with the time left, sending nothing.
        async.elapse(const Duration(seconds: 5));
        expect(
          settle(async, () => rig.client.search('Sutandoin')),
          isA<AniListRateLimited>().having(
            (failure) => failure.retryAfter,
            'retryAfter',
            const Duration(seconds: 25),
          ),
        );
        expect(rig.adapter.calls, hasLength(1));

        // ani.zip's queue is its own.
        rig.answer(_mapping(7));
        expect(settle(async, () => rig.client.mapping(7)), _mappingRead(7));
        expect(rig.adapter.calls, hasLength(2));

        // Once the 30 s are up, AniList is asked again.
        async.elapse(const Duration(seconds: 25));
        rig.answer(_page([_item(1)]));
        expect(
          settle(async, () => rig.client.search('Sutandoin')),
          AniListPage(items: [_media(1)], page: 1, hasNextPage: false),
        );
        expect(rig.adapter.calls, hasLength(3));
        expect(rig.log.lines, [
          'anilist: section failed (rateLimited)',
          'anilist: search failed (rateLimited)',
        ]);

        // And ani.zip's 429 holds ani.zip's queue alone.
        rig.adapter.enqueue(
          _status(
            429,
            headers: {
              'retry-after': ['30'],
            },
          ),
        );
        expect(
          settle(async, () => rig.client.mapping(8)),
          isA<AniListRateLimited>(),
        );
        expect(
          settle(async, () => rig.client.mapping(9)),
          isA<AniListRateLimited>(),
        );
        rig.answer(_details(4242));
        expect(
          _settled(async, () => rig.client.details(4242)),
          _detailsRead(4242),
        );
        expect(rig.adapter.calls, hasLength(5));
        expect(rig.log.lines.skip(2), [
          'ani.zip: mapping failed (rateLimited)',
          'ani.zip: mapping failed (rateLimited)',
        ]);
      });
    });

    test("each failure is logged once, by its kind: 'anilist: section failed "
        "(offline)', 'ani.zip: mapping failed (offline)'", () {
      fakeAsync((async) {
        final rig = _Rig();
        rig.offline();
        expect(
          _settled(
            async,
            () => rig.client.section(
              AniListSection.topSeason,
              filters: const AniListFilters(genre: 'Made-up-genre', year: 1999),
              page: 7,
            ),
          ),
          isA<AniListOffline>(),
        );
        rig.offline();
        expect(
          _settled(async, () => rig.client.search('made-up-query-7781')),
          isA<AniListOffline>(),
        );
        rig.offline();
        expect(
          _settled(async, () => rig.client.details(424242)),
          isA<AniListOffline>(),
        );
        rig.offline();
        expect(
          _settled(async, () => rig.client.mapping(434343)),
          isA<AniListOffline>(),
        );

        expect(rig.log.entries, const [
          (LogLevel.warning, 'anilist: section failed (offline)'),
          (LogLevel.warning, 'anilist: search failed (offline)'),
          (LogLevel.warning, 'anilist: details failed (offline)'),
          (LogLevel.warning, 'ani.zip: mapping failed (offline)'),
        ]);
        for (final line in rig.log.lines) {
          for (final absent in [
            'made-up',
            'Made-up',
            'anilist.co',
            'api.ani.zip',
            'mappings',
            'http',
            'Section',
            'query',
          ]) {
            expect(line, isNot(contains(absent)));
          }
          expect(line, isNot(contains(RegExp(r'\d'))), reason: 'no id');
        }
      });
    });

    test('a cancel is MetadataCancelled, and logs nothing', () async {
      final rig = _Rig();
      rig.adapter
        ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()))
        ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));

      // Cancelled while it is sent: AniList's, then ani.zip's.
      final section = CancelToken();
      final sectionCancelled = failureOf(
        rig.client.section(AniListSection.trending, cancelToken: section),
      );
      await pumpEventQueue();
      expect(rig.adapter.calls, hasLength(1));
      section.cancel();
      expect(await sectionCancelled, isA<MetadataCancelled>());
      final mapping = CancelToken();
      final mappingCancelled = failureOf(
        rig.client.mapping(4242, cancelToken: mapping),
      );
      await pumpEventQueue();
      expect(rig.adapter.calls, hasLength(2));
      mapping.cancel();
      expect(await mappingCancelled, isA<MetadataCancelled>());
      expect(rig.adapter.cancels, 2);

      // A token cancelled before the call sends nothing. It is honoured at
      // once, so nothing is hung on it.
      final before = _CountingToken()..cancel();
      for (final call in <Future<Object?> Function()>[
        () => rig.client.section(AniListSection.movies, cancelToken: before),
        () => rig.client.search('Sutandoin', cancelToken: before),
        () => rig.client.details(4242, cancelToken: before),
        () => rig.client.mapping(4243, cancelToken: before),
      ]) {
        expect(await failureOf(call()), isA<MetadataCancelled>());
      }
      expect(rig.adapter.calls, hasLength(2));
      expect(rig.log.entries, isEmpty);

      // Nor is a call whose answer is kept answered: the token is read before
      // the memo, as the queue reads it at a turn.
      final kept = _Rig(zeroGaps: true)
        ..answer(_page([_item(1)]))
        ..answer(_mapping(7));
      await kept.client.section(AniListSection.trending);
      await kept.client.mapping(7);
      expect(kept.client.cachedEntries, 2);
      expect(
        await failureOf(
          kept.client.section(AniListSection.trending, cancelToken: before),
        ),
        isA<MetadataCancelled>(),
      );
      expect(
        await failureOf(kept.client.mapping(7, cancelToken: before)),
        isA<MetadataCancelled>(),
      );
      expect(kept.adapter.calls, hasLength(2));
      expect(kept.log.entries, isEmpty);
      expect(before.whenCancelReads, 0);
    });

    test("a failure's text holds no address, and no DioException leaves the "
        'client', () {
      fakeAsync((async) {
        final rig = _Rig();
        final failures = <Object?>[];
        final stacks = <StackTrace>[];
        void collect(Future<Object?> Function() call) => failures.add(
          settle(
            async,
            () => call().catchError((Object error, StackTrace stack) {
              stacks.add(stack);
              throw error;
            }),
            time: const Duration(seconds: 5),
          ),
        );

        rig.adapter
          ..enqueue(_status(401))
          ..enqueue(_status(404))
          ..enqueue(
            _status(
              429,
              headers: {
                'retry-after': ['60'],
              },
            ),
          );
        for (var n = 0; n < 3; n++) {
          rig.adapter.enqueue(_status(503));
        }
        rig.offline();
        rig.answer({'data': 'none'});
        collect(() => rig.client.section(AniListSection.trending));
        collect(() => rig.client.details(4242));
        collect(() => rig.client.search('Sutandoin'));
        async.elapse(const Duration(seconds: 61));
        collect(() => rig.client.section(AniListSection.movies));
        collect(() => rig.client.mapping(4242));
        collect(() => rig.client.search('Sutandoin', page: 2));
        final cancelled = CancelToken()..cancel();
        collect(() => rig.client.details(1, cancelToken: cancelled));

        expect(failures, [
          isA<AniListRefused>(),
          isA<AniListNotFound>(),
          isA<AniListRateLimited>(),
          isA<AniListOffline>(),
          isA<AniListOffline>(),
          isA<AniListUnreadable>(),
          isA<MetadataCancelled>(),
        ]);
        expect(
          [for (final failure in failures) '$failure'],
          [
            'AniListFailure(refused)',
            'AniListFailure(notFound)',
            'AniListFailure(rateLimited)',
            'AniListFailure(offline)',
            'AniListFailure(offline)',
            'AniListFailure(unreadable)',
            'MetadataCancelled',
          ],
        );
        expect(
          [for (final f in failures.whereType<AniListFailure>()) f.kind],
          [
            'refused',
            'notFound',
            'rateLimited',
            'offline',
            'offline',
            'unreadable',
          ],
        );
        expect(stacks, hasLength(failures.length));
        for (final text in [
          for (final failure in failures) '$failure',
          for (final stack in stacks) '$stack',
        ]) {
          for (final absent in [
            'anilist.co',
            'api.ani.zip',
            'mappings?',
            'https://',
            'Sutandoin',
          ]) {
            expect(text, isNot(contains(absent)));
          }
        }
        expect(failures, everyElement(isNot(isA<DioException>())));
      });
    });
  });

  group("each call's cancel token", () {
    test("a call makes a cancel token of its own, linked to the caller's, and "
        'drops it when it ends: after many calls with one token, the gates '
        "hold no listener and the caller's token reaches nothing of them", () async {
      final rig = _Rig(zeroGaps: true);
      final tokens = _tokensAtTheHead(rig.dio);
      final caller = _CountingToken();
      const rounds = 500;
      for (var n = 1; n <= rounds; n++) {
        rig.answer(_page([_item(n)]));
        await rig.client.section(
          AniListSection.trending,
          page: n,
          cancelToken: caller,
        );
        rig.answer(_page([_item(n)]));
        await rig.client.search('Sutandoin', page: n, cancelToken: caller);
        rig.answer(_details(n));
        await rig.client.details(n, cancelToken: caller);
        rig.answer(_mapping(n));
        await rig.client.mapping(n, cancelToken: caller);
      }
      const calls = rounds * 4;
      expect(rig.adapter.calls, hasLength(calls));

      // dio and the gates never had the caller's token: each request came with
      // a token of its own.
      expect(tokens, hasLength(calls));
      expect(tokens, everyElement(isNotNull));
      expect(tokens.where((token) => identical(token, caller)), isEmpty);
      expect(Set<CancelToken?>.identity()..addAll(tokens), hasLength(calls));
      expect(caller.requestOptions, isNull);
      // The caller's token holds one listener a call at most: the link to the
      // call's own token. A gate's wait, dio's request or coalescing's waiter
      // listening on it would be one more.
      expect(caller.whenCancelReads, lessThanOrEqualTo(calls));
      final gates = rig.client.debugGates;
      expect(gates.aniList.debugWakeListeners, 0);
      expect(gates.aniZip.debugWakeListeners, 0);

      // Once a call has ended, the caller's cancel reaches nothing of it.
      caller.cancel();
      await pumpEventQueue();
      expect(tokens.where((token) => token!.isCancelled), isEmpty);
    });

    test("nothing of a call stays reachable from the caller's token: after "
        '1,000 calls with one token and up to 16 collections, none of the '
        "calls' own tokens is alive", () async {
      // A network that keeps nothing, and weak references to the tokens the
      // calls gave dio, so that only the client can keep them reachable.
      final dio = metadataDio(adapter: ForgetfulAdapter(_forgotten));
      final own = <WeakReference<CancelToken>>[];
      dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final extra = options.extra;
            if (extra[SkyNetExtra.internal] != true &&
                extra[SkyNetExtra.attempt] == null) {
              own.add(WeakReference(options.cancelToken!));
            }
            handler.next(options);
          },
        ),
      );
      final client = AniListClient(
        dio: () => dio,
        minGap: Duration.zero,
        aniZipGap: Duration.zero,
      );
      final caller = CancelToken();
      for (var n = 1; n <= 250; n++) {
        await client.section(
          AniListSection.trending,
          page: n,
          cancelToken: caller,
        );
        await client.search('Sutandoin', page: n, cancelToken: caller);
        await client.details(n, cancelToken: caller);
        await client.mapping(n, cancelToken: caller);
      }
      expect(own, hasLength(1000));
      // The memos let go of what they keep, which holds no request anyway.
      client.onMemoryPressure(MemoryPressureLevel.critical);
      await collectGarbage(own);

      expect([
        for (final token in own)
          if (token.target != null) token,
      ], isEmpty);
      // The caller's token lived through the collections, its listeners with
      // it: they reach nothing of the calls.
      expect(caller.isCancelled, isFalse);
    });

    test("the caller's cancel reaches the call's own token while it waits in "
        'line or is sent', () async {
      final rig = _Rig();
      final first = Completer<ScriptedAnswer>();
      rig.adapter
        ..enqueue(ScriptedAnswer.hold(first))
        ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
      final tokens = _tokensAtTheHead(rig.dio);

      // In line: the second waits behind the first, and its cancel ends it
      // there, sending nothing.
      final inLine = CancelToken();
      final sent = rig.client.section(AniListSection.trending);
      final waiting = failureOf(
        rig.client.section(AniListSection.movies, cancelToken: inLine),
      );
      await pumpEventQueue();
      expect(rig.adapter.calls, hasLength(1));
      inLine.cancel();
      expect(await waiting, isA<MetadataCancelled>());
      first.complete(ScriptedAnswer.json(_page([_item(1)])));
      expect(
        await sent,
        AniListPage(items: [_media(1)], page: 1, hasNextPage: false),
      );

      // Sent: the cancel reaches the request through the call's own token.
      final inFlight = CancelToken();
      final cancelled = failureOf(
        rig.client.mapping(4242, cancelToken: inFlight),
      );
      await pumpEventQueue();
      expect(rig.adapter.calls, hasLength(2));
      final own = tokens.last!;
      expect(identical(own, inFlight), isFalse);
      expect(own.isCancelled, isFalse);
      inFlight.cancel();
      expect(await cancelled, isA<MetadataCancelled>());
      expect(own.isCancelled, isTrue);
      expect(rig.adapter.cancels, 1);
      expect(rig.log.entries, isEmpty);
    });
  });

  group('the memos', () {
    test('answers are kept 15 minutes: a second ask is not sent, and after 15 '
        'minutes it is', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer(_page([_item(1)]))
          ..answer(_page([_item(2)]))
          ..answer(_details(42));
        // Answered and kept at 0, 5 s and 10 s; each settle gives 5 s.
        final first = _settled(
          async,
          () => rig.client.section(AniListSection.trending),
        );
        _settled(async, () => rig.client.search('Sutandoin'));
        _settled(async, () => rig.client.details(42));
        expect(rig.adapter.calls, hasLength(3));

        // At 15 s, on to a second inside 15 minutes of the first answer: each
        // is kept.
        async.elapse(const Duration(minutes: 15) - const Duration(seconds: 16));
        expect(
          settle(async, () => rig.client.section(AniListSection.trending)),
          first,
        );
        expect(
          settle(async, () => rig.client.search('Sutandoin')),
          AniListPage(items: [_media(2)], page: 1, hasNextPage: false),
        );
        expect(settle(async, () => rig.client.details(42)), _detailsRead(42));
        expect(rig.adapter.calls, hasLength(3));

        // 15 minutes after the first answer, it is asked again.
        async.elapse(const Duration(seconds: 1));
        rig.answer(_page([_item(3)]));
        expect(
          _settled(async, () => rig.client.section(AniListSection.trending)),
          AniListPage(items: [_media(3)], page: 1, hasNextPage: false),
        );
        expect(rig.adapter.calls, hasLength(4));
        // Another page, or the same page with other filters, is another
        // answer.
        rig
          ..answer(_page([_item(4)]))
          ..answer(_page([_item(5)]));
        _settled(
          async,
          () => rig.client.section(AniListSection.trending, page: 2),
        );
        _settled(
          async,
          () => rig.client.section(
            AniListSection.trending,
            filters: const AniListFilters(genre: 'Drama'),
          ),
        );
        expect(rig.adapter.calls, hasLength(6));
      });
    });

    test("the answers' entry bound binds: 40 pages of one short media each "
        'leave cachedEntries == 32', () async {
      final rig = _Rig(zeroGaps: true);
      for (var page = 1; page <= 40; page++) {
        rig.answer(_page([_item(page)]));
        await rig.client.search('Sutandoin', page: page);
      }
      expect(rig.client.cachedEntries, 32);
      expect(rig.client.cachedBytes, lessThanOrEqualTo(393216));

      // The newest are kept and the oldest gone.
      await rig.client.search('Sutandoin', page: 40);
      await rig.client.search('Sutandoin', page: 9);
      expect(rig.adapter.calls, hasLength(40));
      rig.answer(_page([_item(8)]));
      await rig.client.search('Sutandoin', page: 8);
      expect(rig.adapter.calls, hasLength(41));
    });

    test("the answers' byte bound binds: 40 pages of 20 media with "
        '90-character titles leave cachedBytes <= 393216 and cachedEntries < '
        '32', () async {
      final rig = _Rig(zeroGaps: true);
      AniListPage? last;
      for (var page = 1; page <= 40; page++) {
        rig.answer(
          _page([
            for (var n = 0; n < 20; n++)
              {
                'id': page * 100 + n,
                'title': {
                  for (final language in ['english', 'romaji', 'native'])
                    language: '$language ${page * 100 + n} '.padRight(90, '~'),
                },
              },
          ]),
        );
        last = await rig.client.section(AniListSection.trending, page: page);
      }
      // The case's premise: 32 such pages weigh more than 384 KiB.
      expect(32 * last!.weight, greaterThan(393216));

      final kept = rig.client.cachedEntries;
      final bytes = rig.client.cachedBytes;
      expect(bytes, lessThanOrEqualTo(393216));
      expect(kept, lessThan(32));
      // As many as fit: one more would not.
      expect(bytes + bytes ~/ kept, greaterThan(393216));
    });

    test("the mappings' entry bound binds: 140 empty mappings leave "
        'cachedEntries == 128', () async {
      final rig = _Rig(zeroGaps: true);
      for (var id = 1; id <= 140; id++) {
        rig.answer(<String, Object?>{});
        expect(await rig.client.mapping(id), AniZipMapping(anilistId: id));
      }
      expect(rig.client.cachedEntries, 128);
      expect(rig.client.cachedBytes, lessThanOrEqualTo(65536));

      // The newest are kept and the oldest gone.
      await rig.client.mapping(140);
      await rig.client.mapping(13);
      expect(rig.adapter.calls, hasLength(140));
      rig.answer(<String, Object?>{});
      await rig.client.mapping(12);
      expect(rig.adapter.calls, hasLength(141));
    });

    test(
      "the mappings' byte bound binds: 140 mappings with 300-character art "
      'addresses leave cachedBytes <= 65536 and cachedEntries < 128',
      () async {
        final rig = _Rig(zeroGaps: true);
        AniZipMapping? last;
        for (var id = 1; id <= 140; id++) {
          rig.answer({
            'mappings': {'anilist_id': id},
            'images': [
              {
                'coverType': 'Clearlogo',
                'url': 'https://art.example/logo/$id/'.padRight(300, 'l'),
              },
              {
                'coverType': 'Fanart',
                'url': 'https://art.example/fanart/$id/'.padRight(300, 'f'),
              },
            ],
          });
          last = await rig.client.mapping(id);
        }
        expect(last!.logoUrl, hasLength(300));
        expect(last.fanartUrl, hasLength(300));
        // The case's premise: 128 such mappings weigh more than 64 KiB.
        expect(128 * last.weight, greaterThan(65536));

        final kept = rig.client.cachedEntries;
        final bytes = rig.client.cachedBytes;
        expect(bytes, lessThanOrEqualTo(65536));
        expect(kept, lessThan(128));
        // As many as fit: one more would not.
        expect(bytes + bytes ~/ kept, greaterThan(65536));
      },
    );

    test('a mapping is kept 24 hours: asked again after a day, it is sent', () {
      fakeAsync((async) {
        final rig = _Rig()..answer(_mapping(7));
        expect(_settled(async, () => rig.client.mapping(7)), _mappingRead(7));

        async.elapse(const Duration(hours: 24) - const Duration(seconds: 6));
        expect(settle(async, () => rig.client.mapping(7)), _mappingRead(7));
        expect(rig.adapter.calls, hasLength(1));

        async.elapse(const Duration(seconds: 1));
        rig.answer(<String, Object?>{});
        expect(
          _settled(async, () => rig.client.mapping(7)),
          const AniZipMapping(anilistId: 7),
        );
        expect(rig.adapter.calls, hasLength(2));
      });
    });

    test('critical memory pressure empties both memos; background keeps '
        'them', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer(_page([_item(1)]))
          ..answer(_mapping(7));
        final page =
            _settled(async, () => rig.client.section(AniListSection.trending))!
                as AniListPage;
        final mapping =
            _settled(async, () => rig.client.mapping(7))! as AniZipMapping;
        expect(rig.client.cachedEntries, 2);
        // What the two entries weigh, each its value's weight and its key's:
        // the operation and the variables as JSON, their names sorted; and
        // the AniList id (Ruling 3A-11).
        final bytes = rig.client.cachedBytes;
        expect(
          bytes,
          stringWeight(
                'Section\n{"page":1,"perPage":20,"sort":["TRENDING_DESC"]}',
              ) +
              page.weight +
              stringWeight('7') +
              mapping.weight,
        );

        rig.client.onMemoryPressure(MemoryPressureLevel.background);
        expect(rig.client.cachedEntries, 2);
        expect(rig.client.cachedBytes, bytes);
        settle(async, () => rig.client.section(AniListSection.trending));
        settle(async, () => rig.client.mapping(7));
        expect(rig.adapter.calls, hasLength(2));

        rig.client.onMemoryPressure(MemoryPressureLevel.critical);
        expect(rig.client.cachedEntries, 0);
        expect(rig.client.cachedBytes, 0);
        rig
          ..answer(_page([_item(1)]))
          ..answer(_mapping(7));
        _settled(async, () => rig.client.section(AniListSection.trending));
        _settled(async, () => rig.client.mapping(7));
        expect(rig.adapter.calls, hasLength(4));
      });
    });
  });
}
