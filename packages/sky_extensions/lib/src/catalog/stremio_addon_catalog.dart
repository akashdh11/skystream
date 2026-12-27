/// Stremio's catalog (plan 2H-3, Ruling 2H-1): the person's add-ons, each one
/// its `addon` repository row, and Stremio's step of the update pass.
///
/// 2G's `StremioCatalog` is another thing: a catalog an add-on's manifest
/// lists. This is the system's [ExtensionCatalog].
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        DownloadRecordStore,
        ExtensionCatalogStore,
        ExtensionIds,
        ExtensionRepository,
        ExtensionRepositoryCheck,
        ExtensionRepositoryStore,
        ReaddressedDownloads,
        ReaddressedHistory,
        WatchedAddresses;

import '../logging/extension_log.dart';
import '../model/answer_shape.dart';
import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../stremio/stremio_addon.dart';
import '../stremio/stremio_address.dart';
import '../stremio/stremio_builtins.dart';
import '../stremio/stremio_manifest.dart';
import '../stremio/stremio_runtime.dart';
import 'catalog_batch.dart';
import 'catalog_error.dart';
import 'catalog_fault.dart';
import 'catalog_fetcher.dart' show kCatalogListingFetchMaxBytes;
import 'catalog_ledger.dart';
import 'catalog_lock.dart';
import 'catalog_pass_run.dart';
import 'catalog_removal.dart';
import 'catalog_report.dart';
import 'catalog_step.dart';
import 'catalog_versions.dart';
import 'extension_catalog.dart';
import 'which_system.dart';

/// One active add-on row as read: the row, its listing, and the manifest the
/// listing holds (null for none, or for one that will not read).
typedef _Stored = ({
  ExtensionRepository row,
  String? listingJson,
  StremioManifest? manifest,
});

/// What a lookup learnt of an add-on whose stored manifest is unknown: its
/// row as it was read, at the ledger's moment `since`, the listing stored for
/// it then, and what its address answered.
typedef _Learnt = ({
  ExtensionRepository row,
  String? listingJson,
  int since,
  StremioManifestAnswer answer,
});

/// How long an add waits for its lookups, all together, unless a test gives
/// another (`lookupMost`): they are not what the person waits for.
const Duration _lookupMost = Duration(seconds: 1);

/// Where an add-on's address is kept besides its own row: with what was watched
/// and downloaded from it, and with its host's site check. The getters are read
/// at each use, and give the app's one store each: a store knows which
/// addresses it was told to forget.
final class StremioAddressPlaces {
  const StremioAddressPlaces({
    required this.history,
    required this.downloads,
    required this.siteCheck,
    required this.dropReplaced,
  });

  final WatchedAddresses Function() history;
  final DownloadRecordStore Function() downloads;

  /// Takes an address out of what is kept of the sites' checks, whichever site
  /// it is kept with, and ends once that is saved.
  final Future<void> Function(String address) siteCheck;

  /// Takes the rows as they were before off the disk: the log beside the
  /// database's file still holds them (`ExtensionDataStore.dropReplaced`).
  final Future<void> Function() dropReplaced;
}

/// An add-on that [StremioAddonCatalog.forget] forgot, with all that
/// [StremioAddonCatalog.addAgain] needs. The page keeps it while it is open, and
/// nothing else does. It shows no address.
final class ForgottenAddon {
  const ForgottenAddon._(this._row, this._history, this._downloads);

  /// One that was watched and downloaded from nowhere, for a stand-in of
  /// [CatalogAddons].
  @visibleForTesting
  const ForgottenAddon.of(this._row)
    : _history = ReaddressedHistory.none,
      _downloads = ReaddressedDownloads.none;

  final ExtensionRepository _row;
  final ReaddressedHistory _history;
  final ReaddressedDownloads _downloads;

  /// What it calls itself, when it said.
  String? get name => _row.name;
}

/// A catalog whose repositories are add-ons, each by itself: they stand in the
/// person's order, and one that goes takes its address with it.
abstract interface class CatalogAddons implements ExtensionCatalog {
  /// [StremioAddonCatalog.forget].
  Future<ForgottenAddon?> forget(String url);

  /// [StremioAddonCatalog.addListed].
  Future<CatalogRepositoryView> addListed(
    String address, {
    required CallScope scope,
  });

  /// [StremioAddonCatalog.addAgain].
  Future<CatalogRepositoryView> addAgain(
    ForgottenAddon addon, {
    required CallScope scope,
  });

  /// [StremioAddonCatalog.move].
  Future<({int place, int of})?> move(String url, {required int by});
}

/// Stremio's catalog: the person's add-ons, and Stremio's step of the update
/// pass.
///
/// - **An add-on is its row,** of kind `addon`. Its listing is its manifest
///   as the add-on served it, re-encoded (Ruling 2G-9), fetched through 2G's
///   [StremioRuntime.fetchManifest], and Stremio's join registers the active
///   rows on the runtime. Stremio has no plugin files: an add-on is installed
///   by adding its address, so [install] and [uninstall] throw
///   `UnsupportedError`, and [markSeen] does nothing (Rulings 2H-1 and 2H-14).
/// - **The stored address** is `ExtensionIds.normalizeStremioAddress`'s, as
///   v2 stored it and 2C imported it, so a re-add lands on its row (Ruling
///   2H-11).
/// - **One add-on per manifest id.** An add or a re-add whose manifest's id
///   is an active add-on's, at another address (a second configuration of the
///   add-on), replaces it, and takes its place and switch, as v2's install
///   replaced the first configuration in its slot (Rulings 2H-11 and 2H-26):
///   - the add's one write sets the active row removed, and adds the new row
///     at that row's position with its switch, or sets a re-added row active;
///   - that write sets no position or switch on a row that is there, so a
///     re-added row is given the replaced row's first, while it is still
///     removed (`setEnabled`, and a `reorder` that lists it just before the
///     replaced row), under the same lock (Ruling 2H-30). A removed row is
///     no add-on the runtime has, so the add's write is the one that changes
///     what the runtime sees.
///
///   An active add-on whose stored manifest is unknown (none, or one that
///   will not read) is looked up first to learn its id, in the background,
///   so no bot check asks the person about an add-on they are not adding,
///   and what the lookup learns is kept as that add-on's check. One whose
///   last check failed is not looked up, and one whose lookup fails, or takes
///   longer than a second, is left as it is. Only then can two configurations
///   of one add-on both stay active, until the person removes one: a pass
///   writes no state, so it never resolves them. A manifest with no id is no
///   add-on's.
/// - **The two built-ins** (Cinemeta and OpenSubtitles v3, [StremioBuiltIns]):
///   a copy of one at another address counts as it, by its manifest's id
///   (6G-R7). Removing a copy also notes the built-in's own address as
///   removed, which is what says that the person wants none of it; and one
///   that is added again is switched on, where any other add-on keeps its
///   switch.
/// - **What goes is forgotten** (6G-R8 and 6G-R9): the address of an add-on
///   that is removed with [forget], or replaced by another configuration, stays
///   nowhere: its row goes, and what was watched and downloaded from it loses
///   the address, or gets the new one ([StremioAddressPlaces]). An app that
///   ended in between leaves a removed row, which the next pass forgets
///   ([update]). The two built-ins' own addresses hold nothing: their rows
///   stay, as removed.
/// - **The lock.** Every method that writes holds the catalog's one
///   [CatalogLock] for its rows alone: fetches hold none, so a person's action
///   never waits for a host (plan 6C-3, R6; Ruling 2H-10 held it for each).
///   What was fetched is looked at again under the lock before it is written:
///   the [CatalogLedger] says whether its add-on was added or removed since,
///   and then it is dropped, without a word.
/// - **A pass writes as it goes** (plan 6C-3; Rulings 2H-8 and 2H-10 wrote all
///   of it in one commit at its end): each check by itself, once it is
///   fetched. What it has written stays when it is given up.
/// - **Secrets.** An add-on's address can hold the person's key. An add-on is
///   named by its `ExtensionId.label`, which keeps only the host, and every
///   message a row or an error keeps is a [CatalogError]'s own: no log
///   line, failure or check source holds an address.
/// - **Reads** go through the getters given, at each use (Ruling 2H-1).
final class StremioAddonCatalog implements CatalogAddons {
  /// A catalog over the runtime [runtime] gives, the rows of [repositories],
  /// written through [writes]. The getters are read at each use, so the
  /// runtime and the stores may be rebuilt under the catalog. [log] takes the
  /// warning of a stored manifest that will not read, by label; [clock] gives
  /// the time every write stores, the real one unless given.
  ///
  /// [listingMaxBytes] is the longest listing a row may store,
  /// [kCatalogListingFetchMaxBytes] (Ruling 2H-79). A test gives a smaller
  /// one to show the bound: a manifest is fetched at most
  /// [kStremioManifestMaxBytes], 1 MiB, and its re-encode writes at most
  /// about 4.8 times that, so no add-on reaches the bound itself.
  /// [lookupMost] is how long an add waits for its lookups, a second, for
  /// tests too.
  StremioAddonCatalog({
    required this._runtime,
    required this._repositories,
    required this._writes,
    required this._places,
    this._log,
    Clock? clock,
    @visibleForTesting this._listingMaxBytes = kCatalogListingFetchMaxBytes,
    @visibleForTesting Duration lookupMost = _lookupMost,
  }) : _clock = clock ?? const Clock(),
       _lookups = lookupMost;

  final StremioRuntime Function() _runtime;
  final ExtensionRepositoryStore Function() _repositories;
  final ExtensionCatalogStore Function() _writes;
  final StremioAddressPlaces _places;
  final ExtensionLog? _log;
  final Clock _clock;
  final int _listingMaxBytes;
  final Duration _lookups;

  /// The longest listing a row may store: [kCatalogListingFetchMaxBytes]
  /// unless a test gave another (Ruling 2H-80 (4)).
  @visibleForTesting
  int get listingMaxBytes => _listingMaxBytes;

  /// Stremio's one lock (Ruling 2H-10).
  final CatalogLock _lock = CatalogLock();

  /// What the catalog wrote, for its commits to compare with.
  late final CatalogLedger _ledger = CatalogLedger(_stremio, _repositories);

  static const _stremio = ExtensionSystem.stremio;
  static const _active = ExtensionRepository.activeState;
  static const _removed = ExtensionRepository.removedState;

  @override
  ExtensionSystem get system => _stremio;

  /// The active add-ons, in position order, switched on or not. Each is named
  /// by its row's name, else by its stored manifest's. An add-on has no
  /// packages. It sends no request, and holds no lock.
  @override
  Future<List<CatalogRepositoryView>> repositories() async => [
    for (final stored in await _addonsOf(
      await _repositories().withListings(_stremio),
    ))
      _viewOf(
        stored.row,
        name: stored.row.name ?? stored.manifest?.name,
        needsSetup:
            stored.manifest?.behaviorHints.configurationRequired ?? false,
      ),
  ];

  /// Adds the add-on at [address]: its manifest is fetched under [scope], at
  /// `CallPriority.onScreen`, so a person waits on a bot check, holding no
  /// lock, and then the add's rows are written in one write, under the lock.
  ///
  /// - **An active address** is [CatalogAlreadyAdded], which names it, and
  ///   nothing is fetched.
  /// - **A removed one** is added again in place: its row is set active,
  ///   keeping its position and switch, with the listing fetched now. One of
  ///   the two built-ins is switched on.
  /// - **A new one** is appended, at the system's highest position + 1,
  ///   switched on.
  /// - **A second configuration** of an active add-on replaces it, and takes
  ///   its place and switch (see the class); the view says so
  ///   ([CatalogRepositoryView.replaced]). The active add-ons whose stored
  ///   manifest is unknown are looked up first to learn their ids, all at once,
  ///   in the background, for a second together: what a lookup learns is kept
  ///   as that add-on's check, one whose last check failed is skipped, and one
  ///   whose lookup fails or takes longer is left as it is.
  /// - **Somebody else was faster** (plan 6C-3): when the address was added
  ///   while this fetched, it is [CatalogAlreadyAdded], as if it had been there
  ///   from the start; when it was added and removed again, the removal stands,
  ///   and this ends as a cancel does.
  ///
  /// Each check stores the listing, the manifest's name and the time, which
  /// is `lastUpdatedAt` too for a new row, and for a re-added one whose
  /// listing changed.
  ///
  /// It fails typed: an address that is no add-on's, one with no manifest
  /// there, or one that answers something that is no JSON or broken JSON
  /// ([kStremioNotJson], [kStremioMalformedJson]) is [CatalogNotARepository];
  /// a bot check only a person can pass is [CatalogNeedsPerson], naming its
  /// host; any other failure of the fetch is [CatalogUnreachable]; a listing
  /// longer than [kCatalogListingFetchMaxBytes] is [CatalogTooLarge] (Ruling
  /// 2H-79); any other throw that is neither a cancel nor a [CatalogError]
  /// is [CatalogUnexpected], named by the address's label (M2). A cancel of
  /// [scope] is never one: it throws `ExtensionCancelled`, and nothing is
  /// written. Once its write has landed it returns normally (M2): the view
  /// is read back, or, when that read fails, built from what the add's batch
  /// wrote, and the failure warned of by label and type.
  @override
  Future<CatalogRepositoryView> addRepository(
    String address, {
    required CallScope scope,
  }) => _addTyped(address, scope);

  /// Adds the add-on at [address], which a directory lists, as [addRepository]
  /// adds one, but never in the place of another: a listed one has nobody's
  /// setup, and its server alone says which add-on it is. When one with its id
  /// is there, that one stays as it is, and this is [CatalogAlreadyAdded] with
  /// its address and name.
  @override
  Future<CatalogRepositoryView> addListed(
    String address, {
    required CallScope scope,
  }) => _addTyped(address, scope, mayReplace: false);

  /// Adds the add-on that [forget] forgot, as [addRepository] adds one, at the
  /// place and with the switch it had, and gives its address back to what was
  /// watched and downloaded from it. It fails as [addRepository] does, and can
  /// be asked again then.
  @override
  Future<CatalogRepositoryView> addAgain(
    ForgottenAddon addon, {
    required CallScope scope,
  }) => _addTyped(addon._row.url, scope, again: addon);

  Future<CatalogRepositoryView> _addTyped(
    String address,
    CallScope scope, {
    ForgottenAddon? again,
    bool mayReplace = true,
  }) async {
    try {
      return await _add(address, scope, again: again, mayReplace: mayReplace);
    } on ExtensionCancelled {
      rethrow;
    } on CatalogError {
      rethrow;
    } on Object catch (error) {
      throw CatalogUnexpected(
        system: _stremio,
        subject: ExtensionIds.stremio(
          ExtensionIds.normalizeStremioAddress(address),
        ).label,
        cause: error,
      );
    }
  }

  Future<CatalogRepositoryView> _add(
    String address,
    CallScope scope, {
    required bool mayReplace,
    ForgottenAddon? again,
  }) async {
    final url = ExtensionIds.normalizeStremioAddress(address);
    refuseLinkOfOtherSystem(
      address,
      system: _stremio,
      subject: ExtensionIds.stremio(url).label,
    );
    final since = _ledger.moment;
    final there = await _rowAt(url);
    if (there != null && there.state == _active) throw _alreadyAdded(there);
    final StremioManifestAnswer answer;
    try {
      answer = await _fetch(
        address,
        scope: scope,
        priority: CallPriority.onScreen,
      );
    } on CatalogNotARepository catch (error) {
      await _refuseByItsSystem(error, address, url: url, scope: scope);
    }
    // One that is an add-on by its id alone, and offers nothing.
    if (ifItsAddReads(answer.otherSystem, address, at: {url}) case final its?) {
      throw _isOf(its, url);
    }
    final learnt = answer.manifest.id.isEmpty
        ? const <String, _Learnt>{}
        : await _lookUp(url, scope);
    final (:row, :replaced) = await _lock.run(() async {
      final added = await _commitAdd(
        url,
        answer,
        learnt,
        scope,
        since: since,
        mayReplace: mayReplace,
        again: again,
      );
      await _forgetReplaced(added.replaced, by: url, again: again);
      return added;
    });
    CatalogRepositoryView viewOf(ExtensionRepository row) => _viewOf(
      row,
      replaced: replaced.isNotEmpty,
      needsSetup: answer.manifest.behaviorHints.configurationRequired,
      onlyBrowses: answer.manifest.onlyBrowses,
    );
    // The add has landed: from here it returns normally (M2).
    try {
      if (await _rowAt(url) case final row?) return viewOf(row);
      throw StateError('no row');
    } on Object catch (error) {
      _warn(
        'Stremio: ${ExtensionIds.stremio(url).label} was added; its view could '
        'not be read back (${error.runtimeType})',
      );
    }
    return viewOf(row);
  }

  /// Ends a person's add of [typed], which [error] ended at its address [url],
  /// as [refuseByItsSystem] ends the others' (plan 6C-R4). The parse worker has
  /// looked at the file: the catalog never has the bytes.
  ///
  /// Where the address rule made another of the address of a file
  /// ([StremioAddress.typedFileOf]), that file is asked for too, once, for the
  /// look alone.
  Future<Never> _refuseByItsSystem(
    CatalogNotARepository error,
    String typed, {
    required String url,
    required CallScope scope,
  }) async {
    final found = switch (error.cause) {
      ExtensionFailed(:final otherSystem) => otherSystem,
      _ => null,
    };
    var its = ifItsAddReads(found, typed, at: {url});
    final file = StremioAddress.typedFileOf(typed);
    if (its == null && file != null) {
      final id = ExtensionIds.stremio(url);
      final other = await _runtime().otherSystemAt(file, of: id, scope: scope);
      if (scope.isCancelled) throw ExtensionCancelled(id);
      its = ifItsAddReads(other, typed, at: {file});
    }
    throw its == null ? error : _isOf(its, url);
  }

  /// What a person added at [url] is [its].
  static CatalogNotARepository _isOf(ExtensionSystem its, String url) =>
      CatalogNotARepository.ofOtherSystem(
        system: _stremio,
        subject: ExtensionIds.stremio(url).label,
        otherSystem: its,
      );

  /// Writes the add of the add-on at [url], which answered [answer], under the
  /// lock, in one write, with what the lookups [learnt]: from the rows as they
  /// are now. Answers its row as the write left it, and the rows it took the
  /// place of. A new row has the place and the switch of [again]. It throws,
  /// and writes nothing, when [scope] was cancelled meanwhile, when somebody
  /// added the address, or removed it, since the ledger's moment [since], or
  /// when it would take another's place and not [mayReplace].
  Future<({ExtensionRepository row, List<ExtensionRepository> replaced})>
  _commitAdd(
    String url,
    StremioManifestAnswer answer,
    Map<String, _Learnt> learnt,
    CallScope scope, {
    required int since,
    required bool mayReplace,
    ForgottenAddon? again,
  }) async {
    final cancelled = ExtensionCancelled(ExtensionIds.stremio(url));
    if (scope.isCancelled) throw cancelled;
    final read = await _repositories().withListings(_stremio);
    final own = read.where((entry) => entry.row.url == url).firstOrNull;
    if (!_ledger.repositoryUnchanged(url, since: since)) {
      throw own?.row.state == _active ? _alreadyAdded(own!.row) : cancelled;
    }
    final manifest = answer.manifest;
    final batch = CatalogBatch(_stremio, ledger: _ledger);
    final replaced = manifest.id.isEmpty
        ? const <ExtensionRepository>[]
        : await _configurations(manifest.id, read, learnt, batch);
    if (!mayReplace && replaced.isNotEmpty) throw _alreadyAdded(replaced.first);

    final at = _clock.now();
    final first = replaced.firstOrNull;
    if (own == null) {
      batch.add(
        ExtensionRepository(
          system: _stremio,
          url: url,
          kind: ExtensionRepository.addonKind,
          state: _active,
          addedAt: at,
          name: manifest.name,
          position: first?.position ?? again?._row.position ?? 0,
          enabled: first?.enabled ?? again?._row.enabled ?? true,
          lastCheckedAt: at,
          lastUpdatedAt: at,
        ),
        append: first == null && again == null,
      );
    } else {
      batch.setState(url, _active);
    }
    final switchedOn = own != null && _builtInOf(url, manifest) != null;
    for (final row in replaced) {
      batch.setState(row.url, _removed);
    }
    final changed = own == null || own.listingJson != answer.listingJson;
    batch.check(
      _checkOf(url, answer, at, changed: changed),
      readState: own?.row.state ?? _active,
      readCheckedAt: own == null ? at : own.row.lastCheckedAt,
    );
    // The position a re-add that takes [first]'s place ends at, as that step
    // wrote it; null when it takes no place.
    int? placed;
    if (own != null && first != null) {
      placed = await _takePlace(
        url,
        own: own.row,
        first: first,
        enabled: switchedOn || first.enabled,
        rows: read,
      );
    } else if (switchedOn && !own.row.enabled) {
      // While its row is still removed, as [_takePlace] does it.
      await _repositories().setEnabled(_stremio, url, true);
    }
    await batch.commit(store: _writes(), repositories: _repositories(), at: at);
    final row = _added(
      url,
      own?.row,
      first,
      manifest.name,
      at,
      batch,
      changed: changed,
      placed: placed,
      switchedOn: switchedOn,
    );
    return (row: row, replaced: replaced);
  }

  /// After the add of the add-on at [by] landed, under its lock: its address may
  /// be written again, what was taken from [again] is given back, and the
  /// [replaced] ones are forgotten, with [by] in the place of their addresses.
  ///
  /// It never throws, since the add stands. What fails is warned of, and leaves
  /// a removed row for the next pass ([_forgetLeftovers]).
  Future<void> _forgetReplaced(
    List<ExtensionRepository> replaced, {
    required String by,
    ForgottenAddon? again,
  }) async {
    try {
      await _giveBack(
        by,
        history: again?._history ?? ReaddressedHistory.none,
        downloads: again?._downloads ?? ReaddressedDownloads.none,
      );
      for (final ExtensionRepository(:url) in replaced) {
        await _readdress(url, by);
        if (!_isBuiltInsOwn(url)) await _deleteRow(url);
      }
      if (replaced.isNotEmpty) await _dropReplaced();
    } on Object catch (error) {
      _warn(
        'Stremio: ${ExtensionIds.stremio(by).label} was added; what was there '
        'before it could not be forgotten yet (${error.runtimeType})',
      );
    }
  }

  /// Puts [to] in the place of the address [url] in what was watched and
  /// downloaded from it, or forgets it there with null, and takes it from the
  /// sites' checks.
  Future<void> _readdress(String url, String? to) async {
    await _places.history().readdress(url, to);
    await _places.downloads().readdress(url, to);
    await _places.siteCheck(url);
  }

  /// The add-on at [url] is there: its address may be written again, and
  /// [history] and [downloads] get it back, each whether or not the other could
  /// be written.
  Future<void> _giveBack(
    String url, {
    required ReaddressedHistory history,
    required ReaddressedDownloads downloads,
  }) async {
    try {
      await _places.history().restore(history, url);
    } finally {
      await _places.downloads().restore(downloads, url);
    }
  }

  /// Deletes the row of [url], with its manifest and its failures.
  Future<void> _deleteRow(String url) async {
    await _repositories().remove(_stremio, url);
    _ledger.listingWritten(url, 0);
  }

  /// Empties the database's log of what was forgotten. It never throws: the
  /// address is forgotten by then, and later writes go over the log too.
  Future<void> _dropReplaced() async {
    try {
      await _places.dropReplaced();
    } on Object catch (error) {
      _warn(
        "Stremio: the database's log could not be emptied yet "
        '(${error.runtimeType})',
      );
    }
  }

  /// Whether [url] is the address of one of the two built-ins, which holds
  /// nothing, and not a copy's.
  static bool _isBuiltInsOwn(String url) => _builtInOf(url, null) != null;

  /// The built-in the add-on at [url] is, serving [manifest], or null.
  static StremioAddon? _builtInOf(String url, StremioManifest? manifest) =>
      StremioBuiltIns.of(
        StremioAddon(
          id: ExtensionIds.stremio(url),
          manifestUrl: url,
          manifest: manifest,
        ),
      );

  /// That [row], an active add-on's, is there already.
  static CatalogAlreadyAdded _alreadyAdded(ExtensionRepository row) =>
      CatalogAlreadyAdded(
        system: _stremio,
        subject: ExtensionIds.stremio(row.url).label,
        url: row.url,
        name: row.name,
      );

  /// The add-on at [url] as an add's [batch] wrote it, from what the batch
  /// says it wrote: the row it positioned, for a new one, or [own] set active
  /// again, [switchedOn] or given the switch of [first], the configuration it
  /// replaces, when there is one, and the position [placed] that taking its
  /// place wrote
  /// (Ruling 2H-81 (1)); checked at [at], named [name], its listing [changed]
  /// or not. Its times are the store's form, UTC to the millisecond, as
  /// [repositories] reads them back (NR3-1).
  static ExtensionRepository _added(
    String url,
    ExtensionRepository? own,
    ExtensionRepository? first,
    String name,
    DateTime at,
    CatalogBatch batch, {
    required bool changed,
    required int? placed,
    required bool switchedOn,
  }) {
    final stamp = DateTime.fromMillisecondsSinceEpoch(
      at.millisecondsSinceEpoch,
      isUtc: true,
    );
    final positioned = batch.positioned
        .where((row) => row.url == url)
        .firstOrNull;
    final row = positioned ?? own;
    return ExtensionRepository(
      system: _stremio,
      url: url,
      kind: ExtensionRepository.addonKind,
      state: _active,
      addedAt: own == null ? stamp : own.addedAt,
      name: name,
      position: positioned?.position ?? placed ?? own?.position ?? 0,
      enabled:
          positioned?.enabled ??
          (switchedOn || (first?.enabled ?? own?.enabled ?? true)),
      lastCheckedAt: stamp,
      lastUpdatedAt: changed ? stamp : row?.lastUpdatedAt,
    );
  }

  /// Learns the ids of the active add-ons, but the one at [url], whose stored
  /// manifest is unknown (Rulings 2H-27 and 2H-30), by their stored addresses:
  /// - **a lookup** fetches its address at `CallPriority.background`, so a bot
  ///   check there asks nobody: it is no add-on the person is adding;
  /// - **all at once, for [_lookups] together** (plan 6C-3): the person waits
  ///   for the add-on they add, not for others' hosts;
  /// - **none is sent** when the add-on's last check failed (its row has a
  ///   `lastError`).
  ///
  /// A lookup that fails, or takes longer, is left out. A cancel of [scope] is
  /// the add's.
  Future<Map<String, _Learnt>> _lookUp(String url, CallScope scope) async {
    final since = _ledger.moment;
    final unknown = [
      for (final stored in await _addonsOf(
        await _repositories().withListings(_stremio),
      ))
        if (stored.manifest == null &&
            stored.row.lastError == null &&
            stored.row.url != url)
          stored,
    ];
    if (unknown.isEmpty) return const {};
    final lookups = CallScope(parent: scope);
    final most = Timer(_lookups, lookups.cancel);
    final learnt = <String, _Learnt>{};
    Future<void> lookUp(_Stored stored) async {
      final (:row, :listingJson, manifest: _) = stored;
      try {
        final answer = await _fetch(
          row.url,
          scope: lookups,
          priority: CallPriority.background,
        );
        learnt[row.url] = (
          row: row,
          listingJson: listingJson,
          since: since,
          answer: answer,
        );
      } on CatalogError {
        // Left as it is.
      } on ExtensionCancelled {
        // The time is up, or the add was cancelled.
      }
    }

    try {
      await Future.wait([for (final stored in unknown) lookUp(stored)]);
    } finally {
      most.cancel();
      lookups.detach();
    }
    if (scope.isCancelled) throw ExtensionCancelled(ExtensionIds.stremio(url));
    return learnt;
  }

  /// The active add-ons of [rows], the rows as they are at the add's commit, in
  /// their order, whose manifest's id is [id]: the other configurations of the
  /// add-on an add brings. The add's own address is never among them: an active
  /// one is already added. An add-on whose stored manifest is unknown goes by
  /// what a lookup [learnt], while nobody removed it since, and that goes into
  /// [batch], the add's write, as its check.
  Future<List<ExtensionRepository>> _configurations(
    String id,
    List<({ExtensionRepository row, String? listingJson})> rows,
    Map<String, _Learnt> learnt,
    CatalogBatch batch,
  ) async {
    final found = <ExtensionRepository>[];
    for (final (:row, listingJson: _, :manifest) in await _addonsOf(
      rows,
      quiet: true,
    )) {
      var known = manifest?.id;
      final lookup = learnt[row.url];
      if (lookup != null &&
          _ledger.repositoryUnchanged(row.url, since: lookup.since)) {
        final at = _clock.now();
        final answer = lookup.answer;
        batch.check(
          _checkOf(
            row.url,
            answer,
            at,
            changed: answer.listingJson != lookup.listingJson,
          ),
          readState: lookup.row.state,
          readCheckedAt: lookup.row.lastCheckedAt,
        );
        known ??= answer.manifest.id;
      }
      if (known == id) found.add(row);
    }
    return found;
  }

  /// The check [answer] makes of the add-on at [url]: its time and name, and
  /// the listing with `lastUpdatedAt` only when it [changed].
  static ExtensionRepositoryCheck _checkOf(
    String url,
    StremioManifestAnswer answer,
    DateTime at, {
    required bool changed,
  }) => ExtensionRepositoryCheck(
    url: url,
    at: at,
    listingJson: changed ? answer.listingJson : null,
    name: answer.manifest.name,
    updatedAt: changed ? at : null,
  );

  /// The row of [url] as it is now, whatever its state; null when there is
  /// none.
  Future<ExtensionRepository?> _rowAt(String url) async =>
      (await _repositories().list(_stremio))
          .where((row) => row.url == url)
          .firstOrNull;

  /// Gives the re-added add-on at [url], whose row read [own], the place of
  /// [first], the configuration it replaces, and the switch [enabled], where
  /// they differ (Rulings 2H-26 and 2H-30). It runs under the add's lock
  /// before the add's write, while [url]'s row is still removed and so no
  /// add-on the runtime has: the add's write, which sets [url] active and
  /// [first] removed, is then the one that changes what the runtime sees.
  /// - [url] is switched [enabled] (`setEnabled`): as [first] is, but a
  ///   built-in added again is on;
  /// - the active add-ons of [rows] are put in their order again
  ///   (`reorder`), with [url] just before [first], whose place it holds
  ///   once [first] is removed.
  ///
  /// Answers the position [url] ends at: its rank in that order, as `reorder`
  /// numbers the rows from 0, or its own when it had [first]'s already. With
  /// gaps between the positions, the rank is not [first]'s stored position.
  Future<int> _takePlace(
    String url, {
    required ExtensionRepository own,
    required ExtensionRepository first,
    required bool enabled,
    required List<({ExtensionRepository row, String? listingJson})> rows,
  }) async {
    if (own.enabled != enabled) {
      await _repositories().setEnabled(_stremio, url, enabled);
    }
    if (own.position == first.position) return own.position;
    final order = [
      for (final entry in rows)
        if (entry.row.state == _active) ...[
          if (entry.row.url == first.url) url,
          entry.row.url,
        ],
    ];
    await _repositories().reorder(_stremio, order);
    return order.indexOf(url);
  }

  /// Sets the add-on at [url], its stored address, removed, under the lock,
  /// keeping its position, switch and listing. A url with no row writes
  /// nothing.
  ///
  /// A copy of a built-in at another address leaves a row that says so at the
  /// built-in's own, in the same write and at the copy's place: removed, with
  /// no listing. A row that is there already stays as it is.
  @override
  Future<void> removeRepository(String url, {CatalogRemoval? planned}) =>
      _lock.run(() => _setRemoved(url));

  Future<void> _setRemoved(String url) async {
    final at = _clock.now();
    final batch = CatalogBatch(_stremio, ledger: _ledger)
      ..setState(url, _removed);
    if (await _notedAtItsOwn(url, at) case final noted?) {
      batch.add(noted, append: false);
    }
    await batch.commit(store: _writes(), repositories: _repositories(), at: at);
  }

  /// Nothing but the add-on itself goes, so no confirm can be out of date.
  @override
  Future<CatalogRemoval?> planRemoval(String url) async {
    final own = (await _repositories().list(_stremio))
        .where((row) => row.url == url)
        .firstOrNull;
    return own == null || own.state != ExtensionRepository.activeState
        ? null
        : CatalogRemoval();
  }

  /// Removes the active add-on at [url], its stored address, and forgets the
  /// address (6G-R8), all under the lock: in what was watched and downloaded
  /// from it, in the sites' checks, in its failures, and with its row, which
  /// goes last. So one that was cut off in between is still there, and can be
  /// removed again. Null when no add-on is active there.
  ///
  /// A built-in at its own address is only set removed, as [removeRepository]
  /// does it. A copy of one leaves the row that says so.
  ///
  /// What it gives is for [addAgain]. When a store refuses its write, the
  /// address is put back where it was, but for the site check, which needs none
  /// to go on, and it throws what stopped it: a store's `DataStoreException`, or
  /// for the site checks a `TimeoutException` (their file isn't read in time) or a
  /// `FileSystemException` (it can be neither written nor deleted). Their text holds
  /// no value.
  @override
  Future<ForgottenAddon?> forget(String url) => _lock.run(() async {
    final row = await _rowAt(url);
    if (row == null || row.state != _active) return null;
    var history = ReaddressedHistory.none;
    var downloads = ReaddressedDownloads.none;
    if (_isBuiltInsOwn(url)) {
      await _setRemoved(url);
      return ForgottenAddon._(row, history, downloads);
    }
    ExtensionRepository? noted;
    try {
      history = await _places.history().readdress(url, null);
      downloads = await _places.downloads().readdress(url, null);
      await _places.siteCheck(url);
      noted = await _noteAtItsOwn(url, ledger: _ledger);
      await _deleteRow(url);
    } on Object {
      try {
        await _giveBack(url, history: history, downloads: downloads);
        if (noted != null) await _deleteRow(noted.url);
      } on Object catch (error) {
        _warn(
          'Stremio: ${ExtensionIds.stremio(url).label} could not be removed, '
          'nor its address put back everywhere (${error.runtimeType})',
        );
      }
      rethrow;
    }
    _ledger.repositoryChanged(url);
    await _dropReplaced();
    return ForgottenAddon._(row, history, downloads);
  });

  /// Forgets each add-on that was removed and is still in a row nobody sees,
  /// with its address: one whose replacement was cut off before it was
  /// forgotten, or one that [removeRepository] left. Where an active add-on has
  /// its manifest's id, that one's address takes the place of its own.
  ///
  /// It asks nobody. With nothing left it reads the rows, and writes nothing.
  /// It never throws: what fails is warned of, and the next pass tries again.
  ///
  /// It tells the ledger nothing. The add-on wasn't there before either, and a
  /// person's add of it that is under way goes on.
  Future<void> _forgetLeftovers(CallScope scope) => _lock.run(() async {
    if (scope.isCancelled) return;
    try {
      final left = {
        for (final row in await _repositories().list(_stremio))
          if (row.kind == ExtensionRepository.addonKind &&
              row.state == _removed &&
              !_isBuiltInsOwn(row.url))
            row.url,
      };
      if (left.isEmpty) return;
      final addons = await StremioAddon.readAll([
        for (final (:row, :listingJson) in await _repositories().withListings(
          _stremio,
        ))
          if (row.state == _active || left.contains(row.url))
            (url: row.url, enabled: row.enabled, listing: listingJson),
      ]);
      String? idOf(StremioAddon addon) => switch (addon.manifest?.id) {
        final id? when id.isNotEmpty => id,
        _ => null,
      };
      final active = <String, String>{};
      for (final addon in addons) {
        if (left.contains(addon.manifestUrl)) continue;
        if (idOf(addon) case final id?) {
          active.putIfAbsent(id, () => addon.manifestUrl);
        }
      }
      for (final addon in addons) {
        final url = addon.manifestUrl;
        if (!left.contains(url)) continue;
        final by = active[idOf(addon)];
        await _readdress(url, by);
        if (by == null) await _noteAtItsOwn(url);
        await _deleteRow(url);
      }
      await _dropReplaced();
    } on Object catch (error) {
      _warn(
        'Stremio: what a removed add-on left could not be forgotten yet '
        '(${error.runtimeType})',
      );
    }
  });

  /// Notes at the built-in's own address that the copy of it at [url] was
  /// removed, and tells [ledger]. Answers the row it wrote; null when that is no
  /// copy, or when there was a row, which stays as it is.
  Future<ExtensionRepository?> _noteAtItsOwn(
    String url, {
    CatalogLedger? ledger,
  }) async {
    final at = _clock.now();
    final noted = await _notedAtItsOwn(url, at);
    if (noted == null) return null;
    final batch = CatalogBatch(_stremio, ledger: ledger)
      ..add(noted, append: false);
    final applied = await batch.commit(
      store: _writes(),
      repositories: _repositories(),
      at: at,
    );
    return applied.added.contains(noted.url) ? noted : null;
  }

  /// The row that notes, at the built-in's own address, that the person
  /// removed the copy of it at [url]; null when that is no copy of one.
  Future<ExtensionRepository?> _notedAtItsOwn(String url, DateTime at) async {
    final read = await _repositories().withListing(_stremio, url);
    if (read == null) return null;
    final (:row, :listingJson) = read;
    final addons = await StremioAddon.readAll([
      (url: url, enabled: row.enabled, listing: listingJson),
    ]);
    final builtIn = StremioBuiltIns.of(addons.single);
    if (builtIn == null || builtIn.manifestUrl == url) return null;
    return ExtensionRepository(
      system: _stremio,
      url: builtIn.manifestUrl,
      kind: ExtensionRepository.addonKind,
      state: _removed,
      addedAt: at,
      name: builtIn.name,
      position: row.position,
      enabled: true,
    );
  }

  /// Puts the add-ons in the order of [urls], their stored addresses, under
  /// the lock: Stremio's order is its priority.
  @override
  Future<void> reorderRepositories(List<String> urls) =>
      _lock.run(() => _repositories().reorder(_stremio, urls));

  /// Moves the add-on at [url], its stored address, up (negative) or down (positive)
  /// [by] that many places among the active ones, under the lock, from the order as
  /// it is by then, and no further than the first or the last. Rows between them
  /// that were removed keep their places. Answers the place it has now, from 1, [of]
  /// how many. Null when it isn't an active add-on.
  @override
  Future<({int place, int of})?> move(String url, {required int by}) {
    if (by == 0) throw ArgumentError.value(by, 'by', 'moves nothing');
    return _lock.run(() async {
      final rows = await _repositories().list(_stremio);
      final active = [
        for (final row in rows)
          if (row.state == _active) row.url,
      ];
      final from = active.indexOf(url);
      if (from < 0) return null;
      final to = (from + by).clamp(0, active.length - 1);
      if (to != from) {
        final now =
            ([...active]
                  ..removeAt(from)
                  ..insert(to, url))
                .iterator;
        await _repositories().reorder(_stremio, [
          for (final row in rows)
            row.state == _active ? (now..moveNext()).current : row.url,
        ]);
      }
      return (place: to + 1, of: active.length);
    });
  }

  /// Stremio has no plugin to install: an add-on is added by its address
  /// ([addRepository]).
  @override
  Future<void> install(
    ExtensionId plugin, {
    required String repositoryUrl,
    required CallScope scope,
    Future<void>? turn,
  }) async => throw UnsupportedError(
    'a Stremio add-on is added by its address, not installed',
  );

  /// Stremio has no plugin to uninstall: an add-on is removed by its address
  /// ([removeRepository]).
  @override
  Future<void> uninstall(ExtensionId plugin) async => throw UnsupportedError(
    'a Stremio add-on is removed by its address, not uninstalled',
  );

  /// Switches the add-on [plugin] (`ExtensionIds.stremio` of its address) on
  /// or off: its row's switch, under the lock.
  @override
  Future<void> setEnabled(ExtensionId plugin, bool enabled) =>
      _lock.run(() => _repositories().setEnabled(_stremio, plugin.id, enabled));

  /// Does nothing: an add-on lists no packages (Ruling 2H-14).
  @override
  Future<void> markSeen(String repositoryUrl) async {}

  /// Stremio's part of [pass], as far as its [CatalogPass.reach] says: each
  /// active add-on's manifest fetched again, switched on or not, in position
  /// order, under `pass.scope` at `pass.priority` (Ruling 2H-8; plan 6C-3).
  ///
  /// - **First,** without a request, each add-on that was removed and not yet
  ///   forgotten is ([_forgetLeftovers]).
  /// - **Each fetch** comes after [CatalogPass.beforeStep], and holds no lock.
  /// - **Each check** is written by itself, under the lock, unless the add-on
  ///   was removed since, though it was added again, or checked by an add: a
  ///   pass writes over nothing a person did during it, and never a switch or a
  ///   position (Ruling 2H-10). It stores the listing as it now is, with
  ///   `lastUpdatedAt`, when its text changed, the manifest's name and the
  ///   time; a failure keeps the listing and stores the error as `lastError`
  ///   ([CatalogError.stored]), and the pass goes on (Ruling 2H-4).
  /// - **The report** covers the checks that were written alone: it names in
  ///   `updated` each add-on whose stored version existed and changed
  ///   (`stremioUpdated`), and lists each failure.
  ///
  /// When `beforeStep` answers false, or a fetch ends `ExtensionCancelled`, or
  /// the pass is cancelled while a write waits for the lock, the pass is given
  /// up there: nothing more is written, and the report is `stopped`.
  @override
  Future<CatalogSystemReport> update(CatalogPass pass) =>
      CatalogPassRun.of(pass, _stremio, (on) async {
        await _forgetLeftovers(on.scope);
        await on.cover(_repositories(), (url) => _check(url, on));
      });

  /// Checks the active add-on stored at [url] for [on].
  Future<void> _check(String url, CatalogPassRun on) async {
    await on.beforeFetch();
    final since = _ledger.moment;
    final read = await _repositories().withListing(_stremio, url);
    final stored = (await _addonsOf([?read])).firstOrNull;
    if (stored == null) return;
    StremioManifestAnswer? answer;
    CatalogError? error;
    try {
      answer = await _fetch(url, scope: on.scope, priority: on.priority);
    } on CatalogError catch (caught) {
      error = caught;
    }
    final written = await _lock.run(() async {
      on.beforeCommit();
      if (!_ledger.repositoryUnchanged(url, since: since)) return false;
      final at = _clock.now();
      final batch = CatalogBatch(_stremio, ledger: _ledger)
        ..check(
          answer == null
              ? ExtensionRepositoryCheck(url: url, at: at, error: error!.stored)
              : _checkOf(
                  url,
                  answer,
                  at,
                  changed: answer.listingJson != stored.listingJson,
                ),
          readState: stored.row.state,
          readCheckedAt: stored.row.lastCheckedAt,
        );
      await batch.commit(
        store: _writes(),
        repositories: _repositories(),
        at: at,
      );
      return batch.checked.contains(url);
    });
    if (!written) return;
    on.wrote(error);
    final fetched = answer?.manifest;
    if (fetched == null ||
        !stremioUpdated(stored.manifest?.version, fetched.version)) {
      return;
    }
    on.updated.add(fetched.name);
    on.tell(
      CatalogItemStep(
        id: ExtensionIds.stremio(url),
        name: fetched.name,
        version: fetched.version,
        state: CatalogItemState.updated,
      ),
    );
  }

  /// The active add-on rows of [rows], in their order, each with its listing
  /// and the manifest the listing holds, read as Stremio's join reads them
  /// ([StremioAddon.readAll]): off the UI isolate when the listings come to
  /// 16 KiB or more, a listing that will not read warned of to the log by
  /// label, unless [quiet].
  Future<List<_Stored>> _addonsOf(
    List<({ExtensionRepository row, String? listingJson})> rows, {
    bool quiet = false,
  }) async {
    final active = [
      for (final entry in rows)
        if (entry.row.kind == ExtensionRepository.addonKind &&
            entry.row.state == _active)
          entry,
    ];
    final addons = await StremioAddon.readAll([
      for (final (:row, :listingJson) in active)
        (url: row.url, enabled: row.enabled, listing: listingJson),
    ], log: quiet ? null : _log);
    return [
      for (var i = 0; i < active.length; i++)
        (
          row: active[i].row,
          listingJson: active[i].listingJson,
          manifest: addons[i].manifest,
        ),
    ];
  }

  /// The manifest at [address], fetched under [scope] at [priority], its
  /// failure typed as [addRepository] says. A cancel goes on as it is, and
  /// so does a throw of the runtime's getter, which is no add-on's failure.
  ///
  /// This is the one choke point every listing the catalog writes passes, at
  /// an add, its lookups and a pass (Ruling 2H-79): a listing longer than
  /// the bound, [kCatalogListingFetchMaxBytes], is [CatalogTooLarge] with
  /// that limit, and nothing is written.
  Future<StremioManifestAnswer> _fetch(
    String address, {
    required CallScope scope,
    required CallPriority priority,
  }) async {
    final id = ExtensionIds.stremio(address);
    final runtime = _runtime();
    final StremioManifestAnswer answer;
    try {
      answer = await runtime.fetchManifest(
        address,
        scope: scope,
        priority: priority,
      );
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionFailure catch (failure) {
      throw _errorOf(failure, id);
    } on Object catch (error) {
      // Its text may hold the address: it goes by its type alone.
      throw CatalogUnexpected(
        system: _stremio,
        subject: id.label,
        cause: error,
      );
    }
    if (answer.listingJson.length > _listingMaxBytes) {
      throw CatalogTooLarge(
        system: _stremio,
        subject: id.label,
        limitBytes: _listingMaxBytes,
      );
    }
    return answer;
  }

  /// The messages of the failures of a manifest's fetch that say the address
  /// answered, or would have, with no add-on: it is no add-on's address, it
  /// has no manifest, or what it answered is no JSON, or broken JSON.
  static const _noAddon = {
    kStremioNotAnAddress,
    kStremioNoManifest,
    kStremioNotJson,
    kStremioMalformedJson,
  };

  /// The code of a failure whose message is one of [_noAddon]'s, with its
  /// number. An address that answered 404 has no add-on either, and says so by
  /// its code.
  static ({CatalogFaultCode code, int? number}) _noAddonCodeOf(
    ExtensionFailed failure,
  ) => switch (failure) {
    ExtensionFailed(:final int status) => (
      code: catalogCodeOfStatus(status),
      number: status,
    ),
    ExtensionFailed(message: kStremioNotAnAddress, :final extension) => (
      code: extension.id.isEmpty
          ? CatalogFaultCode.empty
          : CatalogFaultCode.badAddress,
      number: null,
    ),
    // No JSON, or malformed: a README opens with a bracket too.
    ExtensionFailed(:final ExtensionAnswerShape answered) => (
      code: catalogCodeOfShape(answered),
      number: null,
    ),
    ExtensionFailed(message: kStremioMalformedJson) => (
      code: CatalogFaultCode.broken,
      number: null,
    ),
    // JSON to its end, and no manifest.
    _ => (code: CatalogFaultCode.notARepository, number: null),
  };

  /// [failure], the add-on [id]'s fetch's, as a catalog error.
  static CatalogError _errorOf(ExtensionFailure failure, ExtensionId id) =>
      switch (failure) {
        ExtensionFailed(:final message) when _noAddon.contains(message) =>
          CatalogNotARepository(
            system: _stremio,
            subject: id.label,
            cause: failure,
            code: _noAddonCodeOf(failure).code,
            number: _noAddonCodeOf(failure).number,
            host: failure.status == null ? null : _hostOf(id),
          ),
        ExtensionNeedsPerson(:final host) => CatalogNeedsPerson(
          system: _stremio,
          subject: host,
          cause: failure,
        ),
        _ => CatalogUnreachable.after(
          failure,
          system: _stremio,
          subject: id.label,
          host: _hostOf(id),
          // An add-on's address is only ever one a person typed.
          typed: true,
        ),
      };

  /// The host of the add-on [id]'s address.
  static String? _hostOf(ExtensionId id) => Uri.tryParse(id.id)?.host;

  /// Writes [line] to the log as a warning. A log that throws does no harm.
  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // Nothing more to do.
    }
  }

  /// [row] as a screen shows it, named [name] when given, else by its row.
  static CatalogRepositoryView _viewOf(
    ExtensionRepository row, {
    String? name,
    bool replaced = false,
    bool needsSetup = false,
    bool onlyBrowses = false,
  }) => CatalogRepositoryView(
    url: row.url,
    kind: row.kind,
    name: name ?? row.name,
    position: row.position,
    enabled: row.enabled,
    lastCheckedAt: row.lastCheckedAt,
    lastError: row.lastError,
    replaced: replaced,
    needsSetup: needsSetup,
    onlyBrowses: onlyBrowses,
  );
}
