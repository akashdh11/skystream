/// SkyStream's catalog (plan 2H-6; Rulings 2H-1, 2H-2, 2H-4, 2H-5, 2H-7,
/// 2H-10, 2H-11, 2H-13, 2H-14, 2H-17, 2H-19 and 2H-37 to 2H-39): the
/// person's repositories and collections, the plugins installed from them,
/// and SkyStream's step of the update pass.
library;

import 'dart:collection';
import 'dart:convert' show jsonDecode;
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionCatalogStore,
        ExtensionCatalogWrite,
        ExtensionDataStore,
        ExtensionFailureKinds,
        ExtensionFailureStore,
        ExtensionFailureWrite,
        ExtensionPluginInstall,
        ExtensionPluginRecord,
        ExtensionPluginRemoval,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryCheck,
        ExtensionRepositoryStore,
        ExtensionSourceMove,
        RemovedRepositories,
        removedKeyOf;
import 'package:sky_net/sky_net.dart' show isWebAddress;

import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../shelf/extension_shelf.dart' show shelfTokenOf;
import 'catalog_batch.dart';
import 'catalog_error.dart';
import 'catalog_fault.dart';
import 'catalog_fetcher.dart';
import 'catalog_ledger.dart';
import 'catalog_listings_total.dart';
import 'catalog_lock.dart';
import 'catalog_look.dart';
import 'catalog_news_name.dart';
import 'catalog_pass_run.dart';
import 'catalog_path_key.dart';
import 'catalog_reach.dart';
import 'catalog_removal.dart';
import 'catalog_report.dart';
import 'catalog_shortcodes.dart';
import 'catalog_step.dart';
import 'catalog_stored_listing.dart';
import '../skystream/skystream_plugin_path.dart';
import 'catalog_versions.dart';
import 'extension_catalog.dart';
import 'load_fault.dart';
import 'sky_archive.dart';
import 'skystream_listing.dart';
import 'which_system.dart';

part 'skystream_fetch.dart';
part 'skystream_files.dart';

/// The ids the app gives a plugin no repository it can name supplied: they
/// name no repository, and none claims a plugin by them (v2's
/// `isPlaceholderRepositoryId`).
bool _isPlaceholder(String id) =>
    id.trim().isEmpty ||
    const {'Local', 'UnknownRepo', 'LocalAssets', 'Unknown'}.contains(id);

/// How long the longest listing is that the last pass, or the one under way,
/// held as it wrote a check, for tests. It holds one at a time.
@visibleForTesting
int? debugSkyStreamListingsHeld;

/// How a check runs each fetch it makes: a pass's after its `beforeStep`
/// (Ruling 2H-76), a person's add's as it is. Neither holds the catalog's lock
/// (plan 6C-3; Rulings 2H-38 M1 and 2H-36(3) held it).
typedef _Steps = Future<T> Function<T>(Future<T> Function() fetch);

/// [packageName] as its folder is named on a case-insensitive volume, or by
/// Win32, which trims a name's trailing dots and spaces: folded to one case,
/// those dropped. Two installed plugins of one key would share a folder
/// (Ruling 2H-39 I4, as Nuvio's Ruling 2H-20 I8).
String _folderKey(String packageName) {
  var end = packageName.length;
  while (end > 0) {
    final unit = packageName.codeUnitAt(end - 1);
    if (unit != 0x2E && unit != 0x20) break;
    end--;
  }
  return packageName.substring(0, end).toUpperCase().toLowerCase();
}

/// One repository or collection row as read, with what its stored listing
/// says. The listing's text is not kept: an action has all the system's rows
/// at hand, and their texts together are megabytes. What needs the text reads
/// it again, for its own row, when it needs it ([SkyStreamCatalog._storedOf]).
final class _Repo {
  const _Repo(this.row, this.listingLength, this.listing);

  final ExtensionRepository row;

  /// How long its stored listing is, in `String.length`; 0 for none.
  final int listingLength;

  /// Its stored listing, read; null when it has none, or one that will not
  /// read.
  final SkyStreamListing? listing;

  String get url => row.url;
  bool get isActive => row.state == ExtensionRepository.activeState;
  bool get isCollection => row.kind == ExtensionRepository.collectionKind;
  bool get isRepository => row.kind == ExtensionRepository.repositoryKind;

  /// Whether it had never been read when its row was: a check of it is its
  /// first look (Ruling 2H-14).
  bool get firstLook => row.lastUpdatedAt == null;

  /// Every id it is known by: its listing's, or its hash alone without one
  /// (Ruling 2H-5).
  Set<String> get knownIds =>
      listing?.declaredIds ?? {skyStreamAddressHash(row.url)};
}

/// One installed plugin's row, its details as stored, and what they say of
/// where it came from.
final class _Installed {
  const _Installed(this.row, this.detailsJson, this.details);

  final ExtensionPluginRecord row;
  final String? detailsJson;
  final SkyStreamDetails details;

  ExtensionId get id => row.id;

  /// Whether it kept the address it came from (Ruling 2H-5): its details
  /// record one, which `sameAddress` matches to its row's. Otherwise its
  /// source is re-checked by declared id, as an imported pin's is: an
  /// address only its details give, or one they contradict, is the
  /// plugin's own say, and never trusted.
  bool get keptAddress {
    final recorded = details.repositoryUrl;
    final address = row.repositoryUrl;
    return recorded != null &&
        address != null &&
        sameAddress(recorded, address);
  }
}

/// The plugin rows a catalog action reads, and the installed ones with their
/// details.
final class _Plugins {
  const _Plugins(this.rows, this.installed);

  final Map<ExtensionId, ExtensionPluginRecord> rows;
  final List<_Installed> installed;
}

/// The rows a catalog action reads that needs them all: the system's
/// repositories and collections in position order, and its plugins.
final class _State {
  const _State(this.repos, this.plugins);

  final List<_Repo> repos;
  final _Plugins plugins;

  Iterable<_Repo> get active => repos.where((repo) => repo.isActive);

  _Repo? at(String url) => repos.where((repo) => repo.url == url).firstOrNull;
}

/// What a removal of [repo] does to the installed plugins and the collections
/// ([SkyStreamCatalog._removalOf]).
final class _Removal {
  _Removal(this.repo, this.collections);

  final _Repo repo;

  /// The addresses of the collections that go with it.
  final Set<String> collections;

  final goes = <_Installed>[];
  final moves = <_Installed>[];

  /// The address [moves] go to; null as long as none does.
  String? to;

  final stays = <_Installed>[];

  CatalogRemoval get told => CatalogRemoval(
    goes: goes.map((plugin) => plugin.id),
    moves: moves.map((plugin) => plugin.id),
    to: to,
    stays: stays.map((plugin) => plugin.id),
    collections: collections,
  );
}

/// A listing as a check fetched it: the address it was fetched at, by
/// label, what its manifest says, the listing to store, if it is another than
/// the one stored, and the manifest's etag.
final class _Fetched {
  /// A listing the check built, to store. This is the one choke point every
  /// listing the catalog writes passes, a repository's and a collection's,
  /// at an add and at a pass (Rulings 2H-78 and 2H-79): one longer than
  /// [kCatalogListingFetchMaxBytes] is [CatalogTooLarge] with that limit,
  /// named by [label], and nothing is written; at a pass, the repository's
  /// check fails and keeps its stored listing.
  _Fetched({
    required this.label,
    required this.name,
    required this.declaredIds,
    required this.recordedId,
    required this.repos,
    required String this.listing,
    required this.etag,
    required this.leadsTo,
    this.lists = const [],
  }) : length = listing.length {
    if (length > kCatalogListingFetchMaxBytes) {
      throw CatalogTooLarge(
        system: SkyStreamCatalog._sky,
        subject: label,
        limitBytes: kCatalogListingFetchMaxBytes,
      );
    }
  }

  /// The listing stored, of [length], kept as it is: a collection whose
  /// manifest answered 304. The check neither reads nor writes it.
  const _Fetched.kept({
    required this.label,
    required this.name,
    required this.declaredIds,
    required this.recordedId,
    required this.repos,
    required this.length,
    required this.etag,
    required this.leadsTo,
  }) : listing = null,
       lists = const [];

  const _Fetched._({
    required this.label,
    required this.name,
    required this.declaredIds,
    required this.recordedId,
    required this.repos,
    required this.listing,
    required this.length,
    required this.etag,
    required this.leadsTo,
    required this.lists,
  });

  /// This without its listing's text, for a check that found the same one
  /// stored, and for one that is written: what a pass still needs of it is
  /// what it says (plans 6C-1 and 6C-3).
  _Fetched get withoutListing => _Fetched._(
    label: label,
    name: name,
    declaredIds: declaredIds,
    recordedId: recordedId,
    repos: repos,
    listing: null,
    length: length,
    etag: etag,
    leadsTo: leadsTo,
    lists: lists,
  );

  /// The label of the address fetched: its host.
  final String label;
  final String name;
  final Set<String> declaredIds;
  final String recordedId;

  /// The repositories a collection lists; none for a repository.
  final List<String> repos;

  /// The listing to store; null when the one stored is kept as it is, or is
  /// the same.
  final String? listing;

  /// How long the listing is, in `String.length`.
  final int length;

  /// The manifest's etag, to store; null keeps the stored one.
  final String? etag;

  /// Where the address led, if elsewhere ([SkyStreamListing.leadsTo]).
  final String? leadsTo;

  /// A repository's plugin lists, as they now are.
  final List<SkyStreamStoredList> lists;

  bool get isCollection => repos.isNotEmpty;

  Iterable<SkyStreamEntry> get entries => lists.expand((list) => list.entries);

  Set<ExtensionId> get packageIds => {for (final entry in entries) entry.id};
}

/// What an add fetched at one address, to be written once all of it is
/// fetched.
final class _Part {
  const _Part(
    this.url,
    this.own,
    this.since,
    this.fetched, {
    required this.changed,
    this.at,
    this.by,
  });

  final String url;

  /// The file it was read from ([skyStreamFileKeyOf]); null for a collection.
  final String? at;

  /// Its row as the add read it, at the ledger's moment [since]; null when it
  /// had none.
  final _Repo? own;
  final int since;
  final _Fetched fetched;

  /// Whether [fetched] is another listing than the one stored.
  final bool changed;

  /// The collection that lists it; null for the address the person gave.
  final _Part? by;
}

/// One add of a person's: its scope, and for a collection how far it is read and
/// what came of what it lists.
final class _Following {
  _Following(this.scope, this._onStep);

  final CallScope scope;
  final void Function(CatalogStep step)? _onStep;

  /// The repositories it brought, once they are written, by their addresses.
  final List<String> brought = [];

  /// Where the addresses lead that a collection lists ([skyStreamFileKeyOf]).
  final Set<String> ledTo = {};

  /// The addresses a collection lists of what is there under another: no second
  /// one of it is added ([SkyStreamCatalog._heldRow]).
  final List<({String url, String name, bool isCollection, _Part by})> held =
      [];

  final List<CatalogSkipped> skipped = [];

  int _looked = 0;
  int _listed = 0;

  /// A collection was read, and lists [count] more.
  void lists(int count) {
    if (count == 0) return;
    _listed += count;
    _tell();
  }

  /// One that is listed has been looked at, whatever came of it.
  void looked() {
    _looked++;
    _tell();
  }

  void _tell() {
    if (scope.isCancelled) return;
    try {
      _onStep?.call(CatalogChecked(_looked, _listed));
    } on Object {
      // The listener's own trouble.
    }
  }
}

/// What a pass knows of a repository or collection it checked, once the check
/// is written.
final class _Step {
  const _Step(
    this.row,
    this.since,
    this.fetched, {
    required this.declaredIds,
    required this.storedIds,
  });

  /// Its row as the check read it, at the ledger's moment [since].
  final ExtensionRepository row;
  final int since;

  /// What the check fetched, without its text; null when it failed.
  final _Fetched? fetched;

  /// The ids the repository goes by, as its manifest said on this pass, on a
  /// check that failed after it too, for its lists say; null when no manifest
  /// was read.
  final Set<String>? declaredIds;

  /// The ids it went by before the check ([_Repo.knownIds]).
  final Set<String> storedIds;

  /// Every id it may go by now. One whose check failed goes by what its
  /// manifest said on this pass, and still by what its stored listing does:
  /// the pass takes nothing of it.
  Set<String> get knownIds =>
      fetched?.declaredIds ?? {...?declaredIds, ...storedIds};
}

/// An address a collection newly lists, still to be fetched: the collection
/// that lists it, by its address, at the ledger's moment its row was read or
/// written, and by the name its news go under.
typedef _Listed = ({String url, String by, int since, String name});

/// A repository a download comes from, or a plugin's source moves to, as its
/// row was at the ledger's moment [since].
typedef _Source = ({String url, int since});

/// A source's move that a pass planned, and the repository it moves to; none
/// for one that forgets its source.
typedef _Move = ({ExtensionSourceMove move, _Source? to});

/// What a pass's checks make of the installed plugins, at the ledger's moment
/// [since], before any of it is written or fetched: the sources to move (Ruling
/// 2H-5), the plugins that nothing newer is offered to, and the downloads.
typedef _Planned = ({
  int since,
  List<_Move> moves,
  List<ExtensionId> current,
  List<_Download> downloads,
});

/// Why a pass downloads a plugin: an update, a repair of a row whose files
/// went missing, or a retry of a failed install.
enum _Why { update, repair, retry }

/// One download a pass or an install plans: [entry] of [id], from [source],
/// over the row as it was read, [row], at the ledger's moment [since].
final class _Download {
  const _Download(
    this.id,
    this.row,
    this.entry,
    this.source,
    this.recordedId,
    this.why, {
    required this.since,
  });

  final ExtensionId id;
  final ExtensionPluginRecord? row;
  final SkyStreamEntry entry;
  final _Source source;

  /// The id the install records for [source] (Ruling 2H-2).
  final String recordedId;
  final _Why why;
  final int since;

  /// Whether [now], the row as it is at the commit, still reads as the one
  /// this was planned over. That nobody removed or installed the plugin since
  /// is the ledger's to say.
  bool holds(ExtensionPluginRecord? now) => ExtensionPluginInstall(
    id: id,
    expectedVersion: row?.installedVersion,
    expectedRepositoryUrl: row?.repositoryUrl,
    version: '',
  ).matches(now);
}

/// A download staged for its commit: what its archive says, and its staged
/// folder.
final class _Staged {
  const _Staged(this.download, this.archive, this.folder);

  final _Download download;
  final SkyArchive archive;
  final Directory folder;

  /// The install this makes over [row], the plugin's row; [byItself] for a
  /// pass's, whose person is told where its source is another one by it.
  ExtensionPluginInstall installOver(
    ExtensionPluginRecord? row, {
    required bool byItself,
  }) => ExtensionPluginInstall(
    id: download.id,
    expectedVersion: row?.installedVersion,
    expectedRepositoryUrl: row?.repositoryUrl,
    version: '${download.entry.version}',
    repositoryUrl: download.source.url,
    name: archive.name ?? download.entry.name,
    detailsJson: archive.metaJson,
    tellAs: byItself ? shelfTokenOf(download.source.url) : null,
  );
}

/// One pass's work, as its checks gather it. Each of them is written already.
final class _Run {
  _Run(this.on);

  final CatalogPassRun on;

  /// The checks that were written, by address.
  final steps = <String, _Step>{};

  /// The addresses a collection newly lists, still to fetch.
  final listed = Queue<_Listed>();

  /// Every address the pass has a row for, or has met: never queued again.
  final visited = <String>{};

  /// The repositories that a person removed, as the pass began: none that a
  /// collection lists is asked for. What is removed later, the write finds.
  RemovedRepositories removed = RemovedRepositories(const []);

  /// Whether the address [listed] by a collection is news to this pass: it has
  /// not met it before, and nobody removed the repository there.
  bool isNews(String listed) => visited.add(listed) && !removed.holds(listed);

  /// The repositories this pass added. Its plan leaves them out: the next pass
  /// asks them first.
  final added = <String>{};
}

/// SkyStream's catalog: the person's repositories and collections, the
/// plugins installed from them, and SkyStream's step of the update pass.
///
/// - **A repository is its row**, of kind `repository`, whose listing is
///   its manifest as served and each plugin list it names with its plugins
///   as served and its own etag; **a collection** is a `collection` row
///   whose listing is its manifest. Its stored address is what v2 stored:
///   the text as entered, trimmed, or the short link a code answered at, so
///   a re-add lands on its row (Ruling 2H-11). Every fetch resolves it by
///   v2's address rules, shortcodes and GitHub proxy, read at each fetch.
/// - **A plugin is its row** and its folder, `<pluginRoot>/<packageName>`,
///   whose `meta.json` the row's details copy (Ruling 2H-2). An install
///   names the folder by the package-name rule; a delete and the reconcile
///   find it by Ruling 2H-37's containment, whatever its name looks like.
///   SkyStream's join registers the installed rows; nothing here registers.
/// - **The lock.** Every method that writes holds the catalog's one
///   [CatalogLock] for its rows and folders alone: fetches, a listing's build
///   and an archive's unpacking run outside it, so a person's action never
///   waits for a host (plan 6C-3, R6; Rulings 2H-10, 2H-36(3) and 2H-38 M1
///   held it for each fetch, and for all of an add). What was fetched is looked
///   at again under the lock before it is written: the [CatalogLedger] says
///   whether its repository, or the plugin it installs, changed hands since,
///   and then it is dropped, without a word and without a failure row. Each
///   fetch of a pass is a step of its own, after its `beforeStep`, so the
///   scheduler's run limit bounds one fetch (Ruling 2H-76).
/// - **A pass writes as it goes** (plan 6C-3; Rulings 2H-8 and 2H-10 wrote all
///   of it in one commit at its end): each check, each repository a collection
///   newly lists and each install by itself, once it is done. What it has
///   written stays when it is given up.
/// - **Memory.** The stored listings can come to
///   [kCatalogSystemListingsMaxBytes] together. An action reads the ones it
///   needs one after another, and keeps what each says and how long it is,
///   not its text; what compares or keeps a stored text reads that one row's
///   again, at that moment. A build holds what was fetched and what is kept,
///   and only one listing is built at a time in the whole app
///   ([catalogBuildGate], plan 6C-1). A pass holds one new listing at a time,
///   an add those of the repositories it adds.
/// - **Secrets.** A repository's address can hold a key. A fetch's source,
///   which names its call, its check and its failure, is an id of the
///   address fetched, whose label keeps the host alone; a stored address is
///   named by [skyStreamLabelOf]; every message a row or an error keeps is a
///   [CatalogError.stored]; log lines carry labels and error kinds alone.
/// - **Reads** go through the getters given, at each use (Ruling 2H-1).
final class SkyStreamCatalog
    implements ExtensionCatalog, CatalogData, CatalogCollections {
  /// A catalog fetching through [fetcher] and [shortcodes], its plugins'
  /// folders under [pluginRoot], over the rows of [repositories], [plugins]
  /// and [failures] and the plugins' own [data], written through [writes].
  /// The getters are read at each use. [githubProxy] is the person's switch
  /// (`PrefKeys.githubProxyEnabled`), read at each fetch. [log] takes the
  /// warnings, by label or kind; [clock] gives the time every write stores,
  /// the real one unless given.
  SkyStreamCatalog({
    required this._fetcher,
    required this._shortcodes,
    required this._pluginRoot,
    required this._repositories,
    required this._plugins,
    required this._failures,
    required this._data,
    required this._writes,
    required this._githubProxy,
    this._log,
    Clock? clock,
  }) : _clock = clock ?? const Clock();

  final CatalogFetcher _fetcher;
  final CatalogShortcodes _shortcodes;
  final Directory Function() _pluginRoot;
  final ExtensionRepositoryStore Function() _repositories;
  final ExtensionPluginStore Function() _plugins;
  final ExtensionFailureStore Function() _failures;
  final ExtensionDataStore Function() _data;
  final ExtensionCatalogStore Function() _writes;
  final bool Function() _githubProxy;
  final ExtensionLog? _log;
  final Clock _clock;

  /// SkyStream's one lock (Ruling 2H-10).
  final CatalogLock _lock = CatalogLock();

  /// What the catalog wrote, for its commits to compare with.
  late final CatalogLedger _ledger = CatalogLedger(_sky, _repositories);

  /// How many installs a person has asked for, and which of them, by its
  /// number, was the last to install each plugin ([_grant]).
  int _wishes = 0;
  final Map<ExtensionId, int> _granted = {};

  /// Whether this launch's first look at the files has swept the plugin
  /// folders (Ruling 2H-19).
  bool _swept = false;

  /// The staging folders of the installs under way, by their path key
  /// ([catalogPathKey]), which a sweep leaves.
  final Set<String> _staging = {};

  static const _sky = ExtensionSystem.skystream;
  static const _active = ExtensionRepository.activeState;
  static const _removed = ExtensionRepository.removedState;

  @override
  ExtensionSystem get system => _sky;

  /// The active repositories and collections, in position order. A
  /// repository offers each package its stored listing lists, once, at the
  /// highest version listed; a collection offers none. It sends no request,
  /// and holds no lock.
  @override
  Future<List<CatalogRepositoryView>> repositories() async {
    final state = await _state();
    return [for (final repo in state.active) _viewOf(repo, state.plugins)];
  }

  /// Adds the repository or collection at [address]: fetches it, and what it
  /// lists, under [scope] at `CallPriority.onScreen`, holding no lock, and
  /// then writes the add in one write, under the lock.
  ///
  /// - **The stored address** is [address] trimmed, or, for a code, the
  ///   short link it answered at; the address fetched is v2's rules' for it
  ///   ([skyStreamAddressOf]), through the GitHub proxy when it is on.
  /// - **An active repository** at the stored address is
  ///   [CatalogAlreadyAdded], which names it, before anything is sent for a
  ///   typed address.
  /// - **A new one** is appended; **a removed one** is added again in place,
  ///   keeping its position and switch, its listing fetched afresh, with no
  ///   conditional header, since its removal dropped it (Ruling 2H-82). A
  ///   first look stamps the packages it lists seen, silently (Ruling 2H-14).
  /// - **A collection** is followed: its row added, or set active again, and
  ///   each repository it lists added in turn, a removed one re-added (v2's
  ///   rule for an add by hand), a collection it lists followed alike, with
  ///   a visited set against cycles. A listed one that fails is left out,
  ///   and warned of by its label; an active collection is followed again. The
  ///   view names what came of each, and [onStep] is told how far it is.
  /// - **Somebody else was faster** (plan 6C-3): when the address was added
  ///   while this fetched, it is [CatalogAlreadyAdded], as if it had been there
  ///   from the start; when it was added and removed again, or removed, the
  ///   removal stands, and this ends as a cancel does. A repository a
  ///   collection lists that was added or removed meanwhile stays as the person
  ///   left it, and the rest is added.
  ///
  /// It fails typed: a listing past [kCatalogListingFetchMaxBytes], as
  /// fetched or as written, is [CatalogTooLarge], and nothing is written
  /// (Rulings 2H-76, 2H-78 and 2H-79); so is an add whose listings, a
  /// collection's with those of the repositories it lists, would grow the
  /// system's past [kCatalogSystemListingsMaxBytes], named by the address
  /// added; a collection listing more than
  /// [kCatalogMaxRepositoriesPerCollection] repositories is
  /// [CatalogNotARepository] (Ruling 2H-79); a throw that is neither a cancel
  /// nor a [CatalogError] is [CatalogUnexpected], named by the address's
  /// label (Ruling 2H-38). A cancel of [scope] is never a catalog error: it
  /// throws
  /// `ExtensionCancelled`, and nothing is written. Once its write has landed
  /// it returns normally (M2): the view is read back, or, when that read
  /// fails, built from what the add's batch wrote, and the failure warned of
  /// by label and type.
  @override
  Future<CatalogRepositoryView> addRepository(
    String address, {
    required CallScope scope,
    void Function(CatalogStep step)? onStep,
  }) async {
    try {
      return await _add(address, _Following(scope, onStep));
    } on ExtensionCancelled {
      rethrow;
    } on CatalogError {
      rethrow;
    } on Object catch (error) {
      throw CatalogUnexpected(
        system: _sky,
        subject: skyStreamLabelOf(address.trim()),
        cause: error,
      );
    }
  }

  Future<CatalogRepositoryView> _add(
    String address,
    _Following following,
  ) async {
    final scope = following.scope;
    final typed = address.trim();
    final rules = skyStreamAddressOf(typed);
    if (rules is SkyStreamDirectAddress) await _refuseActive(typed);
    // Any scheme leads to an address here, so one may be there already.
    refuseLinkOfOtherSystem(
      typed,
      system: _sky,
      subject: skyStreamLabelOf(typed),
    );
    final resolved = await _resolve(
      rules,
      typed,
      priority: CallPriority.onScreen,
      scope: scope,
      steps: _asItIs,
    );
    final stored = resolved.shortLink ?? typed;
    final parts = <_Part>[];
    final CatalogBatch batch;
    final _Plugins plugins;
    final DateTime at;
    try {
      await _follow(
        stored,
        typed: typed,
        parts: parts,
        visited: {},
        total: await _lock.run(_ledger.total),
        following: following,
        resolved: resolved.url,
      );
      plugins = await _pluginRows();
      (batch, at) = await _lock.run(() => _commitAdd(parts, following));
    } on _OverTotal {
      throw CatalogTooLarge.noRoom(
        system: _sky,
        subject: skyStreamLabelOf(stored),
        limitBytes: kCatalogSystemListingsMaxBytes,
      );
    }
    // The add has landed: from here it returns normally (M2).
    try {
      final repo = await _repoAt(stored);
      if (repo != null) {
        return _viewOf(repo, await _pluginRows(), following: following);
      }
    } on Object catch (error) {
      _warn(
        'SkyStream: ${skyStreamLabelOf(stored)} was added; its view could not '
        'be read back (${error.runtimeType})',
      );
    }
    return _viewOf(
      _added(parts.first, at, batch),
      plugins,
      seen: batch.seenMarked,
      following: following,
    );
  }

  /// Writes what an add fetched, [parts], under the lock, in one write, and
  /// answers its batch, committed, and its time. An add that is cancelled before
  /// its batch is committed, while it waits for the lock or reads what is there,
  /// writes nothing. From then on it lands whole, and returns what it added: a
  /// cancel that comes later takes nothing back, and its caller can say so.
  ///
  /// [parts] begins with the address the person gave. When that changed hands
  /// since it was read, this add is late: the address is [CatalogAlreadyAdded]
  /// when it is active now, and else, removed meanwhile, the add ends as a
  /// cancel does. Another part that changed hands is left as it is now, with
  /// what it lists.
  ///
  /// The repositories it wrote for a collection go into [following].
  Future<(CatalogBatch, DateTime)> _commitAdd(
    List<_Part> parts,
    _Following following,
  ) async {
    final cancelled = ExtensionCancelled(ExtensionId(_sky, parts.first.url));
    if (following.scope.isCancelled) throw cancelled;
    final brought = <String>[];
    final total = await _ledger.total();
    final at = _clock.now();
    final batch = CatalogBatch(_sky, ledger: _ledger);
    final late = <_Part>{};
    final landed = <String, String>{};
    for (final part in parts) {
      final _Part(:url, :own, :fetched, :changed) = part;
      if (late.contains(part.by) ||
          !_ledger.repositoryUnchanged(url, since: part.since)) {
        if (part.by == null) {
          await _refuseActive(url, followed: true);
          throw cancelled;
        }
        late.add(part);
        continue;
      }
      if (await _landedAt(part.at, but: url, since: part.since)
          case final twin?) {
        if (part.by == null) throw _alreadyAdded(twin);
        if (own == null) {
          batch.add(_heldRow(url, at, name: fetched.name, isCollection: false));
        }
        continue;
      }
      if (part.at case final file?) landed[file] = url;
      if (!total.admit(own?.listingLength ?? 0, fetched.length)) {
        throw const _OverTotal();
      }
      if (own == null) {
        batch.add(_newRow(url, fetched, at));
      } else {
        // An active collection too: this add followed it anew.
        batch.setState(url, _active, leadsTo: fetched.leadsTo);
      }
      batch.check(
        _checkOf(url, fetched, at, changed: changed),
        readState: own?.row.state ?? _active,
        readCheckedAt: own == null ? at : own.row.lastCheckedAt,
      );
      if (!fetched.isCollection && own?.row.lastUpdatedAt == null) {
        batch.seen(fetched.packageIds);
      }
      if (part.by != null && !fetched.isCollection) brought.add(url);
    }
    for (final (:url, :name, :isCollection, :by) in following.held) {
      if (late.contains(by)) continue;
      batch.add(_heldRow(url, at, name: name, isCollection: isCollection));
    }
    // The last moment that a cancel holds (6C-13c).
    if (following.scope.isCancelled) throw cancelled;
    await batch.commit(store: _writes(), repositories: _repositories(), at: at);
    _landed.addAll(landed);
    following.brought.addAll(brought);
    return (batch, at);
  }

  /// The repository or collection an add was asked for as its [batch] wrote
  /// it, from what the batch says it wrote: the row it positioned, for a new
  /// one, or its own set active again, with [part]'s check at [at]. Its
  /// times are the store's form, UTC to the millisecond, as [repositories]
  /// reads them back (NR3-1).
  static _Repo _added(_Part part, DateTime at, CatalogBatch batch) {
    final _Part(url: stored, :own, :fetched, :changed) = part;
    final stamp = DateTime.fromMillisecondsSinceEpoch(
      at.millisecondsSinceEpoch,
      isUtc: true,
    );
    final positioned = batch.positioned
        .where((row) => row.url == stored)
        .firstOrNull;
    final row = positioned ?? own?.row ?? _newRow(stored, fetched, at);
    return _Repo(
      ExtensionRepository(
        system: _sky,
        url: stored,
        kind: row.kind,
        state: _active,
        addedAt: own == null ? stamp : row.addedAt,
        name: fetched.name,
        position: row.position,
        enabled: row.enabled,
        lastCheckedAt: stamp,
        lastUpdatedAt: changed ? stamp : own?.row.lastUpdatedAt,
        etag: fetched.etag ?? own?.row.etag,
      ),
      fetched.length,
      SkyStreamListing(
        name: fetched.name,
        declaredIds: fetched.declaredIds,
        recordedId: fetched.recordedId,
        hasManifest: true,
        pluginLists: [for (final list in fetched.lists) list.url],
        repos: fetched.repos,
        lists: fetched.lists,
        leadsTo: fetched.leadsTo,
      ),
    );
  }

  /// Throws [CatalogAlreadyAdded] when [stored] is an active repository, or,
  /// with [followed], an active collection, which any add follows again.
  Future<void> _refuseActive(String stored, {bool followed = false}) async {
    final row = await _rowAt(stored);
    if (row == null ||
        row.state != _active ||
        !followed && row.kind != ExtensionRepository.repositoryKind) {
      return;
    }
    throw _alreadyAdded(row);
  }

  /// The active repository that is read at [leadsTo] too, as [fetched] at [url]
  /// was, under another address, such as the code that leads there; null for
  /// none. Two rows of it would be two sources of each of its extensions, and
  /// what is installed from one would lose its settings to the other as that one
  /// goes.
  ///
  /// Where an address leads decides, and nothing that a repository says of
  /// itself, which another can say as well. Its name only spares the look-ups
  /// of all others: one that was renamed since its last check isn't found.
  ///
  /// One whose code nobody can look up now isn't it: another address of the same
  /// is how a person gets round that. But one whose last check failed is, for it
  /// was read just now, where that one leads.
  Future<ExtensionRepository?> _twinOf(
    String url,
    _Fetched fetched, {
    required String? leadsTo,
    required CallPriority priority,
    required CallScope scope,
    required _Steps steps,
  }) async {
    if (leadsTo == null || fetched.isCollection) return null;
    final there = skyStreamFileKeyOf(leadsTo);
    for (final row in await _repositories().list(_sky)) {
      if (row.url == url ||
          row.state != _active ||
          row.kind != ExtensionRepository.repositoryKind ||
          row.name != fetched.name) {
        continue;
      }
      try {
        final other = await _resolve(
          skyStreamAddressOf(row.url),
          row.url,
          priority: priority,
          scope: scope,
          steps: steps,
        );
        if (skyStreamFileKeyOf(other.url) == there) return row;
      } on CatalogError {
        continue;
      }
    }
    return null;
  }

  /// The repositories that were added since the app started, by the files they
  /// were read from ([_fileOf]). An address can hold a key: none is logged.
  final Map<String, String> _landed = {};

  /// The file that [fetched] was read from, where the address [leadsTo]; null for
  /// a collection.
  static String? _fileOf(_Fetched fetched, String? leadsTo) =>
      leadsTo == null || fetched.isCollection
      ? null
      : skyStreamFileKeyOf(leadsTo);

  /// The active repository, under another address than [but], that was added from
  /// [file] after the ledger's moment [since], while this one was looked up:
  /// neither could see the other then, as [_twinOf] looks before the lock. What
  /// was there before is for that one to judge, which knows whether its address
  /// still leads there. It asks the network nothing.
  Future<ExtensionRepository?> _landedAt(
    String? file, {
    required String but,
    required int since,
  }) async {
    final url = _landed[file];
    if (url == null ||
        url == but ||
        _ledger.repositoryUnchanged(url, since: since)) {
      return null;
    }
    final row = await _rowAt(url);
    return row?.state == _active ? row : null;
  }

  /// The row of [url], which a collection lists and which is there, or was
  /// removed, under another address: as one that a person removed, for no
  /// collection brings such a one back. Without it the next check would, as soon
  /// as the person has removed the one that is there.
  static ExtensionRepository _heldRow(
    String url,
    DateTime at, {
    required String name,
    required bool isCollection,
  }) => ExtensionRepository(
    system: _sky,
    url: url,
    kind: isCollection
        ? ExtensionRepository.collectionKind
        : ExtensionRepository.repositoryKind,
    state: _removed,
    addedAt: at,
    name: name,
  );

  static CatalogAlreadyAdded _alreadyAdded(ExtensionRepository row) =>
      CatalogAlreadyAdded(
        system: _sky,
        subject: skyStreamLabelOf(row.url),
        url: row.url,
        name: row.name,
      );

  /// One address of a person's add, [stored]: fetched afresh, holding no lock,
  /// into [parts], and, for a collection, each address it lists followed in
  /// turn, [by] it. One in [visited] is not asked again.
  ///
  /// The person's own is [typed] as they gave it. When its file is none of
  /// SkyStream's, it is told by the system it belongs to, where that is known
  /// (plan 6C-R4); whose a listed one is, nobody asked.
  ///
  /// Each listing goes into [total], the system's stored listings as the add
  /// adds them up, in place of its row's (Ruling 2H-79 (d)). One that would
  /// grow the system past [kCatalogSystemListingsMaxBytes] throws
  /// [_OverTotal], at once, a listed repository's too: the add writes
  /// nothing, and holds no more than fits. The commit adds them up again, from
  /// what is stored then.
  Future<void> _follow(
    String stored, {
    required List<_Part> parts,
    required Set<String> visited,
    required CatalogListingsTotal total,
    required _Following following,
    String? typed,
    String? resolved,
    _Part? by,
  }) async {
    if (!visited.add(stored)) return;
    final scope = following.scope;
    final since = _ledger.moment;
    var own = await _repoAt(stored);
    if (own != null && own.isActive && own.isRepository) {
      // A listed one is there, as asked; the person's own is no new one.
      if (by != null) return;
      throw _alreadyAdded(own.row);
    }
    final files = typed == null ? null : AddedFiles();
    String? leadsTo;
    final _Fetched fetched;
    try {
      fetched = await _fetchListing(
        stored,
        resolved: resolved,
        priority: CallPriority.onScreen,
        scope: scope,
        steps: _asItIs,
        leadsTo: (address) => leadsTo = address,
        files: files,
      );
    } on CatalogNotARepository catch (error) {
      if (typed == null || files == null) rethrow;
      await refuseByItsSystem(
        error,
        files,
        typed: typed,
        stored: stored,
        scope: scope,
      );
    }
    final twin = await _twinOf(
      stored,
      fetched,
      leadsTo: leadsTo,
      priority: CallPriority.onScreen,
      scope: scope,
      steps: _asItIs,
    );
    if (twin != null && by == null) throw _alreadyAdded(twin);
    // As one that is there at this address; a collection may list one twice too.
    if (by != null &&
        (twin != null ||
            leadsTo != null &&
                !following.ledTo.add(skyStreamFileKeyOf(leadsTo!)))) {
      following.held.add((
        url: stored,
        name: fetched.name,
        isCollection: fetched.isCollection,
        by: by,
      ));
      return;
    }
    // It was removed at the address that this one leads to: it comes back there.
    if ((own, fetched.leadsTo) case (null, final there?)) {
      final row = await _repositories().at(_sky, stored, leadsTo: there);
      if (row != null) own = _Repo(row, 0, null);
    }
    final changed = await _changes(own, fetched);
    if (!total.admit(own?.listingLength ?? 0, fetched.length)) {
      throw const _OverTotal();
    }
    final part = _Part(
      stored,
      own,
      since,
      fetched,
      changed: changed,
      at: _fileOf(fetched, leadsTo),
      by: by,
    );
    parts.add(part);
    following.lists(fetched.repos.length);
    for (final listed in fetched.repos) {
      try {
        await _follow(
          listed,
          parts: parts,
          visited: visited,
          total: total,
          following: following,
          by: part,
        );
      } on CatalogError catch (error) {
        following.skipped.add((
          host: _hostOfLabel(skyStreamHostLabelOf(listed)),
          fault: error.fault,
        ));
        _warn(
          'SkyStream: ${skyStreamLabelOf(listed)}, which a collection lists, '
          'was not added (${error.kind})',
        );
      }
      following.looked();
    }
  }

  /// The host in a [label] of ours; empty where none was read.
  static String _hostOfLabel(String label) {
    final at = label.indexOf(':');
    return at < 0 ? '' : label.substring(at + 1);
  }

  /// Ruling 2H-11's SkyStream removal, under the lock, from the stored rows
  /// and listings alone: it never fetches, so it works offline.
  ///
  /// - **The row** at [url] is set removed, so no pass adds it back. It keeps
  ///   its position and switch, and its stored listing and every etag stored
  ///   with it go in the same write (Ruling 2H-82): the removed row no longer
  ///   counts toward [kCatalogSystemListingsMaxBytes], and no action decodes
  ///   it. What the removal reads of its listing, its known ids and where a
  ///   short code led, it reads before that write. Its address goes, too: a
  ///   hash of it stays, and one of where the code led (plan 6C, 6C-R20).
  /// - **Its plugins** are taken as updates match them (Rulings 2H-5, 2H-11
  ///   and 2H-38 I4(b)): one that kept its address when that is [url]
  ///   (`sameAddress`); one that kept none when its details record one of
  ///   [url]'s known ids, its hash always and the ids its stored listing
  ///   declares, a placeholder id naming none (Ruling 2H-38 M2). Each is
  ///   uninstalled, row first, its failure rows cleared, then its folder
  ///   deleted (Ruling 2H-37's containment); one whose folder will not
  ///   delete keeps none of the others back. But where another active
  ///   repository with a stored listing shares one of those ids, a mirror,
  ///   each moves to the first mirror by position instead, its row and its
  ///   details, unless it is at a mirror already.
  /// - **A plugin whose row only guesses [url]**, which kept no address and
  ///   whose details record none of its ids, stays installed: its guess goes
  ///   (null), and Ruling 2H-5 checks its source again at the next pass.
  /// - **One whose files are missing** is installed as any other (plan
  ///   6C-4): it goes with [url], or moves to a mirror, which the next pass
  ///   fetches it from.
  /// - **What [url] left owed is dropped** (Ruling 2H-51): the `install`
  ///   failure row of each uninstalled row that names [url]. Such a plugin is
  ///   plainly not installed, with no error row; a re-add brings nothing
  ///   back, before or after a relaunch, as in v2.
  /// - **A collection** is left (set removed, its listing dropped alike)
  ///   once the person has removed every repository it brought, by v2's
  ///   rule: one that lists what is gone and keeps nothing else, then the
  ///   ones it leaves, in turn.
  ///
  /// A url with no active row writes nothing. With [planned] it does what that
  /// says or nothing ([CatalogRemovalChanged]).
  @override
  Future<void> removeRepository(String url, {CatalogRemoval? planned}) =>
      _lock.run(() async {
        final state = await _state();
        final removal = _removalOf(state, url);
        if (removal == null) return;
        final told = removal.told;
        if (planned != null && planned != told) {
          throw CatalogRemovalChanged(told);
        }
        final batch = CatalogBatch(_sky, ledger: _ledger)
          ..setState(url, _removed, leadsTo: removal.repo.listing?.leadsTo)
          ..dropListing(url);
        for (final plugin in removal.goes) {
          batch
            ..remove(
              ExtensionPluginRemoval(
                id: plugin.id,
                expectedVersion: plugin.row.installedVersion!,
              ),
            )
            ..clear(plugin.id);
        }
        for (final plugin in removal.moves) {
          final to = removal.to!;
          final details = plugin.detailsJson;
          batch.move(
            ExtensionSourceMove(
              id: plugin.id,
              from: plugin.row.repositoryUrl,
              to: to,
              detailsJson: details == null
                  ? null
                  : await withSkyStreamRepositoryUrl(details, to),
            ),
          );
        }
        for (final plugin in removal.stays) {
          batch.move(
            ExtensionSourceMove(
              id: plugin.id,
              from: plugin.row.repositoryUrl,
              to: null,
            ),
          );
        }
        if (removal.repo.isRepository) {
          for (final row in state.plugins.rows.values) {
            final address = row.repositoryUrl;
            if (row.installed || address == null) continue;
            if (sameAddress(address, url)) {
              batch.clear(row.id, kind: ExtensionFailureKinds.install);
            }
          }
        }
        for (final collection in removal.collections) {
          batch
            ..setState(
              collection,
              _removed,
              leadsTo: state.at(collection)?.listing?.leadsTo,
            )
            ..dropListing(collection);
        }
        final applied = await batch.commit(
          store: _writes(),
          repositories: _repositories(),
          plugins: _plugins(),
          at: _clock.now(),
        );
        for (final id in told.goes) {
          if (applied.removed.contains(id)) await _deleteFolder(id.id);
        }
      });

  @override
  Future<CatalogRemoval?> planRemoval(String url) async =>
      _removalOf(await _state(), url)?.told;

  /// What a removal of the repository or the collection at [url] does to the
  /// installed plugins and the collections of [state], by the rules that
  /// [removeRepository] states: the one place that knows them. Null when none is
  /// active there.
  static _Removal? _removalOf(_State state, String url) {
    final own = state.at(url);
    if (own == null || !own.isActive) return null;
    final removal = _Removal(own, _leftCollections(state, url));
    if (!own.isRepository) return removal;
    final known = {
      for (final id in own.knownIds)
        if (!_isPlaceholder(id)) id,
    };
    final mirrors = [
      for (final repo in state.active)
        if (repo.url != url &&
            repo.isRepository &&
            repo.listing != null &&
            repo.knownIds.any(known.contains))
          repo.url,
    ];
    for (final plugin in state.plugins.installed) {
      final address = plugin.row.repositoryUrl;
      if (!_isOf(own, known, plugin)) {
        if (!plugin.keptAddress &&
            address != null &&
            sameAddress(address, url)) {
          removal.stays.add(plugin);
        }
      } else if (mirrors.isEmpty) {
        removal.goes.add(plugin);
      } else if (address == null ||
          !mirrors.any((mirror) => sameAddress(mirror, address))) {
        removal
          ..moves.add(plugin)
          ..to = mirrors.first;
      }
    }
    return removal;
  }

  /// Whether a removal of [repo], known by [known], takes [plugin]: by the
  /// address it kept, else by the id its details record.
  static bool _isOf(_Repo repo, Set<String> known, _Installed plugin) {
    if (plugin.keptAddress) {
      return sameAddress(plugin.row.repositoryUrl!, repo.url);
    }
    return known.contains(plugin.details.repositoryId);
  }

  /// The collections a removal of [url] leaves, by v2's rule
  /// (`_rememberRemoval`): one that lists something gone and nothing kept,
  /// an active repository or a collection still followed; then, with those
  /// gone, the ones they leave, in turn.
  static Set<String> _leftCollections(_State state, String url) {
    final saved = {
      for (final repo in state.active)
        if (repo.isRepository && repo.url != url) repo.url,
    };
    final followed = {
      for (final repo in state.active)
        if (repo.isCollection && repo.url != url)
          repo.url: repo.listing?.repos ?? const <String>[],
    };
    final left = <String>{};
    var gone = {url};
    while (gone.isNotEmpty) {
      final now = {
        for (final MapEntry(key: collection, value: listed) in followed.entries)
          if (!left.contains(collection) &&
              listed.any(gone.contains) &&
              !listed.any(
                (entry) =>
                    saved.contains(entry) ||
                    (followed.containsKey(entry) && !left.contains(entry)),
              ))
            collection,
      };
      left.addAll(now);
      gone = now;
    }
    return left;
  }

  /// Puts the repositories and collections in the order of [urls], their
  /// stored addresses, under the lock.
  @override
  Future<void> reorderRepositories(List<String> urls) =>
      _lock.run(() => _repositories().reorder(_sky, urls));

  /// Installs [plugin], or updates it, from the repository at
  /// [repositoryUrl], as its stored listing lists it at its highest version.
  ///
  /// - **An install of the installed version from the same repository** is
  ///   a no-op: nothing is sent, and nothing written. But one whose files are
  ///   missing, or whose details can't be read ([isInstallDamaged]), is fetched
  ///   again: that is its Retry.
  /// - **A package whose folder would be another installed plugin's** on a
  ///   case-insensitive volume or by Win32's trimming ([_folderKey]) is
  ///   [CatalogNameClash], before anything is sent and again at the commit
  ///   (Ruling 2H-39 I4).
  /// - **Otherwise** its archive is downloaded at `CallPriority.onScreen`
  ///   under [scope], capped at [kSkyArchiveMaxBytes], and unpacked into a
  ///   staging folder of its own, with its `meta.json` (Ruling 2H-2), both
  ///   in the unpack's worker ([unpackSkyArchive]), outside the lock. Then,
  ///   under the lock, one write records the listing's version (Ruling
  ///   2H-4), the repository's address and the details, and clears its
  ///   `install`, `update` and `load` failure rows, while the commit swaps
  ///   the folder in ([_land]).
  ///
  /// It ends normally only when the plugin stands installed from the repository
  /// that was asked for, or the person took that back meanwhile: uninstalled the
  /// plugin, or removed that repository, though they added it again (Ruling
  /// 2H-38 I2). Then its staging is deleted, and nothing is written; that its
  /// download failed, or that the repository isn't there to list it, is no
  /// failure then. While it was fetched (plan 6C-3):
  /// - **an install or an update from the same repository** that was faster, a
  ///   pass's or the person's, stays, and this one's is dropped;
  /// - **a pass's from another repository** gives way: this one goes over it,
  ///   at the same version too, so that the code that runs is the one that was
  ///   asked for;
  /// - **the person's from another repository, asked for later,** holds when it
  ///   was faster: this one is given up, as by a cancel, with
  ///   `ExtensionCancelled`;
  /// - a pass that checked the repository, moved the plugin's source or found
  ///   its files gone, and the removal of the repository it came from before,
  ///   change nothing.
  ///
  /// A plugin the repository does not list is [CatalogNotListed]. It fails
  /// typed, and then deletes its staging and writes nothing: a throw that is
  /// neither a cancel nor a [CatalogError] is [CatalogUnexpected], named by
  /// the plugin's label (Ruling 2H-38). A cancel of [scope] throws
  /// `ExtensionCancelled`.
  @override
  Future<void> install(
    ExtensionId plugin, {
    required String repositoryUrl,
    required CallScope scope,
    Future<void>? turn,
  }) async {
    _ensureOurs(plugin);
    try {
      await _ledger.whileInstalling(
        plugin,
        () => _install(plugin, repositoryUrl, scope, turn),
      );
    } on ExtensionCancelled {
      rethrow;
    } on CatalogError {
      rethrow;
    } on Object catch (error) {
      throw CatalogUnexpected(
        system: _sky,
        subject: plugin.label,
        cause: error,
      );
    }
  }

  Future<void> _install(
    ExtensionId plugin,
    String repositoryUrl,
    CallScope scope,
    Future<void>? turn,
  ) async {
    final wish = ++_wishes;
    final since = _ledger.moment;
    if (turn != null) {
      await turn;
      if (scope.isCancelled) throw ExtensionCancelled(plugin);
      if (_isTakenBack(plugin, repositoryUrl, wish, since: since)) return;
    }
    try {
      await _fetchAndGrant(plugin, repositoryUrl, scope, wish, since: since);
    } on ExtensionCancelled {
      rethrow;
    } on Object {
      // Nobody waits for it any more: that it couldn't be had is no news.
      if (_isTakenBack(plugin, repositoryUrl, wish, since: since)) return;
      rethrow;
    }
  }

  /// Fetches what a person asked for, their [wish] by its number, and installs
  /// it, as [install] says.
  Future<void> _fetchAndGrant(
    ExtensionId plugin,
    String repositoryUrl,
    CallScope scope,
    int wish, {
    required int since,
  }) async {
    // The one listing it needs: the others stay unread.
    final repo = await _repoAt(repositoryUrl);
    final row = await _plugins().get(plugin);
    final entry = repo != null && repo.isActive && repo.isRepository
        ? _best(repo.listing?.entries ?? const [], plugin.id)
        : null;
    if (entry == null || !isSkyStreamPackageName(plugin.id)) {
      throw CatalogNotListed(system: _sky, subject: plugin.label);
    }
    final version = '${entry.version}';
    final from = row?.repositoryUrl;
    if (row?.installedVersion == version &&
        !row!.filesMissing &&
        from != null &&
        sameAddress(from, repositoryUrl) &&
        !await isInstallDamaged(_failures(), plugin)) {
      return;
    }
    _refuseClash(plugin, await _plugins().installed(_sky));
    final download = _Download(
      plugin,
      row,
      entry,
      (url: repositoryUrl, since: since),
      repo!.listing!.recordedId,
      _Why.update,
      since: since,
    );
    final staged = await _stage(
      download,
      priority: CallPriority.onScreen,
      scope: scope,
    );
    try {
      await _lock.run(() async {
        if (scope.isCancelled) throw ExtensionCancelled(plugin);
        await _grant(staged, wish);
      });
    } finally {
      await _letGo(staged);
    }
  }

  /// Installs what a person asked for, [staged], their [wish] by its number,
  /// under the lock, over the plugin's row as it is now; or leaves it, where
  /// that is taken back or granted already, as [install] says.
  Future<void> _grant(_Staged staged, int wish) async {
    final _Download(:id, :source, :since) = staged.download;
    if (_isTakenBack(id, source.url, wish, since: since) ||
        !(await _activeRepositories()).contains(source.url)) {
      return;
    }
    final now = await _plugins().get(id);
    final from = _ledger.installedFrom(id, since: since);
    if (from != null &&
        sameAddress(from, source.url) &&
        (now?.usable ?? false) &&
        await _hasFiles(id) &&
        !await isInstallDamaged(_failures(), id)) {
      return;
    }
    if (!await _put(staged, over: now, byItself: false)) {
      throw StateError('the install was not written');
    }
    _granted[id] = wish;
  }

  /// Whether the person took their [wish] for [id] from the repository at [url]
  /// back [since] they made it: uninstalled it, or removed the repository. When
  /// what they asked for later from another one stands, this throws
  /// [ExtensionCancelled].
  bool _isTakenBack(
    ExtensionId id,
    String url,
    int wish, {
    required int since,
  }) {
    if (_ledger.uninstalled(id, since: since) ||
        !_ledger.repositoryUnchanged(url, since: since)) {
      return true;
    }
    final from = _ledger.installedFrom(id, since: since);
    final isFromThere = from != null && sameAddress(from, url);
    if (!isFromThere && (_granted[id] ?? 0) > wish) {
      throw ExtensionCancelled(id);
    }
    return false;
  }

  /// Whether the files of [id] are where they belong, as far as anybody can
  /// tell: they may have gone since the last look, which passes over an
  /// extension that is being installed.
  Future<bool> _hasFiles(ExtensionId id) async =>
      !(await _SkyStreamFiles._filesAreMissing(_folderOf(id.id)) ?? false);

  /// Installs what a pass fetched, [staged], under the lock, where it still
  /// stands ([_stands]) and the plugin's row is the one it was planned on;
  /// answers whether it did.
  Future<bool> _land(_Staged staged) async {
    final download = staged.download;
    if (!await _stands(download)) return false;
    final now = await _plugins().get(download.id);
    return download.holds(now) && await _put(staged, over: now, byItself: true);
  }

  /// Installs what [staged] holds over the plugin's row as it is, [over], under
  /// the lock, in one write that clears the plugin's failures; answers whether
  /// it was written. A plugin whose folder would be another installed plugin's
  /// is [CatalogNameClash] (Ruling 2H-39 I4).
  ///
  /// It is the one place that says whose a plugin's settings are (plan 6C,
  /// 6C-13): the address the code comes from. Those of another address are set
  /// aside before its files are touched (`ExtensionDataStore.replacing`),
  /// whoever installs, so that no way in needs to ask for it.
  ///
  /// [byItself] is a pass's, and not what a person asked for: its person is told
  /// once when the source is another one by it (6C-13c).
  Future<bool> _put(
    _Staged staged, {
    required ExtensionPluginRecord? over,
    required bool byItself,
  }) async {
    final id = staged.download.id;
    _refuseClash(id, await _plugins().installed(_sky));
    final batch = CatalogBatch(_sky, ledger: _ledger)
      ..install(
        staged.installOver(over, byItself: byItself),
        staged: staged.folder,
        live: _folderOf(id.id),
      );
    for (final kind in const [
      ExtensionFailureKinds.install,
      ExtensionFailureKinds.update,
      ExtensionFailureKinds.load,
    ]) {
      // Its files are written afresh (Ruling 2H-13).
      batch.clear(id, kind: kind);
    }
    final applied = await _data().replacing(
      id,
      repositoryUrl: staged.download.source.url,
      install: () => batch.commit(
        store: _writes(),
        repositories: _repositories(),
        plugins: _plugins(),
        at: _clock.now(),
      ),
      isWritten: (applied) => applied.installed.contains(id),
      files: () => _codeFrom(id),
    );
    return applied.installed.contains(id);
  }

  /// Whether a pass's [download] is still wanted: its repository is active, and
  /// nobody removed it since, though it was added again (Ruling 2H-38 I2);
  /// nobody installed, updated or uninstalled the plugin since; a repair's files
  /// are still missing, and a retry's `install` row is still there (Ruling 2H-38
  /// I3). It is asked before a pass's fetch, and, for certain, under the lock.
  Future<bool> _stands(_Download download) async {
    final _Download(:id, :source, :since, :why) = download;
    if (!_ledger.repositoryUnchanged(source.url, since: source.since) ||
        !_ledger.extensionUnchanged(id, since: since) ||
        !(await _activeRepositories()).contains(source.url)) {
      return false;
    }
    return switch (why) {
      _Why.update => true,
      _Why.repair => (await _plugins().get(id))?.filesMissing ?? false,
      _Why.retry => (await _failingIds(
        ExtensionFailureKinds.install,
      )).contains(id),
    };
  }

  /// The plugins that have a failure row of [kind].
  Future<Set<ExtensionId>> _failingIds(String kind) async => {
    for (final failure in await _failures().list(system: _sky))
      if (failure.kind == kind) failure.id,
  };

  /// Deletes what [staged] still holds: nothing, once its commit took it.
  Future<void> _letGo(_Staged staged) async {
    await _deleteQuietly(staged.folder);
    _staging.remove(catalogPathKey(staged.folder.path));
  }

  /// Throws [CatalogNameClash] when an installed row of [rows] other than
  /// [plugin]'s own has its folder key ([_folderKey]).
  void _refuseClash(ExtensionId plugin, Iterable<ExtensionPluginRecord> rows) {
    if (_clashes(plugin, rows)) {
      throw CatalogNameClash(system: _sky, subject: plugin.label);
    }
  }

  /// Whether an installed row of [rows] other than [plugin]'s own has its
  /// folder key ([_folderKey]).
  static bool _clashes(
    ExtensionId plugin,
    Iterable<ExtensionPluginRecord> rows,
  ) {
    final key = _folderKey(plugin.id);
    return rows.any(
      (row) =>
          row.id != plugin && row.installed && _folderKey(row.id.id) == key,
    );
  }

  /// The stored addresses of the active repositories, as they are now.
  Future<Set<String>> _activeRepositories() async => {
    for (final row in await _repositories().list(_sky))
      if (row.state == _active &&
          row.kind == ExtensionRepository.repositoryKind)
        row.url,
  };

  /// Uninstalls [plugin], under the lock: its row first, in one write that
  /// clears all its failure rows, then its folder, where Ruling 2H-37's
  /// containment finds it. A row already uninstalled has its folder deleted
  /// too: the person asked (Ruling 2H-44 (b)). An install of it under way is
  /// dropped, installed before or not: the later wish holds (plan 6C-3). Its
  /// data stays: a screen offers [removeData] after an uninstall (Ruling
  /// 2H-17).
  @override
  Future<void> uninstall(ExtensionId plugin) => _lock.run(() async {
    _ensureOurs(plugin);
    final row = await _plugins().get(plugin);
    final version = row?.installedVersion;
    final batch = CatalogBatch(_sky, ledger: _ledger)..clear(plugin);
    if (version != null) {
      batch.remove(
        ExtensionPluginRemoval(id: plugin, expectedVersion: version),
      );
    }
    final applied = await batch.commit(
      store: _writes(),
      repositories: _repositories(),
      plugins: _plugins(),
      at: _clock.now(),
    );
    _ledger.extensionUninstalled(plugin);
    if (row != null && (version == null || applied.removed.contains(plugin))) {
      await _deleteFolder(plugin.id);
    }
  });

  /// Whether [plugin] left a setting, something in its own storage, or an
  /// address of the person's, in use or set aside for whatever repository. Its
  /// list of providers, and the mark that goes with it, the app wrote there:
  /// they are no reason to ask anybody.
  @override
  Future<bool> keepsData(ExtensionId plugin) {
    _ensureOurs(plugin);
    return _data().keepsSettingsOf(plugin.id);
  }

  /// As [keepsData], but for what belongs to a repository that is still
  /// followed: a person who changed the source was told that it comes back with
  /// that one. When that one goes too, it is among what the removal leaves: nobody
  /// would offer it otherwise. It is one reading of the repositories, one of what
  /// is stored, and one of the rows after the removal, or where there is such a
  /// one.
  @override
  Future<Set<ExtensionId>> leavingData(
    Iterable<ExtensionId> plugins, {
    String? goesWith,
  }) async {
    plugins.forEach(_ensureOurs);
    var asked = plugins.toSet();
    if (goesWith == null) {
      asked = await _gone(asked);
    } else {
      final others = {
        for (final name in await _data().ofRepository(goesWith))
          ExtensionId(_sky, name),
      }.difference(asked);
      asked.addAll(await _gone(others));
    }
    if (asked.isEmpty) return const {};
    final stored = await _data().keepingSettings(
      asked.map((id) => id.id),
      butFor: await _followed(but: goesWith),
    );
    return {
      for (final id in asked)
        if (stored.contains(id.id)) id,
    };
  }

  /// Those of [plugins] that are neither installed nor being installed.
  Future<Set<ExtensionId>> _gone(Set<ExtensionId> plugins) async {
    if (plugins.isEmpty) return const {};
    final there = {
      for (final row in await _plugins().list(_sky))
        if (row.installed) row.id,
    };
    return {
      for (final id in plugins)
        if (!there.contains(id) && !_ledger.isInstalling(id)) id,
    };
  }

  /// The addresses of the active repositories, without the row at [but], a stored
  /// address: another spelling of it can have a row of its own, which stays.
  Future<Set<String>> _followed({String? but}) async =>
      (await _activeRepositories())..remove(but);

  /// Whether [plugin] is installed, or a person's install of it is under way:
  /// that one fetches outside the lock, and its row comes last.
  Future<bool> _isThere(ExtensionId plugin) async =>
      _ledger.isInstalling(plugin) ||
      ((await _plugins().get(plugin))?.installed ?? false);

  /// Deletes everything [plugin] kept, under the lock: its settings, its
  /// passwords among them, and its storage, the address it was given, and all
  /// that is set aside of them, for whatever repository
  /// (`ExtensionDataStore.removeSettingsOf`). It throws a [StateError] while the
  /// plugin is there ([_isThere]): a screen offers it after an uninstall (Ruling
  /// 2H-17).
  @override
  Future<void> removeData(ExtensionId plugin) => _lock.run(() async {
    _ensureOurs(plugin);
    if (await _isThere(plugin)) {
      throw StateError('the plugin is installed: uninstall it first');
    }
    await _data().removeSettingsOf(plugin.id);
  });

  @override
  Future<bool> removeLeftData(ExtensionId plugin) => _lock.run(() async {
    _ensureOurs(plugin);
    if (await _isThere(plugin)) return false;
    await _data().removeSettingsOf(plugin.id, butFor: await _followed());
    return true;
  });

  @override
  Future<({String? code, String? home, List<String> of})> keptFrom(
    ExtensionId plugin,
  ) async {
    _ensureOurs(plugin);
    // A person is about to be told whose they are.
    await _data().settle(plugin, files: () => _codeFrom(plugin));
    return _data().keptOf(plugin);
  }

  @override
  Future<bool> useKept(
    ExtensionId plugin,
    String address, {
    required String? code,
  }) => _lock.run(() async {
    _ensureOurs(plugin);
    final row = await _plugins().get(plugin);
    if (!(row?.installed ?? false)) return false;
    // No install comes in between: they wait for the lock.
    return _data().useKept(plugin, address, code: code);
  });

  /// Switches [plugin] on or off: its row's switch, under the lock. The join
  /// registers it or not (Ruling 2H-1).
  @override
  Future<void> setEnabled(ExtensionId plugin, bool enabled) => _lock.run(() {
    _ensureOurs(plugin);
    return _plugins().setEnabled(plugin, enabled);
  });

  /// Stamps every package the stored listing of [repositoryUrl] lists seen,
  /// under the lock (Ruling 2H-14).
  @override
  Future<void> markSeen(String repositoryUrl) => _lock.run(() async {
    final repo = await _repoAt(repositoryUrl);
    final ids = {
      for (final entry in repo?.listing?.entries ?? const <SkyStreamEntry>[])
        entry.id,
    };
    if (ids.isEmpty) return;
    await _writes().apply(
      ExtensionCatalogWrite(system: _sky, at: _clock.now(), seen: [...ids]),
    );
  });

  /// SkyStream's part of [pass], as far as its [CatalogPass.reach] says
  /// (Rulings 2H-5, 2H-8, 2H-10 and 2H-19; plan 6C-3):
  /// 1. **the look at the files** ([_reconcile]), whatever the reach and the
  ///    link: it sends nothing, so [CatalogPass.beforeStep] isn't asked;
  /// 2. **each active collection**, its listing fetched again, conditional
  ///    on its etag;
  /// 3. **each active repository**, its manifest, then each plugin list with
  ///    its own etag (a 304 on the manifest still checks the lists; a list
  ///    that fails keeps its stored plugins and etag; the check fails only
  ///    when every list fails); then **each address a collection newly
  ///    lists**, one with no row at all (a removed one is never brought
  ///    back), with a visited set against cycles, added quietly;
  /// 4. **the pins** of Ruling 2H-5, and an `update` failure cleared where
  ///    nothing newer is offered any more (R13), in one write;
  /// 5. **one download per update** (the highest version above the
  ///    installed one, from the plugin's own repository), **per repaired
  ///    row**, and, with [CatalogPass.retryFailed], **per plugin with an
  ///    `install` row** its repository lists.
  ///
  /// Each fetch, a short link's spelling, a manifest, a plugin list or an
  /// archive, is a step of its own, after `beforeStep`, so the scheduler's run
  /// limit bounds one fetch (Ruling 2H-76), and holds no lock. Each check, each
  /// repository a collection brings and each install is written by itself, once
  /// it is fetched, under the lock, where it still stands: nobody removed its
  /// repository since, though it was added again, or its plugin, or installed
  /// it (Ruling 2H-38 I2 and I3). What doesn't stand is dropped, without a word
  /// and without a failure.
  ///
  /// **One repository** ([CatalogReachOne]) goes through the same for itself
  /// and the plugins that come from it alone: a plugin whose repository is
  /// known by its id is moved to this one only when no other active one may be
  /// meant, by what is stored of them. **The unread lists**
  /// ([CatalogReachUnread]) are read, in the look's and step 3's way, and
  /// nothing follows from them.
  ///
  /// One repository's failure goes in its check, `lastError`, and the pass
  /// goes on. A failed download writes an `update` row (an `install` row for
  /// a repair or a retry); a success clears its `install`, `update` and
  /// `load` rows. The report tells what was written alone. When `beforeStep`
  /// answers false, or a step ends `ExtensionCancelled`, or the pass is
  /// cancelled while a write waits for the lock, the pass is given up there:
  /// what it staged is deleted, and nothing more is written.
  @override
  Future<CatalogSystemReport> update(CatalogPass pass) =>
      CatalogPassRun.of(pass, _sky, (on) => _update(_Run(on)));

  Future<void> _update(_Run run) async {
    final on = run.on..beforeCommit();
    debugSkyStreamListingsHeld = null;
    await _lock.run(() => _reconcile(alone: on.pass.reach is! CatalogReachAll));
    final rows = await _repositories().list(_sky);
    run
      ..visited.addAll([for (final row in rows) row.url])
      ..removed = RemovedRepositories(rows);
    Iterable<String> activeOf(String kind) => rows
        .where((row) => row.state == _active && row.kind == kind)
        .map((row) => row.url);
    final active = [
      ...activeOf(ExtensionRepository.collectionKind),
      ...activeOf(ExtensionRepository.repositoryKind),
    ];
    final Queue<String> asked;
    switch (on.pass.reach) {
      case final CatalogReachUnread reach:
        return on.eachUnread(reach, _repositories(), (url) => _check(url, run));
      case CatalogReachOne(:final url):
        asked = Queue.of(active.where((one) => one == url));
      case CatalogReachAll():
        asked = Queue.of(active);
    }
    on.begin(asked.length);
    while (asked.isNotEmpty || run.listed.isNotEmpty) {
      await (asked.isNotEmpty
          ? _check(asked.removeFirst(), run)
          : _addListed(run.listed.removeFirst(), run));
      on.checkedOne(left: asked.length + run.listed.length);
    }
    final plan = await _plan(run);
    await _writePlan(plan, run);
    for (final download in plan.downloads) {
      await _bring(download, run);
    }
  }

  /// Checks the active repository or collection stored at [url] for [run]: its
  /// listing fetched again, conditional on its etags, then the check written,
  /// under the lock, unless the repository changed hands meanwhile. A failure
  /// is the check's error, a listing that would grow the system's past their
  /// total among them ([_admit]). A collection's newly listed addresses, those
  /// with no row, are queued.
  Future<void> _check(String url, _Run run) async {
    final on = run.on;
    final since = _ledger.moment;
    final repo = await _repoAt(url);
    if (repo == null || !repo.isActive) return;
    Set<String>? declaredIds;
    _Fetched? fetched;
    CatalogError? error;
    var changed = false;
    try {
      final got = await _fetchListing(
        url,
        row: repo,
        priority: on.priority,
        scope: on.scope,
        steps: _passSteps(on),
        declared: (ids) => declaredIds = ids,
      );
      if (got.isCollection != repo.isCollection) {
        throw CatalogNotARepository(
          system: _sky,
          subject: got.label,
          cause: repo.isCollection
              ? 'it lists plugins, where it listed repositories'
              : 'it lists repositories, where it listed plugins',
          code: CatalogFaultCode.changedKind,
        );
      }
      changed = await _changes(repo, got);
      fetched = changed ? got : got.withoutListing;
    } on CatalogError catch (caught) {
      error = caught;
    }
    final written = await _lock.run(
      () => _writeCheck(repo, since, on, fetched, error, changed: changed),
    );
    if (written == null) return;
    final (kept, failure) = written;
    run.steps[url] = _Step(
      repo.row,
      since,
      kept,
      declaredIds: declaredIds,
      storedIds: repo.knownIds,
    );
    on.wrote(failure);
    if (kept == null || on.pass.reach is CatalogReachUnread) return;
    for (final listed in kept.repos) {
      if (run.isNews(listed)) {
        run.listed.add((
          url: listed,
          by: url,
          since: since,
          name: catalogNewsName(kept.name, url),
        ));
      }
    }
    await _addNews(repo, kept, on);
  }

  /// Writes the check of [repo], read at the ledger's moment [since], under the
  /// lock: what it [fetched], another listing than the one stored when it
  /// [changed], or its [error]. Answers what the check came to, without its
  /// text; null when it was dropped, for the repository changed hands since, or
  /// was checked by somebody else.
  Future<(_Fetched?, CatalogError?)?> _writeCheck(
    _Repo repo,
    int since,
    CatalogPassRun on,
    _Fetched? fetched,
    CatalogError? error, {
    required bool changed,
  }) async {
    on.beforeCommit();
    if (!_ledger.repositoryUnchanged(repo.url, since: since)) return null;
    if (fetched != null && fetched.length > repo.listingLength) {
      try {
        _admit(await _ledger.total(), repo.listingLength, fetched);
      } on CatalogError catch (noRoom) {
        fetched = null;
        error = noRoom;
      }
    }
    _noteHeld(fetched);
    final at = _clock.now();
    final batch = CatalogBatch(_sky, ledger: _ledger)
      ..check(
        fetched == null
            ? ExtensionRepositoryCheck(
                url: repo.url,
                at: at,
                error: error!.stored,
              )
            : _checkOf(repo.url, fetched, at, changed: changed),
        readState: repo.row.state,
        readCheckedAt: repo.row.lastCheckedAt,
      );
    if (fetched != null && !fetched.isCollection && repo.firstLook) {
      batch.seen(fetched.packageIds);
    }
    await batch.commit(store: _writes(), repositories: _repositories(), at: at);
    return batch.checked.contains(repo.url)
        ? (fetched?.withoutListing, error)
        : null;
  }

  /// Adds to [on]'s report the plugins that [repo], just checked, lists for the
  /// first time in [fetched]: none on a first look, none that is installed or
  /// was seen.
  Future<void> _addNews(_Repo repo, _Fetched fetched, CatalogPassRun on) async {
    if (repo.firstLook || fetched.isCollection) return;
    final before = repo.listing?.packages ?? const <String>{};
    final listed = <String, SkyStreamEntry>{};
    for (final entry in fetched.entries) {
      if (before.contains(entry.packageName)) continue;
      listed.putIfAbsent(entry.packageName, () => entry);
    }
    if (listed.isEmpty) return;
    final rows = {for (final row in await _plugins().list(_sky)) row.id: row};
    final names = [
      for (final entry in listed.values)
        if (rows[entry.id] case final row
            when !(row?.installed ?? false) && row?.seenAt == null)
          entry.name,
    ];
    if (names.isEmpty) return;
    (on.newPlugins[catalogNewsName(fetched.name, repo.url)] ??= []).addAll(
      names,
    );
  }

  /// Fetches an address a collection newly lists for [run], and adds it
  /// quietly, under the lock, named after the collection, while that is as it
  /// was read and the address has no row. One that fails is left out, tried
  /// again by the next pass, and warned of by its label; so is one whose
  /// listing would grow the system's past their total ([_admit]).
  Future<void> _addListed(_Listed next, _Run run) async {
    final on = run.on;
    final url = next.url;
    if (!_ledger.repositoryUnchanged(next.by, since: next.since)) return;
    final began = _ledger.moment;
    try {
      String? leadsTo;
      final fetched = await _fetchListing(
        url,
        priority: on.priority,
        scope: on.scope,
        steps: _passSteps(on),
        leadsTo: (address) => leadsTo = address,
      );
      // Under another address it is there, whoever added it.
      final twin = await _twinOf(
        url,
        fetched,
        leadsTo: leadsTo,
        priority: on.priority,
        scope: on.scope,
        steps: _passSteps(on),
      );
      final since = await _lock.run(() async {
        on.beforeCommit();
        if (!_ledger.repositoryUnchanged(next.by, since: next.since) ||
            await _rowAt(url) != null) {
          return null;
        }
        // Nor does a code bring back what was removed where it leads.
        final there = fetched.leadsTo;
        final file = _fileOf(fetched, leadsTo);
        if (twin != null ||
            await _landedAt(file, but: url, since: began) != null ||
            there != null &&
                await _repositories().at(_sky, url, leadsTo: there) != null) {
          final at = _clock.now();
          final batch = CatalogBatch(_sky, ledger: _ledger)
            ..add(
              _heldRow(
                url,
                at,
                name: fetched.name,
                isCollection: fetched.isCollection,
              ),
            );
          await batch.commit(
            store: _writes(),
            repositories: _repositories(),
            at: at,
          );
          return null;
        }
        _admit(await _ledger.total(), 0, fetched);
        _noteHeld(fetched);
        final at = _clock.now();
        final batch = CatalogBatch(_sky, ledger: _ledger)
          ..add(_newRow(url, fetched, at))
          ..check(
            _checkOf(url, fetched, at, changed: true),
            readState: _active,
            readCheckedAt: at,
          );
        if (!fetched.isCollection) batch.seen(fetched.packageIds);
        final applied = await batch.commit(
          store: _writes(),
          repositories: _repositories(),
          at: at,
        );
        if (!applied.added.contains(url)) return null;
        if (file != null) _landed[file] = url;
        return _ledger.moment;
      });
      if (since == null) return;
      run.added.add(url);
      var isWhatCame = true;
      for (final listed
          in fetched.isCollection ? fetched.repos : const <String>[]) {
        if (!run.isNews(listed)) continue;
        isWhatCame = false;
        run.listed.add((
          url: listed,
          by: url,
          since: since,
          name: catalogNewsName(fetched.name, url),
        ));
      }
      // Of a collection, what it brings is told, unless all of that is here.
      if (isWhatCame) {
        (on.addedRepositories[next.name] ??= []).add(fetched.name);
      }
    } on CatalogError catch (error) {
      _warn(
        'SkyStream: ${skyStreamLabelOf(url)}, which a collection lists, '
        'was not added (${error.kind})',
      );
    }
  }

  /// Notes for the tests how long a listing [fetched], about to be written, is.
  static void _noteHeld(_Fetched? fetched) {
    final length = fetched?.listing?.length ?? 0;
    if (length > (debugSkyStreamListingsHeld ?? -1)) {
      debugSkyStreamListingsHeld = length;
    }
  }

  /// Ruling 2H-5's pins, and one download per plugin: what [run]'s checks make
  /// of the installed plugins and, for a pass that retries them, of those whose
  /// install failed. A repository goes by its check on this pass; one this pass
  /// didn't check, or that changed hands since, by its row as it is now.
  Future<_Planned> _plan(_Run run) async {
    final since = _ledger.moment;
    final moves = <_Move>[];
    final current = <ExtensionId>[];
    final downloads = <ExtensionId, _Download>{};
    _Planned planned() => (
      since: since,
      moves: moves,
      current: current,
      downloads: [...downloads.values],
    );
    final only = switch (run.on.pass.reach) {
      CatalogReachOne(:final url) => url,
      _ => null,
    };
    if (only != null && (run.steps[only]?.fetched?.isCollection ?? true)) {
      // It could not be read, or is a collection: nothing comes from it.
      return planned();
    }
    final plugins = await _pluginRows();
    final repos = <({ExtensionRepository row, _Step? step})>[
      for (final row in await _repositories().list(_sky))
        if (row.state == _active &&
            row.kind == ExtensionRepository.repositoryKind &&
            !run.added.contains(row.url))
          (
            row: row,
            step: switch (run.steps[row.url]) {
              final step?
                  when _ledger.repositoryUnchanged(
                    row.url,
                    since: step.since,
                  ) =>
                step,
              _ => null,
            },
          ),
    ];
    // The repositories at [address], those this pass read, and whether that is
    // all of them.
    (List<_Step>, bool) sourcesAt(String address) {
      final at = repos.where((repo) => sameAddress(repo.row.url, address));
      return (
        [
          for (final (row: _, :step) in at)
            if (step?.fetched != null) step!,
        ],
        at.every((repo) => repo.step?.fetched != null),
      );
    }

    // Each repository's ids, asked for only when a plugin goes by one. Null
    // for one that may be any plugin's claimant: its check failed before its
    // manifest was read and its known ids are its hash alone, or nobody has
    // read its list yet.
    List<Set<String>?>? ids;
    Future<Set<String>?> idsOf(
      ({ExtensionRepository row, _Step? step}) repo,
    ) async {
      final (:row, :step) = repo;
      if (step == null) return (await _repoAt(row.url))?.listing?.declaredIds;
      final known = step.knownIds;
      return step.fetched == null &&
              step.declaredIds == null &&
              known.length == 1 &&
              known.single == skyStreamAddressHash(row.url)
          ? null
          : known;
    }

    // The repositories whose known ids hold [id]: an imported pin's
    // claimants. Null when a repository that may be meant could not be read
    // keeps the pin back.
    Future<List<({ExtensionRepository row, _Step? step})>?> claimantsOf(
      String id,
    ) async {
      final known = ids ??= [for (final repo in repos) await idsOf(repo)];
      if (known.contains(null)) return null;
      final claimants = [
        if (!_isPlaceholder(id))
          for (final (index, repo) in repos.indexed)
            if (known[index]!.contains(id)) repo,
      ];
      final failed = claimants.any(
        (repo) => repo.step != null && repo.step!.fetched == null,
      );
      return failed ? null : claimants;
    }

    for (final plugin in plugins.installed) {
      final List<_Step> sources;
      // Whether every repository it could come from was read on this pass.
      final bool settled;
      ({ExtensionRepository row, _Step? step})? pin;
      if (plugin.keptAddress) {
        final address = plugin.row.repositoryUrl!;
        if (only != null && !sameAddress(only, address)) continue;
        (sources, settled) = sourcesAt(address);
      } else {
        final id = plugin.details.repositoryId;
        if (only != null &&
            (_isPlaceholder(id) || !run.steps[only]!.knownIds.contains(id))) {
          continue;
        }
        final claimants = await claimantsOf(id);
        if (claimants == null) {
          // Left as it is, with no update: v2's "every saved repository
          // loaded".
          continue;
        }
        if (claimants.length == 1) {
          pin = claimants.single;
          final step = pin.step;
          sources = [if (step?.fetched != null) step!];
          settled = sources.isNotEmpty;
        } else {
          if (only != null) continue;
          sources = const [];
          settled = true;
          if (plugin.row.repositoryUrl case final from?) {
            moves.add((
              move: ExtensionSourceMove(id: plugin.id, from: from, to: null),
              to: null,
            ));
          }
        }
      }
      // One whose files are missing takes the highest version offered, its
      // own or a lower one too: it has none to run now.
      final download = plugin.row.filesMissing
          ? _reinstall(
              plugin.id,
              plugin.row,
              sources,
              why: _Why.repair,
              since: since,
            )
          : _updateFor(plugin, sources, since: since);
      if (download != null) {
        // The install records the address it came from.
        downloads[plugin.id] = download;
        continue;
      }
      if (settled) current.add(plugin.id);
      if (pin == null) continue;
      final (:row, :step) = pin;
      if (await _pinTo(plugin, row.url) case final move?) {
        moves.add((
          move: move,
          to: (url: row.url, since: step?.since ?? since),
        ));
      }
    }
    if (run.on.pass.retryFailed) {
      for (final id in await _failingIds(ExtensionFailureKinds.install)) {
        final row = plugins.rows[id];
        final address = row?.repositoryUrl;
        if (downloads.containsKey(id) ||
            row == null ||
            row.installed ||
            address == null ||
            only != null && !sameAddress(only, address)) {
          continue;
        }
        final download = _reinstall(
          id,
          row,
          sourcesAt(address).$1,
          why: _Why.retry,
          since: since,
        );
        if (download != null) downloads[id] = download;
      }
    }
    return planned();
  }

  /// The move of [plugin]'s source to the repository at [url], its claimant:
  /// its row and its details take the address, so it is a kept address from
  /// then on; the folder's meta.json takes it at the plugin's next install. The
  /// person is told once, where its row named another one, or none (6C-13c).
  /// Null when both have it already.
  static Future<ExtensionSourceMove?> _pinTo(
    _Installed plugin,
    String url,
  ) async {
    final from = plugin.row.repositoryUrl;
    final details = plugin.detailsJson;
    final pinned = details == null
        ? null
        : await withSkyStreamRepositoryUrl(details, url);
    if (from == url && pinned == details) return null;
    return ExtensionSourceMove(
      id: plugin.id,
      from: from,
      to: url,
      detailsJson: pinned,
      tellAs: shelfTokenOf(url),
    );
  }

  /// Writes what [plan] needs no download for, under the lock, in one write:
  /// the sources it moves, each while its plugin and the repository it moves to
  /// are as they were read; and the `update` failure of each plugin that
  /// nothing newer is offered to any more, which nothing else would ever clear
  /// (R13). With neither it writes nothing.
  Future<void> _writePlan(_Planned plan, _Run run) => _lock.run(() async {
    run.on.beforeCommit();
    final batch = CatalogBatch(_sky, ledger: _ledger);
    var any = false;
    if (plan.moves.isNotEmpty) {
      final active = await _activeRepositories();
      for (final (:move, :to) in plan.moves) {
        if (!_ledger.extensionUnchanged(move.id, since: plan.since)) continue;
        if (to != null &&
            (!active.contains(to.url) ||
                !_ledger.repositoryUnchanged(to.url, since: to.since))) {
          continue;
        }
        batch.move(move);
        any = true;
      }
    }
    if (plan.current.isNotEmpty) {
      final failing = await _failingIds(ExtensionFailureKinds.update);
      for (final id in plan.current) {
        if (!failing.contains(id) ||
            !_ledger.extensionUnchanged(id, since: plan.since)) {
          continue;
        }
        batch.clear(id, kind: ExtensionFailureKinds.update);
        any = true;
      }
    }
    if (!any) return;
    await batch.commit(
      store: _writes(),
      repositories: _repositories(),
      plugins: _plugins(),
      at: _clock.now(),
    );
  });

  /// Fetches [download] for [run], and installs it by itself, or writes its
  /// failure: each only while it stands ([_stands]). One that nobody waits for
  /// any more is not even fetched. One that would share its folder with
  /// another installed plugin fails unfetched. One whose files can't be put in
  /// place, a folder that something holds say, is its own failure too
  /// ([CatalogPassRun.notCommitted]).
  Future<void> _bring(_Download download, _Run run) async {
    final on = run.on;
    void tell(CatalogItemState state) => on.tell(
      CatalogItemStep(
        id: download.id,
        name: download.entry.name,
        version: '${download.entry.version}',
        state: state,
      ),
    );
    _Staged? staged;
    CatalogError? error;
    try {
      try {
        _refuseClash(download.id, await _plugins().installed(_sky));
        await on.beforeFetch();
        if (!await _stands(download)) return;
        tell(CatalogItemState.updating);
        staged = await _stage(download, priority: on.priority, scope: on.scope);
      } on CatalogError catch (caught) {
        error = caught;
      }
      final landed = await _lock.run(() async {
        on.beforeCommit();
        if (staged != null) {
          try {
            return await _land(staged);
          } on Object catch (caught, stack) {
            error = on.notCommitted(download.id, caught, stack);
          }
        }
        return _writeFailure(download, error!);
      });
      if (!landed) return tell(CatalogItemState.dropped);
      if (error case final error?) {
        on.failures.add(error);
        return tell(CatalogItemState.failed);
      }
      if (download.why == _Why.update) on.updated.add(download.entry.name);
      tell(CatalogItemState.updated);
    } finally {
      if (staged != null) await _letGo(staged);
    }
  }

  /// Writes that a pass's [download] failed with [error], under the lock, while
  /// it stands and its row is as the pass read it; answers whether it did.
  Future<bool> _writeFailure(_Download download, CatalogError error) async {
    if (!await _stands(download) ||
        !download.holds(await _plugins().get(download.id))) {
      return false;
    }
    final batch = CatalogBatch(_sky, ledger: _ledger)
      ..fail(
        ExtensionFailureWrite(
          id: download.id,
          kind: download.why == _Why.update
              ? ExtensionFailureKinds.update
              : ExtensionFailureKinds.install,
          message: error.stored,
        ),
      );
    await batch.commit(
      store: _writes(),
      repositories: _repositories(),
      at: _clock.now(),
    );
    return true;
  }

  /// [plugin]'s update from [sources] (Ruling 2H-4): the highest version
  /// their fetched listings offer for it strictly above the one installed,
  /// or null. Its row was read at the ledger's moment [since].
  _Download? _updateFor(
    _Installed plugin,
    List<_Step> sources, {
    required int since,
  }) {
    final installed = int.tryParse(plugin.row.installedVersion ?? '');
    if (installed == null) return null;
    final offered = _offered(sources, plugin.id.id);
    final version = highestIntAbove(installed, [
      for (final (source: _, :entry) in offered) entry.version,
    ]);
    if (version == null) return null;
    final (:source, :entry) = offered.firstWhere(
      (offer) => offer.entry.version == version,
    );
    return _Download(
      plugin.id,
      plugin.row,
      entry,
      (url: source.row.url, since: source.since),
      source.fetched!.recordedId,
      _Why.update,
      since: since,
    );
  }

  /// The install of [row], not installed or without its files, from
  /// [sources]: the highest version their fetched listings offer for it, which
  /// is the update's when one is offered (Ruling 2H-25), the first offered of
  /// that version; or null. [row] was read at the ledger's moment [since].
  _Download? _reinstall(
    ExtensionId id,
    ExtensionPluginRecord row,
    List<_Step> sources, {
    required _Why why,
    required int since,
  }) {
    ({_Step source, SkyStreamEntry entry})? best;
    for (final offer in _offered(sources, id.id)) {
      if (best == null || offer.entry.version > best.entry.version) {
        best = offer;
      }
    }
    if (best == null) return null;
    final (:source, :entry) = best;
    return _Download(
      id,
      row,
      entry,
      (url: source.row.url, since: source.since),
      source.fetched!.recordedId,
      why,
      since: since,
    );
  }

  /// Every entry [sources]' fetched listings offer for [packageName], in
  /// their order, each with its source.
  static List<({_Step source, SkyStreamEntry entry})> _offered(
    List<_Step> sources,
    String packageName,
  ) => [
    for (final source in sources)
      for (final entry in source.fetched?.entries ?? const <SkyStreamEntry>[])
        if (entry.packageName == packageName) (source: source, entry: entry),
  ];

  /// The highest version [entries] offer for [packageName], the first of
  /// that version; or null.
  static SkyStreamEntry? _best(
    Iterable<SkyStreamEntry> entries,
    String packageName,
  ) {
    SkyStreamEntry? best;
    for (final entry in entries) {
      if (entry.packageName != packageName) continue;
      if (best == null || entry.version > best.version) best = entry;
    }
    return best;
  }

  /// [download]'s archive, fetched at [priority] under [scope], capped at
  /// [kSkyArchiveMaxBytes], unpacked into a staging folder of its own with
  /// its `meta.json` (Ruling 2H-2), both in the unpack's worker: what its
  /// commit installs. It holds no lock. A failure deletes the staging and
  /// throws typed: a throw that is neither a cancel nor a [CatalogError] is
  /// [CatalogUnexpected], named by the label of the address fetched (Ruling
  /// 2H-38).
  Future<_Staged> _stage(
    _Download download, {
    required CallPriority priority,
    required CallScope scope,
  }) async {
    var label = skyStreamHostLabelOf(download.entry.url);
    try {
      final address = skyStreamFetchAddress(
        download.entry.url,
        githubProxy: _githubProxy(),
      );
      final source = _webSource(address);
      label = source.label;
      final answer = await _fetcher.fetch(
        Uri.tryParse(address) ?? Uri(),
        source: source,
        maxBytes: kSkyArchiveMaxBytes,
        priority: priority,
        scope: scope,
        timeout: kCatalogDownloadTimeout,
      );
      if (answer is! CatalogFetched) {
        // No etag was sent: an answer is never 304.
        throw CatalogUnexpected(
          system: _sky,
          subject: source.label,
          cause: StateError('unchanged'),
        );
      }
      final folder = _newStaging(download.id.id);
      try {
        final archive = await unpackSkyArchive(
          answer.body,
          into: folder,
          listedName: download.id.id,
          installed: download.row?.installed ?? false,
          repositoryId: download.recordedId,
          repositoryUrl: download.source.url,
          at: _clock.now(),
        );
        return _Staged(download, archive, folder);
      } on Object {
        await _deleteQuietly(folder);
        _staging.remove(catalogPathKey(folder.path));
        rethrow;
      }
    } on ExtensionCancelled {
      rethrow;
    } on CatalogError {
      rethrow;
    } on Object catch (error) {
      throw CatalogUnexpected(system: _sky, subject: label, cause: error);
    }
  }

  /// The rows an action reads that needs them all: every repository and
  /// collection with what its listing says, and the plugins.
  ///
  /// The listings are read one after another ([_repoAt]), so never two of
  /// their texts are in memory at once (plan 6C-1).
  Future<_State> _state() async {
    final repos = <_Repo>[];
    for (final row in await _repositories().list(_sky)) {
      if (await _repoAt(row.url) case final repo?) repos.add(repo);
    }
    return _State(repos, await _pluginRows());
  }

  /// The plugin rows, and every installed plugin with its details, read in one
  /// `Isolate.run` when they come to 16 KiB or more.
  Future<_Plugins> _pluginRows() async {
    final plugins = await _plugins().list(_sky);
    final installed = await _plugins().installedWithDetails(_sky);
    final details = await readSkyStreamDetails([
      for (final (_, text) in installed) text,
    ]);
    return _Plugins(
      {for (final row in plugins) row.id: row},
      [
        for (final (index, (row, text)) in installed.indexed)
          _Installed(row, text, details[index]),
      ],
    );
  }

  /// The row at [url] as it is now, its listing unread; null when there is
  /// none.
  Future<ExtensionRepository?> _rowAt(String url) =>
      _repositories().at(_sky, url);

  /// The repository or collection at [url] as its row now is, with what its
  /// listing says, the two read together; null when there is no such row. Its
  /// listing's text is let go here. One that will not read is warned of, by
  /// its label, and spoils its own repository alone.
  Future<_Repo?> _repoAt(String url) async {
    final stored = await _repositories().withListing(_sky, url);
    if (stored == null) return null;
    final (:row, :listingJson) = stored;
    if (listingJson == null) return _Repo(row, 0, null);
    final listing = await readSkyStreamRow(
      listingJson,
      url: row.url,
      kind: row.kind,
    );
    if (listing == null) {
      _warn(
        'SkyStream: ${skyStreamLabelOf(row.url)}: its stored listing could not be read',
      );
    }
    return _Repo(row, listingJson.length, listing);
  }

  /// The text of the listing stored for [repo], read now
  /// ([catalogStoredListing]); null when there is none.
  Future<String?> _storedOf(_Repo repo) => catalogStoredListing(
    repo.row,
    repositories: _repositories,
    label: skyStreamLabelOf(repo.url),
  );

  /// Whether [fetched]'s listing is another than the one stored for [own]
  /// (none for a new row). A row that is no longer the one read ([own]) counts
  /// as changed: the write that follows looks at it again, under the lock.
  Future<bool> _changes(_Repo? own, _Fetched fetched) async {
    try {
      return await catalogListingChanged(
        fetched.listing,
        storedLength: own?.listingLength ?? 0,
        stored: () async => own == null ? null : await _storedOf(own),
      );
    } on CatalogUnexpected catch (error) {
      if (error.cause is CatalogRowChanged) return true;
      rethrow;
    }
  }

  /// A new row for [url], of the kind [fetched] is, named by it, checked and
  /// updated at [at].
  static ExtensionRepository _newRow(
    String url,
    _Fetched fetched,
    DateTime at,
  ) => ExtensionRepository(
    system: _sky,
    url: url,
    kind: fetched.isCollection
        ? ExtensionRepository.collectionKind
        : ExtensionRepository.repositoryKind,
    state: _active,
    addedAt: at,
    name: fetched.name,
    lastCheckedAt: at,
    lastUpdatedAt: at,
  );

  /// The check [fetched] makes of [url]: its time, the manifest's etag and
  /// name, and the listing with `lastUpdatedAt` only when the listing
  /// [changed] ([_changes]).
  static ExtensionRepositoryCheck _checkOf(
    String url,
    _Fetched fetched,
    DateTime at, {
    required bool changed,
  }) => ExtensionRepositoryCheck(
    url: url,
    at: at,
    etag: fetched.etag,
    listingJson: changed ? fetched.listing : null,
    name: fetched.name,
    updatedAt: changed ? at : null,
  );

  /// [repo] as a screen shows it, with the packages its listing offers,
  /// from the rows of [plugins], those in [seen] seen since they were read.
  CatalogRepositoryView _viewOf(
    _Repo repo,
    _Plugins plugins, {
    Set<ExtensionId> seen = const {},
    _Following? following,
  }) {
    final offered = <String, SkyStreamEntry>{};
    if (repo.isRepository) {
      for (final entry in repo.listing?.entries ?? const <SkyStreamEntry>[]) {
        final best = offered[entry.packageName];
        if (best == null || entry.version > best.version) {
          offered[entry.packageName] = entry;
        }
      }
    }
    final installed = {
      for (final plugin in plugins.installed) plugin.id: plugin,
    };
    return CatalogRepositoryView(
      url: repo.url,
      kind: repo.row.kind,
      name: repo.row.name ?? repo.listing?.name,
      position: repo.row.position,
      enabled: repo.row.enabled,
      lastCheckedAt: repo.row.lastCheckedAt,
      lastError: repo.row.lastError,
      packages: [
        for (final entry in offered.values)
          _packageOf(
            entry,
            repo,
            plugins.rows[entry.id],
            installed[entry.id],
            seen: seen,
          ),
      ],
      brought: List.unmodifiable(following?.brought ?? const []),
      skipped: List.unmodifiable(following?.skipped ?? const []),
    );
  }

  static CatalogPackageView _packageOf(
    SkyStreamEntry entry,
    _Repo repo,
    ExtensionPluginRecord? row,
    _Installed? installed, {
    required Set<ExtensionId> seen,
  }) {
    final version = int.tryParse(row?.installedVersion ?? '');
    final address = row?.repositoryUrl;
    final fromHere =
        installed != null &&
        installed.keptAddress &&
        address != null &&
        sameAddress(address, repo.url);
    return CatalogPackageView(
      id: entry.id,
      name: entry.name,
      version: '${entry.version}',
      installedVersion: row?.installedVersion,
      enabled: row?.enabled ?? true,
      isNew:
          !(row?.installed ?? false) &&
          row?.seenAt == null &&
          !seen.contains(entry.id),
      updateAvailable: fromHere && version != null && entry.version > version,
    );
  }

  /// The folder of the plugin [packageName], under the plugin root.
  Directory _folderOf(String packageName) =>
      Directory('${_pluginRoot().path}/$packageName');

  /// The source of a fetch of [address], which names its call, its check
  /// and its failure: an id of the address, whose label is its host alone
  /// (Ruling 2H-6). An address that is no web address, as a manifest or a
  /// list may give one with no scheme, is [CatalogNotARepository] here,
  /// unsent, named by its host alone or `skystream`, so its path, which can
  /// hold a key, never reaches a subject, a row or a log line (Ruling 2H-44
  /// (a)). [typed] is [CatalogFetcher.fetch]'s.
  static ExtensionId _webSource(String address, {bool typed = false}) {
    final url = Uri.tryParse(address);
    if (url == null || !isWebAddress(url)) {
      throw CatalogNotARepository(
        system: _sky,
        subject: skyStreamHostLabelOf(address),
        cause: 'the address is no web address',
        code: catalogCodeOfNoAddress(typed: typed),
      );
    }
    return ExtensionId(_sky, address);
  }

  /// The steps of a pass's fetches: each a step of its own, after the pass's
  /// `beforeStep` ([CatalogPassRun.beforeFetch]), so the scheduler's run limit
  /// bounds one fetch (Ruling 2H-76). None holds a lock: a person's action
  /// waits for no fetch (plan 6C-3; Ruling 2H-38 M1 held it for each).
  static _Steps _passSteps(CatalogPassRun on) {
    Future<T> step<T>(Future<T> Function() fetch) async {
      await on.beforeFetch();
      return fetch();
    }

    return step;
  }

  /// A person's add's fetch, made at once.
  static Future<T> _asItIs<T>(Future<T> Function() fetch) => fetch();

  void _ensureOurs(ExtensionId plugin) {
    if (plugin.system != _sky) {
      throw ArgumentError.value(plugin.system, 'plugin', 'not a SkyStream id');
    }
  }

  /// Writes [line] to the log as a warning. A log that throws does no harm.
  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // Nothing more to do.
    }
  }
}
