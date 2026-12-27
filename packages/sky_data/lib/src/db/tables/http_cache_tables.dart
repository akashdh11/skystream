import 'package:drift/drift.dart';

/// One row per cached HTTP response, keyed by the cache key: the request's own
/// when it gave one (`SkyNetExtra.cacheKey`), and otherwise `GET`, a space and
/// the full address, then a newline and the language when the request sent one
/// (`httpCacheKey`).
///
/// [headersJson] is the response headers as JSON, an object from each header
/// name to the list of every value sent for it, in the order sent. [body] is
/// the bytes after any content encoding was undone, and [sizeBytes] is their
/// number: the bound on the cache's size counts bodies only, and counts them
/// from this column.
///
/// [storedAtMs] is when the response was stored, indexed because pruning goes
/// by it; [expiresAtMs] is when it stops being fresh. Both are milliseconds
/// since the epoch. [etag] and [lastModified] are the validators the server
/// sent, null when it sent none.
///
/// **The body is the last column, on purpose.** SQLite keeps a row's columns in
/// the order they are declared, and a body of more than about 4 KiB continues
/// on overflow pages, so a column declared after it can only be reached by
/// following them. With the body last, a statement that does not ask for it,
/// such as the checks a prune makes of [storedAtMs], [expiresAtMs] and
/// [sizeBytes], reads the other columns without following those pages.
@DataClassName('HttpCacheRow')
@TableIndex(name: 'http_cache_entries_stored_at_ms', columns: {#storedAtMs})
class HttpCacheEntries extends Table {
  TextColumn get key => text()();
  IntColumn get statusCode => integer()();
  TextColumn get headersJson => text()();
  TextColumn get etag => text().nullable()();
  TextColumn get lastModified => text().nullable()();
  IntColumn get storedAtMs => integer()();
  IntColumn get expiresAtMs => integer()();
  IntColumn get sizeBytes => integer()();
  BlobColumn get body => blob()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
