// TMDB's details, seasons and `/find` (plan 3A, Rulings 3A-14, 3A-17, 3A-18;
// I2, I3, M12): against TMDB's stand-in on the loopback, through the app's
// HTTP client (`metadataDio`) with sky_net's own adapter, and over a scripted
// adapter for the answers the stand-in does not give.
//
// After every case, each request is checked: a scripted one carried the key as
// its `api_key`, once, the clearance's opt-out and the client's own cache key,
// `tmdbCacheKey` of its address; one to the stand-in carried the key, and the
// opt-out and an own key with no `api_key` at the clearance (3A-1's review).
import 'dart:convert' show utf8;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        TmdbCacheTimes,
        TmdbClient,
        TmdbEndpoints,
        TmdbEpisode,
        TmdbList,
        TmdbNoKey,
        TmdbNotFound,
        TmdbRef,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails,
        TmdbUnreadable,
        tmdbCacheKey;
import 'package:sky_net/sky_net.dart' show HttpCachePolicy, SkyNetExtra;
import 'package:sky_test/sky_test.dart'
    show ScriptedAdapter, ScriptedAnswer, StandInRequest, TmdbStandIn;

import '../support/metadata_rig.dart';

/// A made-up key. No real key reaches a test.
const String _key = 'made-up-3a5-key-0219';

/// TMDB's own art root, the scripted rig's: its client keeps the endpoints'
/// defaults, and the adapter answers every request.
const String _images = 'https://image.tmdb.org/t/p';

/// Every rig the running case made, checked after it.
final List<_ScriptedRig> _scriptedRigs = [];
final List<_StandInRig> _standInRigs = [];

/// A client over the app's HTTP client whose network is a scripted adapter,
/// with a recording store, a recording clearance hook and a log that keeps its
/// lines. [key] is read at each call.
final class _ScriptedRig {
  _ScriptedRig({this.key = _key}) {
    _scriptedRigs.add(this);
  }

  final String key;
  final ScriptedAdapter adapter = ScriptedAdapter();
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(cache: store, adapter: adapter, hook: hook);
  late final TmdbClient client = TmdbClient(
    dio: () => dio,
    apiKey: () => key,
    log: log.call,
  );

  /// Queues [body] as a 200.
  void answer(Object body) => adapter.enqueue(ScriptedAnswer.json(body));
}

/// TMDB's stand-in on the loopback, started with [_key], and a client over the
/// app's HTTP client with sky_net's own adapter, a recording store, a
/// recording clearance hook and a log that keeps its lines. The client's
/// endpoints are the stand-in's.
final class _StandInRig {
  // The roots are read while the stand-in listens: the checks after a case
  // run once it has closed, when it has no address.
  _StandInRig._(this.standIn, this.cacheTimes)
    : api = '${standIn.api}',
      images = '${standIn.images}';

  /// Starts a rig, closed when the case ends: the client first, then the
  /// stand-in. Its client stores each call for [cacheTimes]' age.
  static Future<_StandInRig> start({
    TmdbCacheTimes cacheTimes = const TmdbCacheTimes(),
  }) async {
    final standIn = await TmdbStandIn.start(key: _key);
    addTearDown(standIn.close);
    final rig = _StandInRig._(standIn, cacheTimes);
    // Registered second, so it runs first: the client closes before its
    // server.
    addTearDown(() => rig.dio.close(force: true));
    _standInRigs.add(rig);
    return rig;
  }

  final TmdbStandIn standIn;

  /// The ages the client stores its calls for.
  final TmdbCacheTimes cacheTimes;
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(cache: store, hook: hook);
  late final TmdbClient client = TmdbClient(
    dio: () => dio,
    apiKey: () => _key,
    endpoints: TmdbEndpoints(api: api, images: images),
    cacheTimes: cacheTimes,
    log: log.call,
  );

  /// The stand-in's API root, as the client's endpoints hold it.
  final String api;

  /// The stand-in's art root, as the client's endpoints hold it.
  final String images;

  /// Each request the stand-in's routes answered, in order.
  List<StandInRequest> get requests => standIn.requests;
}

/// Every request [rig] sent carried the key as `api_key` once, the clearance's
/// opt-out, and the client's own cache key: `tmdbCacheKey` of its address,
/// with no `api_key`.
void _expectScriptedRequestsKeyed(_ScriptedRig rig) {
  for (final call in rig.adapter.calls) {
    final what = '${call.method} ${call.uri.path}';
    expect(call.uri.queryParametersAll['api_key'], [rig.key], reason: what);
    expect(call.extra, containsPair('clearance.enabled', false), reason: what);
    final own = call.extra[SkyNetExtra.cacheKey];
    expect(own, tmdbCacheKey(call.uri), reason: what);
    own as String;
    expect(own, startsWith('GET '), reason: what);
    expect(own, isNot(contains('api_key')), reason: what);
    expect(own, isNot(contains(rig.key)), reason: what);
  }
}

/// Every request [rig]'s stand-in answered carried the key as `api_key`, and
/// every request that reached the clearance, one only the server underneath
/// answered among them, carried the opt-out and an own key on the stand-in's
/// API, with no `api_key`.
void _expectStandInRequestsKeyed(_StandInRig rig) {
  for (final request in rig.requests) {
    expect(request.query['api_key'], _key, reason: '$request');
  }
  expect(rig.hook.extras.length, greaterThanOrEqualTo(rig.requests.length));
  for (final extra in rig.hook.extras) {
    expect(extra, containsPair('clearance.enabled', false));
    final own = extra[SkyNetExtra.cacheKey];
    expect(own, isA<String>());
    own as String;
    expect(own, startsWith('GET ${rig.api}/'));
    expect(own, isNot(contains('api_key')));
    expect(own, isNot(contains(_key)));
  }
}

/// The age [store] gave the row under [key]: from when it was stored to when
/// it expires.
Future<Duration> _ageOf(RecordingHttpCacheStore store, String key) async {
  final row = await store.read(key);
  if (row == null) fail('no row under $key');
  return row.expiresAt.difference(row.storedAt);
}

/// The policy the request at [n] in [rig]'s hook carried.
HttpCachePolicy? _policyAt(_StandInRig rig, int n) =>
    rig.hook.extras[n][SkyNetExtra.cache] as HttpCachePolicy?;

/// `/find`'s answer, with [movies], [series] and [episodes] as its three lists
/// the client reads.
Map<String, Object?> _found({
  List<Object?> movies = const [],
  List<Object?> series = const [],
  List<Object?> episodes = const [],
}) => {
  'movie_results': movies,
  'person_results': const <Object?>[],
  'tv_results': series,
  'tv_episode_results': episodes,
  'tv_season_results': const <Object?>[],
};

void main() {
  setUp(() {
    holdToLoopback();
    _scriptedRigs.clear();
    _standInRigs.clear();
  });
  tearDown(() async {
    // A send nothing awaited reaches the adapter only after the case's last
    // await: let it, so the checks below see it.
    await pumpEventQueue();
    _scriptedRigs.forEach(_expectScriptedRequestsKeyed);
    _standInRigs.forEach(_expectStandInRequestsKeyed);
  });

  test('no key is noKey before anything is asked: details, season and find, '
      'an id find would not ask among them', () async {
    for (final key in ['', '   ']) {
      final rig = _ScriptedRig(key: key);
      final calls = <String, Future<Object?> Function()>{
        'details': () => rig.client.details(TmdbKind.movie, 1),
        'details in another image language': () =>
            rig.client.details(TmdbKind.tv, 1001, imageLanguage: 'kn-IN'),
        'season': () => rig.client.season(1001, 1),
        'find': () => rig.client.find('tt900000001'),
        'find of an id it would not ask': () => rig.client.find('nm0000001'),
      };
      for (final MapEntry(key: what, value: call) in calls.entries) {
        expect(await failureOf(call()), isA<TmdbNoKey>(), reason: what);
      }
      await pumpEventQueue();
      expect(rig.adapter.calls, isEmpty);
      expect(rig.hook.extras, isEmpty);
      expect(rig.store.writes, isEmpty);
      expect(rig.log.entries, isEmpty);
    }
  });

  group('details', () {
    test("a film's details: title, overview, art, logo by language, genres, "
        'date, score, IMDb id, and no seasons', () async {
      final rig = await _StandInRig.start();
      final film = await rig.client.details(TmdbKind.movie, 2);
      expect(
        film,
        TmdbTitleDetails(
          kind: TmdbKind.movie,
          id: 2,
          title: 'Stand-in Film 2',
          overview: 'Stand-in Film 2 is a made-up film, served to tests.',
          posterUrl: '${rig.images}/w500/poster/m2.png',
          backdropUrl: '${rig.images}/w1280/backdrop/m2.png',
          logoUrl: '${rig.images}/w500/logo/m2-en.png',
          genres: const ['Stand-in Drama', 'Stand-in Mystery'],
          releaseDate: DateTime.utc(2014, 11, 23),
          voteAverage: 7.4,
          imdbId: 'tt900000002',
        ),
      );
      expect(film.seasons, isEmpty);
      expect(film.year, 2014);
      expect('$film', 'TmdbTitleDetails(movie 2: Stand-in Film 2)');

      // The logo is the language's: in Hindi, whose logo is an SVG alone, the
      // Hindi SVG; in Kannada, its PNG. The text is the stand-in's English.
      final hindi = await rig.client.details(
        TmdbKind.movie,
        2,
        language: 'hi-IN',
      );
      expect(hindi.logoUrl, '${rig.images}/w500/logo/m2-hi.svg');
      expect(hindi.title, 'Stand-in Film 2');
      final kannada = await rig.client.details(
        TmdbKind.movie,
        2,
        language: 'kn-IN',
      );
      expect(kannada.logoUrl, '${rig.images}/w500/logo/m2-kn.png');
      expect(rig.requests, hasLength(3), reason: 'one stored answer each');
    });

    test(
      "a series' details list its seasons, with their episode counts and art",
      () async {
        final rig = await _StandInRig.start();
        final series = await rig.client.details(TmdbKind.tv, 1001);
        expect(
          series,
          TmdbTitleDetails(
            kind: TmdbKind.tv,
            id: 1001,
            title: 'Stand-in Series 1001',
            overview:
                'Stand-in Series 1001 is a made-up series, served to tests.',
            posterUrl: '${rig.images}/w500/poster/t1001.png',
            backdropUrl: '${rig.images}/w1280/backdrop/t1001.png',
            logoUrl: '${rig.images}/w500/logo/t1001-en.png',
            genres: const ['Stand-in Crime', 'Stand-in Documentary'],
            releaseDate: DateTime.utc(2007, 6, 12),
            voteAverage: 8.7,
            imdbId: 'tt910001001',
            seasons: [
              TmdbSeasonSummary(
                number: 1,
                name: 'Stand-in Season 1',
                episodeCount: 3,
                posterUrl: '${rig.images}/w500/poster/t1001s1.png',
                airDate: DateTime.utc(2007, 6, 12),
              ),
              TmdbSeasonSummary(
                number: 2,
                name: 'Stand-in Season 2',
                episodeCount: 3,
                posterUrl: '${rig.images}/w500/poster/t1001s2.png',
                airDate: DateTime.utc(2008, 6, 12),
              ),
            ],
          ),
        );
        expect(series.year, 2007);
        expect('$series', 'TmdbTitleDetails(tv 1001: Stand-in Series 1001)');
        expect(
          '${series.seasons.first}',
          'TmdbSeasonSummary(season 1: Stand-in Season 1)',
        );
        expect(rig.requests.single.path, '/3/tv/1001');
      },
    );

    test('details ask external_ids and images, with the language\'s images, '
        'null and English', () async {
      final rig = await _StandInRig.start();
      await rig.client.details(TmdbKind.tv, 1002, language: 'hi-IN');
      await rig.client.details(TmdbKind.movie, 4);
      await rig.client.details(TmdbKind.movie, 4, language: 'en');

      final [hindi, english, bare] = rig.requests;
      expect(hindi.path, '/3/tv/1002');
      expect(hindi.query, {
        'language': 'hi-IN',
        'append_to_response': 'external_ids,images',
        'include_image_language': 'hi,null,en',
        'api_key': _key,
      });
      expect(english.path, '/3/movie/4');
      expect(english.query, {
        'language': 'en-US',
        'append_to_response': 'external_ids,images',
        'include_image_language': 'en,null',
        'api_key': _key,
      });
      // A bare code is its own ISO code.
      expect(bare.query['include_image_language'], 'en,null');
    });

    test(
      "imageLanguage sets the logo's language apart from the text's",
      () async {
        final rig = await _StandInRig.start();
        final hero = await rig.client.details(
          TmdbKind.movie,
          5,
          language: 'en-US',
          imageLanguage: 'kn-IN',
        );
        expect(hero.logoUrl, '${rig.images}/w500/logo/m5-kn.png');
        final sent = rig.requests.single;
        expect(sent.query['language'], 'en-US');
        expect(sent.query['include_image_language'], 'kn,null,en');

        // The defaults, a poster's and a title page's, are an entry of their
        // own: asked again, with the English logo.
        final poster = await rig.client.details(TmdbKind.movie, 5);
        expect(poster.logoUrl, '${rig.images}/w500/logo/m5-en.png');
        expect(rig.requests, hasLength(2));
        expect(rig.requests.last.query['include_image_language'], 'en,null');
        expect(rig.store.writes, hasLength(2));
        expect(rig.store.writes.toSet(), hasLength(2));
      },
    );

    test('details are stored for 24 hours under a key without api_key, and a '
        'stale entry is asked after with its ETag', () async {
      final rig = await _StandInRig.start();
      var now = DateTime.utc(2026, 11, 25, 12);
      await withClock(Clock(() => now), () async {
        final first = await rig.client.details(TmdbKind.movie, 6);
        final key =
            'GET ${rig.api}/movie/6?append_to_response=external_ids%2Cimages'
            '&include_image_language=en%2Cnull&language=en-US';
        expect(rig.store.writes, [key]);
        expect(await _ageOf(rig.store, key), const Duration(hours: 24));
        expect(
          _policyAt(rig, 0)?.ttl,
          const Duration(hours: 24),
          reason: 'the request carried the age',
        );
        final etag = (await rig.store.read(key))!.etag;
        expect(etag, isNotNull);

        // Within its 24 hours drift answers, and nothing is asked.
        now = now.add(const Duration(hours: 23, minutes: 59));
        expect(await rig.client.details(TmdbKind.movie, 6), first);
        expect(rig.requests, hasLength(1));

        // Past them, the stale entry is asked after with its ETag, and the
        // stand-in's 304 confirms it.
        now = now.add(const Duration(minutes: 2));
        expect(await rig.client.details(TmdbKind.movie, 6), first);
        final [stored, revalidated] = rig.requests;
        expect(stored.status, 200);
        expect(stored.headers, isNot(contains('if-none-match')));
        expect(revalidated.path, '/3/movie/6');
        expect(revalidated.headers['if-none-match'], etag);
        expect(revalidated.status, 304);

        // The 304 kept the entry another 24 hours, under the same key.
        expect(rig.store.writes, [key, key]);
        final refreshed = (await rig.store.read(key))!;
        expect(refreshed.storedAt, now);
        expect(refreshed.expiresAt, now.add(const Duration(hours: 24)));
      });
    });

    test('a missing title is notFound', () async {
      final rig = await _StandInRig.start();
      // Film 61 and series 1031 are past the catalogue's ends, and 1001 is a
      // series, not a film.
      for (final (kind, id) in [
        (TmdbKind.movie, 61),
        (TmdbKind.tv, 1031),
        (TmdbKind.movie, 1001),
      ]) {
        expect(
          await failureOf(rig.client.details(kind, id)),
          isA<TmdbNotFound>(),
          reason: '${kind.name} $id',
        );
      }
      expect(
        rig.requests,
        isEmpty,
        reason: 'the server underneath answered each with its 404',
      );
      expect(rig.hook.extras, hasLength(3), reason: 'none was retried');
      expect(rig.log.lines, [
        for (var n = 0; n < 3; n++) 'tmdb: details failed (notFound)',
      ]);
      expect(rig.store.writes, isEmpty);
    });

    test('a title is one for adults only where TMDB says so', () async {
      final rig = _ScriptedRig();
      final said = {1: true, 2: false, 3: null, 4: 'true'};
      for (final MapEntry(key: id, value: adult) in said.entries) {
        rig.answer({'id': id, 'title': 'Film $id', 'adult': ?adult});
        final film = await rig.client.details(TmdbKind.movie, id);
        expect(film.isAdult, adult == true, reason: '$adult');
      }
    });

    test('a details answer with null fields keeps what it can', () async {
      final rig = _ScriptedRig()
        ..answer({
          'id': 7,
          'title': 'Film 7',
          'overview': null,
          'tagline': null,
          'poster_path': null,
          'backdrop_path': 42,
          'release_date': '',
          'vote_average': 8,
          'genres': null,
          'imdb_id': null,
          'external_ids': null,
          'images': null,
        })
        // A series whose fields are of the wrong shape, all but its name.
        ..answer({
          'id': 'one thousand and one',
          'name': 'Series 1001',
          'overview': 7,
          'tagline': 7,
          'poster_path': '',
          'first_air_date': '2023-02-29',
          'vote_average': '8.5',
          'genres': [
            {'id': 1, 'name': 'Genre A'},
            {'id': 2},
            {'id': 3, 'name': ''},
            {'id': 4, 'name': 4},
            'Genre B',
            null,
            {'id': 5, 'name': 'Genre C'},
          ],
          // A series' own imdb_id is no IMDb id of TMDB's.
          'external_ids': {'imdb_id': ''},
          'imdb_id': 'tt0000042',
          'images': {'logos': 'none'},
          'seasons': [
            {
              'season_number': 0,
              'name': 'Specials',
              'episode_count': '4',
              'poster_path': null,
              'air_date': null,
            },
            {'name': 'A season without a number'},
            {'season_number': '2', 'name': 'Season 2'},
            {'season_number': 2.5, 'name': 'Season 2.5'},
            'Season 3',
            null,
            {
              'season_number': 1,
              'name': '',
              'episode_count': 10,
              'poster_path': '/s1.jpg',
              'air_date': '2023-01-02',
            },
          ],
        })
        // A film whose external_ids hold no IMDb id gives its own; its
        // logos keep their maps; an empty overview is none; and a film lists
        // no seasons.
        ..answer({
          'id': 8,
          'title': 'Film 8',
          'overview': '',
          'tagline': '',
          'external_ids': {'imdb_id': null},
          'imdb_id': 'tt0000008',
          'images': {
            'logos': [
              null,
              '/logo.png',
              {'iso_639_1': 'en', 'file_path': '/en.png'},
            ],
          },
          'seasons': [
            {'season_number': 1, 'name': 'Season 1'},
          ],
        })
        // external_ids' IMDb id comes first, and lists of the wrong shape are
        // none.
        ..answer({
          'id': 9,
          'title': 'Film 9',
          'external_ids': {'imdb_id': 'tt0000009'},
          'imdb_id': 'tt0000099',
          'genres': {'id': 1, 'name': 'Genre A'},
          'images': 'none',
        })
        // A series whose seasons, genres and logos are null or of the wrong
        // shape has none of them.
        ..answer({
          'id': 1002,
          'name': 'Series 1002',
          'genres': 'none',
          'images': {'logos': null},
          'seasons': null,
        });

      expect(
        await rig.client.details(TmdbKind.movie, 7),
        const TmdbTitleDetails(
          kind: TmdbKind.movie,
          id: 7,
          title: 'Film 7',
          voteAverage: 8,
        ),
      );
      expect(
        await rig.client.details(TmdbKind.tv, 1001),
        TmdbTitleDetails(
          kind: TmdbKind.tv,
          id: 1001,
          title: 'Series 1001',
          genres: const ['Genre A', 'Genre C'],
          seasons: [
            const TmdbSeasonSummary(number: 0, name: 'Specials'),
            TmdbSeasonSummary(
              number: 1,
              episodeCount: 10,
              posterUrl: '$_images/w500/s1.jpg',
              airDate: DateTime.utc(2023, 1, 2),
            ),
          ],
        ),
      );
      expect(
        await rig.client.details(TmdbKind.movie, 8),
        const TmdbTitleDetails(
          kind: TmdbKind.movie,
          id: 8,
          title: 'Film 8',
          logoUrl: '$_images/w500/en.png',
          imdbId: 'tt0000008',
        ),
      );
      expect(
        await rig.client.details(TmdbKind.movie, 9),
        const TmdbTitleDetails(
          kind: TmdbKind.movie,
          id: 9,
          title: 'Film 9',
          imdbId: 'tt0000009',
        ),
      );
      expect(
        await rig.client.details(TmdbKind.tv, 1002),
        const TmdbTitleDetails(
          kind: TmdbKind.tv,
          id: 1002,
          title: 'Series 1002',
        ),
      );
      expect(rig.log.entries, isEmpty);

      // Only an answer it cannot keep a title of is unreadable: one with no
      // title, or that is no object. Of those, drift keeps only the two JSON
      // objects (the final fix wave, item 13): a list, a text or a page would
      // answer `unreadable` for the call's whole age.
      final detailsWrites = rig.store.writes.length;
      for (final (n, answer) in [
        {'id': 10, 'title': null, 'name': null},
        {'id': 11, 'title': '  ', 'overview': 'An overview.'},
        ['Film 12'],
        'Film 13',
      ].indexed) {
        rig.adapter.enqueue(ScriptedAnswer.json(answer));
        expect(
          await failureOf(rig.client.details(TmdbKind.movie, 10 + n)),
          isA<TmdbUnreadable>(),
          reason: '$answer',
        );
      }
      rig.adapter.enqueue(
        ScriptedAnswer.bytes(
          utf8.encode('<html><body>made up</body></html>'),
          headers: {
            'content-type': ['text/html'],
          },
        ),
      );
      expect(
        await failureOf(rig.client.details(TmdbKind.tv, 1014)),
        isA<TmdbUnreadable>(),
      );
      expect(
        rig.store.writes.length - detailsWrites,
        2,
        reason: 'the JSON objects alone were stored',
      );
      expect(rig.log.lines, [
        for (var n = 0; n < 5; n++)
          'tmdb: details failed (unreadable: FormatException)',
      ]);
    });
  });

  group('seasons', () {
    test("a season's episodes, numbered, with stills; an episode without a "
        'number is skipped', () async {
      final rig = await _StandInRig.start();
      final season = await rig.client.season(1001, 2);
      expect(
        season,
        TmdbSeasonDetails(
          tvId: 1001,
          number: 2,
          name: 'Stand-in Season 2',
          posterUrl: '${rig.images}/w500/poster/t1001s2.png',
          airDate: DateTime.utc(2008, 6, 12),
          episodes: [
            for (var n = 1; n <= 3; n++)
              TmdbEpisode(
                season: 2,
                number: n,
                name: 'Stand-in Episode $n',
                overview: 'Episode $n of Stand-in Series 1001, made up.',
                stillUrl: '${rig.images}/w300/still/t1001s2e$n.png',
                airDate: DateTime.utc(2008, 6, 12 + 7 * (n - 1)),
                rating: 8.7,
                votes: 153,
                runtimeMinutes: 42,
              ),
          ],
        ),
      );
      expect(
        '$season',
        'TmdbSeasonDetails(tv 1001 season 2: Stand-in Season 2)',
      );
      expect(
        '${season.episodes.first}',
        'TmdbEpisode(s2e1: Stand-in Episode 1)',
      );
      final sent = rig.requests.single;
      expect(sent.path, '/3/tv/1001/season/2');
      expect(sent.query, {'language': 'en-US', 'api_key': _key});

      // The stand-in numbers every episode, so a scripted answer leaves some
      // without: each is skipped, and one without its season's number is of
      // the season asked. So is the season itself, which names no number.
      final scripted = _ScriptedRig()
        ..answer({
          'name': 'Season 1',
          'episodes': [
            {
              'episode_number': 1,
              'season_number': 1,
              'name': 'Episode 1',
              'overview': '',
              'still_path': '/e1.jpg',
              'air_date': '2024-01-01',
              'vote_average': 7.5,
              'vote_count': 6,
            },
            {'season_number': 1, 'name': 'An episode without a number'},
            {'episode_number': null, 'name': 'A null number'},
            {'episode_number': '3', 'name': 'A number in text'},
            {'episode_number': 3.5, 'name': 'A fractional number'},
            'Episode 5',
            null,
            {
              'episode_number': 6,
              'name': null,
              'still_path': null,
              'air_date': '2024-13-01',
              'vote_count': 'six',
            },
          ],
        });
      expect(
        await scripted.client.season(42, 1, language: 'hi-IN'),
        TmdbSeasonDetails(
          tvId: 42,
          number: 1,
          name: 'Season 1',
          episodes: [
            TmdbEpisode(
              season: 1,
              number: 1,
              name: 'Episode 1',
              stillUrl: '$_images/w300/e1.jpg',
              airDate: DateTime.utc(2024, 1, 1),
              rating: 7.5,
              votes: 6,
            ),
            const TmdbEpisode(season: 1, number: 6),
          ],
        ),
      );
      expect(scripted.adapter.calls.single.uri.queryParameters, {
        'language': 'hi-IN',
        'api_key': _key,
      });

      // A season answer that is no object, or whose episodes are no list, is
      // unreadable. Drift keeps only the JSON objects (item 13).
      final seasonWrites = scripted.store.writes.length;
      for (final (n, answer) in [
        {'name': 'Season 2', 'episodes': 'none'},
        {'name': 'Season 3'},
        ['Episode 1'],
      ].indexed) {
        scripted.adapter.enqueue(ScriptedAnswer.json(answer));
        expect(
          await failureOf(scripted.client.season(42, 2 + n)),
          isA<TmdbUnreadable>(),
          reason: '$answer',
        );
      }
      expect(
        scripted.store.writes.length - seasonWrites,
        2,
        reason: 'the JSON objects alone were stored',
      );
      expect(scripted.log.lines, [
        for (var n = 0; n < 3; n++)
          'tmdb: season failed (unreadable: FormatException)',
      ]);

      // A season the series lacks is notFound: the server underneath has no
      // route for it.
      expect(await failureOf(rig.client.season(1001, 3)), isA<TmdbNotFound>());
      expect(rig.log.lines, ['tmdb: season failed (notFound)']);
    });

    test('a season is stored for 12 hours under GET and its address without '
        'api_key', () async {
      final rig = await _StandInRig.start();
      var now = DateTime.utc(2026, 11, 25, 12);
      await withClock(Clock(() => now), () async {
        final first = await rig.client.season(1003, 1);
        final key = 'GET ${rig.api}/tv/1003/season/1?language=en-US';
        expect(rig.store.writes, [key]);
        expect(await _ageOf(rig.store, key), const Duration(hours: 12));
        expect(_policyAt(rig, 0)?.ttl, const Duration(hours: 12));

        // A second ask within the 12 hours reaches no request.
        now = now.add(const Duration(hours: 11, minutes: 59));
        expect(await rig.client.season(1003, 1), first);
        expect(rig.requests, hasLength(1));
        expect(rig.hook.extras, hasLength(1));
        expect(rig.store.writes, [key]);
      });
    });
  });

  // The final fix wave (item 15; 3A-5's review, M3): each stored call's age
  // is its TmdbCacheTimes field, never its default, which the device suite
  // shortens to see a 304 and a stale answer.
  test('each stored call takes its age from TmdbCacheTimes', () async {
    const times = TmdbCacheTimes(
      list: Duration(minutes: 10),
      genres: Duration(minutes: 20),
      details: Duration(hours: 1),
      season: Duration(hours: 2),
      find: Duration(hours: 3),
    );
    final rig = await _StandInRig.start(cacheTimes: times);
    await withClock(Clock.fixed(DateTime.utc(2026, 11, 25, 12)), () async {
      await rig.client.list(TmdbList.nowPlayingMovies);
      await rig.client.genres(TmdbKind.movie);
      await rig.client.details(TmdbKind.movie, 1);
      await rig.client.season(1003, 1);
      expect(await rig.client.find('tt900000005'), isNotNull);
      await rig.store.untilWritten();
    });
    final ages = [
      times.list,
      times.genres,
      times.details,
      times.season,
      times.find,
    ];
    expect(rig.store.writes, hasLength(5));
    expect([
      for (final key in rig.store.writes) await _ageOf(rig.store, key),
    ], ages);
    expect([for (var n = 0; n < 5; n++) _policyAt(rig, n)?.ttl], ages);
  });

  group('/find', () {
    test(
      "a film's IMDb id gives its TmdbRef; a series' with prefer tv",
      () async {
        final rig = await _StandInRig.start();
        expect(
          await rig.client.find('tt900000005'),
          const TmdbRef(TmdbKind.movie, 5),
        );
        expect(
          await rig.client.find('tt910001002', prefer: TmdbKind.tv),
          const TmdbRef(TmdbKind.tv, 1002),
        );
        // Either way, the kind found is the one there is.
        expect(
          await rig.client.find('tt910001003'),
          const TmdbRef(TmdbKind.tv, 1003),
        );
        expect(
          await rig.client.find('tt900000006', prefer: TmdbKind.tv),
          const TmdbRef(TmdbKind.movie, 6),
        );
        expect('${const TmdbRef(TmdbKind.movie, 5)}', 'TmdbRef(movie 5)');

        final [film, series, ...] = rig.requests;
        expect(film.path, '/3/find/tt900000005');
        expect(film.query, {'external_source': 'imdb_id', 'api_key': _key});
        expect(series.path, '/3/find/tt910001002');
        expect(series.query, {'external_source': 'imdb_id', 'api_key': _key});
      },
    );

    test("an episode's IMDb id gives its show", () async {
      final rig = _ScriptedRig();
      final episode = {
        'id': 63056,
        'media_type': 'tv_episode',
        'name': 'Episode 2',
        'episode_number': 2,
        'season_number': 1,
        'show_id': 1001,
      };
      // Each call asks another id: a found answer is stored for 7 days.
      var n = 100;
      Future<TmdbRef?> find(Object answer, TmdbKind? prefer) {
        rig.answer(answer);
        return rig.client.find('tt0000${n++}', prefer: prefer);
      }

      for (final prefer in [null, TmdbKind.movie, TmdbKind.tv]) {
        expect(
          await find(_found(episodes: [episode]), prefer),
          const TmdbRef(TmdbKind.tv, 1001),
          reason: '$prefer',
        );
      }

      // Its place in the order (Ruling 3A-17): after a film and a series, or,
      // with prefer tv, after a series and before a film.
      final film = {'id': 5, 'title': 'Film 5'};
      final series = {'id': 1002, 'name': 'Series 1002'};
      final all = _found(movies: [film], series: [series], episodes: [episode]);
      expect(await find(all, null), const TmdbRef(TmdbKind.movie, 5));
      expect(await find(all, TmdbKind.movie), const TmdbRef(TmdbKind.movie, 5));
      expect(await find(all, TmdbKind.tv), const TmdbRef(TmdbKind.tv, 1002));
      final noSeries = _found(movies: [film], episodes: [episode]);
      expect(await find(noSeries, null), const TmdbRef(TmdbKind.movie, 5));
      expect(
        await find(noSeries, TmdbKind.tv),
        const TmdbRef(TmdbKind.tv, 1001),
      );
      final noFilm = _found(series: [series], episodes: [episode]);
      expect(await find(noFilm, null), const TmdbRef(TmdbKind.tv, 1002));

      // An entry without an int id, or an episode without an int show_id, is
      // passed over.
      expect(
        await find(
          _found(
            movies: [
              {'id': '5'},
              null,
              'Film 5',
              {'title': 'Film without an id'},
              {'id': 6.5},
              {'id': 6},
            ],
          ),
          null,
        ),
        const TmdbRef(TmdbKind.movie, 6),
      );
      expect(
        await find(
          _found(
            episodes: [
              {'id': 1, 'show_id': '1001'},
              {'id': 2},
              {'id': 3, 'show_id': 1003},
            ],
          ),
          TmdbKind.tv,
        ),
        const TmdbRef(TmdbKind.tv, 1003),
      );
      expect(
        await find(
          _found(
            movies: [
              {'id': null},
            ],
            series: ['Series 1002'],
            episodes: [
              {'show_id': null},
            ],
          ),
          TmdbKind.tv,
        ),
        isNull,
      );
      // A missing or null episode list holds none, the plan's inference
      // (MF§5): a film or a series is still found (the final fix wave, item
      // 16).
      expect(
        await find(
          {
            ..._found(movies: [film]),
          }..remove('tv_episode_results'),
          TmdbKind.tv,
        ),
        const TmdbRef(TmdbKind.movie, 5),
      );
      expect(
        await find({
          ..._found(series: [series]),
          'tv_episode_results': null,
        }, null),
        const TmdbRef(TmdbKind.tv, 1002),
      );
      expect(
        await find({..._found()}..remove('tv_episode_results'), null),
        isNull,
      );
      expect(rig.log.entries, isEmpty);

      // An answer that is no object, one whose film or series list is missing
      // or no list, or one whose episode list is there and no list, is
      // unreadable. Drift keeps only the JSON objects (item 13).
      final findWrites = rig.store.writes.length;
      for (final answer in [
        {..._found(), 'movie_results': 'none'},
        {..._found(), 'tv_results': null},
        {..._found()}..remove('movie_results'),
        {..._found()}..remove('tv_results'),
        {..._found(), 'tv_episode_results': 'none'},
        ['tt0000001'],
      ]) {
        expect(await failureOf(find(answer, null)), isA<TmdbUnreadable>());
      }
      expect(
        rig.store.writes.length - findWrites,
        5,
        reason: 'the JSON objects alone were stored',
      );
      expect(rig.log.lines, [
        for (var n = 0; n < 6; n++)
          'tmdb: find failed (unreadable: FormatException)',
      ]);
    });

    test(
      'an id that is not tt and digits asks nothing and gives null',
      () async {
        final rig = _ScriptedRig();
        for (final id in [
          '',
          'tt',
          'nm0000001',
          'TT0000001',
          'tt12a4',
          ' tt0000001',
          'tt0000001 ',
          'tt0000001\n',
          '0000001',
          'tt-1',
          'tt0000001/../../movie/1',
          'tt0000001?api_key=other',
          'tt١٢٣',
        ]) {
          expect(await rig.client.find(id), isNull, reason: id);
          expect(await rig.client.find(id, prefer: TmdbKind.tv), isNull);
        }
        await pumpEventQueue();
        expect(rig.adapter.calls, isEmpty);
        expect(rig.hook.extras, isEmpty);
        expect(rig.store.writes, isEmpty);
        expect(rig.log.entries, isEmpty);
      },
    );

    test('no result gives null, and the answer is stored for 7 days', () async {
      final rig = await _StandInRig.start();
      var now = DateTime.utc(2026, 11, 25, 12);
      await withClock(Clock(() => now), () async {
        expect(await rig.client.find('tt0000000'), isNull);
        final key = 'GET ${rig.api}/find/tt0000000?external_source=imdb_id';
        expect(rig.store.writes, [key]);
        expect(await _ageOf(rig.store, key), const Duration(days: 7));
        expect(_policyAt(rig, 0)?.ttl, const Duration(days: 7));
        expect(rig.requests.single.status, 200);

        // Within its 7 days drift answers, whatever kind is preferred.
        now = now.add(const Duration(days: 6, hours: 23));
        expect(await rig.client.find('tt0000000', prefer: TmdbKind.tv), isNull);
        expect(rig.requests, hasLength(1));
        expect(rig.store.writes, [key]);
      });
    });
  });

  test("every art address is on the endpoints' images, at its kind's size, and "
      'holds no api_key', () async {
    final rig = await _StandInRig.start();
    final film = await rig.client.details(
      TmdbKind.movie,
      7,
      imageLanguage: 'kn-IN',
    );
    final series = await rig.client.details(TmdbKind.tv, 1004);
    final season = await rig.client.season(1004, 1);
    final art = <(String, String?, String)>[
      ("the film's poster", film.posterUrl, 'w500'),
      ("the film's backdrop", film.backdropUrl, 'w1280'),
      ("the film's logo", film.logoUrl, 'w500'),
      ("the series' poster", series.posterUrl, 'w500'),
      ("the series' backdrop", series.backdropUrl, 'w1280'),
      ("the series' logo", series.logoUrl, 'w500'),
      for (final summary in series.seasons)
        ('season ${summary.number}\'s poster', summary.posterUrl, 'w500'),
      for (final episode in season.episodes)
        ('episode ${episode.number}\'s still', episode.stillUrl, 'w300'),
    ];
    expect(art, hasLength(11));
    for (final (what, address, size) in art) {
      expect(address, isNotNull, reason: what);
      address!;
      expect(address, startsWith('${rig.images}/$size/'), reason: what);
      expect(Uri.parse(address).hasQuery, isFalse, reason: what);
      expect(address, isNot(contains('api_key')), reason: what);
      expect(address, isNot(contains(_key)), reason: what);
    }
    // Each is TMDB's own path after the size, as TMDB gave it.
    expect(film.posterUrl, '${rig.images}/w500/poster/m7.png');
    expect(film.logoUrl, '${rig.images}/w500/logo/m7-kn.png');
    expect(
      series.seasons.last.posterUrl,
      '${rig.images}/w500/poster/t1004s2.png',
    );
    expect(
      season.episodes.last.stillUrl,
      '${rig.images}/w300/still/t1004s1e3.png',
    );
  });

  test('the models are equal by every field, lists by their items, and print '
      'their kind, id and title alone (Ruling 3A-18)', () {
    /// A model [build] makes is equal to another it makes, whose lists are
    /// new lists of the same items, with the same hash code; and unequal to
    /// each of [changed], a copy with one field changed.
    void expectEqualByEveryField(
      Object Function() build,
      List<Object> changed,
    ) {
      final model = build();
      final copy = build();
      expect(identical(model, copy), isFalse);
      expect(copy, model);
      expect(copy.hashCode, model.hashCode);
      for (final (n, other) in changed.indexed) {
        expect(other, isNot(model), reason: 'the copy with field $n changed');
      }
    }

    final aired = DateTime.utc(2024, 1, 2);
    final later = DateTime.utc(2024, 1, 9);
    TmdbEpisode episode({
      int season = 1,
      int number = 2,
      String? name = 'Episode 2',
      String? overview = 'An overview.',
      String? stillUrl = '$_images/w300/e2.jpg',
      DateTime? airDate,
    }) => TmdbEpisode(
      season: season,
      number: number,
      name: name,
      overview: overview,
      stillUrl: stillUrl,
      airDate: airDate ?? aired,
    );
    TmdbSeasonSummary summary({
      int number = 1,
      String? name = 'Season 1',
      int? episodeCount = 8,
      String? posterUrl = '$_images/w500/s1.jpg',
      DateTime? airDate,
    }) => TmdbSeasonSummary(
      number: number,
      name: name,
      episodeCount: episodeCount,
      posterUrl: posterUrl,
      airDate: airDate ?? aired,
    );
    TmdbSeasonDetails season({
      int tvId = 1001,
      int number = 1,
      String? name = 'Season 1',
      List<TmdbEpisode>? episodes,
    }) => TmdbSeasonDetails(
      tvId: tvId,
      number: number,
      name: name,
      episodes: episodes ?? [episode(number: 1), episode()],
    );
    TmdbTitleDetails details({
      TmdbKind kind = TmdbKind.tv,
      int id = 1001,
      String title = 'Series 1001',
      String? overview = 'An overview.',
      String? tagline = 'One line.',
      String? posterUrl = '$_images/w500/p.jpg',
      String? backdropUrl = '$_images/w1280/b.jpg',
      String? logoUrl = '$_images/w500/l.png',
      List<String>? genres,
      DateTime? releaseDate,
      double? voteAverage = 8.5,
      String? imdbId = 'tt0001001',
      List<TmdbSeasonSummary>? seasons,
    }) => TmdbTitleDetails(
      kind: kind,
      id: id,
      title: title,
      overview: overview,
      tagline: tagline,
      posterUrl: posterUrl,
      backdropUrl: backdropUrl,
      logoUrl: logoUrl,
      genres: genres ?? ['Genre A', 'Genre B'],
      releaseDate: releaseDate ?? aired,
      voteAverage: voteAverage,
      imdbId: imdbId,
      seasons: seasons ?? [summary(number: 0), summary()],
    );

    expectEqualByEveryField(details, [
      details(kind: TmdbKind.movie),
      details(id: 1002),
      details(title: 'Series 1002'),
      details(overview: null),
      details(tagline: 'Another line.'),
      details(posterUrl: '$_images/w500/q.jpg'),
      details(backdropUrl: null),
      details(logoUrl: '$_images/w500/m.png'),
      details(genres: ['Genre B', 'Genre A']),
      details(releaseDate: later),
      details(voteAverage: 8.4),
      details(imdbId: 'tt0001002'),
      details(seasons: [summary()]),
    ]);
    expectEqualByEveryField(summary, [
      summary(number: 2),
      summary(name: null),
      summary(episodeCount: 9),
      summary(posterUrl: null),
      summary(airDate: later),
    ]);
    expectEqualByEveryField(season, [
      season(tvId: 1002),
      season(number: 2),
      season(name: 'Season 2'),
      season(episodes: [episode()]),
    ]);
    expectEqualByEveryField(episode, [
      episode(season: 0),
      episode(number: 3),
      episode(name: null),
      episode(overview: 'Another overview.'),
      episode(stillUrl: '$_images/w300/e3.jpg'),
      episode(airDate: later),
    ]);
    // Built from its arguments, so that no two are one constant.
    TmdbRef ref({TmdbKind kind = TmdbKind.tv, int id = 1001}) =>
        TmdbRef(kind, id);
    expectEqualByEveryField(ref, [ref(kind: TmdbKind.movie), ref(id: 1002)]);

    expect(details().year, 2024);
    expect('${details()}', 'TmdbTitleDetails(tv 1001: Series 1001)');
    expect('${summary()}', 'TmdbSeasonSummary(season 1: Season 1)');
    expect('${summary(number: 0, name: null)}', 'TmdbSeasonSummary(season 0)');
    expect('${season()}', 'TmdbSeasonDetails(tv 1001 season 1: Season 1)');
    expect('${season(name: null)}', 'TmdbSeasonDetails(tv 1001 season 1)');
    expect('${episode()}', 'TmdbEpisode(s1e2: Episode 2)');
    expect('${episode(name: null)}', 'TmdbEpisode(s1e2)');
    expect('${const TmdbRef(TmdbKind.tv, 1001)}', 'TmdbRef(tv 1001)');
  });
}
