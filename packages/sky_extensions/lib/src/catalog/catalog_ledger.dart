/// What a system's catalog knows of its own writes, for its commits to compare
/// with (plan 6C-3, R6).
library;

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionRepositoryStore;

import 'catalog_listings_total.dart';

/// One system's ledger: when each of its repositories and extensions last
/// changed hands, and how long its stored listings are. `CatalogBatch` writes
/// it, right after its rows, under the catalog's lock.
///
/// **Changing hands.** A fetch holds no lock, so a person may do anything to
/// what it was asked against before its commit. No field of a row tells for
/// certain: a repository that was removed and added again reads as before but
/// for a clock, which can be set back, and an extension that was removed and
/// installed again at the same version reads exactly as before. So the ledger
/// counts. Each add, add again and removal of a repository, and each install,
/// update and removal of an extension, is a moment later than all before it,
/// and the count never goes back. What fetches remembers the [moment] before it
/// reads the rows it asks for; its commit looks, under the lock, whether they
/// changed since ([repositoryUnchanged], [extensionUnchanged]). An install that
/// a person asked for gives way to less, so the ledger also knows what they took
/// back ([uninstalled]) and where an extension was installed from meanwhile
/// ([installedFrom]).
///
/// The count is written after the rows. So one who reads both between the two
/// takes a new row for a changed one, and gives up what would have held; never
/// the other way round.
///
/// A check is no change of hands: an install goes on when the pass has checked
/// its repository meanwhile. Two checks of one repository are told apart by its
/// row (`CatalogBatch.check`). Nor is a move of an extension's source: what a
/// person asked for goes on, and what a pass planned compares the source, as
/// its row has it.
///
/// It lives as long as its catalog, which is as long as the app runs: nothing
/// that was fetched outlives it.
final class CatalogLedger {
  /// The ledger of [system], over the rows of [repositories], read where they
  /// are used.
  CatalogLedger(this.system, this._repositories);

  final ExtensionSystem system;
  final ExtensionRepositoryStore Function() _repositories;

  int _moment = 0;

  /// The moment each repository, by its stored address, and each extension,
  /// by its id, last changed hands. One that is not in it hasn't since the
  /// app started.
  final Map<Object, int> _changed = {};

  /// When a person last uninstalled each extension, by its id.
  final Map<ExtensionId, int> _uninstalled = {};

  /// When each extension was last installed, by its id, and from which address.
  final Map<ExtensionId, ({int at, String? from})> _installed = {};

  /// How many installs of each extension that a person asked for are under way,
  /// by its id.
  final Map<ExtensionId, int> _installing = {};

  /// How long each stored listing is, in `String.length`, by its row's
  /// address; null until [total] was first asked for.
  Map<String, int>? _lengths;

  /// Now: to be remembered before the rows are read.
  int get moment => _moment;

  /// Whether nobody changed the repository stored at [url] since [moment].
  bool repositoryUnchanged(String url, {required int since}) =>
      _unchanged(url, since);

  /// Whether nobody changed the extension [id] since [moment].
  bool extensionUnchanged(ExtensionId id, {required int since}) =>
      _unchanged(id, since);

  bool _unchanged(Object what, int since) => (_changed[what] ?? 0) <= since;

  /// Notes that the repository stored at [url] was added, added again or
  /// removed, now.
  void repositoryChanged(String url) => _changed[url] = ++_moment;

  /// Notes that the extension [id] was removed, now, with its repository.
  void extensionChanged(ExtensionId id) => _changed[id] = ++_moment;

  /// Notes that the extension [id] was installed or updated, now, from the
  /// repository at the address [from].
  void extensionInstalled(ExtensionId id, {required String? from}) {
    extensionChanged(id);
    _installed[id] = (at: _moment, from: from);
  }

  /// Notes that a person uninstalled the extension [id], now, though it wasn't
  /// installed: an install of it may be under way.
  void extensionUninstalled(ExtensionId id) {
    extensionChanged(id);
    _uninstalled[id] = _moment;
  }

  /// Whether a person uninstalled the extension [id] since [moment]. That takes
  /// back each install they asked for before.
  bool uninstalled(ExtensionId id, {required int since}) =>
      (_uninstalled[id] ?? 0) > since;

  /// The address that the extension [id] was last installed from since
  /// [moment]; null when nobody installed it since. Its row may name another
  /// one by now, where a source is moved: this is where its files are from.
  String? installedFrom(ExtensionId id, {required int since}) =>
      switch (_installed[id]) {
        (:final at, :final from) when at > since => from,
        _ => null,
      };

  /// Runs [install], which a person asked for, and knows the extension [id] as
  /// one that [isInstalling] until it has ended.
  Future<void> whileInstalling(
    ExtensionId id,
    Future<void> Function() install,
  ) async {
    _installing.update(id, (count) => count + 1, ifAbsent: () => 1);
    try {
      await install();
    } finally {
      final left = _installing[id]! - 1;
      left == 0 ? _installing.remove(id) : _installing[id] = left;
    }
  }

  /// Whether an install of the extension [id] that a person asked for is under
  /// way.
  bool isInstalling(ExtensionId id) => _installing.containsKey(id);

  /// The system's stored listings as they are now, added up. Called under the
  /// lock. The first call reads each text, one after another, for its length
  /// alone; from then on the ledger is told each one that is written
  /// ([listingWritten]).
  Future<CatalogListingsTotal> total() async =>
      CatalogListingsTotal((_lengths ??= await _read()).values);

  Future<Map<String, int>> _read() async {
    final store = _repositories();
    final lengths = <String, int>{};
    for (final row in await store.list(system)) {
      final stored = await store.withListing(system, row.url);
      lengths[row.url] = stored?.listingJson?.length ?? 0;
    }
    return lengths;
  }

  /// Notes that the listing stored at [url] is now [length] long, 0 for one
  /// that was dropped.
  void listingWritten(String url, int length) => _lengths?[url] = length;
}
