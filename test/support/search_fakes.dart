// What the search tests share (plan 2J, Task 2J-7; here since plan 3G's Task
// 3G-3, so the common tests reach it): entries of the searchable-providers
// view, a SearchSources whose answers the test gives, and the overrides that
// put them under the screen with a scheduler of fixed lanes. Every address is
// synthetic.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show Dio;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show Finder, WidgetTester, find;
import 'package:nightfall/nightfall.dart' show FocusGroup, FocusGroupKind;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds, TmdbClient;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, HostChecks, checkSourceOfProvider;
import 'package:skystream/common/extensions/provider_kinds.dart'
    show ProviderKind, kUndeclaredKinds;
import 'package:skystream/common/extensions/search_sources.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/search/search.dart' show SearchScreen;

/// SkyStream's package [packageName]: its base provider, or its sub-provider
/// [sub], named [name] (else the sub-provider's id, else the package's), its
/// plugin called [pluginName] where that is another, from the repository
/// [repositoryName], with titles of [kinds].
SearchableProvider skyEntry(
  String packageName, {
  String? sub,
  String? name,
  String? pluginName,
  String? repositoryName,
  SearchableState state = SearchableState.ready,
  Set<ProviderKind> kinds = kUndeclaredKinds,
}) {
  final plugin = ExtensionId(ExtensionSystem.skystream, packageName);
  return SearchableProvider(
    id: sub == null ? plugin.key : '${plugin.key}::$sub',
    system: ExtensionSystem.skystream,
    plugin: plugin,
    provider: sub,
    name: name ?? sub ?? packageName,
    pluginName: pluginName,
    repositoryName: repositoryName,
    state: state,
    kinds: kinds,
  );
}

/// The CloudStream plugin [plugin]'s provider [provider], or its one
/// plugin-wide entry, its plugin called [pluginName] where that is another.
SearchableProvider csEntry(
  String plugin, {
  String? provider,
  String? pluginName,
  SearchableState state = SearchableState.ready,
  Set<ProviderKind> kinds = kUndeclaredKinds,
}) {
  final id = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$plugin');
  return SearchableProvider(
    id: provider == null ? id.key : CloudStreamProviderId.format(id, provider),
    system: ExtensionSystem.cloudstream,
    plugin: id,
    provider: provider,
    name: provider ?? plugin,
    pluginName: pluginName,
    state: state,
    kinds: kinds,
  );
}

/// The Stremio add-on at `https://<host>/manifest.json`.
SearchableProvider addonEntry(
  String host, {
  SearchableState state = SearchableState.ready,
}) {
  final addon = ExtensionIds.stremio('https://$host/manifest.json');
  return SearchableProvider(
    id: 'stremio:${stremioAddonRef(addon)}',
    system: ExtensionSystem.stremio,
    plugin: addon,
    name: host,
    state: state,
  );
}

/// Nuvio's one entry, TMDB's section, as the view lists it while a scraper is
/// active (Ruling 3G-5).
const SearchableProvider nuvioEntry = SearchableProvider(
  id: kNuvioSectionId,
  system: ExtensionSystem.nuvio,
  plugin: ExtensionId(ExtensionSystem.nuvio, 'tmdb'),
  name: kNuvioSectionName,
  state: SearchableState.ready,
);

/// What a live-only provider's entry has for its kinds.
const Set<ProviderKind> liveKinds = {ProviderKind.live};

/// The choice of [entry] alone, and the scope a query runs under for it.
SearchChoice onlyOf(SearchableProvider entry) =>
    const SearchChoice().withOnly(entry);
SearchScope onlyScopeOf(SearchableProvider entry) =>
    SearchScope.only(entry.id, plugin: entry.plugin);

/// The view of [entries].
SearchableProviders viewOf(List<SearchableProvider> entries) =>
    SearchableProviders(List.unmodifiable(entries));

/// One provider's answer: [titles], each made a hit of [provider] when asked,
/// of its year in [years] by its title.
final class FakeAnswer implements ProviderAnswer {
  FakeAnswer(
    this.provider,
    this.titles, {
    this.years = const {},
    this.types = const {},
  });

  final Map<String, int> years;
  final Map<String, MultimediaContentType> types;

  final SearchableProvider provider;

  @override
  final List<String> titles;

  @override
  SearchHit hitAt(int index) {
    final title = titles[index];
    return SearchHit(
      title: title,
      target: ProviderTitle(
        provider.plugin,
        'https://site.test/${provider.plugin.id}/$index',
        provider: provider.provider,
        name: title,
      ),
      type: types[title],
      year: years[title],
    );
  }
}

/// One search a [FakeSearchSources] was asked; the test answers it.
final class FakeSearch {
  FakeSearch(this.provider, this.query, this.scope, this.priority);

  final SearchableProvider provider;
  final String query;
  final CallScope scope;

  /// The priority it was asked at.
  final CallPriority priority;
  final _answer = Completer<ProviderAnswer>();

  /// Whether the test has answered it.
  bool get answered => _answer.isCompleted;

  /// Answers [titles], each of its year in [years] and its type in [types].
  void answer(
    List<String> titles, {
    Map<String, int> years = const {},
    Map<String, MultimediaContentType> types = const {},
  }) => _answer.complete(
    FakeAnswer(provider, titles, years: years, types: types),
  );

  /// Fails with [failure].
  void fail(Object failure) => _answer.completeError(failure);

  Future<ProviderAnswer> get _future => _answer.future;
}

/// One Stremio search a [FakeSearchSources] was asked; the test gives its
/// catalogs' answers and closes it.
final class FakeStremioSearch {
  FakeStremioSearch(this.query, this.addons, this.scope);

  final String query;
  final Set<ExtensionId> addons;
  final CallScope scope;
  final _events = StreamController<CallResult<StremioSearchBatch>>();

  final _places = <ExtensionId, int>{};

  /// A catalog of [addon]'s answer: an item named for each of [names]. Its
  /// place is the next one of the add-on's, unless [place] says another.
  void batch(
    ExtensionId addon,
    List<String> names, {
    int? place,
  }) => _events.add(
    CallValue(
      addon,
      StremioSearchBatch(
        addon: StremioAddon(
          id: addon,
          manifestUrl: addon.id,
          manifest: const StremioManifest(name: 'Add-on'),
        ),
        catalog: const StremioCatalog(type: 'movie', id: 'top', name: 'Top'),
        place: place ?? _places.update(addon, (n) => n + 1, ifAbsent: () => 0),
        items: [
          for (final name in names)
            StremioMetaPreview(id: 'tt-$name', type: 'movie', name: name),
        ],
      ),
    ),
  );

  Future<void> close() => _events.close();
}

/// One TMDB search a [FakeSearchSources] was asked, for Nuvio's section; the
/// test answers it.
final class FakeTmdbSearch {
  FakeTmdbSearch(this.query, this.scope);

  final String query;
  final CallScope scope;
  final _answer = Completer<List<SearchHit>>();

  /// Whether the test has answered it.
  bool get answered => _answer.isCompleted;

  /// Answers a TMDB film of 2024 for each of [titles], its id its place,
  /// from 1.
  void answer(List<String> titles) => _answer.complete([
    for (final (index, title) in titles.indexed)
      SearchHit(
        title: title,
        target: TmdbTitle(TmdbKind.movie, index + 1, name: title),
        type: MultimediaContentType.movie,
        year: 2024,
      ),
  ]);

  /// Fails with [failure]: a `TmdbFailure` or `MetadataCancelled`, say.
  void fail(Object failure) => _answer.completeError(failure);

  Future<List<SearchHit>> get _future => _answer.future;
}

/// [SearchSources], faked: each search waits until the test answers it, and
/// each Stremio add-on is named for [catalogs] catalogs.
final class FakeSearchSources implements SearchSources {
  FakeSearchSources({this.catalogs = 1});

  /// How many catalogs each Stremio add-on is named for: the answers its
  /// section waits for. One unless the test says otherwise.
  final int catalogs;

  /// Whether TMDB's key reads set: true unless the test says otherwise, so
  /// a view that lists Nuvio's entry searches it.
  @override
  bool canSearchTmdb = true;

  /// Every search asked, in the order the fan-out let them in.
  final searches = <FakeSearch>[];

  /// Every Stremio search asked, in order.
  final stremio = <FakeStremioSearch>[];

  /// Every TMDB search asked, in order.
  final tmdb = <FakeTmdbSearch>[];

  /// The last search asked of [provider].
  FakeSearch searchOf(SearchableProvider provider) =>
      searches.lastWhere((search) => search.provider.id == provider.id);

  /// The providers asked so far, by id, in order.
  List<String> get asked => [for (final search in searches) search.provider.id];

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) {
    final search = FakeSearch(provider, query, scope, priority);
    searches.add(search);
    return search._future;
  }

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) => [
    for (var catalog = 0; catalog < catalogs; catalog++) ...addons,
  ];

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) {
    final search = FakeStremioSearch(query, addons, scope);
    stremio.add(search);
    return search._events.stream;
  }

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) => [
    for (final item in batch.items.take(kSearchSectionMax))
      SearchHit(
        title: item.name,
        target: StremioTitle(
          item.type,
          item.id,
          addonRef: stremioAddonRef(batch.addon.id),
          name: item.name,
        ),
      ),
  ];

  @override
  Future<List<SearchHit>> searchTmdb(String query, {required CallScope scope}) {
    final search = FakeTmdbSearch(query, scope);
    tmdb.add(search);
    return search._future;
  }
}

/// A phone of 4 GB, of the middle RAM class: the device facts under the
/// search screen unless a case gives its own, as `pumpRouterApp`'s app has
/// them. No TV-low rule takes it for TV-low, so a TV preset lays Search out
/// as a TV of another class does (plan 3G, Task 3G-15b).
const _phoneFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// The overrides that put [sources] and the views of [views] under the search
/// screen, with a scheduler of [limits], closed with its container, on a
/// device of [facts]: Search's results read TV-low from them (plan 3G, Task
/// 3G-15b), and the provider throws unset.
List<Override> searchOverrides({
  required FakeSearchSources sources,
  required Stream<SearchableProviders> views,
  LaneLimits limits = const LaneLimits(js: 2, cloudstream: 1, http: 4),
  DeviceFacts facts = _phoneFacts,
}) => [
  deviceFactsProvider.overrideWithValue(facts),
  searchSourcesProvider.overrideWithValue(sources),
  searchableProvidersProvider.overrideWith((ref) => views),
  extensionSchedulerProvider.overrideWith((ref) {
    final scheduler = LaneScheduler(limits: limits);
    ref.onDispose(scheduler.close);
    return scheduler;
  }),
];

/// Host checks a case sets, one a host ([put]) or several ([add]), in the
/// order first met, answered by [since] as the app's clearance answers: a
/// check counts from when it was last met, and one filed under `cs3` counts
/// for every CloudStream source ([HostCheck.metBy]). Each listen to
/// [changes], its cancel and each read are noted in [log], and each read's
/// time and sources too. Its changes fire when the case says ([emit]), and
/// each Verify waits until the case answers it ([answer]), or throws what the
/// case gives ([verifyThrows]).
/// Search reads [since] alone, so [latestFor] fails the case.
///
/// One for every search test (plan 3G, Task 3G-7; Ruling 3G-52; 3G-6b's
/// review, m-5), in place of a private copy each. Every host is made up.
final class FakeSearchHostChecks implements HostChecks {
  final _checks = <HostCheck>[];

  /// `listen`, `cancel` and `since`, in order.
  final log = <String>[];

  /// Each read's time, in order.
  final readTimes = <DateTime>[];

  /// Each read's sources, in order: null for a read of every source.
  final readSources = <Set<String>?>[];

  /// Each Verify asked, its host, in order.
  final verifyCalls = <String>[];

  /// What the last Verify of each host was given to ask whether the person is
  /// still there.
  final verifyWanted = <String, bool Function()?>{};

  /// Each host whose silence was taken back, in order.
  final unsilenceCalls = <String>[];

  final _listens = <MultiStreamController<void>>{};
  final _verifies = <String, Completer<bool>>{};

  /// The listens to [changes] open.
  int get listening => _listens.length;

  /// What each Verify throws, should a case set it, in place of waiting.
  Object? verifyThrows;

  /// [check] as its host's only check, in its host's place if it had one.
  void put(HostCheck check) {
    final at = _checks.indexWhere((kept) => kept.host == check.host);
    if (at < 0) {
      _checks.add(check);
      return;
    }
    _checks
      ..[at] = check
      ..removeWhere((kept) => kept.host == check.host && kept != check);
  }

  /// [checks] after those met before, a host's earlier checks kept, as the
  /// clearance keeps a host met again.
  void addAll(Iterable<HostCheck> checks) => _checks.addAll(checks);

  /// Fires [changes] for every listen open.
  void emit() {
    for (final listen in [..._listens]) {
      listen.add(null);
    }
  }

  /// Answers [host]'s Verify, which waits for it: whether it [cleared].
  void answer(String host, {required bool cleared}) =>
      _verifies.remove(host)!.complete(cleared);

  @override
  Stream<void> get changes => Stream<void>.multi((listen) {
    log.add('listen');
    _listens.add(listen);
    listen.onCancel = () {
      log.add('cancel');
      _listens.remove(listen);
    };
  });

  @override
  HostCheck? latestFor(String checkSource, {required DateTime since}) =>
      throw StateError('Search reads since alone');

  @override
  List<HostCheck> since(DateTime since, {Set<String>? sources}) {
    log.add('since');
    readTimes.add(since);
    readSources.add(sources == null ? null : {...sources});
    return [
      for (final check in _checks)
        if (!check.metAt.isBefore(since) &&
            (sources == null || sources.any(check.metBy)))
          check,
    ];
  }

  @override
  Future<bool> verify(String host, {bool Function()? stillWanted}) {
    verifyCalls.add(host);
    verifyWanted[host] = stillWanted;
    if (verifyThrows case final Object failure) return Future.error(failure);
    return (_verifies[host] = Completer<bool>()).future;
  }

  /// Takes [host]'s silence back and fires nothing, as the clearance does.
  @override
  void unsilence(String host) {
    unsilenceCalls.add(host);
    for (final (at, check) in _checks.indexed) {
      if (check.host == host) _checks[at] = check.standing(silenced: false);
    }
  }
}

/// A check as it was, with what a case changes of it.
extension HostCheckStanding on HostCheck {
  HostCheck standing({
    HostCheckState? state,
    DateTime? since,
    DateTime? metAt,
    String? elsewhere,
    bool? silenced,
    Set<String>? sources,
  }) => HostCheck(
    host: host,
    state: state ?? this.state,
    since: since ?? this.since,
    metAt: metAt ?? this.metAt,
    elsewhere: elsewhere ?? this.elsewhere,
    movedFrom: movedFrom,
    silenced: silenced ?? this.silenced,
    canUpdate: canUpdate,
    sources: sources ?? this.sources,
  );
}

/// When a check case's query is submitted ([submitCheckQuery]): the host
/// checks count from it.
///
/// It and the check cases' helpers after it are here for the screen's tests
/// that stand check rows (plan 3G, Task 3G-13), in place of a private copy
/// each.
final checkQueryAt = DateTime.utc(2026, 12, 4, 9);

/// [host]'s check at [state], met [minutes] after [checkQueryAt] by requests
/// of [entries]' providers: one wanting a person unless the case says
/// otherwise. A [nameless] one was met by a CloudStream extension that
/// couldn't be named, too.
HostCheck hostCheckOf(
  String host,
  List<SearchableProvider> entries, {
  HostCheckState state = HostCheckState.needsPerson,
  int minutes = 1,
  String? elsewhere,
  String? movedFrom,
  bool silenced = false,
  bool nameless = false,
  bool canUpdate = false,
}) {
  final metAt = checkQueryAt.add(Duration(minutes: minutes));
  return HostCheck(
    host: host,
    state: state,
    since: metAt,
    metAt: metAt,
    elsewhere: elsewhere,
    movedFrom: movedFrom,
    silenced: silenced,
    canUpdate: canUpdate,
    sources: {
      for (final entry in entries)
        checkSourceOfProvider(entry.plugin, entry.provider),
      if (nameless) 'cs3',
    },
  );
}

/// Submits "dune" through the search screen's controller at [checkQueryAt],
/// so the host checks the case sets count for it, and draws it.
Future<void> submitCheckQuery(WidgetTester tester) async {
  withClock(
    Clock.fixed(checkQueryAt),
    () => ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    ).read(searchScreenControllerProvider.notifier).submit('dune'),
  );
  await tester.pump();
}

/// The search screen's check section: its focus group, a list.
Finder findCheckSection({bool skipOffstage = true}) => find.byWidgetPredicate(
  (widget) =>
      widget is FocusGroup &&
      widget.id == 'search-checks' &&
      widget.kind == FocusGroupKind.list,
  description: 'the check section',
  skipOffstage: skipOffstage,
);

/// 3A's TMDB client with no key, over a scripted network that answers
/// nothing: the suggestion member a keystroke reaches asks nothing, whatever
/// key the build has.
///
/// Search's screen tests override it (plan 3G, Ruling 3G-80), so typing
/// there never reaches a real TMDB client.
final class KeylessTmdb {
  final adapter = ScriptedAdapter();

  late final Dio _dio = createSkyDio(const SkyHttpConfig())
    ..httpClientAdapter = adapter;

  late final TmdbClient client = TmdbClient(
    dio: () => _dio,
    apiKey: () => '',
    log: (_, _) {},
  );

  /// `tmdbClientProvider` giving [client].
  Override get override => tmdbClientProvider.overrideWith((ref) => client);
}

/// 3A's TMDB client with a made-up [key], over a scripted network that
/// answers what the case queues ([titles]) and notes what it is asked
/// ([asked]): KeylessTmdb's twin, for the suggestion member a keystroke
/// reaches (plan 3G, Task 3G-14, m3).
///
/// The key is made up, and a case reads it as a truth value alone: it is
/// never printed. A case may set it, to '' for a key that has gone, say.
final class KeyedTmdb {
  KeyedTmdb({this.key = 'made-up-tmdb-key-0001'});

  /// The key the client reads at each request.
  String key;

  final adapter = ScriptedAdapter();

  late final Dio _dio = createSkyDio(const SkyHttpConfig())
    ..httpClientAdapter = adapter;

  late final TmdbClient client = TmdbClient(
    dio: () => _dio,
    apiKey: () => key,
    log: (_, _) {},
  );

  /// `tmdbClientProvider` giving [client].
  Override get override => tmdbClientProvider.overrideWith((ref) => client);

  /// The query of each request sent, in order.
  List<String?> get asked => [
    for (final call in adapter.calls) call.uri.queryParameters['query'],
  ];

  /// Queues TMDB's answer of films titled [titles], in order
  /// ([tmdbTitlesAnswer]).
  void titles(List<String> titles) => adapter.enqueue(tmdbTitlesAnswer(titles));
}

/// TMDB's answer of films titled [titles], in order, one page of them, each
/// its place for its id, from 1.
ScriptedAnswer tmdbTitlesAnswer(List<String> titles) => ScriptedAnswer.json({
  'page': 1,
  'results': [
    for (final (n, title) in titles.indexed)
      {'id': n + 1, 'media_type': 'movie', 'title': title},
  ],
  'total_pages': 1,
  'total_results': titles.length,
});
