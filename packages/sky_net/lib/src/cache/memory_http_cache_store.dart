import 'package:collection/collection.dart';

import 'http_cache_store.dart';

/// An [HttpCacheStore] that keeps its responses in a [Map] in memory.
///
/// Nothing reaches the disk, so the responses are gone when the app exits. The
/// store has no expiry logic of its own: `read` returns a stale response as
/// readily as a fresh one, and [prune] looks only at
/// [CachedResponse.storedAt].
///
/// The store keeps the responses it is given, not copies of them, so nothing
/// may change a response's body after writing it.
class MemoryHttpCacheStore implements HttpCacheStore {
  MemoryHttpCacheStore();

  final Map<String, CachedResponse> _entries = {};

  @override
  Future<CachedResponse?> read(String key) async => _entries[key];

  @override
  Future<void> write(String key, CachedResponse value) async {
    _entries[key] = value;
  }

  /// Keeps the [maxEntries] responses with the newest
  /// [CachedResponse.storedAt]. A [maxEntries] of 0 or less empties the store.
  ///
  /// Of responses with the same `storedAt`, the one whose key entered the store
  /// first counts as the older.
  @override
  Future<void> prune({required int maxEntries}) async {
    final keep = maxEntries < 0 ? 0 : maxEntries;
    final excess = _entries.length - keep;
    if (excess <= 0) return;
    // mergeSort is stable, so equal storedAt values keep the order in which
    // their keys entered the map.
    final oldestFirst = _entries.entries.toList();
    mergeSort(
      oldestFirst,
      compare: (a, b) => a.value.storedAt.compareTo(b.value.storedAt),
    );
    for (final entry in oldestFirst.take(excess)) {
      _entries.remove(entry.key);
    }
  }
}
