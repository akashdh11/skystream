import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:sky_net/sky_net.dart'
    show CachedResponse, HttpCachePolicy, HttpCacheStore;

import '../db/app_database.dart';
import 'store_support.dart' show giveRoomBack;

/// The HTTP cache on disk: one row per response in `HttpCacheEntries`, so that
/// what the app fetched survives a restart. It passes the same checks as every
/// [HttpCacheStore] (`checkHttpCacheStoreConformance`).
///
/// **Responses.** A response is kept whole and comes back as it was written:
/// its status, its headers (each name with every value, in order, as JSON), its
/// body bytes, its validators, and the times it was stored and expires, to the
/// millisecond. The times come back as UTC instants. A write replaces the whole
/// row under its key.
///
/// **Only [prune] and [clear] remove.** [HttpCacheStore] has no delete of one
/// response. The app calls
/// `prune(maxEntries: HttpCachePolicy.defaultMaxEntries)` as an idle task, and
/// never on the request path; [clear] is for the person who empties the cache.
/// One prune applies three rules in one transaction, in this order:
///
/// 1. It drops the responses whose expiry plus `maxStale` has passed. Such a
///    response can no longer stand in for a failed request
///    ([HttpCachePolicy.maxStale]), so nothing would read it again, as long as
///    the store's `maxStale` is at least the longest one any request uses (see
///    the constructor).
/// 2. It keeps the `maxEntries` newest by `storedAt`, and drops the rest. Of
///    responses stored at the same millisecond, the smaller keys stay. A
///    `maxEntries` of 0 or less empties the store.
/// 3. It drops the oldest responses, in that same order, until the bodies that
///    are left add up to at most `maxBytes`. A response whose body alone is
///    over the bound goes, and every older one with it. Only bodies count, not
///    headers or keys.
///
/// The expiry rule goes first so that a response nothing can use does not take
/// up a place in the count or room in the byte bound. Then the prune gives the
/// room it freed in the file back to the system.
///
/// **No view.** Reads and writes are asynchronous, and there is nothing to
/// warm. A prune decides from the key, the two times and the size of each row
/// (each row carries its size), and `body` is the last column of the table, so
/// SQLite reads those without following the overflow pages a large body
/// continues on.
class DriftHttpCacheStore implements HttpCacheStore {
  /// A store over [db]'s HTTP cache. A [prune] keeps at most [maxBytes] of
  /// bodies and drops responses that went stale more than [maxStale] ago,
  /// counted by [clock], the device's clock when none is given. Neither may be
  /// negative.
  ///
  /// [maxStale] is one number for every request, so it must be at least the
  /// longest [HttpCachePolicy.maxStale] any request uses: a request whose policy
  /// has a longer one would find its response already pruned. The default is
  /// the policy's own default.
  DriftHttpCacheStore(
    AppDatabase db, {
    int maxBytes = 64 * 1024 * 1024,
    Duration maxStale = const Duration(days: 7),
    DateTime Function()? clock,
  }) : _db = db,
       _maxBytes = RangeError.checkNotNegative(maxBytes, 'maxBytes'),
       _maxStale = _checkNotNegative(maxStale),
       _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final int _maxBytes;
  final Duration _maxStale;
  final DateTime Function() _clock;

  @override
  Future<CachedResponse?> read(String key) async {
    final row = await (_db.select(
      _db.httpCacheEntries,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row == null ? null : _responseOf(row);
  }

  @override
  Future<void> write(String key, CachedResponse value) async {
    await _db
        .into(_db.httpCacheEntries)
        .insert(
          HttpCacheEntriesCompanion(
            key: Value(key),
            statusCode: Value(value.statusCode),
            headersJson: Value(jsonEncode(value.headers)),
            body: Value(value.body),
            etag: Value(value.etag),
            lastModified: Value(value.lastModified),
            storedAtMs: Value(value.storedAt.millisecondsSinceEpoch),
            expiresAtMs: Value(value.expiresAt.millisecondsSinceEpoch),
            sizeBytes: Value(value.body.length),
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  /// Applies the three rules in the class doc, in one transaction: if one
  /// fails, none of the removals stays.
  ///
  /// Once that has committed, it gives the room the removed responses took
  /// back to the system, up to 4096 pages (16 MiB at SQLite's default page
  /// size), with `PRAGMA incremental_vacuum`: the bodies are most of the
  /// file, and without it the file would keep the largest size the cache ever
  /// had. Room it leaves goes at a later prune.
  @override
  Future<void> prune({required int maxEntries}) async {
    // SQLite reads a negative LIMIT as no limit, so a negative maxEntries must
    // not reach it: it means nothing is kept.
    final keep = math.max(0, maxEntries);
    await _db.transaction(() async {
      final entries = _db.httpCacheEntries;

      // 1. Past expiry plus maxStale: expiresAt + maxStale < now.
      final staleBefore =
          _clock().millisecondsSinceEpoch - _maxStale.inMilliseconds;
      await (_db.delete(
        entries,
      )..where((t) => t.expiresAtMs.isSmallerThanValue(staleBefore))).go();

      // 2. Beyond the newest `keep`. The keys are chosen inside SQLite, and
      // the statement returns no rows: a delete that returned what it removed
      // would send every body it removed to the main isolate.
      final newest = _db.selectOnly(entries)
        ..addColumns([entries.key])
        ..orderBy(_newestFirst(entries))
        ..limit(keep);
      await (_db.delete(
        entries,
      )..where((t) => t.key.isNotInQuery(newest))).go();

      // 3. Beyond the bytes. The running total of sizes from the newest down
      // is a window function, which drift's query builder cannot write.
      await _db.customUpdate(
        _deleteBeyondBytes,
        variables: [Variable.withInt(_maxBytes)],
        updates: {entries},
      );
    });
    await _db.customStatement('PRAGMA incremental_vacuum(4096)');
  }

  /// How many bytes of bodies the cache holds: what [prune]'s bound counts.
  /// Read from each row's size, without the bodies.
  Future<int> totalBytes() async {
    final size = _db.httpCacheEntries.sizeBytes.sum();
    final row = await (_db.selectOnly(
      _db.httpCacheEntries,
    )..addColumns([size])).getSingle();
    return row.read(size) ?? 0;
  }

  /// Deletes every response, and then gives the room back to the system
  /// ([giveRoomBack]). A response that arrives meanwhile is kept: the cache
  /// goes on working.
  Future<void> clear() async {
    await _db.delete(_db.httpCacheEntries).go();
    await giveRoomBack(_db);
  }
}

/// Deletes each response whose body, with those of every newer one, adds up to
/// more than the bound (`?`). The order is the one the entry count uses: newest
/// first by `stored_at_ms`, then by ascending `key`, and the frame is spelled
/// out because the default one lumps rows that tie in the ordering together.
const String _deleteBeyondBytes = '''
DELETE FROM http_cache_entries WHERE "key" IN (
  SELECT "key" FROM (
    SELECT "key", SUM(size_bytes) OVER (
      ORDER BY stored_at_ms DESC, "key" ASC
      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS bytes_from_newest
    FROM http_cache_entries
  ) WHERE bytes_from_newest > ?
)''';

/// The order the entry count and the byte bound share: newest first, then the
/// smaller key.
List<OrderingTerm> _newestFirst($HttpCacheEntriesTable entries) => [
  OrderingTerm.desc(entries.storedAtMs),
  OrderingTerm.asc(entries.key),
];

Duration _checkNotNegative(Duration maxStale) {
  if (maxStale.isNegative) {
    throw ArgumentError.value(maxStale, 'maxStale', 'must not be negative');
  }
  return maxStale;
}

CachedResponse _responseOf(HttpCacheRow row) => CachedResponse(
  statusCode: row.statusCode,
  headers: _headersOf(row.headersJson),
  body: row.body,
  storedAt: DateTime.fromMillisecondsSinceEpoch(row.storedAtMs, isUtc: true),
  expiresAt: DateTime.fromMillisecondsSinceEpoch(row.expiresAtMs, isUtc: true),
  etag: row.etag,
  lastModified: row.lastModified,
);

/// The headers from their JSON: an object from each name to a list of strings.
Map<String, List<String>> _headersOf(String json) => {
  for (final MapEntry(:key, :value)
      in (jsonDecode(json) as Map<String, Object?>).entries)
    key: List<String>.from(value! as List<Object?>),
};
