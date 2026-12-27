import 'package:go_router/go_router.dart' show GoRouterState;
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:skystream/app/router/route_extra_codec.dart' show LibraryPushed;
import 'package:skystream/app/router/title_links.dart' show queryOf;

/// The path of Library over a title page (`LibraryOverTitleRoute`). A collection's
/// page over that has the same path under it as in the Library tab.
const String kLibraryOverTitlePath = '/title-library';

/// The location of Library over a title page, on [tab].
String libraryOverTitleLocationOf(LibraryTab tab) =>
    '$kLibraryOverTitlePath?tab=${tab.name}';

/// The tab that [state] names, a location of Library in its tab or over a title.
/// Null for none, for a name that is no tab's and for a query that doesn't
/// decode.
LibraryTab? libraryTabIn(GoRouterState state) =>
    LibraryTab.values.asNameMap()[queryOf(state)?['tab']];

/// Where the router sends [state] when it is Library over a title, or a page of
/// it, that nobody pushed: a link or a stray `go`, which has no title under it,
/// goes to the same place in the Library tab. Null, for no redirect, for any other
/// location.
String? libraryOverTitleRedirect(GoRouterState state) {
  if (state.extra is LibraryPushed) return null;
  final path = AppDestination.library.path;
  final here = state.uri.path;
  if (here.startsWith('$kLibraryOverTitlePath/')) {
    return '$path${here.substring(kLibraryOverTitlePath.length)}';
  }
  if (state.matchedLocation != kLibraryOverTitlePath) return null;
  final tab = libraryTabIn(state);
  return tab == null ? path : '$path?tab=${tab.name}';
}

/// Where the router sends [state] when it is a link that names a tab of
/// Library, `/library?tab=bookmarks`: Library's own location, after [choose]
/// is given the tab. Null, for no redirect, for any other location (plan 5A,
/// 5A-R20).
///
/// The link chooses once. What the router keeps for the Library tab, and what
/// is saved for a restart, is the location without the query, so nothing
/// chooses again when the person comes back to the tab or the app is brought
/// back. A name that is no tab's is taken off like any other, and Library
/// opens as it would have.
///
/// A query that doesn't decode is left to the page (1E Ruling 55), which takes
/// no argument from it.
String? libraryLinkRedirect(
  GoRouterState state, {
  required void Function(LibraryTab tab) choose,
}) {
  if (state.matchedLocation != AppDestination.library.path) return null;
  final query = queryOf(state);
  if (query == null || !query.containsKey('tab')) return null;
  final tab = libraryTabIn(state);
  if (tab != null) choose(tab);
  return AppDestination.library.path;
}
