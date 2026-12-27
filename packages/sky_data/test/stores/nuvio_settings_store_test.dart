// Whose the settings of a Nuvio scraper are, by the rows (plan 6G, 6G-2s): what
// the app notes of the repositories that were there before, which row a scraper
// uses, and what an add, a check, a removal and a stop between two writes leave.
// `nuvio_whose_settings_test.dart` in `sky_extensions` says it of the catalog
// and the runtime.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        QueryExecutor,
        QueryInterceptor,
        TableUpdateQuery,
        TransactionExecutor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';
// The generated companions, to write rows as the import does.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_data/src/stores/nuvio_shares.dart' show shareNuvioRowsLate;

import '../support/stepping_clock.dart';

const _nuvio = ExtensionSystem.nuvio;
const _active = ExtensionRepository.activeState;
const _removed = ExtensionRepository.removedState;

/// Two that were there before, and one that is added after that.
const _first = 'https://first.test/manifest.json';
const _fork = 'https://fork.test/manifest.json';
const _later = 'https://later.test/manifest.json';

/// Two addresses that were computed to have the same first digits of a hash.
const _twinned = 'https://repo.test/c3f8e8d7a9d3/manifest.json';
const _twin = 'https://repo.test/871f4d469b2a/manifest.json';

final _at = DateTime.utc(2026, 12, 25);

String _slugOf(String url) => ExtensionIds.nuvioSlug(url);

ExtensionId _id(String url, [String scraper = 'a']) =>
    ExtensionIds.nuvio(url, scraper);

ExtensionRepository _repository(
  String url, {
  String state = _active,
  String? name,
}) => ExtensionRepository(
  system: _nuvio,
  url: url,
  kind: ExtensionRepository.repositoryKind,
  state: state,
  name: name,
  addedAt: _at,
);

/// A new list of the repository at [url], where [before] stood, on [day].
ExtensionRepositoryCheck _check(
  String url,
  List<String> ids, {
  required Iterable<String>? before,
  int day = 0,
}) => ExtensionRepositoryCheck(
  url: url,
  at: _at.add(Duration(days: day)),
  updatedAt: _at.add(Duration(days: day)),
  listingJson: jsonEncode({
    'scrapers': [
      for (final id in ids) {'id': id},
    ],
  }),
  sharedIds: before,
);

final class _Rig {
  _Rig(this.db, {this.runInWorker = Isolate.run});

  final AppDatabase db;
  final RunInWorker runInWorker;

  late final settings = NuvioSettingsStore(
    db,
    clock: steppingClock(),
    runInWorker: runInWorker,
  );
  late final repositories = ExtensionRepositoryStore(db);
  late final catalog = ExtensionCatalogStore(db);
  late final data = ExtensionDataStore(db);

  /// The repository at [url], as v2's import writes it, past every store.
  Future<void> had(
    String url, {
    ExtensionSystem system = _nuvio,
    String kind = ExtensionRepository.repositoryKind,
    String state = _active,
  }) => db
      .into(db.extensionRepositories)
      .insert(
        ExtensionRepositoriesCompanion.insert(
          system: system.name,
          url: url,
          kind: kind,
          state: state,
          addedAtMs: 0,
        ),
      );

  /// What v2 left of [scraper], as its import writes it.
  Future<void> left(String scraper, [String value = 'left']) =>
      data.setOwned('nuvio/$scraper', value, owner: 'nuvio/$scraper');

  /// Two that were there before and share what is left of [scrapers].
  Future<void> updated({List<String> scrapers = const ['a']}) async {
    await had(_first);
    await had(_fork);
    for (final scraper in scrapers) {
      await left(scraper);
    }
    await settings.noteShares();
  }

  Future<ExtensionCatalogApplied> writes({
    Map<String, String> states = const {},
    List<ExtensionRepository> added = const [],
    List<ExtensionRepositoryCheck> checks = const [],
  }) => catalog.apply(
    ExtensionCatalogWrite(
      system: _nuvio,
      at: _at,
      states: states,
      added: added,
      checks: checks,
    ),
  );

  int _adds = 0;

  /// The write of the catalog's add, of an address that was removed too. Each is
  /// on a day of its own, as one that is added again reads its list anew.
  Future<void> adds(String url, [List<String> ids = const ['a']]) => writes(
    states: {url: _active},
    added: [_repository(url)],
    checks: [_check(url, ids, before: ids, day: _adds++)],
  );

  Future<void> removes(String url) => writes(states: {url: _removed});

  Future<String?> has(String url, [String scraper = 'a']) async =>
      (await settings.read(_id(url, scraper))).value;

  Future<NuvioSettingsRow?> saves(
    String url,
    String? value, {
    String scraper = 'a',
  }) => settings.change(
    _id(url, scraper),
    (row, old) => value,
    since: settings.changesOf(_id(url, scraper)),
  );

  /// The note: of each repository in it the ids it shares, null while its set is
  /// open; null for the whole while there is none.
  Future<Map<String, List<Object?>?>?> note() async {
    final rows = await db
        .customSelect(
          "SELECT key, value FROM extension_data WHERE owner = '/shared/'",
        )
        .get();
    if (rows.every((row) => row.data['key'] != '/shared/')) {
      expect(rows, isEmpty, reason: 'no entry without the note itself');
      return null;
    }
    final names = {
      for (final url in [_first, _fork, _later]) '/shared/${_slugOf(url)}': url,
    };
    return {
      for (final row in rows)
        if (row.data['key'] case final String key when key != '/shared/')
          names[key] ?? key: switch (row.data['value']) {
            '' => null,
            final String set => [
              for (final line in set.split('\n'))
                if (line.isNotEmpty) jsonDecode(line),
            ],
            _ => fail('a set is a text'),
          },
    };
  }

  /// The keys of all rows that hold settings, and which are the app's own.
  Future<List<String>> keys() async => [
    for (final row
        in await db
            .customSelect(
              'SELECT key FROM extension_data '
              "WHERE owner IS NOT '/shared/' ORDER BY key",
            )
            .get())
      row.data['key'] as String,
  ];
}

String _ownKey(String url, [String scraper = 'a']) =>
    '/nuvio/${_slugOf(url)}/$scraper';

/// Holds the first write of the note until [release].
final class _HoldsTheNote extends QueryInterceptor {
  final _reached = Completer<void>();
  final _released = Completer<void>();

  Future<void> get reached => _reached.future;
  void release() => _released.complete();

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (args.contains('/shared/') && !_reached.isCompleted) {
      _reached.complete();
      await _released.future;
    }
    return super.runInsert(executor, statement, args);
  }
}

/// Runs [then] after each statement that writes, and each commit: what is in the
/// files then is what an app that is killed there leaves.
final class _AfterEachWrite extends QueryInterceptor {
  _AfterEachWrite(this.then);
  final void Function() then;

  Future<T> _after<T>(Future<T> written) async {
    final result = await written;
    then();
    return result;
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _after(super.runInsert(executor, statement, args));

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _after(super.runUpdate(executor, statement, args));

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _after(super.runDelete(executor, statement, args));

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _after(super.runCustom(executor, statement, args));

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    final rows = super.runSelect(executor, statement, args);
    return statement.contains('RETURNING') ? _after(rows) : rows;
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) =>
      _after(super.commitTransaction(inner));
}

void main() {
  late _Rig rig;
  setUp(() {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    rig = _Rig(db);
  });

  group('the note', () {
    test('names the repositories that are active, once, whatever became of '
        'their lists', () async {
      await rig.had(_first);
      await rig.had(_fork);
      await rig.had('https://gone.test/manifest.json', state: _removed);
      await rig.had(
        'https://group.test/manifest.json',
        kind: ExtensionRepository.collectionKind,
      );
      await rig.had(
        'https://other.test/manifest.json',
        system: ExtensionSystem.cloudstream,
      );
      await rig.settings.noteShares();
      expect(await rig.note(), {_first: null, _fork: null});
      expect(await rig.settings.openShares(), unorderedEquals([_first, _fork]));

      await rig.had(_later);
      await rig.settings.noteShares();
      expect(await rig.note(), {_first: null, _fork: null});
    });

    test('names nobody on a phone that had nothing, and all have rows of '
        'their own', () async {
      await rig.settings.noteShares();
      expect(await rig.note(), isEmpty);
      await rig.adds(_first);
      await rig.saves(_first, 'own');
      await rig.adds(_fork);
      expect(await rig.note(), isEmpty);
      expect(await rig.has(_first), 'own');
      expect(await rig.has(_fork), isNull);
      expect(await rig.keys(), [_ownKey(_first)]);
    });

    for (final (what, act, note)
        in <(String, Future<void> Function(_Rig), Map<String, List<String>?>)>[
          ('an add', (rig) => rig.adds(_later), {_first: null, _fork: null}),
          (
            "an add by the repositories' own store",
            (rig) => rig.repositories.upsert(_repository(_later)),
            {_first: null, _fork: null},
          ),
          ('a removal', (rig) => rig.removes(_fork), {_first: null}),
          (
            "a removal by the repositories' own store",
            (rig) => rig.repositories.setState(_nuvio, _fork, _removed),
            {_first: null},
          ),
          (
            'the deletion of a repository',
            (rig) => rig.repositories.remove(_nuvio, _fork),
            {_first: null},
          ),
          (
            'a check',
            (rig) => rig.writes(
              checks: [
                _check(_fork, ['a', 'b'], before: ['a']),
              ],
            ),
            {
              _first: null,
              _fork: ['a'],
            },
          ),
          ('a read', (rig) => rig.has(_first), {_first: null, _fork: null}),
          (
            'a save',
            (rig) => rig.saves(_first, 'new'),
            {_first: null, _fork: null},
          ),
          (
            'a cleaning',
            (rig) => rig.settings.dropUnshared(),
            {_first: null, _fork: null},
          ),
        ]) {
      test('is written by $what that comes before it, of those that were '
          'there', () async {
        await rig.had(_first);
        await rig.had(_fork);
        await rig.left('a');
        expect(await rig.note(), isNull);
        await act(rig);
        expect(await rig.note(), note);
        expect(await rig.data.get('nuvio/a'), isNotNull);
        expect(await rig.has(_later), isNull);
      });
    }

    test('an add that waits while it is written is not in it', () async {
      final holds = _HoldsTheNote();
      final db = AppDatabase(NativeDatabase.memory().interceptWith(holds));
      addTearDown(db.close);
      final rig = _Rig(db);
      await rig.had(_first);
      await rig.left('a');

      final noting = rig.settings.noteShares();
      await holds.reached;
      var isAdded = false;
      final adding = rig.adds(_later).then((_) => isAdded = true);
      final reading = rig.has(_later);
      await pumpEventQueue();
      expect(isAdded, isFalse, reason: 'it waits');
      holds.release();
      await Future.wait([noting, adding]);
      expect(await rig.note(), {_first: null});
      expect(await reading, isNull);
      expect(await rig.has(_later), isNull);
      expect(await rig.has(_first), 'left');
    });

    test('a stop after any write leaves nothing in between', () async {
      final dir = Directory.systemTemp.createTempSync('sky_data_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, kDatabaseFileName));
      final before = AppDatabase.open(file);
      final was = _Rig(before);
      await was.had(_first);
      await was.had(_fork);
      await was.left('a');
      await was.left('b');
      await before.close();

      // What is on the disk after each write, without a word to the app.
      final stops = <File>[];
      final db = AppDatabase(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute('PRAGMA journal_mode = WAL'),
        ).interceptWith(
          _AfterEachWrite(() {
            final stop = File(p.join(dir.path, 'stop${stops.length}.db'));
            for (final end in ['', '-wal']) {
              final part = File('${file.path}$end');
              if (part.existsSync()) part.copySync('${stop.path}$end');
            }
            stops.add(stop);
          }),
        ),
      );
      final rig = _Rig(db);
      Future<void> clears(Map<String, List<String>> lists) async {
        await rig.settings.settle(lists);
        await rig.settings.dropUnshared();
        await rig.settings.dropReplaced();
      }

      await rig.settings.noteShares();
      await rig.adds(_later);
      await rig.saves(_later, 'own');
      await rig.writes(
        checks: [
          _check(_fork, ['a', 'b'], before: ['a']),
        ],
      );
      await rig.removes(_first);
      await clears({});
      await rig.adds(_first);
      await rig.saves(_first, 'own');
      await rig.removes(_first);
      await rig.adds(_first);
      await rig.removes(_fork);
      await clears({});
      await db.close();

      // What the next start finds after each: every repository with what it has
      // of `a` and of `b`, a dash for one that isn't there; then the old rows.
      final found = <String>[];
      for (final stop in stops) {
        final db = AppDatabase.open(stop);
        final next = _Rig(db);
        await next.settings.noteShares();
        final said = <String>[];
        final active = {
          for (final row in await next.repositories.list(_nuvio))
            if (row.state == _active) row.url,
        };
        for (final (name, url) in [
          ('first', _first),
          ('fork', _fork),
          ('later', _later),
        ]) {
          final has = active.contains(url)
              ? '${await next.has(url)} ${await next.has(url, 'b')}'
              : '-';
          said.add('$name: $has');
        }
        final old = [
          for (final key in await next.keys())
            if (key.startsWith('nuvio/')) key.substring(6),
        ];
        said.add('old: ${old.join(' ')}');
        final line = said.join(', ');
        if (found.isEmpty || found.last != line) found.add(line);
        await db.close();
      }
      expect(stops, hasLength(greaterThan(40)));
      expect(found, [
        'first: left left, fork: left left, later: -, old: a b',
        // Added, and its own saved.
        'first: left left, fork: left left, later: null null, old: a b',
        'first: left left, fork: left left, later: own null, old: a b',
        // The other's next list names `b`, which it hadn't.
        'first: left left, fork: left null, later: own null, old: a b',
        // Removed. Then nobody shares `b` any more.
        'first: -, fork: left null, later: own null, old: a b',
        'first: -, fork: left null, later: own null, old: a',
        // Added again, with its own; then removed, and added once more.
        'first: null null, fork: left null, later: own null, old: a',
        'first: own null, fork: left null, later: own null, old: a',
        'first: -, fork: left null, later: own null, old: a',
        'first: null null, fork: left null, later: own null, old: a',
        // The last one that shared the old rows, and they with it.
        'first: null null, fork: -, later: own null, old: a',
        'first: null null, fork: -, later: own null, old: ',
      ]);
    });
  });

  group('the row of a scraper', () {
    /// The row that [url]'s `a` uses when the note holds [set] of it, null for
    /// one that isn't in it.
    Future<bool> shares(String? set, {String? old = 'left'}) async {
      final db = AppDatabase.memory();
      final rig = _Rig(db);
      await rig.settings.noteShares();
      if (old != null) await rig.left('a', old);
      if (set != null) {
        await rig.data.setOwned('kept', set, owner: '/shared/');
        await db.customStatement(
          "UPDATE extension_data SET key = '/shared/' || ? WHERE key = 'kept'",
          [_slugOf(_first)],
        );
      }
      final (:row, :value) = await rig.settings.read(_id(_first));
      expect(value, row.isShared ? old : null);
      expect(row.key, row.isShared ? 'nuvio/a' : _ownKey(_first));
      await db.close();
      return row.isShared;
    }

    test('is the one v2 left for those that are noted, while their set is open '
        'or names it, and one of its own for everybody else', () async {
      expect(await shares(''), isTrue, reason: 'open');
      expect(await shares('\n"b"\n"a"\n"c"\n'), isTrue);
      expect(await shares('\n"b"\n'), isFalse);
      expect(await shares('\n\n'), isFalse, reason: 'its list was empty');
      expect(await shares(null), isFalse);
    });

    test('is one of its own where v2 left nothing, or nothing in it', () async {
      for (final old in [null, '', '{}']) {
        for (final set in ['', '\n"a"\n', null]) {
          expect(await shares(set, old: old), isFalse);
        }
      }
    });

    test('is found by the whole id, whatever that holds', () async {
      const ids = [
        'a',
        'A',
        'aa',
        ' a',
        'a/b',
        'b',
        '/',
        '"a"',
        r'\',
        r'a\n',
        'a\n',
        'a\nb',
        '\n',
        "a'b",
        'a%',
        '_',
        '\u00e4',
        '\u{1f600}',
        'a\u0000',
      ];
      for (final named in ids) {
        final db = AppDatabase.memory();
        final rig = _Rig(db);
        await rig.updated(scrapers: ids);
        await rig.settings.settle({
          _first: [named],
        });
        for (final id in ids) {
          final (:row, value: _) = await rig.settings.read(_id(_first, id));
          expect(row.isShared, id == named, reason: jsonEncode([named, id]));
          expect(row.scraperId, id);
        }
        await db.close();
      }
    });

    test('is not the old one for an id without a repository', () async {
      // The note itself is under the key that an entry with no slug would have.
      await rig.settings.noteShares();
      await rig.left('a');
      for (final id in ['/a', 'a', '']) {
        final scraper = ExtensionId(_nuvio, id);
        final (:row, :value) = await rig.settings.read(scraper);
        expect((row.isShared, value), (false, null), reason: id);
      }
    });

    test("is no key of v2's, which can be any text", () async {
      final slug = _slugOf(_later);
      await rig.updated();
      await rig.adds(_later);
      for (final key in ['/shared/$slug', '/nuvio/$slug/a', '/shared/']) {
        await rig.db.customStatement(
          'INSERT OR IGNORE INTO extension_data (key, owner, updated_at_ms, '
          "value) VALUES (?, 'a.plugin', 0, '')",
          [key],
        );
      }
      final (:row, :value) = await rig.settings.read(_id(_later));
      expect((row.isShared, value), (false, null));
      expect(
        [for (final row in await rig.settings.rows()) row.key],
        ['nuvio/a'],
      );
    });

    test('and what v2 left under a flat key with a colon is none either: it '
        'keeps nobody from the rows, and no set open', () async {
      final slug = _slugOf(_later);
      await rig.had(_first);
      await rig.left('a');
      for (final (key, value) in [
        ('/nuvio/x:y', 'one'),
        ('/nuvio/$slug:a', 'one'),
        ('/nuvio/:a', 'one'),
        ('/shared/:y', ''),
        ('/shared/:$slug', '\n"a"\n'),
      ]) {
        // The import takes what stands before the colon for the owner.
        await rig.db.customStatement(
          'INSERT INTO extension_data (key, owner, updated_at_ms, value) '
          'VALUES (?, ?, 0, ?)',
          [key, ExtensionDataStore.ownerOf(key), value],
        );
      }
      await rig.settings.noteShares();
      expect(
        [for (final row in await rig.settings.rows()) row.scraperId],
        ['a'],
      );
      expect(await rig.settings.openShares(), [_first]);
      await rig.settings.settle({
        _first: ['a'],
      });
      await rig.removes(_first);
      expect(
        [for (final row in await rig.settings.dropUnshared()) row.scraperId],
        ['a'],
      );
      expect(await rig.settings.rows(), isEmpty);
    });

    test('with a lone surrogate in the id, which no database keeps, is the one '
        'that it was written to', () async {
      const id = 'a\ud800';
      await rig.updated(scrapers: [id]);
      await rig.settings.settle({
        _first: [id],
        _fork: const [],
      });
      await rig.saves(_fork, 'own', scraper: id);
      expect(await rig.has(_fork, id), 'own');
      expect(await rig.has(_first, id), 'left');
      // Its passwords are bound to the id, so all have to find the same one.
      expect(await rig.settings.rows(), [
        for (final url in [_fork, _first])
          (await rig.settings.read(_id(url, id))).row,
      ]);
    });
  });

  group('a save', () {
    test('goes to the row its scraper uses, and leaves the others as they '
        'were', () async {
      await rig.updated();
      await rig.adds(_later);
      final own = await rig.saves(_later, 'own');
      expect(own, NuvioSettingsRow.own(_slugOf(_later), 'a'));
      final shared = await rig.saves(_fork, 'new');
      expect(shared, const NuvioSettingsRow.shared('a'));
      expect(await rig.has(_first), 'new');
      expect(await rig.has(_fork), 'new');
      expect(await rig.has(_later), 'own');
      expect(await rig.keys(), [_ownKey(_later), 'nuvio/a']);

      final rows = {
        for (final row in await rig.db.select(rig.db.extensionData).get())
          row.key: row,
      };
      expect(rows['nuvio/a']!.owner, 'nuvio/a');
      expect(rows[_ownKey(_later)]!.owner, '/nuvio/${_slugOf(_later)}');
      expect(
        rows['nuvio/a']!.updatedAtMs,
        greaterThan(rows[_ownKey(_later)]!.updatedAtMs),
      );
    });

    test('is told the row and what it holds, and writes nothing where it '
        'changes nothing', () async {
      await rig.updated();
      final told = <(NuvioSettingsRow, String?)>[];
      var heard = 0;
      final updates = rig.db
          .tableUpdates(TableUpdateQuery.onTable(rig.db.extensionData))
          .listen((_) => heard++);
      addTearDown(updates.cancel);
      for (final url in [_first, _later]) {
        await rig.settings.change(_id(url), (row, old) {
          told.add((row, old));
          return old;
        }, since: 0);
      }
      await pumpEventQueue();
      expect(told, [
        (const NuvioSettingsRow.shared('a'), 'left'),
        (NuvioSettingsRow.own(_slugOf(_later), 'a'), null),
      ]);
      expect(heard, 0);
      expect(await rig.keys(), ['nuvio/a']);
    });

    test('that leaves nothing deletes the row, and none like that of v2 is '
        'made again', () async {
      await rig.updated();
      await rig.saves(_first, null);
      expect(await rig.keys(), isEmpty);
      await rig.saves(_fork, 'own');
      expect(await rig.keys(), [_ownKey(_fork)]);
      expect(await rig.has(_first), isNull);
    });

    test('finds its row at its turn, not before', () async {
      await rig.updated();
      final wait = Completer<void>();
      final empties = rig.settings.change(_id(_first), (row, old) async {
        await wait.future;
        return null;
      }, since: 0);
      final saves = rig.settings.change(
        _id(_fork),
        (row, old) => '${row.isShared} $old',
        since: 0,
      );
      await pumpEventQueue();
      wait.complete();
      expect(await empties, const NuvioSettingsRow.shared('a'));
      expect(await saves, NuvioSettingsRow.own(_slugOf(_fork), 'a'));
      expect(await rig.keys(), [_ownKey(_fork)]);
      expect(await rig.has(_fork), 'false null');
    });

    test('writes nothing for a repository that was removed since it began, nor '
        'for one that is', () async {
      await rig.updated();
      await rig.adds(_later);
      final since = rig.settings.changesOf(_id(_later));
      var asked = 0;
      Future<NuvioSettingsRow?> saves(int since) =>
          rig.settings.change(_id(_later), (row, old) {
            asked++;
            return 'late';
          }, since: since);
      final removing = rig.removes(_later);
      expect(await saves(since), isNull, reason: 'it waited for the removal');
      await removing;
      final now = rig.settings.changesOf(_id(_later));
      expect(await saves(now), isNull, reason: 'it is removed');
      await rig.adds(_later);
      expect(await saves(since), isNull, reason: 'it is another one now');
      expect(await saves(now), isNull);
      expect(asked, 0);
      expect(await rig.keys(), ['nuvio/a']);
      expect(await saves(rig.settings.changesOf(_id(_later))), isNotNull);
      expect(await rig.has(_later), 'late');
    });

    test('that fails writes nothing, and holds up no other', () async {
      await rig.updated();
      for (final fails in <FutureOr<String?> Function()>[
        () => throw StateError('no'),
        () async => throw StateError('no'),
      ]) {
        await expectLater(
          rig.settings.change(_id(_first), (row, old) => fails(), since: 0),
          throwsStateError,
        );
      }
      expect(await rig.has(_first), 'left');
      await rig.saves(_first, 'new');
      expect(await rig.has(_first), 'new');
    });
  });

  group('a repository', () {
    test('that lists an id later has nothing of it, though the old row is '
        'there', () async {
      await rig.updated(scrapers: ['a', 'b']);
      await rig.writes(
        checks: [
          _check(_fork, ['a', 'b'], before: ['a']),
        ],
      );
      expect(await rig.note(), {
        _first: null,
        _fork: ['a'],
      });
      expect(await rig.has(_fork), 'left');
      expect(await rig.has(_fork, 'b'), isNull);
      expect(await rig.has(_first, 'b'), 'left');

      // Its set stays what it was at the first list.
      await rig.writes(
        checks: [
          _check(_fork, ['c'], before: ['a', 'b'], day: 1),
        ],
      );
      expect((await rig.note())![_fork], ['a']);
    });

    test('has its set open for as long as no list has come', () async {
      await rig.updated();
      await rig.writes(
        checks: [
          ExtensionRepositoryCheck(url: _fork, at: _at, error: 'offline'),
          ExtensionRepositoryCheck(url: _first, at: _at),
        ],
      );
      expect(await rig.note(), {_first: null, _fork: null});
    });

    test('that is noted has to say what it had, with its first list', () async {
      await rig.updated();
      await expectLater(
        rig.writes(
          checks: [
            _check(_fork, ['a', 'b'], before: null),
          ],
        ),
        throwsA(isA<AssertionError>()),
      );
      expect(await rig.note(), {_first: null, _fork: null});
    });

    test('that is removed is out at once, and what was its own is gone; added '
        'again it is new', () async {
      for (final remove in <Future<void> Function(_Rig)>[
        (rig) => rig.removes(_fork),
        (rig) => rig.repositories.setState(_nuvio, _fork, _removed),
        (rig) => rig.repositories.upsert(_repository(_fork, state: _removed)),
        (rig) => rig.repositories.remove(_nuvio, _fork),
      ]) {
        for (final add in <Future<void> Function(_Rig)>[
          (rig) => rig.adds(_fork),
          (rig) => rig.repositories.upsert(_repository(_fork)),
        ]) {
          final db = AppDatabase.memory();
          final rig = _Rig(db);
          await rig.updated();
          await rig.saves(_fork, 'own', scraper: 'c');
          await rig.saves(_first, 'its', scraper: 'c');
          await remove(rig);
          expect(await rig.note(), {_first: null});
          expect(await rig.keys(), [_ownKey(_first, 'c'), 'nuvio/a']);
          await add(rig);
          expect(await rig.note(), {_first: null});
          expect(await rig.has(_fork), isNull);
          expect(await rig.has(_fork, 'c'), isNull);
          expect(await rig.has(_first), 'left');
          expect(await rig.has(_first, 'c'), 'its');
          await db.close();
        }
      }
    });

    test('whose address was made to have the id of another is refused, and '
        'nothing changes', () async {
      expect(_slugOf(_twin), _slugOf(_twinned));
      await rig.settings.noteShares();
      await rig.adds(_twinned);
      await rig.saves(_twinned, 'own');
      for (final add in [
        () => rig.adds(_twin),
        () => rig.repositories.upsert(_repository(_twin)),
      ]) {
        await expectLater(add(), throwsA(isA<StateError>()));
        expect(await rig.has(_twinned), 'own');
        expect(
          [for (final row in await rig.repositories.list(_nuvio)) row.url],
          [_twinned],
        );
      }

      // With the first one gone it is as good as any, and that one isn't then.
      await rig.removes(_twinned);
      await rig.adds(_twin);
      expect(await rig.has(_twin), null);
      await rig.saves(_twin, 'own');
      for (final back in [
        () => rig.writes(states: {_twinned: _active}),
        () => rig.repositories.setState(_nuvio, _twinned, _active),
      ]) {
        await expectLater(back(), throwsA(isA<StateError>()));
        expect(await rig.has(_twin), 'own');
      }
    });

    test('keeps what it has when its row is written anew', () async {
      await rig.updated();
      await rig.saves(_fork, 'own', scraper: 'c');
      await rig.repositories.upsert(_repository(_fork, name: 'Other name'));
      await rig.writes(states: {_fork: _active}, added: [_repository(_fork)]);
      expect(await rig.note(), {_first: null, _fork: null});
      expect(await rig.has(_fork), 'left');
      expect(await rig.has(_fork, 'c'), 'own');
    });
  });

  group('the rows v2 left', () {
    test('go once nobody shares them, and none while a set is open', () async {
      await rig.updated(scrapers: ['a', 'b', 'nobodys', 'a/b']);
      await rig.settings.settle({
        _first: ['a', 'b'],
      });
      await rig.removes(_first);
      expect(await rig.settings.dropUnshared(), isEmpty);
      expect(await rig.settings.openShares(), [_fork]);

      await rig.settings.settle({
        _fork: ['a', 'c'],
      });
      expect(await rig.settings.openShares(), isEmpty);
      final gone = await rig.settings.dropUnshared();
      expect(
        [for (final row in gone) row.key],
        ['nuvio/a/b', 'nuvio/b', 'nuvio/nobodys'],
      );
      expect(await rig.keys(), ['nuvio/a']);
      expect(await rig.settings.dropUnshared(), isEmpty);
    });

    test('stay while nobody who shared them was removed, those of nobody '
        'too', () async {
      await rig.updated(scrapers: ['a', 'nobodys']);
      await rig.settings.settle({
        _first: ['a'],
        _fork: ['b'],
      });
      expect(await rig.settings.dropUnshared(), isEmpty);
      await rig.adds(_later);
      await rig.removes(_later);
      expect(await rig.settings.dropUnshared(), isEmpty);

      await rig.removes(_fork);
      final gone = await rig.settings.dropUnshared();
      expect(gone, const [NuvioSettingsRow.shared('nobodys')]);
    });

    test('go once all lists are known, though the one that was removed is back '
        'by then', () async {
      await rig.updated();
      await rig.removes(_first);
      await rig.adds(_first);
      expect(await rig.settings.dropUnshared(), isEmpty);
      await rig.settings.settle({
        _fork: ['b'],
      });
      final gone = await rig.settings.dropUnshared();
      expect(gone, const [NuvioSettingsRow.shared('a')]);
    });

    test('of one that was removed before the note go too', () async {
      await rig.had(_first);
      await rig.had(_fork, state: _removed);
      await rig.left('a');
      await rig.left('b');
      await rig.settings.settle({
        _first: ['a'],
      });
      expect(await rig.settings.dropUnshared(), isEmpty, reason: 'open');
      await rig.settings.settle({
        _first: ['a'],
      });
      final gone = await rig.settings.dropUnshared();
      expect(gone, const [NuvioSettingsRow.shared('b')]);
    });

    test('of one that v3 had removed before an import brought them go '
        'too', () async {
      await rig.settings.noteShares();
      await rig.adds(_first);
      await rig.removes(_first);
      await rig.left('a');
      await shareNuvioRowsLate(rig.db, {_first});
      final gone = await rig.settings.dropUnshared();
      expect(gone, const [NuvioSettingsRow.shared('a')]);
    });

    test('and those of its own are all there is to be encrypted, in their '
        'order, or by the start of what they hold', () async {
      await rig.updated(scrapers: ['', 'a:c', 'b', 'b/c', '\u{1f511}']);
      await rig.adds(_later);
      await rig.saves(_later, '[own', scraper: '/x');
      await rig.data.setOwned('nuvio/b', '[left', owner: 'nuvio/b');
      for (final (key, owner) in [
        ('nuvio', 'nuvio'),
        ('nuvio0', 'nuvio0'),
        ('Nuvio/a', 'Nuvio/a'),
        ('nuvio.x:a', 'nuvio.x'),
        ('nuvio:a', 'nuvio'),
      ]) {
        await rig.data.setOwned(key, '[of a plugin', owner: owner);
      }
      final own = NuvioSettingsRow.own(_slugOf(_later), '/x');
      expect(await rig.settings.rows(), [
        own,
        const NuvioSettingsRow.shared(''),
        const NuvioSettingsRow.shared('a:c'),
        const NuvioSettingsRow.shared('b'),
        const NuvioSettingsRow.shared('b/c'),
        const NuvioSettingsRow.shared('\u{1f511}'),
      ]);
      expect(await rig.settings.rows(startingWith: '['), [
        own,
        const NuvioSettingsRow.shared('b'),
      ]);
      expect(await rig.settings.rows(startingWith: '[left!'), isEmpty);

      // It knows of what was called before it.
      final writing = rig.saves(_later, null, scraper: '/x');
      expect(await rig.settings.rows(startingWith: '['), hasLength(1));
      await writing;
    });

    test('are written over where they are, and never made again', () async {
      await rig.updated();
      const old = NuvioSettingsRow.shared('a');
      await rig.settings.rewrite(old, (value) => '$value, encrypted');
      expect(await rig.has(_first), 'left, encrypted');
      await rig.saves(_first, null);
      await rig.settings.rewrite(old, (value) => fail('there is none'));
      expect(await rig.keys(), isEmpty);
    });
  });

  group('a set', () {
    test('is fixed once, of those that are open', () async {
      await rig.updated();
      await rig.settings.settle({
        _first: ['a', 'x' * (ExtensionIds.longestNuvioScraperId + 1)],
        _later: ['a'],
      });
      await rig.settings.settle({
        _first: ['a', 'b'],
        _fork: const [],
      });
      expect(await rig.note(), {
        _first: ['a'],
        _fork: isEmpty,
      });
      expect(await rig.has(_later), isNull);
    });

    test('that is long is written down on a worker, to the same '
        'letter', () async {
      var workers = 0;
      Future<R> counted<R>(FutureOr<R> Function() work) {
        workers++;
        return Isolate.run(work);
      }

      final long = _Rig(rig.db, runInWorker: counted);
      // 18,000 letters are for a worker, and 12,000 are not.
      final ids = [for (var i = 0; i < 1200; i++) 'scraper-${1000000 + i}'];
      await long.updated(scrapers: [ids.last]);
      await long.settings.settle({_first: ids.take(800), _fork: ids});
      expect(workers, 1);
      expect(await long.note(), {_first: ids.take(800).toList(), _fork: ids});
      expect(await long.has(_first, ids.last), isNull);
      expect(await long.has(_fork, ids.last), 'left');
    });
  });

  // Of these rows SQLite leaves no copy in the unused space of a page. It can,
  // of others: `NuvioSettingsStore.dropReplaced`.
  test(
    'what was replaced, deleted or removed with its repository is '
    'overwritten where it lay, and out of the log after the cleaning',
    () async {
      final dir = Directory.systemTemp.createTempSync('sky_data_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, kDatabaseFileName));
      final db = AppDatabase.open(file);
      addTearDown(db.close);
      final rig = _Rig(db);

      // Some take pages of their own, which are freed as a whole.
      String text(String what, int i) =>
          '<$what-$i>${'x' * (i.isEven ? 40 : 9000)}';
      final ids = [for (var i = 0; i < 60; i++) 'scraper$i'];
      await rig.had(_first);
      for (final (i, id) in ids.indexed) {
        await rig.left(id, text('old', i));
      }
      await rig.settings.noteShares();
      await rig.adds(_later);
      for (final (i, id) in ids.indexed) {
        await rig.saves(_later, text('own', i), scraper: id);
        await rig.saves(
          _first,
          i % 3 == 0 ? null : text('new', i),
          scraper: id,
        );
      }
      await rig.settings.dropReplaced();
      bool isOnDisk(String what) {
        final text = [
          for (final end in ['', '-wal'])
            if (File('${file.path}$end') case final part when part.existsSync())
              latin1.decode(part.readAsBytesSync()),
        ].join();
        return [
          for (var i = 0; i < ids.length; i++) text.contains('<$what-$i>'),
        ].contains(true);
      }

      expect(isOnDisk('old'), isFalse);
      expect(isOnDisk('own'), isTrue, reason: 'it is what is looked for');
      expect(isOnDisk('new'), isTrue);

      await rig.removes(_later);
      await rig.settings.dropReplaced();
      expect(isOnDisk('own'), isFalse);
      expect(isOnDisk('new'), isTrue);

      await rig.removes(_first);
      expect(await rig.settings.dropUnshared(), hasLength(40));
      await rig.settings.dropReplaced();
      expect(isOnDisk('new'), isFalse);
    },
  );
}
