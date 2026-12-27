// Simkl's client (plan 6E, task 6E-4a): signing in with a code as the new app,
// a title put on a list and marked as watched, in the name of the app that made
// the session, and the lookup of a title's ids, which goes out in the old app's
// name for as long as Simkl takes it. What goes out is v2's, address by address;
// an answer is read by Simkl's own words.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

import '../metadata/support/metadata_rig.dart' show failureOf, holdToLoopback;
import 'support/tracker_rig.dart';

const _wait = Duration(seconds: 5);
final _now = DateTime.utc(2026, 12, 22, 20);

const _codeAnswer = <String, Object?>{
  'device_code': deviceWord,
  'user_code': userCode,
  'verification_uri': 'https://simkl.com/pin',
  'verification_uri_complete': 'https://simkl.com/pin?user_code=$userCode',
  'expires_in': 900,
  'interval': 5,
};

const _film = TrackerTitle.film(imdbId: 'tt0900001', tmdbId: 11);
const _series = TrackerTitle.series(tmdbId: 22);
const _episode = TrackerTitle.series(tmdbId: 22, season: 2, episode: 3);
const _mine = SimklAccess(access);

/// What every call's address ends with, in the new app's name.
const _named = '?client_id=<app>&app-name=skystream&app-version=3.0.0';
const _namedOld = '?client_id=<old app>&app-name=skystream&app-version=3.0.0';
const _agent = 'user-agent: SkyStream/3.0.0';

void main() {
  setUp(holdToLoopback);

  late TrackerRig rig;
  late String id;
  late String oldId;
  late Future<String> Function() version;
  late SimklClient client;

  /// A client that has asked nothing yet, and its network.
  (TrackerRig, SimklClient) fresh() {
    final rig = TrackerRig();
    return (
      rig,
      SimklClient(
        dio: () => rig.dio,
        clientId: () => id,
        oldClientId: () => oldId,
        appVersion: () => version(),
        log: rig.log.call,
      ),
    );
  }

  setUp(() {
    id = ' $appId\n';
    oldId = oldAppId;
    version = () async => '3.0.0';
    (rig, client) = fresh();
  });

  Future<DeviceCode> code([Map<String, Object?> change = const {}]) {
    rig.answer({..._codeAnswer, ...change});
    return client.deviceCode();
  }

  group('Signing in', () {
    test('what goes out, in the new app\'s name alone', () async {
      final shown = await code();
      rig
        ..answer({'access_token': access})
        ..answer({'access_token': access})
        ..answer({});
      await client.codeAnswer(shown, interval: _wait);
      await client.renew(refresh);
      await client.revoke(access);
      const form = 'content-type: application/x-www-form-urlencoded\n$_agent';
      expect(rig.said, [
        'POST https://api.simkl.com/oauth2/device$_named\n$form\n'
            '{"scope":"media:read media:write","client_id":"<app>"}',
        'POST https://api.simkl.com/oauth2/token$_named\n$form\n'
            '{"grant_type":"urn:ietf:params:oauth:grant-type:device_code",'
            '"device_code":"<device>","client_id":"<app>"}',
        'POST https://api.simkl.com/oauth2/token$_named\n$form\n'
            '{"grant_type":"refresh_token","refresh_token":"<refresh>",'
            '"client_id":"<app>"}',
        'POST https://api.simkl.com/oauth2/revoke$_named\n$form\n'
            '{"token":"<access>","client_id":"<app>"}',
      ]);
      rig.expectQuiet();

      // Without it there is no signing in, whatever became of the old one.
      id = ' ';
      for (final call in <Future<Object?> Function()>[
        client.deviceCode,
        () => client.codeAnswer(shown, interval: _wait),
        () => client.renew(refresh),
        () => client.revoke(access),
      ]) {
        expect(await failureOf(call()), isA<TrackerWrongApp>());
      }
      expect(rig.network.calls, hasLength(4));
    });

    test('a code with its page, the page with the code in it, and how long it '
        'lives', () async {
      await withClock(Clock.fixed(_now), () async {
        final shown = await code();
        expect('${shown.page}', 'https://simkl.com/pin');
        expect(
          plain(shown.pageWithCode),
          'https://simkl.com/pin?user_code=<code>',
        );
        expect(shown.expiresAt, _now.add(const Duration(minutes: 15)));
        expectSaysNothing('a code', shown);
        final bare = await code({
          'verification_uri_complete': null,
          'expires_in': null,
        });
        expect(bare.pageWithCode, isNull);
        expect(bare.expiresAt, _now.add(const Duration(minutes: 15)));
        final elsewhere = await code({
          'verification_uri_complete': 'https://simkl.example.test/pin',
        });
        expect(elsewhere.pageWithCode, isNull);
        rig.answer({..._codeAnswer, 'verification_uri': null});
        expect(await failureOf(client.deviceCode()), isA<TrackerUnreadable>());
      });
    });

    test('each answer to "has it been allowed?"', () async {
      final shown = await code();
      Future<String> answered(
        int status,
        Object body, {
        Map<String, List<String>> headers = const {},
      }) async {
        rig.answer(body, status: status, headers: headers);
        try {
          final answer = await client.codeAnswer(shown, interval: _wait);
          if (answer is DeviceCodeReadOnly) {
            // Of no use to the app, so it doesn't stay in their list of apps.
            rig.answer({});
            await pumpEventQueue();
            expect(rig.network.calls.last.uri.path, '/oauth2/revoke');
          }
          return switch (answer) {
            DeviceCodeWaiting(:final interval, once: null) =>
              'wait ${interval.inSeconds}',
            DeviceCodeWaiting(:final interval, :final once?) =>
              'wait ${once.inSeconds}, then ${interval.inSeconds}',
            DeviceCodeGranted() => 'yes',
            DeviceCodeReadOnly() => 'read only',
            DeviceCodeDeclined() => 'no',
            DeviceCodeExpired() => 'too old',
          };
        } on TrackerFailure catch (failure) {
          return failure.kind;
        }
      }

      Object error(String word) => {'error': word};
      expect(await answered(400, error('authorization_pending')), 'wait 5');
      expect(await answered(400, error('slow_down')), 'wait 10');
      expect(await answered(400, error('expired_token')), 'too old');
      expect(await answered(400, error('invalid_grant')), 'too old');
      expect(await answered(400, error('access_denied')), 'no');
      expect(await answered(401, error('invalid_client')), 'wrongApp');
      expect(await answered(412, error('client_id_failed')), 'wrongApp');
      // Nothing is guessed of an answer that names no reason.
      expect(await answered(400, error('invalid_request')), 'unreadable');
      expect(await answered(400, {}), 'unreadable');
      // Too fast is a longer wait, and a day's limit is none.
      expect(await answered(429, error('rate_limit')), 'wait 10');
      expect(
        await answered(
          429,
          error('rate_limit'),
          headers: {
            'retry-after': ['40'],
          },
        ),
        'wait 40, then 10',
      );
      for (final limit in ['user_limit_exceeded', 'app_limit_exceeded']) {
        expect(await answered(429, error(limit)), 'rateLimited');
      }
      expect(await answered(503, {}), 'offline');

      const tokens = {'access_token': access, 'refresh_token': refresh};
      expect(await answered(200, tokens), 'yes');
      expect(
        await answered(200, {...tokens, 'scope': 'media:read media:write'}),
        'yes',
      );
      expect(
        await answered(200, {...tokens, 'scope': 'media:read'}),
        'read only',
      );
      expect(
        await answered(200, {...tokens, 'scope': 'media:read media:writes'}),
        'read only',
      );
      expect(await answered(200, {'scope': 'media:read'}), 'unreadable');
    });

    test('only "invalid_grant" ends one', () async {
      for (final (status, body, kind) in <(int, Object, Type)>[
        (400, {'error': 'invalid_grant'}, TrackerEnded),
        (401, {'error': 'invalid_client'}, TrackerWrongApp),
        (400, {'error': 'invalid_client'}, TrackerWrongApp),
        (401, {}, TrackerWrongApp),
        (412, {}, TrackerWrongApp),
        (400, {'error': 'invalid_scope'}, TrackerUnreadable),
        (400, {'error': 'RATE_LIMIT'}, TrackerRateLimited),
        (429, {'error': 'user_limit_exceeded'}, TrackerRateLimited),
        (503, {}, TrackerOffline),
      ]) {
        rig.answer(body, status: status);
        final failure = await failureOf(client.renew(refresh));
        expect(failure.runtimeType, kind, reason: '$status $body');
      }
      expect(rig.network.calls, hasLength(9), reason: 'one try each');
    });
  });

  group('A title', () {
    const json = 'content-type: application/json';

    test('what goes out, in the name of the app that made the session, by one '
        'id where Simkl\'s own is known', () async {
      for (var n = 0; n < 7; n++) {
        rig.answer({
          'added': {'movies': 1},
          'not_found': {'movies': <Object>[], 'shows': <Object>[]},
        }, status: 201);
      }
      // Simkl would take a film that somebody has begun for one they have seen.
      expect(
        await failureOf(client.startWatching(_film, access: _mine)),
        isA<TrackerNotFound>(),
      );
      await client.startWatching(_series, access: _mine);
      await client.markWatched(_film, access: _mine);
      await client.markWatched(_episode, access: _mine);
      await client.markWatched(
        const TrackerTitle.series(tmdbId: 22, season: 0, episode: 3),
        access: _mine,
      );
      await client.markWatched(
        const TrackerTitle.film(imdbId: 'tt0900001', simklId: '77'),
        access: const SimklAccess(' $access\n', old: true),
      );
      version = () async => throw StateError('no version');
      await client.markWatched(_film, access: _mine);

      const signed =
          'authorization: Bearer <access>\n$json\nsimkl-api-key: <app>\n'
          '$_agent';
      const list = 'POST https://api.simkl.com/sync/add-to-list$_named';
      const history = 'POST https://api.simkl.com/sync/history';
      const film = '"ids":{"tmdb":11,"imdb":"tt0900001"}';
      expect(rig.said, [
        '$list\n$signed\n'
            '{"shows":[{"to":"watching","ids":{"tmdb":22}}]}',
        '$history$_named\n$signed\n{"movies":[{$film}]}',
        '$history$_named\n$signed\n'
            '{"shows":[{"seasons":[{"number":2,"episodes":[{"number":3}]}],'
            '"ids":{"tmdb":22}}]}',
        // A special.
        '$history$_named\n$signed\n'
            '{"shows":[{"seasons":[{"number":0,"episodes":[{"number":3}]}],'
            '"ids":{"tmdb":22}}]}',
        '$history$_namedOld\n'
            'authorization: Bearer <access>\n$json\n'
            'simkl-api-key: <old app>\n$_agent\n'
            '{"movies":[{"ids":{"simkl":"77"}}]}',
        '$history?client_id=<app>&app-name=skystream&app-version=unknown\n'
            'authorization: Bearer <access>\n$json\nsimkl-api-key: <app>\n'
            'user-agent: SkyStream/unknown\n{"movies":[{$film}]}',
      ]);
      rig.expectQuiet();
      expectSaysNothing('what signs a call', _mine);
    });

    test(
      'whose the numbers of an episode are, where they are not its own',
      () async {
        rig
          ..answer({'added': <String, Object?>{}}, status: 201)
          ..answer({'added': <String, Object?>{}}, status: 201)
          ..answer({'added': <String, Object?>{}}, status: 201);
        await client.markWatched(
          _episode,
          numbers: SimklNumbers.tvdb,
          access: _mine,
        );
        await client.markWatched(
          _episode,
          numbers: SimklNumbers.tmdb,
          access: _mine,
        );
        // A film has none.
        await client.markWatched(
          _film,
          numbers: SimklNumbers.tmdb,
          access: _mine,
        );
        const episode =
            '"seasons":[{"number":2,"episodes":[{"number":3}]}],'
            '"ids":{"tmdb":22}}]}';
        expect(rig.said, [
          endsWith('{"shows":[{"use_tvdb_anime_seasons":true,$episode'),
          endsWith('{"shows":[{"use_tmdb_seasons":true,$episode'),
          endsWith('{"movies":[{"ids":{"tmdb":11,"imdb":"tt0900001"}}]}'),
        ]);
      },
    );

    test('nothing is sent without an id, a token or an app', () async {
      Future<Object> failed(TrackerTitle title, {SimklAccess access = _mine}) =>
          failureOf(client.markWatched(title, access: access));

      expect(await failed(const TrackerTitle.film()), isA<TrackerNotFound>());
      expect(await failed(_series), isA<TrackerNotFound>());
      expect(
        await failed(_film, access: const SimklAccess(' ')),
        isA<TrackerRefused>(),
      );
      oldId = '';
      expect(
        await failed(_film, access: const SimklAccess(access, old: true)),
        isA<TrackerWrongApp>(),
      );
      expect(SimklClient.canName(const TrackerTitle.film()), isFalse);
      expect([_film, _series, _episode].every(SimklClient.canName), isTrue);
      expect(rig.network.calls, isEmpty);
      rig.expectQuiet();
    });

    test('a yes that names it as unknown is a no', () async {
      Future<void> mark() => client.markWatched(_episode, access: _mine);
      const title = {
        'ids': {'tmdb': 22},
      };
      for (final missed in [
        {
          'shows': [title],
        },
        {
          'movies': <Object>[],
          'episodes': [title],
        },
        {
          'movies': [title],
        },
      ]) {
        rig.answer({'not_found': missed}, status: 201);
        expect(
          await failureOf(mark()),
          isA<TrackerNotFound>(),
          reason: '${missed.keys}',
        );
      }
      // An answer that says nothing of it is a yes.
      for (final body in <Object>[
        {'not_found': <String, Object>{}},
        {'not_found': <Object>[]},
        {'not_found': null},
        <Object>[],
      ]) {
        rig.answer(body, status: 201);
        await mark();
      }
      rig.answerText('', status: 201);
      await mark();
    });

    test(
      'a write is sent once, and its no is read by Simkl\'s words',
      () async {
        for (final (status, body, kind) in <(int, Object, Type)>[
          (400, {'error': 'RATE_LIMIT'}, TrackerRateLimited),
          (400, {'error': 'rate_limit'}, TrackerRateLimited),
          (400, {'error': 'empty_field'}, TrackerUnreadable),
          (401, {'error': 'user_token_failed'}, TrackerRefused),
          (409, {'error': 'conflict'}, TrackerAlreadyThere),
          (412, {'error': 'client_id_failed'}, TrackerWrongApp),
          (429, {'error': 'app_limit_exceeded'}, TrackerRateLimited),
          (503, {}, TrackerOffline),
        ]) {
          rig.answer(body, status: status);
          final failure = await failureOf(
            client.startWatching(_series, access: _mine),
          );
          expect(failure.runtimeType, kind, reason: '$status $body');
        }
        expect(rig.network.calls, hasLength(8));
        rig.expectQuiet(
          lines: [
            for (final kind in [
              'rateLimited',
              'rateLimited',
              'unreadable',
              'refused',
              'alreadyThere',
              'wrongApp',
              'rateLimited',
              'offline',
            ])
              'simkl: watching failed ($kind)',
          ],
        );
      },
    );
  });

  group("An account's id", () {
    test('is its number, asked for in the name of the app that made the '
        'session', () async {
      rig
        ..answer({
          'user': {'name': 'a name'},
          'account': {'id': 4, 'timezone': 'UTC'},
        })
        ..answer({
          'account': {'id': 5},
        });
      expect(await client.accountId(access: _mine), '4');
      expect(
        await client.accountId(access: const SimklAccess(access, old: true)),
        '5',
      );
      expect(rig.said, [
        'GET https://api.simkl.com/users/settings$_named\n'
            'authorization: Bearer <access>\n'
            'simkl-api-key: <app>\n$_agent',
        'GET https://api.simkl.com/users/settings$_namedOld\n'
            'authorization: Bearer <access>\n'
            'simkl-api-key: <old app>\n$_agent',
      ]);
      rig.expectQuiet();
    });

    test('is not guessed: an answer without that number is unreadable, and '
        'nothing is asked without a token or an app', () async {
      final odd = [
        {
          'account': {'id': '4'},
        },
        {
          'account': {'id': 0},
        },
        {
          'user': {'name': 'a name'},
        },
        {'account': 4},
        <Object>[],
      ];
      for (final body in odd) {
        rig.answer(body);
        expect(
          await failureOf(client.accountId(access: _mine)),
          isA<TrackerUnreadable>(),
        );
      }
      expect(
        await failureOf(client.accountId(access: const SimklAccess(' '))),
        isA<TrackerRefused>(),
      );
      id = '';
      expect(
        await failureOf(client.accountId(access: _mine)),
        isA<TrackerWrongApp>(),
      );
      expect(rig.network.calls, hasLength(odd.length));
      rig.expectQuiet(
        lines: List.filled(odd.length, 'simkl: account failed (unreadable)'),
      );
    });
  });

  group('The lookup', () {
    void finds(List<Object?> found) => rig.answer(found);
    Map<String, Object?> found(
      String type, {
      Object? simkl = 77,
      String? anime,
    }) => {
      'type': type,
      'anime_type': ?anime,
      'title': 'Stand-in',
      'ids': {'simkl': ?simkl, 'slug': 'stand-in'},
    };
    const ids = {
      'simkl': 77,
      'mal': '501',
      'anilist': 502,
      'tmdb': '22',
      'imdb': 'tt0900001',
      'slug': 'stand-in',
    };
    const all = SimklIds(simkl: '77', mal: '501', anilist: '502');

    test('asks in the old app\'s name with nobody\'s token, by the IMDb id, or '
        'by the TMDB id with the kind, and reads each id', () async {
      finds([found('movie')]);
      rig.answer({'ids': ids});
      expect(await client.lookUp(_film), all);
      finds([found('anime')]);
      rig.answer({'ids': ids});
      expect(await client.lookUp(_series), all);
      expect(rig.said, [
        'GET https://api.simkl.com/search/id$_namedOld&imdb=tt0900001\n$_agent',
        'GET https://api.simkl.com/movies/77$_namedOld\n$_agent',
        'GET https://api.simkl.com/search/id$_namedOld&tmdb=22&type=tv\n'
            '$_agent',
        'GET https://api.simkl.com/anime/77$_namedOld\n$_agent',
      ]);
      expect('$all', 'SimklIds(simkl, mal, anilist)');
      rig.expectQuiet();
    });

    test('takes only a title of its own kind, in both directions: the first '
        'series, and a film only when it is the one', () async {
      // Where the page of what it takes is asked for, or null for none.
      Future<String?> shelf(TrackerTitle title, List<Object?> list) async {
        final (rig, client) = fresh();
        rig
          ..answer(list)
          ..answer({'ids': ids});
        final answer = await client.lookUp(title);
        expect(rig.network.calls, hasLength(answer == null ? 1 : 2));
        return answer == null ? null : rig.network.calls.last.uri.path;
      }

      expect(await shelf(_film, [found('tv')]), isNull);
      expect(await shelf(_film, [found('anime', anime: 'tv')]), isNull);
      expect(await shelf(_film, [found('anime', anime: 'movie')]), '/anime/77');
      expect(await shelf(_series, [found('movie')]), isNull);
      expect(await shelf(_series, [found('anime', anime: 'movie')]), isNull);
      expect(await shelf(_series, [found('anime', anime: 'ova')]), '/anime/77');
      expect(
        await shelf(_series, [
          found('movie'),
          7,
          found('tv', simkl: null),
          found('tv', simkl: '../sync'),
          found('tv', simkl: '88'),
          found('tv'),
        ]),
        '/tv/88',
      );
      expect(await shelf(_film, [found('unheard-of')]), '/movies/77');
      // One film, twice or beside a series; then two, and nothing says which.
      expect(
        await shelf(_film, [
          found('tv', simkl: 88),
          found('anime', anime: 'movie'),
          found('anime', anime: 'movie'),
        ]),
        '/anime/77',
      );
      expect(
        await shelf(_film, [
          found('anime', anime: 'movie'),
          found('anime', anime: 'movie', simkl: 88),
        ]),
        isNull,
      );
      expect(await shelf(_film, const []), isNull);
    });

    test('tells "nobody knows it" from no answer, also when the page alone '
        'does not come', () async {
      rig.answer({'error': 'not_found'});
      expect(await client.lookUp(_film), isNull);
      rig.answer({'message': 'a made-up one'});
      expect(await failureOf(client.lookUp(_film)), isA<TrackerUnreadable>());
      finds([found('movie')]);
      rig.answer({}, status: 404);
      expect(await failureOf(client.lookUp(_film)), isA<TrackerNotFound>());
      finds([found('movie')]);
      rig.answer({'ids': null});
      expect(await client.lookUp(_film), const SimklIds(simkl: '77'));
      expect(
        await failureOf(client.lookUp(const TrackerTitle.film(simklId: '7'))),
        isA<TrackerNotFound>(),
      );
      rig.expectQuiet(
        lines: [
          'simkl: lookup failed (unreadable)',
          'simkl: details failed (notFound)',
        ],
      );
    });

    test('once the old app is refused, it goes out in the session\'s name, and '
        'the old one is not asked again', () async {
      final (rig, client) = fresh();
      rig.answer({}, status: 401);
      expect(await failureOf(client.lookUp(_film)), isA<TrackerRefused>());
      rig
        ..answer([found('movie')])
        ..answer({'ids': ids});
      expect(await client.lookUp(_film, access: _mine), all);
      const signed =
          'authorization: Bearer <access>\nsimkl-api-key: <app>\n$_agent';
      expect(rig.said, [
        'GET https://api.simkl.com/search/id$_namedOld&imdb=tt0900001\n'
            '$_agent',
        'GET https://api.simkl.com/search/id$_named&imdb=tt0900001\n$signed',
        'GET https://api.simkl.com/movies/77$_named\n$signed',
      ]);
      // Nobody can ask without a session, and one of the old app's is over.
      for (final access in const [
        null,
        SimklAccess(access, old: true),
        SimklAccess(''),
      ]) {
        expect(
          await failureOf(client.lookUp(_film, access: access)),
          isA<TrackerRefused>(),
        );
      }
      expect(rig.network.calls, hasLength(3));
    });

    // Simkl says 412 of a right id too, while it has been asked too much.
    test('while the old app is blocked a session may ask, and the next one '
        'without a session asks in the old name again', () async {
      final (rig, client) = fresh();
      rig.answer({}, status: 412);
      expect(await failureOf(client.lookUp(_film)), isA<TrackerWrongApp>());
      for (final access in [_mine, null]) {
        rig
          ..answer([found('movie')])
          ..answer({'ids': ids});
        expect(await client.lookUp(_film, access: access), all);
      }
      expect(
        [for (final said in rig.said) said.contains('<old app>')],
        [true, false, false, true, true],
      );
    });

    test('a build without the old app needs a session, and an outage does not '
        'end the old one', () async {
      oldId = '';
      expect(await failureOf(client.lookUp(_film)), isA<TrackerRefused>());
      expect(rig.said, isEmpty);
      rig
        ..answer([found('movie')])
        ..answer({'ids': ids});
      expect(await client.lookUp(_film, access: _mine), all);
      expect(rig.said.every((said) => !said.contains('<old app>')), isTrue);

      oldId = oldAppId;
      rig.answer({}, status: 400);
      expect(await failureOf(client.lookUp(_film)), isA<TrackerUnreadable>());
      finds([]);
      expect(await client.lookUp(_film), isNull);
      expect(rig.said.last, contains('<old app>'));
    });
  });
}
