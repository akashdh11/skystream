// What every tracker's client sends with, and what an answer means (plan 6E,
// Rulings 6E-R2 and 6E-R17): bot checks and web pages told by their headers and
// their first character, the size and the time a call may take, a caller that
// gives up, and a failure that holds its kind alone. What Trakt's list proved of
// this core before is in `trakt_client_test.dart`.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException, HttpServer;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/src/metadata/metadata_support.dart'
    show MetadataCancelled;
import 'package:sky_data/src/tracking/tracker_failure.dart';
import 'package:sky_data/src/tracking/tracker_requests.dart';
import 'package:sky_test/sky_test.dart' show ScriptedAnswer;

import '../metadata/support/metadata_rig.dart';
import 'support/tracker_rig.dart';

const _json = 'application/json; charset=utf-8';
const _page = '<!DOCTYPE html><html><body>Sign in to the network</body></html>';

void main() {
  setUp(holdToLoopback);

  late TrackerRig rig;
  setUp(() => rig = TrackerRig());

  TrackerRequests over(Dio dio) =>
      TrackerRequests(service: 'stand-in', dio: () => dio, log: rig.log.call);

  Future<Object?> ask({
    bool once = true,
    Duration? limit,
    CancelToken? cancelToken,
    Object? Function(TrackerAnswer answer)? means,
    Object? Function(Object? data)? read,
  }) => over(rig.dio).send<Object?>(
    'call',
    once ? 'POST' : 'GET',
    Uri.parse('https://tracker.example.test/call'),
    read: read ?? (data) => data ?? 'nothing',
    means: means,
    once: once,
    limit: limit,
    cancelToken: cancelToken,
  );

  /// The kind of what [call] failed with, or "answered".
  Future<String> kindOf(Future<Object?> call) async {
    try {
      await call;
      return 'answered';
    } on TrackerFailure catch (failure) {
      expect('$failure', 'TrackerFailure(${failure.kind})');
      return failure.kind;
    } on MetadataCancelled {
      return 'cancelled';
    }
  }

  test('each status and each kind of page has its meaning', () async {
    final seen = <String>[];
    Future<void> gives(
      String what, {
      required int status,
      String text = '{"error": "made_up"}',
      String? type = _json,
      Map<String, List<String>> headers = const {},
    }) async {
      rig.answerText(text, status: status, type: type, headers: headers);
      seen.add('$what: ${await kindOf(ask())}');
    }

    await gives('200', status: 200);
    await gives('204', status: 204, text: '', type: null);
    await gives(
      '302',
      status: 302,
      headers: {
        'location': ['/elsewhere'],
      },
    );
    await gives('400', status: 400);
    await gives('401', status: 401);
    await gives('403', status: 403);
    await gives('403 with nothing in it', status: 403, text: '', type: null);
    await gives('404', status: 404);
    await gives('409', status: 409);
    await gives(
      '429',
      status: 429,
      headers: {
        'retry-after': ['30'],
      },
    );
    await gives('500', status: 500);
    await gives(
      '503 of a check',
      status: 503,
      headers: {
        'cf-mitigated': ['challenge'],
      },
    );
    for (final status in [200, 401, 403]) {
      await gives(
        '$status of a check',
        status: status,
        headers: {
          'cf-mitigated': ['challenge'],
        },
      );
    }
    for (final (how, text, type) in [
      ('a page', _page, 'text/html; charset=utf-8'),
      ('a page in capitals', _page, 'Text/HTML'),
      ('a page without a label', '\r\n\t $_page', null),
      ('a page labelled as text', _page, 'text/plain'),
      ('a page labelled as data', _page, _json),
      ('a page behind a mark', '\uFEFF$_page', _json),
    ]) {
      await gives('200, $how', status: 200, text: text, type: type);
      await gives('403, $how', status: 403, text: text, type: type);
    }
    await gives('429, a page', status: 429, text: _page, type: 'text/html');
    await gives('200, cut short', status: 200, text: '[{"id": 1, "ty');
    await gives('200, words', status: 200, text: 'fine', type: 'text/plain');

    expect(seen, [
      '200: answered',
      '204: answered',
      '302: unreadable',
      '400: unreadable',
      '401: refused',
      '403: wrongApp',
      '403 with nothing in it: wrongApp',
      '404: notFound',
      '409: unreadable',
      '429: rateLimited',
      '500: offline',
      '503 of a check: blocked',
      // It let the answer through, so there is one.
      '200 of a check: answered',
      '401 of a check: blocked',
      '403 of a check: blocked',
      for (final how in [
        'a page',
        'a page in capitals',
        'a page without a label',
        'a page labelled as text',
        'a page labelled as data',
        'a page behind a mark',
      ]) ...['200, $how: blocked', '403, $how: blocked'],
      '429, a page: rateLimited',
      '200, cut short: unreadable',
      '200, words: answered',
    ]);
    // One request each: nothing was sent again.
    expect(rig.network.calls, hasLength(seen.length));
  });

  test('no answer is "offline", whatever kept it away', () async {
    for (final type in [
      DioExceptionType.connectionError,
      DioExceptionType.connectionTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.badCertificate,
    ]) {
      rig.network.enqueue(ScriptedAnswer.error(type));
      expect(await kindOf(ask()), 'offline', reason: type.name);
    }
    final dio = metadataDio(adapter: _Throwing(const HandshakeException()));
    expect(
      await kindOf(
        over(dio).send<Object?>(
          'call',
          'POST',
          Uri.parse('https://tracker.example.test/call'),
          read: (data) => data,
          once: true,
        ),
      ),
      'offline',
    );
  });

  test('a wait that was asked for is kept', () async {
    rig.answer(
      {},
      status: 429,
      headers: {
        'retry-after': ['90'],
      },
    );
    expect(
      await failureOf(ask()),
      isA<TrackerRateLimited>().having(
        (failure) => failure.retryAfter,
        'the wait',
        const Duration(seconds: 90),
      ),
    );
    rig.answer({}, status: 429);
    expect(
      await failureOf(ask()),
      isA<TrackerRateLimited>().having(
        (failure) => failure.retryAfter,
        'the wait',
        isNull,
      ),
    );
  });

  test('a client reads a status first, and what its reading throws is logged '
      'by its kind; what can not be read is unreadable, and names the type of '
      'what went wrong', () async {
    rig.answer({'error': 'made_up'}, status: 400);
    expect(
      await ask(means: (answer) => trackerErrorOf(answer.data)),
      'made_up',
    );
    rig.answer({}, status: 400);
    expect(
      await kindOf(ask(means: (_) => throw const TrackerEnded())),
      'ended',
    );
    rig.answer({});
    expect(
      await kindOf(ask(read: (_) => throw const TrackerNotFound())),
      'notFound',
    );
    rig.answer({'count': 'one'});
    expect(
      await kindOf(ask(read: (data) => (data! as Map)['count'] as int)),
      'unreadable',
    );
    rig.answer({});
    expect(
      await kindOf(ask(read: (_) => throw const FormatException('x $access'))),
      'unreadable',
    );
    rig.expectQuiet(
      lines: [
        'stand-in: call failed (ended)',
        'stand-in: call failed (notFound)',
        'stand-in: call failed (unreadable: TypeError)',
        'stand-in: call failed (unreadable: FormatException)',
      ],
    );
  });

  test('a read is asked again after an outage, and what goes out once is '
      'not', () {
    fakeAsync((async) {
      for (var n = 0; n < 4; n++) {
        rig.answer({}, status: 503);
      }
      const time = Duration(seconds: 5);
      expect(settle(async, ask, time: time), isA<TrackerOffline>());
      expect(rig.network.calls, hasLength(1));
      expect(
        settle(async, () => ask(once: false), time: time),
        isA<TrackerOffline>(),
      );
      expect(rig.network.calls, hasLength(4));
    });
  });

  test('a call with a limit ends when it is over, as "offline", and lets the '
      'request go', () {
    fakeAsync((async) {
      final gate = Completer<ScriptedAnswer>();
      rig.network.enqueue(ScriptedAnswer.hold(gate));
      Object? failure;
      unawaited(
        ask(limit: const Duration(seconds: 5))
            .then<void>((_) {}, onError: (Object error) => failure = error),
      );
      async.elapse(const Duration(milliseconds: 4900));
      expect(failure, isNull);
      async.elapse(const Duration(milliseconds: 200));
      expect(failure, isA<TrackerOffline>());
      expect(rig.network.cancels, 1);

      // One that answers in time leaves no timer behind.
      rig.answer({});
      expect(
        settle(async, () => ask(limit: const Duration(seconds: 5))),
        isEmpty,
      );
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('a caller that gives up gets a cancel, before and during a call, and '
      'the log hears nothing of it', () async {
    expect(
      await kindOf(ask(cancelToken: CancelToken()..cancel())),
      'cancelled',
    );
    expect(rig.network.calls, isEmpty);
    rig.network.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
    final token = CancelToken();
    final kind = kindOf(ask(cancelToken: token));
    await pumpEventQueue();
    token.cancel();
    expect(await kind, 'cancelled');
    expect(rig.network.cancels, 1);
    rig.expectQuiet();
  });

  test('an answer of 20 MB is left where it became too long, over the network '
      'too', () async {
    // Lists of zeros: data to the last byte, were it read to the end.
    final chunk = utf8.encode('[${'0,' * 32766}0],');
    const chunks = 20 * 1024 * 1024 ~/ (64 * 1024);

    final endless = _Chunks(chunk, chunks);
    final dio = metadataDio(adapter: endless);
    final requests = over(dio);
    Future<Object?> long(Uri address) => requests.send<Object?>(
      'call',
      'POST',
      address,
      read: (data) => data,
      once: true,
    );
    expect(
      await kindOf(long(Uri.parse('https://tracker.example.test/call'))),
      'unreadable',
    );
    expect(
      endless.given * chunk.length,
      lessThan(kTrackerMostBytes + 1024 * 1024),
    );

    final server = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => server.close(force: true));
    var cut = false;
    server.listen((request) async {
      final response = request.response..headers.set('content-type', _json);
      try {
        for (var n = 0; n < chunks && !cut; n++) {
          response.add(chunk);
          await response.flush();
        }
        await response.close();
      } on Object {
        cut = true;
      }
    });
    final real = metadataDio();
    addTearDown(() => real.close(force: true));
    final watch = over(real).send<Object?>(
      'call',
      'POST',
      Uri.parse('http://127.0.0.1:${server.port}/call'),
      read: (data) => data,
      once: true,
    );
    expect(await kindOf(watch), 'unreadable');

    // One just under the limit is read.
    rig.answerText('[${'0,' * (2 * 1024 * 1024 - 8)}0]', type: _json);
    expect(await ask(), isA<List<Object?>>());
  });
}

/// Gives [_chunk] again and again, up to [_most] times, for as long as somebody
/// listens.
final class _Chunks implements HttpClientAdapter {
  _Chunks(List<int> chunk, this._most) : _chunk = Uint8List.fromList(chunk);

  final Uint8List _chunk;
  final int _most;
  int given = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody(
    () async* {
      for (; given < _most; given++) {
        yield _chunk;
        await Future<void>.delayed(Duration.zero);
      }
    }(),
    200,
    headers: {
      'content-type': [_json],
    },
  );

  @override
  void close({bool force = false}) {}
}

/// Fails each request with [_error], as dart:io's own adapter does with what it
/// has no name for.
final class _Throwing implements HttpClientAdapter {
  _Throwing(this._error);

  final Object _error;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => Future.error(_error);

  @override
  void close({bool force = false}) {}
}
