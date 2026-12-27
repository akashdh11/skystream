// Trakt's client (plan 3H, Ruling 3H-2; M1): the request core's headers, the
// clearance's opt-out and no cache policy, the client id read at each call,
// no request without a client id and a token, a failure mapped by 3A's
// classification and logged by its kind alone, a cancel, a finished call's
// own token let go, a remove, and a redirect never followed. Against
// Trakt's stand-in on the loopback (Task 3H-1), through the app's HTTP
// client (`metadataDio`) with sky_net's own adapter, a recording clearance
// hook and a recording cache; a request held in flight is a scripted
// adapter's, which sends nothing, and the let-go case's network keeps
// nothing.
//
// The client id and the token are made up, and no case prints either: each is
// compared as a truth value, and a text is checked to hold neither before any
// matcher that would print it (Ruling 3H-9's practice).
//
// After every case, each request that reached the clearance is checked to have
// carried the opt-out and no cache policy, and the cache to have been asked to
// keep nothing.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sky_data.dart'
    show
        MetadataCancelled,
        TrackerBlocked,
        TrackerFailure,
        TrackerNotFound,
        TrackerOffline,
        TrackerRateLimited,
        TrackerRefused,
        TrackerUnreadable,
        TrackerWrongApp,
        TraktClient,
        TraktEndpoints,
        TraktPlaybackItem,
        TraktPlaybackKind,
        skipClearanceExtra;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart'
    show
        ScriptedAdapter,
        ScriptedAnswer,
        StandInRequest,
        TestHttpServer,
        TraktStandIn,
        TraktStandInEntry;

import '../metadata/support/metadata_rig.dart';

/// A made-up client id and token. No real one reaches a test.
const String _clientId = 'fake-3h2-trakt-client-0117';
const String _token = 'fake-3h2-trakt-token-0117';

/// Another made-up client id, which the stand-in refuses.
const String _otherClientId = 'fake-3h2-other-client-0118';

/// What no text a case prints may hold, by what each is: the path only where
/// Ruling 3H-9 names it, never in a stand-in's record, which names its path
/// by design (I1).
const Map<String, String> _needles = {
  'the client id': _clientId,
  'the other client id': _otherClientId,
  'the token': _token,
  'a bearer': 'Bearer ',
};

/// Fails when any of [texts] holds a needle, or, with [path], the list's
/// path. Each is a truth value, so the failure prints none of them.
void _expectHoldNone(Iterable<String> texts, {bool path = true}) {
  for (final text in texts) {
    _needles.forEach((what, needle) {
      expect(text.contains(needle), isFalse, reason: 'a text holds $what');
    });
    if (path) {
      expect(
        text.contains('/sync/playback'),
        isFalse,
        reason: "a text holds the list's path",
      );
    }
  }
}

/// What [call] threw, checked to hold no needle in its text before a case
/// matches it. Fails the case when the call answered.
Future<Object> _failureOf(Future<Object?> call) async {
  final failure = await failureOf(call);
  _expectHoldNone(['$failure']);
  return failure;
}

/// [log]'s lines are [lines], each a warning, once checked to hold no
/// needle.
void _expectLog(RecordingLog log, List<String> lines) {
  _expectHoldNone(log.lines);
  expect(log.entries, [for (final line in lines) (LogLevel.warning, line)]);
}

/// Every rig the running case made, checked after it.
final List<_Rig> _rigs = [];

/// Trakt's stand-in on the loopback, started with the made-up client id and
/// token, and a client over the app's HTTP client with sky_net's own adapter,
/// a recording cache, a recording clearance hook and a log that keeps its
/// lines. The client reads [clientId] at each call, and counts the reads.
final class _Rig {
  // The root is read while the stand-in listens.
  _Rig._(this.standIn) : api = '${standIn.api}';

  /// Starts a rig serving [entries], closed when the case ends: the client
  /// first, then the stand-in.
  static Future<_Rig> start({
    List<TraktStandInEntry> entries = const [],
  }) async {
    final standIn = await TraktStandIn.start(
      clientId: _clientId,
      token: _token,
      entries: entries,
    );
    addTearDown(standIn.close);
    final rig = _Rig._(standIn);
    // Registered second, so it runs first: the client closes before its
    // server.
    addTearDown(() => rig.dio.close(force: true));
    _rigs.add(rig);
    return rig;
  }

  final TraktStandIn standIn;

  /// The stand-in's API root, as the client's endpoints hold it.
  final String api;
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(cache: store, hook: hook);

  /// The client id the client reads at its next call.
  String clientId = _clientId;

  /// How many times the client has read [clientId].
  int clientIdReads = 0;

  late final TraktClient client = TraktClient(
    dio: () => dio,
    clientId: () {
      clientIdReads++;
      return clientId;
    },
    endpoints: TraktEndpoints(api: api),
    log: log.call,
  );

  /// Each request the stand-in's routes answered, in order.
  List<StandInRequest> get requests => standIn.requests;

  /// Each request's method, path and status, in order.
  List<String> get sent => [
    for (final request in requests)
      '${request.method} ${request.path} ${request.status}',
  ];
}

/// Each of [extras], a request's, holds the clearance's opt-out and no cache
/// policy (Ruling 3H-2), once checked to hold no needle.
void _expectOffTheClearance(Iterable<Map<String, Object?>> extras) {
  for (final extra in extras) {
    _expectHoldNone([
      for (final MapEntry(:key, :value) in extra.entries) '$key: $value',
    ]);
    for (final MapEntry(:key, :value) in skipClearanceExtra.entries) {
      expect(extra, containsPair(key, value));
    }
    expect(extra.containsKey(SkyNetExtra.cache), isFalse, reason: 'a policy');
  }
}

/// Every request [rig]'s client sent passed the clearance with its opt-out and
/// no cache policy, and the cache was asked to keep nothing (Ruling 3H-2).
void _expectOffTheClearanceAndTheCache(_Rig rig) {
  _expectOffTheClearance(rig.hook.extras);
  expect(
    rig.store.writes.isEmpty,
    isTrue,
    reason: 'the cache was asked to write ${rig.store.writes.length} rows',
  );
}

/// The headers every request carries (Ruling 3H-2): `Content-Type`, version
/// 2, and the client id and the token, each [standIn]'s, compared as truth
/// values. No other header holds the client id or the token: checked first,
/// by truth values, so the exact matches after it print none (Ruling 3H-25,
/// I1).
void _expectTraktHeaders(TraktStandIn standIn, StandInRequest request) {
  final headers = request.headers;
  headers.forEach((name, value) {
    if (name == 'trakt-api-key' || name == 'authorization') return;
    _expectHoldNone([value]);
  });
  expect(headers['content-type'], 'application/json');
  expect(headers['trakt-api-version'], '2');
  expect(
    headers['trakt-api-key'] == standIn.clientId,
    isTrue,
    reason: 'the client id',
  );
  expect(
    headers['authorization'] == 'Bearer ${standIn.token}',
    isTrue,
    reason: 'the bearer token',
  );
}

/// A film the stand-in serves, and what the client reads of it.
final TraktStandInEntry _film = TraktStandInEntry.movie(
  id: 101,
  title: 'Stand-in Film 1',
  year: 2024,
  tmdb: 1,
  imdb: 'tt900000001',
  progress: 37.5,
  pausedAt: DateTime.utc(2026, 12, 1, 9, 30),
);
final TraktPlaybackItem _filmItem = TraktPlaybackItem(
  playbackId: 101,
  kind: TraktPlaybackKind.movie,
  title: 'Stand-in Film 1',
  tmdbId: 1,
  imdbId: 'tt900000001',
  progress: 37.5,
  pausedAt: DateTime.utc(2026, 12, 1, 9, 30),
);

/// An episode the stand-in serves, an hour older, and what the client reads
/// of it: its series' title and ids, and its own IMDb id apart.
final TraktStandInEntry _episode = TraktStandInEntry.episode(
  id: 102,
  show: 'Stand-in Series 1001',
  year: 2023,
  showTmdb: 1001,
  showImdb: 'tt910001001',
  season: 1,
  number: 2,
  title: 'Stand-in Episode 2',
  imdb: 'tt919000102',
  progress: 62.5,
  pausedAt: DateTime.utc(2026, 12, 1, 8, 30),
);
final TraktPlaybackItem _episodeItem = TraktPlaybackItem(
  playbackId: 102,
  kind: TraktPlaybackKind.episode,
  title: 'Stand-in Series 1001',
  tmdbId: 1001,
  imdbId: 'tt910001001',
  season: 1,
  episode: 2,
  episodeImdbId: 'tt919000102',
  progress: 62.5,
  pausedAt: DateTime.utc(2026, 12, 1, 8, 30),
);

void main() {
  setUp(() {
    holdToLoopback();
    _rigs.clear();
  });
  tearDown(() {
    _rigs.forEach(_expectOffTheClearanceAndTheCache);
  });

  test("playback sends the four headers, the clearance's opt-out and no cache "
      'policy, and reads the served list', () async {
    final rig = await _Rig.start(entries: [_episode, _film]);
    final first = await rig.client.playback(token: _token);
    final second = await rig.client.playback(token: _token);

    // Both asked the stand-in: nothing stood in for the second.
    expect(rig.sent, ['GET /sync/playback 200', 'GET /sync/playback 200']);
    for (final request in rig.requests) {
      _expectTraktHeaders(rig.standIn, request);
      // Truth values: a value there could be a secret.
      expect(request.query.isEmpty, isTrue, reason: 'no query');
      expect(request.body == null, isTrue, reason: 'no body');
    }

    // Each passed the clearance with its opt-out, and named no cache
    // policy: the store holds nothing after the two.
    _expectOffTheClearanceAndTheCache(rig);
    expect(rig.hook.extras.length, 2);

    // The served list, newest paused first, the same twice.
    expect(first, [_filmItem, _episodeItem]);
    expect(second, first);
    _expectLog(rig.log, []);
  });

  test('the client id is read at each call', () async {
    final rig = await _Rig.start(entries: [_film]);
    final client = rig.client;
    expect(rig.clientIdReads, 0, reason: 'none is read when it is made');

    await client.playback(token: _token);
    expect(rig.clientIdReads, 1);

    // Read again, and trimmed, as the token is.
    rig.clientId = '  $_clientId\t';
    await client.playback(token: ' $_token\n');
    expect(rig.clientIdReads, 2);

    // Another, read at the next call, is the one sent: the stand-in refuses
    // it, a 403 that is no check.
    rig.clientId = _otherClientId;
    expect(
      await _failureOf(client.playback(token: _token)),
      isA<TrackerWrongApp>(),
    );
    expect(rig.clientIdReads, 3);

    // A remove reads it too.
    rig.clientId = _clientId;
    await client.removePlayback(101, token: _token);
    expect(rig.clientIdReads, 4);

    // What each request carried, as truth values.
    final ids = [for (final r in rig.requests) r.headers['trakt-api-key']];
    expect(ids.length, 4);
    expect([
      ids[0] == _clientId,
      ids[1] == _clientId,
      ids[2] == _otherClientId,
      ids[3] == _clientId,
    ], everyElement(isTrue));
    expect(
      rig.requests[1].headers['authorization'] == 'Bearer $_token',
      isTrue,
      reason: 'the token trimmed',
    );
    expect(rig.sent, [
      'GET /sync/playback 200',
      'GET /sync/playback 200',
      'GET /sync/playback 403',
      'DELETE /sync/playback/101 204',
    ]);
    _expectLog(rig.log, ['trakt: playback failed (wrongApp)']);
  });

  test('an empty client id or a blank token is TrackerWrongApp: nothing sent, '
      'nothing logged', () async {
    final rig = await _Rig.start(entries: [_film]);
    for (final (clientId, token) in [
      ('', _token),
      ('   ', _token),
      ('\t\n', _token),
      (_clientId, ''),
      (_clientId, '   '),
      (_clientId, '\n'),
      ('', ''),
    ]) {
      rig.clientId = clientId;
      for (final call in <Future<Object?> Function()>[
        () => rig.client.playback(token: token),
        () => rig.client.removePlayback(101, token: token),
      ]) {
        final failure = await _failureOf(call());
        // The build's lack comes before the person's.
        if (clientId.trim().isEmpty) {
          expect(failure, isA<TrackerWrongApp>());
          expect('$failure', 'TrackerFailure(wrongApp)');
        } else {
          expect(failure, isA<TrackerRefused>());
          expect('$failure', 'TrackerFailure(refused)');
        }
      }
    }

    // Nothing else is looked at first: a caller's token cancelled already
    // meets the same answer, as TMDB's calls meet noKey.
    rig.clientId = '';
    final cancelled = CancelToken()..cancel();
    expect(
      await _failureOf(
        rig.client.playback(token: _token, cancelToken: cancelled),
      ),
      isA<TrackerWrongApp>(),
    );

    expect(rig.clientIdReads, 15, reason: 'once a call');
    expect(rig.requests.length, 0, reason: 'nothing reached the stand-in');
    expect(rig.hook.extras.length, 0, reason: 'nothing was sent');
    expect(rig.standIn.removed, isEmpty);
    _expectLog(rig.log, []);
  });

  test(
    "401 is TrackerRefused; a 403 with a check's headers TrackerBlocked, another "
    '403 TrackerWrongApp; 404 TrackerNotFound; 429 TrackerRateLimited with its '
    "Retry-After; 503 TrackerOffline once sky_net's retries are spent; each "
    "logged once as 'trakt: playback failed (<kind>)'",
    () async {
      final rig = await _Rig.start(entries: [_film]);
      Future<Object> listFailure() =>
          _failureOf(rig.client.playback(token: _token));

      rig.standIn.failNext(401);
      expect(await listFailure(), isA<TrackerRefused>());
      rig.standIn.failNext(403, headers: {'cf-mitigated': 'challenge'});
      expect(await listFailure(), isA<TrackerBlocked>());
      rig.standIn.failNext(403);
      expect(await listFailure(), isA<TrackerWrongApp>());
      rig.standIn.failNext(404);
      expect(await listFailure(), isA<TrackerNotFound>());
      // Past sky_net's 10 s cap, so it fails at once, never retried.
      rig.standIn.failNext(429, headers: {'retry-after': '30'});
      expect(
        await listFailure(),
        isA<TrackerRateLimited>().having(
          (failure) => failure.retryAfter,
          'retryAfter',
          const Duration(seconds: 30),
        ),
      );
      // A send and sky_net's two retries.
      rig.standIn.failNext(503, times: 3);
      final offline = await listFailure();
      expect(offline, isA<TrackerOffline>());

      expect(rig.sent, [
        'GET /sync/playback 401',
        'GET /sync/playback 403',
        'GET /sync/playback 403',
        'GET /sync/playback 404',
        'GET /sync/playback 429',
        'GET /sync/playback 503',
        'GET /sync/playback 503',
        'GET /sync/playback 503',
      ]);
      expect(rig.hook.extras.length, 8, reason: 'retries are requests');
      _expectLog(rig.log, [
        'trakt: playback failed (refused)',
        'trakt: playback failed (blocked)',
        'trakt: playback failed (wrongApp)',
        'trakt: playback failed (notFound)',
        'trakt: playback failed (rateLimited)',
        'trakt: playback failed (offline)',
      ]);
      // A failure names its kind alone.
      expect('$offline', 'TrackerFailure(offline)');
      expect(
        '${const TrackerRateLimited(retryAfter: Duration(seconds: 30))}',
        'TrackerFailure(rateLimited)',
      );
      expect(offline, isA<TrackerFailure>());
    },
  );

  test("a caller's cancel ends the call as MetadataCancelled, logging nothing, "
      "and the caller's token holds no request options", () async {
    final rig = await _Rig.start(entries: [_film]);

    // Cancelled before the call: nothing is sent.
    final before = CancelToken()..cancel();
    expect(
      await _failureOf(rig.client.playback(token: _token, cancelToken: before)),
      isA<MetadataCancelled>(),
    );
    expect(
      await _failureOf(
        rig.client.removePlayback(101, token: _token, cancelToken: before),
      ),
      isA<MetadataCancelled>(),
    );
    expect(rig.requests.length, 0, reason: 'nothing reached the stand-in');
    expect(rig.hook.extras.length, 0, reason: 'nothing was sent');

    // Answered: the caller's token was never dio's.
    final answered = CancelToken();
    expect(await rig.client.playback(token: _token, cancelToken: answered), [
      _filmItem,
    ]);
    await rig.client.removePlayback(101, token: _token, cancelToken: answered);
    expect(rig.standIn.removed, [101]);

    // Cancelled while sent: each request held in flight on a scripted
    // network, which sends nothing, under the client's default endpoints.
    final adapter = ScriptedAdapter()
      ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()))
      ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
    final dio = metadataDio(adapter: adapter);
    addTearDown(() => dio.close(force: true));
    final log = RecordingLog();
    final client = TraktClient(
      dio: () => dio,
      clientId: () => _clientId,
      log: log.call,
    );

    final listing = CancelToken();
    final listed = _failureOf(
      client.playback(token: _token, cancelToken: listing),
    );
    await pumpEventQueue();
    expect(adapter.calls.length, 1);
    _expectHoldNone(['${adapter.calls.single.uri}'], path: false);
    expect(
      '${adapter.calls.single.uri}',
      'https://api.trakt.tv/sync/playback',
      reason: "Trakt's own API by default",
    );
    listing.cancel();
    expect(await listed, isA<MetadataCancelled>());

    final removing = CancelToken();
    final removed = _failureOf(
      client.removePlayback(101, token: _token, cancelToken: removing),
    );
    await pumpEventQueue();
    expect(adapter.calls.length, 2);
    _expectHoldNone(['${adapter.calls.last.uri}'], path: false);
    expect(
      '${adapter.calls.last.uri}',
      'https://api.trakt.tv/sync/playback/101',
    );
    removing.cancel();
    expect(await removed, isA<MetadataCancelled>());
    expect(adapter.cancels, 2, reason: 'each cancel reached its request');
    _expectOffTheClearance([for (final call in adapter.calls) call.extra]);

    // dio keeps a request's options, its headers with them, on the token
    // it is given: never the caller's.
    for (final (what, token) in [
      ('cancelled before', before),
      ('answered', answered),
      ('cancelled while the list was asked', listing),
      ('cancelled while a remove was sent', removing),
    ]) {
      expect(token.requestOptions == null, isTrue, reason: what);
      if (token.cancelError case final error?) {
        final options = error.requestOptions;
        _expectHoldNone([
          '$error',
          '${options.uri}',
          '${options.headers}',
          '${options.extra}',
        ]);
      }
    }
    _expectLog(rig.log, []);
    _expectLog(log, []);
  });

  // Task 3H-2's review, M1 (Ruling 3H-25): the link from a caller's token
  // holds nothing of a call once it has ended, as 3A's clients prove of
  // theirs (tmdb_client_test.dart). A call's own token holds dio's request
  // options, whose headers hold the client id and the token.
  test("nothing of a finished call stays reachable from the caller's token: "
      'after 1,000 calls with one token and up to 16 collections, none of the '
      "calls' own tokens, whose requests hold the token, is alive", () async {
    // A network that keeps nothing, at a made-up host it never reaches, with
    // no cache and no clearance, and weak references to the tokens the calls
    // gave dio, so that only the client can keep them reachable.
    final dio = metadataDio(
      adapter: ForgetfulAdapter(
        (options) =>
            options.method == 'GET' ? <Object?>[] : <String, Object?>{},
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
    final log = RecordingLog();
    final client = TraktClient(
      dio: () => dio,
      clientId: () => _clientId,
      endpoints: const TraktEndpoints(api: 'https://api.trakt.example.test'),
      log: log.call,
    );
    final caller = CancelToken();
    for (var n = 1; n <= 500; n++) {
      expect(
        await client.playback(token: _token, cancelToken: caller),
        isEmpty,
      );
      await client.removePlayback(n, token: _token, cancelToken: caller);
    }
    expect(own, hasLength(1000));
    await collectGarbage(own);

    final alive = own.where((token) => token.target != null).length;
    expect(alive, 0, reason: "the calls' own tokens alive, of 1,000");
    // The caller's token lived through the collections, its listeners with
    // it: they reach nothing of the calls.
    expect(caller.isCancelled, isFalse);
    _expectLog(log, []);
  });

  test(
    'removePlayback sends DELETE /sync/playback/<id> with the headers and the '
    "opt-out; a 204 completes; a 404 is TrackerNotFound, logged as 'trakt: "
    "remove failed (notFound)'",
    () async {
      final rig = await _Rig.start(entries: [_film, _episode]);
      await rig.client.removePlayback(101, token: _token);

      expect(rig.standIn.removed, [101]);
      expect(rig.sent, ['DELETE /sync/playback/101 204']);
      _expectTraktHeaders(rig.standIn, rig.requests.single);
      expect(rig.requests.single.query.isEmpty, isTrue, reason: 'no query');
      expect(rig.requests.single.body == null, isTrue, reason: 'no body');
      _expectOffTheClearanceAndTheCache(rig);
      expect(rig.hook.extras.length, 1);
      _expectLog(rig.log, []);

      // Gone already, as an entry removed from another device is: the
      // route's own 404.
      expect(
        await _failureOf(rig.client.removePlayback(101, token: _token)),
        isA<TrackerNotFound>(),
      );
      expect(rig.sent.last, 'DELETE /sync/playback/101 404');
      _expectLog(rig.log, ['trakt: remove failed (notFound)']);

      // The list holds the rest.
      expect(await rig.client.playback(token: _token), [_episodeItem]);
      expect(rig.standIn.removed, [101]);
    },
  );

  test("a 3xx isn't followed: a 302 whose Location is another loopback port "
      'reaches nothing there, and reads TrackerUnreadable, for the list and a '
      'remove', () async {
    final rig = await _Rig.start(entries: [_film]);
    final elsewhere = await TestHttpServer.start();
    addTearDown(elsewhere.close);
    // Whether each request went with dart:io told to follow a redirect.
    final follows = <bool>[];
    rig.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          follows.add(options.followRedirects);
          handler.next(options);
        },
      ),
    );

    rig.standIn.failNext(
      302,
      headers: {'location': '${elsewhere.base.resolve('sync/playback')}'},
    );
    expect(
      await _failureOf(rig.client.playback(token: _token)),
      isA<TrackerUnreadable>(),
    );
    rig.standIn.failNext(
      302,
      headers: {'location': '${elsewhere.base.resolve('sync/playback/101')}'},
    );
    expect(
      await _failureOf(rig.client.removePlayback(101, token: _token)),
      isA<TrackerUnreadable>(),
    );

    // Nothing reached the other port, so no client id did. Counted, never
    // printed: that server's records hold every header.
    expect(elsewhere.requests.length, 0, reason: 'a redirect was followed');
    expect(rig.sent, [
      'GET /sync/playback 302',
      'DELETE /sync/playback/101 302',
    ]);
    expect(follows, [false, false]);
    expect(rig.standIn.removed, isEmpty);
    _expectLog(rig.log, [
      'trakt: playback failed (unreadable)',
      'trakt: remove failed (unreadable)',
    ]);
  });
}
