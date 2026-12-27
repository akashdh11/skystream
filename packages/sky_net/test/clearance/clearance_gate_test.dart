import 'dart:async';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';

Duration _ms(int n) => Duration(milliseconds: n);

Duration _secs(int n) => Duration(seconds: n);

const Duration _hour = Duration(hours: 1);

final ScriptedAnswer _ok = ScriptedAnswer.json({'ok': true});

/// A 503 with a JSON body, which dio refuses by default.
final ScriptedAnswer _unavailable = ScriptedAnswer.json({
  'status': 503,
}, status: 503);

/// How a request ended, readable once it has.
class _Outcome {
  Response<dynamic>? response;
  Object? failure;

  bool get isDone => response != null || failure != null;

  /// The failure, which must be a [DioException].
  DioException get error => failure! as DioException;
}

/// Starts watching [request] at once, so that a failure that comes before the
/// test looks is not left unhandled.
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

/// The interceptor a hook gives the gate. It stamps every request with
/// `X-Cleared: 1`, as a clearance interceptor adds the cookies of a cleared
/// site, and notes what it is asked to handle.
class _Stamp extends Interceptor {
  /// What it handled, in order: `request /a`, `response 200`, `error 503`.
  final List<String> handled = [];

  /// A copy of the `extra` of each request it was given.
  final List<Map<String, Object?>> extras = [];

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    handled.add('request ${options.path}');
    extras.add({...options.extra});
    options.headers['X-Cleared'] = '1';
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    handled.add('response ${response.statusCode}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    handled.add('error ${err.response?.statusCode}');
    handler.next(err);
  }
}

/// A hook whose saved clearances finish loading when the test says so
/// ([markReady]): until then `ready()` is pending and there is no interceptor.
class _LateHook implements ClearanceHook {
  _LateHook(this._interceptor);

  final Interceptor _interceptor;
  final Completer<void> _loaded = Completer<void>();

  int readyCalls = 0;

  void markReady() => _loaded.complete();

  @override
  Future<void> ready() {
    readyCalls++;
    return _loaded.future;
  }

  @override
  Interceptor? interceptorFor(Dio dio) =>
      _loaded.isCompleted ? _interceptor : null;
}

/// A hook the test scripts: [onReady] answers `ready()` and [onInterceptor]
/// answers `interceptorFor`. By default it is ready at once and has no
/// interceptor.
class _Hook implements ClearanceHook {
  _Hook({this.onReady, this.onInterceptor});

  final Future<void> Function()? onReady;
  final Interceptor? Function(Dio dio)? onInterceptor;

  int readyCalls = 0;

  /// The client each `interceptorFor` call was given.
  final List<Dio> asked = [];

  int get interceptorCalls => asked.length;

  @override
  Future<void> ready() {
    readyCalls++;
    return onReady?.call() ?? Future<void>.value();
  }

  @override
  Interceptor? interceptorFor(Dio dio) {
    asked.add(dio);
    return onInterceptor?.call(dio);
  }
}

/// An interceptor whose handlers are `async` overrides, as a clearance
/// interceptor's are, and that fails in [stage] after it has waited: while a
/// solve is under way, say, when it breaks.
class _FailsLater extends Interceptor {
  _FailsLater(this.stage);

  /// `request`, `response` or `error`.
  final String stage;

  Future<void> _failIn(String where) async {
    if (stage == where) {
      await Future<void>.delayed(Duration.zero);
      throw StateError('inner failed in $where');
    }
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    await _failIn('request');
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    await _failIn('response');
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    await _failIn('error');
    handler.next(err);
  }
}

/// A `ready()` that never completes.
Future<void> _never() => Completer<void>().future;

/// An interceptor that answers every request itself, without the network.
Interceptor _answeringAll(String body) => InterceptorsWrapper(
  onRequest: (options, handler) => handler.resolve(
    Response<dynamic>(requestOptions: options, statusCode: 200, data: body),
    true,
  ),
);

void main() {
  late ScriptedAdapter adapter;

  setUp(() => adapter = ScriptedAdapter());

  /// A client over [adapter] whose only interceptor is the gate under test.
  /// Without [readyGuard] the gate has its default.
  Dio clientFor(ClearanceHook hook, {Duration? readyGuard}) {
    final client = Dio(BaseOptions(baseUrl: 'http://gate.test'))
      ..httpClientAdapter = adapter;
    client.interceptors.add(
      readyGuard == null
          ? ClearanceGate(hook: hook, dio: client)
          : ClearanceGate(hook: hook, dio: client, readyGuard: readyGuard),
    );
    return client;
  }

  group('waiting for the hook', () {
    test('a request waits until the hook is ready, then carries its '
        'clearance', () async {
      final hook = _LateHook(_Stamp());
      adapter.enqueue(_ok);
      // A guard the real clock cannot run out while the test steps through
      // microtasks.
      final request = clientFor(hook, readyGuard: _hour).get<dynamic>('/a');

      await pumpEventQueue();
      expect(adapter.calls, isEmpty, reason: 'the clearances are not loaded');

      hook.markReady();
      expect((await request).statusCode, 200);
      expect(adapter.calls.single.headers['X-Cleared'], '1');
    });

    test('a hook that becomes ready later still decorates later requests', () {
      fakeAsync((async) {
        final hook = _LateHook(_Stamp());
        final dio = clientFor(hook);
        adapter
          ..enqueue(_ok)
          ..enqueue(_ok);

        // The client was built, and a request made, before the clearances
        // finished loading: it waits out the guard and goes out without them.
        final first = _start(dio.get<dynamic>('/a'));
        async.elapse(_secs(3));
        expect(first.response?.statusCode, 200);
        expect(adapter.calls.single.headers, isNot(contains('X-Cleared')));

        // The clearances load. The same client decorates the next request, and
        // that request waits for nothing.
        hook.markReady();
        final second = _start(dio.get<dynamic>('/b'));
        async.elapse(Duration.zero);
        expect(second.response?.statusCode, 200);
        expect(adapter.calls.last.headers['X-Cleared'], '1');
      });
    });

    test('a hook that never gets ready lets requests through after the '
        'guard', () {
      fakeAsync((async) {
        final hook = _Hook(onReady: _never);
        adapter.enqueue(_ok);
        final outcome = _start(clientFor(hook).get<dynamic>('/a'));

        async.elapse(_ms(2999));
        expect(adapter.calls, isEmpty, reason: 'it is still waiting');
        expect(outcome.isDone, isFalse);

        async.elapse(_ms(1));
        expect(outcome.response?.statusCode, 200);
        expect(adapter.calls.single.headers, isNot(contains('X-Cleared')));
      });
    });

    test('a hook that has its interceptor but is not ready yet has it '
        'applied only once it is', () {
      fakeAsync((async) {
        // The solver is up but the hook is still finishing, as a clearance
        // system is while it sets its browser up. Until it says it is done,
        // requests go out as they are, and the interceptor sees nothing.
        final stamp = _Stamp();
        final loaded = Completer<void>();
        final hook = _Hook(
          onReady: () => loaded.future,
          onInterceptor: (_) => stamp,
        );
        final dio = clientFor(hook);
        adapter
          ..enqueue(_ok)
          ..enqueue(_ok)
          ..enqueue(_ok);

        _start(dio.get<dynamic>('/a'));
        async.elapse(_secs(3));
        _start(dio.get<dynamic>('/b'));
        async.elapse(Duration.zero);
        expect(adapter.calls, hasLength(2));
        expect(
          adapter.calls.map((call) => call.headers['X-Cleared']),
          everyElement(isNull),
        );
        expect(stamp.handled, isEmpty, reason: 'not even the responses');

        loaded.complete();
        final third = _start(dio.get<dynamic>('/c'));
        async.elapse(Duration.zero);
        expect(third.response?.statusCode, 200);
        expect(adapter.calls.last.headers['X-Cleared'], '1');
      });
    });

    test('the wait is the readyGuard the gate was built with', () {
      fakeAsync((async) {
        final hook = _Hook(onReady: _never);
        adapter.enqueue(_ok);
        final outcome = _start(
          clientFor(hook, readyGuard: _ms(500)).get<dynamic>('/a'),
        );

        async.elapse(_ms(499));
        expect(adapter.calls, isEmpty);

        async.elapse(_ms(1));
        expect(outcome.response?.statusCode, 200);
      });
    });

    test('only the first request waits: after the guard ran out, later '
        'requests go out at once, bare until ready completes and with the '
        'clearance after', () {
      fakeAsync((async) {
        final stamp = _Stamp();
        final hook = _LateHook(stamp);
        final dio = clientFor(hook);
        adapter
          ..enqueue(_ok)
          ..enqueue(_ok)
          ..enqueue(_ok);

        // The first request waits the whole guard and goes out bare.
        final first = _start(dio.get<dynamic>('/a'));
        async.elapse(_ms(2999));
        expect(adapter.calls, isEmpty, reason: 'the first request waits');
        async.elapse(_ms(1));
        expect(first.response?.statusCode, 200);
        expect(adapter.calls.single.headers, isNot(contains('X-Cleared')));

        // ready() is still pending. The second request waits for nothing.
        final second = _start(dio.get<dynamic>('/b'));
        async.elapse(Duration.zero);
        expect(second.response?.statusCode, 200, reason: 'it did not wait');
        expect(adapter.calls, hasLength(2));
        expect(adapter.calls.last.headers, isNot(contains('X-Cleared')));
        expect(hook.readyCalls, 1, reason: 'ready is asked once per gate');

        // ready() completes. The next request carries the clearance.
        hook.markReady();
        final third = _start(dio.get<dynamic>('/c'));
        async.elapse(Duration.zero);
        expect(third.response?.statusCode, 200);
        expect(adapter.calls.last.headers['X-Cleared'], '1');
        expect(hook.readyCalls, 1);
        expect(stamp.handled, ['request /c', 'response 200']);
      });
    });

    test('requests that wait together share one call to ready and leave '
        'together', () {
      fakeAsync((async) {
        final hook = _LateHook(_Stamp());
        final dio = clientFor(hook);
        adapter
          ..enqueue(_ok)
          ..enqueue(_ok)
          ..enqueue(_ok);

        _start(dio.get<dynamic>('/a'));
        async.elapse(_secs(1));
        _start(dio.get<dynamic>('/b'));
        async.elapse(_secs(1));
        _start(dio.get<dynamic>('/c'));
        expect(hook.readyCalls, 1);

        hook.markReady();
        async.elapse(Duration.zero);
        expect(adapter.calls, hasLength(3));
        expect(hook.readyCalls, 1);
        expect(
          adapter.calls.map((call) => call.headers['X-Cleared']),
          everyElement('1'),
        );
      });
    });

    test('a hook that is ready is asked once, and nothing waits after', () {
      fakeAsync((async) {
        final hook = _Hook(onInterceptor: (_) => _Stamp());
        final dio = clientFor(hook);
        for (var i = 0; i < 3; i++) {
          adapter.enqueue(_ok);
          final outcome = _start(dio.get<dynamic>('/$i'));
          // No time passes: nothing waits for a guard.
          async.elapse(Duration.zero);
          expect(outcome.response?.statusCode, 200);
        }
        expect(hook.readyCalls, 1);
      });
    });

    // A call that completes with an error has completed: the hook is done
    // trying, and the gate uses whatever interceptor it has.
    test('a ready that fails is no failure of the request, is not asked '
        'again, and counts as done', () async {
      final hook = _Hook(
        onReady: () => Future.error(StateError('no')),
        onInterceptor: (_) => _Stamp(),
      );
      final dio = clientFor(hook);
      adapter
        ..enqueue(_ok)
        ..enqueue(_ok);

      expect((await dio.get<dynamic>('/a')).statusCode, 200);
      expect((await dio.get<dynamic>('/b')).statusCode, 200);
      expect(hook.readyCalls, 1);
      expect(adapter.calls.map((call) => call.headers['X-Cleared']), [
        '1',
        '1',
      ]);
    });

    test('a ready that throws is no failure of the request, is not asked '
        'again, and counts as done', () async {
      final hook = _Hook(
        onReady: () => throw StateError('no'),
        onInterceptor: (_) => _Stamp(),
      );
      final dio = clientFor(hook);
      adapter
        ..enqueue(_ok)
        ..enqueue(_ok);

      expect((await dio.get<dynamic>('/a')).statusCode, 200);
      expect((await dio.get<dynamic>('/b')).statusCode, 200);
      expect(hook.readyCalls, 1);
      expect(adapter.calls.map((call) => call.headers['X-Cleared']), [
        '1',
        '1',
      ]);
    });

    test('a request cancelled while it waits never reaches the '
        'interceptor', () async {
      final stamp = _Stamp();
      final hook = _LateHook(stamp);
      final token = CancelToken();
      adapter.enqueue(_ok);
      final request = _start(
        clientFor(
          hook,
          readyGuard: _hour,
        ).get<dynamic>('/a', cancelToken: token),
      );

      await pumpEventQueue();
      token.cancel();
      await pumpEventQueue();
      expect(request.error.type, DioExceptionType.cancel);

      hook.markReady();
      await pumpEventQueue();
      expect(stamp.handled, isEmpty, reason: 'nobody waits for this request');
      expect(adapter.calls, isEmpty);
    });
  });

  group('the interceptor', () {
    test('the gate asks for the interceptor once and keeps it', () async {
      final stamp = _Stamp();
      final hook = _Hook(onInterceptor: (_) => stamp);
      final dio = clientFor(hook);

      for (var i = 0; i < 3; i++) {
        adapter.enqueue(_ok);
        await dio.get<dynamic>('/$i');
      }

      expect(hook.interceptorCalls, 1);
      expect(hook.readyCalls, 1);
      expect(stamp.handled, [
        'request /0',
        'response 200',
        'request /1',
        'response 200',
        'request /2',
        'response 200',
      ]);
    });

    test('it is asked for the client the gate was built for', () async {
      final hook = _Hook(onInterceptor: (_) => _Stamp());
      final dio = clientFor(hook);
      adapter.enqueue(_ok);
      await dio.get<dynamic>('/a');

      expect(hook.asked.single, same(dio));
    });

    test('it keeps asking while the hook has none, then keeps the first '
        'it gets', () async {
      final first = _Stamp();
      final second = _Stamp();
      Interceptor? given;
      final hook = _Hook(onInterceptor: (_) => given);
      final dio = clientFor(hook);
      adapter
        ..enqueue(_ok)
        ..enqueue(_ok)
        ..enqueue(_ok);

      await dio.get<dynamic>('/a');
      expect(adapter.calls.last.headers, isNot(contains('X-Cleared')));

      given = first;
      await dio.get<dynamic>('/b');
      expect(adapter.calls.last.headers['X-Cleared'], '1');

      final asked = hook.interceptorCalls;
      given = second;
      await dio.get<dynamic>('/c');
      expect(hook.interceptorCalls, asked, reason: 'the first one is kept');
      expect(first.handled, hasLength(4));
      expect(second.handled, isEmpty);
    });

    test('an interceptorFor that throws is no failure of the request, and '
        'is asked again', () async {
      var broken = true;
      final stamp = _Stamp();
      final hook = _Hook(
        onInterceptor: (_) {
          if (broken) {
            throw StateError('not now');
          }
          return stamp;
        },
      );
      final dio = clientFor(hook);
      adapter
        ..enqueue(_ok)
        ..enqueue(_ok);

      expect((await dio.get<dynamic>('/a')).statusCode, 200);
      expect(adapter.calls.last.headers, isNot(contains('X-Cleared')));

      broken = false;
      expect((await dio.get<dynamic>('/b')).statusCode, 200);
      expect(adapter.calls.last.headers['X-Cleared'], '1');
    });

    test('a hook with no interceptor changes nothing: a response and an '
        'error pass through as they are', () async {
      final dio = clientFor(_Hook());
      adapter
        ..enqueue(_ok)
        ..enqueue(_unavailable);

      final response = await dio.get<dynamic>('/a');
      expect(response.statusCode, 200);
      expect(response.data, {'ok': true});

      final failure = _start(dio.get<dynamic>('/b'));
      await pumpEventQueue();
      expect(failure.error.type, DioExceptionType.badResponse);
      expect(failure.error.response?.statusCode, 503);
    });
  });

  group('forwarding', () {
    test('onResponse and onError are forwarded to the inner '
        'interceptor', () async {
      final stamp = _Stamp();
      final dio = clientFor(_Hook(onInterceptor: (_) => stamp));
      adapter
        ..enqueue(_ok)
        ..enqueue(_unavailable);

      await dio.get<dynamic>('/a');
      final failure = _start(dio.get<dynamic>('/b'));
      await pumpEventQueue();

      expect(stamp.handled, [
        'request /a',
        'response 200',
        'request /b',
        'error 503',
      ]);
      // It passed the error on with the handler the gate gave it: the caller
      // got the failure, once.
      expect(failure.error.response?.statusCode, 503);
    });

    test('the inner interceptor answers a request with the handler it is '
        'given', () async {
      final dio = clientFor(
        _Hook(onInterceptor: (_) => _answeringAll('from the interceptor')),
      );

      final response = await dio.get<dynamic>('/a');

      expect(response.data, 'from the interceptor');
      expect(adapter.calls, isEmpty, reason: 'nothing went out');
    });

    test('the inner interceptor replaces a response with the handler it is '
        'given', () async {
      final dio = clientFor(
        _Hook(
          onInterceptor: (_) => InterceptorsWrapper(
            onResponse: (response, handler) => handler.resolve(
              Response<dynamic>(
                requestOptions: response.requestOptions,
                statusCode: 200,
                data: 'replaced',
              ),
            ),
          ),
        ),
      );
      adapter.enqueue(_ok);

      expect((await dio.get<dynamic>('/a')).data, 'replaced');
    });

    test('the inner interceptor settles an error with the handler it is '
        'given', () async {
      final dio = clientFor(
        _Hook(
          onInterceptor: (_) => InterceptorsWrapper(
            onError: (err, handler) => handler.resolve(
              Response<dynamic>(
                requestOptions: err.requestOptions,
                statusCode: 403,
                data: 'settled',
              ),
            ),
          ),
        ),
      );
      adapter.enqueue(_unavailable);

      final response = await dio.get<dynamic>('/a');

      expect(response.statusCode, 403);
      expect(response.data, 'settled');
    });

    // The inner interceptor's handlers return a Future that `void` hides. Dio
    // hands a failure in it to the request, but only if it sees the Future: the
    // gate's own handler must not let go of it.
    for (final stage in ['request', 'response', 'error']) {
      test('an async inner interceptor that fails in $stage fails the '
          'request, as it would on its own', () async {
        final dio = clientFor(_Hook(onInterceptor: (_) => _FailsLater(stage)));
        adapter.enqueue(stage == 'error' ? _unavailable : _ok);

        final failure = _start(dio.get<dynamic>('/a'));
        await pumpEventQueue();

        expect(failure.error.error, isA<StateError>());
        expect(
          failure.error.error.toString(),
          contains('inner failed in $stage'),
        );
        expect(adapter.calls, hasLength(stage == 'request' ? 0 : 1));
      });
    }

    test('a response that comes after the interceptor appeared is handled '
        'by it', () async {
      final stamp = _Stamp();
      Interceptor? given;
      final dio = clientFor(_Hook(onInterceptor: (_) => given));
      final release = Completer<ScriptedAnswer>();
      adapter.enqueue(ScriptedAnswer.hold(release));

      // The request goes out while the hook has nothing.
      final request = _start(dio.get<dynamic>('/a'));
      await pumpEventQueue();
      expect(adapter.calls, hasLength(1));
      expect(adapter.calls.single.headers, isNot(contains('X-Cleared')));

      // The clearances load while it is in flight.
      given = stamp;
      release.complete(_ok);
      await pumpEventQueue();

      expect(request.response?.statusCode, 200);
      expect(stamp.handled, ['response 200']);
    });

    test('the response to a request that went out before the hook was ready '
        'is handled by the interceptor once the hook is ready', () {
      fakeAsync((async) {
        final stamp = _Stamp();
        final hook = _LateHook(stamp);
        final dio = clientFor(hook);
        final release = Completer<ScriptedAnswer>();
        adapter.enqueue(ScriptedAnswer.hold(release));

        // The guard runs out and the request goes out bare, and is held.
        final request = _start(dio.get<dynamic>('/a'));
        async.elapse(_secs(3));
        expect(adapter.calls, hasLength(1));
        expect(adapter.calls.single.headers, isNot(contains('X-Cleared')));
        expect(stamp.handled, isEmpty);

        // The clearances load while it is in flight, then its answer comes.
        hook.markReady();
        release.complete(_ok);
        async.elapse(Duration.zero);

        expect(request.response?.statusCode, 200);
        expect(stamp.handled, ['response 200']);
      });
    });

    test('an error that comes after the interceptor appeared is handled by '
        'it', () async {
      final stamp = _Stamp();
      Interceptor? given;
      final dio = clientFor(_Hook(onInterceptor: (_) => given));
      final release = Completer<ScriptedAnswer>();
      adapter.enqueue(ScriptedAnswer.hold(release));

      final request = _start(dio.get<dynamic>('/a'));
      await pumpEventQueue();
      given = stamp;
      release.complete(_unavailable);
      await pumpEventQueue();

      expect(request.error.response?.statusCode, 503);
      expect(stamp.handled, ['error 503']);
    });
  });

  group('extra', () {
    test('a request reaches the interceptor and the network with its '
        'extra', () async {
      final stamp = _Stamp();
      final dio = clientFor(_Hook(onInterceptor: (_) => stamp));
      adapter.enqueue(_ok);

      await dio.get<dynamic>(
        '/a',
        options: Options(extra: {'probe': 7, SkyNetExtra.internal: true}),
      );

      const kept = {'probe': 7, SkyNetExtra.internal: true};
      expect(stamp.extras.single, kept);
      expect(adapter.calls.single.extra, kept);
    });

    test('a request the inner interceptor sends again keeps its extra and '
        'meets the gate again', () async {
      final stamp = _Stamp();
      final dio = clientFor(
        _Hook(
          // As a clearance interceptor does after a solve: the request is
          // sent again through the client with its extra.
          onInterceptor: (client) => InterceptorsWrapper(
            onRequest: stamp.onRequest,
            onError: (err, handler) async {
              final again = err.requestOptions.copyWith(
                extra: {...err.requestOptions.extra, 'resent': true},
              );
              try {
                handler.resolve(await client.fetch<dynamic>(again));
              } on DioException catch (failure) {
                handler.next(failure);
              }
            },
          ),
        ),
      );
      adapter
        ..enqueue(_unavailable)
        ..enqueue(_ok);

      final response = await dio.get<dynamic>(
        '/a',
        options: Options(extra: {'probe': 7, SkyNetExtra.internal: true}),
      );

      expect(response.statusCode, 200);
      expect(adapter.calls, hasLength(2));
      expect(adapter.calls.first.extra, {
        'probe': 7,
        SkyNetExtra.internal: true,
      });
      expect(adapter.calls.last.extra, {
        'probe': 7,
        SkyNetExtra.internal: true,
        'resent': true,
      });
      // Both sends met the gate and the interceptor behind it.
      expect(stamp.extras, hasLength(2));
      expect(adapter.calls.last.headers['X-Cleared'], '1');
    });
  });

  group('behind coalescing', () {
    /// A client whose chain is coalescing, then the gate, as the sky_net
    /// client has them.
    Dio coalescedClientFor(ClearanceHook hook) {
      final client = Dio(BaseOptions(baseUrl: 'http://gate.test'))
        ..httpClientAdapter = adapter;
      client.interceptors
        ..add(CoalescingInterceptor(dio: client))
        ..add(ClearanceGate(hook: hook, dio: client));
      return client;
    }

    /// Settles a refused answer into a response whose body is bytes, as the
    /// app's clearance interceptor does with a bot check it could not solve.
    Interceptor unsolvedCheck() => InterceptorsWrapper(
      onError: (err, handler) {
        final response = err.response;
        if (response == null) {
          handler.next(err);
          return;
        }
        handler.resolve(response);
      },
    );

    test('an answer the inner interceptor settles reaches a caller with '
        'the default validateStatus as a bad response', () async {
      final dio = coalescedClientFor(
        _Hook(onInterceptor: (_) => unsolvedCheck()),
      );
      adapter.enqueue(_unavailable);

      final failure = _start(dio.get<dynamic>('/a'));
      await pumpEventQueue();

      expect(failure.error.type, DioExceptionType.badResponse);
      expect(failure.error.response?.statusCode, 503);
      expect(failure.error.response?.data, {'status': 503});
    });

    test('a caller that accepts the status gets the settled answer as a '
        'response', () async {
      final dio = coalescedClientFor(
        _Hook(onInterceptor: (_) => unsolvedCheck()),
      );
      adapter.enqueue(_unavailable);

      final response = await dio.get<dynamic>(
        '/a',
        options: Options(validateStatus: (_) => true),
      );

      expect(response.statusCode, 503);
      expect(response.data, {'status': 503});
    });

    test('the shared call meets the gate once and a request sent again '
        'keeps its extra, so it is not coalesced into itself', () async {
      final stamp = _Stamp();
      final dio = coalescedClientFor(
        _Hook(
          onInterceptor: (client) => InterceptorsWrapper(
            onRequest: stamp.onRequest,
            onError: (err, handler) async {
              try {
                handler.resolve(
                  await client.fetch<dynamic>(err.requestOptions.copyWith()),
                );
              } on DioException catch (failure) {
                handler.next(failure);
              }
            },
          ),
        ),
      );
      adapter
        ..enqueue(_unavailable)
        ..enqueue(_ok);

      // Two identical requests in flight together share one call. A re-send
      // without the internal mark would join the call it came from and wait
      // for itself.
      final responses = await Future.wait([
        dio.get<dynamic>('/a'),
        dio.get<dynamic>('/a'),
      ]).timeout(const Duration(seconds: 5));

      expect(responses.map((r) => r.statusCode), [200, 200]);
      expect(responses.last.extra[SkyNetExtra.coalesced], isTrue);
      expect(adapter.calls, hasLength(2), reason: 'the call and its re-send');
      expect(
        stamp.extras,
        hasLength(2),
        reason: 'the shared call passed the gate once, and its re-send once',
      );
      expect(stamp.extras.map((e) => e[SkyNetExtra.internal]), [true, true]);
    });
  });
}
