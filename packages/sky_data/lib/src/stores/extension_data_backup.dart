import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../db/app_database.dart';
import '../extensions/removed_address.dart' show nuvioSlugOfStored;
import '../portable/change_log.dart';
import '../portable/portable_record.dart' show PortableKind;
import 'extension_data_store.dart';
import 'extension_settings_home.dart';
import 'extension_statements.dart' show readPlugin;

/// A row of what extensions keep for themselves, as a backup has it.
typedef BackedUpRow = ({String key, String? owner, String value, int atMs});

/// What extensions keep for themselves (`ExtensionData`), on its way into a sealed
/// backup and out of it. Use one for each backup that is read.
///
/// **No code gets what was meant for another's** (plan 6C, 6C-13), out of a
/// backup neither. The settings of a SkyStream plugin come with the address they
/// belong to (`/from/<package>`), and are taken where nothing of the plugin is
/// here, or where its code here is from that same address. What v2 left for the
/// Nuvio repositories of its time comes with the note of which those are, and only
/// where there is nothing of the kind.
@internal
final class ExtensionDataBackup {
  ExtensionDataBackup(this._db, this._store);

  final AppDatabase _db;
  final ExtensionDataStore _store;
  late final ChangeLog _log = ChangeLog.of(_db);

  static const String _from = '/from/';
  static const String _nuvio = '/nuvio/';
  static const String _oldNuvio = 'nuvio/';
  static const String _shared = '/shared/';

  /// The address that the backup's settings of each plugin belong to.
  final Map<String, String> _sources = {};

  /// The plugin behind each owner of a row.
  final Map<String, String> _packages = {};

  /// Whether the settings of each plugin are taken.
  final Map<String, bool> _taken = {};
  bool? _takesOldNuvio;

  /// Up to [most] rows, without the first [place] of them: all but what is set
  /// aside for another address, and what is only this device's to know. A
  /// plugin's address comes before its settings.
  static Future<List<BackedUpRow>> rows(
    AppDatabase db, {
    required int place,
    required int most,
  }) async => [
    for (final row
        in await (db.select(db.extensionData)
              ..where(
                (t) =>
                    t.key.like('/%').not() |
                    t.key.like('$_from%') |
                    t.key.like('$_nuvio%') |
                    t.key.like('${_shared}_%'),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.key)])
              ..limit(most, offset: place))
            .get())
      (key: row.key, owner: row.owner, value: row.value, atMs: row.updatedAtMs),
  ];

  /// The keys of all that goes with the Nuvio repository at [url] once it is removed,
  /// as the log keeps them for an undo (`ChangeLog.noteKept`): what its scrapers
  /// have of their own, and that it uses what v2 left.
  static Future<Map<String, String?>> goingWith(
    AppDatabase db,
    String url,
  ) async {
    final slug = nuvioSlugOfStored(url);
    final rows =
        await (db.select(db.extensionData)..where(
              (t) =>
                  t.owner.equals('$_nuvio$slug') |
                  t.key.equals('$_shared$slug'),
            ))
            .get();
    return {for (final row in rows) row.key: null};
  }

  /// Takes [coming] in, in the order of [rows], page by page, and says how many
  /// were new, how many took another's place, and how many were refused.
  ///
  /// A row that is here stays, unless [replaces]. With [isKeyAnother] a row with
  /// something encrypted is refused: nothing here could read it. With [isUndo] the
  /// last backup is taken back: only a row that it has written, and that nobody has
  /// written since, takes its former value, and one that went with a repository
  /// ([goingWith]) comes back, whose it was.
  Future<({int added, int changed, int refused})> take(
    List<BackedUpRow> coming, {
    required bool replaces,
    required bool isKeyAnother,
    bool isUndo = false,
  }) => _store.exclusively(() async {
    var added = 0, changed = 0, refused = 0;
    final written = <String>{};
    final kept = isUndo ? await _byBackup() : null;
    bool hasGone(String key) =>
        kept != null && kept.containsKey(key) && kept[key] == null;
    // What v2 left goes later, once no other repository uses it.
    final hasOldGone = kept?.keys.any(
      (key) => key.startsWith(_shared) && hasGone(key),
    );
    await _db.transaction(() async {
      for (final row in coming) {
        final isSealed = row.value.startsWith('["sealed",');
        final comesBack =
            hasGone(row.key) ||
            (hasOldGone ?? false) && row.key.startsWith(_oldNuvio);
        if (isSealed && isKeyAnother || !comesBack && !await _takes(row)) {
          refused++;
          continue;
        }
        final there = await (_db.select(
          _db.extensionData,
        )..where((t) => t.key.equals(row.key))).getSingleOrNull();
        if (there != null && (!replaces || there.value == row.value) ||
            kept != null &&
                (there == null
                    ? !comesBack
                    : kept[row.key] != '${there.updatedAtMs}')) {
          continue;
        }
        await _db
            .into(_db.extensionData)
            .insert(
              ExtensionDataCompanion.insert(
                key: row.key,
                owner: Value(row.owner),
                updatedAtMs: row.atMs,
                value: row.value,
              ),
              mode: InsertMode.insertOrReplace,
            );
        written.add(row.key);
        there == null ? added++ : changed++;
      }
      if (!isUndo) {
        await _log.noteKept(PortableKind.extensionData, {
          for (final row in coming)
            if (written.contains(row.key)) row.key: '${row.atMs}',
        });
      }
    });
    await _store.refresh(written);
    return (added: added, changed: changed, refused: refused);
  });

  /// When the last backup has written each row that it has, by its key.
  Future<Map<String, String?>> _byBackup() =>
      _log.keptByBackup(PortableKind.extensionData);

  /// Takes away what the last backup has brought of what extensions keep, and nobody
  /// has written since: it isn't at one of [but], which were here before. Whose
  /// settings are whose stays noted.
  Future<int> dropOthers(Set<String> but) => _store.exclusively(() async {
    final kept = await _byBackup();
    if (kept.isEmpty) return 0;
    final gone = <String>[];
    var place = 0;
    while (true) {
      final some = await rows(_db, place: place, most: 250);
      gone.addAll([
        for (final (:key, owner: _, value: _, :atMs) in some)
          if (!but.contains(key) &&
              kept[key] == '$atMs' &&
              (!key.startsWith('/') || key.startsWith(_nuvio)))
            key,
      ]);
      if (some.length < 250) break;
      place += some.length;
    }
    for (final some in gone.slices(250)) {
      await (_db.delete(
        _db.extensionData,
      )..where((t) => t.key.isIn(some))).go();
    }
    await _store.refresh(gone.toSet());
    return gone.length;
  });

  Future<bool> _takes(BackedUpRow row) async {
    final (:key, :owner, :value, atMs: _) = row;
    if (key.startsWith(_from)) {
      final package = key.substring(_from.length);
      if (owner != keptOwnerOf(package)) return false;
      _sources[package] = value;
      for (final one in ExtensionDataStore.skyStreamOwners(package)) {
        _packages[one] ??= package;
      }
      return _takesPlugin(package);
    }
    if (key.startsWith(_nuvio)) {
      final end = key.indexOf('/', _nuvio.length);
      return end > 0 && owner == key.substring(0, end);
    }
    if (key.startsWith(_shared) || key.startsWith(_oldNuvio)) {
      return _takesOldNuvio ??= !await _hasOldNuvio();
    }
    if (key.startsWith('/')) return false;
    // A flat key of v2's, which nobody reads.
    if (owner == null || owner != ExtensionDataStore.ownerOf(key)) return false;
    return _takesPlugin(_packages[owner] ?? owner);
  }

  Future<bool> _takesPlugin(String package) async =>
      _taken[package] ??= await _isSameSource(package);

  Future<bool> _isSameSource(String package) async {
    final id = ExtensionId(ExtensionSystem.skystream, package);
    final stamp = await readStamp(_db, package);
    if (stamp == null &&
        !((await readPlugin(_db, id))?.installed ?? false) &&
        !await hasSettings(_db, package)) {
      return true;
    }
    final source = _sources[package];
    return source != null && source == await homeAddressOf(_db, id);
  }

  Future<bool> _hasOldNuvio() async =>
      await (_db.select(_db.extensionData)
            ..where(
              (t) => t.key.like('$_oldNuvio%') | t.key.like('${_shared}_%'),
            )
            ..limit(1))
          .getSingleOrNull() !=
      null;
}
