/// Nuvio's catalog (plan 2H-4, Rulings 2H-1, 2H-11 and 2H-16): the person's
/// repositories, each a `repository` row whose listing is its manifest, the
/// person's choices of their scrapers, and Nuvio's step of the update pass.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionCatalogStore,
        ExtensionIds,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryCheck,
        ExtensionRepositoryStore;

import '../js/ports.dart' show kExtensionHttpHeadBytes;
import '../logging/extension_log.dart';
import '../model/answer_shape.dart';
import '../model/extension_failure.dart';
import '../nuvio/nuvio_code_store.dart';
import '../nuvio/nuvio_models.dart';
import '../nuvio/nuvio_runtime.dart' show NuvioRepository, pickNuvioScrapers;
import '../nuvio/nuvio_settings_vault.dart' show NuvioSettingsVault;
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import 'catalog_batch.dart';
import 'catalog_build_gate.dart';
import 'catalog_error.dart';
import 'catalog_fault.dart';
import 'catalog_fetcher.dart';
import 'catalog_ledger.dart';
import 'catalog_lock.dart';
import 'catalog_pass_run.dart';
import 'catalog_reach.dart';
import 'catalog_removal.dart';
import 'catalog_report.dart';
import 'catalog_step.dart';
import 'catalog_versions.dart';
import '../runtime/extension_worker.dart';
import 'extension_catalog.dart';
import 'which_system.dart';

/// The name of the isolate the catalog last read stored listings on, for
/// tests: `nuvio listings` when it was a worker.
@visibleForTesting
String? debugNuvioListingsReadOn;

/// The name of the isolate the catalog last read a fetched manifest on, for
/// tests: `nuvio manifest` when it was a worker.
@visibleForTesting
String? debugNuvioManifestReadOn;

/// What changed between a repository's stored manifest and the one fetched:
/// v2's `NuvioUpdateSummary.diff`, ported (facts-v2 §9.2-§9.3).
@immutable
final class NuvioManifestDiff {
  const NuvioManifestDiff._(this.added, this.updated, this.removed);

  /// v2's diff of [stored], null on a first look, against [fetched], by
  /// scraper id: each fetched entry whose id [stored] does not list is
  /// [added]; each whose version differs from the stored entry of its id,
  /// by `nuvioVersionChanged` (a downgrade too, `1.0` and `1.0.0` being
  /// one), is [updated]; and each id [stored] lists that [fetched] does not
  /// is [removed]. The stored entry of an id is its last, as v2's map kept
  /// it, and every fetched entry is compared, as v2 compared them.
  factory NuvioManifestDiff.of(NuvioManifest? stored, NuvioManifest fetched) {
    final before = {
      for (final scraper in stored?.scrapers ?? const <NuvioScraper>[])
        scraper.scraperId: scraper,
    };
    final added = <NuvioScraper>[];
    final updated = <({NuvioScraper scraper, String from, String to})>[];
    for (final scraper in fetched.scrapers) {
      final old = before[scraper.scraperId];
      if (old == null) {
        added.add(scraper);
      } else if (nuvioVersionChanged(old.version, scraper.version)) {
        updated.add((scraper: scraper, from: old.version, to: scraper.version));
      }
    }
    final listed = {for (final scraper in fetched.scrapers) scraper.scraperId};
    return NuvioManifestDiff._(
      List.unmodifiable(added),
      List.unmodifiable(updated),
      List.unmodifiable([
        for (final id in before.keys)
          if (!listed.contains(id)) id,
      ]),
    );
  }

  /// The entries whose id the stored manifest does not list.
  final List<NuvioScraper> added;

  /// The entries whose version moved, with the stored version and the new.
  final List<({NuvioScraper scraper, String from, String to})> updated;

  /// The scraper ids the fetched manifest no longer lists.
  final List<String> removed;
}

/// One active repository row as read: the row, its listing, and the
/// manifest the listing holds (null for none, or for one that will not
/// read).
typedef _Stored = ({
  ExtensionRepository row,
  String? listingJson,
  NuvioManifest? manifest,
});

/// A repository's row and its listing, as the store gives them.
typedef _WithListing = ({ExtensionRepository row, String? listingJson});

/// A manifest as fetched: its listing, the JSON as served re-encoded, the
/// manifest it reads as, and the answer's etag.
typedef _Fetched = ({String listing, NuvioManifest manifest, String? etag});

/// Nuvio's catalog: the person's repositories and choices, and Nuvio's step
/// of the update pass.
///
/// - **A repository is its row,** of kind `repository`, whose listing is its
///   manifest as the repository served it, re-encoded. Its stored address is
///   `ExtensionIds.normalizeNuvioAddress`'s, as v2 stored it and 2C imported
///   it, so a re-add lands on its row (Ruling 2H-11). Nuvio's join registers
///   the active rows on the runtime.
/// - **A plugin row is a person's choice** (Rulings 2H-3 and 2H-14): [install],
///   [uninstall] and [setEnabled] write one, and nothing else here does. A
///   scraper with no row runs as its manifest says. The code stays lazy,
///   fetched by a scraper's first run: nothing here fetches it.
/// - **The code files** are [NuvioCodeStore]'s, the runtime's own
///   (`nuvioCodeStoreProvider`): a removal deletes the repository's, and the
///   pass prunes those no active manifest names, but the ones a run holds.
/// - **What is new** (6G-R4) is what a check brought and nobody has seen: the
///   ids noted beside a repository's row are the others
///   (`ExtensionRepositoryStore.seenPackages`). An add notes its whole list, a
///   first check what the list held before it, and each check what the list
///   dropped, all in the write of the add or the check itself.
/// - **A scraper's settings go with its repository** (6G-R18), in the write that
///   removes it. Those that v2 left are shared by the repositories that were
///   there then, each for what it listed then, and go once nobody shares them
///   ([removeRepository]): a check that writes another list says what the one
///   before it had.
/// - **The lock.** Every method that writes holds the catalog's one
///   [CatalogLock] for its rows and files alone: fetches hold none, so a
///   person's action never waits for a host (plan 6C-3, R6; Ruling 2H-10 held
///   it for each). What was fetched is looked at again under the lock before it
///   is written: the [CatalogLedger] says whether its repository was added or
///   removed since, and then it is dropped, without a word.
/// - **A pass writes as it goes** (plan 6C-3; Rulings 2H-8 and 2H-10 wrote all
///   of it in one commit at its end): each check by itself, once it is
///   fetched. What it has written stays when it is given up.
/// - **Secrets.** A repository's address can hold a key. A fetch's source,
///   which names a failure and a check, is an id of the address fetched,
///   whose label keeps the host alone, and every message a row or an error
///   keeps is a [CatalogError]'s own: no log line, failure or check source
///   holds an address.
/// - **Reads** go through the getters given, at each use (Ruling 2H-1).
final class NuvioCatalog implements ExtensionCatalog, CatalogUpkeep {
  /// A catalog over the code store [code] gives, the rows of [repositories]
  /// and [plugins], written through [writes], and the scrapers' settings in the
  /// [vault], fetching through [fetcher]. The getters are read at each use.
  ///
  /// [enabled] is Nuvio's switch (`PrefKeys.nuvioEnabled`), read at each
  /// pass; [platform] is the name a scraper's platforms are matched against,
  /// as the runtime's. [log] takes the warnings of a stored manifest that
  /// will not read and of a prune that failed, by label or type; [clock]
  /// gives the time every write stores, the real one unless given.
  NuvioCatalog({
    required this._fetcher,
    required this._code,
    required this._repositories,
    required this._plugins,
    required this._vault,
    required this._writes,
    required this._enabled,
    required this._platform,
    this._log,
    Clock? clock,
  }) : _clock = clock ?? const Clock();

  final CatalogFetcher _fetcher;
  final NuvioCodeStore Function() _code;
  final ExtensionRepositoryStore Function() _repositories;
  final ExtensionPluginStore Function() _plugins;
  final NuvioSettingsVault Function() _vault;
  final ExtensionCatalogStore Function() _writes;
  final bool Function() _enabled;
  final String _platform;
  final ExtensionLog? _log;
  final Clock _clock;

  /// Nuvio's one lock (Ruling 2H-10).
  final CatalogLock _lock = CatalogLock();

  /// What the catalog wrote, for its commits to compare with.
  late final CatalogLedger _ledger = CatalogLedger(_nuvio, _repositories);

  static const _nuvio = ExtensionSystem.nuvio;
  static const _active = ExtensionRepository.activeState;
  static const _removed = ExtensionRepository.removedState;

  @override
  ExtensionSystem get system => _nuvio;

  /// The active repositories, in position order, each named by its row's
  /// name, else its stored manifest's, with a package per entry its stored
  /// manifest lists, as v2's screen listed them.
  ///
  /// A package's switch is the person's choice, else its manifest's
  /// default. Nuvio has no installs (Ruling 2H-14): a package has no installed
  /// version, and no update waiting, since a pass applies the manifest it
  /// fetches. One is new when a check brought it, this device can run it, and
  /// nobody has seen it ([markSeen]). It sends no request, and holds no lock.
  @override
  Future<List<CatalogRepositoryView>> repositories() async {
    final stored = await _activeOf(await _repositories().withListings(_nuvio));
    final choices = await _choices();
    final seen = await _repositories().seenPackages(_nuvio);
    return [
      for (final entry in stored)
        _viewOf(
          entry.row,
          entry.manifest,
          choices,
          isNew: (scraper) =>
              !(seen[entry.row.url]?.contains(scraper.scraperId) ?? true) &&
              scraper.isSupportedOn(_platform),
        ),
    ];
  }

  /// Adds the repository at [address]: its manifest is fetched under [scope],
  /// at `CallPriority.onScreen`, so a person waits on a bot check, holding no
  /// lock, and then the add's rows are written in one write, under the lock.
  ///
  /// - **The stored address** is v2's normalising of [address]
  ///   (`ExtensionIds.normalizeNuvioAddress`).
  /// - **An active address** is [CatalogAlreadyAdded], which names it, and
  ///   nothing is fetched.
  /// - **The manifest** must be v2's (`NuvioManifest.isValid`: a name, a
  ///   version and a scraper with an id and a file), else the add is
  ///   [CatalogNotARepository]. Its listing is the JSON as served,
  ///   re-encoded, read and built off the UI isolate, whatever its size, and
  ///   at most [kCatalogListingFetchMaxBytes] long, else the add is
  ///   [CatalogTooLarge] and writes nothing.
  /// - **A new address** is appended, at the system's highest position + 1,
  ///   switched on, named by its manifest, with `lastCheckedAt` and
  ///   `lastUpdatedAt` now.
  /// - **A removed one** is added again in place: its row is set active,
  ///   keeping its position and switch, and its listing is written anew, since
  ///   its removal dropped it, with `lastUpdatedAt` now. The person's choices
  ///   of its scrapers were kept through the removal, and stay (Ruling 2H-11).
  /// - **Somebody else was faster** (plan 6C-3): when the address was added
  ///   while this fetched, it is [CatalogAlreadyAdded], as if it had been there
  ///   from the start; when it was added and removed again, the removal stands,
  ///   and this ends as a cancel does.
  ///
  /// All it lists counts as seen, and what its list held before, for one that is
  /// added again: only a later check brings something new (6G-R4).
  ///
  /// No choice is written, and no code is fetched. It fails typed, the
  /// fetcher's [CatalogError]s among them: a throw that is neither a cancel
  /// nor a [CatalogError] is [CatalogUnexpected], named by the address's
  /// label (M2). A cancel of [scope] is never one: it throws
  /// `ExtensionCancelled`, and nothing is written. Once its write has landed
  /// it returns normally (M2): the view is read back, or, when that read
  /// fails, built from what the add's batch wrote, and the failure warned of
  /// by label and type.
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
        system: _nuvio,
        subject: _sourceOf(ExtensionIds.normalizeNuvioAddress(address)).label,
        cause: error,
      );
    }
  }

  Future<CatalogRepositoryView> _add(String address, CallScope scope) async {
    final url = ExtensionIds.normalizeNuvioAddress(address);
    refuseLinkOfOtherSystem(
      address,
      system: _nuvio,
      subject: _sourceOf(url).label,
    );
    final since = _ledger.moment;
    final there = await _rowAt(url);
    if (there != null && there.state == _active) throw _alreadyAdded(there);

    final files = AddedFiles();
    final _Fetched? answer;
    try {
      answer = await _fetch(
        url,
        scope: scope,
        priority: CallPriority.onScreen,
        files: files,
      );
    } on CatalogNotARepository catch (error) {
      await refuseByItsSystem(error, files, typed: address, scope: scope);
    }
    final fetched = answer;
    // No etag was sent: an answer is never 304.
    if (fetched == null) {
      throw CatalogUnexpected(
        system: _nuvio,
        subject: _sourceOf(url).label,
        cause: StateError('unchanged'),
      );
    }
    final manifest = fetched.manifest;
    final added = await _lock.run(
      () => _commitAdd(url, fetched, scope, since: since),
    );
    // The add has landed: from here it returns normally (M2).
    try {
      if (await _rowAt(url) case final row?) {
        return _viewOf(row, manifest, await _choices());
      }
      throw StateError('no row');
    } on Object catch (error) {
      _warn(
        'Nuvio: ${_sourceOf(url).label} was added; its view could not be read '
        'back (${error.runtimeType})',
      );
    }
    Map<ExtensionId, bool> choices;
    try {
      choices = await _choices();
    } on Object {
      // Unread too: each scraper is shown at its manifest's default.
      choices = const {};
    }
    return _viewOf(added, manifest, choices);
  }

  /// Writes the add of the repository at [url], which answered [fetched], under
  /// the lock, in one write. Answers its row as the write left it. It throws,
  /// and writes nothing, when [scope] was cancelled meanwhile, or when somebody
  /// added the address, or removed it, since the ledger's moment [since].
  Future<ExtensionRepository> _commitAdd(
    String url,
    _Fetched fetched,
    CallScope scope, {
    required int since,
  }) async {
    final cancelled = ExtensionCancelled(_sourceOf(url));
    if (scope.isCancelled) throw cancelled;
    final own = await _rowAt(url);
    if (!_ledger.repositoryUnchanged(url, since: since)) {
      throw own?.state == _active ? _alreadyAdded(own!) : cancelled;
    }
    final at = _clock.now();
    final batch = CatalogBatch(_nuvio, ledger: _ledger);
    if (own == null) {
      batch.add(
        ExtensionRepository(
          system: _nuvio,
          url: url,
          kind: ExtensionRepository.repositoryKind,
          state: _active,
          addedAt: at,
          name: fetched.manifest.name,
          lastCheckedAt: at,
          lastUpdatedAt: at,
        ),
      );
    } else {
      batch.setState(url, _active);
    }
    batch
      ..noteSeen(url, _idsOf(fetched.manifest))
      // One that was removed has no listing any more.
      ..check(
        _checkOf(url, fetched, at, changed: true, before: null),
        readState: own?.state ?? _active,
        readCheckedAt: own == null ? at : own.lastCheckedAt,
      );
    await batch.commit(store: _writes(), repositories: _repositories(), at: at);
    return _added(url, own, fetched, at, batch);
  }

  /// That [row], an active repository, is there already.
  static CatalogAlreadyAdded _alreadyAdded(ExtensionRepository row) =>
      CatalogAlreadyAdded(
        system: _nuvio,
        subject: _sourceOf(row.url).label,
        url: row.url,
        name: row.name,
      );

  /// The check [fetched] makes of the repository at [url]: its time, the etag
  /// and the manifest's name, and the listing with `lastUpdatedAt` only when it
  /// [changed]. [before] is the manifest whose place it takes, null when there is
  /// none that can be read.
  static ExtensionRepositoryCheck _checkOf(
    String url,
    _Fetched fetched,
    DateTime at, {
    required bool changed,
    required NuvioManifest? before,
  }) => ExtensionRepositoryCheck(
    url: url,
    at: at,
    etag: fetched.etag,
    listingJson: changed ? fetched.listing : null,
    name: fetched.manifest.name,
    updatedAt: changed ? at : null,
    sharedIds: changed ? _idsOf(before ?? fetched.manifest) : null,
  );

  /// The row of [url] as it is now, whatever its state; null when there is
  /// none.
  Future<ExtensionRepository?> _rowAt(String url) =>
      _repositories().at(_nuvio, url);

  /// The repository at [url] as an add's [batch] wrote it, from what the
  /// batch says it wrote: the row it positioned, for a new one, or [own] set
  /// active again, with [fetched]'s check at [at]. Its times are the store's
  /// form, UTC to the millisecond, as [repositories] reads them back (NR3-1).
  static ExtensionRepository _added(
    String url,
    ExtensionRepository? own,
    _Fetched fetched,
    DateTime at,
    CatalogBatch batch,
  ) {
    final stamp = DateTime.fromMillisecondsSinceEpoch(
      at.millisecondsSinceEpoch,
      isUtc: true,
    );
    final positioned = batch.positioned
        .where((row) => row.url == url)
        .firstOrNull;
    final row = positioned ?? own;
    return ExtensionRepository(
      system: _nuvio,
      url: url,
      kind: row?.kind ?? ExtensionRepository.repositoryKind,
      state: _active,
      addedAt: own == null ? stamp : own.addedAt,
      name: fetched.manifest.name,
      position: row?.position ?? 0,
      enabled: row?.enabled ?? true,
      lastCheckedAt: stamp,
      lastUpdatedAt: stamp,
      etag: fetched.etag,
    );
  }

  /// Ruling 2H-11's Nuvio removal, under the lock: the row at [url], its
  /// stored address, set removed, keeping its position and switch; what it lists
  /// is noted as seen, and with the listing (plan 6C-R20), in the same write, go
  /// the settings of its scrapers, passwords and
  /// all, and its share in those that v2 left (6G-R18): added again it starts
  /// with none. Then the repository's code files are deleted (but one a run
  /// holds), and then what v2 left that nobody shares any more. All of that
  /// stays while the list of one that shares it can't be read, and goes once it
  /// has come. The person's choices of its scrapers stay, for a re-add, and
  /// their failures go with the row's state.
  ///
  /// It never fetches, so it works offline. A url with no row writes and
  /// deletes nothing. Once its write has landed it returns normally (M2):
  /// a delete of the code files, or a clearing of the settings, that fails
  /// is warned of by the repository's label and the error's type, and the
  /// other still runs.
  @override
  Future<void> removeRepository(String url, {CatalogRemoval? planned}) =>
      _lock.run(() async {
        if (await _rowAt(url) == null) return;
        if (planned != null) {
          final now = await planRemoval(url);
          if (now != null && now != planned) throw CatalogRemovalChanged(now);
        }
        final there = await _repositories().withListing(_nuvio, url);
        final listed = await _manifestsOf([?there]);
        final batch = CatalogBatch(_nuvio, ledger: _ledger)
          ..setState(url, _removed)
          ..noteSeen(url, _idsOf(listed.firstOrNull))
          ..dropListing(url);
        await batch.commit(
          store: _writes(),
          repositories: _repositories(),
          at: _clock.now(),
        );
        // The removal has landed: what follows cleans up, and warns (M2).
        final label = _sourceOf(url).label;
        try {
          await _code().deleteRepository(ExtensionIds.nuvioSlug(url));
        } on Object catch (error) {
          _warn(
            'Nuvio: $label was removed; its code files could not be deleted '
            '(${error.runtimeType})',
          );
        }
        try {
          await _clearSettings(removed: url);
        } on Object catch (error) {
          _warn(
            'Nuvio: $label was removed; its scrapers\' settings could not be '
            'cleared (${error.runtimeType})',
          );
        }
      });

  /// What goes is what the person loses: the scrapers of [url] that are on.
  /// Each is its repository's own, so none moves or stays.
  @override
  Future<CatalogRemoval?> planRemoval(String url) async {
    for (final view in await repositories()) {
      if (view.url != url) continue;
      return CatalogRemoval(
        goes: [
          for (final scraper in view.packages)
            if (scraper.enabled) scraper.id,
        ],
      );
    }
    return null;
  }

  /// Clears what v2 left that no repository shares any more, once one of them was
  /// removed: [removed] just now, or another one before.
  ///
  /// Which ones share it is noted, and each one's stored list settles for what
  /// ([_settleShares]). While that of one can't be read nobody can say what it
  /// shares, and nothing is cleared, so it is asked again once a list has come
  /// ([_clearLeft]). What [removed] itself had leaves the disk in any case.
  Future<void> _clearSettings({String? removed}) async {
    try {
      await _settleShares();
    } finally {
      await _vault().dropUnshared(removed: removed);
    }
  }

  /// Has each repository that still shares all that it lists of what v2 left
  /// settle for what its stored list has, if that reads. It is done under the
  /// lock, so that no check writes another list meanwhile.
  Future<void> _settleShares() async {
    final open = [
      for (final url in await _vault().openShares())
        ?await _repositories().withListing(_nuvio, url),
    ];
    if (open.isEmpty) return;
    final lists = await _manifestsOf(open);
    await _vault().settle({
      for (final (index, manifest) in lists.indexed)
        if (manifest != null) open[index].row.url: _idsOf(manifest),
    });
  }

  /// [_clearSettings] of the repositories removed before, under the lock: what a
  /// removal left, for a list that nobody could read then. One that fails is
  /// warned of by the error's type, and the next pass tries again.
  Future<void> _clearLeft() async {
    try {
      await _lock.run(_clearSettings);
    } on Object catch (error) {
      _warn(
        "Nuvio: the settings of removed repositories' scrapers could not be "
        'cleared (${error.runtimeType})',
      );
    }
  }

  /// Puts the repositories in the order of [urls], their stored addresses,
  /// under the lock.
  @override
  Future<void> reorderRepositories(List<String> urls) =>
      _lock.run(() => _repositories().reorder(_nuvio, urls));

  /// Switches the scraper [plugin] on, the person's explicit choice, under
  /// the lock (Ruling 2H-1). Nothing is fetched: its code comes at its first
  /// run (Ruling 2H-16).
  @override
  Future<void> install(
    ExtensionId plugin, {
    required String repositoryUrl,
    required CallScope scope,
    Future<void>? turn,
  }) => _lock.run(() => _plugins().setEnabled(plugin, true));

  /// Switches the scraper [plugin] off, the person's explicit choice, under
  /// the lock. Its code file stays, for the pass's prune to judge.
  @override
  Future<void> uninstall(ExtensionId plugin) =>
      _lock.run(() => _plugins().setEnabled(plugin, false));

  /// Writes the person's choice of the scraper [plugin], under the lock.
  @override
  Future<void> setEnabled(ExtensionId plugin, bool enabled) =>
      _lock.run(() => _plugins().setEnabled(plugin, enabled));

  /// Switches every scraper that the active repositories list, or the one at
  /// [url] alone, on or off, each the person's explicit choice, in one write,
  /// under the lock (6G-R4). It gives how many that switched.
  ///
  /// A scraper this device can't run is left as it is, and so is one whose
  /// switch says [enabled] already, by the person's choice or its manifest's.
  Future<int> setAllEnabled(bool enabled, {String? url}) => _lock.run(() async {
    final rows = url == null
        ? await _repositories().withListings(_nuvio)
        : [?await _repositories().withListing(_nuvio, url)];
    final choices = await _choices();
    final isOn = <ExtensionId, bool>{};
    for (final stored in await _activeOf(rows)) {
      for (final scraper
          in stored.manifest?.scrapers ?? const <NuvioScraper>[]) {
        if (!scraper.isSupportedOn(_platform)) continue;
        // One id may be listed for several platforms: any of them counts.
        isOn[scraper.id] =
            (isOn[scraper.id] ?? false) ||
            (choices[scraper.id] ?? scraper.manifestEnabled);
      }
    }
    final switched = {
      for (final MapEntry(key: id, value: on) in isOn.entries)
        if (on != enabled) id: enabled,
    };
    await _plugins().setAllEnabled(switched);
    return switched.length;
  });

  /// Notes that the person has seen what the repository at [repositoryUrl]
  /// lists, beside its row and under the lock: no plugin row, which is a choice
  /// (Ruling 2H-14). One whose list was never read has nothing to see yet.
  @override
  Future<void> markSeen(String repositoryUrl) => _lock.run(() async {
    final read = await _repositories().withListing(_nuvio, repositoryUrl);
    final stored = (await _activeOf([?read])).firstOrNull;
    final manifest = stored?.manifest;
    if (manifest == null) return;
    await _repositories().markPackagesSeen(
      _nuvio,
      repositoryUrl,
      _idsOf(manifest),
    );
  });

  /// Encrypts the passwords that v2 left in the clear, for scrapers that are
  /// off, and while Nuvio is, too (6G-R1), and clears what removals left
  /// ([_clearLeft]). A background pass does both as well, but none that Nuvio
  /// is off for.
  @override
  Future<void> upkeep({required bool Function() stop}) async {
    await _vault().moveAll(stop: stop);
    if (!stop()) await _clearLeft();
  }

  /// Nuvio's part of [pass], as far as its [CatalogPass.reach] says (Rulings
  /// 2H-8, 2H-10 and 2H-16; plan 6C-3).
  ///
  /// - **While Nuvio is off** ([enabled] false) nothing is fetched, written
  ///   or pruned, and the report is skipped [CatalogSkip.switchedOff].
  /// - **Each fetch** is one active repository's, in position order, after
  ///   [CatalogPass.beforeStep], under `pass.scope` at `pass.priority`,
  ///   conditional on the stored etag when the stored manifest reads. It holds
  ///   no lock.
  /// - **Each check** is written by itself, under the lock, unless the
  ///   repository was removed since, though it was added again, or checked by an
  ///   add: a pass writes over nothing a person did during it, and never a
  ///   switch, a position or a plugin row (Ruling 2H-10). A 304 is a check of
  ///   the time alone. An answer is a check of the time, the etag and the
  ///   manifest's name, and of the listing with `lastUpdatedAt` only when the
  ///   listing changed, so the join reads it again. A failure keeps the listing
  ///   and stores the error as `lastError` ([CatalogError.stored]), and the
  ///   pass goes on.
  /// - **The report** covers the checks that were written alone, by v2's diff
  ///   against the stored manifest: `updated` names each updated scraper, once
  ///   per id; `newPlugins` names, under the repository's name, each added
  ///   one this platform runs (`isSupportedOn`), once per id; `failures`
  ///   lists each failed check's error, then each case clash
  ///   ([CatalogNameClash]) [pickNuvioScrapers] finds in the active
  ///   repositories' manifests as the checks left them, with the person's
  ///   choices: a clash is never a check's error, so the new listing is kept. A
  ///   scraper the manifest no longer lists writes nothing: a choice of it
  ///   stays as it is.
  ///   `changes` has the same for each repository, by id, with what is gone
  ///   (6G-R5), but nothing of a list that comes for the first time, though
  ///   `newPlugins` names all of that.
  /// - **The prune**, at the end and outside the lock, deletes the code files
  ///   no active repository's manifest names, but those a run holds or is
  ///   fetching. Then the settings go that a removal had to leave
  ///   ([removeRepository]).
  ///
  /// **One repository** ([CatalogReachOne]) goes through the same, its report
  /// with the clashes of its own scrapers alone. **The unread lists**
  /// ([CatalogReachUnread]) are fetched and written, and no news, no clash and
  /// no prune follows from them, only the last of these.
  ///
  /// When `beforeStep` answers false, or a fetch ends `ExtensionCancelled`, or
  /// the pass is cancelled while a write waits for the lock, the pass is given
  /// up there: nothing more is written, nothing is pruned, and the report is
  /// `stopped`.
  @override
  Future<CatalogSystemReport> update(CatalogPass pass) async {
    // Also while Nuvio is off: its scrapers' passwords lie there all the same.
    // Nobody waits for it, as a store that is silent takes its time: neither who
    // asks for updates, nor a page for its lists.
    if (pass.priority == CallPriority.background &&
        pass.reach is! CatalogReachUnread) {
      await Future.any([
        _vault().moveAll(stop: () => pass.scope.isCancelled),
        pass.scope.whenCancelled,
      ]);
    }
    if (!_enabled()) {
      return const CatalogSystemReport(
        system: _nuvio,
        skipped: CatalogSkip.switchedOff,
      );
    }
    return CatalogPassRun.of(pass, _nuvio, _update);
  }

  Future<void> _update(CatalogPassRun on) async {
    var isAnyChecked = false;
    await on.cover(_repositories(), (url) {
      isAnyChecked = true;
      return _check(url, on);
    });
    final reach = on.pass.reach;
    if (reach is CatalogReachUnread) {
      if (isAnyChecked) await _clearLeft();
      return;
    }
    on.beforeCommit();
    // Read again: what the checks, and the person meanwhile, left.
    final active = await _activeOf(await _repositories().withListings(_nuvio));
    final only = reach is CatalogReachOne
        ? {
            for (final stored in active)
              if (stored.row.url == reach.url)
                for (final scraper
                    in stored.manifest?.scrapers ?? const <NuvioScraper>[])
                  scraper.id,
          }
        : null;
    final clashes = pickNuvioScrapers(
      [
        for (final (:row, listingJson: _, :manifest) in active)
          NuvioRepository(
            manifestUrl: row.url,
            manifest: manifest,
            position: row.position,
          ),
      ],
      await _choices(),
      platform: _platform,
    ).clashes;
    for (final clash in clashes) {
      if (only != null && !only.contains(clash.id)) continue;
      on.failures.add(
        CatalogNameClash(system: _nuvio, subject: clash.id.label),
      );
    }
    await _prune(active);
    await _clearLeft();
  }

  /// Checks the active repository stored at [url] for [on].
  Future<void> _check(String url, CatalogPassRun on) async {
    await on.beforeFetch();
    final since = _ledger.moment;
    final read = await _repositories().withListing(_nuvio, url);
    final stored = (await _activeOf([?read])).firstOrNull;
    if (stored == null) return;
    _Fetched? answer;
    CatalogError? error;
    try {
      answer = await _fetch(
        url,
        scope: on.scope,
        priority: on.priority,
        // A 304 stands for what is stored only when what is stored reads.
        etag: stored.manifest == null ? null : stored.row.etag,
      );
    } on CatalogError catch (caught) {
      error = caught;
    }
    final fetched = answer;
    final before = stored.manifest;
    final changed = fetched != null && fetched.listing != stored.listingJson;
    final diff = changed
        ? NuvioManifestDiff.of(before, fetched.manifest)
        : null;
    var known = const <String>{};
    final written = await _lock.run(() async {
      on.beforeCommit();
      if (!_ledger.repositoryUnchanged(url, since: since)) return false;
      final at = _clock.now();
      final batch = CatalogBatch(_nuvio, ledger: _ledger)
        ..check(
          fetched == null
              ? ExtensionRepositoryCheck(url: url, at: at, error: error?.stored)
              : _checkOf(url, fetched, at, changed: changed, before: before),
          readState: stored.row.state,
          readCheckedAt: stored.row.lastCheckedAt,
        );
      if (changed) {
        final seen = await _repositories().seenPackages(_nuvio, url: url);
        known = seen[url] ?? known;
        // Nothing was new so far. What the list drops is noted whoever saw it:
        // it had it, and one that comes back is no news.
        batch.noteSeen(
          url,
          seen.isEmpty
              ? _idsOf(before ?? fetched.manifest)
              : diff?.removed ?? const [],
        );
      }
      await batch.commit(
        store: _writes(),
        repositories: _repositories(),
        at: at,
      );
      return batch.checked.contains(url);
    });
    if (!written) return;
    on.wrote(error);
    if (fetched == null || diff == null) return;
    if (on.pass.reach is CatalogReachUnread) return;
    _addNews(
      diff,
      on,
      url: url,
      from: before,
      to: fetched.manifest,
      known: known,
    );
  }

  /// Adds what [diff], between the manifests [from], null for a first look, and
  /// [to] of the repository at [url], says to [on]'s report, and tells each
  /// updated scraper. The repository's name is as the manifest just fetched gives
  /// it, as v2's report had it. One of [known], what the repository was noted to
  /// have had before, only comes back: it is no news.
  void _addNews(
    NuvioManifestDiff diff,
    CatalogPassRun on, {
    required String url,
    required NuvioManifest? from,
    required NuvioManifest to,
    required Set<String> known,
  }) {
    final updated = _once([for (final entry in diff.updated) entry.scraper]);
    for (final scraper in updated) {
      on.updated.add(scraper.name);
      on.tell(
        CatalogItemStep(
          id: scraper.id,
          name: scraper.name,
          version: scraper.version,
          state: CatalogItemState.updated,
        ),
      );
    }
    final added = _once([
      for (final scraper in diff.added)
        if (scraper.isSupportedOn(_platform) &&
            !known.contains(scraper.scraperId))
          scraper,
    ]);
    if (from != null) {
      final gone = diff.removed.toSet();
      final change = CatalogListChange(
        url: url,
        updated: {
          for (final scraper in updated)
            if (scraper.isSupportedOn(_platform)) scraper.id: scraper.version,
        },
        added: {for (final scraper in added) scraper.id},
        removed: {
          for (final scraper in from.scrapers)
            if (gone.contains(scraper.scraperId) &&
                scraper.isSupportedOn(_platform))
              scraper.id,
        },
      );
      if (!change.isEmpty) on.changes.add(change);
    }
    if (added.isEmpty) return;
    (on.newPlugins[to.name] ??= []).addAll([
      for (final scraper in added) scraper.name,
    ]);
  }

  /// Deletes the code files no manifest of [active], the active repositories,
  /// names, but those a run holds or is fetching (Ruling 2H-16). It never
  /// throws: a prune that fails is logged by the error's type, and the next
  /// pass prunes again.
  Future<void> _prune(List<_Stored> active) async {
    try {
      final code = _code();
      await code.prune({
        for (final stored in active)
          for (final scraper
              in stored.manifest?.scrapers ?? const <NuvioScraper>[])
            code.fileNameOf(scraper),
      });
    } on Object catch (error) {
      _warn('Nuvio code files could not be pruned (${error.runtimeType})');
    }
  }

  /// The manifest at [url], the address as its row stores it, fetched under
  /// [scope] at [priority], conditional on [etag], capped at
  /// [kCatalogListingMaxBytes]; null when it answered 304 to [etag].
  ///
  /// The answer is decoded as UTF-8, its JSON parsed, read as a manifest and
  /// re-encoded as its listing, all in one `Isolate.run`, whatever its size
  /// (the construction rule, the final review's Stage 3), through the app's
  /// one gate for the building of listings ([catalogBuildGate]). One that is no
  /// JSON, or no manifest by v2's rule (`NuvioManifest.isValid`), is
  /// [CatalogNotARepository]. This is the one choke point every listing the
  /// catalog writes passes, at an add and at a pass (Rulings 2H-78 and
  /// 2H-79): a listing longer than [kCatalogListingFetchMaxBytes], which a
  /// re-encode can write from a manifest under its cap (`1e20` as
  /// `100000000000000000000.0`), is [CatalogTooLarge] with that limit, and
  /// nothing is written. The fetcher's [CatalogError]s go on as they are,
  /// and so does a cancel.
  ///
  /// The fetch's source is an id of the address fetched, so its label, which
  /// names a failure and is the check source, is the host's.
  ///
  /// [files] is given a file that is no manifest, for a person's add to look
  /// whose it is (plan 6C-R4).
  Future<_Fetched?> _fetch(
    String url, {
    required CallScope scope,
    required CallPriority priority,
    String? etag,
    AddedFiles? files,
  }) async {
    final address = Uri.tryParse(url) ?? Uri();
    final source = ExtensionId(_nuvio, '$address');
    if (url.isEmpty) {
      // As the fetcher refuses an address that is none, but for the code.
      throw CatalogNotARepository(
        system: _nuvio,
        subject: source.label,
        cause: 'the address is no web address',
        code: CatalogFaultCode.empty,
      );
    }
    final answer = await _fetcher.fetch(
      address,
      source: source,
      maxBytes: kCatalogListingMaxBytes,
      priority: priority,
      scope: scope,
      etag: etag,
      typed: true,
    );
    final CatalogFetched fetched;
    switch (answer) {
      case CatalogUnchanged():
        return null;
      case final CatalogFetched answer:
        fetched = answer;
    }
    final _Read read;
    try {
      read = await catalogBuildGate.run(
        () => _readManifestAway(fetched.body, url),
      );
    } on Object catch (error) {
      // The worker never ran, or its answer could not come back.
      throw CatalogUnexpected(
        system: _nuvio,
        subject: source.label,
        cause: error,
      );
    }
    debugNuvioManifestReadOn = read.isolate;
    final manifest = read.manifest;
    final listing = read.listing;
    if (manifest == null || listing == null) {
      files?.document = fetched.body;
      throw CatalogNotARepository(
        system: _nuvio,
        subject: source.label,
        cause: read.refusal,
        code: read.code,
      );
    }
    if (listing.length > kCatalogListingFetchMaxBytes) {
      throw CatalogTooLarge(
        system: _nuvio,
        subject: source.label,
        limitBytes: kCatalogListingFetchMaxBytes,
      );
    }
    return (listing: listing, manifest: manifest, etag: fetched.etag);
  }

  /// The active `repository` rows of [rows], in their order, each with its
  /// listing and the manifest it holds, read off the UI isolate when the
  /// listings come to 16 KiB or more. A listing that will not read is warned
  /// of to the log, by the repository's label.
  Future<List<_Stored>> _activeOf(
    List<({ExtensionRepository row, String? listingJson})> rows,
  ) async {
    final active = [
      for (final entry in rows)
        if (_isActive(entry.row)) entry,
    ];
    final manifests = await _manifestsOf(active);
    return [
      for (final (index, (:row, :listingJson)) in active.indexed)
        (row: row, listingJson: listingJson, manifest: manifests[index]),
    ];
  }

  Future<List<NuvioManifest?>> _manifestsOf(List<_WithListing> rows) =>
      _readListings([
        for (final (:row, :listingJson) in rows)
          (url: row.url, listing: listingJson),
      ]);

  /// Each of [rows]' listing read as its repository's manifest: null for one
  /// with none, or one that will not read, which is warned of. Listings that
  /// come to 16 KiB or more together (`String.length`) are read in one
  /// `Isolate.run`, `nuvio listings`; fewer, in place.
  Future<List<NuvioManifest?>> _readListings(
    List<({String url, String? listing})> rows,
  ) async {
    var length = 0;
    for (final row in rows) {
      length += row.listing?.length ?? 0;
    }
    final read = length >= kExtensionHttpHeadBytes
        ? await _readListingsAway(rows)
        : _readAll(rows);
    debugNuvioListingsReadOn = read.isolate;
    for (final (index, row) in rows.indexed) {
      if (row.listing != null && read.manifests[index] == null) {
        _warn(
          '${_sourceOf(row.url).label}: its stored manifest could not be read',
        );
      }
    }
    return read.manifests;
  }

  /// The person's choices: each Nuvio plugin row's switch, by its id.
  Future<Map<ExtensionId, bool>> _choices() async => {
    for (final row in await _plugins().list(_nuvio)) row.id: row.enabled,
  };

  /// Writes [line] to the log as a warning. A log that throws does no harm.
  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // Nothing more to do.
    }
  }

  /// Whether [row] is a repository Nuvio runs from: an active `repository`
  /// row, as Nuvio's join reads them.
  static bool _isActive(ExtensionRepository row) =>
      row.kind == ExtensionRepository.repositoryKind && row.state == _active;

  /// An id of the repository at [url], whose label is its host's.
  static ExtensionId _sourceOf(String url) =>
      ExtensionId(_nuvio, '${Uri.tryParse(url) ?? url}');

  /// The ids of the scrapers [manifest] lists, as it writes them: a scraper's
  /// settings, and what is noted as seen, go by those.
  static Set<String> _idsOf(NuvioManifest? manifest) => {
    for (final scraper in manifest?.scrapers ?? const <NuvioScraper>[])
      scraper.scraperId,
  };

  /// [scrapers] with one entry per id, the first, in order.
  static List<NuvioScraper> _once(Iterable<NuvioScraper> scrapers) {
    final seen = <ExtensionId>{};
    return [
      for (final scraper in scrapers)
        if (seen.add(scraper.id)) scraper,
    ];
  }

  /// [row] as a screen shows it, with the packages [manifest] lists, each
  /// switched as [choices] say, else as its manifest says, and new where [isNew]
  /// says so.
  static CatalogRepositoryView _viewOf(
    ExtensionRepository row,
    NuvioManifest? manifest,
    Map<ExtensionId, bool> choices, {
    bool Function(NuvioScraper scraper)? isNew,
  }) => CatalogRepositoryView(
    url: row.url,
    kind: row.kind,
    name: row.name ?? manifest?.name,
    position: row.position,
    enabled: row.enabled,
    lastCheckedAt: row.lastCheckedAt,
    lastError: row.lastError,
    packages: [
      for (final scraper in manifest?.scrapers ?? const <NuvioScraper>[])
        CatalogPackageView(
          id: scraper.id,
          name: scraper.name,
          version: scraper.version,
          enabled: choices[scraper.id] ?? scraper.manifestEnabled,
          isNew: isNew?.call(scraper) ?? false,
          updateAvailable: false,
        ),
    ],
  );
}

/// What a fetched manifest's body read as: its listing (its JSON
/// re-encoded) and its manifest, or why it is no manifest; and the isolate
/// it was read on.
typedef _Read = ({
  String? listing,
  NuvioManifest? manifest,
  String? refusal,
  CatalogFaultCode? code,
  String? isolate,
});

/// Reads [body], the manifest of the repository at [url], in a worker
/// isolate, `nuvio manifest`. The closure captures only the two values: one
/// made inside a method can share its context with that method's other
/// closures, and then cannot be sent.
Future<_Read> _readManifestAway(Uint8List body, String url) =>
    runExtensionWorker(
      () => _readManifest(body, url),
      debugName: 'nuvio manifest',
    );

/// [body] decoded as UTF-8 (malformed bytes allowed, as v2's client read
/// it), parsed as JSON and read as the manifest of the repository at [url],
/// and its JSON re-encoded. It never throws.
_Read _readManifest(Uint8List body, String url) {
  final isolate = Isolate.current.debugName;
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(body, allowMalformed: true));
  } on FormatException {
    return (
      listing: null,
      manifest: null,
      refusal: 'the answer is not JSON',
      code: catalogCodeOfShape(answerShapeOf(body)),
      isolate: isolate,
    );
  }
  final manifest = NuvioManifest.parse(json, repositoryUrl: url);
  if (manifest == null || !manifest.isValid) {
    return (
      listing: null,
      manifest: null,
      refusal:
          'not a Nuvio manifest: it needs a name, a version and a scraper '
          'with an id and a file',
      code: _codeOf(json, manifest),
      isolate: isolate,
    );
  }
  return (
    listing: jsonEncode(json),
    manifest: manifest,
    refusal: null,
    code: null,
    isolate: isolate,
  );
}

/// Why [json], which read as [manifest], is no manifest to use: it has nothing
/// of one, it lists nothing, or what it lists, or says of itself, is damaged.
CatalogFaultCode _codeOf(Object? json, NuvioManifest? manifest) {
  final listed = json is Map ? json['scrapers'] : null;
  if (manifest == null || listed == null) {
    return CatalogFaultCode.notARepository;
  }
  final named =
      manifest.name.trim().isNotEmpty && manifest.version.trim().isNotEmpty;
  return named && listed is List && listed.isEmpty
      ? CatalogFaultCode.emptyList
      : CatalogFaultCode.broken;
}

/// What some stored listings read as: each one's manifest, null for one
/// that is missing or would not read, and the isolate they were read on.
typedef _Listings = ({List<NuvioManifest?> manifests, String? isolate});

/// Reads [rows]' listings in a worker isolate, `nuvio listings`. The closure
/// captures only [rows].
Future<_Listings> _readListingsAway(
  List<({String url, String? listing})> rows,
) => runExtensionWorker(() => _readAll(rows), debugName: 'nuvio listings');

/// Reads each of [rows]' listings. It never throws.
_Listings _readAll(List<({String url, String? listing})> rows) => (
  manifests: [for (final row in rows) _manifestOf(row.url, row.listing)],
  isolate: Isolate.current.debugName,
);

/// The manifest [listing], the stored listing of the repository at [url],
/// holds, or null when there is none or it will not read.
NuvioManifest? _manifestOf(String url, String? listing) {
  if (listing == null) return null;
  try {
    return NuvioManifest.parse(jsonDecode(listing), repositoryUrl: url);
  } on Object {
    return null;
  }
}
