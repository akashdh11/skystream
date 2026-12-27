import 'dart:async' show StreamController;
import 'dart:convert' show jsonEncode;

import 'package:collection/collection.dart' show IterableExtension;
import 'package:drift/drift.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, addressKeyOf, sameAddress;

import '../db/app_database.dart';
import '../extensions/removed_address.dart' show isRemovedAddress, removedKeyOf;
import 'extension_data_store.dart';
import 'extension_records.dart';
import 'extension_statements.dart' show readPlugin, updatePlugin;
import 'nuvio_shares.dart' show isNuvioOwnKey;

// Whose settings a SkyStream extension's are (plan 6C, 6C-13): they belong to
// the address their code came from, not to its package name, which any
// repository can take. The file is private to the package: the barrel does not
// export it.
//
// - **The stamp** says from which address the code was that the settings, the
//   storage and the person's own website address (`customBaseUrl`) belong to: a
//   row of `ExtensionData` under `/from/<package>`, which holds the address as
//   `addressKeyOf` spells it. The write of an install writes it
//   ([handSettings]), and so does the v2 import. An uninstall leaves it, and so
//   does a move of the extension's source, whose code is still the old one's.
// - **What is set aside** is what another address's code left: each row under
//   `/kept/<package>/<address>/<its key>`, the address percent-encoded, and
//   empty, or a number, where nobody knows it; the website address under the
//   same with no key after it. Nothing is deleted.
// - **For the address of a repository that was removed** a hash stands in both
//   (6C-R20, `extensions/removed_address.dart`), until it is added again.
// - **What the person is to be told** of a source that a pass changed or found by
//   itself (6C-13c) stands under `/moved/<package>`, until they have seen it:
//   the token a hub knows that repository by, and never its address.
// - **Nobody reads any of them as a setting.** No package name and no storage
//   namespace starts with a `/`, so no key an extension forms is one of these,
//   and their owner, `/<package>`, is no extension's. v2's flat keys can be any
//   text, but none has that owner, by which these are found.
//
// Each statement runs where it is called, in a transaction of the caller's.

const String _fromPrefix = '/from/';
const String _keptPrefix = '/kept/';
const String _movedPrefix = '/moved/';

/// The address of what was set aside where nobody knows whose it is.
const String _nobody = '';

/// What the stamp begins with while a swap is under way, and after one that
/// never ended: the files say then whose code there is ([settleSettings]). After
/// it stand where the settings were put, the address the new code is from, both
/// percent-encoded, and the stamp there was, each after a space.
const String _swapPrefix = ' was ';

/// What a [_swapPrefix] stamp says; null for any other.
({String shelf, String to, String was})? _swapOf(SettingsStamp? stamp) {
  final value = stamp?.address;
  if (value == null || !value.startsWith(_swapPrefix)) return null;
  final rest = value.substring(_swapPrefix.length);
  final first = rest.indexOf(' '), second = rest.indexOf(' ', first + 1);
  return (
    shelf: Uri.decodeComponent(rest.substring(0, first)),
    to: Uri.decodeComponent(rest.substring(first + 1, second)),
    was: rest.substring(second + 1),
  );
}

/// The text of a [_swapPrefix] stamp, which [_swapOf] reads.
String _swapStamp(({String shelf, String to, String was}) swap) =>
    '$_swapPrefix${Uri.encodeComponent(swap.shelf)} '
    '${Uri.encodeComponent(swap.to)} ${swap.was}';

/// What the address of a second thing begins with that was set aside where
/// nobody knows whose it is, a number after it: each has a shelf of its own, so
/// none is written over, and none comes back with another. No address begins
/// so.
const String _nobodysNext = '?';

/// Whether [address], one of [keptAddresses], says that nobody knows it.
///
/// Nobody knows that of a repository that was removed either: what stands for
/// its address says only that it is the same one when it comes back.
bool isNobodysAddress(String address) =>
    address.isEmpty ||
    address.startsWith(_nobodysNext) ||
    isRemovedAddress(address);

/// The stamp of a copy v2 installed without recording an address, as old as the
/// import is. No repository has this address: they are kept trimmed.
const String kImportedStamp = ' v2';

/// From which address the settings are, as `addressKeyOf` spells it, and when
/// that was written.
typedef SettingsStamp = ({String address, int atMs});

/// How often the settings of each name have changed hands, for all the stores
/// over a database: `ExtensionDataStore.handsOf`.
final Expando<Map<String, int>> _hands = Expando('extension settings hands');

/// The count of [packageName] in [db].
int handsIn(AppDatabase db, String packageName) =>
    _hands[db]?[packageName] ?? 0;

/// Counts one more of [packageName] in [db]: whoever read its settings or its
/// files before may have another address's from now.
void countHands(AppDatabase db, String packageName) =>
    (_hands[db] ??= {}).update(packageName, (n) => n + 1, ifAbsent: () => 1);

/// Who is told of each, for all the stores over a database:
/// `ExtensionDataStore.settled`.
final Expando<StreamController<SettledSettings>> _settled = Expando(
  'extension settings settled',
);

/// Tells each that is settled in [db].
StreamController<SettledSettings> settledIn(AppDatabase db) =>
    _settled[db] ??= StreamController.broadcast();

/// The owner of the app's rows about the settings of [packageName]: its stamp
/// and all that is set aside of it, and what is to be told of its source.
String keptOwnerOf(String packageName) => '/$packageName';

/// The key of the stamp of [packageName].
String stampKeyOf(String packageName) => '$_fromPrefix$packageName';

/// The key of what is to be told of the source of [packageName].
String movedKeyOf(String packageName) => '$_movedPrefix$packageName';

/// Whether [key] is one of the app's rows about an extension's source and whose
/// settings are whose, which nobody reads as a setting; or that of a Nuvio
/// scraper's own settings, which are read by another way (`NuvioSettingsStore`).
bool isKeptKey(String key) =>
    key.startsWith(_keptPrefix) ||
    key.startsWith(_fromPrefix) ||
    key.startsWith(_movedPrefix) ||
    isNuvioOwnKey(key);

/// Writes what the person is to be told of the source of [id], as the write of
/// an install or a move changes it from the repository [from] to [to].
///
/// [tellAs] is the token of [to], where a pass did it by itself; where a person
/// did, or there is none any more, nothing is to be told, of the last one
/// neither. An install from where it was already leaves what there is: the
/// person may not have seen it yet.
Future<void> noteSource(
  AppDatabase db,
  ExtensionId id, {
  required String? from,
  required String? to,
  required String? tellAs,
  required int atMs,
}) async {
  if (from != null && to != null && sameAddress(from, to)) return;
  if (to == null || tellAs == null) return dropSourceNote(db, id.id);
  await db
      .into(db.extensionData)
      .insert(
        extensionDataRow(
          movedKeyOf(id.id),
          tellAs,
          updatedAtMs: atMs,
          owner: keptOwnerOf(id.id),
        ),
        mode: InsertMode.insertOrReplace,
      );
}

/// Forgets what is to be told of the source of [packageName]; with [tellAs], only
/// while it is that one still.
Future<void> dropSourceNote(
  AppDatabase db,
  String packageName, {
  String? tellAs,
}) async {
  final note = db.delete(db.extensionData)
    ..where((t) => t.key.equals(movedKeyOf(packageName)));
  if (tellAs != null) note.where((t) => t.value.equals(tellAs));
  await note.go();
}

/// What is to be told of the sources of SkyStream plugins ([noteSource]): the
/// token of each, by package name.
Future<Map<String, String>> readSourceNotes(AppDatabase db) async {
  final rows =
      await (db.select(db.extensionData)..where(
            (t) =>
                t.key.isBiggerOrEqualValue(_movedPrefix) &
                t.key.isSmallerThanValue('/moved0'),
          ))
          .get();
  return {
    for (final row in rows)
      if (row.key.substring(_movedPrefix.length) case final name
          when row.owner == keptOwnerOf(name))
        name: row.value,
  };
}

/// The stamp of [packageName], or null when nobody wrote one: nothing was
/// installed since the settings were made, as when v2 left them.
Future<SettingsStamp?> readStamp(AppDatabase db, String packageName) async {
  final row =
      await (db.select(db.extensionData)..where(
            (t) =>
                t.key.equals(stampKeyOf(packageName)) &
                t.owner.equals(keptOwnerOf(packageName)),
          ))
          .getSingleOrNull();
  return row == null ? null : (address: row.value, atMs: row.updatedAtMs);
}

/// The row that stamps the settings of [packageName] with [stamp].
ExtensionDataCompanion stampRow(String packageName, SettingsStamp stamp) =>
    extensionDataRow(
      stampKeyOf(packageName),
      stamp.address,
      updatedAtMs: stamp.atMs,
      owner: keptOwnerOf(packageName),
    );

/// Writes the v2 import's [stamps]. One that is there already stays: an install
/// has settled it since, or an earlier run of the import wrote the same. Only
/// the mark [kImportedStamp] is written anew, which is as old as the
/// repositories that the same run brings.
Future<void> insertStamps(
  AppDatabase db,
  List<ExtensionDataCompanion> stamps,
) => db.batch(
  (batch) => batch.insertAll(
    db.extensionData,
    stamps,
    onConflict: DoUpdate<$ExtensionDataTable, ExtensionDataRow>.withExcluded(
      (old, excluded) => ExtensionDataCompanion.custom(
        value: excluded.value,
        updatedAtMs: excluded.updatedAtMs,
      ),
      where: (old, excluded) => old.value.equals(kImportedStamp),
    ),
  ),
);

/// The SkyStream plugins whose address is settled, each with the website address
/// the person gave it, or null. An import that runs again leaves what these have
/// alone, for v2's may be another address's than their code is from now.
Future<Map<String, String?>> settledPlugins(AppDatabase db) async {
  final plugins = db.extensionPlugins;
  final websites = {
    for (final row
        in await (db.selectOnly(plugins)
              ..addColumns([plugins.packageName, plugins.customBaseUrl])
              ..where(
                plugins.system.equals(ExtensionSystem.skystream.name) &
                    plugins.customBaseUrl.isNotNull(),
              ))
            .get())
      row.read(plugins.packageName)!: row.read(plugins.customBaseUrl),
  };
  final rows =
      await (db.select(db.extensionData)..where(
            (t) =>
                t.key.isBiggerOrEqualValue(_fromPrefix) &
                t.key.isSmallerThanValue('/from0') &
                t.value.equals(kImportedStamp).not(),
          ))
          .get();
  return {
    for (final row in rows)
      if (row.key.substring(_fromPrefix.length) case final name
          when row.owner == keptOwnerOf(name))
        name: websites[name],
  };
}

/// The SkyStream plugins whose settings are still those that the import from v2
/// brought: their stamp is of one of [timesMs], when it wrote its own, or says
/// that v2 recorded no address. Whatever hands them to other code writes another
/// time. None whose last swap never ended is among them: the files may be the new
/// code's by now.
Future<Set<String>> stampsOfTheImport(AppDatabase db, Set<int> timesMs) async {
  final rows =
      await (db.select(db.extensionData)..where(
            (t) =>
                t.key.isBiggerOrEqualValue(_fromPrefix) &
                t.key.isSmallerThanValue('/from0') &
                (t.value.equals(kImportedStamp) | t.updatedAtMs.isIn(timesMs)),
          ))
          .get();
  return {
    for (final row in rows)
      if (row.key.substring(_fromPrefix.length) case final name
          when row.owner == keptOwnerOf(name) &&
              !isUnsettled((address: row.value, atMs: row.updatedAtMs)))
        name,
  };
}

/// Gives each of [websites], the addresses that a person had given SkyStream
/// plugins in v2, to its plugin, where that is installed and has none.
Future<void> fillWebsites(AppDatabase db, Map<String, String> websites) async {
  final t = db.extensionPlugins;
  for (final MapEntry(key: name, value: website) in websites.entries) {
    await (db.update(t)..where(
          (it) =>
              it.system.equals(ExtensionSystem.skystream.name) &
              it.packageName.equals(name) &
              it.installedVersion.isNotNull() &
              it.customBaseUrl.isNull(),
        ))
        .write(ExtensionPluginsCompanion(customBaseUrl: Value(website)));
  }
}

/// The rows of a SkyStream plugin's own, in SQL: `?1` is its package name, `?2`
/// its storage's owner, and `?3` 1 where `<package>::` is another one's storage
/// ([ExtensionDataStore.isAnothersStorage]). It goes by the shape of a key and
/// not by its owner alone: `com_foo_bar` owns the preferences of the plugin of
/// that name, and the storage of `com.foo.bar`.
final String _isOwn = '(${_preferenceOf('?1', '?3')} OR ${_storageOf('?2')})';
String _preferenceOf(String name, String isAnothers) =>
    '(owner = $name AND ($isAnothers = 0 '
    "OR substr(key, 1, length($name) + 2) <> $name || '::'))";
String _storageOf(String owner) =>
    "(owner = $owner AND substr(key, 1, length($owner) + 2) = $owner || '::')";

/// The variables of [_isOwn] for [packageName].
List<Variable> _ownOf(String packageName) => [
  Variable.withString(packageName),
  Variable.withString(ExtensionDataStore.skyStreamOwners(packageName).last),
  Variable.withInt(ExtensionDataStore.isAnothersStorage(packageName) ? 1 : 0),
];

/// Whether anything of the person's is stored of [packageName], in use or set
/// aside: more than the app wrote there itself.
Future<bool> hasSettings(AppDatabase db, String packageName) async =>
    (await namesWithSettings(db, [packageName])).isNotEmpty;

/// How many names one statement of [namesWithSettings] asks for: three variables
/// each, of the 999 that every SQLite takes.
const int _namesAtOnce = 300;

/// Those of [packageNames] of which anything of the person's is stored, as
/// [hasSettings] says of one: a statement for each [_namesAtOnce] of them. It
/// reads no value.
///
/// What belongs to one of the addresses [butFor], as `addressKeyOf` spells them,
/// doesn't count: what is set aside for it, and what is in use where the stamp
/// names it.
Future<Set<String>> namesWithSettings(
  AppDatabase db,
  Iterable<String> packageNames, {
  Set<String> butFor = const {},
}) async {
  final [list, saved] = ExtensionDataStore.appsOwnKeys;
  final found = <String>{};
  for (final names in packageNames.toSet().slices(_namesAtOnce)) {
    final one = [
      for (var i = 0; i < names.length; i++)
        '(?${3 * i + 5}, ?${3 * i + 6}, ?${3 * i + 7})',
    ].join(', ');
    final rows = await db
        .customSelect(
          'WITH one (name, storage, is_anothers) AS (VALUES $one) '
          'SELECT name FROM one WHERE '
          // Each by the index on the owner.
          'EXISTS (SELECT 1 FROM "extension_data" '
          "WHERE owner = '/' || name AND "
          "key NOT IN ('$_fromPrefix' || name, '$_movedPrefix' || name) AND "
          "${_addressIn("'$_keptPrefix' || name || '/'")} "
          'NOT IN (SELECT value FROM json_each(?4))) OR '
          'NOT EXISTS (SELECT 1 FROM "extension_data" '
          "WHERE key = '$_fromPrefix' || name AND owner = '/' || name AND "
          'value IN (SELECT value FROM json_each(?3))) AND ('
          'EXISTS (SELECT 1 FROM "extension_data" '
          'WHERE ${_preferenceOf('name', 'is_anothers')} AND '
          "key NOT IN (name || ':' || ?1, name || ':' || ?2)) OR "
          'EXISTS (SELECT 1 FROM "extension_data" '
          'WHERE ${_storageOf('storage')}) OR '
          'EXISTS (SELECT 1 FROM "extension_plugins" '
          "WHERE system = '${ExtensionSystem.skystream.name}' AND "
          'package_name = one.name AND custom_base_url IS NOT NULL))',
          variables: [
            Variable.withString(list),
            Variable.withString(saved),
            Variable.withString(jsonEncode([...butFor])),
            Variable.withString(
              jsonEncode([for (final at in butFor) Uri.encodeComponent(at)]),
            ),
            for (final name in names) ..._ownOf(name),
          ],
          readsFrom: {db.extensionData, db.extensionPlugins},
        )
        .get();
    found.addAll(rows.map((row) => row.read<String>('name')));
  }
  return found;
}

/// The packages of which something belongs to [address], as `addressKeyOf` spells
/// it: what is set aside for it, or a stamp that names it. Whether that is
/// anything of the person's, [namesWithSettings] says.
Future<Set<String>> namesOfAddress(AppDatabase db, String address) async {
  const start = "'$_keptPrefix' || substr(owner, 2) || '/'";
  final rows = await db
      .customSelect(
        'SELECT DISTINCT substr(owner, 2) AS name FROM "extension_data" '
        // From the first stamp to the last that is set aside, by the keys' index.
        "WHERE key >= '$_fromPrefix' AND key < '/kept0' AND "
        "substr(owner, 1, 1) = '/' AND ("
        "key = '$_fromPrefix' || substr(owner, 2) AND value = ?1 OR "
        'substr(key, 1, length($start)) = $start AND '
        '${_addressIn(start)} = ?2)',
        variables: [
          Variable.withString(address),
          Variable.withString(Uri.encodeComponent(address)),
        ],
        readsFrom: {db.extensionData},
      )
      .get();
  return {for (final row in rows) row.read<String>('name')};
}

/// The address, percent-encoded, that a key is kept for which begins with
/// [start], an expression too: up to the next `/`, in SQL.
String _addressIn(String start) =>
    'substr(key, length($start) + 1, '
    "instr(substr(key, length($start) + 1), '/') - 1)";

/// The addresses that something is kept of [packageName] for, in their order;
/// where nobody knows it, one that says so ([isNobodysAddress]). They are read
/// from the keys, in which an address has no `/`. It can hold a key: it goes
/// into no log.
Future<List<String>> keptAddresses(AppDatabase db, String packageName) async {
  final start = '$_keptPrefix$packageName/';
  final rows = await db
      .customSelect(
        'SELECT DISTINCT ${_addressIn('?2')} AS address '
        'FROM "extension_data" '
        'WHERE owner = ?1 AND substr(key, 1, length(?2)) = ?2 '
        'ORDER BY address',
        variables: [
          Variable.withString(keptOwnerOf(packageName)),
          Variable.withString(start),
        ],
        readsFrom: {db.extensionData},
      )
      .get();
  return [
    for (final row in rows) Uri.decodeComponent(row.read<String>('address')),
  ];
}

/// From which address the code of [id] is, as `addressKeyOf` spells it: its
/// stamp's, for the two change together, and its row's where nobody wrote one.
/// Null where nobody knows it.
Future<String?> codeAddressOf(AppDatabase db, ExtensionId id) async {
  final stamp = await readStamp(db, id.id);
  final known = stamp == null
      ? (await readPlugin(db, id))?.repositoryUrl ?? ''
      : _knownAddressOf(stamp);
  return known.isEmpty ? null : addressKeyOf(known);
}

/// The address that the settings of [id] would be set aside for now, and come back
/// with: the one its code is from, and for a copy v2 recorded none for, its row's,
/// where that one is known to be its own ([_homeOf]). Null where nobody knows it.
Future<String?> homeAddressOf(AppDatabase db, ExtensionId id) async {
  final stamp = await readStamp(db, id.id);
  final home = await _homeOf(db, id, stamp, await readPlugin(db, id));
  return home.isEmpty ? null : home;
}

/// Gives the code that [id] has now what is kept for [address], one of
/// [keptAddresses]; what it had goes. The stamp stays: they are its address's
/// from now.
Future<void> takeKept(AppDatabase db, ExtensionId id, String address) async {
  await db.customUpdate(
    'DELETE FROM "extension_data" WHERE $_isOwn',
    variables: _ownOf(id.id),
    updates: {db.extensionData},
    updateKind: UpdateKind.delete,
  );
  await updatePlugin(
    db,
    id,
    const ExtensionPluginsCompanion(customBaseUrl: Value(null)),
  );
  await _bringBack(db, id, address);
  countHands(db, id.id);
}

/// Removes all that is stored of [packageName]: what it has, its website address
/// among it, what is set aside of it for whatever address, and whose it is.
///
/// What belongs to one of the addresses [butFor] stays, as [namesWithSettings]
/// counts it: with what is in use, whose it is.
Future<void> deleteSettings(
  AppDatabase db,
  String packageName, {
  Set<String> butFor = const {},
}) async {
  final owner = keptOwnerOf(packageName);
  final own = !butFor.contains((await readStamp(db, packageName))?.address);
  await db.customUpdate(
    'DELETE FROM "extension_data" WHERE owner = ?1 AND CASE '
    'WHEN substr(key, 1, length(?2)) = ?2 THEN ${_addressIn('?2')} '
    'NOT IN (SELECT value FROM json_each(?3)) ELSE ?4 END',
    variables: [
      Variable.withString(owner),
      Variable.withString('$_keptPrefix$packageName/'),
      Variable.withString(
        jsonEncode([for (final at in butFor) Uri.encodeComponent(at)]),
      ),
      Variable.withBool(own),
    ],
    updates: {db.extensionData},
    updateKind: UpdateKind.delete,
  );
  if (!own) return;
  await db.customUpdate(
    'DELETE FROM "extension_data" WHERE $_isOwn',
    variables: _ownOf(packageName),
    updates: {db.extensionData},
    updateKind: UpdateKind.delete,
  );
  // Only where there is one: whoever follows the rows hears of each write.
  await (db.update(db.extensionPlugins)..where(
        (t) =>
            t.system.equals(ExtensionSystem.skystream.name) &
            t.packageName.equals(packageName) &
            t.customBaseUrl.isNotNull(),
      ))
      .write(const ExtensionPluginsCompanion(customBaseUrl: Value(null)));
}

/// Puts what [to] gives for it in the place of each address that settings are
/// kept for, or that a stamp names, as `addressKeyOf` spells it: for whoever
/// removes a repository, which nobody is to read off them any more, and for
/// whoever adds it again. Null from [to] leaves one as it is.
///
/// What is set aside stays where it is when there is something for the new
/// address already: that is another copy's, and the two are never mixed.
Future<void> readdressSettings(
  AppDatabase db,
  String? Function(String address) to,
) async {
  final stamps =
      await (db.select(db.extensionData)..where(
            (t) =>
                t.key.isBiggerOrEqualValue(_fromPrefix) &
                t.key.isSmallerThanValue('/from0'),
          ))
          .get();
  for (final row in stamps) {
    final packageName = row.key.substring(_fromPrefix.length);
    if (row.owner != keptOwnerOf(packageName)) continue;
    final stamp = (address: row.value, atMs: row.updatedAtMs);
    final next = switch (_swapOf(stamp)) {
      null => to(stamp.address),
      final open => _swapStamp((
        shelf: to(open.shelf) ?? open.shelf,
        to: to(open.to) ?? open.to,
        was: to(open.was) ?? open.was,
      )),
    };
    if (next == null || next == stamp.address) continue;
    await _writeStamp(db, packageName, (address: next, atMs: stamp.atMs));
  }

  const start = "'$_keptPrefix' || substr(owner, 2) || '/'";
  final shelves = await db
      .customSelect(
        'SELECT DISTINCT owner, ${_addressIn(start)} AS address '
        'FROM "extension_data" '
        "WHERE key >= '$_keptPrefix' AND key < '/kept0' "
        "AND substr(owner, 1, 1) = '/' "
        'AND substr(key, 1, length($start)) = $start',
        readsFrom: {db.extensionData},
      )
      .get();
  final taken = {
    for (final row in shelves)
      (row.read<String>('owner'), row.read<String>('address')),
  };
  for (final (owner, encoded) in [...taken]) {
    final next = to(Uri.decodeComponent(encoded));
    if (next == null || !taken.add((owner, Uri.encodeComponent(next)))) {
      continue;
    }
    final packageName = owner.substring(1);
    await db.customUpdate(
      'UPDATE "extension_data" SET key = ?2 || ${_keyAfter('?1')} '
      'WHERE owner = ?3 AND substr(key, 1, length(?1)) = ?1',
      variables: [
        Variable.withString('$_keptPrefix$packageName/$encoded/'),
        Variable.withString(_under(packageName, next)),
        Variable.withString(owner),
      ],
      updates: {db.extensionData},
      updateKind: UpdateKind.update,
    );
  }
}

/// Moves the storage v2 kept for [packageName] under a namespace that is
/// another name's now to its own ([ExtensionDataStore.skyStreamOwners]). For
/// the import alone, and for the one installed plugin that wrote there.
Future<void> adoptStorage(AppDatabase db, String packageName) =>
    db.customUpdate(
      'UPDATE OR REPLACE "extension_data" SET '
      'key = ?2 || ${_keyAfter('?1')}, owner = ?2 '
      "WHERE owner = ?1 AND substr(key, 1, length(?1) + 2) = ?1 || '::'",
      variables: [
        Variable.withString(ExtensionDataStore.v2StorageNamespace(packageName)),
        Variable.withString(
          ExtensionDataStore.skyStreamOwners(packageName).last,
        ),
      ],
      updates: {db.extensionData},
      updateKind: UpdateKind.update,
    );

/// A key without its [start], in SQL. It is cut as bytes: a plugin may put
/// anything in a key, a NUL too, at which SQLite's text functions stop.
String _keyAfter(String start) =>
    'CAST(substr(CAST(key AS BLOB), length(CAST($start AS BLOB)) + 1) AS TEXT)';

/// Whether an install of [id] from the repository at [repositoryUrl] would give
/// its settings to another address's code than they belong to.
Future<bool> settingsChangeHands(
  AppDatabase db,
  ExtensionId id,
  String repositoryUrl,
) async {
  final stamp = await readStamp(db, id.id);
  if (stamp?.address == addressKeyOf(repositoryUrl)) return false;
  return !await _stay(db, id, stamp, repositoryUrl, await readPlugin(db, id));
}

/// Whether the settings of [id], whose [stamp] isn't [repositoryUrl]'s, stay
/// all the same where the code from there is installed over [row]:
/// - **v2 recorded no address** for the copy: they stay for the first
///   repository that the import brought, so that nobody is signed out by the
///   first update after v3. One that was added since then is a stranger, and so
///   is another one than the row names: that is no update but a swap, whose
///   question says that they stay behind. Nor is an install after a removal an
///   update;
/// - **the copy has no stamp**, which only a build from before the stamp leaves
///   an installed one without: then its row says where it is from.
Future<bool> _stay(
  AppDatabase db,
  ExtensionId id,
  SettingsStamp? stamp,
  String repositoryUrl,
  ExtensionPluginRecord? row,
) async {
  if (stamp == null) {
    final from = (row?.installed ?? false) ? row?.repositoryUrl : null;
    return from != null && addressKeyOf(from) == addressKeyOf(repositoryUrl);
  }
  if (stamp.address != kImportedStamp) return false;
  // One that was removed since has no update coming: this is another copy.
  if (!(row?.installed ?? false)) return false;
  if (row?.repositoryUrl case final from?
      when addressKeyOf(from) != addressKeyOf(repositoryUrl)) {
    return false;
  }
  final t = db.extensionRepositories;
  final repository =
      await (db.selectOnly(t)
            ..addColumns([t.addedAtMs])
            ..where(
              t.system.equals(id.system.name) & t.url.equals(repositoryUrl),
            ))
          .getSingleOrNull();
  final addedAt = repository?.read(t.addedAtMs);
  return addedAt != null && addedAt <= stamp.atMs;
}

/// Gives the settings of [id] to the code an install writes from
/// [repositoryUrl], in the install's own transaction, [before] being the row as
/// it was: those of another address are set aside, what was set aside for this
/// one comes back, and the stamp says so. Nothing is written when they are this
/// address's already.
///
/// Settings that stay with a copy v2 recorded no address for are still the ones
/// the import brought, so their stamp keeps the import's time: what a later try
/// of the import still finds in v2 is theirs too ([stampsOfTheImport]).
Future<void> handSettings(
  AppDatabase db,
  ExtensionId id, {
  required String repositoryUrl,
  required ExtensionPluginRecord? before,
  required int atMs,
}) async {
  final address = addressKeyOf(repositoryUrl);
  final stamp = await readStamp(db, id.id);
  if (stamp?.address == address) return;
  final stay = await _stay(db, id, stamp, repositoryUrl, before);
  if (!stay) {
    final home = await _homeOf(db, id, stamp, before);
    await _setAside(db, id, await _shelfFor(db, id.id, home), atMs: atMs);
    await _bringBack(db, id, address);
    // The new files stand by now, and nobody sees the new row before the commit:
    // whoever follows it, as the join does, has this count for good.
    countHands(db, id.id);
  }
  await _writeStamp(db, id.id, (
    address: address,
    atMs: stay && stamp?.address == kImportedStamp ? stamp!.atMs : atMs,
  ));
}

/// Takes the settings of [id] away from the code that has them, whose [stamp]
/// is given: they are set aside for it, and nobody has any until the install
/// from the address [to] says whose turn it is ([handSettings]), or the files do
/// ([settleSettings]). It answers where they are, for [returnSettings].
Future<String> takeSettings(
  AppDatabase db,
  ExtensionId id,
  SettingsStamp? stamp, {
  required String to,
  required int atMs,
}) async {
  final home = await _homeOf(db, id, stamp, await readPlugin(db, id));
  final shelf = await _shelfFor(db, id.id, home);
  await _setAside(db, id, shelf, atMs: atMs);
  // Where the last swap is open still, the code may be the one from before it.
  final open = _swapOf(stamp);
  await _writeStamp(db, id.id, (
    address: _swapStamp((
      shelf: open?.shelf ?? shelf,
      to: addressKeyOf(to),
      was: open != null ? open.was : stamp?.address ?? '',
    )),
    // An import's mark goes by its time: it may have to be written again.
    atMs: stamp?.atMs ?? atMs,
  ));
  return shelf;
}

/// Undoes [takeSettings] of the same [stamp], which put them on [shelf].
Future<void> returnSettings(
  AppDatabase db,
  ExtensionId id,
  SettingsStamp? stamp, {
  required String shelf,
}) async {
  await _bringBack(db, id, shelf);
  if (stamp != null) return _writeStamp(db, id.id, stamp);
  await (db.delete(
    db.extensionData,
  )..where((t) => t.key.equals(stampKeyOf(id.id)))).go();
}

/// The SkyStream plugins whose last swap never ended: nobody has said yet whose
/// their code is ([settleSettings]).
Future<Set<String>> unsettledPlugins(AppDatabase db) async {
  final rows =
      await (db.select(db.extensionData)..where(
            (t) =>
                t.key.isBiggerOrEqualValue(_fromPrefix) &
                t.key.isSmallerThanValue('/from0') &
                t.value.isBiggerOrEqualValue(_swapPrefix) &
                t.value.isSmallerThanValue(' was!'),
          ))
          .get();
  return {
    for (final row in rows)
      if (row.key.substring(_fromPrefix.length) case final name
          when row.owner == keptOwnerOf(name))
        name,
  };
}

/// What the files of a plugin say of their code: whether they are those its row
/// is of, by what both keep of its install, and the address the app wrote into
/// them as it unpacked them; null for none.
typedef CodeFiles = ({bool isOfRow, String? address});

/// Whether [stamp] is of a swap that never ended.
bool isUnsettled(SettingsStamp? stamp) => _swapOf(stamp) != null;

/// Whose code [files] are, of the two of the swap that [stamp] tells of: true
/// for the code from before it, and false for the new one.
///
/// Null for neither, and nothing else is believed: the files that a version
/// before v3 left can hold any address, which the plugin itself put there. The
/// row, which a second import writes from the folder, decides only where the
/// files name no address.
bool? isFromBefore(SettingsStamp stamp, CodeFiles files) {
  final (shelf: _, :to, :was) = _swapOf(stamp)!;
  final address = files.address?.trim() ?? '';
  // The files still hold the address of a repository that was removed since; the
  // stamp has only what stands for it.
  final from = address.isEmpty ? null : removedKeyOf(address);
  if (from == removedKeyOf(to)) return false;
  return (from == null ? files.isOfRow : from == removedKeyOf(was))
      ? true
      : null;
}

/// Ends the swap of [id] that never ended, whose [stamp] is given, by whose code
/// there is ([isFromBefore]): the code from before it gets its settings back, and
/// the new code what is kept for its address. What was typed since then stays in
/// use where nothing comes back, and else is set aside where nobody knows whose
/// it is, so that a person can have it again.
///
/// The new code's stamp is of [atMs]: the time of the one before may be the
/// import's, whose settings are not this code's ([stampsOfTheImport]).
Future<void> settleSettings(
  AppDatabase db,
  ExtensionId id,
  SettingsStamp stamp, {
  required bool isFromBefore,
  required int atMs,
}) async {
  final (:shelf, :to, :was) = _swapOf(stamp)!;
  final back = isFromBefore ? shelf : to;
  if ((await keptAddresses(db, id.id)).contains(back)) {
    final since = await _shelfFor(db, id.id, _nobody);
    await _setAside(db, id, since, atMs: stamp.atMs);
  }
  if (isFromBefore) {
    final before = was.isEmpty ? null : (address: was, atMs: stamp.atMs);
    await returnSettings(db, id, before, shelf: shelf);
  } else {
    await _bringBack(db, id, to);
    await _writeStamp(db, id.id, (address: to, atMs: atMs));
  }
  countHands(db, id.id);
}

/// For which address the settings of [id] are set aside, whose [stamp] and
/// [row] are given: the one that its code is from. Where v2 recorded none, it is
/// the one the row names, if that one's next update would have got them
/// ([_stay]); so going back to it brings them back.
Future<String> _homeOf(
  AppDatabase db,
  ExtensionId id,
  SettingsStamp? stamp,
  ExtensionPluginRecord? row,
) async {
  final known = _knownAddressOf(stamp);
  if (known.isNotEmpty || isUnsettled(stamp)) return known;
  final from = (row?.installed ?? false) ? row?.repositoryUrl : null;
  if (from == null || !await _stay(db, id, stamp, from, row)) return _nobody;
  return addressKeyOf(from);
}

/// Where to put what is set aside of [packageName] for [home]: under its
/// address, or, where nobody knows it, under the first of [_nobody]'s that
/// holds nothing.
Future<String> _shelfFor(
  AppDatabase db,
  String packageName,
  String home,
) async {
  if (home.isNotEmpty) return home;
  final taken = (await keptAddresses(db, packageName)).toSet();
  if (!taken.contains(_nobody)) return _nobody;
  var n = 2;
  while (taken.contains('$_nobodysNext$n')) {
    n++;
  }
  return '$_nobodysNext$n';
}

/// Moves what [id] has to what is kept for [address] ([_shelfFor]): its settings
/// and storage in one statement, whose rows the database never hands out, and
/// its website address. The app's own two keys among them go: another source has
/// another list of providers.
Future<void> _setAside(
  AppDatabase db,
  ExtensionId id,
  String address, {
  required int atMs,
}) async {
  final data = db.extensionData;
  final package = id.id;
  await (db.delete(data)..where(
        (t) => t.key.isIn([
          for (final key in ExtensionDataStore.appsOwnKeys) '$package:$key',
        ]),
      ))
      .go();
  final under = _under(package, address);
  await db.customUpdate(
    'UPDATE OR REPLACE "extension_data" SET key = ?4 || key, owner = ?5 '
    'WHERE $_isOwn',
    variables: [
      ..._ownOf(package),
      Variable.withString(under),
      Variable.withString(keptOwnerOf(package)),
    ],
    updates: {data},
    updateKind: UpdateKind.update,
  );
  final own = (await readPlugin(db, id))?.customBaseUrl;
  if (own == null) return;
  await db
      .into(data)
      .insert(
        extensionDataRow(
          under,
          own,
          updatedAtMs: atMs,
          owner: keptOwnerOf(package),
        ),
        mode: InsertMode.insertOrReplace,
      );
  await updatePlugin(
    db,
    id,
    const ExtensionPluginsCompanion(customBaseUrl: Value(null)),
  );
}

/// Gives back what is kept of [id] for [address], each row under its own key
/// again.
Future<void> _bringBack(AppDatabase db, ExtensionId id, String address) async {
  final data = db.extensionData;
  final package = id.id;
  final under = _under(package, address);
  final kept = keptOwnerOf(package);
  final own = await (db.delete(
    data,
  )..where((t) => t.key.equals(under) & t.owner.equals(kept))).goAndReturn();
  if (own.singleOrNull case final row?) {
    await updatePlugin(
      db,
      id,
      ExtensionPluginsCompanion(customBaseUrl: Value(row.value)),
    );
  }
  for (final owner in ExtensionDataStore.skyStreamOwners(package).toSet()) {
    await db.customUpdate(
      'UPDATE OR REPLACE "extension_data" SET key = ${_keyAfter('?1')}, '
      'owner = ?2 '
      "WHERE owner = ?3 AND substr(key, 1, length(?1 || ?2 || ':')) = "
      "?1 || ?2 || ':'",
      variables: [
        Variable.withString(under),
        Variable.withString(owner),
        Variable.withString(kept),
      ],
      updates: {data},
      updateKind: UpdateKind.update,
    );
  }
}

Future<void> _writeStamp(
  AppDatabase db,
  String packageName,
  SettingsStamp stamp,
) => db
    .into(db.extensionData)
    .insert(stampRow(packageName, stamp), mode: InsertMode.insertOrReplace);

/// The address [stamp] names, or [_nobody] where it names none.
String _knownAddressOf(SettingsStamp? stamp) => switch (stamp?.address) {
  null || kImportedStamp => _nobody,
  final address when address.startsWith(_swapPrefix) => _nobody,
  final address => address,
};

/// What the keys start with that are kept of [packageName] for [address].
String _under(String packageName, String address) =>
    '$_keptPrefix$packageName/${Uri.encodeComponent(address)}/';
