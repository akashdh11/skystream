import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../config/sky_http_config.dart';
import '../config/sky_net_extra.dart';
import '../outage.dart';
import 'retry_after.dart';

/// The methods that are safe to send twice: a repeat leaves the server as the
/// first send did (RFC 9110, section 9.2.2).
const Set<String> _repeatableMethods = {
  'GET',
  'HEAD',
  'OPTIONS',
  'PUT',
  'DELETE',
  'TRACE',
};

/// Sends a failed request again when that is safe and worth doing.
///
/// A request is sent again only if all of these hold:
///
/// * [SkyNetExtra.noRetry] is not set on it. That wins over everything else.
/// * It is safe to send twice: its method is GET, HEAD, OPTIONS, PUT, DELETE
///   or TRACE, or the caller marked it [SkyNetExtra.idempotent]. A POST or
///   PATCH without the mark is never repeated, so that a request with a side
///   effect, such as a scrobble, is not sent twice. Its body can also be sent
///   again: a `Stream` or a `FormData` cannot, because it can be read only
///   once.
/// * It failed in a way that another try may cure: a connection error, a
///   connect, send or receive timeout, a connection that broke after the
///   request went out, or a response whose status is in
///   [RetryPolicy.statuses]. dio reports a broken connection as `unknown`,
///   with a `SocketException` or an `HttpException` inside, such as a peer
///   that reset it. A `RedirectException` is not one: a redirect loop or limit
///   is the server's answer, and another try gets it again.
///   `StaleIfErrorInterceptor` counts the same failures as outages: the two
///   share one rule.
/// * The response does not carry `cf-mitigated`. That is a bot-check
///   challenge, which belongs to the clearance hook: repeating the request
///   would only fight it.
/// * The response does not ask for a longer wait than
///   [RetryPolicy.maxRetryAfter]. A server that does gets no retry at all, so
///   that a screen is not held for it.
/// * Fewer than [RetryPolicy.maxRetries] retries have been made, and the
///   request has not been cancelled.
///
/// The wait is the response's `Retry-After`, in seconds or as an HTTP date
/// measured against `clock.now()` (see [retryAfterOfResponse]), and otherwise
/// [RetryPolicy.backoff]. A `Retry-After` that cannot be read is treated as
/// absent.
///
/// The retry is sent with [Dio.fetch] on the client given to the constructor,
/// so it goes through every interceptor again, with the same cancel token and
/// with [SkyNetExtra.attempt] counting the retry in its `extra`. A retry that
/// succeeds resolves the original request. When the last retry fails, its
/// error is the one the caller gets.
///
/// That fetch is untyped, `fetch<dynamic>`, so the answer of a retry keeps the
/// transformer's shapes: an empty 2xx body without a JSON content type is
/// `''`. Dio turns that into `null` only inside its own dispatch of a typed
/// request, which an interceptor cannot reach. So for a caller that asks for
/// a `Map` or a `List`, the `''` fails the cast: the request fails with a
/// `DioException` whose error is a `TypeError`, where without a retry the
/// caller would have got `null`.
/// Ask for `<void>` or `<dynamic>` from an endpoint that may answer with no
/// body.
///
/// Dio runs the error handlers of a failed request in the order the
/// interceptors were added, so those added before this one see the failure
/// first and may settle it, and those added after it see only what it passes
/// on. The order is `CoalescingInterceptor`, `HttpCacheInterceptor`, the
/// clearance gate, this interceptor, `HttpCacheWriteInterceptor`,
/// `StaleIfErrorInterceptor`: the cache settles a 304 and the gate a bot check
/// before retry looks, and a stored answer stands in for a failure only after
/// every retry has had its turn.
///
/// Time comes from `clock.now()` and `Future.delayed` only, so `fakeAsync`
/// drives it in tests.
class RetryInterceptor extends Interceptor {
  /// Creates an interceptor for [dio], the client it is added to, that retries
  /// as [policy] says.
  ///
  /// [random] gives a number from 0 up to but not including 1 for the jitter
  /// in [RetryPolicy.backoff]. It defaults to a `Random`'s `nextDouble`; tests
  /// pass a fixed one to get exact waits.
  RetryInterceptor({
    required this._dio,
    this._policy = const RetryPolicy(),
    double Function()? random,
  }) : _random = random ?? math.Random().nextDouble;

  final Dio _dio;
  final RetryPolicy _policy;
  final double Function() _random;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final attempt = _attemptOf(options);
    final wait = _waitBeforeRetry(err, attempt);
    if (wait == null) {
      handler.next(err);
      return;
    }
    await Future<void>.delayed(wait);
    if (_isCancelled(options)) {
      // The caller has been told already. Send nothing more.
      handler.next(err);
      return;
    }
    final Response<dynamic> response;
    try {
      response = await _dio.fetch<dynamic>(
        options.copyWith(
          extra: {...options.extra, SkyNetExtra.attempt: attempt + 1},
        ),
      );
    } on DioException catch (failure) {
      handler.next(failure);
      return;
    }
    handler.resolve(response);
  }

  /// How long to wait before sending [err]'s request again, or `null` if it
  /// is not to be sent again.
  Duration? _waitBeforeRetry(DioException err, int attempt) {
    final options = err.requestOptions;
    if (options.extra[SkyNetExtra.noRetry] == true) {
      return null;
    }
    final response = err.response;
    if (response?.headers['cf-mitigated'] != null) {
      return null;
    }
    if (!_canBeRepeated(options) ||
        !_isTransient(err) ||
        attempt >= _policy.maxRetries ||
        _isCancelled(options)) {
      return null;
    }
    final retryAfter = retryAfterOfResponse(response);
    if (retryAfter == null) {
      return _policy.backoff(attempt, _random());
    }
    return retryAfter > _policy.maxRetryAfter ? null : retryAfter;
  }

  /// Whether [err] is a failure another try may cure: an outage (see
  /// [isTransientOutage]), or a response whose status is in the policy.
  bool _isTransient(DioException err) =>
      isTransientOutage(err) ||
      (err.type == DioExceptionType.badResponse &&
          _policy.statuses.contains(err.response?.statusCode));
}

/// Whether the request in [options] can be sent a second time without harm.
bool _canBeRepeated(RequestOptions options) {
  final data = options.data;
  if (data is Stream || data is FormData) {
    return false;
  }
  return _repeatableMethods.contains(options.method) ||
      options.extra[SkyNetExtra.idempotent] == true;
}

/// How many retries the request in [options] has had: 0 for the first send.
int _attemptOf(RequestOptions options) {
  final attempt = options.extra[SkyNetExtra.attempt];
  return attempt is int ? attempt : 0;
}

bool _isCancelled(RequestOptions options) =>
    options.cancelToken?.isCancelled ?? false;
