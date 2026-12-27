import 'package:go_router/go_router.dart' show GoRouterState;
import 'package:sky_core/sky_core.dart' show AppDestination, GridTarget;
import 'package:skystream/app/router/route_extra_codec.dart' show GridPushed;
import 'package:skystream/app/router/routes.dart' show kGridPath;
import 'package:skystream/app/router/title_links.dart' show queryOf;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// The tabs whose root has a grid route under it (Ruling 3B-3).
const List<AppDestination> _gridTabs = [
  AppDestination.home,
  AppDestination.search,
  AppDestination.explore,
];

/// The location of [target]'s grid page on [tab]: the tab's path, then
/// [kGridPath], with the target as its query (Ruling 3B-3). Only Home, Search
/// and Explore have a grid route; another tab's location names no route.
///
/// A provider or section that starts with U+FEFF loses it on the way back,
/// since Dart's UTF-8 decoder drops a leading byte-order mark: `gridTargetOf`
/// reads it without the mark.
String gridLocation(AppDestination tab, GridTarget target) => Uri(
  path: '${tab.path}/$kGridPath',
  queryParameters: target.toQuery(),
).toString();

/// The target that [state]'s query names, or null when it names none: when
/// the query does not parse as a target, or does not decode at all, as a
/// link's may not (`queryOf`; 1E Ruling 55).
///
/// A value that starts with U+FEFF comes back without it, since Dart's UTF-8
/// decoder drops a leading byte-order mark. A key given twice in the query
/// is read at its last value, as `Uri` keeps it.
GridTarget? gridTargetOf(GoRouterState state) {
  final query = queryOf(state);
  return query == null ? null : GridTarget.fromQuery(query);
}

/// Where the router sends [state] when it is a grid page that was not pushed:
/// its tab's root, with nothing pushed. Null, for no redirect, for any other
/// location, and for a grid page that was pushed, which carries [GridPushed]
/// as its extra (Ruling 3B-4).
///
/// A grid location reached without the marker is a link, warm or cold, or a
/// stray `go`. A `go` keys a page by its path pattern, so two grids reached
/// that way would share one page and its memory (1E Rulings 40 and 41). It
/// lands on the tab instead, and the log notes it with the decoded target's
/// kind, or `none`, and never a value of the query (rule 3). Nothing in the
/// app makes a grid link, so the grid is not pushed after the frame, as a
/// link's title is.
///
/// The router runs its redirect for every location it parses: the pushed
/// grid's own included, which the marker lets through. A restored grid is not
/// redirected at all, being a pushed page: on a tab switch, go_router restores
/// the tab's saved stack and runs the redirect on the tab's own location,
/// `/home` say, which passes, and the pushed grid comes back with the stack; a
/// process restore goes the same way (Ruling 3B-33, M2).
String? gridLinkRedirect(GoRouterState state) {
  final tab = _gridTabAt(state.matchedLocation);
  if (tab == null || state.extra is GridPushed) return null;
  final kind = gridTargetOf(state)?.runtimeType.toString() ?? 'none';
  talker.info(
    'A ${tab.name} grid location that was not pushed lands on the tab ($kind)',
  );
  return tab.path;
}

/// The tab whose grid route sits at [matchedLocation], or null when none
/// does.
AppDestination? _gridTabAt(String matchedLocation) {
  for (final tab in _gridTabs) {
    if (matchedLocation == '${tab.path}/$kGridPath') return tab;
  }
  return null;
}
