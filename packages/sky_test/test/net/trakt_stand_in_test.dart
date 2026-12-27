import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// The client id and the token each case's stand-in is started with: made up,
/// and named so. No case prints either: each compares them as truth values.
const _clientId = 'fake-trakt-client-3h1';
const _token = 'fake-trakt-token-3h1';

/// A JSON object, as dart:convert reads one.
typedef _Json = Map<String, dynamic>;

/// When the hand-made entries are paused: the newest at this time, each other
/// some hours before it.
final _now = DateTime.utc(2026, 12, 2, 20);

/// Stand-in Film 1, paused part way: an entry with playback id [id], paused
/// [hoursAgo] hours before [_now].
TraktStandInEntry _film(int id, {int hoursAgo = 0}) => TraktStandInEntry.movie(
  id: id,
  title: 'Stand-in Film 1',
  tmdb: 1,
  imdb: 'tt900000001',
  progress: 50,
  pausedAt: _now.subtract(Duration(hours: hoursAgo)),
);

/// An answer of the stand-in, read whole.
final class _Answer {
  const _Answer(this.status, this.headers, this.body);

  final int status;
  final HttpHeaders headers;

  /// The body as text: empty when there was none.
  final String body;

  /// The body as JSON.
  Object? get json => jsonDecode(body);
}

void main() {
  late TraktStandIn standIn;
  late HttpClient client;

  setUp(() async {
    standIn = await TraktStandIn.start(clientId: _clientId, token: _token);
    addTearDown(standIn.close);
    // A real client that goes straight to the loopback server, whatever
    // http_proxy says.
    client = HttpClient()..findProxy = (_) => 'DIRECT';
    // Registered second, so it runs first: the stand-in outlives its client.
    addTearDown(() => client.close(force: true));
  });

  /// Sends [method] to [path] under the API of [server], the case's stand-in
  /// unless given, with the headers v2 sends: `Content-Type:
  /// application/json`, and `trakt-api-version` [version], `trakt-api-key`
  /// [key] and `Authorization` [authorization], each left out when null.
  Future<_Answer> send(
    String method,
    String path, {
    String? version = '2',
    String? key = _clientId,
    String? authorization = 'Bearer $_token',
    TraktStandIn? server,
  }) async {
    final request = await client.openUrl(
      method,
      Uri.parse('${(server ?? standIn).api}$path'),
    );
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    if (version != null) request.headers.set('trakt-api-version', version);
    if (key != null) request.headers.set('trakt-api-key', key);
    if (authorization != null) {
      request.headers.set(HttpHeaders.authorizationHeader, authorization);
    }
    final response = await request.close();
    return _Answer(
      response.statusCode,
      response.headers,
      await utf8.decodeStream(response),
    );
  }

  /// The playback ids of the list [server] answers now, in its order, once
  /// the answer is seen to be a 200.
  Future<List<Object?>> listedIds({
    TraktStandIn? server,
    String key = _clientId,
    String token = _token,
  }) async {
    final answer = await send(
      'GET',
      '/sync/playback',
      key: key,
      authorization: 'Bearer $token',
      server: server,
    );
    expect(answer.status, HttpStatus.ok);
    return [
      for (final entry in answer.json! as List<dynamic>) (entry as _Json)['id'],
    ];
  }

  test('GET /sync/playback with the client id, the token and version 2 '
      "answers the served entries in Trakt's shape", () async {
    final film = TraktStandInEntry.movie(
      id: 101,
      title: 'Stand-in Film 3',
      year: 2003,
      tmdb: 3,
      imdb: 'tt900000003',
      progress: 42.5,
      pausedAt: _now,
    );
    final episode = TraktStandInEntry.episode(
      id: 102,
      show: 'Stand-in Series 1001',
      year: 2001,
      showTmdb: 1001,
      showImdb: 'tt910001001',
      season: 2,
      number: 3,
      title: 'Stand-in Episode 3',
      imdb: 'tt919999993',
      progress: 7,
      pausedAt: _now.subtract(const Duration(hours: 1)),
    );
    // A film with its IMDb id alone, and an episode lacking every id, its
    // show's and its own.
    final imdbOnly = TraktStandInEntry.movie(
      id: 103,
      title: 'Stand-in Film 5',
      imdb: 'tt900000005',
      progress: 90,
      pausedAt: _now.subtract(const Duration(hours: 2)),
    );
    final bare = TraktStandInEntry.episode(
      id: 104,
      show: 'Stand-in Series 1002',
      season: 1,
      number: 1,
      progress: 12,
      pausedAt: _now.subtract(const Duration(hours: 3)),
    );
    // Served in no order: answered newest paused first.
    standIn.serve([bare, imdbOnly, film, episode]);

    final answer = await send('GET', '/sync/playback');
    expect(answer.status, HttpStatus.ok);
    expect(
      answer.headers.value(HttpHeaders.contentTypeHeader),
      'application/json; charset=utf-8',
    );
    final list = answer.json! as List<dynamic>;
    expect(list, [
      {
        'id': 101,
        'progress': 42.5,
        'paused_at': '2026-12-02T20:00:00.000Z',
        'type': 'movie',
        'movie': {
          'title': 'Stand-in Film 3',
          'year': 2003,
          'ids': {'imdb': 'tt900000003', 'tmdb': 3},
        },
      },
      {
        'id': 102,
        'progress': 7.0,
        'paused_at': '2026-12-02T19:00:00.000Z',
        'type': 'episode',
        'episode': {
          'season': 2,
          'number': 3,
          'title': 'Stand-in Episode 3',
          'ids': {'imdb': 'tt919999993'},
        },
        'show': {
          'title': 'Stand-in Series 1001',
          'year': 2001,
          'ids': {'imdb': 'tt910001001', 'tmdb': 1001},
        },
      },
      {
        'id': 103,
        'progress': 90.0,
        'paused_at': '2026-12-02T18:00:00.000Z',
        'type': 'movie',
        'movie': {
          'title': 'Stand-in Film 5',
          'year': null,
          'ids': {'imdb': 'tt900000005'},
        },
      },
      {
        'id': 104,
        'progress': 12.0,
        'paused_at': '2026-12-02T17:00:00.000Z',
        'type': 'episode',
        'episode': {
          'season': 1,
          'number': 1,
          'title': null,
          'ids': <String, Object?>{},
        },
        'show': {
          'title': 'Stand-in Series 1002',
          'year': null,
          'ids': <String, Object?>{},
        },
      },
    ]);
    // An id an entry lacks is left out of its ids, not given as null.
    final imdbOnlyIds = ((list[2] as _Json)['movie'] as _Json)['ids'] as _Json;
    expect(imdbOnlyIds.containsKey('tmdb'), isFalse);
    // Each is the entry's toJson, as JSON carries it.
    expect(list, [
      film.toJson(),
      episode.toJson(),
      imdbOnly.toJson(),
      bare.toJson(),
    ]);
    // A time given in another zone goes in UTC, the same moment.
    final local = DateTime(2026, 12, 2, 9, 30);
    final pausedAt =
        TraktStandInEntry.movie(
              id: 1,
              title: 'Stand-in Film 1',
              progress: 1,
              pausedAt: local,
            ).toJson()['paused_at']!
            as String;
    expect(pausedAt, endsWith('Z'));
    expect(DateTime.parse(pausedAt).isAtSameMomentAs(local), isTrue);

    // It reads no query: a page and a limit ask the whole list again.
    final paged = await send('GET', '/sync/playback?page=2&limit=1');
    expect(paged.status, HttpStatus.ok);
    expect(paged.json, list);

    // Each request is recorded, with the status it was answered with.
    final requests = standIn.requests;
    expect(requests.length, 2);
    expect(requests.map((request) => request.method), ['GET', 'GET']);
    expect(requests.map((request) => request.path), [
      '/sync/playback',
      '/sync/playback',
    ]);
    expect(requests.map((request) => request.status), [200, 200]);
    expect(requests[1].query, {'page': '2', 'limit': '1'});
    // The API is on the loopback address, with no trailing slash.
    expect('${standIn.api}', matches(RegExp(r'^http://127\.0\.0\.1:\d+$')));
  });

  test('a version other than 2 is 400, another client id 403, and another or '
      'missing bearer token 401, each recorded with its status', () async {
    standIn.serve([_film(100)]);
    const list = '/sync/playback';
    final cases = <(String, _Answer, int)>[
      // An address whose query is not UTF-8, ahead of every check.
      (
        'a query that is not UTF-8',
        await send('GET', '$list?x=%FF', authorization: null),
        400,
      ),
      ('version 1', await send('GET', list, version: '1'), 400),
      ('version 3', await send('GET', list, version: '3'), 400),
      ('version 2.0', await send('GET', list, version: '2.0'), 400),
      ('an empty version', await send('GET', list, version: ''), 400),
      ('no version', await send('GET', list, version: null), 400),
      ('another client id', await send('GET', list, key: 'another-fake'), 403),
      ('an empty client id', await send('GET', list, key: ''), 403),
      ('no client id', await send('GET', list, key: null), 403),
      (
        'another token',
        await send('GET', list, authorization: 'Bearer another-fake'),
        401,
      ),
      ('no token', await send('GET', list, authorization: null), 401),
      (
        'an empty bearer',
        await send('GET', list, authorization: 'Bearer '),
        401,
      ),
      ('the token alone', await send('GET', list, authorization: _token), 401),
      (
        'another scheme',
        await send('GET', list, authorization: 'Basic $_token'),
        401,
      ),
      // In this order: the version first, then the client id, then the token.
      (
        'all three wrong',
        await send(
          'GET',
          list,
          version: '1',
          key: 'another-fake',
          authorization: null,
        ),
        400,
      ),
      (
        'the client id and the token wrong',
        await send('GET', list, key: 'another-fake', authorization: null),
        403,
      ),
      // A DELETE is checked the same way.
      (
        'a DELETE with another version',
        await send('DELETE', '/sync/playback/100', version: '3'),
        400,
      ),
      (
        'a DELETE with another client id',
        await send('DELETE', '/sync/playback/100', key: 'another-fake'),
        403,
      ),
      (
        'a DELETE with no token',
        await send('DELETE', '/sync/playback/100', authorization: null),
        401,
      ),
    ];
    for (final (what, answer, status) in cases) {
      // No value from the request, compared as a truth value before any
      // matcher could print the body.
      expect(
        [_token, _clientId, 'another-fake'].any(answer.body.contains),
        isFalse,
        reason: what,
      );
      expect(answer.status, status, reason: what);
      // In words of the stand-in's own.
      expect(answer.json, {'error': isA<String>()}, reason: what);
    }
    expect(standIn.requests.map((request) => request.status), [
      for (final (_, _, status) in cases) status,
    ]);
    expect(standIn.requests.map((request) => request.method), [
      for (final (what, _, _) in cases)
        what.startsWith('a DELETE') ? 'DELETE' : 'GET',
    ]);
    // A refused DELETE removes nothing.
    expect(await listedIds(), [100]);
    expect(standIn.removed, isEmpty);
  });

  test('DELETE /sync/playback/<id> answers 204 and drops the entry, the next '
      'GET lacking it; an unknown id is 404; removed lists the ids '
      'deleted', () async {
    standIn.serve([
      _film(100),
      _film(101, hoursAgo: 1),
      _film(102, hoursAgo: 2),
    ]);
    final gone = await send('DELETE', '/sync/playback/101');
    expect(gone.status, HttpStatus.noContent);
    expect(gone.body, isEmpty);
    expect(gone.headers.contentType, isNull);
    expect(await listedIds(), [100, 102]);
    expect(standIn.removed, [101]);

    // An id the list no longer holds: the route's own 404.
    final again = await send('DELETE', '/sync/playback/101');
    expect(again.status, HttpStatus.notFound);
    expect(again.json, {'error': isA<String>()});
    expect(standIn.removed, [101]);

    expect((await send('DELETE', '/sync/playback/102')).status, 204);
    expect(await listedIds(), [100]);
    expect(standIn.removed, [101, 102]);

    // An id never served has no route: the server's 404, not recorded.
    final recorded = standIn.requests.length;
    expect(
      (await send('DELETE', '/sync/playback/999')).status,
      HttpStatus.notFound,
    );
    expect(standIn.requests.length, recorded);

    // Each routed DELETE is recorded with its status.
    expect(
      [
        for (final request in standIn.requests)
          if (request.method == 'DELETE') (request.path, request.status),
      ],
      [
        ('/sync/playback/101', 204),
        ('/sync/playback/101', 404),
        ('/sync/playback/102', 204),
      ],
    );
    // A test cannot change what was removed.
    expect(() => standIn.removed.add(1), throwsUnsupportedError);
  });

  test('another method on a route is 405; a path with no route is 404 and not '
      'recorded', () async {
    standIn.serve([_film(100)]);
    for (final (method, path, allowed) in [
      ('POST', '/sync/playback', 'GET'),
      ('PUT', '/sync/playback', 'GET'),
      ('DELETE', '/sync/playback', 'GET'),
      ('GET', '/sync/playback/100', 'DELETE'),
      ('POST', '/sync/playback/100', 'DELETE'),
    ]) {
      final answer = await send(method, path);
      final what = '$method $path';
      // No value from the request, as a truth value, as above.
      expect(
        [_token, _clientId, 'another-fake'].any(answer.body.contains),
        isFalse,
        reason: what,
      );
      expect(answer.status, HttpStatus.methodNotAllowed, reason: what);
      expect(answer.headers.value('allow'), allowed, reason: what);
      expect(answer.json, {'error': isA<String>()}, reason: what);
    }
    // The checks come first: such a request with no token is a 401.
    expect(
      (await send('POST', '/sync/playback', authorization: null)).status,
      HttpStatus.unauthorized,
    );
    // Nothing was removed, and each was recorded with its status.
    expect(await listedIds(), [100]);
    expect(standIn.removed, isEmpty);
    expect(standIn.requests.map((request) => request.status), [
      405,
      405,
      405,
      405,
      405,
      401,
      200,
    ]);

    // A path with no route is the server's 404, with no check, recorded
    // nowhere, and it takes no armed failure.
    standIn.failNext(HttpStatus.serviceUnavailable);
    final recorded = standIn.requests.length;
    for (final path in [
      '/sync/playback/',
      '/sync/playbacks',
      '/sync/history',
      '/sync/playback/999',
      '/sync/playback/100/more',
      '/oauth/device/code',
      '/',
    ]) {
      expect((await send('GET', path)).status, 404, reason: path);
      expect(
        (await send('DELETE', path, authorization: null)).status,
        404,
        reason: path,
      );
    }
    expect(standIn.requests.length, recorded);
    // The failure is still armed: the next routed request takes it.
    expect(
      (await send('GET', '/sync/playback')).status,
      HttpStatus.serviceUnavailable,
    );
  });

  test(
    'failNext answers ahead of the checks, in the order armed, then the list '
    'again',
    () async {
      standIn
        ..serve([_film(100)])
        ..failNext(
          HttpStatus.serviceUnavailable,
          times: 2,
          headers: {'retry-after': '7'},
          body: {'error': 'stand-in busy'},
        )
        ..failNext(HttpStatus.tooManyRequests, headers: {'retry-after': '30'});

      // A request with none of Trakt's headers takes the first.
      final bare = await send(
        'GET',
        '/sync/playback',
        version: null,
        key: null,
        authorization: null,
      );
      expect(bare.status, HttpStatus.serviceUnavailable);
      expect(bare.headers.value('retry-after'), '7');
      expect(bare.json, {'error': 'stand-in busy'});
      // A DELETE with another token takes the second, and removes nothing.
      final deleted = await send(
        'DELETE',
        '/sync/playback/100',
        authorization: 'Bearer another-fake',
      );
      expect(deleted.status, HttpStatus.serviceUnavailable);
      expect(deleted.headers.value('retry-after'), '7');
      // Then the one armed after them, with no body.
      final limited = await send('GET', '/sync/playback');
      expect(limited.status, HttpStatus.tooManyRequests);
      expect(limited.headers.value('retry-after'), '30');
      expect(limited.body, isEmpty);
      // Then the list again, whole.
      expect(await listedIds(), [100]);
      expect(standIn.removed, isEmpty);

      // A scripted 200 goes as it is armed: JSON, or text with its own type.
      standIn
        ..failNext(
          HttpStatus.ok,
          body: [
            {'id': 'not a number'},
          ],
        )
        ..failNext(
          HttpStatus.ok,
          headers: {'content-type': 'text/html'},
          body: '<html>portal</html>',
        );
      final scripted = await send('GET', '/sync/playback');
      expect(scripted.status, HttpStatus.ok);
      expect(scripted.json, [
        {'id': 'not a number'},
      ]);
      final portal = await send('GET', '/sync/playback');
      expect(
        portal.headers.value(HttpHeaders.contentTypeHeader),
        startsWith('text/html'),
      );
      expect(portal.body, '<html>portal</html>');
      expect(await listedIds(), [100]);
      // A failure with a header dart:io refuses to send is a 500 in the
      // stand-in's error shape, the sound header beside it gone with it.
      standIn.failNext(
        HttpStatus.serviceUnavailable,
        headers: {'retry-after': '2', 'x-probe': 'a\nb'},
      );
      final refused = await send('GET', '/sync/playback');
      expect(refused.status, HttpStatus.internalServerError);
      expect(refused.headers.value('retry-after'), isNull);
      expect(refused.json, {'error': isA<String>()});
      // Each recorded with the status it went with.
      expect(standIn.requests.map((request) => request.status), [
        503,
        503,
        429,
        200,
        200,
        200,
        200,
        500,
      ]);

      // Refused when armed, as every stand-in's failNext is: nothing is armed.
      expect(
        () => standIn.failNext(HttpStatus.internalServerError, times: 0),
        throwsRangeError,
      );
      expect(() => standIn.failNext(600), throwsRangeError);
      expect(
        () => standIn.failNext(
          HttpStatus.serviceUnavailable,
          headers: {'content-length': '5'},
        ),
        throwsArgumentError,
      );
      expect(await listedIds(), [100]);
    },
  );

  test('serve replaces the list', () async {
    final first = [_film(100), _film(101, hoursAgo: 1)];
    standIn.serve(first);
    expect(await listedIds(), [100, 101]);
    // It serves a copy: the list it was given can change after.
    first.add(_film(102, hoursAgo: 2));
    expect(await listedIds(), [100, 101]);

    standIn.serve([_film(200, hoursAgo: 4), _film(201, hoursAgo: 3)]);
    expect(await listedIds(), [201, 200]);
    // The entries it replaced are gone, so their DELETE is a 404.
    expect((await send('DELETE', '/sync/playback/100')).status, 404);
    expect((await send('DELETE', '/sync/playback/200')).status, 204);
    expect(await listedIds(), [201]);
    expect(standIn.removed, [200]);

    // Entries paused at the same time keep the order they were served in.
    standIn.serve([_film(301), _film(300)]);
    expect(await listedIds(), [301, 300]);
    standIn.serve([_film(300), _film(301)]);
    expect(await listedIds(), [300, 301]);

    // An empty list is answered as one. What was removed stays removed.
    standIn.serve(const []);
    expect(await listedIds(), isEmpty);
    expect(standIn.removed, [200]);

    // A stand-in started with entries serves them the same way.
    final started = await TraktStandIn.start(
      clientId: _clientId,
      token: _token,
      entries: [_film(400, hoursAgo: 1), _film(401)],
    );
    addTearDown(started.close);
    expect(await listedIds(server: started), [401, 400]);
    expect(
      (await send('DELETE', '/sync/playback/400', server: started)).status,
      204,
    );
    expect(started.removed, [400]);
  });

  test("traktStandInEntries gives newest paused first, ids keyed to "
      "TmdbStandIn's catalogue, every fifth film and show by IMDb id alone, "
      'one film with no id, one series paused at two episodes', () async {
    final now = DateTime.utc(2026, 12, 2, 20);
    final entries = [
      for (final entry in traktStandInEntries(now: now)) entry.toJson(),
    ];
    // Ten films, ten episodes of as many series, and one more episode of the
    // last series.
    expect(entries, hasLength(21));
    // Newest paused first, an hour apart back from now; playback ids from
    // 100; progress from 5 to 95.
    expect(
      [
        for (final entry in entries)
          DateTime.parse(entry['paused_at']! as String),
      ],
      [for (var i = 0; i < 21; i++) now.subtract(Duration(hours: i))],
    );
    expect(
      [for (final entry in entries) entry['id']],
      [for (var i = 0; i < 21; i++) 100 + i],
    );
    expect([
      for (final entry in entries) entry['progress'],
    ], everyElement(allOf(isA<double>(), inInclusiveRange(5, 95))));

    // The films: film n is TMDB's film n, with its IMDb id; the fifth has
    // its IMDb id alone, and the tenth, the last, no id at all.
    final films = [
      for (final entry in entries)
        if (entry['type'] == 'movie') entry['movie']! as Map<String, Object?>,
    ];
    expect(films, [
      for (var n = 1; n <= 10; n++)
        {
          'title': 'Stand-in Film $n',
          'year': null,
          'ids': switch (n) {
            5 => {'imdb': 'tt900000005'},
            10 => <String, Object?>{},
            _ => {'imdb': 'tt90000000$n', 'tmdb': n},
          },
        },
    ]);

    // The episodes: the k-th is of TMDB's series 1000 + k, season 1 + k % 2,
    // number 1 + k % 3; the fifth and tenth shows have their IMDb ids alone;
    // the tenth, the last, is paused at one more episode, an hour older.
    final episodes = [
      for (final entry in entries)
        if (entry['type'] == 'episode') entry,
    ];
    expect(episodes, hasLength(11));
    expect(entries.sublist(10), episodes);
    for (var k = 1; k <= 11; k++) {
      final series = 1000 + (k == 11 ? 10 : k);
      final show = episodes[k - 1]['show']! as Map<String, Object?>;
      expect(show, {
        'title': 'Stand-in Series $series',
        'year': null,
        'ids': {'imdb': 'tt91000$series', if (series % 5 != 0) 'tmdb': series},
      }, reason: 'episode $k');
      final episode = episodes[k - 1]['episode']! as Map<String, Object?>;
      expect(episode['title'], isNull, reason: 'episode $k');
      expect(episode['ids'], isEmpty, reason: 'episode $k');
      if (k <= 10) {
        expect(
          (episode['season'], episode['number']),
          (1 + k % 2, 1 + k % 3),
          reason: 'episode $k',
        );
      }
    }
    // One series paused at two episodes: the last, at two of one season.
    final seriesOf = [
      for (final entry in episodes)
        (entry['show']! as Map<String, Object?>)['title'],
    ];
    expect(
      {
        for (final title in seriesOf.toSet())
          title: seriesOf.where((t) => t == title).length,
      }.entries.where((entry) => entry.value == 2).map((entry) => entry.key),
      ['Stand-in Series 1010'],
    );
    final last = episodes[9]['episode']! as Map<String, Object?>;
    final more = episodes[10]['episode']! as Map<String, Object?>;
    expect(more['season'], last['season']);
    expect(more['number'], isNot(last['number']));
    expect(
      DateTime.parse(episodes[9]['paused_at']! as String)
          .difference(DateTime.parse(episodes[10]['paused_at']! as String)),
      const Duration(hours: 1),
    );

    // Keyed to TmdbStandIn's catalogue: each TMDB id is its title's, each
    // IMDb id finds it, and each episode is in its season. So 9 films and 10
    // series have a TMDB title: movies - 1 + episodes.
    final tmdb = await TmdbStandIn.start();
    addTearDown(tmdb.close);
    Future<_Json> fetch(String path) async {
      final request = await client.getUrl(
        Uri.parse('${tmdb.api}$path')
            .replace(queryParameters: {'api_key': tmdb.key}),
      );
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      expect(response.statusCode, HttpStatus.ok, reason: path);
      return jsonDecode(body) as _Json;
    }

    final titled = <String>{};
    for (final entry in entries) {
      final isFilm = entry['type'] == 'movie';
      final kind = isFilm ? 'movie' : 'tv';
      final title =
          (isFilm ? entry['movie'] : entry['show'])! as Map<String, Object?>;
      final ids = title['ids']! as Map<String, Object?>;
      int? id;
      if (ids['tmdb'] case final int tmdbId) {
        final details = await fetch('/$kind/$tmdbId');
        expect(details[isFilm ? 'title' : 'name'], title['title']);
        id = tmdbId;
      }
      if (ids['imdb'] case final String imdbId) {
        final found = await fetch('/find/$imdbId');
        final result =
            (found[isFilm ? 'movie_results' : 'tv_results'] as List<dynamic>)
                    .single
                as _Json;
        expect(result[isFilm ? 'title' : 'name'], title['title']);
        expect(id, anyOf(isNull, result['id']));
        id = result['id'] as int;
      }
      if (id == null) continue;
      titled.add('$kind/$id');
      if (!isFilm) {
        final episode = entry['episode']! as Map<String, Object?>;
        final season = await fetch('/tv/$id/season/${episode['season']}');
        expect([
          for (final listed in season['episodes'] as List<dynamic>)
            (listed as _Json)['episode_number'],
        ], contains(episode['number']));
      }
    }
    expect(titled, hasLength(10 - 1 + 10));

    // Other counts: 12 and 12 make 25 entries and 23 titles with an id.
    final more12 = [
      for (final entry in traktStandInEntries(
        now: now,
        movies: 12,
        episodes: 12,
      ))
        entry.toJson(),
    ];
    expect(more12, hasLength(12 + 12 + 1));
    expect({
      for (final entry in more12)
        if (((entry['movie'] ?? entry['show'])! as Map<String, Object?>)['ids']
            case final Map<String, Object?> ids when ids.isNotEmpty)
          ((entry['movie'] ?? entry['show'])! as Map<String, Object?>)['title'],
    }, hasLength(12 - 1 + 12));
    // None of a kind is none of it; fewer than none is refused.
    expect(traktStandInEntries(now: now, movies: 0, episodes: 0), isEmpty);
    expect(traktStandInEntries(now: now, movies: 0, episodes: 1), hasLength(2));
    expect(() => traktStandInEntries(now: now, movies: -1), throwsRangeError);
    expect(() => traktStandInEntries(now: now, episodes: -1), throwsRangeError);
  });

  test("a request's record names no header's value", () async {
    standIn.serve([_film(100), _film(101, hoursAgo: 1)]);
    await send('GET', '/sync/playback');
    await send('DELETE', '/sync/playback/100');
    await send('GET', '/sync/playback', authorization: 'Bearer another-fake');
    standIn.failNext(HttpStatus.internalServerError);
    await send('DELETE', '/sync/playback/101');

    final records = standIn.requests;
    expect(records.length, 4);
    for (final record in records) {
      final text = '$record';
      // Truth values, so that a failure prints neither.
      expect(text.contains(_token), isFalse);
      expect(text.contains(_clientId), isFalse);
      expect(text.contains('Bearer '), isFalse);
    }
    // Yet each record holds the headers by lower-case name, for a test to
    // compare.
    expect(records[0].headers['authorization'] == 'Bearer $_token', isTrue);
    expect(records[0].headers['trakt-api-key'] == _clientId, isTrue);
    expect(records[0].headers['trakt-api-version'], '2');
    expect(records[1].headers['authorization'] == 'Bearer $_token', isTrue);
    expect(records[2].headers['authorization'] == 'Bearer $_token', isFalse);
    expect(records[3].headers['trakt-api-key'] == _clientId, isTrue);
    expect(
      records[0].headers.keys.every((name) => name == name.toLowerCase()),
      isTrue,
    );
    // Its text names its method, its path and its status.
    expect(
      [for (final record in records) '$record'],
      [
        'GET /sync/playback (): 200',
        'DELETE /sync/playback/100 (): 204',
        'GET /sync/playback (): 401',
        'DELETE /sync/playback/101 (): 500',
      ],
    );
    // A test cannot change the log.
    expect(() => standIn.requests.add(records.first), throwsUnsupportedError);
  });

  test('start refuses an empty client id or token', () async {
    await expectLater(TraktStandIn.start(clientId: ''), throwsArgumentError);
    await expectLater(TraktStandIn.start(token: ''), throwsArgumentError);
    await expectLater(
      TraktStandIn.start(clientId: '', token: ''),
      throwsArgumentError,
    );

    // The case's stand-in keeps the ones it was given.
    expect(standIn.clientId == _clientId, isTrue);
    expect(standIn.token == _token, isTrue);
    // By default it asks for made-up ones of its own.
    final plain = await TraktStandIn.start();
    addTearDown(plain.close);
    expect(plain.clientId == 'stand-in-trakt-client', isTrue);
    expect(plain.token == 'stand-in-trakt-token', isTrue);
    expect(
      await listedIds(server: plain, key: plain.clientId, token: plain.token),
      isEmpty,
    );
    // And refuses the case's.
    expect(
      (await send('GET', '/sync/playback', server: plain)).status,
      HttpStatus.forbidden,
    );
  });
}
