// TMDB's client core (plan 3A, Rulings 3A-6, 3A-7, 3A-12 to 3A-16, 3A-18):
// the key, the clearance's opt-out, drift's cache under a key of the client's
// own, the reading of an answer, and a failure mapped and logged by its kind
// alone, TMDB's 403 among them (plan 3F, Rulings 3F-7 and 3F-35). Over the
// app's HTTP client (`metadataDio`), its network a scripted adapter and its
// cache a recording store, or TMDB's stand-in on the loopback for the 403's
// cases, its sockets held there by sky_test's guard, so nothing leaves the
// process.
//
// After every case, each request that reached the adapter is checked to have
// carried the clearance's opt-out and the client's own cache key: a non-empty
// String with no `api_key` (3A-1's review), wherever the request met drift.
// Each request the stand-in answered is checked to have carried the key, and
// each that reached the clearance, its opt-out.
import 'dart:async';
import 'dart:convert' show utf8;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show LogLevel, MemoryPressureLevel, TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        MetadataCancelled,
        TmdbBlocked,
        TmdbClient,
        TmdbEndpoints,
        TmdbFailure,
        TmdbFilters,
        TmdbGenreItem,
        TmdbList,
        TmdbListItem,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbPage,
        TmdbRateLimited,
        TmdbRefused,
        TmdbUnreadable,
        tmdbCacheKey;
import 'package:sky_net/sky_net.dart'
    show HttpCachePolicy, SkyHttpConfig, SkyNetExtra, createSkyDio;
import 'package:sky_test/sky_test.dart'
    show ScriptedAdapter, ScriptedAnswer, TmdbStandIn;

import '../support/metadata_rig.dart';

/// A made-up key. No real key reaches a test.
const String _key = 'made-up-3a4-key-0117';

const String _api = 'https://api.themoviedb.org/3';
const String _images = 'https://image.tmdb.org/t/p';

/// Every rig the running case made, checked after it.
final List<_Rig> _rigs = [];

/// Every stand-in rig the running case made, checked after it.
final List<_StandInRig> _standInRigs = [];

/// A client over the app's HTTP client, whose network is a scripted adapter,
/// whose cache is a recording store, whose clearance is a recording hook, and
/// whose log keeps its lines. [key] is read at each call, so a case changes it
/// between two, and [keyReads] counts the reads.
final class _Rig {
  _Rig({this.key = _key}) {
    _rigs.add(this);
  }

  String key;

  /// How many times the client has read [key].
  int keyReads = 0;
  final ScriptedAdapter adapter = ScriptedAdapter();
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(cache: store, adapter: adapter, hook: hook);
  late final TmdbClient client = TmdbClient(
    dio: () => dio,
    apiKey: () {
      keyReads++;
      return key;
    },
    log: log.call,
  );

  /// Queues [body] as a 200.
  void answer(Object body) => adapter.enqueue(ScriptedAnswer.json(body));

  /// Queues a failed connection for a send and both of sky_net's retries.
  void offline() {
    for (var n = 0; n < 3; n++) {
      adapter.enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
    }
  }
}

/// Every request [rig] sent carried the key as `api_key` once, the
/// clearance's opt-out, and the client's own cache key: a non-empty String,
/// `GET` and the address without `api_key`, so no stored row and no coalesced
/// call keys an answer by the address and its key.
void _expectEveryRequestKeyedAndOffTheClearance(_Rig rig) {
  for (final call in rig.adapter.calls) {
    final what = '${call.method} ${call.uri.path}';
    final sentKeys = call.uri.queryParametersAll['api_key'];
    expect(sentKeys, hasLength(1), reason: what);
    final sentKey = sentKeys!.single;
    expect(sentKey, isNotEmpty, reason: what);
    expect(call.extra, containsPair('clearance.enabled', false), reason: what);
    final own = call.extra[SkyNetExtra.cacheKey];
    expect(own, isA<String>(), reason: what);
    own as String;
    expect(own, isNotEmpty, reason: what);
    expect(own, startsWith('GET '), reason: what);
    expect(own, isNot(contains('api_key')), reason: what);
    expect(own, isNot(contains(sentKey)), reason: what);
    expect(own, tmdbCacheKey(call.uri), reason: what);
  }
}

/// A film as a list gives one, without its `media_type`.
Map<String, Object?> _film(int id) => {
  'adult': false,
  'backdrop_path': '/backdrop-m$id.jpg',
  'id': id,
  'original_language': 'en',
  'overview': 'Film $id is made up.',
  'poster_path': '/poster-m$id.jpg',
  'release_date': '2024-05-01',
  'title': 'Film $id',
  'vote_average': 7.25,
};

/// A series as a list gives one, without its `media_type`.
Map<String, Object?> _series(int id) => {
  'backdrop_path': '/backdrop-t$id.jpg',
  'first_air_date': '2023-01-02',
  'id': id,
  'name': 'Series $id',
  'original_language': 'hi',
  'overview': 'Series $id is made up.',
  'poster_path': '/poster-t$id.jpg',
  'vote_average': 8.5,
};

/// [item] saying it is of [kind], as trending and search give one.
Map<String, Object?> _as(String kind, Map<String, Object?> item) => {
  ...item,
  'media_type': kind,
};

/// A page of a list as TMDB answers one.
Map<String, Object?> _page(
  List<Object?> results, {
  int page = 1,
  int totalPages = 1,
  int? totalResults,
}) => {
  'page': page,
  'results': results,
  'total_pages': totalPages,
  'total_results': totalResults ?? results.length,
};

/// What the client reads of [_film].
TmdbListItem _filmItem(int id) => TmdbListItem(
  kind: TmdbKind.movie,
  id: id,
  title: 'Film $id',
  posterUrl: '$_images/w500/poster-m$id.jpg',
  backdropUrl: '$_images/w1280/backdrop-m$id.jpg',
  releaseDate: DateTime.utc(2024, 5, 1),
  voteAverage: 7.25,
  originalLanguage: 'en',
);

/// What the client reads of [_series].
TmdbListItem _seriesItem(int id) => TmdbListItem(
  kind: TmdbKind.tv,
  id: id,
  title: 'Series $id',
  posterUrl: '$_images/w500/poster-t$id.jpg',
  backdropUrl: '$_images/w1280/backdrop-t$id.jpg',
  releaseDate: DateTime.utc(2023, 1, 2),
  voteAverage: 8.5,
  originalLanguage: 'hi',
);

/// An answer of [status] with TMDB's error body.
ScriptedAnswer _status(
  int status, {
  Map<String, List<String>> headers = const {},
}) => ScriptedAnswer.json(
  {'status_code': 0, 'status_message': 'A made-up failure.', 'success': false},
  status: status,
  headers: headers,
);

/// TMDB's stand-in on the loopback, started with [_key], under a client of the
/// app's HTTP client with sky_net's own adapter, a recording clearance hook and
/// a log that keeps its lines: so a failure armed on the stand-in reaches the
/// client as TMDB's own would (plan 3F, Ruling 3F-7).
final class _StandInRig {
  _StandInRig._(this.standIn);

  /// Starts a rig, closed when the case ends: the client first, then the
  /// stand-in.
  static Future<_StandInRig> start() async {
    final standIn = await TmdbStandIn.start(key: _key);
    addTearDown(standIn.close);
    final rig = _StandInRig._(standIn);
    // Registered after the stand-in's close, so it runs before it: the
    // client closes before its server.
    addTearDown(() => rig.dio.close(force: true));
    _standInRigs.add(rig);
    return rig;
  }

  final TmdbStandIn standIn;
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(hook: hook);
  late final TmdbClient client = TmdbClient(
    dio: () => dio,
    apiKey: () => _key,
    endpoints: TmdbEndpoints(
      api: '${standIn.api}',
      images: '${standIn.images}',
    ),
    log: log.call,
  );

  /// The status each request the stand-in's routes answered was given, in
  /// order.
  List<int> get statuses => [
    for (final request in standIn.requests) request.status,
  ];
}

/// Every request [rig]'s stand-in answered carried the key as its `api_key`,
/// and every request that reached the clearance carried its opt-out, as
/// `tmdb_details_test.dart` checks its stand-in rigs. The key is compared as a
/// truth value, so a failure prints none.
void _expectStandInRequestsKeyed(_StandInRig rig) {
  final requests = rig.standIn.requests;
  for (final request in requests) {
    expect(request.query['api_key'] == _key, isTrue, reason: '$request');
  }
  expect(rig.hook.extras.length, greaterThanOrEqualTo(requests.length));
  for (final (n, extra) in rig.hook.extras.indexed) {
    expect(
      extra['clearance.enabled'],
      isFalse,
      reason: 'request $n through the clearance carries its opt-out',
    );
  }
}

/// What [call] threw, with the stack it was thrown with. Fails the test when
/// it answered.
Future<(Object, StackTrace)> _failureAndStackOf(Future<Object?> call) async {
  try {
    await call;
  } catch (error, stackTrace) {
    return (error, stackTrace);
  }
  fail('the call answered');
}

void main() {
  setUp(() {
    holdToLoopback();
    _rigs.clear();
    _standInRigs.clear();
  });
  tearDown(() async {
    // A send nothing awaited reaches the adapter only after the case's last
    // await: let it, so the checks below see it.
    await pumpEventQueue();
    for (final rig in _rigs) {
      _expectEveryRequestKeyedAndOffTheClearance(rig);
    }
    for (final rig in _standInRigs) {
      _expectStandInRequestsKeyed(rig);
    }
  });

  group('the key', () {
    test('no key is noKey, with no request and no log line', () async {
      for (final key in ['', '   ']) {
        final rig = _Rig(key: key);
        final calls = <String, Future<Object?> Function()>{
          'a direct list': () => rig.client.list(TmdbList.nowPlayingMovies),
          'a discover list': () => rig.client.list(TmdbList.popularMovies),
          'genres': () => rig.client.genres(TmdbKind.movie),
          'search': () => rig.client.search('star'),
          'an empty search': () => rig.client.search('  '),
          'suggestions': () => rig.client.suggestions('star'),
          'a suggestion under 2 characters': () => rig.client.suggestions('s'),
        };
        for (final MapEntry(key: what, value: call) in calls.entries) {
          expect(await failureOf(call()), isA<TmdbNoKey>(), reason: what);
        }
        expect(rig.keyReads, calls.length, reason: 'one read a call');
        // A send nothing awaited would reach the adapter only now (M2).
        await pumpEventQueue();
        expect(rig.adapter.calls, isEmpty);
        expect(rig.hook.extras, isEmpty);
        expect(rig.log.entries, isEmpty);
      }
    });

    test('every request carries the key as api_key, and nothing else does: no '
        'header and no cache key', () async {
      final rig = _Rig()
        ..answer(_page([_film(1)]))
        ..answer(_page([_film(2)]))
        ..answer({
          'genres': [
            {'id': 101, 'name': 'Genre A'},
          ],
        })
        ..answer(_page([_as('movie', _film(3))]))
        ..answer(_page([_as('movie', _film(4))]));
      await rig.client.list(TmdbList.nowPlayingMovies);
      await rig.client.list(TmdbList.popularMovies);
      await rig.client.genres(TmdbKind.movie);
      await rig.client.search('star');
      await rig.client.suggestions('star');

      expect(rig.adapter.calls, hasLength(5));
      for (final call in rig.adapter.calls) {
        final what = call.uri.path;
        expect(call.uri.queryParametersAll['api_key'], [_key], reason: what);
        expect(call.uri.path, isNot(contains(_key)), reason: what);
        call.headers.forEach((name, value) {
          expect('$name: $value', isNot(contains(_key)), reason: what);
        });
        for (final MapEntry(:key, :value) in call.extra.entries) {
          expect('$key: $value', isNot(contains(_key)), reason: what);
        }
      }
      // The two lists and the genres were stored, and the key reached
      // neither a row's key nor the row.
      expect(rig.store.writes, hasLength(3));
      for (final written in rig.store.writes) {
        expect(written, isNot(contains(_key)));
        expect(written, isNot(contains('api_key')));
        final row = (await rig.store.read(written))!;
        expect(utf8.decode(row.body), isNot(contains(_key)));
        expect('${row.headers}', isNot(contains(_key)));
      }
      expect(rig.log.entries, isEmpty);
    });

    test(
      'a key changed between two calls reads the same cache entry',
      () async {
        final rig = _Rig(key: 'made-up-key-one')..answer(_page([_film(1)]));
        final first = await rig.client.list(TmdbList.nowPlayingMovies);
        rig.key = 'made-up-key-two';
        final second = await rig.client.list(TmdbList.nowPlayingMovies);

        expect(second, first);
        expect(
          rig.adapter.calls,
          hasLength(1),
          reason: 'the second call was answered from the store',
        );
        expect(
          rig.adapter.calls.single.uri.queryParameters['api_key'],
          'made-up-key-one',
        );

        // A call the store cannot answer sends the key it reads then.
        rig.answer(_page([_film(2)], page: 2, totalPages: 2));
        await rig.client.list(TmdbList.nowPlayingMovies, page: 2);
        expect(
          rig.adapter.calls.last.uri.queryParameters['api_key'],
          'made-up-key-two',
        );
      },
    );

    test('the key is read once a call, whatever the call meets', () {
      fakeAsync((async) {
        final rig = _Rig();
        final cancelled = CancelToken()..cancel();
        void none() {}
        final calls = <(String, void Function(), Future<Object?> Function())>[
          (
            'a direct list',
            () => rig.answer(_page([_film(1)])),
            () => rig.client.list(TmdbList.nowPlayingMovies),
          ),
          (
            'the same list, from the store',
            none,
            () => rig.client.list(TmdbList.nowPlayingMovies),
          ),
          (
            'a discover list, offline',
            rig.offline,
            () => rig.client.list(TmdbList.popularTv),
          ),
          (
            'genres, refused',
            () => rig.adapter.enqueue(_status(401)),
            () => rig.client.genres(TmdbKind.movie),
          ),
          (
            'genres, unreadable',
            () => rig.answer({'genres': 'none'}),
            () => rig.client.genres(TmdbKind.tv),
          ),
          (
            'a search, rate limited',
            () => rig.adapter.enqueue(
              _status(
                429,
                headers: {
                  'retry-after': ['30'],
                },
              ),
            ),
            () => rig.client.search('moon'),
          ),
          (
            'a search',
            () => rig.answer(_page([_as('movie', _film(2))])),
            () => rig.client.search('star'),
          ),
          ('an empty search', none, () => rig.client.search('   ')),
          (
            'suggestions',
            () => rig.answer(_page([_as('movie', _film(3))])),
            () => rig.client.suggestions('star'),
          ),
          (
            'suggestions from memory',
            none,
            () => rig.client.suggestions('STAR'),
          ),
          (
            'a suggestion under 2 characters',
            none,
            () => rig.client.suggestions('s'),
          ),
          (
            'a call cancelled before it starts',
            none,
            () => rig.client.list(TmdbList.onTheAirTv, cancelToken: cancelled),
          ),
        ];
        for (final (what, queue, call) in calls) {
          queue();
          final before = rig.keyReads;
          settle(async, call, time: const Duration(seconds: 5));
          expect(rig.keyReads - before, 1, reason: what);
        }
      });
    });

    // Ruling 3G-5: whether a search can be asked at all, read as each call
    // reads the key. Each key is compared as a truth value: no case prints
    // one.
    test('hasKey is false for an empty or blank key and true for a set one, '
        'and sends nothing', () async {
      final rig = _Rig();
      final keys = <(String, String, bool)>[
        ('empty', '', false),
        ('spaces', '   ', false),
        ('tabs and a line feed', '\t\n ', false),
        ('set', _key, true),
        ('set, with spaces around it', '  $_key  ', true),
      ];
      for (final (what, key, isSet) in keys) {
        rig.key = key;
        final before = rig.keyReads;
        expect(rig.client.hasKey, isSet, reason: what);
        expect(rig.keyReads - before, 1, reason: '$what: one read');
      }

      // A key that changes is the next read's.
      for (final (key, isSet) in [('', false), (_key, true), (' ', false)]) {
        rig.key = key;
        expect(rig.client.hasKey, isSet);
      }
      expect(rig.keyReads, keys.length + 3);

      // A send nothing awaited would reach the adapter only now (M2).
      await pumpEventQueue();
      expect(rig.adapter.calls, isEmpty);
      expect(rig.hook.extras, isEmpty);
      expect(rig.store.writes, isEmpty);
      expect(rig.log.entries, isEmpty);
      expect(rig.client.cachedEntries, 0);
    });
  });

  group('the clearance and the cache', () {
    test('every request skips the clearance', () async {
      final rig = _Rig()
        ..answer(_page([_as('movie', _film(1))]))
        ..answer({'genres': <Object?>[]})
        ..answer(_page(<Object?>[]))
        ..answer(_page(<Object?>[]));
      await rig.client.list(TmdbList.trendingAll);
      await rig.client.genres(TmdbKind.tv);
      await rig.client.search('star');
      await rig.client.suggestions('star');

      expect(rig.hook.extras, hasLength(4));
      for (final (n, extra) in rig.hook.extras.indexed) {
        expect(
          extra,
          containsPair('clearance.enabled', false),
          reason: const ['list', 'genres', 'search', 'suggestions'][n],
        );
      }
    });

    test('a direct list is stored under GET and its address without api_key, '
        'its query sorted', () async {
      final rig = _Rig()..answer(_page([_film(1)]));
      await rig.client.list(TmdbList.nowPlayingMovies);

      const stored =
          'GET https://api.themoviedb.org/3/movie/now_playing'
          '?language=en-US&page=1';
      expect(rig.store.writes, [stored]);
      final row = (await rig.store.read(stored))!;
      expect(row.expiresAt.difference(row.storedAt), const Duration(hours: 3));
      final sent = rig.adapter.calls.single;
      expect(sent.uri.queryParameters, contains('api_key'));
      expect(sent.extra[SkyNetExtra.cacheKey], stored);
      expect(
        sent.extra[SkyNetExtra.cache],
        isA<HttpCachePolicy>().having(
          (policy) => policy.ttl,
          'ttl',
          const Duration(hours: 3),
        ),
      );
    });

    test(
      "a discover list's key holds neither date bound nor api_key",
      () async {
        final rig = _Rig()
          ..answer(_page([_film(1)]))
          ..answer(_page([_series(1001)]));
        await withClock(Clock.fixed(DateTime(2026, 11, 25, 10)), () async {
          await rig.client.list(TmdbList.popularMovies);
          await rig.client.list(TmdbList.popularTv);
        });

        expect(rig.store.writes, [
          'GET $_api/discover/movie?include_adult=false'
              '&include_null_first_air_dates=false&language=en-US&page=1'
              '&sort_by=popularity.desc&vote_count.gte=100',
          'GET $_api/discover/tv?include_adult=false'
              '&include_null_first_air_dates=false&language=en-US&page=1'
              '&sort_by=popularity.desc&vote_count.gte=100',
        ]);
        for (final written in rig.store.writes) {
          expect(written, isNot(contains('release_date.lte')));
          expect(written, isNot(contains('first_air_date.lte')));
          expect(written, isNot(contains('api_key')));
        }
        // The requests themselves carried today's bound.
        expect(
          rig.adapter.calls[0].uri.queryParameters['release_date.lte'],
          '2026-11-25',
        );
        expect(
          rig.adapter.calls[1].uri.queryParameters['first_air_date.lte'],
          '2026-11-25',
        );
      },
    );

    test('a stored discover list stands in across midnight', () {
      fakeAsync((async) {
        final rig = _Rig()..answer(_page([_film(1)]));
        final stored = settle(
          async,
          () => rig.client.list(TmdbList.popularMovies),
        );
        expect(stored, isA<TmdbPage<TmdbListItem>>());
        expect(
          rig.adapter.calls.single.uri.queryParameters['release_date.lte'],
          '2026-11-24',
        );

        // Two days on, past midnight twice and long past its 3 hours, the
        // network fails: the stale entry answers, under the same key.
        async.elapse(const Duration(days: 2));
        rig.offline();
        final offline = settle(
          async,
          () => rig.client.list(TmdbList.popularMovies),
          time: const Duration(seconds: 5),
        );

        expect(offline, stored);
        expect(
          rig.adapter.calls,
          hasLength(4),
          reason: 'the first send, then a send and two retries that failed',
        );
        expect(
          rig.adapter.calls.last.uri.queryParameters['release_date.lte'],
          '2026-11-26',
        );
        expect(rig.store.writes, hasLength(1));
        expect(rig.log.entries, isEmpty);
      }, initialTime: DateTime(2026, 11, 24, 23));
    });

    test("a list asked past a moment gets past drift's fresh answer, and the "
        'new one answers every call after it', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer(_page([_film(1)]))
          ..answer(_page([_film(2)]));
        List<TmdbListItem> ask({DateTime? notBefore}) {
          final page = settle(
            async,
            () => rig.client.list(
              TmdbList.nowPlayingMovies,
              notBefore: notBefore,
            ),
          );
          return (page! as TmdbPage<TmdbListItem>).items;
        }

        expect(ask(), [_filmItem(1)]);
        async.elapse(const Duration(minutes: 10));
        expect(ask(), [_filmItem(1)]);
        expect(rig.adapter.calls, hasLength(1), reason: "drift's answer");

        final moment = clock.now();
        expect(ask(notBefore: moment), [_filmItem(2)]);
        expect(rig.adapter.calls, hasLength(2));

        async.elapse(const Duration(minutes: 10));
        expect(ask(notBefore: moment), [_filmItem(2)]);
        expect(ask(), [_filmItem(2)]);
        expect(rig.adapter.calls, hasLength(2));
      });
    });

    test("a list asked with staleIfError off fails with the network, though "
        'drift holds an older answer', () {
      fakeAsync((async) {
        final rig = _Rig()..answer(_page([_film(1)]));
        Object? ask({required bool staleIfError}) => settle(
          async,
          () => rig.client.list(
            TmdbList.nowPlayingMovies,
            notBefore: clock.now(),
            staleIfError: staleIfError,
          ),
          time: const Duration(seconds: 5),
        );

        final stored = ask(staleIfError: false);
        expect(stored, isA<TmdbPage<TmdbListItem>>());
        async.elapse(const Duration(minutes: 10));

        rig.offline();
        expect(ask(staleIfError: false), isA<TmdbOffline>());
        rig.offline();
        expect(ask(staleIfError: true), stored);
      });
    });

    test(
      'genres read id and name, stored for 7 days under a key without api_key',
      () async {
        final rig = _Rig()
          ..answer({
            'genres': [
              {'id': 101, 'name': 'Genre A'},
              {'id': 102, 'name': 'Genre B'},
              {'id': '103', 'name': 'Genre C'},
              {'id': 104},
              {'id': 105, 'name': ''},
              {'id': 106, 'name': 106},
              'Genre D',
              null,
            ],
          })
          ..answer({
            'genres': [
              {'id': 201, 'name': 'Genre E'},
            ],
          });

        expect(await rig.client.genres(TmdbKind.movie), const [
          TmdbGenreItem(101, 'Genre A'),
          TmdbGenreItem(102, 'Genre B'),
        ]);
        expect(await rig.client.genres(TmdbKind.tv, language: 'hi-IN'), const [
          TmdbGenreItem(201, 'Genre E'),
        ]);
        expect(rig.store.writes, [
          'GET $_api/genre/movie/list?language=en-US',
          'GET $_api/genre/tv/list?language=hi-IN',
        ]);
        for (final written in rig.store.writes) {
          final row = (await rig.store.read(written))!;
          expect(
            row.expiresAt.difference(row.storedAt),
            const Duration(days: 7),
          );
        }
      },
    );

    test(
      'an answer that is no JSON object is not stored, and the next call asks '
      'again',
      () async {
        final rig = _Rig();
        final html = ScriptedAnswer.bytes(
          utf8.encode('<html><body>a made-up page</body></html>'),
          headers: {
            'content-type': ['text/html'],
          },
        );
        rig.adapter
          ..enqueue(html)
          ..enqueue(ScriptedAnswer.json(['Genre A', 'Genre B']))
          ..enqueue(ScriptedAnswer.json('genres'))
          ..enqueue(
            ScriptedAnswer.bytes(
              utf8.encode('{"genres": []}'),
              headers: {
                'content-type': ['text/plain'],
              },
            ),
          );
        for (final what in [
          'a page of HTML',
          'a JSON list',
          'a JSON string',
          'an object not labelled JSON',
        ]) {
          expect(
            await failureOf(rig.client.genres(TmdbKind.movie)),
            isA<TmdbUnreadable>(),
            reason: what,
          );
          expect(rig.store.writes, isEmpty, reason: what);
        }
        expect(
          rig.adapter.calls,
          hasLength(4),
          reason: 'each call asked again',
        );

        // A list's page of HTML is kept out the same way.
        rig.adapter.enqueue(html);
        expect(
          await failureOf(rig.client.list(TmdbList.nowPlayingMovies)),
          isA<TmdbUnreadable>(),
        );
        expect(rig.store.writes, isEmpty);

        // A good answer is stored, white space before it and a charset after
        // its type notwithstanding, and drift answers the next call.
        rig.adapter.enqueue(
          ScriptedAnswer.bytes(
            utf8.encode('\n  {"genres": [{"id": 101, "name": "Genre A"}]}'),
            headers: {
              'content-type': ['application/json;charset=utf-8'],
            },
          ),
        );
        expect(await rig.client.genres(TmdbKind.movie), const [
          TmdbGenreItem(101, 'Genre A'),
        ]);
        expect(rig.store.writes, ['GET $_api/genre/movie/list?language=en-US']);
        expect(await rig.client.genres(TmdbKind.movie), const [
          TmdbGenreItem(101, 'Genre A'),
        ]);
        expect(rig.adapter.calls, hasLength(6));
      },
    );
  });

  group('reading', () {
    test('a page reads page, total pages and total results; hasMore while '
        'page < totalPages', () async {
      final rig = _Rig()
        ..answer(
          _page([_film(1), _film(2)], page: 2, totalPages: 3, totalResults: 55),
        )
        ..answer(_page([_film(3)], page: 3, totalPages: 3, totalResults: 55));

      final second = await rig.client.list(TmdbList.nowPlayingMovies, page: 2);
      expect(
        second,
        TmdbPage<TmdbListItem>(
          items: [_filmItem(1), _filmItem(2)],
          page: 2,
          totalPages: 3,
          totalResults: 55,
        ),
      );
      expect(second.hasMore, isTrue);

      final last = await rig.client.list(TmdbList.nowPlayingMovies, page: 3);
      expect(
        (last.page, last.totalPages, last.totalResults, last.hasMore),
        (3, 3, 55, false),
      );
      expect(
        rig.adapter.calls.map((call) => call.uri.queryParameters['page']),
        ['2', '3'],
      );
    });

    test('hasMore is false at page 500, whatever total_pages says', () async {
      final rig = _Rig()
        ..answer(
          _page([_film(1)], page: 499, totalPages: 900, totalResults: 18000),
        )
        ..answer(
          _page([_film(2)], page: 500, totalPages: 900, totalResults: 18000),
        );

      final before = await rig.client.list(TmdbList.popularMovies, page: 499);
      expect(before.hasMore, isTrue);
      final last = await rig.client.list(TmdbList.popularMovies, page: 500);
      expect((last.page, last.totalPages), (500, 900));
      expect(last.hasMore, isFalse);
    });

    test('trending, all, keeps films and series and skips a person', () async {
      final rig = _Rig()
        ..answer(
          _page([
            _as('movie', _film(1)),
            _as('tv', _series(1001)),
            {
              'id': 9001,
              'media_type': 'person',
              'name': 'Person 9001',
              'known_for': [_as('movie', _film(2))],
            },
            _as('collection', _film(3)),
            _film(4),
            _as('tv', _series(1002)),
          ]),
        )
        // Elsewhere an item is of the list's kind.
        ..answer(_page([_as('tv', _series(1003)), _series(1004)]))
        ..answer(_page([_series(1005)]))
        ..answer(_page([_film(5)]))
        // A filtered trending list is discover's films.
        ..answer(_page([_film(6)]));

      expect((await rig.client.list(TmdbList.trendingAll)).items, [
        _filmItem(1),
        _seriesItem(1001),
        _seriesItem(1002),
      ]);
      expect((await rig.client.list(TmdbList.trendingTv)).items, [
        _seriesItem(1003),
        _seriesItem(1004),
      ]);
      expect((await rig.client.list(TmdbList.onTheAirTv)).items, [
        _seriesItem(1005),
      ]);
      expect((await rig.client.list(TmdbList.nowPlayingMovies)).items, [
        _filmItem(5),
      ]);
      final filtered = await rig.client.list(
        TmdbList.trendingAll,
        filters: const TmdbFilters(genreId: 101),
      );
      expect(filtered.items, [_filmItem(6)]);
      expect(rig.adapter.calls.last.uri.path, '/3/discover/movie');
    });

    test('an item with no id or no title is skipped, and a field of the wrong '
        'type is absent', () async {
      final rig = _Rig()
        ..answer({
          // A page number of the wrong type is the page asked; with no
          // total pages there is no more, and the total is what was read.
          'page': '1',
          'results': [
            {
              'id': 1,
              'title': 'Film 1',
              'vote_average': 8,
              'release_date': '',
              'poster_path': null,
              'backdrop_path': 42,
              'original_language': 7,
            },
            {'title': 'Film without an id'},
            {'id': '2', 'title': 'Film 2'},
            {'id': 2.5, 'title': 'Film 2.5'},
            {'id': 3},
            {'id': 4, 'title': ''},
            {'id': 5, 'title': 5},
            'Film 6',
            null,
            {
              'id': 7,
              'title': 'Film 7',
              'release_date': '2023-02-29',
              'vote_average': '7.5',
              'poster_path': '',
            },
            {'id': 8, 'title': 'Film 8', 'release_date': '2024-02-29 '},
            {'id': 9, 'title': 'Film 9', 'release_date': '2024-02-29'},
          ],
          'total_pages': null,
        });

      final page = await rig.client.list(TmdbList.nowPlayingMovies);
      expect(page.items, [
        const TmdbListItem(
          kind: TmdbKind.movie,
          id: 1,
          title: 'Film 1',
          voteAverage: 8,
        ),
        const TmdbListItem(kind: TmdbKind.movie, id: 7, title: 'Film 7'),
        const TmdbListItem(kind: TmdbKind.movie, id: 8, title: 'Film 8'),
        TmdbListItem(
          kind: TmdbKind.movie,
          id: 9,
          title: 'Film 9',
          releaseDate: DateTime.utc(2024, 2, 29),
        ),
      ]);
      expect(page.items.first.year, isNull);
      expect(page.items.last.year, 2024);
      expect(
        (page.page, page.totalPages, page.totalResults, page.hasMore),
        (1, 1, 4, false),
      );
      expect(rig.log.entries, isEmpty);
    });

    test('an answer that is no object, or whose results are no list, is '
        'unreadable', () async {
      final rig = _Rig();
      final answers = <String, ScriptedAnswer>{
        'a list': ScriptedAnswer.json([_film(1)]),
        'a string': ScriptedAnswer.json('results'),
        'results that are text': ScriptedAnswer.json({'results': 'none'}),
        'results that are an object': ScriptedAnswer.json({
          'results': {'id': 1},
        }),
        'results that are null': ScriptedAnswer.json({'results': null}),
        'no results': ScriptedAnswer.json({'page': 1}),
        'a page of HTML': ScriptedAnswer.bytes(
          utf8.encode('<html><body>made up</body></html>'),
          headers: {
            'content-type': ['text/html'],
          },
        ),
        'broken JSON': ScriptedAnswer.bytes(
          utf8.encode('{"results": ['),
          headers: {
            'content-type': ['application/json'],
          },
        ),
      };
      var page = 0;
      for (final MapEntry(key: what, value: answer) in answers.entries) {
        rig.adapter.enqueue(answer);
        page++;
        expect(
          await failureOf(
            rig.client.list(TmdbList.nowPlayingMovies, page: page),
          ),
          isA<TmdbUnreadable>(),
          reason: what,
        );
      }
      // Genres, search and suggestions read the same way.
      rig
        ..answer({
          'genres': {'id': 1},
        })
        ..answer({'results': 'none'})
        ..answer({'results': 7});
      expect(
        await failureOf(rig.client.genres(TmdbKind.movie)),
        isA<TmdbUnreadable>(),
      );
      expect(await failureOf(rig.client.search('star')), isA<TmdbUnreadable>());
      expect(
        await failureOf(rig.client.suggestions('star')),
        isA<TmdbUnreadable>(),
      );

      expect(rig.log.lines, [
        for (var n = 0; n < answers.length; n++)
          'tmdb: list failed (unreadable: FormatException)',
        'tmdb: genres failed (unreadable: FormatException)',
        'tmdb: search failed (unreadable: FormatException)',
        'tmdb: suggestions failed (unreadable: FormatException)',
      ]);
    });
  });

  group('failures', () {
    test('a 401 is refused, a 404 notFound', () async {
      final rig = _Rig();
      rig.adapter
        ..enqueue(_status(401))
        ..enqueue(_status(404));
      expect(
        await failureOf(rig.client.list(TmdbList.nowPlayingMovies)),
        isA<TmdbRefused>(),
      );
      expect(
        await failureOf(rig.client.genres(TmdbKind.tv)),
        isA<TmdbNotFound>(),
      );
      expect(rig.adapter.calls, hasLength(2), reason: 'neither is retried');
      expect(rig.log.lines, [
        'tmdb: list failed (refused)',
        'tmdb: genres failed (notFound)',
      ]);
      expect(rig.store.writes, isEmpty);
    });

    test("a 500 three times is offline, after sky_net's two retries", () {
      fakeAsync((async) {
        final rig = _Rig();
        for (var n = 0; n < 3; n++) {
          rig.adapter.enqueue(_status(500));
        }
        expect(
          settle(
            async,
            () => rig.client.list(TmdbList.nowPlayingMovies),
            time: const Duration(seconds: 5),
          ),
          isA<TmdbOffline>(),
        );
        expect(rig.adapter.calls, hasLength(3));
        expect(rig.log.lines, ['tmdb: list failed (offline)']);
      });
    });

    test('a connection error is offline', () {
      fakeAsync((async) {
        final rig = _Rig()..offline();
        expect(
          settle(
            async,
            () => rig.client.genres(TmdbKind.movie),
            time: const Duration(seconds: 5),
          ),
          isA<TmdbOffline>(),
        );
        expect(rig.adapter.calls, hasLength(3));

        // A refused certificate is no answer either, and is not retried.
        rig.adapter.enqueue(
          ScriptedAnswer.error(DioExceptionType.badCertificate),
        );
        expect(
          settle(async, () => rig.client.search('star')),
          isA<TmdbOffline>(),
        );
        expect(rig.adapter.calls, hasLength(4));
        expect(rig.log.lines, [
          'tmdb: genres failed (offline)',
          'tmdb: search failed (offline)',
        ]);
      });
    });

    // TMDB's 403 row (plan 3F, Rulings 3F-7 and 3F-35) takes only a 403 the
    // shared triage reads as refused. An outage, with no answer or with a
    // 5xx, stays a plain TmdbOffline: so once an AniList title's load reads
    // TmdbBlocked apart (Task 3F-5), an outage still shows the offline page
    // with Retry (Ruling 3K-14).
    test('an outage is still TmdbOffline, never TmdbBlocked', () {
      fakeAsync((async) {
        final rig = _Rig()..offline();
        final outages = <String, Object?>{};

        // A connection error, with no response, after sky_net's two retries.
        outages['a connection error'] = settle(
          async,
          () => rig.client.genres(TmdbKind.movie),
          time: const Duration(seconds: 5),
        );
        expect(rig.adapter.calls, hasLength(3));

        // A refused certificate, with no response, which is not retried.
        rig.adapter.enqueue(
          ScriptedAnswer.error(DioExceptionType.badCertificate),
        );
        outages['a refused certificate'] = settle(
          async,
          () => rig.client.search('star'),
        );
        expect(rig.adapter.calls, hasLength(4));

        // A 500 three times: a 5xx after sky_net's two retries.
        for (var n = 0; n < 3; n++) {
          rig.adapter.enqueue(_status(500));
        }
        outages['a 5xx after the retries'] = settle(
          async,
          () => rig.client.list(TmdbList.nowPlayingMovies),
          time: const Duration(seconds: 5),
        );
        expect(rig.adapter.calls, hasLength(7));

        for (final MapEntry(key: outage, value: failure) in outages.entries) {
          expect(failure, isA<TmdbOffline>(), reason: outage);
          expect(failure, isNot(isA<TmdbBlocked>()), reason: outage);
        }
        expect(rig.log.lines, [
          'tmdb: genres failed (offline)',
          'tmdb: search failed (offline)',
          'tmdb: list failed (offline)',
        ]);
      });
    });

    test('a 429 with Retry-After 2 is retried after 2 s, and answers', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..adapter.enqueue(
            _status(
              429,
              headers: {
                'retry-after': ['2'],
              },
            ),
          )
          ..answer(_page([_film(1)]));
        Object? outcome;
        unawaited(
          rig.client
              .list(TmdbList.nowPlayingMovies)
              .then<void>(
                (page) => outcome = page,
                onError: (Object error) => outcome = error,
              ),
        );

        async.elapse(const Duration(milliseconds: 1999));
        expect(rig.adapter.calls, hasLength(1));
        expect(outcome, isNull);

        async
          ..elapse(const Duration(milliseconds: 1))
          ..flushMicrotasks();
        expect(rig.adapter.calls, hasLength(2));
        expect(
          outcome,
          isA<TmdbPage<TmdbListItem>>().having((page) => page.items, 'items', [
            _filmItem(1),
          ]),
        );
        expect(rig.log.entries, isEmpty);
      });
    });

    test(
      'a 429 with Retry-After 30 is rateLimited at once, retryAfter 30 s',
      () {
        fakeAsync((async) {
          final rig = _Rig()
            ..adapter.enqueue(
              _status(
                429,
                headers: {
                  'retry-after': ['30'],
                },
              ),
            );
          // No time passes: the failure comes at once.
          expect(
            settle(async, () => rig.client.search('star')),
            isA<TmdbRateLimited>().having(
              (failure) => failure.retryAfter,
              'retryAfter',
              const Duration(seconds: 30),
            ),
          );
          expect(rig.adapter.calls, hasLength(1));
          expect(rig.log.lines, ['tmdb: search failed (rateLimited)']);
        });
      },
    );

    test('a cancel is MetadataCancelled, and logs nothing', () async {
      final rig = _Rig();
      rig.adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
      final token = CancelToken();
      final cancelled = failureOf(
        rig.client.list(TmdbList.nowPlayingMovies, cancelToken: token),
      );
      await pumpEventQueue();
      expect(rig.adapter.calls, hasLength(1));
      token.cancel();
      expect(await cancelled, isA<MetadataCancelled>());
      expect(rig.adapter.cancels, 1);

      // A token cancelled before the call sends nothing.
      final before = CancelToken()..cancel();
      for (final call in <Future<Object?> Function()>[
        () => rig.client.list(TmdbList.popularTv, cancelToken: before),
        () => rig.client.genres(TmdbKind.movie, cancelToken: before),
        () => rig.client.search('star', cancelToken: before),
        () => rig.client.suggestions('star', cancelToken: before),
      ]) {
        expect(await failureOf(call()), isA<MetadataCancelled>());
      }
      expect(rig.adapter.calls, hasLength(1));
      expect(rig.log.entries, isEmpty);
    });

    test("the caller's cancel token never holds the key's address", () async {
      final rig = _Rig();
      // Answered, refused, cancelled in flight and cancelled before: dio never
      // gets the caller's token, so it keeps no request on it (M3).
      final answered = CancelToken();
      rig
        ..answer(_page([_film(1)]))
        ..answer({'genres': <Object?>[]})
        ..answer(_page(<Object?>[]))
        ..answer(_page(<Object?>[]));
      await rig.client.list(TmdbList.nowPlayingMovies, cancelToken: answered);
      await rig.client.genres(TmdbKind.movie, cancelToken: answered);
      await rig.client.search('star', cancelToken: answered);
      await rig.client.suggestions('star', cancelToken: answered);

      final refused = CancelToken();
      rig.adapter.enqueue(_status(401));
      expect(
        await failureOf(
          rig.client.list(TmdbList.popularTv, cancelToken: refused),
        ),
        isA<TmdbRefused>(),
      );

      final inFlight = CancelToken();
      rig.adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
      final cancelled = failureOf(
        rig.client.genres(TmdbKind.tv, cancelToken: inFlight),
      );
      await pumpEventQueue();
      expect(rig.adapter.calls.last.uri.path, '/3/genre/tv/list');
      inFlight.cancel();
      expect(await cancelled, isA<MetadataCancelled>());
      expect(rig.adapter.cancels, 1, reason: "the caller's cancel was heard");

      final before = CancelToken()..cancel();
      expect(
        await failureOf(rig.client.search('moon', cancelToken: before)),
        isA<MetadataCancelled>(),
      );

      for (final (what, token) in [
        ('answered', answered),
        ('refused', refused),
        ('cancelled in flight', inFlight),
        ('cancelled before', before),
      ]) {
        expect(token.requestOptions, isNull, reason: what);
        if (token.cancelError case final error?) {
          for (final text in ['$error', '${error.requestOptions.uri}']) {
            expect(text, isNot(contains(_key)), reason: what);
            expect(text, isNot(contains('api_key')), reason: what);
            expect(text, isNot(contains('themoviedb')), reason: what);
          }
        }
      }
    });

    test("the caller's cancel reaches the call's own token while it runs, and "
        'nothing after', () async {
      // Without coalescing, the adapter sees the call's own request and its
      // token.
      final adapter = ScriptedAdapter();
      final dio = createSkyDio(const SkyHttpConfig(coalesce: false))
        ..httpClientAdapter = adapter;
      // The head of the chain counts each request dio lets in.
      var letIn = 0;
      dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) {
            letIn++;
            handler.next(options);
          },
        ),
      );
      final client = TmdbClient(dio: () => dio, apiKey: () => _key);

      final done = CancelToken();
      adapter.enqueue(ScriptedAnswer.json(_page([_film(1)])));
      await client.list(TmdbList.nowPlayingMovies, cancelToken: done);
      final ownDone = adapter.calls.single.cancelToken;
      expect(ownDone, isNotNull);
      expect(identical(ownDone, done), isFalse);
      done.cancel();
      await pumpEventQueue();
      expect(
        ownDone!.isCancelled,
        isFalse,
        reason: "an ended call's token is out of the caller's reach",
      );

      final running = CancelToken();
      adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
      final cancelled = failureOf(
        client.genres(TmdbKind.movie, cancelToken: running),
      );
      await pumpEventQueue();
      final ownRunning = adapter.calls.last.cancelToken;
      expect(identical(ownRunning, running), isFalse);
      running.cancel();
      expect(await cancelled, isA<MetadataCancelled>());
      expect(ownRunning!.isCancelled, isTrue);
      expect(adapter.cancels, 1);

      // A token cancelled before the call cancels the call's own at once, so
      // dio refuses the call before any interceptor, and nothing is sent.
      expect(letIn, 2);
      final before = CancelToken()..cancel();
      expect(
        await failureOf(client.suggestions('star', cancelToken: before)),
        isA<MetadataCancelled>(),
      );
      // dio runs each interceptor from a timer, so a call it let in would
      // reach the head of the chain only after the call had failed.
      await pumpEventQueue();
      expect(letIn, 2, reason: 'dio refused the call before its chain');
      expect(adapter.calls, hasLength(2));
    });

    // Plan 3A's final fix wave (item 18; the final review's M2): the link from
    // the caller's token holds nothing of a call once it has ended. A call's
    // own token holds dio's request options, whose address holds the key.
    test("nothing of a call stays reachable from the caller's token: after "
        '1,000 calls with one token and up to 16 collections, none of the '
        "calls' own tokens, whose requests hold the key, is alive", () async {
      // A network that keeps nothing, with no cache and no clearance, and weak
      // references to the tokens the calls gave dio, so that only the client
      // can keep them reachable.
      final dio = metadataDio(
        adapter: ForgetfulAdapter(
          (options) => options.uri.path.startsWith('/3/genre/')
              ? {'genres': <Object?>[]}
              : _page(<Object?>[]),
        ),
      );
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
      final client = TmdbClient(dio: () => dio, apiKey: () => _key);
      final caller = CancelToken();
      for (var n = 1; n <= 250; n++) {
        await client.list(
          TmdbList.nowPlayingMovies,
          page: n,
          cancelToken: caller,
        );
        await client.genres(
          n.isEven ? TmdbKind.movie : TmdbKind.tv,
          cancelToken: caller,
        );
        await client.search('star $n', cancelToken: caller);
        await client.suggestions('moon $n', cancelToken: caller);
      }
      expect(own, hasLength(1000));
      // The memo lets go of what it keeps, which holds no request anyway.
      client.onMemoryPressure(MemoryPressureLevel.critical);
      await collectGarbage(own);

      final alive = own.where((token) => token.target != null).length;
      expect(alive, 0, reason: "the calls' own tokens alive, of 1,000");
      // The caller's token lived through the collections, its listeners with
      // it: they reach nothing of the calls.
      expect(caller.isCancelled, isFalse);
    });

    test(
      "a failure is logged once, by its kind: 'tmdb: list failed (offline)', "
      'with no id, query or address',
      () {
        fakeAsync((async) {
          final rig = _Rig();
          const fiveSeconds = Duration(seconds: 5);
          rig.offline();
          expect(
            settle(
              async,
              () => rig.client.list(
                TmdbList.popularTv,
                filters: const TmdbFilters(genreId: 4242),
                page: 7,
              ),
              time: fiveSeconds,
            ),
            isA<TmdbOffline>(),
          );
          rig.offline();
          expect(
            settle(
              async,
              () => rig.client.genres(TmdbKind.tv),
              time: fiveSeconds,
            ),
            isA<TmdbOffline>(),
          );
          rig.offline();
          expect(
            settle(
              async,
              () => rig.client.search('made-up-query-7781'),
              time: fiveSeconds,
            ),
            isA<TmdbOffline>(),
          );
          rig.offline();
          expect(
            settle(
              async,
              () => rig.client.suggestions('made-up-query-7781'),
              time: fiveSeconds,
            ),
            isA<TmdbOffline>(),
          );

          expect(rig.log.entries, const [
            (LogLevel.warning, 'tmdb: list failed (offline)'),
            (LogLevel.warning, 'tmdb: genres failed (offline)'),
            (LogLevel.warning, 'tmdb: search failed (offline)'),
            (LogLevel.warning, 'tmdb: suggestions failed (offline)'),
          ]);
          for (final line in rig.log.lines) {
            for (final absent in [
              _key,
              'api_key',
              'made-up-query',
              'discover',
              'themoviedb',
              'http',
              '/3/',
            ]) {
              expect(line, isNot(contains(absent)));
            }
            expect(line, isNot(contains(RegExp(r'\d'))), reason: 'no id');
          }
        });
      },
    );

    test("a failure's text holds no address", () {
      fakeAsync((async) {
        final rig = _Rig();
        final failures = <Object?>[];
        final stacks = <StackTrace>[];
        void collect(Future<Object?> Function() call) {
          final outcome = settle(
            async,
            () => call().catchError((Object error, StackTrace stack) {
              stacks.add(stack);
              throw error;
            }),
            time: const Duration(seconds: 5),
          );
          failures.add(outcome);
        }

        rig.key = '';
        collect(() => rig.client.list(TmdbList.nowPlayingMovies));
        rig.key = _key;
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
        rig
          ..offline()
          ..answer({'results': 'none'});
        for (var page = 1; page <= 6; page++) {
          collect(() => rig.client.list(TmdbList.popularMovies, page: page));
        }
        final cancelled = CancelToken()..cancel();
        collect(() => rig.client.search('star', cancelToken: cancelled));

        expect(failures, [
          isA<TmdbNoKey>(),
          isA<TmdbRefused>(),
          isA<TmdbNotFound>(),
          isA<TmdbRateLimited>(),
          isA<TmdbOffline>(),
          isA<TmdbOffline>(),
          isA<TmdbUnreadable>(),
          isA<MetadataCancelled>(),
        ]);
        expect(
          [for (final failure in failures) '$failure'],
          [
            'TmdbFailure(noKey)',
            'TmdbFailure(refused)',
            'TmdbFailure(notFound)',
            'TmdbFailure(rateLimited)',
            'TmdbFailure(offline)',
            'TmdbFailure(offline)',
            'TmdbFailure(unreadable)',
            'MetadataCancelled',
          ],
        );
        expect(
          [for (final f in failures.whereType<TmdbFailure>()) f.kind],
          [
            'noKey',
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
            _key,
            'api_key',
            '/3/',
            'api.themoviedb.org',
            'https://',
          ]) {
            expect(text, isNot(contains(absent)));
          }
        }
        expect(failures, everyElement(isNot(isA<DioException>())));
      });
    });
  });

  // TMDB's 403 (plan 3F, Rulings 3F-7 and 3F-35). TMDB refuses a key with a
  // 401, so a 403 that is no bot check is a network or a region refusing
  // TMDB: read as offline, with Retry, where "the key was refused" would
  // mislead. The row is TMDB's client's alone: the shared triage still reads
  // that 403 as refused, for AniList and Trakt.
  group("TMDB's 403, over its stand-in", () {
    test(
      'a 403 that is no bot check is TmdbBlocked, a TmdbOffline, and its log '
      'line reads offline',
      () async {
        final rig = await _StandInRig.start();
        // No check's mark, as a firewall or a filtering proxy answers.
        rig.standIn.failNext(403);
        final failure = await failureOf(
          rig.client.list(TmdbList.nowPlayingMovies),
        );

        expect(failure, isA<TmdbBlocked>());
        expect(failure, isA<TmdbOffline>());
        expect(failure, isNot(isA<TmdbRefused>()));
        expect((failure as TmdbFailure).kind, 'offline');
        // Logged once, as any outage is; sent once, since sky_net retries no
        // 403.
        expect(rig.log.entries, const [
          (LogLevel.warning, 'tmdb: list failed (offline)'),
        ]);
        expect(rig.statuses, [403]);
      },
    );

    test('a 401 is still TmdbRefused', () async {
      final rig = await _StandInRig.start();
      rig.standIn.failNext(401);
      final failure = await failureOf(rig.client.genres(TmdbKind.movie));

      expect(failure, isA<TmdbRefused>());
      expect(failure, isNot(isA<TmdbOffline>()));
      expect(rig.log.entries, const [
        (LogLevel.warning, 'tmdb: genres failed (refused)'),
      ]);
      expect(rig.statuses, [401]);
    });

    test(
      'a 403 that is a bot check is still TmdbOffline, never TmdbBlocked',
      () async {
        final rig = await _StandInRig.start();
        // Cloudflare's mark, and the header of AWS WAF's check, each read by
        // the shared triage as no answer, before its refused row.
        rig.standIn
          ..failNext(403, headers: const {'cf-mitigated': 'challenge'})
          ..failNext(403, headers: const {'x-amzn-waf-action': 'challenge'});
        final failures = [
          await failureOf(rig.client.list(TmdbList.nowPlayingMovies)),
          await failureOf(rig.client.search('star')),
        ];

        for (final failure in failures) {
          expect(failure, isA<TmdbOffline>());
          expect(failure, isNot(isA<TmdbBlocked>()));
          expect(failure.runtimeType, TmdbOffline);
        }
        expect(rig.log.lines, [
          'tmdb: list failed (offline)',
          'tmdb: search failed (offline)',
        ]);
        expect(rig.statuses, [403, 403]);
      },
    );

    test(
      "TmdbBlocked's text is TmdbFailure(offline), and holds nothing else",
      () async {
        // Its kind is its parent's and it adds no field (D1), so its text is
        // an outage's: no status, no address and no word of its own.
        expect(const TmdbBlocked().kind, 'offline');
        expect('${const TmdbBlocked()}', 'TmdbFailure(offline)');
        expect('${const TmdbBlocked()}', '${const TmdbOffline()}');

        final rig = await _StandInRig.start();
        rig.standIn.failNext(403);
        final failure = await failureOf(rig.client.details(TmdbKind.movie, 1));
        expect(failure, isA<TmdbBlocked>());
        expect('$failure', 'TmdbFailure(offline)');
      },
    );

    test('neither failure, nor its log line, holds the key', () async {
      final rig = await _StandInRig.start();
      rig.standIn
        ..failNext(403)
        ..failNext(401);
      final blocked = await _failureAndStackOf(
        rig.client.list(
          TmdbList.popularTv,
          filters: const TmdbFilters(genreId: 4242),
        ),
      );
      final refused = await _failureAndStackOf(rig.client.season(1001, 1));
      expect(blocked.$1, isA<TmdbBlocked>());
      expect(refused.$1, isA<TmdbRefused>());

      // The made-up key went, as each request's api_key: compared as a truth
      // value, never printed.
      expect(rig.statuses, [403, 401]);
      expect(
        [
          for (final request in rig.standIn.requests)
            request.query['api_key'] == _key,
        ],
        [true, true],
      );

      expect(rig.log.lines, [
        'tmdb: list failed (offline)',
        'tmdb: season failed (refused)',
      ]);
      final texts = <String, String>{
        "the 403's failure": '${blocked.$1}',
        "the 403's stack": '${blocked.$2}',
        "the 401's failure": '${refused.$1}',
        "the 401's stack": '${refused.$2}',
        "the 403's log line": rig.log.lines.first,
        "the 401's log line": rig.log.lines.last,
      };
      for (final MapEntry(key: what, value: text) in texts.entries) {
        expect(text.contains(_key), isFalse, reason: what);
        expect(text.contains('api_key'), isFalse, reason: what);
      }
    });
  });

  group('search', () {
    test(
      'gives the name of a title where it was made, when it is another',
      () async {
        final rig = _Rig()
          ..answer(
            _page([
              {..._as('movie', _film(1)), 'original_title': 'दंगल'},
              {..._as('tv', _series(2)), 'original_name': 'दूसरा'},
              {..._as('movie', _film(3)), 'original_title': 'Film 3'},
              {..._as('movie', _film(4)), 'original_title': 4},
              _as('tv', _series(5)),
            ]),
          );
        final found = await rig.client.search('film');
        expect(
          [for (final item in found.items) item.originalTitle],
          ['दंगल', 'दूसरा', null, null, null],
        );
      },
    );

    test(
      'search asks /search/multi with the trimmed query, include_adult false, '
      'the page and the language; a person becomes their known_for, deduped '
      'by kind and id; the store saw no write',
      () async {
        final rig = _Rig()
          ..answer(
            _page(
              [
                _as('movie', _film(1)),
                _as('tv', _series(1001)),
                {
                  'id': 9001,
                  'media_type': 'person',
                  'name': 'Person 9001',
                  'known_for': [
                    // Seen already.
                    _as('movie', _film(1)),
                    // A known title without its kind is a film.
                    _film(2),
                    _as('tv', _series(1002)),
                    _as('tv', _series(1001)),
                    'Film 3',
                  ],
                },
                // A film whose id a series has is another title.
                _as('movie', _film(1001)),
                _as('collection', _film(4)),
                {'id': 9002, 'media_type': 'person', 'name': 'Person 9002'},
                {
                  'id': 9003,
                  'media_type': 'person',
                  'name': 'Person 9003',
                  'known_for': 'none',
                },
                // Seen in the person's titles.
                _as('movie', _film(2)),
                _as('tv', _series(1003)),
              ],
              page: 2,
              totalPages: 4,
              totalResults: 70,
            ),
          );

        final page = await rig.client.search(
          '  star  ',
          page: 2,
          language: 'hi-IN',
        );
        expect(page.items, [
          _filmItem(1),
          _seriesItem(1001),
          _filmItem(2),
          _seriesItem(1002),
          _filmItem(1001),
          _seriesItem(1003),
        ]);
        expect(
          (page.page, page.totalPages, page.totalResults, page.hasMore),
          (2, 4, 70, true),
        );
        final sent = rig.adapter.calls.single;
        expect(sent.uri.path, '/3/search/multi');
        expect(sent.uri.queryParameters, {
          'query': 'star',
          'include_adult': 'false',
          'page': '2',
          'language': 'hi-IN',
          'api_key': _key,
        });
        expect(sent.extra, isNot(contains(SkyNetExtra.cache)));
        expect(rig.store.writes, isEmpty);
      },
    );

    test(
      'an empty search query asks nothing and gives an empty page',
      () async {
        final rig = _Rig();
        for (final query in ['', '   ', '\n\t ']) {
          final page = await rig.client.search(query, page: 3);
          expect(page.items, isEmpty);
          expect(page.hasMore, isFalse);
        }
        // The key is read first, so with none an empty query is noKey too.
        final noKey = _Rig(key: '');
        for (final query in ['', '   ']) {
          expect(await failureOf(noKey.client.search(query)), isA<TmdbNoKey>());
        }
        await pumpEventQueue();
        expect(rig.adapter.calls, isEmpty);
        expect(noKey.adapter.calls, isEmpty);
        expect(noKey.log.entries, isEmpty);
      },
    );

    test(
      'a query in Kannada, or with & # ? and an emoji, is sent whole, and the '
      'page reads',
      () async {
        const queries = ['ಕನ್ನಡ ಚಿತ್ರ', 'tom & jerry #1? 🎬 50% a+b=c/d'];
        final rig = _Rig();
        for (final (n, query) in queries.indexed) {
          rig.answer(_page([_as('movie', _film(n + 1))]));
          final page = await rig.client.search(query);
          expect(page.items, [_filmItem(n + 1)], reason: query);

          final sent = rig.adapter.calls.last;
          expect(sent.uri.path, '/3/search/multi', reason: query);
          expect(sent.uri.fragment, isEmpty, reason: query);
          expect(sent.uri.queryParameters['query'], query);
          expect(
            sent.uri.queryParametersAll.keys,
            unorderedEquals(const [
              'query',
              'page',
              'language',
              'include_adult',
              'api_key',
            ]),
            reason: query,
          );
          // The own key keeps the query whole too.
          final own = sent.extra[SkyNetExtra.cacheKey]! as String;
          expect(
            Uri.parse(own.substring('GET '.length)).queryParameters['query'],
            query,
          );
        }
      },
    );
  });
}
