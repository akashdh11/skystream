import 'package:skystream/common/browse/browse_item.dart';

/// The shape of a provider row's cards: that of its pictures (CARD-02).
enum RowShape {
  /// Poster cards: for pictures taller than wide, for square ones, and for a
  /// row whose pictures tell nothing.
  posters,

  /// Wide cards: for pictures wider than they are tall.
  wide;

  /// The shape for a picture whose width ÷ height is [aspect].
  static RowShape of(double aspect) => aspect > 1 ? wide : posters;
}

/// How many of a row's first titles are looked at for the picture that tells
/// its shape.
const int kRowShapeTitles = 5;

/// The title whose poster tells the shape of a row of [items]: the first that
/// has one among the first [kRowShapeTitles], or null when none has.
BrowseItem? shapeTitleOf(List<BrowseItem> items) {
  for (final item in items.take(kRowShapeTitles)) {
    if (item.posterUrl?.trim().isNotEmpty ?? false) return item;
  }
  return null;
}
