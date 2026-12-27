import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:drift/drift.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, addressKeyOf;

import '../db/app_database.dart';
import '../extensions/removed_address.dart';
import 'extension_data_store.dart' show extensionDataRow;
import 'extension_records.dart';
import 'extension_settings_home.dart' show readdressSettings;
import 'extension_statements.dart';
import 'store_support.dart' show emptyLog, giveRoomBack, wiping;

// How the address of a repository leaves the database when a person removes it,
// and comes back when they add it again (plan 6C, 6C-R20). What stands in its
// place, and who asks for it, is `extensions/removed_address.dart`'s.
//
// Both happen in one write, at one end of it each: the address is taken out last
// ([concealing]), once everything that goes by it is written, and put back first
// ([revealRepository]). So in between, and for as long as a repository is there,
// everybody compares addresses as ever.
//
// The file is private to the package. Not for Stremio's add-ons: their rows are
// forgotten whole (6G-R8).

bool _isConcealed(ExtensionSystem system) => system != ExtensionSystem.stremio;

/// Runs [write], one of [system]'s repositories, in a transaction, and takes the
/// address of each that is removed by its end out of the database. [removes] says
/// that it removes one; without, it still does so for one that an older build
/// left with its address. [leadsTo] is what stands for the address a short code
/// led to (`removedKeyOf`), by the code's own address.
///
/// What is replaced or deleted meanwhile is overwritten in the file ([wiping]),
/// and afterwards the pages that nobody uses go, where an older listing may lie,
/// and the log. When that can't be done, or the app ends before it is, the next
/// write of any system's repositories does it ([_owe]). A copy can stay in the
/// unused space of a page that is in use ([emptyLog]).
Future<T> concealing<T>(
  AppDatabase db,
  ExtensionSystem system,
  Future<T> Function() write, {
  bool removes = false,
  Map<String, String> leadsTo = const {},
}) async {
  if (!_isConcealed(system)) return db.transaction(write);
  final conceals = removes || await _isAnyOpen(db, system);
  if (!conceals && !await _isOwed(db)) return db.transaction(write);
  final answer = await db.transaction(() async {
    if (!conceals) return write();
    late final T answer;
    await wiping(db, () async {
      answer = await write();
      await _conceal(db, system, leadsTo);
    });
    return answer;
  });
  try {
    // In this order: the file itself keeps the pages until the log is emptied
    // into it.
    await giveRoomBack(db);
    if (await emptyLog(db)) await _settle(db);
  } on Object {
    // It is written by now, and no row holds the address: it stays owed.
  }
  return answer;
}

/// Where it stands that the database's free pages and its log may still hold a
/// removed repository's address: a row of the app's own, as those of whose the
/// settings are (`extension_settings_home.dart`).
const String _owed = '/unwiped';

/// Notes that the free pages and the log are to go, in the write that makes it
/// so.
Future<void> _owe(AppDatabase db) => db
    .into(db.extensionData)
    .insert(
      extensionDataRow(
        _owed,
        '',
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        owner: _owed,
      ),
      mode: InsertMode.insertOrIgnore,
    );

Future<bool> _isOwed(AppDatabase db) async {
  final t = db.extensionData;
  final note = db.selectOnly(t)
    ..addColumns([t.key])
    ..where(t.key.equals(_owed) & t.owner.equals(_owed));
  return await note.getSingleOrNull() != null;
}

Future<void> _settle(AppDatabase db) => (db.delete(
  db.extensionData,
)..where((t) => t.key.equals(_owed) & t.owner.equals(_owed))).go();

/// Whether a removed repository of [system] still has its address.
Future<bool> _isAnyOpen(AppDatabase db, ExtensionSystem system) async =>
    (await selectRepositories(db, system).map(repositoryOf).get()).any(_isOpen);

bool _isOpen(ExtensionRepository row) =>
    row.state == ExtensionRepository.removedState && !isRemovedAddress(row.url);

/// Takes the addresses of every system's removed repositories out of what an
/// import has just written, in its transaction: v2 noted them beside the
/// extensions that it had seen, and v3 may have removed one that v2 still has. An
/// extension that v2 had installed from there stays installed.
Future<void> concealImported(AppDatabase db) async {
  final t = db.extensionRepositories;
  final removed =
      await (db.selectOnly(t, distinct: true)
            ..addColumns([t.system])
            ..where(t.state.equals(ExtensionRepository.removedState)))
          .map((row) => row.read(t.system))
          .get();
  final systems = [
    for (final system in ExtensionSystem.values)
      if (_isConcealed(system) && removed.contains(system.name)) system,
  ];
  if (systems.isEmpty) return;
  await wiping(db, () async {
    for (final system in systems) {
      await _conceal(db, system, const {});
    }
  });
}

/// Takes the addresses of the removed repositories of [system] out of their rows
/// and their notes, and out of what is kept of their extensions: their rows, and
/// whose the settings are ([_readdressExtensions]). What a repository
/// says of itself goes with it: its listing, its name, its tag and its last
/// error.
///
/// What is kept for an address that an active one has too, in another spelling,
/// is that one's, and stays.
Future<void> _conceal(
  AppDatabase db,
  ExtensionSystem system,
  Map<String, String> leadsTo,
) async {
  final rows = await selectRepositories(db, system).map(repositoryOf).get();
  if (rows.any(_isOpen)) await _owe(db);
  for (final row in rows.where(_isOpen)) {
    final also = leadsTo[row.url];
    final url = removedAddressOf(row.url, leadsTo: also);
    // Whatever was removed there before is this one.
    await deleteRepository(db, system, url);
    if (also != null) {
      final keys = removedKeysOf(url).toSet();
      await _forgetRemoved(
        db,
        system,
        (other) => other.url != row.url && keys.containsAll(_keysOf(other)),
      );
    }
    await _moveRow(db, system, from: row.url, to: url);
    await updateRepository(
      db,
      system,
      url,
      const ExtensionRepositoriesCompanion(
        name: Value(null),
        etag: Value(null),
        lastError: Value(null),
        listingJson: Value(null),
      ),
    );
  }
  final active = {
    for (final row in rows)
      if (row.state != ExtensionRepository.removedState) removedKeyOf(row.url),
  };
  final gone = {
    for (final row in rows)
      if (row.state == ExtensionRepository.removedState)
        if (removedKeyOf(row.url) case final key when !active.contains(key))
          key,
  };
  if (gone.isEmpty) return;
  // Many extensions have one address.
  final keys = <String, String?>{};
  String? to(String address) => keys.putIfAbsent(address, () {
    if (isRemovedAddress(address)) return null;
    final key = removedKeyOf(address);
    return gone.contains(key) ? key : null;
  });
  await _readdressExtensions(db, system, to, asRow: (key) => key);
}

/// Puts [url] back where what stands for it does, if the repository there was
/// removed: a person adds it again. It takes this address, however it was spelled
/// before, and by which of the two of a short code: [leadsTo] is what stands for
/// the address that [url] itself leads to, if to another. Nothing stands for
/// either any more then, so nobody is kept from a repository they want back.
///
/// What was kept of its extensions is its own again, if it was kept for this
/// address. What was kept for the other of the two stays aside: a code can lead
/// elsewhere tomorrow, and settings, which can hold a password, belong to the
/// address the code came from (6C-13). The person can hand them over. For the same
/// reason the repository is as old as this write, [atMs] or now, when it comes
/// back by the other of the two: one that is older than an import gets the
/// settings of which v2 didn't say whose they are.
///
/// Nothing is written where there is no such repository. Its state is the
/// caller's to write.
Future<void> revealRepository(
  AppDatabase db,
  ExtensionSystem system,
  String url, {
  String? leadsTo,
  int? atMs,
}) async {
  if (!_isConcealed(system)) return;
  final from = (await repositoryRowAt(
    db,
    system,
    url,
    leadsTo: leadsTo,
  ))?.storedUrl;
  if (from == null) return;
  if (leadsTo != null) {
    await _forgetRemoved(
      db,
      system,
      (other) => other.url != from && _keysOf(other).contains(leadsTo),
    );
  }
  if (from == url) return;
  await _moveRow(
    db,
    system,
    from: from,
    to: url,
    addedAtMs: removedKeyOf(from) == removedKeyOf(url)
        ? null
        : atMs ?? DateTime.now().millisecondsSinceEpoch,
  );
  await returnKept(db, system, [url]);
}

/// Gives what is kept of the extensions of the repositories at [urls], which are
/// there again, their addresses back: also where no row says any more that one was
/// removed, as when a short code took the place of the address it leads to.
Future<void> returnKept(
  AppDatabase db,
  ExtensionSystem system,
  Iterable<String> urls,
) async {
  if (!_isConcealed(system) || urls.isEmpty) return;
  final back = {for (final url in urls) removedKeyOf(url): url};
  await _readdressExtensions(
    db,
    system,
    (kept) => switch (back[kept]) {
      final url? => addressKeyOf(url),
      null => null,
    },
    asRow: (next) => back[removedKeyOf(next)]!,
  );
}

Iterable<String> _keysOf(ExtensionRepository row) => removedKeysOf(row.url);

/// Deletes the removed repositories of [system] that [which] says: another one
/// stands for them, or is there again.
Future<void> _forgetRemoved(
  AppDatabase db,
  ExtensionSystem system,
  bool Function(ExtensionRepository row) which,
) async {
  final rows = await selectRepositories(db, system).map(repositoryOf).get();
  for (final row in rows) {
    if (row.state == ExtensionRepository.removedState && which(row)) {
      await deleteRepository(db, system, row.url);
    }
  }
}

/// Gives the row and the note at [from] the address [to], and the row the time
/// [addedAtMs], unless that is null.
Future<void> _moveRow(
  AppDatabase db,
  ExtensionSystem system, {
  required String from,
  required String to,
  int? addedAtMs,
}) async {
  final notes = db.extensionRepositoryNotes;
  await updateRepository(
    db,
    system,
    from,
    ExtensionRepositoriesCompanion(
      url: Value(to),
      addedAtMs: Value.absentIfNull(addedAtMs),
    ),
  );
  await (db.update(notes)
        ..where((t) => t.system.equals(system.name) & t.url.equals(from)))
      .write(ExtensionRepositoryNotesCompanion(url: Value(to)));
}

/// Deletes the row that has [url], and its note.
Future<void> deleteRepository(
  AppDatabase db,
  ExtensionSystem system,
  String url,
) async {
  await (db.delete(
    db.extensionRepositories,
  )..where((t) => t.system.equals(system.name) & t.url.equals(url))).go();
  await (db.delete(
    db.extensionRepositoryNotes,
  )..where((t) => t.system.equals(system.name) & t.url.equals(url))).go();
}

/// The address of its repository that an extension's details record.
const Expression<String> _recorded = CustomExpression(
  'CASE WHEN json_valid(details_json) '
  r"THEN json_extract(details_json, '$.repositoryUrl') END",
);

/// Puts what [to] gives for it, as `addressKeyOf` spells it, in the place of each
/// address that the extensions of [system] have from their repositories: the
/// settings' and, as [asRow] says it, that of each row and of an installed one's
/// details, which can name another than its row.
///
/// The person's own removal leaves no installed one that names what is gone: it
/// uninstalls each, or moves it to another repository. An import can bring one,
/// which v2 had installed from a repository that v3 has removed. It keeps what
/// stands for the address, in its row and its details, and not nothing: an
/// extension without a source is anybody's who lists it, and that one would
/// update it.
Future<void> _readdressExtensions(
  AppDatabase db,
  ExtensionSystem system,
  String? Function(String address) to, {
  required String Function(String next) asRow,
}) async {
  final t = db.extensionPlugins;
  final url = t.repositoryUrl;
  final named =
      await (db.selectOnly(t, distinct: true)
            ..addColumns([url, _recorded])
            ..where(t.system.equals(system.name)))
          .map((row) => [?row.read(url), ?row.read(_recorded)])
          .get();
  for (final address in named.expand((both) => both).toSet()) {
    final next = to(address);
    if (next == null) continue;
    final installed =
        await (db.select(t)..where(
              (t) =>
                  t.system.equals(system.name) &
                  t.installedVersion.isNotNull() &
                  (t.repositoryUrl.equals(address) | _recorded.equals(address)),
            ))
            .get();
    for (final row in installed) {
      final details = _readdressed(row.detailsJson, (recorded) {
        final next = to(recorded);
        return next == null ? recorded : asRow(next);
      });
      await (db.update(t)..where(
            (t) =>
                t.system.equals(system.name) &
                t.packageName.equals(row.packageName),
          ))
          .write(ExtensionPluginsCompanion(detailsJson: Value(details)));
    }
    await (db.update(t)..where(
          (t) => t.system.equals(system.name) & t.repositoryUrl.equals(address),
        ))
        .write(ExtensionPluginsCompanion(repositoryUrl: Value(asRow(next))));
  }
  if (system == ExtensionSystem.skystream) await readdressSettings(db, to);
}

/// [details], an installed extension's, with what [to] gives for the address of
/// its repository in that one's place; null for some that can't be read, which
/// tell nobody anything.
String? _readdressed(String? details, String Function(String recorded) to) {
  if (details == null) return null;
  try {
    final json = jsonDecode(details) as Map<String, Object?>;
    final recorded = json['repositoryUrl'];
    if (recorded is! String) return details;
    return jsonEncode({...json, 'repositoryUrl': to(recorded)});
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}
