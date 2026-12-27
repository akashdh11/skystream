// Plan 2J's final review, M4: the `load` rows SkyStream's and CloudStream's
// joins keep of their own, by one rule (JoinLoadRows; plan 2J-5, Ruling
// 2J-23's M10, Ruling 2J-25's C-M6, Ruling 2J-39 (2)). Each join's own tests
// run the rule end to end; these run it alone.
// - An enabled row a read left out gets a `load` row in the join's words,
//   unless it has one in any words; a plugin the read registered loses one in
//   those words, and keeps one in other words, a runtime's.
// - Each read's writes run after the last's, the first once the replaced
//   join's detach is done, whether or not that failed.
// - A step that fails is warned of by its line and the error's type alone,
//   and the next goes on; nothing is written or warned of once it is closed.
//
// The store is the real one over an in-memory database, which a test can make
// fail or hold.
import 'dart:async' show Completer;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionFailureKinds,
        ExtensionFailureRecord,
        ExtensionFailureStore;
import 'package:skystream/app/extensions/runtime_join.dart';

const _a = ExtensionId(ExtensionSystem.skystream, 'com.test.a');
const _b = ExtensionId(ExtensionSystem.skystream, 'com.test.b');
const _c = ExtensionId(ExtensionSystem.skystream, 'com.test.c');

/// The failure store over a database of its own, whose lists a test can fail
/// and whose writes it can fail, for a plugin, or hold.
final class _Store extends ExtensionFailureStore {
  _Store(super.db);

  /// When set, each [list] fails with it.
  Object? listError;

  /// The plugins whose [record] and [clear] fail.
  final failing = <ExtensionId>{};

  /// While set, each [record] waits for it before it writes.
  Completer<void>? holdRecords;

  /// How many [record]s wait for [holdRecords].
  int recordsWaiting = 0;

  @override
  Future<List<ExtensionFailureRecord>> list({ExtensionSystem? system}) async {
    if (listError case final error?) throw error;
    return super.list(system: system);
  }

  @override
  Future<void> record(
    ExtensionId id,
    String kind,
    String message, {
    String? appVersion,
    bool ifNone = false,
  }) async {
    if (holdRecords case final hold?) {
      recordsWaiting++;
      await hold.future;
      recordsWaiting--;
    }
    if (failing.contains(id)) throw StateError('the disk is full');
    await super.record(
      id,
      kind,
      message,
      appVersion: appVersion,
      ifNone: ifNone,
    );
  }

  @override
  Future<void> clear(ExtensionId id, {String? kind}) async {
    if (failing.contains(id)) throw StateError('the disk is full');
    await super.clear(id, kind: kind);
  }
}

/// A store over a database of its own, closed after the test.
_Store _store() {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  return _Store(db);
}

/// [store]'s `load` rows, each as its message, by plugin.
Future<Map<ExtensionId, String>> _loadRows(_Store store) async => {
  for (final row in await store.list(system: ExtensionSystem.skystream))
    if (row.kind == ExtensionFailureKinds.load) row.id: row.message,
};

/// The rows of [store], their warnings in [log] as `(line, warning)`, after
/// [after].
JoinLoadRows _rows(
  _Store store, {
  List<(String, bool)>? log,
  Future<void>? after,
}) => JoinLoadRows(
  ExtensionSystem.skystream,
  failures: () => store,
  log: (line, {warning = false}) => log?.add((line, warning)),
  lines: (
    readFailed: 'the rows were not read',
    notWritten: (id) => 'the row of ${id.label} was not written',
    notCleared: (id) => 'the row of ${id.label} was not cleared',
  ),
  after: after,
);

void main() {
  const theirs = 'the pool says its load threw';
  // An earlier version wrote the words alone.
  const before = JoinLoadRows.detailsUnreadable;
  const ours = 'unexpected: [badDownload] $before';

  test("an enabled row the read left out gets a load row in the join's "
      'words, unless it has one; a plugin it registered loses one in those '
      'words, and keeps one in other words', () async {
    expect(before, 'its details could not be read');
    final store = _store();
    await store.record(_b, ExtensionFailureKinds.load, theirs);
    await store.record(_c, ExtensionFailureKinds.load, before);
    final rows = _rows(store);

    final read = await rows.keep([_a, _b], {_c});
    expect(await _loadRows(store), {_a: ours, _b: theirs});
    expect(read, {_b: theirs, _c: before}, reason: 'their words, as read');

    await rows.keep(const [], {_a, _b});
    expect(await _loadRows(store), {_b: theirs}, reason: "theirs stays");
  });

  test('a read with nothing to keep reads nothing, and gives null', () async {
    final store = _store()..listError = StateError('not to be read');
    final log = <(String, bool)>[];
    expect(await _rows(store, log: log).keep(const [], const {}), isNull);
    expect(log, isEmpty);
  });

  test("each read's writes run after the last read's, the first once the "
      "replaced join's detach is done, failed or not", () async {
    final store = _store();
    final detach = Completer<void>();
    final rows = _rows(store, after: detach.future);
    rows.queue(() => rows.keep([_a], const {}));
    await pumpEventQueue();
    expect(await _loadRows(store), isEmpty, reason: 'it waits for the detach');
    detach.completeError(StateError('the replaced join failed'));
    await rows.written;
    expect(await _loadRows(store), {_a: ours});

    // The second read's clear waits for the first read's write.
    final hold = store.holdRecords = Completer<void>();
    rows
      ..queue(() => rows.keep([_b], const {}))
      ..queue(() => rows.keep(const [], {_b}));
    await pumpEventQueue();
    expect(store.recordsWaiting, 1);
    store.holdRecords = null;
    hold.complete();
    await rows.written;
    expect(await _loadRows(store), {_a: ours}, reason: 'written, then cleared');
  });

  test("a step that fails is warned of by its line and the error's type, and "
      'the next goes on; a read that fails gives null', () async {
    final store = _store();
    await store.record(_c, ExtensionFailureKinds.load, ours);
    final log = <(String, bool)>[];
    final rows = _rows(store, log: log);

    store.listError = StateError('the database is closed');
    expect(await rows.keep([_a], const {}), isNull);
    expect(log, [('the rows were not read (StateError)', true)]);
    store.listError = null;

    store.failing.addAll([_a, _c]);
    await rows.keep([_a, _b], {_c});
    expect(log.skip(1), [
      ('the row of skystream:com.test.a was not written (StateError)', true),
      ('the row of skystream:com.test.c was not cleared (StateError)', true),
    ]);
    expect(await _loadRows(store), {_b: ours, _c: ours});
  });

  test('once closed, it writes nothing and warns of nothing, even a read '
      'already under way', () async {
    final store = _store();
    final log = <(String, bool)>[];
    final closed = _rows(store, log: log)..close();
    expect(await closed.keep([_a], const {}), isNull);

    final rows = _rows(store, log: log);
    final hold = store.holdRecords = Completer<void>();
    store.failing.add(_a);
    final keeping = rows.keep([_a, _b], const {});
    await pumpEventQueue();
    expect(store.recordsWaiting, 1);
    rows.close();
    store.holdRecords = null;
    hold.complete();
    expect(await keeping, isNull);
    expect(await _loadRows(store), isEmpty, reason: '_b is never written');
    expect(log, isEmpty, reason: "_a's failure is not told");
  });
}
