// SkyStream's catalog (plan 2H-6; Rulings 2H-2, 2H-4, 2H-5, 2H-6, 2H-7,
// 2H-10, 2H-11, 2H-13, 2H-14, 2H-17 and 2H-19; Review Focus 1 and 2):
// repositories and collections added by v2's address rules, shortcodes and
// GitHub proxy; `.sky` installs unpacked into a staging folder and swapped in
// at a commit; uninstalls, removals with v2's mirror rule, pins and the update
// pass, every write through a CatalogBatch commit under the catalog's lock.
//
// Ported from v2, hosts made synthetic, every repository, list and archive
// built here:
// - test/core/extensions/repository_service_test.dart: a repository found by
//   its code, plugins carrying their repository's address, the case order of
//   a code's lookups;
// - test/core/extensions/plugin_install_source_test.dart: meta.json's
//   address; "an older install is given the address it came from" changed to
//   "is given it in its row and details; its meta.json takes it at the next
//   install";
// - test/core/extensions/github_proxy_setting_test.dart: the switch, read at
//   each fetch;
// - test/features/extensions/: shortcode_repository_test.dart,
//   extension_collections_test.dart, plugin_update_source_test.dart,
//   older_install_pin_test.dart, remove_repository_test.dart ("keeps them
//   while the same repository is listed at another address" changed to "keeps
//   them, their source moved to the first such repository by position") and
//   plugin_archive_takeover_test.dart.
@Timeout(Duration(seconds: 180))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate' show Isolate;
import 'dart:math' show max;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_path_key.dart';
import 'package:sky_extensions/src/catalog/skystream_catalog.dart'
    show debugSkyStreamListingsHeld;
import 'package:sky_extensions/src/catalog/skystream_listing.dart'
    show
        SkyStreamListing,
        debugSkyStreamListingReadOn,
        isSkyStreamPackageName,
        readSkyStreamListing;

import '../../../sky_data/test/support/open_file.dart';
import '../../../sky_data/test/support/rows_text.dart';
import 'catalog_race_rig.dart'
    show HeldRepositories, lockAwaited, takeCatalogLock;
import 'catalog_rig.dart';
import 'removed_as_before.dart';

const _system = ExtensionSystem.skystream;
const _active = ExtensionRepository.activeState;
const _removed = ExtensionRepository.removedState;
const _repositoryKind = ExtensionRepository.repositoryKind;
const _collectionKind = ExtensionRepository.collectionKind;

/// The time the catalog under test reads: every write it makes is at it.
final _now = DateTime.utc(2026, 11, 18, 12);

/// When the rows a test starts with were written.
final _earlier = DateTime.utc(2026, 11, 1, 8);

const _a = 'https://a.test/repo.json';
const _b = 'https://b.test/repo.json';
const _c = 'https://c.test/repo.json';
const _alpha = 'com.example.alpha';
const _bravo = 'com.example.bravo';
const _charlie = 'com.example.charlie';

ExtensionId _id(String pkg) => ExtensionIds.skyStream(pkg);

/// The display name a test gives [pkg]: its last part, capitalised.
String _nameOf(String pkg) {
  final last = pkg.substring(pkg.lastIndexOf('.') + 1);
  return '${last[0].toUpperCase()}${last.substring(1)}';
}

/// v2's id of a repository with none of its own: sha256 of its address.
String _hash(String address) =>
    sha256.convert(utf8.encode(address)).toString().substring(0, 10);

/// [pkg] at [version] as a plugin list offers it, its archive at [url] or
/// at `https://cdn.test/<repoId>/<pkg>-v<version>.sky`.
Map<String, Object?> _entry(
  String pkg,
  int version, {
  String repoId = 'repo',
  String? url,
  String? name,
}) => {
  'packageName': pkg,
  'name': name ?? _nameOf(pkg),
  'version': version,
  'url': url ?? 'https://cdn.test/$repoId/$pkg-v$version.sky',
};

/// The script a test's archive of [pkg] at [version] runs.
String _jsOf(String pkg, int? version) => '// $pkg v$version';

/// A `.sky` naming [name] (its `packageName`, or its `id` alone when
/// [idOnly]) at [version], running [js], with [extra] in its plugin.json and
/// [files] beside it.
Uint8List _sky(
  String name, {
  int? version = 1,
  String? js,
  bool idOnly = false,
  Map<String, Object?> extra = const {},
  Map<String, List<int>> files = const {},
  List<ArchiveFile> entries = const [],
}) {
  final archive = Archive()
    ..add(
      ArchiveFile.string(
        'plugin.json',
        jsonEncode({
          if (idOnly) 'id': name else 'packageName': name,
          'name': _nameOf(name),
          'version': ?version,
          ...extra,
        }),
      ),
    )
    ..add(ArchiveFile.string('plugin.js', js ?? _jsOf(name, version)));
  for (final MapEntry(key: path, value: bytes) in files.entries) {
    archive.add(ArchiveFile.bytes(path, bytes));
  }
  entries.forEach(archive.add);
  return ZipEncoder().encodeBytes(archive);
}

/// A JSON answer of [body], with [etag] when given.
FakeAnswer _json(Object? body, {String? etag}) => FakeAnswer.json(
  body,
  headers: {
    ...jsonHeaders,
    'etag': ?etag == null ? null : [etag],
  },
);

/// A zip answer of [bytes].
FakeAnswer _zip(Uint8List bytes) => FakeAnswer(
  body: bytes,
  headers: const {
    'content-type': ['application/zip'],
  },
);

/// The listing the catalog stores for a repository: its manifest, and each
/// of [lists] with its plugins and etag.
String _listing(
  Map<String, Object?> manifest, {
  Map<String, List<Map<String, Object?>>> lists = const {},
  Map<String, String> etags = const {},
}) => jsonEncode({
  'manifest': manifest,
  'lists': [
    for (final MapEntry(key: url, value: plugins) in lists.entries)
      {'url': url, 'etag': etags[url], 'plugins': plugins},
  ],
});

/// A repository's manifest named [name], declaring [packageName] and [id],
/// whose plugin lists are [lists].
Map<String, Object?> _manifest(
  List<String> lists, {
  String name = 'Repo',
  String? packageName,
  String? id,
  bool declaresNothing = false,
}) => {
  'name': name,
  if (declaresNothing) 'packageName': null,
  'packageName': ?packageName,
  'id': ?id,
  'pluginLists': lists,
};

/// A pass at [priority] under [scope], whose [beforeStep] lets every step
/// run unless given.
CatalogPass _pass({
  CallScope? scope,
  CallPriority priority = CallPriority.background,
  Future<bool> Function()? beforeStep,
  bool retryFailed = false,
}) => CatalogPass(
  scope: scope ?? CallScope(),
  priority: priority,
  beforeStep: beforeStep ?? () async => true,
  retryFailed: retryFailed,
);

/// Whether [report] has no news: nothing updated, added or new.
bool _quiet(CatalogSystemReport report) =>
    CatalogUpdateReport([report]).isEmpty;

/// JSON nested [depth] deep: `[[…]]`.
String _deep(int depth) => '${'[' * depth}${']' * depth}';

/// A `.sky` of [pkg] at [version] whose plugin.json nests 100,000 deep.
Uint8List _deepPlugin(String pkg, int version) => ZipEncoder().encodeBytes(
  Archive()
    ..add(
      ArchiveFile.string(
        'plugin.json',
        '{"packageName":"$pkg","name":"${_nameOf(pkg)}","version":$version,'
            '"x":${_deep(100000)}}',
      ),
    )
    ..add(ArchiveFile.string('plugin.js', _jsOf(pkg, version))),
);

/// A `.sky` of [pkg], named [name], at version 1: for a package name the
/// test's own naming cannot spell.
Uint8List _skyNamed(String pkg, String name) => ZipEncoder().encodeBytes(
  Archive()
    ..add(
      ArchiveFile.string(
        'plugin.json',
        jsonEncode({'packageName': pkg, 'name': name, 'version': 1}),
      ),
    )
    ..add(ArchiveFile.string('plugin.js', '// $pkg v1')),
);

/// What [future] failed with. One that answers fails the test.
Future<Object> _caught(Future<Object?> future) async {
  try {
    await future;
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

/// A JSON answer of exactly [length] bytes: an empty list, padded with
/// spaces, so it is fetched at its full size and read as nothing.
FakeAnswer _padded(int length) =>
    FakeAnswer.text('[${' ' * (length - 2)}]', headers: jsonHeaders);

/// Why [failure] says it failed.
CatalogFaultCode? _codeOf(ExtensionFailureRecord failure) =>
    catalogFaultOf(failure.message).code;

/// The stores of 2H-2's rig, the plugin root under its folder, and the
/// catalog under test over them, its clock stopped at [_now].
final class _Rig {
  /// With [rootSpelledLoosely], the plugin root is given with a doubled
  /// separator inside it and one at its end. `Directory.list` then spells a
  /// folder in it one way and the catalog's `'$root/…'` another, and neither
  /// is the folder's path key: three spellings of one folder on every
  /// platform, as Windows lists with `\` where the catalog builds with `/`.
  _Rig({bool rootSpelledLoosely = false, AppDatabase? db})
    : stores = catalogRig(db: db),
      _rootTail = rootSpelledLoosely ? '//plugin/' : '/plugin';

  final CatalogRig stores;

  final String _rootTail;

  /// Whether the GitHub proxy is switched on, read at each fetch.
  bool proxy = false;

  /// Whether reading the proxy switch throws, as a preference that cannot
  /// be read would.
  bool proxyFails = false;

  /// Whether reading the repository store throws, as a store that cannot be
  /// opened would.
  bool repositoriesFail = false;

  /// The catalog's log lines.
  final logs = <String>[];

  late final ExtensionDataStore data = ExtensionDataStore(stores.db);

  /// The repository store [catalog] reads, for [takeCatalogLock].
  late final HeldRepositories held = HeldRepositories(stores.db);

  late final Directory root = Directory(
    '${stores.root.path}/extensions$_rootTail',
  );

  late final CatalogShortcodes shortcodes = CatalogShortcodes(
    http: stores.http,
    scheduler: stores.scheduler,
  );

  late final SkyStreamCatalog catalog = relaunch();

  /// A catalog over these stores: [catalog], or, called again, a relaunch,
  /// its first pass still to reconcile. [repositories],
  /// [plugins] and [writes] stand in for the repository store's, the plugin
  /// store's and the catalog store's getters when given, and [clock] for the
  /// rig's.
  SkyStreamCatalog relaunch({
    ExtensionRepositoryStore Function()? repositories,
    ExtensionPluginStore Function()? plugins,
    ExtensionCatalogStore Function()? writes,
    Clock? clock,
  }) => SkyStreamCatalog(
    fetcher: stores.fetcher,
    shortcodes: shortcodes,
    pluginRoot: () => root,
    repositories: () => repositoriesFail
        ? throw StateError('the store is closed')
        : repositories?.call() ?? held,
    plugins: plugins ?? () => stores.plugins,
    failures: () => stores.failures,
    data: () => data,
    writes: writes ?? () => stores.writes,
    githubProxy: () =>
        proxyFails ? throw StateError('the preference is unreadable') : proxy,
    log: (line, {warning = false}) => logs.add(line),
    clock: clock ?? Clock.fixed(_now),
  );

  FakeCatalogHttp get http => stores.http;

  /// Serves the repository at [url]: a manifest named [name], declaring
  /// [packageName] (`repo.<host>` unless given) and [id], whose lists are
  /// [lists], each served at its address. With no lists it has one, empty.
  /// Each entry's archive is served, a good one, unless [archives] is false.
  void repo(
    String url, {
    String? name,
    String? packageName,
    String? id,
    bool declaresNothing = false,
    Map<String, List<Map<String, Object?>>> lists = const {},
    bool archives = true,
    String? etag,
  }) {
    final host = Uri.parse(url).host;
    final served = lists.isEmpty
        ? {'https://$host/plugins.json': <Map<String, Object?>>[]}
        : lists;
    http.answer(
      Uri.parse(url),
      _json(
        _manifest(
          served.keys.toList(),
          name: name ?? 'Repo $host',
          packageName: declaresNothing
              ? null
              : packageName ?? (id == null ? 'repo.$host' : null),
          id: id,
          declaresNothing: declaresNothing,
        ),
        etag: etag,
      ),
    );
    for (final MapEntry(key: listUrl, value: entries) in served.entries) {
      http.answer(Uri.parse(listUrl), _json(entries));
      if (!archives) continue;
      for (final entry in entries) {
        archive(
          entry['url']! as String,
          _sky(
            entry['packageName']! as String,
            version: entry['version'] as int?,
          ),
        );
      }
    }
  }

  /// Serves a collection at [url], named [name], listing [repos].
  void collection(
    String url, {
    required String name,
    required List<String> repos,
  }) => http.answer(
    Uri.parse(url),
    _json({'name': name, 'packageName': 'collection.$name', 'repos': repos}),
  );

  /// Serves [bytes] at [url], a zip.
  void archive(String url, Uint8List bytes) =>
      http.answer(Uri.parse(url), _zip(bytes));

  /// Serves a 302 to [to] at [shortLink].
  void shortLink(String shortLink, String to) => http.answer(
    Uri.parse(shortLink),
    FakeAnswer(
      status: 302,
      headers: {
        'location': [to],
      },
    ),
  );

  /// The repository row at [url] as 2C's import or an earlier pass left it:
  /// written at [_earlier], with [listing] stored and checked then when
  /// given.
  Future<void> seedRepo(
    String url, {
    String kind = _repositoryKind,
    String state = _active,
    int position = 0,
    String? listing,
    String? etag,
  }) async {
    final isBefore = state == _removed && listing != null;
    await stores.repositories.upsert(
      ExtensionRepository(
        system: _system,
        url: url,
        kind: kind,
        state: isBefore ? _active : state,
        addedAt: _earlier,
        position: position,
        etag: etag,
      ),
    );
    if (listing == null) return;
    await stores.repositories.recordCheck(
      _system,
      url,
      at: _earlier,
      listingJson: listing,
      updatedAt: _earlier,
    );
    if (isBefore) await removedAsBefore(stores.db, _system, url);
  }

  /// [pkg] installed at [version], its details recording [repositoryId]
  /// (none when null) and [from] (an older install records none), and its
  /// row [rowFrom], [from] unless given; its folder on disk, unless
  /// [folder] is false, holding its `meta.json`, or, with [pluginJsonOnly],
  /// its `plugin.json` alone.
  Future<void> install(
    String pkg, {
    int version = 1,
    String? from,
    String? rowFrom,
    String? repositoryId = 'repo.a.test',
    bool folder = true,
    bool pluginJsonOnly = false,
    Map<String, Object?> extra = const {},
  }) async {
    final details = jsonEncode({
      'packageName': pkg,
      'name': _nameOf(pkg),
      'version': version,
      'repositoryId': ?repositoryId,
      'repositoryUrl': ?from,
      ...extra,
    });
    await stores.plugins.setInstalled(
      _id(pkg),
      version: '$version',
      repositoryUrl: rowFrom ?? from,
      name: _nameOf(pkg),
      detailsJson: details,
    );
    if (!folder) return;
    final dir = Directory('${root.path}/$pkg')..createSync(recursive: true);
    File('${dir.path}/plugin.js').writeAsStringSync(_jsOf(pkg, version));
    File('${dir.path}/${pluginJsonOnly ? 'plugin.json' : 'meta.json'}')
        .writeAsStringSync(details);
  }

  Future<ExtensionPluginRecord?> plugin(String pkg) =>
      stores.plugins.get(_id(pkg));

  Future<Map<String, Object?>> details(String pkg) async =>
      jsonDecode((await stores.plugins.details(_id(pkg)))!)
          as Map<String, Object?>;

  /// The row at [url], also of one that was removed there.
  Future<ExtensionRepository?> row(String url) =>
      stores.repositories.at(_system, url);

  Future<String?> listing(String url) =>
      stores.repositories.listing(_system, url);

  Future<List<ExtensionFailureRecord>> failuresOf(String pkg) async => [
    for (final failure in await stores.failures.list(system: _system))
      if (failure.id == _id(pkg)) failure,
  ];

  Future<List<String>> activeUrls() async => [
    for (final row in await stores.repositories.list(_system))
      if (row.state == _active) row.url,
  ];

  /// The addresses the port was asked, in order.
  List<String> get asked => [for (final q in http.requests) '${q.url}'];

  /// The archives the port was asked for.
  List<String> get downloads => [
    for (final url in asked)
      if (url.endsWith('.sky')) url,
  ];

  Directory folder(String pkg) => Directory('${root.path}/$pkg');

  /// The plugin's script on disk, or null.
  String? js(String pkg) {
    final file = File('${folder(pkg).path}/plugin.js');
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  /// What is in the plugin root, sorted; empty when it is not there.
  List<String> get rootNames => root.existsSync() ? namesIn(root) : const [];

  /// The view of [pkg] in the repository [url].
  Future<CatalogPackageView?> package(String url, String pkg) async {
    final views = await catalog.repositories();
    final view = views.where((v) => v.url == url).firstOrNull;
    return view?.packages.where((p) => p.id == _id(pkg)).firstOrNull;
  }
}

void main() {
  group('adding a repository', () {
    test('a typed address is stored as typed, fetched over https, its '
        'listing read once, silently', () async {
      final r = _Rig();
      r.repo(
        'https://host.test/k3y/repo.json',
        lists: {
          'https://host.test/plugins.json': [_entry(_alpha, 1)],
        },
      );

      final view = await r.catalog.addRepository(
        '  host.test/k3y/repo.json ',
        scope: CallScope(),
      );

      expect(view.url, 'host.test/k3y/repo.json');
      expect(view.kind, _repositoryKind);
      expect(view.name, 'Repo host.test');
      expect(r.asked, [
        'https://host.test/k3y/repo.json',
        'https://host.test/plugins.json',
      ]);
      final row = (await r.row('host.test/k3y/repo.json'))!;
      expect(row.state, _active);
      expect(row.lastCheckedAt, _now);
      expect(row.lastUpdatedAt, _now);
      expect(view.packages.single.id, _id(_alpha));
      expect(view.packages.single.isNew, isFalse, reason: 'a first look');
      expect((await r.plugin(_alpha))!.seenAt, _now);
      final call = r.stores.scheduler.calls.first;
      expect(call.priority, CallPriority.onScreen);
    });

    test(
      'an active address is already added, and nothing is fetched',
      () async {
        final r = _Rig();
        await r.seedRepo(
          _a,
          listing: _listing(_manifest([], packageName: 'x')),
        );
        final error = await _caught(
          r.catalog.addRepository(_a, scope: CallScope()),
        );
        expect(error, isA<CatalogAlreadyAdded>());
        expect((error as CatalogAlreadyAdded).subject, 'skystream:a.test');
        expect(r.asked, isEmpty);
      },
    );

    test(
      'a removed one is added again in place, its listing fetched again',
      () async {
        final r = _Rig();
        await r.seedRepo(_b);
        await r.seedRepo(
          _a,
          state: _removed,
          position: 3,
          listing: _listing(
            _manifest(['https://a.test/old.json'], packageName: 'repo.a.test'),
          ),
        );
        r.repo(
          _a,
          lists: {
            'https://a.test/plugins.json': [_entry(_alpha, 2)],
          },
        );

        await r.catalog.addRepository(_a, scope: CallScope());

        final row = (await r.row(_a))!;
        expect(row.state, _active);
        expect(row.position, 3);
        expect(row.lastUpdatedAt, _now);
        final listing = jsonDecode((await r.listing(_a))!) as Map;
        expect(
          (listing['lists'] as List).single['url'],
          'https://a.test/plugins.json',
        );
      },
    );

    test('a new one is appended after the others', () async {
      final r = _Rig();
      await r.seedRepo(_a, position: 4);
      r.repo(_b);
      await r.catalog.addRepository(_b, scope: CallScope());
      expect((await r.row(_b))!.position, 5);
    });

    test('an address that answers no repository writes nothing', () async {
      final r = _Rig();
      r.http.answer(Uri.parse(_a), _json({'name': 'Not one'}));
      expect(
        await _caught(r.catalog.addRepository(_a, scope: CallScope())),
        isA<CatalogNotARepository>(),
      );
      expect(await r.row(_a), isNull);
    });

    test('a failed fetch writes nothing', () async {
      final r = _Rig();
      expect(
        await _caught(r.catalog.addRepository(_a, scope: CallScope())),
        isA<CatalogUnreachable>(),
      );
      expect(await r.row(_a), isNull);
    });

    test('an empty value is refused, and nothing is sent', () async {
      final r = _Rig();
      expect(
        await _caught(r.catalog.addRepository('   ', scope: CallScope())),
        isA<CatalogNotARepository>(),
      );
      expect(r.asked, isEmpty);
    });

    test('a cancel is no catalog error, and writes nothing', () async {
      final r = _Rig();
      final held = r.http.hold(Uri.parse(_a));
      final scope = CallScope();
      final adding = _caught(r.catalog.addRepository(_a, scope: scope));
      await held.reached;
      scope.cancel();
      expect(await adding, isA<ExtensionCancelled>());
      expect(await r.row(_a), isNull);
    });
  });

  // v2's repository_service_test.dart ("a shortcode", "a repository found by
  // its code") and shortcode_repository_test.dart: a code is kept as the
  // short link it answered at, and later passes look that one link up.
  group('a shortcode', () {
    const abc = 'https://cutt.ly/sky-abc';
    const faraway = 'https://cutt.ly/sky-faraway';
    const farawayAt = 'https://faraway.test/collection.json';

    test("typed with capitals finds SkyStream's code in lower case before "
        "anyone's bare one", () async {
      final r = _Rig();
      r.shortLink(faraway, 'https://u.test/repo.json');
      r.repo('https://u.test/repo.json');

      final view = await r.catalog.addRepository('Faraway', scope: CallScope());

      expect(view.url, faraway);
      expect(r.asked.take(2), [
        'https://cutt.ly/sky-Faraway',
        'https://cutt.ly/sky-faraway',
      ]);
    });

    test("is looked up in SkyStream's codes, then bare, each as typed and "
        'then in lower case', () async {
      final r = _Rig();
      final error = await _caught(
        r.catalog.addRepository('NoSuch', scope: CallScope()),
      );
      expect(error, isA<CatalogNotARepository>());
      expect(r.asked, [
        'https://cutt.ly/sky-NoSuch',
        'https://cutt.ly/sky-nosuch',
        'https://cutt.ly/NoSuch',
        'https://cutt.ly/nosuch',
      ]);
    });

    test('typed in lower case is looked up as typed, and only that', () async {
      final r = _Rig();
      await _caught(r.catalog.addRepository('nosuchcode', scope: CallScope()));
      expect(r.asked, [
        'https://cutt.ly/sky-nosuchcode',
        'https://cutt.ly/nosuchcode',
      ]);
    });

    test('one added by its code is kept as the short link it was found at, '
        'and its plugins with it', () async {
      final r = _Rig();
      r.shortLink(abc, 'http://abc.test/repo.json');
      r.repo(
        'https://abc.test/repo.json',
        lists: {
          'https://abc.test/plugins.json': [_entry(_alpha, 2)],
        },
      );

      final view = await r.catalog.addRepository('Abc', scope: CallScope());

      expect(view.url, abc);
      expect((await r.row(abc))!.state, _active);
      expect(view.packages.single.id, _id(_alpha));
      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: abc,
        scope: CallScope(),
      );
      expect((await r.plugin(_alpha))!.repositoryUrl, abc);
      expect((await r.details(_alpha))['repositoryUrl'], abc);
    });

    test(
      'a collection added by its code is followed as its short link',
      () async {
        final r = _Rig();
        r.shortLink(faraway, farawayAt);
        r.collection(farawayAt, name: 'Faraway', repos: [_a]);
        r.repo(_a);

        await r.catalog.addRepository('Faraway', scope: CallScope());

        expect((await r.row(faraway))!.kind, _collectionKind);
        expect((await r.row(_a))!.kind, _repositoryKind);
        expect(await r.activeUrls(), [faraway, _a]);
      },
    );

    test('kept as a short link, it loads on later launches by that code '
        'alone, and the plugins pinned to it update', () async {
      final r = _Rig();
      await r.seedRepo(abc);
      await r.install(_alpha, from: abc, repositoryId: 'repo.abc.test');
      r.shortLink(abc, 'https://abc.test/repo.json');
      r.repo(
        'https://abc.test/repo.json',
        lists: {
          'https://abc.test/plugins.json': [_entry(_alpha, 2)],
        },
      );

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Alpha']);
      final alpha = (await r.plugin(_alpha))!;
      expect(alpha.installedVersion, '2');
      expect(alpha.repositoryUrl, abc);
      expect(r.asked.where((url) => url.contains('cutt.ly')), [abc]);
    });

    test(
      'a collection kept as a short link is read again on later passes',
      () async {
        final r = _Rig();
        r.shortLink(faraway, farawayAt);
        r.collection(farawayAt, name: 'Faraway', repos: [_a]);
        r.repo(_a);
        await r.catalog.addRepository('Faraway', scope: CallScope());
        r.http.sent.clear();
        r.collection(farawayAt, name: 'Faraway', repos: [_a, _b]);
        r.repo(_b, name: 'Repo b.test');

        final report = await r.catalog.update(_pass());

        expect(report.addedRepositories, {
          'Faraway': ['Repo b.test'],
        });
        expect(r.asked.where((url) => url.contains('cutt.ly')), [faraway]);
      },
    );

    test('a code a collection lists is kept as listed, so a removal of it '
        'holds', () async {
      final r = _Rig();
      r.shortLink(faraway, farawayAt);
      r.collection(farawayAt, name: 'Faraway', repos: ['abc']);
      r.shortLink(abc, 'https://abc.test/repo.json');
      r.repo('https://abc.test/repo.json');
      await r.catalog.addRepository('Faraway', scope: CallScope());
      expect(await r.activeUrls(), [faraway, 'abc']);

      await r.catalog.removeRepository('abc');
      await r.catalog.update(_pass());

      expect((await r.row('abc'))!.state, _removed);
      expect(await r.activeUrls(), isEmpty, reason: 'the collection is left');
      // Each removed in the removal's write, its listing dropped with it
      // (Ruling 2H-82).
      expect(await r.listing('abc'), isNull);
      expect(await r.listing(faraway), isNull);
    });

    test('one saved by its code before keeps working as it did', () async {
      final r = _Rig();
      await r.seedRepo('abc');
      r.shortLink(abc, 'https://abc.test/repo.json');
      r.repo('https://abc.test/repo.json');

      final report = await r.catalog.update(_pass());

      expect(report.failures, isEmpty);
      expect((await r.row('abc'))!.name, 'Repo abc.test');
      expect(r.asked.where((url) => url.contains('cutt.ly')), [abc]);
    });
  });

  // Final review A: two rows of one repository are two sources of each of its
  // extensions.
  group('one repository under two addresses', () {
    const code = 'https://cutt.ly/sky-abc';
    const address = 'https://abc.test/repo.json';

    _Rig rig({String? id}) {
      final r = _Rig()..shortLink(code, address);
      return r..repo(
        address,
        id: id,
        declaresNothing: id == null,
        lists: {
          'https://abc.test/plugins.json': [_entry(_alpha, 1)],
        },
      );
    }

    for (final (first, second, there) in [
      ('Abc', address, code),
      (address, 'Abc', address),
    ]) {
      for (final id in ['test.abc', null]) {
        test(
          'added by its ${first == address ? 'address' : 'code'}, is there '
          'already by the other${id == null ? ', also without an id' : ''}',
          () async {
            final r = rig(id: id);
            await r.catalog.addRepository(first, scope: CallScope());

            final error = await _caught(
              r.catalog.addRepository(second, scope: CallScope()),
            );

            expect((error as CatalogAlreadyAdded).url, there);
            expect(await r.activeUrls(), [there]);
          },
        );
      }
    }

    test('one whose last check failed is there by its other address '
        'still', () async {
      final r = rig();
      await r.catalog.addRepository('Abc', scope: CallScope());
      await r.stores.repositories.recordCheck(
        ExtensionSystem.skystream,
        code,
        at: _now,
        error: 'no network',
      );
      expect(
        await _caught(r.catalog.addRepository(address, scope: CallScope())),
        isA<CatalogAlreadyAdded>(),
      );
      expect(await r.activeUrls(), [code]);
    });

    test('one that was removed holds back no other address of it', () async {
      final r = rig();
      await r.catalog.addRepository('Abc', scope: CallScope());
      await r.catalog.removeRepository(code);
      await r.catalog.addRepository(address, scope: CallScope());
      expect(await r.activeUrls(), [address]);
    });

    // One has looked for the other already, and waits for the slow code of a
    // third that has the same name, while the other lands.
    group('that come at the same moment is there once', () {
      const all = 'https://all.test/collection.json';
      const slow = 'https://cutt.ly/sky-slow';
      const slowly = 'https://slow.test/repo.json';

      Future<_Rig> withSlow() async {
        final r = rig()
          ..shortLink(slow, slowly)
          ..repo(slowly, name: 'Repo abc.test')
          ..repo(_a)
          ..collection(all, name: 'All', repos: [_a]);
        await r.catalog.addRepository(all, scope: CallScope());
        await r.catalog.addRepository('Slow', scope: CallScope());
        r.collection(all, name: 'All', repos: [_a, address]);
        return r;
      }

      Future<List<String>> both(_Rig r) async => [
        for (final url in await r.activeUrls())
          if (url == code || url == address) url,
      ];

      // Answers the slow code, once somebody waits for it; the next to ask has
      // its answer at once.
      Future<void Function()> waitsIn(_Rig r, FakeHold held) async {
        await held.reached;
        r.shortLink(slow, slowly);
        return () => held.release.complete(
          FakeAnswer(
            status: 302,
            headers: {
              'location': [slowly],
            },
          ),
        );
      }

      for (final other in ['another add', 'the check of a collection']) {
        test('by an add that $other overtakes', () async {
          final r = await withSlow();
          final held = r.http.hold(Uri.parse(slow));
          final overtaken = _caught(
            r.catalog.addRepository('Abc', scope: CallScope()),
          );
          final goOn = await waitsIn(r, held);
          if (other == 'another add') {
            await r.catalog.addRepository(address, scope: CallScope());
          } else {
            await r.catalog.update(_pass());
          }
          expect(await both(r), [address]);
          goOn();

          expect((await overtaken as CatalogAlreadyAdded).url, address);
          expect(await both(r), [address]);
        });
      }

      test('by the check of a collection that an add overtakes', () async {
        final r = await withSlow();
        final list = r.http.hold(Uri.parse('https://abc.test/plugins.json'));
        final check = r.catalog.update(_pass());
        await list.reached;
        final held = r.http.hold(Uri.parse(slow));
        final listed = _json([_entry(_alpha, 1)]);
        r.http.answer(Uri.parse('https://abc.test/plugins.json'), listed);
        list.release.complete(listed);
        final goOn = await waitsIn(r, held);
        await r.catalog.addRepository('Abc', scope: CallScope());
        goOn();
        await check;

        expect(await both(r), [code]);
        await r.catalog.update(_pass());
        expect(await both(r), [code]);
      });
    });

    // Plan 6C, 6C-R20: what stays of a removed one stands for both.
    group('once it is removed', () {
      const all = 'https://all.test/collection.json';

      Future<_Rig> removed(String added) async {
        final r = rig()..repo(_a);
        await r.catalog.addRepository(_a, scope: CallScope());
        final view = await r.catalog.addRepository(added, scope: CallScope());
        await r.catalog.removeRepository(view.url);
        return r;
      }

      for (final (how, added) in [('code', 'Abc'), ('address', address)]) {
        test('that was added by its $how, no collection brings it back by '
            'either', () async {
          final r = await removed(added);
          r.collection(all, name: 'All', repos: [_a]);
          await r.catalog.addRepository(all, scope: CallScope());
          r.collection(all, name: 'All', repos: [_a, address, code, 'abc']);
          for (var i = 0; i < 2; i++) {
            final report = await r.catalog.update(_pass());
            expect(report.addedRepositories, isEmpty);
            expect(await r.activeUrls(), [_a, all]);
          }
          // Only a code that isn't known is looked up, and once.
          final before = r.asked.length;
          await r.catalog.update(_pass());
          expect(
            r.asked.skip(before).where((url) => url == address || url == code),
            isEmpty,
          );
        });

        for (final (again, by, at) in [
          ('code', 'Abc', code),
          ('code in other letters', 'aBC', code),
          ('address', address, address),
          ('address in another spelling', '$address/', '$address/'),
        ]) {
          test('that was added by its $how, it is back by its $again, and '
              'nothing holds it back any more', () async {
            final r = await removed(added);
            r.http.answer(
              Uri.parse('$address/'),
              _json(
                _manifest(
                  ['https://abc.test/plugins.json'],
                  name: 'Repo abc.test',
                  packageName: 'repo.abc.test',
                ),
              ),
            );
            final view = await r.catalog.addRepository(by, scope: CallScope());

            expect(view.url, at);
            expect(view.packages.single.id, _id(_alpha));
            final rows = await r.stores.repositories.list(_system);
            expect([for (final row in rows) row.url], [_a, at]);
            expect(rows.last.state, _active);
            expect(rows.last.position, 1, reason: 'in its place');
          });
        }
      }

      test('its address stands in the list of a followed collection and '
          'nowhere else, and goes with that', () async {
        const word = 'k3y0fmine';
        const mine = 'https://mine.test/$word/repo.json';
        const its = 'https://mine.test/plugins.json';
        final db = openFile('collection.db');
        final r = _Rig(db: db)
          ..repo(_a)
          ..collection(all, name: 'All', repos: [mine, _a]);
        r.http
          ..answer(
            Uri.parse(mine),
            _json(_manifest([its], packageName: 'repo.mine.test')),
          )
          ..answer(Uri.parse(its), _json([_entry(_bravo, 1)]));
        await r.catalog.addRepository(all, scope: CallScope());
        expect(await r.activeUrls(), unorderedEquals([all, mine, _a]));

        await r.catalog.removeRepository(mine);
        for (var i = 0; i < 2; i++) {
          expect(await columnsHolding(db, word), {
            'extension_repositories.listing_json',
          });
          expect(
            [
              for (final row
                  in await db
                      .customSelect(
                        'SELECT url FROM extension_repositories '
                        "WHERE instr(listing_json, '$word') > 0",
                      )
                      .get())
                row.data['url'],
            ],
            [all],
          );
          // Its next check writes the list as it is offered.
          r.collection(all, name: 'All $i', repos: [mine, _a]);
          await r.catalog.update(_pass());
        }

        // With the last one that it brought, the collection isn't followed.
        await r.catalog.removeRepository(_a);
        expect(await r.activeUrls(), isEmpty);
        expect(await columnsHolding(db, word), isEmpty);
        expect(await isOnDisk(db, word), isFalse);
      });

      test('it leaves neither address in its row', () async {
        final r = await removed('Abc');
        final row = (await r.stores.repositories.list(_system)).last;
        expect(isRemovedAddress(row.url), isTrue);
        expect(removedKeysOf(row.url), [
          removedKeyOf(code),
          removedKeyOf(address),
        ]);
      });
    });

    test('where a code leads is noted with the list, and an etag is only sent '
        'for a file from there', () async {
      final r = _Rig()..shortLink(code, address);
      const list = 'https://abc.test/plugins.json';
      // As an older build left it.
      final before = _listing(
        _manifest([list], packageName: 'repo.abc.test'),
        lists: {list: []},
      );
      await r.seedRepo(code, listing: before, etag: '"m"');
      r.repo(address, name: 'Repo', etag: '"m"');
      Object? sent() => r.http.requests
          .lastWhere((request) => '${request.url}'.endsWith('repo.json'))
          .headers['If-None-Match'];

      await r.catalog.update(_pass());
      expect(sent(), isNull);
      SkyStreamListing? stored(String? text) =>
          readSkyStreamListing(text, url: code, kind: _repositoryKind);
      expect(stored(before)!.leadsTo, isNull);
      expect(stored(await r.listing(code))!.leadsTo, removedKeyOf(address));

      await r.catalog.update(_pass());
      expect(sent(), '"m"');
      expect(stored(await r.listing(code))!.leadsTo, removedKeyOf(address));

      const elsewhere = 'https://moved.test/repo.json';
      r
        ..shortLink(code, elsewhere)
        ..repo(elsewhere, name: 'Repo');
      await r.catalog.update(_pass());
      expect(sent(), isNull);
      expect(stored(await r.listing(code))!.leadsTo, removedKeyOf(elsewhere));
    });

    test("a file of GitHub's is one, however it writes the branch", () async {
      const raw = 'https://raw.githubusercontent.com/u/r/main/repo.json';
      const button =
          'https://raw.githubusercontent.com/u/r/refs/heads/main/repo.json';
      final r = _Rig();
      for (final url in [raw, button]) {
        r.repo(
          url,
          name: 'Repo of u',
          lists: {'https://abc.test/plugins.json': []},
        );
      }
      await r.catalog.addRepository(raw, scope: CallScope());
      expect(
        await _caught(r.catalog.addRepository(button, scope: CallScope())),
        isA<CatalogAlreadyAdded>(),
      );
      expect(await r.activeUrls(), [raw]);
    });

    for (final (name, later) in [
      ('as it was followed', false),
      ('in a later check', true),
    ]) {
      test('one that a collection lists by its other address, seen $name, '
          'stays away once it is removed, until the collection is added '
          'anew', () async {
        const all = 'https://all.test/collection.json';
        final r = rig()..repo(_a);
        await r.catalog.addRepository('Abc', scope: CallScope());
        r.collection(all, name: 'All', repos: [if (!later) address, _a]);
        await r.catalog.addRepository(all, scope: CallScope());
        if (later) {
          r.collection(all, name: 'All', repos: [address, _a]);
          await r.catalog.update(_pass());
        }
        expect(await r.activeUrls(), [code, all, _a]);

        // It isn't read again at its other address either.
        final before = r.asked.length;
        await r.catalog.update(_pass());
        expect(
          r.asked.skip(before).where((url) => url == address),
          hasLength(1),
        );

        await r.catalog.removeRepository(code);
        for (var i = 0; i < 2; i++) {
          final report = await r.catalog.update(_pass());
          expect(report.addedRepositories, isEmpty);
          expect(await r.activeUrls(), [all, _a]);
        }

        await r.catalog.addRepository(all, scope: CallScope());
        expect(await r.activeUrls(), unorderedEquals([all, _a, address]));
      });
    }

    test('a collection that is listed twice can be added by its other address, '
        'and is one there', () async {
      const all = 'https://all.test/collection.json';
      const inner = 'https://inner.test/collection.json';
      final r = _Rig()
        ..repo(_a)
        ..shortLink('https://cutt.ly/inner', inner)
        ..collection(inner, name: 'Inner', repos: [_a])
        ..collection(all, name: 'All', repos: ['https://cutt.ly/inner', inner]);
      await r.catalog.addRepository(all, scope: CallScope());
      expect(await r.activeUrls(), isNot(contains(inner)));

      await r.catalog.addRepository(inner, scope: CallScope());
      expect(await r.activeUrls(), contains(inner));
      final report = await r.catalog.update(_pass());
      expect(report.failures, isEmpty);
    });

    test('a collection brings no second one: not of what is there, not of what '
        'it lists itself, and not later', () async {
      const all = 'https://all.test/collection.json';
      final r = rig();
      await r.catalog.addRepository('Abc', scope: CallScope());
      r
        ..collection(
          all,
          name: 'All',
          repos: [address, _a, 'https://cutt.ly/a'],
        )
        ..shortLink('https://cutt.ly/a', _a)
        ..repo(_a);
      await r.catalog.addRepository(all, scope: CallScope());
      expect(await r.activeUrls(), [code, all, _a]);

      r.collection(all, name: 'All', repos: [address, _a, '$address/']);
      r.http.answer(
        Uri.parse('$address/'),
        _json(
          _manifest(
            ['https://abc.test/plugins.json'],
            name: 'Repo abc.test',
            packageName: 'repo.abc.test',
          ),
        ),
      );
      final report = await r.catalog.update(_pass());
      expect(report.addedRepositories, isEmpty);
      expect(await r.activeUrls(), [code, all, _a]);
    });

    test(
      'one that says the same of itself, but is read elsewhere, is another',
      () async {
        final r = rig(id: 'test.abc');
        const other = 'https://other.test/repo.json';
        r.repo(
          other,
          name: 'Repo abc.test',
          id: 'test.abc',
          lists: {
            'https://abc.test/plugins.json': [_entry(_alpha, 1)],
          },
        );
        await r.catalog.addRepository(other, scope: CallScope());
        await r.catalog.addRepository(address, scope: CallScope());
        expect(await r.activeUrls(), [other, address]);
      },
    );

    test(
      'one whose code nobody can look up now is no reason to refuse',
      () async {
        final r = rig();
        await r.catalog.addRepository('Abc', scope: CallScope());
        r.http.route(
          Uri.parse(code),
          (_) => throw const ExtensionHttpException('no route'),
        );
        await r.catalog.addRepository(address, scope: CallScope());
        expect(await r.activeUrls(), [code, address]);
      },
    );

    test('one whose code leads elsewhere by now is no reason to refuse, nor '
        'for a collection to leave it out', () async {
      const all = 'https://all.test/collection.json';
      for (final byCollection in [false, true]) {
        final r = rig()
          ..repo(_a)
          ..collection(all, name: 'All', repos: [_a]);
        await r.catalog.addRepository(all, scope: CallScope());
        await r.catalog.addRepository('Abc', scope: CallScope());
        r.shortLink(code, _a);
        if (byCollection) {
          r.collection(all, name: 'All', repos: [_a, address]);
          await r.catalog.update(_pass());
        } else {
          await r.catalog.addRepository(address, scope: CallScope());
        }
        expect(
          await r.activeUrls(),
          contains(address),
          reason: '$byCollection',
        );
      }
    });
  });

  group('a repository found by its code', () {
    const abc = 'https://cutt.ly/sky-abc';

    test('carries the short link it was found at', () async {
      final r = _Rig();
      r.shortLink(abc, 'http://abc.test/repo.json');
      r.repo('https://abc.test/repo.json', name: 'Repo');

      final view = await r.catalog.addRepository('Abc', scope: CallScope());

      expect(view.name, 'Repo');
      expect(view.url, abc);
    });

    test('kept as that short link, loads by following it one hop, the way a '
        'code is followed', () async {
      final r = _Rig();
      await r.seedRepo(abc);
      r.shortLink(abc, 'http://abc.test/repo.json');
      r.repo('https://abc.test/repo.json');

      await r.catalog.update(_pass());

      expect(r.asked, [
        abc,
        'https://abc.test/repo.json',
        'https://abc.test/plugins.json',
      ]);
    });
  });

  // v2's repository_service_test.dart: where a plugin comes from is where it
  // was listed, whatever the entry says.
  test('plugins read from a repository carry its address', () async {
    final r = _Rig();
    r.repo(
      _a,
      packageName: 'repo.a',
      lists: {
        'https://a.test/plugins.json': [_entry(_alpha, 1)],
      },
    );

    final view = await r.catalog.addRepository(_a, scope: CallScope());
    await r.catalog.install(_id(_alpha), repositoryUrl: _a, scope: CallScope());

    expect(view.packages.single.id, _id(_alpha));
    expect((await r.plugin(_alpha))!.repositoryUrl, _a);
    expect(await r.details(_alpha), containsPair('repositoryId', 'repo.a'));
  });

  test('a listing entry cannot set the address its plugin carries', () async {
    final r = _Rig();
    r.repo(
      _a,
      lists: {
        'https://a.test/plugins.json': [
          {
            ..._entry(_alpha, 1),
            'repositoryUrl': {'a': 1},
          },
          {
            ..._entry(_bravo, 1),
            'repositoryUrl': 'https://evil.test/repo.json',
          },
        ],
      },
    );

    final view = await r.catalog.addRepository(_a, scope: CallScope());

    expect([for (final p in view.packages) p.id], [_id(_alpha), _id(_bravo)]);
    for (final pkg in [_alpha, _bravo]) {
      await r.catalog.install(_id(pkg), repositoryUrl: _a, scope: CallScope());
      expect((await r.plugin(pkg))!.repositoryUrl, _a, reason: pkg);
      expect((await r.details(pkg))['repositoryUrl'], _a, reason: pkg);
    }
    expect(r.asked, isNot(contains('https://evil.test/repo.json')));
  });

  // v2's github_proxy_setting_test.dart: the switch is the person's, read at
  // each fetch, and v2's rewrite applies to every address fetched.
  test("the catalog keeps the person's GitHub proxy choice, read at each "
      'fetch', () async {
    final r = _Rig();
    const raw = 'https://raw.githubusercontent.com/owner/repo/main';
    const cdn = 'https://cdn.jsdelivr.net/gh/owner/repo@main';
    await r.seedRepo('$raw/repo.json');
    for (final base in [raw, cdn]) {
      r.http
        ..answer(
          Uri.parse('$base/repo.json'),
          _json(_manifest(['$raw/plugins.json'], packageName: 'repo.gh')),
        )
        ..answer(
          Uri.parse('$base/plugins.json'),
          _json([_entry(_alpha, 1, url: '$raw/alpha.sky')]),
        );
      r.archive('$base/alpha.sky', _sky(_alpha));
    }

    await r.catalog.update(_pass());
    expect(r.asked, ['$raw/repo.json', '$raw/plugins.json']);

    r.http.sent.clear();
    r.proxy = true;
    await r.catalog.update(_pass());
    await r.catalog.install(
      _id(_alpha),
      repositoryUrl: '$raw/repo.json',
      scope: CallScope(),
    );
    expect(r.asked, ['$cdn/repo.json', '$cdn/plugins.json', '$cdn/alpha.sky']);
  });

  group("a repository's step", () {
    test("one repository's failure never blocks the rest", () async {
      final r = _Rig();
      final aListing = _listing(
        _manifest(['https://a.test/plugins.json'], packageName: 'repo.a.test'),
        lists: {
          'https://a.test/plugins.json': [_entry(_alpha, 1)],
        },
      );
      await r.seedRepo(_a, listing: aListing);
      await r.seedRepo(_b, position: 1);
      await r.install(_alpha, from: _a);
      await r.install(_bravo, from: _b, repositoryId: 'repo.b.test');
      r.repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_bravo, 2)],
        },
      );

      final report = await r.catalog.update(_pass());

      final aRow = (await r.row(_a))!;
      expect(aRow.lastError, contains('could not be reached'));
      expect(aRow.lastCheckedAt, _now);
      expect(await r.listing(_a), aListing, reason: 'its listing is kept');
      expect((await r.plugin(_bravo))!.installedVersion, '2');
      expect(report.updated, ['Bravo']);
      expect(report.failures.single, isA<CatalogUnreachable>());
      expect(report.failures.single.subject, 'skystream:a.test');
      expect(
        await r.stores.failures.list(system: _system),
        isEmpty,
        reason: "a repository's failure is its lastError, never a failure row",
      );
    });

    // Plan 2J (Ruling 2J-18): the check keeps the error's text, its kind
    // first, so a screen can say the kind in the person's language.
    test('a failed check stores its kind with its message', () async {
      // Nothing answers at the address, which holds a key.
      const keyed = 'https://keyed.test/k3y5ecret/repo.json';
      final r = _Rig();
      await r.seedRepo(keyed);

      final report = await r.catalog.update(_pass());

      final failure = report.failures.single;
      expect(failure, isA<CatalogUnreachable>());
      final stored = (await r.row(keyed))!.lastError!;
      expect(stored, startsWith('unreachable: '));
      expect(stored, failure.stored);
      expect(catalogErrorKindOf(stored), 'unreachable');
      expect(stored, isNot(contains('k3y5ecret')));
    });

    test('a repository that became a collection, or the other way round, says '
        'so, and stays as it was', () async {
      const list = 'https://a.test/plugins.json';
      for (final (kind, before, why) in [
        (
          _repositoryKind,
          _listing(
            _manifest([list], packageName: 'repo.a.test'),
            lists: {
              list: [_entry(_alpha, 1)],
            },
          ),
          'it lists repositories, where it listed plugins',
        ),
        (
          _collectionKind,
          jsonEncode({
            'manifest': {
              'name': 'C',
              'packageName': 'collection.C',
              'repos': [_b],
            },
          }),
          'it lists plugins, where it listed repositories',
        ),
      ]) {
        final r = _Rig();
        await r.seedRepo(_a, kind: kind, listing: before);
        if (kind == _repositoryKind) {
          r.collection(_a, name: 'C', repos: [_c]);
        } else {
          r.repo(_a);
        }

        final report = await r.catalog.update(_pass());

        final row = (await r.row(_a))!;
        expect(
          row.lastError,
          'notARepository: [changedKind] skystream:a.test is not a repository: '
          '$why',
        );
        expect(report.failures.single.fault.code, CatalogFaultCode.changedKind);
        expect(row.kind, kind);
        expect(await r.listing(_a), before);
        expect(await r.activeUrls(), [_a], reason: 'what it lists stays out');
      }
    });

    group("a plugin list's failure keeps its stored plugins", () {
      const l1 = 'https://a.test/one.json';
      const l2 = 'https://a.test/two.json';
      String stored() => _listing(
        _manifest([l1, l2], packageName: 'repo.a.test'),
        lists: {
          l1: [_entry(_alpha, 1)],
          l2: [_entry(_bravo, 1)],
        },
        etags: {l1: '"l1"', l2: '"l2"'},
      );

      test('one list of two fails, and keeps its plugins and etag', () async {
        final r = _Rig();
        await r.seedRepo(_a, listing: stored(), etag: '"m"');
        r.http
          ..answer(
            Uri.parse(_a),
            _json(_manifest([l1, l2], packageName: 'repo.a.test')),
          )
          ..answer(Uri.parse(l1), FakeAnswer(status: 500))
          ..answer(
            Uri.parse(l2),
            _json([_entry(_bravo, 2), _entry(_charlie, 1)], etag: '"l2b"'),
          );

        await r.catalog.update(_pass());

        expect((await r.row(_a))!.lastError, isNull);
        final lists =
            (jsonDecode((await r.listing(_a))!) as Map)['lists'] as List;
        expect(lists[0]['url'], l1);
        expect(lists[0]['etag'], '"l1"');
        expect((lists[0]['plugins'] as List).single['packageName'], _alpha);
        expect(lists[1]['etag'], '"l2b"');
        expect(lists[1]['plugins'], hasLength(2));
        expect(r.http.sentTo(Uri.parse(l1)).single.request.headers, {
          'If-None-Match': '"l1"',
        });
        expect(r.http.sentTo(Uri.parse(_a)).single.request.headers, {
          'If-None-Match': '"m"',
        });
      });

      test(
        'every list failing fails the step, and its listing stays',
        () async {
          final r = _Rig();
          await r.seedRepo(_a, listing: stored());
          r.http
            ..answer(
              Uri.parse(_a),
              _json(_manifest([l1, l2], packageName: 'repo.a.test')),
            )
            ..answer(Uri.parse(l1), FakeAnswer(status: 500))
            ..answer(Uri.parse(l2), _json('not a list'));

          final report = await r.catalog.update(_pass());

          expect((await r.row(_a))!.lastError, isNotNull);
          expect(await r.listing(_a), stored());
          expect(report.failures, hasLength(1));
        },
      );

      test('beside a list of strange entries alone too, and with nothing to '
          'keep the step fails as broken', () async {
        for (final kept in [true, false]) {
          final r = _Rig();
          await r.seedRepo(_a, listing: kept ? stored() : null);
          r.http
            ..answer(
              Uri.parse(_a),
              _json(_manifest([l1, l2], packageName: 'repo.a.test')),
            )
            ..answer(Uri.parse(l1), FakeAnswer(status: 500))
            ..answer(Uri.parse(l2), _json([7, 'x']));

          final report = await r.catalog.update(_pass());

          final error = (await r.row(_a))!.lastError;
          if (kept) {
            expect(error, isNull);
            expect(report.failures, isEmpty);
            final lists =
                (jsonDecode((await r.listing(_a))!) as Map)['lists'] as List;
            expect((lists[0]['plugins'] as List).single['packageName'], _alpha);
            expect(lists[0]['etag'], '"l1"');
          } else {
            expect(
              catalogFaultOf(error!),
              CatalogFault(
                kind: CatalogErrorKind.notARepository,
                code: CatalogFaultCode.broken,
              ),
            );
            expect(await r.listing(_a), isNull);
          }
        }
      });

      test('lists that all became strange entries, or pages, change nothing '
          'that was there', () async {
        for (final (body, code, why) in [
          (
            '[7, {}]',
            CatalogFaultCode.broken,
            'none of its plugins can be read',
          ),
          ('<html><p>', CatalogFaultCode.webPage, 'the answer is not JSON'),
        ]) {
          final r = _Rig();
          await r.seedRepo(_a, listing: stored(), etag: '"m"');
          await r.install(_alpha, from: _a);
          r.http.answer(
            Uri.parse(_a),
            _json(_manifest([l1, l2], packageName: 'repo.a.test')),
          );
          for (final list in [l1, l2]) {
            r.http.answer(Uri.parse(list), FakeAnswer.text(body));
          }
          final before = (await r.row(_a))!;
          final details = await r.details(_alpha);
          final files = namesIn(r.folder(_alpha));

          final report = await r.catalog.update(_pass());

          final row = (await r.row(_a))!;
          expect(report.failures.single.fault.code, code);
          expect(
            row.lastError,
            'notARepository: [${code.name}] skystream:a.test '
            'is not a repository: $why',
          );
          expect(row.lastCheckedAt, _now);
          expect(
            (row.name, row.etag, row.lastUpdatedAt, row.kind, row.state),
            (
              before.name,
              before.etag,
              before.lastUpdatedAt,
              before.kind,
              before.state,
            ),
          );
          expect(await r.listing(_a), stored());
          expect((await r.plugin(_alpha))!.installedVersion, '1');
          expect(await r.details(_alpha), details);
          expect(namesIn(r.folder(_alpha)), files);
          expect(r.js(_alpha), _jsOf(_alpha, 1));
          expect(r.downloads, isEmpty);
        }
      });

      test('a 304 on the manifest still checks the lists', () async {
        final r = _Rig();
        await r.seedRepo(_a, listing: stored(), etag: '"m"');
        r.http
          ..route(
            Uri.parse(_a),
            (request) => request.headers['If-None-Match'] == '"m"'
                ? FakeAnswer(status: 304)
                : _json(_manifest([l1], packageName: 'repo.a.test')),
          )
          ..route(
            Uri.parse(l1),
            (request) => request.headers['If-None-Match'] == '"l1"'
                ? FakeAnswer(status: 304)
                : _json(<Object?>[]),
          )
          ..answer(Uri.parse(l2), _json([_entry(_bravo, 3)], etag: '"l2c"'));

        await r.catalog.update(_pass());

        final listing = jsonDecode((await r.listing(_a))!) as Map;
        expect((listing['manifest'] as Map)['pluginLists'], [l1, l2]);
        final lists = listing['lists'] as List;
        expect((lists[0]['plugins'] as List).single['version'], 1);
        expect(lists[0]['etag'], '"l1"');
        expect((lists[1]['plugins'] as List).single['version'], 3);
        expect(lists[1]['etag'], '"l2c"');
        expect((await r.row(_a))!.lastUpdatedAt, _now);
      });
    });

    // The construction rule (the final review's Stage 3): every listing is
    // built on the worker, whatever its size; a read that only decodes stored
    // listings keeps the 16 KiB rule.
    test('a pass builds a listing on the worker, of 16 KiB or more and of a '
        'few bytes alike; stored listings are read off the UI isolate at 16 '
        'KiB or more, and in place under it', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      r.repo(
        _a,
        archives: false,
        lists: {
          'https://a.test/plugins.json': [
            for (var i = 0; i < 300; i++) _entry('com.example.p$i', 1),
          ],
        },
      );

      await r.catalog.update(_pass());
      expect(debugSkyStreamListingReadOn, 'skystream listing');
      expect((await r.listing(_a))!.length, greaterThan(16 * 1024));
      debugSkyStreamListingReadOn = null;
      await r.catalog.repositories();
      expect(debugSkyStreamListingReadOn, 'skystream listing');
      await r.stores.close();

      final small = _Rig();
      await small.seedRepo(_a);
      small.repo(_a);
      debugSkyStreamListingReadOn = null;
      await small.catalog.update(_pass());
      expect(debugSkyStreamListingReadOn, 'skystream listing');
      expect((await small.listing(_a))!.length, lessThan(16 * 1024));
      await small.catalog.repositories();
      expect(debugSkyStreamListingReadOn, Isolate.current.debugName);
    });

    test('a schemeless stored address leaks no key', () async {
      final r = _Rig();
      const stored = 'host.test/k3y/repo.json';
      await r.seedRepo(stored);
      r.http.answer(
        Uri.parse('https://host.test/k3y/repo.json'),
        FakeAnswer.text(
          '<html>a page, not a repository</html>',
          headers: htmlHeaders,
        ),
      );

      final report = await r.catalog.update(_pass());
      final added = await _caught(
        r.catalog.addRepository(
          'other.test/s3cret/repo.json',
          scope: CallScope(),
        ),
      );
      final again = await _caught(
        r.catalog.addRepository(stored, scope: CallScope()),
      );

      final row = (await r.row(stored))!;
      expect(row.lastError, isNotNull);
      final told = <String>[
        row.lastError!,
        for (final error in [...report.failures, added, again])
          if (error is CatalogError) ...[error.subject, error.message],
        for (final check in r.stores.clearance.pageChecks) ...[
          '${check.url}',
          check.checkSource ?? '',
        ],
        for (final call in r.stores.scheduler.calls) call.extension.label,
        ...r.logs,
      ];
      expect(
        told.where((t) => t.contains('k3y') || t.contains('s3cret')),
        isEmpty,
      );
      expect(report.failures.single.subject, 'skystream:host.test');
      expect(
        r.stores.scheduler.calls.first.extension.label,
        'skystream:host.test',
      );
      expect(
        r.stores.clearance.pageChecks.single.checkSource,
        'skystream:host.test',
      );
      expect((again as CatalogAlreadyAdded).subject, 'skystream:host.test');
    });
  });

  // v2's extension_collections_test.dart: a collection is read on every pass
  // and what it newly lists is added quietly, reported under its name; a
  // repository the person removed is never brought back by a pass.
  group('a collection', () {
    const faraway = 'https://faraway.test/collection.json';
    const mini = 'https://mini.test/collection.json';

    test('is read on every launch, and what it newly lists is added', () async {
      final r = _Rig();
      r.collection(faraway, name: 'Faraway', repos: [_a, _b]);
      r.repo(_a, name: 'Repo A');
      r.repo(_b, name: 'Repo B');
      await r.catalog.addRepository(faraway, scope: CallScope());
      expect(await r.activeUrls(), [faraway, _a, _b]);

      r.collection(faraway, name: 'Faraway', repos: [_a, _b, _c]);
      r.repo(
        _c,
        name: 'Repo C',
        lists: {
          'https://c.test/plugins.json': [_entry(_charlie, 1)],
        },
      );
      final report = await r.catalog.update(_pass());

      expect(report.addedRepositories, {
        'Faraway': ['Repo C'],
      });
      expect(await r.activeUrls(), [faraway, _a, _b, _c]);
      expect((await r.package(_c, _charlie))!.installedVersion, isNull);
      expect(report.newPlugins, isEmpty, reason: 'its arrival is the news');
      expect(r.downloads, isEmpty, reason: 'offered, not installed');

      final next = await r.catalog.update(_pass());
      expect(_quiet(next), isTrue, reason: 'said once');
    });

    test('does not bring back a repository the user removed', () async {
      final r = _Rig();
      r.collection(faraway, name: 'Faraway', repos: [_a, _b]);
      r.repo(_a);
      r.repo(_b);
      await r.catalog.addRepository(faraway, scope: CallScope());
      await r.catalog.removeRepository(_b);
      r.http.sent.clear();

      final report = await r.catalog.update(_pass());

      expect(report.addedRepositories, isEmpty);
      expect(await r.activeUrls(), [faraway, _a]);
      expect(r.asked, isNot(contains(_b)));
    });

    test('added again brings back what the user had removed from it', () async {
      final r = _Rig();
      r.collection(faraway, name: 'Faraway', repos: [_a, _b]);
      r.repo(_a);
      r.repo(_b);
      await r.catalog.addRepository(faraway, scope: CallScope());
      await r.catalog.removeRepository(_b);

      await r.catalog.addRepository(faraway, scope: CallScope());

      expect(await r.activeUrls(), [faraway, _a, _b]);
    });

    test(
      'is left once the user has removed every repository it brought',
      () async {
        final r = _Rig();
        r.collection(faraway, name: 'Faraway', repos: [_a, _b]);
        r.repo(_a);
        r.repo(_b);
        await r.catalog.addRepository(faraway, scope: CallScope());
        await r.catalog.removeRepository(_a);
        await r.catalog.removeRepository(_b);

        r.collection(faraway, name: 'Faraway', repos: [_a, _b, _c]);
        r.repo(_c);
        r.http.sent.clear();
        final report = await r.catalog.update(_pass());

        expect(_quiet(report), isTrue);
        expect((await r.row(faraway))!.state, _removed);
        expect(await r.activeUrls(), isEmpty);
        expect(
          r.asked,
          isEmpty,
          reason: 'a collection the person left was read',
        );
      },
    );

    test(
      'keeps being followed while any of its repositories is kept',
      () async {
        final r = _Rig();
        r.collection(faraway, name: 'Faraway', repos: [_a, _b]);
        r.repo(_a);
        r.repo(_b);
        await r.catalog.addRepository(faraway, scope: CallScope());
        await r.catalog.removeRepository(_a);

        r.collection(faraway, name: 'Faraway', repos: [_a, _b, _c]);
        r.repo(_c, name: 'Repo C');
        final report = await r.catalog.update(_pass());

        expect(report.addedRepositories, {
          'Faraway': ['Repo C'],
        });
        expect(await r.activeUrls(), [faraway, _b, _c]);
      },
    );

    test(
      'that brings only another collection, whose repositories are all here, '
      'tells of that one',
      () async {
        const nearby = 'https://nearby.example/repos.json';
        final r = _Rig();
        r.collection(faraway, name: 'Faraway', repos: [_a]);
        r.repo(_a);
        await r.catalog.addRepository(faraway, scope: CallScope());

        r.collection(faraway, name: 'Faraway', repos: [_a, nearby]);
        r.collection(nearby, name: 'Nearby', repos: [_a]);
        final report = await r.catalog.update(_pass());

        expect(report.addedRepositories, {
          'Faraway': ['Nearby'],
        });
        expect(await r.activeUrls(), unorderedEquals([faraway, nearby, _a]));
      },
    );

    test(
      'that does not answer changes nothing, and is read again next launch',
      () async {
        final r = _Rig();
        r.collection(faraway, name: 'Faraway', repos: [_a]);
        r.repo(_a);
        await r.catalog.addRepository(faraway, scope: CallScope());

        r.http.answer(Uri.parse(faraway), FakeAnswer(status: 404));
        final quiet = await r.catalog.update(_pass());
        expect(_quiet(quiet), isTrue);
        expect(await r.activeUrls(), [faraway, _a]);
        expect((await r.row(faraway))!.lastError, isNotNull);

        r.collection(faraway, name: 'Faraway', repos: [_a, _c]);
        r.repo(_c, name: 'Repo C');
        final report = await r.catalog.update(_pass());
        expect(report.addedRepositories, {
          'Faraway': ['Repo C'],
        });
      },
    );

    test('listing a repository that will not load announces nothing, breaks '
        'nothing, and tries it again next launch', () async {
      final r = _Rig();
      r.collection(faraway, name: 'Faraway', repos: [_a]);
      r.repo(_a);
      await r.catalog.addRepository(faraway, scope: CallScope());

      r.collection(faraway, name: 'Faraway', repos: [_a, _c]);
      r.http.answer(Uri.parse(_c), _json({'name': 'C, mid-edit'}));
      final quiet = await r.catalog.update(_pass());
      expect(quiet.addedRepositories, isEmpty);
      expect(await r.row(_c), isNull);
      expect(await r.activeUrls(), [faraway, _a]);

      r.repo(_c, name: 'Repo C');
      final report = await r.catalog.update(_pass());
      expect(report.addedRepositories, {
        'Faraway': ['Repo C'],
      });
    });

    test('inside a collection is followed as well', () async {
      final r = _Rig();
      r.collection(faraway, name: 'Faraway', repos: [_a, mini]);
      r.collection(mini, name: 'Mini', repos: [_b]);
      r.repo(_a);
      r.repo(_b);
      await r.catalog.addRepository(faraway, scope: CallScope());
      expect(await r.activeUrls(), [faraway, _a, mini, _b]);

      r.collection(mini, name: 'Mini', repos: [_b, _c]);
      r.repo(_c, name: 'Repo C');
      final report = await r.catalog.update(_pass());

      expect(report.addedRepositories, {
        'Mini': ['Repo C'],
      });
      expect(await r.activeUrls(), [faraway, _a, mini, _b, _c]);
    });

    test('says what it brought and what it could not, each with its reason, '
        'and tells how far it is', () async {
      const gone = 'https://gone.test/k3y/repo.json';
      const page = 'https://page.test/k3y/repo.json';
      final r = _Rig();
      r.collection(faraway, name: 'Faraway', repos: [_a, gone, mini, page]);
      r.collection(mini, name: 'Mini', repos: [_b, _c]);
      r.repo(_a);
      r.repo(_b);
      r.repo(_c);
      r.http.answer(Uri.parse(page), FakeAnswer.text('<!doctype html><p>'));
      // There already: nothing the add brings.
      await r.catalog.addRepository(_a, scope: CallScope());
      final steps = <CatalogStep>[];
      final view = await r.catalog.addRepository(
        faraway,
        scope: CallScope(),
        onStep: steps.add,
      );

      expect(view.brought, [_b, _c]);
      expect(
        [for (final one in view.skipped) (one.host, one.fault.code)],
        [
          ('gone.test', CatalogFaultCode.notFound),
          ('page.test', CatalogFaultCode.webPage),
        ],
      );
      expect(steps, const [
        CatalogChecked(0, 4),
        CatalogChecked(1, 4),
        CatalogChecked(2, 4),
        CatalogChecked(2, 6),
        CatalogChecked(3, 6),
        CatalogChecked(4, 6),
        CatalogChecked(5, 6),
        CatalogChecked(6, 6),
      ]);
      // Every other view says nothing of it.
      for (final one in await r.catalog.repositories()) {
        expect([...one.brought, ...one.skipped], isEmpty);
      }
    });

    test('tells nothing of a repository, nor once it is cancelled, and a '
        'listener that throws stops nothing', () async {
      final r = _Rig();
      r.repo(_a);
      r.repo(_b);
      r.collection(faraway, name: 'Faraway', repos: [_b]);
      var told = 0;
      final alone = await r.catalog.addRepository(
        _a,
        scope: CallScope(),
        onStep: (_) => told++,
      );
      expect(told, 0);
      expect([...alone.brought, ...alone.skipped], isEmpty);

      final view = await r.catalog.addRepository(
        faraway,
        scope: CallScope(),
        onStep: (_) => throw StateError('no'),
      );
      expect(view.brought, [_b]);

      await r.catalog.removeRepository(_b);
      final scope = CallScope();
      await expectLater(
        r.catalog.addRepository(
          faraway,
          scope: scope,
          onStep: (_) {
            told++;
            scope.cancel();
          },
        ),
        throwsA(isA<ExtensionCancelled>()),
      );
      expect(told, 1);
      expect(await r.activeUrls(), [_a]);
    });

    test('collections that list each other are read once each', () async {
      final r = _Rig();
      r.collection(faraway, name: 'Faraway', repos: [mini, _a]);
      r.collection(mini, name: 'Mini', repos: [faraway, _b]);
      r.repo(_a);
      r.repo(_b);
      await r.catalog.addRepository(faraway, scope: CallScope());
      expect(r.asked.where((url) => url == faraway), hasLength(1));
      expect(r.asked.where((url) => url == mini), hasLength(1));
      // Followed depth first, as v2's add followed them.
      expect(await r.activeUrls(), [faraway, mini, _b, _a]);

      r.http.sent.clear();
      await r.catalog.update(_pass());
      expect(r.asked.where((url) => url == faraway), hasLength(1));
      expect(r.asked.where((url) => url == mini), hasLength(1));
    });

    // Review Focus 1: a repository removed while a pass runs stays removed,
    // whatever a collection lists, and a new one is added quietly.
    test('a collection never brings back a removed repository', () async {
      final r = _Rig();
      r.collection(faraway, name: 'Faraway', repos: [_a, _b]);
      r.repo(_a);
      r.repo(_b);
      await r.catalog.addRepository(faraway, scope: CallScope());
      final heldB = r.http.hold(Uri.parse(_b));

      final passing = r.catalog.update(_pass());
      await heldB.reached;
      final removing = r.catalog.removeRepository(_b);
      heldB.release.complete(
        _json(
          _manifest([
            'https://b.test/plugins.json',
          ], packageName: 'repo.b.test'),
        ),
      );
      await removing;
      final report = await passing;

      expect((await r.row(_b))!.state, _removed);
      expect(report.addedRepositories, isEmpty);
      final next = await r.catalog.update(_pass());
      expect(next.addedRepositories, isEmpty);
      expect((await r.row(_b))!.state, _removed);
    });

    test('it adds new ones quietly', () async {
      final r = _Rig();
      await r.seedRepo(
        faraway,
        kind: _collectionKind,
        listing: jsonEncode([_a]),
      );
      await r.seedRepo(_b, state: _removed, position: 1);
      r.collection(faraway, name: 'Faraway', repos: [_a, _b, _c]);
      r.repo(_a, name: 'Repo A');
      r.repo(_b, name: 'Repo B');
      r.repo(_c, name: 'Repo C');

      final report = await r.catalog.update(_pass());

      expect(report.addedRepositories, {
        'Faraway': ['Repo A', 'Repo C'],
      });
      expect((await r.row(_b))!.state, _removed);
      expect(r.asked, isNot(contains(_b)));
    });
  });

  // Ruling 2H-14: "new" is a package no one has looked at.
  test('a first look is silent; a newly listed package is reported once and '
      'stays new until markSeen', () async {
    final r = _Rig();
    await r.seedRepo(_a);
    const list = 'https://a.test/plugins.json';
    r.repo(
      _a,
      name: 'Repo A',
      lists: {
        list: [_entry(_alpha, 1), _entry(_bravo, 1)],
      },
    );

    final first = await r.catalog.update(_pass());
    expect(first.newPlugins, isEmpty);
    expect((await r.package(_a, _bravo))!.isNew, isFalse);

    r.repo(
      _a,
      name: 'Repo A',
      lists: {
        list: [_entry(_alpha, 1), _entry(_bravo, 1), _entry(_charlie, 1)],
      },
    );
    final second = await r.catalog.update(_pass());
    expect(second.newPlugins, {
      'Repo A': ['Charlie'],
    });
    expect(r.downloads, isEmpty, reason: 'announced, not installed');
    expect((await r.package(_a, _charlie))!.isNew, isTrue);

    final third = await r.catalog.update(_pass());
    expect(third.newPlugins, isEmpty);
    expect((await r.package(_a, _charlie))!.isNew, isTrue);

    await r.catalog.markSeen(_a);
    expect((await r.package(_a, _charlie))!.isNew, isFalse);
  });

  // Plan 2J (Ruling 2J-32 (7)): news is told "in" its source, so a source
  // with no name is told by its host, never by a blank.
  test("a nameless repository's new plugin, and a nameless collection's new "
      'repository, are told under its host', () async {
    final r = _Rig();
    const faraway = 'https://faraway.test/collection.json';
    const list = 'https://a.test/plugins.json';
    r.collection(faraway, name: '', repos: [_a]);
    r.repo(
      _a,
      name: ' ',
      lists: {
        list: [_entry(_alpha, 1)],
      },
    );
    await r.catalog.addRepository(faraway, scope: CallScope());

    r.collection(faraway, name: '', repos: [_a, _c]);
    r.repo(
      _a,
      name: ' ',
      lists: {
        list: [_entry(_alpha, 1), _entry(_charlie, 1)],
      },
    );
    r.repo(_c, name: 'Repo C');
    final report = await r.catalog.update(_pass());

    expect(report.newPlugins, {
      'a.test': ['Charlie'],
    });
    expect(report.addedRepositories, {
      'faraway.test': ['Repo C'],
    });
  });

  // Ruling 2J-37 (1): a nameless repository whose address holds a key is
  // told under its host alone: never its user, password, port or path.
  test('a nameless repository whose address holds a key is told under its '
      'host alone', () async {
    final r = _Rig();
    const keyed = 'https://user:k3y@a.test:8443/k3y/repo.json';
    const list = 'https://a.test/plugins.json';
    r.repo(
      keyed,
      name: '',
      lists: {
        list: [_entry(_alpha, 1)],
      },
    );
    await r.catalog.addRepository(keyed, scope: CallScope());
    r.repo(
      keyed,
      name: '',
      lists: {
        list: [_entry(_alpha, 1), _entry(_charlie, 1)],
      },
    );

    final report = await r.catalog.update(_pass());

    expect(report.newPlugins, {
      'a.test': ['Charlie'],
    });
  });

  test('an imported seen row is never new', () async {
    final r = _Rig();
    const list = 'https://a.test/plugins.json';
    await r.seedRepo(
      _a,
      listing: _listing(
        _manifest([list], packageName: 'repo.a.test'),
        lists: {
          list: [_entry(_alpha, 1)],
        },
      ),
    );
    await r.stores.plugins.upsert(
      ExtensionPluginRecord(id: _id(_bravo), seenAt: _earlier),
    );
    r.repo(
      _a,
      lists: {
        list: [_entry(_alpha, 1), _entry(_bravo, 1)],
      },
    );

    final report = await r.catalog.update(_pass());

    expect(report.newPlugins, isEmpty);
    expect((await r.package(_a, _bravo))!.isNew, isFalse);
  });

  // v2's extension_collections_test.dart, "a plugin a repository lists for
  // the first time".
  group('a plugin a repository lists for the first time', () {
    test("is announced under the repository's name, once", () async {
      final r = _Rig();
      await r.seedRepo(_a);
      const list = 'https://a.test/plugins.json';
      r.repo(
        _a,
        name: 'Repo A',
        lists: {
          list: [_entry(_alpha, 1), _entry(_bravo, 1)],
        },
      );
      // The first launch to look is learning what is already there.
      final first = await r.catalog.update(_pass());
      expect(first.newPlugins, isEmpty);

      r.repo(
        _a,
        name: 'Repo A',
        lists: {
          list: [_entry(_alpha, 1), _entry(_bravo, 1), _entry(_charlie, 1)],
        },
      );
      final second = await r.catalog.update(_pass());
      expect(second.newPlugins, {
        'Repo A': ['Charlie'],
      });
      expect(r.downloads, isEmpty, reason: 'announced, not installed');

      final third = await r.catalog.update(_pass());
      expect(third.newPlugins, isEmpty);
    });

    test('is not news when it is already installed', () async {
      final r = _Rig();
      const list = 'https://a.test/plugins.json';
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 1)],
          },
        ),
      );
      await r.install(_bravo, from: _b, repositoryId: 'repo.b.test');
      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1), _entry(_bravo, 1)],
        },
      );

      final report = await r.catalog.update(_pass());

      expect(report.newPlugins, isEmpty);
    });

    test('is not news again after missing from one launch', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      const list = 'https://a.test/plugins.json';
      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1), _entry(_bravo, 1)],
        },
      );
      await r.catalog.update(_pass());

      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1)],
        },
      );
      final gap = await r.catalog.update(_pass());
      expect(gap.newPlugins, isEmpty);

      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1), _entry(_bravo, 1)],
        },
      );
      final back = await r.catalog.update(_pass());
      expect(back.newPlugins, isEmpty);
    });

    test('is not news in a repository the user has just added', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      r.repo(
        _a,
        lists: {
          'https://a.test/plugins.json': [_entry(_alpha, 1)],
        },
      );
      r.repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_bravo, 1)],
        },
      );
      await r.catalog.update(_pass());

      await r.catalog.addRepository(_b, scope: CallScope());
      final report = await r.catalog.update(_pass());

      expect(report.newPlugins, isEmpty);
    });
  });

  // Ruling 2H-2, and v2's plugin_install_source_test.dart: an install keeps
  // the address it came from in its row and its meta.json, and the archive is
  // the plugin its repository listed.
  group('an install', () {
    const list = 'https://a.test/plugins.json';

    Future<_Rig> listed({List<Map<String, Object?>>? entries}) async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: entries ?? [_entry(_alpha, 1)],
          },
        ),
      );
      return r;
    }

    test('keeps the address it was installed from', () async {
      final r = await listed();
      r.archive('https://cdn.test/repo/$_alpha-v1.sky', _sky(_alpha));
      final scope = CallScope();

      await r.catalog.install(_id(_alpha), repositoryUrl: _a, scope: scope);

      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, '1');
      expect(row.repositoryUrl, _a);
      expect(row.name, 'Alpha');
      final meta = jsonDecode(
        File('${r.folder(_alpha).path}/meta.json').readAsStringSync(),
      ) as Map<String, Object?>;
      expect(await r.details(_alpha), meta);
      expect(meta['packageName'], _alpha);
      expect(meta['repositoryId'], 'repo.a.test');
      expect(meta['repositoryUrl'], _a);
      expect(
        meta['installSha256'],
        sha256.convert(utf8.encode(_jsOf(_alpha, 1))).toString(),
      );
      expect(meta['installSha256At'], _now.toIso8601String());
      expect(r.js(_alpha), _jsOf(_alpha, 1));
      expect(r.rootNames, [_alpha]);
      final call = r.stores.scheduler.calls.single;
      expect(call.priority, CallPriority.onScreen);
      expect(call.scope, scope);
      expect(call.timeout, kCatalogDownloadTimeout);
      expect(r.http.sent.single.request.maxBytes, kSkyArchiveMaxBytes);
    });

    test("an archive naming its own address keeps the repository's", () async {
      final r = await listed();
      r.archive(
        'https://cdn.test/repo/$_alpha-v1.sky',
        _sky(_alpha, extra: {'repositoryUrl': 'https://evil.test/repo.json'}),
      );
      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      expect((await r.details(_alpha))['repositoryUrl'], _a);
    });

    test('an archive with an address that is not text still installs, with '
        'the address it was given', () async {
      final r = await listed();
      r.archive(
        'https://cdn.test/repo/$_alpha-v1.sky',
        _sky(_alpha, extra: {'repositoryUrl': 5}),
      );
      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      expect((await r.plugin(_alpha))!.repositoryUrl, _a);
      expect((await r.details(_alpha))['repositoryUrl'], _a);
    });

    test('an id-only plugin.json installs under its id', () async {
      final r = await listed();
      r.archive(
        'https://cdn.test/repo/$_alpha-v1.sky',
        _sky(_alpha, idOnly: true),
      );

      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );

      expect((await r.plugin(_alpha))!.installedVersion, '1');
      expect((await r.details(_alpha))['packageName'], _alpha);
      expect(r.js(_alpha), _jsOf(_alpha, 1));
      final sources = await SkyStreamPluginSource.readAll(
        await r.stores.plugins.installedWithDetails(_system),
        pluginRoot: r.root.path,
      );
      expect(sources.single.packageName, _alpha);
    });

    test('reinstalling the installed version from its repository writes '
        'nothing', () async {
      final r = await listed();
      r.archive('https://cdn.test/repo/$_alpha-v1.sky', _sky(_alpha));
      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      final before = filesIn(r.root);
      final row = await r.plugin(_alpha);
      r.http.sent.clear();
      var emissions = 0;
      final watching = r.stores.plugins
          .watch(_system)
          .listen((_) => emissions++);
      await pumpEventQueue();
      final settled = emissions;

      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      await pumpEventQueue();
      await watching.cancel();

      expect(r.http.sent, isEmpty);
      expect(filesIn(r.root), before);
      expect(r.rootNames, [_alpha]);
      expect(await r.plugin(_alpha), row);
      expect(emissions, settled, reason: 'no row was written');
    });

    test('a listing ahead of its archive installs once', () async {
      final r = await listed(entries: [_entry(_alpha, 5)]);
      r.archive(
        'https://cdn.test/repo/$_alpha-v5.sky',
        _sky(_alpha, version: 4),
      );
      r.http.answer(
        Uri.parse(_a),
        _json(_manifest([list], packageName: 'repo.a.test')),
      );
      r.http.answer(Uri.parse(list), _json([_entry(_alpha, 5)]));

      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      expect((await r.plugin(_alpha))!.installedVersion, '5');
      expect((await r.details(_alpha))['version'], 4);

      r.http.sent.clear();
      final report = await r.catalog.update(_pass());
      expect(r.downloads, isEmpty);
      expect(report.updated, isEmpty);
    });

    test('an update swaps the folder in, and the old one goes', () async {
      final r = await listed();
      r.archive('https://cdn.test/repo/$_alpha-v1.sky', _sky(_alpha));
      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 2)],
          },
        ),
      );
      r.archive(
        'https://cdn.test/repo/$_alpha-v2.sky',
        _sky(_alpha, version: 2),
      );

      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );

      expect(r.js(_alpha), _jsOf(_alpha, 2));
      expect((await r.plugin(_alpha))!.installedVersion, '2');
      expect(r.rootNames, [_alpha]);
    });

    test('a plugin its repository does not list is not listed, and nothing '
        'is sent', () async {
      final r = await listed();
      final error = await _caught(
        r.catalog.install(_id(_bravo), repositoryUrl: _a, scope: CallScope()),
      );
      expect(error, isA<CatalogNotListed>());
      expect((error as CatalogNotListed).subject, 'skystream:$_bravo');
      expect(error.fault.code, CatalogFaultCode.notListed);
      expect(r.http.sent, isEmpty);
    });

    test('a failed download writes nothing, and leaves no staging', () async {
      final r = await listed();
      final error = await _caught(
        r.catalog.install(_id(_alpha), repositoryUrl: _a, scope: CallScope()),
      );
      expect(error, isA<CatalogUnreachable>());
      expect(await r.plugin(_alpha), isNull);
      expect(r.rootNames, isEmpty);
    });

    group('an archive is the plugin it was listed as', () {
      test('one that names the plugin it was listed as installs', () async {
        final r = await listed();
        r.archive('https://cdn.test/repo/$_alpha-v1.sky', _sky(_alpha));

        await r.catalog.install(
          _id(_alpha),
          repositoryUrl: _a,
          scope: CallScope(),
        );

        final row = (await r.plugin(_alpha))!;
        expect(row.installedVersion, '1');
        expect(row.repositoryUrl, _a);
      });

      test('one that names another plugin is refused, and nothing on disk '
          'changes', () async {
        final r = await listed(entries: [_entry(_bravo, 1), _entry(_alpha, 2)]);
        r.archive('https://cdn.test/repo/$_bravo-v1.sky', _sky(_bravo));
        await r.catalog.install(
          _id(_bravo),
          repositoryUrl: _a,
          scope: CallScope(),
        );
        final before = filesIn(r.root);
        final row = await r.plugin(_bravo);
        r.archive(
          'https://cdn.test/repo/$_alpha-v2.sky',
          _sky(_bravo, version: 2),
        );

        final error = await _caught(
          r.catalog.install(_id(_alpha), repositoryUrl: _a, scope: CallScope()),
        );

        expect(error, isA<CatalogBadArchive>());
        expect(filesIn(r.root), before);
        expect(r.rootNames, [_bravo]);
        expect(await r.plugin(_bravo), row);
        expect(await r.plugin(_alpha), isNull);
      });
    });
  });

  // Review Focus 2, through an install: each refused typed, with no folder
  // left outside the staging one, which goes too, and no row written.
  group('a hostile archive', () {
    const list = 'https://a.test/plugins.json';
    const at = 'https://cdn.test/repo/$_alpha-v1.sky';

    Future<_Rig> serving(Uint8List bytes) async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 1)],
          },
        ),
      );
      r.archive(at, bytes);
      return r;
    }

    Uint8List withEntry(String name) =>
        _sky(_alpha, files: {name: utf8.encode('x')});

    Uint8List patchedName() {
      final bytes = withEntry('a|b.js');
      final from = ascii.encode('a|b.js');
      for (var i = 0; i + from.length <= bytes.length; i++) {
        var hit = true;
        for (var j = 0; j < from.length && hit; j++) {
          hit = bytes[i + j] == from[j];
        }
        if (hit) bytes[i + 1] = 0x5C;
      }
      return bytes;
    }

    Uint8List lyingHeader() {
      final bytes = _sky(_alpha, files: {'big.txt': utf8.encode('x' * 2048)});
      final data = ByteData.sublistView(bytes);
      for (var i = 0; i + 46 <= bytes.length; i++) {
        if (data.getUint32(i, Endian.little) != 0x02014b50) continue;
        final length = data.getUint16(i + 28, Endian.little);
        if (utf8.decode(bytes.sublist(i + 46, i + 46 + length)) != 'big.txt') {
          continue;
        }
        data.setUint32(i + 24, 1024, Endian.little);
        data.setUint32(
          data.getUint32(i + 42, Endian.little) + 22,
          1024,
          Endian.little,
        );
      }
      return bytes;
    }

    final cases = <(String, Uint8List Function(), Matcher)>[
      (
        'an entry ../x.js',
        () => withEntry('../x.js'),
        isA<CatalogBadArchive>(),
      ),
      (
        'an entry /abs.js',
        () => withEntry('/abs.js'),
        isA<CatalogBadArchive>(),
      ),
      (r'an entry a\b.js', patchedName, isA<CatalogBadArchive>()),
      (
        'a symbolic link',
        () => _sky(
          _alpha,
          entries: [ArchiveFile.symlink('link.js', '/etc/passwd')],
        ),
        isA<CatalogBadArchive>(),
      ),
      (
        'a header that lies about its size',
        lyingHeader,
        isA<CatalogBadArchive>(),
      ),
      (
        'true sizes adding up to 32 MiB + 1',
        () {
          final small =
              jsonEncode({'packageName': _alpha, 'name': 'Alpha', 'version': 1})
                  .length +
              _jsOf(_alpha, 1).length;
          return _sky(
            _alpha,
            files: {
              'zeros.bin': Uint8List(kSkyArchiveMaxUnpackedBytes + 1 - small),
            },
          );
        },
        isA<CatalogTooLarge>().having(
          (e) => e.limitBytes,
          'limitBytes',
          33554432,
        ),
      ),
      (
        'an archive naming other.pkg',
        () => _sky('other.pkg'),
        isA<CatalogBadArchive>(),
      ),
      (
        'a download of 16 MiB + 1',
        () => Uint8List(kSkyArchiveMaxBytes + 1),
        isA<CatalogTooLarge>().having(
          (e) => e.limitBytes,
          'limitBytes',
          kSkyArchiveMaxBytes,
        ),
      ),
    ];
    for (final (kind, bytes, matcher) in cases) {
      test(
        '$kind is refused typed, leaves no folder and writes no row',
        () async {
          final r = await serving(bytes());

          final error = await _caught(
            r.catalog.install(
              _id(_alpha),
              repositoryUrl: _a,
              scope: CallScope(),
            ),
          );

          expect(error, matcher, reason: kind);
          expect(r.rootNames, isEmpty, reason: 'nothing left under the root');
          expect(
            filesIn(r.stores.root),
            isEmpty,
            reason: 'no file anywhere, in the staging folder or outside it',
          );
          expect(await r.plugin(_alpha), isNull);
          expect(await r.failuresOf(_alpha), isEmpty);
        },
      );
    }
  });

  // Ruling 2H-17: an uninstall writes the row first, then deletes the
  // folder, and keeps the plugin's data, which removeData deletes.
  group('uninstall', () {
    test('keeps data; removeData deletes it, and is refused while '
        'installed', () async {
      final r = _Rig();
      await r.install(_alpha, from: _a);
      await r.data.set('$_alpha:setting', 'on');
      await r.data.set('com_example_alpha::kept', 'v');
      await r.data.set('$_bravo:setting', 'other');

      expect(
        await _caught(r.catalog.removeData(_id(_alpha))),
        isA<StateError>(),
      );
      expect(await r.data.get('$_alpha:setting'), 'on');

      await r.catalog.uninstall(_id(_alpha));
      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, isNull);
      expect(row.repositoryUrl, _a, reason: 'an uninstall keeps it');
      expect(r.folder(_alpha).existsSync(), isFalse);
      expect(await r.data.get('$_alpha:setting'), 'on');

      await r.catalog.removeData(_id(_alpha));
      expect(await r.data.get('$_alpha:setting'), isNull);
      expect(await r.data.get('com_example_alpha::kept'), isNull);
      expect(await r.data.get('$_bravo:setting'), 'other');
    });

    // "Delete its settings" is offered when a person has any there (plan 6C-7).
    test('keepsData is true for a setting, its own storage or an address of '
        "the person's, and not for what the app keeps there", () async {
      final r = _Rig();
      await r.install(_alpha, from: _a);
      await r.install(_bravo, from: _a);
      Future<bool> keeps() => r.catalog.keepsData(_id(_alpha));
      expect(await keeps(), isFalse);

      await r.data.set('$_alpha:$kSkyStreamProvidersKey', '[]');
      await r.data.set('$_alpha:$kSkyStreamSavedKey', 'mark');
      await r.data.set('$_bravo:setting', 'other');
      expect(await keeps(), isFalse);

      await r.data.set('$_alpha:setting', 'on');
      expect(await keeps(), isTrue);
      await r.catalog.uninstall(_id(_alpha));
      expect(await keeps(), isTrue, reason: 'an uninstall keeps it');
      await r.catalog.removeData(_id(_alpha));
      expect(await keeps(), isFalse);

      await r.data.set('com_example_alpha::kept', 'v');
      expect(await keeps(), isTrue);
      await r.catalog.removeData(_id(_alpha));

      await r.stores.plugins.setCustomBaseUrl(_id(_alpha), 'https://own.test');
      expect(await keeps(), isTrue);
      await r.catalog.removeData(_id(_alpha));
      expect(await keeps(), isFalse);
      expect((await r.plugin(_alpha))!.customBaseUrl, isNull);
      expect(await r.catalog.keepsData(_id(_bravo)), isTrue);
    });
  });

  test('an uninstall clears all its rows', () async {
    final r = _Rig();
    await r.install(_alpha, from: _a);
    for (final kind in [
      ExtensionFailureKinds.load,
      ExtensionFailureKinds.update,
      ExtensionFailureKinds.install,
    ]) {
      await r.stores.failures.record(_id(_alpha), kind, 'it failed');
    }
    await r.stores.failures.record(
      _id(_bravo),
      ExtensionFailureKinds.load,
      'x',
    );

    await r.catalog.uninstall(_id(_alpha));

    expect(await r.failuresOf(_alpha), isEmpty);
    expect(await r.failuresOf(_bravo), hasLength(1));
  });

  // v2's plugin_update_source_test.dart: a plugin's updates come from the
  // repository it was installed from, and nowhere else.
  group("an update's source", () {
    /// A pass over A and B, saved and not fetched before, serving [served]
    /// (each address's declared id and what it lists, absent: not
    /// answering), with [installed] seeded first.
    Future<(_Rig, CatalogSystemReport)> check(
      Map<String, (String, List<(String, int)>)> served,
      Future<void> Function(_Rig r) installed,
    ) async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      for (final MapEntry(key: url, value: (repoId, plugins))
          in served.entries) {
        final host = Uri.parse(url).host;
        r.repo(
          url,
          packageName: repoId,
          lists: {
            'https://$host/plugins.json': [
              for (final (pkg, version) in plugins)
                _entry(pkg, version, repoId: repoId),
            ],
          },
        );
      }
      await installed(r);
      return (r, await r.catalog.update(_pass()));
    }

    test('a plugin is updated only from the repository it came from', () async {
      final (r, _) = await check({
        _a: ('repo.a', [(_alpha, 1)]),
        _b: ('repo.b', [(_alpha, 9)]),
      }, (r) => r.install(_alpha, from: _a, repositoryId: 'repo.a'));
      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.installedVersion, '1');
    });

    test('another repository taking the same id changes nothing', () async {
      final (r, _) = await check({
        _a: ('repo.a', [(_alpha, 1)]),
        _b: ('repo.a', [(_alpha, 9)]),
      }, (r) => r.install(_alpha, from: _a, repositoryId: 'repo.a'));
      expect(r.downloads, isEmpty);
    });

    test('the newest version its own repository lists is the update', () async {
      final (r, report) = await check({
        _a: ('repo.a', [(_alpha, 3), (_alpha, 2)]),
        _b: ('repo.b', [(_alpha, 9)]),
      }, (r) => r.install(_alpha, from: _a, repositoryId: 'repo.a'));
      expect(r.downloads, ['https://cdn.test/repo.a/$_alpha-v3.sky']);
      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, '3');
      expect(row.repositoryUrl, _a);
      expect(report.updated, ['Alpha']);
    });

    test("an install from before the address was kept is matched by its "
        "repository's id", () async {
      final (r, _) = await check({
        _a: ('repo.a', [(_alpha, 2)]),
        _b: ('repo.b', [(_alpha, 9)]),
      }, (r) => r.install(_alpha, repositoryId: 'repo.a'));
      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, '2');
      expect(row.repositoryUrl, _a);
    });

    test('an older install is not updated when two repositories claim its '
        'id', () async {
      final (r, _) = await check({
        _a: ('repo.a', [(_alpha, 2)]),
        _b: ('repo.a', [(_alpha, 9)]),
      }, (r) => r.install(_alpha, repositoryId: 'repo.a'));
      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.repositoryUrl, isNull);
    });

    group('an install from before the address was kept', () {
      test('is not updated by a repository taking its id while its own is '
          'missing', () async {
        final (r, _) = await check({
          _b: ('repo.a', [(_alpha, 9)]),
        }, (r) => r.install(_alpha, repositoryId: 'repo.a'));
        expect(r.downloads, isEmpty);
      });

      test('is not updated by a repository taking its id when its own no '
          'longer lists it', () async {
        final (r, _) = await check({
          _a: ('repo.a', []),
          _b: ('repo.a', [(_alpha, 9)]),
        }, (r) => r.install(_alpha, repositoryId: 'repo.a'));
        expect(r.downloads, isEmpty);
      });

      test('is not updated at all on a launch where a saved repository did not '
          'load', () async {
        final (r, _) = await check({
          _a: ('repo.a', [(_alpha, 2)]),
        }, (r) => r.install(_alpha, repositoryId: 'repo.a'));
        expect(r.downloads, isEmpty);
        expect((await r.plugin(_alpha))!.installedVersion, '1');
      });

      test("installed from a file is not updated by a repository declaring a "
          "file install's id as its own", () async {
        final (r, _) = await check({
          _a: ('Local', [(_alpha, 9)]),
          _b: ('repo.b', []),
        }, (r) => r.install(_alpha, repositoryId: null));
        expect(r.downloads, isEmpty);
        expect((await r.plugin(_alpha))!.repositoryUrl, isNull);
        expect((await r.details(_alpha)).containsKey('repositoryUrl'), isFalse);
      });

      test(
        'leaves an install that kept its address to update as ever',
        () async {
          final (r, _) = await check({
            _a: ('repo.a', [(_alpha, 2)]),
          }, (r) => r.install(_alpha, from: _a, repositoryId: 'repo.a'));
          expect((await r.plugin(_alpha))!.installedVersion, '2');
        },
      );
    });

    group('with several plugins to a repository', () {
      test('another plugin listed at a higher version is no update', () async {
        final (r, _) = await check({
          _a: ('repo.a', [(_alpha, 1), (_bravo, 7)]),
          _b: ('repo.b', []),
        }, (r) => r.install(_alpha, from: _a, repositoryId: 'repo.a'));
        expect(r.downloads, isEmpty);
      });

      test('the newest of its own entries is the update', () async {
        final (r, _) = await check({
          _a: ('repo.a', [(_bravo, 7), (_alpha, 3), (_charlie, 5)]),
          _b: ('repo.b', []),
        }, (r) => r.install(_alpha, from: _a, repositoryId: 'repo.a'));
        expect(r.downloads, ['https://cdn.test/repo.a/$_alpha-v3.sky']);
      });

      test('an update is the highest version listed, not the first newer '
          'one', () async {
        final (r, report) = await check({
          _a: ('repo.a', [(_alpha, 2), (_alpha, 3)]),
          _b: ('repo.b', []),
        }, (r) => r.install(_alpha, from: _a, repositoryId: 'repo.a'));
        expect(r.downloads, ['https://cdn.test/repo.a/$_alpha-v3.sky']);
        expect((await r.plugin(_alpha))!.installedVersion, '3');
        expect(report.updated, ['Alpha']);
      });

      test('each install takes its update from its own repository', () async {
        final (r, report) = await check(
          {
            _a: ('repo.a', [(_alpha, 2), (_bravo, 2), (_charlie, 9)]),
            _b: ('repo.b', [(_alpha, 9), (_charlie, 3)]),
          },
          (r) async {
            await r.install(_alpha, from: _a, repositoryId: 'repo.a');
            await r.install(
              _bravo,
              version: 2,
              from: _a,
              repositoryId: 'repo.a',
            );
            await r.install(_charlie, from: _b, repositoryId: 'repo.b');
          },
        );
        expect(
          {
            for (final pkg in [_alpha, _bravo, _charlie])
              pkg: (
                (await r.plugin(pkg))!.installedVersion,
                (await r.plugin(pkg))!.repositoryUrl,
              ),
          },
          {_alpha: ('2', _a), _bravo: ('2', _a), _charlie: ('3', _b)},
        );
        expect(report.updated, unorderedEquals(['Alpha', 'Charlie']));
      });
    });

    group('two addresses are one repository', () {
      test('so a pin spelled another way still finds its updates', () async {
        const spelled = 'HTTPS://A.TEST:443/repo.json/';
        final (r, _) = await check({
          _a: ('repo.a', [(_alpha, 2)]),
          _b: ('repo.b', []),
        }, (r) => r.install(_alpha, from: spelled, repositoryId: 'repo.a'));
        expect((await r.plugin(_alpha))!.installedVersion, '2');
      });
    });

    test('an update records the address it came from', () async {
      final (r, _) = await check({
        _a: ('repo.a', [(_alpha, 2)]),
        _b: ('repo.b', []),
      }, (r) => r.install(_alpha, repositoryId: 'repo.a'));
      expect((await r.plugin(_alpha))!.repositoryUrl, _a);
      expect((await r.details(_alpha))['repositoryUrl'], _a);
      final meta = jsonDecode(
        File('${r.folder(_alpha).path}/meta.json').readAsStringSync(),
      ) as Map;
      expect(meta['repositoryUrl'], _a);
    });
  });

  // v2's older_install_pin_test.dart, Ruling 2H-5: an install with no
  // address of its own is pinned to the one repository declaring its id, on
  // a pass where no failed repository may be a claimant.
  group('an older install', () {
    Future<_Rig> pass(
      Map<String, (String, List<(String, int)>)> served, {
      List<String> saved = const [_a, _b],
      Future<void> Function(_Rig r)? installed,
    }) async {
      final r = _Rig();
      for (final (position, url) in saved.indexed) {
        await r.seedRepo(url, position: position);
      }
      for (final MapEntry(key: url, value: (repoId, plugins))
          in served.entries) {
        final host = Uri.parse(url).host;
        r.repo(
          url,
          packageName: repoId,
          lists: {
            'https://$host/plugins.json': [
              for (final (pkg, version) in plugins)
                _entry(pkg, version, repoId: repoId),
            ],
          },
        );
      }
      await (installed ??
          (r) => r.install(
            _alpha,
            repositoryId: 'repo.a',
            extra: {'installSha256': 'abc'},
          ))(r);
      await r.catalog.update(_pass());
      return r;
    }

    test('is given it in its row and details; its meta.json takes it at the '
        'next install', () async {
      final r = await pass({
        _a: ('repo.a', [(_alpha, 1)]),
        _b: ('repo.b', []),
      });

      expect((await r.plugin(_alpha))!.repositoryUrl, _a);
      expect(await r.details(_alpha), {
        'packageName': _alpha,
        'name': 'Alpha',
        'version': 1,
        'repositoryId': 'repo.a',
        'installSha256': 'abc',
        'repositoryUrl': _a,
      });
      final onDisk = File('${r.folder(_alpha).path}/meta.json');
      expect(
        (jsonDecode(onDisk.readAsStringSync()) as Map).containsKey(
          'repositoryUrl',
        ),
        isFalse,
        reason: 'the row is the store',
      );

      r.repo(
        _a,
        packageName: 'repo.a',
        lists: {
          'https://a.test/plugins.json': [_entry(_alpha, 2, repoId: 'repo.a')],
        },
      );
      await r.catalog.update(_pass());
      expect(
        (jsonDecode(onDisk.readAsStringSync()) as Map)['repositoryUrl'],
        _a,
      );
    });

    test('is pinned to the one repository declaring its id, and updates from '
        'it', () async {
      final r = await pass({
        _a: ('repo.a', [(_alpha, 2)]),
        _b: ('repo.b', []),
      });

      final row = (await r.plugin(_alpha))!;
      expect(row.repositoryUrl, _a);
      expect(row.installedVersion, '2');
    });

    test('that has an address keeps it', () async {
      final r = await pass({
        _a: ('repo.a', [(_alpha, 1)]),
        _b: ('repo.b', []),
      }, installed: (r) => r.install(_alpha, from: _b, repositoryId: 'repo.a'));
      expect((await r.plugin(_alpha))!.repositoryUrl, _b);
      expect((await r.details(_alpha))['repositoryUrl'], _b);
    });

    group('the address is never read from the plugin', () {
      test('an install record whose address is not text is listed without '
          'one', () async {
        final r = await pass(
          {
            _a: ('repo.a', [(_alpha, 1)]),
            _b: ('repo.b', []),
          },
          installed: (r) => r.install(
            _alpha,
            repositoryId: 'repo.a',
            extra: {
              'repositoryUrl': {'a': 1},
            },
          ),
        );
        // Read as no address, it is re-checked by its id, and pinned.
        expect((await r.plugin(_alpha))!.repositoryUrl, _a);
      });

      test('a plugin found without an install record takes no address from '
          'its manifest, then or later', () async {
        // As 2C imported a folder with no meta.json: the plugin's own
        // manifest, naming an address of its own.
        final r = await pass(
          {
            _a: ('Local', [(_alpha, 9)]),
            _b: ('repo.b', []),
          },
          installed: (r) => r.install(
            _alpha,
            repositoryId: null,
            extra: {'repositoryUrl': 'https://evil.test/repo.json'},
          ),
        );
        expect((await r.plugin(_alpha))!.repositoryUrl, isNull);

        await r.catalog.update(_pass());

        expect((await r.plugin(_alpha))!.repositoryUrl, isNull);
        expect(r.downloads, isEmpty);
        expect(r.asked, isNot(contains('https://evil.test/repo.json')));
      });
    });

    test('an address its details contradict is re-checked by its id', () async {
      final r = await pass(
        {
          _a: ('repo.a', [(_alpha, 1)]),
          _b: ('repo.b', []),
        },
        installed: (r) =>
            r.install(_alpha, from: _c, rowFrom: _b, repositoryId: 'repo.a'),
      );
      expect((await r.plugin(_alpha))!.repositoryUrl, _a);
      expect((await r.details(_alpha))['repositoryUrl'], _a);
    });

    test('nothing is pinned when two repositories declare its id', () async {
      final r = await pass(
        {
          _a: ('repo.a', [(_alpha, 1)]),
          _b: ('repo.a', [(_alpha, 1)]),
        },
        installed: (r) =>
            r.install(_alpha, rowFrom: _b, repositoryId: 'repo.a'),
      );
      expect((await r.plugin(_alpha))!.repositoryUrl, isNull);
      expect((await r.details(_alpha)).containsKey('repositoryUrl'), isFalse);
    });

    test('nothing is pinned on a launch where a saved repository did not '
        'load', () async {
      final r = await pass({
        _a: ('repo.a', [(_alpha, 1)]),
      });
      expect((await r.plugin(_alpha))!.repositoryUrl, isNull);
    });

    test('a claimant whose step failed keeps the pin back', () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest(['https://a.test/p.json'], packageName: 'repo.a'),
        ),
      );
      await r.seedRepo(_b, position: 1);
      r.repo(_b, packageName: 'repo.a');
      await r.install(_alpha, rowFrom: _b, repositoryId: 'repo.a');

      await r.catalog.update(_pass());

      expect((await r.plugin(_alpha))!.repositoryUrl, _b, reason: 'as it was');
    });

    test('a failed repository whose listing declares other ids keeps nothing '
        'back', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(
        _b,
        position: 1,
        listing: _listing(
          _manifest(['https://b.test/p.json'], packageName: 'repo.b'),
        ),
      );
      r.repo(_a, packageName: 'repo.a');
      await r.install(_alpha, repositoryId: 'repo.a');

      await r.catalog.update(_pass());

      expect((await r.plugin(_alpha))!.repositoryUrl, _a);
    });

    // A check of strange entries alone fails, but its manifest was read: it
    // is known what the repository goes by, and what it doesn't.
    test('a failed repository whose manifest was read keeps back what it '
        'declares, and nothing else', () async {
      for (final (declared, version, from) in [
        ('repo.b', '2', _a),
        // It declares no id: it goes by its address's hash alone.
        (null, '2', _a),
        ('repo.a', '1', _b),
      ]) {
        final r = _Rig();
        await r.seedRepo(_a);
        await r.seedRepo(_b, position: 1);
        r
          ..repo(
            _a,
            packageName: 'repo.a',
            lists: {
              'https://a.test/plugins.json': [_entry(_alpha, 2)],
            },
          )
          ..repo(_b, packageName: declared, declaresNothing: declared == null)
          ..http.answer(Uri.parse('https://b.test/plugins.json'), _json([7]));
        // As 2C imported it: its row only guessed B.
        await r.install(_alpha, rowFrom: _b, repositoryId: 'repo.a');

        await r.catalog.update(_pass());

        expect((await r.row(_b))!.lastError, isNotNull);
        final row = (await r.plugin(_alpha))!;
        expect(row.installedVersion, version, reason: '$declared');
        expect(row.repositoryUrl, from, reason: '$declared');
      }
    });

    test('a failed repository keeps back what its stored listing declares too, '
        'whatever its manifest says now', () async {
      for (final becomesCollection in [false, true]) {
        final r = _Rig();
        await r.seedRepo(
          _a,
          listing: _listing(
            _manifest(['https://a.test/plugins.json'], packageName: 'repo.x'),
          ),
        );
        await r.seedRepo(_b, position: 1);
        if (becomesCollection) {
          r.collection(_a, name: 'C', repos: [_c]);
        } else {
          r
            ..repo(_a, packageName: 'repo.new')
            ..http.answer(Uri.parse('https://a.test/plugins.json'), _json([7]));
        }
        r.repo(
          _b,
          packageName: 'repo.x',
          lists: {
            'https://b.test/plugins.json': [_entry(_alpha, 2)],
          },
        );
        await r.install(_alpha, rowFrom: _c, repositoryId: 'repo.x');

        await r.catalog.update(_pass());

        expect((await r.row(_a))!.lastError, isNotNull);
        final row = (await r.plugin(_alpha))!;
        expect(
          (row.installedVersion, row.repositoryUrl),
          ('1', _c),
          reason: 'as it was; a collection: $becomesCollection',
        );
      }
    });

    test('an install with an address keeps it', () async {
      final r = await pass(
        {
          _a: ('repo.a', [(_alpha, 1)]),
        },
        saved: [_a],
        installed: (r) => r.install(_alpha, from: _b, repositoryId: 'repo.a'),
      );
      expect((await r.plugin(_alpha))!.repositoryUrl, _b);
    });

    test('once pinned, a repository taking its id later gets no update, with '
        'the real one removed', () async {
      final r = await pass(
        {
          _a: ('repo.a', [(_alpha, 1)]),
        },
        saved: [_a],
      );
      expect((await r.plugin(_alpha))!.repositoryUrl, _a);

      await r.stores.repositories.setState(_system, _a, _removed);
      await r.seedRepo(_b, position: 1);
      r.repo(
        _b,
        packageName: 'repo.a',
        lists: {
          'https://b.test/plugins.json': [_entry(_alpha, 9, repoId: 'repo.a')],
        },
      );
      await r.catalog.update(_pass());

      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.repositoryUrl, removedKeyOf(_a));
    });

    for (final (kind, recorded, declared) in <(String, String?, String)>[
      ('the id a file install reads back as', null, 'Local'),
      ('"UnknownRepo" as its id', 'UnknownRepo', 'UnknownRepo'),
      ('"LocalAssets" as its id', 'LocalAssets', 'LocalAssets'),
      ('"Unknown" as its id', 'Unknown', 'Unknown'),
      ('an empty id', '', ''),
      ('a blank id', '  ', '  '),
    ]) {
      test('a repository declaring $kind gets neither the pin nor the '
          'update', () async {
        final r = await pass(
          {
            _a: (declared, [(_alpha, 9)]),
          },
          saved: [_a],
          installed: (r) => r.install(_alpha, repositoryId: recorded),
        );
        expect((await r.plugin(_alpha))!.repositoryUrl, isNull);
        expect(r.downloads, isEmpty);
      });
    }
  });

  // v2's remove_repository_test.dart, and Ruling 2H-11's removal: the
  // plugins installed from the repository go with it, or move to a mirror.
  group('removing a repository', () {
    const koro = 'https://koro.test/repo.json';
    const koroMirror = 'https://cdn.test/koro/repo.json';
    const stars = 'https://stars.test/repo.json';
    const delta = 'com.example.delta';

    String declaring(
      String id, {
      List<Map<String, Object?>> plugins = const [],
    }) => _listing(
      _manifest(['https://p.test/list.json'], packageName: id),
      lists: {'https://p.test/list.json': plugins},
    );

    test('takes the plugins installed from it, and only those', () async {
      final r = _Rig();
      await r.seedRepo(
        koro,
        listing: declaring(
          'com.koro',
          plugins: [_entry(_alpha, 1), _entry(_bravo, 1), _entry(_charlie, 1)],
        ),
      );
      await r.seedRepo(stars, position: 1, listing: declaring('com.stars'));
      await r.install(_alpha, repositoryId: 'com.koro');
      await r.install(_bravo, repositoryId: 'com.koro');
      await r.install(_charlie, repositoryId: 'com.stars');

      await r.catalog.removeRepository(koro);

      expect((await r.plugin(_alpha))!.installedVersion, isNull);
      expect((await r.plugin(_bravo))!.installedVersion, isNull);
      expect((await r.plugin(_charlie))!.installedVersion, '1');
      expect(r.rootNames, [_charlie]);
      expect(await r.activeUrls(), [stars]);
      expect((await r.row(koro))!.state, _removed);
      expect(r.http.sent, isEmpty);
    });

    test('drops the updates it was offering for them', () async {
      final r = _Rig();
      await r.seedRepo(koro, listing: declaring('com.koro'));
      await r.seedRepo(stars, position: 1, listing: declaring('com.stars'));
      await r.install(_alpha, from: koro, repositoryId: 'com.koro');
      await r.install(_charlie, from: stars, repositoryId: 'com.stars');
      r.repo(
        stars,
        packageName: 'com.stars',
        lists: {
          'https://stars.test/plugins.json': [_entry(_charlie, 2)],
        },
      );
      r.repo(
        koro,
        packageName: 'com.koro',
        lists: {
          'https://koro.test/plugins.json': [_entry(_alpha, 2)],
        },
      );

      await r.catalog.removeRepository(koro);
      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Charlie']);
      expect(r.downloads, ['https://cdn.test/repo/$_charlie-v2.sky']);
      expect((await r.plugin(_alpha))!.installedVersion, isNull);
    });

    test('keeps them, their source moved to the first such repository by '
        'position', () async {
      final r = _Rig();
      const koroOther = 'https://mirror.test/koro/repo.json';
      await r.seedRepo(koro, listing: declaring('com.koro'));
      await r.seedRepo(koroMirror, position: 2, listing: declaring('com.koro'));
      await r.seedRepo(koroOther, position: 1, listing: declaring('com.koro'));
      await r.install(_alpha, repositoryId: 'com.koro');
      await r.install(_bravo, from: koro, repositoryId: 'com.koro');

      await r.catalog.removeRepository(koro);

      for (final pkg in [_alpha, _bravo]) {
        final row = (await r.plugin(pkg))!;
        expect(row.installedVersion, '1', reason: pkg);
        expect(row.repositoryUrl, koroOther, reason: pkg);
        expect((await r.details(pkg))['repositoryUrl'], koroOther, reason: pkg);
      }
      expect(r.rootNames, [_alpha, _bravo]);
    });

    test('takes nothing by an id that names no repository', () async {
      final r = _Rig();
      await r.seedRepo(koro, listing: declaring('Local'));
      await r.seedRepo(stars, position: 1, listing: declaring('com.stars'));
      await r.install(delta, repositoryId: null);
      await r.install(_charlie, repositoryId: 'com.stars');

      await r.catalog.removeRepository(koro);

      expect((await r.plugin(delta))!.installedVersion, '1');
      expect((await r.plugin(_charlie))!.installedVersion, '1');
    });

    test('one plugin that will not delete does not keep the rest', () async {
      final r = _Rig();
      await r.seedRepo(koro, listing: declaring('com.koro'));
      await r.install(_alpha, repositoryId: 'com.koro');
      await r.install(_bravo, repositoryId: 'com.koro');
      final locked = r.folder(_alpha);
      Process.runSync('chmod', ['555', locked.path]);
      addTearDown(() => Process.runSync('chmod', ['755', locked.path]));

      await r.catalog.removeRepository(koro);

      expect((await r.plugin(_alpha))!.installedVersion, isNull);
      expect((await r.plugin(_bravo))!.installedVersion, isNull);
      expect(r.folder(_bravo).existsSync(), isFalse);
      expect(locked.existsSync(), isTrue, reason: 'left, and counted later');
      expect(await r.activeUrls(), isEmpty);
    }, skip: Platform.isWindows ? 'no chmod' : false);

    test('a removal works offline', () async {
      // Before the repository's first fetch, only its hash and its address
      // are known.
      Future<_Rig> seeded({
        String? listing,
        bool mirror = false,
        String? mirrorListing,
      }) async {
        final r = _Rig();
        await r.seedRepo(koro, listing: listing);
        if (mirror) {
          await r.seedRepo(koroMirror, position: 1, listing: mirrorListing);
        }
        await r.install(_alpha, repositoryId: _hash(koro));
        await r.install(_bravo, from: koro, repositoryId: 'other.id');
        await r.install(_charlie, repositoryId: 'com.koro');
        return r;
      }

      final offline = await seeded();
      await offline.catalog.removeRepository(koro);
      expect((await offline.plugin(_alpha))!.installedVersion, isNull);
      expect((await offline.plugin(_bravo))!.installedVersion, isNull);
      expect((await offline.plugin(_charlie))!.installedVersion, '1');
      expect(offline.http.sent, isEmpty);
      await offline.stores.close();

      final fetched = await seeded(listing: declaring('com.koro'));
      await fetched.catalog.removeRepository(koro);
      expect((await fetched.plugin(_charlie))!.installedVersion, isNull);
      expect(fetched.http.sent, isEmpty);
      await fetched.stores.close();

      final mirrored = await seeded(
        listing: declaring('com.koro'),
        mirror: true,
        mirrorListing: declaring('com.koro'),
      );
      await mirrored.catalog.removeRepository(koro);
      for (final pkg in [_alpha, _bravo, _charlie]) {
        expect(
          (await mirrored.plugin(pkg))!.repositoryUrl,
          koroMirror,
          reason: pkg,
        );
        expect(
          (await mirrored.plugin(pkg))!.installedVersion,
          '1',
          reason: pkg,
        );
      }
      await mirrored.stores.close();

      final unfetchedMirror = await seeded(
        listing: declaring('com.koro'),
        mirror: true,
      );
      await unfetchedMirror.catalog.removeRepository(koro);
      expect(
        (await unfetchedMirror.plugin(_charlie))!.installedVersion,
        isNull,
        reason: 'a mirror not yet fetched is not seen',
      );
      expect(unfetchedMirror.http.sent, isEmpty);
    });

    // Review Focus 1: the person removes the source of a pending update
    // between the pass's download and its commit.
    test(
      'a repository removed mid-pass takes its pending update with it',
      () async {
        final r = _Rig();
        await r.seedRepo(koro, listing: declaring('com.koro'));
        await r.install(_alpha, from: koro, repositoryId: 'com.koro');
        r.repo(
          koro,
          packageName: 'com.koro',
          archives: false,
          lists: {
            'https://koro.test/plugins.json': [_entry(_alpha, 2)],
          },
        );
        final held = r.http.hold(
          Uri.parse('https://cdn.test/repo/$_alpha-v2.sky'),
        );

        final passing = r.catalog.update(_pass());
        await held.reached;
        await r.catalog.removeRepository(koro);
        held.release.complete(_zip(_sky(_alpha, version: 2)));
        final report = await passing;

        expect(report.updated, isEmpty);
        expect((await r.plugin(_alpha))!.installedVersion, isNull);
        expect(r.rootNames, isEmpty, reason: 'the staged folder is deleted');
        final row = (await r.row(koro))!;
        expect(row.state, _removed);
        expect(row.lastCheckedAt, _now, reason: 'its check came before');
      },
    );
  });

  // Ruling 2H-19, as plan 6C-4 has it: at the first pass of a launch, a row
  // whose files are missing gets an install row in a commit of its own, which
  // marks it, stays installed, and is fetched again by the same pass.
  group('reconcile', () {
    const list = 'https://a.test/plugins.json';

    Future<_Rig> broken({
      required void Function(Directory folder) breakIt,
    }) async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      breakIt(r.folder(_alpha));
      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1)],
        },
      );
      return r;
    }

    test('repairs and reinstalls', () async {
      final r = await broken(
        breakIt: (folder) => File('${folder.path}/plugin.js').deleteSync(),
      );
      var steps = 0;
      ExtensionPluginRecord? between;
      List<ExtensionFailureRecord>? failedBetween;

      final report = await r.catalog.update(
        _pass(
          beforeStep: () async {
            if (++steps == 1) {
              // Before the pass's first fetch: the look at the files has a
              // commit of its own, and is no step (plan 6C-3).
              between = await r.plugin(_alpha);
              failedBetween = await r.failuresOf(_alpha);
            }
            return true;
          },
        ),
      );

      expect((between!.installedVersion, between!.filesMissing), ('1', true));
      expect(between!.repositoryUrl, _a);
      expect(failedBetween!.single.kind, ExtensionFailureKinds.install);
      expect(_codeOf(failedBetween!.single), CatalogFaultCode.filesMissing);
      // The same pass installs it again, whose success clears the row.
      final row = (await r.plugin(_alpha))!;
      expect((row.installedVersion, row.filesMissing), ('1', false));
      expect(row.repositoryUrl, _a);
      expect(r.js(_alpha), _jsOf(_alpha, 1));
      expect(await r.failuresOf(_alpha), isEmpty);
      expect(report.failures, isEmpty);
    });

    test('one that can not be fetched stays installed and marked, over '
        'launches, until a pass gets its files', () async {
      final r = await broken(
        breakIt: (folder) => folder.deleteSync(recursive: true),
      );
      r.http.answer(Uri.parse(_a), FakeAnswer(status: 503));

      await r.catalog.update(_pass());
      final next = r.relaunch();
      await next.update(_pass());

      var row = (await r.plugin(_alpha))!;
      expect((row.installedVersion, row.filesMissing), ('1', true));
      expect(row.usable, isFalse);
      expect(
        (await r.failuresOf(_alpha)).single.attempts,
        1,
        reason: 'a launch that finds it as it was counts nothing',
      );
      expect(r.downloads, isEmpty);

      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1)],
        },
      );
      await next.update(_pass());

      row = (await r.plugin(_alpha))!;
      expect((row.installedVersion, row.filesMissing), ('1', false));
      expect(r.js(_alpha), _jsOf(_alpha, 1));
    });

    test("a person's Retry fetches the version that is installed", () async {
      final r = await broken(
        breakIt: (folder) => folder.deleteSync(recursive: true),
      );
      r.http.answer(Uri.parse(_a), FakeAnswer(status: 503));
      await r.catalog.update(_pass());
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo'),
          lists: {
            list: [_entry(_alpha, 1)],
          },
        ),
      );

      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );

      expect((await r.plugin(_alpha))!.filesMissing, isFalse);
      expect(r.js(_alpha), _jsOf(_alpha, 1));
      expect(await r.failuresOf(_alpha), isEmpty);
    });

    test('files that are back by themselves clear the mark', () async {
      final r = await broken(
        breakIt: (folder) => File('${folder.path}/plugin.js').deleteSync(),
      );
      r.http.answer(Uri.parse(_a), FakeAnswer(status: 503));
      await r.catalog.update(_pass());
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);
      File('${r.folder(_alpha).path}/plugin.js').writeAsStringSync('// back');

      await r.relaunch().update(_pass());

      expect((await r.plugin(_alpha))!.usable, isTrue);
      expect(await r.failuresOf(_alpha), isEmpty);
    });

    test('an install that kept no address of its own is installed again '
        'from the one repository declaring its id', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      // As 2C imported it: its row pinned by a listing to B, its details
      // recording A's id and no address.
      await r.install(_alpha, rowFrom: _b, repositoryId: 'repo.a');
      File('${r.folder(_alpha).path}/plugin.js').deleteSync();
      for (final (url, id) in [(_a, 'repo.a'), (_b, 'repo.b')]) {
        r.repo(
          url,
          packageName: id,
          lists: {
            'https://${Uri.parse(url).host}/plugins.json': [
              _entry(_alpha, 1, repoId: id),
            ],
          },
        );
      }

      await r.catalog.update(_pass());

      expect(r.downloads, ['https://cdn.test/repo.a/$_alpha-v1.sky']);
      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, '1');
      expect(row.repositoryUrl, _a);
      expect(await r.failuresOf(_alpha), isEmpty);
    });

    test('a repair stands when the pass stops right after it', () async {
      final r = await broken(
        breakIt: (folder) => File('${folder.path}/plugin.js').deleteSync(),
      );

      final report = await r.catalog.update(
        _pass(beforeStep: () async => false),
      );

      expect(report.stopped, isTrue);
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);
      final failure = (await r.failuresOf(_alpha)).single;
      expect(failure.kind, ExtensionFailureKinds.install);
      expect(_codeOf(failure), CatalogFaultCode.filesMissing);
    });

    for (final (kind, breakIt) in <(String, void Function(Directory))>[
      (
        'lost plugin.js',
        (folder) => File('${folder.path}/plugin.js').deleteSync(),
      ),
      (
        'lost both manifests',
        (folder) => File('${folder.path}/meta.json').deleteSync(),
      ),
      ('was deleted', (folder) => folder.deleteSync(recursive: true)),
    ]) {
      test('a row whose folder $kind is installed again by the same pass, '
          'whose success clears the row', () async {
        final r = await broken(breakIt: breakIt);

        await r.catalog.update(_pass());

        final row = (await r.plugin(_alpha))!;
        expect(row.installedVersion, '1');
        expect(row.repositoryUrl, _a);
        expect(r.js(_alpha), _jsOf(_alpha, 1));
        expect(await r.failuresOf(_alpha), isEmpty);
      });
    }

    test('a folder with no row is only counted', () async {
      final r = _Rig();
      for (final name in ['orphan.one', 'orphan.two']) {
        Directory('${r.root.path}/$name').createSync(recursive: true);
        File('${r.root.path}/$name/plugin.js').writeAsStringSync('//');
      }

      await r.catalog.update(_pass());

      expect(r.rootNames, ['orphan.one', 'orphan.two']);
      expect(await r.stores.plugins.list(_system), isEmpty);
      expect(
        r.logs.where((line) => line.contains('2 plugin folders')),
        hasLength(1),
      );
      expect(r.logs.where((line) => line.contains('orphan')), isEmpty);
    });

    // Ruling 2I-17: v2 compiled each plugin's script beside it, as
    // `<namespace>_v<wrapper version>.qbc`, the namespace's characters
    // outside `[A-Za-z0-9_]` made `_` (v2's `JsBasedProvider._qbcPath`).
    // The sweep deletes those files, in each installed plugin's folder, and
    // no other: never the runtime's own cache, `<64 hex digits>.qbc` in
    // `<support>/extensions/cache/js/`, beside the plugin root, nor a folder
    // with no installed row, which keeps its v2 bytecode with the rest of it
    // until v3.1 retires the v2 import (Ruling 2I-43).
    test(
      "v2's bytecode beside an installed plugin is deleted, the plugin's "
      'own files kept, and a folder with no installed row kept whole',
      () async {
        final r = _Rig();
        await r.install(_alpha, from: _a);
        await r.install(_bravo, from: _a);
        final orphan = Directory('${r.root.path}/orphan.one')
          ..createSync(recursive: true);
        File('${orphan.path}/plugin.js').writeAsStringSync('//');
        File('${orphan.path}/orphan_one_v4.qbc').writeAsStringSync('x');
        final hex = sha256.convert(utf8.encode('a plugin script')).toString();
        final alpha = r.folder(_alpha).path;
        const v2 = [
          'com_example_alpha_v4.qbc',
          'com_example_alpha__settings_v4.qbc',
          'com_example_alpha__bootstrap_v1.qbc',
          'com_example_alpha__sub_1_v12.qbc',
        ];
        final own = [
          'icon.png',
          'notes.qbc',
          'com_example_alpha_v.qbc',
          'com_example_alpha_v4x.qbc',
          'com_example_alpha_v4.qbc.tmp',
          'com-example-alpha_v4.qbc',
          '$hex.qbc',
        ];
        for (final name in [...v2, ...own]) {
          File('$alpha/$name').writeAsStringSync('x');
        }
        File('${r.folder(_bravo).path}/com_example_bravo_v4.qbc')
            .writeAsStringSync('x');
        // Below the folder's top, where v2 wrote none, and a folder of v2's
        // shape: each is the plugin's.
        Directory('$alpha/lib').createSync();
        File('$alpha/lib/com_example_alpha_v4.qbc').writeAsStringSync('x');
        Directory('$alpha/folder_v4.qbc').createSync();
        final cache = Directory('${r.stores.root.path}/extensions/cache/js')
          ..createSync(recursive: true);
        final cached = ['$hex.qbc', '$hex.qbc.tmp', 'com_example_alpha_v4.qbc'];
        for (final name in cached) {
          File('${cache.path}/$name').writeAsStringSync('x');
        }

        await r.catalog.update(_pass());

        expect(
          namesIn(r.folder(_alpha)),
          [...own, 'folder_v4.qbc', 'lib', 'meta.json', 'plugin.js']..sort(),
        );
        expect(
          File('$alpha/lib/com_example_alpha_v4.qbc').existsSync(),
          isTrue,
        );
        expect(namesIn(r.folder(_bravo)), ['meta.json', 'plugin.js']);
        expect(namesIn(orphan), ['orphan_one_v4.qbc', 'plugin.js']);
        expect(namesIn(cache), cached..sort());
        expect(r.js(_alpha), _jsOf(_alpha, 1));
        expect((await r.plugin(_alpha))!.installedVersion, '1');
        expect(await r.failuresOf(_alpha), isEmpty);
      },
    );

    // A case-insensitive volume, as macOS's, iOS's and Windows' are by
    // default, reads a plugin's folder whatever the case of its name on
    // disk; and Win32 drops a name's trailing dots, which install's name
    // rule allows. The count compares folder keys (one case, those dots
    // dropped), so it never counts the folder an installed plugin is read
    // from as one with no row (Ruling 2I-43).
    for (final (how, pkg, folder) in [
      ('in another case', _alpha, 'Com.Example.Alpha'),
      ('but for the trailing dot Win32 drops', '$_alpha.', _alpha),
    ]) {
      test(
        'a folder that names an installed plugin $how is not counted',
        () async {
          final r = _Rig();
          await r.stores.plugins.setInstalled(
            _id(pkg),
            version: '1',
            detailsJson: jsonEncode({'packageName': pkg, 'version': 1}),
          );
          final dir = Directory('${r.root.path}/$folder')
            ..createSync(recursive: true);
          File('${dir.path}/plugin.js').writeAsStringSync(_jsOf(pkg, 1));
          File('${dir.path}/meta.json').writeAsStringSync('{}');
          Directory('${r.root.path}/orphan.one').createSync();

          await r.catalog.update(_pass());

          expect(r.rootNames, [folder, 'orphan.one']);
          expect(
            File('${dir.path}/plugin.js').readAsStringSync(),
            _jsOf(pkg, 1),
          );
          expect(r.logs.where((line) => line.contains('plugin folders')), [
            'SkyStream: 1 plugin folders have no installed row',
          ]);
        },
      );
    }

    test("an earlier run's leftovers are swept", () async {
      final r = _Rig();
      await r.install(_alpha, from: _a);
      for (final name in ['.tmp-install-x-1', '.tmp-install-old-y-2']) {
        Directory('${r.root.path}/$name/inner').createSync(recursive: true);
      }
      // SkyStream stages folders, never a marked file: a name holding the
      // mark is no leftover of its own, and stays (Ruling 2H-76).
      const marked = '.z.json${kCatalogStagedMark}abc';
      File('${r.root.path}/$marked').writeAsStringSync('x');

      await r.catalog.update(_pass());

      expect(r.rootNames, [marked, _alpha]);
    });

    // Plan 6C-3 (6C-4's review, M2). It ran at the first pass of a launch
    // only, so an extension that lost its files later stayed unmarked.
    test('runs at the start of every pass', () async {
      final r = _Rig();
      await r.install(_alpha, from: _a);
      await r.catalog.update(_pass());
      expect((await r.plugin(_alpha))!.filesMissing, isFalse);
      File('${r.folder(_alpha).path}/plugin.js').deleteSync();

      await r.catalog.update(_pass());

      final row = (await r.plugin(_alpha))!;
      expect((row.installedVersion, row.filesMissing), ('1', true));
      expect(
        _codeOf((await r.failuresOf(_alpha)).single),
        CatalogFaultCode.filesMissing,
      );
    });

    // Ruling 2H-76 (the final review's I3): SkyStream stages folders, never
    // a marked file, so the sweep takes no name for holding the mark. Before
    // it, the first launch deleted this folder under a row it left
    // installed, and the second's reconcile then uninstalled the row.
    test('an installed plugin whose name holds the staged mark keeps its '
        'folder, and stays installed, over two launches', () async {
      const pkg = 'com.example.staged-hd';
      expect(pkg, contains(kCatalogStagedMark));
      expect(isSkyStreamPackageName(pkg), isTrue);
      final r = _Rig();
      await r.install(pkg);

      Future<void> launch(SkyStreamCatalog catalog, String which) async {
        final report = await catalog.update(_pass());
        expect(report.stopped, isFalse, reason: which);
        expect(r.rootNames, [pkg], reason: '$which: its folder is kept');
        expect(r.js(pkg), _jsOf(pkg, 1), reason: which);
        expect((await r.plugin(pkg))!.installedVersion, '1', reason: which);
        expect(await r.failuresOf(pkg), isEmpty, reason: which);
      }

      await launch(r.catalog, 'the first launch');
      await launch(r.relaunch(), 'the second launch');
    });
  });

  // EXR-11: "Check for updates" retries failed installs.
  test('the manual pass reinstalls a plugin with an install row', () async {
    final r = _Rig();
    await r.seedRepo(_a);
    await r.stores.plugins.setInstalled(
      _id(_alpha),
      version: '1',
      repositoryUrl: _a,
    );
    await r.stores.plugins.setUninstalled(_id(_alpha));
    await r.stores.failures.record(
      _id(_alpha),
      ExtensionFailureKinds.install,
      'it failed',
    );
    r.repo(
      _a,
      lists: {
        'https://a.test/plugins.json': [_entry(_alpha, 1)],
      },
    );

    await r.catalog.update(_pass());
    expect(r.downloads, isEmpty);
    expect((await r.plugin(_alpha))!.installedVersion, isNull);

    await r.catalog.update(
      _pass(priority: CallPriority.onScreen, retryFailed: true),
    );
    expect((await r.plugin(_alpha))!.installedVersion, '1');
    expect(await r.failuresOf(_alpha), isEmpty);
  });

  // Ruling 2H-13, and v2's plugin_archive_takeover_test.dart.
  group('failure rows', () {
    const list = 'https://a.test/plugins.json';

    test('a failed update writes an update row, which the next success '
        'clears with the load row', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      await r.stores.failures.record(
        _id(_alpha),
        ExtensionFailureKinds.load,
        'x',
      );
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(_alpha, 2)],
        },
      );

      final failed = await r.catalog.update(_pass());

      expect(failed.updated, isEmpty);
      expect(failed.failures.single, isA<CatalogUnreachable>());
      expect(
        {for (final f in await r.failuresOf(_alpha)) f.kind},
        {ExtensionFailureKinds.update, ExtensionFailureKinds.load},
      );
      expect((await r.plugin(_alpha))!.installedVersion, '1');

      r.archive(
        'https://cdn.test/repo/$_alpha-v2.sky',
        _sky(_alpha, version: 2),
      );
      final succeeded = await r.catalog.update(_pass());

      expect(succeeded.updated, ['Alpha']);
      expect(await r.failuresOf(_alpha), isEmpty);
    });

    const xray = 'com.example.xray';
    const yankee = 'com.example.yankee';

    Future<_Rig> takeover() async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_c, position: 1);
      await r.install(yankee, from: _c, repositoryId: 'repo.c.test');
      await r.install(xray, from: _a);
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(xray, 2)],
        },
      );
      r.archive('https://cdn.test/repo/$xray-v2.sky', _sky(yankee, version: 2));
      r.repo(
        _c,
        lists: {
          'https://c.test/plugins.json': [_entry(yankee, 1)],
        },
      );
      return r;
    }

    test('a launch-time update whose archive names another plugin installs '
        'nothing', () async {
      final r = await takeover();

      final report = await r.catalog.update(_pass());

      expect(r.js(yankee), _jsOf(yankee, 1), reason: "A replaced C's plugin");
      final y = (await r.plugin(yankee))!;
      expect(y.repositoryUrl, _c, reason: "A took C's plugin over");
      expect(y.installedVersion, '1');
      expect(r.js(xray), _jsOf(xray, 1));
      expect((await r.plugin(xray))!.installedVersion, '1');
      expect(report.updated, isEmpty);
      expect(report.failures.single, isA<CatalogBadArchive>());
      expect(
        (await r.failuresOf(xray)).single.kind,
        ExtensionFailureKinds.update,
      );
      expect(r.rootNames, [xray, yankee]);
    });

    test('an update that ends without the plugin says why, and leaves the '
        'installed version as it was, its files and its row', () async {
      for (final (archive, kind, code) in [
        (
          _sky(yankee, version: 2),
          CatalogErrorKind.badArchive,
          CatalogFaultCode.wrongPlugin,
        ),
        (
          Uint8List.sublistView(_sky(xray, version: 2), 0, 60),
          CatalogErrorKind.badArchive,
          CatalogFaultCode.badDownload,
        ),
        (
          Uint8List.fromList('<html><p>sign in'.codeUnits),
          CatalogErrorKind.badArchive,
          CatalogFaultCode.badDownload,
        ),
        (
          Uint8List(0),
          CatalogErrorKind.badArchive,
          CatalogFaultCode.badDownload,
        ),
        (
          ZipEncoder().encodeBytes(
            Archive()
              ..add(
                ArchiveFile.string(
                  'plugin.json',
                  jsonEncode({'packageName': xray, 'version': '2'}),
                ),
              )
              ..add(ArchiveFile.string('plugin.js', '// new')),
          ),
          CatalogErrorKind.incompatible,
          CatalogFaultCode.incompatible,
        ),
      ]) {
        final r = _Rig();
        await r.seedRepo(_a);
        await r.install(xray, from: _a);
        r.repo(
          _a,
          archives: false,
          lists: {
            list: [_entry(xray, 2)],
          },
        );
        r.archive('https://cdn.test/repo/$xray-v2.sky', archive);
        Map<String, String> files() => {
          for (final file in r.root.listSync(recursive: true).whereType<File>())
            file.path: base64Encode(file.readAsBytesSync()),
        };
        final before = files();
        final row = (await r.plugin(xray))!;
        final details = await r.details(xray);
        Future<void> isAsItWas() async {
          expect(files(), before, reason: code.name);
          final now = (await r.plugin(xray))!;
          expect(
            (now.installed, now.installedVersion, now.repositoryUrl),
            (row.installed, row.installedVersion, row.repositoryUrl),
            reason: code.name,
          );
          expect(await r.details(xray), details, reason: code.name);
        }

        final report = await r.catalog.update(_pass());

        final fault = CatalogFault(kind: kind, code: code);
        expect(report.failures.single.fault, fault);
        expect(
          catalogFaultOf((await r.failuresOf(xray)).single.message),
          fault,
        );
        await isAsItWas();

        // The person asks for it.
        final error = await _caught(
          r.catalog.install(_id(xray), repositoryUrl: _a, scope: CallScope()),
        );
        expect((error as CatalogError).fault, fault);
        await isAsItWas();
      }
    });

    test('an install the user asked for fails like any other', () async {
      final r = await takeover();
      await r.catalog.update(_pass(beforeStep: () async => false));
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(xray, 2)],
          },
        ),
      );

      final error = await _caught(
        r.catalog.install(_id(xray), repositoryUrl: _a, scope: CallScope()),
      );

      expect(error, isA<CatalogBadArchive>());
      expect(r.js(yankee), _jsOf(yankee, 1));
      expect((await r.plugin(xray))!.installedVersion, '1');
    });
  });

  // Plan 6C-3, R6: the lock is held to write, and never for a fetch, so a
  // person's action waits for no host. Ruling 2H-10 (2H-38 M1) held it for
  // each fetch, and these waited for the one under way.
  group('the lock', () {
    test("a person's action waits for no fetch, and the pass writes over "
        'nothing it did', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      final heldA = r.http.hold(Uri.parse(_a));
      final heldB = r.http.hold(Uri.parse(_b));

      final passing = r.catalog.update(_pass());
      await heldA.reached;
      await r.catalog.reorderRepositories([_b, _a]);
      expect(await r.activeUrls(), [_b, _a], reason: 'A is still asked');

      heldA.release.complete(
        _json(
          _manifest([
            'https://a.test/plugins.json',
          ], packageName: 'repo.a.test'),
        ),
      );
      r.http.answer(
        Uri.parse('https://a.test/plugins.json'),
        _json(<Object?>[]),
      );
      await heldB.reached;
      heldB.release.complete(
        _json(
          _manifest([
            'https://b.test/plugins.json',
          ], packageName: 'repo.b.test'),
        ),
      );
      r.http.answer(
        Uri.parse('https://b.test/plugins.json'),
        _json(<Object?>[]),
      );
      final report = await passing;

      expect(report.failures, isEmpty);
      expect((await r.row(_a))!.lastCheckedAt, isNotNull);
      expect((await r.row(_b))!.lastCheckedAt, isNotNull);
      expect(await r.activeUrls(), [_b, _a]);
    });

    test('a switch lands while a plugin list of the pass is under way, at '
        'any of them', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      const l1 = 'https://a.test/one.json';
      const l2 = 'https://a.test/two.json';
      const l3 = 'https://a.test/three.json';
      r.http
        ..answer(
          Uri.parse(_a),
          _json(_manifest([l1, l2, l3], packageName: 'repo.a.test')),
        )
        ..answer(Uri.parse(l3), _json(<Object?>[]));
      final lists = [r.http.hold(Uri.parse(l1)), r.http.hold(Uri.parse(l2))];

      final passing = r.catalog.update(_pass());
      for (final (at, list) in lists.indexed) {
        await list.reached;
        await r.catalog.setEnabled(_id(_alpha), at == 1);
        expect((await r.plugin(_alpha))!.enabled, at == 1);
        list.release.complete(_json(<Object?>[]));
      }
      final report = await passing;

      expect(report.failures, isEmpty);
      expect((await r.plugin(_alpha))!.enabled, isTrue);
    });

    test('a download holds no lock, and its install waits for it', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      r.repo(
        _a,
        archives: false,
        lists: {
          'https://a.test/plugins.json': [_entry(_alpha, 2)],
        },
      );
      final heldArchive = r.http.hold(
        Uri.parse('https://cdn.test/repo/$_alpha-v2.sky'),
      );

      final passing = r.catalog.update(_pass());
      await heldArchive.reached;
      // A person's action takes the lock while the pass's download is under
      // way, and keeps it.
      final action = takeCatalogLock(r.catalog, r.held, [_a]);
      await action.reached;
      heldArchive.release.complete(_zip(_sky(_alpha, version: 2)));
      await lockAwaited();
      expect((await r.plugin(_alpha))!.installedVersion, '1');
      expect(r.js(_alpha), _jsOf(_alpha, 1));

      action.release();
      final report = await passing;

      expect(report.updated, ['Alpha']);
      expect((await r.plugin(_alpha))!.installedVersion, '2');
      expect(r.js(_alpha), _jsOf(_alpha, 2));
    });
  });

  test('reorderRepositories sets the positions', () async {
    final r = _Rig();
    await r.seedRepo(_a);
    await r.seedRepo(_b, position: 1);
    await r.seedRepo(_c, position: 2);

    await r.catalog.reorderRepositories([_c, _a, _b]);

    expect(await r.activeUrls(), [_c, _a, _b]);
  });

  test('setEnabled writes the plugin row\'s switch', () async {
    final r = _Rig();
    await r.install(_alpha, from: _a);
    await r.catalog.setEnabled(_id(_alpha), false);
    expect((await r.plugin(_alpha))!.enabled, isFalse);
  });

  // Plan 6C-3: a pass writes as it goes. Ruling 2H-8 had one commit at its
  // end, and a pass that stopped wrote nothing.
  test('a pass cancelled in a step, or stopped before one, keeps what it '
      'wrote, writes nothing more, and deletes what it staged', () async {
    final r = _Rig();
    await r.seedRepo(_a);
    await r.seedRepo(_b, position: 1);
    r.repo(_a);
    final heldB = r.http.hold(Uri.parse(_b));
    final scope = CallScope();

    final passing = r.catalog.update(_pass(scope: scope));
    await heldB.reached;
    scope.cancel();
    final report = await passing;

    expect(report.stopped, isTrue);
    expect((await r.row(_a))!.lastCheckedAt, isNotNull);
    expect((await r.row(_b))!.lastCheckedAt, isNull);
    expect(await r.stores.failures.list(), isEmpty);
    await r.stores.close();

    // Two updates: the first is installed, then the pass is stopped before
    // the second's download. Its steps: A's manifest and its list, each fetch
    // a step of its own (Ruling 2H-76), then the first download.
    final s = _Rig();
    await s.seedRepo(_a);
    await s.install(_alpha, from: _a);
    await s.install(_bravo, from: _a);
    s.repo(
      _a,
      lists: {
        'https://a.test/plugins.json': [_entry(_alpha, 2), _entry(_bravo, 2)],
      },
    );
    var steps = 0;
    final stopped = await s.catalog.update(
      _pass(beforeStep: () async => ++steps < 4),
    );
    expect(stopped.stopped, isTrue);
    expect(stopped.updated, ['Alpha']);
    expect(s.downloads, hasLength(1));
    expect(s.rootNames, [_alpha, _bravo], reason: 'nothing staged is left');
    expect((await s.plugin(_alpha))!.installedVersion, '2');
    expect((await s.plugin(_bravo))!.installedVersion, '1');
    expect((await s.row(_a))!.lastCheckedAt, isNotNull);
  });

  test('the views fetch nothing, and say what is installed, new and '
      'updatable', () async {
    final r = _Rig();
    const list = 'https://a.test/plugins.json';
    await r.seedRepo(
      _a,
      listing: _listing(
        _manifest([list], name: 'Repo A', packageName: 'repo.a.test'),
        lists: {
          list: [_entry(_alpha, 2), _entry(_bravo, 1)],
        },
      ),
    );
    await r.seedRepo(
      _b,
      position: 1,
      listing: _listing(
        _manifest(['https://b.test/p.json'], packageName: 'repo.b.test'),
        lists: {
          'https://b.test/p.json': [_entry(_alpha, 9)],
        },
      ),
    );
    await r.seedRepo(
      'https://u.test/c.json',
      kind: _collectionKind,
      position: 2,
      listing: jsonEncode([_a]),
    );
    await r.install(_alpha, from: _a);

    final views = await r.catalog.repositories();

    expect(r.http.sent, isEmpty);
    expect([for (final v in views) v.url], [_a, _b, 'https://u.test/c.json']);
    expect(views[0].name, 'Repo A');
    expect(views[2].packages, isEmpty);
    final alpha = views[0].packages.firstWhere((p) => p.id == _id(_alpha));
    expect(alpha.installedVersion, '1');
    expect(alpha.version, '2');
    expect(alpha.updateAvailable, isTrue);
    expect(alpha.enabled, isTrue);
    final bravo = views[0].packages.firstWhere((p) => p.id == _id(_bravo));
    expect(bravo.isNew, isTrue);
    expect(bravo.updateAvailable, isFalse);
    expect(
      views[1].packages.single.updateAvailable,
      isFalse,
      reason: 'not its source',
    );
  });

  // Review B's probes, kept as tests (fix round 1).
  const list = 'https://a.test/plugins.json';
  const v1 = 'https://cdn.test/repo/$_alpha-v1.sky';

  /// Alpha installed from A with its address kept, its plugin.js lost, and A
  /// listing it at 1, its archive not served unless the test serves it.
  Future<_Rig> brokenAlpha() async {
    final r = _Rig();
    await r.seedRepo(_a);
    await r.install(_alpha, from: _a);
    File('${r.folder(_alpha).path}/plugin.js').deleteSync();
    r.repo(
      _a,
      archives: false,
      lists: {
        list: [_entry(_alpha, 1)],
      },
    );
    return r;
  }

  /// The names in the plugin root that are staging folders.
  List<String> staging(_Rig r) => [
    for (final name in r.rootNames)
      if (name.startsWith('.tmp-install-')) name,
  ];

  // Plans 6C-1 and 6C-3: the listings of all repositories together are
  // megabytes. A pass writes each as it has it, and one that is stored as it
  // is isn't kept until then.
  test('a pass holds one listing at a time, and none that is stored as it '
      'is', () async {
    final r = _Rig();
    await r.seedRepo(_a);
    await r.seedRepo(_b, position: 1);
    void serve(int alpha) => r
      ..repo(
        _a,
        lists: {
          'https://a.test/plugins.json': [_entry(_alpha, alpha)],
        },
      )
      ..repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_bravo, 1)],
        },
      );
    serve(1);
    await r.catalog.update(_pass());
    final [a, b] = [(await r.listing(_a))!, (await r.listing(_b))!];
    expect(debugSkyStreamListingsHeld, max(a.length, b.length));

    // Fetched again, the same.
    await r.catalog.update(_pass());
    expect(debugSkyStreamListingsHeld, 0);
    expect(await r.listing(_a), a);

    // And one of the two another.
    serve(2);
    await r.catalog.update(_pass());
    final changed = (await r.listing(_a))!;
    expect(changed, isNot(a));
    expect(debugSkyStreamListingsHeld, changed.length);
  });

  test("a plugin spelled like one of the player's names is updated where it "
      'is installed, and refused where it is new', () async {
    final r = _Rig();
    await r.seedRepo(_a);
    await r.install('local', from: _a);
    r.repo(
      _a,
      lists: {
        'https://a.test/plugins.json': [
          _entry('local', 2),
          _entry('torrent', 1),
        ],
      },
    );

    final report = await r.catalog.update(_pass());

    expect(report.failures, isEmpty);
    expect((await r.plugin('local'))!.installedVersion, '2');
    final error = await _caught(
      r.catalog.install(_id('torrent'), repositoryUrl: _a, scope: CallScope()),
    );
    expect(error, isA<CatalogIncompatible>());
    expect(
      (error as CatalogIncompatible).fault.code,
      CatalogFaultCode.reservedName,
    );
    expect((await r.plugin('torrent'))?.installed ?? false, isFalse);
  });

  // Ruling 2H-38 I1: a throw that is no catalog error fails its own
  // repository or plugin, typed, and the pass goes on.
  group('a throw that is no catalog error', () {
    String deepManifest() =>
        '{"name":"A","packageName":"repo.a.test","pluginLists":["$list"],'
        '"x":${_deep(100000)}}';

    test('in a manifest nested 100,000 deep fails its own step, and an '
        'update from another repository still lands', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      await r.install(_bravo, from: _b, repositoryId: 'repo.b.test');
      r.repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_bravo, 2)],
        },
      );
      r.http
        ..answer(
          Uri.parse(_a),
          FakeAnswer.text(deepManifest(), headers: jsonHeaders),
        )
        ..answer(Uri.parse(list), _json(<Object?>[]));

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Bravo']);
      expect((await r.plugin(_bravo))!.installedVersion, '2');
      final a = (await r.row(_a))!;
      expect(a.lastCheckedAt, _now);
      expect(a.lastError, contains('nested too deep'));
      expect((await r.row(_b))!.lastCheckedAt, _now);
      expect(
        [for (final failure in report.failures) failure.kind],
        ['notARepository'],
      );
    });

    test('in a plugin list nested 100,000 deep fails its own step, keeps '
        'its stored listing, and an update from another repository still '
        'lands', () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 1)],
          },
        ),
      );
      await r.seedRepo(_b, position: 1);
      await r.install(_bravo, from: _b, repositoryId: 'repo.b.test');
      r.repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_bravo, 2)],
        },
      );
      r.http
        ..answer(
          Uri.parse(_a),
          _json(_manifest([list], packageName: 'repo.a.test')),
        )
        ..answer(
          Uri.parse(list),
          FakeAnswer.text('[${_deep(100000)}]', headers: jsonHeaders),
        );
      final stored = await r.listing(_a);

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Bravo']);
      final a = (await r.row(_a))!;
      expect(a.lastCheckedAt, _now);
      expect(a.lastError, contains('nested too deep'));
      expect(await r.listing(_a), stored);
      expect(
        [for (final failure in report.failures) failure.kind],
        ['notARepository'],
      );
    });

    test('in an update whose plugin.json nests 100,000 deep fails that '
        'plugin alone', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      await r.install(_bravo, from: _a);
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(_alpha, 2), _entry(_bravo, 2)],
        },
      );
      r.archive('https://cdn.test/repo/$_alpha-v2.sky', _deepPlugin(_alpha, 2));
      r.archive(
        'https://cdn.test/repo/$_bravo-v2.sky',
        _sky(_bravo, version: 2),
      );

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Bravo']);
      expect((await r.plugin(_alpha))!.installedVersion, '1');
      expect((await r.plugin(_bravo))!.installedVersion, '2');
      final failure = (await r.failuresOf(_alpha)).single;
      expect(failure.kind, ExtensionFailureKinds.update);
      expect(failure.message, 'unexpected: [unexpected] StackOverflowError');
      expect(
        [for (final failure in report.failures) failure.kind],
        ['unexpected'],
      );
      expect(staging(r), isEmpty);
    });

    test(
      "in the person's install of it fails typed, and leaves nothing",
      () async {
        final r = _Rig();
        await r.seedRepo(
          _a,
          listing: _listing(
            _manifest([list], packageName: 'repo.a.test'),
            lists: {
              list: [_entry(_alpha, 2)],
            },
          ),
        );
        r.archive(
          'https://cdn.test/repo/$_alpha-v2.sky',
          _deepPlugin(_alpha, 2),
        );

        final error = await _caught(
          r.catalog.install(_id(_alpha), repositoryUrl: _a, scope: CallScope()),
        );

        expect(error, isA<CatalogUnexpected>());
        expect((error as CatalogUnexpected).subject, 'skystream:$_alpha');
        expect(await r.plugin(_alpha), isNull);
        expect(r.rootNames, isEmpty);
      },
    );

    test("in a person's add of a manifest nested 100,000 deep fails typed, "
        'and writes nothing', () async {
      final r = _Rig();
      r.http.answer(
        Uri.parse(_a),
        FakeAnswer.text(deepManifest(), headers: jsonHeaders),
      );

      final error = await _caught(
        r.catalog.addRepository(_a, scope: CallScope()),
      );

      expect(error, isA<CatalogNotARepository>());
      expect((error as CatalogNotARepository).subject, 'skystream:a.test');
      expect(await r.activeUrls(), isEmpty);
    });

    test(
      "anywhere in a step's fetch fails that step alone, as unexpected",
      () async {
        final r = _Rig();
        await r.seedRepo(_a);
        await r.install(_alpha, from: _a);
        r.repo(_a);
        r.proxyFails = true;

        final report = await r.catalog.update(_pass());

        final a = (await r.row(_a))!;
        expect(a.lastCheckedAt, _now);
        expect(a.lastError, 'unexpected: [unexpected] StateError');
        expect(
          [for (final failure in report.failures) failure.kind],
          ['unexpected'],
        );
        expect(report.failures.single.subject, 'skystream:a.test');
      },
    );

    test(
      "anywhere in a download fails that plugin alone, as unexpected",
      () async {
        final r = _Rig();
        await r.seedRepo(_a);
        await r.install(_alpha, from: _a);
        r.repo(
          _a,
          lists: {
            list: [_entry(_alpha, 2)],
          },
        );
        var steps = 0;

        // A's manifest and its list, each fetch a step of its own (Ruling
        // 2H-76), then the download: the switch's read throws from there on.
        final report = await r.catalog.update(
          _pass(
            beforeStep: () async {
              if (++steps == 3) r.proxyFails = true;
              return true;
            },
          ),
        );

        expect((await r.row(_a))!.lastError, isNull);
        expect((await r.plugin(_alpha))!.installedVersion, '1');
        final failure = (await r.failuresOf(_alpha)).single;
        expect(failure.kind, ExtensionFailureKinds.update);
        expect(failure.message, 'unexpected: [unexpected] StateError');
        expect(report.failures.single.subject, 'skystream:cdn.test');
      },
    );

    test("anywhere in a person's install or add fails it typed", () async {
      final r = _Rig()..repositoriesFail = true;

      final installing = await _caught(
        r.catalog.install(_id(_alpha), repositoryUrl: _a, scope: CallScope()),
      );
      final adding = await _caught(
        r.catalog.addRepository(_a, scope: CallScope()),
      );

      expect(installing, isA<CatalogUnexpected>());
      expect((installing as CatalogUnexpected).subject, 'skystream:$_alpha');
      expect(installing.message, 'StateError');
      expect(adding, isA<CatalogUnexpected>());
      expect((adding as CatalogUnexpected).subject, 'skystream:a.test');
    });
  });

  // Ruling 2H-38 I2 and Review Focus 1: a removal during a pass, or during
  // a person's install, stands: nothing installs or pins from a repository
  // no longer active.
  group('a repository removed mid-pass', () {
    test('takes no repair downloading from it', () async {
      final r = await brokenAlpha();
      final held = r.http.hold(Uri.parse(v1));

      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.removeRepository(_a);
      held.release.complete(_zip(_sky(_alpha)));
      final report = await passing;

      expect((await r.row(_a))!.state, _removed);
      expect((await r.plugin(_alpha))!.installedVersion, isNull);
      expect(r.js(_alpha), isNull);
      // The removal forgave its repair and cleared its row (Ruling 2H-44).
      expect(await r.failuresOf(_alpha), isEmpty);
      expect(report.failures, isEmpty);
      expect(staging(r), isEmpty);
    });

    test("takes no person's install downloading from it", () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 1)],
          },
        ),
      );
      final held = r.http.hold(Uri.parse(v1));

      final installing = r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      await held.reached;
      await r.catalog.removeRepository(_a);
      held.release.complete(_zip(_sky(_alpha)));
      await installing;

      expect(await r.plugin(_alpha), isNull);
      expect(r.rootNames, isEmpty);
    });

    // Its check, written before it goes (plan 6C-3), says it is repo.x, whose
    // plugin Alpha says it is: so Alpha goes with it, as any of its plugins.
    test('takes an imported plugin a check found to be its, whose update '
        'downloading comes to nothing', () async {
      const g = 'https://g.test/repo.json';
      const c = 'https://c.test/repo.json';
      final r = _Rig();
      await r.seedRepo(g);
      await r.seedRepo(c, position: 1);
      r.repo(g, packageName: 'repo.g');
      r.repo(
        c,
        packageName: 'repo.x',
        archives: false,
        lists: {
          'https://c.test/plugins.json': [_entry(_alpha, 2, repoId: 'c')],
        },
      );
      // As 2C imported it: its row guessed G, its details declaring repo.x.
      await r.install(_alpha, rowFrom: g, repositoryId: 'repo.x');
      final held = r.http.hold(Uri.parse('https://cdn.test/c/$_alpha-v2.sky'));

      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.removeRepository(c);
      held.release.complete(_zip(_sky(_alpha, version: 2)));
      final report = await passing;

      expect((await r.plugin(_alpha))!.installedVersion, isNull);
      expect(r.rootNames, isEmpty);
      expect(await r.failuresOf(_alpha), isEmpty);
      expect(report.updated, isEmpty);
    });

    test('takes no pin to it: a plugin it shares with another repository '
        "is that one's from then on", () async {
      const g = 'https://g.test/repo.json';
      const c = 'https://c.test/repo.json';
      const d = 'https://d.test/repo.json';
      final r = _Rig();
      const listD = 'https://d.test/plugins.json';
      final manifestD = _manifest([listD], packageName: 'repo.x');
      final offered = [_entry(_alpha, 1, repoId: 'x')];
      await r.seedRepo(g);
      await r.seedRepo(c, position: 1);
      // D is known to be the same repository at another address.
      await r.seedRepo(
        d,
        position: 2,
        listing: _listing(manifestD, lists: {listD: offered}),
      );
      r.repo(g, packageName: 'repo.g');
      r.repo(
        c,
        packageName: 'repo.x',
        lists: {'https://c.test/plugins.json': offered},
      );
      r.http.answer(Uri.parse(listD), _json(offered));
      await r.install(_alpha, rowFrom: g, repositoryId: 'repo.x');
      final heldD = r.http.hold(Uri.parse(d));

      final passing = r.catalog.update(_pass());
      await heldD.reached;
      // C's check is written, and would pin Alpha to it.
      expect((await r.row(c))!.lastCheckedAt, _now);
      await r.catalog.removeRepository(c);
      heldD.release.complete(_json(manifestD));
      final report = await passing;

      expect(report.failures, isEmpty);
      final row = (await r.plugin(_alpha))!;
      expect((row.installedVersion, row.repositoryUrl), ('1', d));
      expect((await r.details(_alpha))['repositoryUrl'], d);
    });
  });

  // Ruling 2H-38 I3 and Review Focus 3: no uninstalled plugin comes back.
  group('an uninstall mid-pass', () {
    test('takes back a repair downloading', () async {
      final r = await brokenAlpha();
      final held = r.http.hold(Uri.parse(v1));

      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.uninstall(_id(_alpha));
      held.release.complete(_zip(_sky(_alpha)));
      final report = await passing;

      expect((await r.plugin(_alpha))!.installedVersion, isNull);
      expect(r.js(_alpha), isNull);
      expect(await r.failuresOf(_alpha), isEmpty);
      expect(report.failures, isEmpty);
      expect(staging(r), isEmpty);
    });

    test('writes no failure row for a repair that then fails', () async {
      final r = await brokenAlpha();
      final held = r.http.hold(Uri.parse(v1));

      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.uninstall(_id(_alpha));
      held.release.complete(FakeAnswer(status: 500));
      final report = await passing;

      expect(await r.failuresOf(_alpha), isEmpty);
      expect(report.failures, isEmpty);
    });

    test('takes back a retry downloading', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.stores.plugins.setInstalled(
        _id(_alpha),
        version: '1',
        repositoryUrl: _a,
      );
      await r.stores.plugins.setUninstalled(_id(_alpha));
      await r.stores.failures.record(
        _id(_alpha),
        ExtensionFailureKinds.install,
        'it failed',
      );
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(_alpha, 1)],
        },
      );
      final held = r.http.hold(Uri.parse(v1));

      final passing = r.catalog.update(
        _pass(priority: CallPriority.onScreen, retryFailed: true),
      );
      await held.reached;
      await r.catalog.uninstall(_id(_alpha));
      held.release.complete(_zip(_sky(_alpha)));
      await passing;

      expect((await r.plugin(_alpha))!.installedVersion, isNull);
      expect(r.js(_alpha), isNull);
      expect(await r.failuresOf(_alpha), isEmpty);
    });
  });

  // Rulings 2H-5, 2H-36(1) and 2H-38 I4(a): an imported guess never becomes
  // a source.
  group('an imported row whose files went missing', () {
    const g = 'https://g.test/repo.json';

    Future<_Rig> imported() async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      await r.seedRepo(g, position: 2);
      for (final (url, id) in [(_a, 'repo.a'), (_b, 'repo.a'), (g, 'repo.g')]) {
        final host = Uri.parse(url).host;
        r.repo(
          url,
          packageName: id,
          lists: {
            'https://$host/plugins.json': [_entry(_alpha, 1, repoId: host)],
          },
        );
      }
      // As 2C imported it: its row pinned to G by the listing rule, its
      // details recording repo.a, which A and B both declare, and no
      // address.
      await r.install(_alpha, rowFrom: g, repositoryId: 'repo.a');
      File('${r.folder(_alpha).path}/plugin.js').deleteSync();
      return r;
    }

    test('loses its guess at the reconcile, and a manual pass retries '
        'nothing from it', () async {
      final r = await imported();

      await r.catalog.update(_pass());
      final after = (await r.plugin(_alpha))!;
      expect((after.installedVersion, after.filesMissing), ('1', true));
      expect(after.repositoryUrl, isNull);
      expect(r.downloads, isEmpty, reason: 'two repositories declare its id');
      r.http.sent.clear();
      await r.catalog.update(
        _pass(priority: CallPriority.onScreen, retryFailed: true),
      );

      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);
    });

    test('is retried from nothing after a relaunch either', () async {
      final r = await imported();
      await r.catalog.update(_pass());
      r.http.sent.clear();

      await r.relaunch().update(
        _pass(priority: CallPriority.onScreen, retryFailed: true),
      );

      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);
    });
  });

  // Rulings 2H-11 and 2H-38 I4(b) and M2: a removal takes as updates match.
  group('a removal takes plugins as updates match them', () {
    const koro = 'https://koro.test/repo.json';
    const p1 = 'com.example.p1';
    const p2 = 'com.example.p2';
    const p3 = 'com.example.p3';
    const p4 = 'com.example.p4';
    const p5 = 'com.example.p5';
    const p6 = 'com.example.p6';

    String declaring(String id) => _listing(
      _manifest(['https://p.test/list.json'], packageName: id),
      lists: {'https://p.test/list.json': []},
    );

    test('by the address it kept, or by its id when it kept none; one whose '
        'row only guesses it stays, its guess dropped', () async {
      const m1 = 'https://m1.test/repo.json';
      const m2 = 'https://m2.test/repo.json';
      const m3 = 'https://m3.test/repo.json';
      const q = 'https://q.test/repo.json';
      final r = _Rig();
      await r.seedRepo(koro, listing: declaring('com.koro'));
      await r.seedRepo(m1, position: 1); // no stored listing: no mirror
      await r.seedRepo(m2, position: 2, listing: declaring('com.koro'));
      await r.seedRepo(m3, position: 3, listing: declaring('com.koro'));
      await r.install(p1, from: koro, repositoryId: 'com.koro');
      await r.install(p2, rowFrom: m3, repositoryId: 'com.koro');
      await r.install(p3, repositoryId: 'com.koro');
      await r.install(p4, from: m3, repositoryId: 'com.koro');
      // A file install that guessed koro, and one declaring another id.
      await r.install(p5, rowFrom: koro, repositoryId: null);
      await r.install(p6, rowFrom: koro, repositoryId: 'other.id');

      await r.catalog.removeRepository(koro);

      Future<(String?, String?, Object?)> of(String pkg) async {
        final row = (await r.plugin(pkg))!;
        return (
          row.installedVersion,
          row.repositoryUrl,
          (await r.details(pkg))['repositoryUrl'],
        );
      }

      expect(await of(p1), ('1', m2, m2), reason: 'kept: moved to a mirror');
      expect(await of(p2), ('1', m3, null), reason: 'at a mirror: it stays');
      expect(await of(p3), ('1', m2, m2), reason: 'by its id: moved');
      expect(await of(p4), ('1', m3, m3), reason: 'kept elsewhere: untouched');
      expect(await of(p5), ('1', null, null), reason: 'a guess: dropped');
      expect(await of(p6), ('1', null, null), reason: 'a guess: dropped');
      expect(r.http.sent, isEmpty);

      // Ruling 2H-5 checks the two again at the next pass: the placeholder
      // has no source, and the other id's one repository pins it.
      r.repo(
        m2,
        packageName: 'com.koro',
        lists: {
          'https://m2.test/plugins.json': [_entry(p5, 9), _entry(p6, 9)],
        },
      );
      for (final url in [m1, m3]) {
        r.repo(url, packageName: 'com.koro');
      }
      r.repo(q, packageName: 'other.id');
      await r.seedRepo(q, position: 4);
      await r.catalog.update(_pass());

      expect((await r.plugin(p5))!.installedVersion, '1');
      expect((await r.plugin(p6))!.installedVersion, '1');
      expect((await r.plugin(p6))!.repositoryUrl, q);
      expect(r.downloads, isEmpty);
    });

    test("leaves another repository's kept install, whatever id it "
        'declares', () async {
      final r = _Rig();
      await r.seedRepo(koro, listing: declaring('com.koro'));
      await r.seedRepo(_b, position: 1);
      await r.install(_alpha, from: _b, repositoryId: 'com.koro');

      await r.catalog.removeRepository(koro);

      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, '1');
      expect(row.repositoryUrl, _b);
      expect(r.js(_alpha), _jsOf(_alpha, 1));
    });

    test('a placeholder id makes no mirror', () async {
      const other = 'https://other.test/repo.json';
      final r = _Rig();
      await r.seedRepo(koro, listing: declaring('Local'));
      await r.seedRepo(other, position: 1, listing: declaring('Local'));
      await r.install(_alpha, from: koro, repositoryId: 'Local');

      await r.catalog.removeRepository(koro);

      expect((await r.plugin(_alpha))!.installedVersion, isNull);
      expect(r.folder(_alpha).existsSync(), isFalse);
    });
  });

  // Ruling 2H-38 M3.
  test('an archive with no plugin.js is refused, and no launch downloads it '
      'again', () async {
    final r = _Rig();
    await r.seedRepo(
      _a,
      listing: _listing(
        _manifest([list], packageName: 'repo.a.test'),
        lists: {
          list: [_entry(_alpha, 1)],
        },
      ),
    );
    r.repo(
      _a,
      archives: false,
      lists: {
        list: [_entry(_alpha, 1)],
      },
    );
    r.archive(
      v1,
      ZipEncoder().encodeBytes(
        Archive()..add(
          ArchiveFile.string(
            'plugin.json',
            jsonEncode({'packageName': _alpha, 'name': 'Alpha', 'version': 1}),
          ),
        ),
      ),
    );

    final error = await _caught(
      r.catalog.install(_id(_alpha), repositoryUrl: _a, scope: CallScope()),
    );

    expect(error, isA<CatalogBadArchive>());
    expect(await r.plugin(_alpha), isNull);
    for (var launch = 0; launch < 3; launch++) {
      r.http.sent.clear();
      await r.relaunch().update(_pass());
      expect(r.downloads, isEmpty, reason: 'launch $launch');
    }
  });

  // Ruling 2H-37: the catalog's deletes and its reconcile find a folder by
  // v2's read/delete rule, whatever its name looks like.
  group("an imported plugin's folder, by containment", () {
    const odd = 'My Plugin';

    test('one with an odd name goes with its uninstall', () async {
      final r = _Rig();
      await r.install(odd, from: _a);
      expect(r.folder(odd).existsSync(), isTrue);

      await r.catalog.uninstall(_id(odd));

      expect((await r.plugin(odd))!.installedVersion, isNull);
      expect(r.folder(odd).existsSync(), isFalse);
    });

    test('one with an odd name whose files went missing is seen', () async {
      final r = _Rig();
      await r.install(odd, from: _a);
      File('${r.folder(odd).path}/plugin.js').deleteSync();

      await r.catalog.update(_pass());

      expect((await r.plugin(odd))!.filesMissing, isTrue);
      expect(
        [for (final failure in await r.failuresOf(odd)) _codeOf(failure)],
        [CatalogFaultCode.filesMissing],
      );
    });

    test('`..` deletes nothing, and is never read as missing', () async {
      final r = _Rig();
      await r.install(_alpha, from: _a);
      final keep = File('${r.root.parent.path}/keep.txt')
        ..writeAsStringSync('keep');
      await r.stores.plugins.setInstalled(
        _id('..'),
        version: '1',
        repositoryUrl: _a,
        detailsJson: jsonEncode({'packageName': '..'}),
      );

      await r.catalog.update(_pass());
      expect((await r.plugin('..'))!.installedVersion, '1');
      await r.catalog.uninstall(_id('..'));

      expect(keep.existsSync(), isTrue);
      expect(r.root.existsSync(), isTrue);
      expect(r.js(_alpha), _jsOf(_alpha, 1));
    });
  });

  // Ruling 2H-38 I5: one test for each rule the review's mutants found
  // unpinned.
  group('each rule, pinned', () {
    test("a pass's install that a changed row drops clears none of its "
        'failure rows', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(_alpha, 2)],
        },
      );
      final held = r.http.hold(
        Uri.parse('https://cdn.test/repo/$_alpha-v2.sky'),
      );

      final passing = r.catalog.update(_pass());
      await held.reached;
      // Another write lands meanwhile: the plugin at 5, which would not
      // load.
      await r.stores.plugins.setInstalled(
        _id(_alpha),
        version: '5',
        repositoryUrl: _a,
      );
      await r.stores.failures.record(
        _id(_alpha),
        ExtensionFailureKinds.load,
        'it would not load',
      );
      held.release.complete(_zip(_sky(_alpha, version: 2)));
      await passing;

      expect((await r.plugin(_alpha))!.installedVersion, '5');
      expect(
        [for (final failure in await r.failuresOf(_alpha)) failure.kind],
        [ExtensionFailureKinds.load],
      );
    });

    test("a person's install that gives way to a faster one clears none of "
        'its failure rows', () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 2)],
          },
        ),
      );
      await r.install(_alpha, from: _a);
      final held = r.http.hold(
        Uri.parse('https://cdn.test/repo/$_alpha-v2.sky'),
      );

      final installing = r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      await held.reached;
      // A pass's, from the same repository, which lists 5 by now; and that one
      // would not load.
      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 5)],
        },
      );
      await r.catalog.update(_pass());
      await r.stores.failures.record(
        _id(_alpha),
        ExtensionFailureKinds.load,
        'it would not load',
      );
      held.release.complete(_zip(_sky(_alpha, version: 2)));
      await installing;

      expect((await r.plugin(_alpha))!.installedVersion, '5');
      expect(
        [for (final failure in await r.failuresOf(_alpha)) failure.kind],
        [ExtensionFailureKinds.load],
      );
    });

    test(
      'a failed download whose row changed meanwhile writes no row',
      () async {
        final r = _Rig();
        await r.seedRepo(_a);
        await r.install(_alpha, from: _a);
        r.repo(
          _a,
          archives: false,
          lists: {
            list: [_entry(_alpha, 2)],
          },
        );
        final held = r.http.hold(
          Uri.parse('https://cdn.test/repo/$_alpha-v2.sky'),
        );

        final passing = r.catalog.update(_pass());
        await held.reached;
        await r.stores.plugins.setInstalled(
          _id(_alpha),
          version: '5',
          repositoryUrl: _a,
        );
        held.release.complete(FakeAnswer(status: 500));
        final report = await passing;

        expect(await r.failuresOf(_alpha), isEmpty);
        expect(report.failures, isEmpty);
      },
    );

    test(
      'a failed repair writes an install row, never an update row',
      () async {
        final r = await brokenAlpha();
        r.http.answer(Uri.parse(v1), FakeAnswer(status: 500));

        final report = await r.catalog.update(_pass());

        final failures = await r.failuresOf(_alpha);
        expect(
          [for (final failure in failures) failure.kind],
          [ExtensionFailureKinds.install],
        );
        expect(_codeOf(failures.single), isNot(CatalogFaultCode.filesMissing));
        expect((await r.plugin(_alpha))!.filesMissing, isTrue);
        expect(report.failures, hasLength(1));
      },
    );

    // Ruling 2H-84: the sweep knows a staging folder by its path key
    // (catalogPathKey), so one that `Directory.list` spells apart from the
    // catalog's `'$root/…'`, as Windows' `\` is from `/`, is still spared.
    // A loosely spelled root spells them apart on every platform.
    for (final (spelling, rootSpelledLoosely) in [
      ('', false),
      (', its plugin root spelled with doubled and trailing separators', true),
    ]) {
      test("the launch's sweep spares an install under way$spelling", () async {
        final r = _Rig(rootSpelledLoosely: rootSpelledLoosely);
        await r.seedRepo(
          _a,
          listing: _listing(
            _manifest([list], packageName: 'repo.a.test'),
            lists: {
              list: [_entry(_alpha, 1)],
            },
          ),
        );
        r.archive(v1, _sky(_alpha));
        // A person's action holds the lock.
        final action = takeCatalogLock(r.catalog, r.held, [_a]);
        await action.reached;
        // The pass's look at the files asks for the lock first...
        final passing = r.catalog.update(_pass());
        await lockAwaited();
        // ...then the person's install unpacks into its staging, and asks
        // too.
        final installing = r.catalog.install(
          _id(_alpha),
          repositoryUrl: _a,
          scope: CallScope(),
        );
        await lockAwaited(2);
        expect(staging(r), hasLength(1));
        if (rootSpelledLoosely) {
          // As listed, as the catalog builds it, and its key: three
          // spellings of one folder.
          final listed = [
            for (final entity in r.root.listSync())
              if (entity.path.contains('.tmp-install-')) entity.path,
          ].single;
          final built = '${r.root.path}/${staging(r).single}';
          expect(listed, isNot(built));
          expect(listed, isNot(catalogPathKey(listed)));
          expect(built, isNot(catalogPathKey(built)));
          expect(catalogPathKey(listed), catalogPathKey(built));
        }

        action.release();
        await installing;
        await passing;

        expect((await r.plugin(_alpha))!.installedVersion, '1');
        expect(r.js(_alpha), _jsOf(_alpha, 1));
      });
    }

    test('an uninstall forgives a repair still owed', () async {
      final r = await brokenAlpha();
      r.http.answer(Uri.parse(v1), FakeAnswer(status: 500));
      await r.catalog.update(_pass());
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);

      await r.catalog.uninstall(_id(_alpha));
      r.archive(v1, _sky(_alpha));
      r.http.sent.clear();
      await r.catalog.update(_pass());

      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.installedVersion, isNull);
    });

    test(
      "a repository a collection adds quietly has its packages seen",
      () async {
        const k = 'https://k.test/collection.json';
        const n = 'https://n.test/repo.json';
        final r = _Rig();
        await r.seedRepo(k, kind: _collectionKind);
        r.collection(k, name: 'K', repos: [n]);
        r.repo(
          n,
          lists: {
            'https://n.test/plugins.json': [_entry(_alpha, 1)],
          },
        );

        await r.catalog.update(_pass());

        expect(await r.activeUrls(), [k, n]);
        expect((await r.package(n, _alpha))!.isNew, isFalse);
        expect((await r.plugin(_alpha))!.seenAt, _now);
      },
    );

    test("a person's install takes the highest version listed", () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 1), _entry(_alpha, 3), _entry(_alpha, 2)],
          },
        ),
      );
      for (final version in [1, 2, 3]) {
        r.archive(
          'https://cdn.test/repo/$_alpha-v$version.sky',
          _sky(_alpha, version: version),
        );
      }

      await r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );

      expect(r.downloads, ['https://cdn.test/repo/$_alpha-v3.sky']);
      expect((await r.plugin(_alpha))!.installedVersion, '3');
    });

    test('a folder with its plugin.json but no meta.json is not missing '
        'its files', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a, pluginJsonOnly: true);
      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1)],
        },
      );

      await r.catalog.update(_pass());

      expect((await r.plugin(_alpha))!.installedVersion, '1');
      expect(await r.failuresOf(_alpha), isEmpty);
      expect(r.downloads, isEmpty);
    });

    test('a retry never reinstalls an installed row', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      await r.stores.failures.record(
        _id(_alpha),
        ExtensionFailureKinds.install,
        'an old failure',
      );
      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1)],
        },
      );

      await r.catalog.update(
        _pass(priority: CallPriority.onScreen, retryFailed: true),
      );

      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.installedVersion, '1');
    });

    test("a check the pass read before the person re-added its repository "
        "is dropped, and the re-add's stands", () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(_alpha, 2)],
        },
      );
      final held = r.http.hold(
        Uri.parse('https://cdn.test/repo/$_alpha-v2.sky'),
      );

      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.removeRepository(_a);
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(_alpha, 3)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      held.release.complete(_zip(_sky(_alpha, version: 2)));
      await passing;

      final listing = readSkyStreamListing(
        await r.listing(_a),
        url: _a,
        kind: _repositoryKind,
      )!;
      expect([for (final entry in listing.entries) entry.version], [3]);
    });
  });

  // Ruling 2H-39, through the catalog: the review's RA-C1b and RA-C2, and
  // I4's folders that are one.
  group("an archive's and a list's refusals", () {
    test('a list that answers a JSON object keeps its stored plugins and '
        'etag beside a list that answers', () async {
      const la = 'https://a.test/la.json';
      const lb = 'https://a.test/lb.json';
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([la, lb], packageName: 'repo.a.test'),
          lists: {
            la: [_entry(_alpha, 1)],
            lb: [],
          },
          etags: {la: '"a1"'},
        ),
      );
      await r.install(_alpha, from: _a);
      r.http
        ..answer(
          Uri.parse(_a),
          _json(_manifest([la, lb], packageName: 'repo.a.test')),
        )
        ..answer(Uri.parse(la), _json({'error': 'rate limited'}))
        ..answer(Uri.parse(lb), _json(<Object?>[]));

      await r.catalog.update(_pass());

      final listing = readSkyStreamListing(
        await r.listing(_a),
        url: _a,
        kind: _repositoryKind,
      )!;
      final kept = listing.lists.firstWhere((stored) => stored.url == la);
      expect(kept.etag, '"a1"');
      expect([for (final entry in kept.entries) entry.packageName], [_alpha]);
      expect(await r.package(_a, _alpha), isNotNull);
      expect((await r.row(_a))!.lastError, isNull);
    });

    test('an update whose archive holds a meta.json folder fails alone, and '
        'the pass goes on', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      await r.install(_alpha, from: _a);
      await r.install(_bravo, from: _b, repositoryId: 'repo.b.test');
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(_alpha, 2)],
        },
      );
      r.archive(
        'https://cdn.test/repo/$_alpha-v2.sky',
        _sky(
          _alpha,
          version: 2,
          entries: [ArchiveFile.string('meta.json/x', 'x')],
        ),
      );
      r.repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_bravo, 2)],
        },
      );

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Bravo']);
      expect((await r.plugin(_alpha))!.installedVersion, '1');
      final failure = (await r.failuresOf(_alpha)).single;
      expect(failure.kind, ExtensionFailureKinds.update);
      expect(failure.message, contains('meta.json'));
      expect((await r.row(_a))!.lastCheckedAt, _now);
      expect((await r.row(_b))!.lastCheckedAt, _now);
    });

    for (final other in ['COM.EXAMPLE.ALPHA', 'com.example.alpha.']) {
      test("a person's install of $other beside an installed $_alpha is a "
          'name clash, and nothing is sent', () async {
        final r = _Rig();
        await r.seedRepo(_a);
        await r.install(_alpha, from: _a);
        await r.seedRepo(
          _b,
          position: 1,
          listing: _listing(
            _manifest([
              'https://b.test/plugins.json',
            ], packageName: 'repo.b.test'),
            lists: {
              'https://b.test/plugins.json': [
                _entry(other, 1, repoId: 'b', name: 'Other'),
              ],
            },
          ),
        );
        r.archive(
          'https://cdn.test/b/$other-v1.sky',
          _skyNamed(other, 'Other'),
        );

        final error = await _caught(
          r.catalog.install(_id(other), repositoryUrl: _b, scope: CallScope()),
        );

        expect(error, isA<CatalogNameClash>());
        expect(
          (error as CatalogNameClash).fault.code,
          CatalogFaultCode.nameClash,
        );
        expect(r.downloads, isEmpty);
        expect(await r.plugin(other), isNull);
        expect(r.js(_alpha), _jsOf(_alpha, 1));
        final alpha = (await r.plugin(_alpha))!;
        expect((alpha.installedVersion, alpha.repositoryUrl), ('1', _a));
      });
    }

    test("a plugin installed while a person's install downloads makes that "
        'install a name clash', () async {
      const other = 'COM.EXAMPLE.ALPHA';
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 1)],
          },
        ),
      );
      await r.seedRepo(
        _b,
        position: 1,
        listing: _listing(
          _manifest([
            'https://b.test/plugins.json',
          ], packageName: 'repo.b.test'),
          lists: {
            'https://b.test/plugins.json': [
              _entry(other, 1, repoId: 'b', name: 'Other'),
            ],
          },
        ),
      );
      r.archive('https://cdn.test/b/$other-v1.sky', _skyNamed(other, 'Other'));
      final held = r.http.hold(Uri.parse(v1));

      final installing = r.catalog.install(
        _id(_alpha),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      await held.reached;
      await r.catalog.install(
        _id(other),
        repositoryUrl: _b,
        scope: CallScope(),
      );
      held.release.complete(_zip(_sky(_alpha)));
      final error = await _caught(installing);

      expect(error, isA<CatalogNameClash>());
      expect(await r.plugin(_alpha), isNull);
      expect((await r.plugin(other))!.installedVersion, '1');
      expect(staging(r), isEmpty);
    });

    test("a pass's retry whose folder would be another plugin's is a name "
        'clash, recorded, and nothing is sent', () async {
      const other = 'COM.EXAMPLE.ALPHA';
      final r = _Rig();
      await r.seedRepo(_a);
      await r.install(_alpha, from: _a);
      await r.stores.plugins.setInstalled(
        _id(other),
        version: '1',
        repositoryUrl: _a,
      );
      await r.stores.plugins.setUninstalled(_id(other));
      await r.stores.failures.record(
        _id(other),
        ExtensionFailureKinds.install,
        'it failed',
      );
      r.repo(
        _a,
        archives: false,
        lists: {
          list: [_entry(_alpha, 1), _entry(other, 1, name: 'Other')],
        },
      );
      r.archive(
        'https://cdn.test/repo/$other-v1.sky',
        _skyNamed(other, 'Other'),
      );

      final report = await r.catalog.update(
        _pass(priority: CallPriority.onScreen, retryFailed: true),
      );

      expect(r.downloads, isEmpty);
      expect((await r.plugin(other))!.installedVersion, isNull);
      final failure = (await r.failuresOf(other)).single;
      expect(failure.kind, ExtensionFailureKinds.install);
      expect(failure.message, contains('clashes'));
      expect(
        [for (final failure in report.failures) failure.kind],
        ['nameClash'],
      );
    });

    test("a plugin of one's folder whose files are missing is refused, and "
        'the repair goes on', () async {
      const other = 'COM.EXAMPLE.ALPHA';
      final r = await brokenAlpha();
      await r.seedRepo(
        _b,
        position: 1,
        listing: _listing(
          _manifest([
            'https://b.test/plugins.json',
          ], packageName: 'repo.b.test'),
          lists: {
            'https://b.test/plugins.json': [
              _entry(other, 1, repoId: 'b', name: 'Other'),
            ],
          },
        ),
      );
      r.repo(
        _b,
        archives: false,
        lists: {
          'https://b.test/plugins.json': [
            _entry(other, 1, repoId: 'b', name: 'Other'),
          ],
        },
      );
      r.archive('https://cdn.test/b/$other-v1.sky', _skyNamed(other, 'Other'));
      final held = r.http.hold(Uri.parse(v1));

      final passing = r.catalog.update(_pass());
      await held.reached;
      await expectLater(
        r.catalog.install(_id(other), repositoryUrl: _b, scope: CallScope()),
        throwsA(isA<CatalogNameClash>()),
      );
      held.release.complete(_zip(_sky(_alpha)));
      final report = await passing;

      expect(report.failures, isEmpty);
      expect(await r.plugin(_id(other).id), isNull);
      final row = (await r.plugin(_alpha))!;
      expect((row.installedVersion, row.filesMissing), ('1', false));
      expect(await r.failuresOf(_alpha), isEmpty);
    });
  });

  // Ruling 2H-43: the pass's commit records a folder key only for an install
  // it keeps.
  test("a dropped install keeps no folder: its case variant installs, with "
      'no clash', () async {
    const other = 'COM.EXAMPLE.ALPHA';
    final r = _Rig();
    await r.seedRepo(_a);
    await r.seedRepo(_b, position: 1);
    // Two rows of one folder, each uninstalled with an install row: alpha
    // from B, then the variant from A, which the pass downloads first.
    for (final (pkg, from) in [(_alpha, _b), (other, _a)]) {
      await r.stores.plugins.setInstalled(
        _id(pkg),
        version: '1',
        repositoryUrl: from,
      );
      await r.stores.plugins.setUninstalled(_id(pkg));
      await r.stores.failures.record(
        _id(pkg),
        ExtensionFailureKinds.install,
        'it failed',
      );
    }
    r.repo(
      _a,
      archives: false,
      lists: {
        list: [_entry(other, 1, name: 'Other')],
      },
    );
    r.repo(
      _b,
      lists: {
        'https://b.test/plugins.json': [_entry(_alpha, 1, repoId: 'b')],
      },
    );
    final heldOther = r.http.hold(
      Uri.parse('https://cdn.test/repo/$other-v1.sky'),
    );

    final passing = r.catalog.update(
      _pass(priority: CallPriority.onScreen, retryFailed: true),
    );
    await heldOther.reached;
    await r.catalog.removeRepository(_a);
    heldOther.release.complete(_zip(_skyNamed(other, 'Other')));
    final report = await passing;

    expect(report.failures, isEmpty);
    final row = (await r.plugin(_alpha))!;
    expect(row.installedVersion, '1');
    expect(row.repositoryUrl, _b);
    expect((await r.plugin(other))!.installedVersion, isNull);
  });

  // Ruling 2H-44 NB-1: a removal forgives what its uninstalled plugins were
  // owed, so a re-add brings nothing back, as in v2.
  group('a removal forgives', () {
    test('a repair owed from it: re-added, it brings nothing back', () async {
      final r = await brokenAlpha();
      final held = r.http.hold(Uri.parse(v1));
      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.removeRepository(_a);
      held.release.complete(_zip(_sky(_alpha)));
      await passing;
      expect(await r.failuresOf(_alpha), isEmpty, reason: 'its row cleared');

      r.archive(v1, _sky(_alpha));
      await r.catalog.addRepository(_a, scope: CallScope());
      r.http.sent.clear();
      await r.catalog.update(_pass());

      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.installedVersion, isNull);
    });

    test('a repair owed from it by its declared id: re-added, it brings '
        'nothing back', () async {
      const g = 'https://g.test/repo.json';
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _listing(
          _manifest([list], packageName: 'repo.a'),
          lists: {
            list: [_entry(_alpha, 1)],
          },
        ),
      );
      await r.seedRepo(g, position: 1);
      // As 2C imported it: its row guessed G, its details declaring A's id.
      await r.install(_alpha, rowFrom: g, repositoryId: 'repo.a');
      File('${r.folder(_alpha).path}/plugin.js').deleteSync();
      r.repo(
        _a,
        packageName: 'repo.a',
        archives: false,
        lists: {
          list: [_entry(_alpha, 1)],
        },
      );
      r.repo(g, packageName: 'repo.g');
      final held = r.http.hold(Uri.parse(v1));
      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.removeRepository(_a);
      held.release.complete(_zip(_sky(_alpha)));
      await passing;

      r.archive(v1, _sky(_alpha));
      await r.catalog.addRepository(_a, scope: CallScope());
      r.http.sent.clear();
      await r.catalog.update(_pass());

      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.installedVersion, isNull);
    });

    test('an install row naming it: re-added, a manual pass retries '
        'nothing', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.stores.plugins.setInstalled(
        _id(_alpha),
        version: '1',
        repositoryUrl: _a,
      );
      await r.stores.plugins.setUninstalled(_id(_alpha));
      await r.stores.failures.record(
        _id(_alpha),
        ExtensionFailureKinds.install,
        'files missing',
      );
      r.repo(
        _a,
        lists: {
          list: [_entry(_alpha, 1)],
        },
      );

      await r.catalog.removeRepository(_a);
      expect(await r.failuresOf(_alpha), isEmpty);
      await r.catalog.addRepository(_a, scope: CallScope());
      r.http.sent.clear();
      await r.catalog.update(
        _pass(priority: CallPriority.onScreen, retryFailed: true),
      );

      expect(r.downloads, isEmpty);
      expect((await r.plugin(_alpha))!.installedVersion, isNull);
    });
  });

  // Ruling 2H-44 (a): every address is named by its host alone, a
  // schemeless one a manifest or a list gives too.
  test('a schemeless list or archive address a manifest gives is named by '
      'its host alone, or skystream', () async {
    const keyed = 'lists.test/s3cret/plugins.json?key=K3Y';
    const archive = 'cdn.test/k3y/alpha.sky?token=T0KEN';
    final r = _Rig();
    await r.seedRepo(_a);
    await r.seedRepo(_b, position: 1);
    await r.seedRepo(_c, position: 2);
    await r.install(_alpha, from: _a);
    r.http
      // A: a list offering alpha's update at a schemeless archive address,
      // beside a schemeless list.
      ..answer(
        Uri.parse(_a),
        _json(_manifest([list, keyed], packageName: 'repo.a.test')),
      )
      ..answer(Uri.parse(list), _json([_entry(_alpha, 2, url: archive)]))
      // B and C: only a schemeless list each, so their steps fail.
      ..answer(
        Uri.parse(_b),
        _json(_manifest([keyed], packageName: 'repo.b.test')),
      )
      ..answer(
        Uri.parse(_c),
        _json(_manifest(['k3y-token'], packageName: 'repo.c.test')),
      );

    final report = await r.catalog.update(_pass());

    final told = <String>[
      for (final url in [_a, _b, _c]) (await r.row(url))!.lastError ?? '',
      for (final failure in report.failures) ...[
        failure.subject,
        failure.message,
      ],
      for (final failure in await r.stores.failures.list(system: _system))
        failure.message,
      for (final call in r.stores.scheduler.calls) call.extension.label,
      for (final request in r.http.requests) request.checkSource ?? '',
      ...r.logs,
    ];
    for (final text in told) {
      for (final secret in [
        's3cret',
        'K3Y',
        'k3y',
        'T0KEN',
        '.json?',
        '.sky',
      ]) {
        expect(text, isNot(contains(secret)), reason: text);
      }
    }
    // A row keeps the failure's kind before its message (plan 6C-R3).
    expect(
      (await r.failuresOf(_alpha)).single.message,
      startsWith('notARepository: [broken] skystream:cdn.test '),
    );
    // And so does a step's check (Ruling 2J-18): the kind of the failure that
    // names the same host.
    String kindNaming(String subject) => report.failures
        .singleWhere((failure) => failure.subject == subject)
        .kind;
    expect(
      (await r.row(_b))!.lastError,
      startsWith(
        '${kindNaming('skystream:lists.test')}: [broken] '
        'skystream:lists.test ',
      ),
    );
    expect(
      (await r.row(_c))!.lastError,
      startsWith('${kindNaming('skystream')}: [broken] skystream '),
    );
    expect((await r.row(_a))!.lastError, isNull);
  });

  test('a throw in the download of a schemeless archive address names its '
      'host alone', () async {
    const archive = 'cdn.test/k3y/alpha.sky?token=T0KEN';
    final r = _Rig();
    await r.seedRepo(_a);
    await r.install(_alpha, from: _a);
    r.repo(
      _a,
      archives: false,
      lists: {
        list: [_entry(_alpha, 2, url: archive)],
      },
    );
    var steps = 0;

    // A's manifest and its list, each fetch a step of its own (Ruling 2H-76),
    // then the download: the switch's read throws from there on, before the
    // address is read.
    final report = await r.catalog.update(
      _pass(
        beforeStep: () async {
          if (++steps == 3) r.proxyFails = true;
          return true;
        },
      ),
    );

    expect(report.failures.single.subject, 'skystream:cdn.test');
    expect(
      (await r.failuresOf(_alpha)).single.message,
      'unexpected: [unexpected] StateError',
    );
  });

  // Ruling 2H-44 (b): the person's uninstall deletes the folder; the
  // reconcile deletes nothing (Ruling 2H-19).
  test('an uninstall deletes the folder of a row the reconcile marked, which '
      'the reconcile left', () async {
    final r = await brokenAlpha();
    r.http.answer(Uri.parse(v1), FakeAnswer(status: 500));

    await r.catalog.update(_pass());
    expect((await r.plugin(_alpha))!.filesMissing, isTrue);
    expect(r.folder(_alpha).existsSync(), isTrue, reason: 'the reconcile');
    await r.catalog.uninstall(_id(_alpha));

    expect(r.folder(_alpha).existsSync(), isFalse);
    expect(r.root.existsSync(), isTrue);
  });

  // Plan 6C-4 over Ruling 2H-51: one whose files are missing is installed, so
  // it moves to a mirror as any other, which its files then come from. The
  // install row of each uninstalled row that names the repository goes, a
  // mirror or not (Ruling 2H-11's move of installed plugins stands).
  group('a removal with a mirror', () {
    const m = 'https://m.test/repo.json';

    String declaring(String host) => _listing(
      _manifest(['https://$host/plugins.json'], packageName: 'repo.x'),
      lists: {
        'https://$host/plugins.json': [_entry(_alpha, 1), _entry(_bravo, 1)],
      },
    );

    void serve(_Rig r, String url, String host) => r.repo(
      url,
      packageName: 'repo.x',
      lists: {
        'https://$host/plugins.json': [
          _entry(_alpha, 1, repoId: host),
          _entry(_bravo, 1, repoId: host),
        ],
      },
    );

    /// Alpha kept at A, its files lost, its repair still owed after the
    /// first pass, A failing then; M, a mirror declaring alpha's id.
    Future<_Rig> keptAtA() async {
      final r = _Rig();
      await r.seedRepo(_a, listing: declaring('a.test'));
      await r.seedRepo(m, position: 1, listing: declaring('m.test'));
      serve(r, m, 'm.test');
      await r.install(_alpha, from: _a, repositoryId: 'repo.x');
      File('${r.folder(_alpha).path}/plugin.js').deleteSync();
      r.http.answer(Uri.parse(_a), FakeAnswer(status: 503));
      await r.catalog.update(_pass());
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);
      expect(await r.failuresOf(_alpha), hasLength(1), reason: 'files missing');
      return r;
    }

    test('moves one whose files are missing, by an id the mirror also '
        'declares, and gets them there', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: declaring('a.test'));
      await r.seedRepo(m, position: 1, listing: declaring('m.test'));
      serve(r, _a, 'a.test');
      serve(r, m, 'm.test');
      // alpha: no address of its own, declaring repo.x, its files lost; its
      // repair waits, two repositories declaring its id.
      await r.install(_alpha, repositoryId: 'repo.x');
      File('${r.folder(_alpha).path}/plugin.js').deleteSync();
      // bravo: the same, installed and whole.
      await r.install(_bravo, repositoryId: 'repo.x');
      await r.catalog.update(_pass());
      expect(r.downloads, isEmpty);

      await r.catalog.removeRepository(_a);
      expect((await r.plugin(_bravo))!.repositoryUrl, m, reason: 'it moved');
      expect((await r.plugin(_alpha))!.repositoryUrl, m);
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);
      r.http.sent.clear();
      await r.catalog.update(_pass());

      expect(r.downloads, ['https://cdn.test/m.test/$_alpha-v1.sky']);
      expect((await r.plugin(_alpha))!.usable, isTrue);
      expect(await r.failuresOf(_alpha), isEmpty);
    });

    test('moves one kept at its address, and gets its files there', () async {
      final r = await keptAtA();

      await r.catalog.removeRepository(_a);
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);
      r.http.sent.clear();
      await r.catalog.update(_pass());

      expect(r.downloads, ['https://cdn.test/m.test/$_alpha-v1.sky']);
      final row = (await r.plugin(_alpha))!;
      expect((row.repositoryUrl, row.usable), (m, true));
    });

    test(
      'brings nothing back when the mirror is removed and re-added too',
      () async {
        final r = await keptAtA();

        await r.catalog.removeRepository(_a);
        await r.catalog.removeRepository(m);
        expect(await r.failuresOf(_alpha), isEmpty);
        await r.catalog.update(_pass());
        serve(r, m, 'm.test');
        await r.catalog.addRepository(m, scope: CallScope());
        r.http.sent.clear();
        await r.catalog.update(_pass());
        await r.catalog.update(
          _pass(priority: CallPriority.onScreen, retryFailed: true),
        );

        expect(r.downloads, isEmpty);
        expect((await r.plugin(_alpha))!.installedVersion, isNull);
      },
    );

    test('leaves it with the mirror on a re-add after a relaunch', () async {
      final r = await keptAtA();

      await r.catalog.removeRepository(_a);
      // The app closes before any pass; the next launch.
      final next = r.relaunch();
      r.http.answer(Uri.parse(m), FakeAnswer(status: 503));
      await next.update(_pass());
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);
      serve(r, _a, 'a.test');
      await next.addRepository(_a, scope: CallScope());
      r.http.sent.clear();
      await next.update(
        _pass(priority: CallPriority.onScreen, retryFailed: true),
      );

      expect(r.downloads, isEmpty);
      final row = (await r.plugin(_alpha))!;
      expect((row.repositoryUrl, row.filesMissing), (m, true));
    });
  });

  // Ruling 2H-48 NB2-2: what a removal forgives is its own repository's.
  group('a removal leaves another repository', () {
    test('a repair owed to its id', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      // alpha: no address of its own, declaring B's id, its files lost.
      await r.install(_alpha, repositoryId: 'repo.b.test');
      File('${r.folder(_alpha).path}/plugin.js').deleteSync();
      r.repo(_a);
      // B fails on the first pass, so the repair is still owed after it.
      r.http.answer(Uri.parse(_b), FakeAnswer(status: 503));
      await r.catalog.update(_pass());
      expect((await r.plugin(_alpha))!.filesMissing, isTrue);

      await r.catalog.removeRepository(_a);
      r.repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_alpha, 1)],
        },
      );
      r.http.sent.clear();
      await r.catalog.update(_pass());

      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, '1');
      expect(row.repositoryUrl, _b);
    });

    test('a repair pending at its address, and its install row', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      await r.install(_alpha, from: _b, repositoryId: 'repo.b.test');
      File('${r.folder(_alpha).path}/plugin.js').deleteSync();
      r.repo(_a);
      r.http.answer(Uri.parse(_b), FakeAnswer(status: 503));
      await r.catalog.update(_pass());

      await r.catalog.removeRepository(_a);
      expect(
        [for (final failure in await r.failuresOf(_alpha)) failure.kind],
        [ExtensionFailureKinds.install],
      );
      r.repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_alpha, 1)],
        },
      );
      await r.catalog.update(_pass());

      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, '1');
      expect(row.repositoryUrl, _b);
    });

    test('an install row naming it, which a manual pass retries', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      await r.stores.plugins.setInstalled(
        _id(_alpha),
        version: '1',
        repositoryUrl: _b,
      );
      await r.stores.plugins.setUninstalled(_id(_alpha));
      await r.stores.failures.record(
        _id(_alpha),
        ExtensionFailureKinds.install,
        'it failed',
      );
      r.repo(_a);
      r.repo(
        _b,
        lists: {
          'https://b.test/plugins.json': [_entry(_alpha, 1)],
        },
      );

      await r.catalog.removeRepository(_a);
      expect(
        [for (final failure in await r.failuresOf(_alpha)) failure.kind],
        [ExtensionFailureKinds.install],
      );
      await r.catalog.update(
        _pass(priority: CallPriority.onScreen, retryFailed: true),
      );

      final row = (await r.plugin(_alpha))!;
      expect(row.installedVersion, '1');
      expect(row.repositoryUrl, _b);
    });
  });

  // Ruling 2H-48 NB2-2: an uninstall with no row has nothing to delete; a
  // folder with no row is the launch's to count.
  test('an uninstall of a plugin with no row deletes nothing', () async {
    final r = _Rig();
    final orphan = Directory('${r.root.path}/com.example.orphan')
      ..createSync(recursive: true);
    File('${orphan.path}/plugin.js').writeAsStringSync('//');

    await r.catalog.uninstall(_id('com.example.orphan'));

    expect(File('${orphan.path}/plugin.js').existsSync(), isTrue);
    expect(await r.plugin('com.example.orphan'), isNull);
  });

  // Ruling 2H-76 (the final review's I1): a repository's listing is bounded
  // as a whole. Each plugin list it names is fetched once, it names at most
  // kCatalogMaxListsPerRepository of them, and its fetches add up to at most
  // kCatalogListingFetchMaxBytes, counted as each arrives. The person's add
  // and the pass refuse it alike, typed, and store no listing.
  group("a repository's listing as a whole", () {
    test('the bounds are 64 lists and 8 MiB', () {
      expect(kCatalogMaxListsPerRepository, 64);
      expect(kCatalogListingFetchMaxBytes, 8 * 1024 * 1024);
    });

    test('a list named eight times is fetched once, and kept once', () async {
      const list = 'https://a.test/plugins.json';
      final r = _Rig();
      r.http.answer(
        Uri.parse(_a),
        _json(_manifest(List.filled(8, list), packageName: 'repo.a.test')),
      );
      r.http.answer(Uri.parse(list), _json([_entry(_alpha, 1)]));

      final view = await r.catalog.addRepository(_a, scope: CallScope());

      expect(r.http.sentTo(Uri.parse(list)), hasLength(1));
      expect([for (final package in view.packages) package.id], [_id(_alpha)]);
      final stored = jsonDecode((await r.listing(_a))!) as Map<String, Object?>;
      expect(stored['lists'], hasLength(1));

      final report = await r.catalog.update(_pass());

      expect(report.failures, isEmpty);
      expect(
        r.http.sentTo(Uri.parse(list)),
        hasLength(2),
        reason: 'once a check, though named eight times',
      );
    });

    test('one naming 64 lists is a repository, and one naming 65 is none, at '
        'its add and at a pass: none of its lists is fetched, and nothing is '
        'stored', () async {
      final r = _Rig();
      List<String> lists(String host, int count) => [
        for (var i = 0; i < count; i++) 'https://$host/list-$i.json',
      ];
      void serve(String url, int count) {
        final host = Uri.parse(url).host;
        r.http.answer(
          Uri.parse(url),
          _json(_manifest(lists(host, count), packageName: 'repo.$host')),
        );
        for (final list in lists(host, count)) {
          r.http.answer(Uri.parse(list), _json(<Object?>[]));
        }
      }

      int listsAsked(String host) => [
        for (final url in r.asked)
          if (url.startsWith('https://$host/list-')) url,
      ].length;

      serve(_a, 64);
      await r.catalog.addRepository(_a, scope: CallScope());
      expect(listsAsked('a.test'), 64);

      serve(_b, 65);
      final error = await _caught(
        r.catalog.addRepository(_b, scope: CallScope()),
      );
      expect(
        error,
        isA<CatalogNotARepository>()
            .having((e) => e.subject, 'subject', 'skystream:b.test')
            .having((e) => '${e.cause}', 'cause', contains('more than 64')),
      );
      expect(listsAsked('b.test'), 0);
      expect(await r.row(_b), isNull);

      // A's manifest names 65 now: the pass refuses it alike, and keeps what
      // A stored.
      final stored = await r.listing(_a);
      serve(_a, 65);
      final report = await r.catalog.update(_pass());

      expect(report.failures.single, isA<CatalogNotARepository>());
      expect(listsAsked('a.test'), 64, reason: 'none fetched by the pass');
      expect(await r.listing(_a), stored);
    });

    // [url]'s manifest, naming the lists `one`, `two` and `three`, served,
    // and how many bytes it is.
    (List<String>, int) manifestOf(_Rig r, String url) {
      final host = Uri.parse(url).host;
      final lists = [
        for (final name in ['one', 'two', 'three']) 'https://$host/$name.json',
      ];
      final manifest = _json(_manifest(lists, packageName: 'repo.$host'));
      r.http.answer(Uri.parse(url), manifest);
      return (lists, manifest.body.length);
    }

    // [lists] served so that, after a manifest of [manifestBytes], the
    // fetches come to the cap exactly once the third arrives; or, [over],
    // pass it by one byte as the second arrives. The first is at the
    // per-list cap, and the third is an empty list.
    void serveLists(
      _Rig r,
      List<String> lists,
      int manifestBytes, {
      bool over = false,
    }) {
      final before = manifestBytes + kCatalogListingMaxBytes;
      r.http
        ..answer(Uri.parse(lists[0]), _padded(kCatalogListingMaxBytes))
        ..answer(
          Uri.parse(lists[1]),
          _padded(
            over
                ? kCatalogListingFetchMaxBytes - before + 1
                : kCatalogListingFetchMaxBytes - before - 2,
          ),
        )
        ..answer(Uri.parse(lists[2]), _padded(2));
    }

    test('fetches adding up to 8 MiB are a listing, and one byte more is too '
        'large at once: no later list is fetched, and the add writes no '
        'row', () async {
      final r = _Rig();
      final (aLists, aBytes) = manifestOf(r, _a);
      serveLists(r, aLists, aBytes);
      final (bLists, bBytes) = manifestOf(r, _b);
      serveLists(r, bLists, bBytes, over: true);

      final view = await r.catalog.addRepository(_a, scope: CallScope());

      expect(view.url, _a);
      expect(await r.activeUrls(), [_a]);
      expect(
        [for (final list in aLists) r.http.sentTo(Uri.parse(list))],
        [hasLength(1), hasLength(1), hasLength(1)],
      );

      final error = await _caught(
        r.catalog.addRepository(_b, scope: CallScope()),
      );

      expect(
        error,
        isA<CatalogTooLarge>()
            .having((e) => e.limitBytes, 'limit', kCatalogListingFetchMaxBytes)
            .having((e) => e.subject, 'subject', 'skystream:b.test'),
      );
      expect(await r.row(_b), isNull);
      expect(
        [for (final list in bLists) r.http.sentTo(Uri.parse(list))],
        [hasLength(1), hasLength(1), isEmpty],
      );
    });

    test('a pass whose fetches pass 8 MiB refuses the listing typed, and '
        'keeps the one stored', () async {
      final r = _Rig();
      final (lists, bytes) = manifestOf(r, _a);
      serveLists(r, lists, bytes);
      await r.catalog.addRepository(_a, scope: CallScope());
      final stored = await r.listing(_a);
      serveLists(r, lists, bytes, over: true);

      final report = await r.catalog.update(_pass());

      expect(report.stopped, isFalse);
      expect(
        report.failures.single,
        isA<CatalogTooLarge>().having(
          (e) => e.limitBytes,
          'limit',
          kCatalogListingFetchMaxBytes,
        ),
      );
      expect(await r.listing(_a), stored);
      expect((await r.row(_a))!.lastError, isNotNull);
      expect(
        r.http.sentTo(Uri.parse(lists[2])),
        hasLength(1),
        reason: 'by the add alone: the pass stopped at the second',
      );
    });

    // Rulings 2H-78, 2H-79 (a) and 2H-83: what a build holds counts toward the
    // 8 MiB: the manifest and the bodies fetched, and the plugins stored for
    // the lists it keeps. What is replaced counts nothing.
    group('what a build holds counts', () {
      const one = 'https://a.test/one.json';
      const two = 'https://a.test/two.json';
      const three = 'https://a.test/three.json';
      final lists = [one, two, three];
      final etags = {one: '"o1"', two: '"t1"', three: '"h1"'};
      final manifest = _manifest(lists, packageName: 'repo.a.test');

      // A's stored listing, exactly [length] long: its manifest naming the
      // three lists, each with its etag, `one` offering alpha, with a text in
      // its entry that makes up the length.
      String storedOf(int length) {
        String of(int pad) => _listing(
          manifest,
          lists: {
            one: [
              {..._entry(_alpha, 1), 'description': 'x' * pad},
            ],
            two: const [],
            three: const [],
          },
          etags: etags,
        );
        final text = of(length - of(0).length);
        expect(text.length, length);
        return text;
      }

      // A's manifest and lists answering 304 to their stored etags, but for
      // [fresh], answered as given.
      void serve(_Rig r, {Map<String, FakeAnswer> fresh = const {}}) {
        r.http.route(
          Uri.parse(_a),
          (request) => request.headers['If-None-Match'] == '"m"'
              ? FakeAnswer(status: 304)
              : _json(manifest),
        );
        for (final list in lists) {
          r.http.route(
            Uri.parse(list),
            (request) =>
                fresh[list] ??
                (request.headers['If-None-Match'] == etags[list]
                    ? FakeAnswer(status: 304)
                    : _json(<Object?>[])),
          );
        }
      }

      List<int> listsAsked(_Rig r) => [
        for (final list in lists) r.http.sentTo(Uri.parse(list)).length,
      ];

      test(
        'a stored listing of exactly 8 MiB, its lists unchanged, checks; '
        'one character more is too large to write again, and is kept',
        () async {
          final r = _Rig();
          final exact = storedOf(kCatalogListingFetchMaxBytes);
          await r.seedRepo(_a, listing: exact, etag: '"m"');
          serve(r);

          final report = await r.catalog.update(_pass());

          expect(report.failures, isEmpty);
          expect(listsAsked(r), [1, 1, 1]);
          final checked = (await r.row(_a))!;
          expect(checked.lastCheckedAt, _now);
          expect(checked.lastUpdatedAt, _earlier, reason: 'nothing changed');
          expect(checked.lastError, isNull);
          expect(await r.listing(_a) == exact, isTrue);
          await r.stores.close();

          final over = _Rig();
          final stored = storedOf(kCatalogListingFetchMaxBytes + 1);
          await over.seedRepo(_a, listing: stored, etag: '"m"');
          serve(over);

          final refused = await over.catalog.update(_pass());

          expect(
            refused.failures.single,
            isA<CatalogTooLarge>()
                .having(
                  (e) => e.limitBytes,
                  'limit',
                  kCatalogListingFetchMaxBytes,
                )
                .having((e) => e.subject, 'subject', 'skystream:a.test'),
          );
          expect(await over.listing(_a) == stored, isTrue);
          expect((await over.row(_a))!.lastError, isNotNull);
        },
      );

      test('a pass that keeps old lists and fetches a new one checks at 8 MiB '
          'of kept and fetched text exactly; one byte more is too large at '
          'once, typed: no later list is fetched, and the stored listing is '
          'kept', () async {
        const storedLength = 6 * 1024 * 1024;
        // The manifest and the first list, as they are stored, then the
        // second as it arrives. The third's stored `[]` comes after it.
        final keptLength =
            jsonEncode(manifest).length +
            jsonEncode(
              ((jsonDecode(storedOf(storedLength)) as Map)['lists'] as List)
                  .first['plugins'],
            ).length;
        final fresh = kCatalogListingFetchMaxBytes - keptLength - 2;
        final r = _Rig();
        await r.seedRepo(_a, listing: storedOf(storedLength), etag: '"m"');
        serve(r, fresh: {two: _padded(fresh)});

        final report = await r.catalog.update(_pass());

        expect(report.failures, isEmpty);
        expect(listsAsked(r), [1, 1, 1]);
        expect((await r.row(_a))!.lastError, isNull);
        final written = jsonDecode((await r.listing(_a))!) as Map;
        expect(
          [for (final list in written['lists'] as List) list['etag']],
          ['"o1"', null, '"h1"'],
          reason: 'one and three kept, two fetched afresh',
        );
        await r.stores.close();

        final over = _Rig();
        final stored = storedOf(storedLength);
        await over.seedRepo(_a, listing: stored, etag: '"m"');
        serve(over, fresh: {two: _padded(fresh + 3)});

        final refused = await over.catalog.update(_pass());

        expect(
          refused.failures.single,
          isA<CatalogTooLarge>()
              .having(
                (e) => e.limitBytes,
                'limit',
                kCatalogListingFetchMaxBytes,
              )
              .having((e) => e.subject, 'subject', 'skystream:a.test'),
        );
        expect(listsAsked(over), [1, 1, 0], reason: 'three never fetched');
        expect(await over.listing(_a) == stored, isTrue);
        expect((await over.row(_a))!.lastError, isNotNull);
      });

      // Ruling 2H-83: what is replaced counts nothing.
      test('two lists of 2.2 MiB each update when both have changed, over the '
          'stored listing of the same size', () async {
        List<Map<String, Object?>> plugins(String pkg, int version) => [
          {..._entry(pkg, version), 'description': 'x' * (2200 * 1024)},
        ];
        final manifest = _manifest([one, two], packageName: 'repo.a.test');
        String listing(int version, Map<String, String> etags) => _listing(
          manifest,
          lists: {one: plugins(_alpha, version), two: plugins(_bravo, version)},
          etags: etags,
        );
        final r = _Rig();
        await r.seedRepo(_a, listing: listing(1, etags), etag: '"m"');
        r.http
          ..answer(Uri.parse(_a), FakeAnswer(status: 304))
          ..answer(Uri.parse(one), _json(plugins(_alpha, 2), etag: '"o2"'))
          ..answer(Uri.parse(two), _json(plugins(_bravo, 2), etag: '"t2"'));

        final report = await r.catalog.update(_pass());

        expect(report.failures, isEmpty);
        final row = (await r.row(_a))!;
        expect(row.lastError, isNull);
        expect(row.lastUpdatedAt, _now);
        final written = listing(2, {one: '"o2"', two: '"t2"'});
        expect(await r.listing(_a) == written, isTrue);
      });
    });

    // Rulings 2H-78 and 2H-79, (b): every listing the catalog writes is at
    // most 8 MiB, at one choke point. A re-encode can write what it was
    // handed several times longer: `1e20` as `100000000000000000000.0`.
    group('a listing as written is at most 8 MiB', () {
      // `1e20`, [count] times, then a plugin with a text of [pad] characters:
      // a JSON list whose re-encode is 24 characters to each `1e20`. Without
      // the plugin none of it would read, and it would be refused for that.
      String growing(int count, int pad) =>
          '[${'1e20,' * count}{"packageName":"$_alpha","x":"${'x' * pad}"}]';

      test("a repository's listing of exactly 8 MiB as written is added; one "
          'character more is too large, and the add writes no row', () async {
        const count = 349000;
        // [url]'s manifest, naming one list, which answers [list]: the
        // listing an add writes of it, as its build encodes it.
        String serve(_Rig r, String url, String list) {
          final host = Uri.parse(url).host;
          final at = 'https://$host/plugins.json';
          final manifest = _manifest([at], packageName: 'repo.$host');
          r.http
            ..answer(Uri.parse(url), _json(manifest))
            ..answer(
              Uri.parse(at),
              FakeAnswer.text(list, headers: jsonHeaders),
            );
          return jsonEncode({
            'manifest': manifest,
            'lists': [
              {'url': at, 'etag': null, 'plugins': jsonDecode(list)},
            ],
          });
        }

        final r = _Rig();
        final base = serve(r, _a, growing(count, 0)).length;
        final pad = kCatalogListingFetchMaxBytes - base;
        expect(pad, greaterThan(0));
        final exact = serve(r, _a, growing(count, pad));
        expect(exact.length, kCatalogListingFetchMaxBytes);
        expect(growing(count, pad).length, lessThan(2 * 1024 * 1024));

        await r.catalog.addRepository(_a, scope: CallScope());

        expect(await r.listing(_a), exact);

        serve(r, _b, growing(count, pad + 1));
        final error = await _caught(
          r.catalog.addRepository(_b, scope: CallScope()),
        );

        expect(
          error,
          isA<CatalogTooLarge>()
              .having(
                (e) => e.limitBytes,
                'limit',
                kCatalogListingFetchMaxBytes,
              )
              .having((e) => e.subject, 'subject', 'skystream:b.test'),
        );
        expect(await r.row(_b), isNull);
      });

      test("a collection's listing past 8 MiB as written is too large: its "
          'add writes no row and follows none it lists; at a pass, it fails '
          'its check and keeps what it stored', () async {
        // A manifest of under 2 MiB, listing [_b], whose `1e20`s write some
        // 8.4 MiB.
        final big = FakeAnswer.text(
          '{"name":"Col","packageName":"collection.col",'
          '"repos":["$_b"],"n":${growing(350000, 0)}}',
          headers: jsonHeaders,
        );
        final r = _Rig();
        r.repo(_b);
        r.http.answer(Uri.parse(_c), big);

        final error = await _caught(
          r.catalog.addRepository(_c, scope: CallScope()),
        );

        expect(
          error,
          isA<CatalogTooLarge>()
              .having(
                (e) => e.limitBytes,
                'limit',
                kCatalogListingFetchMaxBytes,
              )
              .having((e) => e.subject, 'subject', 'skystream:c.test'),
        );
        expect(await r.row(_c), isNull);
        expect(await r.row(_b), isNull);
        expect(r.http.sentTo(Uri.parse(_b)), isEmpty);

        // Added while small, then grown: the pass refuses it alike.
        r.collection(_c, name: 'Col', repos: [_b]);
        await r.catalog.addRepository(_c, scope: CallScope());
        final stored = await r.listing(_c);
        r.http.answer(Uri.parse(_c), big);

        final report = await r.catalog.update(_pass());

        expect(
          report.failures.single,
          isA<CatalogTooLarge>().having(
            (e) => e.subject,
            'subject',
            'skystream:c.test',
          ),
        );
        expect(await r.listing(_c), stored);
        expect((await r.row(_c))!.lastError, isNotNull);
      });

      test('a stored collection past 8 MiB, as an import may have left one, '
          'whose manifest answers 304 checks: the check writes no listing, '
          'and the bound is on what one writes', () async {
        final r = _Rig();
        final manifest = {
          'name': 'Col',
          'packageName': 'collection.col',
          'repos': [_b],
        };
        String of(int pad) =>
            jsonEncode({'manifest': manifest, 'pad': 'x' * pad});
        final stored = of(kCatalogListingFetchMaxBytes + 1 - of(0).length);
        expect(stored.length, kCatalogListingFetchMaxBytes + 1);
        await r.seedRepo(
          _c,
          kind: _collectionKind,
          listing: stored,
          etag: '"m"',
        );
        r.http.route(
          Uri.parse(_c),
          (request) => request.headers['If-None-Match'] == '"m"'
              ? FakeAnswer(status: 304)
              : _json(manifest),
        );
        r.repo(_b);

        final report = await r.catalog.update(_pass());

        expect(report.failures, isEmpty);
        final row = (await r.row(_c))!;
        expect(row.lastCheckedAt, _now);
        expect(row.lastError, isNull);
        expect(await r.listing(_c), stored);
      });
    });
  });

  // Plan 6C-1: an action reads the listings it needs one after another, each
  // with its own row, and keeps none of their texts.
  group('the stored listings are read one at a time', () {
    // The stored listing of [url], offering [pkg], of 16 KiB or more, which a
    // worker reads, when [large].
    String listing(String url, String pkg, {bool large = false}) => _listing(
      _manifest(
        ['$url/list.json'],
        name: 'Repo of $pkg',
        packageName: 'repo.$pkg',
      ),
      lists: {
        '$url/list.json': [
          {..._entry(pkg, 1), 'description': 'x' * (large ? 20000 : 1)},
        ],
      },
    );

    Future<WatchedRepositories> seed(_Rig r) async {
      await r.seedRepo(_a, listing: listing(_a, _alpha, large: true));
      await r.seedRepo(_b, position: 1, listing: listing(_b, _bravo));
      await r.seedRepo(
        _c,
        position: 2,
        listing: listing(_c, _charlie, large: true),
      );
      return WatchedRepositories(
        r.stores.db,
        decodedOn: () => debugSkyStreamListingReadOn,
        forget: () => debugSkyStreamListingReadOn = null,
      );
    }

    Map<String, List<String>> offered(List<CatalogRepositoryView> views) => {
      for (final view in views)
        view.url: [for (final package in view.packages) package.id.id],
    };

    test('by a look at them, a removal and a pass; an add adds up their '
        'lengths, one at a time', () async {
      final r = _Rig();
      final store = await seed(r);
      final catalog = r.relaunch(repositories: () => store);

      expect(offered(await catalog.repositories()), {
        _a: [_alpha],
        _b: [_bravo],
        _c: [_charlie],
      });
      expect(store.read, [_a, _b, _c]);

      await catalog.removeRepository(_b);
      for (final url in [_a, _c]) {
        r.repo(url, archives: false, lists: {'$url/list.json': []});
      }
      expect((await catalog.update(_pass())).failures, isEmpty);
      expect(store.mistakes, isEmpty);

      store.onlyMeasured = true;
      const added = 'https://d.test/repo.json';
      r.repo(added);
      await catalog.addRepository(added, scope: CallScope());
      expect(await r.activeUrls(), [_a, _c, added]);
      expect(store.mistakes, isEmpty);
    });

    test('an install and markSeen read the one listing they need', () async {
      final r = _Rig();
      final store = await seed(r);
      final catalog = r.relaunch(repositories: () => store);

      await catalog.markSeen(_c);
      expect((await r.stores.plugins.get(_id(_charlie)))?.seenAt, _now);
      r.archive(_entry(_bravo, 1)['url']! as String, _sky(_bravo));
      await catalog.install(_id(_bravo), repositoryUrl: _b, scope: CallScope());

      expect(store.read, [_c, _b]);
      expect(store.mistakes, isEmpty);
    });

    test('one that will not read spoils its own repository alone', () async {
      final r = _Rig();
      await seed(r);
      await r.stores.repositories.recordCheck(
        _system,
        _b,
        at: _earlier,
        listingJson: '{"manifest":{"name":"Cut off"',
      );

      expect(offered(await r.catalog.repositories()), {
        _a: [_alpha],
        _b: <String>[],
        _c: [_charlie],
      });
      expect(r.logs, [
        'SkyStream: skystream:b.test: its stored listing could not be read',
      ]);
    });

    test('a row that changes between two reads is shown as it then is, its '
        'listing its own, and one that goes is left out', () async {
      final r = _Rig();
      final store = await seed(r);
      store.before = (url) async {
        if (url == _b) {
          await r.stores.repositories.recordCheck(
            _system,
            _b,
            at: _now,
            name: 'Renamed',
            listingJson: listing(_b, _alpha),
          );
        }
        if (url == _c) await r.stores.repositories.remove(_system, _c);
      };

      final views = await r.relaunch(repositories: () => store).repositories();

      expect(offered(views), {
        _a: [_alpha],
        _b: [_alpha],
      });
      expect(views.last.name, 'Renamed');
      expect(views.last.lastCheckedAt, _now);
    });

    test('a pass never builds on a listing another than the one it read: the '
        'change made since stands', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: listing(_a, _alpha), etag: '"m"');
      r.http
        ..answer(Uri.parse(_a), FakeAnswer(status: 304))
        ..answer(Uri.parse('$_a/list.json'), _json([_entry(_alpha, 2)]));
      await r.catalog.repositories();
      final since = listing(_a, _bravo);
      final at = _earlier.add(const Duration(hours: 1));
      var steps = 0;

      final report = await r.catalog.update(
        _pass(
          beforeStep: () async {
            // The manifest, then its list.
            if (++steps == 2) {
              await r.stores.repositories.recordCheck(
                _system,
                _a,
                at: at,
                listingJson: since,
              );
            }
            return true;
          },
        ),
      );

      expect(steps, 2);
      expect(report.failures, isEmpty);
      expect(await r.listing(_a), since);
      final row = (await r.row(_a))!;
      expect(row.lastCheckedAt, at);
      expect(row.lastError, isNull);
    });
  });

  // Ruling 2H-79 (c) and (d), with Ruling 2H-80: a collection lists at most
  // 64 repositories, and the system's stored listings add up to at most
  // 16 MiB, every row the action read counted, only growth refused.
  group("a system's listings as a whole (Ruling 2H-79)", () {
    test('the bounds are 64 repositories and 16 MiB', () {
      expect(kCatalogMaxRepositoriesPerCollection, 64);
      expect(kCatalogSystemListingsMaxBytes, 16 * 1024 * 1024);
    });

    test('a collection listing 64 repositories, an address listed twice '
        'counted once, is a collection; one listing 65 is none, at its add '
        'and at a pass: none it lists is fetched, and the pass keeps what it '
        'stored', () async {
      final r = _Rig();
      List<String> repos(String host, int count) => [
        for (var i = 0; i < count; i++) 'https://$host-$i.test/repo.json',
      ];
      int listedAsked(String host) => [
        for (final url in r.asked)
          if (url.startsWith('https://$host-')) url,
      ].length;
      final sixtyFour = repos('c', 64);
      r.collection(_c, name: 'C', repos: [...sixtyFour, sixtyFour.first]);

      await r.catalog.addRepository(_c, scope: CallScope());

      expect((await r.row(_c))!.kind, _collectionKind);
      expect(listedAsked('c'), 64, reason: 'each followed once, none served');

      const d = 'https://d.test/repo.json';
      r.collection(d, name: 'D', repos: repos('d', 65));
      final error = await _caught(
        r.catalog.addRepository(d, scope: CallScope()),
      );
      expect(
        error,
        isA<CatalogNotARepository>()
            .having((e) => e.subject, 'subject', 'skystream:d.test')
            .having((e) => '${e.cause}', 'cause', contains('more than 64')),
      );
      expect(await r.row(d), isNull);
      expect(listedAsked('d'), 0);

      // C lists 65 now: the pass refuses it alike, and follows none.
      final stored = await r.listing(_c);
      r.collection(_c, name: 'C', repos: repos('c', 65));
      final asked = listedAsked('c');

      final report = await r.catalog.update(_pass());

      expect(report.failures.single, isA<CatalogNotARepository>());
      expect(await r.listing(_c), stored);
      expect((await r.row(_c))!.lastError, isNotNull);
      expect(listedAsked('c'), asked, reason: 'none fetched by the pass');
    });

    const fillers = [
      'https://filler-0.test/repo.json',
      'https://filler-1.test/repo.json',
      'https://filler-2.test/repo.json',
    ];

    // Repositories whose stored listings are exactly [length] long together,
    // beside the rows a test watches: they count toward the total, as every
    // action reads it. They are the last ones, each under the bound of one
    // listing, and their manifests and lists answer 304, so a pass leaves the
    // listings as they are.
    Future<void> filler(_Rig r, int length) async {
      var left = length;
      for (final (index, url) in fillers.indexed) {
        final host = Uri.parse(url).host;
        final list = 'https://$host/plugins.json';
        String of(int pad) => _listing(
          {
            ..._manifest([list], packageName: 'repo.$host'),
            'pad': 'x' * pad,
          },
          lists: {list: []},
          etags: {list: '"filler"'},
        );
        final own = left ~/ (fillers.length - index);
        final text = of(own - of(0).length);
        expect(text.length, own);
        left -= own;
        await r.seedRepo(
          url,
          position: 97 + index,
          listing: text,
          etag: '"filler"',
        );
        for (final at in [url, list]) {
          r.http.route(Uri.parse(at), (_) => FakeAnswer(status: 304));
        }
      }
    }

    // [url]'s repository, one list of [entries], served; and the listing an
    // add or a fresh check of it writes.
    String serveRepo(_Rig r, String url, List<Map<String, Object?>> entries) {
      final host = Uri.parse(url).host;
      final list = 'https://$host/plugins.json';
      final manifest = _manifest([list], packageName: 'repo.$host');
      r.http
        ..answer(Uri.parse(url), _json(manifest))
        ..answer(Uri.parse(list), _json(entries));
      return _listing(manifest, lists: {list: entries});
    }

    Matcher tooLarge(String subject) => isA<CatalogTooLarge>()
        .having((e) => e.limitBytes, 'limit', kCatalogSystemListingsMaxBytes)
        .having((e) => e.fault.code, 'code', CatalogFaultCode.noRoom)
        .having((e) => e.subject, 'subject', subject);

    test('an add that brings the total to 16 MiB exactly is added; one '
        'character more writes no row', () async {
      final r = _Rig();
      final entries = [_entry(_alpha, 1)];
      final listing = serveRepo(r, _a, entries);
      await filler(r, kCatalogSystemListingsMaxBytes - listing.length);

      await r.catalog.addRepository(_a, scope: CallScope());

      expect(await r.listing(_a), listing);
      await r.stores.close();

      final over = _Rig();
      serveRepo(over, _a, entries);
      await filler(over, kCatalogSystemListingsMaxBytes - listing.length + 1);

      final error = await _caught(
        over.catalog.addRepository(_a, scope: CallScope()),
      );

      expect(error, tooLarge('skystream:a.test'));
      expect(await over.row(_a), isNull);
    });

    test("a collection's add counts the repositories it lists: at 16 MiB "
        'exactly all are added, and one character more adds none, the '
        'collection included', () async {
      // C lists A and B; what the add writes is their three listings.
      Future<int> serveAll(_Rig r) async {
        r.collection(_c, name: 'C', repos: [_a, _b]);
        final collection = jsonEncode({
          'manifest': {
            'name': 'C',
            'packageName': 'collection.C',
            'repos': [_a, _b],
          },
        });
        return collection.length +
            serveRepo(r, _a, [_entry(_alpha, 1)]).length +
            serveRepo(r, _b, [_entry(_bravo, 1)]).length;
      }

      final r = _Rig();
      final written = await serveAll(r);
      await filler(r, kCatalogSystemListingsMaxBytes - written);

      await r.catalog.addRepository(_c, scope: CallScope());

      expect(await r.activeUrls(), unorderedEquals([...fillers, _c, _a, _b]));
      await r.stores.close();

      final over = _Rig();
      await serveAll(over);
      await filler(over, kCatalogSystemListingsMaxBytes - written + 1);

      final error = await _caught(
        over.catalog.addRepository(_c, scope: CallScope()),
      );

      expect(error, tooLarge('skystream:c.test'));
      expect(await over.activeUrls(), fillers, reason: 'nothing written');
      expect(await over.row(_c), isNull);
    });

    // A and B stored, each with one list of one plugin; A's list then offers
    // two, and B's manifest and list answer 304: the listing A's check
    // writes, the total before the pass less A's stored listing.
    Future<({String grown, int rest})> passOf(_Rig r) async {
      final a = _manifest([
        'https://a.test/plugins.json',
      ], packageName: 'repo.a.test');
      final b = _manifest([
        'https://b.test/plugins.json',
      ], packageName: 'repo.b.test');
      final storedB = _listing(
        b,
        lists: {
          'https://b.test/plugins.json': [_entry(_bravo, 1)],
        },
        etags: {'https://b.test/plugins.json': '"lb"'},
      );
      await r.seedRepo(
        _a,
        listing: _listing(
          a,
          lists: {
            'https://a.test/plugins.json': [_entry(_alpha, 1)],
          },
        ),
      );
      await r.seedRepo(_b, position: 1, listing: storedB, etag: '"b"');
      final grown = serveRepo(r, _a, [_entry(_alpha, 1), _entry(_charlie, 1)]);
      r.http
        ..route(
          Uri.parse(_b),
          (request) => request.headers['If-None-Match'] == '"b"'
              ? FakeAnswer(status: 304)
              : _json(b),
        )
        ..route(
          Uri.parse('https://b.test/plugins.json'),
          (request) => request.headers['If-None-Match'] == '"lb"'
              ? FakeAnswer(status: 304)
              : _json([_entry(_bravo, 1)]),
        );
      return (grown: grown, rest: storedB.length);
    }

    test("at a pass, a check that brings the total to 16 MiB exactly is "
        'written; one character more fails that check, keeping its stored '
        'listing, and the next repository is still checked', () async {
      final r = _Rig();
      final (:grown, :rest) = await passOf(r);
      await filler(r, kCatalogSystemListingsMaxBytes - rest - grown.length);

      final report = await r.catalog.update(_pass());

      expect(report.failures, isEmpty);
      expect(await r.listing(_a), grown);
      await r.stores.close();

      final over = _Rig();
      await passOf(over);
      final stored = await over.listing(_a);
      await filler(
        over,
        kCatalogSystemListingsMaxBytes - rest - grown.length + 1,
      );

      final refused = await over.catalog.update(_pass());

      expect(refused.failures.single, tooLarge('skystream:a.test'));
      expect(await over.listing(_a), stored);
      expect((await over.row(_a))!.lastError, isNotNull);
      final b = (await over.row(_b))!;
      expect(b.lastCheckedAt, _now, reason: 'B is still checked');
      expect(b.lastError, isNull);
    });

    test('a listing that replaces a larger stored one is written under a '
        'total that adding it would break', () async {
      final r = _Rig();
      final manifest = _manifest([
        'https://a.test/plugins.json',
      ], packageName: 'repo.a.test');
      final big = _listing(
        manifest,
        lists: {
          'https://a.test/plugins.json': [
            for (var i = 0; i < 200; i++) _entry('com.example.p$i', 1),
          ],
        },
      );
      await r.seedRepo(_a, listing: big);
      final smaller = serveRepo(r, _a, [_entry(_alpha, 1)]);
      // The total is 1 short of the limit: adding the smaller listing would
      // pass it, and putting it in place of the larger one does not.
      await filler(r, kCatalogSystemListingsMaxBytes - big.length - 1);

      final report = await r.catalog.update(_pass());

      expect(report.failures, isEmpty);
      expect(await r.listing(_a), smaller);
    });

    test('with stored rows past the total already, a check whose manifest and '
        'lists answer 304, or whose listing shrinks, is written; one whose '
        'listing grows fails', () async {
      final r = _Rig();
      List<Map<String, Object?>> entries(int n) => [
        for (var i = 0; i < n; i++) _entry('com.example.p$i', 1),
      ];
      // A answers 304; B shrinks from three plugins to one; C grows from one
      // to two.
      final manifestA = _manifest([
        'https://a.test/plugins.json',
      ], packageName: 'repo.a.test');
      final storedA = _listing(
        manifestA,
        lists: {'https://a.test/plugins.json': entries(1)},
        etags: {'https://a.test/plugins.json': '"la"'},
      );
      await r.seedRepo(_a, listing: storedA, etag: '"a"');
      r.http
        ..route(
          Uri.parse(_a),
          (request) => request.headers['If-None-Match'] == '"a"'
              ? FakeAnswer(status: 304)
              : _json(manifestA),
        )
        ..route(
          Uri.parse('https://a.test/plugins.json'),
          (request) => request.headers['If-None-Match'] == '"la"'
              ? FakeAnswer(status: 304)
              : _json(entries(1)),
        );
      final hostB = _manifest([
        'https://b.test/plugins.json',
      ], packageName: 'repo.b.test');
      await r.seedRepo(
        _b,
        position: 1,
        listing: _listing(
          hostB,
          lists: {'https://b.test/plugins.json': entries(3)},
        ),
      );
      final shrunk = serveRepo(r, _b, entries(1));
      final hostC = _manifest([
        'https://c.test/plugins.json',
      ], packageName: 'repo.c.test');
      final storedC = _listing(
        hostC,
        lists: {'https://c.test/plugins.json': entries(1)},
      );
      await r.seedRepo(_c, position: 2, listing: storedC);
      serveRepo(r, _c, entries(2));
      await filler(r, kCatalogSystemListingsMaxBytes + 1024 * 1024);

      final report = await r.catalog.update(_pass());

      expect(report.failures.single, tooLarge('skystream:c.test'));
      expect(await r.listing(_a), storedA);
      expect((await r.row(_a))!.lastError, isNull);
      expect((await r.row(_a))!.lastCheckedAt, _now);
      expect(await r.listing(_b), shrunk);
      expect((await r.row(_b))!.lastError, isNull);
      expect(await r.listing(_c), storedC);
      expect((await r.row(_c))!.lastError, isNotNull);
    });

    // Ruling 2H-82: a removal drops its row's listing and etags, so it frees
    // the room the row took; a re-add fetches afresh, in place.
    test('at the total, removing a repository lets through an add that needed '
        'its room', () async {
      final r = _Rig();
      final listing = serveRepo(r, _a, [_entry(_alpha, 1)]);
      const big = 'https://big.test/repo.json';
      String of(int pad) => jsonEncode({
        'manifest': _manifest([
          'https://big.test/plugins.json',
        ], packageName: 'repo.big.test'),
        'lists': const <Object?>[],
        'pad': 'x' * pad,
      });
      final length = kCatalogSystemListingsMaxBytes - listing.length + 1;
      await r.seedRepo(big, listing: of(length - of(0).length));
      expect((await r.listing(big))!.length, length);

      expect(
        await _caught(r.catalog.addRepository(_a, scope: CallScope())),
        tooLarge('skystream:a.test'),
      );

      await r.catalog.removeRepository(big);
      await r.catalog.addRepository(_a, scope: CallScope());

      expect(await r.listing(_a), listing);
      expect(await r.listing(big), isNull);
    });

    // [_a] stored at position 3, switched off, with a listing that holds a
    // list's etag and the manifest's etag on its row.
    Future<void> seedPlaced(_Rig r) async {
      const list = 'https://a.test/plugins.json';
      await r.seedRepo(
        _a,
        position: 3,
        listing: _listing(
          _manifest([list], packageName: 'repo.a.test'),
          lists: {
            list: [_entry(_alpha, 1)],
          },
          etags: {list: '"l1"'},
        ),
        etag: '"m1"',
      );
      await r.stores.repositories.setEnabled(_system, _a, false);
    }

    test("after a removal the row's listing and etags are gone, and it keeps "
        'its place and switch', () async {
      final r = _Rig();
      await seedPlaced(r);

      await r.catalog.removeRepository(_a);

      final row = (await r.row(_a))!;
      expect(row.state, _removed);
      expect(await r.listing(_a), isNull, reason: "the list's etag with it");
      expect(row.etag, isNull, reason: "the manifest's etag");
      expect((row.position, row.enabled), (3, false));
    });

    test('a re-add sends no conditional header, and comes back in place with '
        'its position and switch', () async {
      final r = _Rig();
      await seedPlaced(r);
      await r.catalog.removeRepository(_a);
      final listing = serveRepo(r, _a, [_entry(_alpha, 2)]);

      await r.catalog.addRepository(_a, scope: CallScope());

      for (final url in [_a, 'https://a.test/plugins.json']) {
        expect(
          r.http.sentTo(Uri.parse(url)).single.request.headers,
          isNot(contains('If-None-Match')),
          reason: url,
        );
      }
      final row = (await r.row(_a))!;
      expect(row.state, _active);
      expect((row.position, row.enabled), (3, false));
      expect(await r.listing(_a), listing);
    });

    test('a repository a pass would add from a collection, past the total, is '
        'not added, and is warned of as one whose fetch failed', () async {
      final r = _Rig();
      final manifest = {
        'name': 'C',
        'packageName': 'collection.C',
        'repos': [_b],
      };
      final storedC = jsonEncode({'manifest': manifest});
      await r.seedRepo(
        _c,
        kind: _collectionKind,
        listing: storedC,
        etag: '"c"',
      );
      r.http.route(
        Uri.parse(_c),
        (request) => request.headers['If-None-Match'] == '"c"'
            ? FakeAnswer(status: 304)
            : _json(manifest),
      );
      serveRepo(r, _b, [_entry(_bravo, 1)]);
      // At the limit already: B's listing, a new row's, is all growth.
      await filler(r, kCatalogSystemListingsMaxBytes - storedC.length);

      final report = await r.catalog.update(_pass());

      expect(report.failures, isEmpty);
      expect(await r.row(_b), isNull);
      expect(
        r.logs,
        contains(
          'SkyStream: skystream:b.test, which a collection lists, was not '
          'added (tooLarge)',
        ),
      );
      expect((await r.row(_c))!.lastCheckedAt, _now);
    });
  });

  // Ruling 2H-76 (the final review's I2): each fetch of a repository's step
  // is a step of the pass of its own, after its beforeStep, so the
  // scheduler's run limit bounds one fetch.
  group('each fetch a step of its own', () {
    test('the pass asks beforeStep before each fetch: each short-link '
        'spelling, the manifest and each plugin list', () async {
      final r = _Rig();
      await r.catalog.update(_pass());
      // A stored code, as 2C's import may keep one: its spellings are looked
      // up in turn, and the second leads to the repository.
      await r.seedRepo('Faraway');
      r.shortLink('https://cutt.ly/sky-faraway', 'https://u.test/repo.json');
      r.repo(
        'https://u.test/repo.json',
        lists: {'https://u.test/one.json': [], 'https://u.test/two.json': []},
      );
      final sentAtEachStep = <int>[];

      final report = await r.catalog.update(
        _pass(
          beforeStep: () async {
            sentAtEachStep.add(r.http.sent.length);
            return true;
          },
        ),
      );

      expect(report.failures, isEmpty);
      expect(r.asked, [
        'https://cutt.ly/sky-Faraway',
        'https://cutt.ly/sky-faraway',
        'https://u.test/repo.json',
        'https://u.test/one.json',
        'https://u.test/two.json',
      ]);
      expect(sentAtEachStep, [0, 1, 2, 3, 4], reason: 'one before each');
    });

    test('and so does each fetch of an address a collection newly '
        'lists', () async {
      final r = _Rig();
      await r.catalog.update(_pass());
      await r.seedRepo(_c, kind: _collectionKind);
      r.collection(_c, name: 'All', repos: [_a]);
      r.repo(
        _a,
        lists: {'https://a.test/one.json': [], 'https://a.test/two.json': []},
      );
      final sentAtEachStep = <int>[];

      final report = await r.catalog.update(
        _pass(
          beforeStep: () async {
            sentAtEachStep.add(r.http.sent.length);
            return true;
          },
        ),
      );

      expect(report.failures, isEmpty);
      expect(r.asked, [
        _c,
        _a,
        'https://a.test/one.json',
        'https://a.test/two.json',
      ]);
      expect(sentAtEachStep, [0, 1, 2, 3], reason: 'one before each');
      expect(await r.activeUrls(), unorderedEquals([_c, _a]));
    });

    test('a beforeStep that answers false before a plugin list stops the '
        'pass: no later fetch is sent, and nothing of its check is '
        'written', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      r.repo(_a);
      r.repo(
        _b,
        lists: {'https://b.test/one.json': [], 'https://b.test/two.json': []},
      );
      var steps = 0;

      // A's manifest and its list, B's manifest and its first list; then
      // false, before B's second list.
      final report = await r.catalog.update(
        _pass(beforeStep: () async => ++steps < 5),
      );

      expect(report.stopped, isTrue);
      expect(r.asked, [
        _a,
        'https://a.test/plugins.json',
        _b,
        'https://b.test/one.json',
      ]);
      // Plan 6C-3: a pass writes as it goes. Ruling 2H-8 had one commit at its
      // end, and a pass that stopped wrote nothing.
      expect(
        (await r.row(_a))!.lastCheckedAt,
        isNotNull,
        reason: "A's check stands",
      );
      expect((await r.row(_b))!.lastCheckedAt, isNull);
    });
  });

  // Ruling 2H-57 M1: the commit reads the pass's cancel first, under the
  // lock, before it takes what was staged, as CloudStream's does.
  test("a cancel that lands while a pass's install waits for the lock "
      'installs nothing, and deletes what was staged', () async {
    const list = 'https://a.test/plugins.json';
    const archive = 'https://cdn.test/repo/$_alpha-v2.sky';
    final r = _Rig();
    await r.seedRepo(_a);
    await r.install(_alpha, from: _a);
    r.repo(
      _a,
      lists: {
        list: [_entry(_alpha, 2)],
      },
    );
    final heldArchive = r.http.hold(Uri.parse(archive));
    final scope = CallScope();

    final passing = r.catalog.update(_pass(scope: scope));
    await heldArchive.reached;
    // A person's action holds the lock.
    final action = takeCatalogLock(r.catalog, r.held, [_a]);
    await action.reached;
    // The download lands and is staged; its commit then waits for the lock.
    heldArchive.release.complete(_zip(_sky(_alpha, version: 2)));
    await lockAwaited();
    expect(r.rootNames, contains(startsWith('.tmp-install-')));
    scope.cancel();
    action.release();
    final report = await passing;

    expect(report.stopped, isTrue);
    expect((await r.plugin(_alpha))!.installedVersion, '1');
    expect(r.js(_alpha), _jsOf(_alpha, 1));
    expect(r.rootNames, [_alpha], reason: 'what was staged is deleted');
    // Its check was written before the download (plan 6C-3; Ruling 2H-8 had
    // one commit at a pass's end).
    expect((await r.row(_a))!.lastCheckedAt, isNotNull);
  });

  // M2: once its commit has landed, an add returns normally. When its
  // read-back fails, its view is built from what its batch wrote, as
  // CloudStream's is (Ruling 2H-70).
  group('a landed add', () {
    String described(CatalogRepositoryView view) => [
      view.url,
      view.kind,
      view.name,
      view.position,
      view.enabled,
      view.lastCheckedAt,
      view.lastError,
      for (final package in view.packages)
        '${package.id} ${package.name} ${package.version} '
            '${package.installedVersion} ${package.enabled} '
            'new=${package.isNew} update=${package.updateAvailable}',
    ].join(' | ');

    // The add of [_a] through a catalog whose plugin rows cannot be read
    // once its commit has written, on [clock] when given, and the view a
    // catalog that reads them then gives.
    Future<(CatalogRepositoryView, CatalogRepositoryView)> addFailingBack(
      _Rig r, {
      Clock? clock,
    }) async {
      var written = false;
      final catalog = r.relaunch(
        plugins: () => written
            ? throw StateError('the rows cannot be read')
            : r.stores.plugins,
        writes: () {
          written = true;
          return r.stores.writes;
        },
        clock: clock,
      );
      final view = await catalog.addRepository(_a, scope: CallScope());
      expect(
        r.logs,
        contains(
          'SkyStream: skystream:a.test was added; its view could not be read '
          'back (StateError)',
        ),
      );
      final read = (await r.catalog.repositories()).singleWhere(
        (one) => one.url == _a,
      );
      return (view, read);
    }

    test('an add whose read-back fails after its commit returns the view '
        'its batch wrote, and its row stays written', () async {
      final r = _Rig();
      await r.seedRepo(_b, position: 4);
      await r.seedRepo(_c, state: _removed, position: 7);
      r.repo(
        _a,
        lists: {
          'https://a.test/plugins.json': [_entry(_alpha, 1), _entry(_bravo, 1)],
        },
      );

      final (view, read) = await addFailingBack(r);

      expect(described(view), described(read));
      expect(view.position, 8, reason: "the batch's position");
      expect(
        [for (final p in view.packages) p.isNew],
        [false, false],
        reason: 'a first look marks them seen',
      );
      expect((await r.row(_a))!.state, _active);
    });

    test('a removed repository added again whose read-back fails returns the '
        'view its batch wrote, in its place', () async {
      final r = _Rig();
      await r.stores.repositories.upsert(
        ExtensionRepository(
          system: _system,
          url: _a,
          kind: _repositoryKind,
          state: _removed,
          addedAt: _earlier,
          position: 2,
          name: 'Old name',
          enabled: false,
          lastCheckedAt: _earlier,
          lastUpdatedAt: _earlier,
          lastError: 'it could not be reached',
        ),
      );
      r.repo(
        _a,
        lists: {
          'https://a.test/plugins.json': [_entry(_alpha, 1)],
        },
      );

      final (view, read) = await addFailingBack(r);

      expect(described(view), described(read));
      expect(view.position, 2);
      expect(view.enabled, isFalse);
      expect(view.lastError, isNull);
    });

    test("on the app's kind of clock, local time to the microsecond, the "
        "view's times are the store's, UTC to the millisecond, as the "
        'read-back gives them (NR3-1)', () async {
      final r = _Rig();
      r.repo(_a);

      final (view, read) = await addFailingBack(
        r,
        clock: Clock.fixed(DateTime(2026, 11, 18, 12, 0, 0, 0, 123)),
      );

      expect(view.lastCheckedAt, read.lastCheckedAt);
      expect(view.lastCheckedAt!.isUtc, isTrue);
    });
  });
}
