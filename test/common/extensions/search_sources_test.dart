// Plan 2J (Task 2J-6): SearchSources, the seam over the runtimes that the
// search fan-out reads, over the root's real runtime rigs. Plan 3G (Task
// 3G-3, Ruling 3G-4): each hit's type and year, from its item's own fields
// (R3-5), and the priority a search hands its runtime. Plan 3G (Task 3G-4,
// Rulings 3G-5 and 3G-22): TMDB's search for Nuvio's section, over TMDB's
// client on sky_net's HTTP client whose network is a scripted adapter, with
// a made-up key that no case prints.
//
// - SkyStream's own template and synthetic packages, registered from their
//   scripts on a real pool: their search runs in a worker isolate on the host
//   QuickJS library (LIBQUICKJSC_TEST_PATH, which tool/check.sh sets).
// - A CloudStream plugin on the real runtime over a FakeCs3Engine.
// - A Stremio add-on whose address holds a key (Review Focus 5), on the real
//   runtime over a fake HTTP port: its hits name it by its ref alone.
// - A scheduler of the app's own kind that notes each call's lane and
//   priority (RecordingScheduler), and the search fakes that the fan-out's
//   and the screen's tests share (test/support/search_fakes.dart).
//
// Every other address is synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:dio/dio.dart' show Dio, DioExceptionType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionDataStore,
        ExtensionIds,
        MetadataCancelled,
        TmdbClient,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRateLimited,
        TmdbRefused,
        TmdbUnreadable,
        skipClearanceExtra;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/search_sources.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/search/search_title_filter.dart'
    show keptTitles;

import '../../app/support/test_cloudstream.dart';
import '../../app/support/test_js_pool.dart';
import '../../support/fake_cs3_engine.dart';
import '../../support/fake_extension_http.dart';
import '../../support/recording_clearance_hook.dart';
import '../../support/recording_scheduler.dart';
import '../../support/search_fakes.dart'
    show FakeSearchSources, csEntry, skyEntry;

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// An add-on whose address holds the person's key (Review Focus 5).
const _keyed = 'https://h.test/k3y/manifest.json';

/// A container over the device facts and [overrides], disposed after the
/// test.
ProviderContainer _container(List<Override> overrides) {
  final container = ProviderContainer(
    overrides: [deviceFactsProvider.overrideWithValue(_phone), ...overrides],
  );
  addTearDown(container.dispose);
  return container;
}

/// A container whose SkyStream runtime is `testSkyStreamRuntime`'s, on a real
/// pool (`testJsPool`) whose plugins' storage is over the test's database: a
/// slot reads its preferences from it as it opens. With [overrides] besides.
ProviderContainer _skyStreamContainer([List<Override> overrides = const []]) {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final container = _container([
    jsPoolProvider.overrideWith(
      (ref) => testJsPool(ref, data: ExtensionDataStore(db)),
    ),
    skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
    ...overrides,
  ]);
  // The runtime and the pool close before the database does, so their
  // worker stops first.
  addTearDown(() async {
    await container.read(skyStreamRuntimeProvider).close();
    await container.read(jsPoolProvider).close();
  });
  return container;
}

/// A container whose Stremio runtime is a real one over [http].
ProviderContainer _stremioContainer(FakeExtensionHttp http) => _container([
  stremioRuntimeProvider.overrideWith((ref) {
    final runtime = StremioRuntime(
      scheduler: ref.read(extensionSchedulerProvider),
      http: http,
      clearance: const AppClearanceAccess(),
      ramClass: ref.read(deviceFactsProvider).ramClass,
    );
    ref.onDispose(() => unawaited(runtime.close()));
    return runtime;
  }),
]);

/// A registered add-on at [url] with a catalog that takes a search.
StremioAddon _searchable(String url) => StremioAddon(
  id: ExtensionIds.stremio(url),
  manifestUrl: StremioAddress.normalize(url),
  manifest: StremioManifest.parse({
    'id': 'test.${Uri.parse(url).host}',
    'name': 'Add-on',
    'version': '1.0.0',
    'resources': ['catalog'],
    'types': ['movie'],
    'catalogs': [
      {
        'type': 'movie',
        'id': 'search',
        'name': 'Search',
        'extra': [
          {'name': 'search', 'isRequired': true},
        ],
      },
    ],
  }),
);

/// The address [url]'s search catalog is asked [query] at.
Uri _searchedAt(String url, String query) => StremioAddress.resourceUrl(
  url,
  resource: 'catalog',
  type: 'movie',
  id: 'search',
  extra: {'search': query},
);

/// A catalog answer of one film, `tt1`, named [name], with a poster.
String _oneFilm(String name) => jsonEncode({
  'metas': [
    {
      'id': 'tt1',
      'type': 'movie',
      'name': name,
      'poster': 'https://img.test/dune.jpg',
    },
  ],
});

/// Registers [entry]'s package on [container]'s SkyStream runtime: one base
/// provider, whose search answers [items] whatever the query.
Future<void> _registerSearching(
  ProviderContainer container,
  SearchableProvider entry,
  List<Map<String, Object?>> items,
) => container
    .read(skyStreamRuntimeProvider)
    .register(
      SkyStreamPluginSource(
        packageName: entry.plugin.id,
        version: 1,
        manifest: {
          'packageName': entry.plugin.id,
          'name': entry.name,
          'baseUrl': 'https://site.test',
        },
        script:
            '''
function search(query, cb) {
  cb({ success: true, data: ${jsonEncode(items)} });
}
''',
      ),
    );

/// The CloudStream runtime of the root's rig, which starts its engine from
/// the [FakeCs3Engine] made before it.
Override _cloudStreamRig() => cloudStreamRuntimeProvider.overrideWith(
  (ref) => testCloudStreamRuntime(
    ref,
    startEngine: () =>
        Cs3Client.start(dataDir: '/data/support/extensions/cloudstream/engine'),
  ),
);

/// Alpha's one provider, as the searchable-providers view lists it.
final _alpha = csEntry('Alpha', provider: 'Alpha');

/// Registers [_alpha]'s plugin on [container]'s CloudStream runtime.
void _registerAlpha(ProviderContainer container) => container
    .read(cloudStreamRuntimeProvider)
    .register(
      CloudStreamPluginSource(
        id: _alpha.plugin,
        name: 'Alpha',
        version: '1',
        repositoryUrl: 'https://repo.test/plugins.json',
        filePath: '/data/support/extensions/cloudstream/plugins/Alpha.cs3',
        providers: const [CloudStreamProviderInfo(name: 'Alpha')],
      ),
    );

/// Answers the search [engine] was asked [index]th, once it is, with [items],
/// and gives what [search] answers.
Future<ProviderAnswer> _answered(
  FakeCs3Engine engine,
  Future<ProviderAnswer> search, {
  int index = 0,
  List<Map<String, Object?>> items = const [],
}) async {
  await engine.until(() => engine.requestsOf('search').length > index);
  engine.requestsOf('search')[index].answer({'items': items, 'hasNext': false});
  return search;
}

/// Each of [answer]'s titles made a hit, in its order.
List<SearchHit> _hitsOf(ProviderAnswer answer) => [
  for (var i = 0; i < answer.titles.length; i++) answer.hitAt(i),
];

/// A made-up TMDB key. No real key reaches a test, and no case prints one:
/// each compares it as a truth value.
const _tmdbKey = 'made-up-3g4-key-0451';

/// TMDB's API host: the one host a search of TMDB asks.
const _tmdbHost = 'api.themoviedb.org';

/// TMDB's client on sky_net's HTTP client, the app's kind, whose network is
/// a scripted adapter and whose clearance only notes each request: its key
/// [key], read at each call, and its log's lines. [override] puts it under
/// `tmdbClientProvider`.
final class _Tmdb {
  String key = _tmdbKey;
  final adapter = ScriptedAdapter();
  final hook = RecordingClearanceHook();

  /// Each line the client logged, in order.
  final log = <String>[];

  /// How many times `tmdbClientProvider` built: once until it is built
  /// again.
  int builds = 0;

  late final Dio _dio = createSkyDio(const SkyHttpConfig(), clearance: hook)
    ..httpClientAdapter = adapter;
  late final TmdbClient client = TmdbClient(
    dio: () => _dio,
    apiKey: () => key,
    log: (level, line) => log.add(line),
  );

  /// `tmdbClientProvider` giving [client], counting its builds.
  Override get override => tmdbClientProvider.overrideWith((ref) {
    builds++;
    return client;
  });

  /// Queues [body] as a 200.
  void answer(Object body) => adapter.enqueue(ScriptedAnswer.json(body));

  /// Queues an answer of [code] with TMDB's error body.
  void status(int code, {Map<String, List<String>> headers = const {}}) =>
      adapter.enqueue(
        ScriptedAnswer.json(
          {
            'status_code': 0,
            'status_message': 'A made-up failure.',
            'success': false,
          },
          status: code,
          headers: headers,
        ),
      );

  /// Queues a failed connection for a send and both of sky_net's retries.
  void offline() {
    for (var n = 0; n < 3; n++) {
      adapter.enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
    }
  }
}

/// TMDB's search result [i]: a film when [i] is odd, else a series; released
/// `<2000 + i>-05-01` unless [i] is a multiple of 3, when it is undated, by
/// turns with no date, an empty one, a year alone or a day its month lacks;
/// with a poster unless [i] is a multiple of 5. Its title never holds "dune".
Map<String, Object?> _tmdbResult(int i) {
  final film = i.isOdd;
  final date = i % 3 != 0
      ? '${2000 + i}-05-01'
      : switch (i ~/ 3 % 4) {
          0 => null,
          1 => '',
          2 => '${2000 + i}',
          _ => '${2000 + i}-02-30',
        };
  return {
    'id': i,
    'media_type': film ? 'movie' : 'tv',
    (film ? 'title' : 'name'): film ? 'Film $i' : 'Series $i',
    (film ? 'release_date' : 'first_air_date'): ?date,
    if (i % 5 != 0) 'poster_path': '/poster-$i.jpg',
  };
}

/// What searchTmdb makes of [_tmdbResult]'s dated result [i].
SearchHit _tmdbHit(int i) {
  final film = i.isOdd;
  final title = film ? 'Film $i' : 'Series $i';
  return SearchHit(
    title: title,
    target: TmdbTitle(film ? TmdbKind.movie : TmdbKind.tv, i, name: title),
    posterUrl: i % 5 == 0
        ? null
        : 'https://image.tmdb.org/t/p/w500/poster-$i.jpg',
    type: film ? MultimediaContentType.movie : MultimediaContentType.series,
    year: 2000 + i,
  );
}

/// A page of TMDB's search of [results], as TMDB answers one.
Map<String, Object?> _tmdbPage(List<Map<String, Object?>> results) => {
  'page': 1,
  'results': results,
  'total_pages': 1,
  'total_results': results.length,
};

/// A Nuvio repository of the test's.
const _nuvioRepository = 'https://nuvio.test/manifest.json';

/// [_nuvioRepository]'s manifest: one scraper, active on the rig's platform.
final _nuvioManifest = NuvioManifest.parse({
  'name': 'Repo',
  'version': '1.0.0',
  'scrapers': [
    {'id': 's1', 'name': 'S1', 'version': '1.0.0', 'filename': 's1.js'},
  ],
}, repositoryUrl: _nuvioRepository)!;

/// What [search] fails with, or null should it answer: a future that never
/// fails, so a failure that comes while the case waits on something else is
/// kept, never unhandled.
Future<Object?> _failureOf(Future<Object?> search) =>
    search.then<Object?>((_) => null, onError: (Object error) => error);

/// Waits, in real time, until [done], 5 s at most.
Future<void> _until(bool Function() done) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > const Duration(seconds: 5)) fail('it never came');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

void main() {
  test("the template, registered on a real pool from its script, answers two "
      "titles, whose hits' targets name its plugin", () async {
    final container = _skyStreamContainer();
    final source = (await SkyStreamPluginSource.read(
      Directory('assets/plugins'),
    ))!;
    expect(source.script, isNotNull, reason: 'registered from its script');
    await container.read(skyStreamRuntimeProvider).register(source);
    final plugin = ExtensionId(ExtensionSystem.skystream, source.packageName);

    final answer = await container
        .read(searchSourcesProvider)
        .search(
          SearchableProvider(
            id: plugin.key,
            system: ExtensionSystem.skystream,
            plugin: plugin,
            name: 'template',
            state: SearchableState.ready,
          ),
          'example',
          scope: CallScope(),
        );

    expect(answer.titles, [
      'Example Movie (Search Result)',
      'Example Series (Search Result)',
    ]);
    final base = source.manifest['baseUrl']! as String;
    final hits = [
      for (var i = 0; i < answer.titles.length; i++) answer.hitAt(i),
    ];
    expect(hits.map((hit) => hit.target), [
      ProviderTitle(
        plugin,
        '$base/movie',
        name: 'Example Movie (Search Result)',
      ),
      ProviderTitle(
        plugin,
        '$base/series',
        name: 'Example Series (Search Result)',
      ),
    ]);
    expect(hits.map((hit) => hit.title), answer.titles);
    for (final hit in hits) {
      expect(hit.posterUrl, contains('?text=Search+'));
      expect(hit.posterHeaders, {'Referer': base});
    }
  });

  test("a SkyStream sub-provider's hits name its plugin and its sub-provider; "
      'one its runtime does not serve fails cancelled', () async {
    final container = _skyStreamContainer();
    const packageName = 'com.test.subs';
    await container
        .read(skyStreamRuntimeProvider)
        .register(
          SkyStreamPluginSource(
            packageName: packageName,
            version: 1,
            manifest: const {
              'packageName': packageName,
              'name': 'Subs',
              'baseUrl': 'https://site.test',
              'providers': [
                {'id': 'one', 'name': 'One'},
                {'id': 'two', 'name': 'Two'},
              ],
            },
            script: '''
function search(query, cb) {
  cb({ success: true, data: [{
    title: manifest.providerId + ': ' + query,
    url: 'https://site.test/' + manifest.providerId,
    posterUrl: ''
  }] });
}
''',
          ),
        );
    const plugin = ExtensionId(ExtensionSystem.skystream, packageName);
    SearchableProvider sub(String id) => SearchableProvider(
      id: '${plugin.key}::$id',
      system: ExtensionSystem.skystream,
      plugin: plugin,
      provider: id,
      name: id,
      state: SearchableState.ready,
    );
    final sources = container.read(searchSourcesProvider);

    final answer = await sources.search(sub('two'), 'dune', scope: CallScope());
    expect(answer.titles, ['two: dune']);
    final hit = answer.hitAt(0);
    expect(
      hit.target,
      const ProviderTitle(
        plugin,
        'https://site.test/two',
        provider: 'two',
        name: 'two: dune',
      ),
    );
    // A blank poster is none.
    expect(hit.posterUrl, isNull);
    expect(hit.posterHeaders, isNull);

    await expectLater(
      sources.search(sub('three'), 'dune', scope: CallScope()),
      throwsA(isA<ExtensionCancelled>()),
    );
  });

  test(
    "a CloudStream answer's hits name its plugin and its provider",
    () async {
      final engine = FakeCs3Engine()..held.add('search');
      addTearDown(engine.close);
      final container = _container([_cloudStreamRig()]);
      _registerAlpha(container);

      final answered = await _answered(
        engine,
        container
            .read(searchSourcesProvider)
            .search(_alpha, 'dune', scope: CallScope()),
        items: [
          {
            'name': 'Dune',
            'url': 'https://alpha.test/dune',
            'posterUrl': 'https://img.test/dune.jpg',
            'posterHeaders': {'Referer': 'https://alpha.test'},
          },
          {'name': 'Dune: Part Two', 'url': 'https://alpha.test/dune-2'},
        ],
      );
      final asked = engine.requestsOf('search').single;
      expect(asked.params['provider'], 'Alpha');
      expect(asked.params['query'], 'dune');
      expect(answered.titles, ['Dune', 'Dune: Part Two']);
      final first = answered.hitAt(0);
      expect(
        first.target,
        ProviderTitle(
          _alpha.plugin,
          'https://alpha.test/dune',
          provider: 'Alpha',
          name: 'Dune',
        ),
      );
      expect(first.posterUrl, 'https://img.test/dune.jpg');
      expect(first.posterHeaders, {'Referer': 'https://alpha.test'});
      // A blank poster is none.
      expect(answered.hitAt(1).posterUrl, isNull);
      expect(answered.hitAt(1).posterHeaders, isNull);
    },
  );

  test('a Stremio hit names its add-on by ref alone', () async {
    final http = FakeExtensionHttp();
    final container = _stremioContainer(http);
    final addon = ExtensionIds.stremio(_keyed);
    // Another add-on that can search, which a search narrowed to the keyed
    // one asks nothing.
    container.read(stremioRuntimeProvider).setAddons([
      _searchable(_keyed),
      _searchable('https://other.test/manifest.json'),
    ]);
    http.answer(_searchedAt(_keyed, 'dune'), _oneFilm('Dune'));
    final sources = container.read(searchSourcesProvider);
    expect(sources.stremioCatalogs({addon}), [addon]);

    final results = await sources
        .searchStremio(
          'dune',
          addons: {addon},
          scope: CallScope(),
          pacer: FanOutPacer(container.read(extensionSchedulerProvider)),
        )
        .toList();
    expect(http.requests, hasLength(1), reason: 'narrowed to its add-on');
    final batch = (results.single as CallValue<StremioSearchBatch>).value;
    final hit = sources.stremioHits(batch).single;

    expect(hit.title, 'Dune');
    expect(hit.posterUrl, 'https://img.test/dune.jpg');
    expect(hit.posterHeaders, isNull);
    final target = hit.target as StremioTitle;
    expect(target.addonRef, stremioAddonRef(addon));
    expect(
      target,
      StremioTitle(
        'movie',
        'tt1',
        addonRef: stremioAddonRef(addon),
        name: 'Dune',
      ),
    );
    for (final text in [...target.toQuery().values, '$target', '$hit']) {
      expect(text, isNot(contains('k3y')));
      expect(text, isNot(contains('h.test')));
    }
  });

  // Ruling 2J-44 (3): without its pacer, Stremio's search asks every catalog
  // at once on the http lane.
  test("searchStremio hands its pacer to Stremio's search: while the pacer is "
      'paused, no catalog is asked', () async {
    final http = FakeExtensionHttp();
    final container = _stremioContainer(http);
    const url = 'https://one.test/manifest.json';
    final addon = ExtensionIds.stremio(url);
    container.read(stremioRuntimeProvider).setAddons([_searchable(url)]);
    http.answer(_searchedAt(url, 'dune'), _oneFilm('Dune'));
    final pacer = FanOutPacer(container.read(extensionSchedulerProvider))
      ..pause();
    final results = <CallResult<StremioSearchBatch>>[];
    final done = Completer<void>();
    container
        .read(searchSourcesProvider)
        .searchStremio(
          'dune',
          addons: {addon},
          scope: CallScope(),
          pacer: pacer,
        )
        .listen(results.add, onDone: done.complete);
    await pumpEventQueue();
    expect(http.requests, isEmpty);
    expect(pacer.debugWaiting(ExtensionLane.http), 1);

    pacer.resume();
    await done.future;
    expect(http.requests.map((request) => request.url), [
      _searchedAt(url, 'dune'),
    ]);
    expect(results, hasLength(1));
    expect(pacer.debugInside(ExtensionLane.http), 0);
  });

  test('a Stremio batch gives at most 100 hits', () {
    final container = _container(const []);
    final addon = ExtensionIds.stremio('https://many.test/manifest.json');
    final hits = container
        .read(searchSourcesProvider)
        .stremioHits(
          StremioSearchBatch(
            addon: StremioAddon(id: addon, manifestUrl: addon.id),
            catalog: const StremioCatalog(
              type: 'movie',
              id: 'top',
              name: 'Top',
            ),
            place: 0,
            items: [
              for (var i = 0; i < 125; i++)
                StremioMetaPreview(
                  id: 'tt$i',
                  type: 'movie',
                  name: 'T$i',
                  poster: ' ',
                ),
            ],
          ),
        );
    expect(kSearchSectionMax, 100);
    expect(hits.map((hit) => hit.title), [for (var i = 0; i < 100; i++) 'T$i']);
    // A blank poster is none.
    expect(hits.map((hit) => hit.posterUrl).toSet(), {null});
  });

  test("a SkyStream item's type and year reach its hit, and other reads no "
      'type', () async {
    final container = _skyStreamContainer();
    final entry = skyEntry('com.test.kinds');
    await _registerSearching(container, entry, [
      {
        'title': 'Arcane',
        'url': 'https://site.test/arcane',
        'posterUrl': '',
        'type': 'series',
        'year': 2021,
      },
      {
        'title': 'Odd',
        'url': 'https://site.test/odd',
        'posterUrl': '',
        'type': 'other',
        'year': 1999,
      },
      {
        'title': 'Frieren',
        'url': 'https://site.test/frieren',
        'posterUrl': '',
        'type': 'anime',
      },
    ]);

    final answer = await container
        .read(searchSourcesProvider)
        .search(entry, 'any', scope: CallScope());

    expect(answer.titles, ['Arcane', 'Odd', 'Frieren']);
    expect(
      [for (final hit in _hitsOf(answer)) (hit.type, hit.year)],
      [
        (MultimediaContentType.series, 2021),
        // A type the cards have no word for is none.
        (null, 1999),
        // No year is none.
        (MultimediaContentType.anime, null),
      ],
    );
  });

  test("a CloudStream item's type and year reach its hit", () async {
    final engine = FakeCs3Engine()..held.add('search');
    addTearDown(engine.close);
    final container = _container([_cloudStreamRig()]);
    _registerAlpha(container);

    final answer = await _answered(
      engine,
      container
          .read(searchSourcesProvider)
          .search(_alpha, 'any', scope: CallScope()),
      items: [
        {
          'name': 'Arcane',
          'url': 'https://alpha.test/arcane',
          'type': 'TvSeries',
          'year': 2021,
        },
        {'name': 'News', 'url': 'https://alpha.test/news', 'type': 'Live'},
      ],
    );

    expect(answer.titles, ['Arcane', 'News']);
    expect(
      [for (final hit in _hitsOf(answer)) (hit.type, hit.year)],
      [
        (MultimediaContentType.series, 2021),
        (MultimediaContentType.livestream, null),
      ],
    );
  });

  test("a Stremio preview's movie, series and anime read as theirs, tv and "
      'channel as livestream, any other as none, and its year from '
      'yearField, else releaseInfo', () {
    final container = _container(const []);
    final addon = ExtensionIds.stremio('https://kinds.test/manifest.json');
    final hits = container
        .read(searchSourcesProvider)
        .stremioHits(
          StremioSearchBatch(
            addon: StremioAddon(id: addon, manifestUrl: addon.id),
            catalog: const StremioCatalog(
              type: 'movie',
              id: 'search',
              name: 'Search',
            ),
            place: 0,
            items: const [
              // Its year field before its release's.
              StremioMetaPreview(
                id: 'tt1',
                type: 'movie',
                name: 'Film',
                yearField: 1999,
                releaseInfo: '2004',
              ),
              StremioMetaPreview(
                id: 'tt2',
                type: 'series',
                name: 'Show',
                releaseInfo: '2005–2013',
              ),
              StremioMetaPreview(
                id: 'tt3',
                type: 'anime',
                name: 'Anime',
                yearField: 2023,
              ),
              StremioMetaPreview(id: 'tt4', type: 'tv', name: 'TV'),
              StremioMetaPreview(
                id: 'tt5',
                type: 'channel',
                name: 'Channel',
                releaseInfo: '2010',
              ),
              StremioMetaPreview(
                id: 'tt6',
                type: 'other',
                name: 'Other',
                yearField: 2015,
              ),
            ],
          ),
        );

    expect(
      [for (final hit in hits) (hit.type, hit.year)],
      [
        (MultimediaContentType.movie, 1999),
        (MultimediaContentType.series, 2005),
        (MultimediaContentType.anime, 2023),
        (MultimediaContentType.livestream, null),
        (MultimediaContentType.livestream, 2010),
        (null, 2015),
      ],
    );
  });

  test('two hits differing only in type or year are unequal, and share no '
      'hash', () {
    const target = ProviderTitle(
      ExtensionId(ExtensionSystem.skystream, 'com.test.equal'),
      'https://site.test/dune',
      name: 'Dune',
    );
    SearchHit hit({MultimediaContentType? type, int? year}) =>
        SearchHit(title: 'Dune', target: target, type: type, year: year);

    final dune = hit(type: MultimediaContentType.movie, year: 2021);
    final same = hit(type: MultimediaContentType.movie, year: 2021);
    expect(dune, same);
    expect(dune.hashCode, same.hashCode);
    for (final other in [
      hit(type: MultimediaContentType.series, year: 2021),
      hit(year: 2021),
      hit(type: MultimediaContentType.movie, year: 2024),
      hit(type: MultimediaContentType.movie),
    ]) {
      expect(dune, isNot(other));
      // Ruling 3G-36: the type and the year are in the hash too, so a set or
      // a map keyed by hits keeps them apart without a collision.
      expect(dune.hashCode, isNot(other.hashCode), reason: '$other');
    }
  });

  test('search hands its priority to the runtime: onScreen by default, '
      'background when asked', () async {
    final scheduler = RecordingScheduler.sizedFor(_phone);
    addTearDown(scheduler.close);
    final engine = FakeCs3Engine()..held.add('search');
    addTearDown(engine.close);
    final container = _skyStreamContainer([
      extensionSchedulerProvider.overrideWithValue(scheduler),
      _cloudStreamRig(),
    ]);
    final sky = skyEntry('com.test.priority');
    await _registerSearching(container, sky, [
      {'title': 'Dune', 'url': 'https://site.test/dune', 'posterUrl': ''},
    ]);
    _registerAlpha(container);
    final sources = container.read(searchSourcesProvider);

    await sources.search(sky, 'dune', scope: CallScope());
    await sources.search(
      sky,
      'dune',
      scope: CallScope(),
      priority: CallPriority.background,
    );
    await _answered(engine, sources.search(_alpha, 'dune', scope: CallScope()));
    await _answered(
      engine,
      sources.search(
        _alpha,
        'dune',
        scope: CallScope(),
        priority: CallPriority.background,
      ),
      index: 1,
    );

    // Each search one call of its runtime's own, at the priority asked.
    expect(scheduler.calls, [
      (ExtensionLane.js, CallPriority.onScreen),
      (ExtensionLane.js, CallPriority.background),
      (ExtensionLane.cloudstream, CallPriority.onScreen),
      (ExtensionLane.cloudstream, CallPriority.background),
    ]);

    // The fake that stands for these sources in the fan-out's and the
    // screen's tests records each search's priority as it was asked.
    final fake = FakeSearchSources();
    unawaited(fake.search(sky, 'dune', scope: CallScope()));
    unawaited(
      fake.search(
        sky,
        'dune',
        scope: CallScope(),
        priority: CallPriority.background,
      ),
    );
    expect(
      [for (final search in fake.searches) search.priority],
      [CallPriority.onScreen, CallPriority.background],
    );
  });

  // Ruling 3G-5: Nuvio's section is TMDB's multi-search, as v2's was.
  test("searchTmdb asks TMDB's search, page 1, drops undated titles, keeps "
      'every dated one unjudged by the title words, at most 100, each a '
      'TmdbTitle with its type and year', () async {
    final tmdb = _Tmdb();
    final sources = _container([tmdb.override]).read(searchSourcesProvider);
    // 156 results, films and series by turns: 52 undated, 104 dated.
    tmdb.answer(_tmdbPage([for (var i = 1; i <= 156; i++) _tmdbResult(i)]));

    final hits = await sources.searchTmdb('dune', scope: CallScope());

    final dated = [
      for (var i = 1; i <= 156; i++)
        if (i % 3 != 0) i,
    ];
    expect(dated.length, greaterThan(kSearchSectionMax));
    expect(hits, [for (final i in dated.take(kSearchSectionMax)) _tmdbHit(i)]);
    // The title words would keep none of them.
    expect(keptTitles('dune', [for (final hit in hits) hit.title]), isEmpty);

    // One request: TMDB's multi-search, page 1, in en-US, the key its
    // api_key.
    final call = tmdb.adapter.calls.single;
    expect(call.method, 'GET');
    expect(call.uri.host, _tmdbHost);
    expect(call.uri.path, '/3/search/multi');
    final query = Map.of(call.uri.queryParameters);
    expect(query.remove('api_key') == _tmdbKey, isTrue, reason: 'the key');
    expect(query, {
      'query': 'dune',
      'page': '1',
      'language': 'en-US',
      'include_adult': 'false',
    });

    // The fake that stands for these sources in the fan-out's and the
    // screen's tests: its key reads set unless a test says otherwise, and it
    // records each TMDB search, answering what its test gives.
    final fake = FakeSearchSources();
    expect(fake.canSearchTmdb, isTrue);
    final scope = CallScope();
    final asked = fake.searchTmdb('dune', scope: scope);
    expect(
      [for (final search in fake.tmdb) (search.query, search.scope)],
      [('dune', scope)],
    );
    fake.tmdb.single.answer(['Dune']);
    expect(await asked, const [
      SearchHit(
        title: 'Dune',
        target: TmdbTitle(TmdbKind.movie, 1, name: 'Dune'),
        type: MultimediaContentType.movie,
        year: 2024,
      ),
    ]);
  });

  test("searchTmdb's request is cancelled with its scope", () async {
    final tmdb = _Tmdb();
    final sources = _container([tmdb.override]).read(searchSourcesProvider);

    // In flight: the scope's cancel reaches the request, and the search
    // fails MetadataCancelled.
    tmdb.adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
    final scope = CallScope();
    final inFlight = sources.searchTmdb('dune', scope: scope);
    await _until(() => tmdb.adapter.calls.length == 1);
    scope.cancel();
    // The cancel reaches the request, seen before the search's end is
    // awaited: a request not tied to its scope fails here, by an assertion,
    // not by the test's timeout (the 3G-4 review's M3). The search's failure
    // is kept meanwhile, and read once the cancel is seen.
    final failed = _failureOf(inFlight);
    await _until(() => tmdb.adapter.cancels == 1);
    expect(await failed, isA<MetadataCancelled>());

    // A scope cancelled before: nothing is sent.
    await expectLater(
      sources.searchTmdb('dune', scope: CallScope()..cancel()),
      throwsA(isA<MetadataCancelled>()),
    );
    await pumpEventQueue();
    expect(tmdb.adapter.calls, hasLength(1));

    // A search that ends keeps nothing on its scope.
    tmdb.answer(_tmdbPage([_tmdbResult(1)]));
    final ended = CallScope();
    expect(await sources.searchTmdb('dune', scope: ended), [_tmdbHit(1)]);
    expect(ended.debugChildCount, 0);

    // Under a child of the query's scope, as Nuvio's own is: the query's
    // cancel reaches it.
    tmdb.adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
    final query = CallScope();
    final underChild = sources.searchTmdb(
      'dune',
      scope: CallScope(parent: query),
    );
    await _until(() => tmdb.adapter.calls.length == 3);
    query.cancel();
    final childFailed = _failureOf(underChild);
    await _until(() => tmdb.adapter.cancels == 2);
    expect(await childFailed, isA<MetadataCancelled>());
  });

  test('searchTmdb under a scope already cancelled fails MetadataCancelled '
      "before it reads TMDB's client, even a client that can't be built "
      "(3G-4's review, M8)", () async {
    var reads = 0;
    final sources = _container([
      tmdbClientProvider.overrideWith((ref) {
        reads++;
        throw StateError('no client');
      }),
    ]).read(searchSourcesProvider);
    await expectLater(
      sources.searchTmdb('dune', scope: CallScope()..cancel()),
      throwsA(isA<MetadataCancelled>()),
    );
    expect(reads, 0, reason: "the client isn't read");
  });

  // Ruling 3G-22, its hosts: TMDB's API alone, through 3A's client, and
  // Nuvio's scrapers never asked by a search.
  test("searchTmdb asks TMDB's API host alone with the clearance skipped, "
      'and no Nuvio scraper', () async {
    final scheduler = RecordingScheduler.sizedFor(_phone);
    addTearDown(scheduler.close);
    final http = FakeExtensionHttp();
    final tmdb = _Tmdb();
    final container = _container([
      extensionSchedulerProvider.overrideWithValue(scheduler),
      jsPoolProvider.overrideWith(testJsPool),
      nuvioRuntimeProvider.overrideWith(
        (ref) => testNuvioRuntime(ref, http: http),
      ),
      tmdb.override,
    ]);
    addTearDown(() async {
      await container.read(nuvioRuntimeProvider).close();
      await container.read(jsPoolProvider).close();
    });
    // Nuvio's section is listed while a scraper is active: one is.
    final nuvio = container.read(nuvioRuntimeProvider)
      ..setRepositories([
        NuvioRepository(
          manifestUrl: _nuvioRepository,
          manifest: _nuvioManifest,
        ),
      ]);
    expect(nuvio.activeScrapers, hasLength(1));
    final sources = container.read(searchSourcesProvider);

    // Whether it can search follows the key, read at each use, and sends
    // nothing; the client is read at each use too.
    expect(sources.canSearchTmdb, isTrue);
    tmdb.key = ' \t';
    expect(sources.canSearchTmdb, isFalse);
    tmdb.key = _tmdbKey;
    expect(sources.canSearchTmdb, isTrue);
    expect(tmdb.builds, 1);
    container.invalidate(tmdbClientProvider);
    expect(sources.canSearchTmdb, isTrue);
    expect(tmdb.builds, 2);
    await pumpEventQueue();
    expect(tmdb.adapter.calls, isEmpty);

    // Three searches: one answered, one empty, one refused.
    tmdb
      ..answer(_tmdbPage([_tmdbResult(1)]))
      ..answer(_tmdbPage(const []))
      ..status(401);
    expect(await sources.searchTmdb('dune', scope: CallScope()), [_tmdbHit(1)]);
    expect(await sources.searchTmdb('arrival', scope: CallScope()), isEmpty);
    await expectLater(
      sources.searchTmdb('heat', scope: CallScope()),
      throwsA(isA<TmdbRefused>()),
    );

    // Each asked TMDB's API host over https, and each skipped the
    // clearance: the opt-out on the request, as the clearance saw it.
    expect(tmdb.adapter.calls, hasLength(3));
    expect(tmdb.hook.extras, hasLength(3));
    for (final (index, call) in tmdb.adapter.calls.indexed) {
      expect(call.uri.scheme, 'https');
      expect(call.uri.host, _tmdbHost);
      for (final MapEntry(:key, :value) in skipClearanceExtra.entries) {
        expect(call.extra, containsPair(key, value));
        expect(tmdb.hook.extras[index], containsPair(key, value));
      }
    }
    // No Nuvio scraper was asked: nothing through its HTTP, and no call on
    // the scheduler, on any lane.
    expect(http.requests, isEmpty);
    expect(scheduler.calls, isEmpty);

    // A client that can't be read can't search.
    final unread = AppSearchSources(
      skyStream: () => throw StateError('no SkyStream runtime'),
      cloudStream: () => throw StateError('no CloudStream runtime'),
      stremio: () => throw StateError('no Stremio runtime'),
      tmdb: () => throw StateError('no TMDB client'),
    );
    expect(unread.canSearchTmdb, isFalse);
  });

  test("a TMDB failure's text holds neither the key nor the query", () async {
    const query = 'made-up query 3g4';
    final tmdb = _Tmdb();
    final sources = _container([tmdb.override]).read(searchSourcesProvider);
    final texts = <String>[];

    /// What the search of [query], under [scope], fails with, once [queue]
    /// has queued its answers: its text and its stack's kept.
    Future<Object> failureOf(void Function() queue, {CallScope? scope}) async {
      queue();
      try {
        await sources.searchTmdb(query, scope: scope ?? CallScope());
      } on Object catch (error, stack) {
        texts
          ..add('$error')
          ..add('$stack');
        return error;
      }
      fail('the search did not fail');
    }

    expect(await failureOf(() => tmdb.status(401)), isA<TmdbRefused>());
    expect(await failureOf(() => tmdb.status(404)), isA<TmdbNotFound>());
    expect(
      await failureOf(
        () => tmdb.status(
          429,
          headers: {
            'retry-after': ['60'],
          },
        ),
      ),
      isA<TmdbRateLimited>(),
    );
    expect(await failureOf(tmdb.offline), isA<TmdbOffline>());
    expect(
      await failureOf(() => tmdb.answer({'results': 'none'})),
      isA<TmdbUnreadable>(),
    );
    tmdb.key = '  ';
    expect(await failureOf(() {}), isA<TmdbNoKey>());
    tmdb.key = _tmdbKey;

    // A cancel, in flight.
    tmdb.adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
    final sent = tmdb.adapter.calls.length;
    final cancels = tmdb.adapter.cancels;
    final scope = CallScope();
    final cancelled = failureOf(() {}, scope: scope);
    await _until(() => tmdb.adapter.calls.length > sent);
    scope.cancel();
    // Seen reaching the request first, so a request not tied to its scope
    // fails by an assertion, not by the test's timeout (M3).
    await _until(() => tmdb.adapter.cancels > cancels);
    expect(await cancelled, isA<MetadataCancelled>());

    // Each failure but no key's and the cancel's logged its kind, once.
    expect(tmdb.log, hasLength(5));
    texts.addAll(tmdb.log);
    // Counted, never printed.
    expect(
      texts.where((text) => text.contains(_tmdbKey)).length,
      0,
      reason: 'texts holding the key',
    );
    expect(
      texts.where((text) => text.contains(query)).length,
      0,
      reason: 'texts holding the query',
    );
  });
}
