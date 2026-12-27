import 'package:cached_network_image/cached_network_image.dart'
    show CachedNetworkImageProvider;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;

/// Makes [manager] the cache that every `CachedNetworkImage` and
/// `CachedNetworkImageProvider` uses unless it is given one of its own.
///
/// The app calls it once, with the one disk cache of its artwork, before the
/// first image is asked for. What still shows an image with `CachedNetworkImage`,
/// the player, then reads and fills the same cache as `NfArtwork`, and not a
/// second one the library builds on its own defaults.
///
/// It is the one place outside `NfArtwork` that touches
/// `CachedNetworkImageProvider`. It reads nothing: the provider builds the
/// library's own default cache the first time its manager is read, so the call
/// comes before anything can.
void setDefaultArtworkCacheManager(BaseCacheManager manager) {
  CachedNetworkImageProvider.defaultCacheManager = manager;
}
