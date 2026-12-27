import 'package:go_router/go_router.dart' show GoRouterState;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/app/router/title_links.dart' show queryOf;
import 'package:skystream/features/sync/sync.dart' show SyncLink;

/// Where the router sends [state] when it is the link in the code picture of
/// "Add a device" (`/settings/backup?code=…`): that page in Settings, after [ask]
/// is given the code, and the server where the link names one. Null, for no
/// redirect, for any other location.
///
/// The code lets a device in, so what the router keeps, and what is saved for a
/// restart, is the location without it. A code that can't be one opens the page
/// alone.
String? syncLinkRedirect(
  GoRouterState state, {
  required void Function(String code, ServerAddress? server) ask,
}) {
  if (state.uri.path != SyncLink.path || !state.uri.hasQuery) return null;
  if (queryOf(state) case final query?) {
    if (SyncLink.read(query) case (:final code, :final server)) {
      ask(code, server);
    }
  }
  return SyncLink.path;
}
