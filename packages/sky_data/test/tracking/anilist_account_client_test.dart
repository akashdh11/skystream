// AniList in somebody's name (plan 6E, task 6E-4b): the page they sign in on, the
// session in the address it answers with, and one entry of the account's list,
// read and written. AniList says what is wrong in `errors`, also in a 200, and
// only one of those is about the session. What is written to an entry is
// `anime_list_entry_test.dart`'s.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

import '../metadata/support/metadata_rig.dart' show failureOf, holdToLoopback;
import 'support/tracker_rig.dart';

final _now = DateTime.utc(2026, 12, 22, 20);

Map<String, Object?> _refusal(String message, Object? status) => {
  'data': null,
  'errors': [
    {'message': message, 'status': status},
  ],
};

Map<String, Object?> _media(Object? media) => {
  'data': {'Media': media},
};

void main() {
  setUp(holdToLoopback);

  late TrackerRig rig;
  late String id;
  late AniListAccountClient client;

  setUp(() {
    id = ' $appId\n';
    rig = TrackerRig();
    client = AniListAccountClient(
      dio: () => rig.dio,
      clientId: () => id,
      log: rig.log.call,
    );
  });

  group('Signing in', () {
    test('the page names the app', () {
      expect(
        plain(client.signInPage()),
        'https://anilist.co/api/v2/oauth/authorize'
        '?client_id=<app>&response_type=token',
      );
      id = '';
      expect(client.signInPage, throwsA(isA<TrackerWrongApp>()));
    });

    test('the session is behind the #, or after the ? where an engine has '
        'turned the one into the other', () {
      withClock(Clock.fixed(_now), () {
        for (final mark in ['#', '?']) {
          final session = client.tokensIn(
            Uri.parse(
              'http://localhost/${mark}access_token=$access'
              '&token_type=Bearer&expires_in=31536000',
            ),
          )!;
          expect(plain(session.access), '<access>', reason: mark);
          expect(session.refresh, isNull);
          expect(session.expiresAt, _now.add(const Duration(days: 365)));
        }
      });
    });

    test('a no there is no session, and an answer without either is '
        'unreadable', () {
      for (final mark in ['#', '?']) {
        expect(
          client.tokensIn(
            Uri.parse('http://localhost/${mark}error=access_denied'),
          ),
          isNull,
        );
      }
      for (final said in [
        '',
        '#',
        '#access_token=',
        '#error=server_error',
        '#access_token=%FF',
      ]) {
        expect(
          () => client.tokensIn(Uri.parse('http://localhost/$said')),
          throwsA(isA<TrackerUnreadable>()),
          reason: said,
        );
      }
    });
  });

  test("an account's id is its viewer's number, and an answer without that is "
      'unreadable', () async {
    Object viewer(Object? viewer) => {
      'data': {'Viewer': viewer},
    };
    rig.answer(viewer({'id': 4}));
    expect(await client.accountId(token: ' $access\n'), '4');
    final odd = [
      viewer({'id': '4'}),
      viewer({'id': 0}),
      viewer({'name': 'a name'}),
      viewer(null),
      {'data': null},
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
        'POST https://graphql.anilist.co\nauthorization: Bearer <access>\n'
        'content-type: application/json\n'
        '{"query":"query { Viewer { id } }","variables":{}}',
      ),
    );
    rig.expectQuiet(
      lines: List.filled(odd.length, 'anilist: account failed (unreadable)'),
    );
  });

  group("An entry of the account's list", () {
    test('what goes out', () async {
      rig.answer(_media({'episodes': 25, 'mediaListEntry': null}));
      for (var n = 0; n < 3; n++) {
        rig.answer({
          'data': {
            'SaveMediaListEntry': {'id': 7},
          },
        });
      }
      await client.entry(2, token: ' $access\n');
      await client.write(2, (
        state: ListState.watching,
        watched: 4,
      ), token: access);
      await client.write(2, (state: null, watched: 5), token: access);
      await client.write(2, (
        state: ListState.finished,
        watched: null,
      ), token: access);

      // The query as one line, whatever its indents are.
      final said = [
        for (final call in rig.said)
          call.replaceAll(r'\n', ' ').replaceAll(RegExp(' +'), ' '),
      ];
      const head =
          'POST https://graphql.anilist.co\nauthorization: Bearer <access>\n'
          'content-type: application/json\n';
      const save =
          r'{"query":"mutation ($mediaId: Int, $status: MediaListStatus, '
          r'$progress: Int) { SaveMediaListEntry(mediaId: $mediaId, '
          r'status: $status, progress: $progress) { id } }","variables":';
      expect(said, [
        '$head'
            r'{"query":"query ($id: Int) { Media(id: $id, type: ANIME) '
            '{ episodes mediaListEntry { status progress } } }",'
            '"variables":{"id":2}}',
        '$head$save{"mediaId":2,"status":"CURRENT","progress":4}}',
        '$head$save{"mediaId":2,"progress":5}}',
        '$head$save{"mediaId":2,"status":"COMPLETED"}}',
      ]);
      rig.expectQuiet();
    });

    test('is read as it stands: a null number is 0', () async {
      Future<(ListState?, int, int?)> read(Object? count, Object? own) async {
        rig.answer(_media({'episodes': count, 'mediaListEntry': own}));
        final entry = await client.entry(2, token: access);
        return (entry.state, entry.watched, entry.episodes);
      }

      expect(await read(25, null), (null, 0, 25), reason: 'not on the list');
      expect(await read(null, null), (null, 0, null));
      for (final (word, state) in [
        ('CURRENT', ListState.watching),
        ('REPEATING', ListState.watching),
        ('PLANNING', ListState.planned),
        ('PAUSED', ListState.onHold),
        ('DROPPED', ListState.dropped),
        ('COMPLETED', ListState.finished),
      ]) {
        expect(await read(25, {'status': word, 'progress': 3}), (state, 3, 25));
      }
      expect(await read(25, {'status': 'CURRENT', 'progress': null}), (
        ListState.watching,
        0,
        25,
      ));
    });

    test("isn't guessed: an answer without one of the fields is "
        'unreadable', () async {
      const own = {'status': 'CURRENT', 'progress': 3};
      for (final body in <Object>[
        _media({'episodes': 25}),
        _media({'mediaListEntry': own}),
        _media({
          'episodes': 25,
          'mediaListEntry': {'status': 'CURRENT'},
        }),
        _media({
          'episodes': 25,
          'mediaListEntry': {'progress': 3},
        }),
        _media({
          'episodes': 25,
          'mediaListEntry': {...own, 'status': 'ELSEWHERE'},
        }),
        _media({'episodes': '25', 'mediaListEntry': null}),
        {'data': <String, Object?>{}},
        {'data': null},
        <String, Object?>{},
        <Object>[],
      ]) {
        rig.answer(body);
        expect(
          await failureOf(client.entry(2, token: access)),
          isA<TrackerUnreadable>(),
          reason: '$body',
        );
      }
      rig.answer({'data': <String, Object?>{}});
      expect(
        await failureOf(
          client.write(2, (state: null, watched: 4), token: access),
        ),
        isA<TrackerUnreadable>(),
        reason: "a write that isn't confirmed is no yes",
      );
    });

    test('each no, by its status or by its errors in a 200, and only two are '
        'about the session', () async {
      for (final (status, message, kind) in [
        (400, 'Invalid token', TrackerRefused),
        (401, 'Unauthorized.', TrackerRefused),
        // Its API is off for a while: v2 signed everybody out for this.
        (403, 'The API has been temporarily disabled.', TrackerOffline),
        (404, 'Not Found.', TrackerNotFound),
        (429, 'Too Many Requests.', TrackerRateLimited),
        (400, 'validation', TrackerUnreadable),
        (500, 'Internal Server Error', TrackerOffline),
      ]) {
        for (final whole in [status, 200]) {
          rig.answer(_refusal(message, status), status: whole);
          expect(
            (await failureOf(
              client.write(2, (state: null, watched: 4), token: access),
            )).runtimeType,
            kind,
            reason: '$whole: $message',
          );
        }
      }
      // A status without AniList's own word signs nobody out, and says nothing
      // of what was asked.
      for (final body in [
        <String, Object?>{},
        {'errors': <Object>[]},
      ]) {
        rig.answer(body, status: 401);
        expect(
          await failureOf(client.entry(2, token: access)),
          isA<TrackerOffline>(),
        );
      }
      // Half an answer isn't one, and an error without a status is an error.
      for (final body in [
        {
          ..._refusal('Something else', null),
          'data': {
            'Media': {'episodes': 25, 'mediaListEntry': null},
          },
        },
        {
          'data': {
            'Media': {'episodes': 25, 'mediaListEntry': null},
          },
          'errors': ['words'],
        },
      ]) {
        rig.answer(body);
        expect(
          await failureOf(client.entry(2, token: access)),
          isA<TrackerUnreadable>(),
        );
      }
      rig.answer(_media(null));
      expect(
        await failureOf(client.entry(2, token: access)),
        isA<TrackerNotFound>(),
      );
      rig.answer(
        _refusal('Too Many Requests.', 429),
        status: 429,
        headers: {
          'retry-after': ['30'],
        },
      );
      expect(
        await failureOf(client.entry(2, token: access)),
        isA<TrackerRateLimited>().having(
          (failure) => failure.retryAfter,
          'the wait',
          const Duration(seconds: 30),
        ),
      );
      rig.answerText('<html>One moment', status: 403, type: 'text/html');
      expect(
        await failureOf(client.entry(2, token: access)),
        isA<TrackerBlocked>(),
        reason: "a bot check's 403 is a page",
      );
      final sent = rig.network.calls.length;
      expect(
        await failureOf(client.entry(2, token: ' ')),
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
