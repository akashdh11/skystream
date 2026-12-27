/// `dioClientProvider`'s client never waits for the clearances to load (plan
/// 1H, task 1H-13).
///
/// v2 sent every request at once, bare if `Clearance` was not ready yet. The
/// gate of a client built on `sky_net` holds the first request until the hook
/// is ready, for at most 3 s, and `skyDioProvider` keeps that wait. This client
/// does not, so that its callers, and the player's widget tests among them, see
/// the timing they always had. Once the hook has an interceptor, the client
/// decorates its requests all the same (the late-clearance case in
/// `dio_client_late_clearance_test.dart` runs that against the real
/// `Clearance`).
///
/// These cases run in fake time, with a hook of their own. They never touch
/// `Clearance.instance`, so they can share a file, and no `debugUse` elsewhere
/// can change what they see. A request that the gate held would not be answered
/// while no time passes, and its 3 s timer would still be counted at the end.
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show ClearanceHook, DohSettings;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/net/doh_settings_store.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/core/network/dio_client_provider.dart';

// `.test` is reserved (RFC 6761): no real site is named in these tests.
const _url = 'https://w1.example.test/a.json';

/// A site's answer to a request: 200 with an empty JSON object.
ScriptedAnswer _ok() => ScriptedAnswer.json(const <String, Object?>{});

/// A store that holds DoH off, so that building the client reads no
/// preferences.
class _DohOff implements DohSettingsStore {
  const _DohOff();

  @override
  Future<DohSettings> load() async => const DohSettings();

  @override
  Future<void> save(DohSettings s) async {}

  @override
  Stream<DohSettings> get changes => const Stream.empty();
}

/// Marks a request as decorated, the way the real clearance puts a site's
/// cookie on one.
class _Mark extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers[_FakeHook.header] = 'yes';
    handler.next(options);
  }
}

/// A clearance hook the test controls. Its load is pending until
/// [finishLoading], and until then it has no interceptor. After, it has one
/// that marks each request with [header], so that a test tells a decorated
/// request from a bare one without the real `Clearance`.
///
/// [ready] answers with [onReady] instead of the pending load, where a test
/// gives one: a load that fails, or a hook that throws.
class _FakeHook implements ClearanceHook {
  _FakeHook({Future<void> Function()? onReady}) : _onReady = onReady;

  /// The header [interceptorFor]'s interceptor puts on a request.
  static const String header = 'X-Test-Cleared';

  final Future<void> Function()? _onReady;
  final Completer<void> _loaded = Completer<void>();
  bool _isLoaded = false;

  /// How many times the client started the load.
  int loads = 0;

  /// The load ends: the hook has its interceptor from now on.
  void finishLoading() {
    _isLoaded = true;
    _loaded.complete();
  }

  @override
  Future<void> ready() {
    loads++;
    return (_onReady ?? () => _loaded.future)();
  }

  @override
  Interceptor? interceptorFor(Dio dio) => _isLoaded ? _Mark() : null;
}

/// The app's client over [adapter], in a container whose clearance hook is
/// [hook], disposed when the test ends.
Dio _client(ClearanceHook hook, ScriptedAdapter adapter) {
  final container = ProviderContainer(
    overrides: [
      clearanceHookProvider.overrideWithValue(hook),
      dohSettingsStoreProvider.overrideWithValue(const _DohOff()),
    ],
  );
  addTearDown(container.dispose);
  return container.read(dioClientProvider)..httpClientAdapter = adapter;
}

/// Sends a GET to [_url] and runs everything that is due with no time passing:
/// the microtasks, and the zero-length timer dio starts every request with. The
/// response, or null while the request is still held.
Response<dynamic>? _getAtOnce(FakeAsync async, Dio dio) {
  Response<dynamic>? response;
  Object? failure;
  unawaited(
    dio
        .get<dynamic>(_url)
        .then((r) => response = r, onError: (Object e) => failure = e),
  );
  async.elapse(Duration.zero);
  if (failure != null) {
    throw StateError('the request failed: $failure');
  }
  return response;
}

void main() {
  group('a hook that is not ready', () {
    test('lets a request go out at once, as it is, and leaves no timer', () {
      fakeAsync((async) {
        final hook = _FakeHook();
        final scripted = ScriptedAdapter()..enqueue(_ok());
        final dio = _client(hook, scripted);

        final response = _getAtOnce(async, dio);

        expect(response, isNotNull, reason: 'answered with no time passing');
        expect(scripted.calls, hasLength(1));
        expect(scripted.calls.single.headers[_FakeHook.header], isNull);
        expect(hook.loads, 1, reason: 'the load is started, not waited for');
        expect(
          async.nonPeriodicTimerCount,
          0,
          reason: async.pendingTimersDebugString.join('\n'),
        );
      });
    });

    test('decorates the next request once it is ready', () {
      fakeAsync((async) {
        final hook = _FakeHook();
        final scripted = ScriptedAdapter()
          ..enqueue(_ok())
          ..enqueue(_ok());
        final dio = _client(hook, scripted);

        expect(_getAtOnce(async, dio), isNotNull);
        hook.finishLoading();
        async.flushMicrotasks();
        expect(_getAtOnce(async, dio), isNotNull);

        expect(scripted.calls, hasLength(2));
        expect(scripted.calls[0].headers[_FakeHook.header], isNull);
        expect(scripted.calls[1].headers[_FakeHook.header], 'yes');
        expect(hook.loads, 1, reason: 'asked once, not for each request');
        expect(
          async.nonPeriodicTimerCount,
          0,
          reason: async.pendingTimersDebugString.join('\n'),
        );
      });
    });

    for (final (String how, Future<void> Function() onReady) in [
      ('fails', () => Future<void>.error(StateError('load failed'))),
      ('throws', () => throw StateError('load threw')),
    ]) {
      test('whose load $how holds up nothing and leaves no error', () {
        fakeAsync((async) {
          final hook = _FakeHook(onReady: onReady);
          final scripted = ScriptedAdapter()..enqueue(_ok());
          final dio = _client(hook, scripted);

          // An error nobody handled would be thrown out of `elapse`.
          final response = _getAtOnce(async, dio);

          expect(response, isNotNull);
          expect(scripted.calls, hasLength(1));
          expect(hook.loads, 1);
        });
      });
    }
  });
}
