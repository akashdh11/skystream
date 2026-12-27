/// What a person is told of a site's bot check, in Search's box of checks and
/// on Home alike (plan 3I, decisions 12 and 23): [siteCheckText], and the site
/// itself, [siteCheckHostOf].
library;

import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Where a site's check stands, [state], in words with no count of seconds.
///
/// - [elsewhere] is the host the browser was sent to, at
///   [HostCheckState.sentElsewhere];
/// - [searchingAgain], whether a search that met the check runs again now that
///   it cleared;
/// - [canUpdate], whether the device's browser can be updated, at
///   [HostCheckState.outdated].
String siteCheckText(
  AppLocalizations l10n,
  HostCheckState state, {
  String? elsewhere,
  bool searchingAgain = false,
  required bool canUpdate,
}) => switch (state) {
  HostCheckState.checking => l10n.searchCheckStateChecking,
  HostCheckState.needsPerson => l10n.checkStateNeedsYou,
  HostCheckState.opening => l10n.searchCheckStateOpening,
  HostCheckState.cleared =>
    searchingAgain ? l10n.checkStateSearchingAgain : l10n.checkStateCleared,
  HostCheckState.unreachable => l10n.checkStateUnreachable,
  HostCheckState.blocked => l10n.checkStateBlocked,
  HostCheckState.sentElsewhere => l10n.checkStateSentElsewhere(
    siteCheckHostOf(elsewhere ?? ''),
  ),
  HostCheckState.stillNotCleared => l10n.checkStateStillNotCleared,
  HostCheckState.outdated =>
    canUpdate ? l10n.checkStateOutdated : l10n.checkStateTooOld,
  HostCheckState.ineffective => l10n.checkStateIneffective,
  HostCheckState.keepsAsking => l10n.checkStateKeepsAsking,
};

/// The start of a scheme, `https://`, or of an address with none, `//`.
final RegExp _schemeStart = RegExp(r'^(?:[A-Za-z][A-Za-z0-9+.\-]*:)?//');

/// Where a host's address goes on past it: its path, its query or its
/// fragment.
final RegExp _pastHost = RegExp('[/?#]');

/// What a screen shows of [host]: the host itself, as the host checks give it
/// (Ruling 3D-13). One given as an address all the same, with a scheme or
/// without one, shows its host alone: never its scheme, its user, its port,
/// its path, its query or its fragment. What the checks give is a domain, so
/// this is a guard.
String siteCheckHostOf(String host) {
  var rest = host.replaceFirst(_schemeStart, '');
  final past = rest.indexOf(_pastHost);
  if (past >= 0) rest = rest.substring(0, past);
  rest = rest.substring(rest.lastIndexOf('@') + 1);
  // A port follows the host's colon; an IPv6 host's colons are bracketed.
  final hostEnd = rest.startsWith('[') ? rest.indexOf(']') + 1 : 0;
  final port = rest.indexOf(':', hostEnd);
  return port < 0 ? rest : rest.substring(0, port);
}
