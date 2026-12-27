// The app's side of one SkyStream runtime (plan 2H-5, Rulings 2H-1, 2H-2 and
// 2H-17): what a SkyStreamJoin registers on its runtime as the installed
// SkyStream rows change, over a real plugin store on an in-memory database and
// a real runtime over a real pool. A plugin's code is the plugin.js in its
// folder under the test's plugin root, read at its first call; the calls run
// real worker isolates on the host QuickJS library (LIBQUICKJSC_TEST_PATH,
// which tool/check.sh sets). The join follows its rows on the follower
// Stremio's and Nuvio's joins share (Ruling 2H-35), whose rules Nuvio's join
// tests pin too.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async' show Completer;
import 'dart:convert' show jsonEncode, utf8;
import 'dart:io' show Directory, File;
import 'dart:isolate' show TransferableTypedData;
import 'dart:typed_data' show Uint8List;

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryExecutorUser, QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/app/extensions/skystream_join.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, homeProvidersOf;

import '../../support/no_stream_addresses.dart';
import '../support/held_failure_store.dart';

const _repoA = 'https://a.invalid/listing';
const _repoB = 'https://b.invalid/listing';

ExtensionId _id(String packageName) =>
    ExtensionId(ExtensionSystem.skystream, packageName);

/// The details an install stores for [packageName] at [version] from
/// [repository]: its `meta.json` (Ruling 2H-2).
String _details(String packageName, int version, String repository) =>
    jsonEncode({
      'packageName': packageName,
      'name': 'Plugin $packageName',
      'version': version,
      'baseUrl': 'https://site.test',
      'repositoryId': 'invalid.repo',
      'repositoryUrl': repository,
    });

/// A plugin store whose bulk read a test can hold, or fail.
final class _GatedPlugins extends ExtensionPluginStore {
  _GatedPlugins(super.db);

  /// The reads begun while [holding], each held until its completer
  /// completes.
  final held = <Completer<void>>[];
  bool holding = false;
  Object? failWith;

  /// How many bulk reads were begun.
  int reads = 0;

  @override
  Future<List<(ExtensionPluginRecord, String?)>> installedWithDetails(
    ExtensionSystem system,
  ) async {
    reads++;
    final rows = await super.installedWithDetails(system);
    final failure = failWith;
    if (failure != null) throw failure;
    if (holding) {
      final gate = Completer<void>();
      held.add(gate);
      await gate.future;
    }
    return rows;
  }
}

/// Plugin HTTP that answers every request 200 with `{}`, keeping each, and
/// holds each while [hold] gives a completer.
final class _HeldHttp implements ExtensionHttp {
  final requests = <ExtensionHttpRequest>[];
  Completer<void>? _hold;

  /// Holds the requests from now until the completer completes, or the test
  /// ends.
  Completer<void> hold() {
    final hold = _hold = Completer<void>();
    addTearDown(() {
      if (!hold.isCompleted) hold.complete();
    });
    return hold;
  }

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    requests.add(request);
    await _hold?.future;
    final bytes = Uint8List.fromList(utf8.encode('{}'));
    return ExtensionHttpResponse(
      statusCode: 200,
      headers: const {
        'content-type': ['application/json'],
      },
      finalUrl: request.url,
      body: TransferableTypedData.fromList([bytes]),
      head: bytes,
    );
  }
}

final class _NoClearance implements ClearanceAccess {
  const _NoClearance();

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => false;

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;
}

/// Counts what a database is asked: each statement opens it first.
final class _Asked extends QueryInterceptor {
  var times = 0;

  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) {
    times++;
    return super.ensureOpen(executor, user);
  }
}

final class _Rig {
  _Rig(
    this.db,
    this.store,
    this.failures,
    this.root,
    this.http,
    this.pool,
    this.runtime,
    this.data,
  );

  final AppDatabase db;
  final _GatedPlugins store;

  /// The failure rows: the pool's, and the join's `load` rows.
  final HeldFailureStore failures;
  final Directory root;
  final _HeldHttp http;
  final JsPool pool;
  final SkyStreamRuntime runtime;

  /// The plugins' own values, which the pool's bridge reads.
  final ExtensionDataStore data;
  final lines = <(String, bool)>[];
  SkyStreamJoin? join;

  /// Attaches a join to [runtime] over the rig's stores and plugin root, its
  /// rows made sources by [readSources], after the join it replaces is
  /// detached ([after]).
  SkyStreamJoin attach({
    SkyStreamSourcesReader readSources = SkyStreamPluginSource.readAll,
    Stream<SettledSettings> Function()? settled,
    Future<void>? after,
  }) => join = SkyStreamJoin.attach(
    runtime,
    plugins: () => store,
    pluginRoot: () => root.path,
    failures: () => failures,
    settled: settled ?? () => data.settled,
    log: (line, {bool warning = false}) => lines.add((line, warning)),
    readSources: readSources,
    after: after,
  );

  /// The message of each SkyStream plugin's `load` row, by plugin.
  Future<Map<ExtensionId, String>> loadRows() async => {
    for (final row in await failures.list(system: ExtensionSystem.skystream))
      if (row.kind == ExtensionFailureKinds.load) row.id: row.message,
  };

  /// Waits, in real time, until the `load` rows pass [test].
  Future<void> untilLoadRows(
    bool Function(Map<ExtensionId, String> rows) test,
  ) async {
    for (var i = 0; i < 400 && !test(await loadRows()); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(test(await loadRows()), isTrue, reason: 'the rows did not come');
  }

  /// The view's entries, as the searchable-providers view makes them of the
  /// rows, the `load` rows and the runtime's list.
  Future<SearchableProviders> view() async => searchableProvidersOf(
    SearchableInputs(
      skyStreamPlugins: await store.list(ExtensionSystem.skystream),
      loadFailed: (await loadRows()).keys.toSet(),
      skyStreamRegistered: runtime.registered,
    ),
  );

  /// Installs [packageName] at [version] from [repository], as an install or
  /// an update writes its row, and switches it off unless [enabled].
  Future<void> install(
    String packageName, {
    int version = 1,
    String repository = _repoA,
    bool enabled = true,
  }) async {
    await store.setInstalled(
      _id(packageName),
      version: '$version',
      repositoryUrl: repository,
      name: 'Plugin $packageName',
      detailsJson: _details(packageName, version, repository),
    );
    if (!enabled) await store.setEnabled(_id(packageName), false);
  }

  /// Writes [script] as [packageName]'s `plugin.js`, after the helpers each
  /// synthetic plugin gets.
  void writePlugin(String packageName, String script) {
    final folder = Directory('${root.path}/$packageName')
      ..createSync(recursive: true);
    File('${folder.path}/plugin.js').writeAsStringSync('''
function item(title) {
  return { title: title, url: 'https://site.test/' + title, posterUrl: '' };
}
function ok(data) { return { success: true, data: data }; }
$script
''');
  }

  /// The provider of [packageName]'s own namespace: null while the package
  /// is not registered.
  SkyStreamProvider? providerOf(String packageName) =>
      runtime.provider(SkyStreamRuntime.baseNamespaceOf(packageName));

  /// Waits, in real time, until [test] holds.
  Future<void> until(bool Function() test) async {
    for (var i = 0; i < 400 && !test(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(test(), isTrue, reason: 'it did not come to hold');
  }

  /// Gives what is in flight the time to finish.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 150));
}

_Rig _rig() {
  final db = AppDatabase.memory();
  final root = Directory.systemTemp.createTempSync('skystream_join_');
  final http = _HeldHttp();
  final scheduler = LaneScheduler(
    limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
  );
  final data = ExtensionDataStore(db);
  final failures = HeldFailureStore(db);
  final pool = JsPool(
    scheduler: scheduler,
    limits: const RuntimeLimits(
      jsConcurrency: 1,
      cs3Concurrency: 1,
      jsHeapStartMb: 64,
      jsHeapSafeMaxMb: 256,
      botCheckPages: 1,
      imageMemoryCacheMb: 32,
    ),
    bridge: MainBridge(http: http, clearance: const _NoClearance(), data: data),
    failures: failures,
    reportError: (worker, error, stack) {},
  );
  final runtime = SkyStreamRuntime(
    pool: pool,
    data: data,
    addresses: NoStreamAddresses(),
    clearance: const _NoClearance(),
  );
  final rig = _Rig(
    db,
    _GatedPlugins(db),
    failures,
    root,
    http,
    pool,
    runtime,
    data,
  );
  addTearDown(() async {
    rig.store.holding = false;
    for (final gate in rig.store.held) {
      if (!gate.isCompleted) gate.complete();
    }
    await rig.join?.dispose();
    await runtime.close();
    await pool.close();
    await scheduler.close();
    await db.close();
    root.deleteSync(recursive: true);
  });
  return rig;
}

void main() {
  test('the join registers the installed, enabled rows, follows installs, '
      'updates, uninstalls and switches, and a stale read loses', () async {
    final rig = _rig();
    await rig.install('com.test.a');
    await rig.install('com.test.b', enabled: false);
    await rig.store.markSeen([_id('com.test.seen')]);
    rig.attach();
    await rig.until(() => rig.providerOf('com.test.a') != null);
    await rig.settle();
    expect(rig.providerOf('com.test.b'), isNull, reason: 'switched off');
    expect(rig.providerOf('com.test.seen'), isNull, reason: 'not installed');
    final a = rig.providerOf('com.test.a')!;
    expect(a.source.folder?.path, '${rig.root.path}/com.test.a');
    expect(a.source.script, isNull, reason: 'its code is read at a call');
    expect(a.source.manifest['repositoryUrl'], _repoA);
    expect(rig.pool.stats.workers, 0, reason: 'nothing ran');

    // An install, an update, an uninstall, and the switches.
    await rig.install('com.test.c');
    await rig.until(() => rig.providerOf('com.test.c') != null);
    await rig.install('com.test.a', version: 2);
    await rig.until(() => rig.providerOf('com.test.a')?.source.version == 2);
    await rig.store.setUninstalled(_id('com.test.c'));
    await rig.until(() => rig.providerOf('com.test.c') == null);
    await rig.store.setEnabled(_id('com.test.b'), true);
    await rig.until(() => rig.providerOf('com.test.b') != null);
    await rig.store.setEnabled(_id('com.test.a'), false);
    await rig.until(() => rig.providerOf('com.test.a') == null);
    expect(rig.providerOf('com.test.b'), isNotNull);

    // The older read holds b and d; the newer one d alone, and lands first.
    rig.store.holding = true;
    await rig.install('com.test.d');
    await rig.until(() => rig.store.held.length == 1);
    await rig.store.setUninstalled(_id('com.test.b'));
    await rig.until(() => rig.store.held.length == 2);
    rig.store.held[1].complete();
    await rig.until(
      () =>
          rig.providerOf('com.test.d') != null &&
          rig.providerOf('com.test.b') == null,
    );
    rig.store.held[0].complete();
    await rig.settle();
    expect(
      rig.providerOf('com.test.b'),
      isNull,
      reason: 'the older read was dropped',
    );
    expect(rig.providerOf('com.test.d'), isNotNull);
    expect(rig.lines, isEmpty);
  });

  // Plan 6C-4: it stays installed, and is not run.
  test('a plugin whose files are missing is unregistered, with no load row, '
      'and registered again at the same version once they are back', () async {
    final rig = _rig();
    await rig.install('com.test.a');
    await rig.install('com.test.b');
    rig.attach();
    await rig.until(() => rig.providerOf('com.test.a') != null);

    await rig.failures.record(
      _id('com.test.a'),
      ExtensionFailureKinds.install,
      'files missing',
    );
    await rig.until(() => rig.providerOf('com.test.a') == null);
    await rig.settle();
    expect(rig.providerOf('com.test.b'), isNotNull);
    expect(await rig.loadRows(), isEmpty);
    expect(
      [for (final one in (await rig.view()).providers) one.plugin],
      [_id('com.test.b')],
      reason: 'neither searched nor offered',
    );

    await rig.failures.clear(
      _id('com.test.a'),
      kind: ExtensionFailureKinds.install,
    );
    await rig.until(() => rig.providerOf('com.test.a') != null);
  });

  // The final review's M1: an emission re-reads every enabled row, and the
  // runtime tells an unchanged one by its manifest's key, which readAll made
  // on its worker: nothing is encoded on the UI isolate.
  test('an emission whose other rows are unchanged keeps their '
      'registrations, and makes no manifest key on the UI isolate', () async {
    final rig = _rig();
    await rig.install('com.test.a');
    rig.attach();
    await rig.until(() => rig.providerOf('com.test.a') != null);
    await rig.settle();
    final first = rig.providerOf('com.test.a');
    SkyStreamPluginSource.debugManifestKeysMadeHere = 0;

    await rig.install('com.test.b');
    await rig.until(() => rig.providerOf('com.test.b') != null);
    await rig.settle();

    expect(rig.providerOf('com.test.a'), same(first));
    expect(SkyStreamPluginSource.debugManifestKeysMadeHere, 0);
    expect(rig.lines, isEmpty);
  });

  test('a same-version change of repositoryUrl registers again: the old slot '
      'drains', () async {
    final rig = _rig();
    const name = 'com.test.moved';
    // Its search answers the repository its manifest names, once its fetch
    // has an answer.
    rig.writePlugin(name, '''
function search(q, cb) {
  http_get('https://site.test/held', {}).then(function () {
    cb(ok([item(manifest.repositoryUrl)]));
  });
}
''');
    await rig.install(name);
    rig.attach();
    await rig.until(() => rig.providerOf(name) != null);
    final first = rig.providerOf(name)!;
    final hold = rig.http.hold();
    final held = first.search('q', scope: CallScope());
    await rig.until(() => rig.http.requests.length == 1);
    // A pin, or an install of the same version from another repository: the
    // row's repositoryUrl and its details move together.
    await rig.install(name, repository: _repoB);
    await rig.until(() => !identical(rig.providerOf(name), first));
    final second = rig.providerOf(name)!;
    expect(second.source.version, 1);
    expect(second.source.manifest['repositoryUrl'], _repoB);
    expect(rig.pool.stats.slotsPerWorker, [1], reason: 'the old slot drains');
    hold.complete();
    expect(
      (await held).single.title,
      _repoA,
      reason: 'the call in flight answered on the old registration',
    );
    await rig.until(() => rig.pool.stats.slotsPerWorker.single == 0);
    expect((await second.search('q', scope: CallScope())).single.title, _repoB);
  });

  test("a write that changes no installed row's id, version, switch, custom "
      'base URL or repository reads nothing; a custom base URL reads again, '
      "and the row's reaches the runtime", () async {
    final rig = _rig();
    await rig.install('com.test.a');
    rig.attach();
    await rig.until(() => rig.providerOf('com.test.a') != null);
    await rig.settle();
    final reads = rig.store.reads;
    await rig.store.markSeen([_id('com.test.seen')]);
    await rig.store.markChecked(_id('com.test.a'), DateTime.utc(2026, 11, 18));
    await rig.store.setPinned(_id('com.test.a'), true);
    await rig.store.setInstalled(
      const ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Other'),
      version: '1',
      detailsJson: '{}',
    );
    await rig.settle();
    expect(rig.store.reads, reads, reason: 'no key of an installed row moved');

    await rig.store.setCustomBaseUrl(_id('com.test.a'), 'https://mirror.test');
    await rig.until(
      () =>
          rig.providerOf('com.test.a')?.customBaseUrl == 'https://mirror.test',
    );
    expect(rig.store.reads, reads + 1);
  });

  test('a read that fails keeps what is registered, is warned of by its error '
      'type alone, and the next change reads again; a row whose details '
      'cannot be read is left out by its label', () async {
    final rig = _rig();
    await rig.install('com.test.a');
    rig.attach();
    await rig.until(() => rig.providerOf('com.test.a') != null);

    rig.store.failWith = StateError('the disk at /secret is gone');
    await rig.install('com.test.b');
    await rig.until(() => rig.lines.isNotEmpty);
    await rig.settle();
    expect(rig.lines.toSet(), {
      ('SkyStream plugins could not be read (StateError)', true),
    });
    expect(rig.providerOf('com.test.a'), isNotNull, reason: 'kept');
    expect(rig.providerOf('com.test.b'), isNull);

    rig.store.failWith = null;
    rig.lines.clear();
    await rig.store.setInstalled(
      _id('com.test.broken'),
      version: '1',
      detailsJson: '{"secret": ',
    );
    await rig.until(() => rig.providerOf('com.test.b') != null);
    await rig.settle();
    expect(rig.providerOf('com.test.a'), isNotNull);
    expect(rig.providerOf('com.test.broken'), isNull);
    expect(rig.lines, [
      (
        'SkyStream plugin skystream:com.test.broken has no readable details; '
            'skipped',
        true,
      ),
    ]);
  });

  // Plan 2J (Task 2J-5): a row the join skips would read pending for good in
  // the searchable-providers view, which a load row reads as failed. The
  // join's own load rows are in its words; the pool's, in others, stay.
  group('the load rows (Ruling 2J-23, M10; Ruling 2J-25, C-M6)', () {
    test("a row whose details can't be read gets a load row, and loses it "
        'once it registers', () async {
      // In the view, the row then reads failed, not pending.
      final rig = _rig();
      await rig.install('com.test.a');
      await rig.store.setInstalled(
        _id('com.test.broken'),
        version: '1',
        detailsJson: '{"secret": ',
      );
      rig.attach();
      await rig.untilLoadRows((rows) => rows.isNotEmpty);
      expect(await rig.loadRows(), {
        _id('com.test.broken'):
            'unexpected: [badDownload] its details could not be read',
      });
      expect(rig.providerOf('com.test.a'), isNotNull);
      final skipped = await rig.view();
      expect(
        skipped.entryFor(_id('com.test.broken'))?.state,
        SearchableState.failed,
      );
      expect(skipped.entryFor(_id('com.test.a'))?.state, SearchableState.ready);

      // Another read skips it again: the row it has stands, written once.
      await rig.install('com.test.c');
      await rig.until(() => rig.providerOf('com.test.c') != null);
      await rig.settle();
      final rows = await rig.failures.list(system: ExtensionSystem.skystream);
      expect(
        [for (final row in rows) (row.id, row.kind, row.attempts)],
        [(_id('com.test.broken'), ExtensionFailureKinds.load, 1)],
      );

      // An update whose details read: it registers, and its row goes.
      await rig.install('com.test.broken', version: 2);
      await rig.until(() => rig.providerOf('com.test.broken') != null);
      await rig.untilLoadRows((rows) => rows.isEmpty);
      final registered = await rig.view();
      expect(
        registered.entryFor(_id('com.test.broken'))?.state,
        SearchableState.ready,
      );
      // Each read that skipped it said so; nothing else was warned of.
      expect(rig.lines.toSet(), {
        (
          'SkyStream plugin skystream:com.test.broken has no readable '
              'details; skipped',
          true,
        ),
      });
    });

    test('at attach, a plugin that registers loses a load row with the '
        "join's text from an earlier run, and keeps the pool's", () async {
      final rig = _rig();
      await rig.install('com.test.a');
      await rig.install('com.test.b');
      await rig.install('com.test.off', enabled: false);
      // An earlier run's rows: the join's for a; the pool's for b, in its own
      // words. The store drops the one for off, which is switched off: no page
      // may say that it would not load.
      for (final (packageName, message) in [
        ('com.test.a', 'its details could not be read'),
        ('com.test.b', 'SyntaxError: unexpected token'),
        ('com.test.off', 'its details could not be read'),
      ]) {
        await rig.failures.record(
          _id(packageName),
          ExtensionFailureKinds.load,
          message,
        );
      }
      rig.attach();
      await rig.until(
        () =>
            rig.providerOf('com.test.a') != null &&
            rig.providerOf('com.test.b') != null,
      );
      await rig.untilLoadRows((rows) => rows.length == 1);
      await rig.settle();
      expect(await rig.loadRows(), {
        _id('com.test.b'): 'SyntaxError: unexpected token',
      });
      expect(rig.lines, isEmpty);
    });

    // Ruling 2J-40, the review's M2 (probe D): a switched-off row is read by
    // nothing, so nothing says it could not be read.
    test('a switched-off row gets no load row, readable or not', () async {
      final rig = _rig();
      await rig.install('com.test.a');
      await rig.install('com.test.off', enabled: false);
      await rig.store.setInstalled(
        _id('com.test.broken'),
        version: '1',
        detailsJson: '{"secret": ',
      );
      await rig.store.setEnabled(_id('com.test.broken'), false);
      rig.attach();
      await rig.until(() => rig.providerOf('com.test.a') != null);
      await rig.settle();
      expect(await rig.loadRows(), isEmpty);
    });

    // Ruling 2J-40, the review's M5: when the runtime is built again, the
    // join of the old one is detached, and the new join's first read of the
    // load rows waits for it. So a write of the old join, already begun,
    // lands before the new join reads, and never after.
    test('a join writes no failure row after it is detached: a write that '
        'would land after a runtime rebuild lands before the next join '
        'reads', () async {
      final rig = _rig();
      await rig.install('com.test.a');
      await rig.store.setInstalled(
        _id('com.test.x'),
        version: '1',
        detailsJson: '{"secret": ',
      );
      // The old join's write for x begins, and is held.
      rig.failures.holdRecords = Completer<void>();
      final old = rig.attach();
      await rig.until(() => rig.failures.recordsWaiting == 1);
      // The runtime built again: the old join is detached, x's details are
      // fixed, and a new join attaches after it.
      final detached = old.dispose();
      await rig.install('com.test.x', version: 2);
      rig.attach(after: detached);
      await rig.until(() => rig.providerOf('com.test.x') != null);
      await rig.settle();
      expect(await rig.loadRows(), isEmpty, reason: 'still held');
      rig.failures.holdRecords!.complete();
      rig.failures.holdRecords = null;
      await detached;
      // x registered: the old join's row lands, and the new join clears it.
      await rig.untilLoadRows((rows) => rows.isEmpty);
      await rig.settle();
      expect(await rig.loadRows(), isEmpty);
    });
  });

  test('dispose stops following, and a read already running registers '
      'nothing; with unregister it lets go of what it registered', () async {
    final rig = _rig();
    await rig.install('com.test.a');
    final join = rig.attach();
    await rig.until(() => rig.providerOf('com.test.a') != null);
    rig.store.holding = true;
    await rig.install('com.test.b');
    await rig.until(() => rig.store.held.length == 1);
    await join.dispose();
    rig.store.held.single.complete();
    await rig.settle();
    expect(rig.providerOf('com.test.b'), isNull, reason: 'it was running');
    expect(rig.providerOf('com.test.a'), isNotNull, reason: 'left registered');
    rig.store.holding = false;
    await rig.install('com.test.c');
    await rig.settle();
    expect(rig.providerOf('com.test.c'), isNull, reason: 'it follows no more');

    final second = rig.attach();
    await rig.until(() => rig.providerOf('com.test.c') != null);
    await second.dispose(unregister: true);
    expect(rig.providerOf('com.test.a'), isNull);
    expect(rig.providerOf('com.test.b'), isNull);
    expect(rig.providerOf('com.test.c'), isNull);
    await second.dispose(unregister: true);
  });

  // The follower's rules, as Nuvio's join tests pin them on it
  // (nuvio_join_test.dart): a read is stale at each of its steps, the making
  // of its sources off the UI isolate too; a stale read that fails changes
  // nothing; and a failed read makes the next emission read again.
  group("the follower's rules (Ruling 2H-35)", () {
    test('an older read whose sources are made after a newer read landed '
        'does not win', () async {
      final rig = _rig();
      await rig.install('com.test.a');
      final made = Completer<void>();
      var reads = 0;
      rig.attach(
        readSources: (rows, {required pluginRoot, log}) async {
          final sources = await SkyStreamPluginSource.readAll(
            rows,
            pluginRoot: pluginRoot,
            log: log,
          );
          // The first read's sources come back only once the test says.
          if (reads++ == 0) await made.future;
          return sources;
        },
      );
      await rig.until(() => reads == 1);
      // A newer change: its read holds a and b, and lands first.
      await rig.install('com.test.b');
      await rig.until(
        () =>
            rig.providerOf('com.test.a') != null &&
            rig.providerOf('com.test.b') != null,
      );
      made.complete();
      await rig.settle();
      expect(
        rig.providerOf('com.test.b'),
        isNotNull,
        reason: 'the older read, of a alone, was dropped',
      );
      expect(rig.providerOf('com.test.a'), isNotNull);
    });

    test('an older read that fails after a newer one landed warns of nothing, '
        "and keeps the newer one's rows as the last read", () async {
      final rig = _rig();
      await rig.install('com.test.a');
      rig.store.holding = true;
      rig.attach();
      await rig.until(() => rig.store.held.length == 1);
      // A newer change, whose read holds a and b.
      await rig.install('com.test.b');
      await rig.until(() => rig.store.held.length == 2);
      rig.store.holding = false;
      rig.store.held[1].complete();
      await rig.until(() => rig.providerOf('com.test.b') != null);
      rig.store.held[0].completeError(StateError('the older read failed'));
      await rig.settle();
      expect(rig.lines, isEmpty, reason: 'a stale failure is not warned of');
      expect(rig.providerOf('com.test.a'), isNotNull);
      expect(rig.providerOf('com.test.b'), isNotNull);
      final reads = rig.store.reads;
      // A write that moves no installed row: the rows come again, as the
      // newer read had them.
      await rig.store.markSeen([_id('com.test.seen')]);
      await rig.settle();
      expect(rig.store.reads, reads, reason: 'nothing to read again');
    });

    test('after a failed read, an emission like the one that failed reads '
        'again', () async {
      final rig = _rig();
      await rig.install('com.test.a');
      rig.attach();
      await rig.until(() => rig.providerOf('com.test.a') != null);
      rig.store.failWith = StateError('gone');
      await rig.store.setEnabled(_id('com.test.a'), false);
      await rig.until(() => rig.lines.isNotEmpty);
      await rig.settle();
      expect(rig.providerOf('com.test.a'), isNotNull, reason: 'kept');
      rig.store.failWith = null;
      final reads = rig.store.reads;
      // A write that moves no installed row: the rows come again, as they
      // were when the read failed.
      await rig.store.markSeen([_id('com.test.seen')]);
      await rig.until(() => rig.store.reads == reads + 1);
      await rig.until(() => rig.providerOf('com.test.a') == null);
    });
  });

  test('a settings save with a new website address is one new registration, '
      'by the join, and the next call sees the address and the values; one '
      'with the address that is stored registers nothing', () async {
    final rig = _rig()
      ..writePlugin('com.test.a', '''
function search(q, cb) {
  cb([item([manifest.baseUrl, getPreference('quality')].join(' '))]);
}''');
    final id = _id('com.test.a');
    await rig.install('com.test.a');
    await rig.data.set('com.test.a:quality', '720');
    rig.attach();
    await rig.until(() => rig.providerOf('com.test.a') != null);
    Future<String> searched() async {
      final found = await rig
          .providerOf('com.test.a')!
          .search('q', scope: CallScope());
      return found.single.title;
    }

    expect(await searched(), 'https://site.test 720');
    int registration() => rig.runtime.registered.single.registration;
    final first = registration();
    var told = 0;
    final heard = rig.runtime.registryChanged.listen((_) => told++);
    addTearDown(heard.cancel);

    expect(
      await rig.data.saveForm(
        id,
        {'quality': '1080'},
        address: (url: 'https://new.test'),
      ),
      isTrue,
    );
    await rig.until(() => registration() != first);
    await rig.settle();
    expect((registration() - first, told), (1, 1));
    expect(await searched(), 'https://new.test 1080');

    expect(
      await rig.data.saveForm(
        id,
        {'quality': '480'},
        address: (url: 'https://new.test'),
      ),
      isFalse,
    );
    await rig.settle();
    expect(told, 1, reason: 'whoever saved it tells the runtime');
  });

  // 6C-13's review, N8.
  group('a swap that never ended is settled:', () {
    /// An extension from [_repoA] with a setting, and an [address] of the
    /// person's. An install from elsewhere failed on a full disk, which could
    /// not be undone; its files are the old ones again.
    Future<_Rig> stuck({String? address}) async {
      final rig = _rig()
        ..writePlugin('com.test.a', '''
function search(q, cb) {
  cb([item(manifest.baseUrl + ' ' + getPreference('quality'))]);
}''');
      final id = _id('com.test.a');
      Future<void> put(String from, {bool fails = false}) =>
          rig.data.replacing<void>(
            id,
            repositoryUrl: from,
            install: () async {
              if (!fails) return rig.install('com.test.a', repository: from);
              await rig.db.customStatement(
                'CREATE TRIGGER full_disk BEFORE INSERT ON extension_data '
                "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
              );
              throw const FormatException('no');
            },
            isWritten: (_) => true,
          );
      await put(_repoA);
      await rig.data.set('com.test.a:quality', '720');
      if (address != null) await rig.store.setCustomBaseUrl(id, address);
      await expectLater(put(_repoB, fails: true), throwsFormatException);
      await rig.db.customStatement('DROP TRIGGER full_disk');
      expect(await rig.data.get('com.test.a:quality'), isNull);
      return rig;
    }

    Future<bool> settle(_Rig rig) => rig.data.settle(
      _id('com.test.a'),
      files: () async => (isOfRow: true, address: null),
    );

    Future<String> searched(_Rig rig) async {
      final found = await rig
          .providerOf('com.test.a')!
          .search('q', scope: CallScope());
      return found.single.title;
    }

    int registration(_Rig rig) => rig.runtime.registered.single.registration;

    /// The extension's one provider, as Home has it.
    Future<HomeProvider> onHome(_Rig rig) async => homeProvidersOf(
      await rig.view(),
      skyStream: rig.runtime.registered,
      cloudStreamVersions: const {},
      hasMainPage: (_) => false,
    ).providers.single;

    for (final (what, address, reads) in [
      (
        'Home asks the extension again, once, with the settings it got back',
        null,
        'https://site.test 720',
      ),
      (
        'with a website address too, its row alone asks',
        'https://mine.test',
        'https://mine.test 720',
      ),
    ]) {
      test(what, () async {
        final rig = await stuck(address: address)
          ..attach();
        await rig.until(() => rig.providerOf('com.test.a') != null);
        final first = registration(rig);
        final before = await onHome(rig);
        // What Home's list of providers follows.
        var told = 0;
        final heard = rig.runtime.registryChanged.listen((_) => told++);
        addTearDown(heard.cancel);
        expect(await settle(rig), isTrue);
        await rig.until(() => registration(rig) != first);
        await rig.settle();
        expect((registration(rig) - first, told), (1, 1));
        // And by which it asks again: the same provider, registered anew.
        final now = await onHome(rig);
        expect(now.id, before.id);
        expect(now.registration, isNot(before.registration));
        expect(await searched(rig), reads);
      });
    }

    test('to hear of it asks the database nothing, neither as the app starts '
        'nor later', () async {
      final asked = _Asked();
      final db = AppDatabase(NativeDatabase.memory().interceptWith(asked));
      addTearDown(db.close);
      // Nothing else reads this one: the rows are the rig's own.
      final store = ExtensionDataStore(db);
      final rig = _rig()..writePlugin('com.test.a', '');
      await rig.install('com.test.a');
      final join = rig.attach(settled: () => store.settled);
      await rig.until(() => rig.providerOf('com.test.a') != null);
      await rig.settle();
      await join.dispose();
      expect(asked.times, 0);
      await store.get('com.test.a:quality');
      expect(asked.times, greaterThan(0), reason: 'a read would have shown');
    });

    test('a join that cannot hear of it follows nothing', () async {
      final rig = _rig()..writePlugin('com.test.a', '');
      expect(
        () => rig.attach(settled: () => throw StateError('no store')),
        throwsStateError,
      );
      await rig.install('com.test.a');
      await rig.settle();
      expect(rig.runtime.registered, isEmpty);
    });

    test('one that had nothing to settle asks nobody', () async {
      final rig = await stuck()
        ..attach();
      await rig.until(() => rig.providerOf('com.test.a') != null);
      expect(await settle(rig), isTrue);
      await rig.settle();
      final first = registration(rig);
      expect(await settle(rig), isFalse);
      await rig.settle();
      expect(registration(rig), first);
    });
  });
}
