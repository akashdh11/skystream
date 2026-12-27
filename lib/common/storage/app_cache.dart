import 'package:skystream/core/logger/app_logger.dart' show talker;

/// One thing the app keeps on disk and can get again: what "Clear cache"
/// empties, one owner at a time (plan 6F, contract 4).
///
/// Each owner clears its own by name. Nothing empties a whole folder: on a
/// phone the cache folder also holds TorrServer's open database, the web view's
/// files and downloads on their way.
abstract interface class AppCache {
  /// Its name in the log.
  String get id;

  /// How many bytes it holds on disk, counted off the UI isolate.
  Future<int> bytes();

  /// Removes what it holds, and leaves its owner working: what is on the
  /// screen stays, and what is asked for next is made or fetched again.
  ///
  /// Something it cannot remove does not keep the rest: it throws once all has
  /// been tried.
  Future<void> clear();
}

/// An [AppCache] whose owner has the two calls already.
final class OwnedCache implements AppCache {
  const OwnedCache(
    this.id, {
    required Future<int> Function() bytes,
    required Future<void> Function() clear,
  }) : _bytes = bytes,
       _clear = clear;

  @override
  final String id;

  final Future<int> Function() _bytes;
  final Future<void> Function() _clear;

  @override
  Future<int> bytes() => _bytes();

  @override
  Future<void> clear() => _clear();
}

/// Every [AppCache] of the app, counted and emptied together.
///
/// One that fails, or never ends, keeps none of the others from it. It is named
/// in the log by its [AppCache.id] and the type of its error, whose text may
/// hold a path or a title.
final class AppCaches {
  AppCaches(Iterable<AppCache> caches) : _caches = List.unmodifiable(caches);

  final List<AppCache> _caches;
  Future<bool>? _clearing;

  /// How many bytes they hold together. One that cannot be counted, or takes
  /// longer than [limit], counts as nothing.
  Future<int> bytes({Duration limit = const Duration(minutes: 1)}) async {
    final counts = await Future.wait([
      for (final cache in _caches) _countOf(cache, limit),
    ]);
    return counts.fold<int>(0, (sum, bytes) => sum + bytes);
  }

  Future<int> _countOf(AppCache cache, Duration limit) async {
    try {
      return await cache.bytes().timeout(limit);
    } on Object catch (error) {
      talker.warning(
        'Cache ${cache.id}: its size could not be read (${error.runtimeType})',
      );
      return 0;
    }
  }

  /// Empties them one after the other, and says whether every one was emptied:
  /// one that takes longer than [limit] goes on by itself, and counts as not.
  /// A call that comes while one runs joins it.
  Future<bool> clear({Duration limit = const Duration(minutes: 1)}) =>
      _clearing ??= _clearAll(limit).whenComplete(() => _clearing = null);

  Future<bool> _clearAll(Duration limit) async {
    var all = true;
    for (final cache in _caches) {
      try {
        await cache.clear().timeout(limit);
      } on Object catch (error) {
        all = false;
        talker.warning(
          'Cache ${cache.id}: not all of it could be cleared '
          '(${error.runtimeType})',
        );
      }
    }
    return all;
  }
}
