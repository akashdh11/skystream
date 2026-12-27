import 'package:go_router/go_router.dart' show GoRouterState;
import 'package:skystream/app/router/title_links.dart' show queryOf;
import 'package:skystream/features/party/party.dart' show PartyInvitation;

/// Where the router sends [state] when it is an invitation to a watch party on a
/// server of somebody's own (`/settings/general?server=…&party=…`): the page in
/// Settings with "Join with a code", after [open] is given what it says. Null, for
/// no redirect, for any other location.
///
/// The code is the party's key, so what the router keeps, and what is saved for a
/// restart, is the location without it. An invitation that isn't whole opens the
/// page alone.
String? partyLinkRedirect(
  GoRouterState state, {
  required void Function(PartyInvitation invitation) open,
}) {
  if (state.uri.path != PartyInvitation.path || !state.uri.hasQuery) {
    return null;
  }
  if (queryOf(state) case final query?) {
    if (PartyInvitation.inQuery(query) case final invitation?) open(invitation);
  }
  return PartyInvitation.path;
}
