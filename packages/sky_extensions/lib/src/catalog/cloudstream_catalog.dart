/// CloudStream's catalog (plan 2H-8; Rulings 2H-1, 2H-4, 2H-6, 2H-7, 2H-10,
/// 2H-11, 2H-12, 2H-13, 2H-14, 2H-15, 2H-19, 2H-38, 2H-39 and 2H-45): the
/// person's repositories, the plugins installed from them, the repositories
/// plugins add, the files the runtime lets go of, and CloudStream's step of
/// the update pass.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionCatalogStore,
        ExtensionCatalogWrite,
        ExtensionFailureKinds,
        ExtensionFailureStore,
        ExtensionFailureWrite,
        ExtensionIds,
        ExtensionPluginInstall,
        ExtensionPluginRecord,
        ExtensionPluginRemoval,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryCheck,
        ExtensionRepositoryStore;
import 'package:sky_net/sky_net.dart' show isWebAddress;

import '../cloudstream/cloudstream_plugin_source.dart';
import '../cloudstream/cloudstream_runtime.dart';
import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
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
import 'catalog_versions.dart';
import 'cloudstream_listing.dart';
import 'extension_catalog.dart';
import 'which_system.dart';
import 'load_fault.dart';

part 'cloudstream_fetch.dart';
part 'cloudstream_files.dart';

/// How long the pass's wait for the repositories utility plugins add lasts
/// with none arriving, unless a test gives another (`waitQuiet`).
const Duration _waitQuiet = Duration(seconds: 2);

/// The longest the pass's wait for the repositories utility plugins add
/// lasts, unless a test gives another (`waitMost`).
const Duration _waitMost = Duration(seconds: 30);

/// How long the utility step waits for a plugin's unload: the engine
/// answers it after the plugin's own code, behind any load under way (2F's
/// unload wait, Ruling 2F-31; Ruling 2H-57 I2).
const Duration _unloadBound = Duration(seconds: 10);

/// How a utility plugin's unload ended: answered, outlasting its bound, or
/// given up on the pass's cancel.
enum _Unloaded { done, late, cancelled }

/// How long the longest listing is that the last pass, or the one under way,
/// held as it wrote a check, for tests. It holds one at a time.
@visibleForTesting
int? debugCloudStreamListingsHeld;

/// How a check runs each fetch it makes: a pass's after its `beforeStep`
/// (Ruling 2H-76), an add's, a person's or a plugin's, as it is. None holds the
/// catalog's lock (plan 6C-3; Rulings 2H-38 M1 and 2H-57 I1 held it).
typedef _Steps = Future<T> Function<T>(Future<T> Function() fetch);

/// One repository row as read, with what its stored listing says. The
/// listing's text is not kept: an action has all the system's rows at hand,
/// and their texts together are megabytes. What needs the text reads it
/// again, for its own row, when it needs it ([CloudStreamCatalog._storedOf]).
final class _Repo {
  const _Repo(this.row, this.listingLength, this.listing);

  final ExtensionRepository row;

  /// How long its stored listing is, in `String.length`; 0 for none.
  final int listingLength;

  /// Its stored listing, read; null when it has none, or one that will not
  /// read.
  final CloudStreamListing? listing;

  String get url => row.url;

  bool get isActive =>
      row.state == ExtensionRepository.activeState &&
      row.kind == ExtensionRepository.repositoryKind;

  /// Whether nobody had read it when its row was, though it may have v2's
  /// listing: a check of it is its first look (Ruling 2H-14), as 2C's import
  /// leaves a row.
  bool get firstLook => row.lastUpdatedAt == null;
}

/// A listing as a check fetched it: the address it was fetched at, by
/// label, its name, the listing to store, if it is another than the one
/// stored, its plugins, and the document's etag.
final class _Fetched {
  /// A listing the check built, to store. This is the one choke point every
  /// listing the catalog writes passes, a map's and a bare list's, at an
  /// add, a plugin's add and a pass (Rulings 2H-78 and 2H-79): one longer
  /// than [kCatalogListingFetchMaxBytes] is [CatalogTooLarge] with that
  /// limit, named by [label], and nothing is written; at a pass, the
  /// repository's check fails and keeps its stored listing.
  _Fetched({
    required this.label,
    required this.name,
    required String this.listing,
    required this.entries,
    required this.etag,
  }) : length = listing.length {
    if (length > kCatalogListingFetchMaxBytes) {
      throw CatalogTooLarge(
        system: CloudStreamCatalog._cs,
        subject: label,
        limitBytes: kCatalogListingFetchMaxBytes,
      );
    }
  }

  /// The listing stored, of [length], kept as it is: a bare list whose
  /// document answered 304, or a check that found the same one stored. The
  /// check neither reads nor writes it again.
  const _Fetched.kept({
    required this.label,
    required this.name,
    required this.length,
    required this.entries,
    required this.etag,
  }) : listing = null;

  /// This without its listing's text, for a check that found the same one
  /// stored, and for one that is written: what a pass still needs of it is
  /// what it says (plans 6C-1 and 6C-3).
  _Fetched get withoutListing => _Fetched.kept(
    label: label,
    name: name,
    length: length,
    entries: entries,
    etag: etag,
  );

  final String label;
  final String name;

  /// The listing to store; null when the one stored is kept as it is, or is
  /// the same.
  final String? listing;

  /// How long the listing is, in `String.length`.
  final int length;
  final List<CloudStreamEntry> entries;

  /// The document's etag, to store; null keeps the stored one.
  final String? etag;
}

/// What a check of a pass fetched, once it is written: its repository's row
/// was read at the ledger's moment [since].
typedef _Step = ({int since, _Fetched fetched});

/// Why a pass downloads a plugin: an update, a repair of a row whose file
/// went missing, or a retry of a failed install.
enum _Why { update, repair, retry }

/// The repository a download comes from, as its row was at the ledger's
/// moment [since].
typedef _Source = ({String url, int since});

/// One download a pass or an install plans: [entry] of [id], from [source],
/// over the row as it was read, [row], at the ledger's moment [since].
final class _Download {
  const _Download(
    this.id,
    this.row,
    this.entry,
    this.source,
    this.why, {
    required this.since,
  });

  final ExtensionId id;
  final ExtensionPluginRecord? row;
  final CloudStreamEntry entry;
  final _Source source;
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

/// A download staged for its commit: its install, and its staged file.
final class _Staged {
  const _Staged(this.download, this.install, this.file);

  final _Download download;
  final ExtensionPluginInstall install;
  final File file;

  /// [install], over the plugin's row as it is now, [row].
  ExtensionPluginInstall installOver(ExtensionPluginRecord? row) =>
      ExtensionPluginInstall(
        id: install.id,
        expectedVersion: row?.installedVersion,
        expectedRepositoryUrl: row?.repositoryUrl,
        version: install.version,
        repositoryUrl: install.repositoryUrl,
        name: install.name,
        detailsJson: install.detailsJson,
      );
}

/// The pass's wait for the repositories utility plugins add (Ruling 2H-15):
/// it holds no lock, ends once [quiet] passes with no `repositoryAdded`
/// arriving and none still being added, at [most] at the latest, and at
/// once when the pass is cancelled. Each add that arrives
/// is counted, starts the quiet again while the wait runs, and is in flight
/// until it [leave]s (Ruling 2H-64): the pass would otherwise end before it
/// lands, and its repository miss the report.
final class _Wait {
  _Wait(this.quiet, this.most);

  /// How long the wait lasts with none arriving: [_waitQuiet] in the app.
  final Duration quiet;

  /// The longest the wait lasts: [_waitMost] in the app.
  final Duration most;

  /// The adds that arrived during the pass's step.
  int arrived = 0;

  /// The adds that arrived and have not ended.
  int _inFlight = 0;

  /// Whether the quiet passed since the last arrival.
  bool _quietPassed = false;

  Completer<void>? _done;
  Timer? _quiet;

  /// An add arrived: counted, and in flight until it [leave]s.
  void arrive() {
    arrived++;
    _inFlight++;
    final done = _done;
    if (done != null && !done.isCompleted) _restart(done);
  }

  /// An add that arrived ended, added or not: the wait ends when the quiet
  /// has passed and no other is in flight.
  void leave() {
    _inFlight--;
    final done = _done;
    if (done != null && _quietPassed && _inFlight == 0) _end(done);
  }

  /// The wait, ended at once by a cancel of [scope].
  Future<void> run(CallScope scope) {
    final done = _done = Completer<void>();
    _restart(done);
    final cap = Timer(most, () => _end(done));
    unawaited(scope.whenCancelled.then((_) => _end(done)));
    return done.future.whenComplete(() {
      cap.cancel();
      _quiet?.cancel();
    });
  }

  void _restart(Completer<void> done) {
    _quietPassed = false;
    _quiet?.cancel();
    _quiet = Timer(quiet, () {
      _quietPassed = true;
      if (_inFlight == 0) _end(done);
    });
  }

  static void _end(Completer<void> done) {
    if (!done.isCompleted) done.complete();
  }
}

/// One pass's work, as its checks gather it. Each of them is written already.
final class _Run {
  _Run(this.on, {required Duration quiet, required Duration most})
    : wait = _Wait(quiet, most);

  final CatalogPassRun on;

  /// The checks that were written and brought a listing, by address.
  final steps = <String, _Step>{};

  /// The downloads planned, in order.
  final downloads = <_Download>[];

  /// What the listings say of the plugins still to be downloaded, read for all
  /// of a repository's at the first of them.
  final infos = Map<_Download, Map<String, Object?>>.identity();

  /// The plugins the pass installed.
  final installed = <ExtensionId>{};
  final _Wait wait;

  /// Whether the pass has ended: a repository added after it is not the
  /// pass's.
  bool reported = false;
}

/// CloudStream's catalog: the person's repositories, the plugins installed
/// from them, the repositories plugins add, the files the runtime lets go
/// of, and CloudStream's step of the update pass.
///
/// - **A repository is its row**, whose stored address is v2's
///   `resolveUrl`'s ([cloudStreamRepositoryAddress]), so a re-add lands on
///   its row (Ruling 2H-11), and whose listing is v2's `CsRepository.toJson`
///   with each plugin list's etag ([buildCloudStreamListing]).
/// - **A plugin is its row and its file**, `plugins/<slug10>/<name>@<version>.cs3`
///   under the CloudStream folder ([root]), a new path for each version
///   (Ruling 2H-15): its details name the file, relative to [root]. An
///   install downloads beside it, under a staged name
///   (`CatalogBatch.stagedFileFor`), which the commit renames into place. An
///   old file goes once the runtime lets go of it and no installed row names
///   it ([fileReleased]), or at the first look at the files of a launch.
///   CloudStream's join registers the installed rows; nothing here registers.
/// - **A plugin whose file is gone stays installed**, as SkyStream's does (plan
///   6C-4). Each pass looks for that first, and an `install` failure row marks
///   it (`ExtensionPluginRecord.filesMissing`), so that it runs nowhere, and
///   each pass that updates fetches it again.
/// - **The lock.** Every method that writes holds the catalog's one
///   [CatalogLock] for its rows and files alone, and so do [repositoryAdded]
///   and [fileReleased]: fetches, a listing's build, the utility plugins' loads
///   and the pass's wait run outside it, so a person's action never waits for a
///   host (plan 6C-3, R6; Rulings 2H-10, 2H-38 M1 and 2H-57 I1 held it for each
///   fetch, and for all of an add). What was fetched is looked at again under
///   the lock before it is written: the [CatalogLedger] says whether its
///   repository, or the plugin it installs, changed hands since, and then it is
///   dropped, without a word and without a failure row. Each fetch of a pass is
///   a step of its own, after its `beforeStep`, so the scheduler's run limit
///   bounds one fetch (Ruling 2H-76).
/// - **A pass writes as it goes** (plan 6C-3; Rulings 2H-8 and 2H-10 wrote all
///   of it in one commit at its end): each check and each install by itself,
///   once it is done. What it has written stays when it is given up.
/// - **Memory.** The stored listings can come to
///   [kCatalogSystemListingsMaxBytes] together. An action reads the ones it
///   needs one after another, and keeps what each says and how long it is,
///   not its text; what compares or keeps a stored text reads that one row's
///   again, at that moment. A build holds what was fetched and what is kept,
///   and only one listing is built at a time in the whole app
///   ([catalogBuildGate], plan 6C-1). A pass holds one new listing at a time.
/// - **The switch** ([enabled], `PrefKeys.cloudStreamEnabled`): while
///   CloudStream is off, [install] is [CatalogSystemOff] and [update] skips
///   the system; [uninstall], [removeRepository] and [fileReleased] work.
/// - **Secrets.** A repository's address can hold a key. A fetch's source,
///   which names its call, its check and its failure, is an id of the
///   address fetched, whose label keeps the host alone; a stored address is
///   named by [cloudStreamLabelOf]; every message a row or an error keeps is
///   a [CatalogError.stored]; log lines carry labels and error kinds or
///   types alone.
/// - **Reads** go through the getters given, at each use (Ruling 2H-1).
final class CloudStreamCatalog implements ExtensionCatalog {
  /// A catalog fetching through [fetcher] and [shortcodes], its plugins'
  /// files under [root], the CloudStream folder, over the rows of
  /// [repositories], [plugins] and [failures], written through [writes], and
  /// the plugins [runtime] registers. [enabled] is CloudStream's switch. The
  /// getters are read at each use. [log] takes the warnings, by label or
  /// kind; [clock] gives the time every write stores, the real one unless
  /// given.
  ///
  /// [waitQuiet] and [waitMost] are the utility step's wait, for tests: the
  /// quiet that ends it, 2 s, and its cap, 30 s, as the app has them (M4).
  CloudStreamCatalog({
    required this._fetcher,
    required this._shortcodes,
    required this._runtime,
    required this._root,
    required this._repositories,
    required this._plugins,
    required this._failures,
    required this._writes,
    required this._enabled,
    this._log,
    Clock? clock,
    @visibleForTesting Duration waitQuiet = _waitQuiet,
    @visibleForTesting Duration waitMost = _waitMost,
  }) : _clock = clock ?? const Clock(),
       _quiet = waitQuiet,
       _most = waitMost;

  final CatalogFetcher _fetcher;
  final CatalogShortcodes _shortcodes;
  final CloudStreamRuntime Function() _runtime;
  final Directory Function() _root;
  final ExtensionRepositoryStore Function() _repositories;
  final ExtensionPluginStore Function() _plugins;
  final ExtensionFailureStore Function() _failures;
  final ExtensionCatalogStore Function() _writes;
  final bool Function() _enabled;
  final ExtensionLog? _log;
  final Clock _clock;

  /// The utility step's wait: its quiet, and its cap.
  final Duration _quiet;
  final Duration _most;

  /// CloudStream's one lock (Ruling 2H-10).
  final CatalogLock _lock = CatalogLock();

  /// What the catalog wrote, for its commits to compare with.
  late final CatalogLedger _ledger = CatalogLedger(_cs, _repositories);

  /// Whether this launch's first look at the files has swept the plugin files
  /// (Ruling 2H-19).
  bool _swept = false;

  /// The staged files of the installs under way, normalised
  /// ([catalogPathKey]), which a sweep leaves.
  final Set<String> _staging = {};

  /// The pass whose step runs now, if any.
  _Run? _running;

  /// The adds of the repositories plugins added, by address, while in flight
  /// ([repositoryAdded]): each completes when its add ends.
  final Map<String, Completer<void>> _adding = {};

  static const _cs = ExtensionSystem.cloudstream;
  static const _active = ExtensionRepository.activeState;
  static const _removed = ExtensionRepository.removedState;

  @override
  ExtensionSystem get system => _cs;

  /// The active repositories, in position order, each offering each plugin
  /// its stored listing lists, once, at the highest version listed. It sends
  /// no request, and holds no lock.
  ///
  /// A plugin is new when it is not installed, its row has no seen time, and
  /// its repository has been looked at once: an imported repository's
  /// plugins wait for its first look, which stamps them seen (Ruling 2H-14).
  @override
  Future<List<CatalogRepositoryView>> repositories() async {
    final repos = <_Repo>[];
    // One after another, so never two of their texts are in memory at once
    // (plan 6C-1).
    for (final row in await _repositories().list(_cs)) {
      if (await _repoAt(row.url) case final repo?) repos.add(repo);
    }
    final plugins = await _pluginRows();
    return [
      for (final repo in repos)
        if (repo.isActive) _viewOf(repo, plugins),
    ];
  }

  /// Adds the repository at [address]: fetches it under [scope] at
  /// `CallPriority.onScreen`, holding no lock, and then writes the add in one
  /// write, under the lock.
  ///
  /// - **The stored address** is [cloudStreamRepositoryAddress]'s, v2's
  ///   `resolveUrl`, a code looked up too.
  /// - **An active repository** at the stored address is
  ///   [CatalogAlreadyAdded], which names it, with nothing more sent: v2 gave
  ///   the old listing back as if added (facts-v2 §13.1.18).
  /// - **A new one** is appended; **a removed one** is added again in place,
  ///   keeping its position and switch, its listing fetched afresh, with no
  ///   conditional header, since its removal dropped it (Ruling 2H-82). A
  ///   first look stamps the plugins it lists seen, silently (Ruling 2H-14).
  /// - **Somebody else was faster** (plan 6C-3): when the address was added
  ///   while this fetched, by the person or by a plugin, it is
  ///   [CatalogAlreadyAdded], as if it had been there from the start; when it
  ///   was added and removed again, or removed, the removal stands, and this
  ///   ends as a cancel does.
  ///
  /// It fails typed: a listing past [kCatalogListingFetchMaxBytes], as
  /// fetched or as written, is [CatalogTooLarge], and nothing is written
  /// (Rulings 2H-76, 2H-78 and 2H-79); so is one that would grow the
  /// system's listings past [kCatalogSystemListingsMaxBytes] (Ruling 2H-79
  /// (d)); a throw that is neither a cancel nor a [CatalogError] is
  /// [CatalogUnexpected], named by the address's label (Ruling 2H-38). A
  /// cancel of [scope] is never a catalog error: it throws
  /// `ExtensionCancelled`, and nothing is written. Once its write has landed
  /// it returns normally (Ruling 2H-70): the view is read back, or, when that
  /// read fails, built from the add's own rows, and the failure warned of by
  /// label and type.
  @override
  Future<CatalogRepositoryView> addRepository(
    String address, {
    required CallScope scope,
  }) async {
    try {
      return await _add(address, scope);
    } on ExtensionCancelled {
      rethrow;
    } on CatalogError {
      rethrow;
    } on Object catch (error) {
      throw CatalogUnexpected(
        system: _cs,
        subject: cloudStreamLabelOf(address),
        cause: error,
      );
    }
  }

  /// [_fetchListing] for a person's add of [typed], at [stored]. A file that is
  /// none of CloudStream's is told by the system it belongs to, where that is
  /// known (plan 6C-R4).
  Future<_Fetched> _fetchForAdd(
    String typed,
    String stored, {
    required _Repo? row,
    required CallScope scope,
  }) async {
    final files = AddedFiles();
    try {
      final fetched = await _fetchListing(
        stored,
        row: row,
        conditional: false,
        priority: CallPriority.onScreen,
        scope: scope,
        steps: _asItIs,
        files: files,
      );
      // The reader takes a list of SkyStream's archives too, and none of them
      // runs here.
      if (fetched.entries.isNotEmpty &&
          fetched.entries.every((entry) => isSkyArchiveAddress(entry.url))) {
        throw CatalogNotARepository(
          system: _cs,
          subject: fetched.label,
          cause: "it lists SkyStream's archives alone",
          code: CatalogFaultCode.notARepository,
        );
      }
      return fetched;
    } on CatalogNotARepository catch (error) {
      await refuseByItsSystem(error, files, typed: typed, scope: scope);
    }
  }

  Future<CatalogRepositoryView> _add(String address, CallScope scope) async {
    refuseLinkOfOtherSystem(
      address,
      system: _cs,
      subject: cloudStreamLabelOf(address),
    );
    final stored = await cloudStreamRepositoryAddress(
      address,
      _shortcodes,
      priority: CallPriority.onScreen,
      scope: scope,
    );
    final since = _ledger.moment;
    final own = await _repoAt(stored);
    if (own != null && own.isActive) throw await _alreadyAdded(own.row);
    final fetched = await _fetchForAdd(address, stored, row: own, scope: scope);
    final changed = await _changes(own, fetched);
    final plugins = await _pluginRows();
    final (batch, at) = await _lock.run(() async {
      final cancelled = ExtensionCancelled(ExtensionId(_cs, stored));
      if (scope.isCancelled) throw cancelled;
      if (!_ledger.repositoryUnchanged(stored, since: since)) {
        final now = await _rowAt(stored);
        throw now != null && now.state == _active
            ? await _alreadyAdded(now)
            : cancelled;
      }
      _admit(await _ledger.total(), own?.listingLength ?? 0, fetched);
      final at = _clock.now();
      final batch = CatalogBatch(_cs, ledger: _ledger);
      if (own == null) {
        batch.add(_newRow(stored, fetched, at));
      } else {
        batch.setState(stored, _active);
      }
      batch.check(
        _checkOf(stored, fetched, at, changed: changed),
        readState: own?.row.state ?? _active,
        readCheckedAt: own == null ? at : own.row.lastCheckedAt,
      );
      // Added again under another spelling of its address, its plugins have other
      // ids than they had: it is looked at for the first time then too.
      final ids = _idsOf(stored, fetched.entries);
      if (own == null ||
          own.firstLook ||
          ids.every((id) => plugins[id]?.seenAt == null)) {
        batch.seen(ids);
      }
      await batch.commit(
        store: _writes(),
        repositories: _repositories(),
        at: at,
      );
      return (batch, at);
    });
    // The add has landed: from here it returns normally (Ruling 2H-70).
    try {
      final repo = await _repoAt(stored);
      if (repo != null) return _viewOf(repo, await _pluginRows());
    } on Object catch (error) {
      _warn(
        'CloudStream: ${cloudStreamLabelOf(stored)} was added; its view could '
        'not be read back (${error.runtimeType})',
      );
    }
    return _viewOf(
      _added(stored, own, fetched, at, batch, changed: changed),
      plugins,
      seen: batch.seenMarked,
    );
  }

  /// That [row], an active repository, is there already. When a plugin brought
  /// it, it is the person's own from now on (plan 6D-R14): they asked for it.
  Future<CatalogAlreadyAdded> _alreadyAdded(ExtensionRepository row) async {
    try {
      await _writes().apply(
        ExtensionCatalogWrite(
          system: _cs,
          at: _clock.now(),
          addedBy: {row.url: null},
        ),
      );
    } on Object catch (error) {
      _warn(
        'CloudStream: ${cloudStreamLabelOf(row.url)} is still noted as one a '
        'plugin added (${error.runtimeType})',
      );
    }
    return CatalogAlreadyAdded(
      system: _cs,
      subject: cloudStreamLabelOf(row.url),
      url: row.url,
      name: row.name,
    );
  }

  /// The repository at [stored] as an add's [batch] wrote it, from what the
  /// batch says it wrote: the row it positioned, for a new one, or [own] set
  /// active again, with [fetched]'s check at [at], which [changed] the stored
  /// listing or didn't. Its times are the store's form, UTC to the
  /// millisecond, as [repositories] reads them back (NR3-1).
  static _Repo _added(
    String stored,
    _Repo? own,
    _Fetched fetched,
    DateTime at,
    CatalogBatch batch, {
    required bool changed,
  }) {
    final stamp = _stored(at);
    final positioned = batch.positioned
        .where((row) => row.url == stored)
        .firstOrNull;
    final row = positioned ?? own?.row ?? _newRow(stored, fetched, at);
    return _Repo(
      ExtensionRepository(
        system: _cs,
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
      CloudStreamListing(
        name: fetched.name,
        description: null,
        iconUrl: null,
        entries: fetched.entries,
        listEtags: null,
      ),
    );
  }

  /// Ruling 2H-11's CloudStream removal, under the lock, from the stored
  /// rows alone: it never fetches.
  ///
  /// - **The row** at [url] is set removed, so no plugin adds it back. It
  ///   keeps its position and switch, and its stored listing and every etag
  ///   stored with it go in the same write (Ruling 2H-82): the removed row no
  ///   longer counts toward [kCatalogSystemListingsMaxBytes], and no action
  ///   decodes it. Its address goes, too, and a hash of it stays (plan 6C,
  ///   6C-R20).
  /// - **Its plugins**, those whose row names [url] exactly, as v2 took
  ///   them, are uninstalled, rows first, each with its failure rows
  ///   cleared. Their files go once the runtime lets go of them. Its ids are
  ///   its own (`ExtensionIds.cloudStream`), so nothing moves: a plugin
  ///   another repository lists too is another plugin there.
  /// - **What [url] left owed is dropped:** the `install` failure row of each
  ///   uninstalled row naming it, so a re-add brings nothing back (Ruling
  ///   2H-51's rule). One whose file is gone is installed, and goes as the
  ///   others do.
  /// - **A switched-off plugin's file** goes at once, as [uninstall] deletes
  ///   one: the runtime never lets go of a file it never held.
  ///
  /// A url with no active row writes nothing. With [planned] it does what that
  /// says or nothing ([CatalogRemovalChanged]).
  @override
  Future<void> removeRepository(
    String url, {
    CatalogRemoval? planned,
  }) => _lock.run(() async {
    final told = await planRemoval(url);
    if (told == null) return;
    if (planned != null && planned != told) throw CatalogRemovalChanged(told);
    final batch = CatalogBatch(_cs, ledger: _ledger)
      ..setState(url, _removed)
      ..dropListing(url);
    final unheld = await _switchedOffFiles([
      for (final (row, details) in await _plugins().installedWithDetails(_cs))
        if (row.repositoryUrl == url) (row, details),
    ]);
    for (final row in await _plugins().list(_cs)) {
      if (row.repositoryUrl != url) continue;
      if (told.goes.contains(row.id)) {
        batch
          ..remove(
            ExtensionPluginRemoval(
              id: row.id,
              expectedVersion: row.installedVersion!,
            ),
          )
          ..clear(row.id);
      } else {
        batch.clear(row.id, kind: ExtensionFailureKinds.install);
      }
    }
    final applied = await batch.commit(
      store: _writes(),
      repositories: _repositories(),
      plugins: _plugins(),
      at: _clock.now(),
    );
    for (final MapEntry(key: id, value: path) in unheld.entries) {
      if (applied.removed.contains(id)) await _deleteUnheld(id, path);
    }
  });

  /// Every plugin installed from [url] goes, and nothing else changes: a
  /// plugin's id holds its repository's address (`ExtensionIds.cloudStream`).
  @override
  Future<CatalogRemoval?> planRemoval(String url) async {
    if ((await _rowAt(url))?.state != _active) return null;
    return CatalogRemoval(
      goes: [
        for (final row in await _plugins().installed(_cs))
          if (row.repositoryUrl == url) row.id,
      ],
    );
  }

  /// Puts the repositories in the order of [urls], their stored addresses,
  /// under the lock.
  @override
  Future<void> reorderRepositories(List<String> urls) =>
      _lock.run(() => _repositories().reorder(_cs, urls));

  /// Installs [plugin], or updates it, from the repository at
  /// [repositoryUrl], as its stored listing lists it at its highest version.
  ///
  /// - **While CloudStream is off** it is [CatalogSystemOff], at once, and
  ///   when CloudStream was switched off during the download.
  /// - **An install of the installed version from the same repository** is
  ///   a no-op: nothing is sent, and nothing written, so no file is put over
  ///   a loaded one. But one whose file is gone, or whose details can't be read
  ///   ([isInstallDamaged]), so that it isn't loaded, is fetched again: that is
  ///   its Retry.
  /// - **A plugin whose file would be another installed plugin's** of the
  ///   repository, their names equal ignoring case, is [CatalogNameClash],
  ///   before anything is sent and again at the commit (Rulings 2H-20 I8 and
  ///   2H-39 I4).
  /// - **Otherwise** its `.cs3` is downloaded at `CallPriority.onScreen`
  ///   under [scope], capped at [kCloudStreamPluginMaxBytes], outside the
  ///   lock, staged beside its new path, `plugins/<slug>/<name>@<version>.cs3`.
  ///   Then, under the lock, one write records the listing's version (Ruling
  ///   2H-4), the repository's address and the details, and clears its
  ///   `install`, `update` and `load` failure rows, while the commit renames
  ///   the file into place ([_put]). The details are a fresh install's,
  ///   providers none, or an update's, its providers and extractors kept.
  ///
  /// It ends normally only when the plugin stands installed, or the person took
  /// that back meanwhile: uninstalled the plugin, or removed the repository,
  /// though they added it again (Ruling 2H-38 I2; plan 6C-3). Then its staged
  /// file is deleted, and nothing is written; that its download failed, or that
  /// the repository isn't there to list it, is no failure then. An install or an
  /// update that was
  /// faster, a pass's or the person's, stays, and this one's is dropped: it is
  /// from the same repository, since a plugin's id holds the repository's
  /// address (`ExtensionIds.cloudStream`), and another repository's is another
  /// plugin. A pass that checked the repository, or found the file gone, changes
  /// nothing.
  ///
  /// A plugin the repository does not list is [CatalogNotListed]. It fails
  /// typed, and then deletes its staged file and writes nothing: a throw
  /// that is neither a cancel nor a [CatalogError] is [CatalogUnexpected],
  /// named by the plugin's label (Ruling 2H-38). A cancel of [scope] throws
  /// `ExtensionCancelled`.
  @override
  Future<void> install(
    ExtensionId plugin, {
    required String repositoryUrl,
    required CallScope scope,
    Future<void>? turn,
  }) async {
    _ensureOurs(plugin);
    if (!_enabled()) throw CatalogSystemOff(system: _cs, subject: plugin.label);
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
      throw CatalogUnexpected(system: _cs, subject: plugin.label, cause: error);
    }
  }

  Future<void> _install(
    ExtensionId plugin,
    String repositoryUrl,
    CallScope scope,
    Future<void>? turn,
  ) async {
    final since = _ledger.moment;
    if (turn != null) {
      await turn;
      if (scope.isCancelled) throw ExtensionCancelled(plugin);
      if (_isTakenBack(plugin, repositoryUrl, since: since)) return;
      if (!_enabled()) {
        throw CatalogSystemOff(system: _cs, subject: plugin.label);
      }
    }
    try {
      await _fetchAndGrant(plugin, repositoryUrl, scope, since: since);
    } on ExtensionCancelled {
      rethrow;
    } on Object {
      // Nobody waits for it any more: that it couldn't be had is no news.
      if (_isTakenBack(plugin, repositoryUrl, since: since)) return;
      rethrow;
    }
  }

  /// Fetches what a person asked for, and installs it, as [install] says.
  Future<void> _fetchAndGrant(
    ExtensionId plugin,
    String repositoryUrl,
    CallScope scope, {
    required int since,
  }) async {
    // The one listing it needs: the others stay unread.
    final offer = await _offerOf(plugin, repositoryUrl);
    final row = await _plugins().get(plugin);
    if (offer == null) {
      throw CatalogNotListed(system: _cs, subject: plugin.label);
    }
    final (:entry, :info) = offer;
    if (row != null &&
        row.usable &&
        row.installedVersion == '${entry.version}' &&
        row.repositoryUrl == repositoryUrl &&
        !await isInstallDamaged(_failures(), plugin)) {
      return;
    }
    _refuseClash(plugin, await _plugins().installed(_cs));
    final staged = await _stage(
      _Download(
        plugin,
        row,
        entry,
        (url: repositoryUrl, since: since),
        _Why.update,
        since: since,
      ),
      info: () async => info,
      priority: CallPriority.onScreen,
      scope: scope,
    );
    try {
      await _lock.run(() async {
        if (scope.isCancelled) throw ExtensionCancelled(plugin);
        if (!_enabled()) {
          throw CatalogSystemOff(system: _cs, subject: plugin.label);
        }
        await _grant(staged);
      });
    } finally {
      await _letGo(staged);
    }
  }

  /// Installs what a person asked for, [staged], under the lock, over the
  /// plugin's row as it is now; or leaves it, where that is taken back or
  /// granted already, as [install] says.
  Future<void> _grant(_Staged staged) async {
    final _Download(:id, :source, :since) = staged.download;
    if (_isTakenBack(id, source.url, since: since) ||
        (await _rowAt(source.url))?.state != _active) {
      return;
    }
    final now = await _plugins().get(id);
    if (_ledger.installedFrom(id, since: since) != null &&
        (now?.usable ?? false) &&
        await _hasFile(id) &&
        !await isInstallDamaged(_failures(), id)) {
      return;
    }
    if (!await _put(staged, over: now)) {
      throw StateError('the install was not written');
    }
  }

  /// Whether the person took their wish for [id] from the repository at [url]
  /// back [since] they made it: uninstalled it, or removed the repository.
  bool _isTakenBack(ExtensionId id, String url, {required int since}) =>
      _ledger.uninstalled(id, since: since) ||
      !_ledger.repositoryUnchanged(url, since: since);

  /// Whether the file of [id] is where it belongs, as far as anybody can tell:
  /// it may have gone since the last look, which passes over an extension that
  /// is being installed.
  Future<bool> _hasFile(ExtensionId id) async {
    final sources = await _sourcesOf([
      for (final one in await _plugins().installedWithDetails(_cs))
        if (one.$1.id == id) one,
    ]);
    final source = sources[id];
    return source == null || !(await _isGone(File(source.filePath)) ?? false);
  }

  /// Installs what a pass fetched, [staged], under the lock, where it still
  /// stands ([_stands]) and the plugin's row is the one it was planned on;
  /// answers whether it did.
  Future<bool> _land(_Staged staged) async {
    final download = staged.download;
    if (!await _stands(download)) return false;
    final now = await _plugins().get(download.id);
    return download.holds(now) && await _put(staged, over: now);
  }

  /// Installs what [staged] holds over the plugin's row as it is, [over], under
  /// the lock, in one write that clears the plugin's failures; answers whether
  /// it was written. A plugin whose file would be another installed plugin's is
  /// [CatalogNameClash].
  Future<bool> _put(
    _Staged staged, {
    required ExtensionPluginRecord? over,
  }) async {
    final _Staged(:download, :file) = staged;
    final id = download.id;
    final installed = await _plugins().installedWithDetails(_cs);
    _refuseClash(id, [for (final (row, _) in installed) row]);
    // The installed rows' files as they are now: the case aliases an install
    // may delete, and a switched-off plugin's old file. Its own file is no
    // reason to keep an alias of the new one.
    final before = await _sourcesOf(installed);
    final target = _fileOf(download.source.url, download.entry);
    if (!await _freeOfAliases(File('${_root().path}/$target'), {
      for (final source in before.values)
        if (source.id != id) _fold(catalogPathKey(source.filePath)),
    })) {
      throw CatalogNameClash(system: _cs, subject: id.label);
    }
    final batch = CatalogBatch(_cs, ledger: _ledger)
      ..install(staged.installOver(over), file: file);
    for (final kind in const [
      ExtensionFailureKinds.install,
      ExtensionFailureKinds.update,
      ExtensionFailureKinds.load,
    ]) {
      // Its file is written afresh (Ruling 2H-13).
      batch.clear(id, kind: kind);
    }
    final applied = await batch.commit(
      store: _writes(),
      repositories: _repositories(),
      plugins: _plugins(),
      at: _clock.now(),
    );
    if (!applied.installed.contains(id)) return false;
    await _deleteOldIfOff(id, over, before);
    return true;
  }

  /// Whether a pass's [download] is still wanted: CloudStream is on; its
  /// repository is active, and nobody removed it since, though it was added
  /// again (Ruling 2H-38 I2); nobody installed, updated or uninstalled the
  /// plugin since; a repair's file is still gone, and a retry's `install` row
  /// is still there (Ruling 2H-38 I3). It is asked before a pass's fetch, and,
  /// for certain, under the lock.
  Future<bool> _stands(_Download download) async {
    final _Download(:id, :source, :since, :why) = download;
    if (!_enabled() ||
        !_ledger.repositoryUnchanged(source.url, since: source.since) ||
        !_ledger.extensionUnchanged(id, since: since)) {
      return false;
    }
    final row = await _rowAt(source.url);
    if (row == null || row.state != _active) return false;
    return switch (why) {
      _Why.update => true,
      _Why.repair => (await _plugins().get(id))?.filesMissing ?? false,
      _Why.retry => (await _failingIds(
        ExtensionFailureKinds.install,
      )).contains(id),
    };
  }

  /// Deletes what [staged] still holds: nothing, once its commit took it.
  Future<void> _letGo(_Staged staged) async {
    await _deleteQuietly(staged.file);
    _staging.remove(catalogPathKey(staged.file.path));
  }

  /// Uninstalls [plugin], under the lock: its row, in one write that clears
  /// all its failure rows. An install of it under way is dropped, a repair too,
  /// installed before or not: the later wish holds (plan 6C-3).
  ///
  /// Its file goes once the runtime lets go of it, when the join unregisters
  /// it ([fileReleased]), or at a later launch's first look. A switched-off
  /// plugin is never registered, so its file goes at once instead, when it
  /// lies under the CloudStream folder, the runtime holds no source of the
  /// plugin or at the file, and no installed row names it (Ruling 2H-55).
  @override
  Future<void> uninstall(ExtensionId plugin) => _lock.run(() async {
    _ensureOurs(plugin);
    final row = await _plugins().get(plugin);
    final version = row?.installedVersion;
    final unheld = row != null && row.installed
        ? await _switchedOffFiles([(row, await _plugins().details(plugin))])
        : const <ExtensionId, String>{};
    final batch = CatalogBatch(_cs, ledger: _ledger)..clear(plugin);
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
    if (!applied.removed.contains(plugin)) return;
    for (final MapEntry(key: id, value: path) in unheld.entries) {
      await _deleteUnheld(id, path);
    }
  });

  /// Switches [plugin] on or off: its row's switch, under the lock. The join
  /// registers it or not (Ruling 2H-1).
  @override
  Future<void> setEnabled(ExtensionId plugin, bool enabled) => _lock.run(() {
    _ensureOurs(plugin);
    return _plugins().setEnabled(plugin, enabled);
  });

  /// Stamps every plugin the stored listing of [repositoryUrl] lists seen,
  /// under the lock (Ruling 2H-14).
  @override
  Future<void> markSeen(String repositoryUrl) => _lock.run(() async {
    final repo = await _repoAt(repositoryUrl);
    final ids = _idsOf(repositoryUrl, repo?.listing?.entries ?? const []);
    if (ids.isEmpty) return;
    await _writes().apply(
      ExtensionCatalogWrite(system: _cs, at: _clock.now(), seen: [...ids]),
    );
  });

  /// A repository one of the engine's plugins added (Ruling 2H-15), which
  /// CloudStream's join hands on. Its address, as v2 stored it
  /// ([cloudStreamSecure]), is added as an active row, appended, its plugins
  /// stamped seen, unless a row of the address is there, active or removed,
  /// so a repository the person removed never comes back. The plugin is noted as
  /// the one that brought it, in the same write (plan 6D-R14):
  /// 1. a row of the address ends it, with nothing sent;
  /// 2. the document and each plugin list are fetched, holding no lock (plan
  ///    6C-3; Ruling 2H-57 I1 held it for each fetch), so a person's action
  ///    waits for none;
  /// 3. the add is written, under the lock, unless somebody made a row for the
  ///    address meanwhile, though they removed it again: theirs wins.
  ///
  /// Its fetches run under a scope of their own, so a pass's cancel doesn't
  /// drop a repository the plugin added (Ruling 2H-57 M2). While a pass's
  /// CloudStream step runs, they are at `CallPriority.background`, the event
  /// counts as arriving in the pass's wait, and an added repository is
  /// reported under the name of the plugin that added it. Otherwise they are
  /// at `CallPriority.onScreen`. One that fails is warned of by its label and
  /// kind, and left for the plugin to offer again; so is one whose listing
  /// would grow the system's past [kCatalogSystemListingsMaxBytes], counted
  /// from the rows as the commit reads them (Ruling 2H-79 (d)).
  ///
  /// One add runs per address, as v2's `_adding` kept it (Ruling 2H-64): an
  /// event for an address whose add is in flight joins that add, fetches
  /// nothing, and counts as the same add in the pass's wait and report. An
  /// add is in flight in the wait until it ends, added or not.
  Future<void> repositoryAdded(CloudStreamRepositoryAdded event) async {
    final url = cloudStreamSecure(event.url);
    final joined = _adding[url];
    if (joined != null) return joined.future;
    final adding = _adding[url] = Completer<void>();
    final run = _running;
    run?.wait.arrive();
    final by = _pluginName(event.plugin);
    try {
      if (await _rowAt(url) != null) return;
      final fetched = await _fetchListing(
        url,
        conditional: false,
        priority: run == null ? CallPriority.onScreen : CallPriority.background,
        scope: CallScope(),
        steps: _asItIs,
      );
      await _lock.run(() async {
        if (await _rowAt(url) != null) return;
        // The system's stored listings as they are now (Ruling 2H-79 (d)).
        _admit(await _ledger.total(), 0, fetched);
        final at = _clock.now();
        final batch = CatalogBatch(_cs, ledger: _ledger)
          ..add(_newRow(url, fetched, at))
          ..check(
            _checkOf(url, fetched, at, changed: true),
            readState: _active,
            readCheckedAt: at,
          )
          ..seen(_idsOf(url, fetched.entries));
        if (event.plugin case final plugin?) batch.broughtBy(url, plugin);
        final applied = await batch.commit(
          store: _writes(),
          repositories: _repositories(),
          at: at,
        );
        if (run != null && !run.reported && applied.added.contains(url)) {
          (run.on.addedRepositories[by] ??= []).add(fetched.name);
        }
      });
    } on ExtensionCancelled {
      // Its own scope is never cancelled: the scheduler closed under it, and
      // the plugin offers it again.
    } on CatalogError catch (error) {
      _warn(
        'CloudStream: ${cloudStreamLabelOf(url)}, which a plugin added, was '
        'not added (${error.kind})',
      );
    } on Object catch (error) {
      _warn(
        'CloudStream: ${cloudStreamLabelOf(url)}, which a plugin added, was '
        'not added (${error.runtimeType})',
      );
    } finally {
      _adding.remove(url);
      adding.complete();
      run?.wait.leave();
    }
  }

  /// A file the runtime let go of (Ruling 2H-15), which CloudStream's join
  /// hands on: under the lock, it is deleted when no installed CloudStream
  /// row's `file` names it. [path] and each row's `file` resolve as
  /// `CloudStreamPluginSource.readAll` resolves them: under [root] when
  /// relative, or v2's old absolute `filePath`. A path outside [root] is
  /// never deleted. A delete that fails, a file Windows holds open, is
  /// warned of by its path under [root] and its error's type, and left for
  /// a later launch's first look.
  ///
  /// Under the lock, an install's commit that keeps a file already at its
  /// path, as a reinstall of the same version does, cannot land between the
  /// read of the rows and the delete. Names are compared ignoring case, on
  /// every platform, as a case-insensitive volume reads them (Ruling 2H-55
  /// I2): a release of `foo@1.cs3` never deletes `Foo@1.cs3`, an installed
  /// row's file.
  Future<void> fileReleased(String path) => _lock.run(() async {
    final root = catalogPathKey(_root().path);
    final released = catalogPathKey(path);
    if (!p.posix.isWithin(root, released)) return;
    final named = await _currentFiles();
    if (named.contains(_fold(released))) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      _warn(
        'CloudStream: ${p.posix.relative(released, from: root)} was not '
        'deleted (${error.runtimeType}); a later launch takes it',
      );
    }
  });

  /// CloudStream's part of [pass], as far as its [CatalogPass.reach] says
  /// (Rulings 2H-8, 2H-10, 2H-15 and 2H-19; plan 6C-3):
  /// 1. **while CloudStream is off**, nothing: the system is skipped
  ///    [CatalogSkip.switchedOff];
  /// 2. **the look at the files** ([_reconcile]), whatever the reach and the
  ///    link: it sends nothing, so [CatalogPass.beforeStep] isn't asked;
  /// 3. **each active repository**, not only those with installs (facts-v2
  ///    §13.1.16): its document, conditional on its etag, then each plugin
  ///    list it names with its own etag (a 304 on the document still checks
  ///    the lists; a list that fails keeps its stored plugins and etag; the
  ///    check fails only when no list reads);
  /// 4. **an `update` failure cleared** where nothing newer is offered any more
  ///    (R13), in one write;
  /// 5. **one download per update** (`highestIntAbove` of the plugin's own
  ///    repository's entries), **per repaired row**, and, with
  ///    [CatalogPass.retryFailed], **per plugin with an `install` row** its
  ///    repository lists: one per plugin, at the highest version listed;
  /// 6. **each registered utility plugin**, one that names neither providers
  ///    nor extractors, unloaded and loaded under the pass's scope: v2's
  ///    launch run, and the catch-up load of a plugin whose providers are
  ///    unknown (Ruling 2H-45). A failing one is left, and warned of by its
  ///    label;
  /// 7. **the wait**, when one was loaded, until 2 s pass with no
  ///    `repositoryAdded`, 30 s at most ([repositoryAdded]).
  ///
  /// Each fetch, a document, a plugin list or a plugin, is a step of its own,
  /// after `beforeStep`, so the scheduler's run limit bounds one fetch (Ruling
  /// 2H-76), and holds no lock. Each check and each install is written by
  /// itself, once it is fetched, under the lock, where it still stands: nobody
  /// removed its repository since, though it was added again, or its plugin, or
  /// installed it; a repair's file is still gone; a retry's `install` row is
  /// still there (Ruling 2H-38 I2 and I3). What doesn't stand is dropped,
  /// without a word and without a failure.
  ///
  /// **One repository** ([CatalogReachOne]) goes through steps 3 to 5 for
  /// itself and the plugins that come from it; **the unread lists**
  /// ([CatalogReachUnread]) through step 3 alone. The look comes first in both.
  ///
  /// One repository's failure goes in its check, `lastError`, and the pass
  /// goes on. A failed download writes an `update` row (an `install` row for
  /// a repair or a retry); a success clears its `install`, `update` and
  /// `load` rows. The report tells what was written alone, and the repositories
  /// plugins added during the pass. When `beforeStep` answers false, or the
  /// pass is cancelled, it is given up there: what it staged is deleted, and
  /// nothing more is written. A write that fails throws [CatalogUnexpected].
  @override
  Future<CatalogSystemReport> update(CatalogPass pass) async {
    if (!_enabled()) {
      return const CatalogSystemReport(
        system: _cs,
        skipped: CatalogSkip.switchedOff,
      );
    }
    try {
      return await CatalogPassRun.of(pass, _cs, (on) async {
        final run = _Run(on, quiet: _quiet, most: _most);
        if (pass.reach is CatalogReachAll) _running = run;
        try {
          await _update(run);
        } finally {
          run.reported = true;
          if (identical(_running, run)) _running = null;
        }
      });
    } on CatalogError {
      rethrow;
    } on Object catch (error) {
      throw CatalogUnexpected(system: _cs, subject: _cs.name, cause: error);
    }
  }

  Future<void> _update(_Run run) async {
    final on = run.on..beforeCommit();
    debugCloudStreamListingsHeld = null;
    final all = on.pass.reach is CatalogReachAll;
    await _lock.run(() => _reconcile(alone: !all));
    await on.cover(_repositories(), (url) => _check(url, run));
    if (on.pass.reach is CatalogReachUnread) return;
    final (:since, :current) = await _plan(run);
    await _writeCurrent(current, since, run);
    for (final download in run.downloads) {
      await _bring(download, run);
    }
    if (!all) return;
    if (await _utilities(run) > 0) await run.wait.run(on.scope);
    on.beforeCommit();
    if (run.wait.arrived > 0) {
      _note(
        'CloudStream: ${run.wait.arrived} repositories came from plugins '
        'during the pass',
      );
    }
  }

  /// Checks the active repository stored at [url] for [run]: its listing
  /// fetched again, conditional on its etags, then the check written, under the
  /// lock, unless the repository changed hands meanwhile. A failure is the
  /// check's error, a listing that would grow the system's past their total
  /// among them ([_admit]).
  Future<void> _check(String url, _Run run) async {
    final on = run.on;
    final since = _ledger.moment;
    final repo = await _repoAt(url);
    if (repo == null || !repo.isActive) return;
    _Fetched? fetched;
    CatalogError? error;
    var changed = false;
    try {
      final got = await _fetchListing(
        url,
        row: repo,
        conditional: true,
        priority: on.priority,
        scope: on.scope,
        steps: _passSteps(on),
      );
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
    on.wrote(failure);
    if (kept == null || on.pass.reach is CatalogReachUnread) return;
    run.steps[url] = (since: since, fetched: kept);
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
    final held = fetched?.listing?.length ?? 0;
    if (held > (debugCloudStreamListingsHeld ?? -1)) {
      debugCloudStreamListingsHeld = held;
    }
    final at = _clock.now();
    final batch = CatalogBatch(_cs, ledger: _ledger)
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
    if (fetched != null && repo.firstLook) {
      batch.seen(_idsOf(repo.url, fetched.entries));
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
    if (repo.firstLook) return;
    final before = {
      for (final entry in repo.listing?.entries ?? const <CloudStreamEntry>[])
        entry.internalName,
    };
    final listed = <String, String>{};
    for (final entry in fetched.entries) {
      if (before.contains(entry.internalName)) continue;
      listed.putIfAbsent(entry.internalName, () => entry.name);
    }
    if (listed.isEmpty) return;
    final rows = await _pluginRows();
    final slug = ExtensionIds.cloudStreamSlug(repo.url);
    final names = [
      for (final MapEntry(key: internalName, value: name) in listed.entries)
        if (rows[cloudStreamPluginId(slug, internalName)] case final row
            when !(row?.installed ?? false) && row?.seenAt == null)
          name,
    ];
    if (names.isEmpty) return;
    (on.newPlugins[catalogNewsName(fetched.name, repo.url)] ??= []).addAll(
      names,
    );
  }

  /// Plans the downloads of [run]: its updates, repairs and retries, one per
  /// plugin, each from its own repository's listing as its check on this pass
  /// fetched it. Answers the ledger's moment it read the rows at, and the
  /// plugins nothing newer is offered to: those whose repository this pass
  /// read, or, when it covers them all, that have none any more.
  Future<({int since, List<ExtensionId> current})> _plan(_Run run) async {
    final since = _ledger.moment;
    final plugins = await _pluginRows();
    final active = run.on.pass.reach is CatalogReachAll
        ? await _activeRepositories()
        : null;
    final planned = <ExtensionId, _Download>{};
    final current = <ExtensionId>[];
    for (final row in plugins.values) {
      final from = row.repositoryUrl;
      final installed = int.tryParse(row.installedVersion ?? '');
      if (from == null || installed == null && !row.filesMissing) continue;
      final step = run.steps[from];
      if (step == null) {
        if (active != null && !active.contains(from)) current.add(row.id);
        continue;
      }
      if (installed == null || row.filesMissing) {
        // It takes the highest version listed, its own or a lower one too: it
        // has none to run now.
        final download = _reinstall(row, run, _Why.repair, since: since);
        download == null ? current.add(row.id) : planned[row.id] = download;
        continue;
      }
      final offered = _offered(step.fetched.entries, from, row.id);
      final version = highestIntAbove(installed, [
        for (final entry in offered) entry.version,
      ]);
      if (version == null) {
        current.add(row.id);
        continue;
      }
      planned[row.id] = _Download(
        row.id,
        row,
        offered.firstWhere((entry) => entry.version == version),
        (url: from, since: step.since),
        _Why.update,
        since: since,
      );
    }
    if (run.on.pass.retryFailed) {
      for (final id in await _failingIds(ExtensionFailureKinds.install)) {
        final row = plugins[id];
        if (planned.containsKey(id) || row == null || row.installed) continue;
        final download = _reinstall(row, run, _Why.retry, since: since);
        if (download != null) planned[id] = download;
      }
    }
    run.downloads.addAll(planned.values);
    return (since: since, current: current);
  }

  /// The install of [row], not installed or without its file, from the
  /// repository it names, as [run]'s check fetched it: the highest version
  /// listed, the first of it; or null. [row] was read at the ledger's moment
  /// [since].
  static _Download? _reinstall(
    ExtensionPluginRecord row,
    _Run run,
    _Why why, {
    required int since,
  }) {
    final from = row.repositoryUrl;
    final step = run.steps[from];
    if (from == null || step == null) return null;
    final entry = _best(_offered(step.fetched.entries, from, row.id));
    return entry == null
        ? null
        : _Download(
            row.id,
            row,
            entry,
            (url: from, since: step.since),
            why,
            since: since,
          );
  }

  /// Clears the `update` failure of each plugin of [current], read at the
  /// ledger's moment [since], under the lock, in one write: nothing newer is
  /// offered to it any more, and nothing else would ever clear it (R13). With
  /// none it writes nothing.
  Future<void> _writeCurrent(List<ExtensionId> current, int since, _Run run) {
    if (current.isEmpty) return Future.value();
    return _lock.run(() async {
      run.on.beforeCommit();
      final failing = await _failingIds(ExtensionFailureKinds.update);
      final batch = CatalogBatch(_cs, ledger: _ledger);
      var any = false;
      for (final id in current) {
        if (!failing.contains(id) ||
            !_ledger.extensionUnchanged(id, since: since)) {
          continue;
        }
        batch.clear(id, kind: ExtensionFailureKinds.update);
        any = true;
      }
      if (!any) return;
      await batch.commit(
        store: _writes(),
        repositories: _repositories(),
        at: _clock.now(),
      );
    });
  }

  /// Fetches [download] for [run], and installs it by itself, or writes its
  /// failure: each only while it stands ([_stands]). One that nobody waits for
  /// any more is not even fetched. One whose file would be another installed
  /// plugin's fails unfetched. One whose file can't be put in place is its own
  /// failure too ([CatalogPassRun.notCommitted]).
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
        _refuseClash(download.id, await _plugins().installed(_cs));
        await on.beforeFetch();
        if (!await _stands(download)) return;
        tell(CatalogItemState.updating);
        staged = await _stage(
          download,
          info: () => _infoOf(download, run),
          priority: on.priority,
          scope: on.scope,
        );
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
      run.installed.add(download.id);
      if (download.why == _Why.update) on.updated.add(download.entry.name);
      tell(CatalogItemState.updated);
    } finally {
      run.infos.remove(download);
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
    final batch = CatalogBatch(_cs, ledger: _ledger)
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

  /// The entries of [entries], listed by the repository stored at
  /// [repositoryUrl], that are [plugin]'s.
  static List<CloudStreamEntry> _offered(
    List<CloudStreamEntry>? entries,
    String repositoryUrl,
    ExtensionId plugin,
  ) {
    if (entries == null || plugin.system != _cs) return const [];
    final slug = ExtensionIds.cloudStreamSlug(repositoryUrl);
    return [
      for (final entry in entries)
        if ('$slug/${entry.internalName}' == plugin.id) entry,
    ];
  }

  /// The highest version of [entries], the first of it; or null.
  static CloudStreamEntry? _best(List<CloudStreamEntry> entries) {
    CloudStreamEntry? best;
    for (final entry in entries) {
      if (best == null || entry.version > best.version) best = entry;
    }
    return best;
  }

  /// [download]'s `.cs3`, fetched at [priority] under [scope], capped at
  /// [kCloudStreamPluginMaxBytes], written to a staged file beside its new
  /// path, with the details its commit writes, of the plugin's [info], read
  /// before anything is sent. It holds no lock. An answer that doesn't open as
  /// a zip, a login page say, is [CatalogBadArchive] before anything is
  /// written, so it never takes an installed plugin's place. A failure deletes
  /// the staged file and throws typed: a throw that is neither a cancel nor a
  /// [CatalogError] is [CatalogUnexpected], named by the label of the address
  /// fetched (Ruling 2H-38).
  Future<_Staged> _stage(
    _Download download, {
    required Future<Map<String, Object?>> Function() info,
    required CallPriority priority,
    required CallScope scope,
  }) async {
    final entry = download.entry;
    var label = cloudStreamLabelOf(entry.url);
    File? staged;
    try {
      final plugin = await info();
      final address = cloudStreamFetchAddress(entry.url.replaceAll(' ', '%20'));
      final source = _webSource(address);
      label = source.label;
      final answer = await _fetcher.fetch(
        Uri.parse(address),
        source: source,
        maxBytes: kCloudStreamPluginMaxBytes,
        priority: priority,
        scope: scope,
        timeout: kCatalogDownloadTimeout,
      );
      if (answer is! CatalogFetched) {
        // No etag was sent: an answer is never 304.
        throw CatalogUnexpected(
          system: _cs,
          subject: label,
          cause: StateError('unchanged'),
        );
      }
      if (!_opensAsZip(answer.body)) {
        throw CatalogBadArchive(
          system: _cs,
          subject: label,
          cause: 'it is no zip archive',
        );
      }
      final file = _fileOf(download.source.url, entry);
      final one = staged = CatalogBatch.stagedFileFor(
        File('${_root().path}/$file'),
      );
      _staging.add(catalogPathKey(one.path));
      await one.parent.create(recursive: true);
      await one.writeAsBytes(answer.body, flush: true);
      final row = download.row;
      final details = await cloudStreamDetails(
        info: plugin,
        repositoryUrl: download.source.url,
        file: file,
        previous: (row?.installed ?? false)
            ? await _plugins().details(download.id)
            : null,
      );
      return _Staged(
        download,
        ExtensionPluginInstall(
          id: download.id,
          expectedVersion: row?.installedVersion,
          expectedRepositoryUrl: row?.repositoryUrl,
          version: '${entry.version}',
          repositoryUrl: download.source.url,
          name: entry.name,
          detailsJson: details,
        ),
        one,
      );
    } on Object catch (error) {
      if (staged case final file?) {
        await _deleteQuietly(file);
        _staging.remove(catalogPathKey(file.path));
      }
      if (error is ExtensionCancelled || error is CatalogError) rethrow;
      throw CatalogUnexpected(system: _cs, subject: label, cause: error);
    }
  }

  /// Whether [body] opens with `PK`, as every zip does.
  static bool _opensAsZip(Uint8List body) =>
      body.length >= 2 && body[0] == 0x50 && body[1] == 0x4B;

  /// All that the listing [download] was planned from says of its plugin, read
  /// from the row the pass's check wrote it to. The first download from a
  /// repository reads it for those after it too, so that a hundred updates
  /// don't go through one long listing a hundred times. A row changed since
  /// fails the download that finds it so, or drops it, when it changed hands.
  Future<Map<String, Object?>> _infoOf(_Download download, _Run run) async {
    if (run.infos.remove(download) case final info?) return info;
    final url = download.source.url;
    final stored = await _repositories().withListing(_cs, url);
    final left = [
      for (final other in run.downloads.skipWhile(
        (other) => !identical(other, download),
      ))
        if (other.source.url == url) other,
    ];
    final infos = await readCloudStreamInfos(stored?.listingJson ?? '', [
      for (final other in left) other.entry,
    ]);
    for (final (index, other) in left.indexed) {
      if (infos[index] case final info?) run.infos[other] = info;
    }
    return run.infos.remove(download) ??
        (throw StateError('the listing has no such plugin'));
  }

  /// Each registered utility plugin, unloaded and loaded under [run]'s
  /// scope, outside the lock: how many were tried. A pass that is stopped ends
  /// here.
  ///
  /// - **A plugin this pass installed is skipped,** as v2 skipped one it had
  ///   just installed (Ruling 2H-57 M3): the join's load-once loads the new
  ///   version.
  /// - **The unload waits [_unloadBound] at most,** and ends at once on the
  ///   pass's cancel, which stops the pass (Ruling 2H-57 I2): the engine
  ///   answers it after the plugin's own code and behind any load under way.
  ///   One that outlasts the bound is warned of by label, and its load
  ///   skipped, since it would queue behind the same engine.
  /// - **A load that fails** is the runtime's to remember for the session
  ///   (2F's memory), warned of by label, and the pass goes on.
  Future<int> _utilities(_Run run) async {
    final on = run.on;
    final List<ExtensionId> ids;
    try {
      ids = [
        for (final source in _runtime().sources)
          if (source.providers.isEmpty &&
              source.extractors == 0 &&
              !run.installed.contains(source.id))
            source.id,
      ];
    } on Object catch (error) {
      _warn(
        'CloudStream: the registered plugins could not be read '
        '(${error.runtimeType})',
      );
      return 0;
    }
    var tried = 0;
    for (final id in ids) {
      await on.beforeFetch();
      on.beforeCommit();
      tried++;
      try {
        final runtime = _runtime();
        switch (await _unloadWithin(runtime, id, on.scope)) {
          case _Unloaded.cancelled:
            on.beforeCommit();
          case _Unloaded.late:
            _warn(
              'CloudStream: ${id.label} was not unloaded within '
              '${_unloadBound.inSeconds} s; its load is skipped',
            );
            continue;
          case _Unloaded.done:
            await runtime.load(id, scope: on.scope);
        }
      } on ExtensionCancelled {
        on.beforeCommit();
        _warn('CloudStream: ${id.label} was not loaded (cancelled)');
      } on ExtensionFailure catch (failure) {
        _warn('CloudStream: ${id.label} did not load (${failure.kind})');
      } on Object catch (error) {
        _warn('CloudStream: ${id.label} did not load (${error.runtimeType})');
      }
    }
    return tried;
  }

  /// [id] unloaded on [runtime], waited for [_unloadBound] at most, and
  /// given up at once when [scope] is cancelled. The runtime's unload takes
  /// no scope, and goes on by itself.
  static Future<_Unloaded> _unloadWithin(
    CloudStreamRuntime runtime,
    ExtensionId id,
    CallScope scope,
  ) async {
    final done = Completer<_Unloaded>();
    void end(_Unloaded how) {
      if (!done.isCompleted) done.complete(how);
    }

    final bound = Timer(_unloadBound, () => end(_Unloaded.late));
    unawaited(scope.whenCancelled.then((_) => end(_Unloaded.cancelled)));
    unawaited(
      runtime
          .unload(id)
          .then(
            (_) => end(_Unloaded.done),
            onError: (Object _) => end(_Unloaded.done),
          ),
    );
    try {
      return await done.future;
    } finally {
      bound.cancel();
    }
  }

  /// Ruling 2H-19's reconcile, under the lock, as SkyStream's is (plans 6C-4
  /// and 6C-3), at the start of each pass, [alone] in one that doesn't go over
  /// the whole system: each installed row whose `file`, resolved as
  /// `CloudStreamPluginSource.readAll` resolves it, is missing stays installed
  /// and gets an `install` failure row, in a write of its own. That row marks
  /// it (`ExtensionPluginRecord.filesMissing`): it runs nowhere, and each pass
  /// that updates fetches it again, until an install clears the row. One marked
  /// before keeps the row it has, which may tell why the last fetch failed, and
  /// one whose file is back loses it. A row whose details do not read is left:
  /// whether its file is there cannot be told. Nothing else is written, and
  /// nothing is sent.
  ///
  /// **It says "gone" only of what it can tell**: nothing while `plugins/`
  /// can't be read, or, [alone], isn't there ([mayTellGone]); and nothing of a
  /// plugin whose repository's folder can't be read. [alone], it passes over a
  /// plugin that a person is installing right now
  /// ([CatalogLedger.isInstalling]). The next look tells.
  ///
  /// Then, once a launch, the sweep ([_sweep]) deletes each
  /// plugin's own files other than its current one, and leftover staged files,
  /// and counts files with no row in one log line.
  Future<void> _reconcile({bool alone = false}) async {
    final installed = await _plugins().installedWithDetails(_cs);
    final plugins = Directory('${_root().path}/plugins');
    if (installed.isNotEmpty && !await mayTellGone(plugins, alone: alone)) {
      return;
    }
    final sources = await _sourcesOf(installed);
    final batch = CatalogBatch(_cs);
    var found = false;
    for (final (row, _) in installed) {
      final source = sources[row.id];
      if (source == null || (alone && _ledger.isInstalling(row.id))) continue;
      final missing = await _isGone(File(source.filePath));
      if (missing == null || missing == row.filesMissing) continue;
      found = true;
      if (missing) {
        batch.fail(
          ExtensionFailureWrite(
            id: row.id,
            kind: ExtensionFailureKinds.install,
            message: storedFilesMissing,
          ),
        );
      } else {
        batch.clear(row.id, kind: ExtensionFailureKinds.install);
      }
    }
    if (found) {
      await batch.commit(
        store: _writes(),
        repositories: _repositories(),
        at: _clock.now(),
      );
    }
    if (_swept) return;
    await _sweep();
    _swept = true;
  }

  /// Whether [file] is gone; null while the folder it belongs in can't be read,
  /// so nobody can say.
  static Future<bool?> _isGone(File file) async {
    if (await file.exists()) return false;
    return await lookAtFolder(file.parent) == FolderLook.unreadable
        ? null
        : true;
  }

  /// [installed]'s sources, as `CloudStreamPluginSource.readAll` reads them
  /// under [root], by id: a row whose details do not read is left out.
  Future<Map<ExtensionId, CloudStreamPluginSource>> _sourcesOf(
    List<(ExtensionPluginRecord, String?)> installed,
  ) async => {
    for (final source in await CloudStreamPluginSource.readAll(
      installed,
      cloudStreamRoot: _root().path,
    ))
      source.id: source,
  };

  /// The row of [url] as it is now, whatever its state; null when there is
  /// none.
  Future<ExtensionRepository?> _rowAt(String url) =>
      _repositories().at(_cs, url);

  /// The repository at [url] as its row now is, with what its listing says,
  /// the two read together; null when there is no such row. Its listing's
  /// text is let go here. One that will not read is warned of, by its label,
  /// and spoils its own repository alone.
  Future<_Repo?> _repoAt(String url) async {
    final stored = await _repositories().withListing(_cs, url);
    return stored == null ? null : await _repoOf(stored);
  }

  Future<_Repo> _repoOf(
    ({ExtensionRepository row, String? listingJson}) stored,
  ) async {
    final (:row, :listingJson) = stored;
    if (listingJson == null) return _Repo(row, 0, null);
    final listing = await readCloudStreamRow(listingJson);
    if (listing == null) {
      _warn(
        'CloudStream: ${cloudStreamLabelOf(row.url)}: its stored listing '
        'could not be read',
      );
    }
    return _Repo(row, listingJson.length, listing);
  }

  /// What the repository at [url] offers as [plugin], the highest version its
  /// stored listing lists, and all the listing says of it, both of one read of
  /// its row; null when it is not active, or does not list it. The listing's
  /// text is let go here.
  Future<({CloudStreamEntry entry, Map<String, Object?> info})?> _offerOf(
    ExtensionId plugin,
    String url,
  ) async {
    final stored = await _repositories().withListing(_cs, url);
    if (stored == null) return null;
    final repo = await _repoOf(stored);
    if (!repo.isActive) return null;
    final entry = _best(_offered(repo.listing?.entries, url, plugin));
    if (entry == null) return null;
    final infos = await readCloudStreamInfos(stored.listingJson!, [entry]);
    return (entry: entry, info: infos.single!);
  }

  /// The plugin rows as they are now, by id.
  Future<Map<ExtensionId, ExtensionPluginRecord>> _pluginRows() async => {
    for (final row in await _plugins().list(_cs)) row.id: row,
  };

  /// The text of the listing stored for [repo], read now
  /// ([catalogStoredListing]); null when there is none.
  Future<String?> _storedOf(_Repo repo) => catalogStoredListing(
    repo.row,
    repositories: _repositories,
    label: cloudStreamLabelOf(repo.url),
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

  /// The ids with a failure row of [kind], as they are now.
  Future<Set<ExtensionId>> _failingIds(String kind) async => {
    for (final failure in await _failures().list(system: _cs))
      if (failure.kind == kind) failure.id,
  };

  /// The stored addresses of the active repositories, as they are now.
  Future<Set<String>> _activeRepositories() async => {
    for (final row in await _repositories().list(_cs))
      if (row.state == _active &&
          row.kind == ExtensionRepository.repositoryKind)
        row.url,
  };

  /// [at] as the store keeps a time and reads it back: UTC, to the
  /// millisecond (NR3-1).
  static DateTime _stored(DateTime at) => DateTime.fromMillisecondsSinceEpoch(
    at.millisecondsSinceEpoch,
    isUtc: true,
  );

  /// A new row for [url], named by [fetched], appended, checked and updated
  /// at [at].
  static ExtensionRepository _newRow(
    String url,
    _Fetched fetched,
    DateTime at,
  ) => ExtensionRepository(
    system: _cs,
    url: url,
    kind: ExtensionRepository.repositoryKind,
    state: _active,
    addedAt: at,
    name: fetched.name,
    lastCheckedAt: at,
    lastUpdatedAt: at,
  );

  /// The check [fetched] makes of [url]: its time, the document's etag and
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

  /// The ids of the plugins [entries] lists, as the repository stored at
  /// [repositoryUrl] lists them.
  static Set<ExtensionId> _idsOf(
    String repositoryUrl,
    List<CloudStreamEntry> entries,
  ) {
    final slug = ExtensionIds.cloudStreamSlug(repositoryUrl);
    return {
      for (final entry in entries)
        cloudStreamPluginId(slug, entry.internalName),
    };
  }

  /// [repo] as a screen shows it, with the plugins its listing offers, from
  /// their rows in [plugins], those in [seen] seen since they were read.
  CatalogRepositoryView _viewOf(
    _Repo repo,
    Map<ExtensionId, ExtensionPluginRecord> plugins, {
    Set<ExtensionId> seen = const {},
  }) {
    final offered = <String, CloudStreamEntry>{};
    for (final entry in repo.listing?.entries ?? const <CloudStreamEntry>[]) {
      final best = offered[entry.internalName];
      if (best == null || entry.version > best.version) {
        offered[entry.internalName] = entry;
      }
    }
    final slug = ExtensionIds.cloudStreamSlug(repo.url);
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
            plugins[cloudStreamPluginId(slug, entry.internalName)],
            slug,
            seen: seen,
          ),
      ],
    );
  }

  static CatalogPackageView _packageOf(
    CloudStreamEntry entry,
    _Repo repo,
    ExtensionPluginRecord? row,
    String slug, {
    required Set<ExtensionId> seen,
  }) {
    final installed = row?.installed ?? false;
    final version = int.tryParse(row?.installedVersion ?? '');
    final id = cloudStreamPluginId(slug, entry.internalName);
    return CatalogPackageView(
      id: id,
      name: entry.name,
      version: '${entry.version}',
      installedVersion: row?.installedVersion,
      enabled: row?.enabled ?? true,
      isNew:
          !installed &&
          row?.seenAt == null &&
          !seen.contains(id) &&
          repo.row.lastUpdatedAt != null,
      updateAvailable:
          installed &&
          row?.repositoryUrl == repo.url &&
          version != null &&
          entry.version > version,
    );
  }

  /// Where the plugin [entry] of the repository stored at [repositoryUrl]
  /// goes, relative to [root]: `plugins/<slug10>/<name>@<version>.cs3`.
  static String _fileOf(String repositoryUrl, CloudStreamEntry entry) =>
      'plugins/${ExtensionIds.cloudStreamSlug(repositoryUrl)}/'
      '${cloudStreamFileName(entry.internalName)}@${entry.version}.cs3';

  /// The repository slug and the internal name of [id], as
  /// `ExtensionIds.cloudStream` joins them; no slug for an id with no `/`.
  static (String?, String) _partsOf(ExtensionId id) {
    final at = id.id.indexOf('/');
    return at < 0
        ? (null, id.id)
        : (id.id.substring(0, at), id.id.substring(at + 1));
  }

  /// [id]'s file as a case-insensitive volume names it: its repository's
  /// folder and its file's name ([cloudStreamFileName]), folded to one case.
  /// Two plugins of one key would share their files (Rulings 2H-20 I8 and
  /// 2H-39 I4).
  static String _fileKey(ExtensionId id) {
    final (slug, internalName) = _partsOf(id);
    return _fold('${slug ?? ''}/${cloudStreamFileName(internalName)}');
  }

  /// Whether an installed row of [rows] other than [plugin]'s own has its
  /// file key ([_fileKey]).
  static bool _clashes(
    ExtensionId plugin,
    Iterable<ExtensionPluginRecord> rows,
  ) {
    final key = _fileKey(plugin);
    return rows.any(
      (row) => row.id != plugin && row.installed && _fileKey(row.id) == key,
    );
  }

  /// Throws [CatalogNameClash] when [_clashes] holds.
  static void _refuseClash(
    ExtensionId plugin,
    Iterable<ExtensionPluginRecord> rows,
  ) {
    if (_clashes(plugin, rows)) {
      throw CatalogNameClash(system: _cs, subject: plugin.label);
    }
  }

  /// The name of the registered plugin [plugin], as the report names the
  /// plugin that added a repository: `CloudStream` when it is not known, as
  /// v2 named it.
  String _pluginName(ExtensionId? plugin) {
    if (plugin != null) {
      try {
        for (final source in _runtime().sources) {
          if (source.id == plugin) return source.name;
        }
      } on Object {
        // The runtime cannot be read: the system's own name.
      }
    }
    return 'CloudStream';
  }

  /// The source of a fetch of [address], which names its call, its check
  /// and its failure: an id of the address, whose label is its host alone
  /// (Ruling 2H-6). An address that is no web address is
  /// [CatalogNotARepository] here, unsent, named by its host alone or
  /// `cloudstream`, so its path, which can hold a key, never reaches a
  /// subject, a row or a log line. [typed] is [CatalogFetcher.fetch]'s.
  static ExtensionId _webSource(String address, {bool typed = false}) {
    final url = Uri.tryParse(address);
    if (url == null || !isWebAddress(url)) {
      throw CatalogNotARepository(
        system: _cs,
        subject: cloudStreamLabelOf(address),
        cause: 'the address is no web address',
        code: catalogCodeOfNoAddress(typed: typed),
      );
    }
    return ExtensionId(_cs, address);
  }

  /// The steps of [on]'s fetches: each a step of its own, after its
  /// `beforeStep` (Ruling 2H-76), and under no lock (plan 6C-3).
  static _Steps _passSteps(CatalogPassRun on) {
    Future<T> step<T>(Future<T> Function() fetch) async {
      await on.beforeFetch();
      return fetch();
    }

    return step;
  }

  /// An add's fetch, a person's or a plugin's: no step of a pass's.
  static Future<T> _asItIs<T>(Future<T> Function() fetch) => fetch();

  void _ensureOurs(ExtensionId plugin) {
    if (plugin.system != _cs) {
      throw ArgumentError.value(
        plugin.system,
        'plugin',
        'not a CloudStream id',
      );
    }
  }

  /// Writes [line] to the log as a warning. A log that throws does no harm.
  void _warn(String line) => _note(line, warning: true);

  /// Writes [line] to the log. A log that throws does no harm.
  void _note(String line, {bool warning = false}) {
    try {
      _log?.call(line, warning: warning);
    } on Object {
      // Nothing more to do.
    }
  }
}
