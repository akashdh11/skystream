// The compatibility suite's offline layer (plan 2K, Task 2K-7; Ruling 2K-3):
// the row drivers of integration_test/compat/compat_rows.dart, run as host
// tests in the default run, which tool/check.sh runs at every checkpoint.
//
// Each case opens the offline rig (support/offline_rig.dart): the app's real
// providers in a container of their own, its real catalogs, joins and
// runtimes, its real client and its real JS pool on the host QuickJS library
// (LIBQUICKJSC_TEST_PATH, which tool/check.sh sets). The data is SkyStream's
// own and synthetic, on the rig's loopback server, and nothing reaches the
// network: the rig's client refuses any host but its server's.
// - SkyStream: the bundled template, from a local repository
//   (TemplateRepository), its media an address on the server that no row
//   asks, since a row plays nothing.
// - Nuvio: a synthetic manifest and scraper (SyntheticNuvio).
// - Stremio: a synthetic add-on with a search catalog, meta and streams
//   (SyntheticStremio), never 2J's SyntheticExtensions add-on, whose `tt` id
//   would send its meta to Cinemeta (Ruling 2K-34). Its sources are asked
//   with no title: given one, a streams fan-out looks an opaque id's IMDb id
//   up at Cinemeta first, which the one-host case pins.
//
// CloudStream has no host engine, so its offline row, over SkyStream's own
// fixture, is the device suite's (Ruling 2K-4).
//
// A case's COMPAT line is printed when it fails.
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert' show jsonDecode;
import 'dart:io' show ContentType, HttpRequest;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        NuvioStreamRequest,
        StremioAddress,
        StremioBuiltIns,
        StremioStreamRequest;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show stremioAddonCatalogProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import '../../integration_test/compat/compat_row.dart';
import '../../integration_test/compat/compat_rows.dart';
import '../../integration_test/support/local_http.dart' show answerJson;
import '../../integration_test/support/synthetic_set.dart';
import '../../integration_test/support/template_repository.dart';
import 'support/offline_rig.dart';

/// The template's query (`TemplateSteps.query`): the template answers any.
const _templateQuery = 'example';

/// The query the synthetic add-on's search catalog answers.
const _stremioQuery = 'synthetic';

/// A movie by its TMDB id, as the synthetic scraper is run for one: no IMDb
/// id, so Nuvio looks nothing up at TMDB.
const _movie = NuvioStreamRequest(tmdbId: '603', mediaType: 'movie');

/// Each check's count in [row]: what a passed check found, null for any
/// other result.
Map<CompatCheck, int?> _countsOf(CompatRow row) => {
  for (final MapEntry(key: check, value: result) in row.results.entries)
    check: switch (result) {
      CompatPassed(:final count) => count,
      _ => null,
    },
};

/// [row] passed every check it has, its line printed should it not.
void _expectPassed(CompatRow row) {
  printOnFailure(row.line);
  expect(row.outcome, CompatOutcome.passed, reason: row.line);
}

/// Answers [request] with a bare 500: a step that fails.
Future<void> _fails(HttpRequest request) async {
  request.response.statusCode = 500;
  await request.response.close();
}

/// Answers [request] with a bare 404: nothing there.
Future<void> _absent(HttpRequest request) async {
  request.response.statusCode = 404;
  await request.response.close();
}

/// Where add-on [addonUrl] is asked for [resource] of the film [id], with
/// [extra]: the path its route answers at.
String _pathOf(
  String addonUrl,
  String resource,
  String id, [
  Map<String, String> extra = const {},
]) => StremioAddress.resourceUrl(
  addonUrl,
  resource: resource,
  type: 'movie',
  id: id,
  extra: extra,
).path;

/// Serves on [rig]'s server, under `/<folder>/`, a Nuvio manifest of one
/// scraper, [scraper], whose code at `/<folder>/<scraper>.js` is [code],
/// or answers 404 when [code] is null; gives the manifest's address.
String _serveScraper(
  OfflineRig rig,
  String folder,
  String scraper, {
  String? code,
}) {
  final site = 'http://${rig.server.base.host}:${rig.server.base.port}';
  rig.server.route(
    '/$folder/manifest.json',
    (request) => answerJson(request, {
      'name': 'Failing $scraper',
      'version': '1.0.0',
      'scrapers': [
        {
          'id': scraper,
          'name': scraper,
          'version': '1.0.0',
          'filename': '$scraper.js',
          'supportedTypes': ['movie', 'tv'],
        },
      ],
    }),
  );
  if (code != null) {
    rig.server.route('/$folder/$scraper.js', (request) async {
      request.response.headers.contentType = ContentType(
        'application',
        'javascript',
        charset: 'utf-8',
      );
      request.response.write(code);
      await request.response.close();
    });
  }
  return '$site/$folder/manifest.json';
}

/// The failure [row]'s [check] read, expected to be a reason a failure's
/// type gives, never a failure's text.
void _expectFailedByType(CompatRow row, CompatCheck check) {
  printOnFailure(row.line);
  expect(
    row.results[check],
    isA<CompatFailed>().having(
      (r) => r.reason,
      'reason',
      matches(RegExp(r'^Extension[A-Za-z]+$')),
    ),
    reason: row.line,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("SkyStream's template, from a local repository, passes install, load, "
      'search, open and sources', () async {
    final rig = await OfflineRig.open();
    final template = await TemplateRepository.start(
      rig.server,
      media: rig.server.base.resolve('media/silence.wav'),
    );

    final row = await skyStreamRow(
      rig.container,
      name: 'template',
      repositoryUrl: template.repositoryUrl,
      plugin: template.plugin,
      query: _templateQuery,
    );

    _expectPassed(row);
    expect(row.system, ExtensionSystem.skystream);
    expect(row.results.values, everyElement(isA<CompatPassed>()));
    expect(_countsOf(row), {
      CompatCheck.install: 1,
      CompatCheck.load: 1, // its one provider, the package's own
      CompatCheck.search: 2, // a film and a series
      CompatCheck.open: 2, // the series' two episodes
      CompatCheck.sources: 1,
    });
    expect(rig.refusedHosts, isEmpty);
    expect(rig.workerErrors, isEmpty);
  });

  test('a synthetic Nuvio scraper passes install, load and sources, and '
      'search and open read n/a', () async {
    final rig = await OfflineRig.open();
    final nuvio = SyntheticNuvio.serve(rig.server, count: 1);

    final row = await nuvioRow(
      rig.container,
      name: 'synthetic',
      manifestUrl: nuvio.manifestUrl,
      scraper: nuvio.scrapers.single,
      request: _movie,
      linksExpected: true,
    );

    _expectPassed(row);
    expect(row.results[CompatCheck.search], isA<CompatNotApplicable>());
    expect(row.results[CompatCheck.open], isA<CompatNotApplicable>());
    expect(_countsOf(row), {
      CompatCheck.install: 1,
      CompatCheck.load: 1,
      CompatCheck.search: null,
      CompatCheck.open: null,
      CompatCheck.sources: 1, // the scraper's one link
    });
    expect(
      rig.server.requests.map((request) => request.path),
      containsAllInOrder([
        '/synthetic/nuvio/manifest.json',
        '/synthetic/nuvio/${nuvio.scrapers.single}.js',
        '/synthetic/nuvio/streams',
      ]),
      reason: 'the catalog read the manifest, the run its code, then its JSON',
    );
    expect(rig.refusedHosts, isEmpty);
    expect(rig.workerErrors, isEmpty);
  });

  test('a synthetic Stremio add-on passes all five', () async {
    final rig = await OfflineRig.open();
    final stremio = SyntheticStremio.serve(
      rig.server,
      count: 1,
      query: _stremioQuery,
      searchItems: 3,
    );

    final row = await stremioRow(
      rig.container,
      name: 'synthetic',
      addonUrl: stremio.addons.single,
      query: _stremioQuery,
      type: 'movie',
    );

    _expectPassed(row);
    expect(row.results.values, everyElement(isA<CompatPassed>()));
    expect(_countsOf(row), {
      CompatCheck.install: 1,
      CompatCheck.load: 1,
      CompatCheck.search: 3,
      CompatCheck.open: 1,
      CompatCheck.sources: 1,
    });
    expect(rig.refusedHosts, isEmpty);
  });

  test('a row whose search finds nothing fails at search, and its open and '
      'sources read skipped after search', () async {
    final rig = await OfflineRig.open();
    final stremio = SyntheticStremio.serve(
      rig.server,
      count: 1,
      query: _stremioQuery,
    );

    // Its catalog answers its own query alone: any other is a 404, which an
    // add-on means as nothing found.
    final row = await stremioRow(
      rig.container,
      name: 'synthetic',
      addonUrl: stremio.addons.single,
      query: 'a query it does not answer',
      type: 'movie',
    );

    printOnFailure(row.line);
    expect(row.outcome, CompatOutcome.failed);
    expect(row.results[CompatCheck.install], isA<CompatPassed>());
    expect(row.results[CompatCheck.load], isA<CompatPassed>());
    expect(
      row.results[CompatCheck.search],
      isA<CompatFailed>().having(
        (r) => r.reason,
        'reason',
        'the search found no title',
      ),
    );
    for (final check in [CompatCheck.open, CompatCheck.sources]) {
      expect(
        row.results[check],
        isA<CompatSkipped>().having((r) => r.reason, 'reason', 'after search'),
        reason: check.name,
      );
    }
    expect(rig.refusedHosts, isEmpty);
  });

  test('the synthetic Stremio row reaches no host but its own server; asked '
      'with a title, as the sources panel asks, its streams would look the '
      "IMDb id up at Cinemeta, which the rig's client refuses", () async {
    final rig = await OfflineRig.open();
    final stremio = SyntheticStremio.serve(
      rig.server,
      count: 1,
      query: _stremioQuery,
    );

    final row = await stremioRow(
      rig.container,
      name: 'synthetic',
      addonUrl: stremio.addons.single,
      query: _stremioQuery,
      type: 'movie',
    );

    _expectPassed(row);
    expect(rig.refusedHosts, isEmpty, reason: 'the row asked no other host');
    expect(
      rig.server.requests.map((request) => request.path),
      everyElement(startsWith('/synthetic/stremio/0/')),
      reason: "every request the row made was its add-on's, on the server",
    );

    // The same title asked as the app's sources panel asks: with its title,
    // so its opaque id's IMDb id is looked up at Cinemeta first. The rig's
    // client refuses that before it goes, and the add-on still answers by
    // its own id: only the refused host tells a row that asked so.
    final runtime = rig.container.read(stremioRuntimeProvider);
    final addon = runtime.enabledAddons.single;
    final asked = await runtime
        .streams(
          const StremioStreamRequest(
            type: 'movie',
            contentId: 'synthetic0:0',
            title: 'Synthetic film 0',
          ),
          scope: CallScope(),
          only: {addon.id},
        )
        .last;

    expect(asked.streams, hasLength(1));
    final cinemeta = Uri.parse(StremioBuiltIns.cinemetaUrl).host;
    expect(rig.refusedHosts, isNotEmpty);
    expect(rig.refusedHosts, everyElement(cinemeta));
  });

  test('a synthetic Nuvio scraper that answers no link passes with links not '
      'expected, its sources counting nothing', () async {
    final rig = await OfflineRig.open();
    final nuvio = SyntheticNuvio.serve(rig.server, count: 1);
    // The scraper's JSON, as the site answers it: no stream at all. Its
    // code maps what it gets, so the run ends empty, as the template's does.
    rig.server.route(
      '/synthetic/nuvio/streams',
      (request) => answerJson(request, {'streams': <Object>[]}),
    );

    final row = await nuvioRow(
      rig.container,
      name: 'synthetic',
      manifestUrl: nuvio.manifestUrl,
      scraper: nuvio.scrapers.single,
      request: _movie,
      linksExpected: false,
    );

    _expectPassed(row);
    expect(
      row.results[CompatCheck.sources],
      isA<CompatPassed>().having((r) => r.count, 'count', isNull),
      reason: 'the run found no link, so it counted none (Ruling 2K-38)',
    );
    final line = jsonDecode(row.line.substring('COMPAT '.length)) as Map;
    expect((line['sources']! as Map).keys, ['ms']);
    expect(rig.refusedHosts, isEmpty);
  });

  test("a Stremio row whose add-on gives no meta for its own title fails at "
      'open, though another add-on answers it', () async {
    final rig = await OfflineRig.open();
    final stremio = SyntheticStremio.serve(
      rig.server,
      count: 1,
      query: _stremioQuery,
    );
    final addon = stremio.addons.single;
    // The add-on lists its film, but has no meta for it.
    rig.server.route(_pathOf(addon, 'meta', 'synthetic0:0'), _absent);
    // Another add-on, installed first, that claims the film's id and answers
    // its meta: the runtime asks it next.
    final site = 'http://${rig.server.base.host}:${rig.server.base.port}';
    final other = '$site/other/stremio/manifest.json';
    rig.server
      ..route(
        '/other/stremio/manifest.json',
        (request) => answerJson(request, {
          'id': 'test.skystream.other',
          'name': 'Other',
          'version': '1.0.0',
          'resources': ['meta'],
          'types': ['movie'],
          'idPrefixes': ['synthetic0:'],
          'catalogs': <Object>[],
        }),
      )
      ..route(
        _pathOf(other, 'meta', 'synthetic0:0'),
        (request) => answerJson(request, {
          'meta': {
            'id': 'synthetic0:0',
            'type': 'movie',
            'name': 'Synthetic film 0',
          },
        }),
      );
    await rig.container
        .read(stremioAddonCatalogProvider)
        .addRepository(other, scope: CallScope());

    final row = await stremioRow(
      rig.container,
      name: 'synthetic',
      addonUrl: addon,
      query: _stremioQuery,
      type: 'movie',
    );

    printOnFailure(row.line);
    expect(row.outcome, CompatOutcome.failed);
    expect(row.results[CompatCheck.search], isA<CompatPassed>());
    expect(
      row.results[CompatCheck.open],
      isA<CompatFailed>().having(
        (r) => r.reason,
        'reason',
        'the add-on gave no meta',
      ),
    );
    expect(
      row.results[CompatCheck.sources],
      isA<CompatSkipped>().having((r) => r.reason, 'reason', 'after open'),
    );
    expect(
      rig.server.requests.map((request) => request.path),
      contains(_pathOf(other, 'meta', 'synthetic0:0')),
      reason: 'the other add-on was asked, and answered the meta',
    );
    expect(rig.refusedHosts, isEmpty);
  });

  test("a driver's failure fails its check with the failure's type, never its "
      'text: a search, a stream, a scraper that throws and one whose code is '
      'gone', () async {
    final rig = await OfflineRig.open();
    final stremio = SyntheticStremio.serve(
      rig.server,
      count: 2,
      query: _stremioQuery,
    );
    final [searchFails, streamFails] = stremio.addons;
    rig.server
      ..route(
        _pathOf(searchFails, 'catalog', 'search', {'search': _stremioQuery}),
        _fails,
      )
      ..route(_pathOf(streamFails, 'stream', 'synthetic1:0'), _fails);
    // A failure whose text holds an address, and its key.
    final throws = _serveScraper(
      rig,
      'failing/throws',
      'throws',
      code: '''
module.exports = {
  getStreams: async function () {
    throw new Error('no stream at http://key@addon.invalid/secret');
  }
};
''',
    );
    final gone = _serveScraper(rig, 'failing/gone', 'gone');

    final searched = await stremioRow(
      rig.container,
      name: 'search fails',
      addonUrl: searchFails,
      query: _stremioQuery,
      type: 'movie',
    );
    final streamed = await stremioRow(
      rig.container,
      name: 'stream fails',
      addonUrl: streamFails,
      query: _stremioQuery,
      type: 'movie',
    );
    final thrown = await nuvioRow(
      rig.container,
      name: 'throws',
      manifestUrl: throws,
      scraper: 'throws',
      request: _movie,
      linksExpected: true,
    );
    final missing = await nuvioRow(
      rig.container,
      name: 'gone',
      manifestUrl: gone,
      scraper: 'gone',
      request: _movie,
      linksExpected: true,
    );

    _expectFailedByType(searched, CompatCheck.search);
    _expectFailedByType(streamed, CompatCheck.sources);
    expect(streamed.results[CompatCheck.open], isA<CompatPassed>());
    _expectFailedByType(thrown, CompatCheck.sources);
    expect(
      thrown.results[CompatCheck.load],
      isA<CompatPassed>(),
      reason: 'it ran, and failed in its run',
    );
    _expectFailedByType(missing, CompatCheck.load);
    expect(
      missing.results[CompatCheck.sources],
      isA<CompatSkipped>().having((r) => r.reason, 'reason', 'after load'),
      reason: 'its code never came, so its run never started',
    );
    for (final row in [searched, streamed, thrown, missing]) {
      expect(row.line, isNot(contains(rig.server.base.host)), reason: row.line);
      expect(row.line, isNot(contains('addon.invalid')), reason: row.line);
      expect(row.line, isNot(contains('secret')), reason: row.line);
    }
    expect(rig.refusedHosts, isEmpty);
  });

  test('a SkyStream row opens the first title holding its pick, in any case, '
      "skipping one with no name and one that doesn't hold it", () async {
    final rig = await OfflineRig.open();
    final sky = SyntheticSkyStream.serve(
      rig.server,
      batches: const [SkyStreamBatch(count: 1)],
    );
    // Its search answers a title with no name, then one that doesn't hold
    // the pick, then the pick (Ruling 2K-40). Only the pick's address loads:
    // the site answers the others' with a 404, which fails their load.
    rig.server.route(
      '/api/search',
      (request) => answerJson(request, {
        'results': [
          {'title': '', 'path': '/title/movie', 'type': 'movie'},
          {'title': 'Another film', 'path': '/title/movie', 'type': 'movie'},
          {
            'title': 'His Girl Friday (1940)',
            'path': '/title/series',
            'type': 'series',
          },
        ],
      }),
    );

    final row = await skyStreamRow(
      rig.container,
      name: 'synthetic',
      repositoryUrl: sky.repositoryUrl,
      plugin: sky.plugin(0),
      query: 'friday',
      pick: 'HIS GIRL friday',
    );

    _expectPassed(row);
    expect(
      _countsOf(row)[CompatCheck.search],
      2,
      reason: 'the two titles with a name and an address',
    );
    final asked = [for (final request in rig.server.requests) request.path];
    expect(asked, contains('/title/series'), reason: 'the pick was opened');
    expect(asked, isNot(contains('/title/movie')), reason: 'no other was');
    expect(rig.refusedHosts, isEmpty);
  });
}
