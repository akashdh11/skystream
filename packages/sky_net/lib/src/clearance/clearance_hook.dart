import 'dart:async';

import 'package:dio/dio.dart';

/// What the HTTP client needs from the app's bot-check (clearance) system.
///
/// A site behind a bot check, Cloudflare's for one, lets a request through only
/// if it carries what a solved check earned: cookies, and the user agent they
/// hold under. `sky_net` solves no checks. The app does, and implements this
/// interface over its store of solved checks; [ClearanceGate] puts that into a
/// client.
abstract interface class ClearanceHook {
  /// Completes when the saved clearances are loaded. The first request waits
  /// for it, at most `SkyHttpConfig.clearanceReadyGuard`.
  ///
  /// The gate calls it once, with the first request, and never again: a call
  /// that outlasts the guard is not repeated, and the gate notes when it
  /// completes. A call that completes with an error has completed all the same.
  /// The hook is done trying, and the gate goes on to use the interceptor it
  /// has.
  Future<void> ready();

  /// The interceptor that applies clearances to [dio]'s requests; null while
  /// there is none.
  ///
  /// The gate asks only after [ready] has completed. It asks with each request
  /// and again when a response or an error comes back, until it gets one, and
  /// keeps the first it gets. So this need not give the same object twice, but
  /// should be cheap. A call that throws counts as null.
  ///
  /// Two things the interceptor must keep to, because the client's other
  /// interceptors rely on them:
  ///
  /// * A request it sends again, through [dio], carries the `extra` of the
  ///   request it repeats. `CoalescingInterceptor` marks the one network call
  ///   its requests share with `SkyNetExtra.internal`; a repeat without the
  ///   mark would join that call and wait for it, which waits for the repeat.
  /// * An answer it gives for a request of `ResponseType.bytes`, which is how
  ///   that call is made, has `List<int>` data, or none. The gate passes
  ///   answers on as they are and converts nothing. Any other data fails every
  ///   request that shares the call.
  Interceptor? interceptorFor(Dio dio);
}

/// Applies the clearance interceptor of a [ClearanceHook] to a client's
/// requests, as soon as the hook has one.
///
/// ### Why it is a gate
///
/// A client is built once and kept for the life of the process, and the app
/// loads its saved clearances in the background after launch. The client can be
/// built, and its first requests made, before the loading is done. An
/// interceptor that is added to the client when it is built is then missing for
/// good: the hook had none to give at that moment. The gate is added at build
/// time whether or not the hook has an interceptor, and finds it request by
/// request.
///
/// ### What it does
///
/// * **It waits for the hook, once.** The first request calls `hook.ready()`
///   and waits for it at most `readyGuard`, which is
///   `SkyHttpConfig.clearanceReadyGuard`. A request that comes while it waits
///   joins the wait and leaves with it. That is the only wait there is, and the
///   only call to `ready`: a hook that is slow costs the first requests the
///   guard once, not every request. The gate notes when the call completes,
///   however late, with a value or with an error.
/// * **It uses the interceptor once the hook is ready.** Until the call has
///   completed, requests go on as they are, and the interceptor sees nothing,
///   not even their responses. From then on the gate asks `hook.interceptorFor`
///   and keeps the first interceptor it gets. While the hook has none, requests
///   go on as they are. The gate asks again when a response or an error comes
///   back, because a request that went out before the hook was ready can meet a
///   bot check after.
/// * **It forwards.** `onRequest`, `onResponse` and `onError` go to the
///   interceptor with the handler dio gave the gate, so the interceptor
///   answers, replaces, repeats or fails a request exactly as if it were added
///   to the client itself, and the gate changes nothing on the request or the
///   response, `extra` included. Without an interceptor it calls `handler.next`.
///   A request that was cancelled while it waited is not forwarded: nobody
///   waits for its answer.
/// * **It never throws.** A `ready` that fails or throws counts as completed,
///   and an `interceptorFor` that throws counts as null and is asked again.
///   What the interceptor throws is not the gate's to catch: it reaches dio as
///   if the interceptor were added directly.
///
/// ### With coalescing
///
/// Add the gate after `CoalescingInterceptor` and `HttpCacheInterceptor`, and
/// before `RetryInterceptor`, `HttpCacheWriteInterceptor` and
/// `StaleIfErrorInterceptor`. Dio runs the response and error handlers in the
/// order the interceptors were added, as it runs the request handlers, so a
/// failure meets the gate before it meets retry, and an answer meets the gate
/// before the cache's write step can store it: a bot-check page the gate
/// replaces or answers with is never stored.
///
/// The network call that coalesced requests share is one request of
/// `ResponseType.bytes`, and it passes the gate once. The gate hands it to the
/// interceptor and passes on what the interceptor answers without changing it,
/// so that answer has to carry bytes (see [ClearanceHook.interceptorFor]).
///
/// A bot check that stays unsolved changes shape under coalescing. The
/// interceptor settles the refused answer into a response, whatever its status.
/// A client without coalescing hands that response to its caller. With
/// coalescing on, every request that shares the call applies its own
/// `validateStatus` to the status of the answer. So a caller with the default
/// `validateStatus` gets a `DioException` of type `badResponse` that carries
/// the check's page, and a caller that accepts the status gets the response. A
/// caller that wants the page as a response either way accepts the status with
/// `Options(validateStatus: (_) => true)`, or keeps its request out of
/// coalescing with `SkyNetExtra.noCoalesce`.
///
/// Time comes from `Future.timeout` only, so `fakeAsync` drives it in tests.
class ClearanceGate extends Interceptor {
  /// Creates a gate for [dio], the client it is added to, that applies the
  /// interceptors [hook] gives it.
  ///
  /// The first request waits for the hook to be ready at most [readyGuard].
  ClearanceGate({
    required this._hook,
    required this._dio,
    this._readyGuard = const Duration(seconds: 3),
  });

  final ClearanceHook _hook;
  final Dio _dio;
  final Duration _readyGuard;

  /// Whether the call to `hook.ready()` has completed, with a value or with an
  /// error. Only then is the hook's interceptor used.
  bool _isReady = false;

  /// Whether the one wait is over: the call completed in time, or the guard ran
  /// out. A request that comes after that does not wait.
  bool _waitIsOver = false;

  /// The one wait. The first request starts it, and every request that comes
  /// while it runs joins it.
  Future<void>? _waiting;

  /// The first interceptor the hook gave.
  Interceptor? _inner;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_waitIsOver) {
      await (_waiting ??= _waitForHook());
    }
    final inner = _interceptor();
    if (inner == null || _isCancelled(options)) {
      // For a request that was cancelled while it waited, the caller has been
      // told already. Forward nothing: the interceptor could start work, such
      // as a fetch through a page, that nobody waits for.
      handler.next(options);
      return;
    }
    await _forward(inner.onRequest, [options, handler]);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final inner = _interceptor();
    if (inner == null) {
      handler.next(response);
      return;
    }
    await _forward(inner.onResponse, [response, handler]);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final inner = _interceptor();
    if (inner == null) {
      handler.next(err);
      return;
    }
    await _forward(inner.onError, [err, handler]);
  }

  /// Makes the one call to `hook.ready()` and waits for it for at most the
  /// guard. It never fails.
  ///
  /// The call is not repeated if the guard runs out. The flag that says it has
  /// completed is set by a listener of the call itself, so it is set whenever
  /// the call completes, however late, and not only if it completes in time.
  Future<void> _waitForHook() async {
    try {
      // `Future.sync` turns a `ready` that throws into a failed future.
      final ready = Future<void>.sync(_hook.ready);
      // Added before the guard's own listener: a request that leaves because
      // the call completed finds the flag set. An error is handled here, so a
      // call that fails after the guard has run out is not left unhandled.
      unawaited(
        ready.then<void>(
          (_) => _isReady = true,
          onError: (Object _) => _isReady = true,
        ),
      );
      await ready.timeout(_readyGuard);
    } on Object {
      // Out of time, or the call failed. The request goes on without waiting
      // any more.
    } finally {
      _waitIsOver = true;
    }
  }

  /// The hook's interceptor if the hook is ready and has one by now. The first
  /// it gives is kept, and the hook is not asked again.
  Interceptor? _interceptor() {
    if (!_isReady) {
      return null;
    }
    final kept = _inner;
    if (kept != null) {
      return kept;
    }
    try {
      return _inner = _hook.interceptorFor(_dio);
    } on Object {
      // A hook that cannot say counts as one with nothing, and is asked again.
      return null;
    }
  }
}

/// Whether the request in [options] was cancelled.
bool _isCancelled(RequestOptions options) =>
    options.cancelToken?.isCancelled ?? false;

/// Calls [callback], the `onRequest`, `onResponse` or `onError` of an
/// interceptor, with [arguments], and waits for what it returns.
///
/// Those methods are declared `void`, but an override may be `async`, and then
/// the call returns a `Future` that the `void` hides. Dio waits for that
/// `Future` to learn that an interceptor failed after it returned, and hands
/// the failure to the request. So does this: a failure of the inner interceptor
/// comes out of the gate's own `Future`, and reaches the request as it would
/// from an interceptor that is added directly. `Function.apply` is the call
/// that does not stop at the `void`.
Future<void> _forward(Function callback, List<Object> arguments) async {
  final Object? returned = Function.apply(callback, arguments);
  if (returned is Future<Object?>) {
    await returned;
  }
}
