import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFault,
        ShelfInstalled,
        ShelfRepository,
        ShelfView,
        isHostUnreached,
        mayWantSignIn;
import 'package:skystream/common/extensions/extension_waits.dart'
    show hubWaiting;
import 'package:skystream/features/extensions/domain/hub_facts.dart';

/// What a hub's status line says (plan 6C, §4).
@immutable
sealed class HubStatus {
  const HubStatus({this.checkedAt});

  /// The oldest check among the active repositories, one that failed included:
  /// its own row says that it did. Null where the line doesn't tell it, and
  /// when none was checked yet.
  final DateTime? checkedAt;

  /// Whether the line ends in "Check for updates".
  bool get offersCheck => true;

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is HubStatus &&
      other.checkedAt == checkedAt &&
      other._said == _said;

  @override
  int get hashCode => Object.hash(runtimeType, checkedAt, _said);

  /// What it says beside [checkedAt].
  Object? get _said => null;
}

/// This launch leaves the extensions out.
final class HubSafeStart extends HubStatus {
  const HubSafeStart();

  @override
  bool get offersCheck => false;

  @override
  String toString() => 'HubSafeStart()';
}

/// The person has switched the whole system off (plan 6D, R13).
final class HubPaused extends HubStatus {
  const HubPaused();

  @override
  bool get offersCheck => false;

  @override
  String toString() => 'HubPaused()';
}

/// A pass checks repositories: [checked] of [total]; 0 of 0 while it waits for
/// its turn, or doesn't know yet how many there are.
final class HubChecking extends HubStatus {
  const HubChecking({this.checked = 0, this.total = 0});

  final int checked;
  final int total;

  @override
  Object? get _said => (checked, total);

  @override
  String toString() => 'HubChecking($checked of $total)';
}

/// It has checked them all, and brings [count] extensions to a new version,
/// those that are done already among them.
final class HubUpdating extends HubStatus {
  const HubUpdating(this.count);

  final int count;

  @override
  Object? get _said => count;

  @override
  String toString() => 'HubUpdating($count)';
}

/// The last check reached nothing at all, just now (6C-R9).
final class HubOffline extends HubStatus {
  const HubOffline();

  @override
  String toString() => 'HubOffline()';
}

/// [count] things wait for the person (6C-R13).
final class HubNeedsPerson extends HubStatus {
  const HubNeedsPerson(this.count, {super.checkedAt});

  final int count;

  @override
  Object? get _said => count;

  @override
  String toString() => 'HubNeedsPerson($count)';
}

/// The last check of [count] repositories failed.
final class HubNotChecked extends HubStatus {
  const HubNotChecked(this.count, {this.only, super.checkedAt});

  final int count;

  /// What it is called, when it is one.
  final HubName? only;

  @override
  Object? get _said => (count, only);

  @override
  String toString() => 'HubNotChecked($count)';
}

/// A check has ended while the person was here, at [at], and brought something:
/// [updated] extensions are up to date now, [fresh] are new, and so are
/// [repositories].
final class HubBrought extends HubStatus {
  const HubBrought({
    required this.updated,
    required this.fresh,
    required this.at,
    this.repositories = 0,
  });

  final int updated;
  final int fresh;
  final int repositories;
  final DateTime at;

  @override
  Object? get _said => (updated, fresh, repositories, at);

  @override
  String toString() =>
      'HubBrought($updated updated, $fresh new, $repositories repositories)';
}

/// A check has ended while the person was here, and everything is up to date.
final class HubUpToDate extends HubStatus {
  const HubUpToDate({super.checkedAt});

  @override
  String toString() => 'HubUpToDate()';
}

/// The lists couldn't be read, and the Wi-Fi wants a sign-in first.
final class HubWantsSignIn extends HubStatus {
  const HubWantsSignIn();

  @override
  String toString() => 'HubWantsSignIn()';
}

/// Nothing to tell: updates come by themselves. "Not checked yet" without
/// [checkedAt].
final class HubAtRest extends HubStatus {
  const HubAtRest({super.checkedAt});

  @override
  String toString() => 'HubAtRest()';
}

/// How old a check may be before the hub looks again by itself.
const Duration hubCheckAge = Duration(days: 1);

/// How long a check that reached nobody says "Offline" to who wasn't there when
/// it ended: a network comes back unseen.
const Duration hubOfflineAge = Duration(minutes: 5);

/// The oldest check among [shelf]'s active repositories; null when none of them
/// was checked yet, or the lists weren't read.
DateTime? hubCheckedAt(ShelfView? shelf) {
  DateTime? oldest;
  for (final one in shelf?.repositories ?? const <ShelfRepository>[]) {
    final at = one.checkedAt;
    if (!one.enabled || at == null) continue;
    if (oldest == null || at.isBefore(oldest)) oldest = at;
  }
  return oldest;
}

/// Whether something of [shelf] failed for what a Wi-Fi's sign-in may lie behind
/// ([mayWantSignIn]): a list that is on, or an extension's update.
bool hubMayWantSignIn(ShelfView? shelf) =>
    (shelf?.repositories ?? const <ShelfRepository>[]).any(
      (one) => one.enabled && _mayWantSignIn(one.fault),
    ) ||
    (shelf?.installed ?? const []).any(
      (one) =>
          one.failure?.kind == ExtensionFailureKinds.update &&
          _mayWantSignIn(one.failure?.fault),
    );

bool _mayWantSignIn(CatalogFault? fault) =>
    fault != null && mayWantSignIn(fault);

/// Whether the hub looks again by itself at [now]: [last], the last check of all
/// the repositories of [shelf], is over a day old, or reached nobody. A check
/// without a network isn't the day's, but one that the person saw end isn't
/// done again before their eyes. The shelf tells of a check a moment after the
/// pass does, and alone after a start, when nobody knows of [last]. Lists that
/// nobody has read are no reason: they are fetched all the same.
bool hubIsCheckDue({
  required ShelfView? shelf,
  required HubPassResult? last,
  required DateTime now,
}) {
  final active = [
    for (final one in shelf?.repositories ?? const <ShelfRepository>[])
      if (one.enabled) one,
  ];
  final hasRead = active.any((one) => one.isRead);
  if (last != null &&
      last.only == null &&
      now.difference(last.at) <= hubCheckAge) {
    return hasRead && last.reachedNothing && !last.here;
  }
  if (hasRead && active.every(_isUnreached)) return true;
  final at = hubCheckedAt(shelf);
  return at == null
      ? hasRead && active.every((one) => one.isRead)
      : now.difference(at) > hubCheckAge;
}

/// Whether an extension of [shelf] that is on has a newer version in a list.
/// Its row says while the system is off that it installs once that is on.
bool hubHasWaitingUpdate(ShelfView? shelf) =>
    (shelf?.installed ?? const []).any(hubHasUpdate);

/// Whether [one] is on and has a newer version in a list.
bool hubHasUpdate(ShelfInstalled one) => one.enabled && one.offered != null;

/// What the status line says at [now]: the first of its table that applies
/// (plan 6C, §4). Null while there is nothing to say: before the lists were
/// read, and without a repository, which leaves nothing to check.
HubStatus? hubStatusOf({
  required ShelfView? shelf,
  required HubFacts facts,
  required DateTime now,
}) {
  if (facts.safeStart) return const HubSafeStart();
  if (facts.isOff) return const HubPaused();
  if (facts.pass.run case final run?) return _running(run);
  if (shelf == null) return null;

  final active = [
    for (final one in shelf.repositories ?? const <ShelfRepository>[])
      if (one.enabled) one,
  ];
  final failed = [
    for (final one in active)
      if (one.fault != null) one,
  ];
  final last = switch (facts.pass.last) {
    final last? when !last.stopped => last,
    _ => null,
  };
  if (facts.wantsSignIn && failed.any((one) => _mayWantSignIn(one.fault))) {
    return const HubWantsSignIn();
  }
  if (last != null && _isOffline(last, active, now)) return const HubOffline();

  final checkedAt = hubCheckedAt(shelf);
  final waiting = hubWaiting(
    shelf,
    facts.checks,
    passwordsMissing: facts.passwordsMissing,
  );
  if (waiting > 0) return HubNeedsPerson(waiting, checkedAt: checkedAt);
  if (failed.isNotEmpty) {
    return HubNotChecked(
      failed.length,
      only: failed.length == 1 ? HubName.of(failed.single) : null,
      checkedAt: checkedAt,
    );
  }
  if (active.isEmpty) return null;
  if (last != null && last.here) {
    if (last.updated > 0 || last.fresh > 0 || last.repositories > 0) {
      return HubBrought(
        updated: last.updated,
        fresh: last.fresh,
        repositories: last.repositories,
        at: last.at,
      );
    }
    if (_isUpToDate(last, shelf, facts.addedBy)) {
      return HubUpToDate(checkedAt: checkedAt);
    }
  }
  return HubAtRest(checkedAt: checkedAt);
}

HubStatus _running(HubPassRun run) {
  if (run.waiting) return const HubChecking();
  // Without a number it has only begun, once more maybe, with what it brought
  // before.
  return run.total > 0 && run.checked >= run.total && run.items.isNotEmpty
      ? HubUpdating(run.items.length)
      : HubChecking(checked: run.checked, total: run.total);
}

/// Whether [last] found just now that nothing can be reached. A check of one
/// repository says nothing of the others, and a server that answers, with an
/// error even, was reached. It ends with the first of the [active] ones that
/// answered since: one that was added, or read, or tried again.
bool _isOffline(
  HubPassResult last,
  List<ShelfRepository> active,
  DateTime now,
) =>
    last.reachedNothing &&
    last.only == null &&
    (last.here || now.difference(last.at) <= hubOfflineAge) &&
    active.every(
      (one) => one.fault == null
          ? !(one.checkedAt?.isAfter(last.at) ?? false)
          : _isUnreached(one),
    );

/// Whether the last check of [one] got no answer from its host.
bool _isUnreached(ShelfRepository one) => switch (one.fault) {
  final fault? => isHostUnreached(fault),
  null => false,
};

/// Whether [last] left nothing to do. A check of one repository can't say it,
/// nor one whose update failed: its row tells of that. Nor can one after which a
/// repository came that an extension added ([addedBy], by its token), which the
/// check didn't wait for.
bool _isUpToDate(
  HubPassResult last,
  ShelfView shelf,
  Map<String, String> addedBy,
) =>
    last.only == null &&
    last.failed.isEmpty &&
    !shelf.installed.any(_isBehind) &&
    !(shelf.repositories ?? const <ShelfRepository>[]).any(
      (one) =>
          addedBy.containsKey(one.token) &&
          (one.checkedAt?.isAfter(last.at) ?? false),
    );

bool _isBehind(ShelfInstalled one) =>
    one.offered != null ||
    one.filesMissing ||
    one.failure?.kind == ExtensionFailureKinds.update;
