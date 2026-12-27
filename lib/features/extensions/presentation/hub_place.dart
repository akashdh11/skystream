import 'package:flutter/widgets.dart';

/// Where a page of a hub stands (owner, 26 December 2026: the repositories, and
/// beside them what one of them lists, where there is room for both).
enum HubHalf {
  /// By itself: the hub, or a repository in its place.
  whole,

  /// The hub's repositories, beside what is open.
  list,

  /// What is open: a repository, all that is installed, or what a search found.
  open,
}

/// What a page of a hub asks of what holds it (`ExtensionPages`), which also
/// answers for it to the buttons in Settings' header.
abstract interface class HubPages {
  /// Opens the page with the token [token], in the hub's place or beside it.
  void open(String token);

  /// Closes the page with the token [token], which has nothing left to show, or
  /// whose repository the person has removed: [beside] is the row that they are
  /// at then, null for none.
  void close(String token, {String? beside});

  /// Closes the search that stands beside the repositories. With [returns] the
  /// focus goes back to what opened it.
  void endSearch({bool returns = false});
}

/// One of a page's halves, or the page: what stands in it asks here which it is.
class HubPlace extends InheritedWidget {
  const HubPlace({
    super.key,
    required this.pages,
    this.half = HubHalf.whole,
    this.openToken,
    this.isAskedFor = true,
    required super.child,
  });

  final HubPages pages;
  final HubHalf half;

  /// The token of the page that stands beside the repositories: its row is the
  /// chosen one. Null in every other half, and while a search has its place.
  final String? openToken;

  /// Whether the person opened the page that stands there, and it isn't there by
  /// itself: what is new on that doesn't count as seen.
  final bool isAskedFor;

  /// The one round [context]; null for Stremio's page, which has no halves.
  static HubPlace? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HubPlace>();

  /// The one round [context], which isn't built again as it changes.
  static HubPlace? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HubPlace>();

  @override
  bool updateShouldNotify(HubPlace oldWidget) =>
      half != oldWidget.half ||
      openToken != oldWidget.openToken ||
      isAskedFor != oldWidget.isAskedFor ||
      pages != oldWidget.pages;
}
