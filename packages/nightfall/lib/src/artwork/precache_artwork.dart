import 'package:flutter/painting.dart'
    show BoxFit, ImageProvider, PaintingBinding, Size;
import 'package:flutter/widgets.dart'
    show BuildContext, MediaQuery, precacheImage;

import 'artwork_kind.dart' show ArtworkKind;
import 'artwork_provider.dart' show buildArtworkProvider, hasArtworkToFetch;
import 'artwork_registry.dart' show ArtworkRegistry;
import 'nf_artwork_scope.dart' show NfArtworkScope;

/// Decodes, ahead of time, the image that an `NfArtwork` of the same box asks
/// for, so that the next hero slide shows on its first frame: from the image
/// cache, whole, with no fade and nothing under it (1F Ruling 16).
///
/// The next hero slide is the only caller: spec §5.8 allows no precaching of
/// large images except that one. `NfHero` calls it, once, in a loop over its
/// next slide's backdrop and logo, and an architecture test pins that one call
/// (plan 3C, Ruling 3C-24).
///
/// ## The same key
///
/// The provider is made by the builder that `NfArtwork` uses for its own, so
/// the key that the decode is kept under is the key of the artwork that shows
/// it: the URL that the scope's resolver gives for the width the box is drawn
/// at, times the [decodeScale], the scope's cache manager and the [headers], and
/// the decode that [kind], [size], [fit], the [decodeScale] and the pixel ratio
/// of [context] give, never larger than the source.
///
/// So [size] is the box the artwork is drawn in, [fit], [headers] and
/// [decodeScale] are its own, and [context] is under the `NfArtworkScope` and the
/// `MediaQuery` that the artwork is. A slide that is precached for another box,
/// another fit, other headers or another decode scale is another key, and the
/// artwork that shows it decodes it again: a hero whose backdrops decode at a
/// fraction of their drawn width (`NfArtwork.decodeScale`) precaches them at it
/// (plan 3E's lever 2, Ruling 3E-24). The
/// scope and the `MediaQuery` are looked up when this is called, as
/// `precacheImage` looks up its own, so call it from `didChangeDependencies` or
/// later, and not from `initState`.
///
/// ## What it keeps
///
/// The future completes when the decode is in the image cache, or at once when
/// it is there already. A slide that is precached again, or while it is on its
/// way, is asked of the cache manager once. A precache is not a holder of its
/// key (1F Ruling 24): nothing owns the decode, which the image cache keeps by
/// recency like any other, and an artwork that shows the key and then lets it go
/// evicts it, since no other artwork holds it.
///
/// ## A failure
///
/// A precache that fails completes normally and reports nothing. The artwork
/// that later shows the slide asks again and shows its own failure.
/// `ResizeImage` evicts the key of a load that failed, so nothing of the failure
/// stays in the image cache for that artwork to find.
///
/// ## What it does not precache
///
/// An empty [url] and a [size] that is empty: artwork of that URL, or in that
/// box, shows no picture and asks for none (1F Ruling 11), and so does this. A
/// [size] with a side that has no end is the caller's mistake, which a debug
/// build asserts on and a release build answers with nothing. With no
/// `NfArtworkScope` above [context] it throws, with what to do, as an artwork
/// does, when there is something to fetch: for the empty URL and the empty size
/// above it needs no scope, and asks for none.
Future<void> precacheArtwork(
  BuildContext context, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  BoxFit fit = BoxFit.cover,
  Map<String, String>? headers,
  double decodeScale = 1,
}) {
  assert(
    size.isFinite,
    'precacheArtwork was given a size that has no end: $size. Give it the size '
    'the artwork is drawn at.',
  );
  assert(
    decodeScale > 0 && decodeScale <= 1,
    'a decode scale is a fraction of the drawn width: above 0, 1 at most',
  );
  // The artwork shows no picture for a URL that is empty and a box that cannot be
  // drawn in, by this rule (1F Ruling 11), and so does this: neither the
  // resolver nor the decode ladder sees them. In release, where the asserts of
  // `artworkDecodeTarget` are gone, a side that has no end would meet the
  // `ceil()` that throws on it.
  final image = _providerOf(
    context,
    url: url,
    kind: kind,
    size: size,
    fit: fit,
    headers: headers,
    decodeScale: decodeScale,
  );
  if (image == null) return Future<void>.value();
  return precacheImage(
    image,
    context,
    // The future completes and nobody is told: the artwork that shows the slide
    // asks again, and shows its own failure.
    onError: (_, _) {},
  );
}

/// The image cache's key of the decode precacheArtwork and an NfArtwork of
/// this box ask for; null for an empty URL or box.
///
/// It reads what [precacheArtwork] reads, the scope and the pixel ratio of
/// [context], and makes the provider in the same place, so the key is the one
/// a precache of the same [url], [kind], [size], [fit], [headers] and
/// [decodeScale] decodes under, and the one the artwork of that box resolves
/// (plan 3C, Ruling 3C-33).
/// The hero remembers it for each precache it starts, so that it can evict the
/// precache when it no longer points at that slide (Ruling 3C-29 (a)), and it
/// reads the keys of the logo and the thumbnails it stops showing.
///
/// The kit's own: the barrel exports [precacheArtwork] alone from this file.
/// Like it, it asks for the scope only when there is something to fetch, and
/// throws, with what to do, when there is none above [context].
Object? artworkKeyOf(
  BuildContext context, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  BoxFit fit = BoxFit.cover,
  Map<String, String>? headers,
  double decodeScale = 1,
}) {
  final image = _providerOf(
    context,
    url: url,
    kind: kind,
    size: size,
    fit: fit,
    headers: headers,
    decodeScale: decodeScale,
  );
  return image == null ? null : ArtworkRegistry.keyOf(image);
}

/// Whether the image cache holds a finished decode under [key]: true only
/// when [key] is not pending, and is keepAlive or live. A pending load is
/// live too (image_cache.dart:368-369), so a load in flight, or a failure
/// checked as its future completes, is never cached.
///
/// A failure is pending until `ResizeImage` evicts its key, in a microtask
/// after the error (image_provider.dart:1464-1473), and untracked after: either
/// way it is not cached (plan 3C, Ruling 3C-40, R2). The hero reads it as a
/// precache completes, and shows the slide's surface for its turn when it is
/// false (Ruling 3C-33).
///
/// The kit's own: the barrel does not export it.
bool artworkIsCached(Object key) {
  final status = PaintingBinding.instance.imageCache.statusForKey(key);
  return !status.pending && (status.keepAlive || status.live);
}

/// The provider an `NfArtwork` of [url] in a [size] box, at [decodeScale],
/// asks the image cache for, read at [context], or null when there is nothing
/// to fetch: an empty URL, or a box that cannot be drawn in. The one place
/// [precacheArtwork] and [artworkKeyOf] make it.
ImageProvider<Object>? _providerOf(
  BuildContext context, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  required BoxFit fit,
  required Map<String, String>? headers,
  required double decodeScale,
}) {
  if (!hasArtworkToFetch(url, size)) return null;
  final scope = NfArtworkScope.of(context);
  return buildArtworkProvider(
    resolver: scope.resolver,
    cacheManager: scope.cacheManager,
    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
    url: url,
    kind: kind,
    size: size,
    fit: fit,
    headers: headers,
    decodeScale: decodeScale,
  ).image;
}
