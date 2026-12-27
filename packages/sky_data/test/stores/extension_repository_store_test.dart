import 'package:drift/drift.dart' show ApplyInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

import '../support/select_log.dart';

ExtensionRepository repo(
  String url, {
  ExtensionSystem system = ExtensionSystem.skystream,
  int position = 0,
  int added = 1000,
  String state = ExtensionRepository.activeState,
}) => ExtensionRepository(
  system: system,
  url: url,
  kind: ExtensionRepository.repositoryKind,
  state: state,
  position: position,
  enabled: true,
  addedAt: DateTime.fromMillisecondsSinceEpoch(added, isUtc: true),
);

void main() {
  late AppDatabase db;
  late ExtensionRepositoryStore store;
  setUp(() {
    db = AppDatabase.memory();
    store = ExtensionRepositoryStore(db);
  });
  tearDown(() => db.close());

  const a = 'https://a.invalid/r.json';
  const b = 'https://b.invalid/r.json';
  const c = 'https://c.invalid/r.json';

  test('round trips every field', () async {
    final full = ExtensionRepository(
      system: ExtensionSystem.stremio,
      url: a,
      kind: ExtensionRepository.addonKind,
      state: ExtensionRepository.removedState,
      name: 'Name',
      position: 3,
      enabled: false,
      addedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      lastCheckedAt: DateTime.fromMillisecondsSinceEpoch(2, isUtc: true),
      lastUpdatedAt: DateTime.fromMillisecondsSinceEpoch(3, isUtc: true),
      lastError: 'boom',
      etag: 'e1',
    );
    await store.upsert(full);
    expect(await store.list(ExtensionSystem.stremio), [full]);
    expect(
      full.hashCode,
      (await store.list(ExtensionSystem.stremio)).single.hashCode,
    );
  });

  test('list orders by position then added time', () async {
    await store.upsert(repo(a, position: 1, added: 1));
    await store.upsert(repo(b, position: 0, added: 5));
    await store.upsert(repo(c, position: 0, added: 2));
    final urls = (await store.list(ExtensionSystem.skystream))
        .map((r) => r.url);
    expect(urls, [c, b, a]);
  });

  test('reorder sets positions and leaves other systems alone', () async {
    await store.upsert(repo(a));
    await store.upsert(repo(b));
    await store.upsert(repo(c));
    await store.upsert(repo(a, system: ExtensionSystem.nuvio, position: 7));
    await store.reorder(ExtensionSystem.skystream, [c, a, b]);
    final mine = await store.list(ExtensionSystem.skystream);
    expect(mine.map((r) => r.url), [c, a, b]);
    expect(mine.map((r) => r.position), [0, 1, 2]);
    expect((await store.list(ExtensionSystem.nuvio)).single.position, 7);
  });

  test('recordCheck with an error keeps listing and etag, redacted', () async {
    await store.upsert(repo(a));
    final at = DateTime.fromMillisecondsSinceEpoch(50, isUtc: true);
    final up = DateTime.fromMillisecondsSinceEpoch(60, isUtc: true);
    await store.recordCheck(
      ExtensionSystem.skystream,
      a,
      at: at,
      etag: 'e1',
      listingJson: '{"x":1}',
      updatedAt: up,
    );
    await store.recordCheck(
      ExtensionSystem.skystream,
      a,
      at: at.add(const Duration(seconds: 1)),
      error: 'failed https://h.invalid/KEY/manifest.json now',
    );
    final r = (await store.list(ExtensionSystem.skystream)).single;
    expect(r.etag, 'e1');
    expect(r.lastUpdatedAt, up);
    expect(r.lastCheckedAt, at.add(const Duration(seconds: 1)));
    expect(r.lastError, contains('h.invalid'));
    expect(r.lastError, isNot(contains('KEY')));
    expect(await store.listing(ExtensionSystem.skystream, a), '{"x":1}');
  });

  test('recordCheck does not split a surrogate pair at the cut', () async {
    await store.upsert(repo(a));
    await store.recordCheck(
      ExtensionSystem.skystream,
      a,
      at: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      error: 'a' * 499 + '\u{1F600}',
    );
    final e = (await store.list(ExtensionSystem.skystream)).single.lastError!;
    expect(e, isNot(contains('\uFFFD')));
    expect(e.length, 499);
  });

  test('recordCheck cuts a long error to 500 characters', () async {
    await store.upsert(repo(a));
    await store.recordCheck(
      ExtensionSystem.skystream,
      a,
      at: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      error: 'x' * 900,
    );
    expect(
      (await store.list(ExtensionSystem.skystream)).single.lastError,
      hasLength(500),
    );
  });

  test(
    'recordCheck without an error clears it and stores the listing',
    () async {
      await store.upsert(repo(a));
      final at = DateTime.fromMillisecondsSinceEpoch(50, isUtc: true);
      await store.recordCheck(
        ExtensionSystem.skystream,
        a,
        at: at,
        error: 'bad',
      );
      expect(await store.listing(ExtensionSystem.skystream, a), isNull);
      await store.recordCheck(
        ExtensionSystem.skystream,
        a,
        at: at,
        etag: 'e2',
        listingJson: '[]',
        updatedAt: at,
      );
      final r = (await store.list(ExtensionSystem.skystream)).single;
      expect(r.lastError, isNull);
      expect(r.etag, 'e2');
      expect(await store.listing(ExtensionSystem.skystream, a), '[]');
      expect(await store.listing(ExtensionSystem.skystream, 'nope'), isNull);
    },
  );

  test(
    'recordCheck writes a name without an error, and not with one',
    () async {
      await store.upsert(repo(a));
      final at = DateTime.fromMillisecondsSinceEpoch(50, isUtc: true);
      await store.recordCheck(
        ExtensionSystem.skystream,
        a,
        at: at,
        name: 'Fetched',
      );
      expect(
        (await store.list(ExtensionSystem.skystream)).single.name,
        'Fetched',
      );

      await store.recordCheck(
        ExtensionSystem.skystream,
        a,
        at: at,
        error: 'down',
        name: 'Not this one',
      );
      var r = (await store.list(ExtensionSystem.skystream)).single;
      expect([r.name, r.lastError], ['Fetched', 'down']);

      // A check that gives no name, as a 304 gives none, keeps it.
      await store.recordCheck(ExtensionSystem.skystream, a, at: at);
      r = (await store.list(ExtensionSystem.skystream)).single;
      expect([r.name, r.lastError], ['Fetched', null]);
    },
  );

  test('upsert keeps the stored listing', () async {
    await store.upsert(repo(a));
    await store.recordCheck(
      ExtensionSystem.skystream,
      a,
      at: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      listingJson: '[1]',
    );
    await store.upsert(repo(a, position: 4));
    expect(await store.listing(ExtensionSystem.skystream, a), '[1]');
  });

  test('watch emits after each write', () async {
    final seen = <List<String>>[];
    final sub = store
        .watch(ExtensionSystem.skystream)
        .listen((l) => seen.add([for (final r in l) r.url]));
    await pumpEventQueue();
    await store.upsert(repo(a));
    await pumpEventQueue();
    await store.upsert(repo(b, position: 1));
    await pumpEventQueue();
    await store.remove(ExtensionSystem.skystream, a);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, <List<String>>[
      [],
      [a],
      [a, b],
      [b],
    ]);
  });

  test(
    'setState keeps the row; setEnabled; remove; systems isolated',
    () async {
      await store.upsert(repo(a));
      await store.upsert(repo(a, system: ExtensionSystem.nuvio));
      await store.setState(
        ExtensionSystem.skystream,
        a,
        ExtensionRepository.removedState,
      );
      await store.setEnabled(ExtensionSystem.skystream, a, false);
      final mine = (await store.list(ExtensionSystem.skystream)).single;
      expect(mine.state, ExtensionRepository.removedState);
      expect(mine.enabled, isFalse);
      final other = (await store.list(ExtensionSystem.nuvio)).single;
      expect(other.state, ExtensionRepository.activeState);
      expect(other.enabled, isTrue);
      await store.remove(ExtensionSystem.skystream, a);
      expect(await store.list(ExtensionSystem.skystream), isEmpty);
      expect(await store.list(ExtensionSystem.nuvio), hasLength(1));
    },
  );

  test('remove takes the failures of the add-on the row is, and no '
      "other's", () async {
    final failures = ExtensionFailureStore(db);
    Future<bool> has(ExtensionId id) =>
        failures.has(id, kind: ExtensionFailureKinds.load);
    const addon = ExtensionId(ExtensionSystem.stremio, a);
    const other = ExtensionId(ExtensionSystem.stremio, b);
    const elsewhere = ExtensionId(ExtensionSystem.nuvio, a);
    await store.upsert(repo(a, system: ExtensionSystem.stremio));
    await store.upsert(repo(b, system: ExtensionSystem.stremio));
    for (final id in [addon, other, elsewhere]) {
      await failures.record(id, ExtensionFailureKinds.load, 'x');
    }

    await store.remove(ExtensionSystem.stremio, a);

    expect(
      [await has(addon), await has(other), await has(elsewhere)],
      [false, true, true],
    );
    await store.remove(ExtensionSystem.stremio, a);
    expect(await store.list(ExtensionSystem.stremio), hasLength(1));
  });

  test('a 304-style check keeps listing, etag and updated time', () async {
    await store.upsert(repo(a));
    final t1 = DateTime.fromMillisecondsSinceEpoch(10, isUtc: true);
    final t2 = DateTime.fromMillisecondsSinceEpoch(20, isUtc: true);
    await store.recordCheck(
      ExtensionSystem.skystream,
      a,
      at: t1,
      etag: 'e1',
      listingJson: '[1]',
      updatedAt: t1,
    );
    await store.recordCheck(ExtensionSystem.skystream, a, at: t1, error: 'x');
    await store.recordCheck(ExtensionSystem.skystream, a, at: t2);
    final r = (await store.list(ExtensionSystem.skystream)).single;
    expect(r.etag, 'e1');
    expect(r.lastUpdatedAt, t1);
    expect(r.lastCheckedAt, t2);
    expect(r.lastError, isNull);
    expect(await store.listing(ExtensionSystem.skystream, a), '[1]');
  });

  test('writes to an absent row are silent no-ops', () async {
    final at = DateTime.fromMillisecondsSinceEpoch(1, isUtc: true);
    await store.recordCheck(ExtensionSystem.skystream, a, at: at, error: 'e');
    await store.setState(ExtensionSystem.skystream, a, 'removed');
    await store.setEnabled(ExtensionSystem.skystream, a, false);
    expect(await store.list(ExtensionSystem.skystream), isEmpty);
  });

  test('upsert redacts lastError', () async {
    await store.upsert(
      ExtensionRepository(
        system: ExtensionSystem.skystream,
        url: a,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
        lastError: 'bad https://h.invalid/KEY/manifest.json',
      ),
    );
    final r = (await store.list(ExtensionSystem.skystream)).single;
    expect(r.lastError, contains('h.invalid'));
    expect(r.lastError, isNot(contains('KEY')));
  });

  test('list and watch do not read the listing', () async {
    final log = SelectLog();
    final database = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(database.close);
    final s = ExtensionRepositoryStore(database);
    await s.upsert(repo(a));
    await s.recordCheck(
      ExtensionSystem.skystream,
      a,
      at: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      listingJson: 'x' * (1 << 20),
    );
    log.statements.clear();
    expect(await s.list(ExtensionSystem.skystream), hasLength(1));
    expect((await s.watch(ExtensionSystem.skystream).first).single.url, a);
    expect(log.statements, isNotEmpty);
    for (final sql in log.statements) {
      expect(sql, isNot(contains('listing_json')));
      // drift's plain select is `SELECT *`, which reads every column and
      // names none: a statement with `*` would pass the line above.
      expect(sql, isNot(contains('*')), reason: 'SELECT * reads every column');
    }
    expect((await s.listing(ExtensionSystem.skystream, a))!.length, 1 << 20);
  });

  group('withListings', () {
    test('pairs each row with its listing, in list order', () async {
      await store.upsert(repo(a, position: 1, added: 1));
      await store.upsert(repo(b, position: 0, added: 5));
      await store.upsert(repo(c, position: 0, added: 2));
      await store.upsert(repo(a, system: ExtensionSystem.nuvio));
      final t = DateTime.fromMillisecondsSinceEpoch(9, isUtc: true);
      await store.recordCheck(
        ExtensionSystem.skystream,
        b,
        at: t,
        listingJson: '{"b":1}',
      );
      await store.recordCheck(
        ExtensionSystem.skystream,
        a,
        at: t,
        listingJson: '{"a":1}',
      );
      final rows = await store.withListings(ExtensionSystem.skystream);
      expect(rows.map((r) => r.row.url), [c, b, a]);
      expect(rows.map((r) => r.listingJson), [null, '{"b":1}', '{"a":1}']);
      expect(
        rows.map((r) => r.row),
        (await store.list(ExtensionSystem.skystream)).map(
          (r) => isA<ExtensionRepository>().having((x) => x.url, 'url', r.url),
        ),
      );
    });

    test('maps each row as list does', () async {
      await store.upsert(repo(a, position: 2));
      final listed = await store.list(ExtensionSystem.skystream);
      final rows = await store.withListings(ExtensionSystem.skystream);
      expect([for (final r in rows) r.row], listed);
    });

    test('withListing is one row with its own listing, in one query', () async {
      final log = SelectLog();
      final database = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(database.close);
      final s = ExtensionRepositoryStore(database);
      final at = DateTime.fromMillisecondsSinceEpoch(9, isUtc: true);
      await s.upsert(repo(a));
      await s.upsert(repo(b, position: 1));
      await s.upsert(repo(a, system: ExtensionSystem.nuvio));
      for (final (system, url, listing) in [
        (ExtensionSystem.skystream, a, '{"a":1}'),
        (ExtensionSystem.nuvio, a, '{"n":1}'),
      ]) {
        await s.recordCheck(
          system,
          url,
          at: at,
          listingJson: listing,
          updatedAt: at,
        );
      }
      final listed = await s.list(ExtensionSystem.skystream);
      log.statements.clear();
      expect(await s.withListing(ExtensionSystem.skystream, a), (
        row: listed.first,
        listingJson: '{"a":1}',
      ));
      expect(log.statements, hasLength(1));
      expect(await s.withListing(ExtensionSystem.skystream, b), (
        row: listed.last,
        listingJson: null,
      ));
      expect(await s.withListing(ExtensionSystem.stremio, a), isNull);
    });

    test('is one query, and an empty system is empty', () async {
      final log = SelectLog();
      final database = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(database.close);
      final s = ExtensionRepositoryStore(database);
      await s.upsert(repo(a));
      await s.upsert(repo(b, position: 1));
      log.statements.clear();
      expect(await s.withListings(ExtensionSystem.skystream), hasLength(2));
      expect(log.statements, hasLength(1));
      expect(log.statements.single, contains('listing_json'));
      expect(await s.withListings(ExtensionSystem.nuvio), isEmpty);
    });
  });
}
