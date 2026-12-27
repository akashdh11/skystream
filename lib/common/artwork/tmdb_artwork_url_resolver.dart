import 'package:nightfall/nightfall.dart' show ArtworkKind, ArtworkUrlResolver;

/// Rewrites a TMDB image URL to the smallest size of the artwork's kind that is
/// at least as wide as the artwork is drawn, so that a TV poster drawn 224 px
/// wide is fetched at `w342`, not at `w780` or `original` (spec §5.8, perf-03
/// #2).
///
/// **What it recognises.** The URLs `TmdbConfig` builds, `http` or `https`:
/// `https://image.tmdb.org/t/p/<size>/<file>`, where `<size>` is `w` and
/// digits, `h` and digits, or `original`. It reads no `TmdbConfig`: whichever
/// size the URL was built with, standard or high-res, the drawn width alone
/// decides the answer. A query or a fragment after the file stays as it was, in
/// whatever characters, a line break included, and the answer is always `https`.
/// Every other URL, such as another host's or a plugin's own, comes back as it
/// was given (spec §5.8), and so does any URL when `physicalWidth` is below 1.
/// The kit never asks for that (1F Ruling 9), so that branch is for other
/// callers.
///
/// **The sizes** are the plan's (1F Global Constraints), smallest first:
///
/// - poster: `w92 w154 w185 w342 w500 w780 original`;
/// - backdrop and card: `w300 w780 w1280 original`;
/// - logo: `w45 w92 w154 w185 w300 w500 original`;
/// - avatar, which TMDB calls a profile: `w45 w185 h632 original`. `h632` is a
///   height, so it counts as 421 wide, the width of a 2:3 picture that is 632
///   tall;
/// - still: `w92 w185 w300 w780 w1280 original`. TMDB's configuration lists
///   `w92 w185 w300 original` for stills, and the plan adds the two between
///   `w300` and `original` (contract request 3).
///
/// The answer is the first size in the kind's list that is at least
/// `physicalWidth` wide. `original` has no width: it answers for anything wider
/// than the last size the list gives a width to.
///
/// **SVG logos.** The kit decodes bitmaps and cannot read an SVG, so an SVG
/// logo would never show. TMDB's image-basics page says that company and
/// network logos come as an SVG and as a PNG, that an SVG is not resized, so it
/// is asked for at `original`, and that a PNG can be asked for at any size. Its
/// Netflix example gives the PNG the SVG's file name with `.png`. A logo's
/// `.svg` file is therefore fetched as that PNG, at the size its drawn width
/// needs. The page names company and network logos only; a title's logos, which
/// are the ones the app picks, answer the same way on TMDB's host (checked on
/// 2026-11-04 for three, at every logo size), but TMDB does not document it.
/// Every other kind keeps the extension it has.
class TmdbArtworkUrlResolver implements ArtworkUrlResolver {
  const TmdbArtworkUrlResolver();

  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) {
    if (physicalWidth <= 0) return url;
    final match = _tmdbImage.firstMatch(url);
    if (match == null) return url;
    final filePath = match.group(2)!;
    final fetched = kind == ArtworkKind.logo ? _pngOf(filePath) : filePath;
    final size = _sizeFor(kind, physicalWidth);
    return '$_imageRoot/$size$fetched${match.group(3)!}';
  }
}

/// A TMDB image URL, in three groups: the size, which is only recognised and
/// never kept, then the file's path, which starts with a slash, then the query
/// and fragment, which may be empty and may hold any character. The third group
/// is `[\s\S]*` and not `.*`, which stops at a line break and then fails at the
/// end of the URL: the engine tries the rest again at every shorter path, so the
/// cost of such a URL grows with the square of its length. `[\s\S]*` takes the
/// rest of the URL in one pass.
final RegExp _tmdbImage = RegExp(
  r'^https?://image\.tmdb\.org/t/p/(w\d+|h\d+|original)(/[^?#]+)([\s\S]*)$',
);

/// What every rewritten URL starts with: `https`, whichever scheme it had.
const String _imageRoot = 'https://image.tmdb.org/t/p';

/// The size that has no width, for a picture wider than any other size.
const String _original = 'original';

const String _svg = '.svg';
const String _png = '.png';

/// A size TMDB serves: its segment in the URL, and how wide it makes a picture
/// of its kind.
typedef _Size = (String segment, int width);

const List<_Size> _posterSizes = [
  ('w92', 92),
  ('w154', 154),
  ('w185', 185),
  ('w342', 342),
  ('w500', 500),
  ('w780', 780),
];

/// The sizes of a backdrop, and of a card, which shows the same picture.
const List<_Size> _backdropSizes = [
  ('w300', 300),
  ('w780', 780),
  ('w1280', 1280),
];

const List<_Size> _logoSizes = [
  ('w45', 45),
  ('w92', 92),
  ('w154', 154),
  ('w185', 185),
  ('w300', 300),
  ('w500', 500),
];

/// `h632` is TMDB's one size given as a height: 421 is the width of a 2:3
/// picture that tall.
const List<_Size> _avatarSizes = [('w45', 45), ('w185', 185), ('h632', 421)];

const List<_Size> _stillSizes = [
  ('w92', 92),
  ('w185', 185),
  ('w300', 300),
  ('w780', 780),
  ('w1280', 1280),
];

/// [filePath] with its closing `.svg`, if it has one, turned into `.png`, the
/// name that TMDB serves the SVG's PNG rendition under.
String _pngOf(String filePath) => filePath.endsWith(_svg)
    ? '${filePath.substring(0, filePath.length - _svg.length)}$_png'
    : filePath;

/// The smallest size of [kind] that is at least [physicalWidth] wide, or
/// `original` when none is.
String _sizeFor(ArtworkKind kind, int physicalWidth) {
  for (final (segment, width) in _sizesOf(kind)) {
    if (width >= physicalWidth) return segment;
  }
  return _original;
}

/// The sizes TMDB offers for [kind], smallest first. The switch is exhaustive,
/// so a new kind does not compile until it has its sizes.
List<_Size> _sizesOf(ArtworkKind kind) => switch (kind) {
  ArtworkKind.poster || ArtworkKind.posterLight => _posterSizes,
  ArtworkKind.card || ArtworkKind.backdrop => _backdropSizes,
  ArtworkKind.logo => _logoSizes,
  ArtworkKind.avatar => _avatarSizes,
  ArtworkKind.still => _stillSizes,
};
