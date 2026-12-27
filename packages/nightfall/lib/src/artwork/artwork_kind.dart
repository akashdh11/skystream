/// What a piece of artwork is, which fixes the shape its source usually has and,
/// in the app, which sizes its URL can be asked for.
enum ArtworkKind {
  /// A poster: 2:3.
  poster(2 / 3),

  /// The colours and the light of a poster, and nothing else of it, to fill a
  /// wide place that has no picture of its own: decoded at a few pixels, softened
  /// once and stretched to its box, however large that is (`posterLightTarget`).
  posterLight(2 / 3),

  /// The picture of a wide card: 16:9.
  card(16 / 9),

  /// A backdrop, the wide picture behind a title: 16:9.
  backdrop(16 / 9),

  /// A logo, whatever shape it is, and never cropped.
  ///
  /// It lies on a picture, its title's backdrop, so `NfArtwork` paints nothing
  /// behind one: its place is empty until the logo fades in, and while one that
  /// failed waits for its caller to put something else there
  /// (`NfArtwork.onFailed`).
  logo(null),

  /// A person's profile picture: 2:3.
  avatar(2 / 3),

  /// A still, a frame of an episode: 16:9.
  still(16 / 9);

  const ArtworkKind(this.nominalAspect);

  /// The width ÷ height of this kind's usual source, or null when the picture
  /// is never cropped, as a logo is.
  ///
  /// A cover fit crops a source that is not the shape of its box, so the width
  /// that the source is drawn at depends on its shape. This is the shape to
  /// assume, as the artwork's size is not known before it has loaded.
  final double? nominalAspect;
}

/// Turns an artwork URL into the URL of the rendition that fits the width it is
/// drawn at.
///
/// The kit knows no image host. The app supplies a resolver, which
/// `NfArtworkScope` hands to `NfArtwork`, and a URL that the resolver cannot
/// resize it returns as it was given.
abstract interface class ArtworkUrlResolver {
  /// The URL to fetch for [url], artwork of [kind] that is drawn
  /// [physicalWidth] device pixels wide.
  ///
  /// [physicalWidth] is the drawn width rounded to the nearest pixel and not
  /// put on the decode ladder (`ArtworkDecodeTarget.resolverWidth`), so layout
  /// that moves by a fraction of a pixel never asks for another rendition. For
  /// artwork with a decode scale (`NfArtwork.decodeScale`) it is that fraction
  /// of it: the width the picture is wanted at.
  ///
  /// The kit never asks for less than 1: a resolver's own branch for a width of
  /// 0 or less is for other callers.
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  });
}

/// The resolver that resizes nothing: every URL comes back as it was given.
///
/// It is for a host with no sizes to choose from, and for tests.
class PassThroughArtworkUrlResolver implements ArtworkUrlResolver {
  const PassThroughArtworkUrlResolver();

  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) => url;
}
