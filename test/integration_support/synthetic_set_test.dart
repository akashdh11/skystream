// The sizable synthetic generators (plan 2K, Task 2K-2:
// integration_test/support/synthetic_set.dart) on the host, over a real
// loopback TestHttpServer: what the JS pool suite registers, and what the
// compatibility suite and search60 install and search.
// - SyntheticSkyStream at its defaults is plan 2D-14's site and script, read
//   as the JS pool suite's case reads them. With its knobs, its scripts are
//   padded to the byte, its packages declare sub-providers and serve them
//   alone, its search answers are sized, with posters, and held, and its
//   home grows to any number of sections of any size, with posters (plan
//   3D, Task 3D-9) and banners (plan 3E, M14), its default answer unchanged.
// - Those plugins run on a real pool (testJsPool, whose plugins' HTTP is the
//   app's client over the default config, Ruling 2K-30, I2) on the host
//   QuickJS library, LIBQUICKJSC_TEST_PATH, which tool/check.sh sets. So do
//   the Nuvio scrapers, on a real Nuvio runtime over that pool.
// - SyntheticStremio's add-ons, SyntheticNuvio's manifest, CloudStreamCopies'
//   listing and SyntheticSkyStream's repository are read as their catalogs
//   read them.
// - dropCaches forgets what the generator built, and a later ask builds the
//   same bytes again (Ruling 2K-30, M15).
// - Own posters (plan 3G, Ruling 3G-109), off unless asked: each SkyStream
//   package answers from a site of its own, with a run of posters of its
//   own, through its plugin too, and an add-on's metas take their own run
//   from firstPoster, so no two titles of the set share a poster.
// - A stem (plan 3G, Task 3G-17) names a set's packages and its repository,
//   so a second set installs beside the first, sharing no plugin and no
//   repository id. With failSearches (plan 3G's final wave), a site answers
//   its first searches 503, each counted by the site, so those searches
//   fail through the runtime with the plugin's error and the next finds its
//   titles, as Search's device suite has its one package fail its first
//   search and answer the chip's Retry.
//
// Every address is the loopback server's, or a synthetic host.
@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZipDecoder;
import 'package:flutter/foundation.dart'
    show consolidateHttpClientResponseBytes;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionId, ExtensionSystem, MultimediaContentType;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionDataStore, ExtensionIds, NuvioSettingsStore;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/app_extension_http.dart'
    show AppExtensionHttp;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show nuvioRequestOf;

import '../../integration_test/support/synthetic_set.dart';
import '../app/support/test_js_pool.dart' show testJsPool, testSkyStreamRuntime;
import '../support/memory_secure_store.dart';

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// Plan 2D-14's synthetic script, as the JS pool suite held it
/// (`js_pool_test.dart:1508-1584` at 0199189d), byte for byte.
const _plan2D14Script = r'''
function api(path) {
  return http_get(manifest.baseUrl + path, { 'X-Synthetic': 'yes' })
    .then(function (res) {
      if (res.status !== 200) throw new Error('status ' + res.status);
      return JSON.parse(res.body);
    });
}
function item(entry) {
  return new MultimediaItem({
    title: entry.title,
    url: manifest.baseUrl + entry.path,
    posterUrl: manifest.baseUrl + entry.path + '/poster.png',
    type: entry.type
  });
}
function failed(code, error) {
  return { success: false, errorCode: code, message: String(error) };
}
async function getHome(cb) {
  try {
    var json = await api('/api/home');
    var data = {};
    Object.keys(json.sections).forEach(function (name) {
      data[name] = json.sections[name].map(item);
    });
    cb({ success: true, data: data });
  } catch (e) {
    cb(failed('HOME_ERROR', e));
  }
}
async function search(query, cb) {
  try {
    var json = await api('/api/search?q=' + encodeURIComponent(query));
    cb({ success: true, data: json.results.map(item) });
  } catch (e) {
    cb(failed('SEARCH_ERROR', e));
  }
}
async function load(url, cb) {
  try {
    var res = await http_get(url, { 'X-Synthetic': 'yes' });
    var json = JSON.parse(res.body);
    cb({ success: true, data: new MultimediaItem({
      title: json.title,
      url: url,
      posterUrl: url + '/poster.png',
      type: 'series',
      episodes: json.episodes.map(function (e) {
        return new Episode({
          name: e.name,
          url: manifest.baseUrl + e.path,
          season: e.season,
          episode: e.episode
        });
      })
    }) });
  } catch (e) {
    cb(failed('LOAD_ERROR', e));
  }
}
async function loadStreams(url, cb) {
  try {
    var json = await api('/api/streams?u=' + encodeURIComponent(url));
    cb({ success: true, data: json.streams.map(function (s) {
      return new StreamResult({
        url: manifest.baseUrl + s.path,
        source: s.source,
        quality: s.quality,
        headers: { Referer: manifest.baseUrl + '/' }
      });
    }) });
  } catch (e) {
    cb(failed('STREAM_ERROR', e));
  }
}
''';

/// What the generator's scripts are at their defaults: plan 2D-14's, but that
/// an entry's `poster`, when the site gives one, is its item's poster, and
/// its `banner` its item's banner (plan 3E, M14).
final _defaultScript = _plan2D14Script.replaceFirst(
  "posterUrl: manifest.baseUrl + entry.path + '/poster.png',",
  "posterUrl: entry.poster || manifest.baseUrl + entry.path + '/poster.png',\n"
      '    bannerUrl: entry.banner,',
);

/// SkyStream's own CloudStream fixture, as the device suites serve it.
const _fixturePath =
    'packages/cs3_engine/engine/test-fixtures/SkyStreamTest.cs3';

/// A poster server's base: an address only, never asked here.
const _posters = 'http://posters.test';

/// A backdrop server's base: an address only, never asked here.
const _backdrops = 'http://backdrops.test';

/// A loopback server, closed after the test.
Future<TestHttpServer> _server() async {
  final server = await TestHttpServer.start();
  addTearDown(server.close);
  return server;
}

/// [server]'s address, with no path.
String _siteOf(TestHttpServer server) =>
    'http://${server.base.host}:${server.base.port}';

/// The body of a GET of [url], which answers 200.
Future<Uint8List> _bytes(String url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    expect(response.statusCode, HttpStatus.ok, reason: url);
    return await consolidateHttpClientResponseBytes(response);
  } finally {
    client.close(force: true);
  }
}

/// The status a GET of [url] answers.
Future<int> _status(String url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

/// The JSON a GET of [url] answers.
Future<Object?> _json(String url) async =>
    jsonDecode(utf8.decode(await _bytes(url)));

/// A real pool and SkyStream runtime on the host QuickJS library, as
/// `search_sources_test.dart:66-85` builds them, whose plugins' HTTP is the
/// app's client over the default config (Ruling 2K-30, I2), and whose
/// plugins' storage is over a database in memory. Closed after the test.
final class _HostRig {
  _HostRig._(this.container, this.http, this.db, this.data);

  factory _HostRig.open() {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final dio = createSkyDio(const SkyHttpConfig());
    addTearDown(() => dio.close(force: true));
    final http = AppExtensionHttp(() => dio);
    final data = ExtensionDataStore(db);
    final container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(_phone),
        jsPoolProvider.overrideWith(
          (ref) => testJsPool(ref, http: http, data: data),
        ),
        skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
      ],
    );
    addTearDown(container.dispose);
    // The runtime and the pool close before the database does, so their
    // workers stop first.
    addTearDown(() async {
      await container.read(skyStreamRuntimeProvider).close();
      await container.read(jsPoolProvider).close();
    });
    return _HostRig._(container, http, db, data);
  }

  final ProviderContainer container;

  /// The plugins' HTTP: the app's client over the default config.
  final AppExtensionHttp http;

  /// The database in memory, and the plugins' storage over it.
  final AppDatabase db;
  final ExtensionDataStore data;

  JsPool get pool => container.read(jsPoolProvider);
  SkyStreamRuntime get runtime => container.read(skyStreamRuntimeProvider);

  /// The one-provider plugin [packageName]'s provider.
  SkyStreamProvider providerOf(String packageName) =>
      runtime.provider(SkyStreamRuntime.baseNamespaceOf(packageName))!;
}

/// Plugin HTTP held to one host, [authority]: it keeps the host and port of
/// every request asked of it, sends those for [authority] through [_http],
/// and fails any other before it goes, naming its host alone.
final class _OneHost implements ExtensionHttp {
  _OneHost(this._http, this.authority);

  final ExtensionHttp _http;

  /// The one host and port a request may go to.
  final String authority;

  /// The host and port of every request asked, in order.
  final asked = <String>[];

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) {
    final to = request.url.authority;
    asked.add(to);
    if (to != authority) {
      return Future.error(StateError('a request to $to, not the test server'));
    }
    return _http.send(request, scope: scope);
  }
}

void main() {
  test("at its defaults SyntheticSkyStream serves plan 2D-14's site, and "
      "its sources are plan 2D-14's packages and script", () async {
    final server = await _server();
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 20)],
    );
    final site = _siteOf(server);
    expect(sky.site, site);
    expect(sky.packages, [
      for (var i = 0; i < 20; i++)
        'dev.skystream.test.synthetic${i.toString().padLeft(2, '0')}',
    ]);
    expect(sky.packages.first, 'dev.skystream.test.synthetic00');
    expect(sky.packages.last, 'dev.skystream.test.synthetic19');
    expect(sky.sections, 20);
    expect(_defaultScript, isNot(_plan2D14Script));
    for (final (i, package) in sky.packages.indexed) {
      final source = sky.source(i);
      expect(source.packageName, package);
      expect(source.version, 1);
      expect(source.manifest, {
        'packageName': package,
        'name': 'Synthetic',
        'version': 1,
        'baseUrl': site,
      });
      expect(source.declaredProviders, isNull, reason: 'one provider');
      expect(source.script, _defaultScript);
      expect(sky.plugin(i), ExtensionId(ExtensionSystem.skystream, package));
    }

    // The four routes' answers, read as the JS pool suite's case reads
    // them: through a plugin's four exports.
    final rig = _HostRig.open();
    await rig.runtime.register(sky.source(0));
    final plugin = rig.providerOf(sky.packages.first);
    final asked = server.requests.length;

    final home = await plugin.getHome(scope: CallScope());
    expect(home.keys, ['Popular', 'New']);
    expect(home['Popular']!.map((item) => item.title), [
      'Synthetic Movie',
      'Synthetic Series',
    ]);
    expect(home['Popular']!.last.url, '$site/title/series');

    final found = await plugin.search('night sky', scope: CallScope());
    expect(found.single.title, 'Found night sky');
    expect(found.single.url, '$site/title/found');

    final details = await plugin.load('$site/title/series', scope: CallScope());
    expect(details.title, 'Synthetic Series');
    expect(details.url, '$site/title/series');
    expect(details.episodes!.map((episode) => episode.url), [
      '$site/watch/1',
      '$site/watch/2',
    ]);

    final stream = (await plugin.loadStreams(
      '$site/title/series',
      scope: CallScope(),
    )).single;
    expect(stream.url, '$site/media/title/series.m3u8');
    expect(stream.source, 'Synthetic 1080p');
    expect(stream.quality, 1080);
    expect(stream.headers, {'Referer': '$site/'});

    final sent = server.requests.skip(asked).toList();
    expect(sent.map((request) => request.path), [
      '/api/home',
      '/api/search',
      '/title/series',
      '/api/streams',
    ]);
    for (final request in sent) {
      expect(request.method, 'GET');
      expect(request.headers['x-synthetic'], 'yes');
    }
  });

  test('a padded script is its size to the byte, and still answers a '
      'search on a real pool', () async {
    final server = await _server();
    // Below the script's own size, and below it with the shortest pad,
    // `var _pad = '';`, no padded script fits.
    final own = utf8.encode(_defaultScript).length;
    for (final small in [100, own - 1, own, own + 13]) {
      expect(
        () => SyntheticSkyStream.serve(
          server,
          batches: [SkyStreamBatch(count: 1, scriptBytes: small)],
        ),
        throwsArgumentError,
        reason: '$small B',
      );
    }

    // The smallest padded script, the script with that shortest pad, is
    // accepted, and is that size exactly.
    final smallest = own + "var _pad = '';".length;
    // 2,120 B before the script mapped an entry's banner (plan 3E, M14).
    expect(smallest, 2149);
    final sizes = [smallest, 8467, 65536, 262144];
    final sky = SyntheticSkyStream.serve(
      server,
      batches: [
        for (final size in sizes) SkyStreamBatch(count: 1, scriptBytes: size),
      ],
    );
    expect(sky.packages, hasLength(4));
    expect(sky.source(0).script, "${_defaultScript}var _pad = '';");
    final rig = _HostRig.open();
    for (final (i, size) in sizes.indexed) {
      final source = sky.source(i);
      final script = source.script!;
      expect(utf8.encode(script), hasLength(size), reason: '$size B');
      expect(script, startsWith(_defaultScript));
      expect(
        script.substring(_defaultScript.length),
        matches(RegExp(r"^var _pad = '[^'\n]*';$")),
        reason: 'the script ends in its pad',
      );

      await rig.runtime.register(source);
      final found = await rig
          .providerOf(source.packageName)
          .search('night sky', scope: CallScope());
      expect(found.single.title, 'Found night sky', reason: '$size B');
      expect(found.single.url, '${sky.site}/title/found');
      expect(
        found.single.posterUrl,
        '${sky.site}/title/found/poster.png',
        reason: 'with no poster from the site, its old address',
      );
    }
  });

  test('a package with sub-providers declares them, serves them alone, and '
      'its archive unpacks to plugin.json and plugin.js', () async {
    final server = await _server();
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [
        SkyStreamBatch(count: 2),
        SkyStreamBatch(count: 1, subProviders: 3),
      ],
    );
    expect(sky.packages, [
      'dev.skystream.test.synthetic00',
      'dev.skystream.test.synthetic01',
      'dev.skystream.test.synthetic02',
    ]);
    expect(sky.sections, 5, reason: "one each, then the third's three");
    final package = sky.packages[2];
    final source = sky.source(2);
    final subs = [
      for (var k = 0; k < 3; k++)
        SkyStreamSubProvider(
          id: 'sub$k',
          name: '$package sub $k',
          baseUrl: sky.site,
        ),
    ];
    expect(
      source.manifest,
      syntheticManifest(
        package,
        baseUrl: sky.site,
        subProviders: const ['sub0', 'sub1', 'sub2'],
      ),
    );
    expect(source.manifest['providers'], [
      for (final sub in subs)
        {'id': sub.id, 'name': sub.name, 'baseUrl': sky.site},
    ]);
    expect(source.declaredProviders, subs);

    // The runtime serves its three alone, never the package's own, and
    // each answers from the site.
    final rig = _HostRig.open();
    await rig.runtime.register(source);
    expect(
      rig.runtime.registered.single.providers!.map((served) => served.name),
      [for (final sub in subs) sub.name],
    );
    expect(
      rig.runtime.provider(SkyStreamRuntime.baseNamespaceOf(package)),
      isNull,
    );
    for (final sub in subs) {
      final found = await rig.runtime
          .provider(SkyStreamRuntime.subNamespaceOf(package, sub.id))!
          .search('night sky', scope: CallScope());
      expect(found.single.title, 'Found night sky', reason: sub.id);
    }

    // Its archive, reached as a catalog reaches it: the repository, its
    // one plugin list, and the list's entry.
    final repository = parseSkyStreamRepository(
      await _json(sky.repositoryUrl),
      storedAddress: sky.repositoryUrl,
    );
    expect(sky.repositoryUrl, '${sky.site}/synthetic/sky/repo.json');
    expect(repository.pluginLists, ['${sky.site}/synthetic/sky/plugins.json']);
    final listed = await _json(repository.pluginLists.single);
    expect(listed, [
      for (final package in sky.packages)
        {
          'packageName': package,
          'name': 'Synthetic',
          'version': 1,
          'url': '${sky.site}/synthetic/sky/$package.sky',
        },
    ]);
    final archive = await _bytes('${sky.site}/synthetic/sky/$package.sky');
    expect(
      [for (final file in ZipDecoder().decodeBytes(archive)) file.name],
      ['plugin.json', 'plugin.js'],
    );
    final staging = Directory.systemTemp.createTempSync('synthetic_set_');
    addTearDown(() => staging.delete(recursive: true));
    final into = Directory('${staging.path}/$package');
    final unpacked = await unpackSkyArchive(
      archive,
      into: into,
      listedName: package,
      repositoryId: 'synthetic',
      repositoryUrl: sky.repositoryUrl,
      at: DateTime.utc(2026, 11, 21),
    );
    expect(unpacked.packageName, package);
    expect(
      jsonDecode(File('${into.path}/plugin.json').readAsStringSync()),
      source.manifest,
    );
    expect(File('${into.path}/plugin.js').readAsStringSync(), source.script);
  });

  test('a search answers searchItems titles holding the query, each with a '
      'poster, no sooner than searchHold', () async {
    final server = await _server();
    const hold = Duration(milliseconds: 300);
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 1)],
      posters: _posters,
      searchItems: 45,
      searchHold: hold,
    );
    final watch = Stopwatch()..start();
    final answer = await _json('${sky.site}/api/search?q=game') as Map;
    expect(watch.elapsed, greaterThanOrEqualTo(hold));
    expect(answer['results'], [
      for (var i = 0; i < 45; i++)
        {
          'title': 'Found game $i',
          'path': '/title/found/$i',
          'type': 'movie',
          'poster': '$_posters/poster/${i % 40}.png',
        },
    ]);

    // Through the plugin, each item's poster is its entry's.
    final rig = _HostRig.open();
    await rig.runtime.register(sky.source(0));
    watch.reset();
    final found = await rig
        .providerOf(sky.packages.single)
        .search('game', scope: CallScope());
    expect(watch.elapsed, greaterThanOrEqualTo(hold));
    expect(found.map((item) => item.title), [
      for (var i = 0; i < 45; i++) 'Found game $i',
    ]);
    expect(found.map((item) => item.url), [
      for (var i = 0; i < 45; i++) '${sky.site}/title/found/$i',
    ]);
    expect(found.map((item) => item.posterUrl), [
      for (var i = 0; i < 45; i++) '$_posters/poster/${i % 40}.png',
    ]);
  });

  test('with posters given and searchItems 1, the one title takes poster '
      '0', () async {
    final server = await _server();
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 1)],
      posters: _posters,
    );
    expect(await _json('${sky.site}/api/search?q=game'), {
      'results': [
        {
          'title': 'Found game',
          'path': '/title/found',
          'type': 'movie',
          'poster': '$_posters/poster/0.png',
        },
      ],
    });
  });

  test('with ownPosters, each package answers from a site of its own, with a '
      'run of posters of its own, through its plugin too', () async {
    final server = await _server();
    final site = _siteOf(server);
    String own(int k) =>
        '$site/synthetic/sky/site/${k.toString().padLeft(2, '0')}';
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 3)],
      posters: _posters,
      ownPosters: true,
      searchItems: 20,
    );
    expect(sky.posterCount, 60, reason: 'three runs of 20, from 0');
    for (final (k, package) in sky.packages.indexed) {
      expect(sky.siteOf(k), own(k));
      expect(sky.source(k).manifest['baseUrl'], own(k), reason: package);
      expect(await _json('${own(k)}/api/search?q=game'), {
        'results': [
          for (var i = 0; i < 20; i++)
            {
              'title': 'Found game $i',
              'path': '/title/found/$i',
              'type': 'movie',
              'poster': '$_posters/poster/${k * 20 + i}.png',
            },
        ],
      }, reason: package);
    }
    expect(
      await _status('$site/api/search?q=game'),
      HttpStatus.notFound,
      reason: 'no site is shared',
    );

    // Through each plugin on a real pool: its items' posters are its run,
    // its addresses on its own site, and its home, title and stream there.
    final rig = _HostRig.open();
    for (final (k, package) in sky.packages.indexed) {
      await rig.runtime.register(sky.source(k));
      final found = await rig
          .providerOf(package)
          .search('game', scope: CallScope());
      expect(found.map((item) => item.posterUrl), [
        for (var i = 0; i < 20; i++) '$_posters/poster/${k * 20 + i}.png',
      ]);
      expect(found.map((item) => item.url), [
        for (var i = 0; i < 20; i++) '${own(k)}/title/found/$i',
      ]);
    }
    final plugin = rig.providerOf(sky.packages[1]);
    final home = await plugin.getHome(scope: CallScope());
    expect(home.keys, ['Popular', 'New']);
    expect(home['Popular']!.last.url, '${own(1)}/title/series');
    final details = await plugin.load(
      '${own(1)}/title/series',
      scope: CallScope(),
    );
    expect(details.title, 'Synthetic Series');
    expect(details.episodes!.map((episode) => episode.url), [
      '${own(1)}/watch/1',
      '${own(1)}/watch/2',
    ]);
    final stream = (await plugin.loadStreams(
      '${own(1)}/title/series',
      scope: CallScope(),
    )).single;
    expect(stream.url, '${own(1)}/media/title/series.m3u8');
    expect(stream.headers, {'Referer': '${own(1)}/'});

    // A package's run holds its home's posters too, the longer of the two.
    final homes = SyntheticSkyStream.serve(
      await _server(),
      batches: const [SkyStreamBatch(count: 2)],
      posters: _posters,
      ownPosters: true,
      searchItems: 4,
      homeSections: 2,
      homeItems: 3,
    );
    expect(homes.posterCount, 12, reason: "two runs of 6, the home's");
    for (var k = 0; k < 2; k++) {
      final answer = await _json('${homes.siteOf(k)}/api/home') as Map;
      expect(
        [
          for (final section in (answer['sections'] as Map).values)
            for (final entry in section as List) (entry as Map)['poster'],
        ],
        [for (var j = 0; j < 6; j++) '$_posters/poster/${k * 6 + j}.png'],
      );
      final found = await _json('${homes.siteOf(k)}/api/search?q=x') as Map;
      expect(
        [
          for (final entry in found['results'] as List)
            (entry as Map)['poster'],
        ],
        [for (var i = 0; i < 4; i++) '$_posters/poster/${k * 6 + i}.png'],
      );
    }

    // Off, as the generator serves unless asked: one site, every package's,
    // and posters that wrap at 40, shared.
    final shared = SyntheticSkyStream.serve(
      await _server(),
      batches: const [SkyStreamBatch(count: 3)],
      posters: _posters,
      searchItems: 45,
    );
    expect([
      for (var k = 0; k < 3; k++) shared.siteOf(k),
    ], everyElement(shared.site));
    expect(shared.posterCount, 40, reason: 'at most 40, shared');
  });

  test('with a stem, the packages and the repository are named by it, and a '
      'set at its default keeps its names; with failSearches, a site answers '
      'its first searches 503, each failing through the runtime with the '
      "plugin's error, and the next with its titles", () async {
    // At its default, as SearchSteps serves its five.
    final server = await _server();
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 1)],
    );
    expect(sky.packages, ['dev.skystream.test.synthetic00']);
    final first = parseSkyStreamRepository(
      await _json(sky.repositoryUrl),
      storedAddress: sky.repositoryUrl,
    );
    expect(first.declaredIds, contains('dev.skystream.test.syntheticrepo'));

    // A second set, on a server of its own, as Search's device suite serves
    // its failing package beside SearchSteps' five: its own plugins, and a
    // repository known by no id of the first's, so no mirror of it.
    final own = await _server();
    final failing = SyntheticSkyStream.serve(
      own,
      batches: const [SkyStreamBatch(count: 2)],
      stem: 'failing',
    );
    final site = _siteOf(own);
    expect(failing.packages, [
      'dev.skystream.test.failing00',
      'dev.skystream.test.failing01',
    ]);
    expect(
      failing.plugin(0),
      const ExtensionId(
        ExtensionSystem.skystream,
        'dev.skystream.test.failing00',
      ),
    );
    final second = parseSkyStreamRepository(
      await _json(failing.repositoryUrl),
      storedAddress: failing.repositoryUrl,
    );
    expect(second.declaredIds, contains('dev.skystream.test.failingrepo'));
    expect(second.declaredIds.intersection(first.declaredIds), isEmpty);
    expect(second.pluginLists, ['$site/synthetic/sky/plugins.json']);
    expect(await _json(second.pluginLists.single), [
      for (final package in failing.packages)
        {
          'packageName': package,
          'name': 'Synthetic',
          'version': 1,
          'url': '$site/synthetic/sky/$package.sky',
        },
    ]);
    for (final (i, package) in failing.packages.indexed) {
      expect(failing.source(i).manifest['packageName'], package);
      final archive = ZipDecoder().decodeBytes(
        await _bytes('$site/synthetic/sky/$package.sky'),
      );
      final manifest = archive.findFile('plugin.json')!;
      expect(
        (jsonDecode(utf8.decode(manifest.content)) as Map)['packageName'],
        package,
        reason: "its archive's plugin.json names it",
      );
    }

    // Told to fail its first search, as the device suite serves its failing
    // package: the site's first search answers 503, so the script's api()
    // throws on a status but 200 and the search fails through the runtime
    // with the plugin's error; the next, the chip's Retry on a device,
    // answers its titles.
    final once = await _server();
    final failsOnce = SyntheticSkyStream.serve(
      once,
      batches: const [SkyStreamBatch(count: 1)],
      searchItems: 3,
      stem: 'failing',
      failSearches: 1,
    );
    final rig = _HostRig.open();
    await rig.runtime.register(failsOnce.source(0));
    final provider = rig.providerOf(failsOnce.packages.single);
    final asked = once.requests.length;
    await expectLater(
      provider.search('Stand-in', scope: CallScope()),
      throwsA(
        isA<ExtensionFailed>().having(
          (failure) => failure.message,
          'message',
          contains('status 503'),
        ),
      ),
    );
    final found = await provider.search('Stand-in', scope: CallScope());
    expect(found.map((item) => item.title), [
      for (var i = 0; i < 3; i++) 'Found Stand-in $i',
    ], reason: 'the search after the failed ones answers its titles');
    expect(
      [for (final request in once.requests.skip(asked)) request.path],
      ['/api/search', '/api/search'],
      reason: 'each search asked its site once',
    );

    // Each site counts its own searches: with ownPosters, each package's
    // site fails its own first two, and a set at its default fails none.
    final sites = SyntheticSkyStream.serve(
      await _server(),
      batches: const [SkyStreamBatch(count: 2)],
      ownPosters: true,
      failSearches: 2,
    );
    for (var k = 0; k < 2; k++) {
      final search = '${sites.siteOf(k)}/api/search?q=x';
      expect(
        [for (var i = 0; i < 3; i++) await _status(search)],
        [
          HttpStatus.serviceUnavailable,
          HttpStatus.serviceUnavailable,
          HttpStatus.ok,
        ],
        reason: "site $k fails its own first two searches, then answers",
      );
    }
    expect(
      await _status('${sky.site}/api/search?q=x'),
      HttpStatus.ok,
      reason: 'a set at its default fails no search',
    );
    expect(
      () => SyntheticSkyStream.serve(
        own,
        batches: const [SkyStreamBatch(count: 1)],
        failSearches: -1,
      ),
      throwsRangeError,
      reason: 'a negative count of searches to fail',
    );

    // A package's name takes the stem as it is: lower-case letters alone.
    for (final stem in ['', 'Failing', 'fail.ing', 'fail1']) {
      expect(
        () => SyntheticSkyStream.serve(
          own,
          batches: const [SkyStreamBatch(count: 1)],
          stem: stem,
        ),
        throwsArgumentError,
        reason: stem,
      );
    }
  });

  test('with homeSections given, the home answers that many sections of '
      'homeItems titles, each poster from posters', () async {
    // The defaults' case: with no homeSections the home is today's, which
    // other suites read, whatever posters and homeItems say.
    final plain = await _server();
    final today = SyntheticSkyStream.serve(
      plain,
      batches: const [SkyStreamBatch(count: 1)],
      posters: _posters,
      homeItems: 5,
    );
    final todays = await _json('${today.site}/api/home') as Map;
    expect(todays, {
      'sections': {
        'Popular': [
          {'title': 'Synthetic Movie', 'path': '/title/movie', 'type': 'movie'},
          {
            'title': 'Synthetic Series',
            'path': '/title/series',
            'type': 'series',
          },
        ],
        'New': [
          {'title': 'Synthetic Anime', 'path': '/title/anime', 'type': 'anime'},
        ],
      },
    });
    expect((todays['sections'] as Map).keys, ['Popular', 'New']);

    // Three sections of two: `Section <s>`, each title `Home <s>.<i>` at
    // `/title/home/<s>/<i>`, a movie, its poster the next of `posters`'.
    final server = await _server();
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 1)],
      posters: _posters,
      homeSections: 3,
      homeItems: 2,
    );
    const titles = [
      (1, 1, 'Home 1.1'),
      (1, 2, 'Home 1.2'),
      (2, 1, 'Home 2.1'),
      (2, 2, 'Home 2.2'),
      (3, 1, 'Home 3.1'),
      (3, 2, 'Home 3.2'),
    ];
    final posters = [for (var k = 0; k < 6; k++) '$_posters/poster/$k.png'];
    final answer = await _json('${sky.site}/api/home') as Map;
    final sections = answer['sections'] as Map;
    expect(sections.keys, ['Section 1', 'Section 2', 'Section 3']);
    expect(
      [for (final section in sections.values) (section as List).length],
      [2, 2, 2],
    );
    final entries = [
      for (final section in sections.values)
        ...(section as List).cast<Map<String, Object?>>(),
    ];
    expect(entries, [
      for (final (k, (s, i, title)) in titles.indexed)
        {
          'title': title,
          'path': '/title/home/$s/$i',
          'type': 'movie',
          'poster': posters[k],
        },
    ]);

    // Through the plugin on a real pool, each item's poster is its entry's.
    final rig = _HostRig.open();
    await rig.runtime.register(sky.source(0));
    final home = await rig
        .providerOf(sky.packages.single)
        .getHome(scope: CallScope());
    expect(home.keys, ['Section 1', 'Section 2', 'Section 3']);
    final items = [for (final section in home.values) ...section];
    expect(items.map((item) => item.title), [
      for (final (_, _, title) in titles) title,
    ]);
    expect(items.map((item) => item.url), [
      for (final (s, i, _) in titles) '${sky.site}/title/home/$s/$i',
    ]);
    expect(items.map((item) => item.posterUrl), posters);
    expect(
      items.map((item) => item.contentType),
      everyElement(MultimediaContentType.movie),
    );

    // Past 40 titles the posters start again at 0 (M14): two sections of 25.
    final wide = await _server();
    final grown = SyntheticSkyStream.serve(
      wide,
      batches: const [SkyStreamBatch(count: 1)],
      posters: _posters,
      homeSections: 2,
      homeItems: 25,
    );
    final grownSections =
        (await _json('${grown.site}/api/home') as Map)['sections'] as Map;
    expect(grownSections.keys, ['Section 1', 'Section 2']);
    expect(
      [
        for (final section in grownSections.values)
          for (final entry in (section as List).cast<Map<String, Object?>>())
            entry['poster'],
      ],
      [for (var k = 0; k < 50; k++) '$_posters/poster/${k % 40}.png'],
    );

    // A negative count is a RangeError, as a negative searchItems is.
    for (final (sections, items) in [(-1, 2), (3, -1)]) {
      expect(
        () => SyntheticSkyStream.serve(
          wide,
          batches: const [],
          homeSections: sections,
          homeItems: items,
        ),
        throwsRangeError,
        reason: '$sections sections of $items',
      );
    }
  });

  // M14 (Ruling 3E-18): Home's hero shows its section's titles with a
  // backdrop, so HomeSteps' home gives each title a banner, from the backdrops
  // its poster server writes. Their count is what the server holds, so a
  // title's banner index wraps at it, as its poster's wraps at 40.
  test('with backdrops given, each home title has its banner from that '
      'server, its index modulo backdropCount, and its plugin item a '
      'bannerUrl', () async {
    // Three sections of four: twelve titles over five backdrops, so the
    // index wraps twice.
    final server = await _server();
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 1)],
      posters: _posters,
      homeSections: 3,
      homeItems: 4,
      backdrops: _backdrops,
      backdropCount: 5,
    );
    final banners = [
      for (var k = 0; k < 12; k++) '$_backdrops/backdrop/${k % 5}.png',
    ];
    List<Map<String, Object?>> entriesOf(Object? answer) => [
      for (final section in ((answer! as Map)['sections'] as Map).values)
        ...(section as List).cast<Map<String, Object?>>(),
    ];
    final entries = entriesOf(await _json('${sky.site}/api/home'));
    expect([for (final entry in entries) entry['banner']], banners);
    expect(
      [for (final entry in entries) entry['poster']],
      [for (var k = 0; k < 12; k++) '$_posters/poster/$k.png'],
      reason: 'the posters as they were',
    );

    // Through the plugin on a real pool, each item's bannerUrl is its
    // entry's banner.
    final rig = _HostRig.open();
    await rig.runtime.register(sky.source(0));
    final home = await rig
        .providerOf(sky.packages.single)
        .getHome(scope: CallScope());
    final items = [for (final section in home.values) ...section];
    expect(items.map((item) => item.bannerUrl), banners);

    // Unless given, backdropCount is 7, the hero's slides: twelve titles
    // wrap once.
    final seven = await _server();
    final bySeven = SyntheticSkyStream.serve(
      seven,
      batches: const [SkyStreamBatch(count: 1)],
      homeSections: 3,
      homeItems: 4,
      backdrops: _backdrops,
    );
    expect(
      [
        for (final entry in entriesOf(await _json('${bySeven.site}/api/home')))
          entry['banner'],
      ],
      [for (var k = 0; k < 12; k++) '$_backdrops/backdrop/${k % 7}.png'],
    );

    // With no backdrops given, no title has a banner, and no item one.
    final plain = await _server();
    final none = SyntheticSkyStream.serve(
      plain,
      batches: const [SkyStreamBatch(count: 1)],
      homeSections: 2,
      homeItems: 2,
    );
    expect(
      entriesOf(await _json('${none.site}/api/home')),
      everyElement(isNot(contains('banner'))),
    );
    await rig.runtime.register(none.source(0));
    final bare = await rig
        .providerOf(none.packages.single)
        .getHome(scope: CallScope());
    expect(
      [for (final section in bare.values) ...section].map((i) => i.bannerUrl),
      everyElement(isNull),
    );

    // A count below 1 is a RangeError: no backdrop to take a banner from.
    for (final count in [0, -1]) {
      expect(
        () => SyntheticSkyStream.serve(
          plain,
          batches: const [],
          homeSections: 1,
          backdrops: _backdrops,
          backdropCount: count,
        ),
        throwsRangeError,
        reason: '$count backdrops',
      );
    }
  });

  test('dropCaches forgets the built scripts and archives, and a later ask '
      'serves the same bytes', () async {
    final server = await _server();
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 2, scriptBytes: 65536)],
    );
    String archiveOf(String package) =>
        '${sky.site}/synthetic/sky/$package.sky';
    expect(sky.debugCached, (scripts: 0, archives: 0));

    final script = sky.source(0).script!;
    final archives = [
      for (final package in sky.packages) await _bytes(archiveOf(package)),
    ];
    expect(sky.debugCached, (scripts: 1, archives: 2));
    expect(
      identical(sky.source(1).script, script),
      isTrue,
      reason: 'one script for the size, kept',
    );

    sky.dropCaches();
    expect(sky.debugCached, (scripts: 0, archives: 0));
    // A second on, so an archive stamped with the time it was built would
    // differ.
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final again = sky.source(0).script!;
    expect(identical(again, script), isFalse, reason: 'built again');
    expect(again, script);
    for (final (i, package) in sky.packages.indexed) {
      expect(await _bytes(archiveOf(package)), archives[i], reason: package);
    }
    expect(sky.debugCached, (scripts: 1, archives: 2));
  });

  test('SyntheticStremio serves count add-ons, each a search catalog '
      'answering searchItems metas with posters after searchHold', () async {
    final server = await _server();
    const hold = Duration(milliseconds: 200);
    final stremio = SyntheticStremio.serve(
      server,
      count: 3,
      query: 'game',
      posters: _posters,
      searchItems: 45,
      searchHold: hold,
    );
    final site = _siteOf(server);
    expect(stremio.addons, [
      for (var n = 0; n < 3; n++) '$site/synthetic/stremio/$n/manifest.json',
    ]);
    final ids = <String>{};
    for (final addon in stremio.addons) {
      final manifest = StremioManifest.parse(await _json(addon))!;
      final catalog = manifest.catalogs.single;
      expect((catalog.type, catalog.id), ('movie', 'search'));
      expect(catalog.requiresSearch, isTrue, reason: addon);
      expect(
        [for (final resource in manifest.resources) resource.name],
        ['catalog', 'meta', 'stream'],
      );

      Uri at(
        String resource,
        String id, [
        Map<String, String> extra = const {},
      ]) => StremioAddress.resourceUrl(
        addon,
        resource: resource,
        type: 'movie',
        id: id,
        extra: extra,
      );
      final watch = Stopwatch()..start();
      final answer =
          await _json('${at('catalog', 'search', {'search': 'game'})}') as Map;
      expect(watch.elapsed, greaterThanOrEqualTo(hold), reason: addon);
      final metas = answer['metas'] as List;
      expect(metas, hasLength(45));
      for (final (i, meta as Map) in metas.indexed) {
        expect(meta['type'], 'movie');
        expect(meta['name'], 'Synthetic film $i');
        expect(meta['poster'], '$_posters/poster/${i % 40}.png');
        expect(ids.add(meta['id'] as String), isTrue, reason: 'its own id');
        expect(
          manifest.idPrefixes.any((meta['id'] as String).startsWith),
          isTrue,
          reason: 'the add-on claims its own titles',
        );
      }
      // Its meta and its one stream, for a title it lists.
      final id = (metas[7] as Map)['id'] as String;
      final meta = (await _json('${at('meta', id)}') as Map)['meta'] as Map;
      expect((meta['id'], meta['name']), (id, 'Synthetic film 7'));
      final streams =
          (await _json('${at('stream', id)}') as Map)['streams'] as List;
      expect(streams, hasLength(1));
      expect((streams.single as Map)['url'], isA<String>());
      // Another query is not its to answer: a route is an exact path.
      expect(await _status('${at('catalog', 'search', {'search': 'x'})}'), 404);
    }
  });

  test("with firstPoster, an add-on's metas take a run of posters of their "
      'own from it, never wrapped at 40', () async {
    final server = await _server();
    final stremio = SyntheticStremio.serve(
      server,
      count: 2,
      query: 'game',
      posters: _posters,
      firstPoster: 100,
      searchItems: 5,
    );
    for (final (n, addon) in stremio.addons.indexed) {
      final catalog = StremioAddress.resourceUrl(
        addon,
        resource: 'catalog',
        type: 'movie',
        id: 'search',
        extra: const {'search': 'game'},
      );
      final metas = (await _json('$catalog') as Map)['metas'] as List;
      expect(
        [for (final meta in metas) (meta as Map)['poster']],
        [for (var i = 0; i < 5; i++) '$_posters/poster/${100 + n * 5 + i}.png'],
        reason: addon,
      );
    }
  });

  test('opening a synthetic Stremio title through the runtime asks no host '
      "but the test server's", () async {
    final server = await _server();
    final stremio = SyntheticStremio.serve(
      server,
      count: 2,
      query: 'game',
      searchItems: 3,
    );
    final dio = createSkyDio(const SkyHttpConfig());
    addTearDown(() => dio.close(force: true));
    final http = _OneHost(AppExtensionHttp(() => dio), server.base.authority);
    final container = ProviderContainer(
      overrides: [deviceFactsProvider.overrideWithValue(_phone)],
    );
    addTearDown(container.dispose);
    final runtime = StremioRuntime(
      scheduler: container.read(extensionSchedulerProvider),
      http: http,
      clearance: const AppClearanceAccess(),
      ramClass: _phone.ramClass,
    );
    addTearDown(runtime.close);
    runtime.setAddons([
      for (final url in stremio.addons)
        StremioAddon(
          id: ExtensionIds.stremio(url),
          manifestUrl: StremioAddress.normalize(url),
          manifest: StremioManifest.parse(await _json(url)),
        ),
    ]);
    final addon = runtime.addons[1];

    // The second add-on's title 1, searched as the search screen asks, and
    // opened as the title page asks.
    final batches = [
      for (final result
          in await runtime.search('game', scope: CallScope()).toList())
        (result as CallValue<StremioSearchBatch>).value,
    ];
    final title = batches
        .singleWhere((batch) => batch.addon.id == addon.id)
        .items[1];
    final opened = await runtime.meta(
      'movie',
      title.id,
      addonUrl: addon.manifestUrl,
      scope: CallScope(),
    );
    // An id under the add-on's own prefix that it lists no title for: the
    // meta's sources end at the test server, with no fallback past it.
    final missing = await runtime
        .meta(
          'movie',
          '${addon.manifest!.idPrefixes.single}missing',
          addonUrl: addon.manifestUrl,
          scope: CallScope(),
        )
        .then<Object?>((found) => found, onError: (Object error) => error);
    // Its one stream, asked with no title: given one, a streams fan-out looks
    // an opaque id's IMDb id up at Cinemeta (see SyntheticStremio).
    final sources = await runtime
        .streams(
          StremioStreamRequest(type: 'movie', contentId: title.id),
          scope: CallScope(),
          only: {addon.id},
        )
        .last;

    expect(http.asked.toSet(), {
      server.base.authority,
    }, reason: 'no host but the test server was asked');
    expect(opened?.meta.name, 'Synthetic film 1');
    expect(opened?.addon.id, addon.id);
    expect(missing, isNull, reason: 'its add-on has no meta for it');
    expect(sources.streams, hasLength(1));
    // Why: neither the id nor its meta reads as IMDb's or TMDB's. So no meta
    // falls back to Cinemeta, which only a `tt` id adds, and Nuvio, even on
    // and with a TMDB key, never joins the title's sources, where it would
    // look an IMDb id up at TMDB.
    expect(title.id, 'synthetic1:1');
    expect(addon.manifest!.idPrefixes, ['synthetic1:']);
    final item = opened!.meta.toMultimediaItem(addonUrl: addon.manifestUrl);
    expect((item.imdbId, item.tmdbId), (null, null));
    expect(nuvioRequestOf(item, null, hasTmdbKey: true), isNull);
  });

  test(
    'SyntheticNuvio lists count scrapers, each answering one stream',
    () async {
      final server = await _server();
      final nuvio = SyntheticNuvio.serve(server, count: 3);
      final site = _siteOf(server);
      expect(nuvio.manifestUrl, '$site/synthetic/nuvio/manifest.json');
      expect(nuvio.scrapers, ['synthetic00', 'synthetic01', 'synthetic02']);
      final manifest = NuvioManifest.parse(
        await _json(nuvio.manifestUrl),
        repositoryUrl: nuvio.manifestUrl,
      )!;
      expect(manifest.isValid, isTrue);
      expect([
        for (final scraper in manifest.scrapers) scraper.scraperId,
      ], nuvio.scrapers);

      // Each runs on a real Nuvio runtime, and answers one stream.
      final rig = _HostRig.open();
      final folder = Directory.systemTemp.createTempSync('synthetic_set_');
      addTearDown(() => folder.delete(recursive: true));
      final scheduler = rig.container.read(extensionSchedulerProvider);
      final runtime = NuvioRuntime(
        pool: rig.pool,
        scheduler: scheduler,
        http: rig.http,
        vault: NuvioSettingsVault(
          secrets: MemorySecureStore(),
          rows: NuvioSettingsStore(rig.db),
        ),
        code: NuvioCodeStore(
          Directory('${folder.path}/nuvio_plugins'),
          http: rig.http,
          scheduler: scheduler,
        ),
        tmdbKey: () => '',
        platform: 'android',
        ramClass: _phone.ramClass,
      );
      addTearDown(runtime.close);
      runtime.setRepositories([
        NuvioRepository(
          manifestUrl: nuvio.manifestUrl,
          manifest: manifest,
          position: 0,
        ),
      ]);
      final done = await runtime
          .streams(
            const NuvioStreamRequest(tmdbId: '603', mediaType: 'movie'),
            scope: CallScope(),
          )
          .last;
      expect(
        [
          for (final status in done.statuses)
            (status.scraper, status.outcome, status.count),
        ],
        [
          for (final scraper in nuvio.scrapers)
            (
              ExtensionIds.nuvio(nuvio.manifestUrl, scraper),
              NuvioRunOutcome.links,
              1,
            ),
        ],
      );
      expect(
        done.streams.map((stream) => stream.url),
        unorderedEquals([
          for (final scraper in nuvio.scrapers)
            '$site/synthetic/nuvio/media/$scraper/603.m3u8',
        ]),
        reason: "each scraper's own stream, for the title it was run with",
      );
    },
  );

  test('CloudStreamCopies lists count copies under their own internal names '
      "and addresses, each the fixture's bytes, then also as given", () async {
    final server = await _server();
    final fixture = File(_fixturePath).readAsBytesSync();
    const also = [
      CloudStreamListed(
        internalName: 'Elsewhere',
        version: 7,
        url: 'http://files.test/Elsewhere.cs3',
        name: 'Somewhere Else',
      ),
      CloudStreamListed(
        internalName: 'Plain',
        version: 2,
        url: 'http://files.test/Plain.cs3',
      ),
    ];
    final copies = CloudStreamCopies.serve(
      server,
      count: 3,
      fixture: fixture,
      also: also,
    );
    final site = _siteOf(server);
    expect(copies.repositoryUrl, '$site/synthetic/cs/repo.json');
    expect(copies.internalNames, [
      'SkyStreamTest00',
      'SkyStreamTest01',
      'SkyStreamTest02',
      'Elsewhere',
      'Plain',
    ]);

    final repository = parseCloudStreamRepository(
      await _json(copies.repositoryUrl),
      url: Uri.parse(copies.repositoryUrl),
    );
    expect(repository.pluginLists, ['$site/synthetic/cs/plugins.json']);
    final listed = await _json(repository.pluginLists.single);
    expect(listed, [
      for (var i = 0; i < 3; i++)
        {
          'internalName': 'SkyStreamTest0$i',
          'url': '$site/synthetic/cs/SkyStreamTest0$i.cs3',
          'version': 1,
        },
      {
        'internalName': 'Elsewhere',
        'name': 'Somewhere Else',
        'url': 'http://files.test/Elsewhere.cs3',
        'version': 7,
      },
      {
        'internalName': 'Plain',
        'url': 'http://files.test/Plain.cs3',
        'version': 2,
      },
    ]);
    // Every copy has its own internal name, id, address and file, each
    // the fixture's bytes (Review Focus 3).
    final entries = parseCloudStreamPlugins(listed);
    expect({
      for (final entry in entries)
        ExtensionIds.cloudStream(
          copies.repositoryUrl,
          entry['internalName']! as String,
        ),
    }, hasLength(5));
    expect({for (final entry in entries) entry['url']}, hasLength(5));
    for (var i = 0; i < 3; i++) {
      expect(
        await _bytes('$site/synthetic/cs/SkyStreamTest0$i.cs3'),
        fixture,
        reason: 'copy $i',
      );
    }
  });

  test('count above 0 with no fixture is an ArgumentError', () async {
    final server = await _server();
    expect(
      () => CloudStreamCopies.serve(server, count: 1),
      throwsArgumentError,
    );
    // With no copy, a listing of also alone needs none.
    final listing = CloudStreamCopies.serve(
      server,
      count: 0,
      also: const [
        CloudStreamListed(
          internalName: 'Elsewhere',
          version: 7,
          url: 'http://files.test/Elsewhere.cs3',
        ),
      ],
    );
    expect(listing.internalNames, ['Elsewhere']);
    expect(await _json('${_siteOf(server)}/synthetic/cs/plugins.json'), [
      {
        'internalName': 'Elsewhere',
        'url': 'http://files.test/Elsewhere.cs3',
        'version': 7,
      },
    ]);
  });
}
