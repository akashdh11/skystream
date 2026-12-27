import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:meta/meta.dart';

/// What the HTTP cache does for one request: how long an answer stays fresh,
/// and whether an old answer may stand in when the network fails.
///
/// A request opts in to the cache by carrying a policy in its options:
///
/// ```dart
/// dio.get<dynamic>(
///   '/movie/603',
///   options: Options(
///     extra: {SkyNetExtra.cache: HttpCachePolicy(ttl: Duration(hours: 6))},
///   ),
/// );
/// ```
///
/// A request without one is never read from the cache or written to it, unless
/// it joins a coalesced call started by a request with a policy. Only a GET is
/// cached, under one of two keys:
///
/// * the request's own, a non-empty `String` under `SkyNetExtra.cacheKey`,
///   which is the whole key. A caller whose address holds a secret, such as an
///   API key, gives a key without it, since the key is stored with the answer.
/// * otherwise [httpCacheKey], which holds the address and the
///   `Accept-Language` header and nothing else.
///
/// So do not opt in a request whose answer depends on another header, such as
/// `Authorization`: the cache would give one user's answer to another.
///
/// What is stored is any 200 without `no-store`, unless the policy's [storeIf]
/// refuses its body.
///
/// Opt in only API calls whose answers cannot be bot-check pages: JSON APIs
/// such as TMDB, Trakt and add-on manifests, never an extension's site pages.
/// The cache cannot tell a check page from the page asked for. It stores what
/// the clearance gate lets through, and a check page it stored would be the
/// answer for that address until it expires.
///
/// `HttpCacheStore` has no delete. A later answer that says `no-store` is not
/// stored, and leaves the older entry in place until it expires.
@immutable
class HttpCachePolicy {
  const HttpCachePolicy({
    required this.ttl,
    this.staleIfError = true,
    this.maxStale = const Duration(days: 7),
    this.notBefore,
    this.storeIf,
  });

  /// How many entries `HttpCacheStore.prune` is asked to keep, for whoever
  /// schedules the pruning. The cache itself never prunes: it leaves the store
  /// alone on the request path.
  static const int defaultMaxEntries = 1000;

  /// How long the answer to this request may be served as it is, from the
  /// moment the server gives or confirms it. After that the next request asks
  /// the server whether the answer changed, or fetches it again.
  ///
  /// An answer's age is fixed when it is stored or confirmed: the expiry is
  /// kept with it, and a later request's own [ttl] doesn't change it. So a
  /// [ttl] of zero stores an answer that is stale at once, but gets past none
  /// that is already there and still fresh. [notBefore] does that.
  final Duration ttl;

  /// Whether `StaleIfErrorInterceptor` may answer this request with a stored
  /// answer that has gone stale, when the network fails or the server answers
  /// with a 5xx. A request never joins a running call that says otherwise.
  final bool staleIfError;

  /// How long past its expiry (see [ttl]) a stored answer may still stand in
  /// when the request fails. An answer that went stale longer ago than this
  /// is not served, and the error reaches the caller.
  final Duration maxStale;

  /// The moment this request asks past: an answer stored before it counts as
  /// stale, whatever its age, so the server is asked, as for any stale one. An
  /// answer given or confirmed at the moment or later is served as it is until
  /// its [ttl] is over. Null asks past nothing.
  ///
  /// It is for a refresh by hand. Everything that belongs to one refresh
  /// carries the one moment, so that the first request asks the network and
  /// those after it take its answer. A request with a moment never joins a
  /// running call that has another one, or none.
  ///
  /// When the request fails, the older answer may still stand in (see
  /// [staleIfError]). It counts in whole milliseconds, as a store may keep its
  /// times no finer.
  final DateTime? notBefore;

  /// Whether an answer may be stored, given its body as the server sent it,
  /// after gzip and not parsed, and its headers. Null stores every answer the
  /// cache would store otherwise: a 200 without `no-store`.
  ///
  /// A caller whose server can answer with a 200 that is not the answer asked
  /// for, such as a proxy's HTML page in front of a JSON API, keeps such a
  /// body out of the store with it. The answer still reaches the caller, as
  /// it came, and the next request asks the network again. It is asked of a
  /// new body only: a 304 refreshes an entry already stored without asking
  /// it, and an answer the store gives, fresh or stale, is served as it is.
  ///
  /// It is given bytes, never a parsed body, since the one call that coalesced
  /// requests share reads bytes. What it is given is read-only, and one that
  /// throws counts as refusing.
  final bool Function(Uint8List body, Map<String, List<String>> headers)?
  storeIf;
}

/// The key the HTTP cache keeps the answer to [options] under when the request
/// gives no key of its own (`SkyNetExtra.cacheKey`): `GET`, a space and the
/// full address. A request that sends an `Accept-Language` header adds a
/// newline and the header's value, since the answer is in that language.
///
/// No other header counts. A request's own key takes this one's place whole,
/// with nothing added to it.
String httpCacheKey(RequestOptions options) {
  final language = options.headers['Accept-Language'];
  return language == null
      ? 'GET ${options.uri}'
      : 'GET ${options.uri}\n$language';
}
