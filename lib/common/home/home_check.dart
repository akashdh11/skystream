/// The bot check of a site Home's provider met, as Home shows it (plan 3I,
/// decision 23): [HomeCheck].
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show redactAddresses;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState;

/// How long a check has to last before it takes the place of Home's grey boxes:
/// one that clears at once shows nothing.
const Duration kHomeCheckAfter = Duration(seconds: 1);

/// Where the check of [host] stands, for Home: no time in it, so Home changes
/// only when one of these does.
///
/// A hand-written value (Ruling 2J-11). Its [toString] holds two hosts and a
/// state, any address cut to its host.
@immutable
final class HomeCheck {
  const HomeCheck(
    this.host,
    this.state, {
    this.elsewhere,
    this.canUpdate = false,
  });

  /// What Home shows of [check].
  HomeCheck.of(HostCheck check)
    : this(
        check.host,
        check.state,
        elsewhere: check.elsewhere,
        canUpdate: check.canUpdate,
      );

  /// The site checked: a host, never an address.
  final String host;

  /// Where its check stands.
  final HostCheckState state;

  /// The host the browser was sent to, at [HostCheckState.sentElsewhere], or
  /// null.
  final String? elsewhere;

  /// Whether the device's browser, too old for the check, can be updated
  /// ([HostCheck.canUpdate]).
  final bool canUpdate;

  /// Whether it may still clear: under way, or waiting for a person. Any other
  /// check has ended badly.
  bool get open => state.pending || state.wantsPerson;

  @override
  bool operator ==(Object other) =>
      other is HomeCheck &&
      other.host == host &&
      other.state == state &&
      other.elsewhere == elsewhere &&
      other.canUpdate == canUpdate;

  @override
  int get hashCode => Object.hash(host, state, elsewhere, canUpdate);

  @override
  String toString() {
    final sentTo = switch (elsewhere) {
      final away? => ', sent to ${redactAddresses(away)}',
      null => '',
    };
    return 'HomeCheck(${redactAddresses(host)}, ${state.name}$sentTo)';
  }
}
