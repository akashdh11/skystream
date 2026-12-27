// MyAnimeList's client (plan 6E, task 6E-4b): signing in on its page with a word
// that only the app knows (PKCE), the renewal, and one entry of the account's
// list, read and written. What goes out is v2's, address by address; an answer
// is read by MyAnimeList's own words. What is written to an entry is
// `anime_list_entry_test.dart`'s.
import 'dart:math' show Random;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

import '../metadata/support/metadata_rig.dart' show failureOf, holdToLoopback;
import 'support/tracker_rig.dart';

final _now = DateTime.utc(2026, 12, 22, 20);
final _redirect = Uri.parse('http://localhost');

void main() {
  setUp(holdToLoopback);

  late TrackerRig rig;
  late String id;
  late String secret;
  late MalClient client;

  setUp(() {
    id = ' $appId\n';
    secret = '';
    rig = TrackerRig();
    client = MalClient(
      dio: () => rig.dio,
      clientId: () => id,
      clientSecret: () => secret,
      log: rig.log.call,
    );
  });

  group('Signing in', () {
    /// A sign-in and what its page's address says.
    (MalSignIn, Map<String, String>) opened() {
      final signIn = client.signIn(redirect: _redirect, random: Random(7));
      return (signIn, signIn.page.queryParameters);
    }

    Uri answerOf(Map<String, String> said) =>
        _redirect.replace(queryParameters: said);

    test('the page names the app, where it answers, and a new word each '
        'time', () {
      final (signIn, asked) = opened();
      expect(
        '${signIn.page}',
        startsWith('https://myanimelist.net/v1/oauth2/authorize?'),
      );
      expect(plain(asked['client_id']), '<app>');
      expect(asked['response_type'], 'code');
      expect(asked['redirect_uri'], 'http://localhost');
      expect(asked['code_challenge_method'], 'plain');
      // RFC 7636, 4.1: 43 to 128 letters that need no escape.
      expect(
        RegExp(r'^[A-Za-z0-9_-]{43,128}$').hasMatch(asked['code_challenge']!),
        isTrue,
      );
      expect(asked['state']!.length, greaterThanOrEqualTo(32));

      final words = {
        for (var n = 0; n < 5; n++)
          for (final name in ['code_challenge', 'state'])
            client.signIn(redirect: _redirect).page.queryParameters[name],
      };
      expect(words, hasLength(10), reason: 'none is used twice');

      final said = '$signIn';
      expect(said.contains(asked['code_challenge']!), isFalse);
      expect(said.contains(asked['state']!), isFalse);
      expectSaysNothing('a sign-in', signIn);
      expect(rig.network.calls, isEmpty);

      id = ' ';
      expect(
        () => client.signIn(redirect: _redirect),
        throwsA(isA<TrackerWrongApp>()),
      );
    });

    test('its answer is changed for a session, with the word the page was '
        'opened with', () async {
      await withClock(Clock.fixed(_now), () async {
        final (signIn, asked) = opened();
        final answer = answerOf({'code': deviceWord, 'state': asked['state']!});
        for (var n = 0; n < 2; n++) {
          rig.answer({
            'token_type': 'Bearer',
            'expires_in': 3600,
            'access_token': access,
            'refresh_token': refresh,
          });
        }
        final session = (await client.finish(signIn, answer))!;
        expect(plain(session.access), '<access>');
        expect(plain(session.refresh), '<refresh>');
        expect(session.expiresAt, _now.add(const Duration(hours: 1)));

        secret = ' $appSecret\n';
        await client.finish(signIn, answer);
        String said(String rest) =>
            'POST https://myanimelist.net/v1/oauth2/token\n'
            'content-type: application/x-www-form-urlencoded\n'
            '{"grant_type":"authorization_code","code":"<device>",'
            '"code_verifier":"<word>","redirect_uri":"http://localhost",'
            '"client_id":"<app>"$rest}';
        expect(
          [
            for (final call in rig.said)
              call.replaceAll(asked['code_challenge']!, '<word>'),
          ],
          [said(''), said(',"client_secret":"<app secret>"')],
        );
        rig.expectQuiet();
      });
    });

    test('a no on the page is no session, and an answer to another sign-in is '
        'refused', () async {
      final (signIn, asked) = opened();
      final state = asked['state']!;
      expect(
        await client.finish(
          signIn,
          answerOf({'error': 'access_denied', 'state': state}),
        ),
        isNull,
      );
      for (final said in [
        {'code': deviceWord},
        {'code': deviceWord, 'state': 'another'},
        {'state': state},
        {'code': '', 'state': state},
        {'error': 'server_error', 'state': state},
      ]) {
        expect(
          await failureOf(client.finish(signIn, answerOf(said))),
          isA<TrackerUnreadable>(),
          reason: '${said.keys}',
        );
      }
      expect(
        await failureOf(
          client.finish(signIn, Uri.parse('http://localhost/?code=%FF')),
        ),
        isA<TrackerUnreadable>(),
        reason: 'an address nobody can read',
      );
      expect(rig.network.calls, isEmpty);
    });

    test('a renewal, and what its no says: of the session, or of the '
        'app', () async {
      rig.answer({'access_token': access, 'expires_in': 3600});
      final session = await client.renew(refresh);
      expect(session.refresh, isNull, reason: 'the one that was used stays');
      expect(rig.said, [
        'POST https://myanimelist.net/v1/oauth2/token\n'
            'content-type: application/x-www-form-urlencoded\n'
            '{"grant_type":"refresh_token","refresh_token":"<refresh>",'
            '"client_id":"<app>"}',
      ]);

      final (signIn, asked) = opened();
      final answer = answerOf({'code': deviceWord, 'state': asked['state']!});
      for (final (status, body, renewed, signedIn)
          in <(int, Object, Type, Type)>[
            // Both words of the server that MyAnimeList's answers look like.
            (
              401,
              {'error': 'invalid_request', 'hint': 'Token has been revoked'},
              TrackerEnded,
              TrackerRefused,
            ),
            (400, {'error': 'invalid_grant'}, TrackerEnded, TrackerRefused),
            (
              401,
              {'error': 'invalid_client'},
              TrackerWrongApp,
              TrackerWrongApp,
            ),
            (
              400,
              {'error': 'invalid_client'},
              TrackerWrongApp,
              TrackerWrongApp,
            ),
            (
              400,
              {'error': 'invalid_request'},
              TrackerUnreadable,
              TrackerUnreadable,
            ),
            // No word of what was handed in: nobody is signed out for that.
            (401, {}, TrackerWrongApp, TrackerWrongApp),
            (
              401,
              {'error': 'temporarily_unavailable'},
              TrackerWrongApp,
              TrackerWrongApp,
            ),
            (403, {'error': 'forbidden'}, TrackerBlocked, TrackerBlocked),
            (429, {}, TrackerRateLimited, TrackerRateLimited),
            (503, {}, TrackerOffline, TrackerOffline),
          ]) {
        rig
          ..answer(body, status: status)
          ..answer(body, status: status);
        expect(
          (await failureOf(client.renew(refresh))).runtimeType,
          renewed,
          reason: 'renewal, $status $body',
        );
        expect(
          (await failureOf(client.finish(signIn, answer))).runtimeType,
          signedIn,
          reason: 'sign-in, $status $body',
        );
      }
      expect(rig.network.calls, hasLength(21), reason: 'one try each');

      id = '';
      expect(await failureOf(client.renew(refresh)), isA<TrackerWrongApp>());
      expect(rig.network.calls, hasLength(21));
    });
  });

  test("an account's id is its number, and an answer without that is "
      'unreadable', () async {
    rig.answer({'id': 4, 'name': 'a name'});
    expect(await client.accountId(token: ' $access\n'), '4');
    final odd = [
      {'id': '4', 'name': 'a name'},
      {'id': 0},
      {'name': 'a name'},
      <Object>[],
    ];
    for (final body in odd) {
      rig.answer(body);
      expect(
        await failureOf(client.accountId(token: access)),
        isA<TrackerUnreadable>(),
      );
    }
    expect(
      await failureOf(client.accountId(token: ' ')),
      isA<TrackerRefused>(),
    );
    expect(
      rig.said,
      List.filled(
        odd.length + 1,
        'GET https://api.myanimelist.net/v2/users/@me\n'
        'authorization: Bearer <access>',
      ),
    );
    rig.expectQuiet(
      lines: List.filled(odd.length, 'mal: account failed (unreadable)'),
    );
  });

  group("An entry of the account's list", () {
    test('what goes out', () async {
      rig
        ..answer({'id': 1, 'num_episodes': 25})
        ..answer({'status': 'watching'})
        ..answer({'status': 'watching'})
        ..answer({'status': 'completed'});
      await client.entry(1, token: ' $access\n');
      await client.write(1, (
        state: ListState.watching,
        watched: 4,
      ), token: access);
      await client.write(1, (state: null, watched: 5), token: access);
      await client.write(1, (
        state: ListState.finished,
        watched: null,
      ), token: access);
      const signed = 'authorization: Bearer <access>';
      const write =
          'PATCH https://api.myanimelist.net/v2/anime/1/my_list_status\n'
          '$signed\ncontent-type: application/x-www-form-urlencoded\n';
      expect(rig.said, [
        'GET https://api.myanimelist.net/v2/anime/1'
            '?fields=num_episodes,my_list_status\n$signed',
        '$write{"status":"watching","num_watched_episodes":4}',
        '$write{"num_watched_episodes":5}',
        '$write{"status":"completed"}',
      ]);
      rig.expectQuiet();
    });

    test('is read as it stands', () async {
      Future<(ListState?, int, int?)> read(
        Object? count, [
        Map<String, Object?>? status,
      ]) async {
        rig.answer({'num_episodes': count, 'my_list_status': ?status});
        final entry = await client.entry(1, token: access);
        return (entry.state, entry.watched, entry.episodes);
      }

      Map<String, Object?> status(String word, {bool again = false}) => {
        'status': word,
        'num_episodes_watched': 3,
        'is_rewatching': again,
      };

      expect(await read(25), (null, 0, 25), reason: 'not on the list');
      expect(await read(0), (null, 0, null), reason: 'a count not known');
      for (final (word, state) in [
        ('watching', ListState.watching),
        ('plan_to_watch', ListState.planned),
        ('on_hold', ListState.onHold),
        ('dropped', ListState.dropped),
        ('completed', ListState.finished),
      ]) {
        expect(await read(25, status(word)), (state, 3, 25));
      }
      expect(await read(25, status('completed', again: true)), (
        ListState.watching,
        3,
        25,
      ));
    });

    test("isn't guessed: without a count, a number or a word it knows it is "
        'unreadable', () async {
      const known = {
        'status': 'watching',
        'num_episodes_watched': 3,
        'is_rewatching': false,
      };
      for (final body in <Object>[
        {'my_list_status': known},
        {'num_episodes': '25'},
        {
          'num_episodes': 25,
          'my_list_status': {...known, 'status': 'paused'},
        },
        {
          'num_episodes': 25,
          'my_list_status': {...known}..remove('num_episodes_watched'),
        },
        {
          'num_episodes': 25,
          'my_list_status': {...known, 'num_episodes_watched': null},
        },
        {
          'num_episodes': 25,
          'my_list_status': {...known}..remove('is_rewatching'),
        },
        {'num_episodes': 25, 'my_list_status': 'watching'},
        <Object>[],
      ]) {
        rig.answer(body);
        expect(
          await failureOf(client.entry(1, token: access)),
          isA<TrackerUnreadable>(),
          reason: '$body',
        );
      }
    });

    test('each no, and only a 401 is about the session', () async {
      for (final (status, body, kind) in <(int, Object, Type)>[
        (401, {'error': 'invalid_token'}, TrackerRefused),
        // "DoS detected etc."
        (403, {'error': 'forbidden'}, TrackerBlocked),
        (404, {'error': 'not_found'}, TrackerNotFound),
        (400, {'error': 'bad_request'}, TrackerUnreadable),
        (429, {}, TrackerRateLimited),
      ]) {
        for (final call in <Future<void> Function()>[
          () => client.entry(1, token: access),
          () => client.write(1, (state: null, watched: 4), token: access),
        ]) {
          // A wait past what the HTTP client below sits out by itself.
          rig.answer(
            body,
            status: status,
            headers: {
              if (status == 429) 'retry-after': ['30'],
            },
          );
          expect(
            (await failureOf(call())).runtimeType,
            kind,
            reason: '$status $body',
          );
        }
      }
      rig.answerText('<html>One moment', type: 'text/html');
      expect(
        await failureOf(
          client.write(1, (state: null, watched: 4), token: access),
        ),
        isA<TrackerBlocked>(),
        reason: 'a page in answer to a write is no yes',
      );
      final sent = rig.network.calls.length;
      expect(
        await failureOf(client.entry(1, token: ' ')),
        isA<TrackerRefused>(),
      );
      expect(
        rig.network.calls,
        hasLength(sent),
        reason: 'nothing to sign with',
      );
      for (final line in rig.log.lines) {
        expectSaysNothing('a log line', line);
      }
    });
  });
}
