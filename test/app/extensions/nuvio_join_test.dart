// The app's side of one Nuvio runtime (plan 2E-7): what a NuvioJoin registers
// on its runtime as the person's repository rows and choice rows change, over
// real stores on an in-memory database (fakes where a test needs a store that
// fails, or counts who follows it) and a real runtime (on a pool that opens no
// slot: nothing here runs a scraper).
@Timeout(Duration(seconds: 30))
library;

import 'dart:async' show Completer, StreamController;
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/app/extensions/nuvio_join.dart';

import '../../support/fake_extension_http.dart';
import '../../support/memory_secure_store.dart';

const _a = 'https://a.invalid/manifest.json';
const _b = 'https://b.invalid/manifest.json';
const _c = 'https://c.invalid/manifest.json';

/// A manifest listing [scrapers], each `(id, enabled)`.
String _manifest(
  String name,
  List<(String, bool)> scrapers, {
  String version = '1.0.0',
}) => jsonEncode({
  'name': name,
  'version': version,
  'scrapers': [
    for (final (id, enabled) in scrapers)
      {
        'id': id,
        'name': id.toUpperCase(),
        'version': '1.0.0',
        'filename': '$id.js',
        'enabled': enabled,
      },
  ],
});

ExtensionRepository _row(
  String url, {
  int position = 0,
  String kind = ExtensionRepository.repositoryKind,
  String state = ExtensionRepository.activeState,
}) => ExtensionRepository(
  system: ExtensionSystem.nuvio,
  url: url,
  kind: kind,
  state: state,
  position: position,
  enabled: true,
  addedAt: DateTime.fromMillisecondsSinceEpoch(1000 + position, isUtc: true),
);

/// A store whose bulk read a test can hold, or fail.
final class _GatedStore extends ExtensionRepositoryStore {
  _GatedStore(super.db);

  /// The reads begun, each held until its completer completes, when [holding].
  final held = <Completer<void>>[];
  bool holding = false;
  Object? failWith;

  /// How many bulk reads were begun.
  int reads = 0;

  @override
  Future<List<({ExtensionRepository row, String? listingJson})>> withListings(
    ExtensionSystem system,
  ) async {
    reads++;
    final rows = await super.withListings(system);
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

final class _Rig {
  _Rig(this.db, this.store, this.plugins, this.runtime);

  final AppDatabase db;
  final _GatedStore store;
  final ExtensionPluginStore plugins;
  final NuvioRuntime runtime;
  final lines = <(String, bool)>[];
  NuvioJoin? join;

  /// Attaches a join to [runtime] over the rig's stores, or over [rows] or
  /// [choices] when given, with its manifests read by [readManifests].
  NuvioJoin attach({
    ExtensionRepositoryStore? rows,
    ExtensionPluginStore? choices,
    NuvioManifestsReader readManifests = readNuvioManifests,
  }) => join = NuvioJoin.attach(
    runtime,
    repositories: () => rows ?? store,
    plugins: () => choices ?? plugins,
    log: (line, {bool warning = false}) => lines.add((line, warning)),
    readManifests: readManifests,
  );

  /// Takes from [url]'s row when its listing last changed, which v2 didn't keep.
  Future<void> leaveUndated(String url) => db.customStatement(
    'UPDATE extension_repositories SET last_updated_at_ms = NULL '
    'WHERE url = ?',
    [url],
  );

  /// Adds [url] as an active repository row, with a listing of [scrapers]
  /// unless [listing] is false.
  Future<void> install(
    String url,
    List<(String, bool)> scrapers, {
    int position = 0,
    bool listing = true,
    String kind = ExtensionRepository.repositoryKind,
    String state = ExtensionRepository.activeState,
  }) async {
    await store.upsert(_row(url, position: position, kind: kind, state: state));
    if (listing) {
      await store.recordCheck(
        ExtensionSystem.nuvio,
        url,
        at: DateTime.fromMillisecondsSinceEpoch(5, isUtc: true),
        listingJson: _manifest('Repo $position', scrapers),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(5, isUtc: true),
      );
    }
  }

  ExtensionId idOf(String url, String scraper) =>
      ExtensionIds.nuvio(url, scraper);

  /// Gives the person's choice for [scraper] of [url].
  Future<void> choose(String url, String scraper, bool on) =>
      plugins.setEnabled(idOf(url, scraper), on);

  List<String> get names => [
    for (final scraper in runtime.scrapers) scraper.scraperId,
  ];

  List<String> get active => [
    for (final scraper in runtime.activeScrapers) scraper.scraperId,
  ];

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
  final scheduler = LaneScheduler(
    limits: const LaneLimits(js: 1, cloudstream: 1, http: 2),
  );
  final http = FakeExtensionHttp();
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
    bridge: MainBridge(
      http: http,
      clearance: _NoClearance(),
      data: ExtensionDataStore(db),
    ),
    failures: ExtensionFailureStore(db),
    reportError: (worker, error, stack) {},
  );
  final runtime = NuvioRuntime(
    pool: pool,
    scheduler: scheduler,
    http: http,
    vault: NuvioSettingsVault(
      secrets: MemorySecureStore(),
      rows: NuvioSettingsStore(db),
    ),
    code: NuvioCodeStore(
      // Never read: no scraper runs here.
      Directory('${Directory.systemTemp.path}/nuvio_join_unused'),
      http: http,
      scheduler: scheduler,
    ),
    tmdbKey: () => '',
    platform: 'android',
    ramClass: RamClass.high,
  );
  final rig = _Rig(db, _GatedStore(db), ExtensionPluginStore(db), runtime);
  addTearDown(() async {
    await rig.join?.dispose();
    await runtime.close();
    await pool.close();
    await scheduler.close();
    await db.close();
  });
  return rig;
}

final class _NoClearance implements ClearanceAccess {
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

/// Repository rows that never change, counting who follows them.
final class _CountingRows extends Fake implements ExtensionRepositoryStore {
  int watching = 0;

  @override
  Stream<List<ExtensionRepository>> watch(ExtensionSystem system) {
    final controller = StreamController<List<ExtensionRepository>>();
    controller
      ..onListen = () {
        watching++;
      }
      ..onCancel = () {
        watching--;
        return controller.close();
      };
    return controller.stream;
  }
}

/// Choices that cannot be followed: the watch throws as it is called.
final class _ThrowingChoices extends Fake implements ExtensionPluginStore {
  @override
  Stream<List<ExtensionPluginRecord>> watch(ExtensionSystem system) =>
      throw StateError('no choices');
}

/// Choices a test emits, or fails, one at a time.
final class _ScriptedChoices extends Fake implements ExtensionPluginStore {
  final _controller = StreamController<List<ExtensionPluginRecord>>();

  void emit(List<ExtensionPluginRecord> rows) => _controller.add(rows);
  void fail(Object error) => _controller.addError(error);

  @override
  Stream<List<ExtensionPluginRecord>> watch(ExtensionSystem system) =>
      _controller.stream;
}

void main() {
  test('two repository rows and three choice rows reach the runtime: the '
      'scrapers in position order, the choices over each manifest', () async {
    final rig = _rig();
    await rig.install(_b, [('b1', false), ('b2', true)], position: 1);
    await rig.install(_a, [('a1', true), ('a2', true)]);
    // a1 is switched off, b1 on against its manifest, a2 on as it is.
    await rig.choose(_a, 'a1', false);
    await rig.choose(_b, 'b1', true);
    await rig.choose(_a, 'a2', true);
    rig.attach();
    await rig.until(() => rig.names.length == 4 && rig.active.length == 3);
    expect(rig.names, ['a1', 'a2', 'b1', 'b2']);
    expect(rig.active, ['a2', 'b1', 'b2']);
    expect(rig.runtime.repositories.map((r) => r.manifestUrl), [_a, _b]);
    expect(rig.runtime.choices, {
      rig.idOf(_a, 'a1'): false,
      rig.idOf(_b, 'b1'): true,
      rig.idOf(_a, 'a2'): true,
    });
    expect(rig.runtime.scrapers.first.id, rig.idOf(_a, 'a1'));
  });

  test(
    'a change of a choice reaches the runtime, a switch off and on',
    () async {
      final rig = _rig();
      await rig.install(_a, [('a1', true), ('a2', true)]);
      rig.attach();
      await rig.until(() => rig.active.length == 2);

      await rig.choose(_a, 'a1', false);
      await rig.until(() => rig.active.length == 1);
      expect(rig.active, ['a2']);

      await rig.choose(_a, 'a1', true);
      await rig.until(() => rig.active.length == 2);
      expect(rig.active, ['a1', 'a2']);
    },
  );

  test('a removed row, a row of another kind and a row with no listing '
      'add no scraper', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    await rig.install(
      _b,
      [('b1', true)],
      position: 1,
      state: ExtensionRepository.removedState,
    );
    await rig.install(_c, [('c1', true)], position: 2, kind: 'collection');
    await rig.install(
      'https://d.invalid/manifest.json',
      const [],
      position: 3,
      listing: false,
    );
    rig.attach();
    await rig.until(() => rig.names.isNotEmpty);
    await rig.settle();
    expect(rig.names, ['a1']);
    expect(rig.runtime.repositories, hasLength(2), reason: 'the empty one too');
  });

  test('a reorder, an install, a removal and a refreshed listing reach the '
      'runtime', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    await rig.install(_b, [('b1', true)], position: 1);
    rig.attach();
    await rig.until(() => rig.names.length == 2);

    await rig.store.reorder(ExtensionSystem.nuvio, [_b, _a]);
    await rig.until(() => rig.names.first == 'b1');
    expect(rig.names, ['b1', 'a1']);

    await rig.install(_c, [('c1', true)], position: 2);
    await rig.until(() => rig.names.length == 3);
    expect(rig.names, ['b1', 'a1', 'c1']);

    await rig.store.setState(
      ExtensionSystem.nuvio,
      _b,
      ExtensionRepository.removedState,
    );
    await rig.until(() => rig.names.length == 2);
    expect(rig.names, ['a1', 'c1']);

    await rig.store.recordCheck(
      ExtensionSystem.nuvio,
      _a,
      at: DateTime.fromMillisecondsSinceEpoch(77, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(77, isUtc: true),
      listingJson: _manifest('Repo 0', [('a1', true), ('a9', true)]),
    );
    await rig.until(() => rig.names.length == 3);
    expect(rig.names, ['a1', 'a9', 'c1']);
  });

  test("the runtime's repositories follow each later registration, so a "
      'runtime built again is handed the latest (Ruling 2E-77)', () async {
    final rig = _rig();
    List<String> handed() => [
      for (final repository in rig.runtime.repositories) repository.manifestUrl,
    ];
    await rig.install(_a, [('a1', true)]);
    rig.attach();
    await rig.until(() => rig.names.length == 1);
    expect(handed(), [_a]);
    await rig.install(_b, [('b1', true)], position: 1);
    await rig.until(() => rig.names.length == 2);
    expect(handed(), [_a, _b]);
    await rig.store.setState(
      ExtensionSystem.nuvio,
      _a,
      ExtensionRepository.removedState,
    );
    await rig.until(() => rig.names.length == 1);
    expect(handed(), [_b]);
  });

  test('all of 200 switched at once are registered once', () async {
    final rig = _rig();
    final names = [for (var i = 0; i < 200; i++) 's$i'];
    await rig.install(_a, [for (final name in names) (name, true)]);
    rig.attach();
    await rig.until(() => rig.active.length == 200);
    await rig.runtime.whenRegistryReady;
    await rig.settle();
    var told = 0;
    final heard = rig.runtime.registryChanged.listen((_) => told++);
    addTearDown(heard.cancel);
    for (final (index, on) in [false, true].indexed) {
      await rig.plugins.setAllEnabled({
        for (final name in names) rig.idOf(_a, name): on,
      });
      await rig.until(() => rig.active.length == (on ? 200 : 0));
      await rig.settle();
      expect(told, index + 1);
    }
  });

  test('a new join registers its first choices even when there are none: '
      'choices handed on that the store no longer holds go (Ruling '
      '2E-77)', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    // A runtime built again starts with the old one's choices: here one the
    // store holds no row of.
    rig.runtime.setChoices({rig.idOf(_a, 'a1'): false});
    rig.attach();
    await rig.until(() => rig.names.length == 1);
    await rig.until(() => rig.active.length == 1);
    expect(rig.active, ['a1'], reason: 'it follows its manifest again');
    expect(rig.runtime.choices, isEmpty);
  });

  // What a list of links opened just after a start waits for (4A-5).
  test('its first reads tell the runtime what is installed, also when that is '
      'nothing, when the person chose nothing, and when Nuvio is switched '
      'off', () async {
    for (final (installed, on) in [
      (false, true),
      (true, true),
      (true, false),
    ]) {
      final rig = _rig();
      if (installed) await rig.install(_a, [('a1', true)]);
      rig.runtime.setEnabled(on);
      rig.attach();
      expect(rig.runtime.isRegistryReady, isFalse);
      await rig.runtime.whenRegistryReady;
      expect(rig.names, installed ? ['a1'] : isEmpty);
      expect(rig.active, installed && on ? ['a1'] : isEmpty);
      expect(rig.runtime.choices, isEmpty);
    }
  });

  test('an older read that finishes after a newer one does not win', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    rig.store.holding = true;
    rig.attach();
    await rig.until(() => rig.store.held.length == 1);
    // The first read holds a list of one. A newer change (one write: a row
    // with no listing) reads a list of two.
    await rig.install(_b, const [], position: 1, listing: false);
    await rig.until(() => rig.store.held.length == 2);
    // The newer read finishes first, then the older.
    rig.store.held[1].complete();
    await rig.until(() => rig.runtime.repositories.length == 2);
    rig.store.held[0].complete();
    await rig.settle();
    expect(rig.runtime.repositories.map((r) => r.manifestUrl), [
      _a,
      _b,
    ], reason: 'the older read was dropped');
    rig.store.holding = false;
    for (final gate in rig.store.held) {
      if (!gate.isCompleted) gate.complete();
    }
  });

  // The 2E-7 review's J1c: a read is stale at each of its steps, its parse
  // off the UI isolate too.
  test('an older read whose manifests are read after a newer read landed '
      'does not win', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    final parsed = Completer<void>();
    var reads = 0;
    rig.attach(
      readManifests: (rows) async {
        final manifests = await readNuvioManifests(rows);
        // The first read's manifests come back only once the test says.
        if (reads++ == 0) await parsed.future;
        return manifests;
      },
    );
    await rig.until(() => reads == 1);
    await rig.install(_b, [('b1', true)], position: 1);
    await rig.until(() => rig.names.length == 2);
    parsed.complete();
    await rig.settle();
    expect(rig.names, ['a1', 'b1'], reason: 'the older read was dropped');
  });

  // The 2E-7 review's J1d: a stale read that fails changes nothing.
  test('an older read that fails after a newer one landed warns of nothing, '
      'and keeps the newer one\'s rows as the last read', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    rig.store.holding = true;
    rig.attach();
    await rig.until(() => rig.store.held.length == 1);
    // A newer change (one write: a row with no listing).
    await rig.install(_b, const [], position: 1, listing: false);
    await rig.until(() => rig.store.held.length == 2);
    rig.store.holding = false;
    rig.store.held[1].complete();
    await rig.until(() => rig.runtime.repositories.length == 2);
    rig.store.held[0].completeError(StateError('the older read failed'));
    await rig.settle();
    expect(rig.lines, isEmpty, reason: 'a stale failure is not warned of');
    expect(rig.runtime.repositories, hasLength(2));
    final reads = rig.store.reads;
    // Another system's write: the Nuvio rows come again, as the newer read
    // had them.
    await rig.store.upsert(
      ExtensionRepository(
        system: ExtensionSystem.cloudstream,
        url: 'https://repo.invalid/plugins.json',
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        position: 0,
        enabled: true,
        addedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      ),
    );
    await rig.settle();
    expect(rig.store.reads, reads, reason: 'nothing to read again');
  });

  test('a failing read keeps the repositories, and warns by the error type '
      'alone', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    rig.attach();
    await rig.until(() => rig.names.length == 1);

    rig.store.failWith = StateError('secret https://k.invalid/KEY');
    await rig.install(_b, [('b1', true)], position: 1);
    await rig.until(() => rig.lines.isNotEmpty);
    await rig.settle();
    expect(rig.names, ['a1']);
    expect(rig.lines.toSet(), {
      ('Nuvio repositories could not be read (StateError)', true),
    });

    rig.store.failWith = null;
    await rig.install(_c, [('c1', true)], position: 2);
    await rig.until(() => rig.names.length == 3);
    expect(rig.names, [
      'a1',
      'b1',
      'c1',
    ], reason: 'it reads at the next change');
  });

  // The 2E-7 review's JP12.
  test('a failed read of the choices keeps the runtime\'s, warns by the error '
      'type alone, and the next emission is registered even when it is like '
      'the last', () async {
    final rig = _rig();
    final choices = _ScriptedChoices();
    rig.attach(choices: choices);
    final id = rig.idOf(_a, 'a1');
    choices.emit([ExtensionPluginRecord(id: id, enabled: false)]);
    await rig.until(() => rig.runtime.choices.isNotEmpty);
    final registered = rig.runtime.choices;
    expect(registered, {id: false});
    choices.fail(StateError('secret https://k.invalid/KEY'));
    await rig.until(() => rig.lines.isNotEmpty);
    expect(rig.lines, [('Nuvio choices could not be read (StateError)', true)]);
    expect(identical(rig.runtime.choices, registered), isTrue);
    choices.emit([ExtensionPluginRecord(id: id, enabled: false)]);
    await rig.until(() => !identical(rig.runtime.choices, registered));
    expect(rig.runtime.choices, {id: false});
  });

  test('dispose stops following, and a read already running registers '
      'nothing', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    rig.store.holding = true;
    final join = rig.attach();
    await rig.until(() => rig.store.held.length == 1);
    await join.dispose();
    rig.store.held.single.complete();
    await rig.settle();
    expect(rig.names, isEmpty, reason: 'the read was already running');

    rig.store.holding = false;
    await rig.install(_b, [('b1', true)], position: 1);
    await rig.choose(_b, 'b1', false);
    await rig.settle();
    expect(rig.names, isEmpty, reason: 'it no longer follows');
    expect(rig.store.held, hasLength(1));
    await join.dispose();
  });

  // The 2E-7 review's JP10.
  test('dispose stops following the choices too', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    final join = rig.attach();
    await rig.until(() => rig.active.length == 1);
    await join.dispose();
    await rig.choose(_a, 'a1', false);
    await rig.settle();
    expect(rig.active, ['a1'], reason: 'the disposed join registers nothing');
  });

  // The 2E-7 review's JP11.
  test('a join whose choices cannot be followed does not attach, and lets go '
      'of the rows', () async {
    final rig = _rig();
    final rows = _CountingRows();
    expect(
      () => rig.attach(rows: rows, choices: _ThrowingChoices()),
      throwsStateError,
    );
    await pumpEventQueue();
    expect(rows.watching, 0, reason: 'the rows follower was let go');
  });

  test('a write to another system\'s rows, or one that changes nothing, '
      'reads nothing and registers nothing', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    await rig.choose(_a, 'a1', true);
    rig.attach();
    await rig.until(() => rig.active.length == 1);
    final reads = rig.store.reads;
    final active = rig.runtime.activeScrapers;

    // Another system's repository row and plugin row.
    await rig.store.upsert(
      ExtensionRepository(
        system: ExtensionSystem.cloudstream,
        url: 'https://repo.invalid/plugins.json',
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        position: 0,
        enabled: true,
        addedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      ),
    );
    await rig.plugins.setEnabled(
      const ExtensionId(ExtensionSystem.cloudstream, 'x/y'),
      false,
    );
    // The same choice again, and the same row's switch set to what it is.
    await rig.choose(_a, 'a1', true);
    await rig.store.setEnabled(ExtensionSystem.nuvio, _a, true);
    await rig.settle();
    expect(rig.store.reads, reads, reason: 'no Nuvio row changed');
    expect(
      identical(rig.runtime.activeScrapers, active),
      isTrue,
      reason: 'the choices were not registered again',
    );

    await rig.choose(_a, 'a1', false);
    await rig.until(() => rig.active.isEmpty);
    await rig.store.setEnabled(ExtensionSystem.nuvio, _a, false);
    await rig.until(() => rig.store.reads == reads + 1);
  });

  // Plan 6C-3: a pass writes each repository's check by itself.
  test('a check that found nothing new reads nothing', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    await rig.store.recordCheck(
      ExtensionSystem.nuvio,
      _a,
      at: at(9),
      listingJson: _manifest('Repo 0', [('a1', true)]),
      updatedAt: at(9),
    );
    rig.attach();
    await rig.until(() => rig.names.length == 1);
    final reads = rig.store.reads;
    await rig.store.recordCheck(ExtensionSystem.nuvio, _a, at: at(11));
    await rig.settle();
    expect(rig.store.reads, reads);
  });

  // Ruling 2G-32's rule, which the join keeps: the listing is not compared. The
  // row has no lastUpdatedAt, as v2's may not (plan 6C-3): when it was checked
  // says nothing of its listing.
  test('a check of a row that v2 left reads nothing, and its first new '
      'listing reaches the runtime', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    await rig.leaveUndated(_a);
    rig.attach();
    await rig.until(() => rig.names.length == 1);
    // The person's choices are read beside them: both have landed.
    await rig.runtime.whenRegistryReady;
    final reads = rig.store.reads;
    var told = 0;
    rig.runtime.registryChanged.listen((_) => told++);
    DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    await rig.store.recordCheck(ExtensionSystem.nuvio, _a, at: at(11));
    await rig.settle();
    expect(rig.store.reads, reads);
    expect(told, 0);

    await rig.store.recordCheck(
      ExtensionSystem.nuvio,
      _a,
      at: at(12),
      listingJson: _manifest('Repo 0', [('a1', true), ('a2', true)]),
      updatedAt: at(12),
    );
    await rig.until(() => rig.names.length == 2);
    await rig.settle();
    expect(rig.store.reads, reads + 1);
    expect(told, 1);
  });

  test('after a failed read, an emission like the one that failed reads '
      'again', () async {
    final rig = _rig();
    await rig.install(_a, [('a1', true)]);
    rig.attach();
    await rig.until(() => rig.names.length == 1);
    rig.store.failWith = StateError('gone');
    await rig.store.setEnabled(ExtensionSystem.nuvio, _a, false);
    await rig.until(() => rig.lines.isNotEmpty);
    await rig.settle();
    rig.store.failWith = null;
    final reads = rig.store.reads;
    // Another system's write: the Nuvio rows come again, as they were.
    await rig.store.upsert(
      ExtensionRepository(
        system: ExtensionSystem.cloudstream,
        url: 'https://repo.invalid/plugins.json',
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        position: 0,
        enabled: true,
        addedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      ),
    );
    await rig.until(() => rig.store.reads == reads + 1);
  });

  group('the manifests are read off the UI isolate', () {
    test('on a worker, by the manifest of each row, with the row\'s own '
        'address', () async {
      final rig = _rig();
      await rig.install(_a, [('a1', true)]);
      debugNuvioManifestsReadOn = null;
      rig.attach();
      await rig.until(() => rig.names.isNotEmpty);
      expect(debugNuvioManifestsReadOn, 'nuvio manifests');
      expect(rig.runtime.scrapers.single.id, rig.idOf(_a, 'a1'));
    });

    test('a listing that will not read, or none, gives no manifest, and the '
        'rest are read', () async {
      debugNuvioManifestsReadOn = null;
      final read = await readNuvioManifests([
        (url: _a, listing: 'not json'),
        (url: _b, listing: _manifest('B', [('b1', true)])),
        (url: _c, listing: null),
        (url: _c, listing: '[]'),
      ]);
      expect(read[0], isNull);
      expect(read[1]!.scrapers.single.scraperId, 'b1');
      expect(read[2], isNull);
      expect(read[3], isNull);
      expect(debugNuvioManifestsReadOn, 'nuvio manifests');

      debugNuvioManifestsReadOn = null;
      expect(await readNuvioManifests([(url: _a, listing: null)]), [null]);
      expect(debugNuvioManifestsReadOn, isNull, reason: 'nothing to read');
    });
  });
}
