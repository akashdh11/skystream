import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'cache/http_cache_interceptor.dart';
import 'cache/http_cache_store.dart';
import 'clearance/clearance_hook.dart';
import 'config/sky_http_config.dart';
import 'doh/doh_resolver.dart';
import 'interceptors/coalescing_interceptor.dart';
import 'interceptors/retry_interceptor.dart';
import 'sky_http_client.dart';
import 'transform/background_json_transformer.dart';

/// Builds the HTTP client from [config]: its options, its connection pool, its
/// JSON transformer and its interceptors, in the order that makes them work
/// together.
///
/// * [cache] turns the HTTP cache on. With it, a request uses the store only
///   when it carries an `HttpCachePolicy` (`SkyNetExtra.cache`), or joins a
///   coalesced call started by a request that does. Without it no request is
///   read from or written to a store, whatever policy it carries.
/// * [clearance] connects the client to the app's bot-check system. Without it
///   the client meets a bot check as any other answer.
/// * [doh] has the client open each connection to a host name at the address
///   that resolver finds, for users whose system resolver is blocked (see
///   `dohConnectionFactory` for when it falls back to the system resolver).
///   Without it dart:io resolves names itself.
///
/// The caller owns what it passes in, and closes it: closing the client closes
/// its connections and nothing else.
///
/// ### Options and connections
///
/// The client's `connectTimeout` and `receiveTimeout` are the config's, and so
/// is its default `User-Agent` header. A request that sets its own `User-Agent`
/// keeps it.
///
/// Requests go out on one pooled `HttpClient`, built when the first request
/// needs it, with the config's `idleTimeout`, `maxConnectionsPerHost` and
/// [SkyHttpConfig.gzip] (dart:io's `autoUncompress`: it asks for gzip and
/// unpacks the answer). Given a [doh] resolver, the pool opens its sockets
/// through `dohConnectionFactory`.
///
/// The pool lets go of a connection that comes after the connect timeout. dio
/// stops waiting for a connection at its connect timeout, but the connection
/// can still come after that: once a slow DoH lookup is done, or once a
/// request queued for a free connection gets one. Left alone, it would keep
/// its place in the pool until the client is closed, so it is closed as soon
/// as it comes, unsent. A connect timeout reaches the caller as dio's
/// `connectionTimeout`, and its error is a `SocketException` that says the
/// connection timed out.
///
/// `findProxy` is not set, so dart:io's default lookup applies: it reads the
/// `http_proxy`, `https_proxy` and `no_proxy` environment variables. Without a
/// [doh] resolver, that proxy is used. With one, every connection goes through
/// `dohConnectionFactory`, which ignores the proxy it is handed and connects
/// straight to the site, and both of the app's clients pass a resolver. With
/// `https_proxy` set, dart:io then asks for a `CONNECT` tunnel over the TLS
/// socket the factory opened to the site itself, which likely fails. The
/// client the app had before `sky_net` behaved the same. Whether the factory
/// should honour a proxy is an open decision, the owner's to make.
///
/// ### JSON
///
/// The transformer is a `BackgroundJsonTransformer` with the config's
/// [SkyHttpConfig.jsonIsolateThreshold], which is 65,536 bytes by default and
/// in [SkyHttpConfig.v2Compatible]. A negative threshold sends every non-empty
/// body off the calling isolate, the same as zero. That is the opposite of
/// dio's `FusedTransformer`, where `-1` means never.
///
/// ### Interceptors
///
/// Each one is added only when it is wanted, in this order:
///
/// 1. `CoalescingInterceptor`, if [SkyHttpConfig.coalesce];
/// 2. `HttpCacheInterceptor`, if there is a [cache];
/// 3. `ClearanceGate`, if there is a [clearance] hook. A first request waits for
///    the hook at most [SkyHttpConfig.clearanceReadyGuard];
/// 4. `RetryInterceptor`, if [SkyHttpConfig.retry] allows at least one retry;
/// 5. `HttpCacheWriteInterceptor`, if there is a [cache];
/// 6. `StaleIfErrorInterceptor`, if there is a [cache].
///
/// Dio runs the request, response and error handlers all in the order the
/// interceptors were added, and the order above is chosen for that:
///
/// * A request meets the cache before the clearance wait, so a fresh answer
///   from the store never waits for the gate.
/// * A new body is stored by step 5, after the gate and retry have had their
///   say. A bot-check page can be a 200, and must not be stored as the answer.
/// * A failure meets the clearance gate, then retry, and only then the stale
///   answer of step 6: the stored answer is served after every retry has had
///   its turn.
///
/// The interceptors that take a client are given this one. What they send
/// again, the one call that coalesced requests share and each retry, goes
/// through all of them, as a request from a caller does.
///
/// Dio's own `ImplyContentTypeInterceptor`, which every client starts with,
/// stays in front of these. It sets a request's content type from its body
/// (`application/json` for a `Map`), and callers that post `Map` bodies rely on
/// it. Nothing here removes it.
Dio createSkyDio(
  SkyHttpConfig config, {
  HttpCacheStore? cache,
  ClearanceHook? clearance,
  DohResolver? doh,
}) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: config.connectTimeout,
      receiveTimeout: config.receiveTimeout,
      headers: {'User-Agent': config.userAgent},
    ),
  );
  dio
    ..httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => skyHttpClient(config, doh: doh),
    )
    ..transformer = BackgroundJsonTransformer(
      isolateThreshold: config.jsonIsolateThreshold,
    );
  dio.interceptors.addAll([
    if (config.coalesce) CoalescingInterceptor(dio: dio),
    if (cache != null) HttpCacheInterceptor(dio: dio, store: cache),
    if (clearance != null)
      ClearanceGate(
        hook: clearance,
        dio: dio,
        readyGuard: config.clearanceReadyGuard,
      ),
    if (config.retry.maxRetries > 0)
      RetryInterceptor(dio: dio, policy: config.retry),
    if (cache != null) HttpCacheWriteInterceptor(store: cache),
    if (cache != null) StaleIfErrorInterceptor(dio: dio),
  ]);
  return dio;
}
