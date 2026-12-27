import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, TransactionExecutor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

import '../support/select_log.dart';

/// Records, besides the SELECTs, each INSERT and UPDATE a database runs, and
/// each transaction it begins.
class _WriteLog extends SelectLog {
  final inserts = <String>[];
  final updates = <String>[];
  int transactions = 0;

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    inserts.add(statement);
    return super.runInsert(executor, statement, args);
  }

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    updates.add(statement);
    return super.runUpdate(executor, statement, args);
  }

  @override
  TransactionExecutor beginTransaction(QueryExecutor parent) {
    transactions++;
    return super.beginTransaction(parent);
  }
}

void main() {
  late AppDatabase db;
  late ExtensionPluginStore store;
  var now = DateTime.fromMillisecondsSinceEpoch(5000, isUtc: true);
  setUp(() {
    now = DateTime.fromMillisecondsSinceEpoch(5000, isUtc: true);
    db = AppDatabase.memory();
    store = ExtensionPluginStore(db, clock: () => now);
  });
  tearDown(() => db.close());

  const sky = ExtensionId(ExtensionSystem.skystream, 'com.a');
  const sky2 = ExtensionId(ExtensionSystem.skystream, 'com.b');

  test('round trips every field', () async {
    final full = ExtensionPluginRecord(
      id: sky,
      name: 'A',
      repositoryUrl: 'https://r.invalid/r.json',
      installedVersion: '1.2',
      enabled: false,
      pinned: true,
      customBaseUrl: 'https://base.invalid',
      seenAt: DateTime.fromMillisecondsSinceEpoch(10, isUtc: true),
      lastCheckedAt: DateTime.fromMillisecondsSinceEpoch(20, isUtc: true),
    );
    await store.upsert(full);
    expect(await store.get(sky), full);
    expect(full.installed, isTrue);
    expect((await store.list(ExtensionSystem.skystream)).single, full);
    expect((await store.get(sky))!.seenAt!.isUtc, isTrue);
  });

  test('get of an unknown id is null', () async {
    expect(await store.get(sky), isNull);
    expect(await store.details(sky), isNull);
  });

  test('install, then uninstall keeps the choices and seenAt', () async {
    await store.setEnabled(sky, false);
    await store.setPinned(sky, true);
    await store.setCustomBaseUrl(sky, 'https://b.invalid');
    await store.markSeen([sky]);
    await store.setInstalled(
      sky,
      version: '2',
      repositoryUrl: 'https://r.invalid',
      name: 'A',
      detailsJson: '{"x":1}',
    );
    var r = (await store.get(sky))!;
    expect(r.installed, isTrue);
    expect(r.installedVersion, '2');
    expect(r.repositoryUrl, 'https://r.invalid');
    expect(r.name, 'A');
    expect(await store.details(sky), '{"x":1}');
    await store.setUninstalled(sky);
    r = (await store.get(sky))!;
    expect(r.installed, isFalse);
    expect(r.enabled, isFalse);
    expect(r.pinned, isTrue);
    expect(r.customBaseUrl, 'https://b.invalid');
    expect(r.seenAt, now);
    expect(await store.details(sky), isNull);
  });

  test('upsert leaves the details alone', () async {
    await store.setInstalled(sky, version: '1', detailsJson: 'D');
    final r = (await store.get(sky))!;
    await store.upsert(
      ExtensionPluginRecord(id: sky, installedVersion: '3', name: r.name),
    );
    expect(await store.details(sky), 'D');
    expect((await store.get(sky))!.installedVersion, '3');
  });

  test('setters on an absent id create the row with defaults', () async {
    await store.setPinned(sky, true);
    await store.markChecked(
      sky2,
      DateTime.fromMillisecondsSinceEpoch(77, isUtc: true),
    );
    final a = (await store.get(sky))!;
    expect(a.enabled, isTrue);
    expect(a.installed, isFalse);
    expect(a.pinned, isTrue);
    final b = (await store.get(sky2))!;
    expect(b.lastCheckedAt!.millisecondsSinceEpoch, 77);
    expect(b.pinned, isFalse);
    await store.setUninstalled(
      const ExtensionId(ExtensionSystem.skystream, 'zz'),
    );
    expect(
      await store.get(const ExtensionId(ExtensionSystem.skystream, 'zz')),
      isNull,
    );
  });

  test('custom base url can be cleared', () async {
    await store.setCustomBaseUrl(sky, 'https://x.invalid');
    await store.setCustomBaseUrl(sky, null);
    expect((await store.get(sky))!.customBaseUrl, isNull);
  });

  test('markSeen keeps the first time', () async {
    await store.markSeen([sky]);
    now = DateTime.fromMillisecondsSinceEpoch(9000, isUtc: true);
    await store.markSeen([sky, sky2]);
    expect((await store.get(sky))!.seenAt!.millisecondsSinceEpoch, 5000);
    expect((await store.get(sky2))!.seenAt!.millisecondsSinceEpoch, 9000);
  });

  test('watch emits on change', () async {
    final seen = <int>[];
    final sub = store
        .watch(ExtensionSystem.skystream)
        .listen((l) => seen.add(l.length));
    await pumpEventQueue();
    await store.setEnabled(sky, false);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, [0, 1]);
  });

  test('many are switched in one write, which a watch tells once, and those '
      'switched off lose their load failures', () async {
    final log = _WriteLog();
    final logged = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(logged.close);
    final store = ExtensionPluginStore(logged);
    final failures = ExtensionFailureStore(logged);
    final ids = [
      for (var i = 0; i < 200; i++)
        ExtensionId(ExtensionSystem.nuvio, 'abc/scraper $i'),
    ];
    for (final kind in ['load', 'network']) {
      await failures.record(ids.first, kind, 'boom');
      await failures.record(ids.last, kind, 'boom');
    }
    final told = <Map<ExtensionId, bool>>[];
    final watch = store
        .watch(ExtensionSystem.nuvio)
        .listen((rows) => told.add({for (final r in rows) r.id: r.enabled}));
    addTearDown(watch.cancel);
    await pumpEventQueue();
    told.clear();
    final begun = log.transactions;

    final off = {for (final id in ids) id: id == ids.last};
    await store.setAllEnabled(off);
    await pumpEventQueue();
    expect(told, [off]);
    expect(log.transactions - begun, 1);
    expect(
      {for (final row in await failures.list()) (row.id, row.kind)},
      {(ids.first, 'network'), (ids.last, 'network'), (ids.last, 'load')},
    );

    final on = {for (final id in ids) id: true};
    await store.setAllEnabled(on);
    await store.setAllEnabled(const {});
    await pumpEventQueue();
    expect(told, [off, on]);
  });

  test('switched off, an extension loses its load failure in the same write, '
      'and no other; switched on, it keeps what it has', () async {
    const other = ExtensionId(ExtensionSystem.skystream, 'com.other');
    final failures = ExtensionFailureStore(db);
    for (final id in [sky, other]) {
      await store.setInstalled(id, version: '1');
      await failures.record(id, ExtensionFailureKinds.load, 'it threw');
      await failures.record(id, ExtensionFailureKinds.update, 'HTTP 404');
    }
    Future<Set<(String, String)>> rows() async => {
      for (final row in await failures.list()) (row.id.id, row.kind),
    };
    final before = await rows();
    await store.setEnabled(sky, true);
    expect(await rows(), before);

    // Whoever hears of the switch finds the row gone.
    final heard = <int>[];
    final sub = store.watch(ExtensionSystem.skystream).skip(1).listen((
      _,
    ) async {
      heard.add((await rows()).length);
    });
    addTearDown(sub.cancel);
    await pumpEventQueue();
    await store.setEnabled(sky, false);
    await pumpEventQueue();
    expect(await rows(), before.difference({(sky.id, 'load')}));
    expect(heard, isNotEmpty);
    expect(heard.toSet(), {3});
  });

  test('two CloudStream repositories give two rows of one name', () async {
    const x = ExtensionId(ExtensionSystem.cloudstream, '0123456789/P');
    const y = ExtensionId(ExtensionSystem.cloudstream, 'abcdef0123/P');
    await store.setInstalled(x, version: '1');
    await store.setInstalled(y, version: '2');
    final l = await store.list(ExtensionSystem.cloudstream);
    expect(l.map((e) => e.id).toSet(), {x, y});
    expect(l.length, 2);
  });

  test('other systems are untouched; remove deletes one', () async {
    const n = ExtensionId(ExtensionSystem.nuvio, 'com.a');
    await store.setEnabled(sky, false);
    await store.setEnabled(n, false);
    expect((await store.list(ExtensionSystem.nuvio)).single.id, n);
    await store.remove(sky);
    expect(await store.get(sky), isNull);
    expect(await store.get(n), isNotNull);
  });

  test('list and watch do not read the details', () async {
    final log = SelectLog();
    final database = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(database.close);
    final s = ExtensionPluginStore(database);
    await s.setInstalled(sky, version: '1', detailsJson: 'x' * (1 << 20));
    log.statements.clear();
    expect(await s.list(ExtensionSystem.skystream), hasLength(1));
    expect((await s.watch(ExtensionSystem.skystream).first).single.id, sky);
    expect(log.statements, isNotEmpty);
    for (final sql in log.statements) {
      expect(sql, isNot(contains('details_json')));
      expect(sql, isNot(contains('*')), reason: 'SELECT * reads every column');
    }
    expect((await s.details(sky))!.length, 1 << 20);
  });

  test('order is by name or id, ignoring case, then id', () async {
    ExtensionId i(String id) => ExtensionId(ExtensionSystem.skystream, id);
    await store.upsert(ExtensionPluginRecord(id: i('z.id'), name: 'beta'));
    await store.upsert(ExtensionPluginRecord(id: i('b2'), name: 'Alpha'));
    await store.upsert(ExtensionPluginRecord(id: i('b1'), name: 'alpha'));
    await store.upsert(ExtensionPluginRecord(id: i('c.nameless')));
    final ids = (await store.list(ExtensionSystem.skystream))
        .map((r) => r.id.id)
        .toList();
    expect(ids, ['b1', 'b2', 'z.id', 'c.nameless']);
  });

  test('setInstalled keeps what it is not given', () async {
    await store.setInstalled(
      sky,
      version: '1',
      repositoryUrl: 'https://r.invalid',
      name: 'A',
      detailsJson: 'D',
    );
    await store.setInstalled(sky, version: '2');
    final r = (await store.get(sky))!;
    expect(r.installedVersion, '2');
    expect(r.name, 'A');
    expect(r.repositoryUrl, 'https://r.invalid');
    expect(await store.details(sky), 'D');
  });

  test('upsert of an uninstalled record clears the details', () async {
    await store.setInstalled(sky, version: '1', detailsJson: 'D');
    await store.upsert(const ExtensionPluginRecord(id: sky));
    expect(await store.details(sky), isNull);
  });

  test('installedWithDetails reads the installed rows of one system, each '
      'with its details, in one query, in the order list gives', () async {
    final log = SelectLog();
    final database = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(database.close);
    final s = ExtensionPluginStore(database);
    const beta = ExtensionId(ExtensionSystem.cloudstream, '0123456789/Beta');
    const alpha = ExtensionId(ExtensionSystem.cloudstream, 'abcdef0123/Alpha');
    const seen = ExtensionId(ExtensionSystem.cloudstream, '0123456789/Seen');
    const bare = ExtensionId(ExtensionSystem.cloudstream, '0123456789/Bare');
    await s.setInstalled(beta, version: '2', name: 'Beta', detailsJson: 'B');
    await s.setInstalled(alpha, version: '7', name: 'Alpha', detailsJson: 'A');
    await s.setInstalled(bare, version: '1', name: 'Bare');
    // Seen in a listing, or a choice of the person's: not installed.
    await s.markSeen([seen]);
    await s.setInstalled(sky, version: '1', name: 'Sky', detailsJson: 'S');
    await s.setInstalled(
      const ExtensionId(ExtensionSystem.cloudstream, '0123456789/Gone'),
      version: '1',
      detailsJson: 'G',
    );
    await s.setUninstalled(
      const ExtensionId(ExtensionSystem.cloudstream, '0123456789/Gone'),
    );
    log.statements.clear();

    final rows = await s.installedWithDetails(ExtensionSystem.cloudstream);

    expect(log.statements, hasLength(1), reason: 'one query, not one a row');
    expect(log.statements.single, contains('details_json'));
    expect(log.statements.single, isNot(contains('*')));
    expect(
      [for (final (record, details) in rows) (record.id, details)],
      [(alpha, 'A'), (bare, null), (beta, 'B')],
    );
    for (final (record, _) in rows) {
      expect(record, await s.get(record.id), reason: 'the whole record');
    }
    expect(await s.installedWithDetails(ExtensionSystem.nuvio), isEmpty);
  });

  test('installed reads the installed rows of one system, without their '
      'details, in the order list gives', () async {
    final log = SelectLog();
    final database = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(database.close);
    final s = ExtensionPluginStore(database);
    ExtensionId id(String name) =>
        ExtensionId(ExtensionSystem.cloudstream, '0123456789/$name');
    await s.setInstalled(id('Beta'), version: '2', name: 'Beta');
    await s.setInstalled(
      id('Alpha'),
      version: '7',
      name: 'Alpha',
      detailsJson: 'x' * (1 << 20),
    );
    // Its files are gone: it stands installed all the same.
    await ExtensionFailureStore(database)
        .record(id('Beta'), ExtensionFailureKinds.install, 'gone');
    await s.markSeen([id('Seen')]);
    await s.setInstalled(id('Gone'), version: '1');
    await s.setUninstalled(id('Gone'));
    await s.setInstalled(sky, version: '1', name: 'Sky');
    log.statements.clear();

    final rows = await s.installed(ExtensionSystem.cloudstream);

    expect(log.statements, hasLength(1));
    expect(log.statements.single, isNot(contains('details_json')));
    expect(log.statements.single, isNot(contains('*')));
    expect(
      [for (final row in rows) (row.id, row.filesMissing)],
      [(id('Alpha'), false), (id('Beta'), true)],
    );
    for (final row in rows) {
      expect(row, await s.get(row.id), reason: 'the whole record');
    }
    expect(await s.installed(ExtensionSystem.nuvio), isEmpty);
  });

  // What setHasSettings' tests showed of the merge under it, kept now that
  // the method has gone (the final review's M3): mergeDetails writes in one
  // transaction and one UPDATE that names the version, never an insert, and
  // leaves an uninstalled row as it was.
  group('mergeDetails, as setHasSettings used it (Ruling 2F-60)', () {
    const plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/P');
    final details = {
      'file': 'plugins/a1b2c3d4e5/P.cs3',
      'providers': [
        {'name': 'P'},
      ],
      'extractors': 1,
    };

    Future<Object?> detailsOf(ExtensionPluginStore s, ExtensionId id) async {
      final text = await s.details(id);
      return text == null ? null : jsonDecode(text);
    }

    test(
      'writes a field into the details of the row installed at that '
      'version, keeping the rest, in one transaction and one UPDATE that '
      'names the version, never an insert, and answers that it wrote',
      () async {
        final log = _WriteLog();
        final database = AppDatabase(
          NativeDatabase.memory().interceptWith(log),
        );
        addTearDown(database.close);
        final s = ExtensionPluginStore(database);
        await s.setInstalled(
          plugin,
          version: '3',
          name: 'P',
          repositoryUrl: 'https://repo.test/plugins.json',
          detailsJson: jsonEncode(details),
        );
        log
          ..inserts.clear()
          ..updates.clear()
          ..transactions = 0;
        expect(
          await s.mergeDetails(
            plugin,
            version: '3',
            fields: {'hasSettings': true},
          ),
          isTrue,
        );
        expect(log.inserts, isEmpty, reason: 'never an upsert');
        expect(log.updates, hasLength(1));
        expect(log.updates.single, contains('installed_version'));
        expect(log.transactions, 1);
        expect(await detailsOf(s, plugin), {...details, 'hasSettings': true});
        final record = (await s.get(plugin))!;
        expect(
          [record.installedVersion, record.name, record.repositoryUrl],
          ['3', 'P', 'https://repo.test/plugins.json'],
        );
        expect(
          await s.mergeDetails(
            plugin,
            version: '3',
            fields: {'hasSettings': false},
          ),
          isTrue,
        );
        expect(await detailsOf(s, plugin), {...details, 'hasSettings': false});
      },
    );

    test('leaves an uninstalled row as it was, and answers that it did not '
        'write', () async {
      const gone = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Gone');
      await store.setInstalled(
        gone,
        version: '1',
        detailsJson: jsonEncode(details),
      );
      await store.setUninstalled(gone);
      expect(
        await store.mergeDetails(
          gone,
          version: '1',
          fields: {'hasSettings': true},
        ),
        isFalse,
      );
      expect((await store.get(gone))!.installed, isFalse, reason: 'not back');
      expect(await store.details(gone), isNull);
    });
  });

  test('mergeDetails writes only to the version installed', () async {
    const plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/P');
    final details = {'file': 'plugins/a1b2c3d4e5/P@2.cs3', 'hasSettings': true};
    final providers = [
      {'name': 'P', 'lang': 'en'},
      {'name': 'P Two', 'lang': 'hi'},
    ];
    Future<Object?> stored(ExtensionId id) async =>
        jsonDecode((await store.details(id))!);
    await store.setInstalled(
      plugin,
      version: '2',
      name: 'P',
      repositoryUrl: 'https://repo.test/plugins.json',
      detailsJson: jsonEncode(details),
    );

    expect(
      await store.mergeDetails(
        plugin,
        version: '2',
        fields: {'providers': providers},
      ),
      isTrue,
    );
    final merged = {...details, 'providers': providers};
    expect(await stored(plugin), merged);
    final record = (await store.get(plugin))!;
    expect(
      [record.installedVersion, record.name, record.repositoryUrl],
      ['2', 'P', 'https://repo.test/plugins.json'],
    );

    // Another version's answer is refused, and the details are as they were.
    expect(
      await store.mergeDetails(
        plugin,
        version: '1',
        fields: {'providers': <Object?>[]},
      ),
      isFalse,
    );
    expect(await stored(plugin), merged);
    expect((await store.get(plugin))!.installedVersion, '2');

    // Details that are not an object, none, and no row: false, untouched.
    for (final (name, text) in [('List', '[1]'), ('Text', 'not json')]) {
      final id = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name');
      await store.setInstalled(id, version: '1', detailsJson: text);
      expect(
        await store.mergeDetails(id, version: '1', fields: {'k': 1}),
        isFalse,
      );
      expect(await store.details(id), text);
    }
    const bare = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Bare');
    await store.setInstalled(bare, version: '1');
    expect(
      await store.mergeDetails(bare, version: '1', fields: {'k': 1}),
      isFalse,
    );
    expect(await store.details(bare), isNull);
    const missing = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/No');
    expect(
      await store.mergeDetails(missing, version: '1', fields: {'k': 1}),
      isFalse,
    );
    expect(await store.get(missing), isNull, reason: 'no row is made');

    // Details of 20 KiB are decoded and encoded on a worker; 1 KiB in place.
    var workers = 0;
    Future<R> recording<R>(FutureOr<R> Function() computation) {
      workers++;
      return Isolate.run(computation);
    }

    final away = ExtensionPluginStore(db, runInWorker: recording);
    const big = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Big');
    final blob = 'x' * (20 * 1024);
    await away.setInstalled(
      big,
      version: '3',
      detailsJson: jsonEncode({'blob': blob}),
    );
    expect(
      await away.mergeDetails(
        big,
        version: '3',
        fields: {'providers': providers},
      ),
      isTrue,
    );
    expect(workers, 1, reason: '20 KiB of details');
    expect(await stored(big), {'blob': blob, 'providers': providers});

    const small = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Small');
    final kilobyte = 'y' * 1024;
    await away.setInstalled(
      small,
      version: '3',
      detailsJson: jsonEncode({'blob': kilobyte}),
    );
    expect(
      await away.mergeDetails(small, version: '3', fields: {'k': 1}),
      isTrue,
    );
    expect(workers, 1, reason: '1 KiB of details');
    expect(await stored(small), {'blob': kilobyte, 'k': 1});

    // Either side of 16 KiB, in characters, which ASCII details have as
    // bytes: 16,384 goes to the worker, 16,383 stays in place.
    String detailsOfLength(int length) {
      const head = '{"blob":"';
      const tail = '"}';
      final text = '$head${'z' * (length - head.length - tail.length)}$tail';
      expect(text, hasLength(length));
      return text;
    }

    for (final (name, length, used) in [
      ('AtLimit', 16384, 2),
      ('UnderLimit', 16383, 2),
    ]) {
      final id = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name');
      final text = detailsOfLength(length);
      await away.setInstalled(id, version: '3', detailsJson: text);
      expect(
        await away.mergeDetails(id, version: '3', fields: {'k': 1}),
        isTrue,
      );
      expect(workers, used, reason: '$length characters of details');
      expect(await stored(id), {
        ...jsonDecode(text) as Map<String, Object?>,
        'k': 1,
      });
    }
  });

  group('filesMissing', () {
    const plugin = ExtensionId(ExtensionSystem.skystream, 'com.missing');
    late AppDatabase db;
    late ExtensionPluginStore plugins;
    late ExtensionFailureStore failures;
    setUp(() {
      db = AppDatabase.memory();
      plugins = ExtensionPluginStore(db);
      failures = ExtensionFailureStore(db);
    });
    tearDown(() => db.close());

    test('is an installed row with an install failure, whoever reads '
        'it', () async {
      const twin = ExtensionId(ExtensionSystem.cloudstream, 'com.missing');
      const other = ExtensionId(ExtensionSystem.skystream, 'com.other');
      for (final id in [plugin, twin, other]) {
        await plugins.setInstalled(id, version: '1');
      }
      await failures.record(plugin, ExtensionFailureKinds.load, 'boom');
      await failures.record(plugin, ExtensionFailureKinds.update, 'boom');
      expect((await plugins.get(plugin))!.usable, isTrue);

      await failures.record(plugin, ExtensionFailureKinds.install, 'gone');

      final row = (await plugins.get(plugin))!;
      expect(
        (row.installed, row.filesMissing, row.usable),
        (true, true, false),
      );
      expect(
        {
          for (final (row, _) in await plugins.installedWithDetails(
            ExtensionSystem.skystream,
          ))
            row.id: row.filesMissing,
        },
        {plugin: true, other: false},
      );
      expect((await plugins.get(twin))!.filesMissing, isFalse);
    });

    test('is never said of a row that is not installed', () async {
      await plugins.markSeen([plugin]);
      await failures.record(plugin, ExtensionFailureKinds.install, 'gone');
      expect((await plugins.get(plugin))!.filesMissing, isFalse);
    });

    test('comes and goes with the failure in a watch', () async {
      await plugins.setInstalled(plugin, version: '1');
      final given = <bool>[];
      final listener = plugins
          .watch(ExtensionSystem.skystream)
          .listen((rows) => given.add(rows.single.filesMissing));
      await pumpEventQueue();
      await failures.record(plugin, ExtensionFailureKinds.install, 'gone');
      await pumpEventQueue();
      await failures.clear(plugin);
      await pumpEventQueue();
      await listener.cancel();
      expect(given, [false, true, false]);
    });

    group('a watch of the plugins', () {
      const load = ExtensionFailureKinds.load;
      const update = ExtensionFailureKinds.update;
      const install = ExtensionFailureKinds.install;

      /// What it says of [plugin] at first and after [work], once for each time
      /// it was woken.
      Future<List<bool>> heard(Future<void> Function() work) async {
        final given = <bool>[];
        final listener = plugins
            .watch(ExtensionSystem.skystream)
            .listen((rows) => given.add(rows.single.filesMissing));
        await pumpEventQueue();
        await work();
        await pumpEventQueue();
        await listener.cancel();
        return given;
      }

      setUp(() => plugins.setInstalled(plugin, version: '1'));

      test('sleeps through every failure that is no install', () async {
        expect(
          await heard(() async {
            for (final kind in [load, update, 'home']) {
              await failures.record(plugin, kind, 'boom');
              await failures.record(plugin, kind, 'boom again');
            }
            await failures.clear(plugin, kind: load);
            await failures.clear(plugin);
            await failures.record(plugin, load, 'boom');
            await failures.clearSystem(ExtensionSystem.skystream);
          }),
          [false],
        );
      });

      test('hears of an install failure that goes with all of its id, or with '
          'all of its system', () async {
        for (final clear in [
          () => failures.clear(plugin, kind: install),
          () => failures.clear(plugin),
          () => failures.clearSystem(ExtensionSystem.skystream),
        ]) {
          await failures.record(plugin, load, 'boom');
          await failures.record(plugin, install, 'gone');
          expect(await heard(clear), [true, false]);
        }
      });

      test("hears a catalog's write once, whatever is in it", () async {
        final writes = ExtensionCatalogStore(db);
        ExtensionCatalogWrite write({
          List<ExtensionFailureWrite> failures = const [],
          List<({ExtensionId id, String? kind})> clears = const [],
          List<ExtensionPluginInstall> installs = const [],
        }) => ExtensionCatalogWrite(
          system: ExtensionSystem.skystream,
          at: DateTime.utc(2026),
          failures: failures,
          clears: clears,
          installs: installs,
        );
        ExtensionFailureWrite failure(String kind) =>
            ExtensionFailureWrite(id: plugin, kind: kind, message: 'boom');

        expect(
          await heard(
            () =>
                writes.apply(write(failures: [failure(load), failure(update)])),
          ),
          [false],
        );
        // As the reconcile writes it: that row alone.
        expect(
          await heard(() => writes.apply(write(failures: [failure(install)]))),
          [false, true],
        );
        // As a repair does: the install and its cleared row.
        expect(
          await heard(
            () => writes.apply(
              write(
                installs: [
                  const ExtensionPluginInstall(
                    id: plugin,
                    expectedVersion: '1',
                    expectedRepositoryUrl: null,
                    version: '2',
                  ),
                ],
                clears: [(id: plugin, kind: install)],
              ),
            ),
          ),
          [true, false],
        );
      });
    });
  });
}
