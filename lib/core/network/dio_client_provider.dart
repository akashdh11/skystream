import 'dart:async';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, SkyHttpConfig, createSkyDio;

import '../../common/net/net_providers.dart';

part 'dio_client_provider.g.dart';

/// The connect budget the app advertises on every request.
///
/// The client takes its connect timeout from [SkyHttpConfig.v2Compatible],
/// where it is the same 15 s. A test pins the two together.
const Duration kDioConnectTimeout = Duration(seconds: 15);

/// Upper bound on how long one connection may wait for a DoH answer before
/// giving up and letting the system resolver handle it.
///
/// This sits *inside* dio's [kDioConnectTimeout], not outside it. dio wraps the
/// whole `HttpClient.openUrl` call in its connect timeout (`io_adapter.dart` in
/// dio 5.11.1, in `_fetch`), and the connection factory that asks DoH runs
/// inside that call. So whatever the factory waits is deducted from the 15 s,
/// not added to it, and the guard has to stay below the budget: at 15 s or
/// more, dio would fail the request with a connection timeout before the
/// fallback to the system resolver could start. At 6 s, and with the 1 s the
/// factory may first spend waiting for the DoH settings to load, at least 8 s
/// are left to connect by host name.
///
/// It is a backstop, not the primary bound: `DohResolver.kResolveTimeout` caps
/// the lookup one second earlier, and the negative cache plus circuit breaker
/// mean a blocked endpoint is paid for at most a handful of times, not once per
/// request.
///
/// The client takes its guard from [SkyHttpConfig.v2Compatible], where it is
/// the same 6 s. A test pins the two together.
const Duration kDohResolveGuard = Duration(seconds: 6);

/// The HTTP client that v2 code and the player share.
///
/// It is `createSkyDio` over [SkyHttpConfig.v2Compatible]: the client this
/// provider built before `sky_net`, with the same timeouts (connect 15 s,
/// receive 15 s), browser user agent and pool (10 connections per host, idle
/// for 5 min), and with retries, coalescing and the HTTP cache off. That is on
/// purpose, so that what its callers see does not change; the pins in
/// `dio_client_pin_test.dart` hold it. New code uses [skyDioProvider], which
/// has retries and coalescing on.
///
/// Two providers join it to the app:
///
/// - [clearanceHookProvider] is the bot-check clearance. The client asks for it
///   request by request, so a client built before `Clearance.init` has finished
///   still applies the clearances as soon as they are loaded. It does not wait
///   for them, as v2 did not: a request made before then goes out as it is.
///   ([skyDioProvider], the client of new code, holds its first request for
///   them, at most 3 s.) A bot check that stays unsolved comes back to the
///   caller as a response, as it always has: this client does not coalesce.
/// - [dohResolverProvider] is where a connection to a host name looks for its
///   address when the user has DNS over HTTPS on.
///
/// The client is closed by force when the provider is disposed.
///
/// It is keepAlive, and honestly so: many keepAlive providers watch this,
/// which already pinned it for the process lifetime. Declared autoDispose it
/// was a lie the analyzer kept flagging, and the `ref.read` callers
/// (nuvio_repository, player_settings_provider) could in principle have
/// rebuilt a fresh Dio -- and with it a cold connection pool -- between reads.
@Riverpod(keepAlive: true)
Dio dioClient(Ref ref) {
  final dio = createSkyDio(
    SkyHttpConfig.v2Compatible,
    clearance: _NoWaitClearance(ref.watch(clearanceHookProvider)),
    doh: ref.watch(dohResolverProvider),
  );
  ref.onDispose(() => dio.close(force: true));
  return dio;
}

/// The clearance hook of the v2 client: [_app] with no wait for it to be ready.
///
/// A client's `ClearanceGate` holds its first request until `hook.ready()`
/// completes, at most 3 s, so that the requests made while `Clearance.init` is
/// still loading go out with their clearances. [skyDioProvider] keeps that
/// wait. This client never had it: v2 sent every request at once, bare when
/// `Clearance` was not ready, and its callers, and the player's widget tests
/// among them, were written for that timing. A widget test that builds this
/// client without an override sends its request in fake time, where
/// `Clearance.init` cannot finish. The request would stay held behind the wait,
/// and the test would end with the wait's timer still pending.
///
/// So [ready] starts the load and returns at once, and ignores the load's
/// errors: the gate only needs to know the hook is done trying. The gate does
/// not stop there. It asks [interceptorFor] with each request until `Clearance`
/// has an interceptor, so a request made before then goes out as it is and
/// every one after is decorated, and a client built before `Clearance.init`
/// finished still gets its clearances.
///
/// This is safe only while the clearances start loading before the first
/// request on this client: `prepareBootstrap` starts the load before the first
/// frame (1H Rulings 28 and 29). Without that, nothing holds the early
/// requests: they go out bare, without the clearances of sites the user has
/// already passed.
class _NoWaitClearance implements ClearanceHook {
  const _NoWaitClearance(this._app);

  final ClearanceHook _app;

  @override
  Future<void> ready() {
    // `Future.sync` catches a hook that throws instead of failing a future.
    unawaited(
      Future<void>.sync(_app.ready).then<void>((_) {}, onError: (Object _) {}),
    );
    return Future<void>.value();
  }

  @override
  Interceptor? interceptorFor(Dio dio) => _app.interceptorFor(dio);
}
