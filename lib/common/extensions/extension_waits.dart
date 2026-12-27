/// What of an extension system waits for the person (plan 6C, R13): the sites'
/// checks as the hub and the dot on Settings ask for them, and the one rule both
/// count by. Values alone, and none of them holds an address.
library;

import 'package:flutter/foundation.dart' show immutable, setEquals;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, ExtensionIds, ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFault,
        CatalogFaultCode,
        ShelfInstalled,
        ShelfRepository,
        ShelfView,
        SkyStreamRegistered;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, extensionOfCheckSource;

/// Where the check of one site stands.
///
/// [HostCheckState] alone doesn't say whose site it is: [extensions] does, those
/// whose own calls met the check. A catalog's fetch names the site in its fault
/// instead (`CatalogFault.host`).
@immutable
final class HubCheck {
  const HubCheck({
    required this.host,
    required this.state,
    this.elsewhere,
    this.canUpdate = false,
    this.extensions = const {},
  });

  /// The site, as `HostCheck.host` names it.
  final String host;
  final HostCheckState state;

  /// The host the browser was sent to ([HostCheckState.sentElsewhere]).
  final String? elsewhere;

  /// Whether the device's browser can be updated ([HostCheck.canUpdate]).
  final bool canUpdate;

  final Set<ExtensionId> extensions;

  /// Whether a person can clear it: Verify.
  bool get wantsPerson =>
      state == HostCheckState.needsPerson ||
      state == HostCheckState.stillNotCleared ||
      state == HostCheckState.keepsAsking;

  /// Whether it is under way.
  bool get pending =>
      state == HostCheckState.checking || state == HostCheckState.opening;

  @override
  bool operator ==(Object other) =>
      other is HubCheck &&
      other.host == host &&
      other.state == state &&
      other.elsewhere == elsewhere &&
      other.canUpdate == canUpdate &&
      setEquals(other.extensions, extensions);

  @override
  int get hashCode =>
      Object.hash(host, state, elsewhere, canUpdate, extensions.length);

  @override
  String toString() =>
      'HubCheck(${state.name}, ${extensions.length} extensions)';
}

/// [all], the checks of this launch, by [HubCheck.host]. [registered] gives
/// SkyStream's extensions as they run, by which a check's source is read back to
/// its extension; it is asked only when a check has a source. [addOns] are the
/// person's Stremio add-ons, where they matter: a source names one by its host,
/// so a check that one of them met stands before each at that host.
Map<String, HubCheck> hubChecksOf(
  List<HostCheck> all, {
  required List<SkyStreamRegistered> Function() registered,
  Iterable<ExtensionId> addOns = const [],
}) {
  final hasSource = all.any((check) => check.sources.isNotEmpty);
  final skyStream = hasSource ? registered() : const <SkyStreamRegistered>[];
  // Read once: an add-on's host is taken out of its address.
  final byHost = <String, List<ExtensionId>>{};
  if (hasSource) {
    for (final id in addOns) {
      (byHost[id.label] ??= []).add(id);
    }
  }
  return {
    for (final check in all)
      check.host: HubCheck(
        host: check.host,
        state: check.state,
        elsewhere: check.elsewhere,
        canUpdate: check.canUpdate,
        extensions: {
          for (final source in check.sources) ...[
            ?extensionOfCheckSource(source, skyStream: skyStream),
            ...?byHost[source],
          ],
        },
      ),
  };
}

/// The sites' checks as the rows ask for them: by the host a fault names, and
/// by the extension that met one.
final class HubSites {
  HubSites(this._byHost) {
    for (final check in _byHost.values) {
      if (check.state == HostCheckState.cleared) continue;
      for (final id in check.extensions) {
        final other = _byExtension[id];
        if (other == null || _before(check, other)) _byExtension[id] = check;
      }
    }
  }

  final Map<String, HubCheck> _byHost;
  final Map<ExtensionId, HubCheck> _byExtension = {};

  /// Of two sites of one extension, the one a person can do something about,
  /// then the one under way, then by host, so that a row doesn't flicker.
  static bool _before(HubCheck a, HubCheck b) {
    int rank(HubCheck one) => one.wantsPerson
        ? 0
        : one.pending
        ? 1
        : 2;
    final byRank = rank(a) - rank(b);
    return byRank != 0 ? byRank < 0 : a.host.compareTo(b.host) < 0;
  }

  /// The check that [fault] failed for; null when it is another fault, when
  /// its site isn't known, and once the check is passed: then the same again
  /// may work. One this launch knows nothing of wants the person still: the
  /// checks aren't kept, the fault is.
  HubCheck? ofFault(CatalogFault? fault) {
    if (fault?.code != CatalogFaultCode.needsPerson) return null;
    final host = fault?.host;
    if (host == null) return null;
    final check = _ofHost(host);
    if (check == null) {
      return host.contains('…')
          ? null
          : HubCheck(host: host, state: HostCheckState.needsPerson);
    }
    return check.state == HostCheckState.cleared ? null : check;
  }

  /// A check goes by its site, `films.test`, a fault by the host that answered,
  /// which may stand under it: `cdn.films.test`.
  HubCheck? _ofHost(String host) {
    for (var name = host; ; name = name.substring(name.indexOf('.') + 1)) {
      if (_byHost[name] case final check?) return check;
      if (!name.contains('.')) return null;
    }
  }

  /// The check that [one]'s own calls met. One that is switched off calls
  /// nobody.
  HubCheck? metBy(ShelfInstalled one) =>
      one.enabled ? _byExtension[one.item.id] : null;

  /// The check between [one] and its work, as far as somebody can still pass
  /// it: it waits for the person, or is under way.
  HubCheck? between(ShelfInstalled one) =>
      ofFault(one.failure?.fault) ?? _open(metBy(one));

  /// The check between [one], a repository or an add-on, and what it gives: the
  /// one that its last check failed for, else the one that an add-on's own calls
  /// met since, as far as somebody can still pass that.
  HubCheck? before(ShelfRepository one) =>
      ofFault(one.fault) ??
      (one.enabled && one.kind == ExtensionRepository.addonKind
          ? _open(_byExtension[ExtensionIds.stremio(one.url)])
          : null);

  static HubCheck? _open(HubCheck? met) =>
      met != null && (met.wantsPerson || met.pending) ? met : null;
}

/// Whether [one] waits for the person (6C-R13): its site wants to see one, or it
/// failed so often that trying again by itself won't help, unless its site is
/// being passed right now. One that is switched off waits for nobody: whoever
/// did that because it is broken has done their part. A site that nobody can
/// pass changes nothing. The hub's row shows a failure from the first.
///
/// One whose saved password can't be read any more ([passwordMissing]) waits as
/// well: it doesn't run until somebody types it again.
bool hubWaitsForPerson(
  ShelfInstalled one,
  HubSites sites, {
  bool passwordMissing = false,
}) {
  if (!one.enabled) return false;
  if (passwordMissing) return true;
  final site = sites.between(one);
  if (site != null && site.wantsPerson) return true;
  return !(site?.pending ?? false) && _failedForGood(one);
}

bool _failedForGood(ShelfInstalled one) {
  final failure = one.failure;
  final again = (failure?.attempts ?? 0) >= 2;
  if (one.filesMissing) {
    // A pass gets them from its own repository alone.
    return again ||
        one.listedNowhere ||
        (one.repository != null && !one.fromOwn);
  }
  return switch (failure?.kind) {
    ExtensionFailureKinds.update => again,
    // `hung` is said of the second time already.
    ExtensionFailureKinds.load =>
      again || failure!.fault.code == CatalogFaultCode.hung,
    _ => false,
  };
}

/// Whether [one] is an add-on that answers nothing before it is set up on its
/// website (6G-R10): it waits for the person as long as it is on.
bool hubNeedsSetup(ShelfRepository one) =>
    one.items?.firstOrNull?.needsSetup ?? false;

/// How many things of [shelf] wait for the person: each extension, and each site
/// once, however many extensions and repositories wait for it. [checks] are the
/// sites' of this launch, by [HubCheck.host], and [passwordsMissing] the
/// extensions whose saved password can't be read any more. The hub's status line,
/// the dot on Settings and the section's badge all count by it.
int hubWaiting(
  ShelfView shelf,
  Map<String, HubCheck> checks, {
  Set<ExtensionId> passwordsMissing = const {},
}) {
  final sites = HubSites(checks);
  final hosts = <String>{};
  var count = 0;
  for (final one in shelf.installed) {
    // An add-on is its own repository, and is counted as that.
    if (one.item.id.system == ExtensionSystem.stremio) continue;
    final passwordMissing = passwordsMissing.contains(one.item.id);
    if (!hubWaitsForPerson(one, sites, passwordMissing: passwordMissing)) {
      continue;
    }
    final site = sites.between(one);
    if (site != null && site.wantsPerson) {
      hosts.add(site.host);
    } else {
      count++;
    }
  }
  for (final repository in shelf.repositories ?? const <ShelfRepository>[]) {
    if (!repository.enabled) continue;
    // Its site can wait until it is set up, as on its row.
    if (hubNeedsSetup(repository)) {
      count++;
    } else if (sites.before(repository) case final site?
        when site.wantsPerson) {
      hosts.add(site.host);
    }
  }
  return count + hosts.length;
}
