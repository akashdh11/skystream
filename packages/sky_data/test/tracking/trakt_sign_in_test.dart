// Trakt beyond its list (plan 6E, task 6E-4a): signing in with a code, renewing
// and forgetting a sign-in, and what is told of a play. What goes out is v2's,
// address by address; what comes back is read by the service's own word, and only
// `invalid_grant` ends a sign-in (Ruling 6E-R2).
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
  'verification_url': 'https://trakt.tv/activate',
  'expires_in': 600,
  'interval': 5,
};

const _film = TrackerTitle.film(imdbId: 'tt0900001', tmdbId: 11);
const _episode = TrackerTitle.series(tmdbId: 22, season: 0, episode: 3);

void main() {
  setUp(holdToLoopback);

  late TrackerRig rig;
  late String id;
  late String secret;
  late TraktClient client;
  setUp(() {
    rig = TrackerRig();
    id = ' $appId\n';
    secret = '$appSecret ';
    client = TraktClient(
      dio: () => rig.dio,
      clientId: () => id,
      clientSecret: () => secret,
      log: rig.log.call,
    );
  });

  /// A code that Trakt gives, with [change]d fields.
  Future<DeviceCode> code([Map<String, Object?> change = const {}]) {
    rig.answer({..._codeAnswer, ...change});
    return client.deviceCode();
  }

  test('what goes out: each call, its headers and its body', () async {
    final shown = await code();
    rig
      ..answer({'access_token': access})
      ..answer({'access_token': access})
      ..answer({})
      ..answer({}, status: 201)
      ..answer({}, status: 201)
      ..answer({}, status: 201);
    await client.codeAnswer(shown, interval: _wait);
    await client.renew(refresh);
    await client.revoke(access);
    await client.scrobble(
      TraktPlay.start,
      _film,
      progress: 0.25,
      token: ' $access\n',
    );
    await client.scrobble(
      TraktPlay.pause,
      _episode,
      progress: 0.5,
      token: access,
    );
    await client.scrobble(
      TraktPlay.stop,
      const TrackerTitle.film(imdbId: 'tt0900001'),
      progress: 7,
      token: access,
    );

    const json = 'content-type: application/json';
    const signed =
        'authorization: Bearer <access>\n'
        '$json\n'
        'trakt-api-key: <app>\n'
        'trakt-api-version: 2';
    const app = '"client_id":"<app>","client_secret":"<app secret>"';
    const version = '"app_version":"1.0","app_date":"2024-05-26"';
    expect(rig.said, [
      'POST https://auth.trakt.tv/oauth/device/code\n$json\n'
          '{"client_id":"<app>"}',
      'POST https://auth.trakt.tv/oauth/device/token\n$json\n'
          '{"code":"<device>",$app}',
      'POST https://auth.trakt.tv/oauth/token\n$json\n'
          '{"refresh_token":"<refresh>",'
          '"redirect_uri":"urn:ietf:wg:oauth:2.0:oob",'
          '"grant_type":"refresh_token",$app}',
      'POST https://auth.trakt.tv/oauth/revoke\n$json\n'
          '{"token":"<access>",$app}',
      'POST https://api.trakt.tv/scrobble/start\n$signed\n'
          '{"progress":25.0,$version,'
          '"movie":{"ids":{"tmdb":11,"imdb":"tt0900001"}}}',
      'POST https://api.trakt.tv/scrobble/pause\n$signed\n'
          '{"progress":50.0,$version,"show":{"ids":{"tmdb":22}},'
          '"episode":{"season":0,"number":3}}',
      'POST https://api.trakt.tv/scrobble/stop\n$signed\n'
          '{"progress":100.0,$version,"movie":{"ids":{"imdb":"tt0900001"}}}',
    ]);
    rig.expectQuiet();
  });

  test('a build without an id or a secret sends nothing, nor does a call '
      'without a token or about a title Trakt has no name for', () async {
    final shown = await code();
    Future<void> scrobble(TrackerTitle title, {String token = access}) =>
        client.scrobble(TraktPlay.stop, title, progress: 1, token: token);

    secret = ' ';
    for (final call in <Future<Object?> Function()>[
      () => client.codeAnswer(shown, interval: _wait),
      () => client.renew(refresh),
      () => client.revoke(access),
    ]) {
      expect(await failureOf(call()), isA<TrackerWrongApp>());
    }
    id = '\t';
    expect(await failureOf(client.deviceCode()), isA<TrackerWrongApp>());
    expect(await failureOf(scrobble(_film)), isA<TrackerWrongApp>());
    id = appId;
    expect(await failureOf(scrobble(_film, token: ' ')), isA<TrackerRefused>());
    for (final title in const [
      TrackerTitle.film(),
      TrackerTitle.film(simklId: '5'),
      TrackerTitle.series(season: 1, episode: 1),
      TrackerTitle.series(tmdbId: 22),
      TrackerTitle.series(tmdbId: 22, season: 1),
    ]) {
      expect(TraktClient.canName(title), isFalse);
      expect(await failureOf(scrobble(title)), isA<TrackerNotFound>());
    }
    expect([_film, _episode].every(TraktClient.canName), isTrue);
    expect(rig.network.calls, hasLength(1), reason: 'the code alone');
    rig.expectQuiet();
  });

  test('a code lives from the moment it came, by this device\'s clock, and says '
      'its page only where the page is Trakt\'s', () async {
    await withClock(Clock.fixed(_now), () async {
      final shown = await code({
        'verification_url_complete': 'https://trakt.tv/activate?code=$userCode',
      });
      expect(shown.userCode == userCode, isTrue);
      expect('${shown.page}', 'https://trakt.tv/activate');
      expect(
        plain(shown.pageWithCode),
        'https://trakt.tv/activate?code=<code>',
      );
      expect(shown.interval, _wait);
      expect(shown.expiresAt, _now.add(const Duration(minutes: 10)));
      expectSaysNothing('a code', shown);

      // Without its times: 5 s, and sixty questions.
      final short = await code({'expires_in': null, 'interval': null});
      expect(short.interval, _wait);
      expect(short.expiresAt, _now.add(const Duration(minutes: 5)));
      expect(
        plain(short.pageWithCode),
        'https://auth.trakt.tv/activate/<code>',
        reason: "Trakt sends none, and its page takes the code so",
      );
      // Times that no clock can add up.
      final odd = await code({'expires_in': 1e300, 'interval': -4});
      expect(odd.interval, _wait);
      expect(odd.expiresAt.isAfter(_now), isTrue);

      for (final page in [
        'http://trakt.tv/activate?c=1',
        'https://trakt.tv.example.test/activate',
        'https://nottrakt.tv/activate',
        'https://trakt.tv@example.test/activate',
        'https://trakt.tv:pass@trakt.tv/activate',
        'not a page',
        '',
        7,
      ]) {
        final shown = await code({'verification_url_complete': page});
        expect(shown.pageWithCode!.host, 'auth.trakt.tv', reason: '$page');
        rig.answer({..._codeAnswer, 'verification_url': page});
        expect(
          await failureOf(client.deviceCode()),
          isA<TrackerUnreadable>(),
          reason: '$page',
        );
      }
      expect(
        '${(await code({'verification_url': 'https://www.trakt.tv/activate'})).page}',
        'https://www.trakt.tv/activate',
      );
      for (final lost in ['device_code', 'user_code']) {
        rig.answer({..._codeAnswer, lost: ' '});
        expect(
          await failureOf(client.deviceCode()),
          isA<TrackerUnreadable>(),
          reason: lost,
        );
      }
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
        return switch (await client.codeAnswer(
          shown,
          interval: const Duration(seconds: 7),
        )) {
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

    // By its status, as Trakt's reference has it.
    expect(await answered(400, {}), 'wait 7');
    expect(await answered(404, {}), 'too old');
    expect(await answered(409, {}), 'too old');
    expect(await answered(410, {}), 'too old');
    expect(await answered(418, {}), 'no');
    expect(await answered(429, {}), 'wait 12');
    expect(
      await answered(
        429,
        {},
        headers: {
          'retry-after': ['60'],
        },
      ),
      'wait 60, then 12',
    );
    expect(
      await answered(
        429,
        {},
        headers: {
          'retry-after': ['2'],
        },
      ),
      'wait 12',
    );
    // By RFC 8628's word, whatever the status.
    for (final status in [400, 401]) {
      expect(
        await answered(status, {'error': 'authorization_pending'}),
        'wait 7',
      );
      expect(await answered(status, {'error': 'slow_down'}), 'wait 12');
      expect(await answered(status, {'error': 'expired_token'}), 'too old');
      expect(await answered(status, {'error': 'invalid_grant'}), 'too old');
      expect(await answered(status, {'error': 'access_denied'}), 'no');
      expect(await answered(status, {'error': 'invalid_client'}), 'wrongApp');
    }
    expect(await answered(403, {}), 'wrongApp');
    expect(await answered(503, {}), 'offline');
    expect(await answered(200, {'access_token': access}), 'yes');
    expect(await answered(200, {'access_token': ''}), 'unreadable');
    expect(await answered(200, ['x']), 'unreadable');
  });

  test('tokens are read as they came, and live from that moment: a clock at '
      'Trakt that is a week off changes nothing', () async {
    Future<TrackerTokens> renewed(Map<String, Object?> body) {
      rig.answer({'access_token': access, ...body});
      return withClock(Clock.fixed(_now), () => client.renew(refresh));
    }

    final whole = await renewed({
      'refresh_token': refresh,
      'expires_in': 604800,
      'created_at': _now.millisecondsSinceEpoch ~/ 1000 - 604800,
    });
    expect(whole.access == access && whole.refresh == refresh, isTrue);
    expect(whole.expiresAt, _now.add(const Duration(days: 7)));
    expectSaysNothing('a pair', whole);

    final bare = await renewed({});
    expect(bare.refresh, isNull);
    expect(bare.expiresAt, isNull);
    for (final odd in [0, -3, 'soon', double.maxFinite]) {
      final pair = await renewed({'expires_in': odd});
      expect(pair.expiresAt?.isAfter(_now) ?? true, isTrue, reason: '$odd');
    }
  });

  test('only "invalid_grant" ends a sign-in, and a wrong app is said to be '
      'one', () async {
    for (final (status, body, kind) in <(int, Object, Type)>[
      (400, {'error': 'invalid_grant'}, TrackerEnded),
      (401, {'error': 'invalid_grant'}, TrackerEnded),
      (400, {'error': 'invalid_client'}, TrackerWrongApp),
      (401, {'error': 'invalid_client'}, TrackerWrongApp),
      (400, {'error': 'unauthorized_client'}, TrackerWrongApp),
      (401, {}, TrackerWrongApp),
      (403, {}, TrackerWrongApp),
      (400, {}, TrackerUnreadable),
      (400, {'error': 'invalid_request'}, TrackerUnreadable),
      (404, {}, TrackerNotFound),
      (429, {}, TrackerRateLimited),
      (503, {}, TrackerOffline),
      (200, {}, TrackerUnreadable),
    ]) {
      rig.answer(body, status: status);
      final failure = await failureOf(client.renew(refresh));
      expect(failure.runtimeType, kind, reason: '$status $body');
      expectSaysNothing('a failure', failure);
    }
    rig.answerText('<html>Sign in</html>', status: 401, type: 'text/html');
    expect(await failureOf(client.renew(refresh)), isA<TrackerBlocked>());
    expect(rig.network.calls, hasLength(14), reason: 'one try each');
    for (final line in rig.log.lines) {
      expectSaysNothing('a log line', line);
    }
  });

  test("an account's id is the one that Trakt tells people apart by, and an "
      'answer without it is unreadable', () async {
    Future<String> idIn(Object body) {
      rig.answer(body);
      return client.accountId(token: ' $access\n');
    }

    Map<String, Object?> settings(Object? uuid) => {
      'user': {
        'username': 'a name',
        'ids': {'trakt': 4, 'slug': 'a name', 'uuid': uuid},
      },
      'account': {'timezone': 'UTC'},
    };

    expect(await idIn(settings(' theirs ')), 'theirs');
    final odd = [
      settings(null),
      settings(' '),
      settings(4),
      {
        'user': {'username': 'a name'},
      },
      {'user': 'a name'},
      <Object>[],
    ];
    for (final body in odd) {
      expect(await failureOf(idIn(body)), isA<TrackerUnreadable>());
    }
    expect(rig.said.toSet(), {
      'GET https://api.trakt.tv/users/settings\n'
          'authorization: Bearer <access>\n'
          'content-type: application/json\n'
          'trakt-api-key: <app>\n'
          'trakt-api-version: 2',
    });
    rig.expectQuiet(
      lines: List.filled(odd.length, 'trakt: account failed (unreadable)'),
    );
  });

  test('a stop that Trakt has counted already is known there; what it does not '
      'know is not found; none is sent twice', () async {
    for (final (status, kind) in [
      (409, TrackerAlreadyThere),
      (404, TrackerNotFound),
      (401, TrackerRefused),
      (422, TrackerUnreadable),
      (503, TrackerOffline),
    ]) {
      rig.answer({}, status: status);
      final failure = await failureOf(
        client.scrobble(TraktPlay.stop, _film, progress: 1, token: access),
      );
      expect(failure.runtimeType, kind, reason: '$status');
    }
    expect(rig.network.calls, hasLength(5));
    rig.expectQuiet(
      lines: [
        for (final kind in [
          'alreadyThere',
          'notFound',
          'refused',
          'unreadable',
          'offline',
        ])
          'trakt: stop failed ($kind)',
      ],
    );
  });
}
