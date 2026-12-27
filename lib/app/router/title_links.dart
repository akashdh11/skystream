import 'package:go_router/go_router.dart' show GoRouterState;
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:skystream/app/router/route_extra_codec.dart' show TitlePushed;
import 'package:skystream/app/router/routes.dart' show kTitlePath;

/// The location of [target]'s title page: the title route's path, with the
/// target as its query (Ruling 2J-1).
String titleLocation(TitleTarget target) =>
    Uri(path: kTitlePath, queryParameters: target.toQuery()).toString();

/// The query of [state]'s location, or null when it does not decode: what
/// [titleTargetOf] and `gridTargetOf` read their target from.
///
/// A link's query may hold a percent-escape that is no UTF-8, such as `%FF`.
/// Android's filter admits it, and Dart throws a `FormatException` as it
/// decodes the query; thrown in a redirect or a page's build, it would stop
/// the app. Such a query names no target (1E Ruling 55).
Map<String, String>? queryOf(GoRouterState state) {
  try {
    return state.uri.queryParameters;
  } on FormatException {
    return null;
  }
}

/// The target that [state]'s query names, or null when it names none: when
/// the query does not parse as a target, or does not decode at all
/// ([queryOf]).
TitleTarget? titleTargetOf(GoRouterState state) {
  final query = queryOf(state);
  return query == null ? null : TitleTarget.fromQuery(query);
}

/// Where the router sends [state] when it is a title page that was not pushed:
/// [home], the Default Home Screen tab's location, after [pushLater] is given
/// the title its query names, if any, to push over that tab. Null, for no
/// redirect, for any other location, and for a title page that was pushed, which
/// carries [TitlePushed] as its extra (Ruling 2J-2).
///
/// A `/title` reached without the marker is a link, warm or cold, or a stray
/// `go`. Each would replace the shell by the title page, a route beside the
/// shell, and Back would then leave the app (1E Ruling 43). So the link lands
/// on the tab, and its title is pushed over it once the frame that lands there
/// is done, which is [pushLater]'s to do. A query that names no target lands on
/// the tab alone.
///
/// The router runs its redirect for every location it parses: the pushed
/// title's own included, which the marker lets through. A restored title page
/// is not redirected at all, being a pushed page: go_router rebuilds it from its
/// location and its extra.
String? titleLinkRedirect(
  GoRouterState state, {
  required String home,
  required void Function(TitleTarget target) pushLater,
}) {
  if (state.matchedLocation != kTitlePath || state.extra is TitlePushed) {
    return null;
  }
  if (titleTargetOf(state) case final target?) pushLater(target);
  return home;
}
