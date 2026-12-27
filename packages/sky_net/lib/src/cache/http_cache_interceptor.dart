import 'dart:async';
import 'dart:collection' show UnmodifiableMapView;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';

import '../config/sky_net_extra.dart';
import '../outage.dart';
import 'http_cache_policy.dart';
import 'http_cache_store.dart';

/// The key in a request's `extra` under which [HttpCacheInterceptor] hands the
/// stale entry it found to the interceptors behind it: [HttpCacheInterceptor]
/// itself, to settle a 304, and [StaleIfErrorInterceptor], to answer a failure.
///
/// It is not one of the public [SkyNetExtra] keys. The value is a
/// [CachedResponse], and the interceptors take it off the request when they
/// are done with it: [HttpCacheWriteInterceptor] when a 200 has replaced the
/// entry, and [StaleIfErrorInterceptor] when an error leaves the chain. A
/// retry, or a send the gate makes again, carries it to the next send, which
/// falls back to it if the store has no entry by then.
const String _keptEntry = 'sky.cache.keptEntry';

/// The key in a request's `extra` under which [HttpCacheInterceptor] keeps the
/// cache key it decided on in `onRequest`, for the 304 it settles and for
/// [HttpCacheWriteInterceptor].
///
/// The request that reaches them is not the one that left: an interceptor
/// behind the cache may have moved it, as the clearance gate does for a site
/// that changed domain, and a retry sends the moved request again. The answer
/// belongs to the address the caller asked for. Like [_keptEntry] it is private
/// and taken off the request when the exchange is settled.
///
/// Named for what it holds, the key decided on, so it can't be taken for
/// [SkyNetExtra.cacheKey], the request's own, which [_keyFor] reads a few
/// lines from it (plan 3A's final fix wave, item 3).
const String _decidedKey = 'sky.cache.key';

const String _stored = 'stored';
const String _fresh = 'fresh';
const String _revalidated = 'revalidated';
const String _stale = 'stale';
const String _miss = 'miss';

const int _notModifiedStatus = 304;

/// The headers a 304 never changes in the stored response.
///
/// The stored body is already decoded, so what describes the body's encoding
/// or length, or how the connection was used, stays as it was. The content
/// type stays too: some servers put a default one on every 304, and the stored
/// body is not of that type.
const Set<String> _keptOnRevalidation = {
  'connection',
  'content-encoding',
  'content-length',
  'content-range',
  'content-type',
  'keep-alive',
  'transfer-encoding',
};

DateTime _systemNow() => clock.now();

/// Answers GET requests that opted in with an [HttpCachePolicy] from a store
/// when it can. It is the first half of the HTTP cache: it reads the store and
/// settles a 304. Storing what the network answers is the second half, the job
/// of [HttpCacheWriteInterceptor], which goes behind the clearance gate.
///
/// A request opts in with `Options(extra: {SkyNetExtra.cache: policy})`. Only a
/// GET without a body, and not one that asks for `ResponseType.stream`, is
/// cached. Every other request goes through untouched. The key is the
/// request's own when it gives one, a non-empty `String` under
/// [SkyNetExtra.cacheKey], and [httpCacheKey] otherwise.
///
/// For a request that opted in, the entry in the [HttpCacheStore] decides:
///
/// * **Fresh**, before its expiry: the request is answered from the entry. It
///   never reaches the network or the interceptors added after this one. A
///   policy with a [HttpCachePolicy.notBefore] asks more of the entry: one
///   stored before that moment is stale, whatever its age.
/// * **Stale**, past its expiry: the request goes out with `If-None-Match` (from
///   the entry's `ETag`) and `If-Modified-Since` (from its `Last-Modified`), the
///   ones it has. A 304 answers the request from the entry, and the entry is
///   kept for another [HttpCachePolicy.ttl] from now. Its stored time moves to
///   now as well, so that `HttpCacheStore.prune` counts it as new. The headers
///   of the 304 take the place of the entry's, but for those that describe the
///   stored body. A 304 confirms a body the server sent before, so this
///   interceptor writes the refresh itself, ahead of the gate. A 200 replaces
///   the entry, and [HttpCacheWriteInterceptor] stores it.
/// * **Missing**: the request goes out as it is.
///
/// This interceptor asks the transformer to keep the raw body of what comes
/// back (`SkyNetExtra.keepRawBody`) and lets a 200 pass untouched, with the
/// entry it found beside it, for the write step. It must not store a 200
/// itself. Dio runs the response handlers in the order the interceptors were
/// added, so what is stored here is stored before the clearance gate has seen
/// the answer, and a bot-check page, which is a 200, would be stored as the
/// answer for the address.
///
/// `Response.extra[SkyNetExtra.cacheResult]` says what happened. This class sets
/// `'fresh'`, for an answer from an entry that had not expired, and
/// `'revalidated'`, for a stale entry that the server confirmed with a 304.
/// [HttpCacheWriteInterceptor] sets `'stored'` and `'miss'`, and
/// [StaleIfErrorInterceptor] sets `'stale'`.
///
/// ### What the cache does not do
///
/// * **Wait for the store to write.** The write after a 304 is not awaited, nor
///   is the write step's, so a store backed by a disk never delays a response.
///   The cost is that an identical request right after may find nothing.
/// * **Fail on the store.** A write that fails is ignored, and a read that
///   fails is a miss.
/// * **Prune the store.** That is for whoever schedules it, with
///   [HttpCachePolicy.defaultMaxEntries].
/// * **Give out what it keeps.** The body and headers of a hit are copies, and
///   so are those the cache stores: a caller who changes its bytes changes
///   nothing else.
///
/// ### What a hit looks like
///
/// The response is built from the entry through `Dio.transformer`, with the
/// request's own response type, decoder and options, so the caller gets what
/// the network would have given: a `Map` for JSON, text for
/// `ResponseType.plain`, bytes for `ResponseType.bytes`. Its shapes are the
/// transformer's: an empty body without a content type is `''`. Dio nulls an
/// empty string only inside its own dispatch, which an interceptor cannot
/// reach, so a caller who asks for a `Map` or a `List` from an endpoint that
/// may answer with nothing gets a `DioException` here, as after a retry or a
/// coalesced call.
///
/// An entry that cannot be decoded for a fresh hit is treated as missing, and
/// the request goes to the network. One that cannot be decoded after a 304
/// fails the request with that error, as the 200 would have. A request's own
/// `responseDecoder` runs on the empty body of the 304 as well, since dio reads
/// the body of a status it refuses: one that cannot take an empty body fails
/// there, before this interceptor sees the 304.
///
/// ### Where it goes
///
/// The chain is, in this order: `CoalescingInterceptor`, this interceptor, the
/// clearance gate, `RetryInterceptor`, [HttpCacheWriteInterceptor],
/// [StaleIfErrorInterceptor]. This one goes before the gate and retry: a fresh
/// hit skips the wait for the clearance, and the 304 is settled before retry
/// sees it. It settles a 304 in `onError` (the default `validateStatus` refuses
/// it) and in `onResponse` (a `validateStatus` that accepts it), and no other
/// failure. A failure it passes on is for [StaleIfErrorInterceptor].
///
/// The answer is kept under the key this interceptor worked out when the
/// request came in, whatever an interceptor behind it does to the request on
/// the way, such as the clearance gate moving it to another domain.
///
/// Time comes from the `clock` argument, which defaults to `clock.now()` from
/// `package:clock`, so that tests can drive it.
class HttpCacheInterceptor extends Interceptor {
  /// Creates an interceptor for [dio], the client it is added to, that keeps
  /// answers in [store].
  ///
  /// [dio] is used for its `transformer` only; the interceptor sends nothing.
  HttpCacheInterceptor({
    required this._dio,
    required this._store,
    DateTime Function()? clock,
  }) : _now = clock ?? _systemNow;

  final Dio _dio;
  final HttpCacheStore _store;
  final DateTime Function() _now;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final policy = _policyOf(options);
    if (policy == null) {
      handler.next(options);
      return;
    }
    // A retry, or a send the gate makes again, arrives with the extra of the
    // send before it. It keeps that send's key: the options may have been moved
    // since, and the answer belongs to the address the caller asked for. The
    // entry is read afresh, as the store may have changed. If the store has
    // none now, pruned since or failing to read, the entry the earlier send
    // kept stands in: this send still carries the validators the earlier one
    // put on its headers, and a 304 to them is settled from that entry. The
    // raw body the earlier send left is dropped. It belongs to its answer, a
    // bot-check page perhaps, and must not be taken for this one's.
    //
    // The validators the earlier send put on for its entry are taken off
    // first, and only the entry this send settles a 304 from puts its own back:
    // an entry the store changed meanwhile, to one with the other kind of
    // validator or to a fresh one that does not decode, must not be asked
    // after with the earlier entry's (1H Ruling 35 (a)).
    final earlier = options.extra[_decidedKey];
    final key = earlier is String ? earlier : _keyFor(options);
    final keptBefore = options.extra.remove(_keptEntry);
    if (keptBefore is CachedResponse) {
      _dropValidatorsOf(keptBefore, options.headers);
    }
    options.extra
      ..[_decidedKey] = key
      ..remove(SkyNetExtra.rawBody);
    var entry =
        await _read(key) ?? (keptBefore is CachedResponse ? keptBefore : null);
    if (entry != null &&
        entry.isFresh(_now()) &&
        !_isBefore(policy.notBefore, entry)) {
      final hit = await _tryAnswer(_dio, options, entry, _fresh);
      if (hit != null) {
        options.extra.remove(_decidedKey);
        handler.resolve(hit);
        return;
      }
      // An entry that does not decode is no use, not even to ask the server.
      entry = null;
    }
    if (entry != null) {
      options.extra[_keptEntry] = entry;
      final etag = entry.etag;
      if (etag != null) {
        options.headers['If-None-Match'] = etag;
      }
      final lastModified = entry.lastModified;
      if (lastModified != null) {
        options.headers['If-Modified-Since'] = lastModified;
      }
    }
    options.extra[SkyNetExtra.keepRawBody] = true;
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final options = response.requestOptions;
    final policy = _policyOf(options);
    final kept = options.extra[_keptEntry];
    if (policy == null ||
        kept is! CachedResponse ||
        response.statusCode != _notModifiedStatus) {
      // A new body is not stored here, and nothing is taken off the request:
      // the write step, behind the gate, needs the raw body, the key and the
      // entry.
      handler.next(response);
      return;
    }
    // The request's validateStatus accepted the 304.
    final key = _takeKey(options);
    options.extra
      ..remove(_keptEntry)
      ..remove(SkyNetExtra.rawBody);
    final Response<dynamic> revalidated;
    try {
      revalidated = await _revalidate(
        options,
        key,
        kept,
        policy,
        response.headers.map,
      );
    } on Object catch (error, stackTrace) {
      handler.reject(_asDioException(error, options, stackTrace));
      return;
    }
    handler.next(revalidated);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final policy = _policyOf(options);
    final kept = options.extra[_keptEntry];
    final response = err.response;
    if (policy == null ||
        kept is! CachedResponse ||
        err.type != DioExceptionType.badResponse ||
        response == null ||
        response.statusCode != _notModifiedStatus) {
      handler.next(err);
      return;
    }
    final key = _takeKey(options);
    options.extra
      ..remove(_keptEntry)
      ..remove(SkyNetExtra.rawBody);
    final Response<dynamic> revalidated;
    try {
      revalidated = await _revalidate(
        options,
        key,
        kept,
        policy,
        response.headers.map,
      );
    } on Object catch (error, stackTrace) {
      handler.reject(_asDioException(error, options, stackTrace));
      return;
    }
    handler.resolve(revalidated);
  }

  /// Keeps [kept] under [key] for another [HttpCachePolicy.ttl], as the server
  /// has just confirmed it with a 304 whose headers are [notModified], and
  /// answers [options] from it.
  Future<Response<dynamic>> _revalidate(
    RequestOptions options,
    String key,
    CachedResponse kept,
    HttpCachePolicy policy,
    Map<String, List<String>> notModified,
  ) {
    final now = _now();
    final refreshed = kept.copyWith(
      storedAt: now,
      expiresAt: now.add(policy.ttl),
      headers: _refreshedHeaders(kept.headers, notModified),
      etag: _firstValue(notModified, 'etag'),
      lastModified: _firstValue(notModified, 'last-modified'),
    );
    _saveQuietly(_store, key, refreshed);
    return _answerFrom(_dio, options, refreshed, _revalidated);
  }

  /// The entry stored under [key], or null if there is none or the store fails.
  Future<CachedResponse?> _read(String key) async {
    try {
      return await _store.read(key);
    } on Object {
      return null;
    }
  }
}

/// Stores what the network answers, once every interceptor in front of it has
/// had its say. It is the second half of the HTTP cache: [HttpCacheInterceptor]
/// reads the store and settles a 304, and this class writes the new answers.
///
/// For a request that opted in with an [HttpCachePolicy] it stores a 200 unless
/// the answer says `Cache-Control: no-store`, or the policy's
/// [HttpCachePolicy.storeIf] refuses it. What is stored is the body as the
/// server sent it, after gzip and not parsed, so that a later request for
/// another type decodes it for itself: the bytes the transformer kept in
/// `SkyNetExtra.rawBody` (it keeps them when `HttpCacheInterceptor` asks, as
/// `BackgroundJsonTransformer` does), or `data` for a `ResponseType.bytes`
/// request. The body and the headers are copies. The entry goes under the key
/// [HttpCacheInterceptor] worked out when the request came in, and
/// `Response.extra[SkyNetExtra.cacheResult]` becomes `'stored'`.
///
/// Any other answer is not stored, and the result is `'miss'`: a status other
/// than 200, `no-store`, a body the transformer did not keep, or one `storeIf`
/// refused. Either way the caller gets the answer as it came. Whatever the
/// answer, the raw body, the key and the entry that [HttpCacheInterceptor] left
/// on the request's `extra` are taken off it. The write is not awaited and a
/// failure in it is ignored, so a store backed by a disk never delays a
/// response.
///
/// A response that already says how the cache answered it is left alone. That
/// is the answer [HttpCacheInterceptor] built from the stored entry when a 304
/// reached `onResponse`, which it passes on down the chain.
///
/// ### Why it goes behind the gate
///
/// Dio runs the response handlers in the order the interceptors were added. A
/// new answer stored by an interceptor in front of the clearance gate, the
/// cache itself for one, is stored before the gate has looked at it. A
/// bot-check page is a 200. It would be stored as the answer for the address,
/// and when the gate had solved the check and sent the request again, the new
/// send would find the page fresh in the store and the caller would get the
/// check again, for the whole [HttpCachePolicy.ttl].
///
/// Here, behind the gate and behind `RetryInterceptor`, an answer that the gate
/// replaced or resolved on its own never arrives, because an interceptor that
/// resolves a response in `onResponse` ends the response handlers:
///
/// * A check page the gate replaced after a solve is not stored. The send the
///   gate makes again goes through the whole chain, the cache and this class
///   included, and the real page it gets is stored by that pass.
/// * A check page the gate could not solve, and answers with itself, is not
///   stored either. That response never passes through here, so it carries no
///   cache result, and what the cache left on its options stays there: the
///   key, the stale entry if there was one, and the page's raw body. If the
///   request is sent again, the cache drops that raw body and reads the store
///   afresh.
///
/// If the gate lets an answer through, this class cannot tell a check page from
/// a good answer, and stores it. A request on a protected site that is not an
/// API call should not opt in to the cache.
///
/// ### Where it goes
///
/// The chain is, in this order: `CoalescingInterceptor`, [HttpCacheInterceptor],
/// the clearance gate, `RetryInterceptor`, this interceptor,
/// [StaleIfErrorInterceptor]. A retry that succeeds returns the answer of its
/// own pass through the chain, which this class has stored, and resolves the
/// request with it.
///
/// Time comes from the `clock` argument, which defaults to `clock.now()` from
/// `package:clock`, so that tests can drive it.
class HttpCacheWriteInterceptor extends Interceptor {
  /// Creates an interceptor that stores answers in [store].
  HttpCacheWriteInterceptor({required this._store, DateTime Function()? clock})
    : _now = clock ?? _systemNow;

  final HttpCacheStore _store;
  final DateTime Function() _now;

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final options = response.requestOptions;
    final policy = _policyOf(options);
    if (policy == null || response.extra.containsKey(SkyNetExtra.cacheResult)) {
      handler.next(response);
      return;
    }
    final key = _takeKey(options);
    final rawBody = options.extra.remove(SkyNetExtra.rawBody);
    options.extra.remove(_keptEntry);
    var result = _miss;
    if (response.statusCode == 200 && !_forbidsStoring(response.headers)) {
      final body =
          rawBody ??
          (options.responseType == ResponseType.bytes ? response.data : null);
      if (body is List<int>) {
        // Copies: the raw body is the transformer's own chunk, and for
        // ResponseType.bytes the very list the caller gets as `data`.
        final bytes = Uint8List.fromList(body);
        final headers = _copyOf(response.headers.map);
        if (_mayStore(policy, bytes, headers)) {
          final now = _now();
          _saveQuietly(
            _store,
            key,
            CachedResponse(
              statusCode: 200,
              headers: headers,
              body: bytes,
              storedAt: now,
              expiresAt: now.add(policy.ttl),
              etag: response.headers['etag']?.firstOrNull,
              lastModified: response.headers['last-modified']?.firstOrNull,
            ),
          );
          result = _stored;
        }
      }
    }
    response.extra = {...response.extra, SkyNetExtra.cacheResult: result};
    handler.next(response);
  }
}

/// Whether [entry] was stored before [moment], a policy's
/// [HttpCachePolicy.notBefore]. Both count in whole milliseconds, as a store
/// may keep its times no finer: an answer that came just after the moment must
/// not read as one from before it.
bool _isBefore(DateTime? moment, CachedResponse entry) =>
    moment != null &&
    entry.storedAt.millisecondsSinceEpoch < moment.millisecondsSinceEpoch;

/// Whether [policy] lets an answer with [body] and [headers] be stored: always
/// when it has no [HttpCachePolicy.storeIf]. The predicate is given read-only
/// views, so it cannot change what is stored, and one that throws refuses: a
/// predicate must not turn an answer into a failure.
bool _mayStore(
  HttpCachePolicy policy,
  Uint8List body,
  Map<String, List<String>> headers,
) {
  final storeIf = policy.storeIf;
  if (storeIf == null) return true;
  try {
    return storeIf(
      body.asUnmodifiableView(),
      UnmodifiableMapView({
        for (final MapEntry(:key, :value) in headers.entries)
          key: List<String>.unmodifiable(value),
      }),
    );
  } on Object {
    return false;
  }
}

/// Answers a request that failed from the stale entry [HttpCacheInterceptor]
/// kept for it, when the network is down or the server is in trouble.
///
/// It answers a failure that says the server could not be reached or could not
/// serve: a connection error, a connect, send or receive timeout, a connection
/// that broke after the request went out, or a 5xx. dio reports a broken
/// connection as `unknown`, with a `SocketException` or an `HttpException`
/// inside, but a `RedirectException` is not one: a redirect loop or limit is
/// the server's answer. `RetryInterceptor` counts the same failures, with the
/// same rule. This interceptor passes on every other failure, so that a 404 or
/// a refused certificate reaches the caller, and so does a cancelled request.
///
/// The answer must come from an entry that went stale at most
/// [HttpCachePolicy.maxStale] ago, or that only the policy's
/// [HttpCachePolicy.notBefore] makes stale, and only for a policy with
/// [HttpCachePolicy.staleIfError] on. It is built as a hit is, from a copy of
/// the entry, with `Response.extra[SkyNetExtra.cacheResult]` set to `'stale'`.
/// A request that opted in but found no entry gets its error. So does a request
/// that did not opt in, unless it joins a coalesced call started by a request
/// with a policy. An error it passes on leaves with none of the cache's
/// working state on its options: no kept entry, no key and no raw body, so a
/// screen that keeps the error does not keep a stored body with it.
///
/// Add it last, after `RetryInterceptor` and [HttpCacheWriteInterceptor]. Dio
/// runs the error handlers in the order they were added, so in every send a
/// failure meets retry first. A retry that cures it never reaches this
/// interceptor, and a failure that does reach it is one that retry gave up on or
/// did not try to cure. So the stale entry is served only after every retry has
/// had its turn.
///
/// Retry sends each retry through the whole chain again, so the failure of the
/// last retry meets this interceptor inside that send, and the answer is given
/// there. This interceptor does not ask whether it is in the first send or in a
/// retry, and does not look at `SkyNetExtra.attempt`. A rule that only the
/// first send is answered would never answer after a retry: the failure that
/// comes out of the retries is the last retry's own, with that retry's options
/// and their attempt number.
class StaleIfErrorInterceptor extends Interceptor {
  /// Creates an interceptor for [dio], the client it is added to.
  ///
  /// [dio] is used for its `transformer` only. [clock] is as for
  /// [HttpCacheInterceptor].
  StaleIfErrorInterceptor({required this._dio, DateTime Function()? clock})
    : _now = clock ?? _systemNow;

  final Dio _dio;
  final DateTime Function() _now;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final policy = options.extra[SkyNetExtra.cache];
    final kept = options.extra[_keptEntry];
    if (policy is! HttpCachePolicy ||
        !policy.staleIfError ||
        kept is! CachedResponse ||
        !_isOutage(err) ||
        _now().difference(kept.expiresAt) > policy.maxStale) {
      _dropWorkingState(options);
      handler.next(err);
      return;
    }
    final answer = await _tryAnswer(_dio, options, kept, _stale);
    if (answer == null) {
      _dropWorkingState(options);
      handler.next(err);
      return;
    }
    options.extra
      ..remove(_keptEntry)
      ..remove(_decidedKey);
    handler.resolve(answer);
  }
}

/// Takes what the cache left on [options] off them: the entry it kept, its key
/// and the raw body. An error that leaves the chain is the caller's, who may
/// keep it, and with it a stored body, for as long as a screen shows it.
///
/// [StaleIfErrorInterceptor] is the last of the chain, so nothing after it
/// needs them. When it passes an error on from inside a retry, the
/// interceptors of the sends around it see the same error, and decline it in
/// the same way.
///
/// Only a key that is there is removed. Every failure passes here, and dio
/// keeps the `extra` of a request that was built by hand as it was given: a
/// const map refuses every remove, even of a key it does not hold, and the
/// caller would get that refusal in place of its own error (1H's Ruling 35
/// (e)).
void _dropWorkingState(RequestOptions options) {
  final extra = options.extra;
  for (final key in const [_keptEntry, _decidedKey, SkyNetExtra.rawBody]) {
    if (extra.containsKey(key)) extra.remove(key);
  }
}

/// Takes off [headers] the validators an earlier send put on for [kept]: an
/// `If-None-Match` that is [kept]'s ETag, and an `If-Modified-Since` that is
/// its Last-Modified, whatever the case of the name. A validator with another
/// value is the caller's own, and stays.
///
/// The names are found first and removed one at a time, with `remove`. On
/// Dart 3.13.7, after `removeWhere` on any `LinkedHashMap` built with a custom
/// `equals`, as dio's header map is, a later read or write whose probe reaches
/// a removed slot hands `equals` the map's own marker for that slot, a
/// `List<dynamic>`, and dio's typed `(String, String)` equality throws on it.
/// `remove(key)` and `clear()` are safe, and so are a plain map and an
/// unordered `HashMap` with a custom `equals`.
void _dropValidatorsOf(CachedResponse kept, Map<String, dynamic> headers) {
  final stale = [
    for (final MapEntry(key: name, :value) in headers.entries)
      if (switch (name.toLowerCase()) {
        'if-none-match' => kept.etag != null && value == kept.etag,
        'if-modified-since' =>
          kept.lastModified != null && value == kept.lastModified,
        _ => false,
      })
        name,
  ];
  stale.forEach(headers.remove);
}

/// Whether [err] says the server could not be reached or could not serve: an
/// outage (see [isTransientOutage]), or a 5xx.
bool _isOutage(DioException err) =>
    isTransientOutage(err) ||
    (err.type == DioExceptionType.badResponse &&
        switch (err.response?.statusCode) {
          final int status => status >= 500 && status <= 599,
          null => false,
        });

/// The policy of [options] if the cache applies to the request, and null if
/// the request goes through untouched.
HttpCachePolicy? _policyOf(RequestOptions options) {
  if (options.method != 'GET' ||
      options.data != null ||
      options.responseType == ResponseType.stream) {
    return null;
  }
  final policy = options.extra[SkyNetExtra.cache];
  return policy is HttpCachePolicy ? policy : null;
}

/// Takes the key [HttpCacheInterceptor] decided on off [options]. A request it
/// did not see leave has none, and gets the key of the request as it is (see
/// [_keyFor]).
String _takeKey(RequestOptions options) {
  final key = options.extra.remove(_decidedKey);
  return key is String ? key : _keyFor(options);
}

/// The key the answer to [options] is kept and found under: the request's own,
/// a non-empty `String` under [SkyNetExtra.cacheKey], or else [httpCacheKey]'s.
///
/// The request's own key is taken whole. Nothing is added to it, not even the
/// `Accept-Language` that [httpCacheKey] adds, since the caller's key says
/// what the answer varies with. Any other value there, an empty `String`
/// included, is ignored.
String _keyFor(RequestOptions options) {
  final own = options.extra[SkyNetExtra.cacheKey];
  return own is String && own.isNotEmpty ? own : httpCacheKey(options);
}

/// The response [options] gets from [entry], with [result] as its cache result.
///
/// It is built through `Dio.transformer` from a copy of the body and the
/// headers, so nothing in it is shared with the store, and the request's own
/// response type, decoder and options decide what `data` is.
Future<Response<dynamic>> _answerFrom(
  Dio dio,
  RequestOptions options,
  CachedResponse entry,
  String result,
) async {
  final headers = Headers.fromMap(
    _copyOf(entry.headers),
    preserveHeaderCase: options.preserveHeaderCase,
  );
  final body = ResponseBody.fromBytes(
    Uint8List.fromList(entry.body),
    entry.statusCode,
    headers: headers.map,
  );
  try {
    final data = await dio.transformer.transformResponse(options, body);
    return Response<dynamic>(
      data: data,
      requestOptions: options,
      statusCode: entry.statusCode,
      headers: headers,
      extra: {SkyNetExtra.cacheResult: result},
    );
  } finally {
    // An earlier send of this request may have asked to keep the raw body.
    options.extra.remove(SkyNetExtra.rawBody);
  }
}

/// [_answerFrom], or null if the entry cannot be decoded.
Future<Response<dynamic>?> _tryAnswer(
  Dio dio,
  RequestOptions options,
  CachedResponse entry,
  String result,
) async {
  try {
    return await _answerFrom(dio, options, entry, result);
  } on Object {
    return null;
  }
}

/// The headers of a stored response once a 304 with [notModified] has
/// confirmed it: [stored] with each header of the 304 put in place of the one
/// of that name, but for [_keptOnRevalidation].
Map<String, List<String>> _refreshedHeaders(
  Map<String, List<String>> stored,
  Map<String, List<String>> notModified,
) {
  final merged = _copyOf(stored);
  for (final MapEntry(:key, :value) in notModified.entries) {
    final name = key.toLowerCase();
    if (_keptOnRevalidation.contains(name)) {
      continue;
    }
    // A name that is stored already keeps the spelling it has.
    final spelling = merged.keys.firstWhere(
      (existing) => existing.toLowerCase() == name,
      orElse: () => key,
    );
    merged[spelling] = List<String>.of(value);
  }
  return merged;
}

/// The first value of the header [name] in [headers], whatever the case of the
/// names, or null if there is none.
String? _firstValue(Map<String, List<String>> headers, String name) {
  for (final MapEntry(:key, :value) in headers.entries) {
    if (key.toLowerCase() == name) {
      return value.firstOrNull;
    }
  }
  return null;
}

/// Whether a response's `Cache-Control` says `no-store`.
bool _forbidsStoring(Headers headers) {
  for (final line in headers['cache-control'] ?? const <String>[]) {
    for (final directive in line.split(',')) {
      if (directive.split('=').first.trim().toLowerCase() == 'no-store') {
        return true;
      }
    }
  }
  return false;
}

/// Hands [entry] to [store] under [key] without waiting for it.
void _saveQuietly(HttpCacheStore store, String key, CachedResponse entry) {
  unawaited(_writeQuietly(store, key, entry));
}

Future<void> _writeQuietly(
  HttpCacheStore store,
  String key,
  CachedResponse entry,
) async {
  try {
    await store.write(key, entry);
  } on Object {
    // The answer has gone out already. A store that cannot keep it costs a
    // later request a trip to the network, nothing more.
  }
}

Map<String, List<String>> _copyOf(Map<String, List<String>> headers) => {
  for (final MapEntry(:key, :value) in headers.entries)
    key: List<String>.of(value),
};

DioException _asDioException(
  Object error,
  RequestOptions options,
  StackTrace stackTrace,
) => error is DioException
    ? error
    : DioException(
        requestOptions: options,
        error: error,
        stackTrace: stackTrace,
      );
