// search60's steps (integration_test/perf/support/search60_steps.dart; plan
// 2K, Task 2K-12 and its fix round; Rulings 2K-9, 2K-10, 2K-30 (M15), 2K-48
// and 2K-49), on the host: what a device run shows only by failing there, or
// by measuring the wrong thing.
// - One search prints its start before its submit, and its end only once the
//   Search tab's phase has settled (plan 3G, Task 3G-7: done, none, failed or
//   offline), the engine's line between, then its result, outside the
//   window: the settled view's sections and failures (Ruling 2K-48), TMDB's
//   section's status and hits, and the window's largest UI-isolate gap
//   (Ruling 3G-124). Its probe starts right after the start and stops right
//   before the end, and once when the search fails; the rig's stands in for
//   sky_test's MaxGapProbe with a fixed gap, but in the case that runs the
//   steps' own, where a stall inside the window shows in the gap. A
//   section still searching at the search's bound fails it, naming the
//   section's provider, and prints no end, so a late answer never lands in
//   the next search's window (Review Focus 4). Over the app's own controller,
//   a second search ends on its own done, never on the first's.
// - A search needs the Search tab showing, and fails at once without it.
// - The install waits for the view with it listened to: Riverpod pauses a
//   stream provider nothing listens to, so a view polled with `read` alone
//   never moves (Ruling 2J-56).
// - Off the low class the steps refuse to start, naming the copies' rule
//   (Review Focus 3).
// - The mix (Ruling 2K-9): offline, 20 copies; pinned, the five and 15, the
//   set's origin plain. SkyStream's 30 packages serve 48 sections.
// - Nuvio's section (plan 3G, Ruling 3G-23): the view's readiness counts
//   Nuvio's entry, TMDB's section, and a search's sections number at least
//   61, TMDB's among them. Its stand-in, as search60 starts it, answers the
//   mix's query with TMDB's first page, its posters on the poster server's
//   TMDB route (Ruling 3G-110).
// - The install drops the generator's caches once the 60 are in (M15).
// - The clean-up takes back every row through takeBack, stops the server,
//   and never throws.
//
// The four catalogs are the extension page's fakes, CloudStream's storing an
// address as its catalog does, https (Ruling 2K-49, M1). The Search tab's
// controller is a fake whose state the test sets, or the app's own over fake
// sources. CloudStream's runtime starts no engine, or one played by
// FakeCs3Engine. The view is a stream the test feeds. The server and the
// generators are real: a loopback TestHttpServer. The stores are the app's
// own, over a database in memory. Every address is the loopback server's, or
// a synthetic host.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:analyzer/dart/analysis/utilities.dart' show parseString;
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart' show RecursiveAstVisitor;
import 'package:cs3_engine/cs3_engine.dart' show Cs3Client, Cs3Memory;
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionId, ExtensionSystem, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionFailureKinds, ExtensionIds, ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogRepositoryView,
        CloudStreamPluginSource,
        CloudStreamProviderId,
        CloudStreamProviderInfo,
        Cs3EngineStarter,
        ExtensionFailed;
import 'package:sky_test/sky_test.dart' show TestHttpServer, TmdbStandIn;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart'
    show SearchHit, searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_addon_ref.dart'
    show stremioAddonRef;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show SearchScreenController, searchScreenControllerProvider;
import 'package:skystream/features/search/application/search_view_state.dart'
    show SearchPhase, SearchViewState;

import '../../integration_test/compat/compat_set.dart'
    show CompatSet, compatPinnedPlugins;
import '../../integration_test/perf/support/poster_server.dart'
    show PosterServer;
import '../../integration_test/perf/support/search60_steps.dart';
import '../../integration_test/perf/support/tmdb_override.dart'
    show tmdbClientOverrideOf;
import '../../integration_test/support/synthetic_set.dart'
    show SyntheticSkyStream;
import '../../tool/compat/src/compat_fetch.dart'
    show FetchState, FetchedRow, FetchedSet, cloudStreamSystem, fetchedFileName;
import '../app/support/test_cloudstream.dart' show testCloudStreamRuntime;
import '../features/extensions/support/extension_page_fakes.dart'
    show FakeCatalog, fourCatalogs;
import '../support/fake_cs3_engine.dart' show FakeCs3Engine;
import '../support/first_profile.dart';
import '../support/loopback_only.dart' show holdSocketsToLoopback;
import '../support/metadata_container.dart' show metadataContainer;
import '../support/recording_clearance_hook.dart' show RecordingClearanceHook;
import '../support/search_fakes.dart'
    show FakeSearchHostChecks, FakeSearchSources, nuvioEntry;

/// A TV with 2 GB: the low class, as Television_4K is.
const _tv = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 2048,
);

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// What the copies serve here: bytes no fake catalog reads.
final _fixture = Uint8List.fromList(utf8.encode('a stand-in for the fixture'));

/// Where the posters are: a synthetic host nothing here asks.
const _posters = 'http://posters.test';

/// The package name SkyStream's synthetic packages share, before their two
/// digits.
const _packagePrefix = 'dev.skystream.test.synthetic';

/// The rig's probe unless a case gives another: it stands in for sky_test's
/// MaxGapProbe, so a result line is the same in every run, its gap 12.345 ms.
Duration Function() _fixedProbe() =>
    () => const Duration(microseconds: 12345);

/// The Search tab's controller, faked: its state is the test's ([show]), and
/// its submit is handed to the rig, which says what it does.
final class _FakeSearch extends SearchScreenController {
  _FakeSearch(this._onSubmit);

  final void Function(_FakeSearch search, String query) _onSubmit;

  @override
  SearchViewState build() => const SearchViewState();

  @override
  void submit(String text) => _onSubmit(this, text);

  /// Puts [next] on the tab.
  void show(SearchViewState next) => state = next;
}

/// An address as CloudStream's catalog stores it, and hashes its plugins'
/// ids from: `http://` made `https://` (`cloudStreamSecure`).
String _storedByCloudStream(String address) =>
    address.replaceFirst('http://', 'https://');

/// The steps served over a container of the app's providers: the four
/// catalogs faked, CloudStream's storing an address as the real one does
/// ([_storedByCloudStream]); the view the test's ([view]); the Search tab's
/// controller faked; CloudStream's runtime one that starts no engine, or
/// starts it with [startEngine]; and the stores over a database in memory,
/// which the steps' clean-up takes rows from. Taken down after the test, the
/// steps' clean-up first.
///
/// With [sources], the Search tab's controller is the app's own, and its
/// fan-out asks [sources], whose answers the test gives.
///
/// [probe] starts each search's probe and gives its stop: [_fixedProbe]
/// unless the case gives another, and with null the steps' own, sky_test's
/// MaxGapProbe.
final class _Rig {
  _Rig._(this.container, this.catalogs, this.view, this.plain);

  static Future<_Rig> open({
    DeviceFacts facts = _tv,
    Search60Mix? mix,
    Cs3EngineStarter? startEngine,
    FakeSearchSources? sources,
    Duration Function() Function()? probe = _fixedProbe,
  }) async {
    // Made when a store is first read, so a test whose steps read none, two
    // rigs in one test among them, opens no database: drift warns of two
    // open at once.
    AppDatabase? db;
    addTearDown(() async => db?.close());
    // A view nothing listened to never ends, so its close isn't waited for.
    final view = StreamController<SearchableProviders>();
    addTearDown(() => unawaited(view.close()));
    final catalogs = fourCatalogs();
    catalogs
        .firstWhere((catalog) => catalog.system == ExtensionSystem.cloudstream)
        .onAdd = (address, scope) async => CatalogRepositoryView(
      url: _storedByCloudStream(address),
      kind: ExtensionRepository.repositoryKind,
      position: 0,
      enabled: true,
    );
    late final _Rig rig;
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWith((ref) => db ??= AppDatabase.memory()),
        firstProfileOpen,
        deviceFactsProvider.overrideWithValue(facts),
        extensionCatalogsProvider.overrideWithValue(catalogs),
        searchableProvidersProvider.overrideWith((ref) => view.stream),
        if (sources == null)
          searchScreenControllerProvider.overrideWith(
            () => _FakeSearch((search, query) => rig.onSubmit(search, query)),
          )
        else ...[
          searchSourcesProvider.overrideWithValue(sources),
          // The controller reads the site checks at its first search. The
          // app's own start its clearance store, which finds no folder here
          // and says so among the lines a case reads.
          hostChecksProvider.overrideWithValue(FakeSearchHostChecks()),
        ],
        cloudStreamRuntimeProvider.overrideWith(
          (ref) => testCloudStreamRuntime(ref, startEngine: startEngine),
        ),
      ],
    );
    addTearDown(container.dispose);
    rig = _Rig._(container, catalogs, view, <String>{});
    rig.steps = await Search60Steps.serve(
      container,
      mix: mix ?? Search60Mix.of(null),
      fixture: _fixture,
      posters: _posters,
      plain: rig.plain,
      startProbe: probe,
    );
    addTearDown(rig.steps.remove);
    return rig;
  }

  final ProviderContainer container;
  final List<FakeCatalog> catalogs;

  /// What `searchableProvidersProvider` gives: what the test adds.
  final StreamController<SearchableProviders> view;

  /// The origins CloudStream's catalog reaches over http.
  final Set<String> plain;

  late final Search60Steps steps;

  /// What a submit to the Search tab's controller does: nothing, unless the
  /// test says.
  void Function(_FakeSearch search, String query) onSubmit = (_, _) {};

  FakeCatalog catalog(ExtensionSystem system) =>
      catalogs.firstWhere((catalog) => catalog.system == system);

  /// Shows the Search tab: its screen holds the controller, listening, as the
  /// tab's screen watches it.
  void showTab() => container.listen(searchScreenControllerProvider, (_, _) {});

  /// The Search tab's controller, once [showTab] made it.
  _FakeSearch get search =>
      container.read(searchScreenControllerProvider.notifier) as _FakeSearch;

  /// Has the view follow the install as the joins would on a device: once
  /// the last of the 60 is in, [atTheLast] runs, and the view gives each of
  /// [views] of what the catalogs were asked for, [apart] from the last: by
  /// default, every entry pending, then every entry ready.
  void followInstall({
    List<SearchableProviders Function()>? views,
    Duration apart = Duration.zero,
    void Function()? atTheLast,
  }) {
    final given =
        views ??
        [
          () => _viewOf(catalogs, SearchableState.pending),
          () => _viewOf(catalogs, SearchableState.ready),
        ];
    final stremio = catalog(ExtensionSystem.stremio);
    stremio.onAdd = (address, scope) async {
      if (stremio.added.length == Search60Mix.stremio) {
        atTheLast?.call();
        for (final (i, next) in given.indexed) {
          final timer = Timer(apart * i, () => view.add(next()));
          addTearDown(timer.cancel);
        }
      }
      return CatalogRepositoryView(
        url: address,
        kind: ExtensionRepository.addonKind,
        position: stremio.added.length - 1,
        enabled: true,
      );
    };
  }
}

/// How many sub-providers SkyStream's synthetic package [plugin] declares,
/// by its place in the mix's batches.
int _subProvidersOf(ExtensionId plugin) {
  final place = int.parse(plugin.id.substring(_packagePrefix.length));
  return [
    for (final batch in Search60Mix.skyStream)
      for (var i = 0; i < batch.count; i++) batch.subProviders,
  ][place];
}

/// The view the joins make of what [catalogs] were asked for, in [state]:
/// pending, one entry for each plugin and add-on; ready, each one's
/// providers, as its runtime serves them: a SkyStream package's own or its
/// sub-providers alone, two of each CloudStream copy, and one for each
/// add-on. Nuvio's scrapers are never searched: while one is installed,
/// Nuvio's one entry, TMDB's section, stands last, ready whatever the
/// others' state, as the app lists it (Ruling 3G-5).
///
/// [flat] gives every plugin one entry, whatever its state, without
/// [addons] the add-ons are left out, as a view whose rows have not all come
/// yet leaves them, and without [tmdb] Nuvio's entry is left out.
SearchableProviders _viewOf(
  List<FakeCatalog> catalogs,
  SearchableState state, {
  bool flat = false,
  bool addons = true,
  bool tmdb = true,
}) {
  FakeCatalog of(ExtensionSystem system) =>
      catalogs.firstWhere((catalog) => catalog.system == system);
  final ready = state == SearchableState.ready && !flat;
  SearchableProvider entry(
    ExtensionId plugin, {
    String? provider,
    String? id,
    String name = 'Synthetic',
  }) => SearchableProvider(
    id: id ?? plugin.key,
    system: plugin.system,
    plugin: plugin,
    provider: provider,
    name: name,
    state: state,
  );
  return SearchableProviders([
    for (final install in of(ExtensionSystem.skystream).installs)
      if (ready && _subProvidersOf(install.plugin) > 0)
        for (var k = 0; k < _subProvidersOf(install.plugin); k++)
          entry(
            install.plugin,
            provider: 'sub$k',
            id: '${install.plugin.key}::sub$k',
          )
      else
        entry(install.plugin),
    for (final install in of(ExtensionSystem.cloudstream).installs)
      if (ready)
        for (final name in ['Test A', 'Test B'])
          entry(
            install.plugin,
            provider: name,
            id: CloudStreamProviderId.format(install.plugin, name),
            name: name,
          )
      else
        entry(install.plugin),
    if (addons)
      for (final added in of(ExtensionSystem.stremio).added)
        entry(
          ExtensionIds.stremio(added.address),
          id: 'stremio:${stremioAddonRef(ExtensionIds.stremio(added.address))}',
        ),
    if (tmdb && of(ExtensionSystem.nuvio).installs.isNotEmpty) nuvioEntry,
  ]);
}

/// A section of [system]'s plugin [name], in [status], its provider named for
/// the plugin: SkyStream's package (by default), a CloudStream plugin's
/// provider of its own name, or the add-on at `https://<name>/manifest.json`.
SearchSection _section(
  String name,
  SearchSectionStatus status, {
  ExtensionSystem system = ExtensionSystem.skystream,
}) {
  final plugin = switch (system) {
    ExtensionSystem.skystream => ExtensionIds.skyStream(name),
    ExtensionSystem.cloudstream => ExtensionId(system, 'a1b2c3d4e5/$name'),
    ExtensionSystem.stremio => ExtensionIds.stremio(
      'https://$name/manifest.json',
    ),
    ExtensionSystem.nuvio => throw ArgumentError.value(system, 'system'),
  };
  return SearchSection(
    provider: SearchableProvider(
      id: switch (system) {
        ExtensionSystem.cloudstream => CloudStreamProviderId.format(
          plugin,
          name,
        ),
        ExtensionSystem.stremio => 'stremio:${stremioAddonRef(plugin)}',
        _ => plugin.key,
      },
      system: system,
      plugin: plugin,
      provider: system == ExtensionSystem.cloudstream ? name : null,
      name: 'The $name section',
      state: SearchableState.ready,
    ),
    status: status,
  );
}

/// Waits in real time, looking every 10 ms, until [done] holds: within 10 s.
Future<void> _until(bool Function() done, String what) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > const Duration(seconds: 10)) fail('never came: $what');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Runs [body], keeping each line it prints in [lines].
Future<T> _printingInto<T>(List<String> lines, Future<T> Function() body) =>
    runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => lines.add(line),
      ),
    );

/// [rows] as a fetched set's `fetched.json`, as the fetch tool writes it,
/// served by a loopback server closed after the test, then read as the suite
/// reads it; with no [rows], a server that has none, so the set can't be
/// read.
Future<CompatSet?> _setOf([List<FetchedRow>? rows]) async {
  final server = await TestHttpServer.start();
  addTearDown(server.close);
  if (rows != null) {
    server.route('/$fetchedFileName', (request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        FetchedSet(DateTime.utc(2026, 11, 21, 12), rows).toJson(),
      );
      await request.response.close();
    });
  }
  return CompatSet.read('http://${server.base.host}:${server.base.port}');
}

/// The CloudStream row [name] as the fetch writes it in [state]: its file
/// kept, at version 1, when pinned or rebuilt.
FetchedRow _row(String name, FetchState state) {
  final kept = state == FetchState.pinned || state == FetchState.rebuilt;
  return FetchedRow(
    system: cloudStreamSystem,
    name: name,
    state: state,
    version: 1,
    file: kept ? '$name.cs3' : null,
    size: kept ? 1024 : null,
    hash: kept ? 'ab' * 32 : null,
    reason: switch (state) {
      FetchState.pinned => null,
      FetchState.rebuilt => 'rebuilt at the same version',
      _ => 'could not reach host.invalid (SocketException)',
    },
  );
}

/// Asks the server for [address], as a catalog downloads a file, and fails
/// unless it answers 200.
Future<void> _download(Uri address) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(address)).close();
    await response.drain<void>();
    expect(response.statusCode, HttpStatus.ok, reason: '$address');
  } finally {
    client.close(force: true);
  }
}

/// Every method call in the Dart file at [path], in the order they come in
/// its source.
List<MethodInvocation> _callsIn(String path) {
  final calls = _Calls();
  parseString(content: File(path).readAsStringSync()).unit.accept(calls);
  return calls.found;
}

/// Gathers every method call it visits.
final class _Calls extends RecursiveAstVisitor<void> {
  final found = <MethodInvocation>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    found.add(node);
    super.visitMethodInvocation(node);
  }
}

/// The status and the media type of a GET of [url].
Future<({int status, String? type})> _get(Uri url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(url)).close();
    await response.drain<void>();
    return (
      status: response.statusCode,
      type: response.headers.contentType?.mimeType,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  // A wait that runs out names the texts on screen (pollUntil), so there is a
  // tree to read.
  TestWidgetsFlutterBinding.ensureInitialized().attachRootWidget(
    const SizedBox.shrink(),
  );

  setUp(() {
    // flutter_test answers every HttpClient's request with a 400 and opens no
    // connection, once its binding is up: the set's read and the downloads
    // here reach the loopback servers.
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
  });

  test('search prints start before the submit, then end only once the phase '
      "is done, with the engine's line between", () async {
    final rig = await _Rig.open();
    final lines = <String>[];
    final submitted = Completer<(String, List<String>)>();
    rig.onSubmit = (search, query) {
      // The controller's own submit shows its sections searching at once.
      search.show(
        SearchViewState(
          query: query,
          phase: SearchPhase.searching,
          sections: [_section('a', SearchSectionStatus.searching)],
        ),
      );
      submitted.complete((query, [...lines]));
    };
    rig.showTab();

    final searching = _printingInto(lines, () => rig.steps.search(1));
    final (query, printedBefore) = await submitted.future.timeout(
      const Duration(seconds: 10),
    );
    expect(query, Search60Mix.query);
    expect(printedBefore, ['PERF_SEARCH60 search=1 start']);

    // A section still searches: the search waits, and prints nothing.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(lines, ['PERF_SEARCH60 search=1 start']);

    rig.search.show(
      SearchViewState(
        query: query,
        phase: SearchPhase.done,
        sections: [_section('a', SearchSectionStatus.results)],
      ),
    );
    await searching;
    expect(lines, [
      'PERF_SEARCH60 search=1 start',
      // CloudStream's runtime here starts no engine, so none answers.
      'PERF_SEARCH60 search=1 engine none',
      'PERF_SEARCH60 search=1 end',
      'SEARCH60_RESULT search=1 sections=1 failed=0 cloudstreamFailed=0 '
          'tmdb=absent tmdbHits=0 maxGapMs=12.345',
    ]);
  });

  test('a search ends on whichever settled phase its view comes to: none, '
      'failed and offline end it as done does', () async {
    final rig = await _Rig.open();
    rig.showTab();
    final settled = {
      SearchPhase.none: _section('a', SearchSectionStatus.none),
      SearchPhase.failed: _section('a', SearchSectionStatus.failed),
      SearchPhase.offline: _section('a', SearchSectionStatus.failed),
    };
    var n = 0;
    for (final MapEntry(key: phase, value: section) in settled.entries) {
      n++;
      rig.onSubmit = (search, query) => search.show(
        SearchViewState(query: query, phase: phase, sections: [section]),
      );
      final lines = <String>[];

      await _printingInto(
        lines,
        () => rig.steps.search(n, within: const Duration(seconds: 10)),
      );

      final failed = phase == SearchPhase.none ? 0 : 1;
      expect(lines, [
        'PERF_SEARCH60 search=$n start',
        'PERF_SEARCH60 search=$n engine none',
        'PERF_SEARCH60 search=$n end',
        'SEARCH60_RESULT search=$n sections=1 failed=$failed '
            'cloudstreamFailed=0 tmdb=absent tmdbHits=0 maxGapMs=12.345',
      ], reason: phase.name);
    }
  });

  test(
    'after its end, a search prints its result outside the window, never '
    "under PERF_SEARCH60: the done view's sections, how many failed of any "
    "system, and how many of those are CloudStream's (Ruling 2K-48)",
    () async {
      final rig = await _Rig.open();
      // Failed: a SkyStream section, a CloudStream one and an add-on's. Cut
      // short, none and results are no failure.
      rig.onSubmit = (search, query) => search.show(
        SearchViewState(
          query: query,
          phase: SearchPhase.done,
          sections: [
            _section('a', SearchSectionStatus.results),
            _section('b', SearchSectionStatus.failed),
            _section('c', SearchSectionStatus.none),
            _section(
              'SkyStreamTest00',
              SearchSectionStatus.failed,
              system: ExtensionSystem.cloudstream,
            ),
            _section(
              'SkyStreamTest01',
              SearchSectionStatus.results,
              system: ExtensionSystem.cloudstream,
            ),
            _section(
              'SkyStreamTest02',
              SearchSectionStatus.cutShort,
              system: ExtensionSystem.cloudstream,
            ),
            _section(
              'addon.test',
              SearchSectionStatus.failed,
              system: ExtensionSystem.stremio,
            ),
          ],
        ),
      );
      rig.showTab();
      final lines = <String>[];

      await _printingInto(lines, () => rig.steps.search(2));

      expect(lines, [
        'PERF_SEARCH60 search=2 start',
        'PERF_SEARCH60 search=2 engine none',
        'PERF_SEARCH60 search=2 end',
        'SEARCH60_RESULT search=2 sections=7 failed=3 cloudstreamFailed=1 '
            'tmdb=absent tmdbHits=0 maxGapMs=12.345',
      ]);
    },
  );

  test('a search with no Search tab showing fails at once, naming the Search '
      'tab, and prints nothing', () async {
    final rig = await _Rig.open();
    final lines = <String>[];

    await expectLater(
      _printingInto(
        lines,
        () => rig.steps.search(1, within: const Duration(milliseconds: 300)),
      ),
      throwsA(
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          contains('the Search tab shows'),
        ),
      ),
    );
    expect(lines, isEmpty);
    expect(
      rig.container.read(searchScreenControllerProvider.exists),
      isFalse,
      reason: 'the search made no controller of its own',
    );
  });

  test("a section still searching at the search's bound fails it, naming "
      "the section's provider, and prints no end", () async {
    final rig = await _Rig.open();
    final late = _section('late', SearchSectionStatus.searching);
    final answered = _section('answered', SearchSectionStatus.results);
    rig.onSubmit = (search, query) => search.show(
      SearchViewState(
        query: query,
        phase: SearchPhase.searching,
        sections: [answered, late],
      ),
    );
    rig.showTab();
    final lines = <String>[];

    await expectLater(
      _printingInto(
        lines,
        () => rig.steps.search(2, within: const Duration(milliseconds: 500)),
      ),
      throwsA(
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          allOf(
            contains(late.provider.name),
            contains(late.provider.id),
            isNot(contains(answered.provider.id)),
          ),
        ),
      ),
    );
    expect(
      lines,
      ['PERF_SEARCH60 search=2 start'],
      reason:
          'no engine line and no end: a late answer must never land in '
          "the next search's window",
    );
  });

  test("the last search's done, still showing after a submit that changed "
      "nothing, is never this search's: it fails at its bound, and prints "
      'no end', () async {
    final rig = await _Rig.open();
    rig.showTab();
    // Search 1's done, as the tab shows it until the next submit, which
    // here changes nothing (the rig's default).
    rig.search.show(
      SearchViewState(
        query: Search60Mix.query,
        phase: SearchPhase.done,
        sections: [_section('a', SearchSectionStatus.results)],
      ),
    );
    final lines = <String>[];

    await expectLater(
      _printingInto(
        lines,
        () => rig.steps.search(2, within: const Duration(milliseconds: 300)),
      ),
      throwsA(
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          contains('Still searching: none'),
        ),
      ),
    );
    expect(lines, ['PERF_SEARCH60 search=2 start']);
  });

  group('install', () {
    test('waits listening to the view, so a view that moves only while '
        'listened to still reaches ready', () async {
      final rig = await _Rig.open();
      // Pending at once, then ready a moment later, as the joins register
      // the 60 on a device.
      rig.followInstall(apart: const Duration(milliseconds: 200));

      await rig.steps.install();

      // SkyStream's 48, CloudStream's 40, Stremio's 5 and TMDB's.
      expect(rig.steps.sections, 94);
    });

    test('waits until every package, plugin and add-on is listed, not only '
        'until every entry listed is ready', () async {
      final rig = await _Rig.open();
      // Every entry ready, with the add-ons' rows not come yet, then the
      // whole view.
      rig.followInstall(
        views: [
          () => _viewOf(rig.catalogs, SearchableState.ready, addons: false),
          () => _viewOf(rig.catalogs, SearchableState.ready),
        ],
        apart: const Duration(milliseconds: 200),
      );

      await rig.steps.install();

      expect(rig.steps.sections, 94, reason: 'the add-ons are in the count');
    });

    test("drops the generator's caches once the 60 are in", () async {
      final rig = await _Rig.open();
      final sky = rig.catalog(ExtensionSystem.skystream);
      // Each install downloads its package's archive, as SkyStream's catalog
      // does, so the generator builds and keeps it.
      sky.onInstall = (plugin, scope) => _download(
        Uri.parse(sky.added.single.address).resolve('${plugin.id}.sky'),
      );
      ({int scripts, int archives})? atTheLast;
      rig.followInstall(
        atTheLast: () => atTheLast = rig.steps.debugSkyStream.debugCached,
      );

      await rig.steps.install();

      expect(
        atTheLast,
        (scripts: 3, archives: 30),
        reason:
            'as the last of the 60 went in, the generator still kept '
            'what the installs built: a script of each size, and every '
            'archive',
      );
      expect(rig.steps.debugSkyStream.debugCached, (
        scripts: 0,
        archives: 0,
      ), reason: 'dropped once the 60 were in, so neither search counts them');

      // The 60 went in through their catalogs, from the steps' server, whose
      // origin CloudStream's catalog reaches over http.
      final site = Uri.parse(sky.added.single.address).resolve('/');
      String at(String path) => site.resolve(path).toString();
      expect(rig.plain, contains(site.authority));
      expect(sky.added.single.address, at('/synthetic/sky/repo.json'));
      expect(
        [for (final install in sky.installs) install.plugin],
        [
          for (var i = 0; i < 30; i++)
            ExtensionIds.skyStream('$_packagePrefix${'$i'.padLeft(2, '0')}'),
        ],
      );
      final cloudStream = rig.catalog(ExtensionSystem.cloudstream);
      expect(cloudStream.added.single.address, at('/synthetic/cs/repo.json'));
      // CloudStream's ids hash the address as its catalog stored it, https.
      final copies = _storedByCloudStream(cloudStream.added.single.address);
      expect(
        [for (final install in cloudStream.installs) install.plugin],
        [
          for (var i = 0; i < 20; i++)
            ExtensionIds.cloudStream(
              copies,
              'SkyStreamTest${'$i'.padLeft(2, '0')}',
            ),
        ],
      );
      final nuvio = rig.catalog(ExtensionSystem.nuvio);
      final manifest = nuvio.added.single.address;
      expect(manifest, at('/synthetic/nuvio/manifest.json'));
      expect(
        [for (final install in nuvio.installs) install.plugin],
        [
          for (var i = 0; i < 5; i++)
            ExtensionIds.nuvio(manifest, 'synthetic${'$i'.padLeft(2, '0')}'),
        ],
      );
      final stremio = rig.catalog(ExtensionSystem.stremio);
      expect(
        [for (final add in stremio.added) add.address],
        [for (var n = 0; n < 5; n++) at('/synthetic/stremio/$n/manifest.json')],
      );
      expect(stremio.installs, isEmpty);
      for (final (catalog, stored) in [
        (sky, sky.added.single.address),
        (cloudStream, copies),
        (nuvio, manifest),
      ]) {
        expect(
          {for (final install in catalog.installs) install.repositoryUrl},
          {stored},
          reason:
              '${catalog.system.name} installs from its own repository, as '
              'its catalog stored it',
        );
      }
    });

    test("serves and installs the pinned mix: the set's origin is plain, and "
        "CloudStream's 20 are SkyStreamTest00 to 14, then the five, under the "
        'stored address', () async {
      final names = [
        for (final plugin in compatPinnedPlugins) plugin.internalName,
      ];
      final set = await _setOf([
        for (final name in names) _row(name, FetchState.pinned),
      ]);
      final mix = Search60Mix.of(set);
      expect(mix.name, 'pinned');
      final rig = await _Rig.open(mix: mix);
      rig.followInstall();

      await rig.steps.install();

      // The five's files are the set's, which CloudStream's catalog fetches
      // over https alone.
      expect(
        rig.plain,
        contains(Uri.parse(set!.cloudStream.first.url).authority),
      );
      final cloudStream = rig.catalog(ExtensionSystem.cloudstream);
      final stored = _storedByCloudStream(cloudStream.added.single.address);
      expect(
        [for (final install in cloudStream.installs) install.plugin],
        [
          for (var i = 0; i < 15; i++)
            ExtensionIds.cloudStream(
              stored,
              'SkyStreamTest${'$i'.padLeft(2, '0')}',
            ),
          for (final name in names) ExtensionIds.cloudStream(stored, name),
        ],
      );
    });
  });

  test('sections counts the entries of the ready view, and fails under 61, '
      'naming the count', () async {
    final rig = await _Rig.open();
    // Every package, plugin and add-on ready, each with one entry, and
    // TMDB's: 56.
    rig.followInstall(
      views: [() => _viewOf(rig.catalogs, SearchableState.ready, flat: true)],
    );

    await rig.steps.install();

    expect(
      () => rig.steps.sections,
      throwsA(
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          allOf(contains('56 entries'), contains('61')),
        ),
      ),
    );
  });

  test("the view's readiness counts Nuvio's entry, and a search's sections "
      "number at least 61, TMDB's among them", () async {
    // Every other entry ready first, Nuvio's not come yet, then the whole
    // view: the install waits for TMDB's section, and counts it.
    final waits = await _Rig.open();
    waits.followInstall(
      views: [
        () => _viewOf(waits.catalogs, SearchableState.ready, tmdb: false),
        () => _viewOf(waits.catalogs, SearchableState.ready),
      ],
      apart: const Duration(milliseconds: 200),
    );
    await waits.steps.install();
    expect(
      waits.steps.sections,
      94,
      reason: "D5's 60 serve 93, and TMDB's section is the 94th",
    );

    // A view that never lists it is never ready, and the wait names it.
    final never = await _Rig.open();
    never.followInstall(
      views: [
        () => _viewOf(never.catalogs, SearchableState.ready, tmdb: false),
      ],
    );
    await expectLater(
      never.steps.install(within: const Duration(milliseconds: 500)),
      throwsA(
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          contains("TMDB's section (Nuvio's entry)"),
        ),
      ),
    );

    // At least 61, D5's 60 and TMDB's: every plugin's entry and TMDB's, and
    // as many more as make [count].
    SearchableProviders cut(SearchableProviders whole, int count) {
      final plugins = <ExtensionId>{};
      final each = <SearchableProvider>[];
      final more = <SearchableProvider>[];
      for (final entry in whole.providers) {
        (plugins.add(entry.plugin) ? each : more).add(entry);
      }
      return SearchableProviders([...each, ...more.take(count - each.length)]);
    }

    final sixty = await _Rig.open();
    sixty.followInstall(
      views: [() => cut(_viewOf(sixty.catalogs, SearchableState.ready), 60)],
    );
    await sixty.steps.install();
    expect(
      () => sixty.steps.sections,
      throwsA(
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          allOf(contains('60 entries'), contains('61')),
        ),
      ),
      reason: "60 with TMDB's is one short",
    );
    final enough = await _Rig.open();
    enough.followInstall(
      views: [() => cut(_viewOf(enough.catalogs, SearchableState.ready), 61)],
    );
    await enough.steps.install();
    expect(enough.steps.sections, 61);
  });

  // Ruling 3G-110: the stand-in's titles all start "Stand-in", and none holds
  // "game", so search60 starts it finding its whole catalogue for any search
  // (Search60Mix.tmdbFindsAll): the 61st section holds TMDB's first page, its
  // posters from the poster server's TMDB route, as a real search for "game"
  // returns a page. A section that answered none would not be the 61st
  // section D5's budget never saw (Ruling 3G-23).
  test("search60's stand-in answers the mix's query with TMDB's first page, "
      "its posters on the poster server's TMDB route", () async {
    holdSocketsToLoopback();
    // search60 starts the stand-in with the steps' choice.
    const search60 = 'integration_test/perf/search60_test.dart';
    final starts = [
      for (final call in _callsIn(search60))
        if (call.target?.toSource() == 'TmdbStandIn' &&
            call.methodName.name == 'start')
          call,
    ];
    expect(starts, hasLength(1), reason: '$search60 starts one stand-in');
    expect(
      {
        for (final argument in starts.single.argumentList.arguments)
          if (argument case NamedArgument(
            :final name,
            :final argumentExpression,
          ))
            name.lexeme: argumentExpression.toSource(),
      },
      containsPair('searchFindsAll', 'Search60Mix.tmdbFindsAll'),
      reason: 'it finds its catalogue for any search, as the steps choose',
    );

    // That stand-in, under the app's TMDB client, as search60 starts the app.
    final tmdb = await TmdbStandIn.start(
      key: 'fake-search60-steps-test-key',
      searchFindsAll: Search60Mix.tmdbFindsAll,
    );
    addTearDown(tmdb.close);
    final posters = await PosterServer.start(count: 40);
    addTearDown(posters.close);
    final client = metadataContainer(
      hook: RecordingClearanceHook(),
      overrides: [tmdbClientOverrideOf(tmdb, art: posters)],
    ).read(tmdbClientProvider);
    final found = await client.search(Search60Mix.query);
    expect(found.page, 1);
    expect(found.items, isNotEmpty, reason: 'a page of titles');
    expect(found.hasMore, isTrue, reason: 'a full page, with more after it');
    expect(
      [for (final item in found.items) item.title.startsWith('Stand-in')],
      everyElement(isTrue),
      reason: "the stand-in's titles",
    );
    expect(
      [
        for (final request in tmdb.requests)
          if (request.path == '/3/search/multi') request.status,
      ],
      [HttpStatus.ok],
      reason: "one search, answered: it bore the stand-in's own key",
    );
    final poster = Uri.parse(found.items.first.posterUrl!);
    expect('$poster', startsWith('${posters.tmdbImages}/'));
    expect(await _get(poster), (status: HttpStatus.ok, type: 'image/png'));
  });

  test("off the low class the steps refuse to start, naming the copies' "
      'rule', () async {
    final low = await _Rig.open();
    low.steps.expectLowClass();

    final rig = await _Rig.open(facts: _phone);
    final namesTheRule = isA<TestFailure>().having(
      (failure) => failure.message,
      'message',
      allOf(
        contains("the copies' rule"),
        contains('Ruling 2K-9'),
        contains('mid'),
      ),
    );
    expect(rig.steps.expectLowClass, throwsA(namesTheRule));
    await expectLater(rig.steps.install(), throwsA(namesTheRule));
    for (final catalog in rig.catalogs) {
      expect(
        [...catalog.added, ...catalog.installs],
        isEmpty,
        reason: '${catalog.system.name}: nothing is added off the low class',
      );
    }
  });

  test('the offline mix is 20 copies and the pinned one the five and 15; the '
      '30 packages serve 48 sections', () async {
    final offline = Search60Mix.of(null);
    expect(offline.name, 'offline');
    expect(offline.copies, 20);
    expect(offline.pinned, isEmpty);
    expect(
      Search60Mix.of(await _setOf()),
      isA<Search60Mix>()
          .having((mix) => mix.name, 'name', 'offline')
          .having((mix) => mix.copies, 'copies', 20),
      reason: 'a set that cannot be read is no set',
    );

    final names = [
      for (final plugin in compatPinnedPlugins) plugin.internalName,
    ];
    final all = await _setOf([
      for (final (i, name) in names.indexed)
        _row(name, i == 1 ? FetchState.rebuilt : FetchState.pinned),
    ]);
    final pinned = Search60Mix.of(all);
    expect(pinned.name, 'pinned');
    expect(pinned.copies, 15);
    expect(
      [
        for (final plugin in pinned.pinned)
          (plugin.internalName, plugin.version, plugin.url),
      ],
      [
        for (final listed in all!.cloudStream)
          (listed.internalName, listed.version, listed.url),
      ],
    );
    expect([for (final plugin in pinned.pinned) plugin.internalName], names);

    final four = Search60Mix.of(
      await _setOf([
        for (final (i, name) in names.indexed)
          _row(name, i == 4 ? FetchState.failed : FetchState.pinned),
      ]),
    );
    expect(four.name, 'offline', reason: 'one of the five not fetched');
    expect(four.copies, 20);
    expect(four.pinned, isEmpty);

    expect(Search60Mix.cloudStream, 20);
    expect(Search60Mix.nuvio, 5);
    expect(Search60Mix.stremio, 5);
    expect(Search60Mix.searchItems, 40);
    expect(Search60Mix.query, 'game');
    expect(Search60Mix.searchHold, const Duration(seconds: 1));

    // SkyStream's 30: ten at each size, the template's plugin.js, 64 KB and
    // 256 KB, seven of each ten with one provider, three with three
    // sub-providers.
    expect(File('assets/plugins/plugin.js').lengthSync(), 8467);
    for (final size in [8467, 65536, 262144]) {
      final batches = Search60Mix.skyStream.where(
        (batch) => batch.scriptBytes == size,
      );
      int count(int subProviders) => batches
          .where((batch) => batch.subProviders == subProviders)
          .fold(0, (sum, batch) => sum + batch.count);
      expect((count(0), count(3)), (7, 3), reason: '$size B');
    }
    final server = await TestHttpServer.start();
    addTearDown(server.close);
    final sky = SyntheticSkyStream.serve(
      server,
      batches: Search60Mix.skyStream,
    );
    expect(sky.packages, hasLength(30));
    expect(sky.sections, 48);
  });

  test("the mix line names the mix and its counts, and the engine's line "
      'gives its heap as JSON, its committed heap null when the engine gives '
      'none, or none with no engine', () {
    expect(
      Search60Mix.of(null).line(sections: 94),
      'PERF_SEARCH60 mix=offline skystream=30 cloudstream=20 nuvio=5 '
      'stremio=5 sections=94',
    );
    expect(
      search60EngineLine(
        1,
        const Cs3Memory(maxMb: 512, usedMb: 64, totalMb: 128),
      ),
      'PERF_SEARCH60 search=1 engine {"usedMb":64,"totalMb":128,"maxMb":512}',
    );
    expect(
      search60EngineLine(2, const Cs3Memory(maxMb: 512, usedMb: 64)),
      'PERF_SEARCH60 search=2 engine {"usedMb":64,"totalMb":null,"maxMb":512}',
    );
    expect(search60EngineLine(2, null), 'PERF_SEARCH60 search=2 engine none');
  });

  test('remove takes back every row the install added through takeBack, '
      'calling no removeRepository, and stops the server; a failure is a '
      'line, never a throw', () async {
    final rig = await _Rig.open();
    rig.followInstall();
    await rig.steps.install();
    // The rows the 60's installs leave on a device, the fake catalogs
    // writing none: each repository's, each plugin's, installed (a Nuvio
    // scraper's, the person's choice), and a failure's.
    final repositories = rig.container.read(extensionRepositoryStoreProvider);
    final plugins = rig.container.read(extensionPluginStoreProvider);
    final failures = rig.container.read(extensionFailureStoreProvider);
    for (final catalog in rig.catalogs) {
      for (final added in catalog.added) {
        await repositories.upsert(
          ExtensionRepository(
            system: catalog.system,
            // As each catalog stores it: CloudStream's https.
            url: catalog.system == ExtensionSystem.cloudstream
                ? _storedByCloudStream(added.address)
                : added.address,
            kind: catalog.system == ExtensionSystem.stremio
                ? ExtensionRepository.addonKind
                : ExtensionRepository.repositoryKind,
            state: ExtensionRepository.activeState,
            addedAt: DateTime.utc(2026, 11, 21),
          ),
        );
      }
      for (final install in catalog.installs) {
        if (catalog.system == ExtensionSystem.nuvio) {
          await plugins.setEnabled(install.plugin, true);
        } else {
          await plugins.setInstalled(
            install.plugin,
            version: '1',
            repositoryUrl: install.repositoryUrl,
          );
        }
      }
    }
    final copy = rig.catalog(ExtensionSystem.cloudstream).installs.first.plugin;
    await failures.record(
      copy,
      ExtensionFailureKinds.load,
      'it would not load',
    );
    rig.catalog(ExtensionSystem.cloudstream).onUninstall = (_) async =>
        throw StateError('the store is gone');
    final served = Uri.parse(
      rig.catalog(ExtensionSystem.skystream).added.single.address,
    );
    final lines = <String>[];

    await _printingInto(lines, rig.steps.remove);

    for (final system in ExtensionSystem.values) {
      expect(
        [...await repositories.list(system), ...await plugins.list(system)],
        isEmpty,
        reason: '${system.name}: every row deleted',
      );
    }
    expect(await failures.list(), isEmpty);
    for (final catalog in rig.catalogs) {
      expect(
        catalog.removed,
        isEmpty,
        reason: 'a removeRepository keeps the row, marked removed',
      );
    }
    expect(rig.catalog(ExtensionSystem.skystream).uninstalled, [
      for (final install in rig.catalog(ExtensionSystem.skystream).installs)
        install.plugin,
    ], reason: 'each installed plugin uninstalled through its catalog first');
    expect(
      rig.catalog(ExtensionSystem.nuvio).uninstalled,
      isEmpty,
      reason: "a scraper's choice is no install: its row is deleted alone",
    );
    expect(lines, [
      "SEARCH60_UNDO could not take back cloudstream's rows: "
          'Bad state: the store is gone',
    ]);
    await expectLater(
      Socket.connect(served.host, served.port),
      throwsA(isA<SocketException>()),
      reason: 'the server stopped',
    );
  });

  test("a search's engine line gives the CloudStream engine's heap with its "
      'figures, read through cloudStreamRuntimeProvider once a plugin has '
      'loaded', () async {
    // The engine is FakeCs3Engine: the client's worker isolate is real, and
    // the engine, played on the test's isolate, answers memory with a 512 MB
    // limit, 128 MB committed and 64 MB in use.
    final engine = FakeCs3Engine();
    addTearDown(engine.close);
    final rig = await _Rig.open(
      startEngine: () => Cs3Client.start(dataDir: '/search60/engine'),
    );
    final runtime = rig.container.read(cloudStreamRuntimeProvider);
    // Closed before the container goes, so the engine's client ends before
    // the fake's relay.
    addTearDown(runtime.close);
    const plugin = ExtensionId(
      ExtensionSystem.cloudstream,
      'a1b2c3d4e5/SkyStreamTest00',
    );
    runtime.register(
      const CloudStreamPluginSource(
        id: plugin,
        name: 'SkyStreamTest00',
        version: '1',
        repositoryUrl: 'https://repo.test/plugins.json',
        filePath: '/search60/plugins/SkyStreamTest00.cs3',
        providers: [CloudStreamProviderInfo(name: 'SkyStreamTest00')],
      ),
    );
    await runtime.load(plugin);
    expect(engine.starts, 1, reason: 'the load started the engine');
    rig.onSubmit = (search, query) => search.show(
      SearchViewState(
        query: query,
        phase: SearchPhase.done,
        sections: [
          _section(
            'SkyStreamTest00',
            SearchSectionStatus.results,
            system: ExtensionSystem.cloudstream,
          ),
        ],
      ),
    );
    rig.showTab();
    final lines = <String>[];

    await _printingInto(lines, () => rig.steps.search(1));

    expect(lines, [
      'PERF_SEARCH60 search=1 start',
      'PERF_SEARCH60 search=1 engine {"usedMb":64,"totalMb":128,"maxMb":512}',
      'PERF_SEARCH60 search=1 end',
      'SEARCH60_RESULT search=1 sections=1 failed=0 cloudstreamFailed=0 '
          'tmdb=absent tmdbHits=0 maxGapMs=12.345',
    ]);
  });

  test("two searches in a row over the app's own controller and fan-out: "
      'each ends on its own done, once its held answers are in, never on the '
      "last search's", () async {
    final sources = FakeSearchSources();
    final rig = await _Rig.open(sources: sources);
    final sky = _section('a', SearchSectionStatus.searching).provider;
    final cloudStream = _section(
      'SkyStreamTest00',
      SearchSectionStatus.searching,
      system: ExtensionSystem.cloudstream,
    ).provider;
    rig.showTab();
    rig.view.add(SearchableProviders([sky, cloudStream]));
    await pumpEventQueue();

    // Search 1: both asked, and nothing more printed while their answers are
    // held.
    final first = <String>[];
    final one = _printingInto(first, () => rig.steps.search(1));
    await _until(() => sources.searches.length == 2, 'search 1 asking both');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(first, ['PERF_SEARCH60 search=1 start']);
    sources.searchOf(sky).answer(['game one']);
    sources.searchOf(cloudStream).answer(['game two']);
    await one;
    expect(first, [
      'PERF_SEARCH60 search=1 start',
      'PERF_SEARCH60 search=1 engine none',
      'PERF_SEARCH60 search=1 end',
      'SEARCH60_RESULT search=1 sections=2 failed=0 cloudstreamFailed=0 '
          'tmdb=absent tmdbHits=0 maxGapMs=12.345',
    ]);

    // Search 2: search 1's done still shows as it starts, and is not its;
    // it ends once its own held answers are in, CloudStream's a failure.
    final second = <String>[];
    final two = _printingInto(second, () => rig.steps.search(2));
    await _until(() => sources.searches.length == 4, 'search 2 asking both');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(second, [
      'PERF_SEARCH60 search=2 start',
    ], reason: "search 1's done is not search 2's");
    sources.searchOf(sky).answer(['game three']);
    sources
        .searchOf(cloudStream)
        .fail(ExtensionFailed(cloudStream.plugin, 'the site is down'));
    await two;
    expect(second, [
      'PERF_SEARCH60 search=2 start',
      'PERF_SEARCH60 search=2 engine none',
      'PERF_SEARCH60 search=2 end',
      'SEARCH60_RESULT search=2 sections=2 failed=1 cloudstreamFailed=1 '
          'tmdb=absent tmdbHits=0 maxGapMs=12.345',
    ]);
  });

  // Lens B's M1 (Ruling 3G-124): the line says how TMDB's section came back,
  // so the round reads it answered before it counts the peak.
  test("the result line gives TMDB's section's status and its hits: results "
      'or cut short with their hits, failed or none with none, and absent '
      'when the done view has no TMDB section', () async {
    final rig = await _Rig.open();
    rig.showTab();
    final hits = [
      for (var i = 0; i < 20; i++)
        SearchHit(
          title: 'Stand-in $i',
          target: TmdbTitle(TmdbKind.movie, i + 1, name: 'Stand-in $i'),
        ),
    ];
    final cases = <(SearchSection?, String)>[
      (
        SearchSection(
          provider: nuvioEntry,
          status: SearchSectionStatus.results,
          hits: hits,
        ),
        'tmdb=results tmdbHits=20',
      ),
      (
        SearchSection(
          provider: nuvioEntry,
          status: SearchSectionStatus.cutShort,
          hits: hits.sublist(0, 3),
        ),
        'tmdb=cutShort tmdbHits=3',
      ),
      (
        const SearchSection(
          provider: nuvioEntry,
          status: SearchSectionStatus.failed,
        ),
        'tmdb=failed tmdbHits=0',
      ),
      (
        const SearchSection(
          provider: nuvioEntry,
          status: SearchSectionStatus.none,
        ),
        'tmdb=none tmdbHits=0',
      ),
      (null, 'tmdb=absent tmdbHits=0'),
    ];
    var n = 0;
    for (final (tmdb, fields) in cases) {
      n++;
      rig.onSubmit = (search, query) => search.show(
        SearchViewState(
          query: query,
          phase: SearchPhase.done,
          sections: [_section('a', SearchSectionStatus.results), ?tmdb],
        ),
      );
      final lines = <String>[];

      await _printingInto(
        lines,
        () => rig.steps.search(n, within: const Duration(seconds: 10)),
      );

      final sections = tmdb == null ? 1 : 2;
      final failed = tmdb?.status == SearchSectionStatus.failed ? 1 : 0;
      expect(lines, [
        'PERF_SEARCH60 search=$n start',
        'PERF_SEARCH60 search=$n engine none',
        'PERF_SEARCH60 search=$n end',
        'SEARCH60_RESULT search=$n sections=$sections failed=$failed '
            'cloudstreamFailed=0 $fields maxGapMs=12.345',
      ], reason: fields);
    }
  });

  // Ruling 3G-124 and lens B's M2: the window's largest UI-isolate gap is the
  // probe's from the start marker to the end marker, the window search60.sh
  // samples, so the gap and the memory samples see the same work.
  test("a search's probe starts right after its start and stops right before "
      "its end, and its gap is the result's maxGapMs, in ms; a search that "
      'fails stops it too, once, and prints no end', () async {
    // The probe notes its start and its stop in the list the search's lines
    // go into, so where it ran reads in the lines' own order.
    var marks = <String>[];
    Duration Function() probe() {
      marks.add('probe start');
      return () {
        marks.add('probe stop');
        return const Duration(microseconds: 271828);
      };
    }

    final rig = await _Rig.open(probe: probe);
    rig.showTab();
    rig.onSubmit = (search, query) => search.show(
      SearchViewState(
        query: query,
        phase: SearchPhase.done,
        sections: [_section('a', SearchSectionStatus.results)],
      ),
    );
    final lines = marks = <String>[];

    await _printingInto(lines, () => rig.steps.search(1));

    expect(lines, [
      'PERF_SEARCH60 search=1 start',
      'probe start',
      'PERF_SEARCH60 search=1 engine none',
      'probe stop',
      'PERF_SEARCH60 search=1 end',
      'SEARCH60_RESULT search=1 sections=1 failed=0 cloudstreamFailed=0 '
          'tmdb=absent tmdbHits=0 maxGapMs=271.828',
    ]);

    // A section still searching at the search's bound fails it: its probe is
    // stopped all the same, once, and no end is printed.
    rig.onSubmit = (search, query) => search.show(
      SearchViewState(
        query: query,
        phase: SearchPhase.searching,
        sections: [_section('late', SearchSectionStatus.searching)],
      ),
    );
    final failing = marks = <String>[];
    await expectLater(
      _printingInto(
        failing,
        () => rig.steps.search(2, within: const Duration(milliseconds: 300)),
      ),
      throwsA(isA<TestFailure>()),
    );
    expect(failing, [
      'PERF_SEARCH60 search=2 start',
      'probe start',
      'probe stop',
    ]);
  });

  test("over the steps' own probe, sky_test's MaxGapProbe, a stall inside "
      "the window shows in the result's maxGapMs", () async {
    final rig = await _Rig.open(probe: null);
    rig.onSubmit = (search, query) {
      // The isolate held for 80 ms at the submit, inside the window.
      final held = Stopwatch()..start();
      while (held.elapsed < const Duration(milliseconds: 80)) {}
      search.show(
        SearchViewState(
          query: query,
          phase: SearchPhase.done,
          sections: [_section('a', SearchSectionStatus.results)],
        ),
      );
    };
    rig.showTab();
    final lines = <String>[];

    await _printingInto(lines, () => rig.steps.search(1));

    final result = RegExp(
      r'^SEARCH60_RESULT search=1 sections=1 failed=0 cloudstreamFailed=0 '
      r'tmdb=absent tmdbHits=0 maxGapMs=((0|[1-9][0-9]*)\.[0-9]+)$',
    ).firstMatch(lines.last);
    expect(result, isNotNull, reason: lines.last);
    expect(
      double.parse(result!.group(1)!),
      greaterThanOrEqualTo(80),
      reason: 'the 80 ms stall at the submit lies inside the window',
    );
  });
}
