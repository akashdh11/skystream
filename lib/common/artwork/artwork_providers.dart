import 'dart:math' as math;

import 'package:flutter/painting.dart' show Size;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show CacheInfoRepository, FileSystem;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkMemoryPolicy,
        ArtworkUrlResolver,
        quantizeDecodeWidth,
        setDefaultArtworkCacheManager;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, RamClass, imageCacheMbForRam;
import 'package:sky_net/sky_net.dart' show createSkyDio;

import '../net/net_providers.dart'
    show clearanceHeadersProvider, dohResolverProvider;
import 'sky_image_cache_manager.dart';
import 'tmdb_artwork_url_resolver.dart';

part 'artwork_providers.g.dart';

/// The one [ArtworkUrlResolver] of the app: TMDB's sizes, for every `NfArtwork`
/// and `precacheArtwork`.
///
/// It is the const instance, and never a new one. `NfArtworkScope` compares the
/// resolver with `identical` and tells what is below it that artwork was asked
/// of another resolver when it is not the same object, so a resolver built anew
/// would have every artwork decide again.
@Riverpod(keepAlive: true)
ArtworkUrlResolver artworkUrlResolver(Ref ref) =>
    const TmdbArtworkUrlResolver();

/// The app's one disk cache of artwork, which fetches through sky_net and is the
/// default cache of every `CachedNetworkImage`, the player's included.
///
/// It is built once and lives as long as the app. [buildSkyImageCacheManager]
/// builds it on the platform's storage, as v2's cache had: the files in the
/// `libCachedImageData` folder of the temporary directory, which Settings
/// empties, and the records where the library keeps them. A test overrides this
/// provider with a manager over test storage, since the platform's starts
/// path_provider, and sqflite where it keeps the records, as soon as it is built
/// (1F Ruling 6).
@Riverpod(keepAlive: true)
SkyImageCacheManager skyImageCacheManager(Ref ref) =>
    buildSkyImageCacheManager(ref);

/// Builds [skyImageCacheManagerProvider]'s manager over [repo] and [fileSystem],
/// which are the platform's where they are left out.
///
/// - **The client** is `createSkyDio(artworkHttpConfig)`, joined to the app's
///   DoH resolver, so a host name is looked up as the app's other client looks it
///   up. It has no clearance hook, and so no gate that starts a bot check: an
///   image request that meets one is answered with the check page, as a failure
///   (see [SkyImageFileService]). It is not `skyDioProvider`'s client, whose
///   first request waits for the clearance gate.
/// - **The clearance** goes with each image from a site that earned one, as it
///   goes with the player's stream requests: `Clearance.withClearance`, which
///   only attaches.
/// - **The DoH resolver** is read, not watched. A change of the DoH settings
///   reaches it in place (`apply`), and the manager holds the default cache and
///   the loads that are on their way, so it is never built again for the
///   resolver's sake.
/// - **The default** `CachedNetworkImage` cache is this manager from now on.
///   Nothing else installs one (1G Ruling 22).
/// - **Disposing** the provider disposes the manager and closes the client it
///   built. It leaves the manager as the default cache: the app's container lives
///   as long as the app.
SkyImageCacheManager buildSkyImageCacheManager(
  Ref ref, {
  CacheInfoRepository? repo,
  FileSystem? fileSystem,
}) {
  final dio = createSkyDio(
    artworkHttpConfig,
    doh: ref.read(dohResolverProvider),
  );
  final manager = SkyImageCacheManager(
    dio: dio,
    decorateHeaders: ref.read(clearanceHeadersProvider),
    repo: repo,
    fileSystem: fileSystem,
  );
  setDefaultArtworkCacheManager(manager);
  ref.onDispose(() {
    dio.close(force: true);
    // One whose records couldn't be opened can't be closed either, and there is
    // nothing to do about it.
    manager.dispose().ignore();
  });
  return manager;
}

/// The pixels of the display that the low class's cap is set at, 1080p's: its
/// figure, `kLowClassImageCacheMb`, is the cap there (plan 3B, Ruling 3B-21).
const int kCapDisplayPixels = 1920 * 1080;

/// The bytes that one backdrop decoded across a display of [physicalSize]
/// takes: a 16:9 picture as wide as the display's longest side put on the
/// decode ladder (`quantizeDecodeWidth`), at 4 bytes a pixel. A 1080p
/// display's is 1,962 × 1,103 × 4, 8.26 MiB. A phone's is the same either way
/// up, and an empty size has none: 0.
int backdropFloorBytes(Size physicalSize) {
  if (physicalSize.isEmpty) return 0;
  final width = quantizeDecodeWidth(physicalSize.longestSide);
  return width * (width * 9 ~/ 16) * 4;
}

/// The low class's image cache on a display of [physicalSize], in bytes, for a
/// cap of [capMb] MB at 1080p and a bound of [ceilingMb] MB (Ruling 3B-21).
///
/// - **Scaled** by the display's pixels when it has more than 1080p's
///   ([kCapDisplayPixels]), in integers only: 1440p's 3,686,400 pixels give
///   `(capMb << 20) * 3686400 ~/ 2073600` bytes. At 1080p and below, and on an
///   empty size, the cap is not scaled.
/// - **Bounded** by [ceilingMb], the RAM's share that `imageCacheMbForRam`
///   gives, so the low class never gets more than the classes above it would
///   on the same RAM.
/// - **Never below** one backdrop decoded across the display
///   ([backdropFloorBytes]), which wins over the bound where they cross, as on
///   an ultrawide display.
///
/// The product fits a 64-bit integer, and a JS double, for any real display.
int lowClassImageCacheBytes(
  int capMb,
  Size physicalSize, {
  required int ceilingMb,
}) {
  final pixels = physicalSize.width.round() * physicalSize.height.round();
  final scaled = pixels <= kCapDisplayPixels
      ? capMb << 20
      : (capMb << 20) * pixels ~/ kCapDisplayPixels;
  return math.max(
    math.min(scaled, ceilingMb << 20),
    backdropFloorBytes(physicalSize),
  );
}

/// Sizes the image caches to the device and its display, before the first
/// frame and again when late facts come.
///
/// - **The low RAM class**, a device of 2,048 MB or less or one the OEM calls
///   low-RAM, gets [lowClassImageCacheBytes] of its cap,
///   `limits.imageMemoryCacheMb` of the [facts], on [displaySize], bounded by
///   `imageCacheMbForRam` of its RAM. It also caps Skia's GPU resource cache at
///   32 MB, which the Skia backend, Android before API 29, applies. A cap that
///   was sent holds until another is: when late facts show a device that was
///   taken for low ([before]) not to be, it gets the engine's own figure for
///   [displaySize] back ([engineGpuCacheBytes]).
/// - **The others** get `limits.imageMemoryCacheMb`: a 24th of the RAM, from 32
///   to 96 MB, whatever the display.
///
/// [displaySize] is in physical pixels: start-up passes the implicit view's,
/// else its display's, else [Size.zero], which leaves the low class's cap at
/// its figure. The cache keeps the policy's 300 entries on every device.
void configureArtworkMemory(
  DeviceFacts facts, {
  required Size displaySize,
  DeviceFacts? before,
}) {
  final low = facts.ramClass == RamClass.low;
  final wasLow = before?.ramClass == RamClass.low;
  ArtworkMemoryPolicy.configure(
    maxBytes: low
        ? lowClassImageCacheBytes(
            facts.limits.imageMemoryCacheMb,
            displaySize,
            ceilingMb: imageCacheMbForRam(facts.totalRamMb),
          )
        : facts.limits.imageMemoryCacheMb << 20,
    gpuResourceCacheBytes: low
        ? _lowClassGpuCacheBytes
        : wasLow
        ? engineGpuCacheBytes(displaySize)
        : null,
  );
}

const int _lowClassGpuCacheBytes = 32 << 20;

/// What Flutter's engine gives Skia's GPU resource cache by itself on a display
/// of [physicalSize]: twelve screens at 4 bytes a pixel, as `FlutterLoader` and
/// the shell have it. Never less than the low class's cap, which is also what a
/// display without a size gets.
int engineGpuCacheBytes(Size physicalSize) => math.max(
  physicalSize.width.round() * physicalSize.height.round() * 12 * 4,
  _lowClassGpuCacheBytes,
);
