import 'dart:async';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, TransactionExecutor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
// The write queue the extension stores share, which the barrel leaves out.
import 'package:sky_data/src/stores/store_support.dart'
    show extensionWriteQueue;

import '../support/stepping_clock.dart';

const sky = ExtensionSystem.skystream;
const repoA = 'https://a.test/r';
const repoB = 'https://b.test/r';
const repoC = 'https://c.test/r';
const repoGone = 'https://gone.test/r';

DateTime ms(int value) =>
    DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);

/// The time the action under test is written at.
final at = ms(7000);

ExtensionRepository repo(
  String url, {
  String? name,
  int position = 0,
  bool enabled = true,
  String state = ExtensionRepository.activeState,
}) => ExtensionRepository(
  system: sky,
  url: url,
  kind: ExtensionRepository.repositoryKind,
  state: state,
  name: name,
  position: position,
  enabled: enabled,
  addedAt: ms(1000),
);

/// The three extension stores and the catalog store over one database, which
/// is closed when the test ends. [clock] gives the times `record` and
/// `markSeen` store.
final class _Rig {
  _Rig(this.db, {DateTime Function()? clock})
    : repos = ExtensionRepositoryStore(db),
      plugins = ExtensionPluginStore(db, clock: clock),
      failures = ExtensionFailureStore(db, clock: clock),
      catalog = ExtensionCatalogStore(db) {
    addTearDown(db.close);
  }

  final AppDatabase db;
  final ExtensionRepositoryStore repos;
  final ExtensionPluginStore plugins;
  final ExtensionFailureStore failures;
  final ExtensionCatalogStore catalog;
}

/// Every row of the three tables `apply` writes, every column as SQLite holds
/// it, in key order.
Future<Map<String, List<Map<String, Object?>>>> dump(AppDatabase db) async {
  Future<List<Map<String, Object?>>> rows(String table, String key) async => [
    for (final row
        in await db.customSelect('SELECT * FROM $table ORDER BY $key').get())
      row.data,
  ];
  return {
    'repositories': await rows('extension_repositories', 'system, url'),
    'plugins': await rows('extension_plugins', 'system, package_name'),
    'failures': await rows('extension_failures', 'system, package_name, kind'),
  };
}

/// Counts the transactions a database begins.
final class _TransactionCount extends QueryInterceptor {
  int transactions = 0;

  @override
  TransactionExecutor beginTransaction(QueryExecutor parent) {
    transactions++;
    return super.beginTransaction(parent);
  }
}

/// Once [armed], refuses every INSERT into `extension_failures` with
/// [_Refused], as a full disk would refuse it.
final class _RefuseFailureRows extends QueryInterceptor {
  bool armed = false;

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (armed && statement.contains('extension_failures')) {
      return Future.error(const _Refused());
    }
    return super.runInsert(executor, statement, args);
  }
}

final class _Refused implements Exception {
  const _Refused();
}

// The plugins and failures of the whole action.
const installedId = ExtensionId(sky, 'com.installed');
const movedId = ExtensionId(sky, 'com.moved');
const removedId = ExtensionId(sky, 'com.removed');
const seenOne = ExtensionId(sky, 'com.seen.one');
const seenTwo = ExtensionId(sky, 'com.seen.two');
const clearedId = ExtensionId(sky, 'com.cleared');
const failedId = ExtensionId(sky, 'com.failed');

/// The rows [wholeAction] acts on: the repository it checks and the one whose
/// state it sets; a plugin to move, and one to remove that carries the
/// person's switch and a seen time; and a plugin with a `load` failure to
/// clear beside an `install` one to keep.
Future<void> _seedWholeAction(_Rig rig) async {
  await rig.repos.upsert(repo(repoA));
  await rig.repos.upsert(repo(repoC, position: 1));
  await rig.plugins.setInstalled(
    movedId,
    version: '1',
    repositoryUrl: repoA,
    detailsJson: '{"m":0}',
  );
  await rig.plugins.setInstalled(
    removedId,
    version: '2',
    repositoryUrl: repoA,
    name: 'Removed',
    detailsJson: '{"r":0}',
  );
  await rig.plugins.setEnabled(removedId, false);
  await rig.plugins.markSeen([removedId]);
  await rig.failures.record(clearedId, ExtensionFailureKinds.load, 'old');
  await rig.failures.record(clearedId, ExtensionFailureKinds.install, 'kept');
}

/// One action of every part: two states (one of a url with no row), an add,
/// a check, an install, a move, a removal, two seen marks, a clear and a
/// failure.
ExtensionCatalogWrite wholeAction() => ExtensionCatalogWrite(
  system: sky,
  at: at,
  states: const {
    repoC: ExtensionRepository.removedState,
    repoGone: ExtensionRepository.removedState,
  },
  added: [repo(repoB, name: 'Repo B', position: 3)],
  checks: [
    ExtensionRepositoryCheck(
      url: repoA,
      at: at,
      etag: 'e1',
      listingJson: '{"listing":"a"}',
      updatedAt: at,
      name: 'Repo A',
    ),
  ],
  installs: const [
    ExtensionPluginInstall(
      id: installedId,
      expectedVersion: null,
      expectedRepositoryUrl: null,
      version: '5',
      repositoryUrl: repoA,
      name: 'Installed',
      detailsJson: '{"i":1}',
    ),
  ],
  moves: const [
    ExtensionSourceMove(
      id: movedId,
      from: repoA,
      to: repoB,
      detailsJson: '{"m":1}',
    ),
  ],
  removals: const [ExtensionPluginRemoval(id: removedId, expectedVersion: '2')],
  seen: const [seenOne, seenTwo],
  clears: const [(id: clearedId, kind: ExtensionFailureKinds.load)],
  failures: const [
    ExtensionFailureWrite(
      id: failedId,
      kind: ExtensionFailureKinds.install,
      message: 'no room on the disk',
      appVersion: '3.0.0',
    ),
  ],
);

void main() {
  test('apply writes a whole action in one transaction', () async {
    final count = _TransactionCount();
    final rig = _Rig(
      AppDatabase(NativeDatabase.memory().interceptWith(count)),
      clock: steppingClock(),
    );
    await _seedWholeAction(rig);
    final removedBefore = (await rig.plugins.get(removedId))!;
    final repositories = <List<ExtensionRepository>>[];
    final plugins = <List<ExtensionPluginRecord>>[];
    final repositoryWatch = rig.repos.watch(sky).listen(repositories.add);
    final pluginWatch = rig.plugins.watch(sky).listen(plugins.add);
    addTearDown(repositoryWatch.cancel);
    addTearDown(pluginWatch.cancel);
    await pumpEventQueue();
    expect([repositories.length, plugins.length], [1, 1], reason: 'first');
    count.transactions = 0;

    final applied = await rig.catalog.apply(wholeAction());
    await pumpEventQueue();

    expect(count.transactions, 1);
    expect(repositories, hasLength(2), reason: 'one emission after it');
    expect(plugins, hasLength(2), reason: 'one emission after it');
    expect(applied.added, {repoB});
    expect(applied.installed, {installedId});
    expect(applied.moved, {movedId});
    expect(applied.removed, {removedId});

    final byUrl = {for (final r in await rig.repos.list(sky)) r.url: r};
    // One that is removed loses its address (plan 6C-R20).
    final goneC = removedAddressOf(repoC);
    expect(byUrl.keys, unorderedEquals([repoA, repoB, goneC]));
    final checked = byUrl[repoA]!;
    expect(
      [
        checked.name,
        checked.etag,
        checked.lastCheckedAt,
        checked.lastUpdatedAt,
        checked.lastError,
      ],
      ['Repo A', 'e1', at, at, null],
    );
    expect(await rig.repos.listing(sky, repoA), '{"listing":"a"}');
    expect(byUrl[repoB], repo(repoB, name: 'Repo B', position: 3));
    expect(await rig.repos.listing(sky, repoB), isNull);
    expect(byUrl[goneC]!.state, ExtensionRepository.removedState);

    expect(
      await rig.plugins.get(installedId),
      const ExtensionPluginRecord(
        id: installedId,
        name: 'Installed',
        repositoryUrl: repoA,
        installedVersion: '5',
      ),
    );
    expect(await rig.plugins.details(installedId), '{"i":1}');
    final moved = (await rig.plugins.get(movedId))!;
    expect([moved.repositoryUrl, moved.installedVersion], [repoB, '1']);
    expect(await rig.plugins.details(movedId), '{"m":1}');
    final removed = (await rig.plugins.get(removedId))!;
    expect(removed.installed, isFalse);
    expect(await rig.plugins.details(removedId), isNull);
    expect(
      [removed.enabled, removed.seenAt, removed.name, removed.repositoryUrl],
      [false, removedBefore.seenAt, 'Removed', repoA],
      reason: 'a removal keeps the choices and the seen time',
    );
    for (final id in [seenOne, seenTwo]) {
      expect(
        await rig.plugins.get(id),
        ExtensionPluginRecord(id: id, seenAt: at),
      );
    }

    expect(
      [for (final f in await rig.failures.list()) (f.id, f.kind, f.message)],
      unorderedEquals([
        (clearedId, ExtensionFailureKinds.install, 'kept'),
        (failedId, ExtensionFailureKinds.install, 'no room on the disk'),
      ]),
    );
    final failure = (await rig.failures.list(system: sky))
        .firstWhere((f) => f.id == failedId);
    expect(
      failure,
      ExtensionFailureRecord(
        id: failedId,
        kind: ExtensionFailureKinds.install,
        message: 'no room on the disk',
        failedAt: at,
        attempts: 1,
        appVersion: '3.0.0',
      ),
    );
  });

  test('apply rolls back whole', () async {
    final refuse = _RefuseFailureRows();
    final rig = _Rig(
      AppDatabase(NativeDatabase.memory().interceptWith(refuse)),
      clock: steppingClock(),
    );
    await _seedWholeAction(rig);
    final before = await dump(rig.db);
    refuse.armed = true;

    await expectLater(
      rig.catalog.apply(wholeAction()),
      throwsA(isA<_Refused>()),
    );

    expect(await dump(rig.db), before, reason: 'none of its parts is there');
    expect(await rig.plugins.get(installedId), isNull);
    expect((await rig.plugins.get(removedId))!.installedVersion, '2');

    // The queue goes on after a failed action.
    refuse.armed = false;
    expect((await rig.catalog.apply(wholeAction())).installed, {installedId});
  });

  test('a stale install, move or removal is skipped', () async {
    final rig = _Rig(AppDatabase.memory());
    const p = ExtensionId(sky, 'com.p');
    const m = ExtensionId(sky, 'com.m');
    const r = ExtensionId(sky, 'com.r');
    await rig.plugins.setInstalled(p, version: '4', repositoryUrl: repoA);
    await rig.plugins.setInstalled(m, version: '1', repositoryUrl: repoB);
    await rig.plugins.setInstalled(
      r,
      version: '7',
      repositoryUrl: repoA,
      detailsJson: '{"r":7}',
    );
    ExtensionCatalogWrite write({required String from, required String was}) =>
        ExtensionCatalogWrite(
          system: sky,
          at: at,
          installs: const [
            ExtensionPluginInstall(
              id: p,
              expectedVersion: '3',
              expectedRepositoryUrl: repoA,
              version: '5',
            ),
          ],
          moves: [ExtensionSourceMove(id: m, from: from, to: repoC)],
          removals: [ExtensionPluginRemoval(id: r, expectedVersion: was)],
        );

    var applied = await rig.catalog.apply(write(from: repoA, was: '6'));

    expect(applied.installed, isEmpty);
    expect(applied.moved, isEmpty);
    expect(applied.removed, isEmpty);
    expect((await rig.plugins.get(p))!.installedVersion, '4');
    expect((await rig.plugins.get(m))!.repositoryUrl, repoB);
    expect((await rig.plugins.get(r))!.installedVersion, '7');
    expect(await rig.plugins.details(r), '{"r":7}');

    // The version it expects, from another repository: stale all the same.
    await rig.plugins.setInstalled(p, version: '3', repositoryUrl: repoB);
    applied = await rig.catalog.apply(write(from: repoA, was: '6'));
    expect(applied.installed, isEmpty);
    expect((await rig.plugins.get(p))!.installedVersion, '3');

    // A stale part never makes a row.
    const missing = ExtensionId(sky, 'com.missing');
    final none = await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        installs: const [
          ExtensionPluginInstall(
            id: missing,
            expectedVersion: '1',
            expectedRepositoryUrl: repoA,
            version: '2',
          ),
        ],
        moves: const [ExtensionSourceMove(id: missing, from: null, to: repoA)],
        removals: const [
          ExtensionPluginRemoval(id: missing, expectedVersion: '1'),
        ],
      ),
    );
    expect(
      [none.installed, none.moved, none.removed],
      [isEmpty, isEmpty, isEmpty],
    );
    expect(await rig.plugins.get(missing), isNull);

    // Fresh, each is applied.
    await rig.plugins.setInstalled(p, version: '3', repositoryUrl: repoA);
    applied = await rig.catalog.apply(write(from: repoB, was: '7'));

    expect(applied.installed, {p});
    expect(applied.moved, {m});
    expect(applied.removed, {r});
    expect((await rig.plugins.get(p))!.installedVersion, '5');
    expect((await rig.plugins.get(m))!.repositoryUrl, repoC);
    expect((await rig.plugins.get(r))!.installed, isFalse);
    expect(await rig.plugins.details(r), isNull);
  });

  test('a move over an uninstalled row is stale', () async {
    // An uninstall keeps the row's repository: a pin move read before it
    // would otherwise still match, and write details onto a row that is no
    // longer installed (2H-2's review, P9).
    final rig = _Rig(AppDatabase.memory());
    await rig.plugins.setInstalled(
      movedId,
      version: '1',
      repositoryUrl: repoA,
      detailsJson: '{"m":0}',
    );
    await rig.plugins.setUninstalled(movedId);

    final applied = await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        moves: const [
          ExtensionSourceMove(
            id: movedId,
            from: repoA,
            to: repoB,
            detailsJson: '{"m":1}',
          ),
        ],
      ),
    );

    expect(applied.moved, isEmpty);
    final row = (await rig.plugins.get(movedId))!;
    expect((row.installedVersion, row.repositoryUrl), (null, repoA));
    expect(await rig.plugins.details(movedId), isNull);
  });

  test('a stale install does not end the action', () async {
    final rig = _Rig(AppDatabase.memory());
    const stale = ExtensionId(sky, 'com.stale');
    const fresh = ExtensionId(sky, 'com.fresh');
    const moved = ExtensionId(sky, 'com.moved');
    const removed = ExtensionId(sky, 'com.removed');
    const seen = ExtensionId(sky, 'com.seen');
    await rig.plugins.setInstalled(stale, version: '4', repositoryUrl: repoA);
    await rig.plugins.setInstalled(fresh, version: '1', repositoryUrl: repoA);
    await rig.plugins.setInstalled(moved, version: '1', repositoryUrl: repoA);
    await rig.plugins.setInstalled(removed, version: '1', repositoryUrl: repoA);

    final applied = await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        installs: const [
          ExtensionPluginInstall(
            id: stale,
            expectedVersion: '3',
            expectedRepositoryUrl: repoA,
            version: '5',
          ),
          ExtensionPluginInstall(
            id: fresh,
            expectedVersion: '1',
            expectedRepositoryUrl: repoA,
            version: '2',
          ),
        ],
        moves: const [ExtensionSourceMove(id: moved, from: repoA, to: repoB)],
        removals: const [
          ExtensionPluginRemoval(id: removed, expectedVersion: '1'),
        ],
        seen: const [seen],
        failures: const [
          ExtensionFailureWrite(
            id: failedId,
            kind: ExtensionFailureKinds.update,
            message: 'no room on the disk',
          ),
        ],
      ),
    );

    expect(applied.installed, {fresh});
    expect(applied.moved, {moved});
    expect(applied.removed, {removed});
    expect((await rig.plugins.get(stale))!.installedVersion, '4');
    expect((await rig.plugins.get(fresh))!.installedVersion, '2');
    expect((await rig.plugins.get(moved))!.repositoryUrl, repoB);
    expect((await rig.plugins.get(removed))!.installed, isFalse);
    expect((await rig.plugins.get(seen))!.seenAt, at);
    expect([for (final f in await rig.failures.list()) f.id], [failedId]);
  });

  test('a stale entry does not break its loop: the fresh entries after it '
      'are applied', () async {
    final rig = _Rig(AppDatabase.memory());
    ExtensionId id(String name) => ExtensionId(sky, 'com.$name');
    for (final name in [
      'install.stale',
      'install.fresh',
      'move.stale',
      'move.fresh',
      'removal.stale',
      'removal.fresh',
    ]) {
      await rig.plugins.setInstalled(
        id(name),
        version: '1',
        repositoryUrl: repoA,
      );
    }

    final applied = await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        installs: [
          ExtensionPluginInstall(
            id: id('install.stale'),
            expectedVersion: '0',
            expectedRepositoryUrl: repoA,
            version: '2',
          ),
          ExtensionPluginInstall(
            id: id('install.fresh'),
            expectedVersion: '1',
            expectedRepositoryUrl: repoA,
            version: '2',
          ),
        ],
        moves: [
          ExtensionSourceMove(id: id('move.stale'), from: repoC, to: repoB),
          ExtensionSourceMove(id: id('move.fresh'), from: repoA, to: repoB),
        ],
        removals: [
          ExtensionPluginRemoval(id: id('removal.stale'), expectedVersion: '0'),
          ExtensionPluginRemoval(id: id('removal.fresh'), expectedVersion: '1'),
        ],
      ),
    );

    expect(applied.installed, {id('install.fresh')});
    expect(applied.moved, {id('move.fresh')});
    expect(applied.removed, {id('removal.fresh')});
    expect((await rig.plugins.get(id('install.stale')))!.installedVersion, '1');
    expect((await rig.plugins.get(id('install.fresh')))!.installedVersion, '2');
    expect((await rig.plugins.get(id('move.stale')))!.repositoryUrl, repoA);
    expect((await rig.plugins.get(id('move.fresh')))!.repositoryUrl, repoB);
    expect((await rig.plugins.get(id('removal.stale')))!.installed, isTrue);
    expect((await rig.plugins.get(id('removal.fresh')))!.installed, isFalse);
  });

  test('an added repository keeps its first listing: adds run before '
      'checks', () async {
    final rig = _Rig(AppDatabase.memory());

    final applied = await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        added: [repo(repoB)],
        checks: [
          ExtensionRepositoryCheck(
            url: repoB,
            at: at,
            etag: 'e1',
            listingJson: '{"listing":"b"}',
            updatedAt: at,
            name: 'Repo B',
          ),
        ],
      ),
    );

    expect(applied.added, {repoB});
    final row = (await rig.repos.list(sky)).single;
    expect(
      [row.url, row.name, row.etag, row.lastCheckedAt, row.lastUpdatedAt],
      [repoB, 'Repo B', 'e1', at, at],
    );
    expect(await rig.repos.listing(sky, repoB), '{"listing":"b"}');
  });

  test('a failure row survives a clear of its id in the same action: clears '
      'run before failures', () async {
    final rig = _Rig(AppDatabase.memory(), clock: steppingClock());
    const x = ExtensionId(sky, 'com.x');
    await rig.failures.record(x, ExtensionFailureKinds.load, 'old load');
    await rig.failures.record(x, ExtensionFailureKinds.install, 'old install');

    await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        clears: const [(id: x, kind: null)],
        failures: const [
          ExtensionFailureWrite(
            id: x,
            kind: ExtensionFailureKinds.install,
            message: 'files missing',
          ),
        ],
      ),
    );

    // One attempt: the clear took the old install row before this one came.
    expect(await rig.failures.list(), [
      ExtensionFailureRecord(
        id: x,
        kind: ExtensionFailureKinds.install,
        message: 'files missing',
        failedAt: at,
        attempts: 1,
      ),
    ]);
  });

  test('the stores and apply write the same rows', () async {
    const message = 'failed at https://x.test/k3y/repo.json?token=abc';
    const failed = ExtensionId(sky, 'com.failed');
    const seen = ExtensionId(sky, 'com.seen');
    final later = ms(9000);
    final byStores = _Rig(AppDatabase.memory(), clock: () => at);
    final byApply = _Rig(AppDatabase.memory(), clock: () => at);
    for (final rig in [byStores, byApply]) {
      await rig.repos.upsert(repo(repoA));
    }
    // A repository with every field set, its error holding an address.
    final listed = ExtensionRepository(
      system: sky,
      url: repoB,
      kind: ExtensionRepository.collectionKind,
      state: ExtensionRepository.activeState,
      name: 'Repo B',
      position: 4,
      enabled: false,
      addedAt: ms(2000),
      lastCheckedAt: ms(3000),
      lastUpdatedAt: ms(4000),
      lastError: message,
      etag: 'e0',
    );
    Map<String, Object?> rowOf(
      Map<String, List<Map<String, Object?>>> tables,
      String url,
    ) => tables['repositories']!.singleWhere((row) => row['url'] == url);

    // A new repository, a check that succeeds, a failure and a seen mark.
    await byStores.repos.upsert(listed);
    await byStores.repos.recordCheck(
      sky,
      repoA,
      at: at,
      etag: 'e1',
      listingJson: '{"listing":1}',
      updatedAt: at,
      name: 'Repo A',
    );
    await byStores.failures.record(
      failed,
      ExtensionFailureKinds.install,
      message,
      appVersion: '3.0.0',
    );
    await byStores.plugins.markSeen([seen]);
    await byApply.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        added: [listed],
        checks: [
          ExtensionRepositoryCheck(
            url: repoA,
            at: at,
            etag: 'e1',
            listingJson: '{"listing":1}',
            updatedAt: at,
            name: 'Repo A',
          ),
        ],
        seen: const [seen],
        failures: const [
          ExtensionFailureWrite(
            id: failed,
            kind: ExtensionFailureKinds.install,
            message: message,
            appVersion: '3.0.0',
          ),
        ],
      ),
    );
    final first = await dump(byStores.db);
    expect(await dump(byApply.db), first);
    expect(rowOf(first, repoA)['name'], 'Repo A');
    expect(first['plugins']!.single['seen_at_ms'], at.millisecondsSinceEpoch);
    for (final rig in [byStores, byApply]) {
      final texts = [
        (await rig.failures.list()).single.message,
        rowOf(await dump(rig.db), repoB)['last_error']! as String,
      ];
      for (final text in texts) {
        expect(text, contains('x.test'));
        expect(text, isNot(contains('k3y')));
        expect(text, isNot(contains('abc')));
      }
    }

    // Then a check that fails, the failure again and the mark again.
    await byStores.repos.recordCheck(
      sky,
      repoA,
      at: later,
      error: message,
      name: 'Not written',
    );
    await byStores.failures.record(
      failed,
      ExtensionFailureKinds.install,
      message,
    );
    await byStores.plugins.markSeen([seen]);
    await byApply.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        checks: [
          ExtensionRepositoryCheck(
            url: repoA,
            at: later,
            error: message,
            name: 'Not written',
          ),
        ],
        seen: const [seen],
        failures: const [
          ExtensionFailureWrite(
            id: failed,
            kind: ExtensionFailureKinds.install,
            message: message,
          ),
        ],
      ),
    );
    final second = await dump(byStores.db);
    expect(await dump(byApply.db), second);
    expect(rowOf(second, repoA)['name'], 'Repo A');
    expect(second['failures']!.single['attempts'], 2);
  });

  test("apply asserts that an added repository is of its write's "
      'system', () async {
    final rig = _Rig(AppDatabase.memory());
    final before = await dump(rig.db);
    final cloudStream = ExtensionRepository(
      system: ExtensionSystem.cloudstream,
      url: repoB,
      kind: ExtensionRepository.repositoryKind,
      state: ExtensionRepository.activeState,
      addedAt: ms(1000),
    );

    await expectLater(
      rig.catalog.apply(
        ExtensionCatalogWrite(system: sky, at: at, added: [cloudStream]),
      ),
      throwsA(isA<AssertionError>()),
    );
    expect(await dump(rig.db), before);
  });

  test('apply refuses a cancelled failure, as record does, and writes '
      'nothing', () async {
    final rig = _Rig(AppDatabase.memory());
    await rig.repos.upsert(repo(repoA));
    final before = await dump(rig.db);

    await expectLater(
      rig.catalog.apply(
        ExtensionCatalogWrite(
          system: sky,
          at: at,
          checks: [ExtensionRepositoryCheck(url: repoA, at: at, name: 'A')],
          failures: const [
            ExtensionFailureWrite(
              id: failedId,
              kind: 'cancelled',
              message: 'a cancel',
            ),
          ],
        ),
      ),
      throwsArgumentError,
    );
    expect(await dump(rig.db), before);
  });

  test('an install switches one that was removed on again, and leaves the '
      'switch of one that is updated', () async {
    final rig = _Rig(AppDatabase.memory());
    const x = ExtensionId(sky, 'com.x');
    ExtensionCatalogWrite installing({String? over, required String version}) =>
        ExtensionCatalogWrite(
          system: sky,
          at: at,
          installs: [
            ExtensionPluginInstall(
              id: x,
              expectedVersion: over,
              expectedRepositoryUrl: repoA,
              version: version,
              repositoryUrl: repoA,
            ),
          ],
        );
    await rig.plugins.setInstalled(x, version: '1', repositoryUrl: repoA);
    await rig.plugins.setEnabled(x, false);

    await rig.catalog.apply(installing(over: '1', version: '2'));
    expect((await rig.plugins.get(x))!.enabled, isFalse);

    await rig.plugins.setUninstalled(x);
    await rig.catalog.apply(installing(version: '2'));
    final again = (await rig.plugins.get(x))!;
    expect([again.installedVersion, again.enabled], ['2', true]);
  });

  test("apply never writes a person's choices", () async {
    final rig = _Rig(AppDatabase.memory());
    const x = ExtensionId(sky, 'com.x');
    await rig.plugins.setInstalled(x, version: '1', repositoryUrl: repoA);
    await rig.plugins.setEnabled(x, false);
    await rig.plugins.setPinned(x, true);
    await rig.plugins.setCustomBaseUrl(x, 'https://base.test');
    await rig.repos.upsert(repo(repoA, position: 5, enabled: false));
    // The five choices, as the person left them.
    Future<void> expectChoicesKept() async {
      final plugin = (await rig.plugins.get(x))!;
      expect(
        [plugin.enabled, plugin.pinned, plugin.customBaseUrl],
        [false, true, 'https://base.test'],
      );
      final repository = (await rig.repos.list(sky)).single;
      expect([repository.position, repository.enabled], [5, false]);
    }

    // An install, a check and an add of the same url, a state and a move.
    final applied = await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        states: const {repoA: ExtensionRepository.removedState},
        added: [repo(repoA)],
        checks: [
          ExtensionRepositoryCheck(
            url: repoA,
            at: at,
            listingJson: '[]',
            updatedAt: at,
            name: 'A',
          ),
        ],
        installs: const [
          ExtensionPluginInstall(
            id: x,
            expectedVersion: '1',
            expectedRepositoryUrl: repoA,
            version: '2',
            repositoryUrl: repoA,
            name: 'X',
            detailsJson: '{"x":2}',
          ),
        ],
        moves: const [ExtensionSourceMove(id: x, from: repoA, to: repoB)],
      ),
    );

    expect(applied.installed, {x});
    expect(applied.moved, {x});
    expect(applied.added, isEmpty);
    await expectChoicesKept();
    final plugin = (await rig.plugins.get(x))!;
    expect(
      [plugin.installedVersion, plugin.name, plugin.repositoryUrl],
      ['2', 'X', repoB],
    );
    final repository = (await rig.repos.list(sky)).single;
    expect(
      [repository.state, repository.name, repository.lastCheckedAt],
      [ExtensionRepository.removedState, null, at],
      reason: 'the state and the check were written, but for the name',
    );

    // A re-add: the state back to active, and the source moved back.
    final again = await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        states: const {repoA: ExtensionRepository.activeState},
        moves: const [ExtensionSourceMove(id: x, from: repoB, to: repoA)],
      ),
    );

    expect(again.moved, {x});
    await expectChoicesKept();
    expect((await rig.plugins.get(x))!.repositoryUrl, repoA);
    expect(
      (await rig.repos.list(sky)).single.state,
      ExtensionRepository.activeState,
    );
  });

  test('an add over an existing row leaves it', () async {
    final rig = _Rig(AppDatabase.memory());
    await rig.repos.upsert(
      ExtensionRepository(
        system: sky,
        url: repoA,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        name: 'Old A',
        position: 2,
        enabled: false,
        addedAt: ms(10),
        lastUpdatedAt: ms(30),
        etag: 'old',
      ),
    );
    await rig.repos.recordCheck(
      sky,
      repoA,
      at: ms(20),
      listingJson: '{"old":1}',
    );
    await rig.repos.upsert(
      repo(repoB, state: ExtensionRepository.removedState, position: 4),
    );
    final before = await rig.repos.withListings(sky);

    final applied = await rig.catalog.apply(
      ExtensionCatalogWrite(
        system: sky,
        at: at,
        added: [
          repo(repoA, name: 'New A'),
          repo(repoB, name: 'New B'),
        ],
      ),
    );

    expect(applied.added, isEmpty);
    expect(await rig.repos.withListings(sky), before);
  });

  // Ruling 2H-82: a SkyStream or CloudStream removal drops its row's stored
  // listing and etag in its own write, so the removed row neither counts
  // toward its system's listings nor is decoded again.
  test(
    "a dropped listing goes with its row's etag, in the write's own "
    'transaction, and the rest of the row stays: its state, place, switch, '
    'name and times; another row, and a row of another system at the same '
    'address, keep theirs, and no row is made for an address with none',
    () async {
      final rig = _Rig(AppDatabase.memory());
      await rig.repos.upsert(
        ExtensionRepository(
          system: sky,
          url: repoA,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          name: 'A',
          position: 2,
          enabled: false,
          addedAt: ms(10),
          lastUpdatedAt: ms(30),
          etag: '"a"',
        ),
      );
      await rig.repos.recordCheck(
        sky,
        repoA,
        at: ms(20),
        etag: '"a"',
        listingJson: '{"lists":[{"etag":"\\"l\\""}]}',
      );
      await rig.repos.upsert(repo(repoB, position: 3));
      await rig.repos.recordCheck(
        sky,
        repoB,
        at: ms(20),
        listingJson: '{"b":1}',
      );
      const cs = ExtensionSystem.cloudstream;
      await rig.repos.upsert(
        ExtensionRepository(
          system: cs,
          url: repoA,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: ms(10),
          etag: '"cs"',
        ),
      );
      await rig.repos.recordCheck(
        cs,
        repoA,
        at: ms(20),
        listingJson: '{"cs":1}',
      );
      final before = await rig.repos.withListings(sky);
      final other = await rig.repos.withListings(cs);

      await rig.catalog.apply(
        ExtensionCatalogWrite(
          system: sky,
          at: at,
          states: const {repoA: ExtensionRepository.removedState},
          droppedListings: const [repoA, repoGone],
        ),
      );

      final after = await rig.repos.withListings(sky);
      expect(after, hasLength(2), reason: 'no row is made for repoGone');
      final gone = removedAddressOf(repoA);
      final (:row, :listingJson) = after.singleWhere((e) => e.row.url == gone);
      expect(listingJson, isNull);
      expect(row.etag, isNull);
      final was = before.singleWhere((e) => e.row.url == repoA).row;
      expect(
        [
          row.state,
          row.position,
          row.enabled,
          row.name,
          row.addedAt,
          row.lastCheckedAt,
          row.lastUpdatedAt,
        ],
        [
          ExtensionRepository.removedState,
          was.position,
          was.enabled,
          null,
          was.addedAt,
          was.lastCheckedAt,
          was.lastUpdatedAt,
        ],
      );
      expect(
        after.singleWhere((e) => e.row.url == repoB),
        before.singleWhere((e) => e.row.url == repoB),
      );
      expect(await rig.repos.withListings(cs), other);
    },
  );

  test('no Nuvio row is made but by a choice', () async {
    final rig = _Rig(AppDatabase.memory());
    final scraper = ExtensionIds.nuvio('https://n.test/manifest.json', 'x');

    await rig.plugins.upsert(
      ExtensionPluginRecord(id: scraper, installedVersion: '1'),
    );
    await rig.plugins.markSeen([scraper]);
    await rig.plugins.setInstalled(scraper, version: '1');
    await rig.plugins.markChecked(scraper, at);
    await rig.plugins.setPinned(scraper, true);
    await rig.plugins.setCustomBaseUrl(scraper, 'https://base.test');
    expect(await rig.plugins.list(ExtensionSystem.nuvio), isEmpty);

    ExtensionCatalogWrite installAndSee() => ExtensionCatalogWrite(
      system: ExtensionSystem.nuvio,
      at: at,
      installs: [
        ExtensionPluginInstall(
          id: scraper,
          expectedVersion: null,
          expectedRepositoryUrl: null,
          version: '1',
        ),
      ],
      seen: [scraper],
    );
    final applied = await rig.catalog.apply(installAndSee());
    expect(applied.installed, isEmpty);
    expect(await rig.plugins.list(ExtensionSystem.nuvio), isEmpty);

    await rig.plugins.setEnabled(scraper, false);
    expect(await rig.plugins.list(ExtensionSystem.nuvio), [
      ExtensionPluginRecord(id: scraper, enabled: false),
    ]);

    // apply skips the id even once its choice row is there.
    expect((await rig.catalog.apply(installAndSee())).installed, isEmpty);
    expect(await rig.plugins.list(ExtensionSystem.nuvio), [
      ExtensionPluginRecord(id: scraper, enabled: false),
    ]);
  });

  test(
    'apply interleaves with the stores\' own writes without a deadlock',
    () async {
      const x = ExtensionId(sky, 'com.x');
      // Round i: the person's switch, a failure, a check, then an action that
      // checks again, fails again, and installs version i over i - 1.
      List<Future<Object?> Function()> writes(_Rig rig) => [
        for (var i = 0; i < 20; i++) ...[
          () => rig.plugins.setEnabled(x, i.isOdd),
          () => rig.failures.record(
            x,
            ExtensionFailureKinds.install,
            'record $i',
          ),
          () => rig.repos.recordCheck(
            sky,
            repoA,
            at: ms(10 * i + 1),
            listingJson: '"check $i"',
          ),
          () => rig.catalog.apply(
            ExtensionCatalogWrite(
              system: sky,
              at: ms(10 * i + 2),
              checks: [
                ExtensionRepositoryCheck(
                  url: repoA,
                  at: ms(10 * i + 2),
                  listingJson: '"apply $i"',
                ),
              ],
              installs: [
                ExtensionPluginInstall(
                  id: x,
                  expectedVersion: i == 0 ? null : '${i - 1}',
                  expectedRepositoryUrl: i == 0 ? null : repoA,
                  version: '$i',
                  repositoryUrl: repoA,
                ),
              ],
              failures: [
                ExtensionFailureWrite(
                  id: x,
                  kind: ExtensionFailureKinds.install,
                  message: 'apply $i',
                ),
              ],
            ),
          ),
        ],
      ];
      Future<_Rig> seeded() async {
        final rig = _Rig(AppDatabase.memory(), clock: steppingClock());
        await rig.repos.upsert(repo(repoA));
        return rig;
      }

      final issued = await seeded();
      await Future.wait([for (final write in writes(issued)) write()])
          .timeout(const Duration(seconds: 5));

      final awaited = await seeded();
      for (final write in writes(awaited)) {
        await write();
      }
      expect(await dump(issued.db), await dump(awaited.db));
      final plugin = (await issued.plugins.get(x))!;
      expect([plugin.installedVersion, plugin.enabled], ['19', true]);
      expect(await issued.repos.listing(sky, repoA), '"apply 19"');
      final failure = (await issued.failures.list()).single;
      expect([failure.message, failure.attempts], ['apply 19', 40]);
    },
  );

  test('the three stores write on the queue apply writes on, one queue per '
      'database', () async {
    final rig = _Rig(AppDatabase.memory());
    final other = _Rig(AppDatabase.memory());
    expect(
      identical(extensionWriteQueue(rig.db), extensionWriteQueue(rig.db)),
      isTrue,
    );
    expect(
      identical(extensionWriteQueue(rig.db), extensionWriteQueue(other.db)),
      isFalse,
    );
    const x = ExtensionId(sky, 'com.x');
    const y = ExtensionId(sky, 'com.y');
    await rig.repos.upsert(repo(repoA));
    final gate = Completer<void>();
    final held = extensionWriteQueue(rig.db).run(() => gate.future);

    final writes = <Future<Object?>>[
      rig.repos.recordCheck(sky, repoA, at: at, listingJson: '[1]'),
      rig.plugins.setEnabled(x, false),
      rig.failures.record(x, ExtensionFailureKinds.install, 'm'),
      rig.catalog.apply(
        ExtensionCatalogWrite(system: sky, at: at, seen: const [y]),
      ),
    ];
    // Another database's writes do not wait for this one's queue.
    await other.plugins.setEnabled(x, false);
    await pumpEventQueue();

    expect(await rig.repos.listing(sky, repoA), isNull);
    expect(await rig.plugins.list(sky), isEmpty);
    expect(await rig.failures.list(), isEmpty);

    gate.complete();
    await held;
    await Future.wait(writes);
    expect(await rig.repos.listing(sky, repoA), '[1]');
    expect([for (final p in await rig.plugins.list(sky)) p.id], [x, y]);
    expect(await rig.failures.list(), hasLength(1));
  });
}
