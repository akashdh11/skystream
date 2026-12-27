import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, TitleTarget, redactAddresses;

/// What a rail, a grid cell or a hero slide shows (OV3 §4.3; plan 3B, Ruling
/// 3B-8): one title as a browse screen lists it, and the [target] its page
/// opens.
///
/// It carries its art by address. One [artHeaders] map serves every art
/// address, as `MultimediaItem.headers` serves a poster, a banner and a logo
/// alike. The [target] carries none of it (OV3 §4.4, rule 2).
///
/// A hand-written value (Ruling 2J-11): equal by every field, [artHeaders] by
/// its entries (`mapEquals`), so a widget that watches a list of items sees an
/// unchanged list as unchanged. [toString] names the [title] and the [target]
/// alone: an art address or a header can hold a key, and a log is shared.
@immutable
final class BrowseItem {
  const BrowseItem({
    required this.title,
    required this.target,
    this.posterUrl,
    this.backdropUrl,
    this.logoUrl,
    this.artHeaders,
    this.type,
    this.year,
    this.years,
    this.score,
    this.landscape = false,
  });

  /// The title's name, as its source gave it.
  final String title;

  /// What the title's page opens.
  final TitleTarget target;

  /// The poster's address, or null for none.
  final String? posterUrl;

  /// The backdrop's address, or null for none.
  final String? backdropUrl;

  /// The logo's address, or null for none.
  final String? logoUrl;

  /// The headers every art address above is fetched with, or null for none.
  final Map<String, String>? artHeaders;

  /// What kind of title it is, or null when its source didn't say.
  final MultimediaContentType? type;

  /// The year it came out, or null when its source didn't say.
  final int? year;

  /// The years it ran as its source wrote them, `2021–2024` or `2024–`, which
  /// a caption shows in place of [year]; null when its source gave no range.
  final String? years;

  /// Its score, on its source's scale, or null when its source gave none.
  final double? score;

  /// Whether [posterUrl]'s picture is wider than tall, as its source says: a
  /// landscape card's, not a poster's.
  final bool landscape;

  /// The address of the picture a landscape card shows: the poster where that
  /// is wide ([landscape]), else the backdrop, and the other one where that
  /// is missing.
  String? get wideUrl =>
      landscape ? posterUrl ?? backdropUrl : backdropUrl ?? posterUrl;

  /// This title as a list whose pictures are wide shows it: [landscape].
  BrowseItem inLandscape() => landscape ? this : _shaped(landscape: true);

  /// The same title as a poster's card shows it, whatever its picture's shape
  /// ([landscape]): for a grid of titles from many lists, whose cards are all
  /// of one shape.
  BrowseItem asPoster() => landscape ? _shaped(landscape: false) : this;

  BrowseItem _shaped({required bool landscape}) => BrowseItem(
    title: title,
    target: target,
    posterUrl: posterUrl,
    backdropUrl: backdropUrl,
    logoUrl: logoUrl,
    artHeaders: artHeaders,
    type: type,
    year: year,
    years: years,
    score: score,
    landscape: landscape,
  );

  @override
  bool operator ==(Object other) =>
      other is BrowseItem &&
      other.title == title &&
      other.target == target &&
      other.posterUrl == posterUrl &&
      other.backdropUrl == backdropUrl &&
      other.logoUrl == logoUrl &&
      mapEquals(other.artHeaders, artHeaders) &&
      other.type == type &&
      other.year == year &&
      other.years == years &&
      other.score == score &&
      other.landscape == landscape;

  @override
  int get hashCode => Object.hash(
    title,
    target,
    posterUrl,
    backdropUrl,
    logoUrl,
    _entriesHash(artHeaders),
    type,
    year,
    years,
    score,
    landscape,
  );

  /// The title and the target alone, with every address in either cut to its
  /// host.
  @override
  String toString() => redactAddresses('BrowseItem($title, $target)');
}

/// A hash of [headers] by their entries, whatever their order, as `mapEquals`
/// compares them; null for none.
int? _entriesHash(Map<String, String>? headers) => headers == null
    ? null
    : Object.hashAllUnordered([
        for (final MapEntry(:key, :value) in headers.entries)
          Object.hash(key, value),
      ]);
