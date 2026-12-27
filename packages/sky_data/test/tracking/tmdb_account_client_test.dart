// TMDB in somebody's name (batch 2, part B): the page they allow the app on, the
// session after it, their watchlist and their ratings. TMDB takes the app's key and the
// session in the address, so each case ends with a look at what was logged and kept.
import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart';
import 'package:sky_net/sky_net.dart' show SkyNetExtra;

import '../metadata/support/metadata_rig.dart' show failureOf, holdToLoopback;
import 'support/tracker_rig.dart';

final _now = DateTime.utc(2026, 12, 28, 9);
const _film = TmdbRef(TmdbKind.movie, 27205);
const _show = TmdbRef(TmdbKind.tv, 1396);

/// What TMDB says when something is wrong.
Map<String, Object?> _wrong(int code) => {
  'success': false,
  'status_code': code,
  'status_message': 'a sentence',
};

void main() {
  setUp(holdToLoopback);

  late TrackerRig rig;
  late String key;
  late TmdbAccountClient client;

  setUp(() {
    key = ' $appId\n';
    rig = TrackerRig();
    client = TmdbAccountClient(
      dio: () => rig.dio,
      apiKey: () => key,
      log: rig.log.call,
    );
  });

  /// The code of a sign-in that has begun.
  Future<DeviceCode> begun() {
    rig.answer({
      'success': true,
      'expires_at': '2026-12-28 10:00:00 UTC',
      'request_token': deviceWord,
    });
    return withClock(Clock.fixed(_now), client.signInPage);
  }

  /// Nothing of a call is anywhere but in its own request.
  void expectQuiet({List<String> lines = const []}) {
    for (final call in rig.network.calls) {
      expect(call.extra.containsKey(SkyNetExtra.cache), isFalse);
      expect(call.followRedirects, isFalse);
      expect(
        call.extra[SkyNetExtra.noRetry] == true,
        call.method == 'POST',
        reason: '${call.method} ${call.uri.path}',
      );
    }
    expect(rig.store.writes, isEmpty);
    expect(rig.log.lines, lines);
    for (final line in rig.log.lines) {
      expectSaysNothing('a log line', line);
    }
  }

  group('Signing in', () {
    test(
      'the page is of the token that TMDB gave, and asks for no code',
      () async {
        final code = await begun();
        expect(
          plain(code.page),
          'https://www.themoviedb.org/authenticate/<device>',
        );
        expect((code.userCode, code.pageWithCode), (null, null));
        expect(code.interval, const Duration(seconds: 5));
        expect(code.expiresAt, _now.add(const Duration(hours: 1)));
        expectSaysNothing('a code', code);
        expect(rig.said, [
          'GET https://api.themoviedb.org/3/authentication/token/new'
              '?api_key=<app>',
        ]);
        expectQuiet();
      },
    );

    test('a token that is no word opens no page', () async {
      final odd = [null, 7, '', 'a/../b', 'two words here', 'x' * 200];
      for (final token in odd) {
        rig.answer({'success': true, 'request_token': token});
        expect(await failureOf(client.signInPage()), isA<TrackerUnreadable>());
      }
      expectQuiet(
        lines: List.filled(
          odd.length,
          'tmdb account: sign-in failed (unreadable)',
        ),
      );
    });

    test('until somebody has said yes the answer is a wait; then it has the '
        'session', () async {
      final code = await begun();
      rig
        ..answer(_wrong(17), status: 401)
        ..answer({'success': true, 'session_id': access});
      expect(await client.signInAnswer(code), isA<DeviceCodeWaiting>());
      final answer = await client.signInAnswer(code) as DeviceCodeGranted;
      expect(plain(answer.tokens.access), '<access>');
      expect((answer.tokens.refresh, answer.tokens.expiresAt), (null, null));
      expect(rig.said.skip(1).toSet(), {
        'POST https://api.themoviedb.org/3/authentication/session/new'
            '?api_key=<app>\n'
            'content-type: application/json\n'
            '{"request_token":"<device>"}',
      });
      expectQuiet();
    });

    test('a token that is too old needs a new page', () async {
      final code = await begun();
      for (final said in [33, 35]) {
        rig.answer(_wrong(said), status: 401);
        expect(await client.signInAnswer(code), isA<DeviceCodeExpired>());
      }
    });

    test("whose it is is the account's number", () async {
      rig.answer({'id': 548, 'username': 'a name'});
      expect(await client.accountId(session: ' $access\n'), '548');
      expect(rig.said, [
        'GET https://api.themoviedb.org/3/account'
            '?api_key=<app>&session_id=<access>',
      ]);
      for (final id in [null, 0, '548']) {
        rig.answer({'id': id});
        expect(
          await failureOf(client.accountId(session: access)),
          isA<TrackerUnreadable>(),
        );
      }
    });

    test('signing out has it forgotten, and one that TMDB has forgotten is '
        'done', () async {
      rig
        ..answer({'success': true})
        ..answer(_wrong(34), status: 404);
      await client.revoke(access);
      await client.revoke(access);
      expect(rig.said.toSet(), {
        'DELETE https://api.themoviedb.org/3/authentication/session'
            '?api_key=<app>\n'
            'content-type: application/json\n'
            '{"session_id":"<access>"}',
      });
      expectQuiet();
    });
  });

  group('The watchlist', () {
    test('films and series are two lists, each asked for the newest first, and '
        'titles for adults are left out', () async {
      rig
        ..answer({
          'page': 2,
          'total_pages': 3,
          'total_results': 41,
          'results': [
            {'id': 27205, 'title': 'Glass Harbor', 'poster_path': '/a.jpg'},
            {'id': 9, 'title': 'Not for all', 'adult': true},
          ],
        })
        ..answer({
          'page': 1,
          'total_pages': 1,
          'total_results': 1,
          'results': [
            {'id': 1396, 'name': 'Low Tide'},
          ],
        });
      final films = await client.watchlist(
        TmdbKind.movie,
        session: access,
        account: '548',
        page: 2,
      );
      expect([for (final film in films.items) film.title], ['Glass Harbor']);
      expect((films.totalResults, films.hasMore), (41, true));
      final shows = await client.watchlist(
        TmdbKind.tv,
        session: access,
        account: '548',
      );
      expect(shows.items.single.kind, TmdbKind.tv);
      expect(
        [for (final call in rig.network.calls) call.uri.path],
        ['/3/account/548/watchlist/movies', '/3/account/548/watchlist/tv'],
      );
      final asked = rig.network.calls.first.uri.queryParameters;
      expect(asked['sort_by'], 'created_at.desc');
      expect(asked['page'], '2');
      expectQuiet();
    });

    test('a title is put on it and taken off', () async {
      rig
        ..answer({'success': true, 'status_code': 1}, status: 201)
        ..answer({'success': true, 'status_code': 13})
        ..answer({'success': false});
      Future<void> put(TmdbRef title, {required bool isListed}) =>
          client.setListed(
            title,
            isListed: isListed,
            session: access,
            account: '548',
          );
      await put(_film, isListed: true);
      await put(_show, isListed: false);
      expect(
        await failureOf(put(_show, isListed: false)),
        isA<TrackerUnreadable>(),
      );
      const to =
          'POST https://api.themoviedb.org/3/account/548/watchlist'
          '?api_key=<app>&session_id=<access>\n'
          'content-type: application/json\n';
      expect(rig.said.take(2), [
        '$to{"media_type":"movie","media_id":27205,"watchlist":true}',
        '$to{"media_type":"tv","media_id":1396,"watchlist":false}',
      ]);
    });
  });

  group('A title', () {
    test('has a place on the list and a rating, or neither', () async {
      final said = {
        {'id': 1, 'watchlist': true, 'rated': false}: (true, null),
        {
          'id': 1,
          'watchlist': false,
          'rated': {'value': 8.5},
        }: (
          false,
          8.5,
        ),
      };
      for (final MapEntry(key: body, value: (isListed, rating))
          in said.entries) {
        rig.answer(body);
        expect(
          await client.stateOf(_show, session: access),
          TmdbTitleState(isListed: isListed, rating: rating),
        );
      }
      rig.answer({'id': 1, 'rated': 'yes'});
      expect(
        await failureOf(client.stateOf(_film, session: access)),
        isA<TrackerUnreadable>(),
      );
      expect(
        rig.said.first,
        startsWith('GET https://api.themoviedb.org/3/tv/1396/account_states?'),
      );
    });

    test('is rated with one to ten stars, and the rating taken back', () async {
      rig
        ..answer({'success': true, 'status_code': 1}, status: 201)
        ..answer({'success': true, 'status_code': 13});
      await client.rate(_film, 8, session: access);
      await client.removeRating(_film, session: access);
      const at =
          'https://api.themoviedb.org/3/movie/27205/rating'
          '?api_key=<app>&session_id=<access>';
      expect(rig.said, [
        'POST $at\ncontent-type: application/json\n{"value":8}',
        'DELETE $at',
      ]);
      expectQuiet();
      for (final stars in [0, 11]) {
        expect(
          () => client.rate(_film, stars, session: access),
          throwsRangeError,
        );
      }
    });
  });

  test(
    "TMDB's own number says whether it is the session, the app's key or what "
    'was asked',
    () async {
      final kinds = {
        (401, 3): isA<TrackerRefused>(),
        (401, 14): isA<TrackerRefused>(),
        (404, 37): isA<TrackerRefused>(),
        (401, 7): isA<TrackerWrongApp>(),
        (401, 10): isA<TrackerWrongApp>(),
        (404, 34): isA<TrackerNotFound>(),
        (401, 36): isA<TrackerUnreadable>(),
        (429, 25): isA<TrackerRateLimited>(),
      };
      for (final MapEntry(key: (status, code), value: kind) in kinds.entries) {
        rig.answer(
          _wrong(code),
          status: status,
          headers: {
            if (status == 429) 'retry-after': ['600'],
          },
        );
        expect(
          await failureOf(client.stateOf(_film, session: access)),
          kind,
          reason: '$status with $code',
        );
      }
      // Not TMDB's words: a network that wants a sign-in of its own.
      for (final (status, kind) in [
        (401, isA<TrackerOffline>()),
        (403, isA<TrackerBlocked>()),
      ]) {
        rig.answer(<String, Object?>{}, status: status);
        expect(
          await failureOf(client.stateOf(_film, session: access)),
          kind,
          reason: '$status alone',
        );
      }
      for (final line in rig.log.lines) {
        expectSaysNothing('a log line', line);
      }
    },
  );

  test('without a key, or without a session, nothing is sent', () async {
    expect(
      await failureOf(client.stateOf(_film, session: ' ')),
      isA<TrackerRefused>(),
    );
    key = '';
    expect(await failureOf(client.signInPage()), isA<TrackerWrongApp>());
    expect(rig.network.calls, isEmpty);
  });

  test("no failure and no cancel token holds the key or the session", () async {
    rig
      ..answer(_wrong(3), status: 401)
      ..answer(_wrong(36), status: 401);
    final cancel = CancelToken();
    for (var n = 0; n < 2; n++) {
      expectSaysNothing(
        'a failure',
        await failureOf(
          client.stateOf(_film, session: access, cancelToken: cancel),
        ),
      );
    }
    expect(cancel.requestOptions, isNull);
    cancel.cancel();
    final cancelled = await failureOf(
      client.stateOf(_film, session: access, cancelToken: cancel),
    );
    expect(cancelled, isA<MetadataCancelled>());
    expectSaysNothing('a cancel', cancelled);
    expectSaysNothing('a client', client);
  });
}
