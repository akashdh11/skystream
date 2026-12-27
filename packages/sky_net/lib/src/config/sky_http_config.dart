import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'http_defaults.dart';

/// How the HTTP client is built: its timeouts, connection pool, retries and
/// request sharing.
///
/// `createSkyDio` turns one of these into a client. The defaults are what new
/// code wants. [v2Compatible] is the client the app had before `sky_net`.
@immutable
class SkyHttpConfig {
  const SkyHttpConfig({
    this.connectTimeout = const Duration(seconds: 15),
    this.receiveTimeout = const Duration(seconds: 30),
    this.userAgent = kDefaultBrowserUserAgent,
    this.gzip = true,
    this.maxConnectionsPerHost = 6,
    this.idleTimeout = const Duration(minutes: 5),
    this.socketConnectTimeout = const Duration(seconds: 10),
    this.dohResolveGuard = const Duration(seconds: 6),
    this.dohReadyGuard = const Duration(seconds: 1),
    this.clearanceReadyGuard = const Duration(seconds: 3),
    this.jsonIsolateThreshold = 64 * 1024,
    this.retry = const RetryPolicy(),
    this.coalesce = true,
  });

  /// The client the app built before `sky_net`, so that the player sees no
  /// change.
  ///
  /// It is the defaults with the receive timeout (15 s) and the pool size (10
  /// connections per host) that `dio_client_provider.dart` hard-coded, and with
  /// the retries and coalescing that client never had switched off. Only
  /// `dioClientProvider` uses it.
  static const SkyHttpConfig v2Compatible = SkyHttpConfig(
    receiveTimeout: Duration(seconds: 15),
    maxConnectionsPerHost: 10,
    retry: RetryPolicy.none,
    coalesce: false,
  );

  /// How long a request may wait for its connection to open: dio's
  /// `connectTimeout`, the budget every request advertises.
  final Duration connectTimeout;

  /// How long a response may stall: dio's `receiveTimeout`. It counts the wait
  /// for the first byte and then the gap between chunks, not the whole
  /// transfer.
  final Duration receiveTimeout;

  /// The `User-Agent` every request carries unless it sets its own.
  ///
  /// The default is the browser identity the player plays under, so a signed
  /// stream URL is resolved and played as one client.
  final String userAgent;

  /// Whether to ask servers for gzip and unpack what comes back.
  final bool gzip;

  /// How many connections the pool opens to one host at once. Further requests
  /// to that host wait for one to free up.
  final int maxConnectionsPerHost;

  /// How long an unused pooled connection stays open before it is closed.
  final Duration idleTimeout;

  /// How long the DoH connection factory gives a host to connect: to an address
  /// in the URL, by host name, or to an address DoH resolved and, if that fails,
  /// by host name after all. Those two tries share it, and the address has half
  /// of it at most.
  ///
  /// It covers the TCP connection and, for a host name, the system resolver's
  /// lookup too. The TLS handshake comes after it. When it runs out, the
  /// attempt is cancelled and the connection fails with a `SocketException`
  /// that says it timed out, which dio reports as a connection timeout.
  ///
  /// It starts after the factory's waits for DoH ([dohReadyGuard] and
  /// [dohResolveGuard]), so the three together can add up to more than
  /// [connectTimeout]. dio then fails the request first, and the client that
  /// `createSkyDio` builds closes the connection if it comes after that.
  final Duration socketConnectTimeout;

  /// The longest a connection waits for a DoH answer before it falls back to
  /// the system resolver.
  ///
  /// The wait is part of [connectTimeout], not on top of it: dio's connect
  /// timeout wraps the whole `HttpClient.openUrl` call, and the connection
  /// factory, where the DoH lookup happens, runs inside that call. So the guard
  /// sits inside the connect budget and must stay below [connectTimeout], with
  /// room left to connect by host name. At or above it, dio would fail the
  /// request before the fallback to the system resolver could start.
  final Duration dohResolveGuard;

  /// The longest a connection waits for the DoH settings to load before it
  /// goes out anyway. It covers the first requests after launch, which can run
  /// before the settings are read.
  final Duration dohReadyGuard;

  /// The longest the first requests wait for the saved bot-check clearances to
  /// load before they go out without them.
  ///
  /// The client's clearance gate waits once: with its first request, joined by
  /// the requests that come while it waits. No request after that waits, even
  /// if the clearances have not loaded by then.
  final Duration clearanceReadyGuard;

  /// A body longer than this many bytes is parsed off the UI isolate.
  ///
  /// The length is that of the decoded body. The `Content-Length` of a gzip
  /// answer is the compressed size, which can be small for a large body.
  final int jsonIsolateThreshold;

  /// When a failed request is sent again. [RetryPolicy.none] turns retries off.
  final RetryPolicy retry;

  /// Whether identical GET requests in flight share one network call.
  final bool coalesce;
}

/// The exponent at which [RetryPolicy.backoff] stops doubling: 2^30 times any
/// real base delay is far past a wait worth having.
const int _maxDoublings = 30;

/// Which failed requests are sent again, how many times, and how long to wait.
///
/// The retry interceptor applies it to requests that are safe to send twice.
@immutable
class RetryPolicy {
  const RetryPolicy({
    this.maxRetries = 2,
    this.baseDelay = const Duration(milliseconds: 500),
    this.jitter = 0.2,
    this.maxRetryAfter = const Duration(seconds: 10),
    this.statuses = const {408, 429, 500, 502, 503, 504},
  });

  /// A policy that never retries.
  static const RetryPolicy none = RetryPolicy(maxRetries: 0);

  /// How many times a request is sent again after the first send fails.
  final int maxRetries;

  /// The wait before the first retry. Each later retry waits twice as long as
  /// the one before it.
  final Duration baseDelay;

  /// How far a wait strays from its nominal length, as a fraction of it: 0.2
  /// spreads each wait over 80 % to 120 % of the nominal one.
  final double jitter;

  /// The longest `Retry-After` the policy honours. A server that asks for more
  /// gets no retry, so a screen is never held for it.
  final Duration maxRetryAfter;

  /// The response statuses that are worth another try.
  final Set<int> statuses;

  /// The wait before retry number [attempt], counting from 0.
  ///
  /// It is [baseDelay] doubled [attempt] times, scaled by a factor from
  /// `1 - jitter` up to `1 + jitter`. [random], from `0` up to but not
  /// including `1`, picks the factor: `0` gives the shortest wait, `0.5` the
  /// nominal one and a value just under `1` the longest. With the defaults the
  /// waits are 400 to 600 ms, then 800 to 1200 ms.
  ///
  /// The doubling stops at 2^30, so a huge [attempt] gives a very long wait
  /// instead of wrapping around to none.
  Duration backoff(int attempt, double random) {
    final doublings = math.pow(2, attempt.clamp(0, _maxDoublings));
    return baseDelay * (doublings * (1 - jitter + 2 * jitter * random));
  }
}
