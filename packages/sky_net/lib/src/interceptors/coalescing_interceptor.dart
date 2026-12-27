import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:meta/meta.dart';

import '../cache/http_cache_policy.dart';
import '../config/sky_net_extra.dart';

/// Lets identical GET requests that are in flight together share one network
/// call.
///
/// The first request of its kind starts the call. An identical request that
/// arrives before the call ends joins it instead of sending its own. Two
/// requests are identical when they have the same method, the same address
/// (`RequestOptions.uri`), the same headers (names compared without regard to
/// case, values exactly) and the same `followRedirects` and `maxRedirects`,
/// and when their cache policies ask past the same moment
/// ([HttpCachePolicy.notBefore]), or past none, and agree on whether an old
/// copy may stand in for a failure ([HttpCachePolicy.staleIfError]). So a
/// refresh by hand never takes the answer of a call that was on its way before
/// it, while the requests of one refresh share theirs; and one that wants a
/// new answer or none never gets an old copy that another asked for, nor the
/// other its failure.
///
/// These requests are never shared, and go on through the other interceptors
/// as they are:
///
/// * any method but GET;
/// * a request with a body, one that asks for `ResponseType.stream` and one
///   with an `onReceiveProgress`;
/// * a request marked [SkyNetExtra.noCoalesce];
/// * a request marked [SkyNetExtra.internal]. That is the call this class
///   starts itself, and anything that repeats it, such as a retry.
///
/// Every request, the one that started the call included, is a waiter, and
/// each waiter is answered for itself:
///
/// * The call reads the body as bytes. When the call ends, each waiter decodes
///   a copy of those bytes with `Dio.transformer`, for its own response type,
///   `responseDecoder` and `receiveDataWhenStatusError`. No two waiters see the
///   same decoded value, the same list of bytes, the same headers or the same
///   `Response.extra`, so one screen changing its JSON cannot change another's.
/// * Each waiter applies its own `validateStatus` to the status of the answer.
///   One may accept a 404 that another turns into a `DioException`. That
///   includes a non-2xx answer that an interceptor behind this one resolved,
///   such as a bot-check page the clearance gate could not solve: dio never
///   judges a resolved response again, but each waiter judges its copy.
/// * Every response and every `DioException` carries that waiter's own
///   `RequestOptions`. What an interceptor behind this one changes on the
///   shared request, such as a `Cookie` header, shows on the shared request
///   only.
/// * A waiter that joined a call another request had started gets
///   [SkyNetExtra.coalesced] set on its response. The request that started the
///   call is not marked: its answer is what it would have been alone.
///
/// A waiter is answered with the handler's `resolve` or `reject` and without
/// calling the following interceptors: they have run on the shared call, once,
/// and run on nothing else.
///
/// The shared call is the first waiter's request sent again with
/// `ResponseType.bytes`, [SkyNetExtra.internal] and a cancel token of its own,
/// through `Dio.fetch` on the client given to the constructor. So the
/// interceptors added after this one, such as the HTTP cache, the clearance
/// gate, retry and stale-if-error, see it as they would see a GET of the first
/// waiter, and run on it once. It keeps that waiter's headers, timeouts,
/// `extra` and `validateStatus`: a status that waiter would not accept reaches
/// the interceptors as an error, so that retry and the cache can act on it.
/// Waiters that accept more still get the response they accept, because the
/// call always reads the body of a refused status. Add this interceptor first,
/// ahead of every interceptor that should see the call only once.
///
/// Cancelling is per waiter. A waiter whose own token is cancelled fails with a
/// cancel error at once, and nobody else is affected. The shared call is
/// cancelled only when every waiter has cancelled, so a screen that goes away
/// never stops a load another screen still waits for. A waiter without a token
/// can never cancel, and keeps the call alive.
///
/// An answer keeps the shapes the transformer gives: an empty body without a
/// JSON content type stays `''`. Dio turns an empty `String` into `null` only
/// inside its own dispatch, for a typed `T`, which an interceptor cannot
/// reach. A caller of an endpoint that may answer with no body should ask for
/// `<void>` or `<dynamic>`; one that asks for a `Map` or a `List` gets a
/// `DioException` when the body is empty and unlabelled.
class CoalescingInterceptor extends Interceptor {
  /// Creates an interceptor for [dio], the client it is added to.
  CoalescingInterceptor({required this._dio});

  final Dio _dio;

  /// The calls that can still be joined, by request key. A call is listed from
  /// the moment its first request arrives until the network answer is in or
  /// every request on it has cancelled.
  final Map<String, _Flight> _flights = {};

  /// How many network calls are in flight and can be joined.
  @visibleForTesting
  int get inFlight => _flights.length;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!_isShareable(options)) {
      handler.next(options);
      return;
    }
    final token = options.cancelToken;
    if (token != null && token.isCancelled) {
      // There is nothing to join or start for a request that is over.
      handler.reject(_cancelErrorFor(options), false);
      return;
    }
    final key = _keyOf(options);
    final running = _flights[key];
    final flight = running ?? _Flight(key);
    final waiter = _Waiter(options, handler, flight, joined: running != null);
    flight.waiters.add(waiter);
    if (token != null) {
      unawaited(token.whenCancel.then<void>((_) => _cancel(waiter)));
    }
    if (running == null) {
      _flights[key] = flight;
      unawaited(_run(flight, options));
    }
  }

  /// Makes the network call for [flight], then answers every waiter that is
  /// still waiting. [first] is the request that started it.
  Future<void> _run(_Flight flight, RequestOptions first) async {
    final shared = first.copyWith(
      responseType: ResponseType.bytes,
      cancelToken: flight.token,
      // A waiter that wants the body of a refused status gets it, whatever the
      // first one asked for.
      receiveDataWhenStatusError: true,
      extra: {...first.extra, SkyNetExtra.internal: true},
    );
    flight.token.requestOptions = shared;
    final ended = await _send(shared);
    // The call is over. A request that comes while the waiters decode starts a
    // new one. The call may have been dropped already, with the next one for
    // the same key in its place.
    flight.done = true;
    if (identical(_flights[flight.key], flight)) {
      _flights.remove(flight.key);
    }
    for (final waiter in flight.waiters) {
      unawaited(_answer(waiter, ended));
    }
  }

  /// Sends [shared] through the client and says how it ended.
  Future<_Ended> _send(RequestOptions shared) async {
    try {
      return _Answered(await _dio.fetch<dynamic>(shared));
    } on DioException catch (e) {
      final response = e.response;
      // A status the first waiter refused is still an answer for the others.
      if (e.type == DioExceptionType.badResponse && response != null) {
        return _Answered(response);
      }
      return _Failed(e);
    } on Object catch (e, s) {
      // Dio gives every failure as a DioException. This keeps a client that
      // does not from leaving the waiters hanging.
      return _Failed(
        DioException(requestOptions: shared, error: e, stackTrace: s),
      );
    }
  }

  /// Answers [waiter] from [ended], unless it has cancelled by then.
  Future<void> _answer(_Waiter waiter, _Ended ended) async {
    final options = waiter.options;
    if (options == null) {
      return;
    }
    final Response<dynamic> response;
    try {
      response = await _responseFor(options, ended, joined: waiter.joined);
    } on DioException catch (e) {
      waiter.settle()?.handler.reject(e, false);
      return;
    } on Object catch (e, s) {
      waiter.settle()?.handler.reject(
        DioException(requestOptions: options, error: e, stackTrace: s),
        false,
      );
      return;
    }
    // Null when the waiter cancelled while its copy was being decoded.
    waiter.settle()?.handler.resolve(response, false);
  }

  /// The response [options] gets from [ended], or the error it fails with.
  Future<Response<dynamic>> _responseFor(
    RequestOptions options,
    _Ended ended, {
    required bool joined,
  }) async {
    switch (ended) {
      case _Failed(:final error):
        // Dio puts a response on a bad response only, and that case is an
        // answer, not a failure. So there is no response to give on. The stack
        // trace is left to default to the one of the waiter's own request,
        // which leads to the code that sent it. The shared call's leads here.
        throw DioException(
          requestOptions: options,
          type: error.type,
          error: error.error,
          message: error.message,
        );
      case _Answered(:final response):
        return _copyFor(options, response, joined: joined);
    }
  }

  /// A response to [options] that is [shared] made over: the same answer, but
  /// with nothing in it that another waiter can reach.
  Future<Response<dynamic>> _copyFor(
    RequestOptions options,
    Response<dynamic> shared, {
    required bool joined,
  }) async {
    final status = shared.statusCode;
    final accepted = options.validateStatus(status);
    final headers = Headers.fromMap({
      for (final MapEntry(:key, :value) in shared.headers.map.entries)
        key: List<String>.of(value),
    }, preserveHeaderCase: options.preserveHeaderCase);
    final extra = <String, dynamic>{
      ...shared.extra,
      if (joined) SkyNetExtra.coalesced: true,
    };
    final redirects = List<RedirectRecord>.of(shared.redirects);
    Object? data;
    // As dio does it: the body is read for an accepted status, and for a
    // refused one only if the request wants it.
    if (accepted || options.receiveDataWhenStatusError) {
      final body =
          ResponseBody.fromBytes(
              _bytesOf(shared.data),
              status ?? 0,
              statusMessage: shared.statusMessage,
              isRedirect: shared.isRedirect,
              headers: headers.map,
            )
            ..redirects = redirects
            ..extra = extra;
      data = await _dio.transformer.transformResponse(options, body);
    }
    final response = Response<dynamic>(
      data: data,
      requestOptions: options,
      statusCode: status,
      statusMessage: shared.statusMessage,
      isRedirect: shared.isRedirect,
      redirects: redirects,
      extra: extra,
      headers: headers,
    );
    if (!accepted) {
      throw DioException.badResponse(
        statusCode: status ?? 0,
        requestOptions: options,
        response: response,
      );
    }
    return response;
  }

  /// Fails [waiter] with a cancel error now, and cancels the call if nobody
  /// is left to want it.
  void _cancel(_Waiter waiter) {
    final settled = waiter.settle();
    if (settled == null) {
      // It was answered before its token was cancelled.
      return;
    }
    final (:options, :handler, :flight) = settled;
    flight.waiters.remove(waiter);
    handler.reject(_cancelErrorFor(options), false);
    if (flight.done || flight.waiters.isNotEmpty) {
      return;
    }
    // Every waiter has cancelled. The call is dropped from the list now, so
    // that a request that comes next starts a call of its own instead of
    // joining one that is being cancelled. (A call that is not over and has a
    // waiter is the one listed under its key.)
    _flights.remove(flight.key);
    flight.token.cancel('Every request waiting for this call was cancelled.');
  }
}

/// Whether the request in [options] may share a network call.
bool _isShareable(RequestOptions options) =>
    options.method == 'GET' &&
    options.data == null &&
    options.onReceiveProgress == null &&
    options.responseType != ResponseType.stream &&
    options.extra[SkyNetExtra.noCoalesce] != true &&
    options.extra[SkyNetExtra.internal] != true;

/// What makes two requests identical: see [CoalescingInterceptor].
///
/// It is encoded as JSON so that no value can run into the next one.
String _keyOf(RequestOptions options) {
  final policy = options.extra[SkyNetExtra.cache];
  final headers = [
    for (final MapEntry(:key, :value) in options.headers.entries)
      '${key.toLowerCase()}:$value',
  ]..sort();
  return jsonEncode([
    options.method,
    options.uri.toString(),
    headers,
    options.followRedirects,
    options.maxRedirects,
    policy is HttpCachePolicy ? policy.notBefore?.millisecondsSinceEpoch : null,
    policy is HttpCachePolicy && !policy.staleIfError,
  ]);
}

/// The error a waiter is rejected with when its own token is cancelled: a
/// cancel error that carries [options], the waiter's own.
///
/// A caller does not get it. dio listens to the request's token too, from
/// before this interceptor sees the request, so its listener runs first, and
/// the caller gets the token's own cancel error, with whatever options the
/// token last saw. This rejection settles the waiter's handler, which dio no
/// longer reads.
DioException _cancelErrorFor(RequestOptions options) {
  final cause = options.cancelToken?.cancelError;
  return DioException.requestCancelled(
    requestOptions: options,
    reason: cause?.error,
    stackTrace: cause?.stackTrace,
  );
}

/// A copy of [data], the body of the shared call, as bytes that one waiter owns.
///
/// The transformer returns the bytes it is given for `ResponseType.bytes`, and
/// a decoder may be handed them, so a waiter never gets the shared list.
Uint8List _bytesOf(Object? data) => switch (data) {
  null => Uint8List(0),
  final List<int> bytes => Uint8List.fromList(bytes),
  _ => throw StateError(
    'The shared call asked for bytes and got a ${data.runtimeType}.',
  ),
};

/// One network call, and the requests that wait for it.
final class _Flight {
  _Flight(this.key);

  final String key;

  /// The token of the network call. It is cancelled when every waiter has.
  final CancelToken token = CancelToken();

  /// The requests that wait for the call, in the order they came. One that
  /// cancels leaves the list.
  final List<_Waiter> waiters = [];

  /// Whether the network call has ended, with an answer or with an error.
  bool done = false;
}

/// What a [_Waiter] holds until it is answered or cancelled.
typedef _Pending = ({
  RequestOptions options,
  RequestInterceptorHandler handler,
  _Flight flight,
});

/// One request that waits for a [_Flight].
final class _Waiter {
  _Waiter(
    RequestOptions options,
    RequestInterceptorHandler handler,
    _Flight flight, {
    required this.joined,
  }) : _pending = (options: options, handler: handler, flight: flight);

  /// Whether the request joined a call that another request had started.
  final bool joined;

  // Cleared as soon as the waiter is answered or cancelled. A token that
  // outlives its requests, such as one tied to a screen, keeps the listener
  // that points here; it must not keep the response with it.
  _Pending? _pending;

  /// The request, or `null` once the waiter is answered or has cancelled.
  RequestOptions? get options => _pending?.options;

  /// Takes what the waiter holds, for its one answer, or `null` if it has been
  /// answered or has cancelled already.
  _Pending? settle() {
    final pending = _pending;
    _pending = null;
    return pending;
  }
}

/// How a network call ended.
sealed class _Ended {
  const _Ended();
}

/// With a response. That includes a bad response, which carries the answer of
/// a status the first waiter refused.
final class _Answered extends _Ended {
  const _Answered(this.response);

  final Response<dynamic> response;
}

/// With an error that is no answer: a broken connection, a timeout, a cancel.
final class _Failed extends _Ended {
  const _Failed(this.error);

  final DioException error;
}
