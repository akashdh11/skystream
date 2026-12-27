import 'package:go_router/go_router.dart'
    show ImperativeRouteMatch, RouteMatchList;
import 'package:sky_core/sky_core.dart' show AppDestination, TitleTarget;
import 'package:skystream/app/router/routes.dart'
    show kCollectionsPath, kPlayerPath, kTitlePath;
import 'package:skystream/app/router/settings_location.dart'
    show settingsLocationOf, settingsPlaceIn;
import 'package:skystream/app/router/title_links.dart' show titleLocation;

/// Where [open], the pages of the router, is taken up again by an app that has
/// started itself anew. It opens this location as it would a link. Null before
/// the router has any page.
///
/// - **A title's page** opens again, also from under the player, which never
///   comes back by itself, and from under Settings or Library over it. A [film]
///   that was started from elsewhere, as from the downloads, opens its title.
/// - **Else the tab,** at its page of Settings or its collection. A grid needs
///   its tab under it, so that tab shows alone, and so does Search without what
///   was searched for.
///
/// Every location is made anew from what the address names. Whatever else stood
/// in it, such as the code of a link, stays behind.
Uri? comeBackLocation(RouteMatchList open, {TitleTarget? film}) {
  if (open.isEmpty) return null;
  // Those that lie over the tabs, the top one first; null for other pages.
  final titles = [
    for (final page in open.matches.reversed)
      if (page is ImperativeRouteMatch && page.matchedLocation != kPlayerPath)
        page.matchedLocation == kTitlePath ? _titleIn(page.matches.uri) : null,
  ];
  final title = titles.firstOrNull ?? film ?? titles.nonNulls.firstOrNull;
  return Uri.parse(title == null ? _onTab(open) : titleLocation(title));
}

TitleTarget? _titleIn(Uri uri) {
  try {
    return TitleTarget.fromQuery(uri.queryParameters);
  } on FormatException {
    return null;
  }
}

String _onTab(RouteMatchList open) {
  final collection = '${AppDestination.library.path}/$kCollectionsPath/';
  final top = open.last.matchedLocation;
  if (top.startsWith(collection)) return top;
  return switch (AppDestination.fromPath(open.uri.path)) {
    AppDestination.settings => settingsLocationOf(settingsPlaceIn(open.uri)),
    final tab => tab.path,
  };
}
