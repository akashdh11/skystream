import 'dart:async';
import 'dart:collection';
import 'dart:io'
    show
        HandshakeException,
        HttpDate,
        HttpException,
        RedirectException,
        SocketException;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';

double _middle() => 0.5;

Duration _ms(int n) => Duration(milliseconds: n);

Duration _secs(int n) => Duration(seconds: n);

final ScriptedAnswer _connectionError = ScriptedAnswer.error(
  DioExceptionType.connectionError,
);

final ScriptedAnswer _ok = ScriptedAnswer.json({'ok': true});

ScriptedAnswer _status(
  int code, {
  Map<String, List<String>> headers = const {},
}) => ScriptedAnswer.json({'status': code}, status: code, headers: headers);

/// [answer] three times over: a request is sent at most three times, so a
/// retry that should not happen finds an answer and shows as an extra call.
List<ScriptedAnswer> _thrice(ScriptedAnswer answer) => [answer, answer, answer];

/// How a request ended, readable once it has.
class _Outcome {
  Response<dynamic>? response;
  Object? failure;

  /// The failure, which must be a [DioException].
  DioException get error => failure! as DioException;
}

/// An error handler that records what was done with it, for a test that calls
/// `onError` itself.
class _SpyHandler extends ErrorInterceptorHandler {
  final List<DioException> passedOn = [];
  final List<Response<dynamic>> resolved = [];

  @override
  void next(DioException error) => passedOn.add(error);

  @override
  void resolve(Response<dynamic> response) => resolved.add(response);
}

/// Fails each request with the next error of [raw], thrown as dart:io throws
/// it, and plays the queued answers once [raw] is used up. dio reports an
/// error the adapter throws that is not a [DioException] as
/// `DioExceptionType.unknown`, with the error inside.
class _RawErrors extends ScriptedAdapter {
  _RawErrors(Iterable<Object> raw) : _raw = Queue<Object>.of(raw);

  final Queue<Object> _raw;

  /// Every request that reached the adapter, the failed ones included.
  int sends = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    sends++;
    if (_raw.isNotEmpty) {
      return Future<ResponseBody>.error(_raw.removeFirst());
    }
    return super.fetch(options, requestStream, cancelFuture);
  }
}

/// A connection error on a GET that carries [token].
DioException _connectionErrorFor(CancelToken token) => DioException(
  requestOptions: RequestOptions(
    path: '/x',
    baseUrl: 'http://retry.test',
    cancelToken: token,
  ),
  type: DioExceptionType.connectionError,
);

_Outcome _start(Future<Response<dynamic>> request) {
  final outcome = _Outcome();
  unawaited(
    request.then<void>(
      (response) => outcome.response = response,
      onError: (Object error) => outcome.failure = error,
    ),
  );
  return outcome;
}

void main() {
  late ScriptedAdapter adapter;
  late Dio dio;

  /// A client over [over] whose retry interceptor is the one under test, with
  /// [before] added ahead of it.
  Dio clientOver(
    ScriptedAdapter over, {
    RetryPolicy policy = const RetryPolicy(),
    double Function()? random = _middle,
    List<Interceptor> before = const [],
  }) {
    final client = Dio(BaseOptions(baseUrl: 'http://retry.test'))
      ..httpClientAdapter = over;
    client.interceptors
      ..addAll(before)
      ..add(RetryInterceptor(dio: client, policy: policy, random: random));
    return client;
  }

  setUp(() {
    adapter = ScriptedAdapter();
    dio = clientOver(adapter);
  });

  /// Sends one request that [answers] play out, lets a minute of fake time
  /// pass, which is longer than any wait, and says how it went.
  ({int calls, _Outcome outcome}) sendOnce(
    List<ScriptedAnswer> answers, {
    String method = 'GET',
    Object? data,
    Map<String, Object?> extra = const {},
    RetryPolicy policy = const RetryPolicy(),
  }) {
    final scripted = ScriptedAdapter();
    answers.forEach(scripted.enqueue);
    final client = clientOver(scripted, policy: policy);
    late _Outcome outcome;
    fakeAsync((async) {
      outcome = _start(
        client.request<dynamic>(
          '/x',
          data: data,
          options: Options(method: method, extra: {...extra}),
        ),
      );
      async.elapse(const Duration(minutes: 1));
    });
    return (calls: scripted.calls.length, outcome: outcome);
  }

  /// Sends one request, a GET unless [method] says otherwise, whose sends
  /// fail with the errors of [raw], one each, as dart:io throws them, and then
  /// get the answers of [then]. Like [sendOnce], it lets a minute of fake time
  /// pass and says how it went.
  ({int calls, _Outcome outcome}) sendRaw(
    List<Object> raw, {
    List<ScriptedAnswer> then = const [],
    String method = 'GET',
    Map<String, Object?> extra = const {},
  }) {
    final scripted = _RawErrors(raw);
    then.forEach(scripted.enqueue);
    final client = clientOver(scripted);
    late _Outcome outcome;
    fakeAsync((async) {
      outcome = _start(
        client.request<dynamic>(
          '/x',
          options: Options(method: method, extra: {...extra}),
        ),
      );
      async.elapse(const Duration(minutes: 1));
    });
    return (calls: scripted.sends, outcome: outcome);
  }

  group('which requests are retried', () {
    test('a GET is retried twice after a connection error, then fails', () {
      fakeAsync((async) {
        adapter
          ..enqueue(_connectionError)
          ..enqueue(_connectionError)
          ..enqueue(_connectionError);
        final outcome = _start(dio.get<dynamic>('/x'));
        async.elapse(const Duration(milliseconds: 499));
        expect(adapter.calls, hasLength(1));
        async.elapse(const Duration(milliseconds: 1));
        expect(adapter.calls, hasLength(2));
        async.elapse(const Duration(milliseconds: 1000));
        expect(adapter.calls, hasLength(3));
        async.flushMicrotasks();
        expect(outcome.error.type, DioExceptionType.connectionError);
        async.elapse(const Duration(minutes: 1));
        expect(adapter.calls, hasLength(3), reason: 'two retries, no more');
      });
    });

    test('a POST is never retried', () {
      final run = sendOnce(_thrice(_connectionError), method: 'POST');
      expect(run.calls, 1);
      expect(
        run.outcome.error.type,
        DioExceptionType.connectionError,
        reason: 'the error is passed through',
      );
    });

    test('a POST marked SkyNetExtra.idempotent is retried', () {
      final run = sendOnce(
        _thrice(_connectionError),
        method: 'POST',
        extra: {SkyNetExtra.idempotent: true},
      );
      expect(run.calls, 3);
      expect(run.outcome.error.type, DioExceptionType.connectionError);
    });

    test('a PATCH follows the same rule as a POST', () {
      expect(sendOnce(_thrice(_connectionError), method: 'PATCH').calls, 1);
      expect(
        sendOnce(
          _thrice(_connectionError),
          method: 'PATCH',
          extra: {SkyNetExtra.idempotent: true},
        ).calls,
        3,
      );
    });

    test('noRetry wins over everything', () {
      expect(
        sendOnce(
          _thrice(_connectionError),
          extra: {SkyNetExtra.noRetry: true},
        ).calls,
        1,
      );
      expect(
        sendOnce(
          _thrice(_connectionError),
          method: 'POST',
          extra: {SkyNetExtra.noRetry: true, SkyNetExtra.idempotent: true},
        ).calls,
        1,
      );
    });

    for (final method in ['GET', 'HEAD', 'OPTIONS', 'PUT', 'DELETE', 'TRACE']) {
      test('$method is safe to repeat, so it is retried', () {
        expect(sendOnce(_thrice(_connectionError), method: method).calls, 3);
      });
    }

    test('a body that can be read only once is not retried, and the caller '
        'gets the network error, not a complaint about the body', () {
      final form = sendOnce(
        _thrice(_connectionError),
        method: 'PUT',
        data: FormData.fromMap({'a': 'b'}),
      );
      expect(form.calls, 1);
      expect(form.outcome.error.type, DioExceptionType.connectionError);

      final stream = sendOnce(
        _thrice(_connectionError),
        method: 'PUT',
        data: Stream<List<int>>.fromIterable([
          [1, 2, 3],
        ]),
      );
      expect(stream.calls, 1);
      expect(stream.outcome.error.type, DioExceptionType.connectionError);
    });

    test('a request that succeeds is sent once', () {
      final run = sendOnce(_thrice(_ok));
      expect(run.calls, 1);
      expect(run.outcome.response!.data, {'ok': true});
    });
  });

  group('which failures are retried', () {
    for (final type in [
      DioExceptionType.connectionError,
      DioExceptionType.connectionTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.sendTimeout,
    ]) {
      test('${type.name} is retried', () {
        expect(sendOnce(_thrice(ScriptedAnswer.error(type))).calls, 3);
      });
    }

    for (final type in [
      DioExceptionType.badCertificate,
      DioExceptionType.cancel,
      DioExceptionType.unknown,
      DioExceptionType.transformTimeout,
    ]) {
      test('${type.name} is not retried', () {
        expect(sendOnce(_thrice(ScriptedAnswer.error(type))).calls, 1);
      });
    }

    test('an unknown error that wraps an HttpException or a SocketException '
        'is retried', () {
      // dio reports a connection that breaks after the request went out as
      // `unknown`, with dart:io's error inside: a peer that resets, or one
      // that hangs up in the middle of the body.
      for (final Object broken in <Object>[
        const HttpException('Connection reset by peer'),
        const HttpException('Connection closed while receiving data'),
        const SocketException('Connection reset by peer'),
      ]) {
        final run = sendRaw([broken, broken, broken]);
        expect(run.calls, 3, reason: '$broken');
        expect(run.outcome.error.type, DioExceptionType.unknown);
        expect(run.outcome.error.error, broken);
      }
    });

    // 1H's Ruling 35 (b): a reset is an outage, and the method still decides.
    test('a POST whose connection resets is not retried; one marked '
        'SkyNetExtra.idempotent is', () {
      const reset = HttpException('Connection reset by peer');
      final post = sendRaw([reset, reset, reset], method: 'POST');
      expect(post.calls, 1);
      expect(post.outcome.error.error, reset);
      final idempotent = sendRaw(
        [reset, reset, reset],
        method: 'POST',
        extra: {SkyNetExtra.idempotent: true},
      );
      expect(idempotent.calls, 3);
      expect(idempotent.outcome.error.error, reset);
    });

    test('a connection reset once gets the answer of the retry', () {
      final run = sendRaw(
        [const HttpException('Connection reset by peer')],
        then: [_ok],
      );
      expect(run.calls, 2);
      expect(run.outcome.response?.data, {'ok': true});
    });

    test('a redirect loop or limit is never retried', () {
      // A RedirectException is an HttpException, but it is the server's
      // answer, not a broken connection.
      for (final redirect in const [
        RedirectException('Redirect loop detected', []),
        RedirectException('Redirect limit exceeded', []),
      ]) {
        final run = sendRaw([redirect, redirect, redirect]);
        expect(run.calls, 1, reason: redirect.message);
        expect(run.outcome.error.type, DioExceptionType.unknown);
        expect(run.outcome.error.error, redirect);
      }
    });

    test('an unknown error that is not a broken connection is not retried', () {
      for (final Object other in <Object>[
        const FormatException('not JSON'),
        const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
        StateError('a bug'),
      ]) {
        final run = sendRaw([other, other, other]);
        expect(run.calls, 1, reason: '$other');
        expect(run.outcome.error.error, other);
      }
    });

    for (final code in [408, 429, 500, 502, 503, 504]) {
      test('a $code is retried', () {
        final run = sendOnce(_thrice(_status(code)));
        expect(run.calls, 3);
        expect(run.outcome.error.response?.statusCode, code);
      });
    }

    test('404 and 401 are not retried', () {
      for (final code in [404, 401]) {
        final run = sendOnce(_thrice(_status(code)));
        expect(run.calls, 1, reason: '$code');
        expect(run.outcome.error.response?.statusCode, code);
      }
    });

    test('no other status outside the policy is retried', () {
      for (final code in [304, 400, 403, 410, 422, 501, 505]) {
        expect(sendOnce(_thrice(_status(code))).calls, 1, reason: '$code');
      }
    });

    test('the statuses are the policy\'s', () {
      const policy = RetryPolicy(statuses: {418});
      expect(sendOnce(_thrice(_status(418)), policy: policy).calls, 3);
      expect(sendOnce(_thrice(_status(503)), policy: policy).calls, 1);
    });

    test('a response carrying cf-mitigated is left to the clearance hook', () {
      final run = sendOnce(
        _thrice(
          _status(
            503,
            headers: {
              'cf-mitigated': ['challenge'],
            },
          ),
        ),
      );
      expect(run.calls, 1);
      expect(run.outcome.error.response?.statusCode, 503);
      expect(
        run.outcome.error.response?.headers.value('cf-mitigated'),
        'challenge',
        reason: 'the response reaches the clearance hook unchanged',
      );
    });

    test('cf-mitigated stops every retryable status, whatever its value or '
        'the case of its name', () {
      for (final code in [408, 429, 500, 502, 503, 504]) {
        for (final header in [
          {
            'cf-mitigated': ['challenge'],
          },
          {
            'CF-Mitigated': ['anything-else'],
          },
        ]) {
          expect(
            sendOnce(_thrice(_status(code, headers: header))).calls,
            1,
            reason: '$code $header',
          );
        }
      }
    });
  });

  group('how long it waits', () {
    test('the wait is the policy back-off, doubling', () {
      fakeAsync((async) {
        final scripted = ScriptedAdapter()
          ..enqueue(_connectionError)
          ..enqueue(_connectionError)
          ..enqueue(_connectionError)
          ..enqueue(_ok);
        final client = clientOver(
          scripted,
          policy: const RetryPolicy(maxRetries: 3),
        );
        final outcome = _start(client.get<dynamic>('/x'));
        // Retries leave at 500 ms, then 1500 ms, then 3500 ms.
        async.elapse(_ms(499));
        expect(scripted.calls, hasLength(1));
        async.elapse(_ms(1));
        expect(scripted.calls, hasLength(2));
        async.elapse(_ms(999));
        expect(scripted.calls, hasLength(2));
        async.elapse(_ms(1));
        expect(scripted.calls, hasLength(3));
        async.elapse(_ms(1999));
        expect(scripted.calls, hasLength(3));
        async.elapse(_ms(1));
        expect(scripted.calls, hasLength(4));
        async.flushMicrotasks();
        expect(outcome.response!.data, {'ok': true});
      });
    });

    test('the wait follows the random the interceptor was given', () {
      fakeAsync((async) {
        final scripted = ScriptedAdapter()
          ..enqueue(_connectionError)
          ..enqueue(_ok);
        _start(clientOver(scripted, random: () => 0).get<dynamic>('/x'));
        async.elapse(_ms(399));
        expect(scripted.calls, hasLength(1));
        async.elapse(_ms(1));
        expect(scripted.calls, hasLength(2), reason: '400 ms, the shortest');
      });
    });

    test('without a random of its own the wait stays inside the jitter '
        'band', () {
      fakeAsync((async) {
        final scripted = ScriptedAdapter()
          ..enqueue(_connectionError)
          ..enqueue(_ok);
        _start(clientOver(scripted, random: null).get<dynamic>('/x'));
        async.elapse(_ms(399));
        expect(scripted.calls, hasLength(1), reason: 'never under 400 ms');
        async.elapse(_ms(201));
        expect(scripted.calls, hasLength(2), reason: 'always under 600 ms');
      });
    });

    test('503 with Retry-After: 3 waits 3 s', () {
      fakeAsync((async) {
        adapter
          ..enqueue(
            _status(
              503,
              headers: {
                'retry-after': ['3'],
              },
            ),
          )
          ..enqueue(_ok);
        final outcome = _start(dio.get<dynamic>('/x'));
        async.elapse(_ms(2999));
        expect(adapter.calls, hasLength(1), reason: 'not after the back-off');
        async.elapse(_ms(1));
        expect(adapter.calls, hasLength(2));
        async.flushMicrotasks();
        expect(outcome.response!.data, {'ok': true});
      });
    });

    test('Retry-After as an HTTP date is honoured', () {
      fakeAsync((async) {
        final inTwoSeconds = HttpDate.format(clock.now().add(_secs(2)));
        adapter
          ..enqueue(
            _status(
              503,
              headers: {
                'Retry-After': [inTwoSeconds],
              },
            ),
          )
          ..enqueue(_ok);
        final outcome = _start(dio.get<dynamic>('/x'));
        async.elapse(_ms(1999));
        expect(adapter.calls, hasLength(1));
        async.elapse(_ms(1));
        expect(adapter.calls, hasLength(2));
        async.flushMicrotasks();
        expect(outcome.response!.data, {'ok': true});
      }, initialTime: DateTime.utc(2026, 5, 4, 12));
    });

    test('Retry-After longer than 10 s is not retried', () {
      final run = sendOnce(
        _thrice(
          _status(
            503,
            headers: {
              'retry-after': ['11'],
            },
          ),
        ),
      );
      expect(run.calls, 1);
      expect(run.outcome.error.response?.statusCode, 503);
    });

    test('a 429 that asks for a long wait is not retried', () {
      final run = sendOnce(
        _thrice(
          _status(
            429,
            headers: {
              'retry-after': ['30'],
            },
          ),
        ),
      );
      expect(run.calls, 1);
    });

    test('a Retry-After of exactly 10 s is honoured', () {
      fakeAsync((async) {
        adapter
          ..enqueue(
            _status(
              503,
              headers: {
                'retry-after': ['10'],
              },
            ),
          )
          ..enqueue(_ok);
        _start(dio.get<dynamic>('/x'));
        async.elapse(_ms(9999));
        expect(adapter.calls, hasLength(1));
        async.elapse(_ms(1));
        expect(adapter.calls, hasLength(2));
      });
    });

    test('the cap is the policy\'s maxRetryAfter', () {
      const policy = RetryPolicy(maxRetryAfter: Duration(seconds: 1));
      ScriptedAnswer askFor(int seconds) => _status(
        503,
        headers: {
          'retry-after': ['$seconds'],
        },
      );
      expect(sendOnce(_thrice(askFor(2)), policy: policy).calls, 1);
      expect(sendOnce([askFor(1), _ok], policy: policy).calls, 2);
    });

    test('an HTTP date more than 10 s ahead is not retried', () {
      fakeAsync((async) {
        adapter.enqueue(
          _status(
            503,
            headers: {
              'retry-after': [HttpDate.format(clock.now().add(_secs(11)))],
            },
          ),
        );
        _start(dio.get<dynamic>('/x'));
        async.elapse(const Duration(minutes: 1));
        expect(adapter.calls, hasLength(1));
      }, initialTime: DateTime.utc(2026, 5, 4, 12));
    });

    test('a Retry-After of 0, or a date already past, retries at once', () {
      fakeAsync((async) {
        final past = HttpDate.format(clock.now().subtract(_secs(30)));
        for (final value in ['0', past]) {
          final scripted = ScriptedAdapter()
            ..enqueue(
              _status(
                503,
                headers: {
                  'retry-after': [value],
                },
              ),
            )
            ..enqueue(_ok);
          final outcome = _start(clientOver(scripted).get<dynamic>('/x'));
          async.elapse(Duration.zero);
          expect(scripted.calls, hasLength(2), reason: value);
          async.flushMicrotasks();
          expect(outcome.response!.data, {'ok': true}, reason: value);
        }
      }, initialTime: DateTime.utc(2026, 5, 4, 12));
    });

    for (final value in ['soon', '', '-1', '1.5', '3 seconds', 'Sun Nov ']) {
      test('an unreadable Retry-After ("$value") falls back to the '
          'back-off', () {
        fakeAsync((async) {
          final scripted = ScriptedAdapter()
            ..enqueue(
              _status(
                503,
                headers: {
                  'retry-after': [value],
                },
              ),
            )
            ..enqueue(_ok);
          final outcome = _start(clientOver(scripted).get<dynamic>('/x'));
          async.elapse(_ms(499));
          expect(scripted.calls, hasLength(1));
          async.elapse(_ms(1));
          expect(scripted.calls, hasLength(2), reason: 'after 500 ms');
          async.flushMicrotasks();
          expect(outcome.response!.data, {'ok': true});
        });
      });
    }

    // A Duration counts microseconds in 64 bits: 18446744073710 s wraps round
    // to 0.448 s, and 99999999999999999999 does not fit an int at all.
    for (final value in ['18446744073710', '99999999999999999999']) {
      test('a Retry-After of $value s is a long wait, not a wrap-around', () {
        final run = sendOnce(
          _thrice(
            _status(
              503,
              headers: {
                'retry-after': [value],
              },
            ),
          ),
        );
        expect(run.calls, 1);
      });
    }

    test('Retry-After is read from each failed attempt', () {
      final run = sendOnce([
        _status(
          503,
          headers: {
            'retry-after': ['3'],
          },
        ),
        _status(
          503,
          headers: {
            'retry-after': ['11'],
          },
        ),
        _ok,
      ]);
      expect(run.calls, 2, reason: 'the second answer asks for too long');
      expect(run.outcome.error.response?.statusCode, 503);
    });
  });

  group('how many times', () {
    test('maxRetries bounds the retries', () {
      expect(
        sendOnce([
          ..._thrice(_connectionError),
          _connectionError,
        ], policy: const RetryPolicy(maxRetries: 3)).calls,
        4,
      );
      expect(
        sendOnce(
          _thrice(_connectionError),
          policy: const RetryPolicy(maxRetries: 1),
        ).calls,
        2,
      );
      expect(
        sendOnce(_thrice(_connectionError), policy: RetryPolicy.none).calls,
        1,
      );
    });

    test('the error that reaches the caller is the last attempt\'s', () {
      final run = sendOnce([_status(503), _status(503), _status(502)]);
      expect(run.calls, 3);
      expect(run.outcome.error.response?.statusCode, 502);
      expect(run.outcome.error.requestOptions.extra[SkyNetExtra.attempt], 2);
    });

    test('a retry that succeeds resolves the request with its response', () {
      final run = sendOnce([_connectionError, _status(503), _ok]);
      expect(run.calls, 3);
      expect(run.outcome.failure, isNull);
      expect(run.outcome.response!.statusCode, 200);
      expect(run.outcome.response!.data, {'ok': true});
      expect(
        run.outcome.response!.requestOptions.extra[SkyNetExtra.attempt],
        2,
      );
    });
  });

  group('what the retry sends', () {
    test('the retried request keeps the cancel token and records the '
        'attempt', () {
      fakeAsync((async) {
        final token = CancelToken();
        adapter
          ..enqueue(_connectionError)
          ..enqueue(_connectionError)
          ..enqueue(_ok);
        _start(dio.get<dynamic>('/x', cancelToken: token));
        async.elapse(_secs(2));
        expect(adapter.calls, hasLength(3));
        expect(
          adapter.calls[0].extra.containsKey(SkyNetExtra.attempt),
          isFalse,
          reason: 'the first send is not a retry',
        );
        expect(adapter.calls[1].extra[SkyNetExtra.attempt], 1);
        expect(adapter.calls[2].extra[SkyNetExtra.attempt], 2);
        expect(adapter.calls.map((c) => c.cancelToken), everyElement(token));
      });
    });

    test('is the same request: method, address, headers, body and extra', () {
      fakeAsync((async) {
        adapter
          ..enqueue(_connectionError)
          ..enqueue(_ok);
        _start(
          dio.put<dynamic>(
            '/x',
            queryParameters: {'q': '1'},
            data: {'k': 'v'},
            options: Options(
              headers: {'X-Seen': 'a'},
              extra: {'keep': 'me'},
              responseType: ResponseType.plain,
            ),
          ),
        );
        async.elapse(_secs(2));
        expect(adapter.calls, hasLength(2));
        final first = adapter.calls[0];
        final second = adapter.calls[1];
        expect(second, isNot(same(first)));
        expect(second.method, 'PUT');
        expect(second.uri, first.uri);
        expect(second.uri.queryParameters, {'q': '1'});
        expect(second.headers['X-Seen'], 'a');
        expect(second.data, {'k': 'v'});
        expect(second.extra['keep'], 'me');
        expect(second.responseType, ResponseType.plain);
      });
    });

    test('goes through the other interceptors again', () {
      fakeAsync((async) {
        final seen = <Object?>[];
        final counter = InterceptorsWrapper(
          onRequest: (options, handler) {
            seen.add(options.extra[SkyNetExtra.attempt]);
            handler.next(options);
          },
        );
        final scripted = ScriptedAdapter()
          ..enqueue(_connectionError)
          ..enqueue(_connectionError)
          ..enqueue(_ok);
        _start(clientOver(scripted, before: [counter]).get<dynamic>('/x'));
        async.elapse(_secs(2));
        expect(scripted.calls, hasLength(3));
        expect(seen, [null, 1, 2], reason: 'once per send, retries included');
      });
    });
  });

  group('cancelling', () {
    test('cancelling during the backoff sends no further request', () {
      fakeAsync((async) {
        adapter
          ..enqueue(_connectionError)
          ..enqueue(_ok);
        final token = CancelToken();
        final outcome = _start(dio.get<dynamic>('/x', cancelToken: token));
        async.elapse(_ms(200));
        token.cancel();
        async.elapse(_secs(5));
        expect(adapter.calls, hasLength(1));
        expect(outcome.error.type, DioExceptionType.cancel);
      });
    });

    // Dio answers a cancelled request with a cancel error whatever an
    // interceptor does, and never sends it. These two call `onError` directly,
    // with a handler that records what it did, to see what that hides.

    test('cancelled during the backoff, it passes the original error on and '
        'does not send the request again', () {
      fakeAsync((async) {
        final token = CancelToken();
        final error = _connectionErrorFor(token);
        final handler = _SpyHandler();
        unawaited(
          RetryInterceptor(dio: dio, random: _middle).onError(error, handler),
        );
        async.elapse(_ms(200));
        token.cancel();
        async.elapse(_secs(5));
        expect(handler.passedOn, [same(error)]);
        expect(handler.resolved, isEmpty);
        expect(adapter.calls, isEmpty);
      });
    });

    test('already cancelled when its error arrives, it passes the error on '
        'at once and waits for nothing', () {
      fakeAsync((async) {
        final token = CancelToken()..cancel();
        final error = _connectionErrorFor(token);
        final handler = _SpyHandler();
        unawaited(
          RetryInterceptor(dio: dio, random: _middle).onError(error, handler),
        );
        expect(handler.passedOn, [same(error)]);
        expect(async.nonPeriodicTimerCount, 0, reason: 'no back-off started');
        async.elapse(_secs(5));
        expect(handler.resolved, isEmpty);
        expect(adapter.calls, isEmpty);
      });
    });

    test('cancelling a retry in flight ends the request and sends nothing '
        'more', () {
      fakeAsync((async) {
        adapter
          ..enqueue(_connectionError)
          ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()))
          ..enqueue(_ok);
        final token = CancelToken();
        final outcome = _start(dio.get<dynamic>('/x', cancelToken: token));
        async.elapse(_ms(600));
        expect(adapter.calls, hasLength(2), reason: 'the retry is in flight');
        token.cancel();
        async.elapse(_secs(30));
        expect(adapter.calls, hasLength(2));
        expect(adapter.cancels, 1);
        expect(outcome.error.type, DioExceptionType.cancel);
      });
    });
  });
}
