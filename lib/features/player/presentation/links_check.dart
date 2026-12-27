import 'package:clock/clock.dart';

import '../../../common/extensions/host_checks.dart';
import '../../../core/network/clearance/clearance.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/player_session.dart';
import '../domain/stream_resolver.dart' show ProviderReader, checkSourcesFor;
import 'view_models/startup_model.dart' show StartupCheck;

/// The check of a site that the links wait for, for whatever tells of it while
/// there is no picture. Of a TMDB title's many finders only one that still
/// stands counts, and only until another has brought links. [read] finds the
/// plugins.
///
/// Once nothing plays any more ([failed]) it is also one that kept a new link
/// from us, in place of one that ran out: [goneFrom] are those who gave them.
/// And if nobody found anything, that the device's browser is too old for a
/// check says why, whoever met it.
HostCheck? checkOfLinks(
  HostChecks checks,
  PlayerSession session,
  ProviderReader read, {
  bool failed = false,
  Set<String> goneFrom = const {},
}) {
  final (:met, :many) = checksOfLinks(checks, session, read, goneFrom);
  HostCheck? latest;
  HostCheck? outdated;
  for (final check in met) {
    if (check.state == HostCheckState.outdated) outdated = check;
    // Nobody waits for one that is under way once all has failed.
    if (many && !check.wantsPerson && (failed || !check.pending)) continue;
    if (latest == null || check.metAt.isAfter(latest.metAt)) latest = check;
  }
  return latest ?? (failed && goneFrom.isEmpty ? outdated : null);
}

/// The checks that those who were asked for the links have met, and whether
/// that is more than the title's own.
({List<HostCheck> met, bool many}) checksOfLinks(
  HostChecks checks,
  PlayerSession session,
  ProviderReader read,
  Set<String> goneFrom,
) {
  final view = session.viewState.value;
  final own = checkSourcesFor(read, view.item, session.videoUrl);
  if (own == null && goneFrom.isEmpty && view.startup.sources.isNotEmpty) {
    return (met: const [], many: false);
  }
  return (
    met: checksMet(
      checks,
      session,
      by: own == null && goneFrom.isEmpty ? null : {...?own, ...goneFrom},
    ),
    many: own == null || goneFrom.isNotEmpty,
  );
}

/// The checks that anybody, or those [by] whom they are filed under, met since
/// the links were asked for.
List<HostCheck> checksMet(
  HostChecks checks,
  PlayerSession session, {
  Set<String>? by,
}) {
  final asked = session.linksAskedAt;
  if (asked == null) return const [];
  return checks.since(asked.subtract(const Duration(seconds: 5)), sources: by);
}

/// What the player says of [check], or null for one that is over. [clearance]
/// knows whether a newer browser is to be had for a check that asks for one.
StartupCheck? saidOfCheck(
  HostCheck check,
  AppLocalizations l10n,
  Clearance clearance,
) {
  final said = _wordsOf(check, l10n, clearance);
  return said == null
      ? null
      : StartupCheck(
          said,
          needsPerson: check.wantsPerson,
          counts: check.state == HostCheckState.checking,
        );
}

String? _wordsOf(HostCheck check, AppLocalizations l10n, Clearance clearance) {
  final seconds = clock.now().difference(check.since).inSeconds;
  return switch (check.state) {
    HostCheckState.checking => l10n.checkLineChecking(
      check.host,
      seconds < 0 ? 0 : seconds,
    ),
    HostCheckState.opening => l10n.checksOpening(check.host),
    HostCheckState.needsPerson ||
    HostCheckState.stillNotCleared => l10n.checkLineNeedsYou(check.host),
    HostCheckState.outdated =>
      !clearance.isReady || clearance.solver.engineUpdatable
          ? l10n.checkStateOutdated
          : l10n.checkStateTooOld,
    HostCheckState.ineffective => l10n.checkStateIneffective,
    HostCheckState.keepsAsking => l10n.checkStateKeepsAsking,
    HostCheckState.cleared ||
    HostCheckState.unreachable ||
    HostCheckState.blocked ||
    HostCheckState.sentElsewhere => null,
  };
}
