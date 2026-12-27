/// What Home's memory check reads of the images the app holds at a step (plan
/// 3E, Ruling 3E-20): `memory_home_test` reports it as each step's
/// `memhome.<step>_decoded_mb`, `_cache_mb`, `_kept_mb` and `_live`; the
/// controller adds `decoded_mb` to the step's PSS (rule 13), and reads 3H's
/// share less the growth of `kept_mb` (plan 3H, Ruling 3H-43). It needs no
/// device:
/// `test/integration_support/counting_image_cache_test.dart` hands it a
/// cache's loads and decode records on the host (Ruling 3E-57, M2).
library;

import 'package:nightfall/nightfall.dart' show ArtworkDecodeRecord;

import 'counting_image_cache.dart';

/// A step's images, each counted once (Ruling 3E-20):
/// - `decodedMb`, the bytes decoded and held, shown or cached, in MiB;
/// - `cacheMb`, the bytes the image cache holds itself, in MiB;
/// - `keptMb`, the bytes of the images the cache keeps that are no longer
///   live, which nothing shows, in MiB (plan 3H, Ruling 3H-43);
/// - `live`, the images the cache tracks as live.
typedef HeldImages = ({
  double decodedMb,
  double cacheMb,
  double keptMb,
  int live,
});

/// [cache]'s images now, each once, by [records], the decode audit's
/// (`ArtworkDecodeAudit.records`, oldest first):
/// - `decodedMb` is the cache's own bytes, and each image live but no longer
///   held by the cache (`statusForKey`: live and not kept alive) at its
///   latest decode's size in [records], width × height × 4, found by the URL
///   its load's label begins with ([CountingImageCache.labelsByKey]): a label
///   is the image's URL, then its resize, as `NfArtworkImage` sets it, and the
///   audit records that URL;
/// - `cacheMb` is the cache's own bytes;
/// - `keptMb` is each image the cache keeps that is no longer live
///   (`statusForKey`: kept alive and not live) at its latest decode's size in
///   [records], found as for `decodedMb`: the posters of a rail the page let
///   go, which the cache keeps for a scroll back (1F Ruling 18), part of the
///   cache's own bytes that no step's screen shows;
/// - `live` is the images the cache tracks as live.
///
/// A sum of every decode a walk made would count the ones the cache let go
/// and nothing shows. An image live and let go with no record counts
/// nothing: the audit records each first frame shown, so a shown image has
/// one.
HeldImages heldImagesOf(
  CountingImageCache cache,
  Iterable<ArtworkDecodeRecord> records,
) {
  final latest = <String, ArtworkDecodeRecord>{
    for (final record in records) record.url: record,
  };
  var letGo = 0.0;
  var kept = 0.0;
  for (final MapEntry(:key, value: label) in cache.labelsByKey.entries) {
    final status = cache.statusForKey(key);
    // Live and let go, or kept and not live: the two the figures add.
    if (status.live == status.keepAlive) continue;
    final decoded = latest[label.split(' ').first]?.decoded;
    if (decoded == null) continue;
    final bytes = decoded.width * decoded.height * 4;
    if (status.live) {
      letGo += bytes;
    } else {
      kept += bytes;
    }
  }
  return (
    decodedMb: (cache.currentSizeBytes + letGo) / (1 << 20),
    cacheMb: cache.currentSizeBytes / (1 << 20),
    keptMb: kept / (1 << 20),
    live: cache.liveImageCount,
  );
}
