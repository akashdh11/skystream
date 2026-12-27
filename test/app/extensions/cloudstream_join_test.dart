// The app's side of one CloudStream runtime (plan 2F-8, Ruling 2F-61; plan
// 2H-7, Rulings 2H-13 and 2H-15): what a CloudStreamJoin hears of its runtime,
// what it registers of the installed rows as they change, what it writes back
// of a load and the failure rows it clears, what it hands on, and what its
// dispose lets go of. Its waiting screens (plan 2F-10, Ruling 2F-67) are heard
// from its attach, before its plugins are registered.
//
// Start-up's tests (test/app/bootstrap/app_startup_test.dart, the group
// "CloudStream (plan 2F-8)") run it through start-up. There a runtime whose
// join is disposed has been closed by its provider, so its streams have ended
// anyway; here it is disposed on a runtime that lives on.
//
// The engine is [FakeCs3Engine]: the client's worker isolate is real. The
// stores are sky_data's own, over one database in memory, so the runtime's
// failure rows, the catalog's writes and the join's clears share one write
// queue, as they do in the app. Every plugin and repository is made up here.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async' show Completer, FutureOr, unawaited;
import 'dart:convert';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/app/extensions/cloudstream_join.dart';
import 'package:skystream/app/extensions/cloudstream_notices.dart';
import 'package:skystream/app/extensions/cloudstream_screen_mount.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';

import '../../support/fake_cs3_engine.dart';
import '../support/held_failure_store.dart';
import '../support/test_cloudstream.dart';

/// CloudStream's root: a folder that is never made.
const _root = '/data/support/extensions/cloudstream';

/// The repository every plugin here comes from.
const _repo = 'https://repo.test/plugins.json';

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

ExtensionId _csId(String name) =>
    ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name');

String _pathOf(String name) => '$_root/plugins/a1b2c3d4e5/$name.cs3';

/// The file of [name] at [version], as 2H's catalog installs it.
String _pathAt(String name, String version) =>
    '$_root/plugins/a1b2c3d4e5/$name@$version.cs3';

/// The details of the installed plugin [name], as the v2 import writes them.
String _details(String name) => jsonEncode({
  'info': {'name': name, 'internalName': name, 'version': 1},
  'repositoryUrl': 'https://repo.test/plugins.json',
  'file': 'plugins/a1b2c3d4e5/$name.cs3',
  'providers': [
    {'name': name, 'mainUrl': 'https://${name.toLowerCase()}.test'},
  ],
  'extractors': 0,
});

/// The details of [name] at [version], as 2H's catalog installs it, at its
/// own file: with [providers], the one provider a load of it tells; without,
/// none, as a fresh install has until its first load. [extractors] and
/// [hasSettings] when known.
String _detailsAt(
  String name,
  String version, {
  bool providers = true,
  int? extractors,
  bool? hasSettings,
  bool? hadSettings,
}) => jsonEncode({
  'info': {'name': name, 'internalName': name, 'version': int.parse(version)},
  'repositoryUrl': _repo,
  'file': 'plugins/a1b2c3d4e5/$name@$version.cs3',
  if (providers)
    'providers': [
      {
        'name': '$name@$version',
        'mainUrl': 'https://${name.toLowerCase()}.test',
      },
    ],
  'extractors': ?extractors,
  'hasSettings': ?hasSettings,
  'hadSettings': ?hadSettings,
});

/// A join attached to a runtime over the fake engine, the stores over one
/// database, what the join handed on, and the lines it logged.
final class _Rig {
  _Rig(this.engine, this.db);

  final FakeCs3Engine engine;
  final AppDatabase db;
  late final ExtensionPluginStore store = ExtensionPluginStore(db);

  /// The runtime's failure rows, and the ones the join writes and clears,
  /// whose reads and writes a test can hold.
  late final HeldFailureStore failures = HeldFailureStore(db);
  late final ExtensionRepositoryStore repositories = ExtensionRepositoryStore(
    db,
  );
  late final ExtensionCatalogStore catalog = ExtensionCatalogStore(db);

  /// The plugin store as the join reads it.
  late final _GatedStore gate = _GatedStore(store);
  late final CloudStreamRuntime runtime;
  late final CloudStreamJoin join;
  late final ValueNotifier<bool> playerOnTop;
  final lines = <String>[];

  /// How many times [runtime] asked for its engine to start: counted as it
  /// asks, before the engine's worker comes up.
  int engineStarts = 0;

  /// What the join handed on.
  final added = <CloudStreamRepositoryAdded>[];
  final released = <String>[];
  final messages = <(ExtensionId, int)>[];

  /// What the join's two callbacks do: keep what they are handed, unless a
  /// test says otherwise.
  late Future<void> Function(CloudStreamRepositoryAdded event) onAdded = (
    event,
  ) async => added.add(event);
  late Future<void> Function(String path) onReleased = (path) async =>
      released.add(path);

  CloudStreamPluginSource source(String name) =>
      runtime.sources.firstWhere((source) => source.id == _csId(name));

  /// The registered plugins' ids.
  Set<ExtensionId> get ids => {for (final source in runtime.sources) source.id};

  /// The row's details of [name], decoded.
  Future<Map<String, dynamic>> details(String name) async =>
      jsonDecode((await store.details(_csId(name)))!) as Map<String, dynamic>;

  /// The message of each CloudStream plugin's `load` row, by plugin.
  Future<Map<ExtensionId, String>> loadRows() async => {
    for (final row in await failures.list(system: ExtensionSystem.cloudstream))
      if (row.kind == ExtensionFailureKinds.load) row.id: row.message,
  };

  /// The kinds of [name]'s failure rows.
  Future<Set<String>> rowsOf(String name) async => {
    for (final row in await failures.list(system: ExtensionSystem.cloudstream))
      if (row.id == _csId(name)) row.kind,
  };

  /// Lets the runtime hear every event the engine sent before: a round trip,
  /// whose answer comes after them, then what they set off.
  Future<void> heard() async {
    await runtime.memory();
    await pumpEventQueue();
  }

  /// Attaches [join] to [runtime] with the rig's stores and callbacks, the
  /// lines it logs kept in [lines]: [repositories] stands for the rig's
  /// repository store when given.
  void attachJoin({ExtensionRepositoryStore Function()? repositories}) =>
      join = attachTo(runtime, repositories: repositories);

  /// A join attached to [to] as [attachJoin] attaches one, after the join it
  /// replaces is detached ([after]).
  CloudStreamJoin attachTo(
    CloudStreamRuntime to, {
    ExtensionRepositoryStore Function()? repositories,
    Future<void>? after,
  }) {
    void log(String line, {bool warning = false}) => lines.add(line);
    return CloudStreamJoin.attach(
      to,
      store: () => gate,
      cloudStreamRoot: () => _root,
      // No screen: a toast it shows is a line.
      notices: CloudStreamNotices(
        context: () => null,
        playerOnTop: playerOnTop,
        log: log,
      ),
      // No screen: a waiting screen is force-closed, with a line.
      screens: CloudStreamScreenMount(context: () => null, log: log),
      log: log,
      failures: () => failures,
      repositories: repositories ?? () => this.repositories,
      repositoryAdded: (event) => onAdded(event),
      fileReleased: (path) => onReleased(path),
      messagesKept: (id, count) => messages.add((id, count)),
      after: after,
    );
  }

  /// A runtime of its own over the fake engine, as a launch or a rebuild
  /// makes one: closed, with its container, after the test.
  CloudStreamRuntime newRuntime() {
    final container = ProviderContainer(
      overrides: [deviceFactsProvider.overrideWithValue(_phone)],
    );
    final runtime = container.read(
      Provider<CloudStreamRuntime>(
        (ref) => testCloudStreamRuntime(
          ref,
          startEngine: () => Cs3Client.start(dataDir: '$_root/engine'),
          failures: failures,
        ),
      ),
    );
    addTearDown(() async {
      await runtime.close();
      container.dispose();
    });
    return runtime;
  }
}

/// The plugin store a rig's join reads, over [store]: its bulk reads wait
/// while [hold] is set, until it completes, so a test holds the join's read.
final class _GatedStore extends Fake implements ExtensionPluginStore {
  _GatedStore(this.store);

  final ExtensionPluginStore store;

  /// While set, each bulk read waits for it.
  Completer<void>? hold;

  /// While set, each details write waits for it before it reaches the store,
  /// as a write-back waits on the write queue behind other writes.
  Completer<void>? mergeHold;

  /// The bulk reads begun, those waiting now, the details writes, and those
  /// waiting now.
  int reads = 0;
  int waiting = 0;
  int merges = 0;
  int mergesWaiting = 0;

  @override
  Stream<List<ExtensionPluginRecord>> watch(ExtensionSystem system) =>
      store.watch(system);

  @override
  Future<List<(ExtensionPluginRecord, String?)>> installedWithDetails(
    ExtensionSystem system,
  ) async {
    reads++;
    if (hold case final gate?) {
      waiting++;
      await gate.future;
      waiting--;
    }
    return store.installedWithDetails(system);
  }

  @override
  Future<bool> mergeDetails(
    ExtensionId id, {
    required String version,
    required Map<String, Object?> fields,
  }) async {
    merges++;
    if (mergeHold case final gate?) {
      mergesWaiting++;
      await gate.future;
      mergesWaiting--;
    }
    return store.mergeDetails(id, version: version, fields: fields);
  }
}

/// A repository store whose watch throws as it is called, so a join cannot
/// attach.
final class _ThrowingRepositories extends Fake
    implements ExtensionRepositoryStore {
  @override
  Stream<List<ExtensionRepository>> watch(ExtensionSystem system) =>
      throw StateError('the disk at /secret is gone');
}

/// A join on a runtime over the fake engine, with [installed] installed, each
/// `(name, version, details)`: Alpha and Beta at version 1 unless given. It
/// waits for them to be registered, unless [registration] holds the join's
/// bulk read until it completes. With [web] the runtime has a web port over
/// the rig's repositories. [beforeAttach] runs before the join attaches.
/// Without [attach] the test attaches it ([_Rig.attachJoin]).
Future<_Rig> _rig({
  Future<void>? registration,
  List<(String, String, String)>? installed,
  bool web = false,
  bool attach = true,
  Future<void> Function(_Rig rig)? beforeAttach,
}) async {
  final engine = FakeCs3Engine();
  addTearDown(engine.close);
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final rig = _Rig(engine, db);
  final plugins =
      installed ??
      [('Alpha', '1', _details('Alpha')), ('Beta', '1', _details('Beta'))];
  for (final (name, version, details) in plugins) {
    await rig.store.setInstalled(
      _csId(name),
      version: version,
      name: name,
      repositoryUrl: _repo,
      detailsJson: details,
    );
  }
  final container = ProviderContainer(
    overrides: [deviceFactsProvider.overrideWithValue(_phone)],
  );
  rig.runtime = container.read(
    Provider<CloudStreamRuntime>(
      (ref) => testCloudStreamRuntime(
        ref,
        startEngine: () {
          rig.engineStarts++;
          return Cs3Client.start(dataDir: '$_root/engine');
        },
        failures: rig.failures,
        web: web ? _Web(rig.repositories) : null,
      ),
    ),
  );
  addTearDown(() async {
    await rig.runtime.close();
    container.dispose();
  });
  rig.playerOnTop = ValueNotifier<bool>(false);
  addTearDown(rig.playerOnTop.dispose);
  if (registration != null) {
    rig.gate.hold = Completer<void>()..complete(registration);
  }
  await beforeAttach?.call(rig);
  if (!attach) return rig;
  rig.attachJoin();
  // Before the database closes: no read of it is left.
  addTearDown(() => rig.join.dispose());
  if (registration == null) {
    await engine.until(() => rig.runtime.sources.length == plugins.length);
  }
  return rig;
}

/// Gamma, a plugin the test registers itself, outside the join.
CloudStreamPluginSource _gamma() => CloudStreamPluginSource(
  id: _csId('Gamma'),
  name: 'Gamma',
  version: '1',
  repositoryUrl: 'https://repo.test/plugins.json',
  filePath: _pathOf('Gamma'),
  hasSettings: false,
);

/// The `closeUi` requests the engines were sent: each one's session and
/// force.
List<(Object?, Object?)> _closes(FakeCs3Engine engine) => [
  for (final request in engine.requestsOf('closeUi'))
    (request.params['session'], request.params['force']),
];

/// Installs [name] at [version] in [rig]'s store, as 2H's catalog does: a
/// fresh install has no [providers].
Future<void> _install(
  _Rig rig,
  String name,
  String version, {
  bool providers = true,
}) => rig.store.setInstalled(
  _csId(name),
  version: version,
  name: name,
  repositoryUrl: _repo,
  detailsJson: _detailsAt(name, version, providers: providers),
);

/// Waits, in real time, until [done], 10 s at most.
Future<void> _until(FutureOr<bool> Function() done) async {
  final watch = Stopwatch()..start();
  while (!await done()) {
    if (watch.elapsed > const Duration(seconds: 10)) fail('it never came');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

/// Lets what is under way run, in real time: for checking that something did
/// not happen.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 100));

/// What [call] failed with. A call that answers fails the test.
Future<ExtensionFailure> _failureOf(Future<Object?> call) async {
  try {
    await call;
  } on ExtensionFailure catch (failure) {
    return failure;
  }
  fail('it answered');
}

/// The web port of a rig's runtime: its repositories are the rig's active,
/// switched-on CloudStream rows, as the app's are; it has nothing else.
final class _Web implements CloudStreamWeb {
  _Web(this._repositories);

  final ExtensionRepositoryStore _repositories;

  @override
  Future<List<Map<String, Object?>>> repositories() async => [
    for (final row in await _repositories.list(ExtensionSystem.cloudstream))
      if (row.state == ExtensionRepository.activeState && row.enabled)
        {'url': row.url, 'name': row.name ?? row.url},
  ];

  @override
  Map<String, Object?> clearances() => const {
    'sites': <Object?>[],
    'moves': <String, Object?>{},
  };

  @override
  Stream<void> get clearancesChanged => const Stream.empty();

  @override
  String get language => 'en';

  @override
  Stream<String> get languageChanges => const Stream.empty();

  @override
  String siteOf(String url) => Uri.tryParse(url)?.host ?? '';

  @override
  void siteMoved(String from, String to) {}

  @override
  void siteMoveDropped(String from) {}

  @override
  void siteBrowserOnly(String url) {}

  @override
  Future<Map<String, Object?>> answer(
    Map<String, dynamic> request, {
    required bool personWaiting,
    required String checkSource,
    bool Function()? stillWaiting,
    Future<bool> Function()? onOpened,
    Future<bool> Function(String url, String? method)? onRequest,
    Future<void> Function(String result)? onScript,
  }) async => const {};
}

/// A CloudStream repository row at [url], named [name].
ExtensionRepository _repository(String url, String name, int position) =>
    ExtensionRepository(
      system: ExtensionSystem.cloudstream,
      url: url,
      name: name,
      kind: ExtensionRepository.repositoryKind,
      state: ExtensionRepository.activeState,
      position: position,
      addedAt: DateTime.utc(2026, 11, 18),
    );

/// An update of [name] from [from] to [to], as the catalog's commit writes
/// it: the row and its details, and the old version's `load` row cleared.
ExtensionCatalogWrite _update(String name, String from, String to) =>
    ExtensionCatalogWrite(
      system: ExtensionSystem.cloudstream,
      at: DateTime.utc(2026, 11, 18),
      installs: [
        ExtensionPluginInstall(
          id: _csId(name),
          expectedVersion: from,
          expectedRepositoryUrl: _repo,
          version: to,
          repositoryUrl: _repo,
          name: name,
          detailsJson: _detailsAt(name, to),
        ),
      ],
      clears: [(id: _csId(name), kind: ExtensionFailureKinds.load)],
    );

void main() {
  test('dispose stops hearing its runtime: a load after it is not written '
      'back, and a notice after it is not shown, where both were before; its '
      'plugins stay registered (review M5)', () async {
    final rig = await _rig();
    rig.engine.hasSettings
      ..[_pathOf('Alpha')] = true
      ..[_pathOf('Beta')] = true;
    // Heard while attached: Beta's settings screen is kept, its toast shown.
    await rig.runtime.load(_csId('Beta'));
    await rig.engine.until(() => rig.source('Beta').hasSettings == true);
    var kept = false;
    await rig.engine.until(() {
      rig
          .details('Beta')
          .then((details) => kept = details['hasSettings'] == true);
      return kept;
    });
    rig.engine.emit({
      'event': 'toast',
      'text': 'one',
      'plugin': _pathOf('Beta'),
    });
    await rig.heard();
    expect(rig.lines, [
      'Start-up: 2 installed CloudStream plugins registered',
      'CloudStream: a toast of Beta was not shown: no screen to show it on',
    ]);

    rig.join.dispose();
    await rig.runtime.load(_csId('Alpha'));
    rig.engine.emit({
      'event': 'toast',
      'text': 'two',
      'plugin': _pathOf('Alpha'),
    });
    await rig.heard();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(rig.source('Alpha').hasSettings, isNull, reason: 'not kept');
    expect(await rig.details('Alpha'), isNot(contains('hasSettings')));
    expect(rig.lines, hasLength(2), reason: 'nothing more shown');
    expect(
      [for (final source in rig.runtime.sources) source.id],
      [_csId('Alpha'), _csId('Beta')],
    );
  });

  test('dispose with unregister unregisters the plugins it registered, and '
      'only those; a second dispose does nothing', () async {
    final rig = await _rig();
    rig.runtime.register(
      CloudStreamPluginSource(
        id: _csId('Other'),
        name: 'Other',
        version: '1',
        repositoryUrl: 'https://repo.test/plugins.json',
        filePath: _pathOf('Other'),
      ),
    );
    rig.join.dispose(unregister: true);
    expect(
      [for (final source in rig.runtime.sources) source.id],
      [_csId('Other')],
    );
    rig.join.dispose(unregister: true);
    expect(rig.runtime.sources, hasLength(1));
  });

  test('a waiting screen is heard from the attach, before the join has '
      'registered a plugin (Ruling 2F-67): one the engine opens while its '
      'bulk read is held reaches the mount, which force-closes it with no '
      'screen to show it on', () async {
    final registration = Completer<void>();
    final rig = await _rig(registration: registration.future);
    // A plugin registered outside the join starts the engine: the join's
    // own are not registered yet.
    rig.runtime.register(_gamma());
    await rig.runtime.load(_csId('Gamma'));
    expect(rig.runtime.sources, hasLength(1));
    rig.engine.emit({
      'event': 'uiOpened',
      'session': 5,
      'plugin': _pathOf('Gamma'),
    });
    await rig.engine.until(() => _closes(rig.engine).isNotEmpty);
    expect(_closes(rig.engine), [(5, true)]);
    expect(rig.lines, [
      '${_csId('Gamma').label}: a screen it opened while a person waited '
          'was closed: no screen to show it on',
    ]);
    expect(rig.runtime.sources, hasLength(1), reason: 'still held');
    // The engine ends it; the join's plugins are registered after.
    rig.engine.emit({'event': 'uiClosed', 'session': 5, 'reason': 'closed'});
    registration.complete();
    await rig.engine.until(() => rig.runtime.sources.length == 3);
    expect(
      rig.lines.last,
      'Start-up: 2 installed CloudStream plugins registered',
    );
  });

  test('dispose stops hearing waiting screens: one opened after it reaches '
      'no mount', () async {
    final rig = await _rig();
    await rig.runtime.load(_csId('Alpha'));
    rig.join.dispose();
    rig.engine.emit({
      'event': 'uiOpened',
      'session': 6,
      'plugin': _pathOf('Alpha'),
    });
    await rig.heard();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(_closes(rig.engine), isEmpty);
    expect(rig.lines, ['Start-up: 2 installed CloudStream plugins registered']);
  });

  test('the messages its plugins keep are handed on as counts, without their '
      'words; a disposed join takes back those left, a moment later, and '
      'hears no more', () async {
    final rig = await _rig();
    await rig.runtime.load(_csId('Alpha'));
    void keeps(String name, List<String> titles) => rig.engine.emit({
      'event': 'popups',
      'plugin': _pathOf(name),
      'titles': titles,
    });
    keeps('Alpha', ['One', 'Two']);
    keeps('Beta', ['Three']);
    keeps('Alpha', []);
    keeps('Alpha', ['Four']);
    await _until(() => rig.messages.length == 4);
    expect(rig.messages, [
      (_csId('Alpha'), 2),
      (_csId('Beta'), 1),
      (_csId('Alpha'), 0),
      (_csId('Alpha'), 1),
    ]);
    rig.messages.clear();
    rig.join.dispose();
    expect(rig.messages, isEmpty, reason: 'the app may be going right now');
    await pumpEventQueue();
    expect(
      rig.messages,
      unorderedEquals([(_csId('Alpha'), 0), (_csId('Beta'), 0)]),
    );
    keeps('Alpha', ['Five', 'Six']);
    await rig.heard();
    expect(rig.messages, hasLength(2));
    expect(rig.lines.any((line) => line.contains('One')), isFalse);
  });

  group('following the rows (plan 2H-7, Ruling 2H-15)', () {
    test('the join follows installs, updates, uninstalls and switches, and '
        'its first read alone logs the count it registered', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      expect(rig.lines, [
        'Start-up: 1 installed CloudStream plugin registered',
      ]);
      await _install(rig, 'Beta', '1');
      await _until(() => rig.ids.length == 2);
      await _install(rig, 'Alpha', '2');
      await _until(() => rig.source('Alpha').version == '2');
      expect(rig.source('Alpha').filePath, _pathAt('Alpha', '2'));
      await rig.store.setEnabled(_csId('Beta'), false);
      await _until(() => !rig.ids.contains(_csId('Beta')));
      await rig.store.setEnabled(_csId('Beta'), true);
      await _until(() => rig.ids.contains(_csId('Beta')));
      await rig.store.setUninstalled(_csId('Alpha'));
      await _until(() => !rig.ids.contains(_csId('Alpha')));
      expect(rig.ids, {_csId('Beta')});
      // Writes its key leaves out read nothing.
      final reads = rig.gate.reads;
      await rig.store.markSeen([_csId('Seen')]);
      await rig.store.setPinned(_csId('Beta'), true);
      await _settle();
      expect(rig.gate.reads, reads);
      expect(rig.lines, [
        'Start-up: 1 installed CloudStream plugin registered',
      ]);
    });

    // As SkyStream's join (plan 6C-4): it stays installed, and is not run.
    test('a plugin whose file is gone is let go: no call reaches the engine, '
        'and it gets no load row; once it is back, at the same version, it is '
        'registered again', () async {
      final rig = await _rig(
        installed: [
          ('Alpha', '1', _detailsAt('Alpha', '1')),
          ('Beta', '1', _detailsAt('Beta', '1')),
        ],
      );
      Future<Object?> search() => rig.runtime.call(
        _csId('Alpha'),
        'search',
        {'provider': 'Alpha@1', 'query': 'q'},
        scope: CallScope(),
        priority: CallPriority.onScreen,
        engineBound: const Duration(seconds: 60),
      );
      await rig.failures.record(
        _csId('Alpha'),
        ExtensionFailureKinds.install,
        'files missing',
      );
      await _until(() => !rig.ids.contains(_csId('Alpha')));
      expect(rig.ids, {_csId('Beta')});
      await _failureOf(search());
      await _settle();
      expect(rig.engine.loads, isEmpty);
      expect(await rig.rowsOf('Alpha'), {ExtensionFailureKinds.install});

      await rig.failures.clear(
        _csId('Alpha'),
        kind: ExtensionFailureKinds.install,
      );
      await _until(() => rig.ids.contains(_csId('Alpha')));
      expect(await search(), isEmpty);
      expect(rig.engine.loads, [_pathAt('Alpha', '1')]);
    });

    test("what was typed into a plugin's window is kept while only its file "
        'is gone, and forgotten with its row', () async {
      const typed = 'open-sesame-77';
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      final id = _csId('Alpha');
      rig.engine.held.add('openSettings');
      final opening = rig.runtime.openSettings(id);
      await _until(() => rig.engine.requestsOf('openSettings').isNotEmpty);
      rig.engine.requestsOf('openSettings').single.answer({'session': 1});
      await (await opening).act(4, 'text', typed);

      // Whether the app still tells it, when the plugin no longer loads.
      rig.engine.loadErrors[_pathAt('Alpha', '1')] = (
        'java.lang.Error',
        'no account for $typed',
      );
      Future<bool> tells() async {
        final failure = await _failureOf(rig.runtime.load(id));
        expect(failure.message.startsWith('no account for'), isTrue);
        return failure.message.contains(typed);
      }

      const missing = ExtensionFailureKinds.install;
      await rig.failures.record(id, missing, 'files missing');
      await _until(() => !rig.ids.contains(id));
      await rig.failures.clear(id, kind: missing);
      await _until(() => rig.ids.contains(id));
      expect(await tells(), isFalse);

      await rig.store.setUninstalled(id);
      await _until(() => !rig.ids.contains(id));
      await _install(rig, 'Alpha', '1');
      await _until(() => rig.ids.contains(id));
      expect(await tells(), isTrue, reason: 'nobody knows it any more');
    });

    test('a launch with a plugin whose file is gone registers the others '
        'alone, and learns nothing of it', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1', providers: false))],
        attach: false,
        beforeAttach: (rig) => rig.failures.record(
          _csId('Alpha'),
          ExtensionFailureKinds.install,
          'files missing',
        ),
      );
      rig.attachJoin();
      addTearDown(() => rig.join.dispose());
      await _until(() => rig.gate.reads > 0);
      await _settle();
      expect(rig.ids, isEmpty);
      expect(rig.engineStarts, 0);
      expect(await rig.rowsOf('Alpha'), {ExtensionFailureKinds.install});
    });

    test(
      'a launch with a load row of the running app version still loads '
      'on demand: the first read registers the plugin, clearing and '
      'loading nothing, and its first call loads it (Ruling 2H-20)',
      () async {
        final rig = await _rig(
          installed: [
            ('Alpha', '1', _detailsAt('Alpha', '1', providers: false)),
          ],
          beforeAttach: (rig) => rig.failures.record(
            _csId('Alpha'),
            ExtensionFailureKinds.load,
            'it failed to load',
            appVersion: 'test',
          ),
        );
        await _settle();
        expect(await rig.rowsOf('Alpha'), {
          ExtensionFailureKinds.load,
        }, reason: 'the first read clears no row');
        expect(
          rig.engine.loads,
          isEmpty,
          reason: 'and loads nothing, though its providers are unknown',
        );
        final answer = await rig.runtime.call(
          _csId('Alpha'),
          'search',
          {'provider': 'Alpha', 'query': 'q'},
          scope: CallScope(),
          priority: CallPriority.onScreen,
          engineBound: const Duration(seconds: 60),
        );
        expect(answer, isEmpty);
        expect(rig.engine.loads, [_pathAt('Alpha', '1')]);
      },
    );

    test('a successful load clears the load row, and only that kind', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
        beforeAttach: (rig) async {
          await rig.failures.record(
            _csId('Alpha'),
            ExtensionFailureKinds.load,
            'it failed to load',
            appVersion: 'test',
          );
          await rig.failures.record(
            _csId('Alpha'),
            ExtensionFailureKinds.update,
            'it failed to update',
          );
        },
      );
      await rig.runtime.load(_csId('Alpha'));
      await _until(
        () async =>
            !(await rig.rowsOf('Alpha')).contains(ExtensionFailureKinds.load),
      );
      expect(await rig.rowsOf('Alpha'), {ExtensionFailureKinds.update});
    });

    test("a failed load is remembered for the session, and reloadAfresh "
        "retries (2F's memory): the join never loads it again, and the "
        'success clears its row', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      final path = _pathAt('Alpha', '1');
      rig.engine.loadErrors[path] = (
        'java.lang.IllegalStateException',
        'broken',
      );
      final first = await _failureOf(rig.runtime.load(_csId('Alpha')));
      expect(first, isA<ExtensionFailed>());
      await _until(() async => (await rig.rowsOf('Alpha')).isNotEmpty);
      expect(await _failureOf(rig.runtime.load(_csId('Alpha'))), same(first));
      await _install(rig, 'Beta', '1');
      await _until(() => rig.ids.length == 2);
      await _settle();
      expect(rig.engine.loads, [path], reason: 'once, whatever changes');
      rig.engine.loadErrors.clear();
      await rig.runtime.reloadAfresh(_csId('Alpha'));
      expect(rig.engine.requestsOf('reloadPlugin'), hasLength(1));
      await _until(() async => (await rig.rowsOf('Alpha')).isEmpty);
    });

    test("an update clears the load row, and the new version loads: an apply "
        "that installs 13 and clears 12's row, as the catalog's update does, "
        'gets 13 registered with no row, and its load runs', () async {
      final rig = await _rig(
        installed: [('Alpha', '12', _detailsAt('Alpha', '12'))],
      );
      rig.engine.loadErrors[_pathAt('Alpha', '12')] = (
        'java.lang.IllegalStateException',
        'broken',
      );
      final failed = await _failureOf(rig.runtime.load(_csId('Alpha')));
      expect(failed, isA<ExtensionFailed>(), reason: 'remembered for 12');
      await _until(() async => (await rig.rowsOf('Alpha')).isNotEmpty);
      await rig.catalog.apply(_update('Alpha', '12', '13'));
      await _until(() => rig.source('Alpha').version == '13');
      expect(await rig.rowsOf('Alpha'), isEmpty);
      final loaded = await rig.runtime.load(_csId('Alpha'));
      expect(loaded.version, '13');
      expect(rig.engine.loads, [
        _pathAt('Alpha', '12'),
        _pathAt('Alpha', '13'),
      ]);
    });

    test(
      "a row an old version writes before the new one is registered goes: "
      "12's load fails after the apply and before the join registers 13; "
      "its row is cleared as the join registers 13, and 13's load runs",
      () async {
        final rig = await _rig(
          installed: [('Alpha', '12', _detailsAt('Alpha', '12'))],
        );
        rig.engine.held.add('loadPlugin');
        final loading = _failureOf(rig.runtime.load(_csId('Alpha')));
        await rig.engine.until(
          () => rig.engine.requestsOf('loadPlugin').isNotEmpty,
        );
        rig.gate.hold = Completer<void>();
        await rig.catalog.apply(_update('Alpha', '12', '13'));
        await rig.engine.until(() => rig.gate.waiting == 1);
        rig.engine
            .requestsOf('loadPlugin')
            .single
            .fail('java.lang.IllegalStateException', 'broken');
        expect(await loading, isA<ExtensionFailed>());
        await _until(() async => (await rig.rowsOf('Alpha')).isNotEmpty);
        expect(rig.source('Alpha').version, '12', reason: 'not registered yet');
        rig.gate.hold!.complete();
        await _until(() => rig.source('Alpha').version == '13');
        await _until(() async => (await rig.rowsOf('Alpha')).isEmpty);
        rig.engine.held.remove('loadPlugin');
        final loaded = await rig.runtime.load(_csId('Alpha'));
        expect(loaded.version, '13');
        expect(rig.engine.loads, [
          _pathAt('Alpha', '12'),
          _pathAt('Alpha', '13'),
        ]);
      },
    );

    test(
      'an old load writes nothing into the new version (Review Focus 5): a '
      "load of version 1 delivered after version 2 registered leaves "
      "version 2's details, its registration and its load row as they were",
      () async {
        // Version 2 as the join registers it from its row.
        final two = CloudStreamPluginSource(
          id: _csId('Alpha'),
          name: 'Alpha',
          version: '2',
          repositoryUrl: _repo,
          filePath: _pathAt('Alpha', '2'),
          providers: const [
            CloudStreamProviderInfo(
              name: 'Alpha@2',
              mainUrl: 'https://alpha.test',
            ),
          ],
          hasSettings: false,
        );
        var registerTwo = false;
        final rig = await _rig(
          installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
          // Heard before the join hears it: version 2 is registered as the
          // load of version 1 is delivered, as the join registers an update
          // that lands between a load's answer and its delivery.
          beforeAttach: (rig) async {
            final listening = rig.runtime.loads.listen((load) {
              if (registerTwo && load.$2.version == '1') {
                rig.runtime.register(two);
              }
            });
            addTearDown(listening.cancel);
          },
        );
        rig.gate.hold = Completer<void>();
        final updated = _detailsAt('Alpha', '2', hasSettings: false);
        await rig.store.setInstalled(
          _csId('Alpha'),
          version: '2',
          name: 'Alpha',
          repositoryUrl: _repo,
          detailsJson: updated,
        );
        await rig.engine.until(() => rig.gate.waiting == 1);
        await rig.failures.record(
          _csId('Alpha'),
          ExtensionFailureKinds.load,
          "version 2's own failure",
          appVersion: 'test',
        );
        rig.engine.hasSettings[_pathAt('Alpha', '1')] = true;
        registerTwo = true;
        final load = await rig.runtime.load(_csId('Alpha'));
        expect(load.version, '1');
        await rig.heard();
        await _settle();
        expect(rig.source('Alpha').version, '2');
        expect(
          rig.source('Alpha').hasSettings,
          isFalse,
          reason: "version 1's answer is not version 2's",
        );
        expect(await rig.rowsOf('Alpha'), {ExtensionFailureKinds.load});
        expect(await rig.store.details(_csId('Alpha')), updated);
        rig.gate.hold!.complete();
        await _until(() async => (await rig.rowsOf('Alpha')).isEmpty);
        expect(rig.source('Alpha').hasSettings, isFalse);
        expect(await rig.store.details(_csId('Alpha')), updated);
      },
    );

    test('a load writes hasSettings, providers and extractors for its '
        'version, and registers the plugin again with them, still loaded; a '
        'load that tells the same writes nothing', () async {
      final path = _pathAt('Alpha', '3');
      // Never learned, so the attach learns it (Ruling 2J-40): the engine
      // tells its settings screen and extractors from the first load.
      final rig = await _rig(
        installed: [('Alpha', '3', _detailsAt('Alpha', '3', providers: false))],
        beforeAttach: (rig) async {
          rig.engine.hasSettings[path] = true;
          rig.engine.extractors[path] = 2;
        },
      );
      await rig.runtime.load(_csId('Alpha'));
      await _until(() async => (await rig.details('Alpha'))['extractors'] == 2);
      final details = await rig.details('Alpha');
      expect(details['hasSettings'], isTrue);
      expect(details['providers'], [
        {
          'name': 'Alpha@3',
          'mainUrl': 'https://alpha@3.test',
          'lang': null,
          'types': <Object?>[],
          'hasMainPage': false,
          'sections': <Object?>[],
        },
      ]);
      expect(
        details..removeWhere(
          (key, _) => {'hasSettings', 'providers', 'extractors'}.contains(key),
        ),
        jsonDecode(_detailsAt('Alpha', '3', providers: false)),
        reason: 'the rest of the details kept',
      );
      final alpha = rig.source('Alpha');
      expect(alpha.hasSettings, isTrue);
      expect([for (final p in alpha.providers) p.name], ['Alpha@3']);
      expect(alpha.extractors, 2);
      await rig.runtime.load(_csId('Alpha'));
      expect(rig.engine.loads, [path], reason: 'still loaded');
      expect(rig.engine.unloads, isEmpty);
      expect(rig.gate.merges, 1);
      await rig.runtime.reloadAfresh(_csId('Alpha'));
      await rig.heard();
      await _settle();
      expect(rig.gate.merges, 1, reason: 'it told the same');
    });

    test(
      'a fresh install is loaded once to learn its providers: one never '
      'learned at attach too (Ruling 2J-40), none with providers, none for '
      'a plugin switched back on whose details name its providers, and a '
      'failed one is not retried by a change that leaves it registered',
      () async {
        final rig = await _rig(
          installed: [
            ('Alpha', '1', _detailsAt('Alpha', '1', providers: false)),
          ],
        );
        await rig.engine.until(
          () => rig.engine.loads.contains(_pathAt('Alpha', '1')),
        );
        await _until(() => rig.source('Alpha').providers.isNotEmpty);
        await _install(rig, 'Gamma', '1', providers: false);
        await rig.engine.until(
          () => rig.engine.loads.contains(_pathAt('Gamma', '1')),
        );
        await _until(() => rig.source('Gamma').providers.isNotEmpty);
        await _until(
          () async => (await rig.details('Gamma'))['providers'] != null,
        );
        await _install(rig, 'Delta', '1');
        await _until(() => rig.ids.contains(_csId('Delta')));
        // A fresh install whose load fails: remembered, never retried.
        final epsilon = _pathAt('Epsilon', '1');
        rig.engine.loadErrors[epsilon] = ('java.lang.LinkageError', 'broken');
        await _install(rig, 'Epsilon', '1', providers: false);
        await rig.engine.until(() => rig.engine.loads.contains(epsilon));
        await _until(() async => (await rig.rowsOf('Epsilon')).isNotEmpty);
        // Switched off and on with the providers its load wrote, as a loaded
        // plugin's details hold them: registered again, and not loaded again.
        await rig.store.setEnabled(_csId('Gamma'), false);
        await _until(() => !rig.ids.contains(_csId('Gamma')));
        await rig.store.setEnabled(_csId('Gamma'), true);
        await _until(() => rig.ids.contains(_csId('Gamma')));
        await _install(rig, 'Zeta', '1');
        await _until(() => rig.ids.contains(_csId('Zeta')));
        await _settle();
        expect(rig.engine.loads, [
          _pathAt('Alpha', '1'),
          _pathAt('Gamma', '1'),
          epsilon,
        ]);
      },
    );

    test('a repository row change re-sends the repositories: a change of an '
        "address, a name, a state or a switch after the first read, never a "
        "check's time", () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
        web: true,
        // An engine runs before the join attaches: the join's first read of
        // the repository rows would reach it.
        beforeAttach: (rig) async {
          await rig.repositories.upsert(
            _repository('https://one.test/repo.json', 'One', 0),
          );
          rig.runtime.register(_gamma());
          await rig.runtime.load(_csId('Gamma'));
        },
      );
      List<Object?> sent() => [
        for (final request in rig.engine.requestsOf('setRepositories'))
          request.params['repositories'],
      ];
      await _until(() => rig.ids.contains(_csId('Alpha')));
      await _settle();
      expect(sent(), [
        [
          {'url': 'https://one.test/repo.json', 'name': 'One'},
        ],
      ], reason: "the engine's start told it; the first read tells nothing");
      await rig.repositories.upsert(
        _repository('https://two.test/repo.json', 'Two', 1),
      );
      await rig.engine.until(() => sent().length == 2);
      await rig.repositories.recordCheck(
        ExtensionSystem.cloudstream,
        'https://one.test/repo.json',
        at: DateTime.utc(2026, 11, 18, 10),
      );
      await _settle();
      expect(sent(), hasLength(2), reason: "a check's time is not a change");
      await rig.repositories.recordCheck(
        ExtensionSystem.cloudstream,
        'https://one.test/repo.json',
        at: DateTime.utc(2026, 11, 18, 11),
        name: 'Uno',
      );
      await rig.engine.until(() => sent().length == 3);
      await rig.repositories.setState(
        ExtensionSystem.cloudstream,
        'https://two.test/repo.json',
        ExtensionRepository.removedState,
      );
      await rig.engine.until(() => sent().length == 4);
      await rig.repositories.setEnabled(
        ExtensionSystem.cloudstream,
        'https://one.test/repo.json',
        false,
      );
      await rig.engine.until(() => sent().length == 5);
      expect(sent().skip(1), [
        [
          {'url': 'https://one.test/repo.json', 'name': 'One'},
          {'url': 'https://two.test/repo.json', 'name': 'Two'},
        ],
        [
          {'url': 'https://one.test/repo.json', 'name': 'Uno'},
          {'url': 'https://two.test/repo.json', 'name': 'Two'},
        ],
        [
          {'url': 'https://one.test/repo.json', 'name': 'Uno'},
        ],
        <Object?>[],
      ]);
    });

    test("the join hands the runtime's added repositories and released files "
        "on; a callback's throw is warned of by its type alone, and the next "
        'is handed on', () async {
      final rig = await _rig();
      await rig.runtime.load(_csId('Alpha'));
      Map<String, Object?> added(String name) => {
        'event': 'repositoryAdded',
        'url': 'https://$name.test/secret-key/repo.json',
        'name': name,
        'plugin': _pathOf('Alpha'),
      };
      rig.engine.emit(added('mega'));
      await _until(() => rig.added.isNotEmpty);
      expect(
        [for (final event in rig.added) (event.url, event.name, event.plugin)],
        [('https://mega.test/secret-key/repo.json', 'mega', _csId('Alpha'))],
      );
      rig.onAdded = (event) => throw StateError('at /secret/path');
      rig.engine.emit(added('broken'));
      await _until(() => rig.lines.length == 2);
      rig.onAdded = (event) async => rig.added.add(event);
      rig.engine.emit(added('later'));
      await _until(() => rig.added.length == 2);
      expect(rig.added.last.name, 'later');
      await rig.store.setUninstalled(_csId('Beta'));
      await _until(() => rig.released.isNotEmpty);
      expect(rig.released, [_pathOf('Beta')]);
      rig.onReleased = (path) async => throw StateError('at /secret/path');
      await rig.store.setUninstalled(_csId('Alpha'));
      await _until(() => rig.lines.length == 3);
      expect(rig.lines.skip(1), [
        'Start-up: a repository a CloudStream plugin added was not handed on '
            '(StateError)',
        'Start-up: a file CloudStream let go of was not handed on (StateError)',
      ]);
    });
  });

  // Plan 2J (Ruling 2J-39 (2)): a row the join can't read would read pending
  // for good in the searchable-providers view, which a load row reads as
  // failed. The join's own load rows are in its words; the engine's, in
  // others, stay. As SkyStream's join does (Ruling 2J-23, M10; Ruling 2J-25,
  // C-M6).
  group('the load rows (Ruling 2J-39 (2))', () {
    test("a row whose details can't be read gets a load row, and loses it "
        'once it registers', () async {
      final rig = await _rig(
        installed: [
          ('Alpha', '1', _details('Alpha')),
          ('Broken', '1', '{"secret": '),
        ],
        attach: false,
      );
      rig.attachJoin();
      addTearDown(() => rig.join.dispose());
      await _until(() async => (await rig.loadRows()).isNotEmpty);
      expect(rig.ids, {_csId('Alpha')});
      expect(await rig.loadRows(), {
        _csId('Broken'):
            'unexpected: [badDownload] its details could not be read',
      });
      // In the view, the row reads failed, not pending.
      Future<SearchableProviders> view() async => searchableProvidersOf(
        SearchableInputs(
          cloudStreamPlugins: await rig.store.list(ExtensionSystem.cloudstream),
          loadFailed: (await rig.loadRows()).keys.toSet(),
          cloudStreamProviders: [
            for (final provider in rig.runtime.providers())
              (plugin: provider.plugin, name: provider.info.name),
          ],
          cloudStreamSources: rig.runtime.sources,
        ),
      );
      final skipped = await view();
      expect(skipped.entryFor(_csId('Broken'))?.state, SearchableState.failed);
      expect(
        skipped.entryFor(_csId('Alpha'), provider: 'Alpha')?.state,
        SearchableState.ready,
      );

      // Another read skips it again: the row it has stands, written once.
      await rig.store.setInstalled(
        _csId('Gamma'),
        version: '1',
        name: 'Gamma',
        repositoryUrl: _repo,
        detailsJson: _details('Gamma'),
      );
      await _until(() => rig.ids.contains(_csId('Gamma')));
      await _settle();
      final failures = await rig.failures.list(
        system: ExtensionSystem.cloudstream,
      );
      expect(
        [for (final row in failures) (row.id, row.kind, row.attempts)],
        [(_csId('Broken'), ExtensionFailureKinds.load, 1)],
      );

      // An update whose details read: it registers, and its row goes.
      await rig.store.setInstalled(
        _csId('Broken'),
        version: '2',
        name: 'Broken',
        repositoryUrl: _repo,
        detailsJson: _detailsAt('Broken', '2'),
      );
      await _until(() => rig.ids.contains(_csId('Broken')));
      await _until(() async => (await rig.loadRows()).isEmpty);
      expect(
        (await view()).entryFor(_csId('Broken'), provider: 'Broken@2')?.state,
        SearchableState.ready,
      );
    });

    test('at attach, a plugin that registers loses a load row with the '
        "join's text from an earlier run, and keeps the engine's", () async {
      final rig = await _rig(
        beforeAttach: (rig) async {
          // An earlier run's rows: the join's for Alpha; the engine's for
          // Beta, in its own words.
          await rig.failures.record(
            _csId('Alpha'),
            ExtensionFailureKinds.load,
            'its details could not be read',
          );
          await rig.failures.record(
            _csId('Beta'),
            ExtensionFailureKinds.load,
            'it failed to load',
            appVersion: 'test',
          );
        },
      );
      await _until(() async => (await rig.loadRows()).length == 1);
      await _settle();
      expect(await rig.loadRows(), {_csId('Beta'): 'it failed to load'});
      expect(rig.engine.loads, isEmpty, reason: 'and it loads nothing');
    });

    // Ruling 2J-40, the review's M2 (probe D), as SkyStream's join.
    test('a switched-off row gets no load row, readable or not', () async {
      final rig = await _rig(
        installed: [
          ('Alpha', '1', _details('Alpha')),
          ('Off', '1', _details('Off')),
          ('Broken', '1', '{"secret": '),
        ],
        attach: false,
      );
      await rig.store.setEnabled(_csId('Off'), false);
      await rig.store.setEnabled(_csId('Broken'), false);
      rig.attachJoin();
      addTearDown(() => rig.join.dispose());
      await _until(() => rig.ids.contains(_csId('Alpha')));
      await _settle();
      expect(rig.ids, {_csId('Alpha')});
      expect(await rig.loadRows(), isEmpty);
    });

    // Ruling 2J-40, the review's M5, as SkyStream's join.
    test('a join writes no failure row after it is detached: a write that '
        'would land after a runtime rebuild lands before the next join '
        'reads', () async {
      final rig = await _rig(
        installed: [
          ('Alpha', '1', _details('Alpha')),
          ('Broken', '1', '{"secret": '),
        ],
        attach: false,
      );
      // The old join's write for Broken begins, and is held.
      rig.failures.holdRecords = Completer<void>();
      rig.attachJoin();
      await _until(() => rig.failures.recordsWaiting == 1);
      // The runtime built again: the old join is detached, Broken's details
      // are fixed, and a new runtime's join attaches after it.
      rig.join.dispose();
      final detached = rig.join.detached;
      await rig.store.setInstalled(
        _csId('Broken'),
        version: '2',
        name: 'Broken',
        repositoryUrl: _repo,
        detailsJson: _detailsAt('Broken', '2'),
      );
      final runtime = rig.newRuntime();
      final join = rig.attachTo(runtime, after: detached);
      addTearDown(join.dispose);
      await _until(
        () => runtime.sources.any((source) => source.id == _csId('Broken')),
      );
      await _settle();
      expect(await rig.loadRows(), isEmpty, reason: 'still held');
      rig.failures.holdRecords!.complete();
      rig.failures.holdRecords = null;
      await detached;
      // Broken registered: the old join's row lands, and the new join clears
      // it.
      await _until(() async => (await rig.loadRows()).isEmpty);
      await _settle();
      expect(await rig.loadRows(), isEmpty);
    });

    // Ruling 2J-40: a learning load cancelled (CloudStream switched off, a
    // runtime built again, the app quit) leaves a plugin with nothing learned
    // and no load row; the next launch learns it.
    test('at attach, a plugin whose providers were never learned, and that has '
        'no load row, is loaded to learn them: a cancelled learning load '
        'recovers at the next launch', () async {
      final rig = await _rig(installed: [('Alpha', '1', _details('Alpha'))]);
      // A fresh install, learned after the first read: its load is held,
      // then cancelled as the runtime closes.
      rig.engine.held.add('loadPlugin');
      final gamma = _pathAt('Gamma', '1');
      await _install(rig, 'Gamma', '1', providers: false);
      await rig.engine.until(() => rig.engine.loads.contains(gamma));
      rig.join.dispose();
      await rig.runtime.close();
      await _settle();
      expect(await rig.rowsOf('Gamma'), isEmpty, reason: 'a cancel is none');
      expect((await rig.details('Gamma'))['providers'], isNull);

      // The next launch: a runtime and a join of their own.
      rig.engine.held.remove('loadPlugin');
      final runtime = rig.newRuntime();
      final join = rig.attachTo(runtime);
      addTearDown(join.dispose);
      await rig.engine.until(
        () => rig.engine.loads.where((path) => path == gamma).length == 2,
      );
      await _until(
        () async => (await rig.details('Gamma'))['providers'] != null,
      );
      expect(
        [for (final path in rig.engine.loads) path.split('/').last],
        ['Gamma@1.cs3', 'Gamma@1.cs3'],
        reason: "Alpha's providers were learned: it loads on demand",
      );
    });

    // Plan 6D-R8: that an earlier version had settings says nothing of this
    // one's providers.
    test('at attach, a plugin that was updated before any version was loaded '
        'for its providers is loaded to learn them, and keeps its gear '
        'meanwhile', () async {
      final rig = await _rig(
        installed: [
          (
            'Gamma',
            '2',
            _detailsAt('Gamma', '2', providers: false, hadSettings: true),
          ),
        ],
        attach: false,
      );
      rig.engine.held.add('loadPlugin');
      rig.attachJoin();
      addTearDown(rig.join.dispose);
      await rig.engine.until(() => rig.engine.loads.isNotEmpty);
      expect(rig.runtime.hasSettings(_csId('Gamma')), isTrue);
      rig.engine.requestsOf('loadPlugin').single.answer({
        'providers': [
          {'name': 'Gamma', 'mainUrl': 'https://gamma.test'},
        ],
        'extractors': 0,
        'hasSettings': false,
        'ms': 1,
      });
      await _until(
        () async => (await rig.details('Gamma'))['providers'] != null,
      );
      expect(rig.runtime.hasSettings(_csId('Gamma')), isFalse);
      expect(rig.engine.loads, [_pathAt('Gamma', '2')]);
    });

    // Ruling 2J-42, R3: a load tells a plugin's settings flag whatever else
    // it tells, so one whose details hold only that flag was loaded. Loading
    // it again at attach would start the engine at every launch, for a
    // plugin that serves nothing.
    test('at attach, a plugin whose load told only its settings flag is not '
        'loaded again: the engine is not started for it', () async {
      final rig = await _rig(
        installed: [
          (
            'Gamma',
            '1',
            _detailsAt(
              'Gamma',
              '1',
              providers: false,
              extractors: 0,
              hasSettings: false,
            ),
          ),
          (
            'Delta',
            '1',
            _detailsAt(
              'Delta',
              '1',
              providers: false,
              extractors: 0,
              hasSettings: true,
            ),
          ),
          // Its load row is written in the pass that loads, after it, each
          // plugin never learned.
          ('Broken', '1', '{"secret": '),
        ],
        attach: false,
      );
      rig.attachJoin();
      addTearDown(rig.join.dispose);
      await _until(
        () async => (await rig.loadRows()).containsKey(_csId('Broken')),
      );
      await _settle();
      expect(rig.ids, {_csId('Gamma'), _csId('Delta')});
      expect(rig.engineStarts, 0);
      expect(rig.engine.loads, isEmpty);
    });

    // Ruling 2J-42, R2: what a load told is written on the join's write
    // queue, so a join detached has nothing left to land, and the next
    // join's read can't come before it.
    test("a load's write-back begun before dispose lands before the join is "
        'detached', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      // A fresh install, loaded to learn its providers: the write of what
      // its load told is held.
      rig.gate.mergeHold = Completer<void>();
      await _install(rig, 'Gamma', '1', providers: false);
      await _until(() => rig.gate.mergesWaiting == 1);

      rig.join.dispose();
      var detached = false;
      unawaited(rig.join.detached.then((_) => detached = true));
      await _settle();
      expect(detached, isFalse, reason: 'its write-back is still on its way');

      rig.gate.mergeHold!.complete();
      await rig.join.detached;
      expect(rig.gate.mergesWaiting, 0);
      expect(
        (await rig.details('Gamma'))['providers'],
        isNotNull,
        reason: 'it landed before the join was detached',
      );
    });

    // Ruling 2J-47 (J2): the write-back starts its writes in the load's turn
    // (Ruling 2H-49), and chains only their end onto the join's queue. So
    // while the queue still waits on the join this one replaces, an
    // incident's row recorded after the load is not cleared by a write that
    // starts later.
    test("a load's write-back starts its writes in the load's turn, while the "
        "join's queue still waits on the join it replaces: an out-of-memory "
        'row recorded after it stays (Ruling 2H-49)', () async {
      final rig = await _rig(
        installed: [
          ('Alpha', '1', _detailsAt('Alpha', '1')),
          ('Gamma', '1', _detailsAt('Gamma', '1', providers: false)),
        ],
        attach: false,
      );
      final previous = Completer<void>();
      rig.join = rig.attachTo(rig.runtime, after: previous.future);
      addTearDown(() {
        if (!previous.isCompleted) previous.complete();
        rig.join.dispose();
      });
      await _until(() => rig.ids.contains(_csId('Gamma')));

      // A title's load of Gamma: its write-back tells its providers.
      await rig.runtime.load(_csId('Gamma'));
      await rig.heard();
      await _settle();

      // An out-of-memory incident's row, recorded after the load.
      rig.engine.emit({
        'event': 'outOfMemory',
        'plugin': _pathAt('Gamma', '1'),
        'where': 'thread',
        'maxMemoryMb': 512,
      });
      await rig.heard();
      await _until(
        () async =>
            (await rig.rowsOf('Gamma')).contains(ExtensionFailureKinds.load),
      );

      // The join it replaces is detached: the queue goes on.
      previous.complete();
      await _settle();
      await _until(
        () async => (await rig.details('Gamma'))['providers'] != null,
      );
      await _settle();
      expect(
        await rig.rowsOf('Gamma'),
        contains(ExtensionFailureKinds.load),
        reason: "the incident's row stays",
      );
    });

    // Ruling 2J-47 (J3): the write-back joins the join's queue, and never
    // replaces it, so `detached` still waits for what was queued before it:
    // the join this one replaces first.
    test(
      'a join disposed after a write-back is detached only once the writes '
      'queued before it have landed too: the join it replaces first',
      () async {
        final rig = await _rig(
          installed: [
            ('Alpha', '1', _detailsAt('Alpha', '1')),
            ('Gamma', '1', _detailsAt('Gamma', '1', providers: false)),
          ],
          attach: false,
        );
        final previous = Completer<void>();
        rig.join = rig.attachTo(rig.runtime, after: previous.future);
        addTearDown(() {
          if (!previous.isCompleted) previous.complete();
        });
        await _until(() => rig.ids.contains(_csId('Gamma')));
        await rig.runtime.load(_csId('Gamma'));
        await rig.heard();
        await _until(
          () async => (await rig.details('Gamma'))['providers'] != null,
        );

        rig.join.dispose();
        var detached = false;
        unawaited(rig.join.detached.then((_) => detached = true));
        await _settle();
        expect(
          detached,
          isFalse,
          reason: 'the join it replaces is not detached',
        );
        previous.complete();
        await rig.join.detached;
      },
    );
  });

  group('fix round 1 (Rulings 2H-45 and 2H-49)', () {
    test('a same-session reinstall is loaded once to learn its providers, as '
        'a fresh install is: its details name neither providers nor link '
        'extractors (Ruling 2H-45)', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      final path = _pathAt('Gamma', '1');
      int loadsOfGamma() => rig.engine.loads.where((p) => p == path).length;
      await _install(rig, 'Gamma', '1', providers: false);
      await rig.engine.until(() => loadsOfGamma() == 1);
      await _until(
        () async => (await rig.details('Gamma'))['providers'] != null,
      );
      await rig.store.setUninstalled(_csId('Gamma'));
      await _until(() => !rig.ids.contains(_csId('Gamma')));
      await _install(rig, 'Gamma', '1', providers: false);
      await rig.engine.until(() => loadsOfGamma() == 2);
      await _until(
        () async => (await rig.details('Gamma'))['providers'] != null,
      );
      await _settle();
      expect(loadsOfGamma(), 2, reason: 'once each install');
    });

    test('a plugin switched back on whose details name providers is not '
        'loaded (Ruling 2H-45)', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      await rig.store.setEnabled(_csId('Alpha'), false);
      await _until(() => rig.ids.isEmpty);
      await rig.store.setEnabled(_csId('Alpha'), true);
      await _until(() => rig.ids.contains(_csId('Alpha')));
      await _settle();
      expect(rig.engine.loads, isEmpty);
    });

    test('a plugin switched back on whose details name link extractors only '
        'is not loaded (Ruling 2H-45)', () async {
      final rig = await _rig(
        installed: [
          (
            'Alpha',
            '1',
            _detailsAt('Alpha', '1', providers: false, extractors: 2),
          ),
        ],
      );
      await rig.store.setEnabled(_csId('Alpha'), false);
      await _until(() => rig.ids.isEmpty);
      await rig.store.setEnabled(_csId('Alpha'), true);
      await _until(() => rig.ids.contains(_csId('Alpha')));
      await _settle();
      expect(rig.engine.loads, isEmpty);
      expect(rig.source('Alpha').extractors, 2);
    });

    test("a load row recorded while a load's write-back waits survives it: "
        'the merge and the clear are queued together, so an out-of-memory '
        "incident's row stays behind the refusal (P9)", () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      final path = _pathAt('Gamma', '1');
      rig.gate.mergeHold = Completer<void>();
      await _install(rig, 'Gamma', '1', providers: false);
      await _until(() => rig.gate.mergesWaiting == 1);
      rig.engine.emit({
        'event': 'outOfMemory',
        'plugin': path,
        'where': 'thread',
        'maxMemoryMb': 512,
      });
      await rig.heard();
      await _until(
        () async =>
            (await rig.rowsOf('Gamma')).contains(ExtensionFailureKinds.load),
      );
      rig.gate.mergeHold!.complete();
      await _until(() => rig.gate.mergesWaiting == 0);
      await _until(
        () async => (await rig.details('Gamma'))['providers'] != null,
      );
      await _settle();
      expect(await rig.rowsOf('Gamma'), {
        ExtensionFailureKinds.load,
      }, reason: "the incident's row stays");
      expect(
        await _failureOf(rig.runtime.load(_csId('Gamma'))),
        isA<ExtensionOutOfMemory>(),
      );
    });

    test('switched off and on while its unload is held: its file, registered '
        'again, is never released (P14, X1)', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      await rig.runtime.load(_csId('Alpha'));
      rig.engine.held.add('unloadPlugin');
      await rig.store.setEnabled(_csId('Alpha'), false);
      await _until(() => rig.engine.requestsOf('unloadPlugin').isNotEmpty);
      await rig.store.setEnabled(_csId('Alpha'), true);
      await _until(() => rig.ids.contains(_csId('Alpha')));
      rig.engine.requestsOf('unloadPlugin').single.answer({'unloaded': true});
      await _settle();
      expect(rig.released, isEmpty);
    });

    test('an update of a plugin not loaded releases its old file at once '
        '(P18, X2)', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      await _install(rig, 'Alpha', '2');
      await _until(() => rig.source('Alpha').version == '2');
      await _until(() => rig.released.isNotEmpty);
      expect(rig.released, [_pathAt('Alpha', '1')]);
      expect(rig.engine.unloads, isEmpty, reason: 'no engine held it');
    });

    test("a load in flight while an unrelated row changes keeps 2F's memory: "
        'an unchanged source is not registered again, so its failure is '
        'remembered and recorded (P16, X7)', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      rig.engine.held.add('loadPlugin');
      final loading = _failureOf(rig.runtime.load(_csId('Alpha')));
      await _until(() => rig.engine.requestsOf('loadPlugin').isNotEmpty);
      await _install(rig, 'Beta', '1');
      await _until(() => rig.ids.contains(_csId('Beta')));
      rig.engine
          .requestsOf('loadPlugin')
          .single
          .fail('java.lang.IllegalStateException', 'broken');
      final failure = await loading;
      await _until(() async => (await rig.rowsOf('Alpha')).isNotEmpty);
      expect(await _failureOf(rig.runtime.load(_csId('Alpha'))), same(failure));
    });

    test('a disposed join follows nothing: a row change after its dispose '
        'reads and registers nothing (P17, X8)', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
      );
      rig.join.dispose();
      final reads = rig.gate.reads;
      await _install(rig, 'Beta', '1');
      await _settle();
      expect(rig.ids, {_csId('Alpha')});
      expect(rig.gate.reads, reads);
    });

    test('an attach that fails leaves nothing running: with a repository '
        'watch that throws, the attach throws, its plugin follower stops, '
        'and its runtime is heard no more (X9)', () async {
      final rig = await _rig(
        installed: [('Alpha', '1', _detailsAt('Alpha', '1'))],
        attach: false,
      );
      expect(
        () => rig.attachJoin(repositories: _ThrowingRepositories.new),
        throwsA(isA<StateError>()),
      );
      await _install(rig, 'Beta', '1');
      await _settle();
      expect(rig.runtime.sources, isEmpty, reason: 'no plugin follower left');
      // Its runtime runs on: a load, a repository added, a file let go of.
      rig.runtime.register(_gamma());
      await rig.runtime.load(_csId('Gamma'));
      rig.engine.emit({
        'event': 'repositoryAdded',
        'url': 'https://mega.test/repo.json',
        'name': 'Mega',
        'plugin': _pathOf('Gamma'),
      });
      rig.runtime.unregister(_csId('Gamma'));
      await rig.heard();
      await _settle();
      expect(rig.gate.merges, 0, reason: 'no load is written back');
      expect(rig.added, isEmpty);
      expect(rig.released, isEmpty);
      expect(rig.lines, isEmpty);
    });

    test(
      'no CloudStream line is logged when nothing is installed (X10)',
      () async {
        final rig = await _rig(installed: []);
        await _until(() => rig.gate.reads > 0);
        await _settle();
        expect(rig.lines, isEmpty);
      },
    );
  });
}
