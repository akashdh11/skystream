import 'dart:convert' show jsonEncode;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../models/bookmark.dart';
import '../models/title_collection.dart';
import 'backup_note.dart';
import 'portable_fields.dart';
import 'portable_record.dart';

/// A row of a person's as it travels: its [key] and [body] are the record's, and
/// [atMs] is when it was changed for all that the row itself knows. [place] is
/// where it lies in its table: a later one lies behind.
typedef PersonalRow = ({
  int place,
  String key,
  int atMs,
  Map<String, Object?> body,
});

/// What a field of a body may be.
enum _Holds { text, number, flag, time }

/// A field of a body, and the column it comes from.
final class _Field {
  const _Field(
    this.name,
    this.column, [
    this.holds = _Holds.text,
    this.isRequired = false,
    this.absent,
    this.isFit,
  ]);

  final String name;
  final String column;
  final _Holds holds;
  final bool isRequired;

  /// What a new row gets where the body doesn't have the field.
  final Object? absent;

  /// Whether a text can stand there, where not every one can.
  final bool Function(String text)? isFit;

  /// [value] as the column has it, or null when it is none that fits: it may
  /// come from a file that somebody else has made. A time that is still to come
  /// is [nowMs], and there is none before 1970.
  Variable<Object>? stored(Object? value, {required int nowMs}) =>
      switch ((holds, value)) {
        (_, null) when !isRequired => const Variable<String>(null),
        (_Holds.text, final String text)
            when text.length <= _longest && (isFit?.call(text) ?? true) =>
          Variable.withString(text),
        (_Holds.number, final int number) => Variable.withInt(number),
        (_Holds.time, final int at) => Variable.withInt(at.clamp(0, nowMs)),
        (_Holds.flag, final bool flag) => Variable.withBool(flag),
        _ => null,
      };

  /// The column's [value] as it travels.
  Object? told(Object? value) => switch (holds) {
    _Holds.flag => value == 1 || value == true,
    _ => value,
  };

  static const int _longest = 100000;
}

/// One of the tables that hold what is a person's own, as a backup and a sync
/// read and write it: which columns travel, under which names, and which don't.
///
/// The names of the fields stand in people's backups: none is ever renamed.
final class PersonalTable {
  const PersonalTable._({
    required this.kind,
    required this.table,
    required this._keys,
    required this._fields,
    required this._time,
    this._derived,
    this._onChange = '',
  });

  final PortableKind kind;

  /// Its name in the database.
  final String table;

  /// The columns of its key. Where there are two, a record's key is both with a
  /// `/` between them, and the first one never holds one.
  final List<String> _keys;
  final List<_Field> _fields;

  /// When a row was changed, for all it knows itself, as SQL.
  final String _time;

  /// Columns that a new row needs and no record has.
  final Map<String, Object> Function(String key)? _derived;

  /// What else becomes of a row that is there when a record takes its place.
  final String _onChange;

  /// The history's titles. The last link stays on its device, and goes when the
  /// record says that another episode was watched since: it was the old one's.
  static const PersonalTable titles = PersonalTable._(
    kind: PortableKind.title,
    table: 'history_entries',
    keys: ['title_url'],
    fields: [
      _Field('title', 'title', _Holds.text, true),
      _Field(PortableFields.poster, 'poster_url', _Holds.text, true, ''),
      _Field(PortableFields.banner, 'banner_url'),
      _Field('description', 'description'),
      _Field('type', 'content_type', _Holds.text, true),
      _Field('provider', 'provider'),
      _Field('tmdb', 'tmdb_id', _Holds.number),
      _Field('imdb', 'imdb_id'),
      _Field('source', 'source'),
      _Field(PortableFields.addonAddress, 'addon_url'),
      _Field('addonType', 'addon_type'),
      _Field('at', 'position_ms', _Holds.number, true),
      _Field('length', 'duration_ms', _Holds.number, true),
      _Field(PortableFields.episodeKey, 'last_episode_url'),
      _Field('season', 'season', _Holds.number),
      _Field('episode', 'episode', _Holds.number),
      _Field('episodeTitle', 'episode_title'),
      _Field(PortableFields.episodePoster, 'episode_poster_url'),
      _Field('watchedAt', 'updated_at_ms', _Holds.time, true),
      _Field('finishedAt', 'finished_at_ms', _Holds.time),
      // Any text: one that a later version made says nothing here, and may not
      // cost the title its place.
      _Field('chosenAudio', 'chosen_audio'),
      _Field('chosenSubtitle', 'chosen_subtitle'),
    ],
    time: 'MAX(updated_at_ms, COALESCE(finished_at_ms, 0))',
    onChange:
        ', last_stream_url = CASE WHEN last_episode_url '
        'IS excluded.last_episode_url THEN last_stream_url END',
  );

  static const PersonalTable episodes = PersonalTable._(
    kind: PortableKind.episode,
    table: 'episode_progress',
    keys: ['episode_url'],
    fields: [
      _Field('titleKey', 'title_url', _Holds.text, true),
      _Field('season', 'season', _Holds.number),
      _Field('episode', 'episode', _Holds.number),
      _Field('episodeTitle', 'episode_title'),
      _Field(PortableFields.episodePoster, 'episode_poster_url'),
      _Field('at', 'position_ms', _Holds.number, true),
      _Field('length', 'duration_ms', _Holds.number, true),
      _Field('watchedAt', 'updated_at_ms', _Holds.time, true),
    ],
    time: 'updated_at_ms',
  );

  static const PersonalTable marks = PersonalTable._(
    kind: PortableKind.watched,
    table: 'episode_watch_overrides',
    keys: ['key'],
    fields: [
      _Field('watched', 'watched', _Holds.flag, true),
      _Field('markedAt', 'updated_at_ms', _Holds.time, true),
    ],
    time: 'updated_at_ms',
  );

  static const PersonalTable bookmarks = PersonalTable._(
    kind: PortableKind.bookmark,
    table: 'bookmarks',
    keys: ['url'],
    fields: [
      _Field('title', 'title', _Holds.text, true),
      _Field(PortableFields.poster, 'poster_url', _Holds.text, true, ''),
      _Field(PortableFields.banner, 'banner_url'),
      _Field('description', 'description'),
      _Field('type', 'content_type', _Holds.text, true),
      _Field('provider', 'provider'),
      _Field('addedAt', 'added_at_ms', _Holds.time, true),
      _Field('madeFrom', 'made_from'),
      _Field('source', 'source'),
      _Field('addonType', 'addon_type'),
      _Field('addonRef', 'addon_ref'),
    ],
    time: 'added_at_ms',
    derived: _legacyKey,
  );

  static const PersonalTable collections = PersonalTable._(
    kind: PortableKind.collection,
    table: 'collections',
    keys: ['id'],
    fields: [
      _Field(
        PortableFields.name,
        'name',
        _Holds.text,
        true,
        null,
        TitleCollection.isName,
      ),
      _Field(PortableFields.position, 'position', _Holds.number, true),
      _Field('madeAt', 'made_at_ms', _Holds.time, true),
    ],
    time: 'made_at_ms',
  );

  static const PersonalTable collectionTitles = PersonalTable._(
    kind: PortableKind.collectionTitle,
    table: 'collection_titles',
    keys: ['collection_id', 'title_url'],
    fields: [
      _Field(PortableFields.position, 'position', _Holds.number, true),
      _Field('addedAt', 'added_at_ms', _Holds.time, true),
    ],
    time: 'added_at_ms',
  );

  static const PersonalTable searches = PersonalTable._(
    kind: PortableKind.search,
    table: 'search_history',
    keys: ['folded'],
    fields: [
      _Field('query', 'query', _Holds.text, true),
      _Field('searchedAt', 'used_at_ms', _Holds.time, true),
    ],
    time: 'used_at_ms',
  );

  /// In the order they are read in. A title comes before its episodes, and a
  /// bookmark and a collection before what is in it.
  static const List<PersonalTable> all = [
    titles,
    episodes,
    marks,
    bookmarks,
    collections,
    collectionTitles,
    searches,
  ];

  /// The table of [kind], or null for a kind that is no person's own.
  static PersonalTable? of(PortableKind kind) =>
      all.where((table) => table.kind == kind).firstOrNull;

  static Map<String, Object> _legacyKey(String key) => {
    'legacy_key': Bookmark.legacyKeyFor(key),
  };

  String get _key => _keys.map((column) => '"$column"').join(" || '/' || ");

  String get _select =>
      'SELECT rowid AS _place, $_key AS _key, $_time AS _time, '
      '${_fields.map((field) => '"${field.column}"').join(', ')} '
      'FROM $table';

  /// Up to [most] rows that lie behind [place].
  Future<List<PersonalRow>> behind(
    AppDatabase db,
    int place, {
    required int most,
  }) => _rows(
    db.customSelect(
      '$_select WHERE rowid > ? ORDER BY rowid LIMIT ?',
      variables: [Variable.withInt(place), Variable.withInt(most)],
    ),
  );

  /// The rows of [keys], 250 of them at most.
  Future<Map<String, PersonalRow>> at(
    AppDatabase db,
    Iterable<String> keys,
  ) async => {
    for (final row in await _rows(
      db.customSelect(
        '$_select WHERE $_key IN (${_marks(keys.length)})',
        variables: [for (final key in keys) Variable.withString(key)],
      ),
    ))
      row.key: row,
  };

  Future<List<PersonalRow>> _rows(Selectable<QueryRow> query) async => [
    for (final row in await query.get())
      (
        place: row.data['_place']! as int,
        key: row.data['_key']! as String,
        atMs: row.data['_time']! as int,
        body: {
          for (final field in _fields)
            field.name: field.told(row.data[field.column]),
        },
      ),
  ];

  /// Whether a row can be made of [body] at [key].
  bool isReadable(String key, Map<String, Object?> body) =>
      _values(key, body, nowMs: 0) != null;

  /// The columns of a row and what goes into them, or null when that makes no
  /// sense.
  Map<String, Variable<Object>>? _values(
    String key,
    Map<String, Object?> body, {
    required int nowMs,
  }) {
    final split = _keys.length == 1 ? key.length : key.indexOf('/');
    if (split < 1 || _keys.length > 1 && split == key.length - 1) return null;
    final values = <String, Variable<Object>>{
      _keys.first: Variable.withString(key.substring(0, split)),
      if (_keys.length > 1)
        _keys.last: Variable.withString(key.substring(split + 1)),
    };
    for (final field in _fields) {
      final value = field.stored(
        body.containsKey(field.name) ? body[field.name] : field.absent,
        nowMs: nowMs,
      );
      if (value == null) return null;
      values[field.column] = value;
    }
    return values;
  }

  /// Writes a row of [body], a whole one that [isReadable], at [key]: a new one,
  /// or over the one that is there, whose other columns stay.
  Future<void> put(
    AppDatabase db,
    String key,
    Map<String, Object?> body, {
    required int nowMs,
  }) async {
    final values = _values(key, body, nowMs: nowMs)!;
    final derived = _derived?.call(key) ?? const {};
    final columns = [...values.keys, ...derived.keys];
    await db.customInsert(
      'INSERT INTO $table (${columns.map((column) => '"$column"').join(', ')}) '
      'VALUES (${_marks(columns.length)}) '
      'ON CONFLICT (${_keys.map((column) => '"$column"').join(', ')}) '
      'DO UPDATE SET '
      '${_fields.map((field) => '"${field.column}" = excluded."${field.column}"').join(', ')}'
      '$_onChange',
      variables: [
        ...values.values,
        for (final value in derived.values) Variable(value),
      ],
      updates: {_tableOf(db)},
    );
  }

  /// Deletes the rows of [keys], 250 of them at most.
  Future<void> delete(AppDatabase db, Iterable<String> keys) => _change(
    db,
    'DELETE FROM $table WHERE $_key IN (${_marks(keys.length)})',
    [for (final key in keys) Variable.withString(key)],
  );

  /// Gives each row a mark that has none, with the time it knows itself, held to
  /// [nowMs]. With [onlyAhead] those alone whose time is still to come: a clock that
  /// was wrong before there were marks would win over every change for years.
  Future<void> markUnmarked(
    AppDatabase db, {
    required int nowMs,
    bool onlyAhead = false,
  }) => db.customInsert(
    'INSERT OR REPLACE INTO change_marks '
    '(kind, "key", changed_at_ms, deleted, merged) '
    'SELECT ?1, _k, MIN(_t, ?2), 0, 0 '
    'FROM (SELECT $_key AS _k, $_time AS _t FROM $table) '
    'WHERE ${onlyAhead ? '_t > ?2 AND ' : ''}'
    'NOT EXISTS (SELECT 1 FROM change_marks m WHERE m.kind = ?1 '
    'AND m."key" = _k AND NOT m.deleted)',
    variables: [Variable.withString(kind.name), Variable.withInt(nowMs)],
    updates: {db.changeMarks},
  );

  /// Deletes every row that has no mark of a change after the number [seq], which
  /// is what a backup didn't have, and leaves a deletion at [atMs] for each, by
  /// [restore], that backup. Those of [but] stay: the backup had them, and nobody
  /// could read them. Answers their keys.
  Future<Set<String>> deleteUnmarkedSince(
    AppDatabase db,
    int seq, {
    required int atMs,
    required String restore,
    Set<String> but = const {},
  }) async {
    final last = await db
        .customSelect('SELECT COALESCE(MAX(seq), 0) AS last FROM change_marks')
        .getSingle();
    await db.customInsert(
      'INSERT OR REPLACE INTO change_marks '
      '(kind, "key", changed_at_ms, deleted, merged, backup) '
      'SELECT ?1, _k, ?3, 1, 0, COALESCE((SELECT m.backup FROM change_marks m '
      'WHERE m.kind = ?1 AND m."key" = _k), ?5) '
      'FROM (SELECT $_key AS _k FROM $table) '
      'WHERE NOT EXISTS (SELECT 1 FROM change_marks m WHERE m.kind = ?1 '
      'AND m."key" = _k AND NOT m.deleted '
      'AND m.seq > ?2) '
      'AND _k NOT IN (SELECT value FROM json_each(?4))',
      variables: [
        Variable.withString(kind.name),
        Variable.withInt(seq),
        Variable.withInt(atMs),
        Variable.withString(jsonEncode([...but])),
        Variable.withString(BackupNote(restore, lacksFormer: true).text),
      ],
      updates: {db.changeMarks},
    );
    final gone = await db
        .customSelect(
          'SELECT "key" FROM change_marks WHERE kind = ? AND seq > ? AND deleted',
          variables: [
            Variable.withString(kind.name),
            Variable.withInt(last.read<int>('last')),
          ],
        )
        .get();
    final keys = {for (final row in gone) row.read<String>('key')};
    for (final some in keys.slices(250)) {
      await delete(db, some);
    }
    return keys;
  }

  Future<int> _change(
    AppDatabase db,
    String sql,
    List<Variable<Object>> variables,
  ) => db.customUpdate(
    sql,
    variables: variables,
    updates: {_tableOf(db)},
    updateKind: UpdateKind.delete,
  );

  TableInfo<Table, Object?> _tableOf(AppDatabase db) =>
      db.allTables.firstWhere((each) => each.actualTableName == table);

  static String _marks(int count) => List.filled(count, '?').join(', ');
}
