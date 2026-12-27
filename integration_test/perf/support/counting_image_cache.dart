/// The perf suites' image cache (plan 3B, Ruling 3B-27): Flutter's, with a
/// count of the loads that missed it. `PerfBinding` makes it, and a suite
/// reads it as `binding.imageLoads`. It needs no device:
/// `test/integration_support/counting_image_cache_test.dart` hands it loads
/// on the host, the kit's artwork among them.
library;

import 'package:flutter/painting.dart'
    show ImageCache, ImageErrorListener, ImageStreamCompleter;

/// Flutter's image cache, counting each load that missed it: per key in
/// [loads], and per the `debugLabel` of the completer the load gave in
/// [loadsByLabel]; and keeping each load's key with that label in
/// [labelsByKey] (plan 3E, M4).
///
/// The decode audit records an artwork's first frame whether it was decoded
/// or found in the cache, so it cannot tell a re-decode on scroll-back (F§5.5).
/// The cache can: [putIfAbsent] calls the loader it is handed only on a miss,
/// and a hit, pending, kept alive or live, calls none (F§3.4). So the loader
/// is wrapped, and counted as the cache calls it.
///
/// A key cannot say which image a miss was: `NfArtwork`'s is a
/// `ResizeImageKey`, whose fields are private and which has no `toString`.
/// The completer can: `NfArtworkImage`'s stream sets its `debugLabel` to the
/// image's URL, and `ResizeImage` adds " - Resized(w×h)" to it outside release
/// builds, so in a profile build too (Ruling 3B-33, I4; F§5.5). So a suite
/// tells a poster's re-decode, a label with `/poster/`, from a backdrop's
/// planned re-precache, a label with `/backdrop/`. A miss whose completer has
/// no label counts under `''`. The label is read as the loader returns the
/// completer: a provider that set its `debugLabel` later would count under
/// `''`, or under the label it had then. A loader that throws gives no
/// completer, and counts nothing.
///
/// Home's memory check counts each image decoded and held once, shown or
/// cached (plan 3E, Ruling 3E-20): the cache's own bytes, and each image live
/// but no longer held by the cache at its decode's size. A key tells the
/// cache which image to answer for (`statusForKey`), and its label which URL
/// it is, so [labelsByKey] keeps each key that missed with its latest label,
/// whatever the cache has let go of since: an image a widget still shows
/// after the cache evicted it is the one the check must find.
///
/// Counting costs three map updates per miss, and nothing on a hit. The maps
/// keep every key that missed, with what the key holds (an `NfArtworkImage`
/// and its URL), and every label, until [resetLoads]: little for a suite's
/// few hundred images, but without a bound for one over many more.
final class CountingImageCache extends ImageCache {
  final Map<Object, int> _loads = {};
  final Map<String, int> _loadsByLabel = {};
  final Map<Object, String> _labelsByKey = {};

  /// How many loads missed the cache, per key, since it was made or since
  /// [resetLoads]: a copy, which later misses leave as it is, and which
  /// cannot be changed.
  Map<Object, int> get loads => Map<Object, int>.unmodifiable(_loads);

  /// How many loads missed the cache, per the `debugLabel` of the completer
  /// each gave, `''` for none, since it was made or since [resetLoads]: a
  /// copy, which later misses leave as it is, and which cannot be changed.
  Map<String, int> get loadsByLabel =>
      Map<String, int>.unmodifiable(_loadsByLabel);

  /// Each key a load missed under since the cache was made or since
  /// [resetLoads], with the `debugLabel` of the completer its latest miss
  /// gave, `''` for none: a copy, which later misses leave as it is, and
  /// which cannot be changed.
  ///
  /// A key the cache has let go of since stays: [ImageCache.statusForKey]
  /// then tells an image still live, which a widget shows, from one the cache
  /// still holds, and from one gone.
  Map<Object, String> get labelsByKey =>
      Map<Object, String>.unmodifiable(_labelsByKey);

  /// Forgets every miss counted: clears [loads], [loadsByLabel] and
  /// [labelsByKey]. What the cache holds stays as it is.
  void resetLoads() {
    _loads.clear();
    _loadsByLabel.clear();
    _labelsByKey.clear();
  }

  /// Flutter's [ImageCache.putIfAbsent], with [loader] wrapped: when the
  /// cache calls it, a miss, the completer it returns is counted once under
  /// [key] in [loads] and once under its `debugLabel` in [loadsByLabel], and
  /// [key] is kept with that label in [labelsByKey], the label read as the
  /// loader returns. A loader that throws counts and keeps nothing. All three
  /// stay until [resetLoads].
  @override
  ImageStreamCompleter? putIfAbsent(
    Object key,
    ImageStreamCompleter Function() loader, {
    ImageErrorListener? onError,
  }) => super.putIfAbsent(key, () {
    final completer = loader();
    final label = completer.debugLabel ?? '';
    _loads.update(key, _onceMore, ifAbsent: _once);
    _loadsByLabel.update(label, _onceMore, ifAbsent: _once);
    _labelsByKey[key] = label;
    return completer;
  }, onError: onError);
}

/// A count with one more miss.
int _onceMore(int misses) => misses + 1;

/// The count of a first miss.
int _once() => 1;
