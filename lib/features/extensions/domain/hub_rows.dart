import 'package:flutter/foundation.dart' show immutable, listEquals, setEquals;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogErrorKind,
        CatalogFault,
        CatalogFaultCode,
        ShelfFailure,
        ShelfInstalled,
        ShelfItem,
        ShelfMark,
        ShelfRepository,
        ShelfView;
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_filter.dart';
import 'package:skystream/features/extensions/domain/hub_order.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart'
    show hubHasUpdate;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';

/// What stands on a row's third line; without one it is the description.
@immutable
sealed class HubNote {
  const HubNote();
}

/// "Installing…", "Updating to v12…", "Removing…", or it is loaded again.
final class HubWorking extends HubNote {
  const HubWorking(this.action, {this.version});

  final HubAction action;

  /// The version an update brings, where it is known.
  final String? version;

  @override
  bool operator ==(Object other) =>
      other is HubWorking && other.action == action && other.version == version;

  @override
  int get hashCode => Object.hash(HubWorking, action, version);

  @override
  String toString() => 'HubWorking(${action.name})';
}

/// The check of a site stands in between: [host] wants a person, or whatever
/// [state] it is in.
final class HubAtSite extends HubNote {
  const HubAtSite({
    required this.host,
    required this.state,
    this.elsewhere,
    this.canUpdate = false,
  });

  final String host;
  final HostCheckState state;

  /// The host the browser was sent to ([HostCheckState.sentElsewhere]).
  final String? elsewhere;

  /// Whether the device's browser can be updated ([HostCheckState.outdated]).
  final bool canUpdate;

  @override
  bool operator ==(Object other) =>
      other is HubAtSite &&
      other.host == host &&
      other.state == state &&
      other.elsewhere == elsewhere &&
      other.canUpdate == canUpdate;

  @override
  int get hashCode => Object.hash(host, state, elsewhere, canUpdate);

  @override
  String toString() => 'HubAtSite(${state.name})';
}

/// What failed.
enum HubTask { install, update, remove, files }

/// "Couldn't install", "Update to v12 failed", "Its files are missing", and
/// why.
final class HubFailed extends HubNote {
  const HubFailed(this.task, {required this.fault, this.version});

  final HubTask task;
  final CatalogFault fault;

  /// The version an update would have brought, where it is known.
  final String? version;

  @override
  bool operator ==(Object other) =>
      other is HubFailed &&
      other.task == task &&
      other.fault == fault &&
      other.version == version;

  @override
  int get hashCode => Object.hash(task, fault, version);

  @override
  String toString() => 'HubFailed(${task.name}, ${fault.code?.name})';
}

/// It doesn't load. [words] are its own, where it gave some: both are for
/// `faultTextOf`.
final class HubNotLoading extends HubNote {
  const HubNotLoading({required this.fault, this.words});

  final CatalogFault fault;
  final String? words;

  @override
  bool operator ==(Object other) =>
      other is HubNotLoading && other.fault == fault && other.words == words;

  @override
  int get hashCode => Object.hash(fault, words);

  @override
  String toString() => 'HubNotLoading(${fault.code?.name})';
}

/// "Installed", "Updated to v12", "Removed": said for the rest of the visit.
final class HubSaid extends HubNote {
  const HubSaid(this.done, {this.version});

  final HubDone done;

  /// The version it was updated to, where it is known.
  final String? version;

  @override
  bool operator ==(Object other) =>
      other is HubSaid && other.done == done && other.version == version;

  @override
  int get hashCode => Object.hash(done, version);

  @override
  String toString() => 'HubSaid(${done.name})';
}

/// "Off".
final class HubOff extends HubNote {
  const HubOff();

  @override
  String toString() => 'HubOff()';
}

/// "Version 12 is available" (6C-R19); while the whole system is off, that it
/// installs once that is on (plan 6D, R13).
final class HubNewer extends HubNote {
  const HubNewer(this.version, {this.isPaused = false});

  final String version;
  final bool isPaused;

  @override
  bool operator ==(Object other) =>
      other is HubNewer &&
      other.version == version &&
      other.isPaused == isPaused;

  @override
  int get hashCode => Object.hash(HubNewer, version, isPaused);

  @override
  String toString() => 'HubNewer(${isPaused ? 'paused' : ''})';
}

/// How it stands with the extension's own window, or what came of the last one
/// (plan 6D, R9), where there is something to say of it.
final class HubAtWindow extends HubNote {
  const HubAtWindow(this.window);

  /// [window], when a row has anything to say of it; else null. One that is open
  /// stands over the row, and of one that closed with nothing done there is
  /// nothing to tell. Nor is there of an extension that went while its window
  /// opened: its own state says why.
  static HubAtWindow? of(ExtensionWindow? window) => switch (window) {
    null || ExtensionWindowNone() || ExtensionWindowOpen() => null,
    ExtensionWindowFailed(
      problem: ExtensionWindowProblem.notOpened ||
          ExtensionWindowProblem.notApplied,
      fault: null,
    ) =>
      null,
    ExtensionWindowOpening() ||
    ExtensionWindowApplying() ||
    ExtensionWindowApplied() ||
    ExtensionWindowFailed() => HubAtWindow(window),
  };

  final ExtensionWindow window;

  @override
  bool operator ==(Object other) =>
      other is HubAtWindow && other.window == window;

  @override
  int get hashCode => Object.hash(HubAtWindow, window);

  @override
  String toString() => 'HubAtWindow($window)';
}

/// "Updates now come from Orbit": a pass changed its source by itself, or found
/// it, and the person hasn't been told yet. Whatever else there is to say of it
/// comes first (6C-13c).
final class HubNewSource extends HubNote {
  const HubNewSource(this.source);

  final HubSource source;

  @override
  bool operator ==(Object other) =>
      other is HubNewSource && other.source == source;

  @override
  int get hashCode => Object.hash(HubNewSource, source);

  @override
  String toString() => 'HubNewSource($source)';
}

/// A person's test of it runs (6G-R2).
final class HubTesting extends HubNote {
  const HubTesting();

  @override
  String toString() => 'HubTesting()';
}

/// "8 sources · up to 1080p", or that there were none: what a person's test of
/// it gave, for the visit (6G-R2). One that failed is a [HubTestFault].
final class HubTested extends HubNote {
  const HubTested(this.count, {this.height});

  final int count;

  /// How many pixels high the best is, where it is known.
  final int? height;

  @override
  bool operator ==(Object other) =>
      other is HubTested && other.count == count && other.height == height;

  @override
  int get hashCode => Object.hash(HubTested, count, height);

  @override
  String toString() => 'HubTested($count)';
}

/// A person's test of it failed, for [fault]; [words] are its own, where it gave
/// some.
final class HubTestFault extends HubNote {
  const HubTestFault({required this.fault, this.words});

  final CatalogFault fault;
  final String? words;

  @override
  bool operator ==(Object other) =>
      other is HubTestFault && other.fault == fault && other.words == words;

  @override
  int get hashCode => Object.hash(HubTestFault, fault, words);

  @override
  String toString() => 'HubTestFault(${fault.code?.name})';
}

/// Its saved password can't be read any more: it doesn't run until the person
/// types it again (6G-R1). One that isn't [isLost] can't be read just now, and
/// is there again once the device's protected storage answers.
final class HubPasswordMissing extends HubNote {
  const HubPasswordMissing({this.isLost = true});

  final bool isLost;

  @override
  bool operator ==(Object other) =>
      other is HubPasswordMissing && other.isLost == isLost;

  @override
  int get hashCode => Object.hash(HubPasswordMissing, isLost);

  @override
  String toString() => 'HubPasswordMissing(${isLost ? 'lost' : 'shut'})';
}

/// "Can't run beside Orbit Films": it is on, and the one called [beside] runs in
/// its place (6G-R4).
final class HubLeftOut extends HubNote {
  const HubLeftOut(this.beside);

  final String beside;

  @override
  bool operator ==(Object other) =>
      other is HubLeftOut && other.beside == beside;

  @override
  int get hashCode => Object.hash(HubLeftOut, beside);

  @override
  String toString() => 'HubLeftOut()';
}

/// Its repository stopped listing it while its row stood here.
final class HubNoLongerListed extends HubNote {
  const HubNoLongerListed();

  @override
  String toString() => 'HubNoLongerListed()';
}

/// What a row has at its end.
@immutable
sealed class HubControl {
  const HubControl();
}

final class HubNoControl extends HubControl {
  const HubNoControl();

  @override
  String toString() => 'HubNoControl()';
}

/// The gear: the extension's own settings. It stands where nothing else does.
final class HubSettings extends HubControl {
  const HubSettings();

  @override
  String toString() => 'HubSettings()';
}

/// "Cancel": gives up the opening of the extension's own window.
final class HubCancel extends HubControl {
  const HubCancel();

  @override
  String toString() => 'HubCancel()';
}

/// A spinner.
final class HubBusy extends HubControl {
  const HubBusy();

  @override
  String toString() => 'HubBusy()';
}

/// "Update": what its repository has is newer than what is installed.
final class HubUpdate extends HubControl {
  const HubUpdate(this.version, {required this.from});

  /// The version there is.
  final String version;

  /// The token of the extension's own repository.
  final String from;

  @override
  bool operator ==(Object other) =>
      other is HubUpdate && other.version == version && other.from == from;

  @override
  int get hashCode => Object.hash(HubUpdate, version, from);

  @override
  String toString() => 'HubUpdate($version, $from)';
}

/// "Install", or "Install this copy" in place of the one that is there.
final class HubInstall extends HubControl {
  const HubInstall({required this.from, this.copy = false});

  /// The token of the repository it comes from.
  final String from;

  /// Whether it is installed from elsewhere, or was until it was removed in this
  /// visit: what that copy stored may still be there, for the new one to read.
  final bool copy;

  @override
  bool operator ==(Object other) =>
      other is HubInstall && other.from == from && other.copy == copy;

  @override
  int get hashCode => Object.hash(from, copy);

  @override
  String toString() => 'HubInstall($from${copy ? ', copy' : ''})';
}

/// What "the same again" is.
enum HubAgain {
  /// Fetch and install it, from [HubWay.from].
  install,

  /// Load it.
  load,

  remove,

  /// Check this repository alone.
  check,
}

/// The switch of an extension that is installed, or that is there with its
/// repository (`HubSystem.installs`). It stands beside the row's control, whatever
/// that is, and works while the whole system is off, and after a safe start, too.
final class HubSwitch {
  const HubSwitch({required this.isOn, this.isHere = true});

  final bool isOn;

  /// Whether this device can run it. Without that it can't be switched on.
  final bool isHere;

  @override
  bool operator ==(Object other) =>
      other is HubSwitch && other.isOn == isOn && other.isHere == isHere;

  @override
  int get hashCode => Object.hash(HubSwitch, isOn, isHere);

  @override
  String toString() =>
      'HubSwitch(${isOn ? 'on' : 'off'}${isHere ? '' : ', not here'})';
}

/// The way on from a failure or a site's check: Retry, Verify, Network, a newer
/// browser or the Wi-Fi's sign-in, never [FaultWay.none].
final class HubWay extends HubControl {
  const HubWay(this.way, {this.again, this.from, this.host});

  final FaultWay way;

  /// The same again: what Retry does. **The other ways have it too.** A row has
  /// room for one control and shows Network, a detail offers Network and Retry;
  /// and once a site's check is passed, this is what it stood in the way of.
  /// Null there when nothing failed for it.
  final HubAgain? again;

  /// The token of the repository to install from.
  final String? from;

  /// The site to verify: its check's own, or, when this launch has none of it,
  /// the host that asked for one.
  final String? host;

  @override
  bool operator ==(Object other) =>
      other is HubWay &&
      other.way == way &&
      other.again == again &&
      other.from == from &&
      other.host == host;

  @override
  int get hashCode => Object.hash(way, again, from, host);

  @override
  String toString() => 'HubWay(${way.name}, ${again?.name})';
}

/// One row of a hub.
@immutable
sealed class HubRow {
  const HubRow({required this.key, required this.control});

  /// What names it among all rows of the page, and its stops: a token, or two
  /// (6C-R17). It stays the same wherever the row stands.
  final String key;

  final HubControl control;
}

/// The repository an extension's row names.
@immutable
final class HubSource {
  const HubSource({required this.token, required this.name});

  final String token;
  final HubName name;

  @override
  bool operator ==(Object other) =>
      other is HubSource && other.token == token && other.name == name;

  @override
  int get hashCode => token.hashCode;

  @override
  String toString() => 'HubSource($token)';
}

/// One extension.
final class HubExtensionRow extends HubRow {
  const HubExtensionRow({
    required super.key,
    required super.control,
    required this.item,
    this.installed,
    this.source,
    this.elsewhere,
    this.isUnlisted = false,
    this.brings,
    this.isOn,
    this.isUnchecked = false,
    this.note,
    this.toggle,
  });

  final ShelfItem item;

  /// The version installed; null for one that isn't, or not from here.
  final String? installed;

  /// Null while it isn't known, and for one that [isUnlisted].
  final HubSource? source;

  /// On a repository's own page: where the copy that is installed is from, when
  /// that is another repository.
  final HubSource? elsewhere;

  /// "Not in any repository": every list was read, and none has it (6C-R10).
  final bool isUnlisted;

  /// What it brings, where that is known (`HubFacts.contents`).
  final ExtensionContents? brings;

  /// Whether it is on, where nothing is installed one by one
  /// (`HubSystem.installs`). Null for any other system's, whose [toggle] says it,
  /// and for one that is gone.
  final bool? isOn;

  /// Whether the last check of its [source] failed, so that nobody knows of a
  /// newer version.
  final bool isUnchecked;

  final HubNote? note;

  /// Its switch, after the [control]. Null for one that isn't installed, or that
  /// goes.
  final HubSwitch? toggle;

  /// The version its first line says.
  String? get version => installed ?? item.version;

  /// Whether it is installed now, or on, whatever repository it is from.
  bool get isThere => isOn ?? (installed != null || elsewhere != null);

  /// Whether this device can't run it.
  bool get isAway => item.marks.contains(ShelfMark.notHere);

  /// Whether it steps back (`NfExtensionRow.dimmed`).
  bool get isFaded => switch (note) {
    HubOff() || HubSaid(done: HubDone.removed) => true,
    _ => isAway,
  };

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is HubExtensionRow &&
          other.key == key &&
          other.installed == installed &&
          other.isUnlisted == isUnlisted &&
          other.brings == brings &&
          other.isOn == isOn &&
          other.isUnchecked == isUnchecked &&
          other.note == note &&
          other.control == control &&
          other.toggle == toggle &&
          other.source == source &&
          other.elsewhere == elsewhere &&
          _sameItem(other.item, item);

  @override
  int get hashCode =>
      Object.hash(key, installed, isUnlisted, note, control, toggle);

  @override
  String toString() => 'HubExtensionRow($key, $note, $control, $toggle)';
}

/// Whether [a] and [b] say the same: the shelf may make one anew.
bool _sameItem(ShelfItem a, ShelfItem b) =>
    identical(a, b) ||
    a.id == b.id &&
        a.version == b.version &&
        a.isNew == b.isNew &&
        a.status == b.status &&
        a.bytes == b.bytes &&
        a.name == b.name &&
        a.icon == b.icon &&
        a.description == b.description &&
        setEquals(a.marks, b.marks) &&
        listEquals(a.formats, b.formats) &&
        listEquals(a.types, b.types) &&
        listEquals(a.languages, b.languages) &&
        listEquals(a.authors, b.authors);

/// What is known of a repository's list. Never read, empty and failed are three
/// things (6C-R10).
enum HubListState {
  /// "Not checked yet".
  unread,

  /// "Lists nothing".
  empty,

  listed,

  /// "Couldn't load". What it listed before stands, if it was ever read.
  failed,

  /// "Removed", for the rest of the visit.
  removed,
}

/// One repository, or one collection.
final class HubRepositoryRow extends HubRow {
  const HubRepositoryRow({
    required super.key,
    required super.control,
    required this.name,
    required this.state,
    this.isCollection = false,
    this.description,
    this.from,
    this.addedBy,
    this.lists,
    this.installed = 0,
    this.fresh = 0,
    this.checkedAt,
    this.changed,
    this.fault,
    this.site,
    this.left = 0,
  });

  final HubName name;
  final HubListState state;
  final bool isCollection;
  final String? description;

  /// The collection that lists it.
  final String? from;

  /// The name of the extension that added it; null for one that a person added,
  /// and where nobody knows (6D-R14).
  final String? addedBy;

  /// How many extensions it lists, or a collection repositories; null as long
  /// as its list was never read.
  final int? lists;

  /// How many of them are installed from it, or on. A copy from elsewhere isn't.
  final int installed;

  /// How many of them the person hasn't seen: "2 new".
  final int fresh;

  /// When it was last checked, whatever came of it.
  final DateTime? checkedAt;

  /// What its checks changed in this visit (`HubFacts.changed`); null for
  /// nothing.
  final HubChange? changed;

  /// Why its last check failed.
  final CatalogFault? fault;

  /// The site's check, when that is what it failed for.
  final HubAtSite? site;

  /// How many of the extensions that went with it left settings behind, and
  /// aren't installed again: its row offers to delete them. None as long as it is
  /// there.
  final int left;

  /// Whether it steps back (`NfExtensionRow.dimmed`).
  bool get isFaded => state == HubListState.removed;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is HubRepositoryRow &&
          other.key == key &&
          other.control == control &&
          other.name == name &&
          other.state == state &&
          other.isCollection == isCollection &&
          other.description == description &&
          other.from == from &&
          other.addedBy == addedBy &&
          other.lists == lists &&
          other.installed == installed &&
          other.left == left &&
          other.fresh == fresh &&
          other.checkedAt == checkedAt &&
          other.changed == changed &&
          other.fault == fault &&
          other.site == site;

  @override
  int get hashCode =>
      Object.hash(key, control, state, lists, installed, fresh, checkedAt);

  @override
  String toString() =>
      'HubRepositoryRow($key, ${state.name}, $lists listed, '
      '$installed installed, $fresh new, $control)';
}

/// One section of a hub, or the rows of a page that it opens.
@immutable
final class HubSection {
  const HubSection({
    required this.kind,
    required this.rows,
    required this.count,
  });

  final HubSectionKind kind;
  final List<HubRow> rows;

  /// How many of its rows are there: without a repository that was just removed,
  /// whose row still stands, and of what is installed how many are so now.
  final int count;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is HubSection &&
          other.kind == kind &&
          other.count == count &&
          listEquals(other.rows, rows);

  @override
  int get hashCode => Object.hash(kind, count, rows.length);

  @override
  String toString() => 'HubSection(${kind.name} · $count, ${rows.length} rows)';
}

/// What a hub shows below its status line, as [hubRowsOf] makes it, or a page
/// that it opens ([HubRepositoryPage.rows]).
@immutable
final class HubRows {
  const HubRows({
    this.sections = const [],
    this.installed = 0,
    this.waiting = 0,
    this.updates = 0,
    this.isReading = false,
    this.isFirstRun = false,
    this.foundNothing = false,
  }) : _visit = null,
       _order = HubOrder.none,
       _lists = const {};

  const HubRows._({
    required this.sections,
    this.installed = 0,
    this.waiting = 0,
    this.updates = 0,
    required this.isReading,
    this.isFirstRun = false,
    required this.foundNothing,
    required this._visit,
    this._order = HubOrder.none,
    required this._lists,
  });

  /// Those that have rows, in the page's order.
  final List<HubSection> sections;

  /// How many extensions are installed, or on, how many of them wait for the
  /// person, and how many have a newer version in a list: what the hub's first
  /// row says of them all.
  final int installed;
  final int waiting;
  final int updates;

  /// Whether the lists are being read for the first time: still rows stand
  /// where they will.
  final bool isReading;

  /// Whether there is no repository and nothing installed: the page is an
  /// invitation to add one.
  final bool isFirstRun;

  /// Whether a search found nothing, in every list there is.
  final bool foundNothing;

  /// What the next call goes on from: no part of what is shown.
  final HubVisit? _visit;
  final HubOrder _order;
  final Map<String, _Index> _lists;

  /// What [id] was before it was removed in this visit; null when it wasn't.
  ShelfInstalled? goneOf(ExtensionId id) => _visit?.goneOf(id);

  /// How many repositories and collections stand here, with those that were
  /// removed in this visit.
  int get repositories => _repositories.length;

  /// How many of them the headings over them count: no collection, and none that
  /// was removed.
  int get countedRepositories =>
      _repositories.where((row) => !row.isCollection && !row.isFaded).length;

  Iterable<HubRepositoryRow> get _repositories => [
    for (final section in sections)
      if (section.kind != HubSectionKind.installed &&
          section.kind != HubSectionKind.listed)
        ...section.rows.whereType<HubRepositoryRow>(),
  ];

  /// The token of the first repository that has a page; null for none.
  String? get firstRepository => _repositories
      .where((row) => !row.isCollection && !row.isFaded)
      .firstOrNull
      ?.key;

  /// Whether the repository with the token [token] has a page.
  bool hasRepository(String token) => _repositories.any(
    (row) => row.key == token && !row.isCollection && !row.isFaded,
  );

  /// These, with the repositories alone whose names have [typed] in them, which
  /// is in small letters.
  HubRows repositoriesNamed(String typed) {
    final found = [
      for (final section in sections)
        if (section.rows.where((row) => _isNamed(row, typed)).toList()
            case final rows when rows.isNotEmpty)
          HubSection(kind: section.kind, rows: rows, count: rows.length),
    ];
    return HubRows(
      sections: found,
      installed: installed,
      waiting: waiting,
      isReading: isReading,
      foundNothing: found.isEmpty && !isReading,
    );
  }

  static bool _isNamed(HubRow row, String typed) =>
      row is HubRepositoryRow &&
      [
        row.name.shown,
        row.name.place,
      ].any((name) => name != null && name.toLowerCase().contains(typed));

  /// The section of [kind]; null when it isn't shown.
  HubSection? section(HubSectionKind kind) {
    for (final one in sections) {
      if (one.kind == kind) return one;
    }
    return null;
  }

  /// By what is shown.
  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is HubRows &&
          other.installed == installed &&
          other.waiting == waiting &&
          other.updates == updates &&
          other.isReading == isReading &&
          other.isFirstRun == isFirstRun &&
          other.foundNothing == foundNothing &&
          listEquals(other.sections, sections);

  @override
  int get hashCode => Object.hash(
    installed,
    waiting,
    updates,
    isReading,
    isFirstRun,
    foundNothing,
    sections.length,
  );

  @override
  String toString() =>
      'HubRows($sections, $installed installed'
      '${waiting > 0 ? ', $waiting waiting' : ''}'
      '${updates > 0 ? ', $updates updates' : ''}'
      '${isReading ? ', reading' : ''}${isFirstRun ? ', first run' : ''})';
}

/// A repository's extensions by id, for as long as its list is that one.
typedef _Index = ({List<ShelfItem> of, Map<ExtensionId, ShelfItem> byId});

/// What the hub of [system] shows of [shelf], with what else is known, [facts]:
/// its repositories, and how much is installed of them all.
///
/// [last] is what this gave last. **With it the page goes on:** the repositories
/// stand as they stood ([HubOrder]), until the hub is opened again ([isOpened]),
/// and every row, section and list that says the same is the very same object.
/// Without it, with [visitEnds], or with another query, a new visit begins to
/// what a search found (6C-R8), and a repository that was removed goes; the rows
/// that say the same are still [last]'s.
///
/// [found] is what a search found (`HubSearcher`), null for the hub itself.
///
/// [shelf] is null until its first step.
HubRows hubRowsOf({
  required HubSystem system,
  required ShelfView? shelf,
  required HubFacts facts,
  HubRows? last,
  bool visitEnds = false,
  bool isOpened = false,
  HubFound? found,
}) {
  if (shelf == null) return last ?? const HubRows(isReading: true);
  final sites = HubSites(facts.checks);
  final visit = HubVisit.step(
    shelf: shelf,
    facts: facts,
    sites: sites,
    last: visitEnds ? null : last?._visit,
    found: found ?? _nothing,
    installs: system.installs,
  );
  final order = (isOpened ? HubOrder.none : last?._order ?? HubOrder.none).step(
    shelf,
    dropsGone: visitEnds,
    left: facts.left,
  );
  final maker = _Maker(system, shelf, facts, sites, visit, last?._lists);
  HubSection repositories(HubSectionKind kind, List<String> tokens) =>
      maker.section(
        kind,
        tokens,
        maker.repository,
        old: last?.section(kind),
        count: maker.thereOf(tokens),
      );

  final sections = [
    if (system.hasRows)
      for (final section
          in found == null
              ? [
                  repositories(HubSectionKind.inUse, order.inUse),
                  repositories(HubSectionKind.repositories, order.more),
                  repositories(HubSectionKind.collections, order.collections),
                ]
              : [
                  maker.section(
                    HubSectionKind.installed,
                    visit.installed,
                    maker.installed,
                    old: last?.section(HubSectionKind.installed),
                  ),
                  repositories(HubSectionKind.repositories, visit.repositories),
                  maker.section(
                    HubSectionKind.listed,
                    visit.listed,
                    maker.listed,
                    old: last?.section(HubSectionKind.listed),
                  ),
                ])
        if (section.rows.isNotEmpty) section,
  ];
  final isRead = shelf.repositories != null;
  return HubRows._(
    sections: last != null && listEquals(last.sections, sections)
        ? last.sections
        : List.unmodifiable(sections),
    installed: maker.countIn,
    waiting: shelf.installed
        .where((one) => facts.waitsForPerson(one, sites))
        .length,
    updates: shelf.installed.where(hubHasUpdate).length,
    isReading: !isRead,
    isFirstRun:
        isRead && found == null && sections.isEmpty && shelf.installed.isEmpty,
    foundNothing: isRead && found != null && sections.isEmpty,
    visit: visit,
    order: order,
    lists: maker.lists,
  );
}

/// The row of one extension whether it stands on the page or not: what its detail
/// shows (6C-7). It says what the page's rows say, by the same rules and in the
/// same visit, [rows]'.
///
/// [last] is what it said before. What is installed, or was until a moment ago,
/// is that copy's row, wherever it was opened; else it is the one [place] lists.
/// With neither, it is gone.
HubExtensionRow hubExtensionOf(
  HubExtensionRow last, {
  required HubListing? place,
  required HubSystem system,
  required ShelfView? shelf,
  required HubFacts facts,
  required HubRows rows,
}) {
  final visit = rows._visit;
  if (shelf == null || visit == null) return last;
  final maker = _Maker(
    system,
    shelf,
    facts,
    HubSites(facts.checks),
    visit,
    rows._lists,
  );
  final stood = _Last(
    HubSection(kind: HubSectionKind.installed, rows: [last], count: 1),
  );
  final row =
      maker.installed(last.item.id, 0, stood) ??
      (place == null ? null : maker.placed(place, 0, stood)) ??
      HubExtensionRow(
        key: last.key,
        item: last.item,
        source: last.source,
        note: const HubSaid(HubDone.removed),
        control: const HubNoControl(),
      );
  return row == last ? last : row as HubExtensionRow;
}

/// The page of one repository, as [hubRepositoryOf] makes it (plan 6C-8), or of
/// all that is installed, as [hubInstalledOf] does.
@immutable
final class HubRepositoryPage {
  const HubRepositoryPage._({
    required this.token,
    this.row,
    required this.rows,
    this.query = '',
    this.filter = HubFilter.none,
    this.facets = const HubFacets(),
    this.listed = 0,
    this.there = 0,
    this.toInstall = const [],
    this.installing = 0,
    this.elsewhere = 0,
    this.isKnown = true,
    this.isComing = false,
    this.isGone = false,
    this._whole,
    this._places,
    this._narrowed,
    this._items,
  });

  /// The [token] of the page of all that is installed.
  static const String installed = 'installed';

  /// The repository's token, or [installed].
  final String token;

  /// The repository itself: its name, how its list stands, and what is wrong with
  /// it. Null while the shelf is still being read, once it [isGone], and for all
  /// that is installed.
  final HubRepositoryRow? row;

  /// Its extensions in one section, by name: what waits for the person comes
  /// first in all that is installed. With a [query] or a [filter], those that
  /// match.
  final HubRows rows;

  /// What [rows] were searched for; empty for everything.
  final String query;

  /// What [rows] are narrowed to, and what they can be narrowed to.
  final HubFilter filter;
  final HubFacets facets;

  /// How many extensions stand on the page, whatever a search and the filter
  /// leave of them.
  final int listed;

  /// How many of them are installed now, or on, whatever repository their copy is
  /// from.
  final int there;

  /// What "Install all" takes, in the page's order: what the repository lists and
  /// is installed from nowhere, whatever a search leaves of it. Of a system
  /// without installs it is what "Turn all on" switches: what is off and can run
  /// here.
  final List<ExtensionId> toInstall;

  /// How many that aren't installed are being installed now.
  final int installing;

  /// How many are another repository's copy: "Install all" leaves them alone.
  final int elsewhere;

  /// Whether the shelf knows by now what stands on the page.
  final bool isKnown;

  /// Whether its list is only being read by the shelf, and is there a moment
  /// later (`ShelfRepository.isComing`).
  final bool isComing;

  /// Whether no repository has this token, or nothing is installed. It is said
  /// only once the shelf knows it.
  final bool isGone;

  /// What the next call goes on from: no part of what is shown. [_whole] is the
  /// section without a search and a filter, and [_narrowed] what the filter took
  /// since it was chosen.
  final HubSection? _whole;
  final _PagePlaces? _places;
  final _Narrowed? _narrowed;

  /// What [facets] are of, and the filter goes by.
  final _Items? _items;

  /// Whether [filter] leaves anything of the page.
  bool leavesAny(HubFilter filter) =>
      filter.isNone ||
      (_whole?.rows.any(
            (row) =>
                row is HubExtensionRow &&
                filter.takes(
                  _items?.of(row.item) ?? row.item,
                  isIn: row.isThere,
                ),
          ) ??
          false);

  /// By what is shown.
  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is HubRepositoryPage &&
          other.token == token &&
          other.row == row &&
          other.rows == rows &&
          other.query == query &&
          other.filter == filter &&
          other.facets == facets &&
          other.listed == listed &&
          other.there == there &&
          other.installing == installing &&
          other.elsewhere == elsewhere &&
          other.isKnown == isKnown &&
          other.isComing == isComing &&
          other.isGone == isGone &&
          listEquals(other.toInstall, toInstall);

  @override
  int get hashCode =>
      Object.hash(token, row, filter, listed, there, toInstall.length, isGone);

  @override
  String toString() =>
      'HubRepositoryPage($token, $listed listed, ${toInstall.length} to install'
      '${isGone ? ', gone' : ''})';
}

/// Which rows stand where on a repository's page, for as long as it is open.
typedef _PagePlaces = ({
  List<HubListing> all,

  /// What the person hadn't seen as they came, or since. The marks stay until
  /// the page is left, though the store has them as seen at once.
  Set<ExtensionId> marks,

  /// The list these were made of.
  List<ShelfItem>? of,
});

/// What a page's filter has taken since it was chosen: a row that is removed
/// under "Installed" stays and says so.
typedef _Narrowed = ({HubFilter filter, Set<ExtensionId> ids});

/// What the page of the repository with the token [token] shows of [shelf], with
/// what else is known, [facts].
///
/// [last] is what this gave last, of the same page. **With it the visit goes on**
/// (6C-R8), for as long as the page is open: no row that stands moves, what is
/// installed or removed says so where it stands, one that the repository doesn't
/// list any more stays and says that, and what it lists anew goes to the end.
///
/// [found] is what a search on the page found and what it looked for, null for
/// everything, and [filter] what the person narrowed the rows to.
HubRepositoryPage hubRepositoryOf(
  String token, {
  required HubSystem system,
  required ShelfView? shelf,
  required HubFacts facts,
  HubRepositoryPage? last,
  ({String query, Set<ExtensionId> ids})? found,
  HubFilter filter = HubFilter.none,
}) {
  final before = last?.token == token ? last : null;
  final all = shelf?.repositories;
  ShelfRepository? repository;
  for (final one in all ?? const <ShelfRepository>[]) {
    if (one.token == token) repository = one;
  }
  if (shelf == null || repository == null) {
    if (all == null && before != null) return before;
    return HubRepositoryPage._(
      token: token,
      // Its last words, while the page closes.
      row: before?.row,
      rows: before?.rows ?? HubRows(isReading: all == null),
      query: before?.query ?? '',
      filter: before?.filter ?? HubFilter.none,
      facets: before?.facets ?? const HubFacets(),
      listed: before?.listed ?? 0,
      there: before?.there ?? 0,
      isKnown: all != null,
      isGone: all != null,
      whole: before?._whole,
      places: before?._places,
    );
  }
  final sites = HubSites(facts.checks);
  final visit = HubVisit.step(
    shelf: shelf,
    facts: facts,
    sites: sites,
    last: before?.rows._visit,
    found: _nothing,
    installs: system.installs,
  );
  final maker = _Maker(system, shelf, facts, sites, visit, before?.rows._lists);
  final places = _placesOf(repository, last: before?._places);

  // Where a copy is from is known only of one that is from its own: any
  // repository may list the name of one that v2 recorded no address for.
  bool isElsewhere(ExtensionId id) => switch (visit.now[id]) {
    final copy? => copy.fromOwn && copy.repository != token,
    null => false,
  };

  HubRow? make(HubListing place, int index, _Last last) {
    final row = maker.listed(place, index, last);
    if (row is! HubExtensionRow) return row;
    final copy = visit.now[place.id];
    final item = row.item.withNew(
      (copy == null || !system.installs) && places.marks.contains(place.id),
    );
    final elsewhere = isElsewhere(place.id)
        ? maker._sourceOf(copy!.repository)
        : null;
    if (identical(item, row.item) && elsewhere == null) return row;
    return HubExtensionRow(
      key: row.key,
      control: row.control,
      item: item,
      installed: row.installed,
      source: row.source,
      elsewhere: elsewhere,
      isUnlisted: row.isUnlisted,
      brings: row.brings,
      isOn: row.isOn,
      toggle: row.toggle,
      note: row.note,
    );
  }

  final items = repository.items;
  final listed = {for (final item in items ?? const <ShelfItem>[]) item.id};
  final whole = maker.section(
    HubSectionKind.listed,
    places.all,
    make,
    old: before?._whole,
  );

  final takes = <ExtensionId>[];
  var installing = 0, elsewhere = 0;
  for (final row in whole.rows) {
    if (row is! HubExtensionRow) continue;
    final id = row.item.id;
    if (!system.installs) {
      if (row.isOn == false && !row.isAway) takes.add(id);
    } else if (visit.now.containsKey(id)) {
      if (isElsewhere(id)) elsewhere++;
    } else if (row.control is HubBusy) {
      installing++;
    } else if (row.note case HubSaid(done: HubDone.installed)) {
      // The shelf hasn't read it yet.
    } else if (listed.contains(id)) {
      // Also what failed, and what was removed a moment ago.
      takes.add(id);
    }
  }

  final row = maker.repository(token, 0, _Last(null)) as HubRepositoryRow?;
  return _pageOf(
    token,
    maker: maker,
    whole: whole,
    // Still rows stand where the first list will.
    isReading:
        !repository.isRead &&
        (repository.isComing ||
            repository.fault == null && facts.pass.run != null),
    isComing: repository.isComing,
    facetsOf: items,
    items: items ?? const [],
    row: before != null && before.row == row ? before.row : row,
    toInstall: before != null && listEquals(before.toInstall, takes)
        ? before.toInstall
        : List.unmodifiable(takes),
    installing: installing,
    elsewhere: elsewhere,
    places: places,
    last: before,
    found: found,
    filter: filter,
  );
}

/// What the page of all that is installed shows, or of all that is on, whether a
/// repository lists it or not: what waits for the person first, then the others
/// by name. [last], [found] and [filter] as [hubRepositoryOf] has them.
HubRepositoryPage hubInstalledOf({
  required HubSystem system,
  required ShelfView? shelf,
  required HubFacts facts,
  HubRepositoryPage? last,
  ({String query, Set<ExtensionId> ids})? found,
  HubFilter filter = HubFilter.none,
}) {
  final before = last?.token == HubRepositoryPage.installed ? last : null;
  if (shelf == null) {
    return before ??
        const HubRepositoryPage._(
          token: HubRepositoryPage.installed,
          rows: HubRows(isReading: true),
          isKnown: false,
        );
  }
  final sites = HubSites(facts.checks);
  final visit = HubVisit.step(
    shelf: shelf,
    facts: facts,
    sites: sites,
    last: before?.rows._visit,
    installs: system.installs,
  );
  final maker = _Maker(system, shelf, facts, sites, visit, before?.rows._lists);
  return _pageOf(
    HubRepositoryPage.installed,
    maker: maker,
    whole: maker.section(
      HubSectionKind.installed,
      visit.installed,
      maker.installed,
      old: before?._whole,
    ),
    facetsOf: shelf.installed,
    items: shelf.installed.map((one) => one.item),
    last: before,
    found: found,
    filter: filter,
  );
}

/// The page [token] of the rows [whole], or of those of them that a search
/// [found] and the [filter] takes. [items] are what can be narrowed; they are
/// looked through when [facetsOf] is another list than for [last].
HubRepositoryPage _pageOf(
  String token, {
  required _Maker maker,
  required HubSection whole,
  bool isReading = false,
  bool isComing = false,
  required Object? facetsOf,
  required Iterable<ShelfItem> items,
  HubRepositoryRow? row,
  List<ExtensionId> toInstall = const [],
  int installing = 0,
  int elsewhere = 0,
  _PagePlaces? places,
  required HubRepositoryPage? last,
  required ({String query, Set<ExtensionId> ids})? found,
  required HubFilter filter,
}) {
  final before = last?._items;
  final listed = before != null && identical(before._list, facetsOf)
      ? before
      : _Items(facetsOf, items);
  var there = 0;
  var taken = filter.isNone
      ? null
      : {
          if (last?._narrowed case final before? when before.filter == filter)
            ...before.ids,
        };
  for (final row in whole.rows) {
    if (row is! HubExtensionRow) continue;
    final isIn = maker.isIn(row.item.id);
    if (isIn) there++;
    if (taken != null &&
        !taken.contains(row.item.id) &&
        (!filter.isThere || isIn) &&
        listed.takesWhat(filter, row.item)) {
      taken.add(row.item.id);
    }
  }
  // The last row that it took has gone from the page: it narrows no more.
  if (taken case final ids?
      when whole.rows.isNotEmpty &&
          !whole.rows.any(
            (row) => row is HubExtensionRow && ids.contains(row.item.id),
          )) {
    taken = null;
  }
  final kept = taken;
  final narrows = kept == null ? HubFilter.none : filter;
  final matches = found?.ids;
  final shown = matches == null && kept == null
      ? whole
      : _found(
          whole,
          (id) =>
              (matches?.contains(id) ?? true) && (kept?.contains(id) ?? true),
        );
  final old = last?.rows.sections;
  final sections = [if (shown.rows.isNotEmpty) shown];
  return HubRepositoryPage._(
    token: token,
    row: row,
    rows: HubRows._(
      sections: old != null && listEquals(old, sections)
          ? old
          : List.unmodifiable(sections),
      isReading: isReading,
      foundNothing: shown.rows.isEmpty && whole.rows.isNotEmpty,
      visit: maker._visit,
      lists: maker.lists,
    ),
    query: found?.query ?? '',
    filter: narrows,
    // The chips stay as they were while one of them is chosen, whatever goes.
    facets: last != null && !last.filter.isNone && !narrows.isNone
        ? last.facets
        : listed.facets,
    listed: whole.rows.length,
    there: there,
    toInstall: toInstall,
    installing: installing,
    elsewhere: elsewhere,
    isComing: isComing,
    isGone: token == HubRepositoryPage.installed && whole.rows.isEmpty,
    whole: whole,
    places: places,
    narrowed: kept == null ? null : (filter: filter, ids: kept),
    items: listed,
  );
}

/// The extensions as their list has them, by their ids: an installed copy may
/// name no kind and no language where the list does.
final class _Items {
  _Items(this._list, this._all);

  /// The list they are of, by which they are known again.
  final Object? _list;
  final Iterable<ShelfItem> _all;

  late final Map<ExtensionId, ShelfItem> _byId = {
    for (final item in _all) item.id: item,
  };

  ShelfItem of(ShelfItem item) => _byId[item.id] ?? item;

  /// What they can be narrowed to.
  late final HubFacets facets = HubFacets.of(_all);

  /// The filter that was asked for last, and what it said of each: every step of
  /// the shelf asks for all the rows again.
  HubFilter _asked = HubFilter.none;
  final Map<ExtensionId, bool> _answers = {};

  /// Whether [filter] takes [item] for what it is, installed or not.
  bool takesWhat(HubFilter filter, ShelfItem item) {
    final listed = _byId[item.id];
    if (listed == null) return filter.takesWhat(item);
    if (filter != _asked) {
      _asked = filter;
      _answers.clear();
    }
    return _answers[item.id] ??= filter.takesWhat(listed);
  }
}

/// The rows of [section] whose extension [matches], in its order.
HubSection _found(HubSection section, bool Function(ExtensionId id) matches) {
  final rows = List<HubRow>.unmodifiable([
    for (final row in section.rows)
      if (row is HubExtensionRow && matches(row.item.id)) row,
  ]);
  return HubSection(kind: section.kind, rows: rows, count: rows.length);
}

/// A visit to one repository's page has no rows of its own, and neither has the
/// hub's: what stands there is the repositories'.
const HubFound _nothing = HubFound(
  query: '',
  installed: [],
  listed: [],
  repositories: [],
);

/// Where the rows of [repository]'s page stand: by name, as the shelf gives them,
/// and what comes while the page is open at the end.
_PagePlaces _placesOf(
  ShelfRepository repository, {
  required _PagePlaces? last,
}) {
  final items = repository.items;
  if (last != null && identical(items, last.of)) return last;
  final token = repository.token;
  final standing = {for (final one in last?.all ?? const []) one.id};
  return (
    all: [
      ...?last?.all,
      for (final item in items ?? const <ShelfItem>[])
        if (standing.add(item.id))
          HubListing(
            repository: token,
            id: item.id,
            key: '$token-${item.token}',
          ),
    ],
    marks: {
      ...?last?.marks,
      for (final item in items ?? const <ShelfItem>[])
        if (item.isNew) item.id,
    },
    of: items,
  );
}

/// What a row says of something that failed, and what the same again would be.
typedef _Failure = ({
  HubTask task,
  CatalogFault fault,
  String? version,
  HubAgain again,
  String? from,
});

/// The last rows of a section, by place first: a row seldom moves.
final class _Last {
  _Last(HubSection? section) : _rows = section?.rows ?? const [];

  final List<HubRow> _rows;
  Map<String, HubRow>? _byKey;

  HubRow? at(int index, String key) {
    if (index < _rows.length && _rows[index].key == key) return _rows[index];
    if (_rows.isEmpty) return null;
    return (_byKey ??= {for (final row in _rows) row.key: row})[key];
  }
}

final class _Maker {
  _Maker(
    this._system,
    ShelfView shelf,
    this._facts,
    this._sites,
    this._visit,
    Map<String, _Index>? lists,
  ) : _repositories = {
        for (final one in shelf.repositories ?? const <ShelfRepository>[])
          one.token: one,
      },
      _lists = lists ?? const {} {
    for (final one in shelf.installed) {
      final token = one.repository;
      if (token == null || !one.fromOwn) continue;
      _countFrom[token] = (_countFrom[token] ?? 0) + 1;
    }
  }

  final HubSystem _system;
  final HubFacts _facts;
  final HubSites _sites;
  final HubVisit _visit;

  final Map<String, ShelfRepository> _repositories;
  final Map<String, _Index> _lists;

  /// What of [_lists] this call asked for, for the next one.
  final Map<String, _Index> lists = {};
  final Map<String, HubSource> _sources = {};
  final Map<String, int> _countFrom = {};

  /// Whether [id] is installed; where nothing is, whether it is on: as the person
  /// switched it a moment ago, else as the shelf has it.
  bool isIn(ExtensionId id) =>
      (_system.installs ? null : _facts.switched[id]) ??
      _visit.now.containsKey(id);

  /// How many are.
  int get countIn => _facts.switched.keys.fold(
    _visit.now.length,
    (sum, id) => switch ((isIn(id), _visit.now.containsKey(id))) {
      (true, false) => sum + 1,
      (false, true) => sum - 1,
      _ => sum,
    },
  );

  HubSection section<T>(
    HubSectionKind kind,
    List<T> places,
    HubRow? Function(T place, int index, _Last last) make, {
    required HubSection? old,
    int? count,
  }) {
    final last = _Last(old);
    final rows = <HubRow>[];
    var same = true;
    for (final place in places) {
      final made = make(place, rows.length, last);
      if (made == null) continue;
      final before = last.at(rows.length, made.key);
      final row = before == made ? before! : made;
      same =
          same &&
          old != null &&
          rows.length < old.rows.length &&
          identical(old.rows[rows.length], row);
      rows.add(row);
    }
    if (same &&
        old != null &&
        old.rows.length == rows.length &&
        old.count == (count ?? rows.length)) {
      return old;
    }
    return HubSection(
      kind: kind,
      rows: List.unmodifiable(rows),
      count: count ?? rows.length,
    );
  }

  HubRow? installed(ExtensionId id, int index, _Last last) {
    final one = _visit.now[id];
    final stood = one ?? _visit.goneOf(id);
    if (stood == null) return null;
    if (!_system.installs) {
      return _switched(
        key: stood.item.token,
        stood: stood.item,
        place: stood.repository,
      );
    }
    return _extension(
      key: stood.item.token,
      item: stood.item,
      own: one,
      copy: one,
      source: _sourceOf(stood.repository),
    );
  }

  /// What [place] lists, or the copy of it that is installed, from wherever.
  HubRow? placed(HubListing place, int index, _Last last) {
    final copy = _visit.now[place.id];
    return _placed(place, index, last, own: copy, copy: copy);
  }

  HubRow? listed(HubListing place, int index, _Last last) {
    final copy = _visit.now[place.id];
    final isFromHere =
        copy != null && copy.fromOwn && copy.repository == place.repository;
    return _placed(
      place,
      index,
      last,
      own: isFromHere ? copy : null,
      copy: copy,
      ofPlaceAlone: true,
    );
  }

  HubRow? _placed(
    HubListing place,
    int index,
    _Last last, {
    required ShelfInstalled? own,
    required ShelfInstalled? copy,
    bool ofPlaceAlone = false,
  }) {
    final item = _itemOf(place);
    // One that isn't listed any more stands as it stood.
    final before = switch (last.at(index, place.key)) {
      final HubExtensionRow row => row,
      _ => null,
    };
    final shown = own?.item ?? item ?? before?.item;
    if (shown == null) return null;
    if (!_system.installs) {
      return _switched(
        key: place.key,
        stood: shown,
        place: place.repository,
        before: before?.source,
        ofPlaceAlone: ofPlaceAlone,
      );
    }
    return _extension(
      key: place.key,
      item: shown,
      own: own,
      copy: copy,
      source: own != null
          ? _sourceOf(own.repository)
          : _sourceOf(place.repository) ?? before?.source,
      place: place.repository,
      isListed: item != null,
      ofPlaceAlone: ofPlaceAlone,
    );
  }

  /// The row of an extension: [own] is the installed copy it stands for, [copy]
  /// the one there is, from wherever. [place] is the repository a row that isn't
  /// installed takes it from; [ofPlaceAlone], for a row that speaks of that
  /// repository's copy and no other.
  HubExtensionRow _extension({
    required String key,
    required ShelfItem item,
    required ShelfInstalled? own,
    required ShelfInstalled? copy,
    required HubSource? source,
    String? place,
    bool isListed = false,
    bool ofPlaceAlone = false,
  }) {
    final (note, control) = _withWindow(
      own,
      _lineOf(
        item.id,
        own: own,
        copy: copy,
        place: place,
        isListed: isListed,
        ofPlaceAlone: ofPlaceAlone,
      ),
    );
    return HubExtensionRow(
      key: key,
      item: item,
      installed: own?.version,
      source: source,
      isUnlisted: own?.listedNowhere ?? false,
      brings: own == null ? null : _facts.contents[item.id],
      note: note,
      control: _facts.safeStart && control is! HubBusy
          ? const HubNoControl()
          : control is HubNoControl && _hasSettings(own, note)
          ? const HubSettings()
          : control,
      toggle: _switchOf(own, note),
    );
  }

  /// The switch of [own], of which its row says [note]; null for one that goes.
  HubSwitch? _switchOf(ShelfInstalled? own, HubNote? note) =>
      own == null || _isGoing(note) ? null : HubSwitch(isOn: _isOn(own));

  /// Whether [note] says that it is being removed, or was: the shelf still has it
  /// for a moment then.
  static bool _isGoing(HubNote? note) => switch (note) {
    HubWorking(action: HubAction.remove) ||
    HubSaid(done: HubDone.removed) => true,
    _ => false,
  };

  /// Whether [own] is on: as the person switched it a moment ago, else as the
  /// shelf has it.
  bool _isOn(ShelfInstalled own) => _facts.switched[own.item.id] ?? own.enabled;

  /// [line], the third line and the control of [own], with what there is to say
  /// of its own window in front of it: the person asked for that last. What was
  /// begun since, and that it is off or gone, comes before it, and the way on from
  /// what failed stays.
  (HubNote?, HubControl) _withWindow(
    ShelfInstalled? own,
    (HubNote?, HubControl) line,
  ) {
    if (own == null || !own.enabled) return line;
    final said = HubAtWindow.of(_facts.windows[own.item.id]);
    final (note, control) = line;
    if (said == null ||
        control is HubBusy ||
        note is HubSaid && note.done == HubDone.removed) {
      return line;
    }
    return (
      said,
      switch (said.window) {
        ExtensionWindowOpening() => const HubCancel(),
        ExtensionWindowApplying() => const HubBusy(),
        _ => control,
      },
    );
  }

  /// The row of an extension that is there with its repository, [place]'s, and is
  /// on or off (`HubSystem.installs`): [stood] as it was last seen.
  HubExtensionRow _switched({
    required String key,
    required ShelfItem stood,
    required String? place,
    HubSource? before,
    bool ofPlaceAlone = false,
  }) {
    final id = stood.id;
    final now = _visit.now[id];
    final item = place == null
        ? now?.item
        : _itemOf(HubListing(repository: place, id: id, key: key));
    final source = _sourceOf(place);
    if (item == null) {
      return HubExtensionRow(
        key: key,
        item: stood,
        source: source ?? before,
        note: source == null
            ? const HubSaid(HubDone.removed)
            : const HubNoLongerListed(),
        control: const HubNoControl(),
      );
    }
    final isHere = !item.marks.contains(ShelfMark.notHere);
    final isOn = isHere && isIn(id);
    final (note, control) = _standOf(item, now, place, isOn: isOn);
    return HubExtensionRow(
      key: key,
      item: item,
      source: source,
      isOn: isOn,
      // The page of its repository says it once, over all of them.
      isUnchecked: !ofPlaceAlone && _repositories[place]?.fault != null,
      note: note,
      // While nothing can be asked of it, its switch is still what it is.
      control: _facts.safeStart || _facts.isOff
          ? const HubNoControl()
          : control ??
                (_system.settings && _facts.settings[id] == true
                    ? const HubSettings()
                    : const HubNoControl()),
      toggle: HubSwitch(isOn: isOn, isHere: isHere),
    );
  }

  /// The third line of [item], [now] as it is on, and the control before its
  /// switch, if any: the first that applies (plan 6G, §4). A password that is
  /// missing comes before what failed: until it is there, trying again fails too.
  (HubNote?, HubControl?) _standOf(
    ShelfItem item,
    ShelfInstalled? now,
    String? place, {
    required bool isOn,
  }) {
    final id = item.id;
    final trial = _facts.tests[id];
    final test = trial?.test;
    // A person's test of one that is off calls its sites as well.
    final calls = now != null
        ? _sites.between(now)
        : test == null
        ? null
        : _sites.metBy(
            ShelfInstalled(
              item: item,
              version: item.version ?? '',
              enabled: true,
            ),
          );
    if (calls != null && (calls.wantsPerson || calls.pending)) {
      return (_noteOf(calls), _controlAt(calls, null));
    }
    if (test is HubTestRuns) return (const HubTesting(), null);
    final failure = now?.failure;
    final isPast = trial != null && failure != null && failure != trial.failure;
    if (isOn && _facts.passwordsMissing.contains(id)) {
      return (const HubPasswordMissing(), const HubSettings());
    }
    if (test case HubTestLocked(:final isLost) when !isPast) {
      return (HubPasswordMissing(isLost: isLost), const HubSettings());
    }
    // What failed since is newer than what the test gave.
    if (!isPast) {
      switch (test) {
        case HubTestGave(:final count, :final height):
          return (HubTested(count, height: height), null);
        case HubTestNone():
          return (const HubTested(0), null);
        case HubTestFailed(:final fault, :final words):
          return (HubTestFault(fault: fault, words: words), null);
        case HubTestBeside(:final beside):
          return (HubLeftOut(beside), null);
        case HubTestRuns() || HubTestLocked() || null:
          break;
      }
    }
    if (isOn && failure != null) {
      return (HubNotLoading(fault: failure.fault, words: failure.words), null);
    }
    if (isOn) {
      if (_facts.leftOut[id] case final beside?) {
        return (HubLeftOut(beside), null);
      }
    }
    if (_visit.happenedTo(id)?.done == HubDone.saved) {
      return (const HubSaid(HubDone.saved), null);
    }
    if (_facts.changed[place]?.updated[id] case final version?) {
      return (HubSaid(HubDone.updated, version: version), null);
    }
    return (null, null);
  }

  /// Whether [own], of which its row says [note], is known to have something to
  /// set.
  bool _hasSettings(ShelfInstalled? own, HubNote? note) =>
      own != null &&
      _system.settings &&
      _facts.settings[own.item.id] == true &&
      !_isGoing(note);

  /// The third line and the control: the first of the table that applies (plan
  /// 6C, §4).
  (HubNote?, HubControl) _lineOf(
    ExtensionId id, {
    required ShelfInstalled? own,
    required ShelfInstalled? copy,
    required String? place,
    required bool isListed,
    required bool ofPlaceAlone,
  }) {
    // Work on another copy is that row's.
    final asked = _facts.work[id];
    final work =
        asked == null ||
            (ofPlaceAlone && !_isOf(asked, place, own: own, copy: copy))
        ? null
        : asked;
    if (work is HubWorkRuns) {
      return (HubWorking(work.action, version: work.version), const HubBusy());
    }
    if (asked is HubWorkRuns) return (null, const HubNoControl());
    final brought = own == null ? null : _facts.pass.run?.items[id];
    if (brought != null && !brought.done) {
      return (
        HubWorking(HubAction.update, version: brought.version),
        const HubBusy(),
      );
    }

    // The shelf reads a moment longer than the work takes: what it still says
    // of an extension that is done is past.
    final isBrought = brought != null && brought.version != own!.version;
    final current = own != null && !isBrought && !_visit.isBehind(own)
        ? own
        : null;
    final failure = _failureOf(work, current, copy: copy, place: place);
    final site = _sites.ofFault(failure?.fault);
    if (site != null) return (_noteOf(site), _controlAt(site, failure));
    final met = own == null ? null : _sites.metBy(own);
    if (met != null && (met.wantsPerson || met.pending)) {
      return (_noteOf(met), _controlAt(met, failure));
    }
    if (failure != null) {
      return (
        HubFailed(
          failure.task,
          fault: _now(failure.fault),
          version: failure.version,
        ),
        _wayFrom(failure),
      );
    }
    if (current != null &&
        current.enabled &&
        current.failure?.kind == ExtensionFailureKinds.load) {
      return _notLoading(current);
    }
    // Nobody can pass it now: nothing that failed waits for it either.
    if (met != null) return (_noteOf(met), _controlAt(met, null));

    if (isBrought) {
      return (
        HubSaid(HubDone.updated, version: brought.version),
        const HubNoControl(),
      );
    }
    final happened = _visit.happenedTo(id);
    // One that is off stays so after its settings were saved, and says so.
    final isSavedOff =
        happened?.done == HubDone.saved && !(own?.enabled ?? true);
    if (happened != null &&
        !isSavedOff &&
        (!ofPlaceAlone || happened.from == place)) {
      return (
        HubSaid(happened.done, version: happened.version),
        const HubNoControl(),
      );
    }
    if (own != null) {
      if (!_isOn(own)) return (const HubOff(), const HubNoControl());
      if (own.offered case final offered?) {
        final from = own.repository;
        return (
          HubNewer(offered, isPaused: _facts.isOff),
          _facts.isOff || !own.fromOwn || from == null
              ? const HubNoControl()
              : HubUpdate(offered, from: from),
        );
      }
      return (
        // The page of its repository says it already.
        ofPlaceAlone ? null : _newSourceOf(own),
        const HubNoControl(),
      );
    }
    if (place == null) {
      return (const HubSaid(HubDone.removed), const HubNoControl());
    }
    if (!isListed) return (const HubNoLongerListed(), const HubNoControl());
    if (copy == null) {
      final gone = _visit.goneOf(id);
      final wasElsewhere =
          gone != null && !(gone.fromOwn && gone.repository == place);
      return (null, HubInstall(from: place, copy: wasElsewhere));
    }
    return (
      null,
      _system.copies
          ? HubInstall(from: place, copy: true)
          : const HubNoControl(),
    );
  }

  /// That the updates of [own] come from another source since, while that is to be
  /// said and they still do.
  HubNewSource? _newSourceOf(ShelfInstalled own) {
    final token = own.fromOwn ? own.repository : null;
    if (token == null || _facts.newSources[own.item.id] != token) return null;
    final source = _sourceOf(token);
    return source == null ? null : HubNewSource(source);
  }

  /// Whether [work] is on the copy of the repository [place].
  static bool _isOf(
    HubWork work,
    String? place, {
    required ShelfInstalled? own,
    required ShelfInstalled? copy,
  }) => switch (work.action) {
    HubAction.remove || HubAction.load || HubAction.save => own != null,
    HubAction.install || HubAction.update =>
      work.from == null ? own != null || copy == null : work.from == place,
  };

  /// Whether [work], which failed to fetch the files of what is there once
  /// more, is past, because something else has brought them: a later check, say.
  /// The version is the same, so it doesn't tell.
  static bool _isMended(HubWorkFailed work, ShelfInstalled? copy) =>
      work.action == HubAction.install &&
      work.from == null &&
      copy != null &&
      !copy.filesMissing &&
      switch (copy.failure) {
        null => true,
        ShelfFailure(kind: ExtensionFailureKinds.update) => true,
        // They are there, and don't load: that is another matter.
        ShelfFailure(kind: ExtensionFailureKinds.load, :final fault) =>
          fault.code != CatalogFaultCode.badDownload,
        _ => false,
      };

  /// What failed last: the person's own work, which they saw, before a pass's.
  _Failure? _failureOf(
    HubWork? work,
    ShelfInstalled? own, {
    required ShelfInstalled? copy,
    required String? place,
  }) {
    final theirs = own != null && own.fromOwn ? own.repository : null;
    if (work is HubWorkFailed &&
        work.action != HubAction.load &&
        work.had == copy?.version &&
        !_isMended(work, copy)) {
      final isRemoval = work.action == HubAction.remove;
      return (
        task: switch (work.action) {
          HubAction.remove => HubTask.remove,
          HubAction.update => HubTask.update,
          HubAction.install ||
          HubAction.load ||
          HubAction.save => HubTask.install,
        },
        fault: work.fault,
        version: work.version,
        again: isRemoval ? HubAgain.remove : HubAgain.install,
        from: isRemoval ? null : work.from ?? theirs ?? place,
      );
    }
    if (own == null) return null;
    if (own.filesMissing) {
      return (
        task: HubTask.files,
        fault: own.failure?.fault ?? _filesMissing,
        version: null,
        again: HubAgain.install,
        from: theirs,
      );
    }
    if (own.failure case ShelfFailure(
      kind: ExtensionFailureKinds.update,
      :final fault,
    )) {
      return (
        task: HubTask.update,
        fault: fault,
        version: own.offered,
        again: HubAgain.install,
        from: theirs,
      );
    }
    return null;
  }

  (HubNote, HubControl) _notLoading(ShelfInstalled own) {
    final ShelfFailure(:fault, :words) = own.failure!;
    // A damaged download loads no better the second time.
    final isDamaged = fault.code == CatalogFaultCode.badDownload;
    return (
      HubNotLoading(fault: fault, words: words),
      _wayFrom((
        task: HubTask.install,
        fault: fault,
        version: null,
        again: isDamaged ? HubAgain.install : HubAgain.load,
        from: isDamaged && own.fromOwn ? own.repository : null,
      )),
    );
  }

  static HubAtSite _noteOf(HubCheck site) => HubAtSite(
    host: site.host,
    state: site.state,
    elsewhere: site.elsewhere,
    canUpdate: site.canUpdate,
  );

  /// The control beside a site's check. One that nobody can pass leaves the
  /// same again, for what failed; one that a newer browser can pass, the way to
  /// that.
  HubControl _controlAt(HubCheck site, _Failure? failure) => site.pending
      ? const HubBusy()
      : site.wantsPerson
      ? HubWay(
          FaultWay.verify,
          host: site.host,
          again: failure?.again,
          from: failure?.from,
        )
      : site.canUpdate
      ? HubWay(FaultWay.browser, again: failure?.again, from: failure?.from)
      : failure == null
      ? const HubNoControl()
      : _retry(failure);

  /// The way on from [failure], whose site, if it was one, is passed or isn't
  /// known.
  HubControl _wayFrom(_Failure failure) => switch (_system.wayOf(
    _now(failure.fault),
    offerGithubProxy: _facts.offerGithubProxy,
  )) {
    FaultWay.none => const HubNoControl(),
    FaultWay.retry || FaultWay.verify || FaultWay.browser => _retry(failure),
    FaultWay.network => _retry(failure, way: FaultWay.network),
    FaultWay.signIn => _retry(failure, way: FaultWay.signIn),
  };

  /// [fault] as it is said now ([faultNow]).
  CatalogFault _now(CatalogFault fault) =>
      faultNow(fault, wantsSignIn: _facts.wantsSignIn);

  /// Nothing is fetched from a repository but the extension's own, unless the
  /// person asked for it there: another one may list a stranger's under the
  /// same name.
  HubControl _retry(_Failure failure, {FaultWay way = FaultWay.retry}) =>
      failure.again == HubAgain.install && failure.from == null
      ? const HubNoControl()
      : HubWay(way, again: failure.again, from: failure.from);

  /// How many of the repositories [tokens] are there, and not just removed.
  int thereOf(List<String> tokens) =>
      tokens.where(_repositories.containsKey).length;

  HubRow? repository(String token, int index, _Last last) {
    final one = _repositories[token];
    if (one == null) {
      // It was removed where it stood, or on its own page.
      final left = _facts.left[token];
      final still = switch (last.at(index, token)) {
        final HubRepositoryRow row => row,
        _ => null,
      };
      final name = still?.name ?? left?.name;
      if (name == null) return null;
      var count = 0;
      for (final id in left?.of ?? const <ExtensionId>{}) {
        if (!_visit.now.containsKey(id)) count++;
      }
      if (still != null && still.isFaded && still.left == count) return still;
      return HubRepositoryRow(
        key: token,
        control: const HubNoControl(),
        name: name,
        state: HubListState.removed,
        isCollection: still?.isCollection ?? false,
        description: still?.description ?? left?.description,
        left: count,
      );
    }
    final lists = one.items?.length ?? one.follows;
    final site = _sites.ofFault(one.fault);
    var fresh = 0;
    for (final item in one.items ?? const <ShelfItem>[]) {
      if (item.isNew) fresh++;
    }
    return HubRepositoryRow(
      key: token,
      control: _facts.safeStart ? const HubNoControl() : _controlOf(one, site),
      name: HubName.of(one),
      state: one.fault != null
          ? HubListState.failed
          : lists == null
          ? HubListState.unread
          : lists == 0
          ? HubListState.empty
          : HubListState.listed,
      isCollection: one.kind == ExtensionRepository.collectionKind,
      description: one.description,
      from: one.from,
      addedBy: _adderOf(token),
      lists: lists,
      installed: _countFrom[token] ?? 0,
      fresh: fresh,
      checkedAt: one.checkedAt,
      changed: _facts.changed[token],
      fault: switch (one.fault) {
        final fault? => _now(fault),
        null => null,
      },
      site: site == null ? null : _noteOf(site),
    );
  }

  /// The name of the extension that brought the repository [token], as far as
  /// anybody still knows it: it is installed, or listed.
  String? _adderOf(String token) {
    final id = _facts.addedBy[token];
    return id == null ? null : _adders[id];
  }

  late final Map<String, String> _adders = () {
    final wanted = _facts.addedBy.values.toSet();
    final names = <String, String>{
      for (final one in _visit.now.values)
        if (wanted.contains(one.item.id.id)) one.item.id.id: one.item.name,
    };
    if (names.length == wanted.length) return names;
    for (final one in _repositories.values) {
      for (final item in one.items ?? const <ShelfItem>[]) {
        if (wanted.contains(item.id.id)) names[item.id.id] ??= item.name;
      }
    }
    return names;
  }();

  HubControl _controlOf(ShelfRepository one, HubCheck? site) {
    if (_facts.pass.run?.only == one.token) return const HubBusy();
    final fault = one.fault;
    if (fault == null) return const HubNoControl();
    final failure = (
      task: HubTask.install,
      fault: fault,
      version: null,
      again: HubAgain.check,
      from: null,
    );
    return site == null ? _wayFrom(failure) : _controlAt(site, failure);
  }

  HubSource? _sourceOf(String? token) {
    final one = _repositories[token];
    return one == null
        ? null
        : _sources[one.token] ??= HubSource(
            token: one.token,
            name: HubName.of(one),
          );
  }

  ShelfItem? _itemOf(HubListing place) {
    final token = place.repository;
    final items = _repositories[token]?.items;
    if (items == null) return null;
    final kept = lists[token] ?? _lists[token];
    final index = kept != null && identical(kept.of, items)
        ? kept
        : (of: items, byId: {for (final item in items) item.id: item});
    lists[token] = index;
    return index.byId[place.id];
  }
}

/// Why an extension's files are missing, as long as nothing more is known.
final CatalogFault _filesMissing = CatalogFault(
  kind: CatalogErrorKind.unexpected,
  code: CatalogFaultCode.filesMissing,
);
