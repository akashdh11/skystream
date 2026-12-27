import 'package:go_router/go_router.dart' show GoRouterState;
import 'package:skystream/app/router/title_links.dart' show queryOf;
import 'package:skystream/features/remote/remote.dart' show RemoteInvitation;

/// Where the router sends [state] when it is the link in the code picture of a
/// TV or a computer (`/settings/remote?id=…`): the remote's page in Settings,
/// after [invite] is given what it says. Null, for no redirect, for any other
/// location.
///
/// The link holds the digits that connect a phone, so what the router keeps, and
/// what is saved for a restart, is the location without them. One that isn't
/// whole opens the page alone.
String? remoteLinkRedirect(
  GoRouterState state, {
  required void Function(RemoteInvitation invitation) invite,
}) {
  if (state.uri.path != RemoteInvitation.path || !state.uri.hasQuery) {
    return null;
  }
  final invitation = switch (queryOf(state)) {
    null => null,
    final query => RemoteInvitation.of(query),
  };
  if (invitation != null) invite(invitation);
  return RemoteInvitation.path;
}
