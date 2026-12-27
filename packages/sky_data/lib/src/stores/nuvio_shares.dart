import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../db/app_database.dart';
import '../extensions/extension_ids.dart';
import '../extensions/removed_address.dart';
import 'download_record_store.dart' show RunInWorker;
import 'extension_data_store.dart' show extensionDataRow;
import 'extension_records.dart';
import 'store_support.dart' show wiping;

// Whose the settings of a Nuvio scraper are (plan 6G, 6G-R18): its repository's.
// v2 kept them under the scraper's bare id, for every repository that lists it,
// passwords and all, so any repository that names a known id would get them.
//
// - **The old rows**, `nuvio/<scraperId>`, stay where v2 left them, for the
//   repositories that were there when the app first noted it, and no others.
//   None is ever made anew: where there is none, or it is gone, each of those
//   has a row of its own like everybody else.
// - **The note** says which those are: rows of the owner `/shared/`. The one of
//   that key says that it was written, and whether a repository has left it since
//   the old rows were last gone through ([_hasLeft]). `/shared/<slug>` names a
//   repository. Its value is empty while its set is open, that is until its list
//   has been read once: it uses the old rows then for all that it lists. After
//   that it holds the ids it listed, a JSON text a line, and what it lists later
//   isn't its to use.
// - **A scraper's own row**, `/nuvio/<slug>/<scraperId>`, is everybody else's. It
//   goes when its repository is removed, by its owner, `/nuvio/<slug>`.
// - **The three can't be taken for one another**, nor for anything else in
//   `ExtensionData`: an old row's key doesn't start with a `/`, no package name
//   and no storage namespace has one, and v2's flat keys, which can be any
//   text, have an owner only where a `:` ends it, so none has one of these and
//   goes on as a row of it does ([_isOfTheNote]).
//
// The note is written once, before the first write that adds a repository, and
// never anew: whoever deletes it, and leaves the rows, gives them to all who were
// added since. Only an import that was put off adds v2's own repositories to it
// ([shareNuvioRowsLate]). They are in one table so that they go together.
//
// The file is private to the package, but for [NuvioSettingsRow]. Each statement
// runs where it is called: in a turn of the stores' shared write queue
// (`extensionWriteQueue`), and what writes in a transaction of the caller's.

const String _note = '/shared/';
const String _ownPrefix = '/nuvio/';
const String _oldPrefix = 'nuvio/';

/// That a row of the owner `/shared/` is one of the note. A flat key of v2's,
/// `/shared/:…`, has that owner too.
const String _isOfTheNote = "substr(\"key\", 9, 1) <> ':'";

/// What the note's own row holds from the removal of a noted repository on, until
/// the old rows have been gone through for those that it was the last to use
/// ([dropUnsharedNuvioRows]); empty otherwise. No row of the repository's says so:
/// it may have been added again meanwhile.
const String _hasLeft = 'one has left';

/// The length of a repository's ids, in UTF-16 code units, from which on they
/// are written down by a worker isolate, never by the calling one.
const int _workerSetLength = 16 * 1024;

/// Where the settings of the Nuvio scraper [scraperId] lie: in the row that the
/// noted repositories share, as v2 left it, or in the one of its own that it has
/// in the repository [slug].
@immutable
final class NuvioSettingsRow {
  const NuvioSettingsRow.shared(this.scraperId) : slug = null;
  const NuvioSettingsRow.own(String this.slug, this.scraperId);

  /// The row under [key], one that holds a scraper's settings.
  factory NuvioSettingsRow._at(String key) {
    if (key.startsWith(_oldPrefix)) {
      return NuvioSettingsRow.shared(key.substring(_oldPrefix.length));
    }
    final slash = key.indexOf('/', _ownPrefix.length);
    return NuvioSettingsRow.own(
      key.substring(_ownPrefix.length, slash),
      key.substring(slash + 1),
    );
  }

  /// The slug of its repository (`ExtensionIds.nuvioSlug`); null for a shared one.
  final String? slug;
  final String scraperId;

  bool get isShared => slug == null;

  /// Its key in `ExtensionData`. A slug has no `/`, so no two rows have the same
  /// one, whatever an id holds.
  String get key =>
      isShared ? '$_oldPrefix$scraperId' : '$_ownPrefix$slug/$scraperId';

  String get owner => isShared ? key : '$_ownPrefix$slug';

  @override
  bool operator ==(Object other) =>
      other is NuvioSettingsRow &&
      other.slug == slug &&
      other.scraperId == scraperId;

  @override
  int get hashCode => Object.hash(slug, scraperId);

  @override
  String toString() => 'NuvioSettingsRow($key)';
}

/// Where a scraper's settings lie, and what is there, null for nothing.
typedef NuvioSettings = ({NuvioSettingsRow row, String? value});

/// Whether [key] is one of the app's own rows about whose a Nuvio scraper's
/// settings are, or a row of a scraper's own.
bool isNuvioOwnKey(String key) =>
    key.startsWith(_note) || key.startsWith(_ownPrefix);

/// Whether [key] is that of an old row.
bool isNuvioOldKey(String key) => key.startsWith(_oldPrefix);

/// The settings of [scraper], in the row it uses: the old one, when there is one
/// that says anything, and the note names its repository, whose set is open or
/// has the id; else its own. **This alone decides it**, for a run, a form, a save
/// and whatever else there is, in the one statement that reads the row too.
///
/// Null while nothing is noted yet: nobody can say then ([noteNuvioShares]).
Future<NuvioSettings?> readNuvioSettings(
  AppDatabase db,
  ExtensionId scraper,
) async {
  final parts = ExtensionIds.nuvioParts(scraper);
  // As it is read back, which its passwords are bound to too.
  final scraperId = _asStored(parts.scraperId);
  final shared = NuvioSettingsRow.shared(scraperId);
  final own = NuvioSettingsRow.own(parts.slug, scraperId);
  final found = await db
      .customSelect(
        // The old row first: most scrapers have none, and no set is searched
        // for those. The note's own row is no repository's, whatever it holds.
        'WITH note(noted, shares) AS (SELECT '
        'EXISTS (SELECT 1 FROM "extension_data" '
        'WHERE key = ?1 AND owner = ?1), '
        'EXISTS (SELECT 1 FROM "extension_data" '
        "WHERE key = ?4 AND value NOT IN ('', '{}')) "
        'AND EXISTS (SELECT 1 FROM "extension_data" '
        'WHERE key = ?2 AND key <> ?1 AND owner = ?1 '
        "AND (value = '' OR instr(value, ?3) > 0))) "
        'SELECT noted, shares, CASE WHEN shares '
        'THEN (SELECT value FROM "extension_data" WHERE key = ?4) '
        'ELSE (SELECT value FROM "extension_data" '
        'WHERE key = ?5 AND owner = ?6) END AS value FROM note',
        variables: [
          Variable.withString(_note),
          Variable.withString('$_note${parts.slug}'),
          Variable.withString(_lineOf(scraperId)),
          Variable.withString(shared.key),
          Variable.withString(own.key),
          Variable.withString(own.owner),
        ],
        readsFrom: {db.extensionData},
      )
      .getSingle();
  if (found.data['noted'] != 1) return null;
  return (
    row: found.data['shares'] == 1 ? shared : own,
    value: found.data['value'] as String?,
  );
}

/// Notes the repositories that are active now as those that share the old rows,
/// each with its set open, unless that was noted before.
///
/// It takes no list, so nothing that can't be read keeps it from being written.
Future<void> noteNuvioShares(AppDatabase db) async {
  if (await _noteOf(db) != null) return;
  final repositories = await _repositories(db);
  final isAnyRemoved = repositories.any(
    (row) => row.state != ExtensionRepository.activeState,
  );
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final MapEntry(:key, :value) in {
    _note: isAnyRemoved ? _hasLeft : '',
    for (final row in repositories)
      if (row.kind == ExtensionRepository.repositoryKind &&
          row.state == ExtensionRepository.activeState)
        '$_note${row.slug}': '',
  }.entries) {
    await db
        .into(db.extensionData)
        .insert(
          extensionDataRow(key, value, updatedAtMs: now, owner: _note),
          mode: InsertMode.insertOrReplace,
        );
  }
}

/// Lets [urls], the repositories that v2 had, share the old rows also when the
/// note was written before the import brought them: a person can open the app and
/// put the import off. One that has settings of its own by now keeps to those, and
/// one that has been removed again gets none. The note says of either what it says
/// of one that has left: the old rows that only it would use go with the next
/// [dropUnsharedNuvioRows].
///
/// While nothing is noted it does nothing: [noteNuvioShares] finds them then.
Future<void> shareNuvioRowsLate(AppDatabase db, Set<String> urls) async {
  if (await _noteOf(db) == null) return;
  // One that was removed since has no address left to compare, but its slug.
  final slugs = {for (final url in urls) ExtensionIds.nuvioSlug(url)};
  final data = db.extensionData;
  final now = DateTime.now().millisecondsSinceEpoch;
  var isOneLeftOut = false;
  for (final row in await _repositories(db)) {
    if (!slugs.contains(row.slug) ||
        row.kind != ExtensionRepository.repositoryKind) {
      continue;
    }
    final own = await data
        .count(where: (t) => t.owner.equals('$_ownPrefix${row.slug}'))
        .getSingle();
    if (row.state != ExtensionRepository.activeState || own > 0) {
      isOneLeftOut = true;
      continue;
    }
    await db
        .into(data)
        .insert(
          extensionDataRow(
            '$_note${row.slug}',
            '',
            updatedAtMs: now,
            owner: _note,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }
  if (isOneLeftOut) await _writeNote(db, _note, _hasLeft);
}

/// What the note's own row holds; null while nothing is noted yet.
Future<String?> _noteOf(AppDatabase db) {
  final data = db.extensionData;
  final note = db.selectOnly(data)
    ..addColumns([data.value])
    ..where(data.key.equals(_note) & data.owner.equals(_note));
  return note.map((row) => row.read(data.value)).getSingleOrNull();
}

/// Writes [value] into the note's row under [key].
Future<void> _writeNote(AppDatabase db, String key, String value) =>
    (db.update(db.extensionData)
          ..where((t) => t.key.equals(key) & t.owner.equals(_note)))
        .write(ExtensionDataCompanion(value: Value(value)));

/// Fixes what the repository at [url] uses the old rows for, if it is noted and
/// that is still open: for [ids], those of its list as it stands before anything
/// newer, and for no id that it lists later. Whoever puts another list there has
/// to say them, which an assertion checks; without, it uses none.
///
/// Long ones are written down by [run], on a worker.
Future<void> settleNuvioShare(
  AppDatabase db,
  String url,
  Iterable<String>? ids, {
  required RunInWorker run,
}) async {
  final key = '$_note${nuvioSlugOfStored(url)}';
  if (!(await openNuvioShares(db)).contains(key)) return;
  assert(ids != null, "a noted repository's new list says what it had before");
  final known = [
    for (final id in ids ?? const <String>[])
      if (id.length <= ExtensionIds.longestNuvioScraperId) id,
  ];
  final length = known.fold(0, (sum, id) => sum + id.length);
  final set = length < _workerSetLength
      ? _setOf(known)
      : await _setAway(run, known);
  await _writeNote(db, key, set);
}

/// The keys of the noted repositories whose set is open.
Future<Set<String>> openNuvioShares(AppDatabase db) async {
  final data = db.extensionData;
  final open = db.selectOnly(data)
    ..addColumns([data.key])
    ..where(
      data.owner.equals(_note) &
          data.key.isBiggerThanValue(_note) &
          const CustomExpression<bool>(_isOfTheNote) &
          data.value.equals(''),
    );
  return {...await open.map((row) => row.read(data.key)!).get()};
}

/// The addresses of the noted repositories whose set is open.
Future<List<String>> openNuvioAddresses(AppDatabase db) async {
  final open = await openNuvioShares(db);
  return [
    if (open.isNotEmpty)
      for (final row in await _repositories(db))
        if (open.contains('$_note${row.slug}')) row.url,
  ];
}

/// Takes the repository at [url] out of the note, and deletes what its scrapers
/// have of their own: it was removed, or it is new, which one that is added again
/// is too. A save that has begun before writes nothing any more
/// ([nuvioChangesIn]).
Future<void> forgetNuvioRepository(AppDatabase db, String url) async {
  final slug = nuvioSlugOfStored(url);
  (_changes[db] ??= {}).update(slug, (n) => n + 1, ifAbsent: () => 1);
  final data = db.extensionData;
  final left = await (db.delete(
    data,
  )..where((t) => t.key.equals('$_note$slug') & t.owner.equals(_note))).go();
  if (left > 0) await _writeNote(db, _note, _hasLeft);
  await wiping(
    db,
    () => (db.delete(
      data,
    )..where((t) => t.owner.equals('$_ownPrefix$slug'))).go(),
  );
}

/// Refuses the repository at [url] while another active one has its slug: the app
/// would take the scrapers of the two for the same, settings and all. Nobody
/// meets that by chance, but an address can be computed for it.
Future<void> refuseNuvioTwin(AppDatabase db, String url) async {
  final slug = nuvioSlugOfStored(url);
  for (final row in await _repositories(db)) {
    if (row.slug == slug &&
        row.url != url &&
        row.state == ExtensionRepository.activeState) {
      throw StateError('another repository has the same id');
    }
  }
}

/// How often the repository [slug] was removed or added in [db] since the app
/// started. A save that began at another number than there is at its turn was
/// meant for one that has gone, though it may have been added again.
int nuvioChangesIn(AppDatabase db, String slug) => _changes[db]?[slug] ?? 0;

final Expando<Map<String, int>> _changes = Expando('nuvio repository changes');

/// Whether the repository [slug] has a row that says it is removed.
Future<bool> isNuvioRepositoryRemoved(AppDatabase db, String slug) async {
  final states = [
    for (final row in await _repositories(db))
      if (row.slug == slug) row.state,
  ];
  return states.isNotEmpty && !states.contains(ExtensionRepository.activeState);
}

/// The rows that hold a scraper's settings, by their keys; with [startingWith]
/// those whose value starts so. It walks the primary key's index, and reads no
/// value but to compare its start.
Future<List<NuvioSettingsRow>> nuvioSettingsRows(
  AppDatabase db, {
  String? startingWith,
}) async {
  final isWanted = startingWith == null
      ? ''
      : ' AND substr(value, 1, length(?1)) = ?1';
  final rows = await db
      .customSelect(
        // Each prefix up to the first text after all that start with it.
        'SELECT key FROM "extension_data" '
        "WHERE key >= '/nuvio/' AND key < '/nuvio0' "
        "AND substr(owner, 1, 7) = '/nuvio/' "
        "AND substr(key, 1, length(owner) + 1) = owner || '/'$isWanted "
        'UNION ALL SELECT key FROM "extension_data" '
        "WHERE key >= 'nuvio/' AND key < 'nuvio0'$isWanted ORDER BY key",
        variables: [
          if (startingWith != null) Variable.withString(startingWith),
        ],
        readsFrom: {db.extensionData},
      )
      .get();
  return [
    for (final row in rows) NuvioSettingsRow._at(row.data['key'] as String),
  ];
}

/// Deletes the old rows that no noted repository uses any more, and gives them,
/// once one of those has been removed: before that all stays as v2 left it. While
/// a set is open it deletes none, since that repository may list any id.
Future<List<NuvioSettingsRow>> dropUnsharedNuvioRows(AppDatabase db) async {
  if (await _noteOf(db) != _hasLeft) return const [];
  if ((await openNuvioShares(db)).isNotEmpty) return const [];
  final data = db.extensionData;
  final gone = <NuvioSettingsRow>[];
  for (final row in await nuvioSettingsRows(db)) {
    if (!row.isShared) continue;
    final sharer = await db
        .customSelect(
          'SELECT 1 FROM "extension_data" '
          'WHERE owner = ?1 AND $_isOfTheNote AND instr(value, ?2) > 0 LIMIT 1',
          variables: [
            Variable.withString(_note),
            Variable.withString(_lineOf(row.scraperId)),
          ],
          readsFrom: {data},
        )
        .getSingleOrNull();
    if (sharer == null) gone.add(row);
  }
  if (gone.isNotEmpty) {
    await wiping(db, () async {
      for (final row in gone) {
        await (db.delete(data)..where((t) => t.key.equals(row.key))).go();
      }
    });
  }
  await _writeNote(db, _note, '');
  return gone;
}

/// Nuvio's repositories, removed ones too.
Future<List<({String url, String slug, String kind, String state})>>
_repositories(AppDatabase db) => db
    .customSelect(
      'SELECT url, kind, state FROM "extension_repositories" '
      'WHERE system = ?1 ORDER BY position, added_at_ms',
      variables: [Variable.withString(ExtensionSystem.nuvio.name)],
      readsFrom: {db.extensionRepositories},
    )
    .map((row) {
      final url = row.data['url'] as String;
      return (
        url: url,
        slug: nuvioSlugOfStored(url),
        kind: row.data['kind'] as String,
        state: row.data['state'] as String,
      );
    })
    .get();

/// The line of [scraperId] in a repository's set, with the breaks around it. As
/// JSON, an id has no line break of its own, so one is found by its line and by
/// nothing else.
String _lineOf(String scraperId) => '\n${_jsonOf(scraperId)}\n';

/// The set of [ids]. That of none is no empty text either, which says that a set
/// is open.
String _setOf(List<String> ids) => '\n${ids.map(_jsonOf).join('\n')}\n';

String _jsonOf(String scraperId) => jsonEncode(_asStored(scraperId));

/// [scraperId] as its row's key has it once it is stored: SQLite keeps text as
/// UTF-8, which has no lone surrogate, but U+FFFD in its place.
String _asStored(String scraperId) => String.fromCharCodes([
  for (final rune in scraperId.runes)
    rune >= 0xd800 && rune <= 0xdfff ? 0xfffd : rune,
]);

/// [_setOf], run by [run]. A function of its own, so the worker's closure holds
/// its parameters alone, never the database.
Future<String> _setAway(RunInWorker run, List<String> ids) =>
    run(() => _setOf(ids));
