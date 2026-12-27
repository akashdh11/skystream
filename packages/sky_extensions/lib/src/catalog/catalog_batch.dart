/// One catalog action's writes and staged files, committed under its
/// system's lock by Ruling 2H-10's commit rule.
library;

import 'dart:io';

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionCatalogApplied,
        ExtensionCatalogStore,
        ExtensionCatalogWrite,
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
        repositoryAt;

import 'catalog_fault.dart';
import 'catalog_ledger.dart';

/// What the name of every file a batch stages holds, just before its nonce:
/// a staged file is `.<final name>.staged-<nonce>`, beside its final path
/// ([CatalogBatch.stagedFileFor]), so `*.staged-*` names them all (Ruling
/// 2H-24).
///
/// A commit renames a staged file into place or deletes it, and a discard
/// deletes it; a crash between a download and its commit leaves one behind.
/// Only CloudStream's plugin files carry the mark: SkyStream stages folders
/// (`.tmp-install-*`). CloudStream's sweep (2H-8) deletes a leftover of
/// [CatalogBatch.stagedFileFor]'s exact shape, never every name holding the
/// mark (Ruling 2H-55 M1), and SkyStream's deletes none (Ruling 2H-76).
const String kCatalogStagedMark = '.staged-';

/// What one action of one [system]'s catalog writes, a pass's steps or a
/// person's add, remove, install or uninstall, gathered part by part as it
/// is made, with the files its installs staged, and then committed once or
/// discarded.
///
/// A batch commits or discards once. After either, it takes no more parts.
final class CatalogBatch {
  /// A batch of [system]'s catalog, whose [ledger] is told what its commit
  /// wrote, for the commits after it to compare with (plan 6C-3).
  CatalogBatch(this.system, {this.ledger});

  /// The file to stage [target] in, a file install's download, which
  /// [install] takes: `.<target's name>.staged-<nonce>`, beside [target], a
  /// name no other call gives ([kCatalogStagedMark]).
  static File stagedFileFor(File target) {
    final name = target.uri.pathSegments.last;
    final nonce =
        '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
        '${(_nonces++).toRadixString(36)}';
    return File(
      '${target.parent.path}${Platform.pathSeparator}'
      '.$name$kCatalogStagedMark$nonce',
    );
  }

  static int _nonces = 0;

  final ExtensionSystem system;
  final CatalogLedger? ledger;

  final List<({ExtensionRepository row, bool append})> _added = [];
  final Map<String, String> _addedBy = {};
  final Map<String, String> _states = {};
  final Map<String, String> _leadsTo = {};
  final Set<String> _droppedListings = {};
  final Map<String, Set<String>> _seenPackages = {};
  final List<_Check> _checks = [];
  final List<_Install> _installs = [];
  final List<ExtensionSourceMove> _moves = [];
  final List<ExtensionPluginRemoval> _removals = [];
  final Set<ExtensionId> _seen = {};
  final List<({ExtensionId id, String? kind})> _clears = [];
  final List<ExtensionFailureWrite> _failures = [];
  bool _spent = false;

  /// Adds [row], a repository of this batch's system, where its address has
  /// no row, active or removed. An appended row takes its position at the
  /// commit: the system's highest + 1, in the order rows were added; one not
  /// appended keeps its own.
  void add(ExtensionRepository row, {bool append = true}) {
    _open();
    _ensureSystem(row.system, 'row');
    _added.add((row: row, append: append));
  }

  /// Notes that [plugin] brought the repository at [url], which this batch
  /// adds. A repository that turns out to be there already stays whose it was
  /// (`ExtensionCatalogWrite.addedBy`).
  void broughtBy(String url, ExtensionId plugin) {
    _open();
    _ensureSystem(plugin.system, 'plugin');
    _addedBy[url] = plugin.id;
  }

  /// Notes that a person has seen [ids] in the listing of the repository at
  /// [url], or needn't be told of them, beside those noted before
  /// (`ExtensionCatalogWrite.seenPackages`).
  void noteSeen(String url, Iterable<String> ids) {
    _open();
    (_seenPackages[url] ??= {}).addAll(ids);
  }

  /// Sets the state of the repository row at [url], when there is one. Where
  /// that is a short code, [leadsTo] is what stands for the address it leads to
  /// (`ExtensionCatalogWrite.leadsTo`).
  void setState(String url, String state, {String? leadsTo}) {
    _open();
    _states[url] = state;
    if (leadsTo != null) _leadsTo[url] = leadsTo;
  }

  /// Drops the stored listing of the repository row at [url], and every etag
  /// stored with it, when there is one, keeping the rest of the row: what a
  /// SkyStream or CloudStream removal says of those it takes along, so that a
  /// removed row neither counts toward its system's listings nor is decoded
  /// again, and a re-add fetches it afresh (Ruling 2H-82). The store drops those
  /// of each row that is removed (plan 6C, 6C-R20).
  void dropListing(String url) {
    _open();
    _droppedListings.add(url);
  }

  /// Records [check], one repository's refresh, made from its row as its step
  /// read it: in [readState], last checked at [readCheckedAt].
  ///
  /// The commit drops it when the row is no longer so: someone else checked,
  /// removed or re-added the repository since, and this older answer must
  /// not overwrite theirs. Times are compared to the millisecond, as rows
  /// keep them, so a local and a UTC time of one instant agree. [checked]
  /// names the checks the commit wrote.
  ///
  /// **A check of a url this batch adds** is kept, without that re-check,
  /// while no row is there at the commit: the row will be this batch's own,
  /// so [readState] and [readCheckedAt] are not read (Ruling 2H-28). When
  /// someone else made a row for it meanwhile, their row comes first and is
  /// read as any other. A check with neither a row nor an add is dropped.
  void check(
    ExtensionRepositoryCheck check, {
    required String readState,
    required DateTime? readCheckedAt,
  }) {
    _open();
    _checks.add((
      check: check,
      readState: readState,
      readCheckedAt: readCheckedAt,
    ));
  }

  /// The urls of the checks the commit wrote, once it has succeeded: a check
  /// its re-check dropped is not among them. Empty until then, and after a
  /// commit that failed.
  Set<String> get checked => _checked;
  Set<String> _checked = const {};

  /// The repository rows the commit added, as it positioned them: an
  /// appended row at the system's next position, in the order rows were
  /// added, and one not appended as it was given. A row whose address had a
  /// row is not among them: the write left it. Empty until the commit has
  /// succeeded, and after a commit that failed.
  ///
  /// With [seenMarked], it is what an add builds its view from when its
  /// read-back fails, so no catalog copies the batch's rules (Ruling 2H-72;
  /// the final review's shared source).
  List<ExtensionRepository> get positioned => _positionedRows;
  List<ExtensionRepository> _positionedRows = const [];

  /// The plugins the commit's write marked seen ([seen]): each reads as seen
  /// once it has landed. Empty until the commit has succeeded, and after a
  /// commit that failed.
  Set<ExtensionId> get seenMarked => _seenMarked;
  Set<ExtensionId> _seenMarked = const {};

  /// Installs or updates [entry]'s plugin, with the files its step staged.
  ///
  /// **One entry per plugin:** a second entry for a plugin the batch holds
  /// one for is refused with a [StateError], and its staged files stay its
  /// caller's. A catalog keeps one entry per plugin per pass: a reinstall of
  /// a repaired row, an update and a retry of the same plugin are one.
  ///
  /// **The expected values** are the row as its writer read it: its
  /// `installedVersion`, null when it is not installed, and its
  /// `repositoryUrl`, which an uninstall keeps, so a row uninstalled since an
  /// earlier install still names it. Both are null only when there is no
  /// row. The commit drops the entry when its `matches` no longer holds for
  /// the row.
  ///
  /// **The files**, which a dropped or discarded entry deletes, and never
  /// anything else:
  /// - a folder (SkyStream): [staged], the folder the new files were
  ///   unpacked in, to be renamed to [live], the plugin's folder, at the
  ///   commit. The two come together.
  /// - a file (CloudStream): [file], the download staged by
  ///   [stagedFileFor]'s name beside its final path. The commit renames it to
  ///   that path when no file is there; a file that is there already, a
  ///   same-version file an uninstall left or another install wrote, is kept,
  ///   and the staged one deleted. Any other file is refused with an
  ///   [ArgumentError].
  void install(
    ExtensionPluginInstall entry, {
    Directory? staged,
    Directory? live,
    File? file,
  }) {
    _open();
    _ensureSystem(entry.id.system, 'entry');
    if ((staged == null) != (live == null)) {
      throw ArgumentError('staged and live come together');
    }
    if (file != null && staged != null) {
      throw ArgumentError('an install stages a folder or a file, not both');
    }
    final target = file == null ? null : _targetOf(file);
    if (file != null && target == null) {
      throw ArgumentError.value(
        file.uri.pathSegments.last,
        'file',
        'not a staged file (stagedFileFor)',
      );
    }
    if (_installs.any((install) => install.entry.id == entry.id)) {
      throw StateError('the batch holds an entry for ${entry.id.label}');
    }
    _installs.add(
      _Install(entry, staged: staged, live: live, file: file, target: target),
    );
  }

  /// Moves a plugin's source to another repository ([ExtensionSourceMove]),
  /// dropped at the commit when its `matches` no longer holds.
  void move(ExtensionSourceMove entry) {
    _open();
    _ensureSystem(entry.id.system, 'entry');
    _moves.add(entry);
  }

  /// Uninstalls a plugin's row ([ExtensionPluginRemoval]), dropped at the
  /// commit when its `matches` no longer holds. Its files are the caller's
  /// to delete after the commit.
  void remove(ExtensionPluginRemoval entry) {
    _open();
    _ensureSystem(entry.id.system, 'entry');
    _removals.add(entry);
  }

  /// Marks [ids] seen at the commit's time, where they have no seen time.
  void seen(Iterable<ExtensionId> ids) {
    _open();
    _seen.addAll(ids);
  }

  /// Clears [id]'s failure rows of [kind], or all of them when [kind] is
  /// null.
  void clear(ExtensionId id, {String? kind}) {
    _open();
    _clears.add((id: id, kind: kind));
  }

  /// Records [failure] at the commit's time. Kind `cancelled` is refused at
  /// once with an [ArgumentError], as `ExtensionCatalogStore.apply` would
  /// refuse it at the commit, after the swap: a cancelled call is never
  /// stored.
  void fail(ExtensionFailureWrite failure) {
    _open();
    if (failure.kind == 'cancelled') {
      throw ArgumentError.value(
        failure.kind,
        'failure.kind',
        'a cancelled call is not stored',
      );
    }
    _failures.add(failure);
  }

  /// Writes the batch, by Ruling 2H-10's commit rule. Call it under the
  /// system's lock, so no other catalog write lands between its read and its
  /// write.
  ///
  /// What a fetch was asked against is the caller's to compare first, with
  /// the [ledger]: a row's own fields, which step 2 compares, can read as
  /// before though somebody removed the repository, or the plugin, and added
  /// it again.
  ///
  /// 1. It reads the plugin rows it goes by, from [plugins], which only a
  ///    batch with installs, moves or removals needs, and, for a batch with
  ///    checks or appended repositories, its repository rows, from
  ///    [repositories].
  /// 2. It drops each install, move and removal whose `matches` no longer
  ///    holds for its row, and deletes a dropped install's staged files: its
  ///    staged folder or file, and nothing else. It drops each check whose
  ///    row is no longer in the state, or checked at the time, its step read
  ///    ([check]); [checked] names the rest once the write is done.
  /// 3. It gives each appended repository the system's highest position + 1,
  ///    in order. One whose address has a row keeps its own: the write leaves
  ///    it.
  /// 4. It puts each kept install's staged files in place:
  ///    - a folder: the live folder, when there is one, is renamed to
  ///      `.tmp-install-old-<name>-<ms>` beside it, and the staged folder to
  ///      the live folder's name;
  ///    - a file: the staged file is renamed to its final path when no file
  ///      is there; one that is there is kept, and the staged file deleted.
  /// 5. It writes the rows through [store], in one transaction, at [at], and
  ///    then the [ledger].
  /// 6. Then it deletes the old folders. Any throw from the write, of any
  ///    type, is a failed commit: what the swap put in place is deleted, the
  ///    old folders are renamed back, every staged file is deleted, and the
  ///    throw goes on. A file the commit did not create, one at its final
  ///    path before it, is never deleted. A throw before the swap deletes the
  ///    staged files too.
  ///
  /// Answers what the write applied; [checked], [positioned] and
  /// [seenMarked] then say what it wrote.
  Future<ExtensionCatalogApplied> commit({
    required ExtensionCatalogStore store,
    required ExtensionRepositoryStore repositories,
    ExtensionPluginStore? plugins,
    required DateTime at,
  }) async {
    _open();
    _spent = true;
    final kept = <_Install>[];
    var checks = const <ExtensionRepositoryCheck>[];
    var added = const <ExtensionRepository>[];
    final ExtensionCatalogApplied applied;
    try {
      final rows = await _pluginRows(plugins);
      final repositoryRows = await _repositoryRows(repositories);
      final dropped = <_Install>[];
      for (final install in _installs) {
        final holds = install.entry.matches(rows[install.entry.id]);
        (holds ? kept : dropped).add(install);
      }
      for (final install in dropped) {
        await install.deleteStaged();
      }
      checks = _keptChecks(repositoryRows);
      added = _positioned(repositoryRows);
      for (final install in kept) {
        await install.swapIn(at);
      }
      applied = await store.apply(
        ExtensionCatalogWrite(
          system: system,
          at: at,
          added: added,
          addedBy: _addedBy,
          states: _states,
          leadsTo: _leadsTo,
          droppedListings: [..._droppedListings],
          checks: checks,
          seenPackages: _seenPackages,
          installs: [for (final install in kept) install.entry],
          moves: [
            for (final move in _moves)
              if (move.matches(rows[move.id])) move,
          ],
          removals: [
            for (final removal in _removals)
              if (removal.matches(rows[removal.id])) removal,
          ],
          seen: _seen.toList(),
          clears: _clears,
          failures: _failures,
        ),
      );
    } catch (error, stack) {
      for (final install in _installs) {
        await install.rollBack();
      }
      Error.throwWithStackTrace(error, stack);
    }
    _writeLedger(applied, checks);
    _checked = {for (final check in checks) check.url};
    _positionedRows = List.unmodifiable([
      for (final row in added)
        if (applied.added.contains(row.url)) row,
    ]);
    _seenMarked = Set.unmodifiable(_seen);
    for (final install in kept) {
      await install.deleteOld();
    }
    return applied;
  }

  /// Writes in the [ledger] what the commit [applied]: which repositories were
  /// added or changed their state, which plugins were installed or removed,
  /// and how long each listing is that it wrote with [checks], or dropped.
  void _writeLedger(
    ExtensionCatalogApplied applied,
    List<ExtensionRepositoryCheck> checks,
  ) {
    final ledger = this.ledger;
    if (ledger == null) return;
    for (final url in {..._states.keys, ...applied.added}) {
      ledger.repositoryChanged(url);
    }
    applied.removed.forEach(ledger.extensionChanged);
    for (final _Install(:entry) in _installs) {
      if (!applied.installed.contains(entry.id)) continue;
      ledger.extensionInstalled(entry.id, from: entry.repositoryUrl);
    }
    for (final url in _droppedListings) {
      ledger.listingWritten(url, 0);
    }
    for (final check in checks) {
      if (check.listingJson case final listing?) {
        ledger.listingWritten(check.url, listing.length);
      }
    }
  }

  /// Deletes every file the batch's installs staged, and writes nothing. A
  /// batch committed or discarded already is left as it is.
  Future<void> discard() async {
    if (_spent) return;
    _spent = true;
    for (final install in _installs) {
      await install.deleteStaged();
    }
  }

  /// The plugin rows, by id, that the batch's installs, moves and removals go
  /// by: none without any, the one row when there is one, and all of the
  /// system's for more. A pass installs each extension by itself, and the table
  /// has a row for every package that was ever listed.
  Future<Map<ExtensionId, ExtensionPluginRecord>> _pluginRows(
    ExtensionPluginStore? plugins,
  ) async {
    final ids = {
      for (final install in _installs) install.entry.id,
      for (final move in _moves) move.id,
      for (final removal in _removals) removal.id,
    };
    if (ids.isEmpty) return const {};
    if (plugins == null) {
      throw ArgumentError.notNull('plugins');
    }
    if (ids.length == 1) {
      return {ids.single: ?await plugins.get(ids.single)};
    }
    return {for (final row in await plugins.list(system)) row.id: row};
  }

  /// The system's repository rows, read when the batch has a check or an
  /// appended repository; none otherwise.
  Future<List<ExtensionRepository>> _repositoryRows(
    ExtensionRepositoryStore repositories,
  ) async => _checks.isEmpty && !_added.any((added) => added.append)
      ? const []
      : await repositories.list(system);

  /// The checks [check] keeps against the system's [rows]: each whose row is
  /// still in the state, and checked at the time, its step read; and, with
  /// no row there, each of a url this batch adds. A check with neither is
  /// dropped.
  List<ExtensionRepositoryCheck> _keptChecks(List<ExtensionRepository> rows) {
    final adds = {for (final (:row, append: _) in _added) row.url};
    final kept = <ExtensionRepositoryCheck>[];
    for (final (:check, :readState, :readCheckedAt) in _checks) {
      final row = repositoryAt(rows, check.url, leadsTo: _leadsTo[check.url]);
      final holds = row == null
          ? adds.contains(check.url)
          : row.state == readState &&
                row.lastCheckedAt?.millisecondsSinceEpoch ==
                    readCheckedAt?.millisecondsSinceEpoch;
      if (holds) kept.add(check);
    }
    return kept;
  }

  /// The added rows, each appended one at the system's next position, from
  /// the system's [rows].
  List<ExtensionRepository> _positioned(List<ExtensionRepository> rows) {
    if (!_added.any((added) => added.append)) {
      return [for (final added in _added) added.row];
    }
    var next = 0;
    for (final row in rows) {
      if (row.position >= next) next = row.position + 1;
    }
    final taken = <String>{};
    return [
      for (final (:row, :append) in _added)
        if (!append ||
            !taken.add(row.url) ||
            repositoryAt(rows, row.url) != null)
          row
        else
          _at(row, next++),
    ];
  }

  void _open() {
    if (_spent) {
      throw StateError('the batch was committed or discarded already');
    }
  }

  void _ensureSystem(ExtensionSystem of, String name) {
    if (of != system) {
      throw ArgumentError.value(of, name, 'not of the batch system $system');
    }
  }

  /// The final path of [staged], a file [stagedFileFor] named: the name
  /// between its leading `.` and its [kCatalogStagedMark], beside it. Null
  /// when [staged] is no such file.
  static File? _targetOf(File staged) {
    final name = staged.uri.pathSegments.last;
    final mark = name.lastIndexOf(kCatalogStagedMark);
    if (!name.startsWith('.') ||
        mark < 2 ||
        mark + kCatalogStagedMark.length == name.length) {
      return null;
    }
    return File(
      '${staged.parent.path}${Platform.pathSeparator}'
      '${name.substring(1, mark)}',
    );
  }

  /// [row] at [position], every other field kept.
  static ExtensionRepository _at(ExtensionRepository row, int position) =>
      ExtensionRepository(
        system: row.system,
        url: row.url,
        kind: row.kind,
        state: row.state,
        addedAt: row.addedAt,
        name: row.name,
        position: position,
        enabled: row.enabled,
        lastCheckedAt: row.lastCheckedAt,
        lastUpdatedAt: row.lastUpdatedAt,
        lastError: row.lastError,
        etag: row.etag,
      );
}

/// A check of a batch, with its row as its step read it.
typedef _Check = ({
  ExtensionRepositoryCheck check,
  String readState,
  DateTime? readCheckedAt,
});

/// One install of a batch, with its staged files, and where its swap stands.
final class _Install {
  _Install(this.entry, {this.staged, this.live, this.file, this.target});

  final ExtensionPluginInstall entry;
  final Directory? staged;
  final Directory? live;

  /// The staged file, and [target], its final path.
  final File? file;
  final File? target;

  /// The live folder moved aside by [swapIn], until it is deleted or put
  /// back.
  Directory? _old;

  /// Whether [staged] has been renamed to [live].
  bool _swapped = false;

  /// Whether [swapIn] made [target], by renaming [file] to it: only then is
  /// it this commit's to take back.
  bool _madeTarget = false;

  /// Puts the staged files in place: for a folder, the live folder renamed
  /// aside, when there is one, then the staged one to its name; for a file,
  /// the staged file renamed to its final path, unless a file is there, which
  /// is kept, the staged file deleted.
  Future<void> swapIn(DateTime at) async {
    final file = this.file;
    final target = this.target;
    if (file != null && target != null) {
      if (await target.exists()) {
        await _deleteQuietly(file);
      } else {
        await file.rename(target.path);
        _madeTarget = true;
      }
      return;
    }
    final staged = this.staged;
    final live = this.live;
    if (staged == null || live == null) return;
    if (await live.exists()) {
      final name = live.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      final old = Directory(
        '${live.parent.path}${Platform.pathSeparator}'
        '.tmp-install-old-$name-${at.millisecondsSinceEpoch}',
      );
      await live.rename(old.path);
      _old = old;
    }
    await staged.rename(live.path);
    _swapped = true;
  }

  /// Deletes the old folder [swapIn] moved aside. One that cannot be deleted
  /// is left for the next launch's sweep of `.tmp-install-*` folders: the
  /// rows are written by then.
  Future<void> deleteOld() async {
    final old = _old;
    _old = null;
    if (old != null) await _deleteQuietly(old);
  }

  /// Takes the swap back and deletes the staged files: the new files, where
  /// the swap put them in place, are deleted, and the old folder is renamed
  /// back. A final file the swap did not make stays. Each step goes on
  /// whatever the one before it met, so the most is put back.
  Future<void> rollBack() async {
    final target = this.target;
    if (_madeTarget && target != null) {
      await _deleteQuietly(target);
      _madeTarget = false;
    }
    final live = this.live;
    if (_swapped && live != null) {
      await _deleteQuietly(live);
      _swapped = false;
    }
    final old = _old;
    if (old != null && live != null) {
      try {
        await old.rename(live.path);
        _old = null;
      } on FileSystemException {
        // Left aside; the next launch's sweep takes it.
      }
    }
    await deleteStaged();
  }

  /// Deletes the staged folder and the staged file, where they are there:
  /// never the live folder or the final file.
  Future<void> deleteStaged() async {
    final staged = this.staged;
    final file = this.file;
    if (staged != null) await _deleteQuietly(staged);
    if (file != null) await _deleteQuietly(file);
  }
}

/// Deletes [entity] and what is in it, when it is there. A delete that fails
/// is left: a commit's outcome never turns on cleaning up.
Future<void> _deleteQuietly(FileSystemEntity entity) async {
  try {
    if (await entity.exists()) await entity.delete(recursive: true);
  } on FileSystemException {
    // Left for the next launch's sweep.
  }
}

/// Whether what an install left of [plugin] can't be read, as the join found
/// that would have registered it: its `load` row says `badDownload`. Loading it
/// again can't help, so its Retry fetches it anew (plan 6C-7).
Future<bool> isInstallDamaged(
  ExtensionFailureStore failures,
  ExtensionId plugin,
) async => [
  for (final failure in await failures.list(system: plugin.system))
    if (failure.id == plugin && failure.kind == ExtensionFailureKinds.load)
      catalogFaultOf(failure.message).code,
].contains(CatalogFaultCode.badDownload);
