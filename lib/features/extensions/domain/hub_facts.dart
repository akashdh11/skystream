/// What a hub knows beside its shelf (plan 6C-6): the pass, the person's own
/// work, the sites' checks and the device's state, as values its page fills in.
/// None of them holds an address: a repository is named by its token
/// (`ShelfRepository.token`), a site by its host.
library;

import 'package:flutter/foundation.dart' show immutable, mapEquals, setEquals;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFault, ShelfFailure, ShelfInstalled, ShelfRepository;
import 'package:skystream/common/extensions/extension_contents.dart'
    show ExtensionContents;
import 'package:skystream/common/extensions/extension_waits.dart'
    show HubCheck, HubSites, hubWaitsForPerson;
import 'package:skystream/common/extensions/extension_windows.dart'
    show ExtensionWindow;
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show githubFileServer;

export 'package:skystream/common/extensions/extension_contents.dart'
    show ExtensionContents;
export 'package:skystream/common/extensions/extension_waits.dart'
    show HubCheck, HubSites, hubWaitsForPerson;

/// Who a pass runs for.
enum HubAsker {
  /// The person, who pressed "Check for updates" or a Retry.
  person,

  /// Nobody: the app looks by itself, once a day.
  app,

  /// The page, for the lists nobody has read yet (6C-R10).
  page,
}

/// The passes of the hub's system, as they are now.
@immutable
final class HubPass {
  const HubPass({this.run, this.last});

  /// The one that runs or waits for its turn; null when there is none.
  final HubPassRun? run;

  /// How the last check ended; null before the first of this launch. A reading
  /// of lists leaves it as it was.
  final HubPassResult? last;

  @override
  bool operator ==(Object other) =>
      other is HubPass && other.run == run && other.last == last;

  @override
  int get hashCode => Object.hash(run, last);

  @override
  String toString() => 'HubPass($run, last: $last)';
}

/// A pass that runs, or waits for its turn.
@immutable
final class HubPassRun {
  const HubPassRun({
    required this.asker,
    this.only,
    this.waiting = false,
    this.checked = 0,
    this.total = 0,
    this.items = const {},
  });

  final HubAsker asker;

  /// The token of the one repository it is about; null for all.
  final String? only;

  /// Whether it waits for another one to end.
  final bool waiting;

  /// How many repositories were checked, of [total], which can grow; 0 of 0
  /// while it isn't known yet.
  final int checked;
  final int total;

  /// What it brings to a new version. One that failed is not among them any
  /// more: its row says so.
  final Map<ExtensionId, HubPassItem> items;

  @override
  bool operator ==(Object other) =>
      other is HubPassRun &&
      other.asker == asker &&
      other.only == only &&
      other.waiting == waiting &&
      other.checked == checked &&
      other.total == total &&
      mapEquals(other.items, items);

  @override
  int get hashCode =>
      Object.hash(asker, only, waiting, checked, total, items.length);

  @override
  String toString() =>
      'HubPassRun(${asker.name}, ${only == null ? 'all' : 'one'}, '
      '${waiting ? 'waiting' : '$checked of $total'}, ${items.length} items)';
}

/// One extension a pass brings to [version].
@immutable
final class HubPassItem {
  const HubPassItem({required this.version, this.done = false});

  final String version;

  /// Whether it is installed. The shelf shows it a moment later.
  final bool done;

  @override
  bool operator ==(Object other) =>
      other is HubPassItem && other.version == version && other.done == done;

  @override
  int get hashCode => Object.hash(version, done);

  @override
  String toString() => 'HubPassItem(${done ? 'done' : 'updating'})';
}

/// How a check ended.
@immutable
final class HubPassResult {
  const HubPassResult({
    required this.asker,
    required this.at,
    this.only,
    this.here = true,
    this.stopped = false,
    this.updated = 0,
    this.fresh = 0,
    this.repositories = 0,
    this.failed = const {},
    this.reachedNothing = false,
  });

  final HubAsker asker;

  /// When it ended.
  final DateTime at;

  /// The token of the one repository it was about; null for all.
  final String? only;

  /// Whether the person was at this hub when it ended, and hasn't left it
  /// since. "Up to date" is said to them alone.
  final bool here;

  /// Whether it was given up before its end: it says nothing then.
  final bool stopped;

  /// How many extensions it updated, and how many it found new.
  final int updated;
  final int fresh;

  /// How many repositories it added, that a collection or an extension brought.
  final int repositories;

  /// The tokens of the repositories whose check failed.
  final Set<String> failed;

  /// Whether it checked something, and no host answered: what
  /// `CatalogSystemReport.reachedNothing` says.
  final bool reachedNothing;

  @override
  bool operator ==(Object other) =>
      other is HubPassResult &&
      other.asker == asker &&
      other.at == at &&
      other.only == only &&
      other.here == here &&
      other.stopped == stopped &&
      other.updated == updated &&
      other.fresh == fresh &&
      other.repositories == repositories &&
      setEquals(other.failed, failed) &&
      other.reachedNothing == reachedNothing;

  @override
  int get hashCode => Object.hash(
    asker,
    at,
    only,
    here,
    stopped,
    updated,
    fresh,
    repositories,
    failed.length,
    reachedNothing,
  );

  @override
  String toString() =>
      'HubPassResult(${asker.name}, ${only == null ? 'all' : 'one'}, '
      '$updated updated, $fresh new, ${failed.length} failed'
      '${reachedNothing ? ', reached nothing' : ''}'
      '${stopped ? ', stopped' : ''})';
}

/// What a person can have done with an extension. [load] is another try at
/// loading one that didn't load.
enum HubAction {
  install,
  update,
  remove,
  load,

  /// Its own settings were saved. Never told of but as done.
  save,
}

/// The last thing a person asked for with one extension, as far as it is.
@immutable
sealed class HubWork {
  const HubWork({required this.action, this.version, this.from});

  final HubAction action;

  /// The version it brings, or brought.
  final String? version;

  /// The token of the repository it takes it from; null for the extension's
  /// own.
  final String? from;

  @override
  String toString() => switch (this) {
    HubWorkRuns() => 'HubWorkRuns(${action.name})',
    HubWorkDone() => 'HubWorkDone(${action.name})',
    HubWorkFailed(:final fault) =>
      'HubWorkFailed(${action.name}, ${fault.code?.name})',
  };
}

/// It is being done.
final class HubWorkRuns extends HubWork {
  const HubWorkRuns({required super.action, super.version, super.from});

  @override
  bool operator ==(Object other) =>
      other is HubWorkRuns &&
      other.action == action &&
      other.version == version &&
      other.from == from;

  @override
  int get hashCode => Object.hash(HubWorkRuns, action, version, from);
}

/// It is done. The shelf shows it a moment later.
final class HubWorkDone extends HubWork {
  const HubWorkDone({required super.action, super.version, super.from});

  @override
  bool operator ==(Object other) =>
      other is HubWorkDone &&
      other.action == action &&
      other.version == version &&
      other.from == from;

  @override
  int get hashCode => Object.hash(HubWorkDone, action, version, from);
}

/// It failed. Remembered while the app runs (6C-R12).
final class HubWorkFailed extends HubWork {
  const HubWorkFailed({
    required super.action,
    required this.fault,
    super.version,
    super.from,
    this.had,
  });

  final CatalogFault fault;

  /// The version that was installed when it failed, null for none. Once
  /// another one is, or this one has its files again, the failure is past, and
  /// no row says it any more.
  final String? had;

  @override
  bool operator ==(Object other) =>
      other is HubWorkFailed &&
      other.action == action &&
      other.fault == fault &&
      other.version == version &&
      other.from == from &&
      other.had == had;

  @override
  int get hashCode => Object.hash(action, fault, version, from, had);
}

/// A person's test of one extension, and what had failed with it as that began:
/// what failed since is newer than what the test gave, and its row says that one.
typedef HubTrial = ({HubTest test, ShelfFailure? failure});

/// A person's test of one extension, as far as it is (plan 6G, R2).
@immutable
sealed class HubTest {
  const HubTest();

  @override
  bool operator ==(Object other) =>
      other is HubTest &&
      other.runtimeType == runtimeType &&
      other._gave == _gave;

  @override
  int get hashCode => Object.hash(runtimeType, _gave);

  Object? get _gave => null;

  @override
  String toString() => '$runtimeType';
}

/// It runs, or waits for its turn.
final class HubTestRuns extends HubTest {
  const HubTestRuns();
}

/// It gave [count] sources, the best of them [height] pixels high, where any
/// says how high it is.
final class HubTestGave extends HubTest {
  const HubTestGave(this.count, {this.height});

  final int count;
  final int? height;

  @override
  Object? get _gave => (count, height);
}

/// It answered, and had nothing for the title.
final class HubTestNone extends HubTest {
  const HubTestNone();
}

/// It wasn't run: a password of its can't be read (6G-R1), any more when it
/// [isLost], or just now, while the device's protected storage doesn't answer.
final class HubTestLocked extends HubTest {
  const HubTestLocked({this.isLost = true});

  final bool isLost;

  @override
  Object? get _gave => isLost;
}

/// It wasn't run: its code would be that of [beside], whose file has the same
/// name but for the case (6G-R4).
final class HubTestBeside extends HubTest {
  const HubTestBeside(this.beside);

  final String beside;

  @override
  Object? get _gave => beside;
}

/// It failed for [fault], with the extension's own [words] where it said some.
final class HubTestFailed extends HubTest {
  const HubTestFailed(this.fault, {this.words});

  final CatalogFault fault;
  final String? words;

  @override
  Object? get _gave => (fault, words);
}

/// What a check changed in one repository's list, for the visit (plan 6G, R5).
@immutable
final class HubChange {
  const HubChange({this.updated = const {}, this.fresh = 0, this.gone = 0});

  /// The version each that was updated has now.
  final Map<ExtensionId, String> updated;

  /// How many it lists that it didn't before, and how many it lists no more.
  final int fresh;
  final int gone;

  @override
  bool operator ==(Object other) =>
      other is HubChange &&
      mapEquals(other.updated, updated) &&
      other.fresh == fresh &&
      other.gone == gone;

  @override
  int get hashCode => Object.hash(updated.length, fresh, gone);

  @override
  String toString() =>
      'HubChange(${updated.length} updated, $fresh new, $gone gone)';
}

/// What a hub knows beside its shelf.
@immutable
final class HubFacts {
  const HubFacts({
    this.pass = const HubPass(),
    this.work = const {},
    this.checks = const {},
    this.safeStart = false,
    this.isOff = false,
    this.offerGithubProxy = false,
    this.wantsSignIn = false,
    this.settings = const {},
    this.newSources = const {},
    this.left = const {},
    this.passwordsMissing = const {},
    this.switched = const {},
    this.tests = const {},
    this.leftOut = const {},
    this.changed = const {},
    this.contents = const {},
    this.windows = const {},
    this.messages = const {},
    this.links = const {},
    this.addedBy = const {},
  });

  final HubPass pass;

  /// The last thing the person asked for, by extension.
  final Map<ExtensionId, HubWork> work;

  /// The sites' checks of this launch, by [HubCheck.host].
  final Map<String, HubCheck> checks;

  /// Whether this launch leaves the extensions out: nothing can be installed,
  /// updated or checked.
  final bool safeStart;

  /// Whether the person has switched the whole system off
  /// ([HubSystem.switched]): nothing is updated or checked until it is on.
  final bool isOff;

  /// Whether the switch "GitHub proxy" is off, so that a reason may name it
  /// (6C-R5).
  final bool offerGithubProxy;

  /// Whether the Wi-Fi wants a sign-in first: what may have failed for that says
  /// so ([faultNow]).
  final bool wantsSignIn;

  /// Whether an extension has anything to set, for those of which it is known.
  final Map<ExtensionId, bool> settings;

  /// The extensions whose source a pass changed by itself, or found, for as long
  /// as that is to be said: the token of the new one (6C-13c).
  final Map<ExtensionId, String> newSources;

  /// The repositories that were removed here and whose extensions left settings
  /// behind, by their tokens (6C-14).
  final Map<String, HubLeft> left;

  /// The extensions whose saved password can't be read any more: they don't run
  /// until it is typed again (6G-R1).
  final Set<ExtensionId> passwordsMissing;

  // Of a system without installs alone.

  /// What the person switched, until the shelf says so too.
  final Map<ExtensionId, bool> switched;

  /// The tests that run, and what the last ones of this visit gave.
  final Map<ExtensionId, HubTrial> tests;

  /// Those that are on and yet not run beside another one, by whose name: their
  /// files have one name but for the case (6G-R4).
  final Map<ExtensionId, String> leftOut;

  /// What the last checks changed, by the repository's token (6G-R5).
  final Map<String, HubChange> changed;

  // Of a system whose extensions have windows of their own alone
  // (`HubSystem.windows`).

  /// What each extension brings, for those of which it is known.
  final Map<ExtensionId, ExtensionContents> contents;

  /// How it stands with the windows of each that had one lately (6D-R9).
  final Map<ExtensionId, ExtensionWindow> windows;

  /// How many messages each keeps, for those that keep any (6D-R11).
  final Map<ExtensionId, int> messages;

  /// The host of the last link that each offered while it had no window.
  final Map<ExtensionId, String> links;

  /// The repositories that an extension brought, by their tokens, and the id of
  /// that extension (6D-R14).
  final Map<String, String> addedBy;

  /// Whether [one] waits for the person ([hubWaitsForPerson]), by [sites], this
  /// one's checks.
  bool waitsForPerson(ShelfInstalled one, HubSites sites) => hubWaitsForPerson(
    one,
    sites,
    passwordMissing: passwordsMissing.contains(one.item.id),
  );

  @override
  bool operator ==(Object other) =>
      other is HubFacts &&
      other.pass == pass &&
      mapEquals(other.work, work) &&
      mapEquals(other.checks, checks) &&
      other.safeStart == safeStart &&
      other.isOff == isOff &&
      other.offerGithubProxy == offerGithubProxy &&
      other.wantsSignIn == wantsSignIn &&
      mapEquals(other.settings, settings) &&
      mapEquals(other.newSources, newSources) &&
      mapEquals(other.left, left) &&
      setEquals(other.passwordsMissing, passwordsMissing) &&
      mapEquals(other.switched, switched) &&
      mapEquals(other.tests, tests) &&
      mapEquals(other.leftOut, leftOut) &&
      mapEquals(other.changed, changed) &&
      mapEquals(other.contents, contents) &&
      mapEquals(other.windows, windows) &&
      mapEquals(other.messages, messages) &&
      mapEquals(other.links, links) &&
      mapEquals(other.addedBy, addedBy);

  @override
  int get hashCode => Object.hash(
    pass,
    work.length,
    checks.length,
    safeStart,
    isOff,
    offerGithubProxy,
    wantsSignIn,
    settings.length,
    newSources.length,
    left.length,
    passwordsMissing.length,
    switched.length,
    tests.length,
    leftOut.length,
    changed.length,
    contents.length,
    windows.length,
    messages.length,
    links.length,
    addedBy.length,
  );

  @override
  String toString() =>
      'HubFacts($pass, ${work.length} at work, ${checks.length} checks'
      '${safeStart ? ', safe start' : ''}${isOff ? ', off' : ''})';
}

/// A repository that was removed, with extensions that left settings behind. Its
/// row stands on in the hub where it stood, also after a removal from its own
/// page, and offers to delete them: no key reaches a toast, and a TV's has no
/// action (6C-14).
@immutable
final class HubLeft {
  const HubLeft({required this.name, required this.of, this.description});

  final HubName name;
  final String? description;

  /// The extensions that left something.
  final Set<ExtensionId> of;

  HubLeft withOf(Set<ExtensionId> of) =>
      HubLeft(name: name, description: description, of: of);

  @override
  bool operator ==(Object other) =>
      other is HubLeft &&
      other.name == name &&
      other.description == description &&
      setEquals(other.of, of);

  @override
  int get hashCode => Object.hash(name, description, of.length);

  @override
  String toString() => 'HubLeft(${of.length})';
}

/// What a repository can be called: never its address. A page shows the first
/// there is of [name], [onGithub] and [host].
@immutable
final class HubName {
  const HubName({this.name, this.onGithub, this.host});

  /// [repository]'s.
  factory HubName.of(ShelfRepository repository) => HubName(
    name: repository.name,
    onGithub: repository.host == githubFileServer
        ? _onGithub(repository.url)
        : null,
    host: repository.host,
  );

  /// What is at [address], a repository's that isn't here any more: nobody can
  /// say what it calls itself.
  factory HubName.at(String address) {
    final host = Uri.tryParse(address)?.host ?? '';
    return HubName(
      onGithub: host == githubFileServer ? _onGithub(address) : null,
      host: host.isEmpty ? null : host,
    );
  }

  /// What it calls itself; null before its list was read.
  final String? name;

  /// `<owner>/<repository>` for one on GitHub's file server, where many would
  /// show the same host (6C-R10).
  final String? onGithub;

  final String? host;

  /// The first there is; null for one that has none of them.
  String? get shown => name ?? onGithub ?? host;

  /// Where it is. A repository chooses its [name], and can take another's: what
  /// a person is asked to trust is named by this too.
  String? get place => onGithub ?? host;

  @override
  bool operator ==(Object other) =>
      other is HubName &&
      other.name == name &&
      other.onGithub == onGithub &&
      other.host == host;

  @override
  int get hashCode => Object.hash(name, onGithub, host);

  @override
  String toString() => 'HubName(${name == null ? 'unnamed' : 'named'})';
}

/// The owner and the repository in [address], in GitHub's own letters, and
/// nothing else of it.
String? _onGithub(String address) {
  final said = _githubAddress.firstMatch(address);
  return said == null ? null : '${said[1]}/${said[2]}';
}

final RegExp _githubAddress = RegExp(
  r'^https?://raw\.githubusercontent\.com/'
  '([a-z0-9-]{1,39})/([a-z0-9_.-]{1,100})/',
  caseSensitive: false,
);
