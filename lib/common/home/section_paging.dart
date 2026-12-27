import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/common/browse/browse_item.dart';

/// Where a section of a provider's home goes on after its first page, as its
/// extension said: the [request] of that home which gives it, from 0, and whether
/// a page [hasNext] after the one that said so.
///
/// An extension that says nothing of pages counts as having one more, so only
/// that page tells.
typedef SectionPaging = ({int request, bool hasNext});

/// A page of a section, for its own grid: every title of it with an address, and
/// where the section goes on, or null for one that is there whole.
@immutable
final class HomeSectionPage {
  const HomeSectionPage(this.items, {this.paging});

  final List<BrowseItem> items;
  final SectionPaging? paging;

  /// How many titles, and where it goes on: never a title.
  @override
  String toString() => 'HomeSectionPage(${items.length} titles, $paging)';
}
