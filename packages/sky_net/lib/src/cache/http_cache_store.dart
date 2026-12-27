import 'dart:typed_data';

import 'package:meta/meta.dart';

/// A response the HTTP cache keeps: what it takes to serve the response again,
/// or to ask the server whether it has changed.
///
/// The [body] and the [headers] are held as they are, not copied. Nothing may
/// change either one once the response is built.
@immutable
class CachedResponse {
  const CachedResponse({
    required this.statusCode,
    required this.headers,
    required this.body,
    required this.storedAt,
    required this.expiresAt,
    this.etag,
    this.lastModified,
  });

  /// The HTTP status the server answered with.
  final int statusCode;

  /// The response headers: each name with every value the server sent for it,
  /// in the order it sent them.
  final Map<String, List<String>> headers;

  /// The response body as bytes, not parsed. These are the bytes after any
  /// content encoding, such as gzip, was undone.
  final Uint8List body;

  /// When the response was stored. [HttpCacheStore.prune] counts the response
  /// with the oldest [storedAt] as the first to go.
  final DateTime storedAt;

  /// When the response stops being fresh. After that it can still be
  /// revalidated, or served when the server cannot be reached.
  final DateTime expiresAt;

  /// The `ETag` the server sent, which a later request sends back as
  /// `If-None-Match` to ask whether the response changed. Null when the server
  /// sent none.
  final String? etag;

  /// The `Last-Modified` the server sent, which a later request sends back as
  /// `If-Modified-Since` to ask whether the response changed. Null when the
  /// server sent none.
  final String? lastModified;

  /// Whether the response can be served as it is: true while [now] is before
  /// [expiresAt]. A response that expires exactly at [now] is stale.
  ///
  /// So is one whose [storedAt] is after [now]: stored while the clock ran
  /// ahead, and read once it was set back. It would otherwise stay fresh for
  /// as long as the clock was ahead, across restarts for a store on disk.
  /// Stale, it is asked after, and a 304 dates it again (plan 3A's final fix
  /// wave; the final review's M4).
  bool isFresh(DateTime now) =>
      !now.isBefore(storedAt) && now.isBefore(expiresAt);

  /// Whether the server can be asked if the response changed: true when the
  /// response has an [etag] or a [lastModified].
  bool get canRevalidate => etag != null || lastModified != null;

  /// How many bytes the body takes up, for a store that caps its size.
  int get sizeBytes => body.length;

  /// A copy with the given fields replaced. A field that is left out keeps its
  /// value.
  ///
  /// [statusCode] and [body] carry over unchanged. When the server has just
  /// confirmed the response, give a new [storedAt] along with the new
  /// [expiresAt], so that [HttpCacheStore.prune] counts the response as new. A
  /// validator cannot be cleared this way: a null [etag] or [lastModified] is
  /// the same as leaving it out.
  CachedResponse copyWith({
    DateTime? storedAt,
    DateTime? expiresAt,
    Map<String, List<String>>? headers,
    String? etag,
    String? lastModified,
  }) => CachedResponse(
    statusCode: statusCode,
    headers: headers ?? this.headers,
    body: body,
    storedAt: storedAt ?? this.storedAt,
    expiresAt: expiresAt ?? this.expiresAt,
    etag: etag ?? this.etag,
    lastModified: lastModified ?? this.lastModified,
  );
}

/// Where the HTTP cache keeps its responses, each under a key.
///
/// A store holds what it is given and hands it back. It does not decide what is
/// fresh: `read` returns a stale response as readily as a fresh one, and
/// `HttpCacheInterceptor` looks at [CachedResponse.expiresAt] itself.
///
/// Every implementation must pass `checkHttpCacheStoreConformance`, from
/// `package:sky_net/testing.dart`.
abstract interface class HttpCacheStore {
  /// The response stored under [key], or null when there is none.
  ///
  /// The response comes back as it was written: the same status, headers, body
  /// and validators, and the same [CachedResponse.storedAt] and
  /// [CachedResponse.expiresAt] as instants, to the millisecond.
  Future<CachedResponse?> read(String key);

  /// Stores [value] under [key]. A response already stored under [key] is
  /// replaced whole, so none of its fields remain.
  Future<void> write(String key, CachedResponse value);

  /// Keeps the [maxEntries] responses with the newest
  /// [CachedResponse.storedAt], whenever they expire, and removes the rest. A
  /// [maxEntries] of 0 or less empties the store: a negative number does not
  /// mean "no limit", as it does for a `LIMIT` in SQLite.
  ///
  /// A store may remove more by rules of its own, such as responses long past
  /// their expiry.
  Future<void> prune({required int maxEntries});
}
