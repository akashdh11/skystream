// The four systems' catalogs in one shape, for the tests of what may run beside
// what (plan 6C-3): a host whose list a test holds, versions it serves, and a
// lock and a clock the test has in hand.
//
// The clock stands still, at the time the seeded rows were written. So a
// repository that was removed and added again reads as before in every field:
// what tells the two apart can't be a time. For Nuvio and Stremio it does so
// where a test says it ([RaceRig.clockStands]). No test here waits a fixed time:
// each order is forced by a hold.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_build_gate.dart';

import '../cloudstream/cloudstream_rig.dart'
    show CloudStreamRig, cloudStreamRig;
import '../nuvio/fake_secrets.dart';
import '../stremio/stremio_rig.dart' show FakeStremioAnswer;
import '../stremio/stremio_runtime_rig.dart';
import 'catalog_rig.dart';
import 'stremio_address_places.dart';

const raceActive = ExtensionRepository.activeState;
const raceRemoved = ExtensionRepository.removedState;

/// The time the seeds were written at, at which SkyStream's and CloudStream's
/// catalogs write too. Nuvio's and Stremio's go by [RaceRig.clock].
final raceTime = DateTime.utc(2026, 11, 18, 12);

/// How long a test waits for what should come at once, before it says that it
/// never came. It is a limit, not a delay.
const raceLimit = Duration(seconds: 30);

/// One rig of each system, by its name.
final raceRigs = <String, RaceRig Function()>{
  'SkyStream': SkyStreamRace.new,
  'CloudStream': CloudStreamRace.new,
  'Nuvio': NuvioRace.new,
  'Stremio': StremioRace.new,
};

/// The systems that download extensions.
final installRigs = <String, InstallRaceRig Function()>{
  'SkyStream': SkyStreamRace.new,
  'CloudStream': CloudStreamRace.new,
};

/// Requests held until [release]. Only the first ones, as many as the hold is
/// for: those after them are answered at once.
final class RaceHold {
  final _reached = Completer<void>();
  final _released = Completer<void>();

  /// Completes when the first request is held.
  Future<void> get reached => _reached.future.timeout(raceLimit);

  bool get isReached => _reached.isCompleted;

  /// Lets the held requests be answered.
  void release() {
    if (!_released.isCompleted) _released.complete();
  }

  Future<void> _wait() {
    if (!_reached.isCompleted) _reached.complete();
    return _released.future;
  }
}

/// A repository store whose [reorder] waits while [hold] is set: a person's
/// action that holds the catalog's lock for as long as a test wants.
final class HeldRepositories extends ExtensionRepositoryStore {
  HeldRepositories(super.db);

  RaceHold? hold;

  /// Holds the answer of the next [list], whose rows are read by then: who asked
  /// goes on with what a person has changed meanwhile.
  RaceHold? nextList;

  @override
  Future<List<ExtensionRepository>> list(ExtensionSystem system) async {
    final held = nextList;
    nextList = null;
    final rows = await super.list(system);
    await held?._wait();
    return rows;
  }

  /// Holds the next [withListing] before it reads its row.
  RaceHold? nextListing;

  @override
  Future<({ExtensionRepository row, String? listingJson})?> withListing(
    ExtensionSystem system,
    String url,
  ) async {
    final held = nextListing;
    nextListing = null;
    await held?._wait();
    return super.withListing(system, url);
  }

  @override
  Future<void> reorder(ExtensionSystem system, List<String> urls) async {
    await hold?._wait();
    await super.reorder(system, urls);
  }
}

/// A plugin store that counts how often the whole table is read.
final class CountedPlugins extends ExtensionPluginStore {
  CountedPlugins(super.db);

  int wholeReads = 0;

  @override
  Future<List<ExtensionPluginRecord>> list(ExtensionSystem system) {
    wholeReads++;
    return super.list(system);
  }
}

/// Asks for [catalog]'s lock, as a person's action that takes long does, and
/// keeps it, once it is reached, until the hold is released. The catalog reads
/// [repositories]; [order] is its active repositories' addresses as they are.
RaceHold takeCatalogLock(
  ExtensionCatalog catalog,
  HeldRepositories repositories,
  List<String> order,
) {
  final hold = repositories.hold = RaceHold();
  addTearDown(hold.release);
  unawaited(
    catalog
        .reorderRepositories(order)
        .whenComplete(() => repositories.hold = null),
  );
  return hold;
}

/// A system's catalog over the fakes of `catalog_rig.dart`. A host has one
/// repository, or is one add-on; it offers one extension, `one`.
abstract base class RaceRig {
  RaceRig(this.system, {AppDatabase? db}) : stores = catalogRig(db: db);

  final ExtensionSystem system;
  final CatalogRig stores;

  /// The catalog's log lines.
  final logs = <String>[];

  late final HeldRepositories repositories = HeldRepositories(stores.db);

  late final CountedPlugins plugins = CountedPlugins(stores.db);

  late final ExtensionCatalog catalog = started();

  /// Whether [clock] stands at [raceTime]. A test sets it in which a repository
  /// is removed and added again, so that no time tells the two apart.
  bool clockStands = false;

  var _reads = 0;

  /// The clock of Nuvio's and Stremio's catalogs. It goes on from [raceTime] by
  /// a millisecond with each reading, unless [clockStands]: their joins read a
  /// changed list again by its update time, so the store stops a check that
  /// writes one with the time the row has (6G-3a).
  late final Clock clock = Clock(
    () =>
        clockStands ? raceTime : raceTime.add(Duration(milliseconds: ++_reads)),
  );

  /// A catalog over the rows and the files that are there, as the app's next
  /// start makes one.
  ExtensionCatalog started();

  /// The stored address of [host]'s repository.
  String at(String host);

  /// The address of [host] whose answer ends a check of it.
  String listAt(String host);

  /// The id of [host]'s extension.
  ExtensionId one(String host);

  /// [host]'s list as it is stored, offering its extension at [version].
  String listingOf(String host, int version);

  /// Answers every request to [host] but the one to [listAt], for each version
  /// up to 9.
  void serveTheRest(String host);

  /// Answers each request to [url] with [body]'s text, or, where it gives
  /// null, with a 500.
  void route(String url, Future<String?> Function() body);

  /// The body [listAt] answers for [version].
  String listBody(String host, int version);

  /// How many requests [url] was sent.
  int sentTo(String url);

  /// The hosts that were asked, in order, each once for each time in a row.
  List<String> get asked;

  /// Whether the catalog builds [host]'s list inside the app's gate.
  bool get buildsInGate => true;

  /// Serves [host] at [version].
  void serve(String host, {int version = 1}) {
    serveTheRest(host);
    route(listAt(host), () async => listBody(host, version));
  }

  /// Answers every request for [host]'s list with a 500.
  void breakDown(String host) {
    serveTheRest(host);
    route(listAt(host), () async => null);
  }

  /// Holds the first request for [host]'s list, to be answered with
  /// [version], or a 500 when null, or with [body]; those after it are answered
  /// at once with [then].
  RaceHold holdList(
    String host, {
    int? version = 1,
    int then = 1,
    String? body,
  }) {
    serveTheRest(host);
    final hold = RaceHold();
    var asked = 0;
    route(listAt(host), () async {
      if (asked++ > 0) return listBody(host, then);
      await hold._wait();
      return body ?? (version == null ? null : listBody(host, version));
    });
    return hold;
  }

  /// [host]'s repository, active and switched on, its list stored at
  /// [version], or as [listing], or never read when [version] is null.
  Future<void> seed(
    String host, {
    int? version = 1,
    int position = 0,
    String? listing,
  }) async {
    await stores.repositories.upsert(
      ExtensionRepository(
        system: system,
        url: at(host),
        kind: system == ExtensionSystem.stremio
            ? ExtensionRepository.addonKind
            : ExtensionRepository.repositoryKind,
        state: raceActive,
        addedAt: raceTime,
        position: position,
      ),
    );
    if (version == null) return;
    await stores.repositories.recordCheck(
      system,
      at(host),
      at: raceTime,
      listingJson: listing ?? listingOf(host, version),
      updatedAt: raceTime,
      name: nameOf(host),
    );
  }

  /// Removes [host]'s repository by its row alone, as another one who writes
  /// the store does: the catalog's ledger knows nothing of it.
  Future<void> removeUnseen(String host) =>
      stores.repositories.setState(system, at(host), raceRemoved);

  /// What [host]'s repository calls itself.
  String nameOf(String host) => 'Repo ${host.split('.').first}';

  /// The row of [host]'s repository, also of one that was removed.
  Future<ExtensionRepository?> row(String host) =>
      stores.repositories.at(system, at(host));

  /// The version [host]'s stored list offers; null for no list.
  Future<int?> listed(String host) async {
    final text = await stores.repositories.listing(system, at(host));
    final found = RegExp('"version":"?([0-9]+)').firstMatch(text ?? '');
    return found == null ? null : int.parse(found[1]!);
  }

  /// Every row of the system there is, to compare with later.
  Future<List<Object?>> everything() async => [
    ...await stores.repositories.withListings(system),
    ...await stores.plugins.list(system),
    ...await stores.failures.list(system: system),
  ];

  /// The active repositories' hosts, in order.
  Future<List<String>> active() async => [
    for (final row in await stores.repositories.list(system))
      if (row.state == raceActive) Uri.parse(row.url).host,
  ];

  Future<CatalogRepositoryView> add(String host, {CallScope? scope}) =>
      catalog.addRepository(at(host), scope: scope ?? CallScope());

  Future<void> remove(String host) => catalog.removeRepository(at(host));

  /// [takeCatalogLock]; [order] is the active repositories' hosts as they are.
  RaceHold takeLock(List<String> order) => takeCatalogLock(
    catalog,
    repositories,
    [for (final host in order) at(host)],
  );

  /// A pass over everything that is held once it has checked all of its
  /// repositories, [count] of them, and has read which plugins are installed;
  /// what follows from both is still to be planned, and written.
  Future<({RaceHold plan, Future<CatalogSystemReport> report})> holdPlan(
    int count,
  ) async {
    final plan = RaceHold();
    addTearDown(plan.release);
    final report = catalog.update(
      CatalogPass(
        scope: CallScope(),
        priority: CallPriority.background,
        beforeStep: () async => true,
        onStep: (step) {
          if (step == CatalogChecked(count, count)) {
            repositories.nextList = plan;
          }
        },
      ),
    );
    await plan.reached;
    return (plan: plan, report: report);
  }

  /// Holds the catalog's lock until the hold is released.
  Future<RaceHold> holdLock() async {
    final hold = takeLock(await active());
    await hold.reached;
    return hold;
  }
}

/// A [RaceRig] of a system whose extensions are files.
abstract base class InstallRaceRig extends RaceRig {
  InstallRaceRig(super.system, {super.db});

  /// The address of [host]'s extension at [version].
  String fileAt(String host, int version) => 'https://$host/one-v$version.file';

  /// The bytes of [host]'s extension at [version].
  Uint8List fileBody(String host, int version);

  /// What each extension says of itself: its install writes that too.
  String description = '';

  /// [host]'s extension, installed at [version], its [files] in place, or gone.
  Future<void> seedInstalled(
    String host, {
    int version = 1,
    bool files = true,
  }) async {
    await stores.plugins.setInstalled(
      one(host),
      version: '$version',
      repositoryUrl: at(host),
      name: 'One of $host',
      detailsJson: detailsOf(host, version),
    );
    filesRoot.createSync(recursive: true);
    if (files) putFiles(host, version);
  }

  /// The folder of all of the system's extensions.
  Directory get filesRoot;

  /// The folder that holds the files of [host]'s extension, and of no other
  /// host's.
  Directory folderOf(String host);

  /// Runs [act] while [folder] is locked: nobody can read what is in it, nor
  /// see that a file of it exists.
  Future<void> whileLocked(
    Directory folder,
    Future<void> Function() act,
  ) async {
    void allow(String mode) {
      final done = Process.runSync('chmod', [mode, folder.path]);
      expect(done.exitCode, 0, reason: '${done.stderr}');
    }

    allow('000');
    try {
      await act();
    } finally {
      allow('700');
    }
  }

  /// The details an install of [host]'s extension at [version] writes.
  String detailsOf(String host, int version);

  /// Puts the files of [host]'s extension at [version] where an install does.
  void putFiles(String host, int version);

  /// Takes every file of [host]'s extension away, as nobody wished.
  void loseFiles(String host);

  /// Puts something in the way of the install of [host]'s extension at
  /// [version], where its commit puts the files.
  void obstruct(String host, int version);

  /// The version of [host]'s extension its files on disk are; null for none.
  int? onDisk(String host);

  /// Whether [host]'s extension stands installed without its files.
  Future<bool> filesMissing(String host) async =>
      (await plugin(host))!.filesMissing;

  /// The look at the files that every pass begins with, and nothing after it: a
  /// pass over the lists nobody has read that may fetch none.
  Future<void> lookAtFiles([ExtensionCatalog? at]) => (at ?? catalog).update(
    racePass(reach: CatalogReachUnread(), beforeStep: () async => false),
  );

  /// What is left on disk of installs under way.
  List<String> get staged;

  @override
  void serveTheRest(String host) {
    for (var version = 1; version <= 9; version++) {
      final url = Uri.parse(fileAt(host, version));
      if (_held.contains('$url')) continue;
      stores.http.answer(url, FakeAnswer(body: fileBody(host, version)));
    }
  }

  final _held = <String>{};

  /// Holds the first [count] requests for [host]'s extension at [version],
  /// then answered well, or with a 500 when it [fails]; those after them are
  /// answered at once.
  RaceHold holdFile(
    String host,
    int version, {
    bool fails = false,
    int count = 1,
  }) {
    final url = Uri.parse(fileAt(host, version));
    _held.add('$url');
    final hold = RaceHold();
    var asked = 0;
    stores.http.route(url, (_) async {
      if (asked++ < count) {
        await hold._wait();
        if (fails) return FakeAnswer(status: 500);
      }
      return FakeAnswer(body: fileBody(host, version));
    });
    return hold;
  }

  Future<ExtensionPluginRecord?> plugin(String host) =>
      stores.plugins.get(one(host));

  Future<String?> installed(String host) async =>
      (await plugin(host))?.installedVersion;

  /// The failure rows of [host]'s extension, by kind.
  Future<List<String>> failuresOf(String host) async => [
    for (final failure in await stores.failures.list(system: system))
      if (failure.id == one(host)) failure.kind,
  ];

  Future<void> install(String host, {CallScope? scope}) => catalog.install(
    one(host),
    repositoryUrl: at(host),
    scope: scope ?? CallScope(),
  );

  Future<void> uninstall(String host) => catalog.uninstall(one(host));
}

base mixin _CatalogHttp on RaceRig {
  @override
  void route(String url, Future<String?> Function() body) =>
      stores.http.route(Uri.parse(url), (_) async {
        final text = await body();
        return text == null
            ? FakeAnswer(status: 500)
            : FakeAnswer.text(text, headers: jsonHeaders);
      });

  @override
  int sentTo(String url) => stores.http.sentTo(Uri.parse(url)).length;

  @override
  List<String> get asked => _inTurn(stores.http.requests);
}

List<String> _inTurn(List<ExtensionHttpRequest> requests) {
  final hosts = <String>[];
  for (final request in requests) {
    if (hosts.lastOrNull != request.url.host) hosts.add(request.url.host);
  }
  return hosts;
}

final class SkyStreamRace extends InstallRaceRig with _CatalogHttp {
  SkyStreamRace() : super(ExtensionSystem.skystream);

  late final Directory root = Directory('${stores.root.path}/plugin');

  /// Where its batches are written, when it isn't the stores' own.
  ExtensionCatalogStore? writes;

  /// Called whenever the catalog asks for the time, as an add does while it
  /// puts together what it writes.
  void Function()? onTime;

  /// Called whenever the catalog begins a write of a batch.
  void Function()? onWrite;

  /// The package a host offers when it isn't one of its own.
  final packages = <String, String>{};

  /// The host whose repository's id a host's one bears, when it isn't its own:
  /// it is that one's mirror.
  final mirrorOf = <String, String>{};

  @override
  SkyStreamCatalog started() => SkyStreamCatalog(
    fetcher: stores.fetcher,
    shortcodes: CatalogShortcodes(
      http: stores.http,
      scheduler: stores.scheduler,
    ),
    pluginRoot: () => root,
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => stores.failures,
    data: () => ExtensionDataStore(stores.db),
    writes: () {
      onWrite?.call();
      return writes ?? stores.writes;
    },
    githubProxy: () => false,
    log: (line, {warning = false}) => logs.add(line),
    clock: Clock(() {
      onTime?.call();
      return raceTime;
    }),
  );

  String packageOf(String host) =>
      packages[host] ?? 'com.example.${host.split('.').first}';

  String _idOf(String host) => 'repo.${mirrorOf[host] ?? host}';

  @override
  String at(String host) => 'https://$host/repo.json';

  @override
  String listAt(String host) => 'https://$host/plugins.json';

  @override
  ExtensionId one(String host) => ExtensionIds.skyStream(packageOf(host));

  Map<String, Object?> _manifest(String host) => {
    'name': nameOf(host),
    'packageName': _idOf(host),
    'pluginLists': [listAt(host)],
  };

  List<Map<String, Object?>> _entries(String host, int version) => [
    {
      'packageName': packageOf(host),
      'name': 'One of $host',
      'version': version,
      'url': fileAt(host, version),
    },
  ];

  @override
  String listBody(String host, int version) =>
      jsonEncode(_entries(host, version));

  @override
  String listingOf(String host, int version) => jsonEncode({
    'manifest': _manifest(host),
    'lists': [
      {'url': listAt(host), 'etag': null, 'plugins': _entries(host, version)},
    ],
  });

  @override
  void serveTheRest(String host) {
    super.serveTheRest(host);
    stores.http.answer(Uri.parse(at(host)), FakeAnswer.json(_manifest(host)));
  }

  /// Serves a collection at [host] that lists the repositories of [hosts].
  void serveCollection(String host, List<String> hosts) => stores.http.answer(
    Uri.parse(at(host)),
    FakeAnswer.json(collection(host, hosts)),
  );

  Map<String, Object?> collection(String host, List<String> hosts) => {
    'name': nameOf(host),
    'packageName': 'collection.$host',
    'repos': [for (final listed in hosts) at(listed)],
  };

  /// A collection at [host], stored as one that lists the repositories of
  /// [hosts].
  Future<void> seedCollection(String host, List<String> hosts) async {
    await stores.repositories.upsert(
      ExtensionRepository(
        system: system,
        url: at(host),
        kind: ExtensionRepository.collectionKind,
        state: raceActive,
        addedAt: raceTime,
      ),
    );
    await stores.repositories.recordCheck(
      system,
      at(host),
      at: raceTime,
      listingJson: jsonEncode({
        'manifest': collection(host, hosts),
        'lists': <Object?>[],
      }),
      updatedAt: raceTime,
      name: nameOf(host),
    );
  }

  @override
  Uint8List fileBody(String host, int version) => ZipEncoder().encodeBytes(
    Archive()
      ..add(
        ArchiveFile.string(
          'plugin.json',
          jsonEncode({
            'packageName': packageOf(host),
            'name': 'One of $host',
            'version': version,
            if (description.isNotEmpty) 'description': description,
          }),
        ),
      )
      ..add(ArchiveFile.string('plugin.js', '// $host v$version')),
  );

  @override
  Directory get filesRoot => root;

  @override
  Directory folderOf(String host) =>
      Directory('${root.path}/${packageOf(host)}');

  @override
  String detailsOf(String host, int version) => jsonEncode({
    'packageName': packageOf(host),
    'name': 'One of $host',
    'version': version,
    'repositoryId': _idOf(host),
    'repositoryUrl': at(host),
  });

  @override
  void putFiles(String host, int version) {
    final folder = folderOf(host)..createSync(recursive: true);
    File('${folder.path}/plugin.js').writeAsStringSync('// $host v$version');
    File('${folder.path}/meta.json').writeAsStringSync('{}');
  }

  @override
  void loseFiles(String host) => folderOf(host).deleteSync(recursive: true);

  /// A folder that isn't empty where the old one goes, which has a name with
  /// the time in it: the clock stands still.
  @override
  void obstruct(String host, int version) => File(
    '${root.path}/.tmp-install-old-${packageOf(host)}-'
    '${raceTime.millisecondsSinceEpoch}/stuck',
  ).createSync(recursive: true);

  /// Whose extension the files of [host]'s are.
  String? codeOf(String host) {
    final file = File('${folderOf(host).path}/plugin.js');
    return file.existsSync() ? file.readAsStringSync().split(' ')[1] : null;
  }

  @override
  int? onDisk(String host) {
    final file = File('${folderOf(host).path}/plugin.js');
    if (!file.existsSync()) return null;
    return int.parse(file.readAsStringSync().split(' v').last);
  }

  @override
  List<String> get staged => !root.existsSync()
      ? const []
      : [
          for (final name in namesIn(root))
            if (name.startsWith('.')) name,
        ];
}

final class CloudStreamRace extends InstallRaceRig with _CatalogHttp {
  CloudStreamRace() : super(ExtensionSystem.cloudstream) {
    // The rig opens a database of its own beside the stores': drift says so.
    cs = runZoned(
      cloudStreamRig,
      zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
    );
  }

  late final CloudStreamRig cs;

  /// CloudStream's switch.
  bool enabled = true;

  late final Directory root = Directory('${stores.root.path}/cloudstream');

  @override
  CloudStreamCatalog get catalog => super.catalog as CloudStreamCatalog;

  @override
  CloudStreamCatalog started() => CloudStreamCatalog(
    fetcher: stores.fetcher,
    shortcodes: CatalogShortcodes(
      http: stores.http,
      scheduler: stores.scheduler,
    ),
    runtime: () => cs.runtime,
    root: () => root,
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => stores.failures,
    writes: () => stores.writes,
    enabled: () => enabled,
    log: (line, {warning = false}) => logs.add(line),
    clock: Clock.fixed(raceTime),
    waitQuiet: const Duration(milliseconds: 10),
    waitMost: raceLimit,
  );

  @override
  String at(String host) => 'https://$host/repo.json';

  @override
  String listAt(String host) => 'https://$host/plugins.json';

  @override
  ExtensionId one(String host) => ExtensionIds.cloudStream(at(host), 'One');

  Map<String, Object?> _plugin(String host, int version) => {
    'internalName': 'One',
    'name': 'One of $host',
    'url': fileAt(host, version),
    'version': version,
    if (description.isNotEmpty) 'description': description,
  };

  @override
  String listBody(String host, int version) =>
      jsonEncode([_plugin(host, version)]);

  @override
  String listingOf(String host, int version) => jsonEncode({
    'url': at(host),
    'name': nameOf(host),
    'description': null,
    'iconUrl': null,
    'plugins': [
      {..._plugin(host, version), 'pluginList': listAt(host)},
    ],
    'listEtags': {listAt(host): null},
  });

  @override
  void serveTheRest(String host) {
    super.serveTheRest(host);
    stores.http.answer(
      Uri.parse(at(host)),
      FakeAnswer.json({
        'name': nameOf(host),
        'manifestVersion': 1,
        'pluginLists': [listAt(host)],
      }),
    );
  }

  @override
  Uint8List fileBody(String host, int version) =>
      utf8.encode('PK $host v$version');

  String _pathOf(String host, int version) =>
      'plugins/${ExtensionIds.cloudStreamSlug(at(host))}/One@$version.cs3';

  @override
  Directory get filesRoot => Directory('${root.path}/plugins');

  @override
  Directory folderOf(String host) =>
      File('${root.path}/${_pathOf(host, 1)}').parent;

  @override
  String detailsOf(String host, int version) => jsonEncode({
    'info': {
      ..._plugin(host, version),
      'status': 1,
      'authors': <String>[],
      'tvTypes': <String>[],
    },
    'repositoryUrl': at(host),
    'file': _pathOf(host, version),
    'providers': <Object?>[],
    'extractors': 0,
  });

  @override
  void putFiles(String host, int version) =>
      File('${root.path}/${_pathOf(host, version)}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(fileBody(host, version));

  @override
  void loseFiles(String host) {
    for (var version = 9; version > 0; version--) {
      final file = File('${root.path}/${_pathOf(host, version)}');
      if (file.existsSync()) file.deleteSync();
    }
  }

  @override
  void obstruct(String host, int version) =>
      Directory('${root.path}/${_pathOf(host, version)}')
          .createSync(recursive: true);

  @override
  int? onDisk(String host) {
    for (var version = 9; version > 0; version--) {
      if (File('${root.path}/${_pathOf(host, version)}').existsSync()) {
        return version;
      }
    }
    return null;
  }

  @override
  List<String> get staged => !root.existsSync()
      ? const []
      : [
          for (final path in filesIn(root).keys)
            if (path.contains('staged-')) path,
        ];
}

final class NuvioRace extends RaceRig with _CatalogHttp {
  NuvioRace() : super(ExtensionSystem.nuvio);

  /// Nuvio's switch.
  bool enabled = true;

  late final NuvioCodeStore code = NuvioCodeStore(
    Directory('${stores.root.path}/nuvio'),
    http: stores.http,
    scheduler: stores.scheduler,
  );

  late final NuvioSettingsVault vault = NuvioSettingsVault(
    secrets: FakeSecrets(),
    rows: NuvioSettingsStore(stores.db),
  );

  @override
  NuvioCatalog started() => NuvioCatalog(
    fetcher: stores.fetcher,
    code: () => code,
    repositories: () => repositories,
    plugins: () => stores.plugins,
    vault: () => vault,
    writes: () => stores.writes,
    enabled: () => enabled,
    platform: 'android',
    log: (line, {warning = false}) => logs.add(line),
    clock: clock,
  );

  @override
  String at(String host) => 'https://$host/manifest.json';

  @override
  String listAt(String host) => at(host);

  @override
  ExtensionId one(String host) => ExtensionIds.nuvio(at(host), _scraper(host));

  String _scraper(String host) => 'one-${host.split('.').first}';

  @override
  String listBody(String host, int version) => jsonEncode({
    'name': nameOf(host),
    'version': '$version.0.0',
    'scrapers': [
      {
        'id': _scraper(host),
        'name': 'One of $host',
        'version': '$version.0.0',
        'filename': 'one.js',
      },
    ],
  });

  @override
  String listingOf(String host, int version) => listBody(host, version);

  @override
  void serveTheRest(String host) {}
}

final class StremioRace extends RaceRig {
  /// Its adds wait [lookupMost] at most for the hosts of other add-ons.
  StremioRace({this.lookupMost = raceLimit})
    : runtime = runtimeRig(laneLimit: 4),
      super(ExtensionSystem.stremio);

  final Duration lookupMost;
  final RuntimeRig runtime;

  late final StremioAddressPlaces places = addressPlaces(stores.db);

  @override
  StremioAddonCatalog started() => StremioAddonCatalog(
    runtime: () => runtime.runtime,
    repositories: () => repositories,
    writes: () => stores.writes,
    places: places,
    log: (line, {warning = false}) => logs.add(line),
    clock: clock,
    lookupMost: lookupMost,
  );

  @override
  String at(String host) => 'https://$host/manifest.json';

  @override
  String listAt(String host) => at(host);

  @override
  ExtensionId one(String host) => ExtensionIds.stremio(at(host));

  @override
  String listBody(String host, int version) => rigAddonAt(
    host,
    name: nameOf(host),
    version: '$version.0.0',
  ).manifestText;

  @override
  String listingOf(String host, int version) => listBody(host, version);

  @override
  void serveTheRest(String host) {}

  @override
  void route(String url, Future<String?> Function() body) =>
      runtime.http.route(Uri.parse(url), (_) async {
        final text = await body();
        return text == null
            ? FakeStremioAnswer(status: 500)
            : FakeStremioAnswer.text(text, headers: jsonHeaders);
      });

  @override
  int sentTo(String url) => runtime.http.sentTo(Uri.parse(url)).length;

  @override
  List<String> get asked => _inTurn(runtime.http.requests);
}

/// A pass over [reach] under [scope], whose steps go into [steps].
CatalogPass racePass({
  CallScope? scope,
  CatalogReach reach = const CatalogReachAll(),
  List<CatalogStep>? steps,
  Future<bool> Function()? beforeStep,
  bool retryFailed = false,
}) => CatalogPass(
  scope: scope ?? CallScope(),
  priority: CallPriority.background,
  beforeStep: beforeStep ?? () async => true,
  retryFailed: retryFailed,
  reach: reach,
  onStep: steps?.add,
);

/// What [report] tells, to compare with [nothingReported].
List<Object?> reported(CatalogSystemReport report) => [
  report.updated,
  report.addedRepositories,
  report.newPlugins,
  [for (final failure in report.failures) failure.kind],
  report.skipped,
  report.stopped,
];

/// A pass that ran to its end and has nothing to tell.
const nothingReported = <Object?>[
  <String>[],
  <String, List<String>>{},
  <String, List<String>>{},
  <String>[],
  null,
  false,
];

/// What [future] failed with; one that answers fails the test.
Future<Object> raceError(Future<Object?> future) async {
  try {
    await future.timeout(raceLimit);
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

/// Holds the app's one gate for the building of lists, as another build that
/// takes long does, until the hold is released.
Future<RaceHold> holdGate() async {
  final hold = RaceHold();
  addTearDown(hold.release);
  unawaited(catalogBuildGate.run(hold._wait));
  await hold.reached;
  return hold;
}

/// Completes when [count] builds wait at the gate.
Future<void> gateAwaited([int count = 1]) =>
    until(() => catalogBuildGate.waiting == count);

/// Completes when [count] actions wait for a catalog's lock: a test holds it.
Future<void> lockAwaited([int count = 1]) =>
    until(() => CatalogLock.debugWaiting == count);

/// Waits, in real time, until [condition] holds, at most [raceLimit].
Future<void> until(FutureOr<bool> Function() condition) async {
  final end = DateTime.now().add(raceLimit);
  while (!await condition()) {
    if (DateTime.now().isAfter(end)) fail('it never came to hold');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}
