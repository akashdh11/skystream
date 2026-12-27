import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart'
    show ShelfInstalled, ShelfItem, ShelfRepository, ShelfView;
import 'package:skystream/common/extensions/extension_windows.dart'
    show ExtensionWindowApplying, ExtensionWindowKind, ExtensionWindowOpening;
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';

/// What can be done with an extension, in its detail and its menu.
enum HubActKind {
  /// Install it, or install it again after a removal, from [HubAct.from].
  install,

  /// Retry: what [HubAct.way] says the same again is.
  again,

  /// Show the person the site's check.
  verify,

  /// Open Settings' Network page.
  network,

  /// Open the store's page of the device's browser engine.
  browser,

  /// Open the sign-in that the Wi-Fi wants.
  signIn,

  /// Fetch the newer version of its own repository (6C-R19).
  update,

  /// Open its own settings: the form with the switches of its providers (plan
  /// 6D-3), or the window it has for them (6D-R9).
  settings,

  /// Open the messages it keeps, [HubAct.count] of them (6D-R11).
  support,

  /// Open the last link that it offered, at [HubAct.host].
  link,

  /// Run it once and say what it gives (plan 6G, R2).
  test,

  /// End that. It stands where [test] stood.
  stopTest,

  /// Give it the settings that are kept for another source's copy,
  /// [HubAct.kept] (plan 6C, 6C-13).
  useKept,

  /// Take it from [HubAct.from], another repository than its own: a swap.
  installFrom,

  /// Uninstall it.
  remove,

  /// Delete the settings that it left (6C-R16).
  forget;

  /// Whether it does something only while the whole system is on
  /// (`HubSystem.switched`). What removes works always, and so does what ends
  /// something.
  bool get needsSystem => switch (this) {
    remove || forget || link || stopTest => false,
    _ => true,
  };

  /// Whether it is no answer to the state the extension is in: it stands there
  /// whenever there is something behind it.
  bool get isAside => switch (this) {
    settings || support || link || test || stopTest => true,
    _ => false,
  };
}

/// Why nothing is behind a button of a detail.
enum HubNothing {
  /// Its extension has nothing of the kind, as turned out since the detail was
  /// opened.
  none,

  /// Its extension is switched off.
  off,
}

/// One of the buttons of a detail, and of the lines of its menu.
@immutable
final class HubAct {
  const HubAct(
    this.kind, {
    this.from,
    this.way,
    this.kept,
    this.count = 0,
    this.host,
    this.isBusy = false,
    this.isOff = false,
    this.isCancel = false,
    this.nothing,
  });

  final HubActKind kind;

  /// The repository it installs from: of [HubActKind.install],
  /// [HubActKind.update] and [HubActKind.installFrom].
  final HubCopy? from;

  /// Of [HubActKind.again], [HubActKind.verify], [HubActKind.network] and
  /// [HubActKind.browser].
  final HubWay? way;

  /// Of [HubActKind.useKept].
  final HubKept? kept;

  /// Of [HubActKind.support]: how many messages there are.
  final int count;

  /// Of [HubActKind.link]: the site alone, never the whole address.
  final String? host;

  /// Whether what it opens is on its way: the same button gives that up.
  final bool isCancel;

  /// Why there is nothing behind it now, null while there may be: it keeps its
  /// place, dimmed, until the detail closes.
  final HubNothing? nothing;

  /// Whether it is what is under way: a spinner.
  final bool isBusy;

  /// Whether it has to wait for what is under way.
  final bool isOff;

  /// What names it, and its stop, among an extension's.
  String get id => switch (kind) {
    HubActKind.installFrom => 'from.${from!.source.token}',
    HubActKind.useKept => 'kept.${kept!.token}',
    HubActKind.stopTest => HubActKind.test.name,
    _ => kind.name,
  };

  /// Whether it takes something away.
  bool get isDanger => switch (kind) {
    HubActKind.remove || HubActKind.forget => true,
    _ => false,
  };

  HubAct _at({required bool work, required bool isIt}) => HubAct(
    kind,
    from: from,
    way: way,
    kept: kept,
    count: count,
    host: host,
    isBusy: isIt,
    isOff: work && !isIt,
    nothing: nothing,
  );

  @override
  bool operator ==(Object other) =>
      other is HubAct &&
      other.kind == kind &&
      other.from == from &&
      other.way == way &&
      other.kept == kept &&
      other.count == count &&
      other.host == host &&
      other.isBusy == isBusy &&
      other.isOff == isOff &&
      other.isCancel == isCancel &&
      other.nothing == nothing;

  @override
  int get hashCode => Object.hash(
    kind,
    from,
    way,
    kept,
    count,
    host,
    isBusy,
    isOff,
    isCancel,
    nothing,
  );

  @override
  String toString() =>
      'HubAct($id${isBusy ? ', busy' : ''}${isOff ? ', off' : ''}'
      '${isCancel ? ', cancels' : ''}${nothing == null ? '' : ', nothing: ${nothing!.name}'})';
}

/// Settings of an extension that are kept for another source's copy than the one
/// that is there, which can't read them (plan 6C, 6C-13).
@immutable
final class HubKept {
  const HubKept({required this.token, this.name, this.to});

  /// What names its address, as a repository's is named (`shelfTokenOf`).
  final String token;

  /// The source; null where nobody knows it.
  final HubName? name;

  /// The source of the copy that is there, which would get them: the person says
  /// yes to that one alone. Null where nobody knows it.
  final HubSource? to;

  @override
  bool operator ==(Object other) =>
      other is HubKept &&
      other.token == token &&
      other.name == name &&
      other.to == to;

  @override
  int get hashCode => Object.hash(token, name, to);

  @override
  String toString() => 'HubKept($token)';
}

/// The copy of an extension that one repository lists.
@immutable
final class HubCopy {
  const HubCopy({required this.source, this.version});

  final HubSource source;

  /// Null for a system whose extensions have none.
  final String? version;

  @override
  bool operator ==(Object other) =>
      other is HubCopy && other.source == source && other.version == version;

  @override
  int get hashCode => Object.hash(source, version);

  @override
  String toString() => 'HubCopy($source)';
}

/// What the detail of an extension shows (plan 6C, §4, "The detail").
///
/// It is always the whole extension: opened from the row of another
/// repository's copy, it shows the one that is installed, and that repository
/// among those it can be installed from.
@immutable
final class HubDetail {
  const HubDetail({
    required this.row,
    this.enabled,
    this.gone,
    this.isSwitchOff = false,
    this.offered,
    this.updatesFrom,
    this.settingsOf,
    this.kept = const [],
    this.alsoIn = const [],
    this.own = const [],
    this.others = const [],
  });

  /// What its row says, wherever it stands: `hubExtensionOf`.
  final HubExtensionRow row;

  ShelfItem get item => row.item;

  /// Its switch; null while it isn't installed. Where nothing is installed one by
  /// one, it has one as long as a repository lists it.
  final bool? enabled;

  /// What it was before it was removed in this visit, or while this detail is
  /// open; null for one that is installed, or wasn't there.
  final ShelfInstalled? gone;

  /// Whether it was removed a moment ago: what it stored may still be there.
  bool get isRemoved => gone != null;

  /// Whether the switch has to wait: it is being removed.
  final bool isSwitchOff;

  /// The newer version its repository lists.
  final String? offered;

  /// The repository its updates come from. Null for one that isn't installed,
  /// and for one whose own repository lists it no more, or isn't known to.
  final HubSource? updatesFrom;

  /// The source that the settings of the copy that is there are for: a swap to
  /// any other leaves them behind, and going back to it brings them back. It is
  /// where the copy's code is from, so another than [updatesFrom] once a source
  /// was moved and nothing came from the new one yet, and it is known as well
  /// where its own repository lists it no more. Null where nobody knows it, and
  /// for one that isn't installed.
  final HubSource? settingsOf;

  /// What is kept for other sources' copies than the one that is there.
  final List<HubKept> kept;

  /// Whether something is kept for the copy from [source], which gets it once it
  /// is there.
  bool keepsFor(HubSource source) =>
      kept.any((one) => one.token == source.token);

  /// The other repositories that list it, by their order.
  final List<HubCopy> alsoIn;

  /// What its state asks for first: Install, Retry, Verify, Network, Update; and
  /// after those Settings, Support and the link it offered.
  final List<HubAct> own;

  /// The rest, in the plan's order: what is kept for another source's copy, each
  /// other repository it can come from, Remove, and after a removal the settings
  /// it left.
  final List<HubAct> others;

  bool get isInstalled => enabled != null;

  /// Whether the switch can be used: this device can run it.
  bool get canSwitch => isInstalled && !row.isAway;

  /// Where a remote or the keys stop in it, in their order.
  List<String> get stops => [
    closeStop,
    for (final act in own) act.id,
    if (canSwitch) switchStop,
    for (final act in others) act.id,
  ];

  static const String closeStop = 'close';
  static const String switchStop = 'enabled';

  /// The stop that it starts on, and its main button when that is one of [own]:
  /// the first that can be pressed and takes nothing away. Null where there is
  /// none.
  String? get startStop {
    final passed = {
      closeStop,
      for (final act in [...own, ...others])
        if (act.nothing != null || act.isDanger) act.id,
    };
    return stops.where((stop) => !passed.contains(stop)).firstOrNull;
  }

  /// The stop that takes the focus of [gone], which [before] had and this
  /// hasn't. What the state asks for now comes first, so Install after a
  /// removal; else what stands in that place, else what stood before it, but
  /// never something that takes away: the next press would be on it.
  String stopAfter(String gone, HubDetail before) {
    final old = before.stops;
    for (final act in own) {
      if (act.nothing == null && !old.contains(act.id)) return act.id;
    }
    final dangers = {
      for (final act in others)
        if (act.isDanger) act.id,
    };
    final all = stops;
    var at = old.indexOf(gone);
    if (at >= all.length) at = all.length - 1;
    for (; at > 0; at--) {
      if (!dangers.contains(all[at])) return all[at];
    }
    return closeStop;
  }

  /// Whether something is under way, so that the rest has to wait.
  bool get isAtWork =>
      own.any((act) => act.isBusy) || others.any((act) => act.isBusy);

  @override
  bool operator ==(Object other) =>
      other is HubDetail &&
      other.row == row &&
      other.enabled == enabled &&
      identical(other.gone, gone) &&
      other.isSwitchOff == isSwitchOff &&
      other.offered == offered &&
      other.updatesFrom == updatesFrom &&
      other.settingsOf == settingsOf &&
      listEquals(other.kept, kept) &&
      listEquals(other.alsoIn, alsoIn) &&
      listEquals(other.own, own) &&
      listEquals(other.others, others);

  @override
  int get hashCode => Object.hash(
    row,
    enabled,
    identityHashCode(gone),
    isSwitchOff,
    offered,
    updatesFrom,
    settingsOf,
    Object.hashAll(kept),
    Object.hashAll(alsoIn),
    Object.hashAll(own),
    Object.hashAll(others),
  );

  @override
  String toString() =>
      'HubDetail(${item.token}, ${row.note}, ${[...own, ...others]})';
}

/// The detail of the extension that [row] is, `hubExtensionOf`'s, by the lists
/// of [shelf].
///
/// [before] is what it showed last. **While something is under way nothing goes
/// from it:** the button that was pressed turns into a spinner where it stands,
/// and the others wait. [gone] is what it was before it was removed in this visit
/// (`HubRows.goneOf`), and [keepsData] says that it left settings behind. [kept]
/// is what other sources' copies of an installed one left, and [settingsOf] holds
/// the source that its own settings are for, as the store has it
/// (`CatalogData.keptFrom`'s `home`), which decides that alone. While that isn't
/// read it is null, and taken to be as it is for nearly every one:
/// [HubDetail.updatesFrom], so that the reading changes nothing. The question
/// before a swap waits for it.
///
/// [isAsking] says that the extension is being asked whether it has anything to
/// set. Its Settings stands meanwhile, and once it has stood, it stays until the
/// detail closes.
HubDetail hubDetailOf(
  HubExtensionRow row, {
  required HubSystem system,
  required ShelfView? shelf,
  required HubFacts facts,
  ShelfInstalled? gone,
  bool keepsData = false,
  List<HubKept> kept = const [],
  ({HubSource? source})? settingsOf,
  bool isAsking = false,
  HubDetail? before,
}) {
  if (!system.installs) {
    final detail = _switchedDetailOf(row, system: system, facts: facts);
    return before == detail ? before! : detail;
  }
  final id = row.item.id;
  final installed = _installedOf(shelf, id);
  final copies = _copiesOf(shelf, id);
  final work = _workOf(row, installed, facts);
  final updatesFrom = installed != null && installed.fromOwn
      ? _of(copies, installed.repository)?.source
      : null;
  // The visit may end while the detail is open.
  final was = installed != null ? null : gone ?? before?.gone;
  // What was removed goes back to where it was from, if that is known and still
  // lists it. Its row may name any other that does.
  final home = installed != null
      ? updatesFrom
      : was == null
      ? row.source
      : was.fromOwn
      ? _of(copies, was.repository)?.source
      : null;

  final isKept = work != null && before != null;
  var (own, others) = isKept
      ? (before.own, before.others)
      : _actsOf(
          row,
          installed,
          copies,
          home: home,
          system: system,
          isSafeStart: facts.safeStart,
          settings: _settingsOf(
            installed,
            system: system,
            facts: facts,
            isAsking: isAsking,
            before: before,
          ),
          talks: _talksOf(installed, system: system, facts: facts),
          keepsData: keepsData,
          kept: kept,
        );
  if (work != null) {
    HubAct? acting;
    for (final act in [...own, ...others]) {
      if (acting == null && _does(act, work, home: home?.token)) acting = act;
    }
    if (acting == null) {
      acting = _actOf(work, copies, home: home?.token);
      if (acting != null) own = [acting, ...own];
    }
    own = [
      for (final act in own) act._at(work: true, isIt: identical(act, acting)),
    ];
    others = [
      for (final act in others)
        act._at(work: true, isIt: identical(act, acting)),
    ];
  }

  final detail = HubDetail(
    row: row,
    enabled: installed == null ? null : facts.switched[id] ?? installed.enabled,
    gone: was,
    isSwitchOff: work?.action == HubAction.remove,
    offered: installed?.offered,
    updatesFrom: updatesFrom,
    settingsOf: installed == null
        ? null
        : settingsOf == null
        ? updatesFrom
        : settingsOf.source,
    kept: installed == null ? const [] : List.unmodifiable(kept),
    alsoIn: List.unmodifiable([
      for (final copy in copies)
        if (copy.source.token != home?.token) copy,
    ]),
    own: List.unmodifiable(own),
    others: List.unmodifiable(others),
  );
  return before == detail ? before! : detail;
}

/// The detail of an extension that is there with its repository, and is on or off
/// (`HubSystem.installs`): Verify, Test and Settings, and nothing to remove. A
/// test that runs is no work that the rest waits for.
HubDetail _switchedDetailOf(
  HubExtensionRow row, {
  required HubSystem system,
  required HubFacts facts,
}) {
  final isOn = row.isOn;
  // It went, with its repository or from its list.
  if (isOn == null) return HubDetail(row: row);
  final id = row.item.id;
  final isLocked = row.note is HubPasswordMissing;
  return HubDetail(
    row: row,
    enabled: isOn,
    updatesFrom: row.source,
    own: List.unmodifiable([
      ...switch (row.control) {
        final HubWay way => [HubAct(HubActKind.verify, way: way)],
        HubBusy() => const [HubAct(HubActKind.verify, isBusy: true)],
        _ => const <HubAct>[],
      },
      // Without its password a test fails before it begins.
      if (isLocked) const HubAct(HubActKind.settings),
      if (system.tests && !row.isAway)
        facts.tests[id]?.test is HubTestRuns
            ? const HubAct(HubActKind.stopTest)
            : HubAct(
                HubActKind.test,
                isOff: facts.safeStart || facts.leftOut.containsKey(id),
              ),
      if (!isLocked && system.settings && facts.settings[id] == true)
        const HubAct(HubActKind.settings),
    ]),
  );
}

/// What is under way. [action] is null for the check of a site; [from] is the
/// repository an install is from, null for the extension's own.
typedef _Work = ({HubAction? action, String? from});

/// "Settings" of the extension that is [installed], or null for none.
///
/// The app's form asks the script itself, so it can be opened as long as nobody
/// knows that there is nothing to set. A window is there or it isn't, and there
/// is none after a safe start, which loads nothing.
HubAct? _settingsOf(
  ShelfInstalled? installed, {
  required HubSystem system,
  required HubFacts facts,
  required bool isAsking,
  required HubDetail? before,
}) {
  if (installed == null || !system.settings) return null;
  if (system.windows && facts.safeStart) return null;
  final id = installed.item.id;
  final isThere = facts.settings[id];
  final stood =
      before?.own.any((act) => act.kind == HubActKind.settings) ?? false;
  // One that is off by itself has no window to open: it isn't loaded, and nobody
  // knows then. Its place is there from the start, for it may be switched on
  // while its detail is open.
  final isOff = system.windows && !installed.enabled;
  if (!stood && !(isThere ?? (system.hasForm || isAsking || isOff))) {
    return null;
  }
  return HubAct(
    HubActKind.settings,
    isCancel: _isOpening(facts, id, ExtensionWindowKind.settings),
    nothing: isOff
        ? HubNothing.off
        : isThere == false
        ? HubNothing.none
        : null,
  );
}

/// What the extension that is [installed] has to say: Support, and the link it
/// offered.
List<HubAct> _talksOf(
  ShelfInstalled? installed, {
  required HubSystem system,
  required HubFacts facts,
}) {
  if (installed == null || !system.windows) return const [];
  final id = installed.item.id;
  final isAway = facts.isOff || facts.safeStart;
  final messages = isAway ? 0 : facts.messages[id] ?? 0;
  final isOpening = _isOpening(facts, id, ExtensionWindowKind.messages);
  return [
    if (messages > 0 || isOpening)
      HubAct(HubActKind.support, count: messages, isCancel: isOpening),
    if (facts.links[id] case final host?) HubAct(HubActKind.link, host: host),
  ];
}

bool _isOpening(HubFacts facts, ExtensionId id, ExtensionWindowKind kind) =>
    facts.windows[id] == ExtensionWindowOpening(kind);

/// What is under way for the extension of [row]. One that is done counts until
/// the shelf, which reads a moment longer, says so too: what could be done with
/// it changes then, and once.
_Work? _workOf(
  HubExtensionRow row,
  ShelfInstalled? installed,
  HubFacts facts,
) => switch (row.note) {
  HubWorking(:final action) => (
    action: action,
    from: facts.work[row.item.id]?.from,
  ),
  // What was set in its window is being applied.
  HubAtWindow(window: ExtensionWindowApplying()) => (
    action: HubAction.save,
    from: null,
  ),
  HubSaid(done: HubDone.removed) when installed != null => (
    action: HubAction.remove,
    from: null,
  ),
  HubSaid(done: HubDone.installed || HubDone.updated) when installed == null =>
    (action: HubAction.install, from: facts.work[row.item.id]?.from),
  _ when row.control is HubBusy => (action: null, from: null),
  _ => null,
};

ShelfInstalled? _installedOf(ShelfView? shelf, ExtensionId id) {
  for (final one in shelf?.installed ?? const <ShelfInstalled>[]) {
    if (one.item.id == id) return one;
  }
  return null;
}

/// The copies of [id] there are, by the repositories' order.
List<HubCopy> _copiesOf(ShelfView? shelf, ExtensionId id) => [
  for (final one in shelf?.repositories ?? const <ShelfRepository>[])
    if (one.enabled)
      for (final item in one.items ?? const <ShelfItem>[])
        if (item.id == id)
          HubCopy(
            source: HubSource(token: one.token, name: HubName.of(one)),
            version: item.version,
          ),
];

HubCopy? _of(List<HubCopy> copies, String? token) {
  for (final copy in copies) {
    if (copy.source.token == token) return copy;
  }
  return null;
}

/// What can be done with an extension at which nothing is under way: what its
/// state asks for first, then the rest.
(List<HubAct>, List<HubAct>) _actsOf(
  HubExtensionRow row,
  ShelfInstalled? installed,
  List<HubCopy> copies, {
  required HubSource? home,
  required HubSystem system,
  required bool isSafeStart,
  required HubAct? settings,
  required List<HubAct> talks,
  required bool keepsData,
  required List<HubKept> kept,
}) {
  final homeCopy = _of(copies, home?.token);
  final own = <HubAct>[
    if (!isSafeStart)
      ...switch (row.control) {
        final HubWay way => [
          HubAct(switch (way.way) {
            FaultWay.verify => HubActKind.verify,
            FaultWay.network => HubActKind.network,
            FaultWay.browser => HubActKind.browser,
            FaultWay.signIn => HubActKind.signIn,
            FaultWay.retry || FaultWay.none => HubActKind.again,
          }, way: way),
          // The site may let the app through by now, and the network or a newer
          // browser too.
          if (way.way != FaultWay.retry && way.again != null)
            HubAct(HubActKind.again, way: way),
        ],
        // Removed a moment ago, it can come back from where it was.
        _ when installed == null && homeCopy != null => [
          HubAct(HubActKind.install, from: homeCopy),
        ],
        _ => const <HubAct>[],
      },
    // What failed may have been that very update: Retry is it, then.
    if (!isSafeStart &&
        installed?.offered != null &&
        homeCopy != null &&
        !(row.control is HubWay &&
            (row.control as HubWay).again == HubAgain.install))
      HubAct(HubActKind.update, from: homeCopy),
    ?settings,
    ...talks,
  ];
  return (
    own,
    [
      if (!isSafeStart && installed != null)
        // To code that nobody can name no yes can be asked for.
        for (final one in kept)
          if (one.to != null) HubAct(HubActKind.useKept, kept: one),
      if (!isSafeStart && (installed == null || system.copies))
        for (final copy in copies)
          if (copy.source.token != home?.token)
            HubAct(HubActKind.installFrom, from: copy),
      if (installed != null)
        const HubAct(HubActKind.remove)
      else if (keepsData)
        const HubAct(HubActKind.forget),
    ],
  );
}

/// Whether [act] is what [work] came of. [home] is the extension's own
/// repository.
bool _does(HubAct act, _Work work, {required String? home}) {
  final from = work.from ?? home;
  return switch (work.action) {
    null => act.kind == HubActKind.verify,
    HubAction.remove =>
      act.kind == HubActKind.remove || _isAgain(act, HubAgain.remove),
    HubAction.load => _isAgain(act, HubAgain.load),
    HubAction.save => act.kind == HubActKind.settings,
    HubAction.install || HubAction.update => switch (act.kind) {
      HubActKind.install ||
      HubActKind.update ||
      HubActKind.installFrom => act.from?.source.token == from,
      _ => _isAgain(act, HubAgain.install) && (act.way!.from ?? home) == from,
    },
  };
}

bool _isAgain(HubAct act, HubAgain again) =>
    act.kind == HubActKind.again && act.way?.again == again;

/// The button that [work] would have come of, for a detail that is opened while
/// it is under way, or when nobody pressed one.
HubAct? _actOf(_Work work, List<HubCopy> copies, {required String? home}) {
  switch (work.action) {
    case null:
      return const HubAct(HubActKind.verify);
    case HubAction.remove:
      return const HubAct(HubActKind.remove);
    case HubAction.load:
      return const HubAct(HubActKind.again);
    case HubAction.save:
      return const HubAct(HubActKind.settings);
    case final HubAction action:
      final copy = _of(copies, work.from ?? home);
      if (copy == null) return const HubAct(HubActKind.again);
      return HubAct(
        copy.source.token != home
            ? HubActKind.installFrom
            : action == HubAction.update
            ? HubActKind.update
            : HubActKind.install,
        from: copy,
      );
  }
}
