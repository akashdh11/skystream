part of 'js_pool_test.dart';

// -- Catalogs -------------------------------------------------------------------

/// The catalog group's SkyStream plugin: one package, at two versions.
const _catalogPackage = 'dev.skystream.test.catalog';
const _catalogPlugin = ExtensionId(ExtensionSystem.skystream, _catalogPackage);

/// The plugin's namespace: a one-provider plugin's own.
final _catalogNamespace = SkyStreamRuntime.baseNamespaceOf(_catalogPackage);

/// What the plugin is called, in its listing and its `plugin.json`.
const _catalogPluginName = 'Catalog';

/// What the catalog group's repositories call themselves.
const _catalogRepositoryName = 'Catalog Test';

/// The scraper Nuvio's repository lists, by its id.
const _catalogScraper = 'catalog';

/// Whether the keep case runs: `--dart-define=SKYSTREAM_CATALOG_KEEP=true`,
/// on Android.
const _catalogKeep = bool.fromEnvironment('SKYSTREAM_CATALOG_KEEP');

/// Where the Mac serves SkyStream's own CloudStream fixture, for the keep
/// case: `--dart-define=CS3_TEST_EXTENSION=<address>`, as
/// `integration_test/cloudstream/cloudstream_runtime_test.dart` reads it.
const _cs3Address = String.fromEnvironment('CS3_TEST_EXTENSION');

/// Why the keep case is skipped, or null when it runs: it writes the app's
/// own data, so it runs only when asked, and only on Android, where the
/// Back-exit check reads it.
String? _keepSkip() {
  if (!_catalogKeep) {
    return 'the keep case runs with '
        '--dart-define=SKYSTREAM_CATALOG_KEEP=true, on Android';
  }
  if (!Platform.isAndroid) {
    return "the keep case runs on Android alone: it writes the app's own "
        'data';
  }
  return null;
}

/// The catalog group's repositories on the test server, every one synthetic:
/// - SkyStream's: its manifest, at `/catalog/sky/repo.json`; its one plugin
///   list, which offers the catalog plugin at [offered]; and the plugin's
///   `.sky` at each version, zipped here at its first ask
///   ([_catalogArchive]);
/// - Nuvio's: its manifest, at `/catalog/nuvio/manifest.json`; its one
///   scraper's code beside it ([_catalogScraperCode]); and the JSON that
///   scraper reads, two streams for the title asked.
final class _CatalogRepositories {
  _CatalogRepositories(TestHttpServer server)
    : site = 'http://${server.base.host}:${server.base.port}' {
    final archives = <int, Uint8List>{};
    server
      ..route(
        '/catalog/sky/repo.json',
        (request) => answerJson(request, {
          'name': _catalogRepositoryName,
          'packageName': 'dev.skystream.test.catalogrepo',
          'pluginLists': ['$site/catalog/sky/plugins.json'],
        }),
      )
      ..route(
        '/catalog/sky/plugins.json',
        (request) => answerJson(request, [
          {
            'packageName': _catalogPackage,
            'name': _catalogPluginName,
            'version': offered,
            'url': '$site/catalog/sky/$_catalogPackage-v$offered.sky',
          },
        ]),
      );
    for (final version in [1, 2]) {
      server.route('/catalog/sky/$_catalogPackage-v$version.sky', (
        request,
      ) async {
        request.response.headers.contentType = ContentType(
          'application',
          'zip',
        );
        request.response.add(
          archives[version] ??= _catalogArchive(version, site),
        );
        await request.response.close();
      });
    }
    server
      ..route(
        '/catalog/nuvio/manifest.json',
        (request) => answerJson(request, {
          'name': _catalogRepositoryName,
          'version': '1.0.0',
          'scrapers': [
            {
              'id': _catalogScraper,
              'name': _catalogPluginName,
              'version': '1.0.0',
              'filename': '$_catalogScraper.js',
            },
          ],
        }),
      )
      ..route('/catalog/nuvio/$_catalogScraper.js', (request) async {
        request.response.headers.contentType = ContentType(
          'application',
          'javascript',
          charset: 'utf-8',
        );
        request.response.write(_catalogScraperCode.replaceAll('SITE', site));
        await request.response.close();
      })
      ..route('/catalog/nuvio/streams', (request) {
        final id = request.uri.queryParameters['id'] ?? '';
        return answerJson(request, {
          'streams': [
            {'path': '/media/catalog/$id/a.m3u8', 'name': 'A'},
            {'path': '/media/catalog/$id/b.m3u8', 'name': 'B'},
          ],
        });
      });
  }

  /// The test server's address, with no path.
  final String site;

  /// The version SkyStream's plugin list offers.
  int offered = 1;

  /// SkyStream's repository, as a person adds it.
  String get skyStream => '$site/catalog/sky/repo.json';

  /// Nuvio's repository, as a person adds it.
  String get nuvio => '$site/catalog/nuvio/manifest.json';
}

/// The catalog plugin's `.sky` at [version], zipped here: its `plugin.json`
/// names [site] as its base URL, and its `plugin.js` is
/// [_catalogScript]'s.
Uint8List _catalogArchive(int version, String site) => ZipEncoder().encodeBytes(
  Archive()
    ..add(
      ArchiveFile.string(
        'plugin.json',
        jsonEncode({
          'packageName': _catalogPackage,
          'name': _catalogPluginName,
          'version': version,
          'baseUrl': site,
        }),
      ),
    )
    ..add(ArchiveFile.string('plugin.js', _catalogScript(version))),
);

/// The catalog plugin's `plugin.js` at [version]: its search answers one
/// item, titled by the version its code is and the version its manifest
/// says, so a search tells which install answered.
String _catalogScript(int version) =>
    '''
function search(query, cb) {
  cb({ success: true, data: [new MultimediaItem({
    title: 'Catalog v$version (manifest ' + manifest.version + '): ' + query,
    url: manifest.baseUrl + '/title/catalog',
    posterUrl: manifest.baseUrl + '/title/catalog/poster.png',
    type: 'movie'
  })] });
}
''';

/// The catalog scraper: it reads its streams' JSON from the test server, at
/// `SITE`, and answers each.
const _catalogScraperCode = r'''
module.exports = {
  getStreams: async function (tmdbId) {
    var r = await fetch('SITE/catalog/nuvio/streams?id=' + tmdbId);
    var json = await r.json();
    return json.streams.map(function (s) {
      return { url: 'SITE' + s.path, name: s.name };
    });
  }
};
''';

/// The title the catalog plugin's provider in [runtime], the one the join
/// registered, answers a search for "night sky" with.
Future<String> _searched(SkyStreamRuntime runtime) async {
  final found = await runtime
      .provider(_catalogNamespace)!
      .search('night sky', scope: CallScope());
  return found.single.title;
}

/// Waits, in real time, until [condition] holds, checking every 10 ms, for
/// at most 30 s. [what] names it when it never comes to hold.
Future<void> _until(bool Function() condition, String what) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > const Duration(seconds: 30)) {
      fail('$what: not within 30 s');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
