import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/painting.dart' show Alignment;

import '../../artwork/artwork_kind.dart' show ArtworkKind;
import '../../artwork/artwork_provider.dart' show hasArtworkUrl;
import 'nf_hero_slide.dart' show NfHeroSlide;

/// The picture that stands for a slide, in the art and in the queue: its
/// backdrop, or its poster where it has none, or one that can't be had. An empty
/// URL is none.
///
/// Internal to the hero: the barrel does not export it.
typedef HeroPicture = ({
  String url,
  ArtworkKind kind,
  Map<String, String>? headers,
});

/// No picture: the kit's surface.
const HeroPicture noHeroPicture = (
  url: '',
  kind: ArtworkKind.backdrop,
  headers: null,
);

/// The picture that stands for [slide], when the backdrops [failed] have failed
/// to load: some providers give an address that leads nowhere, beside a poster
/// that shows. Without a poster the backdrop is asked for all the same.
HeroPicture heroPictureOf(NfHeroSlide slide, {Set<String> failed = const {}}) {
  final NfHeroSlide(:backdropUrl, :posterUrl) = slide;
  final fails = failed.contains(backdropUrl) && hasArtworkUrl(posterUrl);
  if (hasArtworkUrl(backdropUrl) && !fails) {
    return (
      url: backdropUrl!,
      kind: ArtworkKind.backdrop,
      headers: slide.backdropHeaders,
    );
  }
  return hasArtworkUrl(posterUrl)
      ? (
          url: posterUrl!,
          kind: ArtworkKind.poster,
          headers: slide.posterHeaders,
        )
      : noHeroPicture;
}

/// Whether the poster of [slide] stands in for [picture], what it shows, when that
/// fails to load.
bool hasStandIn(NfHeroSlide slide, HeroPicture picture) =>
    picture.kind == ArtworkKind.backdrop &&
    hasArtworkUrl(picture.url) &&
    hasArtworkUrl(slide.posterUrl);

/// Whether [a] and [b] are one picture: the same URL, drawn as the same kind and
/// asked for with the same headers, none the same as an empty map.
bool isSameHeroPicture(HeroPicture a, HeroPicture b) =>
    a.url == b.url &&
    a.kind == b.kind &&
    mapEquals(a.headers ?? const {}, b.headers ?? const {});

/// Which part of a poster shows where it is cropped to a wider place: what lies
/// over its middle, where the faces are. A backdrop, which is cropped less or not
/// at all, shows the same.
const Alignment posterAlignment = Alignment(0, -.4);
