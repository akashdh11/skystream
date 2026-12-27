// D1's test in sky_data (plan 3A, Ruling 3A-30 (1); I3, N5): a planted key,
// over all nine of TMDB's calls, reaches the stand-in as its `api_key` and
// nothing else: no log line, cache key, stored row, model or failure, and no
// byte of any file under the database's folder.
//
// The client is the app's (`createSkyDio`, through the rig's `metadataDio`),
// with sky_net's own adapter on the loopback and a recording clearance hook.
// Its cache is drift's, on a database file in a temporary folder, in a store
// that records the keys it is asked to write. The calls run once, before the
// cases, which each read what they left.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        DriftHttpCacheStore,
        MetadataCancelled,
        TmdbCastMember,
        TmdbClient,
        TmdbCompany,
        TmdbEndpoints,
        TmdbEpisode,
        TmdbGenreItem,
        TmdbList,
        TmdbListItem,
        TmdbOffline,
        TmdbPage,
        TmdbRef,
        TmdbRefused,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails,
        TmdbTitlePage,
        TmdbVideo,
        kDatabaseFileName,
        tmdbCacheKey;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart'
    show StandInRequest, TmdbStandIn, filesHolding;

import '../support/metadata_rig.dart';

/// The planted key: a made-up value, never a real key (Ruling 3A-30).
const String _planted = 'planted-3a-key-0042';

/// What [call] threw, and where.
Future<(Object, StackTrace)> _failureOf(Future<Object?> call) async {
  try {
    await call;
  } catch (error, stackTrace) {
    return (error, stackTrace);
  }
  fail('the call answered');
}

/// The text [model] holds: its `toString()`, each address and each other text
/// field, and those of the models it holds.
List<String> _textsOf(Object? model) => switch (model) {
  TmdbPage<TmdbListItem>(:final items) => [
    '$model',
    for (final item in items) ..._textsOf(item),
  ],
  TmdbListItem() => [
    '$model',
    model.title,
    ?model.posterUrl,
    ?model.backdropUrl,
    ?model.originalLanguage,
  ],
  List<TmdbGenreItem>() => [
    '$model',
    for (final genre in model) ...['$genre', genre.name],
  ],
  TmdbTitleDetails() => [
    '$model',
    model.title,
    ?model.overview,
    ?model.tagline,
    ?model.posterUrl,
    ?model.backdropUrl,
    ?model.logoUrl,
    ...model.genres,
    ?model.imdbId,
    for (final season in model.seasons) ..._textsOf(season),
  ],
  TmdbTitlePage() => [
    '$model',
    ..._textsOf(model.details),
    ?model.status,
    ?model.originalTitle,
    ?model.originalLanguage,
    ...model.countries,
    if (model.nextEpisode case final episode?) ..._textsOf(episode),
    for (final entry in model.certificates.entries) '$entry',
    for (final person in model.cast) ..._textsOf(person),
    ...model.directors,
    ...model.writers,
    ...model.creators,
    for (final company in model.companies) ..._textsOf(company),
    ..._textsOf(model.videos),
  ],
  TmdbCastMember() => ['$model', model.name, ?model.part, ?model.photoUrl],
  TmdbCompany() => ['$model', model.name, ?model.logoUrl],
  List<TmdbVideo>() => [
    '$model',
    for (final video in model) ...[
      '$video',
      video.key,
      ?video.name,
      ?video.type,
      ?video.language,
    ],
  ],
  TmdbSeasonSummary() => ['$model', ?model.name, ?model.posterUrl],
  TmdbSeasonDetails() => [
    '$model',
    ?model.name,
    ?model.overview,
    ?model.posterUrl,
    for (final episode in model.episodes) ..._textsOf(episode),
  ],
  TmdbEpisode() => ['$model', ?model.name, ?model.overview, ?model.stillUrl],
  TmdbRef() => ['$model'],
  List<String>() => ['$model', ...model],
  _ => fail('no texts for a ${model.runtimeType}'),
};

/// The address the stand-in received for [request], on [api]'s origin.
Uri _addressOf(String api, StandInRequest request) =>
    Uri.parse(api).replace(path: request.path, queryParameters: request.query);

void main() {
  final hook = RecordingClearanceHook();
  final log = RecordingLog();
  late RecordingHttpCacheStore store;

  // The stand-in's roots, as the client's endpoints held them.
  late String api;
  late String images;

  // What the calls gave and threw, and what they left behind.
  final answers = <String, Object?>{};
  final failures = <String, (Object, StackTrace)>{};
  late List<StandInRequest> requests;

  // The cancel token the test gave each call, by the call: dio keeps a
  // request's address, its key with it, on the token it is handed (M3).
  final tokens = <String, CancelToken>{};
  CancelToken tokenFor(String call) => tokens[call] = CancelToken();
  late List<String> driftKeys;

  /// The database's folder, whose files a case reads by sky_test's
  /// filesHolding once the database has closed.
  late Directory folder;

  setUpAll(() async {
    holdToLoopback();
    folder = Directory.systemTemp.createTempSync('sky_data_3a5_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final database = AppDatabase.open(
      File(p.join(folder.path, kDatabaseFileName)),
    );
    var open = true;
    addTearDown(() async {
      if (open) await database.close();
    });
    store = RecordingHttpCacheStore(DriftHttpCacheStore(database));
    final standIn = await TmdbStandIn.start(key: _planted, titlePages: true);
    addTearDown(standIn.close);
    // Registered after the stand-in's, so it runs before: the client closes
    // before its server.
    final dio = metadataDio(cache: store, hook: hook);
    addTearDown(() => dio.close(force: true));
    api = '${standIn.api}';
    images = '${standIn.images}';
    final client = TmdbClient(
      dio: () => dio,
      apiKey: () => _planted,
      endpoints: TmdbEndpoints(api: api, images: images),
      log: log.call,
    );

    // Every call, each answered. Film 1's details, with its 600 more logos,
    // come to over 64 KiB, which sky_net's JSON worker parses.
    answers['a direct list'] = await client.list(
      TmdbList.nowPlayingMovies,
      cancelToken: tokenFor('a direct list'),
    );
    answers['a discover list'] = await client.list(
      TmdbList.popularMovies,
      cancelToken: tokenFor('a discover list'),
    );
    answers['genres'] = await client.genres(
      TmdbKind.movie,
      cancelToken: tokenFor('genres'),
    );
    answers['details'] = await client.details(
      TmdbKind.movie,
      1,
      cancelToken: tokenFor('details'),
    );
    answers['page'] = await client.page(
      TmdbKind.movie,
      1,
      cancelToken: tokenFor('page'),
    );
    answers['videos'] = await client.videos(
      TmdbKind.movie,
      1,
      cancelToken: tokenFor('videos'),
    );
    answers['season'] = await client.season(
      1001,
      1,
      cancelToken: tokenFor('season'),
    );
    answers['find'] = await client.find(
      'tt900000002',
      cancelToken: tokenFor('find'),
    );
    answers['search'] = await client.search(
      'stand-in film',
      cancelToken: tokenFor('search'),
    );
    answers['suggestions'] = await client.suggestions(
      'stand-in series',
      cancelToken: tokenFor('suggestions'),
    );

    // Then seven that fail. Each asks what drift doesn't hold, so its request
    // reaches the stand-in and takes the failure armed for it: drift would
    // answer a call it held, send nothing, and leave the failure armed (N5).
    // Film 3 is the catalogue's, so the stand-in answers it, not the server
    // underneath with a 404.
    standIn.failNext(401);
    failures['a refused details'] = await _failureOf(
      client.details(
        TmdbKind.movie,
        3,
        cancelToken: tokenFor('a refused details'),
      ),
    );
    standIn.failNext(401);
    failures['a refused page'] = await _failureOf(
      client.page(TmdbKind.movie, 3, cancelToken: tokenFor('a refused page')),
    );
    standIn.failNext(401);
    failures['a refused videos'] = await _failureOf(
      client.videos(
        TmdbKind.movie,
        3,
        cancelToken: tokenFor('a refused videos'),
      ),
    );
    standIn.failNext(500, times: 3);
    failures['an offline list page'] = await _failureOf(
      client.list(
        TmdbList.nowPlayingMovies,
        page: 2,
        cancelToken: tokenFor('an offline list page'),
      ),
    );
    failures['a cancelled season'] = await _failureOf(
      client.season(
        1001,
        2,
        cancelToken: tokenFor('a cancelled season')..cancel(),
      ),
    );
    failures['a cancelled page'] = await _failureOf(
      client.page(
        TmdbKind.tv,
        1001,
        cancelToken: tokenFor('a cancelled page')..cancel(),
      ),
    );
    failures['a cancelled videos'] = await _failureOf(
      client.videos(
        TmdbKind.tv,
        1001,
        cancelToken: tokenFor('a cancelled videos')..cancel(),
      ),
    );
    requests = standIn.requests;

    // drift's rows, once every write the cache began has ended: the cache
    // does not wait for its writes.
    await store.untilWritten();
    driftKeys = [
      for (final row
          in await database
              .customSelect('SELECT key FROM http_cache_entries')
              .get())
        row.read<String>('key'),
    ];

    await database.close();
    open = false;
  });

  test('the planted key reached the stand-in as api_key on every request', () {
    // The ten calls' requests, then the three refused and the list page's
    // send and two retries, each answered as armed (N5). The cancelled calls
    // sent nothing.
    expect(
      [for (final request in requests) '${request.path} ${request.status}'],
      [
        '/3/movie/now_playing 200',
        '/3/discover/movie 200',
        '/3/genre/movie/list 200',
        '/3/movie/1 200',
        '/3/movie/1 200',
        '/3/movie/1/videos 200',
        '/3/tv/1001/season/1 200',
        '/3/find/tt900000002 200',
        '/3/search/multi 200',
        '/3/search/multi 200',
        '/3/movie/3 401',
        '/3/movie/3 401',
        '/3/movie/3/videos 401',
        '/3/movie/now_playing 500',
        '/3/movie/now_playing 500',
        '/3/movie/now_playing 500',
      ],
    );
    expect(
      [for (final request in requests.skip(13)) request.query['page']],
      ['2', '2', '2'],
    );
    for (final request in requests) {
      expect(request.query['api_key'], _planted, reason: '$request');
      // The key is the query's alone: no header carries it (Ruling 3A-13;
      // the final fix wave, item 14).
      request.headers.forEach((name, value) {
        expect('$name: $value'.contains(_planted), isFalse, reason: name);
      });
    }
  });

  test("drift's keys are exactly the eight stored calls' tmdbCacheKeys, none "
      'holding api_key', () {
    final stored = [
      'GET $api/movie/now_playing?language=en-US&page=1',
      'GET $api/discover/movie?include_adult=false'
          '&include_null_first_air_dates=false&language=en-US&page=1'
          '&sort_by=popularity.desc&vote_count.gte=100',
      'GET $api/genre/movie/list?language=en-US',
      'GET $api/movie/1?append_to_response=external_ids%2Cimages'
          '&include_image_language=en%2Cnull&language=en-US',
      'GET $api/movie/1?append_to_response=external_ids%2Cimages%2Ccredits'
          '%2Cvideos%2Crelease_dates%2Crecommendations'
          '&include_image_language=en%2Cnull'
          '&include_video_language=en&language=en-US',
      'GET $api/movie/1/videos?language=en-US',
      'GET $api/tv/1001/season/1?language=en-US',
      'GET $api/find/tt900000002?external_source=imdb_id',
    ];
    // Each the tmdbCacheKey of the address its call sent.
    expect([
      for (final request in requests.take(8))
        tmdbCacheKey(_addressOf(api, request)),
    ], stored);
    // The store was asked to write each once, in the calls' order, and
    // nothing else: no search, no suggestion, no failure.
    expect(store.writes, stored);
    expect(driftKeys, unorderedEquals(stored));
    for (final key in driftKeys) {
      expect(key, isNot(contains('api_key')));
      expect(key.contains(_planted), isFalse, reason: key);
      expect(key, isNot(contains('/search/')), reason: key);
    }
  });

  test('every request skipped the clearance', () {
    // Each request the stand-in received passed the clearance's interceptor,
    // retries included, carrying the opt-out and an own key that is the
    // tmdbCacheKey of its address, with no api_key.
    expect(hook.extras, hasLength(requests.length));
    for (final (extra, request) in [
      for (final (n, extra) in hook.extras.indexed) (extra, requests[n]),
    ]) {
      final what = '$request';
      expect(extra, containsPair('clearance.enabled', false), reason: what);
      final own = extra[SkyNetExtra.cacheKey];
      expect(own, tmdbCacheKey(_addressOf(api, request)), reason: what);
      own as String;
      expect(own, isNot(contains('api_key')), reason: what);
      expect(own.contains(_planted), isFalse, reason: what);
      // Nor does any other extra (item 14).
      for (final MapEntry(:key, :value) in extra.entries) {
        expect('$key: $value'.contains(_planted), isFalse, reason: key);
      }
    }
    // The season, a title's videos and /find among them.
    final owns = [for (final extra in hook.extras) extra[SkyNetExtra.cacheKey]];
    expect(owns, contains('GET $api/tv/1001/season/1?language=en-US'));
    expect(owns, contains('GET $api/movie/1/videos?language=en-US'));
    expect(owns, contains('GET $api/find/tt900000002?external_source=imdb_id'));
  });

  test('and the key is nowhere else', () {
    // The calls answered as the catalogue has them.
    expect(answers['find'], const TmdbRef(TmdbKind.movie, 2));
    expect(
      (answers['details']! as TmdbTitleDetails).logoUrl,
      '$images/w500/logo/m1-en.png',
    );
    expect((answers['season']! as TmdbSeasonDetails).episodes, hasLength(3));
    expect((answers['page']! as TmdbTitlePage).cast, hasLength(30));
    expect(answers['videos'], isNotEmpty);
    expect(answers['suggestions'], isNotEmpty);

    // No log line: the four failures, each by its kind alone. The cancels
    // logged nothing.
    expect(log.lines, [
      'tmdb: details failed (refused)',
      'tmdb: page failed (refused)',
      'tmdb: videos failed (refused)',
      'tmdb: list failed (offline)',
    ]);

    // No model: neither its text nor an address.
    final texts = [for (final answer in answers.values) ..._textsOf(answer)];
    expect(texts.where((text) => text.startsWith('$images/')), isNotEmpty);
    for (final text in texts) {
      expect(text.contains(_planted), isFalse, reason: text);
      expect(text, isNot(contains('api_key')));
    }

    // No token the test gave a call: each call sent its request on a token of
    // its own, so dio kept no request on the test's, and the cancelled one's
    // error holds no address (M3).
    expect(tokens, hasLength(17));
    for (final MapEntry(key: what, value: token) in tokens.entries) {
      expect(token.requestOptions, isNull, reason: what);
      if (token.cancelError case final error?) {
        for (final text in ['$error', '${error.requestOptions.uri}']) {
          expect(text.contains(_planted), isFalse, reason: what);
          expect(text, isNot(contains('api_key')), reason: what);
        }
      }
    }

    // No failure: neither its text nor its stack.
    expect(failures.values.map((failure) => failure.$1), [
      isA<TmdbRefused>(),
      isA<TmdbRefused>(),
      isA<TmdbRefused>(),
      isA<TmdbOffline>(),
      isA<MetadataCancelled>(),
      isA<MetadataCancelled>(),
      isA<MetadataCancelled>(),
    ]);
    for (final MapEntry(key: what, value: (failure, stack))
        in failures.entries) {
      for (final text in ['$failure', '$stack']) {
        expect(text.contains(_planted), isFalse, reason: what);
        expect(text.contains('api_key'), isFalse, reason: what);
      }
    }

    // No file under the folder, read as latin1 once the database had closed.
    // The scan reads the rows: their keys are in the files.
    expect(
      filesHolding(folder, 'GET $api/find/tt900000002'),
      isNotEmpty,
      reason: "the files hold drift's rows",
    );
    expect(filesHolding(folder, _planted), isEmpty);
    expect(filesHolding(folder, 'api_key'), isEmpty);
  });
}
