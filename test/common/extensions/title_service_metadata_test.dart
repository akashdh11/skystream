// Plan 3K (Task 3K-2; Rulings 3K-5, 3K-6 and 3K-8; Review Focus 2, 3 and 4):
// a TMDB title in the title service. It resolves ready at once, and off
// under safe start; it loads from TMDB's page of it, in English here, as an
// item keyed by its history key with its art and ids, and
// an origin with the seasons its page lists. The client is read at each call,
// and each request has a token of its own that the call's scope cancels.
//
// The service is the app's own, over TMDB's stand-in on the loopback through
// the app's providers (`metadataContainer`). Each case runs under test(), with
// a binding for the memory-pressure bus, its sockets held to the loopback,
// talker's history emptied before and after and debugPrint silenced, and the
// person's key set to the stand-in's and cleared after.
//
// Task 3K-3 (Rulings 3K-5, 3K-8 and 3K-9; Review Focus 3 and 4): an AniList
// title. It asks AniList's details and ani.zip's mapping at once, and opens as
// the TMDB title its format and ani.zip's TMDB id first guess, once TMDB's
// own IMDb id agrees with ani.zip's; when they disagree, or TMDB lacks the
// guess, TMDB's /find of ani.zip's IMDb id decides. With no link, no key or a
// refused one, it shows AniList's own details and why; an outage fails the
// load. Its cases run over both stand-ins, the AniList stand-in linked to the
// TMDB stand-in's ids, one AniList title a case, so that none waits out
// AniList's gap.
//
// Task 3K-4a (Rulings 3K-7 and 3K-8; Review Focus 2 and 3): a TMDB series'
// season, asked of TMDB's season with a token the call's scope cancels, its
// episodes each keyed by its history key; any other title is refused before
// anything is asked, and a cancelled scope asks nothing.
//
// Task 3K-3's fix round (Rulings 3K-29 and 3K-30): TMDB's check's edges past
// the stand-ins' own answers, with the app's HTTP client rigged at its front
// (`_rig`); a cancel while each AniList call is on its way; AniList's client,
// and a season's, built again between two calls; and a TMDB title's item
// with no `syncData`.
//
// Plan 3F (Task 3F-5; Rulings 3F-5, 3F-35 and 3K-14): 3K's gate, over both
// stand-ins. An AniList film opens as its TMDB film with its AniList id; an
// entry linked to a series of two seasons, as every stand-in series has,
// opens with none, as that series opens from anywhere, and so does an OVA
// TMDB's /find names a film for. TMDB's 403 that is no bot check opens the
// title from AniList's own details, marked tmdbUnreachable, while an outage,
// a 5xx or no answer at all, still fails the load as TmdbOffline.
//
// Every key is made up: none is a real key, and none is printed.
import 'dart:async' show Completer, runZonedGuarded, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode, utf8;
import 'dart:io' show InternetAddress, ServerSocket;
import 'dart:typed_data' show Uint8List;

import 'package:dio/dio.dart'
    show
        Headers,
        InterceptorsWrapper,
        RequestInterceptorHandler,
        RequestOptions,
        Response;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        Episode,
        MultimediaContentType,
        TmdbConfig,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AniListEndpoints,
        AniListNotFound,
        AniListOffline,
        MetadataCancelled,
        Preferences,
        TmdbBlocked,
        TmdbEndpoints,
        TmdbFailure,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRefused;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show AniListStandIn, TmdbStandIn;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show
        aniListClientProvider,
        aniListEndpointsProvider,
        tmdbClientProvider,
        tmdbEndpointsProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' as talker_api show LogLevel;

import '../../features/title/support/sources_fakes.dart'
    show aniListLoaded, tmdbEpisodesAt, tmdbLoaded;
import '../../features/title/support/title_fakes.dart' show loadedTitle, viewOf;
import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';
import '../../support/test_logging.dart';

/// The one key the stand-in takes, set as the person's: made up, never a
/// real key.
const _key = 'stand-in-key-3k2';

/// What a page passes `load` for a TMDB title: ready, with no provider and no
/// add-on.
const _ready = ResolutionReady();

/// `TmdbConfig` with neither the person's key nor Nuvio's.
void _forgetKeys() {
  TmdbConfig.setUserApiKey(null);
  TmdbConfig.setNuvioApiKey(null);
}

/// The endpoints of [standIn], as a suite gives them to the client.
TmdbEndpoints _endpointsOf(TmdbStandIn standIn) =>
    TmdbEndpoints(api: '${standIn.api}', images: '${standIn.images}');

/// A key the TMDB stand-in refuses, set as the person's: made up too.
const _refusedKey = 'not-the-stand-in-key';

/// TMDB's stand-in's series 1001 as its page loads it, with seasons 1 and 2:
/// the series fixture (`tmdbLoaded`).
final _series = tmdbLoaded(
  kind: TmdbKind.tv,
  id: 1001,
  title: 'Stand-in Series 1001',
  imdbId: 'tt910001001',
  seasons: const [1, 2],
);

/// The TMDB stand-in's ids the AniList stand-in maps its titles to, by
/// AniList id: series 1001 for titles 1, 6 and 11; series 99999, which the
/// TMDB stand-in lacks, for 2 and 19; film 4 for 4; none for any other.
int? _tmdbIdOf(int anilistId) => switch (anilistId) {
  1 || 6 || 11 => 1001,
  2 || 19 => 99999,
  4 => 4,
  _ => null,
};

/// The IMDb ids ani.zip gives, by AniList id: series 1001's for title 1,
/// film 4's for 4, film 1's for 11 and 19, and `tt0000000`, which TMDB knows
/// nothing of, for 6; none for any other.
String? _imdbIdOf(int anilistId) => switch (anilistId) {
  1 => 'tt910001001',
  4 => 'tt900000004',
  6 => 'tt0000000',
  11 || 19 => 'tt900000001',
  _ => null,
};

/// The operation a GraphQL request's [body] names, and its variables.
({String? operation, Object? variables}) _graphQlOf(String body) {
  final json = jsonDecode(body) as Map<String, dynamic>;
  return (
    operation: RegExp(r'query (\w+)')
        .firstMatch(json['query'] as String)
        ?.group(1),
    variables: json['variables'],
  );
}

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Rigs [container]'s HTTP client at its front, as the first of
/// skyDioProvider's client's interceptors, ahead of coalescing, the HTTP
/// cache and the socket (Task 3K-3's fix round, from its review's probes).
///
/// It gives the path of each request the clients make, those the cache
/// answers among them, and not coalescing's own call, sent again marked
/// internal. By path, it answers [answers]' requests itself, as TMDB would
/// with that JSON; holds [hold]'s requests for their time before they go on,
/// calling [whenHeld] as one arrives, before its hold starts; rewrites the
/// data of [rewrite]'s answers; and calls [afterAnswer] or [afterFailure]
/// once a request has its answer or its failure.
List<String> _rig(
  ProviderContainer container, {
  Map<String, Object?> answers = const {},
  Map<String, Duration> hold = const {},
  Map<String, void Function()> whenHeld = const {},
  Map<String, Object? Function(Object? data)> rewrite = const {},
  Map<String, void Function()> afterAnswer = const {},
  Map<String, void Function()> afterFailure = const {},
}) {
  final made = <String>[];
  container
      .read(skyDioProvider)
      .interceptors
      .insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final path = options.uri.path;
            if (options.extra[SkyNetExtra.internal] != true) made.add(path);
            if (answers.containsKey(path)) {
              handler.resolve(
                Response<Object?>(
                  requestOptions: options,
                  statusCode: 200,
                  data: answers[path],
                  headers: Headers.fromMap({
                    Headers.contentTypeHeader: [Headers.jsonContentType],
                  }),
                ),
              );
            } else if (hold[path] case final time?) {
              whenHeld[path]?.call();
              unawaited(
                Future<void>.delayed(time).then((_) => handler.next(options)),
              );
            } else {
              handler.next(options);
            }
          },
          onResponse: (response, handler) {
            final path = response.requestOptions.uri.path;
            if (rewrite[path] case final change?) {
              response.data = change(response.data);
            }
            afterAnswer[path]?.call();
            handler.next(response);
          },
          onError: (error, handler) {
            afterFailure[error.requestOptions.uri.path]?.call();
            handler.next(error);
          },
        ),
      );
  return made;
}

/// The paths of [made] that ask TMDB.
List<String> _tmdbPaths(List<String> made) => [
  for (final path in made)
    if (path.startsWith('/3/')) path,
];

/// TMDB's `/find` answer naming the films [films] and the series [series],
/// in that order, as TMDB lists them.
Map<String, Object?> _found({
  List<int> films = const [],
  List<int> series = const [],
}) => {
  'movie_results': [
    for (final id in films) {'id': id, 'title': 'Stand-in Film $id'},
  ],
  'person_results': const <Object?>[],
  'tv_results': [
    for (final id in series) {'id': id, 'name': 'Stand-in Series $id'},
  ],
  'tv_episode_results': const <Object?>[],
  'tv_season_results': const <Object?>[],
};

/// A title's details as TMDB answered them, [data], without any IMDb id:
/// neither `external_ids`' nor a film's own. [data] is as the client gets
/// it, decoded or not.
Object? _withoutImdbId(Object? data) {
  final details = switch (data) {
    final String text => jsonDecode(text) as Map<String, dynamic>,
    final List<int> bytes =>
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
    final Map<String, dynamic> map => Map<String, dynamic>.of(map),
    _ => throw StateError('details of type ${data.runtimeType}'),
  };
  final ids = Map<String, dynamic>.of(
    details['external_ids'] as Map<String, dynamic>,
  )..remove('imdb_id');
  details
    ..['external_ids'] = ids
    ..remove('imdb_id');
  return switch (data) {
    String() => jsonEncode(details),
    List<int>() => Uint8List.fromList(utf8.encode(jsonEncode(details))),
    _ => details,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TMDB', () {
    late TmdbStandIn tmdb;
    late RecordingClearanceHook hook;
    late Preferences prefs;

    setUp(() async {
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() => debugPrint = printing);
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      // flutter_test answers every HttpClient's request with a 400 once its
      // binding is up: the client gets real sockets, the loopback's alone.
      holdSocketsToLoopback();
      prefs = await testPreferences();
      _forgetKeys();
      addTearDown(_forgetKeys);
      tmdb = await TmdbStandIn.start(key: _key);
      addTearDown(tmdb.close);
      hook = RecordingClearanceHook();
      TmdbConfig.setUserApiKey(_key);
    });

    /// The app's title service over [tmdb], as the app's providers build it.
    TitleService service() => metadataContainer(
      preferences: prefs,
      tmdb: tmdb,
      hook: hook,
    ).read(titleServiceProvider);

    /// Each request the stand-in answered, by its path and status.
    List<String> asked(TmdbStandIn standIn) => [
      for (final request in standIn.requests)
        '${request.path} ${request.status}',
    ];

    test(
      'resolve: a TMDB title is ready at once, and off under safe start',
      () {
        final titles = service();
        for (final target in const [
          TmdbTitle(TmdbKind.movie, 1),
          TmdbTitle(TmdbKind.tv, 1001, name: 'Stand-in Series 1001'),
        ]) {
          expect(
            titles.resolve(target, viewOf(const [])),
            const ResolutionReady(),
            reason: '$target',
          );
          // At once: a Stremio add-on row still pending is no reason to wait,
          // since its details need no extension.
          expect(
            titles.resolve(target, viewOf(const [], stremioPending: true)),
            const ResolutionReady(),
            reason: '$target, a Stremio row pending',
          );
          expect(
            titles.resolve(
              target,
              const SearchableProviders([], safeStart: true),
            ),
            const ResolutionOff(),
            reason: '$target, under safe start',
          );
        }
        expect(tmdb.requests, isEmpty, reason: 'resolve asks nothing');
      },
    );

    test('load: film 1, keyed tmdb:movie:1, with its IMDb id and art, and no '
        'episodes', () async {
      final loaded = await service().load(
        const TmdbTitle(TmdbKind.movie, 1, name: 'Stand-in Film 1'),
        _ready,
        scope: CallScope(),
      );
      final item = loaded!.item;
      expect(item.title, 'Stand-in Film 1');
      expect(item.url, 'tmdb:movie:1');
      expect(item.imdbId, 'tt900000001');
      expect(item.tmdbId, 1);
      expect(item.source, 'tmdb');
      expect(item.contentType, MultimediaContentType.movie);
      expect(item.provider, isNull);
      expect(item.episodes, isNull);
      // No AniList id for the player's skip lookup: a TMDB title's own load
      // gives none (Ruling 3K-9 gives one to an AniList title's alone).
      expect(item.syncData, isNull);
      // Its art is on the stand-in's images root, and holds no key.
      expect(item.posterUrl, '${tmdb.images}/w500/poster/m1.png');
      expect(item.bannerUrl, '${tmdb.images}/w1280/backdrop/m1.png');
      expect(item.logoUrl, startsWith('${tmdb.images}/w500/logo/'));
      for (final art in [item.posterUrl, item.bannerUrl!, item.logoUrl!]) {
        expect(art.contains('api_key'), isFalse, reason: art);
      }
      expect(loaded.origin, const TmdbOrigin(kind: TmdbKind.movie, id: 1));
      expect(asked(tmdb), ['/3/movie/1 200']);
    });

    test(
      'load: series 1001 and its seasons 1 and 2, with no episode in the item',
      () async {
        final loaded = await service().load(
          const TmdbTitle(TmdbKind.tv, 1001),
          _ready,
          scope: CallScope(),
        );
        expect(
          loaded!.origin,
          const TmdbOrigin(kind: TmdbKind.tv, id: 1001, seasons: [1, 2]),
        );
        final item = loaded.item;
        expect(item.contentType, MultimediaContentType.series);
        expect(item.title, 'Stand-in Series 1001');
        expect(item.url, 'tmdb:tv:1001');
        expect(item.imdbId, 'tt910001001');
        expect(item.tmdbId, 1001);
        expect(item.episodes, isNull);
        expect(item.syncData, isNull);
        // The details alone: no season is asked until the page picks one.
        expect(asked(tmdb), ['/3/tv/1001 200']);
      },
    );

    test("in English the page is asked for once, in en-US", () async {
      final container = metadataContainer(
        preferences: prefs,
        tmdb: tmdb,
        hook: hook,
      );
      await container
          .read(titleServiceProvider)
          .load(const TmdbTitle(TmdbKind.movie, 1), _ready, scope: CallScope());
      final details = tmdb.requests.single;
      expect(details.path, '/3/movie/1');
      expect(details.query['language'], 'en-US');
      // The details in English, the answer 3H's posters share, are asked for
      // beside it in any other language: title_service_languages_test.dart.
    });

    test('the TMDB client is read at each call: built again on a second '
        'stand-in, the next load reaches the second', () async {
      final second = await TmdbStandIn.start(key: _key);
      addTearDown(second.close);
      var endpoints = _endpointsOf(tmdb);
      final container = metadataContainer(
        preferences: prefs,
        hook: hook,
        overrides: [tmdbEndpointsProvider.overrideWith((ref) => endpoints)],
      );
      // Read once, before both loads, and both go through it: it passes
      // only by reading its client at each call.
      final service = container.read(titleServiceProvider);

      final first = await service.load(
        const TmdbTitle(TmdbKind.movie, 1),
        _ready,
        scope: CallScope(),
      );
      expect(first!.item.url, 'tmdb:movie:1');
      // A season asked before the rebuild goes to the first stand-in.
      await service.episodes(_series, 1, scope: CallScope());
      expect(asked(tmdb), ['/3/movie/1 200', '/3/tv/1001/season/1 200']);
      final firstClient = container.read(tmdbClientProvider);

      endpoints = _endpointsOf(second);
      container.invalidate(tmdbEndpointsProvider);
      final next = await service.load(
        const TmdbTitle(TmdbKind.movie, 2),
        _ready,
        scope: CallScope(),
      );
      expect(next!.item.url, 'tmdb:movie:2');
      expect(next.item.posterUrl, '${second.images}/w500/poster/m2.png');
      // And one asked after it, to the second: a season reads its client at
      // each call too (Ruling 3K-30), the same season, which the first's
      // answer, still in the cache, can't stand in for.
      final season = await service.episodes(_series, 1, scope: CallScope());
      expect(
        season.first.posterUrl,
        '${second.images}/w300/still/t1001s1e1.png',
      );
      expect(asked(second), ['/3/movie/2 200', '/3/tv/1001/season/1 200']);
      expect(asked(tmdb), [
        '/3/movie/1 200',
        '/3/tv/1001/season/1 200',
      ], reason: 'the first gains none');
      // The client was built again, and the service was not.
      expect(container.read(tmdbClientProvider), isNot(same(firstClient)));
      expect(container.read(titleServiceProvider), same(service));
    });

    test(
      'with no key, a TMDB title is TmdbNoKey, and nothing is asked',
      () async {
        _forgetKeys();
        // The build's key comes only from the TMDB_API_KEY define, which a
        // test run is never given: compared as a truth value, so a run given
        // a real key fails here without printing it or sending it.
        expect(
          TmdbConfig.buildTimeApiKey.isEmpty,
          isTrue,
          reason: 'a test run is given no TMDB_API_KEY',
        );
        final titles = service();
        for (final target in const [
          TmdbTitle(TmdbKind.movie, 1),
          TmdbTitle(TmdbKind.tv, 1001),
        ]) {
          await expectLater(
            titles.load(target, _ready, scope: CallScope()),
            throwsA(isA<TmdbNoKey>()),
            reason: '$target',
          );
        }
        expect(tmdb.requests, isEmpty);
        // No key is no failure to tell of: nothing is logged.
        expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
      },
    );

    test('a title TMDB lacks is TmdbNotFound', () async {
      await expectLater(
        service().load(
          const TmdbTitle(TmdbKind.movie, 999),
          _ready,
          scope: CallScope(),
        ),
        throwsA(isA<TmdbNotFound>()),
      );
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: page failed (notFound)',
      ]);
    });

    test('a cancelled scope asks TMDB nothing', () async {
      final scope = CallScope()..cancel();
      await expectLater(
        service().load(
          const TmdbTitle(TmdbKind.movie, 1),
          _ready,
          scope: scope,
        ),
        throwsA(isA<MetadataCancelled>()),
      );
      expect(tmdb.requests, isEmpty);
      expect(scope.debugChildCount, 0);
      // A cancel is no failure: nothing is logged.
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    test('a failure logs its kind alone, and no item, origin or failure holds '
        'the key', () async {
      final titles = service();
      tmdb.failNext(401);
      TmdbFailure? failure;
      try {
        await titles.load(
          const TmdbTitle(TmdbKind.movie, 1),
          _ready,
          scope: CallScope(),
        );
      } on TmdbFailure catch (refused) {
        failure = refused;
      }
      expect(failure, isA<TmdbRefused>());
      final loaded = await titles.load(
        const TmdbTitle(TmdbKind.movie, 1),
        _ready,
        scope: CallScope(),
      );
      expect(loaded, isNotNull);
      expect(asked(tmdb), ['/3/movie/1 401', '/3/movie/1 200']);

      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: page failed (refused)',
      ]);
      expectLogHoldsNone([_key, 'api_key']);
      // Read as truth values, so that a failure prints no key.
      for (final (what, text) in [
        ('the failure', '$failure'),
        ('the loaded title', '$loaded'),
        ('the origin', '${loaded!.origin}'),
        ('the item', jsonEncode(loaded.item.toJson())),
      ]) {
        expect(text.contains(_key), isFalse, reason: '$what holds the key');
        expect(text.contains('api_key'), isFalse, reason: what);
      }
    });

    test(
      "episodes: series 1001's season 2, each keyed tmdb:tv:1001:2:<n>",
      () async {
        final scope = CallScope();
        final episodes = await service().episodes(_series, 2, scope: scope);
        expect(
          [for (final episode in episodes) episode.url],
          ['tmdb:tv:1001:2:1', 'tmdb:tv:1001:2:2', 'tmdb:tv:1001:2:3'],
        );
        expect(
          [for (final episode in episodes) episode.name],
          ['Stand-in Episode 1', 'Stand-in Episode 2', 'Stand-in Episode 3'],
        );
        expect([for (final episode in episodes) episode.season], [2, 2, 2]);
        expect([for (final episode in episodes) episode.episode], [1, 2, 3]);
        // As the page's tests have them (`tmdbEpisodesAt`): by every field
        // an episode is compared by, its key, season and number, and by its
        // name.
        final fixture = tmdbEpisodesAt(1001, 2, 3);
        expect(episodes, fixture);
        expect(
          [for (final episode in fixture) episode.name],
          [for (final episode in episodes) episode.name],
        );
        // Neither changes in place, so a page builds a new list in its tests
        // as in the app (Ruling 3K-31; 3K-4a's review, Minor 2).
        final more = Episode(
          name: 'Stand-in Episode 4',
          url: 'tmdb:tv:1001:2:4',
          season: 2,
          episode: 4,
        );
        expect(() => episodes.add(more), throwsUnsupportedError);
        expect(() => fixture.add(more), throwsUnsupportedError);
        // Each with its still, on the stand-in's images root, its air date,
        // the stand-in's a week apart, and its overview.
        expect(
          [for (final episode in episodes) episode.posterUrl],
          [
            for (var n = 1; n <= 3; n++)
              '${tmdb.images}/w300/still/t1001s2e$n.png',
          ],
        );
        expect(
          [for (final episode in episodes) episode.airedAt],
          [
            DateTime.utc(2008, 6, 12),
            DateTime.utc(2008, 6, 19),
            DateTime.utc(2008, 6, 26),
          ],
        );
        expect(
          episodes.first.description,
          'Episode 1 of Stand-in Series 1001, made up.',
        );
        // That season alone, asked once, with the client's defaults.
        expect(asked(tmdb), ['/3/tv/1001/season/2 200']);
        expect(tmdb.requests.single.query['language'], 'en-US');
        // The call keeps nothing on the page's scope once it is over.
        expect(scope.debugChildCount, 0);
        // No episode holds the key: read as truth values, so that a failure
        // prints none.
        for (final episode in episodes) {
          final text = jsonEncode(episode.toJson());
          expect(text.contains(_key), isFalse, reason: 'an episode holds it');
          expect(text.contains('api_key'), isFalse, reason: episode.url);
        }
        expectLogHoldsNone([_key, 'api_key']);
      },
    );

    test('episodes refuses a title that is no TMDB series', () async {
      final titles = service();
      for (final (what, title) in [
        ('TMDB film 1', tmdbLoaded()),
        ("a provider's title", loadedTitle()),
        ("an AniList title shown from AniList's own details", aniListLoaded()),
      ]) {
        final scope = CallScope();
        await expectLater(
          () => titles.episodes(title, 1, scope: scope),
          throwsArgumentError,
          reason: what,
        );
        expect(scope.debugChildCount, 0, reason: what);
      }
      // Refused before anything is asked: no request, and no failure logged.
      expect(tmdb.requests, isEmpty);
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    test('episodes: a cancelled scope asks TMDB nothing', () async {
      final container = metadataContainer(
        preferences: prefs,
        tmdb: tmdb,
        hook: hook,
      );
      final titles = container.read(titleServiceProvider);
      final before = asked(tmdb);
      final cancelled = CallScope()..cancel();
      await expectLater(
        titles.episodes(_series, 1, scope: cancelled),
        throwsA(isA<MetadataCancelled>()),
      );
      expect(asked(tmdb), before);
      expect(cancelled.debugChildCount, 0);

      // A scope cancelled while its request waits to go out: the cancel
      // reaches the request's own token, so TMDB is asked nothing either.
      // The first of skyDioProvider's client's interceptors holds the call's
      // first request, ahead of the coalescing, the cache and the socket.
      final held = Completer<(RequestOptions, RequestInterceptorHandler)>();
      container
          .read(skyDioProvider)
          .interceptors
          .insert(
            0,
            InterceptorsWrapper(
              onRequest: (options, handler) {
                if (!held.isCompleted &&
                    options.extra[SkyNetExtra.internal] != true) {
                  held.complete((options, handler));
                } else {
                  handler.next(options);
                }
              },
            ),
          );
      final scope = CallScope();
      // Listened to at once, so that its failure is never uncaught.
      final failure = titles
          .episodes(_series, 1, scope: scope)
          .then<Object?>((_) => null, onError: (Object error) => error);
      // The request held, or the call's end, should it ask nothing.
      final first = await Future.any<Object?>([held.future, failure]);
      if (first is! (RequestOptions, RequestInterceptorHandler)) {
        fail('the call ended, asking nothing: $first');
      }
      final (request, handler) = first;
      expect(request.uri.path, '/3/tv/1001/season/1');
      expect(scope.debugChildCount, 1, reason: "the request's token's watch");
      scope.cancel();
      await pumpEventQueue();
      expect(
        request.cancelToken?.isCancelled,
        isTrue,
        reason: "the scope's cancel reached the request",
      );
      // Let go: a cancelled request goes nowhere.
      handler.next(request);
      expect(await failure, isA<MetadataCancelled>());
      expect(asked(tmdb), before);
      // A cancel is no failure: nothing is logged.
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    // Task 3K-3's fix round (Ruling 3K-31; 3K-4a's review, Minor 1): a
    // season's failure reaches the page as its failure, with Retry, never as
    // an empty season, which would read "No episodes found".

    test('episodes: a season TMDB lacks fails as TmdbNotFound, logged once by '
        'its kind, and leaves the scope clean', () async {
      final scope = CallScope();
      await expectLater(
        service().episodes(_series, 3, scope: scope),
        throwsA(isA<TmdbNotFound>()),
      );
      // The stand-in has no route for season 3: the server underneath answers
      // 404, and records nothing.
      expect(tmdb.requests, isEmpty);
      expect(scope.debugChildCount, 0);
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: season failed (notFound)',
      ]);
      expectLogHoldsNone([_key, 'api_key']);
    });

    test(
      'episodes: with no key a season is TmdbNoKey, asking nothing, and with '
      'a refused key TmdbRefused',
      () async {
        _forgetKeys();
        // Compared as a truth value, so a run given a real key fails here
        // without printing it or sending it.
        expect(
          TmdbConfig.buildTimeApiKey.isEmpty,
          isTrue,
          reason: 'a test run is given no TMDB_API_KEY',
        );
        final titles = service();
        await expectLater(
          titles.episodes(_series, 1, scope: CallScope()),
          throwsA(isA<TmdbNoKey>()),
        );
        expect(tmdb.requests, isEmpty);
        // No key is no failure to tell of: nothing is logged.
        expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);

        // The key refused, as when it changes between the details and a later
        // season.
        TmdbConfig.setUserApiKey(_refusedKey);
        await expectLater(
          titles.episodes(_series, 1, scope: CallScope()),
          throwsA(isA<TmdbRefused>()),
        );
        expect(asked(tmdb), ['/3/tv/1001/season/1 401']);
        expect(loggedMessages(talker_api.LogLevel.warning), [
          'tmdb: season failed (refused)',
        ]);
        expectLogHoldsNone([_refusedKey, _key, 'api_key']);
      },
    );
  });

  group('AniList', () {
    late TmdbStandIn tmdb;
    late AniListStandIn aniList;
    late RecordingClearanceHook hook;
    late Preferences prefs;

    setUp(() async {
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() => debugPrint = printing);
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      holdSocketsToLoopback();
      prefs = await testPreferences();
      _forgetKeys();
      addTearDown(_forgetKeys);
      tmdb = await TmdbStandIn.start(key: _key);
      addTearDown(tmdb.close);
      aniList = await AniListStandIn.start(
        tmdbIdOf: _tmdbIdOf,
        imdbIdOf: _imdbIdOf,
      );
      addTearDown(aniList.close);
      hook = RecordingClearanceHook();
      TmdbConfig.setUserApiKey(_key);
    });

    /// The app's providers over both stand-ins: a container of its own, so
    /// clients of their own, whose AniList queue is fresh.
    ProviderContainer app() => metadataContainer(
      preferences: prefs,
      tmdb: tmdb,
      aniList: aniList,
      hook: hook,
    );

    /// The app's title service over both stand-ins, as the app's providers
    /// build it, in a container of its own ([app]).
    TitleService service() => app().read(titleServiceProvider);

    /// The AniList title [id], loaded with a scope of its own.
    Future<LoadedTitle> load(int id) async =>
        (await service().load(AniListTitle(id), _ready, scope: CallScope()))!;

    /// The AniList title [id], loaded by [container]'s title service, under
    /// [scope], or a scope of its own.
    Future<LoadedTitle> loadIn(
      ProviderContainer container,
      int id, {
      CallScope? scope,
    }) async => (await container
        .read(titleServiceProvider)
        .load(AniListTitle(id), _ready, scope: scope ?? CallScope()))!;

    /// The path of each request the TMDB stand-in answered.
    List<String> tmdbAsked() => [
      for (final request in tmdb.requests) request.path,
    ];

    /// Each request the AniList stand-in answered, by its method, path and
    /// status.
    List<String> aniListAsked() => [
      for (final request in aniList.requests)
        '${request.method} ${request.path} ${request.status}',
    ];

    test('an AniList series opens as its TMDB series: mapped by ani.zip, its '
        "kind from AniList's format, its IMDb id agreeing", () async {
      // Ready at once, and off under safe start, as a TMDB title is: its
      // details need no extension (Ruling 3K-5).
      final titles = service();
      for (final view in [
        viewOf(const []),
        viewOf(const [], stremioPending: true),
      ]) {
        expect(
          titles.resolve(const AniListTitle(1), view),
          const ResolutionReady(),
        );
      }
      expect(
        titles.resolve(
          const AniListTitle(1),
          const SearchableProviders([], safeStart: true),
        ),
        const ResolutionOff(),
      );
      expect(aniList.requests, isEmpty, reason: 'resolve asks nothing');

      // Title 1 is a TV series, mapped to series 1001, with series 1001's
      // own IMDb id.
      final loaded = await load(1);
      final item = loaded.item;
      expect(item.url, 'tmdb:tv:1001');
      expect(item.title, 'Stand-in Series 1001');
      // Its two regular seasons fail 3K's gate: no AniList id, as the
      // series opens from anywhere (plan 3F, Ruling 3F-5).
      expect(item.syncData, isNull);
      expect(item.contentType, MultimediaContentType.series);
      expect(item.tmdbId, 1001);
      expect(item.imdbId, 'tt910001001');
      expect(item.source, 'tmdb');
      expect(item.episodes, isNull);
      expect(
        loaded.origin,
        const TmdbOrigin(kind: TmdbKind.tv, id: 1001, seasons: [1, 2]),
      );
      // The ids agree: TMDB is asked the guess's details alone, no /find.
      expect(tmdbAsked(), ['/3/tv/1001']);
    });

    test('an AniList film opens as its TMDB film', () async {
      // Title 4 is a MOVIE, mapped to film 4, with film 4's own IMDb id.
      final loaded = await load(4);
      expect(loaded.item.url, 'tmdb:movie:4');
      expect(loaded.item.title, 'Stand-in Film 4');
      expect(loaded.item.syncData, {'anilist': '4'});
      expect(loaded.item.contentType, MultimediaContentType.movie);
      expect(loaded.item.imdbId, 'tt900000004');
      expect(loaded.origin, const TmdbOrigin(kind: TmdbKind.movie, id: 4));
      expect(tmdbAsked(), ['/3/movie/4']);

      // With no IMDb id from ani.zip to check it by, the guess opens
      // unconfirmed, asking no /find (Ruling 3K-9's cost): from an AniList
      // stand-in of its own, which maps title 4 to film 4 and gives no IMDb
      // id, through a container and an AniList client of their own.
      final unchecked = await AniListStandIn.start(
        tmdbIdOf: (id) => id == 4 ? 4 : null,
        imdbIdOf: (id) => null,
      );
      addTearDown(unchecked.close);
      final alone =
          await metadataContainer(
                preferences: prefs,
                tmdb: tmdb,
                aniList: unchecked,
                hook: hook,
              )
              .read(titleServiceProvider)
              .load(const AniListTitle(4), _ready, scope: CallScope());
      expect(alone!.item.url, 'tmdb:movie:4');
      expect(alone.item.syncData, {'anilist': '4'});
      expect(alone.item.imdbId, 'tt900000004');
      expect(tmdbAsked(), ['/3/movie/4', '/3/movie/4']);
    });

    test(
      "a format that guesses wrong opens the title TMDB's /find names",
      () async {
        // Title 11 is an OVA, so a series is guessed: series 1001, whose own
        // IMDb id is not ani.zip's, film 1's.
        final loaded = await load(11);
        expect(loaded.item.url, 'tmdb:movie:1');
        expect(loaded.item.title, 'Stand-in Film 1');
        // An OVA of 6 episodes fails 3K's gate for a film: no AniList id
        // (plan 3F, Ruling 3F-5; Ruling 3F-33, M21).
        expect(loaded.item.syncData, isNull);
        expect(loaded.item.imdbId, 'tt900000001');
        expect(loaded.origin, const TmdbOrigin(kind: TmdbKind.movie, id: 1));
        expect(tmdbAsked(), [
          '/3/tv/1001',
          '/3/find/tt900000001',
          '/3/movie/1',
        ]);
        // Found by ani.zip's IMDb id, as an IMDb id.
        expect(tmdb.requests[1].query['external_source'], 'imdb_id');
      },
    );

    test("a disagreement /find can't place opens the guess, with TMDB's own "
        'IMDb id', () async {
      // Title 6 is an ONA, mapped to series 1001 with tt0000000, an IMDb id
      // TMDB knows nothing of: /find names no title.
      final container = app();
      // Every request the clients make, those the HTTP cache answers among
      // them (`_rig`).
      final made = _rig(container);
      final loaded = await loadIn(container, 6);
      expect(loaded.item.url, 'tmdb:tv:1001');
      expect(loaded.item.imdbId, 'tt910001001');
      // Two regular seasons fail 3K's gate: no AniList id (Ruling 3F-5).
      expect(loaded.item.syncData, isNull);
      expect(
        loaded.origin,
        const TmdbOrigin(kind: TmdbKind.tv, id: 1001, seasons: [1, 2]),
      );
      expect(tmdbAsked(), ['/3/tv/1001', '/3/find/tt0000000']);
      // The guess opens as it loaded, with no second load, not even one the
      // HTTP cache would answer: its answer may not be stored yet (R3).
      expect(_tmdbPaths(made), ['/3/tv/1001', '/3/find/tt0000000']);
    });

    test("a title ani.zip maps to nothing shows AniList's own details, not "
        'linked, and asks TMDB nothing', () async {
      final loaded = await load(3);
      expect(loaded.item.url, 'anilist:3');
      expect(loaded.item.title, 'Stand-in Anime 3');
      expect(loaded.item.posterUrl, '${aniList.graphQl}cover/3.png');
      expect(loaded.item.contentType, MultimediaContentType.anime);
      // Nothing to play it by.
      expect(loaded.item.tmdbId, isNull);
      expect(loaded.item.imdbId, isNull);
      expect(loaded.item.syncData, isNull);
      expect(
        loaded.origin,
        const AniListOrigin(id: 3, why: AniListNoSources.notLinked),
      );
      expect(tmdb.requests, isEmpty);
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    test('a mapping TMDB lacks is not linked either', () async {
      // Title 2 is an ONA, mapped to series 99999, which TMDB lacks, with no
      // IMDb id from ani.zip to place it by.
      final loaded = await load(2);
      expect(loaded.item.url, 'anilist:2');
      expect(
        loaded.origin,
        const AniListOrigin(id: 2, why: AniListNoSources.notLinked),
      );
      // The guess was asked: its 404 is the server's own, which the
      // stand-in doesn't record. No /find followed.
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: page failed (notFound)',
      ]);
      expect(tmdbAsked(), isEmpty);

      // Not found is not linked; TMDB failing otherwise is the load's
      // failure, never "not linked" (Ruling 3K-9). Title 1's guess, series
      // 1001, met three 503s, through a client of its own.
      tmdb.failNext(503, times: 3);
      await expectLater(
        service().load(const AniListTitle(1), _ready, scope: CallScope()),
        throwsA(isA<TmdbOffline>()),
      );
      expect(
        [for (final request in tmdb.requests) request.status],
        [503, 503, 503],
      );
    });

    test("a guess TMDB lacks, with an IMDb id from ani.zip, opens the title "
        "TMDB's /find names", () async {
      // Title 19 is an OVA, guessed series 99999, which TMDB lacks; ani.zip's
      // IMDb id is film 1's.
      final loaded = await load(19);
      expect(loaded.item.url, 'tmdb:movie:1');
      // An OVA of 6 episodes fails 3K's gate for a film: no AniList id
      // (plan 3F, Ruling 3F-5; Ruling 3F-33, M21).
      expect(loaded.item.syncData, isNull);
      expect(loaded.origin, const TmdbOrigin(kind: TmdbKind.movie, id: 1));
      // The guess's 404 is the server's own, which the log doesn't record.
      expect(tmdbAsked(), ['/3/find/tt900000001', '/3/movie/1']);
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: page failed (notFound)',
      ]);
    });

    test("with no TMDB key, a mapped title shows AniList's own details, "
        'needing a key, and asks TMDB nothing', () async {
      _forgetKeys();
      // The build's key comes only from the TMDB_API_KEY define, which a
      // test run is never given: compared as a truth value, so a run given a
      // real key fails here without printing it or sending it.
      expect(
        TmdbConfig.buildTimeApiKey.isEmpty,
        isTrue,
        reason: 'a test run is given no TMDB_API_KEY',
      );
      final loaded = await load(1);
      expect(loaded.item.url, 'anilist:1');
      expect(loaded.item.title, 'Stand-in Anime 1');
      expect(
        loaded.origin,
        const AniListOrigin(id: 1, why: AniListNoSources.needsTmdbKey),
      );
      expect(tmdb.requests, isEmpty);
      // No key is no failure to tell of: nothing is logged.
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    test("a key TMDB refuses shows AniList's own details, refused", () async {
      TmdbConfig.setUserApiKey(_refusedKey);
      final loaded = await load(1);
      expect(loaded.item.url, 'anilist:1');
      expect(
        loaded.origin,
        const AniListOrigin(id: 1, why: AniListNoSources.tmdbKeyRefused),
      );
      expect(
        [for (final request in tmdb.requests) request.status],
        [401],
        reason: 'the guess, asked once',
      );
      expect(tmdbAsked(), ['/3/tv/1001']);
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: page failed (refused)',
      ]);
      expectLogHoldsNone([_refusedKey, _key, 'api_key']);
      // Read as a truth value, so that a failure prints no key.
      final text = '$loaded ${jsonEncode(loaded.item.toJson())}';
      expect(text.contains(_refusedKey), isFalse);
    });

    test(
      "AniList's details and ani.zip's mapping are each asked once",
      () async {
        await load(1);
        // At once, each through its own queue: in either order.
        expect(
          aniListAsked(),
          unorderedEquals(['POST / 200', 'GET /mappings 200']),
        );
        final details = aniList.requests.singleWhere(
          (request) => request.method == 'POST',
        );
        final graphQl = _graphQlOf(details.body!);
        expect(graphQl.operation, 'Details');
        expect(graphQl.variables, {'id': 1});
        final mapping = aniList.requests.singleWhere(
          (request) => request.method == 'GET',
        );
        expect(mapping.query, {'anilist_id': '1'});
      },
    );

    test("AniList failing fails the load as AniList's failure", () async {
      // A title past the stand-in's catalogue, which ani.zip maps to nothing:
      // no failure of ani.zip's.
      await expectLater(
        service().load(const AniListTitle(999), _ready, scope: CallScope()),
        throwsA(isA<AniListNotFound>()),
      );
      expect(
        aniListAsked(),
        unorderedEquals(['POST / 404', 'GET /mappings 404']),
      );
      expect(tmdb.requests, isEmpty);
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'anilist: details failed (notFound)',
      ]);
    });

    test('ani.zip failing fails the load, never as unlinked', () async {
      final container = metadataContainer(
        preferences: prefs,
        tmdb: tmdb,
        aniList: aniList,
        hook: hook,
      );
      // Title 1's details first, straight from the client, so the load reads
      // them from its memo and only ani.zip's mapping is asked: it takes the
      // three failures, each try's.
      await container.read(aniListClientProvider).details(1);
      aniList.failNext(500, times: 3);
      await expectLater(
        container
            .read(titleServiceProvider)
            .load(const AniListTitle(1), _ready, scope: CallScope()),
        throwsA(isA<AniListOffline>()),
      );
      expect(aniListAsked(), [
        'POST / 200',
        'GET /mappings 500',
        'GET /mappings 500',
        'GET /mappings 500',
      ]);
      expect(tmdb.requests, isEmpty);
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'ani.zip: mapping failed (offline)',
      ]);
    });

    test("both calls failing fail the load by the details' failure, leaving no "
        'error uncaught', () async {
      // Three tries each, AniList's POST and ani.zip's GET, every one a 503.
      aniList.failNext(503, times: 6);
      final uncaught = <Object>[];
      Object? failure;
      await runZonedGuarded(() async {
        try {
          await service().load(
            const AniListTitle(1),
            _ready,
            scope: CallScope(),
          );
        } on Object catch (error) {
          failure = error;
        }
      }, (error, stackTrace) => uncaught.add(error));
      expect(failure, isA<AniListOffline>());
      // Both calls end, each logged once by its kind alone, and nothing of
      // either reaches the zone uncaught.
      await _until(
        () => loggedMessages(talker_api.LogLevel.warning).length >= 2,
      );
      await pumpEventQueue();
      expect(
        loggedMessages(talker_api.LogLevel.warning),
        unorderedEquals([
          'anilist: details failed (offline)',
          'ani.zip: mapping failed (offline)',
        ]),
      );
      expect(
        aniListAsked(),
        unorderedEquals([
          for (var i = 0; i < 3; i++) 'POST / 503',
          for (var i = 0; i < 3; i++) 'GET /mappings 503',
        ]),
      );
      expect(tmdb.requests, isEmpty);
      expect(uncaught, isEmpty);

      // The two failing apart: AniList's not found, ani.zip's offline, from
      // stand-ins of their own, so each takes only its own failures. The
      // load fails as the details do.
      final aniZip = await AniListStandIn.start();
      addTearDown(aniZip.close);
      aniZip.failNext(503, times: 3);
      final apart = metadataContainer(
        preferences: prefs,
        tmdb: tmdb,
        hook: hook,
        overrides: [
          aniListEndpointsProvider.overrideWithValue(
            AniListEndpoints(
              graphQl: '${aniList.graphQl}',
              aniZip: '${aniZip.aniZip}',
            ),
          ),
        ],
      );
      Object? first;
      await runZonedGuarded(() async {
        try {
          await apart
              .read(titleServiceProvider)
              .load(const AniListTitle(999), _ready, scope: CallScope());
        } on Object catch (error) {
          first = error;
        }
      }, (error, stackTrace) => uncaught.add(error));
      expect(first, isA<AniListNotFound>());
      await pumpEventQueue();
      expect(
        [for (final request in aniZip.requests) request.status],
        [503, 503, 503],
        reason: "ani.zip's mapping failed too",
      );
      expect(uncaught, isEmpty);

      // And the other way round in time: ani.zip refusing at once, its 403
      // not tried again, and AniList failing only after its three tries. The
      // load fails as the details do still, by their place, not their time.
      final refusing = await AniListStandIn.start();
      addTearDown(refusing.close);
      refusing.failNext(403);
      final mark = aniList.requests.length;
      aniList.failNext(503, times: 3);
      final reversed = metadataContainer(
        preferences: prefs,
        tmdb: tmdb,
        hook: hook,
        overrides: [
          aniListEndpointsProvider.overrideWithValue(
            AniListEndpoints(
              graphQl: '${aniList.graphQl}',
              aniZip: '${refusing.aniZip}',
            ),
          ),
        ],
      );
      Object? last;
      await runZonedGuarded(() async {
        try {
          await reversed
              .read(titleServiceProvider)
              .load(const AniListTitle(1), _ready, scope: CallScope());
        } on Object catch (error) {
          last = error;
        }
      }, (error, stackTrace) => uncaught.add(error));
      expect(last, isA<AniListOffline>());
      await pumpEventQueue();
      expect([for (final request in refusing.requests) request.status], [403]);
      expect(
        [for (final request in aniList.requests.skip(mark)) request.status],
        [503, 503, 503],
      );
      expect(uncaught, isEmpty);
    });

    test('a cancelled scope asks AniList and ani.zip nothing', () async {
      final scope = CallScope()..cancel();
      await expectLater(
        service().load(const AniListTitle(1), _ready, scope: scope),
        throwsA(isA<MetadataCancelled>()),
      );
      expect(aniList.requests, isEmpty);
      expect(tmdb.requests, isEmpty);
      expect(scope.debugChildCount, 0);
      // A cancel is no failure: nothing is logged.
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    // Task 3K-3's fix round (Ruling 3K-29): Ruling 3K-9's edges past the
    // brief's values, reached with the app's HTTP client rigged at its front
    // (`_rig`), as the task's review reached them; a cancel while a call is
    // on its way; and AniList's client built again between two loads.

    test("/find meeting no key shows AniList's own details, needing a key, "
        'whether the guess loaded or TMDB lacked it (R3)', () async {
      // The key goes once the guess has its answer: title 11's guess, series
      // 1001, loads, and title 19's, series 99999, is TMDB's 404 (R1).
      for (final (id, guess, loads) in [
        (11, '/3/tv/1001', true),
        (19, '/3/tv/99999', false),
      ]) {
        TmdbConfig.setUserApiKey(_key);
        final container = app();
        final made = _rig(
          container,
          afterAnswer: {if (loads) guess: _forgetKeys},
          afterFailure: {if (!loads) guess: _forgetKeys},
        );
        final loaded = await loadIn(container, id);
        expect(loaded.item.url, 'anilist:$id', reason: '$id');
        expect(
          loaded.origin,
          AniListOrigin(id: id, why: AniListNoSources.needsTmdbKey),
          reason: '$id',
        );
        // /find read no key, so it asked nothing.
        expect(_tmdbPaths(made), [guess], reason: '$id');
      }
    });

    test("/find meeting a refused key shows AniList's own details, refused, "
        'whether the guess loaded or TMDB lacked it (R3)', () async {
      void refuse() => TmdbConfig.setUserApiKey(_refusedKey);
      for (final (id, guess, loads) in [
        (11, '/3/tv/1001', true),
        (19, '/3/tv/99999', false),
      ]) {
        TmdbConfig.setUserApiKey(_key);
        final mark = tmdb.requests.length;
        final container = app();
        _rig(
          container,
          afterAnswer: {if (loads) guess: refuse},
          afterFailure: {if (!loads) guess: refuse},
        );
        final loaded = await loadIn(container, id);
        expect(
          loaded.origin,
          AniListOrigin(id: id, why: AniListNoSources.tmdbKeyRefused),
          reason: '$id',
        );
        // /find went with the refused key, and was answered 401. A guess
        // TMDB lacks is the server's own 404, which the stand-in doesn't
        // record.
        expect(
          [
            for (final request in tmdb.requests.skip(mark))
              '${request.path} ${request.status}',
          ],
          [if (loads) '$guess 200', '/3/find/tt900000001 401'],
          reason: '$id',
        );
      }
      expectLogHoldsNone([_refusedKey, _key, 'api_key']);
    });

    test('the title /find names, met with no key or a refused one, shows '
        "AniList's own details, needing a key or refused", () async {
      // Title 11's /find names film 1; the key goes, or is refused, once
      // /find has its answer, before film 1's load.
      for (final (change, why) in [
        (_forgetKeys, AniListNoSources.needsTmdbKey),
        (
          () => TmdbConfig.setUserApiKey(_refusedKey),
          AniListNoSources.tmdbKeyRefused,
        ),
      ]) {
        TmdbConfig.setUserApiKey(_key);
        final mark = tmdb.requests.length;
        final container = app();
        _rig(container, afterAnswer: {'/3/find/tt900000001': change});
        final loaded = await loadIn(container, 11);
        expect(
          loaded.origin,
          AniListOrigin(id: 11, why: why),
          reason: why.name,
        );
        expect(
          [
            for (final request in tmdb.requests.skip(mark))
              '${request.path} ${request.status}',
          ],
          [
            '/3/tv/1001 200',
            '/3/find/tt900000001 200',
            if (why == AniListNoSources.tmdbKeyRefused) '/3/movie/1 401',
          ],
          reason: why.name,
        );
      }
    });

    test('/find naming the guess opens the guess as it loaded, with no second '
        'load, or not linked when TMDB lacked it (R3)', () async {
      // Title 11's /find answered as naming its guess, series 1001: the guess
      // opens as it loaded, with TMDB's own IMDb id.
      final container = app();
      final made = _rig(
        container,
        answers: {
          '/3/find/tt900000001': _found(series: [1001]),
        },
      );
      final loaded = await loadIn(container, 11);
      expect(loaded.item.url, 'tmdb:tv:1001');
      expect(loaded.item.imdbId, 'tt910001001');
      // Two regular seasons fail 3K's gate: no AniList id (Ruling 3F-5).
      expect(loaded.item.syncData, isNull);
      expect(
        loaded.origin,
        const TmdbOrigin(kind: TmdbKind.tv, id: 1001, seasons: [1, 2]),
      );
      expect(_tmdbPaths(made), ['/3/tv/1001', '/3/find/tt900000001']);

      // Title 19's /find answered as naming its guess, series 99999, which
      // TMDB lacked: not linked, and the guess is not asked again.
      final lacking = app();
      final asked = _rig(
        lacking,
        answers: {
          '/3/find/tt900000001': _found(series: [99999]),
        },
      );
      final unlinked = await loadIn(lacking, 19);
      expect(
        unlinked.origin,
        const AniListOrigin(id: 19, why: AniListNoSources.notLinked),
      );
      expect(_tmdbPaths(asked), ['/3/tv/99999', '/3/find/tt900000001']);
    });

    test('a title /find names that TMDB lacks too is not linked', () async {
      // Title 11's /find answered as naming film 77777, which TMDB lacks.
      final container = app();
      final made = _rig(
        container,
        answers: {
          '/3/find/tt900000001': _found(films: [77777]),
        },
      );
      final loaded = await loadIn(container, 11);
      expect(loaded.item.url, 'anilist:11');
      expect(
        loaded.origin,
        const AniListOrigin(id: 11, why: AniListNoSources.notLinked),
      );
      expect(_tmdbPaths(made), [
        '/3/tv/1001',
        '/3/find/tt900000001',
        '/3/movie/77777',
      ]);
    });

    test("/find's own 404 opens the guess as it loaded", () async {
      // ani.zip gives title 1 an IMDb id the TMDB stand-in has no /find for:
      // the server's own 404, which TMDB's client reads as TmdbNotFound.
      final other = await AniListStandIn.start(
        tmdbIdOf: (id) => id == 1 ? 1001 : null,
        imdbIdOf: (id) => id == 1 ? 'tt0000002' : null,
      );
      addTearDown(other.close);
      final container = metadataContainer(
        preferences: prefs,
        tmdb: tmdb,
        aniList: other,
        hook: hook,
      );
      final made = _rig(container);
      final loaded = await loadIn(container, 1);
      expect(loaded.item.url, 'tmdb:tv:1001');
      expect(loaded.item.imdbId, 'tt910001001');
      // Two regular seasons fail 3K's gate: no AniList id (Ruling 3F-5).
      expect(loaded.item.syncData, isNull);
      expect(_tmdbPaths(made), ['/3/tv/1001', '/3/find/tt0000002']);
      // The 404 is the server's own, which the stand-in doesn't record.
      expect(tmdbAsked(), ['/3/tv/1001']);
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: find failed (notFound)',
      ]);
    });

    test("/find naming a film and a series opens the one of the guess's "
        'kind', () async {
      // Title 11 guesses a series, so /find prefers one: its answer names
      // film 1 first, then series 1002.
      final container = app();
      final made = _rig(
        container,
        answers: {
          '/3/find/tt900000001': _found(films: [1], series: [1002]),
        },
      );
      final loaded = await loadIn(container, 11);
      expect(loaded.item.url, 'tmdb:tv:1002');
      // Two regular seasons fail 3K's gate: no AniList id (Ruling 3F-5).
      expect(loaded.item.syncData, isNull);
      expect(_tmdbPaths(made), [
        '/3/tv/1001',
        '/3/find/tt900000001',
        '/3/tv/1002',
      ]);
    });

    test("TMDB's own IMDb id missing, the guess /find names opens with none: "
        "ani.zip's never joins it", () async {
      // Title 1's guess, series 1001, answered with no IMDb id, which so no
      // longer agrees with ani.zip's: /find decides, and names the guess.
      final container = app();
      final made = _rig(container, rewrite: {'/3/tv/1001': _withoutImdbId});
      final loaded = await loadIn(container, 1);
      expect(loaded.item.url, 'tmdb:tv:1001');
      expect(loaded.item.imdbId, isNull);
      // Two regular seasons fail 3K's gate: no AniList id (Ruling 3F-5).
      expect(loaded.item.syncData, isNull);
      expect(_tmdbPaths(made), ['/3/tv/1001', '/3/find/tt910001001']);
    });

    test("a scope cancelled while AniList's details wait in its queue ends "
        'the load cancelled, and they are never sent', () async {
      // Title 3 first, on the same client, so title 1's details wait out
      // AniList's 2 s gap behind it. The cancel's timer is due first, so the
      // wait always meets it.
      final container = app();
      await loadIn(container, 3);
      final scope = CallScope();
      final uncaught = <Object>[];
      Object? failure;
      await runZonedGuarded(() async {
        final loading = loadIn(container, 1, scope: scope);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        scope.cancel();
        try {
          await loading;
        } on Object catch (error) {
          failure = error;
        }
      }, (error, stackTrace) => uncaught.add(error));
      // That the cancel ends the wait at once is the gate's, pinned in fake
      // time (sky_data's request_gate_test.dart); no wall clock here.
      expect(failure, isA<MetadataCancelled>());
      // Past the gap, details the cancel missed would have gone.
      await Future<void>.delayed(const Duration(milliseconds: 2600));
      expect(
        [
          for (final request in aniList.requests)
            if (request.method == 'POST') _graphQlOf(request.body!).variables,
        ],
        [
          {'id': 3},
        ],
        reason: "title 1's details never left AniList's queue",
      );
      expect(tmdb.requests, isEmpty);
      expect(scope.debugChildCount, 0);
      expect(uncaught, isEmpty);
      // A cancel is no failure: nothing is logged.
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    test("a scope cancelled while ani.zip's mapping waits in its queue ends "
        'the load cancelled, and it is never sent', () async {
      // Title 1's details already in the client's memo, and title 5's
      // mapping asked just before, so title 1's mapping waits out ani.zip's
      // 250 ms gap behind it. The cancel's timer is due first.
      final container = app();
      final client = container.read(aniListClientProvider);
      await client.details(1);
      await client.mapping(5);
      final scope = CallScope();
      final uncaught = <Object>[];
      Object? failure;
      await runZonedGuarded(() async {
        final loading = loadIn(container, 1, scope: scope);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        scope.cancel();
        try {
          await loading;
        } on Object catch (error) {
          failure = error;
        }
      }, (error, stackTrace) => uncaught.add(error));
      expect(failure, isA<MetadataCancelled>());
      // Past the gap, a mapping the cancel missed would have gone.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(
        [
          for (final request in aniList.requests)
            if (request.method == 'GET') request.query['anilist_id'],
        ],
        ['5'],
        reason: "title 1's mapping never left ani.zip's queue",
      );
      expect(tmdb.requests, isEmpty);
      expect(scope.debugChildCount, 0);
      expect(uncaught, isEmpty);
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    test("a scope cancelled while TMDB's /find is on its way ends the load "
        'cancelled, and it is never sent', () async {
      // Title 11's /find held at the client's front for 400 ms; the scope is
      // cancelled 100 ms after /find reaches it, so while /find is held. Both
      // timers start as /find arrives, so the cancel comes first however slow
      // the host, and however late the guess's answer came.
      final container = app();
      final scope = CallScope();
      final made = _rig(
        container,
        hold: {'/3/find/tt900000001': const Duration(milliseconds: 400)},
        whenHeld: {
          '/3/find/tt900000001': () => unawaited(
            Future<void>.delayed(const Duration(milliseconds: 100))
                .then((_) => scope.cancel()),
          ),
        },
      );
      final uncaught = <Object>[];
      Object? failure;
      await runZonedGuarded(() async {
        try {
          await loadIn(container, 11, scope: scope);
        } on Object catch (error) {
          failure = error;
        }
      }, (error, stackTrace) => uncaught.add(error));
      expect(failure, isA<MetadataCancelled>());
      // Past the hold, a /find the cancel missed would have gone.
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(_tmdbPaths(made), ['/3/tv/1001', '/3/find/tt900000001']);
      expect(tmdbAsked(), [
        '/3/tv/1001',
      ], reason: 'the cancelled /find was never sent');
      expect(scope.debugChildCount, 0);
      expect(uncaught, isEmpty);
      expect(loggedMessages(talker_api.LogLevel.warning), isEmpty);
    });

    test('the AniList client is read at each call: built again on a second '
        'stand-in, the next load reaches the second', () async {
      final second = await AniListStandIn.start(
        tmdbIdOf: _tmdbIdOf,
        imdbIdOf: _imdbIdOf,
      );
      addTearDown(second.close);
      AniListEndpoints endpointsOf(AniListStandIn standIn) => AniListEndpoints(
        graphQl: '${standIn.graphQl}',
        aniZip: '${standIn.aniZip}',
      );
      var endpoints = endpointsOf(aniList);
      final container = metadataContainer(
        preferences: prefs,
        tmdb: tmdb,
        hook: hook,
        overrides: [aniListEndpointsProvider.overrideWith((ref) => endpoints)],
      );
      // Read once, before both loads, and both go through it: it passes only
      // by reading its AniList client at each call.
      final service = container.read(titleServiceProvider);

      final first = await service.load(
        const AniListTitle(3),
        _ready,
        scope: CallScope(),
      );
      expect(first!.item.url, 'anilist:3');
      expect(
        aniListAsked(),
        // Its episodes are read from the answer that held the mapping.
        unorderedEquals(['POST / 200', 'GET /mappings 200']),
      );
      final firstClient = container.read(aniListClientProvider);

      endpoints = endpointsOf(second);
      container.invalidate(aniListEndpointsProvider);
      final next = await service.load(
        const AniListTitle(5),
        _ready,
        scope: CallScope(),
      );
      expect(next!.item.url, 'anilist:5');
      expect(next.item.posterUrl, '${second.graphQl}cover/5.png');
      expect([
        for (final request in second.requests)
          '${request.method} ${request.path} ${request.status}',
      ], unorderedEquals(['POST / 200', 'GET /mappings 200']));
      expect(aniList.requests, hasLength(2), reason: 'the first gains none');
      // The client was built again, and the service was not.
      expect(container.read(aniListClientProvider), isNot(same(firstClient)));
      expect(container.read(titleServiceProvider), same(service));
    });

    // Plan 3F (Task 3F-5): 3K's gate (Ruling 3F-5), and TMDB's 403 read apart
    // from an outage on an AniList title's load (Rulings 3F-35 and 3K-14).

    test(
      'an AniList film opens as its TMDB film with the AniList id',
      () async {
        // Title 4 is a MOVIE, mapped to film 4: AniList's own format a film, so
        // its id fits the film.
        final container = app();
        final anime = await loadIn(container, 4);
        final film = (await container
            .read(titleServiceProvider)
            .load(
              const TmdbTitle(TmdbKind.movie, 4),
              _ready,
              scope: CallScope(),
            ))!;
        expect(anime.item.syncData, {'anilist': '4'});
        // The film as it opens from anywhere, every field of it, with the
        // AniList id alone added.
        expect(film.item.syncData, isNull);
        expect(
          anime.item.toJson(),
          film.item.copyWith(syncData: {'anilist': '4'}).toJson(),
        );
        expect(anime.origin, film.origin);
        expect(anime.origin, const TmdbOrigin(kind: TmdbKind.movie, id: 4));
      },
    );

    test('an AniList series linked to a TMDB series of two seasons opens with '
        'no AniList id, as that series opens from anywhere', () async {
      // Title 1 is a TV series of 12 episodes, mapped to series 1001, with
      // series 1001's own IMDb id: linked and confirmed, but its two regular
      // seasons fail the gate, since a season entry linked to the whole
      // series would put its id on every season's episodes.
      final container = app();
      final anime = await loadIn(container, 1);
      final series = (await container
          .read(titleServiceProvider)
          .load(
            const TmdbTitle(TmdbKind.tv, 1001),
            _ready,
            scope: CallScope(),
          ))!;
      expect(anime.item.syncData, isNull);
      expect(anime.item.toJson(), series.item.toJson());
      expect(anime.item, series.item);
      expect(anime.origin, series.origin);
      // It is still known by the names of its entry (plan 4D, 4D-R12).
      expect(anime.facts!.entry, isNotNull);
      expect(series.facts!.entry, isNull);
      expect(
        anime.origin,
        const TmdbOrigin(kind: TmdbKind.tv, id: 1001, seasons: [1, 2]),
      );
    });

    test(
      "an unlinked AniList title still opens from AniList's own details",
      () async {
        // Title 3, which ani.zip maps to nothing, and title 2, mapped to a
        // series TMDB lacks: no TMDB title for the gate to fit, so each is
        // AniList's own item, not linked, as before the gate.
        for (final id in [3, 2]) {
          final loaded = await load(id);
          expect(loaded.item.url, 'anilist:$id', reason: '$id');
          expect(loaded.item.title, 'Stand-in Anime $id', reason: '$id');
          expect(loaded.item.syncData, isNull, reason: '$id');
          expect(loaded.item.tmdbId, isNull, reason: '$id');
          expect(
            loaded.origin,
            AniListOrigin(id: id, why: AniListNoSources.notLinked),
            reason: '$id',
          );
        }
      },
    );

    test('a TMDB 403 that is no bot check opens the AniList title from '
        "AniList's own details, marked tmdbUnreachable", () async {
      // Title 1's guess met by a 403 with no check's mark, as a network or a
      // region refusing TMDB answers: TmdbBlocked, a TmdbOffline.
      tmdb.failNext(403);
      final loaded = await load(1);
      expect(loaded.item.url, 'anilist:1');
      expect(loaded.item.title, 'Stand-in Anime 1');
      expect(loaded.item.syncData, isNull);
      expect(loaded.item.tmdbId, isNull);
      expect(
        loaded.origin,
        const AniListOrigin(id: 1, why: AniListNoSources.tmdbUnreachable),
      );
      // Sent once, since sky_net retries no 403, and logged as an outage.
      expect(
        [
          for (final request in tmdb.requests)
            '${request.path} ${request.status}',
        ],
        ['/3/tv/1001 403'],
      );
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: page failed (offline)',
      ]);

      // Any TMDB call of the load: title 11's /find, met by it once the
      // guess has loaded.
      final mark = tmdb.requests.length;
      final container = app();
      _rig(container, afterAnswer: {'/3/tv/1001': () => tmdb.failNext(403)});
      final found = await loadIn(container, 11);
      expect(
        found.origin,
        const AniListOrigin(id: 11, why: AniListNoSources.tmdbUnreachable),
      );
      expect(
        [
          for (final request in tmdb.requests.skip(mark))
            '${request.path} ${request.status}',
        ],
        ['/3/tv/1001 200', '/3/find/tt900000001 403'],
      );
      expectLogHoldsNone([_key, 'api_key']);
    });

    test('a TMDB outage still throws TmdbOffline, never an unlinked title', () async {
      // What a load gave: its title, or what it threw.
      Future<Object?> outcomeOf(Future<LoadedTitle?> loading) async {
        try {
          return await loading;
        } on Object catch (error) {
          return error;
        }
      }

      // A 5xx: title 1's guess met three 503s, sky_net's two retries among
      // them.
      tmdb.failNext(503, times: 3);
      final outages = <String, Object?>{
        'three 503s': await outcomeOf(
          service().load(const AniListTitle(1), _ready, scope: CallScope()),
        ),
      };
      expect(
        [for (final request in tmdb.requests) request.status],
        [503, 503, 503],
      );

      // No answer at all: a loopback socket that drops each connection
      // unanswered, in a container of its own, so a client widened to read a
      // dropped connection as TMDB's 403 fails here (Task 3F-1's review, M1;
      // plan 3F, Ruling 3F-52). A 503 throws TmdbOffline too, so only the
      // count of connections dropped proves the load met no answer.
      final dropping = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(dropping.close);
      var dropped = 0;
      dropping.listen((socket) {
        dropped++;
        socket.destroy();
      });
      final at = 'http://${dropping.address.address}:${dropping.port}';
      final endpoints = TmdbEndpoints(api: '$at/3', images: '$at/t/p');
      outages['no answer'] = await outcomeOf(
        metadataContainer(
              preferences: prefs,
              aniList: aniList,
              hook: hook,
              overrides: [tmdbEndpointsProvider.overrideWithValue(endpoints)],
            )
            .read(titleServiceProvider)
            .load(const AniListTitle(1), _ready, scope: CallScope()),
      );
      // It met the socket: at least one connection, however many sky_net's
      // retries make.
      expect(dropped, greaterThanOrEqualTo(1));

      // Each thrown as an outage, of that type exactly: a TmdbBlocked would be
      // caught and open the title unlinked, so the throw is the proof, and no
      // title came.
      expect(
        outages.map((what, outcome) => MapEntry(what, outcome.runtimeType)),
        {'three 503s': TmdbOffline, 'no answer': TmdbOffline},
      );
      for (final outcome in outages.values) {
        expect(outcome, isNot(isA<TmdbBlocked>()));
        expect(outcome, isNot(isA<LoadedTitle>()));
      }
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: page failed (offline)',
        'tmdb: page failed (offline)',
      ]);
    });
  });
}
