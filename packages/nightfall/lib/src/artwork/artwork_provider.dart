import 'package:flutter/painting.dart' show BoxFit, ResizeImage, Size;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;

import 'artwork_kind.dart' show ArtworkKind, ArtworkUrlResolver;
import 'artwork_light.dart' show posterLightTarget;
import 'artwork_resize.dart' show ArtworkResize;
import 'decode_target.dart' show ArtworkDecodeTarget, artworkDecodeTarget;
import 'nf_artwork_image.dart' show NfArtworkImage;

/// The provider that artwork of [kind] at [url], drawn into a [size] box with
/// [fit], asks the image cache for, and the decode target it is made from.
///
/// It is the one place that makes it. `NfArtwork` makes the provider it shows
/// here, and `precacheArtwork` the one it decodes ahead, so the image cache's key
/// for a slide that was precached is the key of the artwork that then shows it,
/// by construction: the same URL from the [resolver], asked for the same width,
/// the same [cacheManager] and [headers], and the same decode width, height and
/// policy, never upscaled. A [decodeScale] below 1 fetches and decodes for that
/// fraction of the drawn width ([scaledDecodeTarget]), and is part of the key
/// the same way.
///
/// It reads nothing from the widget tree: its callers give it the [resolver],
/// the [cacheManager] and the [devicePixelRatio]. What a caller keeps its
/// decision on is then all that the decode depends on, and what the decode
/// comes to read has to be given by the callers (1F Ruling 28): `NfArtwork`
/// gives what its memo is made of, and `precacheArtwork` what it looks up in
/// its own context. [size] is a box that can be drawn in and decoded for, which
/// [hasArtworkToFetch] says: the callers refuse an empty or unbounded one, as
/// `artworkDecodeTarget` asserts.
///
/// The kit's own: the barrel does not export it (1F Ruling 3).
({ArtworkDecodeTarget target, ResizeImage image}) buildArtworkProvider({
  required ArtworkUrlResolver resolver,
  required BaseCacheManager cacheManager,
  required double devicePixelRatio,
  required String url,
  required ArtworkKind kind,
  required Size size,
  required BoxFit fit,
  required Map<String, String>? headers,
  double decodeScale = 1,
}) {
  final target = scaledDecodeTarget(
    box: size,
    devicePixelRatio: devicePixelRatio,
    kind: kind,
    fit: fit,
    decodeScale: decodeScale,
  );
  final fetch = resolver.resolve(
    url,
    kind: kind,
    physicalWidth: target.resolverWidth,
  );
  final image = ArtworkResize(
    NfArtworkImage(
      fetch,
      cacheManager: cacheManager,
      headers: headers,
      isSoft: kind == ArtworkKind.posterLight,
    ),
    width: target.width,
    height: target.height,
    policy: target.policy,
    allowUpscaling: false,
  );
  return (target: target, image: image);
}

/// What artwork of [kind] drawn with [fit] into a [box] at [devicePixelRatio]
/// asks for when it decodes at [decodeScale] of the width it is drawn at (plan
/// 3E's lever 2, Ruling 3E-24), as a hero's backdrops under their scrim do on a
/// phone, a tablet and TV-low: `artworkDecodeTarget`'s target for that fraction
/// of the pixel ratio. Every length it decodes to is the drawn one times
/// [decodeScale], put on the ladder of `quantizeDecodeWidth`, and the width the
/// resolver is asked for is the drawn one times it too (plan 3S, decision 8):
/// the file fetched is as wide as the decode needs, where the drawn width's
/// would be TMDB's original behind a phone's hero. A poster's light has one
/// target, whatever its box.
///
/// The kit's own: [buildArtworkProvider] decodes by it, and so the check of a
/// fixed artwork's laid-out size reads it (`ArtworkBoxChecks`).
ArtworkDecodeTarget scaledDecodeTarget({
  required Size box,
  required double devicePixelRatio,
  required ArtworkKind kind,
  required BoxFit fit,
  required double decodeScale,
}) => kind == ArtworkKind.posterLight
    ? posterLightTarget
    : artworkDecodeTarget(
        box: box,
        devicePixelRatio: devicePixelRatio * decodeScale,
        kind: kind,
        fit: fit,
      );

/// Whether [url] names a picture: a URL that is missing and one that is empty do
/// not.
bool hasArtworkUrl(String? url) => url != null && url.isNotEmpty;

/// Whether a picture can be drawn in [box] and decoded for it: its sides are
/// finite and neither is empty. A box smaller than a pixel can, and is decoded at
/// one.
bool isDrawableArtworkBox(Size box) =>
    box.isFinite && box.width > 0 && box.height > 0;

/// Whether artwork of [url] in [box] has a picture to fetch: a URL, and a box
/// that a picture can be drawn in.
///
/// Artwork with nothing to fetch shows no picture and asks for none: neither
/// the resolver, the cache manager nor the decode ladder sees it (1F Ruling
/// 11). This is the one rule that `NfArtwork` and `precacheArtwork` both ask,
/// so a change to it reaches both. `NfArtwork` gives an empty URL for a missing
/// one.
bool hasArtworkToFetch(String url, Size box) =>
    hasArtworkUrl(url) && isDrawableArtworkBox(box);
