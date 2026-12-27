// CloudStream's catalog (plan 2H-8; Rulings 2H-4, 2H-6, 2H-7, 2H-10, 2H-11,
// 2H-13, 2H-14, 2H-15, 2H-19, 2H-38, 2H-39 and 2H-45; Review Focus 1, 3 and
// 5): repositories added by v2's address rules, `.cs3` installs to a new
// path per version, staged and renamed into place at a commit, files deleted
// once the runtime lets go of them, the repositories plugins add, the
// reconcile and the sweep, the utility plugins once per pass, and the update
// pass, every write through a CatalogBatch commit under the catalog's
// lock. Over 2H-2's rig, and the runtime of the CloudStream rig, which plays
// the engine.
//
// Ported from v2's test/core/cloudstream/cloudstream_repository_test.dart and
// cloudstream_models_test.dart, hosts made synthetic, every repository, list
// and plugin built here: https fetch and save; a failed refresh keeps the
// plugins; bad entries skipped; plugin-added repositories except removed
// ones; keys across repositories; links and codes; the web-page message; the
// switch's refusal; and the prefix case, now that a CatalogError.message
// carries no `Exception:` prefix.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/cloudstream_catalog.dart'
    show debugCloudStreamListingsHeld;
import 'package:sky_extensions/src/catalog/cloudstream_listing.dart'
    show
        CloudStreamEntry,
        CloudStreamListFetched,
        CloudStreamListKept,
        buildCloudStreamListing,
        cloudStreamDetails,
        debugCloudStreamListingReadOn,
        readCloudStreamDocument,
        readCloudStreamInfos,
        readCloudStreamListing,
        readCloudStreamRow;
import 'package:sky_extensions/src/catalog/load_fault.dart'
    show storedFilesMissing;

import '../cloudstream/cloudstream_rig.dart'
    show CloudStreamRig, cloudStreamRig;
import 'catalog_race_rig.dart'
    show HeldRepositories, lockAwaited, takeCatalogLock;
import 'catalog_rig.dart';
import 'removed_as_before.dart';

const _cs = ExtensionSystem.cloudstream;
const _active = ExtensionRepository.activeState;
const _removed = ExtensionRepository.removedState;

/// The time the catalog under test reads: every write it makes is at it.
final _now = DateTime.utc(2026, 11, 18, 12);

/// When the rows a test starts with were written.
final _earlier = DateTime.utc(2026, 11, 1, 8);

const _a = 'https://a.test/repo.json';
const _b = 'https://b.test/repo.json';
const _c = 'https://c.test/repo.json';

String _host(String url) => Uri.parse(url).host;

/// The one plugin list a test's repository at [url] names by default.
String _list(String url) => 'https://${_host(url)}/plugins.json';

ExtensionId _id(String repo, String name) =>
    ExtensionIds.cloudStream(repo, name);

String _slug(String repo) => ExtensionIds.cloudStreamSlug(repo);

/// Where a test's plugin [name] at [version] is downloaded from.
String _fileUrl(String name, int version, {String host = 'a.test'}) =>
    'https://$host/$name-v$version.cs3';

/// [name] at [version] as a plugin list offers it.
Map<String, Object?> _plugin(
  String name,
  int version, {
  String host = 'a.test',
  String? internalName,
}) => {
  'internalName': internalName ?? name,
  'name': name,
  'url': _fileUrl(internalName ?? name, version, host: host),
  'version': version,
};

/// [name] at [version] as v2's `CsPluginInfo.toJson` wrote it.
Map<String, Object?> _info(
  String name,
  int version, {
  String host = 'a.test',
}) => {
  'internalName': name,
  'name': name,
  'url': _fileUrl(name, version, host: host),
  'version': version,
  'status': 1,
  'authors': <String>[],
  'description': null,
  'tvTypes': <String>[],
  'language': null,
  'iconUrl': null,
  'fileSize': null,
};

/// A listing as v2's `CsRepository.toJson` wrote it, which 2C imported.
String _v2Listing(String url, List<Map<String, Object?>> plugins) =>
    jsonEncode({
      'url': url,
      'name': 'Repo ${_host(url)}',
      'description': null,
      'iconUrl': null,
      'plugins': plugins,
    });

/// A listing as this catalog writes it: each of [lists]' plugins naming its
/// list, and each list's etag in [etags].
String _listing(
  String url,
  Map<String, List<Map<String, Object?>>> lists, {
  Map<String, String> etags = const {},
}) => jsonEncode({
  'url': url,
  'name': 'Repo ${_host(url)}',
  'description': null,
  'iconUrl': null,
  'plugins': [
    for (final MapEntry(key: list, value: plugins) in lists.entries)
      for (final plugin in plugins) {...plugin, 'pluginList': list},
  ],
  'listEtags': {for (final list in lists.keys) list: etags[list]},
});

/// A JSON answer of [body], with [etag] when given.
FakeAnswer _json(Object? body, {String? etag}) => FakeAnswer.json(
  body,
  headers: {
    ...jsonHeaders,
    'etag': ?etag == null ? null : [etag],
  },
);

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

/// Waits, in real time, until [condition] holds: at most 10 s.
Future<void> _until(FutureOr<bool> Function() condition) async {
  for (var i = 0; i < 2000 && !await condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(await condition(), isTrue, reason: 'it never came to hold');
}

/// [make]'s result, made without drift's warning of a second database: the
/// CloudStream rig opens one of its own beside the catalog rig's.
T _quietly<T>(T Function() make) => runZoned(
  make,
  zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
);

/// The isolate a large read runs on.
const _worker = 'cloudstream listing';

/// Whether this machine's temporary folder reads names ignoring case, as
/// macOS's APFS and Windows' NTFS do by default.
bool _caseInsensitiveVolume() {
  final dir = Directory.systemTemp.createTempSync('sky_case_');
  try {
    File('${dir.path}/probe').writeAsStringSync('x');
    return File('${dir.path}/PROBE').existsSync();
  } finally {
    dir.deleteSync(recursive: true);
  }
}

/// A staged file whose write stops half-way, as one does on a full disk:
/// its first half is written, then the write fails. Everything else it does
/// is [_real]'s.
final class _HalfWritten implements File {
  _HalfWritten(this._real);

  final File _real;

  @override
  String get path => _real.path;

  @override
  Uri get uri => _real.uri;

  @override
  Directory get parent => _real.parent;

  @override
  Future<bool> exists() => _real.exists();

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      _real.delete(recursive: recursive);

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    await _real.writeAsBytes(bytes.sublist(0, bytes.length ~/ 2), flush: true);
    throw FileSystemException(
      'No space left on device',
      path,
      const OSError('No space left on device', 28),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The stores of 2H-2's rig, the CloudStream folder under its folder, the
/// CloudStream rig's runtime, and the catalog under test over them, its
/// clock stopped at [_now].
final class _Rig {
  /// A rig whose catalog's utility step waits [waitQuiet] with no
  /// repository arriving, and [waitMost] at most (M4). The quiet is short
  /// unless given, so a pass that loads a utility plugin doesn't wait out the
  /// app's 2 s: a test of the wait gives its own. A quiet or a cap of 10 s
  /// or more is the CloudStream rig's fake time's, in [CloudStreamRig.run],
  /// and passes only as the test moves that time on.
  _Rig({
    this.waitQuiet = const Duration(milliseconds: 10),
    this.waitMost = const Duration(seconds: 30),
  }) : stores = catalogRig() {
    cs = _quietly(cloudStreamRig);
  }

  final CatalogRig stores;

  /// The utility step's wait: its quiet, and its cap.
  final Duration waitQuiet;
  final Duration waitMost;

  /// The CloudStream rig: the runtime the catalog reads, its engine played.
  late final CloudStreamRig cs;

  /// CloudStream's switch, read at each use.
  bool enabled = true;

  /// The catalog's log lines.
  final logs = <String>[];

  /// The repository store [catalog] reads, for [takeCatalogLock].
  late final HeldRepositories held = HeldRepositories(stores.db);

  late final Directory root = Directory(
    '${stores.root.path}/extensions/cloudstream',
  );

  late final CatalogShortcodes shortcodes = CatalogShortcodes(
    http: stores.http,
    scheduler: stores.scheduler,
  );

  late final CloudStreamCatalog catalog = relaunch();

  /// A catalog over these stores: [catalog], or, called again, a relaunch,
  /// its first pass still to reconcile and no repair owed. [folder],
  /// [runtime], [pluginRows] and [repositories] stand in for the CloudStream
  /// folder's, the runtime's, the plugin store's and the repository store's
  /// getters when given, and [clock] for the rig's.
  CloudStreamCatalog relaunch({
    Directory Function()? folder,
    CloudStreamRuntime Function()? runtime,
    ExtensionPluginStore Function()? pluginRows,
    ExtensionRepositoryStore Function()? repositories,
    Clock? clock,
  }) => CloudStreamCatalog(
    fetcher: stores.fetcher,
    shortcodes: shortcodes,
    runtime: runtime ?? () => cs.runtime,
    root: folder ?? () => root,
    repositories: repositories ?? () => held,
    plugins: pluginRows ?? () => stores.plugins,
    failures: () => stores.failures,
    writes: () => stores.writes,
    enabled: () => enabled,
    log: (line, {warning = false}) => logs.add(line),
    clock: clock ?? Clock.fixed(_now),
    waitQuiet: waitQuiet,
    waitMost: waitMost,
  );

  FakeCatalogHttp get http => stores.http;

  /// Serves the repository at [url]: a document named [name] whose plugin
  /// lists are [lists], each served at its address, with [etag]. With no
  /// lists it has one, empty. Each plugin's file is served unless [files] is
  /// false.
  void repo(
    String url, {
    String? name,
    Map<String, List<Map<String, Object?>>>? lists,
    bool files = true,
    String? etag,
  }) {
    final served = lists ?? {_list(url): <Map<String, Object?>>[]};
    http.answer(
      Uri.parse(url),
      _json({
        'name': name ?? 'Repo ${_host(url)}',
        'manifestVersion': 1,
        'pluginLists': served.keys.toList(),
      }, etag: etag),
    );
    for (final MapEntry(key: list, value: plugins) in served.entries) {
      http.answer(Uri.parse(list), _json(plugins));
      if (!files) continue;
      for (final plugin in plugins) {
        serveFile(plugin['url']! as String);
      }
    }
  }

  /// Serves a plugin's file at [url]: its bytes say which it is, and open as
  /// a zip's do.
  void serveFile(String url) =>
      http.answer(Uri.parse(url), FakeAnswer.text('PK cs3 at $url'));

  /// The repository row at [url] as 2C's import or an earlier pass left it:
  /// written at [_earlier], with [listing] stored then when given, and
  /// updated then unless [looked] is false (2C's import never updated it).
  Future<void> seedRepo(
    String url, {
    String state = _active,
    int position = 0,
    String? listing,
    String? etag,
    bool looked = true,
  }) async {
    final isBefore = state == _removed && listing != null;
    await stores.repositories.upsert(
      ExtensionRepository(
        system: _cs,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: isBefore ? _active : state,
        addedAt: _earlier,
        position: position,
        name: 'Repo ${_host(url)}',
        etag: etag,
      ),
    );
    if (listing == null) return;
    await stores.repositories.recordCheck(
      _cs,
      url,
      at: _earlier,
      listingJson: listing,
      updatedAt: looked ? _earlier : null,
    );
    if (isBefore) await removedAsBefore(stores.db, _cs, url);
  }

  /// [name] installed at [version] from [repo], its details as an install
  /// writes them, its file at [relative] (its own path for the version
  /// unless given) on disk unless [file] is false.
  Future<ExtensionId> install(
    String repo,
    String name, {
    int version = 12,
    bool file = true,
    List<Map<String, Object?>> providers = const [],
    int extractors = 0,
    bool? hasSettings,
    String? relative,
  }) async {
    final id = _id(repo, name);
    final path = relative ?? 'plugins/${_slug(repo)}/$name@$version.cs3';
    await stores.plugins.setInstalled(
      id,
      version: '$version',
      repositoryUrl: repo,
      name: name,
      detailsJson: jsonEncode({
        'info': _info(name, version, host: _host(repo)),
        'repositoryUrl': repo,
        'file': path,
        'providers': providers,
        'extractors': extractors,
        'hasSettings': ?hasSettings,
      }),
    );
    if (file) {
      fileAt(path)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('cs3 of $name v$version');
    }
    return id;
  }

  /// The file at [relative] under the CloudStream folder.
  File fileAt(String relative) => File('${root.path}/$relative');

  /// Where [name] at [version] from [repo] is installed.
  File fileOf(String repo, String name, int version) =>
      fileAt('plugins/${_slug(repo)}/$name@$version.cs3');

  /// The names of the files in [repo]'s plugin folder, sorted; staged ones
  /// too.
  List<String> filesOf(String repo) {
    final folder = Directory('${root.path}/plugins/${_slug(repo)}');
    return folder.existsSync() ? namesIn(folder) : const [];
  }

  Future<ExtensionPluginRecord?> plugin(ExtensionId id) =>
      stores.plugins.get(id);

  Future<Map<String, Object?>> details(ExtensionId id) async =>
      jsonDecode((await stores.plugins.details(id))!) as Map<String, Object?>;

  /// The row at [url], also of one that was removed there.
  Future<ExtensionRepository?> row(String url) =>
      stores.repositories.at(_cs, url);

  Future<List<String>> activeUrls() async => [
    for (final row in await stores.repositories.list(_cs))
      if (row.state == _active) row.url,
  ];

  Future<String?> storedListing(String url) =>
      stores.repositories.listing(_cs, url);

  /// The plugins the stored listing of [url] offers: `name vN (list)`.
  Future<List<String>> listed(String url) async => [
    for (final entry
        in readCloudStreamListing(await storedListing(url))?.entries ??
            const <CloudStreamEntry>[])
      '${entry.name} v${entry.version}${entry.list == null ? '' : ' (${entry.list})'}',
  ];

  Future<List<ExtensionFailureRecord>> failures() =>
      stores.failures.list(system: _cs);

  /// The requests sent to [url].
  int sentTo(String url) => http.sentTo(Uri.parse(url)).length;
}

/// The source the join would register for [id]'s row.
Future<CloudStreamPluginSource> _sourceOf(_Rig r, ExtensionId id) async {
  final row = (await r.plugin(id))!;
  final details = await r.stores.plugins.details(id);
  return (await CloudStreamPluginSource.readAll([
    (row, details),
  ], cloudStreamRoot: r.root.path)).single;
}

void main() {
  group('adding a repository', () {
    test('a repository is fetched over https and saved', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Alpha', 1)],
        },
      );

      final view = await r.catalog.addRepository(
        'http://a.test/repo.json',
        scope: CallScope(),
      );

      expect(view.url, _a);
      expect([for (final p in view.packages) p.name], ['Alpha']);
      expect(
        [for (final q in r.http.requests) q.url.scheme],
        ['https', 'https'],
      );
      final row = (await r.row(_a))!;
      expect(row.state, _active);
      expect(row.name, 'Repo a.test');
      expect(row.lastUpdatedAt, _now);
      final stored = jsonDecode((await r.storedListing(_a))!) as Map;
      expect(stored['url'], _a);
      expect(stored['name'], 'Repo a.test');
      expect((stored['plugins'] as List).single, {
        ..._info('Alpha', 1),
        'pluginList': _list(_a),
      });
      expect(stored['listEtags'], {_list(_a): null});
      expect(
        (await r.plugin(_id(_a, 'Alpha')))!.seenAt,
        _now,
        reason: "a first look stamps what it lists seen",
      );
    });

    test('a new one is appended after the others', () async {
      final r = _Rig();
      await r.seedRepo(_b, position: 4);
      r.repo(_a);
      await r.catalog.addRepository(_a, scope: CallScope());
      expect((await r.row(_a))!.position, 5);
    });

    test('an active one is refused, and nothing is sent; a removed one is '
        'added again in place, keeping its position and switch', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Alpha', 1)]));
      expect(
        await _caught(r.catalog.addRepository(_a, scope: CallScope())),
        isA<CatalogAlreadyAdded>(),
      );
      expect(r.http.requests, isEmpty);

      await r.seedRepo(_b, state: _removed, position: 3);
      await r.stores.repositories.setEnabled(_cs, _b, false);
      r.repo(
        _b,
        lists: {
          _list(_b): [_plugin('Beta', 2, host: 'b.test')],
        },
      );
      final view = await r.catalog.addRepository(_b, scope: CallScope());

      final row = (await r.row(_b))!;
      expect(row.state, _active);
      expect(row.position, 3);
      expect(row.enabled, isFalse);
      expect(view.packages.single.name, 'Beta');
      expect(await r.listed(_b), ['Beta v2 (${_list(_b)})']);
    });

    test('a removed one that is added again under another spelling marks '
        'nothing as new; under its own, what it lists since', () async {
      const spelledAnew = '$_b/';
      final r = _Rig()
        ..repo(
          _b,
          lists: {
            _list(_b): [_plugin('Beta', 1, host: 'b.test')],
          },
        );
      await r.catalog.addRepository(_b, scope: CallScope());
      final lists = {
        _list(_b): [
          _plugin('Beta', 1, host: 'b.test'),
          _plugin('Gamma', 1, host: 'b.test'),
        ],
      };
      r
        ..repo(_b, lists: lists)
        ..repo(spelledAnew, lists: lists);
      for (final (url, isGammaSeen) in [(_b, false), (spelledAnew, true)]) {
        for (final row in await r.stores.repositories.list(_cs)) {
          if (row.state == _active) await r.catalog.removeRepository(row.url);
        }
        await r.catalog.addRepository(url, scope: CallScope());
        expect((await r.plugin(_id(url, 'Beta')))?.seenAt, _now);
        expect(
          (await r.plugin(_id(url, 'Gamma')))?.seenAt,
          isGammaSeen ? _now : isNull,
        );
      }
    });

    test("an address that answers with a web page says so, not the parser's "
        'error, and the message carries no exception prefix', () async {
      final r = _Rig();
      r.http.answer(
        Uri.parse('https://web.test/repo.json'),
        FakeAnswer.text(
          '<!doctype html><html><head><title>Sign in</title></head></html>',
        ),
      );

      final error = await _caught(
        r.catalog.addRepository(
          'https://web.test/repo.json',
          scope: CallScope(),
        ),
      );

      expect(error, isA<CatalogNotARepository>());
      final message = (error as CatalogError).message;
      expect(message, contains('a web page, not a repository'));
      expect(message, isNot(contains('Exception')));
      expect(error.system, _cs);
      expect(await r.row('https://web.test/repo.json'), isNull);
    });

    test('a failed fetch writes nothing, and fails typed', () async {
      final r = _Rig();
      r.http.answer(Uri.parse(_a), FakeAnswer(status: 503));
      expect(
        await _caught(r.catalog.addRepository(_a, scope: CallScope())),
        isA<CatalogUnreachable>().having((e) => e.system, 'system', _cs),
      );
      expect(await r.row(_a), isNull);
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

  group('the parsers', () {
    final at = Uri.parse('https://a.test/SECRET/repo.json');

    test('a bare list is a plugin list named after its host; a map needs '
        'its plugin lists', () {
      final bare = parseCloudStreamRepository([
        _plugin('Zed', 1),
        _plugin('alpha', 2),
      ], url: at);
      expect(bare.name, 'a.test');
      expect(bare.pluginLists, isEmpty);
      expect([for (final p in bare.plugins!) p['name']], ['alpha', 'Zed']);

      final map = parseCloudStreamRepository({
        'name': 'Repo',
        'description': 'd',
        'pluginLists': [
          'https://a.test/one.json',
          3,
          'https://a.test/two.json',
        ],
      }, url: at);
      expect(map.name, 'Repo');
      expect(map.description, 'd');
      expect(map.pluginLists, [
        'https://a.test/one.json',
        'https://a.test/two.json',
      ]);
      expect(map.plugins, isNull);
      expect(
        parseCloudStreamRepository({
          'pluginLists': ['https://a.test/one.json'],
        }, url: at).name,
        'a.test',
      );
    });

    test('anything else is no repository, named by its host alone', () {
      for (final json in <Object?>[
        'text',
        3,
        null,
        <String, Object?>{},
        {'pluginLists': <Object?>[]},
        {'pluginLists': 'https://a.test/one.json'},
        {
          'name': 3,
          'pluginLists': ['https://a.test/one.json'],
        },
        {
          'iconUrl': 3,
          'pluginLists': ['https://a.test/one.json'],
        },
        {
          'description': 3,
          'pluginLists': ['https://a.test/one.json'],
        },
      ]) {
        expect(
          () => parseCloudStreamRepository(json, url: at),
          throwsA(
            isA<CatalogNotARepository>()
                .having((e) => e.subject, 'subject', 'cloudstream:a.test')
                .having((e) => e.message, 'message', isNot(contains('SECRET'))),
          ),
          reason: '$json',
        );
      }
    });

    test('a plugin list named twice is kept once, at its first place', () {
      const one = 'https://a.test/one.json';
      const two = 'https://a.test/two.json';
      expect(
        parseCloudStreamRepository({
          'pluginLists': [one, two, one, two, one],
        }, url: at).pluginLists,
        [one, two],
      );
    });

    test("a plugin list's entries read as v2's CsPluginInfo.toJson", () {
      expect(parseCloudStreamPlugins({'not': 'a list'}), isEmpty);
      expect(
        parseCloudStreamPlugins([
          {
            'internalName': 'Alpha',
            'url': _fileUrl('Alpha', 3),
            'version': 3.0,
            'status': 2,
            'tvTypes': ['Movie', 1],
            'language': 'en',
            'fileSize': 2048,
            'extra': 'dropped',
          },
        ]),
        [
          {
            'internalName': 'Alpha',
            'name': 'Alpha',
            'url': _fileUrl('Alpha', 3),
            'version': 3,
            'status': 2,
            'authors': <String>[],
            'description': null,
            'tvTypes': ['Movie'],
            'language': 'en',
            'iconUrl': null,
            'fileSize': 2048,
          },
        ],
      );
    });
  });

  group('links and codes', () {
    Future<String> resolve(_Rig r, String input) =>
        cloudStreamRepositoryAddress(
          input,
          r.shortcodes,
          priority: CallPriority.onScreen,
          scope: CallScope(),
        );

    test('repository links and addresses are read as CloudStream reads '
        'them', () async {
      final r = _Rig();
      const target = 'https://raw.example/a/b/repo.json';
      expect(
        await resolve(r, 'cloudstreamrepo://raw.example/a/b/repo.json'),
        target,
      );
      expect(
        await resolve(r, 'https://cs.repo/?raw.example/a/b/repo.json'),
        target,
      );
      // Without its `?`, as v2's pattern reads it too. The link is split so
      // the extension-link guard reads `cs.repo`'s address alone.
      expect(
        await resolve(
          r,
          'https://cs.repo/'
          'raw.example/a/b/repo.json',
        ),
        target,
      );
      expect(
        await resolve(r, 'cloudstreamrepo://http://raw.example/a/b/repo.json'),
        target,
      );
      expect(await resolve(r, ' raw.example/a/b/repo.json '), target);
      expect(await resolve(r, 'http://raw.example/a/b/repo.json'), target);
      expect(
        await _caught(resolve(r, '  ')),
        isA<CatalogNotARepository>().having((e) => e.system, 'system', _cs),
      );
      expect(r.http.requests, isEmpty, reason: 'none of those is looked up');
    });

    test(
      'a shortcode typed with capitals is tried in lower case too',
      () async {
        final r = _Rig();
        r.http.answer(
          Uri.parse('https://cutt.ly/terrarepo'),
          FakeAnswer(
            status: 302,
            headers: {
              'location': [_a],
            },
          ),
        );
        expect(await resolve(r, 'TerraRepo'), _a);
        expect(
          [
            for (final q in r.http.requests)
              if (q.url.host == 'cutt.ly') '${q.url}',
          ],
          ['https://cutt.ly/TerraRepo', 'https://cutt.ly/terrarepo'],
        );
      },
    );

    test('a code with `!` is looked up at py.md, and the address it leads to '
        'is stored, over https', () async {
      final r = _Rig();
      r.http.answer(
        Uri.parse('https://py.md/code'),
        FakeAnswer(
          status: 302,
          headers: {
            'location': ['http://b.test/repo.json'],
          },
        ),
      );
      r.repo(_b);
      final view = await r.catalog.addRepository('!code', scope: CallScope());
      expect(view.url, _b);
      expect(await r.activeUrls(), [_b]);
    });

    test("a code that doesn't exist is CloudStream's error, named by its "
        'shortener, with no exception prefix', () async {
      final r = _Rig();
      final error = await _caught(resolve(r, 'nothere'));
      expect(
        error,
        isA<CatalogNotARepository>()
            .having((e) => e.system, 'system', _cs)
            .having((e) => e.subject, 'subject', 'cloudstream:cutt.ly'),
      );
      expect((error as CatalogError).message, isNot(contains('Exception')));
    });

    test('a code whose service fails says why, as CloudStream', () async {
      for (final (reason, code) in [
        (ExtensionHttpReason.noHost, CatalogFaultCode.noHost),
        (ExtensionHttpReason.timeout, CatalogFaultCode.timeout),
      ]) {
        final r = _Rig();
        r.http.route(
          Uri.parse('https://cutt.ly/nothere'),
          (_) => throw ExtensionHttpException(
            'DioException [connection error]: SocketException',
            reason: reason,
          ),
        );
        final error = await _caught(resolve(r, 'nothere')) as CatalogError;
        expect((error.system, error.subject), (_cs, 'cloudstream:cutt.ly'));
        expect(
          error.fault,
          CatalogFault(
            kind: CatalogErrorKind.unreachable,
            code: code,
            host: 'cutt.ly',
          ),
        );
      }
    });
  });

  group("a repository's step", () {
    test('every active repository is checked', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      await r.seedRepo(_c, state: _removed, position: 2);
      r
        ..repo(_a)
        ..repo(_b)
        ..repo(_c);

      await r.catalog.update(_pass());

      expect(r.sentTo(_a), 1);
      expect(r.sentTo(_b), 1);
      expect(r.sentTo(_c), 0);
      expect((await r.row(_a))!.lastCheckedAt, _now);
      expect((await r.row(_b))!.lastCheckedAt, _now);
      expect((await r.row(_c))!.lastCheckedAt, isNull);
    });

    test('a refresh whose plugin lists all fail keeps the plugins it had, and '
        'records its error in lastError, never in a failure row', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Alpha', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      r.http.answer(Uri.parse(_list(_a)), FakeAnswer(status: 500));

      final report = await r.catalog.update(_pass());

      expect(report.failures.single, isA<CatalogUnreachable>());
      final row = (await r.row(_a))!;
      expect(row.lastError, contains('could not be reached'));
      expect(row.lastCheckedAt, _now);
      expect(await r.listed(_a), ['Alpha v1 (${_list(_a)})']);
      expect(await r.failures(), isEmpty);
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

    test('a plugin entry that does not read is dropped alone, the rest kept '
        'and sorted by name', () async {
      final r = _Rig();
      r.repo(_a, files: false);
      r.http.answer(
        Uri.parse(_list(_a)),
        _json([
          {'internalName': 'NoUrl', 'name': 'NoUrl', 'version': 1},
          {'url': _fileUrl('Nameless', 1)},
          {'internalName': 5, 'name': 'Five', 'url': _fileUrl('Five', 1)},
          {'internalName': 'Text', 'url': _fileUrl('Text', 1), 'version': '2'},
          'not a plugin',
          {'name': 'NameOnly', 'url': _fileUrl('NameOnly', 3), 'version': 3},
          {'internalName': 'zeta', 'name': 'Zeta', 'url': _fileUrl('zeta', 1)},
          {
            'internalName': 'Beta',
            'name': 'beta',
            'url': _fileUrl('Beta', 2),
            'version': 2,
            'authors': ['a', 3],
            'iconUrl': 'https://icons.test/beta?sz=%size%',
          },
        ]),
      );

      await r.catalog.addRepository(_a, scope: CallScope());

      final stored = (await r.storedListing(_a))!;
      final listing = readCloudStreamListing(stored)!;
      expect(
        [for (final entry in listing.entries) entry.name],
        ['beta', 'NameOnly', 'Zeta'],
        reason: 'the rest, sorted by name ignoring case',
      );
      final beta = (await readCloudStreamInfos(stored, [
        listing.entries.first,
      ])).single!;
      expect(beta['authors'], ['a']);
      expect(beta['iconUrl'], 'https://icons.test/beta?sz=128');
      expect(listing.entries[1].internalName, 'NameOnly');
      expect(listing.entries.last.version, 0);
    });

    test('a list that fails, or answers no list, keeps its stored plugins and '
        'its etag, and a 304 keeps its own', () async {
      final r = _Rig();
      const l1 = 'https://a.test/one.json';
      const l2 = 'https://a.test/two.json';
      await r.seedRepo(
        _a,
        etag: 'doc-1',
        listing: _listing(
          _a,
          {
            l1: [_info('Alpha', 1)],
            l2: [_info('Beta', 1)],
          },
          etags: {l1: 'e1', l2: 'e2'},
        ),
      );
      r.http.answer(
        Uri.parse(_a),
        _json({
          'name': 'Repo a.test',
          'pluginLists': [l1, l2],
        }, etag: 'doc-2'),
      );
      r.http.answer(Uri.parse(l1), _json([_plugin('Alpha', 2)], etag: 'e1b'));
      r.http.answer(Uri.parse(l2), FakeAnswer(status: 500));

      final report = await r.catalog.update(_pass());

      expect(report.failures, isEmpty, reason: 'one list read');
      expect(await r.listed(_a), ['Alpha v2 ($l1)', 'Beta v1 ($l2)']);
      var stored = readCloudStreamListing(await r.storedListing(_a))!;
      expect(stored.listEtags, {l1: 'e1b', l2: 'e2'});
      expect((await r.row(_a))!.etag, 'doc-2');

      for (final answer in [
        _json({'not': 'a list'}),
        FakeAnswer.text('not json at all', headers: jsonHeaders),
        FakeAnswer.text('<html>a login</html>', headers: htmlHeaders),
      ]) {
        r.http.answer(Uri.parse(l2), answer);
        await r.catalog.update(_pass());
        expect(await r.listed(_a), ['Alpha v2 ($l1)', 'Beta v1 ($l2)']);
        stored = readCloudStreamListing(await r.storedListing(_a))!;
        expect(stored.listEtags![l2], 'e2');
      }

      // A 304 on the first list keeps its plugins too, sent its own etag.
      final sentEtags = <String?>[];
      r.http.route(Uri.parse(l1), (request) {
        sentEtags.add(request.headers['If-None-Match']);
        return FakeAnswer(status: 304);
      });
      r.http.answer(Uri.parse(l2), _json([_plugin('Beta', 3)], etag: 'e2b'));
      await r.catalog.update(_pass());
      expect(sentEtags, ['e1b']);
      expect(await r.listed(_a), ['Alpha v2 ($l1)', 'Beta v3 ($l2)']);
      stored = readCloudStreamListing(await r.storedListing(_a))!;
      expect(stored.listEtags, {l1: 'e1b', l2: 'e2b'});
    });

    test('the step fails only when none of its lists reads', () async {
      final r = _Rig();
      const l1 = 'https://a.test/one.json';
      const l2 = 'https://a.test/two.json';
      await r.seedRepo(
        _a,
        listing: _listing(_a, {
          l1: [_info('Alpha', 1)],
          l2: [_info('Beta', 1)],
        }),
      );
      r.http.answer(
        Uri.parse(_a),
        _json({
          'name': 'Repo a.test',
          'pluginLists': [l1, l2],
        }),
      );
      r.http.answer(Uri.parse(l1), FakeAnswer(status: 500));
      r.http.answer(Uri.parse(l2), _json({'not': 'a list'}));

      final report = await r.catalog.update(_pass());

      expect(report.failures.single, isA<CatalogUnreachable>());
      expect((await r.row(_a))!.lastError, isNotNull);
      expect(await r.listed(_a), ['Alpha v1 ($l1)', 'Beta v1 ($l2)']);
    });

    test('a list of strange entries alone, beside one that fails, fails the '
        'step only with nothing to keep', () async {
      const l1 = 'https://a.test/one.json';
      const l2 = 'https://a.test/two.json';
      for (final kept in [true, false]) {
        final r = _Rig();
        await r.seedRepo(
          _a,
          listing: kept
              ? _listing(_a, {
                  l1: [_info('Alpha', 1)],
                  l2: [_info('Beta', 1)],
                })
              : null,
        );
        r.http
          ..answer(
            Uri.parse(_a),
            _json({
              'name': 'Repo a.test',
              'pluginLists': [l1, l2],
            }),
          )
          ..answer(Uri.parse(l1), FakeAnswer(status: 500))
          ..answer(Uri.parse(l2), _json([7, 'x']));

        final report = await r.catalog.update(_pass());

        final error = (await r.row(_a))!.lastError;
        if (kept) {
          expect(error, isNull);
          expect(report.failures, isEmpty);
          // The strange list gives none, as beside a good one.
          expect(await r.listed(_a), ['Alpha v1 ($l1)']);
        } else {
          expect(
            catalogFaultOf(error!),
            CatalogFault(
              kind: CatalogErrorKind.notARepository,
              code: CatalogFaultCode.broken,
            ),
          );
          expect(await r.storedListing(_a), isNull);
        }
      }
    });

    test('a list that became strange entries, or a page, changes nothing that '
        'was there', () async {
      for (final (body, code, why) in [
        ('[7, {}]', CatalogFaultCode.broken, 'none of its plugins can be read'),
        (
          '<html><p>',
          CatalogFaultCode.webPage,
          'the address answered with a web page, not a list',
        ),
      ]) {
        final r = _Rig();
        final listing = _listing(_a, {
          _list(_a): [_info('Test', 12)],
        });
        await r.seedRepo(_a, listing: listing, etag: 'm');
        final id = await r.install(_a, 'Test');
        r
          ..repo(_a, name: 'Another name')
          ..http.answer(Uri.parse(_list(_a)), FakeAnswer.text(body));
        final before = (await r.row(_a))!;
        final details = await r.details(id);

        final report = await r.catalog.update(_pass());

        final row = (await r.row(_a))!;
        expect(report.failures.single.fault.code, code);
        expect(
          row.lastError,
          'notARepository: [${code.name}] cloudstream:a.test is not a '
          'repository: $why',
        );
        expect(row.lastCheckedAt, _now);
        expect(
          (row.name, row.etag, row.lastUpdatedAt, row.state),
          (before.name, before.etag, before.lastUpdatedAt, before.state),
        );
        expect(await r.storedListing(_a), listing);
        expect((await r.plugin(id))!.installedVersion, '12');
        expect(await r.details(id), details);
        expect(r.filesOf(_a), ['Test@12.cs3']);
      }
    });

    test('a 304 on the document still checks each list on its own etag, and '
        'a document that is a list is kept whole on its 304', () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        etag: 'doc-1',
        listing: _listing(
          _a,
          {
            _list(_a): [_info('Alpha', 1)],
          },
          etags: {_list(_a): 'e1'},
        ),
      );
      final docEtags = <String?>[];
      r.http.route(Uri.parse(_a), (request) {
        docEtags.add(request.headers['If-None-Match']);
        return FakeAnswer(status: 304);
      });
      r.http.answer(Uri.parse(_list(_a)), _json([_plugin('Alpha', 2)]));

      await r.catalog.update(_pass());

      expect(docEtags, ['doc-1']);
      expect(await r.listed(_a), ['Alpha v2 (${_list(_a)})']);

      // A repository that is a plugin list itself.
      await r.seedRepo(_b, position: 1);
      r.http.answer(
        Uri.parse(_b),
        _json([_plugin('Beta', 1, host: 'b.test')], etag: 'bare-1'),
      );
      await r.catalog.update(_pass());
      expect(await r.listed(_b), ['Beta v1']);
      expect(
        readCloudStreamListing(await r.storedListing(_b))!.listEtags,
        isEmpty,
      );
      r.http.route(Uri.parse(_b), (request) {
        expect(request.headers['If-None-Match'], 'bare-1');
        return FakeAnswer(status: 304);
      });
      await r.catalog.update(_pass());
      expect(await r.listed(_b), ['Beta v1']);
      expect(r.sentTo(_list(_b)), 0);
    });

    test('a listing of 16 KiB or more is read and built off the UI '
        'isolate', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [for (var i = 0; i < 300; i++) _plugin('Plugin$i', 1)],
        },
      );
      await r.catalog.update(_pass());
      expect(debugCloudStreamListingReadOn, 'cloudstream listing');

      debugCloudStreamListingReadOn = null;
      await r.catalog.repositories();
      expect(debugCloudStreamListingReadOn, 'cloudstream listing');

      // A repository that is a plugin list itself, read with its document.
      await r.seedRepo(_b, position: 1);
      r.http.answer(
        Uri.parse(_b),
        _json([for (var i = 0; i < 300; i++) _plugin('Bare$i', 1)]),
      );
      debugCloudStreamListingReadOn = null;
      await r.catalog.update(_pass());
      expect(debugCloudStreamListingReadOn, 'cloudstream listing');
      expect(await r.listed(_b), hasLength(300));
    });

    test(
      "a fetch's source is the address fetched, named by its host, and no "
      'stored path or query reaches a log line, a row or a message',
      () async {
        final r = _Rig();
        const secret = 'https://a.test/SECRET/repo.json?key=SECRET';
        await r.seedRepo(secret);
        r.http.answer(Uri.parse(secret), FakeAnswer(status: 500));
        final report = await r.catalog.update(_pass());

        await r.catalog.repositoryAdded(
          const CloudStreamRepositoryAdded(
            url: 'https://b.test/SECRET/repo.json?token=SECRET',
          ),
        );

        final calls = [
          for (final call in r.stores.scheduler.calls) call.extension,
        ];
        expect(calls.first, const ExtensionId(_cs, secret));
        expect(calls.first.label, 'cloudstream:a.test');
        final row = (await r.row(secret))!;
        for (final text in [
          row.lastError!,
          for (final error in report.failures) ...[
            error.message,
            error.subject,
          ],
          ...r.logs,
          for (final request in r.http.requests) ?request.checkSource,
        ]) {
          expect(text, isNot(contains('SECRET')), reason: text);
        }
        expect(r.logs, isNotEmpty);
      },
    );
  });

  group('the pass', () {
    test('an update goes to a new path and keeps the old providers', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(
        _a,
        'Test',
        providers: [
          {'name': 'Test', 'mainUrl': 'https://test.test'},
        ],
        extractors: 1,
        hasSettings: true,
      );
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 13)],
        },
      );

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Test']);
      final row = (await r.plugin(id))!;
      expect(row.installedVersion, '13');
      expect(row.repositoryUrl, _a);
      final details = await r.details(id);
      expect(details['file'], 'plugins/${_slug(_a)}/Test@13.cs3');
      expect(details['repositoryUrl'], _a);
      expect((details['info']! as Map)['version'], 13);
      expect(details['providers'], [
        {'name': 'Test', 'mainUrl': 'https://test.test'},
      ]);
      expect(details['extractors'], 1);
      expect(details.containsKey('hasSettings'), isFalse);
      expect(details['hadSettings'], isTrue);
      expect(r.fileOf(_a, 'Test', 13).readAsStringSync(), contains('Test-v13'));
      expect(
        r.fileOf(_a, 'Test', 12).existsSync(),
        isTrue,
        reason: 'the old file is left for its release',
      );
      expect(r.filesOf(_a), ['Test@12.cs3', 'Test@13.cs3']);

      await r.catalog.fileReleased(r.fileOf(_a, 'Test', 12).path);
      expect(r.filesOf(_a), ['Test@13.cs3']);
    });

    test('what a version had is remembered over two updates of which none was '
        'ever loaded, and a load has the last word (plan 6D-R8)', () async {
      Future<Map<String, Object?>> updated(Map<String, Object?>? from) async =>
          jsonDecode(
            await cloudStreamDetails(
              info: _info('Test', 2),
              repositoryUrl: _a,
              file: 'plugins/x/Test@2.cs3',
              previous: from == null ? null : jsonEncode(from),
            ),
          ) as Map<String, Object?>;

      final once = await updated({'hasSettings': true});
      expect(once, isNot(contains('hasSettings')));
      expect(once['hadSettings'], isTrue);
      expect((await updated(once))['hadSettings'], isTrue);
      expect(
        (await updated({...once, 'hasSettings': false}))['hadSettings'],
        isFalse,
      );
      expect(await updated({}), isNot(contains('hadSettings')));
      expect(await updated(null), isNot(contains('hadSettings')));
    });

    test("an update's details hold all the listing says of the plugin, whether "
        'the check found a new listing or the one stored; a row changed since '
        'fails its own download alone', () async {
      Map<String, Object?> full(String name, String url) => {
        ..._info(name, 13, host: _host(url)),
        'authors': ['somebody'],
        'description': 'Of $name',
        'fileSize': 5,
      };
      final r = _Rig();
      final ids = <String, ExtensionId>{};
      const names = {_a: 'Alpha', _b: 'Bravo', _c: 'Charlie'};
      for (final (index, MapEntry(key: url, value: name))
          in names.entries.indexed) {
        // A's listing is new to the pass; B's and C's are stored already.
        await r.seedRepo(
          url,
          position: index,
          listing: url == _a
              ? null
              : _listing(url, {
                  _list(url): [full(name, url)],
                }),
        );
        ids[url] = await r.install(url, name);
        r.repo(
          url,
          lists: {
            _list(url): [full(name, url)],
          },
        );
      }
      var steps = 0;

      final report = await r.catalog.update(
        _pass(
          beforeStep: () async {
            // The reconcile, a document and a list of each, then a download
            // each: as the first of those starts, C's list is another, that
            // has no such plugin.
            if (++steps == 8) {
              await r.stores.repositories.recordCheck(
                _cs,
                _c,
                at: _earlier.add(const Duration(hours: 1)),
                listingJson: _listing(_c, {
                  _list(_c): [full('Delta', _c)],
                }),
                updatedAt: _earlier.add(const Duration(hours: 1)),
              );
            }
            return true;
          },
        ),
      );

      expect(debugCloudStreamListingsHeld, (await r.storedListing(_a))!.length);
      expect(report.updated, ['Alpha', 'Bravo']);
      expect((await r.details(ids[_a]!))['info'], full('Alpha', _a));
      expect((await r.details(ids[_b]!))['info'], full('Bravo', _b));
      expect(report.failures.single, isA<CatalogUnexpected>());
      expect((await r.plugin(ids[_c]!))!.installedVersion, '12');
      expect(r.sentTo(_fileUrl('Charlie', 13, host: 'c.test')), 0);
    });

    test("an update's details of 16 KiB or more are built off the UI "
        'isolate', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final providers = [
        for (var i = 0; i < 200; i++)
          {
            'name': 'Provider $i',
            'mainUrl': 'https://provider$i.test/a/long/enough/path',
            'sections': ['Latest', 'Popular', 'Trending'],
          },
      ];
      final id = await r.install(_a, 'Test', providers: providers);
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 13)],
        },
      );
      expect(jsonEncode(providers).length, greaterThan(16 * 1024));

      await r.catalog.update(_pass());

      expect(debugCloudStreamListingReadOn, 'cloudstream listing');
      expect((await r.details(id))['providers'], providers);
    });

    test('the pass takes the highest newer version', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      r.repo(
        _a,
        lists: {
          _list(_a): [
            _plugin('Test', 13),
            _plugin('Test', 14),
            _plugin('Test', 11),
          ],
        },
      );

      await r.catalog.update(_pass());

      expect((await r.plugin(id))!.installedVersion, '14');
      expect(r.sentTo(_fileUrl('Test', 14)), 1);
      expect(r.sentTo(_fileUrl('Test', 13)), 0);
    });

    test('a listing entry at the installed version, or below it, is no '
        'update, and nothing is downloaded', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 12), _plugin('Test', 3)],
        },
      );
      final report = await r.catalog.update(_pass());
      expect(report.updated, isEmpty);
      expect((await r.plugin(id))!.installedVersion, '12');
      expect(r.sentTo(_fileUrl('Test', 12)), 0);
    });

    test("plugins are told apart across repositories, and an update comes from "
        "the install's own repository alone", () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      final mine = await r.install(_a, 'Alpha', version: 1);
      r
        ..repo(
          _a,
          lists: {
            _list(_a): [_plugin('Alpha', 2)],
          },
        )
        ..repo(
          _b,
          lists: {
            _list(_b): [_plugin('Alpha', 9, host: 'b.test')],
          },
        );
      final fork = _id(_b, 'Alpha');
      expect(fork, isNot(mine));

      await r.catalog.update(_pass());
      final views = {
        for (final view in await r.catalog.repositories()) view.url: view,
      };

      expect((await r.plugin(mine))!.installedVersion, '2');
      expect((await r.plugin(fork))?.installed ?? false, isFalse);
      final ours = views[_a]!.packages.single;
      expect(ours.id, mine);
      expect(ours.installedVersion, '2');
      expect(ours.updateAvailable, isFalse);
      final theirs = views[_b]!.packages.single;
      expect(theirs.id, fork);
      expect(theirs.installedVersion, isNull);
      expect(theirs.updateAvailable, isFalse);
    });

    test("an imported repository's first check is silent", () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        looked: false,
        listing: _v2Listing(_a, [_info('Alpha', 1)]),
      );
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 1), _plugin('Bravo', 1)],
        },
      );

      final first = await r.catalog.update(_pass());

      expect(first.newPlugins, isEmpty);
      expect((await r.plugin(_id(_a, 'Alpha')))!.seenAt, _now);
      expect((await r.plugin(_id(_a, 'Bravo')))!.seenAt, _now);
      expect((await r.row(_a))!.lastUpdatedAt, _now);
      expect(readCloudStreamListing(await r.storedListing(_a))!.listEtags, {
        _list(_a): null,
      });

      // Later, a plugin it lists for the first time is news, once.
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [
            _plugin('Alpha', 1),
            _plugin('Bravo', 1),
            _plugin('Charlie', 1),
          ],
        },
      );
      final second = await r.catalog.update(_pass());
      expect(second.newPlugins, {
        'Repo a.test': ['Charlie'],
      });
      final third = await r.catalog.update(_pass());
      expect(third.newPlugins, isEmpty);
    });

    // Plan 2J (Ruling 2J-32 (7)): news is told "in" its source, so a source
    // with no name is told by its host, never by a blank.
    test("a nameless repository's new plugin is told under its host", () async {
      final r = _Rig();
      r.repo(
        _a,
        name: '',
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      r.repo(
        _a,
        name: '',
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 1), _plugin('Bravo', 1)],
        },
      );

      final report = await r.catalog.update(_pass());

      expect(report.newPlugins, {
        'a.test': ['Bravo'],
      });
    });

    // Ruling 2J-37 (1): a nameless repository whose address holds a key is
    // told under its host alone: never its user, password, port or path.
    test('a nameless repository whose address holds a key is told under its '
        'host alone', () async {
      final r = _Rig();
      const keyed = 'https://user:k3y@a.test:8443/k3y/repo.json';
      r.repo(
        keyed,
        name: '',
        files: false,
        lists: {
          _list(keyed): [_plugin('Alpha', 1)],
        },
      );
      await r.catalog.addRepository(keyed, scope: CallScope());
      r.repo(
        keyed,
        name: '',
        files: false,
        lists: {
          _list(keyed): [_plugin('Alpha', 1), _plugin('Bravo', 1)],
        },
      );

      final report = await r.catalog.update(_pass());

      expect(report.newPlugins, {
        'a.test': ['Bravo'],
      });
    });

    test('one failing repository or plugin never stops the pass', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      await r.seedRepo(_c, position: 2);
      await r.install(_a, 'Test');
      final b = await r.install(_b, 'Test');
      final c = await r.install(_c, 'Test');
      r.http.answer(Uri.parse(_a), FakeAnswer(status: 500));
      r
        ..repo(
          _b,
          files: false,
          lists: {
            _list(_b): [_plugin('Test', 13, host: 'b.test')],
          },
        )
        ..repo(
          _c,
          lists: {
            _list(_c): [_plugin('Test', 13, host: 'c.test')],
          },
        );
      r.http.answer(
        Uri.parse(_fileUrl('Test', 13, host: 'b.test')),
        FakeAnswer(status: 500),
      );

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Test']);
      expect((await r.plugin(c))!.installedVersion, '13');
      expect((await r.plugin(b))!.installedVersion, '12');
      expect(report.failures, hasLength(2));
      expect((await r.row(_a))!.lastError, isNotNull);
      expect(
        [for (final failure in await r.failures()) (failure.id, failure.kind)],
        [(b, ExtensionFailureKinds.update)],
      );
    });

    test('a failed update writes an update row, which the next success clears '
        'with the load row', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      await r.stores.failures.record(id, ExtensionFailureKinds.load, 'boom');
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 13)],
        },
      );
      r.http.answer(Uri.parse(_fileUrl('Test', 13)), FakeAnswer(status: 500));

      await r.catalog.update(_pass());
      expect(
        {for (final failure in await r.failures()) failure.kind},
        {ExtensionFailureKinds.update, ExtensionFailureKinds.load},
      );

      r.serveFile(_fileUrl('Test', 13));
      await r.catalog.update(_pass());
      expect(await r.failures(), isEmpty);
      expect((await r.plugin(id))!.installedVersion, '13');
    });

    // A plugin is a zip: a login page takes no plugin's place.
    test('an update that is no archive leaves the installed one as it is, and '
        'says so', () async {
      for (final body in ['<!DOCTYPE html><title>Sign in', '', 'P']) {
        final r = _Rig();
        await r.seedRepo(_a);
        final id = await r.install(_a, 'Test');
        r.repo(
          _a,
          files: false,
          lists: {
            _list(_a): [_plugin('Test', 13), _plugin('New', 1)],
          },
        );
        for (final url in [_fileUrl('Test', 13), _fileUrl('New', 1)]) {
          r.http.answer(
            Uri.parse(url),
            FakeAnswer.text(body, headers: htmlHeaders),
          );
        }
        final details = await r.details(id);
        Future<void> expectAsItWas() async {
          final row = (await r.plugin(id))!;
          expect(row.installedVersion, '12');
          expect(row.repositoryUrl, _a);
          expect(await r.details(id), details);
          expect(r.filesOf(_a), ['Test@12.cs3']);
          expect(
            r.fileOf(_a, 'Test', 12).readAsStringSync(),
            'cs3 of Test v12',
          );
        }

        final report = await r.catalog.update(_pass());

        expect(report.updated, isEmpty);
        await expectAsItWas();
        final failure = (await r.failures()).single;
        expect((failure.id, failure.kind), (id, ExtensionFailureKinds.update));
        expect(
          failure.message,
          'badArchive: [badDownload] cloudstream:a.test is not a usable plugin '
          'archive: it is no zip archive',
        );

        // And by hand, over it and afresh.
        for (final plugin in [id, _id(_a, 'New')]) {
          await expectLater(
            r.catalog.install(plugin, repositoryUrl: _a, scope: CallScope()),
            throwsA(
              isA<CatalogBadArchive>().having(
                (error) => error.fault.code,
                'code',
                CatalogFaultCode.badDownload,
              ),
            ),
          );
        }
        await expectAsItWas();
        expect((await r.plugin(_id(_a, 'New')))?.installedVersion, isNull);
      }
    });

    // Plan 6C-3: a pass writes as it goes. Ruling 2H-8 had one commit at its
    // end, and a pass that stopped wrote nothing.
    test('a pass cancelled in a step, or stopped before one, keeps what it '
        'wrote, and writes nothing more', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      final id = await r.install(_a, 'Test');
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 13)],
        },
      );
      final heldB = r.http.hold(Uri.parse(_b));
      final scope = CallScope();

      final passing = r.catalog.update(_pass(scope: scope));
      await heldB.reached;
      scope.cancel();
      final report = await passing;

      expect(report.stopped, isTrue);
      expect((await r.row(_a))!.lastCheckedAt, isNotNull);
      expect((await r.row(_b))!.lastCheckedAt, isNull);
      expect((await r.plugin(id))!.installedVersion, '12');

      // Stopped before its download. Its steps: A's document and its list,
      // then B's document, each fetch a step of its own (Ruling 2H-76). The
      // look at the files is none (plan 6C-3).
      heldB.release.complete(_json([]));
      var steps = 0;
      final stopped = await r.catalog.update(
        _pass(beforeStep: () async => ++steps <= 3),
      );
      expect(stopped.stopped, isTrue);
      expect(steps, 4);
      expect((await r.row(_b))!.lastCheckedAt, isNotNull);
      expect((await r.plugin(id))!.installedVersion, '12');
      expect(r.filesOf(_a), ['Test@12.cs3']);
    });
  });

  group('installing', () {
    test('an install writes the listing version to a new path with fresh '
        'details, and clears its rows', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 4), _plugin('Test', 5)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final id = _id(_a, 'Test');
      await r.stores.failures.record(id, ExtensionFailureKinds.install, 'x');

      await r.catalog.install(id, repositoryUrl: _a, scope: CallScope());

      final row = (await r.plugin(id))!;
      expect(row.installedVersion, '5');
      expect(row.name, 'Test');
      expect(row.repositoryUrl, _a);
      expect(await r.details(id), {
        'info': _info('Test', 5),
        'repositoryUrl': _a,
        'file': 'plugins/${_slug(_a)}/Test@5.cs3',
        'providers': <Object?>[],
        'extractors': 0,
      });
      expect(r.filesOf(_a), ['Test@5.cs3']);
      expect(await r.failures(), isEmpty);
    });

    test('a reinstall of the version an uninstall left keeps the file that is '
        'there, and deletes its own', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 12)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final id = await r.install(_a, 'Test');
      await r.catalog.uninstall(id);

      await r.catalog.install(id, repositoryUrl: _a, scope: CallScope());

      expect((await r.plugin(id))!.installedVersion, '12');
      expect(r.sentTo(_fileUrl('Test', 12)), 1);
      expect(r.filesOf(_a), ['Test@12.cs3']);
      expect(
        r.fileOf(_a, 'Test', 12).readAsStringSync(),
        'cs3 of Test v12',
        reason: 'the file there, which the engine may hold, is kept',
      );
    });

    test('an install while off is refused', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final sent = r.http.requests.length;
      r.enabled = false;

      final error = await _caught(
        r.catalog.install(
          _id(_a, 'Test'),
          repositoryUrl: _a,
          scope: CallScope(),
        ),
      );

      expect(
        error,
        isA<CatalogSystemOff>()
            .having((e) => e.system, 'system', _cs)
            .having((e) => e.fault.code, 'code', CatalogFaultCode.systemOff),
      );
      expect(r.http.requests, hasLength(sent));
      expect((await r.plugin(_id(_a, 'Test')))?.installed ?? false, isFalse);
    });

    test('switched off while an install downloads, nothing is installed, and '
        'install works once on', () async {
      final r = _Rig();
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final held = r.http.hold(Uri.parse(_fileUrl('Test', 1)));
      final id = _id(_a, 'Test');

      final installing = _caught(
        r.catalog.install(id, repositoryUrl: _a, scope: CallScope()),
      );
      await held.reached;
      r.enabled = false;
      held.release.complete(FakeAnswer.text('PK cs3'));

      expect(await installing, isA<CatalogSystemOff>());
      expect((await r.plugin(id))?.installed ?? false, isFalse);
      expect(r.filesOf(_a), isEmpty);

      r.enabled = true;
      r.serveFile(_fileUrl('Test', 1));
      await r.catalog.install(id, repositoryUrl: _a, scope: CallScope());
      expect((await r.plugin(id))!.installedVersion, '1');
    });

    test('reinstalling the installed version from its repository writes '
        'nothing', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Test', 12)]));
      final id = await r.install(_a, 'Test', hasSettings: true);
      r.serveFile(_fileUrl('Test', 12));
      final before = await r.stores.plugins.details(id);
      final watched = <List<ExtensionPluginRecord>>[];
      final watching = r.stores.plugins.watch(_cs).listen(watched.add);
      await _until(() => watched.isNotEmpty);

      await r.catalog.install(id, repositoryUrl: _a, scope: CallScope());
      await pumpEventQueue();

      expect(r.sentTo(_fileUrl('Test', 12)), 0);
      expect(await r.stores.plugins.details(id), before);
      expect(watched, hasLength(1), reason: 'no row was written');
      expect(r.filesOf(_a), ['Test@12.cs3']);
      await watching.cancel();
    });

    test('a plugin past 32 MiB is too large', () async {
      final r = _Rig();
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Big', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      r.http.answer(
        Uri.parse(_fileUrl('Big', 1)),
        FakeAnswer(body: Uint8List(32 * 1024 * 1024 + 1)),
      );

      final error = await _caught(
        r.catalog.install(
          _id(_a, 'Big'),
          repositoryUrl: _a,
          scope: CallScope(),
        ),
      );

      expect(
        error,
        isA<CatalogTooLarge>().having((e) => e.limitBytes, 'limit', 33554432),
      );
      expect((await r.plugin(_id(_a, 'Big')))?.installed ?? false, isFalse);
      expect(r.filesOf(_a), isEmpty);
    });

    test('a plugin its repository does not list is not listed, and nothing '
        'is sent', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Test', 1)]));
      expect(
        await _caught(
          r.catalog.install(
            _id(_a, 'Other'),
            repositoryUrl: _a,
            scope: CallScope(),
          ),
        ),
        isA<CatalogNotListed>().having(
          (e) => e.fault.code,
          'code',
          CatalogFaultCode.notListed,
        ),
      );
      expect(
        await _caught(
          r.catalog.install(
            _id(_b, 'Test'),
            repositoryUrl: _a,
            scope: CallScope(),
          ),
        ),
        isA<CatalogNotListed>(),
        reason: "another repository's id",
      );
      expect(r.http.requests, isEmpty);
    });

    test("a plugin whose file would be another's, ignoring case, is a name "
        'clash, at install and in a pass', () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _v2Listing(_a, [
          _info('Foo', 1),
          _info('foo', 1),
          _info('Foo Bar', 1),
          _info('Foo_Bar', 2),
        ]),
      );
      await r.install(_a, 'Foo', version: 1);
      await r.install(_a, 'Foo Bar', version: 1, relative: 'plugins/x/fb.cs3');

      for (final name in ['foo', 'Foo_Bar']) {
        expect(
          await _caught(
            r.catalog.install(
              _id(_a, name),
              repositoryUrl: _a,
              scope: CallScope(),
            ),
          ),
          isA<CatalogNameClash>(),
          reason: name,
        );
      }
      expect(r.http.requests, isEmpty);

      // In a pass: a retry of `foo`, Foo installed.
      final lower = _id(_a, 'foo');
      await r.stores.plugins.setInstalled(
        lower,
        version: '1',
        repositoryUrl: _a,
      );
      await r.stores.plugins.setUninstalled(lower);
      await r.stores.failures.record(lower, ExtensionFailureKinds.install, 'x');
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Foo', 1), _plugin('foo', 1)],
        },
      );
      final report = await r.catalog.update(_pass(retryFailed: true));
      expect(report.failures.single, isA<CatalogNameClash>());
      expect((await r.plugin(lower))!.installed, isFalse);
      expect(r.sentTo(_fileUrl('foo', 1)), 0);
    });

    test('a throw that is no catalog error fails the install typed, and a '
        "pass's download alone", () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 1)],
        },
      );
      r.repo(
        _b,
        lists: {
          _list(_b): [_plugin('Test', 2, host: 'b.test')],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      await r.catalog.addRepository(_b, scope: CallScope());
      // A file where A's plugin folder would be: nothing can be staged there.
      r.fileAt('plugins/${_slug(_a)}')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('not a folder');

      final error = await _caught(
        r.catalog.install(
          _id(_a, 'Test'),
          repositoryUrl: _a,
          scope: CallScope(),
        ),
      );
      expect(
        error,
        isA<CatalogUnexpected>().having(
          (e) => e.subject,
          'subject',
          'cloudstream:a.test',
        ),
      );

      // In a pass, A's repair (its file is missing) fails alone; B's update
      // lands.
      final a = await r.install(_a, 'Test', version: 0, file: false);
      final b = await r.install(_b, 'Test', version: 1);
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 3)],
        },
      );
      final report = await r.catalog.update(_pass());
      expect(report.failures.single, isA<CatalogUnexpected>());
      expect((await r.plugin(b))!.installedVersion, '2');
      final rows = [
        for (final failure in await r.failures())
          if (failure.id == a) failure,
      ];
      expect(rows.single.kind, ExtensionFailureKinds.install);
      expect(
        catalogFaultOf(rows.single.message).code,
        isNot(CatalogFaultCode.filesMissing),
        reason: "the download's failure replaced the reconcile's row",
      );
    });
  });

  group('removing and uninstalling', () {
    test("removing uninstalls the repository's plugins, even one another "
        'repository lists', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Alpha', 1)]));
      await r.seedRepo(
        _b,
        position: 1,
        listing: _v2Listing(_b, [
          _info('Alpha', 1, host: 'b.test'),
          _info('Beta', 1, host: 'b.test'),
        ]),
      );
      final alpha = await r.install(_a, 'Alpha', version: 1);
      final beta = await r.install(_b, 'Beta', version: 1);
      await r.stores.failures.record(alpha, ExtensionFailureKinds.load, 'x');

      await r.catalog.removeRepository(_a);

      expect((await r.row(_a))!.state, _removed);
      final row = (await r.plugin(alpha))!;
      expect(row.installed, isFalse);
      expect(row.repositoryUrl, removedKeyOf(_a), reason: 'nothing moved');
      expect((await r.plugin(_id(_b, 'Alpha')))?.installed ?? false, isFalse);
      expect((await r.plugin(beta))!.installedVersion, '1');
      expect(await r.failures(), isEmpty);
      expect(
        r.fileOf(_a, 'Alpha', 1).existsSync(),
        isTrue,
        reason: 'its file goes on its release',
      );
      expect(r.http.requests, isEmpty, reason: 'a removal never fetches');
    });

    test('a removal leaves nothing owed, so a re-add brings nothing '
        'back', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Test', 12)]));
      final id = await r.install(_a, 'Test', file: false);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 12)],
        },
      );
      final held = r.http.hold(Uri.parse(_fileUrl('Test', 12)));

      // The first pass fetches its file again; the person removes A
      // meanwhile.
      final passing = r.catalog.update(_pass(retryFailed: true));
      await held.reached;
      await r.catalog.removeRepository(_a);
      held.release.complete(FakeAnswer.text('PK cs3'));
      await passing;

      expect((await r.plugin(id))!.installed, isFalse);
      expect(await r.failures(), isEmpty);

      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 12)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      await r.catalog.update(_pass(retryFailed: true));
      expect((await r.plugin(id))!.installed, isFalse);
    });

    test(
      'an uninstall clears its row and failure rows, and leaves its file for '
      'its release',
      () async {
        final r = _Rig();
        final id = await r.install(_a, 'Test');
        await r.stores.failures.record(id, ExtensionFailureKinds.update, 'x');
        await r.stores.failures.record(id, ExtensionFailureKinds.load, 'y');

        await r.catalog.uninstall(id);

        final row = (await r.plugin(id))!;
        expect(row.installed, isFalse);
        expect(row.repositoryUrl, _a);
        expect(await r.failures(), isEmpty);
        expect(r.filesOf(_a), ['Test@12.cs3']);
        await r.catalog.fileReleased(r.fileOf(_a, 'Test', 12).path);
        expect(r.filesOf(_a), isEmpty);
      },
    );

    test('removing a url with no active row writes nothing', () async {
      final r = _Rig();
      await r.seedRepo(_a, state: _removed);
      final id = await r.install(_a, 'Test');
      final before = await r.row(_a);

      await r.catalog.removeRepository(_a);
      await r.catalog.removeRepository(_b);

      expect(await r.row(_a), before);
      expect(await r.row(_b), isNull);
      expect((await r.plugin(id))!.installedVersion, '12');
    });

    test('reorderRepositories sets the positions', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      await r.seedRepo(_c, position: 2);

      await r.catalog.reorderRepositories([_c, _a, _b]);

      expect(await r.activeUrls(), [_c, _a, _b]);
    });

    test("setEnabled writes the plugin row's switch", () async {
      final r = _Rig();
      final id = await r.install(_a, 'Test');
      await r.catalog.setEnabled(id, false);
      expect((await r.plugin(id))!.enabled, isFalse);
    });

    test('while CloudStream is off, the pass skips it; uninstall, '
        'removeRepository and fileReleased work', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      final stray = r.fileOf(_a, 'Test', 11)..writeAsStringSync('old');
      r.enabled = false;

      final report = await r.catalog.update(_pass());
      expect(report.skipped, CatalogSkip.switchedOff);
      expect(r.http.requests, isEmpty);

      await r.catalog.fileReleased(stray.path);
      expect(stray.existsSync(), isFalse);
      await r.catalog.uninstall(id);
      expect((await r.plugin(id))!.installed, isFalse);
      await r.catalog.removeRepository(_a);
      expect((await r.row(_a))!.state, _removed);
    });
  });

  group('released files', () {
    test('a released file is deleted only when no installed row names '
        'it', () async {
      final r = _Rig();
      await r.install(_a, 'On', version: 1);
      final off = await r.install(_a, 'Off', version: 1);
      await r.catalog.setEnabled(off, false);
      final old = r.fileOf(_a, 'On', 0)..writeAsStringSync('old');

      // A switched-off plugin is never registered: the runtime lets go of
      // its file, and the file stays.
      await r.catalog.fileReleased(r.fileOf(_a, 'Off', 1).path);
      await r.catalog.fileReleased(r.fileOf(_a, 'On', 1).path);
      await r.catalog.fileReleased(old.path);

      expect(r.filesOf(_a), ['Off@1.cs3', 'On@1.cs3']);

      await r.catalog.uninstall(off);
      await r.catalog.fileReleased(r.fileOf(_a, 'Off', 1).path);
      expect(r.filesOf(_a), ['On@1.cs3']);
    });

    test("a row's v2 path, absolute or relative, names its file", () async {
      final r = _Rig();
      await r.install(
        _a,
        'Legacy',
        relative: 'plugins/${_slug(_a)}/Legacy.cs3',
      );
      final id = _id(_a, 'Abs');
      final abs = r.fileAt('plugins/${_slug(_a)}/Abs.cs3')
        ..writeAsStringSync('abs');
      await r.stores.plugins.setInstalled(
        id,
        version: '1',
        repositoryUrl: _a,
        detailsJson: jsonEncode({
          'info': _info('Abs', 1),
          'repositoryUrl': _a,
          'filePath':
              '/var/mobile/Containers/Data/Application/OLD/Library/'
              'Application Support/extensions/cloudstream/plugins/'
              '${_slug(_a)}/Abs.cs3',
        }),
      );

      await r.catalog.fileReleased(r.fileOf(_a, 'Legacy', 12).path);
      await r.catalog.fileReleased(
        r.fileAt('plugins/${_slug(_a)}/Legacy.cs3').path,
      );
      await r.catalog.fileReleased(abs.path);

      expect(r.filesOf(_a), ['Abs.cs3', 'Legacy.cs3']);
    });

    test('a delete that fails is warned of by its path under the CloudStream '
        'folder, and the file left for a later launch', () async {
      final r = _Rig();
      final stray = r.fileOf(_a, 'Held', 1)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('held');
      // A folder whose entries cannot be deleted, as Windows holds a jar a
      // JVM has open.
      final folder = stray.parent.path;
      expect(Process.runSync('chmod', ['555', folder]).exitCode, 0);
      addTearDown(() => Process.runSync('chmod', ['755', folder]));

      await r.catalog.fileReleased(stray.path);

      expect(stray.existsSync(), isTrue);
      expect(r.logs.single, contains('plugins/${_slug(_a)}/Held@1.cs3'));
      expect(
        r.logs.single,
        matches(RegExp(r'was not deleted \(\w*Exception\)')),
        reason: "its error's type alone",
      );
      expect(r.logs.single, isNot(contains(r.root.path)));
    }, skip: Platform.isWindows ? 'chmod is POSIX' : false);

    test('a released path outside the CloudStream folder is never '
        'deleted', () async {
      final r = _Rig();
      r.root.createSync(recursive: true);
      final outside = File('${r.stores.root.path}/elsewhere.cs3')
        ..writeAsStringSync('x');
      final sneaky = '${r.root.path}/plugins/../../elsewhere.cs3';

      await r.catalog.fileReleased(outside.path);
      await r.catalog.fileReleased(sneaky);
      await r.catalog.fileReleased(r.root.path);

      expect(outside.existsSync(), isTrue);
      expect(r.root.existsSync(), isTrue);
    });

    test('fileReleased runs under the lock: it waits for who holds '
        'it', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final stray = r.fileOf(_a, 'Gone', 1)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('x');
      final action = takeCatalogLock(r.catalog, r.held, [_a]);
      await action.reached;

      final releasing = r.catalog.fileReleased(stray.path);
      await lockAwaited();
      expect(stray.existsSync(), isTrue);

      action.release();
      await releasing;
      expect(stray.existsSync(), isFalse);
    });
  });

  group('the reconcile and the sweep', () {
    test('a missing file is fetched again, and its extension stays installed '
        'all the while', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test', file: false);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 12)],
        },
      );
      final held = r.http.hold(Uri.parse(_fileUrl('Test', 12)));

      final passing = r.catalog.update(_pass());
      await held.reached;
      final meanwhile = (await r.plugin(id))!;
      expect(meanwhile.installedVersion, '12');
      expect(meanwhile.filesMissing, isTrue);
      expect(
        [
          for (final failure in await r.failures())
            (failure.kind, failure.message),
        ],
        [(ExtensionFailureKinds.install, storedFilesMissing)],
      );
      held.release.complete(FakeAnswer.text('PK cs3 again'));
      final report = await passing;

      final row = (await r.plugin(id))!;
      expect(row.installedVersion, '12');
      expect(row.usable, isTrue);
      expect(r.fileOf(_a, 'Test', 12).readAsStringSync(), 'PK cs3 again');
      expect(await r.failures(), isEmpty);
      expect(report.updated, isEmpty, reason: 'a repair is no update');
    });

    test('the look commits alone, before the steps: a pass that is stopped at '
        'its first one keeps what it wrote, and the next one fetches the '
        'file', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test', file: false);
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 12)],
        },
      );

      final report = await r.catalog.update(
        _pass(beforeStep: () async => false),
      );

      expect(report.stopped, isTrue);
      expect((await r.plugin(id))!.filesMissing, isTrue);
      expect((await r.failures()).single.message, storedFilesMissing);
      expect(r.http.requests, isEmpty);

      await r.catalog.update(_pass());
      expect((await r.plugin(id))!.usable, isTrue);
      expect(await r.failures(), isEmpty);
    });

    test("the first pass sweeps a plugin's old files and leaves files with no "
        'row', () async {
      final r = _Rig();
      await r.install(_a, 'Test', version: 13);
      for (final name in [
        'Test.cs3',
        'Test@12.cs3',
        '.Test@14.cs3.staged-abc',
        'Other.cs3',
        'Other@2.cs3',
        'notes.txt',
        'Test@x.cs3',
      ]) {
        r.fileAt('plugins/${_slug(_a)}/$name').writeAsStringSync(name);
      }
      r.fileAt('plugins/${_slug(_b)}/Else@1.cs3')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('else');

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), [
        'Other.cs3',
        'Other@2.cs3',
        'Test@13.cs3',
        'Test@x.cs3',
        'notes.txt',
      ]);
      expect(r.filesOf(_b), ['Else@1.cs3']);
      expect(
        r.logs,
        contains('CloudStream: 5 plugin files have no installed row'),
      );

      // Only the first pass of a launch sweeps.
      r.fileAt('plugins/${_slug(_a)}/Test@11.cs3').writeAsStringSync('11');
      await r.catalog.update(_pass());
      expect(r.filesOf(_a), contains('Test@11.cs3'));
      await r.relaunch().update(_pass());
      expect(r.filesOf(_a), isNot(contains('Test@11.cs3')));
    });

    test("the sweep takes the files of a plugin uninstalled with no release, "
        'but no file of a plugin only seen', () async {
      final r = _Rig();
      final gone = await r.install(_a, 'Gone', version: 3);
      await r.catalog.uninstall(gone);
      await r.stores.plugins.markSeen([_id(_a, 'Seen')]);
      r.fileAt('plugins/${_slug(_a)}/Seen.cs3').writeAsStringSync('v2');

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['Seen.cs3']);
    });

    test('the sweep spares an install under way', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final id = _id(_a, 'Test');
      // A person's action holds the lock.
      final action = takeCatalogLock(r.catalog, r.held, [_a]);
      await action.reached;
      // The first pass's reconcile asks for the lock next.
      final passing = r.catalog.update(_pass());
      await lockAwaited();
      // The person's install stages its file, and asks for the lock last.
      final installing = r.catalog.install(
        id,
        repositoryUrl: _a,
        scope: CallScope(),
      );
      await lockAwaited(2);
      expect(r.filesOf(_a), [contains('.staged-')]);

      // The action ends: the reconcile and its sweep run, the file staged.
      action.release();
      await passing;
      await installing;

      expect((await r.plugin(id))!.installedVersion, '1');
      expect(r.filesOf(_a), ['Test@1.cs3']);
    });
  });

  group('retries and what the person does mid-pass', () {
    test('retryFailed reinstalls a plugin with an install row its repository '
        'lists; a pass without it does not', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = _id(_a, 'Test');
      await r.stores.plugins.setInstalled(id, version: '1', repositoryUrl: _a);
      await r.stores.plugins.setUninstalled(id);
      await r.stores.failures.record(id, ExtensionFailureKinds.install, 'x');
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 1), _plugin('Test', 2)],
        },
      );

      await r.catalog.update(_pass());
      expect((await r.plugin(id))!.installed, isFalse);

      final report = await r.catalog.update(_pass(retryFailed: true));
      expect((await r.plugin(id))!.installedVersion, '2');
      expect(await r.failures(), isEmpty);
      expect(report.updated, isEmpty, reason: 'a retry is no update');
    });

    test('an uninstall mid-pass takes back a repair downloading, and writes no '
        'failure row for it', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test', file: false);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 12)],
        },
      );
      final held = r.http.hold(Uri.parse(_fileUrl('Test', 12)));

      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.uninstall(id);
      held.release.complete(FakeAnswer(status: 500));
      await passing;

      expect((await r.plugin(id))!.installed, isFalse);
      expect(await r.failures(), isEmpty);

      // And a repair that downloads is dropped alike.
      final again = await r.install(_a, 'Again', file: false);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Again', 12)],
        },
      );
      final heldAgain = r.http.hold(Uri.parse(_fileUrl('Again', 12)));
      final relaunched = r.relaunch();
      final passingAgain = relaunched.update(_pass());
      await heldAgain.reached;
      await relaunched.uninstall(again);
      heldAgain.release.complete(FakeAnswer.text('PK cs3'));
      await passingAgain;
      expect((await r.plugin(again))!.installed, isFalse);
      expect(r.filesOf(_a), isEmpty);
    });

    test('an uninstall mid-pass takes back a retry downloading', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = _id(_a, 'Test');
      await r.stores.plugins.setInstalled(id, version: '1', repositoryUrl: _a);
      await r.stores.plugins.setUninstalled(id);
      await r.stores.failures.record(id, ExtensionFailureKinds.install, 'x');
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 1)],
        },
      );
      final held = r.http.hold(Uri.parse(_fileUrl('Test', 1)));

      final passing = r.catalog.update(_pass(retryFailed: true));
      await held.reached;
      await r.catalog.uninstall(id);
      held.release.complete(FakeAnswer.text('PK cs3'));
      await passing;

      expect((await r.plugin(id))!.installed, isFalse);
      expect(await r.failures(), isEmpty);
      expect(r.filesOf(_a), isEmpty);
    });

    test('an uninstall during an update downloads wins, and a failure of that '
        'download writes no row', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 13)],
        },
      );
      final held = r.http.hold(Uri.parse(_fileUrl('Test', 13)));

      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.catalog.uninstall(id);
      held.release.complete(FakeAnswer.text('PK cs3'));
      final report = await passing;

      expect((await r.plugin(id))!.installed, isFalse);
      expect(report.updated, isEmpty);
      expect(r.fileOf(_a, 'Test', 13).existsSync(), isFalse);

      final other = await r.install(_a, 'Other');
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Other', 13)],
        },
      );
      final failing = r.http.hold(Uri.parse(_fileUrl('Other', 13)));
      final again = r.catalog.update(_pass());
      await failing.reached;
      await r.catalog.uninstall(other);
      failing.release.complete(FakeAnswer(status: 500));
      final failed = await again;

      expect(failed.failures, isEmpty);
      expect(await r.failures(), isEmpty);
    });

    test('switched off while the pass downloads an update, the version '
        'installed stays', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 13)],
        },
      );
      final held = r.http.hold(Uri.parse(_fileUrl('Test', 13)));

      final passing = r.catalog.update(_pass());
      await held.reached;
      r.enabled = false;
      held.release.complete(FakeAnswer.text('PK cs3'));
      final report = await passing;

      expect(report.updated, isEmpty);
      expect((await r.plugin(id))!.installedVersion, '12');
      expect(r.filesOf(_a), ['Test@12.cs3']);
      expect(await r.failures(), isEmpty);
      expect((await r.row(_a))!.lastCheckedAt, _now, reason: 'checks stand');
    });

    test("a check the pass read before the person removed its repository is "
        'dropped, and the removal stands', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Alpha', 1)]));
      r.repo(_a, files: false);
      final heldList = r.http.hold(Uri.parse(_list(_a)));

      final passing = r.catalog.update(_pass());
      await heldList.reached;
      final removing = r.catalog.removeRepository(_a);
      heldList.release.complete(_json([_plugin('Beta', 1)]));
      await removing;
      await passing;

      final row = (await r.row(_a))!;
      expect(row.state, _removed);
      expect(row.lastCheckedAt, _earlier);
      // The removal dropped the listing (Ruling 2H-82), and the check, read
      // before it, wrote none: had it landed, Beta's would be stored.
      expect(await r.storedListing(_a), isNull);
    });

    test("an install whose repository is no longer active at its commit is "
        "dropped: the pass's and the person's", () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 13)],
        },
      );
      final held = r.http.hold(Uri.parse(_fileUrl('Test', 13)));

      final passing = r.catalog.update(_pass());
      await held.reached;
      await r.stores.repositories.setState(_cs, _a, _removed);
      held.release.complete(FakeAnswer.text('PK cs3'));
      final report = await passing;

      expect((await r.plugin(id))!.installedVersion, '12');
      expect(report.updated, isEmpty);
      expect(r.filesOf(_a), ['Test@12.cs3']);
      expect(await r.failures(), isEmpty);

      // The person's install, its repository removed during its download.
      await r.stores.repositories.setState(_cs, _a, _active);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('New', 1)],
        },
      );
      await r.catalog.update(_pass());
      final heldNew = r.http.hold(Uri.parse(_fileUrl('New', 1)));
      final installing = r.catalog.install(
        _id(_a, 'New'),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      await heldNew.reached;
      await r.stores.repositories.setState(_cs, _a, _removed);
      heldNew.release.complete(FakeAnswer.text('PK cs3'));
      await installing;
      expect((await r.plugin(_id(_a, 'New')))?.installed ?? false, isFalse);
      expect(r.filesOf(_a), ['Test@12.cs3']);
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
      r
        ..repo(_a)
        ..repo(_b);
      final heldA = r.http.hold(Uri.parse(_a));

      final passing = r.catalog.update(_pass());
      await heldA.reached;
      await r.catalog.reorderRepositories([_b, _a]);
      expect(await r.activeUrls(), [_b, _a], reason: 'A is still asked');

      heldA.release.complete(
        _json({
          'name': 'Repo a.test',
          'pluginLists': [_list(_a)],
        }),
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
      final id = await r.install(_a, 'Test');
      const l1 = 'https://a.test/one.json';
      const l2 = 'https://a.test/two.json';
      r.http.answer(
        Uri.parse(_a),
        _json({
          'name': 'Repo a.test',
          'pluginLists': [l1, l2],
        }),
      );
      final lists = [r.http.hold(Uri.parse(l1)), r.http.hold(Uri.parse(l2))];

      final passing = r.catalog.update(_pass());
      for (final (at, list) in lists.indexed) {
        await list.reached;
        await r.catalog.setEnabled(id, at == 1);
        expect((await r.plugin(id))!.enabled, at == 1);
        list.release.complete(_json([]));
      }
      final report = await passing;

      expect(report.failures, isEmpty);
      expect((await r.plugin(id))!.enabled, isTrue);
    });
  });

  group('the repositories plugins add', () {
    test('a repository a plugin adds becomes a row, once, never a removed '
        'one', () async {
      final r = _Rig();
      await r.seedRepo(_b, position: 0);
      await r.seedRepo(_c, state: _removed, position: 1);
      r
        ..repo(
          _a,
          lists: {
            _list(_a): [_plugin('Alpha', 1)],
          },
        )
        ..repo(_c);

      for (final url in [_a, 'http://a.test/repo.json', _c]) {
        await r.catalog.repositoryAdded(
          CloudStreamRepositoryAdded(url: url, name: 'Some'),
        );
      }

      expect(r.sentTo(_a), 1);
      expect(r.sentTo(_c), 0);
      final a = (await r.row(_a))!;
      expect(a.state, _active);
      expect(a.position, 2);
      expect(a.name, 'Repo a.test');
      expect((await r.row(_c))!.state, _removed);
      expect((await r.plugin(_id(_a, 'Alpha')))!.seenAt, _now);
    });

    test('repositories a plugin adds join the list, apart from ones the user '
        'removed', () async {
      final r = _Rig();
      r
        ..repo(_a)
        ..repo(_b);
      await r.catalog.addRepository(_b, scope: CallScope());
      await r.catalog.removeRepository(_b);

      await r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _b, name: 'Other'),
      );
      await r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(
          url: 'http://a.test/repo.json',
          name: 'Repo',
        ),
      );

      expect(await r.activeUrls(), [_a]);
      expect(r.sentTo(_b), 1, reason: 'only the add fetched it');
    });

    test('the plugin is noted as the one that brought it, until a person adds '
        'the same address', () async {
      final r = _Rig();
      r
        ..repo(_a)
        ..repo(_b);
      await r.seedRepo(_c);
      final bringer = _id(_c, 'Bringer');
      Future<Map<String, String>> addedBy() =>
          r.stores.repositories.addedBy(_cs).first;

      await r.catalog.repositoryAdded(
        CloudStreamRepositoryAdded(url: _a, plugin: bringer),
      );
      await r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _b),
      );
      await r.catalog.repositoryAdded(
        CloudStreamRepositoryAdded(url: _c, plugin: bringer),
      );
      expect(await addedBy(), {
        _a: bringer.id,
      }, reason: 'the engine named nobody for one, and one was there before');

      expect(
        await _caught(r.catalog.addRepository(_a, scope: CallScope())),
        isA<CatalogAlreadyAdded>(),
      );
      expect(await addedBy(), isEmpty);

      // The plugin offers it again at its next load: it stays the person's.
      await r.catalog.repositoryAdded(
        CloudStreamRepositoryAdded(url: _a, plugin: bringer),
      );
      expect(await addedBy(), isEmpty);
    });

    test('a removed one that a person adds again is theirs', () async {
      final r = _Rig()..repo(_a);
      await r.catalog.repositoryAdded(
        CloudStreamRepositoryAdded(url: _a, plugin: _id(_c, 'Bringer')),
      );
      await r.catalog.removeRepository(_a);
      await r.catalog.addRepository(_a, scope: CallScope());
      expect(await r.activeUrls(), [_a]);
      expect(await r.stores.repositories.addedBy(_cs).first, isEmpty);
    });

    test(
      'one that fails is warned of by its label, and adds nothing',
      () async {
        final r = _Rig();
        r.http.answer(Uri.parse(_a), FakeAnswer(status: 500));
        await r.catalog.repositoryAdded(
          const CloudStreamRepositoryAdded(url: _a),
        );
        expect(await r.row(_a), isNull);
        expect(r.logs.single, contains('cloudstream:a.test'));
        expect(r.logs.single, contains('unreachable'));
      },
    );

    test('its fetch is on screen outside a pass, and in the background '
        'during one', () async {
      final r = _Rig();
      r
        ..repo(_a)
        ..repo(_b);
      await r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _a),
      );
      expect(r.http.sentTo(Uri.parse(_a)).single.request.personWaiting, isTrue);

      await r.seedRepo(_c);
      final held = r.http.hold(Uri.parse(_c));
      final passing = r.catalog.update(_pass(priority: CallPriority.onScreen));
      await held.reached;
      final adding = r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _b),
      );
      held.release.complete(
        _json({
          'name': 'C',
          'pluginLists': [_list(_c)],
        }),
      );
      r.http.answer(Uri.parse(_list(_c)), _json([]));
      await adding;
      await passing;
      expect(
        r.http.sentTo(Uri.parse(_b)).single.request.personWaiting,
        isFalse,
      );
    });
  });

  group('the utility plugins', () {
    test('utility plugins run once per pass', () async {
      final r = _Rig();
      await r.cs.run(() async {
        final mega = r.cs.register('Mega', providers: const []);
        r.cs
          ..register('Alpha')
          ..register('Ext', providers: const [], extractors: 2);
        final path = r.cs.pathOf(mega);

        final first = await r.catalog.update(_pass());
        expect(first.stopped, isFalse);
        expect(r.cs.loads, [path]);

        await r.catalog.update(_pass());
        expect(r.cs.loads, [path, path]);
        expect(r.cs.unloads, [path], reason: 'unloaded before its reload');
      });
    });

    test('the pass loads a registered plugin whose providers are unknown, '
        'once, and none that names providers or extractors', () async {
      final r = _Rig();
      await r.cs.run(() async {
        // A fresh install whose app closed before its first load.
        final fresh = r.cs.register('Fresh', providers: const []);
        r.cs
          ..register('Known', providers: ['Known'])
          ..register('Links', providers: const [], extractors: 1);

        await r.catalog.update(_pass());

        expect(r.cs.loads, [r.cs.pathOf(fresh)]);
      });
    });

    test('a failing one is left, warned of by its label, and the pass goes '
        'on', () async {
      final r = _Rig();
      await r.cs.run(() async {
        final broken = r.cs.register('Broken', providers: const []);
        final mega = r.cs.register('Mega', providers: const []);
        r.cs.loadErrors[r.cs.pathOf(broken)] = ('LinkageError', 'no class');
        await r.seedRepo(_a);
        r.repo(_a);

        final report = await r.catalog.update(_pass());

        expect(report.stopped, isFalse);
        expect(r.cs.loads, [r.cs.pathOf(broken), r.cs.pathOf(mega)]);
        expect(r.logs.where((line) => line.contains(broken.label)), isNotEmpty);
        expect((await r.row(_a))!.lastCheckedAt, _now);
      });
    });

    test('the wait counts the repositories plugins add as they arrive, and '
        "reports them under the plugin's name", () async {
      // A 20 s quiet and a 5 min cap, on the rig's fake time: they pass only
      // as the test moves it on (M4).
      final r = _Rig(
        waitQuiet: const Duration(seconds: 20),
        waitMost: const Duration(minutes: 5),
      );
      await r.cs.run(() async {
        r
          ..repo(_a)
          ..repo(_b)
          ..repo(_c);
        final listening = r.cs.runtime.repositoriesAdded.listen(
          (event) => unawaited(r.catalog.repositoryAdded(event)),
        );
        final mega = r.cs.register('Mega', providers: const []);
        final path = r.cs.pathOf(mega);
        r.cs.heldLoads.add(path);
        var done = false;
        void emit(String url) => r.cs.engine.emit({
          'event': 'repositoryAdded',
          'url': url,
          'plugin': path,
        });

        final passing = r.catalog.update(_pass()).then((report) {
          done = true;
          return report;
        });
        final load = await r.cs.next('loadPlugin', path: path);
        emit(_a);
        emit(_b);
        r.cs.answerLoad(load);
        await r.cs.eventually(() async => (await r.activeUrls()).length == 2);
        await r.cs.time.advance(const Duration(seconds: 19));
        await pumpEventQueue(times: 50);
        expect(done, isFalse, reason: 'the wait runs 20 s after the last');
        emit(_c);
        await r.cs.eventually(() async => (await r.activeUrls()).length == 3);
        await r.cs.time.advance(const Duration(seconds: 19));
        await pumpEventQueue(times: 50);
        expect(done, isFalse, reason: 'the third started it again');
        await r.cs.time.advance(const Duration(seconds: 1));
        final report = await passing;

        // a and b arrived back to back, so their adds run at once and either
        // may commit first: the two in either order, and c, which arrived
        // after both had committed, after them.
        // Each order is wrapped in equals: anyOf takes a list it is given
        // first as its matchers.
        expect(
          report.addedRepositories,
          anyOf(
            equals({
              'Mega': ['Repo a.test', 'Repo b.test', 'Repo c.test'],
            }),
            equals({
              'Mega': ['Repo b.test', 'Repo a.test', 'Repo c.test'],
            }),
          ),
        );
        // The store holds its rows in the report's order, whichever it is:
        // one lock commits each add and then names it (Ruling 3H-30).
        const urlOf = {'Repo a.test': _a, 'Repo b.test': _b, 'Repo c.test': _c};
        expect(await r.activeUrls(), [
          for (final name in report.addedRepositories['Mega']!) urlOf[name],
        ]);
        await listening.cancel();
      });
    });

    test('the wait ends at its cap, however often they arrive', () async {
      // A 20 s quiet and a 25 s cap, on the rig's fake time (M4): a cap the
      // app's own 30 s is not, so the test shows the one given is used.
      final r = _Rig(
        waitQuiet: const Duration(seconds: 20),
        waitMost: const Duration(seconds: 25),
      );
      await r.cs.run(() async {
        r.repo(_a);
        final listening = r.cs.runtime.repositoriesAdded.listen(
          (event) => unawaited(r.catalog.repositoryAdded(event)),
        );
        final mega = r.cs.register('Mega', providers: const []);
        final path = r.cs.pathOf(mega);
        var done = false;
        void emit() => r.cs.engine.emit({
          'event': 'repositoryAdded',
          'url': _a,
          'plugin': path,
        });

        final passing = r.catalog.update(_pass()).then((_) => done = true);
        // The wait is under way: its quiet's timer and its cap's are set.
        await r.cs.eventually(
          () => r.cs.time.pending.contains(const Duration(seconds: 20)),
        );
        // An arrival each 15 s keeps the 20 s quiet from ever passing.
        emit();
        await r.cs.eventually(() async => (await r.row(_a)) != null);
        await r.cs.time.advance(const Duration(seconds: 15));
        await pumpEventQueue(times: 50);
        expect(done, isFalse);
        emit();
        await pumpEventQueue(times: 50);
        await r.cs.time.advance(const Duration(seconds: 9));
        await pumpEventQueue(times: 50);
        expect(done, isFalse, reason: 'a second before the cap');
        // At 25 s the cap ends it: the quiet, begun again at 15 s, would
        // have ended it at 35 s.
        await r.cs.time.advance(const Duration(seconds: 1));
        await r.cs.eventually(() => done);
        await passing;
        await listening.cancel();
      });
    });

    test('a pass cancelled during the wait ends it at once, and keeps what it '
        'wrote', () async {
      // An hour's quiet, on the rig's fake time, which this test never moves
      // on: the wait can end only at the cancel (M4).
      final r = _Rig(
        waitQuiet: const Duration(hours: 1),
        waitMost: const Duration(hours: 2),
      );
      await r.cs.run(() async {
        await r.seedRepo(_a);
        final id = await r.install(_a, 'Test');
        r.repo(
          _a,
          lists: {
            _list(_a): [_plugin('Test', 13)],
          },
        );
        r.cs.register('Mega', providers: const []);
        final scope = CallScope();

        final passing = r.catalog.update(_pass(scope: scope));
        await r.cs.eventually(
          () => r.cs.time.pending.contains(const Duration(hours: 1)),
        );
        scope.cancel();
        final report = await passing;

        expect(report.stopped, isTrue);
        expect(
          r.cs.time.elapsed,
          Duration.zero,
          reason: 'it ended with no time passed, so not at its quiet',
        );
        // The wait comes last: the pass's check and its update are written
        // (plan 6C-3; Ruling 2H-8 had one commit after it).
        expect((await r.plugin(id))!.installedVersion, '13');
        expect((await r.row(_a))!.lastCheckedAt, isNotNull);
        // The old file waits for its release: the plugin is switched on.
        expect(r.filesOf(_a), ['Test@12.cs3', 'Test@13.cs3']);
      });
    });

    test("the wait holds no lock: a person's action lands during it", () async {
      // An hour's quiet, on the rig's fake time: the wait lasts until the
      // test moves the time on (M4).
      final r = _Rig(
        waitQuiet: const Duration(hours: 1),
        waitMost: const Duration(hours: 2),
      );
      await r.cs.run(() async {
        await r.seedRepo(_a);
        await r.seedRepo(_b, position: 1);
        r
          ..repo(_a)
          ..repo(_b);
        r.cs.register('Mega', providers: const []);
        var done = false;

        final passing = r.catalog.update(_pass()).then((_) => done = true);
        await r.cs.eventually(
          () => r.cs.time.pending.contains(const Duration(hours: 1)),
        );
        await r.catalog.reorderRepositories([_b, _a]);

        expect(done, isFalse, reason: 'it landed while the pass still waits');
        expect(await r.activeUrls(), [_b, _a]);
        await r.cs.time.advance(const Duration(hours: 1));
        await passing;
      });
    });
  });

  group('the views', () {
    test('the views fetch nothing, and say what is installed, new and '
        'updatable; markSeen stamps what a repository lists', () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _v2Listing(_a, [
          _info('Alpha', 2),
          _info('Alpha', 3),
          _info('Bravo', 1),
          _info('Charlie', 1),
        ]),
      );
      await r.seedRepo(
        _b,
        position: 1,
        looked: false,
        listing: _v2Listing(_b, [_info('Delta', 1, host: 'b.test')]),
      );
      await r.install(_a, 'Alpha', version: 2);
      await r.stores.plugins.markSeen([_id(_a, 'Bravo')]);

      final views = await r.catalog.repositories();

      expect(r.http.requests, isEmpty);
      expect([for (final view in views) view.url], [_a, _b]);
      final packages = {
        for (final package in views.first.packages) package.name: package,
      };
      expect(packages.keys, ['Alpha', 'Bravo', 'Charlie']);
      expect(packages['Alpha']!.version, '3');
      expect(packages['Alpha']!.installedVersion, '2');
      expect(packages['Alpha']!.updateAvailable, isTrue);
      expect(packages['Alpha']!.isNew, isFalse);
      expect(packages['Bravo']!.isNew, isFalse);
      expect(packages['Charlie']!.isNew, isTrue);
      expect(
        views.last.packages.single.isNew,
        isFalse,
        reason: 'a repository not looked at yet has nothing new',
      );

      await r.catalog.markSeen(_a);
      final after = await r.catalog.repositories();
      expect([
        for (final p in after.first.packages) p.isNew,
      ], everyElement(isFalse));
    });
  });

  group('a document naming one list twice (Ruling 2H-55 I1)', () {
    const l = 'https://a.test/plugins.json';
    const m = 'https://a.test/more.json';

    test('keeps one copy of its plugins, pass after pass, beside a list that '
        'answers 304', () async {
      final r = _Rig();
      // Its document has no etag, so each pass fetches it afresh; the list
      // it names twice answers 304 once it has an etag.
      r.http.answer(
        Uri.parse(_a),
        _json({
          'name': 'Repo a.test',
          'pluginLists': [l, l, m],
        }),
      );
      r.http.route(
        Uri.parse(l),
        (request) => request.headers['If-None-Match'] == 'e1'
            ? FakeAnswer(status: 304)
            : _json([_plugin('Alpha', 1)], etag: 'e1'),
      );
      r.http.answer(Uri.parse(m), _json([_plugin('Beta', 1)]));
      await r.catalog.addRepository(_a, scope: CallScope());

      for (var i = 0; i < 3; i++) {
        final report = await r.catalog.update(_pass());
        expect(report.failures, isEmpty);
        expect(await r.listed(_a), ['Alpha v1 ($l)', 'Beta v1 ($m)']);
      }
      expect(r.sentTo(l), 4, reason: 'once a check, though named twice');
    });

    test('keeps one copy when that list fails while another reads', () async {
      final r = _Rig();
      r.http.answer(
        Uri.parse(_a),
        _json({
          'name': 'Repo a.test',
          'pluginLists': [l, l, m],
        }),
      );
      r.http.answer(Uri.parse(l), _json([_plugin('Alpha', 1)]));
      r.http.answer(Uri.parse(m), _json([_plugin('Beta', 1)]));
      await r.catalog.addRepository(_a, scope: CallScope());
      r.http.answer(Uri.parse(l), FakeAnswer(status: 503));

      for (var i = 0; i < 3; i++) {
        await r.catalog.update(_pass());
        expect(await r.listed(_a), ['Alpha v1 ($l)', 'Beta v1 ($m)']);
      }
    });
  });

  group('a case alias (Ruling 2H-55 I2)', () {
    final caseInsensitive = _caseInsensitiveVolume();

    /// A repository listing `foo` and `Foo`, added, with `foo` installed.
    Future<_Rig> fooThenFoo() async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('foo', 1), _plugin('Foo', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      await r.catalog.install(
        _id(_a, 'foo'),
        repositoryUrl: _a,
        scope: CallScope(),
      );
      return r;
    }

    test('P11: foo switched off and uninstalled, then Foo installed: Foo '
        'runs its own code', () async {
      final r = await fooThenFoo();
      final lower = _id(_a, 'foo');
      final upper = _id(_a, 'Foo');
      await r.catalog.setEnabled(lower, false);
      await r.catalog.uninstall(lower);
      expect(r.filesOf(_a), isEmpty);

      await r.catalog.install(upper, repositoryUrl: _a, scope: CallScope());

      expect(r.filesOf(_a), ['Foo@1.cs3']);
      expect(
        r.fileOf(_a, 'Foo', 1).readAsStringSync(),
        'PK cs3 at ${_fileUrl('Foo', 1)}',
      );
    });

    test("P11b: at the next launch, the sweep keeps Foo's file", () async {
      final r = await fooThenFoo();
      final lower = _id(_a, 'foo');
      final upper = _id(_a, 'Foo');
      await r.catalog.setEnabled(lower, false);
      await r.catalog.uninstall(lower);
      await r.catalog.install(upper, repositoryUrl: _a, scope: CallScope());

      await r.relaunch().update(_pass());

      expect(r.filesOf(_a), ['Foo@1.cs3']);
      expect((await r.plugin(upper))!.installedVersion, '1');
    });

    test("P11c: Foo's install while the runtime still holds foo's file is a "
        "name clash; once foo's release deletes it, Foo installs", () async {
      final r = await fooThenFoo();
      final lower = _id(_a, 'foo');
      final upper = _id(_a, 'Foo');
      r.cs.runtime.register(await _sourceOf(r, lower));
      final deletes = <Future<void>>[];
      final listening = r.cs.runtime.releasedFiles.listen(
        (path) => deletes.add(r.catalog.fileReleased(path)),
      );
      await r.catalog.uninstall(lower);

      // Before the join unregisters foo: Windows' engine still holds its jar.
      expect(
        await _caught(
          r.catalog.install(upper, repositoryUrl: _a, scope: CallScope()),
        ),
        isA<CatalogNameClash>(),
      );
      expect(r.filesOf(_a), ['foo@1.cs3']);

      r.cs.runtime.unregister(lower);
      await _until(() => deletes.isNotEmpty);
      await Future.wait(deletes);
      expect(r.filesOf(_a), isEmpty);

      await r.catalog.install(upper, repositoryUrl: _a, scope: CallScope());
      expect(r.filesOf(_a), ['Foo@1.cs3']);
      expect(
        r.fileOf(_a, 'Foo', 1).readAsStringSync(),
        'PK cs3 at ${_fileUrl('Foo', 1)}',
      );
      await listening.cancel();
    });

    test('an install deletes a leftover file whose name differs from its own '
        'only in case, and runs its own code', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('foo', 1), _plugin('Foo', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      // foo's file, left by an install no row names any more.
      r.fileAt('plugins/${_slug(_a)}/foo@1.cs3')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("foo's code");
      final upper = _id(_a, 'Foo');

      await r.catalog.install(upper, repositoryUrl: _a, scope: CallScope());

      expect((await r.plugin(upper))!.installedVersion, '1');
      expect(r.filesOf(_a), ['Foo@1.cs3']);
      expect(
        r.fileOf(_a, 'Foo', 1).readAsStringSync(),
        'PK cs3 at ${_fileUrl('Foo', 1)}',
        reason: "Foo runs its own code, never foo's",
      );
    });

    test('an alias an installed row names, or the runtime holds, makes the '
        'install a name clash, and stays', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('foo', 1), _plugin('Foo', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final alias = r.fileAt('plugins/${_slug(_a)}/foo@1.cs3')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("foo's code");
      final upper = _id(_a, 'Foo');

      // Named: another installed row's file is the alias.
      final twin = _id(_a, 'Twin');
      await r.stores.plugins.setInstalled(
        twin,
        version: '1',
        repositoryUrl: _a,
        detailsJson: jsonEncode({
          'info': _info('Twin', 1),
          'repositoryUrl': _a,
          'file': 'plugins/${_slug(_a)}/foo@1.cs3',
        }),
      );
      expect(
        await _caught(
          r.catalog.install(upper, repositoryUrl: _a, scope: CallScope()),
        ),
        isA<CatalogNameClash>(),
      );
      expect(alias.readAsStringSync(), "foo's code");
      expect((await r.plugin(upper))?.installed ?? false, isFalse);

      // Held: the runtime still registers foo at the alias, its row
      // uninstalled before the join caught up.
      await r.stores.plugins.setUninstalled(twin);
      final lower = await r.install(_a, 'foo', version: 1, file: false);
      r.cs.runtime.register(await _sourceOf(r, lower));
      await r.stores.plugins.setUninstalled(lower);
      expect(
        await _caught(
          r.catalog.install(upper, repositoryUrl: _a, scope: CallScope()),
        ),
        isA<CatalogNameClash>(),
      );
      expect(alias.readAsStringSync(), "foo's code");
      expect(r.filesOf(_a), ['foo@1.cs3'], reason: 'no staged file is left');
    });

    test("the pass's install deletes an alias too, and an alias held is a "
        'name clash it reports', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final upper = await r.install(_a, 'Foo', version: 0);
      final bar = await r.install(_a, 'Bar', version: 0);
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Foo', 0), _plugin('Bar', 0)],
        },
      );
      // The launch's first pass: its sweep would take each alias below for
      // its plugin's old file.
      await r.catalog.update(_pass());
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Foo', 1), _plugin('Bar', 1)],
        },
      );
      r.fileAt('plugins/${_slug(_a)}/foo@1.cs3').writeAsStringSync('stray');
      final held = r.fileAt('plugins/${_slug(_a)}/bar@1.cs3')
        ..writeAsStringSync('held');
      r.cs.runtime.register(
        CloudStreamPluginSource(
          id: _id(_a, 'bar'),
          name: 'bar',
          version: '1',
          repositoryUrl: _a,
          filePath: held.path,
        ),
      );

      final report = await r.catalog.update(_pass());

      expect((await r.plugin(upper))!.installedVersion, '1');
      expect(
        r.fileOf(_a, 'Foo', 1).readAsStringSync(),
        'PK cs3 at ${_fileUrl('Foo', 1)}',
      );
      expect((await r.plugin(bar))!.installedVersion, '0');
      expect(report.failures.single, isA<CatalogNameClash>());
      expect(report.failures.single.fault.code, CatalogFaultCode.nameClash);
      expect(held.readAsStringSync(), 'held');
    });

    test('a runtime that cannot be read holds every alias: the install is a '
        'name clash, and the alias stays', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Foo', 1)],
        },
      );
      final catalog = r.relaunch(
        runtime: () => throw StateError('the runtime cannot be read'),
      );
      await catalog.addRepository(_a, scope: CallScope());
      final alias = r.fileAt('plugins/${_slug(_a)}/foo@1.cs3')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("foo's code");

      expect(
        await _caught(
          catalog.install(
            _id(_a, 'Foo'),
            repositoryUrl: _a,
            scope: CallScope(),
          ),
        ),
        isA<CatalogNameClash>(),
      );
      expect(alias.readAsStringSync(), "foo's code");
      expect((await r.plugin(_id(_a, 'Foo')))?.installed ?? false, isFalse);
    });

    test('an alias whose delete fails makes the install a name clash, and '
        'nothing is renamed', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Foo', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final alias = r.fileAt('plugins/${_slug(_a)}/foo@1.cs3')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("foo's code");
      final folder = alias.parent.path;
      addTearDown(() => Process.runSync('chmod', ['755', folder]));
      // A person's action holds the lock, so the install waits for it once
      // its file is staged.
      final action = takeCatalogLock(r.catalog, r.held, [_a]);
      await action.reached;
      final installing = _caught(
        r.catalog.install(
          _id(_a, 'Foo'),
          repositoryUrl: _a,
          scope: CallScope(),
        ),
      );
      await lockAwaited();
      expect(r.filesOf(_a), contains(contains(kCatalogStagedMark)));
      // Then nothing in the folder can be deleted, as Windows holds a jar a
      // JVM has open.
      expect(Process.runSync('chmod', ['555', folder]).exitCode, 0);
      action.release();

      expect(await installing, isA<CatalogNameClash>());
      Process.runSync('chmod', ['755', folder]);
      expect(alias.readAsStringSync(), "foo's code");
      expect(r.filesOf(_a), isNot(contains('Foo@1.cs3')));
      expect((await r.plugin(_id(_a, 'Foo')))?.installed ?? false, isFalse);
    }, skip: Platform.isWindows ? 'chmod is POSIX' : false);

    test('an alias that is no file is never deleted: the install is a name '
        'clash', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Foo', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final folder = Directory('${r.root.path}/plugins/${_slug(_a)}/foo@1.cs3')
        ..createSync(recursive: true);
      final inside = File('${folder.path}/kept')..writeAsStringSync('x');

      expect(
        await _caught(
          r.catalog.install(
            _id(_a, 'Foo'),
            repositoryUrl: _a,
            scope: CallScope(),
          ),
        ),
        isA<CatalogNameClash>(),
      );
      expect(inside.existsSync(), isTrue);
    });

    test("a release of a case alias of an installed row's file deletes "
        'nothing', () async {
      final r = _Rig();
      final upper = await r.install(_a, 'Foo', version: 1);

      await r.catalog.fileReleased(
        r.fileAt('plugins/${_slug(_a)}/foo@1.cs3').path,
      );

      expect(r.fileOf(_a, 'Foo', 1).existsSync(), isTrue);
      expect((await r.plugin(upper))!.installed, isTrue);
    });

    test("the first pass's sweep keeps an installed row's file whose name on "
        "disk differs from its row's only in case", () async {
      final r = _Rig();
      // The file was written as foo@1.cs3; the row names Foo@1.cs3, which
      // a case-insensitive volume reads as the same file.
      r.fileAt('plugins/${_slug(_a)}/foo@1.cs3')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('cs3 of Foo v1');
      final upper = await r.install(_a, 'Foo', version: 1, file: false);

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['foo@1.cs3']);
      expect((await r.plugin(upper))!.installed, isTrue);
    }, skip: caseInsensitive ? false : 'the volume reads names with case');

    test("the first pass's sweep takes a plugin's old file whose name differs "
        'from its own only in case', () async {
      final r = _Rig();
      final id = await r.install(_a, 'Foo', version: 2);
      r.fileAt('plugins/${_slug(_a)}/foo@1.cs3').writeAsStringSync('old');

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['Foo@2.cs3']);
      expect((await r.plugin(id))!.installed, isTrue);
    });
  });

  group('the sweep, file by file (Ruling 2H-55 M1)', () {
    test('a plugin whose name holds the staged mark keeps its file', () async {
      final r = _Rig();
      final id = await r.install(_a, 'Foo.staged-x', version: 3);

      await r.catalog.update(_pass());
      await r.relaunch().update(_pass());

      expect(r.filesOf(_a), ['Foo.staged-x@3.cs3']);
      expect((await r.plugin(id))!.installed, isTrue);
    });

    test("an installed row's current file is kept first, whatever its "
        'name', () async {
      final r = _Rig();
      final id = await r.install(
        _a,
        'Odd',
        version: 1,
        relative: 'plugins/${_slug(_a)}/.Odd@1.cs3.staged-abc',
      );
      r
          .fileAt('plugins/${_slug(_a)}/.Odd@2.cs3.staged-zz9')
          .writeAsStringSync('a crash left me');

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['.Odd@1.cs3.staged-abc']);
      expect((await r.plugin(id))!.installed, isTrue);
    });

    test('a file no row names that only holds the staged mark is kept, and '
        'counted', () async {
      final r = _Rig();
      await r.install(_a, 'Foo', version: 1);
      const others = [
        'Bar.staged-x@3.cs3',
        '.Bar@3.cs3.staged-',
        'Bar@3.cs3.staged-abc',
        '.Bar.staged-abc',
      ];
      for (final name in others) {
        r.fileAt('plugins/${_slug(_a)}/$name').writeAsStringSync('v2');
      }
      r
          .fileAt('plugins/${_slug(_a)}/.Foo@2.cs3.staged-k3x')
          .writeAsStringSync('a crash left me');

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), unorderedEquals([...others, 'Foo@1.cs3']));
      expect(
        r.logs,
        contains('CloudStream: 4 plugin files have no installed row'),
      );
    });

    test("P17: an unreadable installed row's file is kept beside an "
        'uninstalled row of its name in another case (Ruling 2H-63)', () async {
      final r = _Rig();
      final odd = _id(_a, 'Foo');
      final path = 'plugins/${_slug(_a)}/Foo@1.cs3';
      await r.stores.plugins.setInstalled(
        odd,
        version: '1',
        repositoryUrl: _a,
        name: 'Foo',
        detailsJson: jsonEncode({
          'info': _info('Foo', 1),
          'repositoryUrl': _a,
          'file': path,
          'providers': [
            {'name': 5},
          ],
          'extractors': 0,
        }),
      );
      r.fileAt(path)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('Foo');
      final lower = _id(_a, 'foo');
      await r.stores.plugins.setInstalled(
        lower,
        version: '1',
        repositoryUrl: _a,
      );
      await r.stores.plugins.setUninstalled(lower);

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['Foo@1.cs3']);
      expect((await r.plugin(odd))!.installed, isTrue);
    });

    test('a staged name whose nonce is not lower-case letters and digits is '
        'no staged file: it is kept, and counted', () async {
      final r = _Rig();
      await r.install(_a, 'Foo', version: 1);
      r
          .fileAt('plugins/${_slug(_a)}/.Foo@2.cs3.staged-ABC')
          .writeAsStringSync('v2');

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['.Foo@2.cs3.staged-ABC', 'Foo@1.cs3']);
      expect(
        r.logs,
        contains('CloudStream: 1 plugin files have no installed row'),
      );
    });

    test("a crash's staged download of a plugin whose own name holds the "
        'mark is deleted: the last mark is the staged one', () async {
      final r = _Rig();
      final id = await r.install(_a, 'Foo.staged-x', version: 3);
      r
          .fileAt('plugins/${_slug(_a)}/.Foo.staged-x@4.cs3.staged-abc')
          .writeAsStringSync('a crash left me');

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['Foo.staged-x@3.cs3']);
      expect((await r.plugin(id))!.installed, isTrue);
    });

    test('an installed row whose details do not read keeps its file, stays '
        'installed, and writes no failure row', () async {
      final r = _Rig();
      final id = _id(_a, 'Odd');
      final path = 'plugins/${_slug(_a)}/Odd@2.cs3';
      await r.stores.plugins.setInstalled(
        id,
        version: '2',
        repositoryUrl: _a,
        name: 'Odd',
        detailsJson: jsonEncode({
          'info': _info('Odd', 2),
          'repositoryUrl': _a,
          'file': path,
          'providers': [
            {'name': 5},
          ],
          'extractors': 0,
        }),
      );
      r.fileAt(path)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('odd');

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['Odd@2.cs3']);
      expect((await r.plugin(id))!.installed, isTrue);
      expect(await r.failures(), isEmpty);
    });
  });

  // The construction rule (the final review's Stage 3): every build runs on
  // the worker, whatever its size, since what it writes can be many times
  // what it reads. A read that only decodes stored listings keeps the 16 KiB
  // rule.
  group('every build runs on the worker, whatever its size', () {
    Uint8List bytesOf(String text) => Uint8List.fromList(utf8.encode(text));

    test(
      "a check's listing, of an empty list, is built on the worker",
      () async {
        debugCloudStreamListingReadOn = 'unset';
        final built = await buildCloudStreamListing(
          url: _a,
          name: 'R',
          description: null,
          iconUrl: null,
          stored: () async => null,
          lists: [CloudStreamListFetched(_list(_a), body: bytesOf('[]'))],
        );
        expect(built.refusal, isNull);
        expect(debugCloudStreamListingReadOn, _worker);
      },
    );

    test('a listing built from a small stored one alone, its list kept, is '
        'built on the worker', () async {
      debugCloudStreamListingReadOn = 'unset';
      final built = await buildCloudStreamListing(
        url: _a,
        name: 'R',
        description: null,
        iconUrl: null,
        stored: () async => _listing(_a, {
          _list(_a): [_info('Alpha', 1)],
        }),
        lists: [CloudStreamListKept(_list(_a))],
      );
      expect(built.refusal, isNull);
      expect([for (final entry in built.entries) entry.name], ['Alpha']);
      expect(debugCloudStreamListingReadOn, _worker);
    });

    test("a repository's document, a map or a bare list, of a few bytes, is "
        'read on the worker', () async {
      for (final text in [
        '{"name":"R","pluginLists":["https://a.test/plugins.json"]}',
        '[]',
      ]) {
        debugCloudStreamListingReadOn = 'unset';
        final document = await readCloudStreamDocument(
          bytesOf(text),
          url: _a,
          at: Uri.parse(_a),
        );
        expect(document.refusal, isNull, reason: text);
        expect(debugCloudStreamListingReadOn, _worker, reason: text);
      }
    });

    test("a plugin's details, fresh or kept from an earlier version's, are "
        'built on the worker', () async {
      for (final previous in [null, '{"providers":[],"extractors":0}']) {
        debugCloudStreamListingReadOn = 'unset';
        await cloudStreamDetails(
          info: _info('Small', 1),
          repositoryUrl: _a,
          file: 'plugins/x/Small@1.cs3',
          previous: previous,
        );
        expect(debugCloudStreamListingReadOn, _worker, reason: previous);
      }
    });

    test(
      'a stored listing under 16 KiB is read in place, and one of exactly 16 '
      'KiB on the worker',
      () async {
        debugCloudStreamListingReadOn = 'unset';
        await readCloudStreamRow('x' * 16383);
        expect(debugCloudStreamListingReadOn, isNot(_worker));
        await readCloudStreamRow('x' * 16384);
        expect(debugCloudStreamListingReadOn, _worker);
      },
    );
  });

  group('the https upgrade at each fetch (Ruling 2H-55 M4)', () {
    test('an http address of any case is fetched over https, and the stored '
        'address stays as v2 stored it', () async {
      final r = _Rig();
      const typed = 'HTTP://b.test/repo.json';
      expect(
        await cloudStreamRepositoryAddress(
          typed,
          r.shortcodes,
          priority: CallPriority.onScreen,
          scope: CallScope(),
        ),
        typed,
      );
      r.http.answer(
        Uri.parse(_b),
        _json({
          'name': 'Repo b.test',
          'pluginLists': ['hTtP://b.test/one.json', 'http://b.test/two.json'],
        }),
      );
      r.http.answer(
        Uri.parse('https://b.test/one.json'),
        _json([
          {
            'internalName': 'Up',
            'name': 'Up',
            'url': 'HTTP://b.test/Up-v1.cs3',
            'version': 1,
          },
        ]),
      );
      r.http.answer(
        Uri.parse('https://b.test/two.json'),
        _json([
          {
            'internalName': 'Low',
            'name': 'Low',
            'url': 'http://b.test/Low-v1.cs3',
            'version': 1,
          },
        ]),
      );
      r.serveFile('https://b.test/Up-v1.cs3');
      r.serveFile('https://b.test/Low-v1.cs3');

      await r.catalog.addRepository(typed, scope: CallScope());
      await r.catalog.install(
        _id(typed, 'Up'),
        repositoryUrl: typed,
        scope: CallScope(),
      );
      await r.catalog.install(
        _id(typed, 'Low'),
        repositoryUrl: typed,
        scope: CallScope(),
      );

      expect(await r.activeUrls(), [typed]);
      expect(
        [for (final q in r.http.requests) '${q.url}'],
        [
          'https://b.test/repo.json',
          'https://b.test/one.json',
          'https://b.test/two.json',
          'https://b.test/Up-v1.cs3',
          'https://b.test/Low-v1.cs3',
        ],
      );
      expect((await r.plugin(_id(typed, 'Up')))!.installedVersion, '1');
    });

    test(
      "a plugin's address with spaces is fetched with them encoded",
      () async {
        final r = _Rig();
        r.repo(_a, files: false);
        r.http.answer(
          Uri.parse(_list(_a)),
          _json([
            {
              'internalName': 'Spaced',
              'name': 'Spaced',
              'url': 'https://a.test/My Plugin-v1.cs3',
              'version': 1,
            },
          ]),
        );
        r.serveFile('https://a.test/My%20Plugin-v1.cs3');
        await r.catalog.addRepository(_a, scope: CallScope());

        await r.catalog.install(
          _id(_a, 'Spaced'),
          repositoryUrl: _a,
          scope: CallScope(),
        );

        expect(r.sentTo('https://a.test/My%20Plugin-v1.cs3'), 1);
        // Uri.parse would encode the space anyway: the fetch's source names
        // the address as v2 fetched it.
        expect(
          [for (final call in r.stores.scheduler.calls) call.extension],
          contains(const ExtensionId(_cs, 'https://a.test/My%20Plugin-v1.cs3')),
        );
        expect((await r.plugin(_id(_a, 'Spaced')))!.installedVersion, '1');
      },
    );
  });

  group("v2's rules, each pinned (Ruling 2H-55 M5)", () {
    Future<String> resolve(_Rig r, String input) =>
        cloudStreamRepositoryAddress(
          input,
          r.shortcodes,
          priority: CallPriority.onScreen,
          scope: CallScope(),
        );

    test('a bare host is an address, not a code', () async {
      final r = _Rig();
      expect(await resolve(r, 'repo.test'), 'https://repo.test');
      expect(r.http.requests, isEmpty);
    });

    test(
      "a share link's prefix is read as v2 read it, with its case",
      () async {
        final r = _Rig();
        const upper = 'CLOUDSTREAMREPO://raw.example/a/repo.json';
        expect(await resolve(r, upper), upper);
        const shouting = 'HTTPS://CS.REPO/?raw.example/a/repo.json';
        expect(await resolve(r, shouting), shouting);
      },
    );

    test(
      'a web page is refused after a byte-order mark or white space',
      () async {
        final r = _Rig();
        const pages = {
          _a: '\u{FEFF}<!doctype html><title>Sign in</title>',
          _b: ' \n\t\r<html><title>Sign in</title></html>',
        };
        for (final MapEntry(key: url, value: page) in pages.entries) {
          r.http.answer(Uri.parse(url), FakeAnswer.text(page));
          final error = await _caught(
            r.catalog.addRepository(url, scope: CallScope()),
          );
          expect(
            (error as CatalogError).message,
            contains('a web page, not a repository'),
            reason: page,
          );
        }
      },
    );

    test("an imported row's first pass: its document is fetched with no "
        'etag, a list that fails keeps the plugins no list now offers, and '
        'they go once every list reads', () async {
      final r = _Rig();
      const l1 = 'https://a.test/one.json';
      const l2 = 'https://a.test/two.json';
      await r.seedRepo(
        _a,
        etag: 'imp',
        looked: false,
        listing: _v2Listing(_a, [
          _info('Alpha', 1),
          _info('Beta', 1),
          _info('Gamma', 1),
        ]),
      );
      final sent = <String?>[];
      r.http.route(Uri.parse(_a), (request) {
        sent.add(request.headers['If-None-Match']);
        return _json({
          'name': 'Repo a.test',
          'pluginLists': [l1, l2],
        }, etag: 'doc');
      });
      r.http.answer(Uri.parse(l1), _json([_plugin('Alpha', 2)], etag: 'e1'));
      r.http.answer(Uri.parse(l2), FakeAnswer(status: 500));

      final first = await r.catalog.update(_pass());

      expect(sent, [null], reason: 'an imported listing names no lists');
      expect(await r.listed(_a), ['Alpha v2 ($l1)', 'Beta v1', 'Gamma v1']);
      expect(first.failures, isEmpty);
      expect(first.newPlugins, isEmpty);

      r.http.answer(Uri.parse(l2), _json([_plugin('Beta', 1)], etag: 'e2'));
      await r.catalog.update(_pass());

      expect(sent, [null, 'doc']);
      expect(await r.listed(_a), ['Alpha v2 ($l1)', 'Beta v1 ($l2)']);
    });

    test('a stage whose write fails deletes the file it began, and fails '
        'typed', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Test', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final outer = Zone.current;

      final error = await IOOverrides.runZoned(
        () => _caught(
          r.catalog.install(
            _id(_a, 'Test'),
            repositoryUrl: _a,
            scope: CallScope(),
          ),
        ),
        createFile: (path) {
          final real = outer.run(() => File(path));
          return path.contains(kCatalogStagedMark) ? _HalfWritten(real) : real;
        },
      );

      expect(error, isA<CatalogUnexpected>());
      expect(r.filesOf(_a), isEmpty, reason: 'its half-written file is gone');
      expect((await r.plugin(_id(_a, 'Test')))?.installed ?? false, isFalse);
    });

    test("a plugin whose internal name holds @ installs to a file named "
        'without it', () async {
      final r = _Rig();
      r.repo(
        _a,
        lists: {
          _list(_a): [_plugin('Foo@Bar', 1)],
        },
      );
      await r.catalog.addRepository(_a, scope: CallScope());
      final id = _id(_a, 'Foo@Bar');

      await r.catalog.install(id, repositoryUrl: _a, scope: CallScope());

      expect(r.filesOf(_a), ['Foo_Bar@1.cs3']);
      expect(
        (await r.details(id))['file'],
        'plugins/${_slug(_a)}/Foo_Bar@1.cs3',
      );
    });
  });

  group("a switched-off plugin's file goes at once (Ruling 2H-55)", () {
    test("an uninstall deletes a switched-off plugin's file; a switched-on "
        "one's waits for its release", () async {
      final r = _Rig();
      final on = await r.install(_a, 'On', version: 1);
      final off = await r.install(_a, 'Off', version: 1);
      await r.catalog.setEnabled(off, false);
      // As the join does: the switched-on rows alone are registered.
      r.cs.runtime.register(await _sourceOf(r, on));
      final released = <String>[];
      final deletes = <Future<void>>[];
      final listening = r.cs.runtime.releasedFiles.listen((path) {
        released.add(path);
        deletes.add(r.catalog.fileReleased(path));
      });

      await r.catalog.uninstall(off);
      expect(r.filesOf(_a), ['On@1.cs3']);
      await r.catalog.uninstall(on);
      expect(r.filesOf(_a), ['On@1.cs3'], reason: 'it waits for its release');

      // The join reads the uninstall, and lets the plugin go.
      r.cs.runtime.unregister(on);
      await _until(() => released.isNotEmpty);
      await Future.wait(deletes);
      expect(r.filesOf(_a), isEmpty);
      await listening.cancel();
    });

    test('a switched-off plugin the runtime still registers keeps its file '
        'until its release', () async {
      final r = _Rig();
      final off = await r.install(_a, 'Off', version: 1);
      r.cs.runtime.register(await _sourceOf(r, off));
      await r.catalog.setEnabled(off, false);

      await r.catalog.uninstall(off);
      expect(r.filesOf(_a), ['Off@1.cs3']);

      final released = <String>[];
      final deletes = <Future<void>>[];
      final listening = r.cs.runtime.releasedFiles.listen((path) {
        released.add(path);
        deletes.add(r.catalog.fileReleased(path));
      });
      r.cs.runtime.unregister(off);
      await _until(() => released.isNotEmpty);
      await Future.wait(deletes);
      expect(r.filesOf(_a), isEmpty);
      await listening.cancel();
    });

    test("a switched-off plugin's file that another installed row names is "
        'kept', () async {
      final r = _Rig();
      final off = await r.install(_a, 'Off', version: 1);
      await r.catalog.setEnabled(off, false);
      await r.stores.plugins.setInstalled(
        _id(_a, 'Twin'),
        version: '1',
        repositoryUrl: _a,
        detailsJson: jsonEncode({
          'info': _info('Twin', 1),
          'repositoryUrl': _a,
          'file': 'plugins/${_slug(_a)}/Off@1.cs3',
        }),
      );

      await r.catalog.uninstall(off);

      expect(r.filesOf(_a), ['Off@1.cs3']);
    });

    test("a switched-off plugin's file outside the CloudStream folder is never "
        'deleted', () async {
      final r = _Rig();
      r.root.createSync(recursive: true);
      final outside = File('${r.stores.root.path}/elsewhere.cs3')
        ..writeAsStringSync('x');
      // v2's absolute path, and a relative one that climbs out.
      for (final (name, file) in [
        ('Abs', outside.path),
        ('Rel', '../../elsewhere.cs3'),
      ]) {
        final id = _id(_a, name);
        await r.stores.plugins.setInstalled(
          id,
          version: '1',
          repositoryUrl: _a,
          name: name,
          detailsJson: jsonEncode({
            'info': _info(name, 1),
            'repositoryUrl': _a,
            'file': file,
          }),
        );
        await r.catalog.setEnabled(id, false);

        await r.catalog.uninstall(id);

        expect((await r.plugin(id))!.installed, isFalse);
        expect(outside.existsSync(), isTrue, reason: file);
      }
    });

    test("a switched-off plugin's file the runtime holds for another plugin "
        'is kept', () async {
      final r = _Rig();
      final off = await r.install(_a, 'Off', version: 1);
      await r.catalog.setEnabled(off, false);
      r.cs.runtime.register(
        CloudStreamPluginSource(
          id: _id(_a, 'Twin'),
          name: 'Twin',
          version: '1',
          repositoryUrl: _a,
          filePath: r.fileOf(_a, 'Off', 1).path,
        ),
      );

      await r.catalog.uninstall(off);

      expect(r.filesOf(_a), ['Off@1.cs3']);
    });

    test('a switched-off plugin the runtime registers at another file keeps '
        'its file', () async {
      final r = _Rig();
      final off = await r.install(_a, 'Off', version: 2);
      // The runtime holds the version before, the join not caught up.
      r.cs.runtime.register(
        CloudStreamPluginSource(
          id: off,
          name: 'Off',
          version: '1',
          repositoryUrl: _a,
          filePath: r.fileOf(_a, 'Off', 1).path,
        ),
      );
      await r.catalog.setEnabled(off, false);

      await r.catalog.uninstall(off);

      expect(r.filesOf(_a), ['Off@2.cs3']);
    });

    test("an uninstall runs under the lock: a switched-off plugin's file goes "
        'once whoever holds it is done', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final off = await r.install(_a, 'Off', version: 1);
      await r.catalog.setEnabled(off, false);
      final action = takeCatalogLock(r.catalog, r.held, [_a]);
      await action.reached;

      final uninstalling = r.catalog.uninstall(off);
      await lockAwaited();
      expect(r.filesOf(_a), ['Off@1.cs3']);

      action.release();
      await uninstalling;
      expect(r.filesOf(_a), isEmpty);
    });

    test("removing a repository deletes its switched-off plugins' files, and "
        "leaves a registered one's for its release", () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final off = await r.install(_a, 'Off', version: 1);
      final on = await r.install(_a, 'On', version: 1);
      r.cs.runtime.register(await _sourceOf(r, on));
      await r.catalog.setEnabled(off, false);

      await r.catalog.removeRepository(_a);

      expect(r.filesOf(_a), ['On@1.cs3']);
      expect((await r.plugin(off))!.installed, isFalse);
    });

    test("an update deletes a switched-off plugin's old file at its commit; a "
        "switched-on one's waits for its release", () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final off = await r.install(_a, 'Off');
      await r.catalog.setEnabled(off, false);
      await r.install(_a, 'On');
      r.repo(
        _a,
        lists: {
          _list(_a): [
            _plugin('Off', 13),
            _plugin('On', 13),
            _plugin('Solo', 2),
          ],
        },
      );

      await r.catalog.update(_pass());

      expect(r.filesOf(_a), ['Off@13.cs3', 'On@12.cs3', 'On@13.cs3']);

      // The person's update of a switched-off plugin, too.
      final solo = await r.install(_a, 'Solo', version: 1);
      await r.catalog.setEnabled(solo, false);
      await r.catalog.install(solo, repositoryUrl: _a, scope: CallScope());
      expect((await r.plugin(solo))!.installedVersion, '2');
      expect(r.filesOf(_a), contains('Solo@2.cs3'));
      expect(r.filesOf(_a), isNot(contains('Solo@1.cs3')));
    });
  });

  group(
    'a repository a plugin adds takes the pass\'s shape (Ruling 2H-57)',
    () {
      // Plan 6C-3: Ruling 2H-57 I1 held the lock for each fetch, so the action
      // waited for the one under way.
      test('it holds no lock for a fetch: a person\'s action lands while a '
          'list is under way', () async {
        final r = _Rig();
        final id = await r.install(_b, 'Test');
        const l1 = 'https://a.test/one.json';
        const l2 = 'https://a.test/two.json';
        r.http.answer(
          Uri.parse(_a),
          _json({
            'name': 'Repo a.test',
            'pluginLists': [l1, l2],
          }),
        );
        final lists = [r.http.hold(Uri.parse(l1)), r.http.hold(Uri.parse(l2))];

        final adding = r.catalog.repositoryAdded(
          const CloudStreamRepositoryAdded(url: _a),
        );
        for (final (at, list) in lists.indexed) {
          await list.reached;
          await r.catalog.setEnabled(id, at == 1);
          expect((await r.plugin(id))!.enabled, at == 1);
          list.release.complete(_json(<Object?>[]));
        }
        await adding;
        expect((await r.row(_a))!.state, _active);
      });

      test('a repository the person adds and removes while a plugin\'s add '
          'fetches it stays removed', () async {
        final r = _Rig();
        r.http.answer(
          Uri.parse(_a),
          _json({
            'name': 'Repo a.test',
            'pluginLists': [_list(_a)],
          }),
        );
        final heldList = r.http.hold(Uri.parse(_list(_a)));

        final adding = r.catalog.repositoryAdded(
          const CloudStreamRepositoryAdded(url: _a),
        );
        await heldList.reached;
        // The person's own requests are answered at once.
        r.http.answer(Uri.parse(_list(_a)), _json([_plugin('Alpha', 1)]));
        await r.catalog.addRepository(_a, scope: CallScope());
        await r.catalog.removeRepository(_a);
        heldList.release.complete(_json([_plugin('Alpha', 1)]));
        await adding;

        expect((await r.row(_a))!.state, _removed);
      });

      test('a repository a plugin adds during a pass is still added when the '
          'pass is cancelled', () async {
        final r = _Rig();
        await r.seedRepo(_a);
        await r.install(_a, 'Test');
        r.repo(
          _a,
          files: false,
          lists: {
            _list(_a): [_plugin('Test', 13)],
          },
        );
        r.repo(_b);
        final download = r.http.hold(Uri.parse(_fileUrl('Test', 13)));
        final heldB = r.http.hold(Uri.parse(_b));
        final scope = CallScope();

        final passing = r.catalog.update(_pass(scope: scope));
        await download.reached;
        final adding = r.catalog.repositoryAdded(
          const CloudStreamRepositoryAdded(url: _b),
        );
        await heldB.reached;
        scope.cancel();
        expect((await passing).stopped, isTrue);
        heldB.release.complete(
          _json({
            'name': 'Repo b.test',
            'pluginLists': [_list(_b)],
          }),
        );
        await adding;

        expect((await r.row(_b))!.state, _active);
        expect(
          r.http.sentTo(Uri.parse(_b)).single.request.personWaiting,
          isFalse,
          reason: 'at background priority while the pass ran',
        );
      });
    },
  );

  group("the utility step's unload (Ruling 2H-57 I2)", () {
    test('a cancel during an unload the engine has not answered stops the '
        'pass at once', () async {
      final r = _Rig();
      await r.cs.run(() async {
        final mega = r.cs.register('Mega', providers: const []);
        final path = r.cs.pathOf(mega);
        await r.catalog.update(_pass());
        r.cs.heldUnloads.add(path);
        final scope = CallScope();
        var done = false;

        final passing = r.catalog.update(_pass(scope: scope)).then((report) {
          done = true;
          return report;
        });
        final unload = await r.cs.next('unloadPlugin', path: path);
        scope.cancel();
        await r.cs.eventually(() => done, within: const Duration(seconds: 2));

        expect((await passing).stopped, isTrue);
        unload.answer({'unloaded': true});
      });
    });

    test('an unload unanswered after 10 s is warned of by label, its load '
        'skipped, and the pass goes on', () async {
      final r = _Rig();
      await r.cs.run(() async {
        final mega = r.cs.register('Mega', providers: const []);
        final other = r.cs.register('Other', providers: const []);
        final megaPath = r.cs.pathOf(mega);
        final otherPath = r.cs.pathOf(other);
        await r.catalog.update(_pass());
        r.cs.heldUnloads.add(megaPath);

        final passing = r.catalog.update(_pass());
        final unload = await r.cs.next('unloadPlugin', path: megaPath);
        await r.cs.time.advance(const Duration(seconds: 10));
        final report = await passing;

        expect(report.stopped, isFalse);
        expect(
          r.logs,
          contains(
            'CloudStream: ${mega.label} was not unloaded within 10 s; its '
            'load is skipped',
          ),
        );
        expect(
          [
            for (final path in r.cs.loads)
              if (path == megaPath) path,
          ],
          hasLength(1),
          reason: 'its load was skipped',
        );
        expect(
          [
            for (final path in r.cs.loads)
              if (path == otherPath) path,
          ],
          hasLength(2),
          reason: 'the pass went on',
        );
        unload.answer({'unloaded': true});
      });
    });

    test(
      'a utility plugin this pass updates is not loaded on its old code',
      () async {
        final r = _Rig();
        await r.cs.run(() async {
          await r.seedRepo(_a);
          final mega = await r.install(_a, 'Mega', version: 1);
          r.cs.runtime.register(await _sourceOf(r, mega));
          r.repo(
            _a,
            lists: {
              _list(_a): [_plugin('Mega', 2)],
            },
          );

          final report = await r.catalog.update(_pass());

          expect(report.updated, ['Mega']);
          expect(r.cs.loads, isEmpty);
          expect(r.cs.unloads, isEmpty);
        });
      },
    );

    test('a load the runtime refuses, switched off, is warned of as not '
        'loaded (cancelled)', () async {
      final r = _Rig();
      await r.cs.run(() async {
        final mega = r.cs.register('Mega', providers: const []);
        await r.cs.runtime.setEnabled(false);

        final report = await r.catalog.update(_pass());

        expect(report.stopped, isFalse);
        expect(
          r.logs,
          contains('CloudStream: ${mega.label} was not loaded (cancelled)'),
        );
      });
    });
  });

  test("a cancel that lands while a pass's install waits for the lock "
      'installs nothing, and deletes what was staged', () async {
    final r = _Rig();
    await r.seedRepo(_a);
    final id = await r.install(_a, 'Test');
    r.repo(
      _a,
      files: false,
      lists: {
        _list(_a): [_plugin('Test', 13)],
      },
    );
    final download = r.http.hold(Uri.parse(_fileUrl('Test', 13)));
    final scope = CallScope();

    final passing = r.catalog.update(_pass(scope: scope));
    await download.reached;
    // A person's action holds the lock.
    final action = takeCatalogLock(r.catalog, r.held, [_a]);
    await action.reached;
    download.release.complete(FakeAnswer.text('PK cs3 v13'));
    // The pass reaches its install's commit, its file staged.
    await lockAwaited();
    expect(r.filesOf(_a), contains(contains('.staged-')));
    scope.cancel();
    action.release();
    final report = await passing;

    expect(report.stopped, isTrue);
    expect(report.updated, isEmpty);
    expect((await r.plugin(id))!.installedVersion, '12');
    expect(await r.failures(), isEmpty);
    expect(r.filesOf(_a), ['Test@12.cs3']);
    // Its check was written before the download (plan 6C-3; Ruling 2H-8 had
    // one commit at a pass's end).
    expect((await r.row(_a))!.lastCheckedAt, isNotNull);
  });

  group("the review's rules, each pinned (Ruling 2H-57 I3, M4)", () {
    test("a check the pass read before a removal and a re-add is dropped, and "
        "the re-add's listing stands", () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Alpha', 1)]));
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Old', 1)],
        },
      );
      final heldList = r.http.hold(Uri.parse(_list(_a)));
      final passing = r.catalog.update(_pass());
      await heldList.reached;
      // The person's own requests are answered at once.
      r.http.answer(Uri.parse(_list(_a)), _json([_plugin('New', 1)]));
      await r.catalog.removeRepository(_a);
      await r.catalog.addRepository(_a, scope: CallScope());
      heldList.release.complete(_json([_plugin('Old', 1)]));
      await passing;

      expect(await r.listed(_a), ['New v1 (${_list(_a)})']);
      expect((await r.row(_a))!.state, _active);
    });

    test("a lost file's failed download writes an install row, its message "
        "the download's, and the extension stays installed", () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test', file: false);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 12)],
        },
      );
      r.http.answer(Uri.parse(_fileUrl('Test', 12)), FakeAnswer(status: 500));

      await r.catalog.update(_pass());

      expect((await r.plugin(id))!.filesMissing, isTrue);
      expect(
        [for (final failure in await r.failures()) (failure.id, failure.kind)],
        [(id, ExtensionFailureKinds.install)],
      );
      expect(
        catalogFaultOf((await r.failures()).single.message).code,
        isNot(CatalogFaultCode.filesMissing),
      );
    });

    test('a removal goes by the exact address: another spelling keeps its '
        'plugins', () async {
      final r = _Rig();
      const spelled = 'https://a.test/repo.json/';
      await r.seedRepo(_a);
      await r.seedRepo(spelled, position: 1);
      await r.install(_a, 'Alpha', version: 1);
      final other = await r.install(spelled, 'Alpha', version: 1);

      await r.catalog.removeRepository(_a);

      expect((await r.plugin(other))!.installedVersion, '1');
    });

    test("the person's commit re-checks a name clash", () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        listing: _v2Listing(_a, [_info('Foo', 1), _info('foo', 1)]),
      );
      final held = r.http.hold(Uri.parse(_fileUrl('foo', 1)));
      final installing = _caught(
        r.catalog.install(
          _id(_a, 'foo'),
          repositoryUrl: _a,
          scope: CallScope(),
        ),
      );
      await held.reached;
      // Foo lands while foo downloads, its file not on disk, so no case
      // alias stands in for the rows' re-check.
      await r.install(_a, 'Foo', version: 1, file: false);
      held.release.complete(FakeAnswer.text('PK cs3'));

      expect(await installing, isA<CatalogNameClash>());
      expect((await r.plugin(_id(_a, 'foo')))?.installed ?? false, isFalse);
    });

    test("the pass's commit re-checks a name clash", () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final lower = _id(_a, 'foo');
      await r.stores.plugins.setInstalled(
        lower,
        version: '1',
        repositoryUrl: _a,
      );
      await r.stores.plugins.setUninstalled(lower);
      await r.stores.failures.record(lower, ExtensionFailureKinds.install, 'x');
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Foo', 1), _plugin('foo', 1)],
        },
      );
      final held = r.http.hold(Uri.parse(_fileUrl('foo', 1)));

      final passing = r.catalog.update(_pass(retryFailed: true));
      await held.reached;
      // Its file not on disk, so no case alias stands in for the rows'
      // re-check.
      await r.install(_a, 'Foo', version: 1, file: false);
      held.release.complete(FakeAnswer.text('PK cs3'));
      final report = await passing;

      expect(report.failures.single, isA<CatalogNameClash>());
      expect((await r.plugin(lower))!.installed, isFalse);
    });

    test('a re-add of a removed repository never looked at stamps its '
        'plugins seen', () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        state: _removed,
        looked: false,
        listing: _v2Listing(_a, [_info('Alpha', 1)]),
      );
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 1), _plugin('Bravo', 1)],
        },
      );

      await r.catalog.addRepository(_a, scope: CallScope());

      expect((await r.plugin(_id(_a, 'Bravo')))?.seenAt, _now);
    });

    test("a step's error is not reported when its check was dropped", () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Alpha', 1)]));
      r.repo(_a, files: false);
      final heldList = r.http.hold(Uri.parse(_list(_a)));
      final passing = r.catalog.update(_pass());
      await heldList.reached;
      final removing = r.catalog.removeRepository(_a);
      heldList.release.complete(FakeAnswer(status: 500));
      await removing;
      final report = await passing;

      expect((await r.row(_a))!.state, _removed);
      expect(report.failures, isEmpty);
    });

    test('new plugins are not reported when the check was dropped', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Alpha', 1)]));
      r.repo(_a, files: false);
      final heldList = r.http.hold(Uri.parse(_list(_a)));
      final passing = r.catalog.update(_pass());
      await heldList.reached;
      final removing = r.catalog.removeRepository(_a);
      heldList.release.complete(
        _json([_plugin('Alpha', 1), _plugin('Charlie', 1)]),
      );
      await removing;
      final report = await passing;

      expect((await r.row(_a))!.state, _removed);
      expect(report.newPlugins, isEmpty);
    });

    test('a plugin seen mid-pass is not reported new', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Alpha', 1)]));
      r.repo(_a, files: false);
      final heldList = r.http.hold(Uri.parse(_list(_a)));
      final passing = r.catalog.update(_pass());
      await heldList.reached;
      await r.stores.plugins.markSeen([_id(_a, 'Charlie')]);
      heldList.release.complete(
        _json([_plugin('Alpha', 1), _plugin('Charlie', 1)]),
      );
      final report = await passing;

      expect(report.newPlugins, isEmpty);
    });
  });

  group("the pass's wait for the adds in flight (Ruling 2H-64)", () {
    test('a repository a plugin adds whose list answers after the quiet is '
        "still reported under the plugin's name", () async {
      // A 20 s quiet and a 5 min cap, on the rig's fake time (M4).
      final r = _Rig(
        waitQuiet: const Duration(seconds: 20),
        waitMost: const Duration(minutes: 5),
      );
      await r.cs.run(() async {
        r.http.answer(
          Uri.parse(_a),
          _json({
            'name': 'Repo a.test',
            'pluginLists': [_list(_a)],
          }),
        );
        final heldList = r.http.hold(Uri.parse(_list(_a)));
        final listening = r.cs.runtime.repositoriesAdded.listen(
          (event) => unawaited(r.catalog.repositoryAdded(event)),
        );
        final mega = r.cs.register('Mega', providers: const []);
        final path = r.cs.pathOf(mega);
        var done = false;

        final passing = r.catalog.update(_pass()).then((report) {
          done = true;
          return report;
        });
        await r.cs.eventually(() => r.cs.loads.isNotEmpty);
        r.cs.engine.emit({
          'event': 'repositoryAdded',
          'url': _a,
          'plugin': path,
        });
        await heldList.reached;
        // Past the quiet, well inside the cap.
        await r.cs.time.advance(const Duration(seconds: 21));
        await pumpEventQueue(times: 50);
        expect(done, isFalse, reason: 'the add is in flight');
        heldList.release.complete(_json([_plugin('Alpha', 1)]));
        final report = await passing;

        expect(report.addedRepositories, {
          'Mega': ['Repo a.test'],
        });
        expect((await r.row(_a))!.state, _active);
        await listening.cancel();
      });
    });

    test('a second event for an address being added joins that add: one '
        'fetch, one arrival, and the report names it once', () async {
      // A 20 s quiet and a 5 min cap, on the rig's fake time, so the wait
      // is still under way when the events arrive (M4).
      final r = _Rig(
        waitQuiet: const Duration(seconds: 20),
        waitMost: const Duration(minutes: 5),
      );
      await r.cs.run(() async {
        r.http.answer(
          Uri.parse(_a),
          _json({
            'name': 'Repo a.test',
            'pluginLists': [_list(_a)],
          }),
        );
        final heldList = r.http.hold(Uri.parse(_list(_a)));
        final listening = r.cs.runtime.repositoriesAdded.listen(
          (event) => unawaited(r.catalog.repositoryAdded(event)),
        );
        final mega = r.cs.register('Mega', providers: const []);
        final path = r.cs.pathOf(mega);

        final passing = r.catalog.update(_pass());
        await r.cs.eventually(() => r.cs.loads.isNotEmpty);
        r.cs.engine.emit({
          'event': 'repositoryAdded',
          'url': _a,
          'plugin': path,
        });
        await heldList.reached;
        // The same address again, and as v2 stored an http one.
        for (final url in [_a, 'http://a.test/repo.json']) {
          r.cs.engine.emit({
            'event': 'repositoryAdded',
            'url': url,
            'plugin': path,
          });
        }
        await pumpEventQueue(times: 50);
        heldList.release.complete(_json([_plugin('Alpha', 1)]));
        await r.cs.eventually(() async => (await r.row(_a)) != null);
        await r.cs.time.advance(const Duration(seconds: 20));
        final report = await passing;

        expect(r.sentTo(_a), 1);
        expect(r.sentTo(_list(_a)), 1);
        expect(report.addedRepositories, {
          'Mega': ['Repo a.test'],
        });
        expect(
          r.logs,
          contains(
            'CloudStream: 1 repositories came from plugins during the '
            'pass',
          ),
        );
        await listening.cancel();
      });
    });

    test('outside a pass, two events for one address fetch it once, and '
        'both end with its add', () async {
      final r = _Rig();
      r.repo(_a);
      final held = r.http.hold(Uri.parse(_a));

      final first = r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _a),
      );
      await held.reached;
      var secondEnded = false;
      final second = r.catalog
          .repositoryAdded(const CloudStreamRepositoryAdded(url: _a))
          .then((_) => secondEnded = true);
      await pumpEventQueue(times: 50);
      expect(secondEnded, isFalse, reason: 'it ends with the add it joined');
      held.release.complete(
        _json({
          'name': 'Repo a.test',
          'pluginLists': [_list(_a)],
        }),
      );
      await first;
      await second;

      expect(r.sentTo(_a), 1);
      expect(await r.activeUrls(), [_a]);
    });

    test('an add that fails releases the events that joined it, and its '
        'address: a later event fetches it again', () async {
      final r = _Rig();
      final heldA = r.http.hold(Uri.parse(_a));
      final first = r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _a),
      );
      await heldA.reached;
      var joinerEnded = false;
      final joiner = r.catalog
          .repositoryAdded(const CloudStreamRepositoryAdded(url: _a))
          .then((_) => joinerEnded = true);
      heldA.release.complete(FakeAnswer(status: 500));
      await first;
      await joiner.timeout(const Duration(seconds: 5));

      expect(joinerEnded, isTrue);
      expect(r.sentTo(_a), 1);
      r.repo(_a);
      await r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _a),
      );
      expect(r.sentTo(_a), 2, reason: 'the failed add left nothing in flight');
      expect((await r.row(_a))?.state, _active);
    });

    test("an add that fails leaves the pass's wait, which ends after the "
        'quiet, not at the cap', () async {
      // A 20 s quiet and a 5 min cap, on the rig's fake time (M4).
      final r = _Rig(
        waitQuiet: const Duration(seconds: 20),
        waitMost: const Duration(minutes: 5),
      );
      await r.cs.run(() async {
        final heldA = r.http.hold(Uri.parse(_a));
        final listening = r.cs.runtime.repositoriesAdded.listen(
          (event) => unawaited(r.catalog.repositoryAdded(event)),
        );
        final mega = r.cs.register('Mega', providers: const []);
        final path = r.cs.pathOf(mega);
        var done = false;
        final passing = r.catalog.update(_pass()).then((report) {
          done = true;
          return report;
        });
        await r.cs.eventually(() => r.cs.loads.isNotEmpty);
        r.cs.engine.emit({
          'event': 'repositoryAdded',
          'url': _a,
          'plugin': path,
        });
        await heldA.reached;
        heldA.release.complete(FakeAnswer(status: 500));
        await r.cs.eventually(
          () => r.logs.any((line) => line.contains(_host(_a))),
        );
        await pumpEventQueue(times: 50);
        expect(done, isFalse, reason: 'its quiet has not passed');
        await r.cs.time.advance(const Duration(seconds: 20));
        await r.cs.eventually(() => done);
        expect(
          r.cs.time.elapsed,
          const Duration(seconds: 20),
          reason: 'not the cap',
        );

        expect((await passing).stopped, isFalse);
        await listening.cancel();
      });
    });

    test("an add of an address that has a row leaves the pass's wait at once, "
        'and fetches nothing', () async {
      // A 20 s quiet and a 5 min cap, on the rig's fake time (M4).
      final r = _Rig(
        waitQuiet: const Duration(seconds: 20),
        waitMost: const Duration(minutes: 5),
      );
      await r.cs.run(() async {
        await r.seedRepo(_a, state: _removed);
        final listening = r.cs.runtime.repositoriesAdded.listen(
          (event) => unawaited(r.catalog.repositoryAdded(event)),
        );
        final mega = r.cs.register('Mega', providers: const []);
        final path = r.cs.pathOf(mega);
        var done = false;
        final passing = r.catalog.update(_pass()).then((report) {
          done = true;
          return report;
        });
        await r.cs.eventually(() => r.cs.loads.isNotEmpty);
        r.cs.engine.emit({
          'event': 'repositoryAdded',
          'url': _a,
          'plugin': path,
        });
        await pumpEventQueue(times: 50);
        await r.cs.time.advance(const Duration(seconds: 20));
        await r.cs.eventually(() => done);
        expect(
          r.cs.time.elapsed,
          const Duration(seconds: 20),
          reason: 'not the cap',
        );

        expect((await passing).stopped, isFalse);
        expect(r.sentTo(_a), 0);
        await listening.cancel();
      });
    });

    test(
      'an arrival restarts the quiet even after one passed with an add in '
      'flight: a repository arriving within the quiet of it is reported',
      () async {
        // A 20 s quiet and a 5 min cap, on the rig's fake time, so the order of
        // events is all that counts (M4; NR3-3).
        final r = _Rig(
          waitQuiet: const Duration(seconds: 20),
          waitMost: const Duration(minutes: 5),
        );
        await r.cs.run(() async {
          // B has a row: its add ends at its rows' read.
          await r.seedRepo(_b, state: _removed);
          r.http.answer(
            Uri.parse(_a),
            _json({
              'name': 'Repo a.test',
              'pluginLists': [_list(_a)],
            }),
          );
          final heldListA = r.http.hold(Uri.parse(_list(_a)));
          r.repo(_c);
          final listening = r.cs.runtime.repositoriesAdded.listen(
            (event) => unawaited(r.catalog.repositoryAdded(event)),
          );
          final mega = r.cs.register('Mega', providers: const []);
          final path = r.cs.pathOf(mega);
          final passing = r.catalog.update(_pass());
          await r.cs.eventually(() => r.cs.loads.isNotEmpty);
          void emit(String url) => r.cs.engine.emit({
            'event': 'repositoryAdded',
            'url': url,
            'plugin': path,
          });
          emit(_a);
          await heldListA.reached;
          // The quiet passes with A in flight.
          await r.cs.time.advance(const Duration(seconds: 21));
          // B arrives, restarting the quiet, and ends; then A lands.
          emit(_b);
          await pumpEventQueue(times: 20);
          heldListA.release.complete(_json([_plugin('Alpha', 1)]));
          await r.cs.eventually(() async => (await r.row(_a)) != null);
          // C arrives within B's quiet: no time has passed since B.
          emit(_c);
          await r.cs.eventually(() async => (await r.row(_c)) != null);
          await r.cs.time.advance(const Duration(seconds: 20));
          final report = await passing;

          expect(report.addedRepositories, {
            'Mega': ['Repo a.test', 'Repo c.test'],
          });
          await listening.cancel();
        });
      },
    );
  });

  group('a landed add (Ruling 2H-70)', () {
    /// [view] as text: each of its fields, and each of its plugins'.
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

    /// The add of [_a] through a catalog whose second read of the plugin
    /// rows fails, as the add's read-back after its commit makes it, and the
    /// view the rows then give, read through a catalog that reads them.
    Future<(CatalogRepositoryView, CatalogRepositoryView)> addFailingBack(
      _Rig r, {
      Clock? clock,
    }) async {
      var reads = 0;
      final catalog = r.relaunch(
        pluginRows: () {
          if (++reads >= 2) throw StateError('the rows cannot be read');
          return r.stores.plugins;
        },
        clock: clock,
      );
      final view = await catalog.addRepository(_a, scope: CallScope());
      expect(reads, greaterThanOrEqualTo(2));
      final read = (await r.catalog.repositories()).singleWhere(
        (one) => one.url == _a,
      );
      return (view, read);
    }

    test('an add whose read-back fails after its commit returns the view its '
        'own rows give, and its row stays written', () async {
      final r = _Rig();
      await r.seedRepo(_b, position: 4);
      await r.install(_a, 'Beta', version: 1);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 2), _plugin('Beta', 2)],
        },
      );

      final (view, read) = await addFailingBack(r);

      expect(described(view), described(read));
      expect(view.position, 5);
      expect([for (final p in view.packages) p.isNew], [false, false]);
      final row = (await r.row(_a))!;
      expect(row.state, _active);
      expect(row.lastCheckedAt, _now);
      expect(
        r.logs,
        contains(
          'CloudStream: cloudstream:a.test was added; its view could not be '
          'read back (StateError)',
        ),
      );
    });

    test('a removed repository added again whose read-back fails returns the '
        'view its own rows give, in its place', () async {
      final r = _Rig();
      await r.seedRepo(_b, position: 4);
      await r.seedRepo(
        _a,
        state: _removed,
        position: 2,
        listing: _v2Listing(_a, [_info('Alpha', 1)]),
      );
      await r.install(_a, 'Beta', version: 1);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 2), _plugin('Beta', 2)],
        },
      );

      final (view, read) = await addFailingBack(r);

      expect(described(view), described(read));
      expect(view.position, 2);
      expect((await r.row(_a))!.state, _active);
    });

    // Part B's third re-review (NR3-2), K14 to K16: the fallback is the row
    // the add wrote whatever the rows held, built from what the batch says
    // it wrote, not from copies of its rules.
    test("a new row beside a removed row at the top position is at the batch's "
        'position (K14)', () async {
      final r = _Rig();
      await r.seedRepo(_b, position: 3);
      await r.seedRepo(_c, state: _removed, position: 7);
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 1)],
        },
      );

      final (view, read) = await addFailingBack(r);

      expect(described(view), described(read));
      expect(view.position, 8);
    });

    test('an imported repository never looked at, added again, shows none of '
        'its plugins new (K15)', () async {
      final r = _Rig();
      await r.seedRepo(
        _a,
        state: _removed,
        position: 1,
        looked: false,
        listing: _v2Listing(_a, [_info('Alpha', 1)]),
      );
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 1), _plugin('Bravo', 1)],
        },
      );

      final (view, read) = await addFailingBack(r);

      expect(described(view), described(read));
      expect([for (final p in view.packages) p.isNew], [false, false]);
    });

    test('a re-add of a row switched off, named otherwise and whose last check '
        'failed is the row the add wrote (K16)', () async {
      final r = _Rig();
      await r.stores.repositories.upsert(
        ExtensionRepository(
          system: _cs,
          url: _a,
          kind: ExtensionRepository.repositoryKind,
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
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 1)],
        },
      );

      final (view, read) = await addFailingBack(r);

      expect(described(view), described(read));
      expect(view.enabled, isFalse);
      expect(view.name, 'Repo a.test');
      expect(view.lastError, isNull);
    });

    // NR3-1, K17: on the app's kind of clock, local and to the microsecond,
    // the fallback's times are the store's, UTC to the millisecond.
    test("on a local clock to the microsecond, the fallback's times are the "
        "store's (K17)", () async {
      final r = _Rig();
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Alpha', 1)],
        },
      );

      final (view, read) = await addFailingBack(
        r,
        clock: Clock.fixed(DateTime(2026, 11, 18, 12, 0, 0, 0, 123)),
      );

      expect(view.lastCheckedAt, read.lastCheckedAt);
      expect(view.lastCheckedAt!.isUtc, isTrue);
    });
  });

  group('after a commit (Ruling 2H-64)', () {
    test("a throw in the commit of a pass's install, before it takes the "
        "staged download, is that plugin's failure, and leaves the download "
        'for the pass to delete', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      r.repo(
        _a,
        files: false,
        lists: {
          _list(_a): [_plugin('Test', 13)],
        },
      );
      var failing = false;
      final catalog = r.relaunch(
        folder: () {
          if (failing) throw StateError('the folder cannot be read');
          return r.root;
        },
      );
      final download = r.http.hold(Uri.parse(_fileUrl('Test', 13)));

      final passing = catalog.update(_pass());
      await download.reached;
      // A person's action holds the lock, so the install waits for it.
      final action = takeCatalogLock(catalog, r.held, [_a]);
      await action.reached;
      download.release.complete(FakeAnswer.text('PK cs3 v13'));
      await lockAwaited();
      expect(r.filesOf(_a), contains(contains(kCatalogStagedMark)));
      // From here the folder can't be read: the commit's first read of it.
      failing = true;
      action.release();

      // Its own alone (plan 6C-3): it was the whole pass's once.
      final report = await passing;
      expect(report.failures.single, isA<CatalogUnexpected>());
      expect(report.updated, isEmpty);
      expect(
        [for (final failure in await r.failures()) (failure.id, failure.kind)],
        [(id, ExtensionFailureKinds.update)],
      );
      expect(r.filesOf(_a), ['Test@12.cs3']);
      expect((await r.plugin(id))!.installedVersion, '12');
    });

    test('an uninstall whose cleanup cannot read the folder returns, its row '
        'written, and warns by label', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      final id = await r.install(_a, 'Test');
      await r.stores.plugins.setEnabled(id, false);
      var reads = 0;
      // The uninstall reads the folder once before its commit, for the
      // switched-off file, and then for the guards.
      final catalog = r.relaunch(
        folder: () {
          if (++reads >= 2) throw StateError('the folder cannot be read');
          return r.root;
        },
      );

      await catalog.uninstall(id);

      expect(reads, greaterThanOrEqualTo(2));
      expect((await r.plugin(id))!.installed, isFalse);
      expect(r.filesOf(_a), ['Test@12.cs3']);
      expect(
        r.logs,
        contains(
          'CloudStream: the file of ${id.label} was not deleted (StateError); '
          'a release or a later launch takes it',
        ),
      );
    });

    test("a landed install whose cleanup cannot read the folder returns, at "
        'its new version', () async {
      final r = _Rig();
      await r.seedRepo(_a, listing: _v2Listing(_a, [_info('Off', 2)]));
      final off = await r.install(_a, 'Off', version: 1);
      await r.stores.plugins.setEnabled(off, false);
      r.serveFile(_fileUrl('Off', 2));
      // Once the new file is in place the folder can't be read, so the
      // switched-off plugin's old file is left.
      final catalog = r.relaunch(
        folder: () {
          if (r.fileOf(_a, 'Off', 2).existsSync()) {
            throw StateError('the folder cannot be read');
          }
          return r.root;
        },
      );

      await catalog.install(off, repositoryUrl: _a, scope: CallScope());

      expect((await r.plugin(off))!.installedVersion, '2');
      expect(r.filesOf(_a), ['Off@1.cs3', 'Off@2.cs3']);
      expect(
        r.logs,
        contains(
          'CloudStream: the file of ${off.label} was not deleted '
          '(StateError); a release or a later launch takes it',
        ),
      );
    });
  });

  // Ruling 2H-76 (the final review's I1): a repository's listing is bounded
  // as a whole, as SkyStream's is. It names at most
  // kCatalogMaxListsPerRepository plugin lists, and its fetches add up to at
  // most kCatalogListingFetchMaxBytes, counted as each arrives. The person's
  // add and the pass refuse it alike, typed, and store no listing.
  group("a repository's listing as a whole (Ruling 2H-76)", () {
    test('one naming 64 lists is a repository, and one naming 65 is none, at '
        'its add and at a pass: none of its lists is fetched, and nothing is '
        'stored', () async {
      final r = _Rig();
      Map<String, List<Map<String, Object?>>> lists(String host, int count) => {
        for (var i = 0; i < count; i++)
          'https://$host/list-$i.json': <Map<String, Object?>>[],
      };
      int listsAsked(String host) => [
        for (final request in r.http.requests)
          if ('${request.url}'.startsWith('https://$host/list-')) request,
      ].length;

      r.repo(_a, lists: lists('a.test', 64));
      await r.catalog.addRepository(_a, scope: CallScope());
      expect(listsAsked('a.test'), 64);

      r.repo(_b, lists: lists('b.test', 65));
      final error = await _caught(
        r.catalog.addRepository(_b, scope: CallScope()),
      );
      expect(
        error,
        isA<CatalogNotARepository>()
            .having((e) => e.subject, 'subject', 'cloudstream:b.test')
            .having((e) => '${e.cause}', 'cause', contains('more than 64')),
      );
      expect(listsAsked('b.test'), 0);
      expect(await r.row(_b), isNull);

      // A's document names 65 now: the pass refuses it alike, and keeps what
      // A stored.
      final stored = await r.storedListing(_a);
      r.repo(_a, lists: lists('a.test', 65));
      final report = await r.catalog.update(_pass());

      expect(report.failures.single, isA<CatalogNotARepository>());
      expect(listsAsked('a.test'), 64, reason: 'none fetched by the pass');
      expect(await r.storedListing(_a), stored);
    });

    // [url]'s document, naming the lists `one`, `two` and `three`, served,
    // and how many bytes it is.
    (List<String>, int) documentOf(_Rig r, String url) {
      final host = _host(url);
      final lists = [
        for (final name in ['one', 'two', 'three']) 'https://$host/$name.json',
      ];
      final document = _json({'name': 'Repo $host', 'pluginLists': lists});
      r.http.answer(Uri.parse(url), document);
      return (lists, document.body.length);
    }

    // [lists] served so that, after a document of [documentBytes], the
    // fetches come to the cap exactly once the third arrives; or, [over],
    // pass it by one byte as the second arrives. The first is at the
    // per-list cap, and the third is an empty list.
    void serveLists(
      _Rig r,
      List<String> lists,
      int documentBytes, {
      bool over = false,
    }) {
      final before = documentBytes + kCatalogListingMaxBytes;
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
      final (aLists, aBytes) = documentOf(r, _a);
      serveLists(r, aLists, aBytes);
      final (bLists, bBytes) = documentOf(r, _b);
      serveLists(r, bLists, bBytes, over: true);

      final view = await r.catalog.addRepository(_a, scope: CallScope());

      expect(view.url, _a);
      expect(await r.activeUrls(), [_a]);
      expect([for (final list in aLists) r.sentTo(list)], [1, 1, 1]);

      final error = await _caught(
        r.catalog.addRepository(_b, scope: CallScope()),
      );

      expect(
        error,
        isA<CatalogTooLarge>()
            .having((e) => e.limitBytes, 'limit', kCatalogListingFetchMaxBytes)
            .having((e) => e.subject, 'subject', 'cloudstream:b.test'),
      );
      expect(await r.row(_b), isNull);
      expect([for (final list in bLists) r.sentTo(list)], [1, 1, 0]);
    });

    test('a pass whose fetches pass 8 MiB refuses the listing typed, and '
        'keeps the one stored', () async {
      final r = _Rig();
      final (lists, bytes) = documentOf(r, _a);
      serveLists(r, lists, bytes);
      await r.catalog.addRepository(_a, scope: CallScope());
      final stored = await r.storedListing(_a);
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
      expect(await r.storedListing(_a), stored);
      expect((await r.row(_a))!.lastError, isNotNull);
      expect(
        r.sentTo(lists[2]),
        1,
        reason: 'by the add alone: the pass stopped at the second',
      );
    });

    // Rulings 2H-78, 2H-79 (a) and 2H-83: what goes into a build counts
    // toward the 8 MiB: the document and each list, by the bytes fetched, or
    // by the length of what is kept of the stored text.
    group('what a build holds counts', () {
      // [url]'s three lists, each with its etag.
      List<String> listsOf(String url) => [
        for (final name in ['one', 'two', 'three'])
          'https://${_host(url)}/$name.json',
      ];
      Map<String, String> etagsOf(String url) => {
        for (final (index, list) in listsOf(url).indexed)
          list: '"${['o1', 't1', 'h1'][index]}"',
      };

      // [url]'s stored listing, exactly [length] long, as a build writes it:
      // its three lists, the first offering Alpha, with a description that
      // makes up the length.
      String storedOf(String url, int length) {
        final lists = listsOf(url);
        String of(int pad) => _listing(url, {
          lists[0]: [
            {..._info('Alpha', 1, host: _host(url)), 'description': 'x' * pad},
          ],
          lists[1]: const [],
          lists[2]: const [],
        }, etags: etagsOf(url));
        final text = of(length - of(0).length);
        expect(text.length, length);
        return text;
      }

      // [url]'s document and lists answering 304 to their stored etags, but
      // for [fresh], answered as given.
      void serve(
        _Rig r,
        String url, {
        Map<String, FakeAnswer> fresh = const {},
      }) {
        r.http.route(
          Uri.parse(url),
          (request) => request.headers['If-None-Match'] == '"d"'
              ? FakeAnswer(status: 304)
              : _json({
                  'name': 'Repo ${_host(url)}',
                  'pluginLists': listsOf(url),
                }),
        );
        final etags = etagsOf(url);
        for (final list in listsOf(url)) {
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

      List<int> listsAsked(_Rig r, String url) => [
        for (final list in listsOf(url)) r.sentTo(list),
      ];

      Matcher tooLarge(String subject) => isA<CatalogTooLarge>()
          .having((e) => e.limitBytes, 'limit', kCatalogListingFetchMaxBytes)
          .having((e) => e.subject, 'subject', subject);

      test('a stored listing of exactly 8 MiB, its lists unchanged, checks; '
          'one character more is too large to write again, and is '
          'kept', () async {
        final r = _Rig();
        final exact = storedOf(_a, kCatalogListingFetchMaxBytes);
        await r.seedRepo(_a, listing: exact, etag: '"d"');
        final over = storedOf(_b, kCatalogListingFetchMaxBytes + 1);
        await r.seedRepo(_b, listing: over, etag: '"d"', position: 1);
        serve(r, _a);
        serve(r, _b);

        final report = await r.catalog.update(_pass());

        expect(report.failures.single, tooLarge('cloudstream:b.test'));
        expect(listsAsked(r, _a), [1, 1, 1]);
        final checked = (await r.row(_a))!;
        expect(checked.lastError, isNull);
        expect(checked.lastCheckedAt, _now);
        expect(checked.lastUpdatedAt, _earlier, reason: 'nothing changed');
        expect(await r.storedListing(_a) == exact, isTrue);
        expect(await r.storedListing(_b) == over, isTrue);
        expect((await r.row(_b))!.lastError, isNotNull);
      });

      test('a pass that keeps old lists and fetches a new one checks at 8 MiB '
          'of kept and fetched text exactly; one byte more is too large at '
          'once, typed: no later list is fetched, and the stored listing is '
          'kept', () async {
        const storedLength = 6 * 1024 * 1024;
        // The name, all there is of the stored document, and Alpha, as they
        // are stored, then the second list as it arrives. The third is empty.
        int freshOf(String url) {
          final stored = jsonDecode(storedOf(url, storedLength)) as Map;
          return kCatalogListingFetchMaxBytes -
              (stored['name'] as String).length -
              jsonEncode((stored['plugins'] as List).single).length;
        }

        final r = _Rig();
        await r.seedRepo(_a, listing: storedOf(_a, storedLength), etag: '"d"');
        final stored = storedOf(_b, storedLength);
        await r.seedRepo(_b, listing: stored, etag: '"d"', position: 1);
        serve(r, _a, fresh: {listsOf(_a)[1]: _padded(freshOf(_a))});
        serve(r, _b, fresh: {listsOf(_b)[1]: _padded(freshOf(_b) + 1)});

        final report = await r.catalog.update(_pass());

        expect(report.failures.single, tooLarge('cloudstream:b.test'));
        expect(listsAsked(r, _a), [1, 1, 1]);
        expect((await r.row(_a))!.lastError, isNull);
        final written =
            jsonDecode((await r.storedListing(_a))!) as Map<String, Object?>;
        expect(written['listEtags'], {
          listsOf(_a)[0]: '"o1"',
          listsOf(_a)[1]: null,
          listsOf(_a)[2]: '"h1"',
        }, reason: 'one and three kept, two fetched afresh');
        expect(listsAsked(r, _b), [1, 1, 0], reason: 'three never fetched');
        expect(await r.storedListing(_b) == stored, isTrue);
        expect((await r.row(_b))!.lastError, isNotNull);
      });

      // Ruling 2H-83: what is replaced counts nothing.
      test('two lists of 2.2 MiB each update when both have changed, over the '
          'stored listing of the same size', () async {
        const one = 'https://a.test/one.json';
        const two = 'https://a.test/two.json';
        Map<String, Object?> plugin(String name, int version) => {
          ..._info(name, version),
          'description': 'x' * (2200 * 1024),
        };
        String listing(int version, Map<String, String> etags) => _listing(_a, {
          one: [plugin('Alpha', version)],
          two: [plugin('Bravo', version)],
        }, etags: etags);
        final r = _Rig();
        await r.seedRepo(
          _a,
          listing: listing(1, {one: '"o1"', two: '"t1"'}),
          etag: '"d"',
        );
        r.http
          ..answer(Uri.parse(_a), FakeAnswer(status: 304))
          ..answer(Uri.parse(one), _json([plugin('Alpha', 2)], etag: '"o2"'))
          ..answer(Uri.parse(two), _json([plugin('Bravo', 2)], etag: '"t2"'));

        final report = await r.catalog.update(_pass());

        expect(report.failures, isEmpty);
        final row = (await r.row(_a))!;
        expect(row.lastError, isNull);
        expect(row.lastUpdatedAt, _now);
        final written = listing(2, {one: '"o2"', two: '"t2"'});
        expect(await r.storedListing(_a) == written, isTrue);
      });
    });

    // Rulings 2H-78 and 2H-79, (b): every listing the catalog writes is at
    // most 8 MiB, at one choke point. A build writes each plugin again in
    // v2's full shape, many times the least entry it reads.
    group('a listing as written is at most 8 MiB', () {
      /// [count] of the least plugin entries a list reads, a JSON list.
      Uint8List leastEntries(int count) => Uint8List.fromList(
        utf8.encode(
          '[${List.filled(count, '{"url":"","name":"a"}').join(',')}]',
        ),
      );

      test("a map's listing of exactly 8 MiB as written is added; one "
          'character more is too large, and the add writes no row', () async {
        const count = 40000;
        final body = leastEntries(count);
        expect(body.length, lessThan(kCatalogListingMaxBytes));
        // [url]'s document, its description [pad] long, naming one list
        // that answers [body]: what an add of it writes, as its build
        // encodes it.
        Future<String> serve(_Rig r, String url, int pad) async {
          final list = _list(url);
          r.http
            ..answer(
              Uri.parse(url),
              _json({
                'name': 'R',
                'description': 'x' * pad,
                'pluginLists': [list],
              }),
            )
            ..answer(
              Uri.parse(list),
              FakeAnswer(body: body, headers: jsonHeaders),
            );
          return (await buildCloudStreamListing(
            url: url,
            name: 'R',
            description: 'x' * pad,
            iconUrl: null,
            stored: () async => null,
            lists: [CloudStreamListFetched(list, body: body)],
          )).listing;
        }

        final r = _Rig();
        final base = (await serve(r, _a, 0)).length;
        final pad = kCatalogListingFetchMaxBytes - base;
        expect(pad, greaterThan(0));
        final exact = await serve(r, _a, pad);
        expect(exact.length, kCatalogListingFetchMaxBytes);

        await r.catalog.addRepository(_a, scope: CallScope());

        expect(await r.storedListing(_a), exact);

        await serve(r, _b, pad + 1);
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
              .having((e) => e.subject, 'subject', 'cloudstream:b.test'),
        );
        expect(await r.row(_b), isNull);
      });

      test("a bare list's listing past 8 MiB as written is too large: its add "
          'writes no row; at a pass, it fails its check and keeps what it '
          'stored', () async {
        final big = leastEntries(60000);
        expect(big.length, lessThan(kCatalogListingMaxBytes));
        final r = _Rig();
        r.http.answer(
          Uri.parse(_a),
          FakeAnswer(body: big, headers: jsonHeaders),
        );

        final error = await _caught(
          r.catalog.addRepository(_a, scope: CallScope()),
        );

        expect(
          error,
          isA<CatalogTooLarge>()
              .having(
                (e) => e.limitBytes,
                'limit',
                kCatalogListingFetchMaxBytes,
              )
              .having((e) => e.subject, 'subject', 'cloudstream:a.test'),
        );
        expect(await r.row(_a), isNull);

        // Added while small, then grown: the pass refuses it alike.
        r.http.answer(Uri.parse(_b), _json([_plugin('Alpha', 1)]));
        await r.catalog.addRepository(_b, scope: CallScope());
        final stored = await r.storedListing(_b);
        r.http.answer(
          Uri.parse(_b),
          FakeAnswer(body: big, headers: jsonHeaders),
        );

        final report = await r.catalog.update(_pass());

        expect(
          report.failures.single,
          isA<CatalogTooLarge>().having(
            (e) => e.subject,
            'subject',
            'cloudstream:b.test',
          ),
        );
        expect(await r.storedListing(_b), stored);
        expect((await r.row(_b))!.lastError, isNotNull);
      });

      test('a stored bare list past 8 MiB, as an import may have left one, '
          'whose document answers 304 checks: the check writes no listing, '
          'and the bound is on what one writes', () async {
        final r = _Rig();
        String of(int pad) => jsonEncode({
          ...jsonDecode(_listing(_a, const {})) as Map<String, Object?>,
          'pad': 'x' * pad,
        });
        final stored = of(kCatalogListingFetchMaxBytes + 1 - of(0).length);
        expect(stored.length, kCatalogListingFetchMaxBytes + 1);
        await r.seedRepo(_a, listing: stored, etag: '"d"');
        r.http.route(
          Uri.parse(_a),
          (request) => request.headers['If-None-Match'] == '"d"'
              ? FakeAnswer(status: 304)
              : _json(<Object?>[]),
        );

        final report = await r.catalog.update(_pass());

        expect(report.failures, isEmpty);
        final row = (await r.row(_a))!;
        expect(row.lastCheckedAt, _now);
        expect(row.lastError, isNull);
        expect(await r.storedListing(_a), stored);
      });
    });
  });

  group('the stored listings are read one at a time (plan 6C-1)', () {
    // The stored listing of [url], offering [name] from its one list, of
    // 16 KiB or more, which a worker reads, when [large].
    String listing(String url, String name, {bool large = false}) =>
        _listing(url, {
          _list(url): [
            {
              ..._info(name, 1, host: _host(url)),
              'description': 'x' * (large ? 20000 : 1),
            },
          ],
        });

    Future<WatchedRepositories> seed(_Rig r) async {
      await r.seedRepo(_a, listing: listing(_a, 'Alpha', large: true));
      await r.seedRepo(_b, position: 1, listing: listing(_b, 'Bravo'));
      await r.seedRepo(
        _c,
        position: 2,
        listing: listing(_c, 'Charlie', large: true),
      );
      return WatchedRepositories(
        r.stores.db,
        decodedOn: () => debugCloudStreamListingReadOn,
        forget: () => debugCloudStreamListingReadOn = null,
      );
    }

    Map<String, List<String>> offered(List<CatalogRepositoryView> views) => {
      for (final view in views)
        view.url: [for (final package in view.packages) package.name],
    };

    test('by a look at them, a removal and a pass; an add, by a person or a '
        'plugin, adds up their lengths one at a time', () async {
      final r = _Rig();
      final store = await seed(r);
      final catalog = r.relaunch(repositories: () => store);

      expect(offered(await catalog.repositories()), {
        _a: ['Alpha'],
        _b: ['Bravo'],
        _c: ['Charlie'],
      });
      expect(store.read, [_a, _b, _c]);
      await catalog.removeRepository(_b);
      for (final url in [_a, _c]) {
        r.repo(url, lists: {_list(url): []});
      }
      expect((await catalog.update(_pass())).failures, isEmpty);
      expect(store.mistakes, isEmpty);

      store.onlyMeasured = true;
      const added = 'https://d.test/repo.json';
      r.repo(added);
      await catalog.addRepository(added, scope: CallScope());
      const byPlugin = 'https://e.test/repo.json';
      r.repo(byPlugin);
      await catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: byPlugin),
      );
      expect(await r.activeUrls(), [_a, _c, added, byPlugin]);
      expect(store.mistakes, isEmpty);
    });

    test('an install and markSeen read the one listing they need', () async {
      final r = _Rig();
      final store = await seed(r);
      final catalog = r.relaunch(repositories: () => store);

      await catalog.markSeen(_c);
      expect((await r.plugin(_id(_c, 'Charlie')))?.seenAt, _now);
      r.serveFile(_fileUrl('Bravo', 1, host: 'b.test'));
      await catalog.install(
        _id(_b, 'Bravo'),
        repositoryUrl: _b,
        scope: CallScope(),
      );

      expect((await r.plugin(_id(_b, 'Bravo')))?.installedVersion, '1');
      expect(store.read, [_c, _b]);
      expect(store.mistakes, isEmpty);
    });

    test('a pass reads one no more often for three updates than for one, and '
        'each has its own details', () async {
      Future<int> readsFor(List<String> installed) async {
        const names = ['Alpha', 'Bravo', 'Charlie'];
        final plugins = [
          for (final name in names)
            {..._info(name, 13, host: _host(_a)), 'description': 'Of $name'},
        ];
        final r = _Rig();
        // Stored already, so the pass lets go of what it fetched.
        await r.seedRepo(_a, listing: _listing(_a, {_list(_a): plugins}));
        r.repo(_a, lists: {_list(_a): plugins});
        final ids = {
          for (final name in installed) name: await r.install(_a, name),
        };
        final store = WatchedRepositories(
          r.stores.db,
          decodedOn: () => debugCloudStreamListingReadOn,
          forget: () => debugCloudStreamListingReadOn = null,
        );

        final report = await r
            .relaunch(repositories: () => store)
            .update(_pass());

        expect(report.updated, installed);
        for (final MapEntry(key: name, value: id) in ids.entries) {
          final info = (await r.details(id))['info']! as Map;
          expect(info['description'], 'Of $name');
        }
        return store.read.length;
      }

      expect(
        await readsFor(['Alpha', 'Bravo', 'Charlie']),
        await readsFor(['Alpha']),
      );
    });

    test('one that will not read spoils its own repository alone', () async {
      final r = _Rig();
      await seed(r);
      await r.stores.repositories.recordCheck(
        _cs,
        _b,
        at: _earlier,
        listingJson: '{"plugins":[{"url":"u","name":"Cut off"}',
      );

      expect(offered(await r.catalog.repositories()), {
        _a: ['Alpha'],
        _b: <String>[],
        _c: ['Charlie'],
      });
      expect(r.logs, [
        'CloudStream: cloudstream:b.test: its stored listing could not be read',
      ]);
    });

    test('a row that changes between two reads is shown as it then is, its '
        'listing its own, and one that goes is left out', () async {
      final r = _Rig();
      final store = await seed(r);
      store.before = (url) async {
        if (url == _b) {
          await r.stores.repositories.recordCheck(
            _cs,
            _b,
            at: _now,
            name: 'Renamed',
            listingJson: listing(_b, 'Delta'),
          );
        }
        if (url == _c) await r.stores.repositories.remove(_cs, _c);
      };

      final views = await r.relaunch(repositories: () => store).repositories();

      expect(offered(views), {
        _a: ['Alpha'],
        _b: ['Delta'],
      });
      expect(views.last.name, 'Renamed');
      expect(views.last.lastCheckedAt, _now);
    });

    test('a pass never builds on a listing another than the one it read: the '
        'change made since stands, or the row stays gone, and the other '
        'repositories are checked', () async {
      final at = _earlier.add(const Duration(hours: 1));
      final since = listing(_a, 'Delta');
      for (final goes in [false, true]) {
        final r = _Rig();
        // One of the two lists is kept, so the build needs the stored text.
        const kept = 'https://a.test/kept.json';
        await r.seedRepo(
          _a,
          listing: _listing(_a, {
            _list(_a): [_info('Alpha', 1)],
            kept: [_info('Kept', 1)],
          }),
          etag: '"d"',
        );
        await r.seedRepo(_b, position: 1, listing: listing(_b, 'Bravo'));
        r.http
          ..answer(Uri.parse(_a), FakeAnswer(status: 304))
          ..answer(Uri.parse(_list(_a)), _json([_plugin('Alpha', 2)]))
          ..answer(Uri.parse(kept), FakeAnswer(status: 500));
        r.repo(
          _b,
          lists: {
            _list(_b): [_plugin('Bravo', 2, host: 'b.test')],
          },
        );
        var steps = 0;

        final report = await r.catalog.update(
          _pass(
            beforeStep: () async {
              // The reconcile, the document, then its lists.
              if (++steps == 3) {
                if (goes) {
                  await r.stores.repositories.remove(_cs, _a);
                } else {
                  await r.stores.repositories.recordCheck(
                    _cs,
                    _a,
                    at: at,
                    listingJson: since,
                  );
                }
              }
              return true;
            },
          ),
        );

        expect(steps, greaterThanOrEqualTo(3));
        expect(report.failures, isEmpty, reason: 'gone: $goes');
        final row = await r.row(_a);
        if (goes) {
          expect(row, isNull);
        } else {
          expect(await r.storedListing(_a), since);
          expect(row!.lastCheckedAt, at);
          expect(row.lastError, isNull);
        }
        expect((await r.row(_b))!.lastCheckedAt, _now);
        final bravo = readCloudStreamListing(await r.storedListing(_b))!;
        expect(bravo.entries.single.version, 2);
        await r.stores.close();
      }
    });

    test('a pass holds one listing at a time, and none that is stored as it '
        'is', () async {
      final r = _Rig();
      await r.seedRepo(_a);
      await r.seedRepo(_b, position: 1);
      void serve(int alpha) => r
        ..repo(
          _a,
          lists: {
            _list(_a): [_plugin('Alpha', alpha)],
          },
        )
        ..repo(
          _b,
          lists: {
            _list(_b): [_plugin('Bravo', 1, host: 'b.test')],
          },
        );
      serve(1);
      await r.catalog.update(_pass());
      final [a, b] = [
        (await r.storedListing(_a))!,
        (await r.storedListing(_b))!,
      ];
      expect(debugCloudStreamListingsHeld, max(a.length, b.length));

      // Fetched again, the same.
      await r.catalog.update(_pass());
      expect(debugCloudStreamListingsHeld, 0);
      expect(await r.storedListing(_a), a);

      // And one of the two another.
      serve(2);
      await r.catalog.update(_pass());
      final changed = (await r.storedListing(_a))!;
      expect(changed, isNot(a));
      expect(debugCloudStreamListingsHeld, changed.length);
    });
  });

  // Ruling 2H-79 (d), with Ruling 2H-80: the system's stored listings add up
  // to at most 16 MiB, every row the action read counted, only growth
  // refused.
  group("a system's listings as a whole (Ruling 2H-79 (d))", () {
    const filler = 'https://filler.test/repo.json';

    // A repository whose stored listing is exactly [length] long and counts
    // toward the total, as every action reads it. It is the last one, and its
    // document and its list answer 304, so a pass leaves the listing as it is.
    Future<void> fill(_Rig r, int length) async {
      final list = _list(filler);
      String of(int pad) => jsonEncode({
        ...jsonDecode(_listing(filler, {list: []}, etags: {list: '"filler"'}))
            as Map<String, Object?>,
        'pad': 'x' * pad,
      });
      final text = of(length - of(0).length);
      expect(text.length, length);
      await r.seedRepo(filler, position: 99, listing: text, etag: '"filler"');
      for (final url in [filler, list]) {
        r.http.route(Uri.parse(url), (_) => FakeAnswer(status: 304));
      }
    }

    // [url]'s repository, its one list offering [names] at version 1,
    // served; and the listing an add or a fresh check of it writes.
    String serve(_Rig r, String url, List<String> names) {
      final host = _host(url);
      r.repo(
        url,
        lists: {
          _list(url): [for (final name in names) _plugin(name, 1, host: host)],
        },
      );
      return _listing(url, {
        _list(url): [for (final name in names) _info(name, 1, host: host)],
      });
    }

    Matcher tooLarge(String subject) => isA<CatalogTooLarge>()
        .having((e) => e.limitBytes, 'limit', kCatalogSystemListingsMaxBytes)
        .having((e) => e.fault.code, 'code', CatalogFaultCode.noRoom)
        .having((e) => e.subject, 'subject', subject);

    test('an add that brings the total to 16 MiB exactly is added', () async {
      final r = _Rig();
      final listing = serve(r, _a, ['Alpha']);
      await fill(r, kCatalogSystemListingsMaxBytes - listing.length);

      await r.catalog.addRepository(_a, scope: CallScope());

      expect(await r.storedListing(_a), listing);
    });

    test('an add one character past 16 MiB writes no row', () async {
      final r = _Rig();
      final listing = serve(r, _a, ['Alpha']);
      await fill(r, kCatalogSystemListingsMaxBytes - listing.length + 1);

      final error = await _caught(
        r.catalog.addRepository(_a, scope: CallScope()),
      );

      expect(error, tooLarge('cloudstream:a.test'));
      expect(await r.row(_a), isNull);
    });

    test("a plugin's add that brings the total to 16 MiB exactly is "
        'added', () async {
      final r = _Rig();
      final listing = serve(r, _b, ['Bravo']);
      await fill(r, kCatalogSystemListingsMaxBytes - listing.length);

      await r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _b, name: 'Other'),
      );

      expect(await r.storedListing(_b), listing);
    });

    test("a plugin's add one character past 16 MiB is not added, and is "
        'warned of', () async {
      final r = _Rig();
      final listing = serve(r, _b, ['Bravo']);
      await fill(r, kCatalogSystemListingsMaxBytes - listing.length + 1);

      await r.catalog.repositoryAdded(
        const CloudStreamRepositoryAdded(url: _b, name: 'Other'),
      );

      expect(await r.row(_b), isNull);
      expect(
        r.logs,
        contains(
          'CloudStream: cloudstream:b.test, which a plugin added, was not '
          'added (tooLarge)',
        ),
      );
    });

    // A and B stored, each one list of one plugin; A's list then offers two,
    // and B's document and list answer 304: the listing A's check writes,
    // and B's stored length.
    Future<({String grown, int rest})> passOf(_Rig r) async {
      final storedB = _listing(
        _b,
        {
          _list(_b): [_info('Bravo', 1, host: 'b.test')],
        },
        etags: {_list(_b): '"lb"'},
      );
      await r.seedRepo(
        _a,
        listing: _listing(_a, {
          _list(_a): [_info('Alpha', 1)],
        }),
      );
      await r.seedRepo(_b, position: 1, listing: storedB, etag: '"b"');
      final grown = serve(r, _a, ['Alpha', 'Charlie']);
      r.http
        ..route(
          Uri.parse(_b),
          (request) => request.headers['If-None-Match'] == '"b"'
              ? FakeAnswer(status: 304)
              : _json({
                  'name': 'Repo b.test',
                  'pluginLists': [_list(_b)],
                }),
        )
        ..route(
          Uri.parse(_list(_b)),
          (request) => request.headers['If-None-Match'] == '"lb"'
              ? FakeAnswer(status: 304)
              : _json([_plugin('Bravo', 1, host: 'b.test')]),
        );
      return (grown: grown, rest: storedB.length);
    }

    test('at a pass, a check that brings the total to 16 MiB exactly is '
        'written', () async {
      final r = _Rig();
      final (:grown, :rest) = await passOf(r);
      await fill(r, kCatalogSystemListingsMaxBytes - rest - grown.length);

      final report = await r.catalog.update(_pass());

      expect(report.failures, isEmpty);
      expect(await r.storedListing(_a), grown);
    });

    test('at a pass, a check one character past 16 MiB fails, keeping its '
        'stored listing, and the next repository is still checked', () async {
      final r = _Rig();
      final (:grown, :rest) = await passOf(r);
      final stored = await r.storedListing(_a);
      await fill(r, kCatalogSystemListingsMaxBytes - rest - grown.length + 1);

      final report = await r.catalog.update(_pass());

      expect(report.failures.single, tooLarge('cloudstream:a.test'));
      expect(await r.storedListing(_a), stored);
      expect((await r.row(_a))!.lastError, isNotNull);
      final b = (await r.row(_b))!;
      expect(b.lastCheckedAt, _now, reason: 'B is still checked');
      expect(b.lastError, isNull);
    });

    test('a listing that replaces a larger stored one is written under a '
        'total that adding it would break', () async {
      final r = _Rig();
      final big = _listing(_a, {
        _list(_a): [for (var i = 0; i < 100; i++) _info('P$i', 1)],
      });
      await r.seedRepo(_a, listing: big);
      final smaller = serve(r, _a, ['Alpha']);
      // 1 short of the limit: adding the smaller listing would pass it, and
      // putting it in place of the larger one does not.
      await fill(r, kCatalogSystemListingsMaxBytes - big.length - 1);

      final report = await r.catalog.update(_pass());

      expect(report.failures, isEmpty);
      expect(await r.storedListing(_a), smaller);
    });

    // Ruling 2H-82: a removal drops its row's listing and etags, so it frees
    // the room the row took; a re-add fetches afresh, in place.
    test('at the total, removing a repository lets through an add that needed '
        'its room', () async {
      final r = _Rig();
      final listing = serve(r, _a, ['Alpha']);
      const big = 'https://big.test/repo.json';
      String of(int pad) => jsonEncode({
        ...jsonDecode(_listing(big, const {})) as Map<String, Object?>,
        'pad': 'x' * pad,
      });
      final length = kCatalogSystemListingsMaxBytes - listing.length + 1;
      await r.seedRepo(big, listing: of(length - of(0).length));
      expect((await r.storedListing(big))!.length, length);

      expect(
        await _caught(r.catalog.addRepository(_a, scope: CallScope())),
        tooLarge('cloudstream:a.test'),
      );

      await r.catalog.removeRepository(big);
      await r.catalog.addRepository(_a, scope: CallScope());

      expect(await r.storedListing(_a), listing);
      expect(await r.storedListing(big), isNull);
    });

    // [_a] stored at position 3, switched off, with a listing that names its
    // list's etag and the document's etag on its row.
    Future<void> seedPlaced(_Rig r) async {
      await r.seedRepo(
        _a,
        position: 3,
        listing: _listing(
          _a,
          {
            _list(_a): [_info('Alpha', 1)],
          },
          etags: {_list(_a): '"l1"'},
        ),
        etag: '"d1"',
      );
      await r.stores.repositories.setEnabled(_cs, _a, false);
    }

    test("after a removal the row's listing and etags are gone, and it keeps "
        'its place and switch', () async {
      final r = _Rig();
      await seedPlaced(r);

      await r.catalog.removeRepository(_a);

      final row = (await r.row(_a))!;
      expect(row.state, _removed);
      expect(
        await r.storedListing(_a),
        isNull,
        reason: "the list's etag with it",
      );
      expect(row.etag, isNull, reason: "the document's etag");
      expect((row.position, row.enabled), (3, false));
    });

    test('a re-add sends no conditional header, and comes back in place with '
        'its position and switch', () async {
      final r = _Rig();
      await seedPlaced(r);
      await r.catalog.removeRepository(_a);
      final listing = serve(r, _a, ['Alpha', 'Bravo']);

      await r.catalog.addRepository(_a, scope: CallScope());

      for (final url in [_a, _list(_a)]) {
        expect(
          r.http.sentTo(Uri.parse(url)).single.request.headers,
          isNot(contains('If-None-Match')),
          reason: url,
        );
      }
      final row = (await r.row(_a))!;
      expect(row.state, _active);
      expect((row.position, row.enabled), (3, false));
      expect(await r.storedListing(_a), listing);
    });

    test('with stored rows past the total already, a check whose document '
        'answers 304, or whose listing shrinks, is written; one whose listing '
        'grows fails', () async {
      final r = _Rig();
      // A's document answers 304, and its list too; B shrinks from three
      // plugins to one; C grows from one to two.
      final storedA = _listing(
        _a,
        {
          _list(_a): [_info('Alpha', 1)],
        },
        etags: {_list(_a): '"la"'},
      );
      await r.seedRepo(_a, listing: storedA, etag: '"a"');
      r.http
        ..route(
          Uri.parse(_a),
          (request) => request.headers['If-None-Match'] == '"a"'
              ? FakeAnswer(status: 304)
              : _json({
                  'name': 'Repo a.test',
                  'pluginLists': [_list(_a)],
                }),
        )
        ..route(
          Uri.parse(_list(_a)),
          (request) => request.headers['If-None-Match'] == '"la"'
              ? FakeAnswer(status: 304)
              : _json([_plugin('Alpha', 1)]),
        );
      await r.seedRepo(
        _b,
        position: 1,
        listing: _listing(_b, {
          _list(_b): [
            for (final name in ['Bravo', 'Delta', 'Echo'])
              _info(name, 1, host: 'b.test'),
          ],
        }),
      );
      final shrunk = serve(r, _b, ['Bravo']);
      const c = 'https://c.test/repo.json';
      final storedC = _listing(c, {
        _list(c): [_info('Charlie', 1, host: 'c.test')],
      });
      await r.seedRepo(c, position: 2, listing: storedC);
      serve(r, c, ['Charlie', 'Foxtrot']);
      await fill(r, kCatalogSystemListingsMaxBytes + 1024 * 1024);

      final report = await r.catalog.update(_pass());

      expect(report.failures.single, tooLarge('cloudstream:c.test'));
      expect(await r.storedListing(_a), storedA);
      expect((await r.row(_a))!.lastError, isNull);
      expect((await r.row(_a))!.lastCheckedAt, _now);
      expect(await r.storedListing(_b), shrunk);
      expect((await r.row(_b))!.lastError, isNull);
      expect(await r.storedListing(c), storedC);
      expect((await r.row(c))!.lastError, isNotNull);
    });
  });

  // Ruling 2H-76 (the final review's I2): each fetch of a repository's step
  // is a step of the pass of its own, after its beforeStep, so the
  // scheduler's run limit bounds one fetch.
  group('each fetch a step of its own (Ruling 2H-76)', () {
    test('the pass asks beforeStep before each fetch: the document and each '
        'plugin list', () async {
      final r = _Rig();
      await r.seedRepo(_a);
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
      expect(
        [for (final request in r.http.requests) '${request.url}'],
        [_a, 'https://a.test/one.json', 'https://a.test/two.json'],
      );
      expect(sentAtEachStep, [
        0,
        1,
        2,
      ], reason: 'one before each, and none for the look at the files');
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

      // A's document and its list, B's document and its first list; then
      // false, before B's second list.
      final report = await r.catalog.update(
        _pass(beforeStep: () async => ++steps < 5),
      );

      expect(report.stopped, isTrue);
      expect(
        [for (final request in r.http.requests) '${request.url}'],
        [_a, _list(_a), _b, 'https://b.test/one.json'],
      );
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
}
