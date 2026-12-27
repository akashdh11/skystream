// Ruling 3H-9's first level, the package's (plan 3H, Task 3H-2; I1, I2): a
// planted token and client id, sent by Trakt's client to its stand-in on the
// loopback (Task 3H-1), reach the stand-in in the two headers that carry them
// and nothing else: no log line, failure, item or cached row, and no stand-in
// record's text. A list call and a remove each meet every answer: a success,
// 401, a check's 403, a 429 past sky_net's cap, a 500 three times and a
// captive portal's page.
//
// The client is the app's (`createSkyDio`, through the rig's `metadataDio`),
// with sky_net's own adapter on the loopback, a recording clearance hook and a
// recording cache. Every check reads a text as a truth value first, so a
// failing run prints neither planted value.
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sky_data.dart'
    show
        TrackerBlocked,
        TrackerOffline,
        TrackerRateLimited,
        TrackerRefused,
        TraktClient,
        TraktEndpoints,
        TraktPlaybackItem,
        skipClearanceExtra;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show TraktStandIn, traktStandInEntries;

import '../metadata/support/metadata_rig.dart';

/// The planted values: made up, never a real token or client id (Ruling
/// 3H-9).
const String _token = 'planted-3h-trakt-token-0042';
const String _clientId = 'planted-3h-trakt-client-0042';

/// The needles every text is read for, by what each is. The list's path is a
/// needle for log lines, failures and items, never for a stand-in's records,
/// which name their request's path by design (I1;
/// `packages/sky_test/lib/src/net/stand_in_request.dart:56`).
const Map<String, String> _secrets = {
  'the token': _token,
  'the client id': _clientId,
  'a bearer': 'Bearer ',
};
const Map<String, String> _needles = {
  ..._secrets,
  'the path': '/sync/playback',
};

/// Fails when [text], read as [what], holds one of [needles]: each a truth
/// value, whose failure names the needle and never the text.
void _expectHoldsNone(
  String what,
  String text, [
  Map<String, String> needles = _needles,
]) {
  needles.forEach((needle, value) {
    expect(text.contains(value), isFalse, reason: '$what holds $needle');
  });
}

/// The playback id the removes name: the newest entry's.
const int _removed = 100;

/// A captive portal's page, answered 200.
const String _portal =
    '<!DOCTYPE html><html><head><title>Sign in to the network</title></head>'
    '<body>Stand-in captive portal</body></html>';

void main() {
  setUp(holdToLoopback);

  test(
    "no log line, failure's toString or item's toString holds the token, the "
    "client id, 'Bearer ' or '/sync/playback'; no stand-in record's toString "
    "holds the token, the client id or 'Bearer '; the cache store holds no "
    'entry; every request carried the opt-out',
    () async {
      final entries = traktStandInEntries(now: DateTime.utc(2026, 12, 2, 12));
      final standIn = await TraktStandIn.start(
        clientId: _clientId,
        token: _token,
        entries: entries,
      );
      addTearDown(standIn.close);
      final store = RecordingHttpCacheStore();
      final hook = RecordingClearanceHook();
      final log = RecordingLog();
      final dio = metadataDio(cache: store, hook: hook);
      // Registered second, so it runs first: the client closes before its
      // server.
      addTearDown(() => dio.close(force: true));
      final client = TraktClient(
        dio: () => dio,
        clientId: () => _clientId,
        endpoints: TraktEndpoints(api: '${standIn.api}'),
        log: log.call,
      );

      // What each call gave or threw, and the cancel token it was given: dio
      // keeps a request's options, its headers with them, on the token it is
      // handed. Nothing a call throws reaches the test's output.
      final items = <TraktPlaybackItem>[];
      final failures = <String, (Object, StackTrace)>{};
      final tokens = <String, CancelToken>{};
      final answered = <String>[];
      Future<void> run(
        String what,
        Future<Object?> Function(CancelToken token) call,
      ) async {
        try {
          final answer = await call(tokens[what] = CancelToken());
          if (answer is List<TraktPlaybackItem>) items.addAll(answer);
          answered.add(what);
        } catch (error, stackTrace) {
          failures[what] = (error, stackTrace);
        }
      }

      Future<void> list(String answer) => run(
        'the list, $answer',
        (token) => client.playback(token: _token, cancelToken: token),
      );
      Future<void> remove(String answer) => run(
        'a remove, $answer',
        (token) =>
            client.removePlayback(_removed, token: _token, cancelToken: token),
      );

      // The successes: the list, and a remove answered by its route's 204,
      // then, the entry served again, by a scripted 200.
      await list('200');
      await remove('204');
      standIn
        ..serve(entries)
        ..failNext(200);
      await remove('200');
      // The failures, each answered to the list and to a remove: a remove's
      // id was served, so its armed answer is taken, not the server's 404.
      for (final (answer, arm) in <(String, void Function())>[
        ('401', () => standIn.failNext(401)),
        (
          "a check's 403",
          () => standIn.failNext(403, headers: {'cf-mitigated': 'challenge'}),
        ),
        // Past sky_net's 10 s cap, so it fails at once.
        ('429', () => standIn.failNext(429, headers: {'retry-after': '30'})),
        // A send and sky_net's two retries.
        ('500', () => standIn.failNext(500, times: 3)),
        (
          'an HTML page',
          () => standIn.failNext(
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
            body: _portal,
          ),
        ),
      ]) {
        arm();
        await list(answer);
        arm();
        await remove(answer);
      }
      final requests = standIn.requests;

      // No log line holds a needle.
      for (final line in log.lines) {
        _expectHoldsNone('a log line', line);
      }
      // No failure: neither its text nor its stack.
      failures.forEach((what, failure) {
        final (error, stackTrace) = failure;
        _expectHoldsNone("$what's failure", '$error');
        _expectHoldsNone("$what's stack", '$stackTrace');
      });
      // No item: neither its text nor a text it holds.
      for (final item in items) {
        _expectHoldsNone('an item', '$item');
        for (final text in [item.title, ?item.imdbId, ?item.episodeImdbId]) {
          _expectHoldsNone("an item's field", text);
        }
      }
      // No stand-in record's text holds the token, the client id or a
      // bearer, nor does any request's address: its path or a query value,
      // which a record's text leaves out.
      for (final request in requests) {
        _expectHoldsNone("a stand-in's record", '$request', _secrets);
        _expectHoldsNone("a request's path", request.path, _secrets);
        for (final value in request.query.values) {
          _expectHoldsNone("a request's query", value, _secrets);
        }
      }
      // No extra the clearance saw.
      for (final extra in hook.extras) {
        for (final MapEntry(:key, :value) in extra.entries) {
          _expectHoldsNone('an extra', '$key: $value');
        }
      }
      // No token the test gave a call holds a request's options.
      tokens.forEach((what, token) {
        expect(token.requestOptions == null, isTrue, reason: what);
      });
      // The cache was asked to keep nothing, and holds no entry.
      expect(
        store.writes.isEmpty,
        isTrue,
        reason: 'the cache was asked to write ${store.writes.length} rows',
      );

      // Each request reached the stand-in with the planted values in the two
      // headers that carry them, as truth values.
      for (final request in requests) {
        final what = '$request';
        expect(
          request.headers['trakt-api-key'] == _clientId,
          isTrue,
          reason: what,
        );
        expect(
          request.headers['authorization'] == 'Bearer $_token',
          isTrue,
          reason: what,
        );
      }
      // Every request carried the opt-out, retries included, and asked for no
      // cache.
      expect(hook.extras.length, requests.length);
      for (final extra in hook.extras) {
        for (final MapEntry(:key, :value) in skipClearanceExtra.entries) {
          expect(extra, containsPair(key, value));
        }
        expect(extra.containsKey(SkyNetExtra.cache), isFalse);
      }

      // Now that no text holds one, what ran, as it should have.
      const asked = 'GET /sync/playback';
      const deleted = 'DELETE /sync/playback/$_removed';
      expect(
        [
          for (final request in requests)
            '${request.method} ${request.path} '
                '${request.status}',
        ],
        [
          '$asked 200',
          '$deleted 204',
          '$deleted 200',
          '$asked 401',
          '$deleted 401',
          '$asked 403',
          '$deleted 403',
          '$asked 429',
          '$deleted 429',
          '$asked 500',
          '$asked 500',
          '$asked 500',
          '$deleted 500',
          '$deleted 500',
          '$deleted 500',
          '$asked 200',
          '$deleted 200',
        ],
      );
      expect(answered, ['the list, 200', 'a remove, 204', 'a remove, 200']);
      expect(items, hasLength(entries.length));
      expect(standIn.removed, [_removed]);
      expect(failures.map((what, failure) => MapEntry(what, failure.$1)), {
        'the list, 401': isA<TrackerRefused>(),
        'a remove, 401': isA<TrackerRefused>(),
        "the list, a check's 403": isA<TrackerBlocked>(),
        "a remove, a check's 403": isA<TrackerBlocked>(),
        'the list, 429': isA<TrackerRateLimited>(),
        'a remove, 429': isA<TrackerRateLimited>(),
        'the list, 500': isA<TrackerOffline>(),
        'a remove, 500': isA<TrackerOffline>(),
        'the list, an HTML page': isA<TrackerBlocked>(),
        'a remove, an HTML page': isA<TrackerBlocked>(),
      });
      expect(log.entries, [
        for (final line in [
          'trakt: playback failed (refused)',
          'trakt: remove failed (refused)',
          'trakt: playback failed (blocked)',
          'trakt: remove failed (blocked)',
          'trakt: playback failed (rateLimited)',
          'trakt: remove failed (rateLimited)',
          'trakt: playback failed (offline)',
          'trakt: remove failed (offline)',
          'trakt: playback failed (blocked)',
          'trakt: remove failed (blocked)',
        ])
          (LogLevel.warning, line),
      ]);
    },
  );
}
