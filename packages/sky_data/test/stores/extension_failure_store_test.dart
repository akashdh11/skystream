import 'package:drift/drift.dart' show ApplyInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

import '../support/select_log.dart';

void main() {
  late AppDatabase db;
  late ExtensionFailureStore store;
  var now = DateTime.fromMillisecondsSinceEpoch(5000, isUtc: true);
  setUp(() {
    now = DateTime.fromMillisecondsSinceEpoch(5000, isUtc: true);
    db = AppDatabase.memory();
    store = ExtensionFailureStore(db, clock: () => now);
  });
  tearDown(() => db.close());

  const sky = ExtensionId(ExtensionSystem.skystream, 'com.a');
  const cs = ExtensionId(ExtensionSystem.cloudstream, 'cs.a');

  test('records and lists a failure', () async {
    await store.record(sky, ExtensionFailureKinds.load, 'boom');
    final r = (await store.list()).single;
    expect(r.id, sky);
    expect(r.kind, 'load');
    expect(r.message, 'boom');
    expect(r.failedAt, now);
    expect(r.failedAt.isUtc, isTrue);
    expect(r.attempts, 1);
    expect(r.appVersion, isNull);
    expect(r, (await store.list()).single);
    expect(r.hashCode, (await store.list()).single.hashCode);
  });

  test('a repeat of a kind counts and updates', () async {
    await store.record(sky, 'load', 'one', appVersion: '1.0');
    now = DateTime.fromMillisecondsSinceEpoch(9000, isUtc: true);
    await store.record(sky, 'load', 'two', appVersion: '1.1');
    await store.record(sky, 'install', 'other');
    final all = await store.list();
    expect(all, hasLength(2));
    final load = all.firstWhere((r) => r.kind == 'load');
    expect(load.attempts, 2);
    expect(load.message, 'two');
    expect(load.appVersion, '1.1');
    expect(load.failedAt.millisecondsSinceEpoch, 9000);
    expect(all.firstWhere((r) => r.kind == 'install').attempts, 1);
  });

  test('a load that fails after the switch, or the uninstall, leaves no '
      'row; what else fails does', () async {
    const nuvio = ExtensionId(ExtensionSystem.nuvio, 'nv.a');
    final plugins = ExtensionPluginStore(db);
    Future<List<ExtensionId>> failedNow() async {
      for (final id in [sky, cs, nuvio]) {
        await store.record(id, ExtensionFailureKinds.load, 'too late');
        await store.record(id, ExtensionFailureKinds.update, 'no answer');
      }
      final rows = await store.list();
      expect(
        rows.where((row) => row.kind == ExtensionFailureKinds.update),
        hasLength(3),
      );
      await store.clear(sky, kind: ExtensionFailureKinds.load);
      await store.clear(cs, kind: ExtensionFailureKinds.load);
      await store.clear(nuvio, kind: ExtensionFailureKinds.load);
      return [
        for (final row in rows)
          if (row.kind == ExtensionFailureKinds.load) row.id,
      ]..sort((a, b) => a.id.compareTo(b.id));
    }

    expect(await failedNow(), [sky, cs, nuvio], reason: 'no row says no');

    for (final id in [sky, cs]) {
      await plugins.setInstalled(id, version: '1');
    }
    await plugins.setEnabled(nuvio, true);
    expect(await failedNow(), [sky, cs, nuvio], reason: 'installed and on');

    for (final id in [sky, cs, nuvio]) {
      await plugins.setEnabled(id, false);
    }
    expect(await failedNow(), isEmpty, reason: 'off');

    for (final id in [sky, cs, nuvio]) {
      await plugins.setEnabled(id, true);
    }
    await plugins.setUninstalled(sky);
    await plugins.setUninstalled(cs);
    expect(await failedNow(), [nuvio], reason: 'a scraper is never installed');
  });

  test("a removed Nuvio repository takes its scrapers' failures along, and a "
      'load that ends after that leaves none', () async {
    const url = 'https://one.test/manifest.json';
    const other = 'https://two.test/manifest.json';
    final repositories = ExtensionRepositoryStore(db);
    for (final at in [url, other]) {
      await repositories.upsert(
        ExtensionRepository(
          system: ExtensionSystem.nuvio,
          url: at,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: now,
        ),
      );
    }
    final gone = ExtensionIds.nuvio(url, 'a/b');
    final stays = ExtensionIds.nuvio(other, 'a/b');
    Future<Set<ExtensionId>> failed() async => {
      for (final row in await store.list()) row.id,
    };
    for (final id in [gone, stays, sky]) {
      await store.record(id, ExtensionFailureKinds.load, 'boom');
    }

    await repositories.setState(
      ExtensionSystem.nuvio,
      url,
      ExtensionRepository.removedState,
    );
    expect(await failed(), {stays, sky});
    await store.record(gone, ExtensionFailureKinds.load, 'too late');
    expect(await failed(), {stays, sky});

    await repositories.setState(
      ExtensionSystem.nuvio,
      url,
      ExtensionRepository.activeState,
    );
    await store.record(gone, ExtensionFailureKinds.load, 'again');
    expect(await failed(), {gone, stays, sky}, reason: 'it is back');

    await repositories.remove(ExtensionSystem.nuvio, url);
    expect(await failed(), {stays, sky});
  });

  test(
    'a failure for one that has none leaves the one that is there',
    () async {
      expect(await store.has(sky, kind: 'load'), isFalse);
      await store.record(sky, 'load', 'one', ifNone: true);
      expect(await store.has(sky, kind: 'load'), isTrue);
      expect(await store.has(sky, kind: 'update'), isFalse);
      expect(await store.has(cs, kind: 'load'), isFalse);
      await store.record(sky, 'load', 'two', ifNone: true);
      final row = (await store.list()).single;
      expect((row.message, row.attempts), ('one', 1));
    },
  );

  test('app version is kept', () async {
    await store.record(sky, 'load', 'x', appVersion: '2.3.4');
    expect((await store.list()).single.appVersion, '2.3.4');
  });

  test('a message keeps no key or token', () async {
    await store.record(
      sky,
      'network',
      'GET https://x.invalid/a/SECRETKEY/m.json?token=abc123 failed',
    );
    final m = (await store.list()).single.message;
    expect(m, isNot(contains('SECRETKEY')));
    expect(m, isNot(contains('abc123')));
  });

  test('a long message is cut to 500 characters', () async {
    await store.record(sky, 'error', 'a' * 600);
    expect((await store.list()).single.message, hasLength(500));
  });

  test('cancelled is refused', () async {
    await expectLater(store.record(sky, 'cancelled', 'x'), throwsArgumentError);
    expect(await store.list(), isEmpty);
  });

  test('list filters by system and orders newest first', () async {
    await store.record(sky, 'load', 'old');
    now = DateTime.fromMillisecondsSinceEpoch(6000, isUtc: true);
    await store.record(cs, 'load', 'new');
    expect((await store.list()).map((r) => r.message), ['new', 'old']);
    expect(
      (await store.list(system: ExtensionSystem.skystream)).single.message,
      'old',
    );
  });

  test('a row of an unknown system is not listed', () async {
    await store.record(sky, 'load', 'known');
    await db.customStatement(
      'INSERT INTO extension_failures '
      '(system, package_name, kind, message, failed_at_ms, attempts) '
      "VALUES ('future_system', 'p', 'load', 'm', 1, 1)",
    );
    expect((await store.list()).single.message, 'known');
    expect(await store.watchCount().first, 1);
  });

  test('clear by kind and whole, leaving others', () async {
    await store.record(sky, 'load', 'a');
    await store.record(sky, 'install', 'b');
    await store.record(cs, 'load', 'c');
    await store.clear(sky, kind: 'load');
    expect(
      (await store.list()).map((r) => r.message),
      unorderedEquals(['b', 'c']),
    );
    await store.clear(sky);
    expect((await store.list()).single.id, cs);
    await store.clear(const ExtensionId(ExtensionSystem.nuvio, 'none'));
    expect(await store.list(), hasLength(1));
  });

  test('clearSystem removes one system only', () async {
    await store.record(sky, 'load', 'a');
    await store.record(cs, 'load', 'c');
    await store.clearSystem(ExtensionSystem.skystream);
    expect((await store.list()).single.id, cs);
  });

  test('watchCount follows writes', () async {
    final seen = <int>[];
    final sub = store.watchCount().listen(seen.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    await store.record(sky, 'load', 'a');
    await pumpEventQueue();
    await store.record(sky, 'load', 'again');
    await pumpEventQueue();
    await store.record(cs, 'load', 'b');
    await pumpEventQueue();
    await store.clear(sky);
    await pumpEventQueue();
    expect(seen.first, 0);
    expect(seen.last, 1);
    expect(seen, containsAllInOrder([0, 1, 2, 1]));
  });

  test('a cut does not split a surrogate pair', () async {
    await store.record(sky, 'error', 'a' * 499 + '\u{1F600}');
    final m = (await store.list()).single.message;
    expect(m, isNot(contains('\uFFFD')));
    expect(m.length, 499);
  });

  test('a bare token= is redacted', () async {
    await store.record(sky, 'error', 'failed token=abc123 twice');
    expect((await store.list()).single.message, isNot(contains('abc123')));
  });

  test('five racing records of one kind count five', () async {
    await Future.wait([
      for (var i = 0; i < 5; i++) store.record(sky, 'load', 'm$i'),
    ]);
    final r = (await store.list()).single;
    expect(r.attempts, 5);
  });

  test('clear of an id removes every kind and only that system', () async {
    const sameName = ExtensionId(ExtensionSystem.nuvio, 'com.a');
    await store.record(sky, 'load', 'a');
    await store.record(sky, 'install', 'b');
    await store.record(sameName, 'load', 'c');
    await store.clear(sky);
    expect((await store.list()).single.id, sameName);
  });

  group('watch', () {
    Future<List<List<ExtensionFailureRecord>>> heard(
      Future<void> Function() writes,
    ) async {
      final given = <List<ExtensionFailureRecord>>[];
      final listener = store
          .watch(system: ExtensionSystem.skystream)
          .listen(given.add);
      await pumpEventQueue();
      expect(given, hasLength(1), reason: 'the rows as they are');
      given.clear();
      await writes();
      await pumpEventQueue();
      await listener.cancel();
      return given;
    }

    test('tells of a commit of many rows once', () async {
      final given = await heard(
        () => ExtensionCatalogStore(db).apply(
          ExtensionCatalogWrite(
            system: ExtensionSystem.skystream,
            at: now,
            failures: [
              for (var i = 0; i < 20; i++)
                ExtensionFailureWrite(
                  id: ExtensionId(ExtensionSystem.skystream, 'com.p$i'),
                  kind: ExtensionFailureKinds.update,
                  message: 'it failed',
                ),
            ],
          ),
        ),
      );
      expect(given.single, hasLength(20));
    });

    test("gives its own system's rows alone, and nothing when another "
        "system's change", () async {
      expect(await heard(() => store.record(cs, 'load', 'boom')), isEmpty);
      final given = await heard(() => store.record(sky, 'load', 'boom'));
      expect([for (final row in given.single) row.id], [sky]);
    });

    test('tells of a repeat, whose count moved, and of a clear', () async {
      await store.record(sky, 'load', 'boom');
      final again = await heard(() => store.record(sky, 'load', 'boom'));
      expect(again.single.single.attempts, 2);
      expect((await heard(() => store.clear(sky))).single, isEmpty);
    });
  });

  test('list and watchCount never select *', () async {
    final log = SelectLog();
    final database = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(database.close);
    final s = ExtensionFailureStore(database, clock: () => now);
    await s.record(sky, 'load', 'a');
    log.statements.clear();
    expect(await s.list(), hasLength(1));
    expect(await s.list(system: ExtensionSystem.skystream), hasLength(1));
    expect(await s.watchCount().first, 1);
    expect(log.statements, isNotEmpty);
    for (final sql in log.statements) {
      if (sql.contains('COUNT(*)')) continue;
      expect(sql, isNot(contains('*')), reason: 'SELECT * reads every column');
    }
  });
}
