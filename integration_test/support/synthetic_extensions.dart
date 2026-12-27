/// The core-loop device test's synthetic extensions (plan 2J, Task 2J-10): a
/// Stremio add-on, a CloudStream repository and a Nuvio manifest, every
/// manifest and script a Dart string here, served by a test's own server. None
/// is anyone's extension (the owner's rule, DMCA): their host is the test
/// server's loopback address, and the CloudStream repository's one plugin is
/// SkyStream's own test fixture.
library;

import 'dart:io';

import 'package:sky_test/sky_test.dart' show TestHttpServer;

import 'local_http.dart' show answerJson;

/// The synthetic extensions on a [TestHttpServer], each answering what the
/// core loop asks of it:
/// - **a Stremio add-on**, [stremioAddon] (`/stremio/manifest.json`): a
///   `movie` catalog `local` that takes a search, which answers "local" with
///   one film, [filmName] ([filmId]); that film's meta, which names its TMDB
///   id, [filmTmdbId]; and one stream for it, the WAV;
/// - **a CloudStream repository**, [cloudStreamRepository]
///   (`/cs/repo.json`, then `/cs/plugins.json`), whose one plugin is at the
///   address [start] is given: SkyStream's own fixture, as the Mac serves it;
/// - **a Nuvio manifest**, [nuvioManifest] (`/nuvio/manifest.json`), with one
///   scraper, `local` (`/nuvio/local.js`), which asks the server for its
///   streams by the id it is run with (`/nuvio/streams?id=<id>`), as
///   `js_pool_test.dart`'s scrapers do, and answers that one stream, the WAV,
///   whatever the id. Each id it asks for is kept, in [nuvioAsked].
///
/// The WAV is the `media` [start] is given: the silence `PosterServer` serves.
final class SyntheticExtensions {
  SyntheticExtensions._(this._site);

  /// What the Stremio add-on calls itself.
  static const String addonName = 'Local Add-on';

  /// The Stremio add-on's film: its id, its name and its TMDB id.
  static const String filmId = 'tt0000001';
  static const String filmName = 'Local Film';
  static const int filmTmdbId = 1001;

  /// What the CloudStream repository calls itself.
  static const String cloudStreamRepositoryName = 'SkyStream Test Repository';

  /// What the Nuvio manifest calls itself, and its scraper.
  static const String nuvioName = 'Local Scrapers';
  static const String scraperName = 'Local Scraper';

  /// Serves the extensions on [server], their streams at [media], and the
  /// CloudStream repository's plugin from [cloudStreamPlugin].
  static SyntheticExtensions start(
    TestHttpServer server, {
    required Uri media,
    required String cloudStreamPlugin,
  }) {
    final extensions = SyntheticExtensions._(
      'http://${server.base.host}:${server.base.port}',
    );
    extensions._serveStremio(server, media);
    extensions._serveCloudStream(server, cloudStreamPlugin);
    extensions._serveNuvio(server, media);
    return extensions;
  }

  /// The server's address, with no path.
  final String _site;

  /// The Stremio add-on's address, as a person adds it.
  String get stremioAddon => '$_site/stremio/manifest.json';

  /// The CloudStream repository's address, as a person adds it.
  String get cloudStreamRepository => '$_site/cs/repo.json';

  /// The Nuvio manifest's address, as a person adds it.
  String get nuvioManifest => '$_site/nuvio/manifest.json';

  /// Each id the Nuvio scraper asked its streams for, in order.
  List<String> get nuvioAsked => List.unmodifiable(_nuvioAsked);
  final List<String> _nuvioAsked = [];

  void _serveStremio(TestHttpServer server, Uri media) {
    server
      ..route(
        '/stremio/manifest.json',
        (request) => answerJson(request, {
          'id': 'test.skystream.local',
          'name': addonName,
          'version': '1.0.0',
          'resources': ['catalog', 'meta', 'stream'],
          'types': ['movie'],
          'idPrefixes': ['tt'],
          'catalogs': [
            {
              'type': 'movie',
              'id': 'local',
              'name': 'Local',
              // A catalog for searching alone: nothing asks it unsearched.
              'extra': [
                {'name': 'search', 'isRequired': true},
              ],
            },
          ],
        }),
      )
      // The core loop's one Stremio search: "local".
      ..route(
        '/stremio/catalog/movie/local/search=local.json',
        (request) => answerJson(request, {
          'metas': [
            {'id': filmId, 'type': 'movie', 'name': filmName},
          ],
        }),
      )
      ..route(
        '/stremio/meta/movie/$filmId.json',
        (request) => answerJson(request, {
          'meta': {
            'id': filmId,
            'type': 'movie',
            'name': filmName,
            'description': 'A film the test serves.',
            'releaseInfo': '2026',
            'moviedb_id': filmTmdbId,
          },
        }),
      )
      ..route(
        '/stremio/stream/movie/$filmId.json',
        (request) => answerJson(request, {
          'streams': [
            {'url': '$media', 'name': addonName, 'title': '$filmName (WAV)'},
          ],
        }),
      );
  }

  void _serveCloudStream(TestHttpServer server, String plugin) {
    server
      ..route(
        '/cs/repo.json',
        (request) => answerJson(request, {
          'name': cloudStreamRepositoryName,
          'pluginLists': ['$_site/cs/plugins.json'],
        }),
      )
      ..route(
        '/cs/plugins.json',
        (request) => answerJson(request, [
          {
            'internalName': 'SkyStreamTest',
            'name': 'SkyStream Test',
            'url': plugin,
            'version': 1,
            'tvTypes': ['Movie'],
          },
        ]),
      );
  }

  void _serveNuvio(TestHttpServer server, Uri media) {
    server
      ..route(
        '/nuvio/manifest.json',
        (request) => answerJson(request, {
          'name': nuvioName,
          'version': '1.0.0',
          'scrapers': [
            {
              'id': 'local',
              'name': scraperName,
              'version': '1.0.0',
              'filename': 'local.js',
              'supportedTypes': ['movie', 'tv'],
            },
          ],
        }),
      )
      ..route('/nuvio/local.js', (request) async {
        request.response.headers.contentType = ContentType(
          'application',
          'javascript',
          charset: 'utf-8',
        );
        request.response.write(_scraperCode.replaceAll('SITE', _site));
        await request.response.close();
      })
      ..route('/nuvio/streams', (request) {
        _nuvioAsked.add(request.uri.queryParameters['id'] ?? '');
        return answerJson(request, {
          'streams': [
            {'url': '$media', 'name': scraperName, 'title': '$filmName (WAV)'},
          ],
        });
      });
  }
}

/// The Nuvio scraper: it asks the test server, at `SITE`, for its streams by
/// the id it is run with, and answers each.
const _scraperCode = r'''
module.exports = {
  getStreams: async function (tmdbId, mediaType, season, episode) {
    var r = await fetch('SITE/nuvio/streams?id=' + encodeURIComponent(tmdbId));
    var json = await r.json();
    return json.streams.map(function (s) {
      return { url: s.url, name: s.name, title: s.title };
    });
  }
};
''';
