/// The keys sky_net reads and writes in dio's `extra` maps, on a request's
/// options and on a response.
///
/// Each key starts with `sky.`, so none clashes with a key that a caller or
/// another package puts in the same map.
abstract final class SkyNetExtra {
  /// Request: `true` means the request is never retried. It wins over
  /// [idempotent].
  static const String noRetry = 'sky.noRetry';

  /// Request: `true` says the request is safe to send twice, so that a POST
  /// carrying it may be retried.
  static const String idempotent = 'sky.idempotent';

  /// Request: `true` keeps the request out of coalescing: it never shares a
  /// network call with another request.
  static const String noCoalesce = 'sky.noCoalesce';

  /// Request: an `HttpCachePolicy` that opts the request in to the HTTP cache.
  static const String cache = 'sky.cache';

  /// Request: a non-empty `String`, the key the HTTP cache keeps and finds
  /// this request's answer under, in place of `httpCacheKey`'s. A caller whose
  /// address holds a secret gives a key without it.
  static const String cacheKey = 'sky.cacheKey';

  /// Response: how the HTTP cache answered a request that opted in with
  /// [cache]. It is one of:
  ///
  /// * `'fresh'`: a stored answer that had not expired, with no network call;
  /// * `'revalidated'`: a stale stored answer that the server confirmed with a
  ///   304;
  /// * `'stale'`: a stale stored answer, served because the network failed or
  ///   the server answered with a 5xx;
  /// * `'stored'`: the network's answer, which `HttpCacheWriteInterceptor`
  ///   handed to the store;
  /// * `'miss'`: the network's answer, which that interceptor did not store: it
  ///   said `no-store`, its status was not 200, the transformer did not keep
  ///   its body, or the policy's `storeIf` refused it.
  ///
  /// A response to a request that did not opt in has none, unless it joins a
  /// coalesced call started by a request with a policy. Neither has an answer
  /// that an interceptor in front of the write step resolved by itself, such as
  /// a bot-check page that the clearance gate could not solve.
  static const String cacheResult = 'sky.cacheResult';

  /// Response: `true` when the request joined a network call that another
  /// request had already started, so that its answer is a copy of the one that
  /// call fetched. The request that started the call is not marked.
  static const String coalesced = 'sky.coalesced';

  /// Request: `true` has the JSON transformer keep the body's bytes under
  /// [rawBody], for the HTTP cache to store.
  static const String keepRawBody = 'sky.keepRawBody';

  /// The decoded bytes of the body, a `Uint8List`, which the JSON transformer
  /// stores in the request options' `extra` when [keepRawBody] is set.
  static const String rawBody = 'sky.rawBody';

  /// Request: which retry this send is, counting from 1: the first retry
  /// carries 1, the second 2. The first send is not a retry.
  static const String attempt = 'sky.attempt';

  /// Request: `true` marks a request that sky_net sends on a caller's behalf,
  /// such as the one fetch that coalesced requests share. It is not coalesced
  /// again.
  static const String internal = 'sky.internal';
}
