// Plan 3B (Task 3B-4; Ruling 3B-10; Review Focus 1): the grid page's
// controller. It asks for page 0 as it is built, with its source's own filter,
// then one page at a time as the page asks, and keeps what loaded when a later
// page fails. A filter change, the controller going away and a new source each
// cancel the page in flight, and a late answer is dropped.
//
// Plan 3E (Task 3E-1a; Rulings 3E-2 and 3E-3; I1, I2, M9 and N1; Review
// Focus 2 and 5): its list kept across a tab return. Every loaded state is
// written through to the kept lists under the page's route key, and any other
// forgets it; a fresh element starts from a list kept for its target, with no
// page asked, and a build run again for a new source starts page 0. A list
// 30 minutes old or more is asked again in the background, page by page, and
// replaces the old one whole. The state's generation moves at each
// replacement, outside its equality.
//
// The source is faked at the provider level: gridSourceProvider gives a
// FakeGridSource, whose pages the test answers. The kept lists are the app's
// own, with the app's memory-pressure bus, which needs a binding, so the file
// starts one. 3B's cases keep their expectations: the one that builds a
// controller again under a key it loaded clears the kept lists first, so that
// it pins the reload as before. The kept lists' cases run with the clock at
// 2026-11-27 10:00 until a case moves it.
//
// Plan 3G (Task 3G-9's fix round 1; Ruling 3G-69, I1 and I2): a Search
// section's grid over the real gridSourceProvider, in a container over the
// search fakes (test/support/search_fakes.dart). A section the view no longer
// lists comes back unavailable, its kept list gone, as 3E's provider section
// does; one whose plugin registers waits, and keeps its list on a tab return.
import 'dart:async' show Completer, StreamController, unawaited;
import 'dart:ui' show Locale;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueKey, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/browse/kept_lists.dart';
import 'package:skystream/common/browse/provider_section_source.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart' show SearchHit;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        searchableProvidersProvider;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProviders, homeProvidersProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/search/search_results.dart'
    show SearchResultsState, searchResultsProvider;
import 'package:skystream/common/search/search_section_grid_source.dart'
    show SearchSectionGridSource;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' as tk show LogLevel, TalkerData;

import '../../common/home/support/home_fakes.dart'
    show FakeHomeSources, FakeHostChecks, alphaBase;
import '../../support/fake_connection.dart';
import '../../support/grid_fakes.dart';
import '../../support/search_fakes.dart'
    show FakeSearchSources, csEntry, searchOverrides, skyEntry, viewOf;

const _target = ProviderSectionGrid(
  'home-providers',
  'trending',
  name: 'Trending',
);

/// The key of the route the grid page is on, which the page reads as
/// `FocusMemory.routeKeyOf` and keys its own list by (Ruling 3B-67).
const _page = ValueKey<String>('grid-page');

/// The extension a failure blames.
const _plugin = ExtensionId(ExtensionSystem.skystream, 'com.example.grid');

/// A filter row of three genres.
const _filters = [
  GridFilter(id: 'drama', label: 'Drama'),
  GridFilter(id: 'comedy', label: 'Comedy'),
  GridFilter(id: 'horror', label: 'Horror'),
];

/// A container whose gridSourceProvider gives [source] for every target, with
/// [_target]'s controller on [_page] listened to as its page listens,
/// recording each state it takes.
({ProviderContainer container, List<GridPageState> states}) _open(
  FakeGridSource source,
) {
  final container = ProviderContainer.test(
    overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
  );
  return (container: container, states: _listen(container));
}

/// Listens to [_target]'s controller on [_page] in [container], as the page
/// does, and gives the states it takes, the first included.
List<GridPageState> _listen(ProviderContainer container) {
  final states = <GridPageState>[];
  container.listen(
    gridPageControllerProvider(_target, _page),
    (_, next) => states.add(next),
    fireImmediately: true,
  );
  return states;
}

GridPageState _state(ProviderContainer container) =>
    container.read(gridPageControllerProvider(_target, _page));

GridPageController _controller(ProviderContainer container) =>
    container.read(gridPageControllerProvider(_target, _page).notifier);

/// What [request] asked for: its page, how many items came before it, and
/// its filter.
(int, int, String?) _asked(GridRequest request) =>
    (request.page, request.loaded, request.filter);

/// The warnings talker has logged since the test began, each record whole.
List<tk.TalkerData> _warnings() => [
  for (final data in talker.history)
    if (data.logLevel == tk.LogLevel.warning) data,
];

/// Checks that talker logged [failure] once, by its type alone (OV3 §2,
/// rule 3): the line names the type and the target's kind, and holds neither
/// [words] of the failure's message nor any field of [_target]; and no
/// exception, error or stack was handed over, which talker would print.
void _expectLoggedByType(
  Object failure, {
  required String words,
  required String reason,
}) {
  final logged = _warnings();
  expect(logged, hasLength(1), reason: reason);
  final data = logged.single;
  final line = data.message ?? '';
  expect(line, contains('${failure.runtimeType}'), reason: reason);
  expect(line, contains('ProviderSectionGrid'), reason: reason);
  for (final kept in [
    words,
    _target.provider,
    _target.section,
    _target.name!,
  ]) {
    expect(line, isNot(contains(kept)), reason: '$reason: $kept');
  }
  expect(data.exception, isNull, reason: '$reason: an exception handed over');
  expect(data.error, isNull, reason: '$reason: an error handed over');
  expect(data.stackTrace, isNull, reason: '$reason: a stack handed over');
}

/// [items] loaded, with [paging] after them, under [filter].
GridPageState _loaded(
  List<BrowseItem> items, {
  GridPaging paging = GridPaging.done,
  FailureReason? reason,
  String? filter,
}) => GridPageState(
  phase: GridPhase.loaded,
  items: items,
  paging: paging,
  reason: reason,
  filter: filter,
);

/// The site whose check the cases' pages wait for.
const _site = 'site.test';

/// A page that failed for [_site]'s check.
const _waits = GridFetchFailed(FailureReason.needsCheck, host: _site);

/// [host]'s check in [state], as [checks] have it from now on, told.
void _file(FakeHostChecks checks, HostCheckState state, {String host = _site}) {
  final at = DateTime(2026, 12, 23, 9);
  checks.checks
    ..removeWhere((check) => check.host == host)
    ..add(HostCheck(host: host, state: state, since: at, metAt: at));
  checks.emit();
}

/// [_open], with [_site]'s check waiting for a person among the app's host
/// checks.
({
  ProviderContainer container,
  List<GridPageState> states,
  FakeHostChecks checks,
})
_openChecked(FakeGridSource source) {
  final checks = FakeHostChecks();
  _file(checks, HostCheckState.needsPerson);
  final container = ProviderContainer.test(
    overrides: [
      gridSourceProvider.overrideWith((ref, target) => source),
      hostChecksProvider.overrideWithValue(checks),
    ],
  );
  return (container: container, states: _listen(container), checks: checks);
}

/// 2026-11-27 10:00: the clock in the kept lists' cases, at their start.
final _ten = DateTime(2026, 11, 27, 10);

/// [minutes] past 10:00 that day.
DateTime _past(int minutes) => _ten.add(Duration(minutes: minutes));

/// Runs [body] with the clock at 10:00 until it calls its `at` with another
/// time.
Future<void> _atTen(Future<void> Function(void Function(DateTime) at) body) {
  var now = _ten;
  return withClock(Clock(() => now), () => body((next) => now = next));
}

/// A container whose gridSourceProvider gives [source] for every target, and
/// whose kept lists are the app's own.
ProviderContainer _container(FakeGridSource source) => ProviderContainer.test(
  overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
);

/// A container whose gridSourceProvider gives, for every target, what
/// [sourceOf] returns as it builds, and whose kept lists are the app's own:
/// a case changes the source between builds, as a provider removed or
/// registered again while its grid is hidden does (Ruling 3E-31).
ProviderContainer _containerOf(GridSource Function() sourceOf) =>
    ProviderContainer.test(
      overrides: [gridSourceProvider.overrideWith((ref, target) => sourceOf())],
    );

/// The app's kept lists in [container].
KeptLists _kept(ProviderContainer container) =>
    container.read(keptListsProvider);

/// What [container] keeps for [_page].
KeptList? _keptOf(ProviderContainer container) => _kept(container).read(_page);

/// [items] as [_target]'s page keeps them: [pages] the next page's number,
/// [more] whether more may come, under [filter], page 0 landed at [at].
KeptList _keptList(
  List<BrowseItem> items, {
  required int pages,
  bool more = true,
  String? filter = 'drama',
  required DateTime at,
}) => KeptList(
  target: _target,
  items: items,
  pages: pages,
  more: more,
  filter: filter,
  fetchedAt: at,
);

/// Listens to [_target]'s controller on [_page] in [container], as the page
/// does, and gives the subscription.
ProviderSubscription<GridPageState> _show(ProviderContainer container) =>
    container.listen(gridPageControllerProvider(_target, _page), (_, _) {});

/// A tab switch away from the page [shown] listens for, and back: its
/// listener closes, the controller goes with it, and a new one is listened
/// to, a fresh element. Gives the new subscription and the states it takes,
/// the first included.
Future<(ProviderSubscription<GridPageState>, List<GridPageState>)> _switch(
  ProviderContainer container,
  ProviderSubscription<GridPageState> shown,
) async {
  final provider = gridPageControllerProvider(_target, _page);
  shown.close();
  await pumpEventQueue();
  expect(
    container.read(provider.exists),
    isFalse,
    reason: 'it went with the page',
  );
  final states = <GridPageState>[];
  final again = container.listen(
    provider,
    (_, next) => states.add(next),
    fireImmediately: true,
  );
  return (again, states);
}

/// Answers [source]'s page in flight with [items], with [more], and lets it
/// land.
Future<void> _answer(
  FakeGridSource source,
  List<BrowseItem> items, {
  bool more = true,
}) async {
  source.fetches.last.answer(items, more: more);
  await pumpEventQueue();
}

/// Loads [pages] pages of 40 items on [_page] in [container] from [source],
/// page 0 already asked for, each with more: what a person scrolled through.
/// Gives the items.
Future<List<BrowseItem>> _scrolled(
  FakeGridSource source,
  ProviderContainer container,
  int pages,
) async {
  for (var page = 0; page < pages; page++) {
    if (page > 0) _controller(container).loadMore();
    await _answer(source, gridItems(40, from: 40 * page));
  }
  return gridItems(40 * pages);
}

/// A Search section's grid (plan 3G, Ruling 3G-69): [target]'s page on
/// [_page] over the real gridSourceProvider, in a container over the search
/// fakes: the views a stream the case feeds ([give]), a holder that holds
/// [held], and the app in English. The kept lists are the app's own.
final class _SearchGrid {
  _SearchGrid(
    this.target, {
    SearchResultsState held = const SearchResultsState(),
    HostChecks? checks,
  }) {
    addTearDown(_views.close);
    container = ProviderContainer.test(
      overrides: [
        ...searchOverrides(sources: fake, views: _views.stream),
        if (checks != null) hostChecksProvider.overrideWithValue(checks),
        appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
        searchResultsProvider.overrideWithBuild((ref, _) => held),
      ],
    );
    // The app's others, which hear the view before any grid does.
    container.listen(searchableProvidersProvider, (_, _) {});
  }

  final SearchSectionGrid target;
  final fake = FakeSearchSources();
  final _views = StreamController<SearchableProviders>.broadcast();
  late final ProviderContainer container;

  /// The view of [entries] comes, and is heard.
  Future<void> give(List<SearchableProvider> entries) async {
    _views.add(viewOf(entries));
    await pumpEventQueue();
  }

  /// The page shows, a fresh element: its controller listened to as the
  /// page listens, and the states it takes, the first included.
  ({ProviderSubscription<GridPageState> page, List<GridPageState> states})
  show() {
    final states = <GridPageState>[];
    final page = container.listen(
      gridPageControllerProvider(target, _page),
      (_, next) => states.add(next),
      fireImmediately: true,
    );
    return (page: page, states: states);
  }

  /// A tab switch away from the page [shown] listens for: its listener
  /// closes, and the controller and the grid's source go with it.
  Future<void> hide(ProviderSubscription<GridPageState> shown) async {
    shown.close();
    await pumpEventQueue();
    expect(
      container.read(gridPageControllerProvider(target, _page).exists),
      isFalse,
      reason: 'the controller went with the page',
    );
    expect(
      container.read(gridSourceProvider(target).exists),
      isFalse,
      reason: 'and the source with it',
    );
  }

  /// The grid's state now.
  GridPageState get state =>
      container.read(gridPageControllerProvider(target, _page));

  /// Every source the grid is given from now, the first included, as its
  /// page hears them: a new one only when it differs (`==`).
  List<GridSource> sources() {
    final heard = <GridSource>[];
    container.listen(
      gridSourceProvider(target),
      (_, next) => heard.add(next),
      fireImmediately: true,
    );
    return heard;
  }

  /// What the app keeps for the page.
  KeptList? get kept => container.read(keptListsProvider).read(_page);

  /// Whether anything was asked of an extension or of TMDB.
  bool get askedAny =>
      fake.searches.isNotEmpty ||
      fake.stremio.isNotEmpty ||
      fake.tmdb.isNotEmpty;
}

/// What Search's holder keeps of `dune`: [entry]'s section, with a hit for
/// each of [titles].
SearchResultsState _heldDune(SearchableProvider entry, List<String> titles) =>
    SearchResultsState(
      query: 'dune',
      sections: [
        SearchSection(
          provider: entry,
          status: SearchSectionStatus.results,
          hits: [
            for (final (index, title) in titles.indexed)
              SearchHit(
                title: title,
                target: ProviderTitle(
                  entry.plugin,
                  'https://site.test/${entry.plugin.id}/$index',
                  provider: entry.provider,
                  name: title,
                ),
              ),
          ],
        ),
      ],
    );

/// The titles [state] shows, in order.
List<String> _titlesOf(GridPageState state) => [
  for (final item in state.items) item.title,
];

/// [entry]'s Search grid while its plugin registers, the view listing
/// [pending], the plugin's one plugin-wide entry, then [entry] with
/// [sibling], another provider of the plugin, once its providers are known
/// (Ruling 3G-69, I2).
Future<void> _waitsThenSearches({
  required SearchableProvider pending,
  required SearchableProvider entry,
  required SearchableProvider sibling,
}) async {
  final grid = _SearchGrid(SearchSectionGrid('dune', entry.id));
  final other = skyEntry('pkg-other');
  await grid.give([pending]);
  final sources = grid.sources();
  final (:page, :states) = grid.show();
  await pumpEventQueue();
  // Loading: no page answers, and the grid isn't unavailable.
  expect(states, const [GridPageState(phase: GridPhase.loading)]);
  expect(sources, hasLength(1));
  expect(sources.single, isA<SearchSectionGridSource>());
  expect(grid.askedAny, isFalse, reason: 'nothing to ask yet');

  // Another plugin's change builds nothing.
  await grid.give([pending, other]);
  expect(sources, hasLength(1), reason: "another plugin's change");
  expect(states, hasLength(1), reason: "another plugin's change");

  // The plugin's providers are known: its entry is listed. One source is
  // built again, and the page asks it: the section searched alone.
  await grid.give([entry, sibling, other]);
  expect(sources, hasLength(2), reason: 'one source built again');
  expect((sources.last as SearchSectionGridSource).entry, entry);
  expect(grid.fake.asked, [entry.id]);
  final search = grid.fake.searches.single;
  expect(search.query, 'dune');
  search.answer(['Dune', 'Dune: Part Two']);
  await pumpEventQueue();
  expect(grid.state.phase, GridPhase.loaded);
  expect(_titlesOf(grid.state), ['Dune', 'Dune: Part Two']);
  expect([
    for (final state in states) state.phase,
  ], isNot(contains(GridPhase.unavailable)));
  expect(sources, hasLength(2));
  page.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The controller logs a failure it does not know through talker, which
  // prints it outside a release build: the printing is kept out of the run,
  // and the tests that look read talker's history.
  setUp(() {
    talker.cleanHistory();
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = originalDebugPrint);
  });

  test("it loads page 0 at once with the source's initial filter: loading, "
      'then loaded with the items and paging more', () async {
    final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
    final (:container, :states) = _open(source);
    // Asked as the controller is built, with no wait.
    final request = source.requests.single;
    expect(_asked(request), (0, 0, 'drama'));
    expect(request.scope.isCancelled, isFalse);
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'drama'),
    );

    final items = gridItems(3);
    source.fetches.single.answer(items, more: true);
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded(items, paging: GridPaging.more, filter: 'drama'),
    );
    expect(
      _state(container).hashCode,
      _loaded(gridItems(3), paging: GridPaging.more, filter: 'drama').hashCode,
      reason: 'an equal state, its items a list of its own, hashes the same',
    );
    // The state is a value, which every case here compares by: each field
    // counts, the items one by one and in their order.
    final others = <String, GridPageState>{
      'other items': _loaded(
        gridItems(3, from: 1),
        paging: GridPaging.more,
        filter: 'drama',
      ),
      'the items in another order': _loaded(
        items.reversed.toList(),
        paging: GridPaging.more,
        filter: 'drama',
      ),
      'an item fewer': _loaded(
        items.take(2).toList(),
        paging: GridPaging.more,
        filter: 'drama',
      ),
      'a reason': _loaded(
        items,
        paging: GridPaging.more,
        reason: FailureReason.other,
        filter: 'drama',
      ),
      'another paging': _loaded(items, filter: 'drama'),
      'another filter': _loaded(
        items,
        paging: GridPaging.more,
        filter: 'comedy',
      ),
      'another phase': GridPageState(
        phase: GridPhase.failed,
        items: items,
        paging: GridPaging.more,
        filter: 'drama',
      ),
    };
    for (final MapEntry(key: what, value: other) in others.entries) {
      expect(_state(container), isNot(other), reason: what);
    }
    expect(states, [
      const GridPageState(phase: GridPhase.loading, filter: 'drama'),
      _loaded(items, paging: GridPaging.more, filter: 'drama'),
    ]);
    expect(source.fetches, hasLength(1), reason: 'nothing more is asked');
  });

  // Rulings 3B-48 and 3B-67: the family is keyed on the target and the page's
  // route key, so two pages of one target, a grid on a grid or one target on
  // two tabs, each keep their own list. The source stays the target's.
  test('two pages of one target each keep their own list, over the one source '
      'of the target: a filter and a later page on one leave the other as it '
      'was', () async {
    final source = FakeGridSource(filters: _filters);
    var sources = 0;
    final container = ProviderContainer.test(
      overrides: [
        gridSourceProvider.overrideWith((ref, target) {
          sources++;
          return source;
        }),
      ],
    );
    const other = ValueKey<String>('another grid page');
    final lower = gridPageControllerProvider(_target, _page);
    final upper = gridPageControllerProvider(_target, other);
    container
      ..listen(lower, (_, _) {})
      ..listen(upper, (_, _) {});
    // Each asks for its own page 0, from the one source.
    expect(source.requests.map(_asked), [(0, 0, null), (0, 0, null)]);
    expect(sources, 1, reason: "the target's source, built once");
    source.fetches[0].answer(gridItems(3), more: true);
    source.fetches[1].answer(gridItems(3, from: 100), more: true);
    await pumpEventQueue();
    expect(
      container.read(lower),
      _loaded(gridItems(3), paging: GridPaging.more),
    );
    expect(
      container.read(upper),
      _loaded(gridItems(3, from: 100), paging: GridPaging.more),
    );

    // A filter on the upper page reloads its list alone.
    container.read(upper.notifier).selectFilter('comedy');
    expect(_asked(source.requests.last), (0, 0, 'comedy'));
    source.fetches.last.answer(gridItems(2, from: 200));
    await pumpEventQueue();
    expect(
      container.read(upper),
      _loaded(gridItems(2, from: 200), filter: 'comedy'),
    );
    expect(
      container.read(lower),
      _loaded(gridItems(3), paging: GridPaging.more),
    );

    // The lower page's next page lands on its own list.
    container.read(lower.notifier).loadMore();
    expect(_asked(source.requests.last), (1, 3, null));
    source.fetches.last.answer(gridItems(3, from: 3));
    await pumpEventQueue();
    expect(container.read(lower), _loaded(gridItems(6)));
    expect(
      container.read(upper),
      _loaded(gridItems(2, from: 200), filter: 'comedy'),
    );
    expect(sources, 1);
  });

  test('a page 0 with no items and no more is empty', () async {
    final source = FakeGridSource(filters: _filters, initialFilter: 'comedy');
    final (:container, states: _) = _open(source);
    source.fetches.single.answer(const []);
    await pumpEventQueue();
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.empty, filter: 'comedy'),
    );

    // Items with no more are loaded, and done.
    final full = FakeGridSource();
    final (container: fullContainer, states: _) = _open(full);
    final items = gridItems(2);
    full.fetches.single.answer(items);
    await pumpEventQueue();
    expect(_state(fullContainer), _loaded(items));

    // No items but more is not empty: it is loaded, with nothing yet, so the
    // page's pager asks for the next page, which loadMore fetches.
    final later = FakeGridSource();
    final (container: laterContainer, states: _) = _open(later);
    later.fetches.single.answer(const [], more: true);
    await pumpEventQueue();
    expect(_state(laterContainer), _loaded(const [], paging: GridPaging.more));
    _controller(laterContainer).loadMore();
    expect(_asked(later.requests.last), (1, 0, null));
  });

  test('GridUnavailable is unavailable', () async {
    final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
    final (:container, :states) = _open(source);
    source.fetches.single.fail(const GridUnavailable());
    await pumpEventQueue();
    const unavailable = GridPageState(
      phase: GridPhase.unavailable,
      filter: 'drama',
    );
    expect(_state(container), unavailable);
    expect(states, hasLength(2));
    // Nothing more is asked for there.
    _controller(container)
      ..loadMore()
      ..retry();
    expect(source.fetches, hasLength(1));
    expect(_state(container), unavailable);
    expect(_warnings(), isEmpty, reason: 'no failure to log');

    // A provider section's own source is unavailable too, for a provider the
    // Home-providers view can't show (plan 3E, Ruling 3E-16): the target's
    // names none.
    final real = ProviderContainer.test(
      overrides: [
        homeProvidersProvider.overrideWithValue(
          const AsyncData(HomeProviders([])),
        ),
      ],
    );
    final page = real.listen(
      gridPageControllerProvider(_target, _page),
      (_, _) {},
    );
    expect(page.read(), const GridPageState(phase: GridPhase.loading));
    await pumpEventQueue();
    expect(
      real.read(gridPageControllerProvider(_target, _page)),
      const GridPageState(phase: GridPhase.unavailable),
    );

    // So is a source whose fetch throws at once, not in a future: it lands
    // after the build, as any failure does.
    final throwing = FakeGridSource.throwsAtOnce();
    final atOnce = ProviderContainer.test(
      overrides: [gridSourceProvider.overrideWith((ref, target) => throwing)],
    );
    final atOncePage = atOnce.listen(
      gridPageControllerProvider(_target, _page),
      (_, _) {},
    );
    expect(atOncePage.read(), const GridPageState(phase: GridPhase.loading));
    await pumpEventQueue();
    expect(
      atOnce.read(gridPageControllerProvider(_target, _page)),
      const GridPageState(phase: GridPhase.unavailable),
    );
  });

  test("a failed page 0 is failed with its reason: GridFetchFailed's, an "
      "ExtensionFailure's through failureReasonOf, and other for anything "
      'else, logged by its type', () async {
    final cases = <(String, Object, FailureReason)>[
      (
        'GridFetchFailed, offline',
        const GridFetchFailed(FailureReason.offline),
        FailureReason.offline,
      ),
      (
        'GridFetchFailed, a check',
        const GridFetchFailed(FailureReason.needsCheck),
        FailureReason.needsCheck,
      ),
      (
        'GridFetchFailed, other',
        const GridFetchFailed(FailureReason.other),
        FailureReason.other,
      ),
      (
        'a timeout',
        const ExtensionTimedOut(_plugin, Duration(seconds: 20)),
        FailureReason.timeout,
      ),
      (
        'a check',
        const ExtensionNeedsPerson(_plugin, 'site.test'),
        FailureReason.needsCheck,
      ),
      (
        'the network',
        const ExtensionNetworkFailed(_plugin, 'no route to host'),
        FailureReason.offline,
      ),
      (
        'a crash',
        const ExtensionCrashed(_plugin, 'the worker stopped'),
        FailureReason.other,
      ),
      (
        'anything else',
        const FormatException('a message with private words'),
        FailureReason.other,
      ),
      ('an Error', StateError('more private words'), FailureReason.other),
    ];
    for (final (what, failure, reason) in cases) {
      talker.cleanHistory();
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final (:container, states: _) = _open(source);
      source.fetches.single.fail(failure);
      await pumpEventQueue();
      expect(
        _state(container),
        GridPageState(phase: GridPhase.failed, reason: reason, filter: 'drama'),
        reason: what,
      );
      if (failure is GridFailure || failure is ExtensionFailure) {
        expect(_warnings(), isEmpty, reason: '$what: a known failure');
      } else {
        _expectLoggedByType(failure, words: 'private words', reason: what);
      }
      container.dispose();
    }
  });

  // Plan 3I, decision 22: with nothing to show, the device is asked whether it
  // has a connection at all.
  group('with nothing to show', () {
    late FakeConnection device;

    setUp(() => device = FakeConnection()..use());

    /// What leaves a grid with nothing, each from the page in flight.
    final ends =
        <String, Future<void> Function(ProviderContainer, FakeGridSource)>{
          'a failed page 0': (_, source) async => source.fetches.last.fail(
            const GridFetchFailed(FailureReason.other),
          ),
          'an empty page 0': (_, source) async =>
              source.fetches.last.answer(const []),
          'an empty page 1 after an empty page 0': (container, source) async {
            await _answer(source, const []);
            _controller(container).loadMore();
            source.fetches.last.answer(const [], more: true);
          },
          'a failed page 1 after an empty page 0': (container, source) async {
            await _answer(source, const []);
            _controller(container).loadMore();
            source.fetches.last.fail(
              const GridFetchFailed(FailureReason.other),
            );
          },
        };

    test('it is asked once, and the grid loads until it answers; without a '
        'connection the list has failed for that, and Retry asks page 0 '
        'again', () async {
      for (final MapEntry(key: what, value: end) in ends.entries) {
        device
          ..asks = 0
          ..holds = true;
        final source = FakeGridSource(filters: _filters);
        final (:container, :states) = _open(source);
        await end(container, source);
        final before = _state(container);
        expect(before.items, isEmpty, reason: what);
        await pumpEventQueue();
        expect(_state(container), before, reason: '$what: until it answers');
        expect(device.asks, 1, reason: what);

        device.land(offline: true);
        await pumpEventQueue();
        final shown = _state(container);
        expect(
          (shown.phase, shown.offline),
          (GridPhase.failed, true),
          reason: what,
        );
        _controller(container).retry();
        expect(_state(container).offline, isFalse, reason: what);
        expect(_asked(source.requests.last), (0, 0, null), reason: what);
        container.dispose();
      }
    });

    test('with a connection it is what its source said', () async {
      for (final MapEntry(key: what, value: end) in ends.entries) {
        final source = FakeGridSource();
        final (:container, states: _) = _open(source);
        await end(container, source);
        await pumpEventQueue();
        expect(
          _state(container),
          what.startsWith('a failed')
              ? const GridPageState(
                  phase: GridPhase.failed,
                  reason: FailureReason.other,
                )
              : const GridPageState(phase: GridPhase.empty),
          reason: what,
        );
        container.dispose();
      }
    });

    test(
      'a list with items, and a grid that is not there, ask nothing',
      () async {
        device.offline = true;
        final source = FakeGridSource();
        final (:container, states: _) = _open(source);
        final items = gridItems(3);
        await _answer(source, items);
        _controller(container).loadMore();
        source.fetches.last.fail(const GridFetchFailed(FailureReason.timeout));
        await pumpEventQueue();
        expect(
          _state(container),
          _loaded(
            items,
            paging: GridPaging.failed,
            reason: FailureReason.timeout,
          ),
        );
        final gone = FakeGridSource();
        final (container: goneContainer, states: _) = _open(gone);
        gone.fetches.single.fail(const GridUnavailable());
        await pumpEventQueue();
        expect(_state(goneContainer).phase, GridPhase.unavailable);
        expect(device.asks, 0);
      },
    );

    // Many an extension catches its network's errors and gives an empty page.
    test('a later page with no items has failed without a connection, and is '
        'asked again; with one it ends the list', () async {
      device.offline = true;
      final source = FakeGridSource();
      final (:container, states: _) = _open(source);
      final items = gridItems(3);
      await _answer(source, items);
      _controller(container).loadMore();
      await _answer(source, const [], more: false);
      expect(
        _state(container),
        _loaded(
          items,
          paging: GridPaging.failed,
          reason: FailureReason.offline,
        ),
      );

      device.offline = false;
      _controller(container).retry();
      expect(source.requests.last.page, 1);
      expect(source.requests.last.loaded, 3);
      await _answer(source, const [], more: false);
      expect(_state(container), _loaded(items));
    });

    test(
      'an answer after another filter was picked is nobody\'s, nor one after '
      'the page went',
      () async {
        device.holds = true;
        final source = FakeGridSource(filters: _filters);
        final (:container, :states) = _open(source);
        source.fetches.last.answer(const []);
        await pumpEventQueue();
        _controller(container).selectFilter('comedy');
        device.land(offline: true);
        await pumpEventQueue();
        expect(
          _state(container),
          const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
        );

        source.fetches.last.answer(const []);
        await pumpEventQueue();
        final count = states.length;
        container.dispose();
        device.land(offline: true);
        await pumpEventQueue();
        expect(states, hasLength(count));
      },
    );

    test('a background refresh that comes back with none leaves the list '
        'without a connection, and empties it with one', () {
      return _atTen((at) async {
        for (final offline in [true, false]) {
          final source = FakeGridSource();
          final container = _container(source);
          final shown = _show(container);
          final items = gridItems(4);
          await _answer(source, items, more: false);
          at(_past(31));
          await _switch(container, shown);
          expect(source.requests.last.background, isTrue);
          device.offline = offline;
          await _answer(source, const [], more: false);
          expect(
            _state(container),
            offline
                ? _loaded(items)
                : const GridPageState(phase: GridPhase.empty),
          );
          container.dispose();
          at(_ten);
        }
      });
    });
  });

  // Ruling 3B-41 (I2), amending Ruling 3B-10: a cancel the controller asked
  // for changes nothing, and one it didn't ask for, such as a plugin's slot
  // closing mid-call, is a failure with Retry, as 2J's title page reads it.
  test('a cancel the controller asked for changes nothing; one it did not ask '
      "for is a failure, page 0's or a later page's, and retry asks for it "
      'again', () async {
    const cancelled = ExtensionCancelled(_plugin);
    final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
    final (:container, :states) = _open(source);

    // Asked for, on page 0: a filter change cancels it, and its call ends.
    final first = source.fetches[0];
    _controller(container).selectFilter('comedy');
    expect(first.request.scope.isCancelled, isTrue);
    var count = states.length;
    first.fail(cancelled);
    await pumpEventQueue();
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
    );
    expect(states, hasLength(count), reason: 'no state for an asked cancel');

    // Not asked for, on page 0: failed, for no reason it can name.
    expect(source.fetches[1].request.scope.isCancelled, isFalse);
    source.fetches[1].fail(cancelled);
    await pumpEventQueue();
    expect(
      _state(container),
      const GridPageState(
        phase: GridPhase.failed,
        reason: FailureReason.other,
        filter: 'comedy',
      ),
    );
    _controller(container).retry();
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
    );
    expect(_asked(source.requests[2]), (0, 0, 'comedy'));
    final items = gridItems(3);
    source.fetches[2].answer(items, more: true);
    await pumpEventQueue();

    // Asked for, on a later page: a filter change cancels it.
    _controller(container).loadMore();
    final later = source.fetches[3];
    _controller(container).selectFilter('horror');
    expect(later.request.scope.isCancelled, isTrue);
    count = states.length;
    later.fail(cancelled);
    await pumpEventQueue();
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'horror'),
    );
    expect(states, hasLength(count), reason: 'no state for an asked cancel');

    // Not asked for, on a later page: the items kept, paging failed, and
    // retry asks for that page again.
    source.fetches[4].answer(items, more: true);
    await pumpEventQueue();
    _controller(container).loadMore();
    source.fetches[5].fail(cancelled);
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded(
        items,
        paging: GridPaging.failed,
        reason: FailureReason.other,
        filter: 'horror',
      ),
    );
    _controller(container).retry();
    expect(
      _state(container),
      _loaded(items, paging: GridPaging.loading, filter: 'horror'),
    );
    expect(_asked(source.requests[6]), (1, 3, 'horror'));
    final more = gridItems(2, from: 3);
    source.fetches[6].answer(more);
    await pumpEventQueue();
    expect(_state(container), _loaded([...items, ...more], filter: 'horror'));
    expect(
      _warnings(),
      isEmpty,
      reason: 'a cancel is an extension failure, named by its reason',
    );
  });

  test('loadMore fetches the next page with the count loaded so far, and '
      'appends it, then done when the source says no more', () async {
    final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
    final (:container, :states) = _open(source);
    final page0 = gridItems(3);
    source.fetches[0].answer(page0, more: true);
    await pumpEventQueue();

    _controller(container).loadMore();
    expect(
      _state(container),
      _loaded(page0, paging: GridPaging.loading, filter: 'drama'),
    );
    final second = source.requests[1];
    expect(_asked(second), (1, 3, 'drama'));
    expect(second.scope.isCancelled, isFalse);
    expect(
      identical(second.scope, source.requests[0].scope),
      isFalse,
      reason: 'a scope per page',
    );

    final page1 = gridItems(2, from: 3);
    source.fetches[1].answer(page1, more: true);
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded([...page0, ...page1], paging: GridPaging.more, filter: 'drama'),
    );

    _controller(container).loadMore();
    expect(_asked(source.requests[2]), (2, 5, 'drama'));
    final page2 = gridItems(1, from: 5);
    source.fetches[2].answer(page2);
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded([...page0, ...page1, ...page2], filter: 'drama'),
    );
    expect(states.map((state) => state.paging), [
      GridPaging.done, // loading page 0
      GridPaging.more,
      GridPaging.loading,
      GridPaging.more,
      GridPaging.loading,
      GridPaging.done,
    ]);
  });

  test('loadMore does nothing while a page loads, after the last page, or '
      'before page 0 lands', () async {
    final source = FakeGridSource();
    final (:container, states: _) = _open(source);
    final controller = _controller(container);

    controller.loadMore();
    expect(source.fetches, hasLength(1), reason: 'before page 0 lands');
    expect(_state(container), const GridPageState(phase: GridPhase.loading));

    final page0 = gridItems(3);
    source.fetches[0].answer(page0, more: true);
    await pumpEventQueue();
    controller
      ..loadMore()
      ..loadMore()
      ..loadMore();
    expect(source.fetches, hasLength(2), reason: 'while a page loads');
    expect(_state(container), _loaded(page0, paging: GridPaging.loading));

    final page1 = gridItems(2, from: 3);
    source.fetches[1].answer(page1);
    await pumpEventQueue();
    controller.loadMore();
    expect(source.fetches, hasLength(2), reason: 'after the last page');
    expect(_state(container), _loaded([...page0, ...page1]));

    // Nor where page 0 left no grid.
    final ends = <String, void Function(FakeGridFetch)>{
      'empty': (fetch) => fetch.answer(const []),
      'failed': (fetch) =>
          fetch.fail(const GridFetchFailed(FailureReason.offline)),
      'unavailable': (fetch) => fetch.fail(const GridUnavailable()),
    };
    for (final MapEntry(key: what, value: end) in ends.entries) {
      final other = FakeGridSource();
      final (container: otherContainer, states: _) = _open(other);
      end(other.fetches.single);
      await pumpEventQueue();
      _controller(otherContainer).loadMore();
      expect(other.fetches, hasLength(1), reason: what);
    }
  });

  // Plan 3S, Task 3S-16.
  group("a page that waits for a site's check", () {
    test('has its host; Verify asks for that one, and once it clears the grid '
        'asks page 0 again, once', () async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final (:container, :states, :checks) = _openChecked(source);
      expect(checks.listening, isFalse, reason: 'nothing waits yet');
      source.fetches.single.fail(_waits);
      await pumpEventQueue();
      expect(
        states.last,
        const GridPageState(
          phase: GridPhase.failed,
          reason: FailureReason.needsCheck,
          host: _site,
          filter: 'drama',
        ),
      );
      expect('${states.last} $_waits', isNot(contains(_site)));

      // The check's page opens, and the person passes it.
      final passed = Completer<bool>();
      checks.verifyAnswer = (_) => passed.future;
      final answer = _controller(container).verify();
      expect(checks.verifyCalls, [_site]);
      // Pressed again while the page loads: no second one after it.
      final again = _controller(container).verify();
      expect(checks.verifyCalls, [_site]);
      _file(checks, HostCheckState.opening);
      await pumpEventQueue();
      expect(states.last.phase, GridPhase.failed, reason: 'while it is open');
      expect(source.fetches, hasLength(1));
      _file(checks, HostCheckState.cleared);
      passed.complete(true);
      expect(await answer, isTrue);
      expect(await again, isTrue);
      checks.emit();
      await pumpEventQueue();
      expect(
        [for (final request in source.requests) _asked(request)],
        [(0, 0, 'drama'), (0, 0, 'drama')],
      );
      expect(states.last.phase, GridPhase.loading);
      expect(states.last.host, isNull);
      expect(checks.listening, isFalse, reason: 'it waits for none now');
      source.fetches.last.answer(gridItems(2));
      await pumpEventQueue();
      expect(_state(container), _loaded(gridItems(2), filter: 'drama'));
    });

    test(
      "shows the check's page only while the person is on the grid's",
      () async {
        final source = FakeGridSource();
        final checks = FakeHostChecks();
        final container = ProviderContainer.test(
          overrides: [
            gridSourceProvider.overrideWith((ref, target) => source),
            hostChecksProvider.overrideWithValue(checks),
          ],
        );
        final page = container.listen(
          gridPageControllerProvider(_target, _page),
          (_, _) {},
        );
        source.fetches.single.fail(_waits);
        await pumpEventQueue();
        unawaited(_controller(container).verify());
        final isWanted = checks.verifyWanted[_site]!;
        expect(isWanted(), isTrue);
        page.pause();
        expect(isWanted(), isFalse, reason: 'a page covers it');
        page.resume();
        expect(isWanted(), isTrue);
        page.close();
        await pumpEventQueue();
        expect(isWanted(), isFalse, reason: 'left');
      },
    );

    test('keeps its items on a later page, and is asked again where it stood, '
        'also when the check clears elsewhere in the app', () async {
      final source = FakeGridSource();
      final (:container, states: _, :checks) = _openChecked(source);
      source.fetches.single.answer(gridItems(3), more: true);
      await pumpEventQueue();
      _controller(container).loadMore();
      source.fetches.last.fail(_waits);
      await pumpEventQueue();
      final failed = _state(container);
      expect(
        [failed.phase, failed.paging, failed.host, failed.items.length],
        [GridPhase.loaded, GridPaging.failed, _site, 3],
      );

      _file(checks, HostCheckState.cleared);
      await pumpEventQueue();
      expect(checks.verifyCalls, isEmpty);
      expect(_asked(source.requests.last), (1, 3, null));
      expect(source.fetches, hasLength(3));
      source.fetches.last.answer(gridItems(3, from: 3));
      await pumpEventQueue();
      expect(_state(container), _loaded(gridItems(6)));
    });

    test('stays as it is while the check is closed or fails, or another one '
        'clears', () async {
      final source = FakeGridSource();
      final (:container, :states, :checks) = _openChecked(source);
      source.fetches.single.fail(_waits);
      await pumpEventQueue();
      final shown = states.length;
      expect(await _controller(container).verify(), isFalse);
      // Closed: a press opens it again.
      expect(await _controller(container).verify(), isFalse);
      expect(checks.verifyCalls, [_site, _site]);
      for (final state in HostCheckState.values) {
        if (state != HostCheckState.cleared) _file(checks, state);
      }
      _file(checks, HostCheckState.cleared, host: 'other.test');
      await pumpEventQueue();
      expect(states, hasLength(shown));
      expect(source.fetches, hasLength(1));
      // Not given up on: this one still counts.
      _file(checks, HostCheckState.cleared);
      await pumpEventQueue();
      expect(source.fetches, hasLength(2));
    });

    test('that a Retry has asked again asks nothing more as the check clears, '
        'while it loads or with its titles up', () async {
      for (final landed in [false, true]) {
        final source = FakeGridSource();
        final (:container, states: _, :checks) = _openChecked(source);
        source.fetches.single.fail(_waits);
        await pumpEventQueue();
        _controller(container).retry();
        if (landed) {
          source.fetches.last.answer(gridItems(2));
          await pumpEventQueue();
        }
        final before = _state(container);
        _file(checks, HostCheckState.cleared);
        await pumpEventQueue();
        expect(_state(container), before, reason: 'landed: $landed');
        expect(source.fetches, hasLength(2), reason: 'landed: $landed');
        expect(await _controller(container).verify(), isFalse);
        expect(checks.verifyCalls, isEmpty);
      }
    });

    test(
      'whose check clears while the device is asked for its connection is '
      'asked again as it fails; with no connection it waits for none',
      () async {
        for (final offline in [false, true]) {
          final connection = FakeConnection()
            ..use()
            ..holds = true;
          final source = FakeGridSource();
          final (:container, states: _, :checks) = _openChecked(source);
          source.fetches.single.fail(_waits);
          await pumpEventQueue();
          expect(connection.asks, 1);
          _file(checks, HostCheckState.cleared);
          connection.land(offline: offline);
          await pumpEventQueue();
          final now = _state(container);
          expect(source.fetches, hasLength(offline ? 1 : 2));
          expect(now.phase, offline ? GridPhase.failed : GridPhase.loading);
          expect(now.offline, offline);
          expect(now.host, isNull);
          expect(checks.listening, isFalse);
        }
      },
    );

    test(
      'and is left while the check is open asks nothing as it clears',
      () async {
        final source = FakeGridSource();
        final checks = FakeHostChecks();
        _file(checks, HostCheckState.needsPerson);
        final container = ProviderContainer.test(
          overrides: [
            gridSourceProvider.overrideWith((ref, target) => source),
            hostChecksProvider.overrideWithValue(checks),
          ],
        );
        final page = _show(container);
        source.fetches.single.fail(_waits);
        await pumpEventQueue();
        final passed = Completer<bool>();
        checks.verifyAnswer = (_) => passed.future;
        unawaited(_controller(container).verify());
        expect(checks.listening, isTrue);
        page.close();
        await pumpEventQueue();
        expect(checks.listening, isFalse);
        _file(checks, HostCheckState.cleared);
        passed.complete(true);
        await pumpEventQueue();
        expect(source.fetches, hasLength(1));
      },
    );

    test("is a search's section too: its provider's own check, and no other's, "
        'has the section searched again', () async {
      final entry = skyEntry('pkg-a', sub: 'one', name: 'Alpha');
      final checks = FakeHostChecks();
      final grid = _SearchGrid(
        SearchSectionGrid('dune', entry.id),
        checks: checks,
      );
      void file(String host, HostCheckState state, String? provider) {
        final at = DateTime(2026, 12, 23, 9, checks.checks.length);
        checks.checks
          ..removeWhere((check) => check.host == host)
          ..add(
            HostCheck(
              host: host,
              state: state,
              since: at,
              metAt: at,
              sources: {checkSourceOfProvider(entry.plugin, provider)},
            ),
          );
        checks.emit();
      }

      await grid.give([entry]);
      final (:page, states: _) = grid.show();
      await pumpEventQueue();
      file(_site, HostCheckState.needsPerson, 'one');
      file('other.test', HostCheckState.needsPerson, 'two');
      grid.fake.searches.single.fail(
        ExtensionNeedsPerson(entry.plugin, 'www.site.test'),
      );
      await pumpEventQueue();
      expect(
        [grid.state.phase, grid.state.reason, grid.state.host],
        [GridPhase.failed, FailureReason.needsCheck, _site],
      );
      file(_site, HostCheckState.cleared, 'one');
      await pumpEventQueue();
      expect(grid.fake.searches, hasLength(2));
      grid.fake.searches.last.answer(['Dune']);
      await pumpEventQueue();
      expect(_titlesOf(grid.state), ['Dune']);
      page.close();
    });

    test('with no host to verify is as it was: Retry alone', () async {
      final source = FakeGridSource();
      final (:container, :states, :checks) = _openChecked(source);
      source.fetches.single.fail(const ExtensionNeedsPerson(_plugin, _site));
      await pumpEventQueue();
      expect(states.last.reason, FailureReason.needsCheck);
      expect(states.last.host, isNull);
      expect(checks.listening, isFalse);
      expect(await _controller(container).verify(), isFalse);
      _file(checks, HostCheckState.cleared);
      await pumpEventQueue();
      expect(source.fetches, hasLength(1));
    });
  });

  test('a later page that fails keeps the items with paging failed and its '
      'reason, and retry fetches that page again', () async {
    final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
    final (:container, states: _) = _open(source);
    final page0 = gridItems(3);
    source.fetches[0].answer(page0, more: true);
    await pumpEventQueue();
    _controller(container).loadMore();
    source.fetches[1].fail(const GridFetchFailed(FailureReason.timeout));
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded(
        page0,
        paging: GridPaging.failed,
        reason: FailureReason.timeout,
        filter: 'drama',
      ),
    );
    _controller(container).loadMore();
    expect(source.fetches, hasLength(2), reason: 'Retry is how, not loadMore');

    _controller(container).retry();
    expect(
      _state(container),
      _loaded(page0, paging: GridPaging.loading, filter: 'drama'),
    );
    final again = source.requests[2];
    expect(_asked(again), (1, 3, 'drama'));
    expect(identical(again.scope, source.requests[1].scope), isFalse);
    _controller(container).retry();
    expect(source.fetches, hasLength(3), reason: 'nothing while it loads');

    // An ExtensionFailure's reason, through failureReasonOf.
    source.fetches[2].fail(const ExtensionNetworkFailed(_plugin, 'reset'));
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded(
        page0,
        paging: GridPaging.failed,
        reason: FailureReason.offline,
        filter: 'drama',
      ),
    );

    // Anything else is other, logged by its type alone.
    _controller(container).retry();
    expect(_asked(source.requests[3]), (1, 3, 'drama'));
    final unknown = StateError('private words');
    source.fetches[3].fail(unknown);
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded(
        page0,
        paging: GridPaging.failed,
        reason: FailureReason.other,
        filter: 'drama',
      ),
    );
    _expectLoggedByType(unknown, words: 'private words', reason: 'page 1');

    _controller(container).retry();
    final page1 = gridItems(2, from: 3);
    source.fetches[4].answer(page1, more: true);
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded([...page0, ...page1], paging: GridPaging.more, filter: 'drama'),
    );
    _controller(container).loadMore();
    expect(_asked(source.requests[5]), (2, 5, 'drama'));
  });

  // Ruling 3B-46, as Ruling 3B-67 rules it: an empty later page ends the
  // list, whatever its source says of more. A source that answered empty
  // pages with more would otherwise be asked again after every frame.
  test(
    'a later page with no items ends the list, whatever it says of more: '
    'paging done, its items kept as they were, and nothing more asked',
    () async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final (:container, :states) = _open(source);
      final page0 = gridItems(3);
      source.fetches[0].answer(page0, more: true);
      await pumpEventQueue();
      final shown = _state(container).items;
      _controller(container).loadMore();
      source.fetches[1].answer(const [], more: true);
      await pumpEventQueue();
      expect(_state(container), _loaded(page0, filter: 'drama'));
      // The list is the one shown: the grid has no card to build again.
      expect(identical(_state(container).items, shown), isTrue);
      _controller(container)
        ..loadMore()
        ..retry();
      expect(source.fetches, hasLength(2), reason: 'nothing more is asked');
      expect(states.last, _loaded(page0, filter: 'drama'));
    },
  );

  test('a list with no items when paging ends is empty: an empty page 0 with '
      'more, then an empty page 1 with more or without', () async {
    for (final more in [true, false]) {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final (:container, states: _) = _open(source);
      source.fetches[0].answer(const [], more: true);
      await pumpEventQueue();
      expect(
        _state(container),
        _loaded(const [], paging: GridPaging.more, filter: 'drama'),
      );
      _controller(container).loadMore();
      expect(_asked(source.requests[1]), (1, 0, 'drama'));
      source.fetches[1].answer(const [], more: more);
      await pumpEventQueue();
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.empty, filter: 'drama'),
        reason: 'page 1 said more: $more',
      );
      _controller(container).loadMore();
      expect(source.fetches, hasLength(2), reason: 'more: $more');
    }
  });

  test('a list with no items whose next page fails is failed with that '
      "page's reason, and retry loads page 0 again", () async {
    final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
    final (:container, states: _) = _open(source);
    source.fetches[0].answer(const [], more: true);
    await pumpEventQueue();
    _controller(container).loadMore();
    source.fetches[1].fail(const GridFetchFailed(FailureReason.timeout));
    await pumpEventQueue();
    expect(
      _state(container),
      const GridPageState(
        phase: GridPhase.failed,
        reason: FailureReason.timeout,
        filter: 'drama',
      ),
    );
    _controller(container).retry();
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'drama'),
    );
    expect(_asked(source.requests[2]), (0, 0, 'drama'));
    expect(source.requests[1].scope.isCancelled, isTrue);
    source.fetches[2].answer(gridItems(2));
    await pumpEventQueue();
    expect(_state(container), _loaded(gridItems(2), filter: 'drama'));
  });

  test(
    'retry of a list that came empty loads it again, from loading',
    () async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final (:container, states: _) = _open(source);
      source.fetches.single.answer(const []);
      await pumpEventQueue();
      _controller(container).retry();
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.loading, filter: 'drama'),
      );
      expect(source.fetches, hasLength(2));
    },
  );

  test('retry after a failed page 0 loads it again, from loading', () async {
    final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
    final (:container, :states) = _open(source);
    _controller(container).retry();
    expect(source.fetches, hasLength(1), reason: 'nothing while it loads');

    final first = source.fetches[0];
    first.fail(const GridFetchFailed(FailureReason.offline));
    await pumpEventQueue();
    expect(
      _state(container),
      const GridPageState(
        phase: GridPhase.failed,
        reason: FailureReason.offline,
        filter: 'drama',
      ),
    );

    _controller(container).retry();
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'drama'),
    );
    final again = source.requests[1];
    expect(_asked(again), (0, 0, 'drama'));
    expect(identical(again.scope, first.request.scope), isFalse);
    expect(again.scope.isCancelled, isFalse);

    final items = gridItems(4);
    source.fetches[1].answer(items, more: true);
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded(items, paging: GridPaging.more, filter: 'drama'),
    );
    expect(states.map((state) => state.phase), [
      GridPhase.loading,
      GridPhase.failed,
      GridPhase.loading,
      GridPhase.loaded,
    ]);
    _controller(container).retry();
    expect(source.fetches, hasLength(2), reason: 'nothing once loaded');
  });

  test('selectFilter cancels the page in flight, empties the grid and loads '
      'page 0 with the filter; the same filter again does nothing', () async {
    final source = FakeGridSource(filters: _filters);
    final (:container, states: _) = _open(source);
    source.fetches[0].answer(gridItems(3), more: true);
    await pumpEventQueue();
    _controller(container).loadMore();
    final inFlight = source.requests[1];

    _controller(container).selectFilter('drama');
    expect(inFlight.scope.isCancelled, isTrue);
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'drama'),
    );
    final drama = source.requests[2];
    expect(_asked(drama), (0, 0, 'drama'));
    expect(drama.scope.isCancelled, isFalse);

    _controller(container).selectFilter('drama');
    expect(source.fetches, hasLength(3), reason: 'the same filter again');
    expect(drama.scope.isCancelled, isFalse);

    final items = gridItems(2, from: 10);
    source.fetches[2].answer(items);
    await pumpEventQueue();
    expect(_state(container), _loaded(items, filter: 'drama'));
    _controller(container).selectFilter('drama');
    expect(source.fetches, hasLength(3), reason: 'once loaded too');
    expect(drama.scope.isCancelled, isFalse, reason: 'a shown page keeps it');

    // Back to All loads page 0 with no filter; All again does nothing. The
    // old grid's last page can give nothing more: its scope is cancelled.
    _controller(container).selectFilter(null);
    expect(_state(container), const GridPageState(phase: GridPhase.loading));
    expect(_asked(source.requests[3]), (0, 0, null));
    expect(drama.scope.isCancelled, isTrue);
    _controller(container).selectFilter(null);
    expect(source.fetches, hasLength(4));

    // From a failed page 0 too.
    source.fetches[3].fail(const GridFetchFailed(FailureReason.offline));
    await pumpEventQueue();
    _controller(container).selectFilter('horror');
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'horror'),
    );
    expect(_asked(source.requests[4]), (0, 0, 'horror'));

    // A listener that picks another filter as the grid empties has the last
    // word: the page it emptied for is already in flight, and is cancelled.
    final relay = FakeGridSource(filters: _filters);
    final (container: relayContainer, states: _) = _open(relay);
    relayContainer.listen(gridPageControllerProvider(_target, _page), (
      _,
      next,
    ) {
      if (next.phase == GridPhase.loading && next.filter == 'drama') {
        _controller(relayContainer).selectFilter('comedy');
      }
    });
    _controller(relayContainer).selectFilter('drama');
    expect(
      _state(relayContainer),
      const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
    );
    expect(relay.requests.map(_asked), [
      (0, 0, null),
      (0, 0, 'drama'),
      (0, 0, 'comedy'),
    ]);
    expect(relay.requests.map((request) => request.scope.isCancelled), [
      true,
      true,
      false,
    ]);
    final comedy = gridItems(2, from: 30);
    relay.fetches[2].answer(comedy);
    await pumpEventQueue();
    expect(_state(relayContainer), _loaded(comedy, filter: 'comedy'));
  });

  test(
    'a result that comes after its scope was cancelled is dropped',
    () async {
      final source = FakeGridSource(filters: _filters);
      final (:container, :states) = _open(source);
      final first = source.fetches[0];
      _controller(container).selectFilter('drama');
      expect(first.request.scope.isCancelled, isTrue);
      final count = states.length;

      first.answer(gridItems(3), more: true);
      await pumpEventQueue();
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.loading, filter: 'drama'),
      );
      expect(states, hasLength(count), reason: 'a late page');

      _controller(container).selectFilter('comedy');
      source.fetches[1].fail(const GridFetchFailed(FailureReason.offline));
      await pumpEventQueue();
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
        reason: 'a late failure',
      );

      // The page in flight still lands.
      final items = gridItems(2);
      source.fetches[2].answer(items, more: true);
      await pumpEventQueue();
      expect(
        _state(container),
        _loaded(items, paging: GridPaging.more, filter: 'comedy'),
      );

      // A scope cancelled by anyone drops its page, though it is the latest.
      _controller(container).loadMore();
      final next = source.fetches[3];
      next.request.scope.cancel();
      next.answer(gridItems(2, from: 2));
      await pumpEventQueue();
      expect(
        _state(container),
        _loaded(items, paging: GridPaging.loading, filter: 'comedy'),
      );
    },
  );

  test('the controller going away cancels the page in flight', () async {
    final source = FakeGridSource();
    final container = ProviderContainer.test(
      overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
    );
    final page = container.listen(
      gridPageControllerProvider(_target, _page),
      (_, _) {},
    );
    final first = source.fetches.single;
    expect(first.request.scope.isCancelled, isFalse);

    page.close();
    await pumpEventQueue();
    expect(first.request.scope.isCancelled, isTrue);
    // A late answer lands nowhere, and throws nothing.
    first.answer(gridItems(3), more: true);
    await pumpEventQueue();

    // A later page in flight goes the same way.
    final again = container.listen(
      gridPageControllerProvider(_target, _page),
      (_, _) {},
    );
    expect(_asked(source.requests[1]), (0, 0, null), reason: 'a new page');
    source.fetches[1].answer(gridItems(3), more: true);
    await pumpEventQueue();
    _controller(container).loadMore();
    final later = source.fetches[2];
    expect(_asked(later.request), (1, 3, null));
    again.close();
    await pumpEventQueue();
    expect(later.request.scope.isCancelled, isTrue);
    // Its call ends cancelled, as a cancelled call does: dropped too.
    later.fail(const ExtensionCancelled(_plugin));
    await pumpEventQueue();

    // So does the last page that landed (Ruling 3B-41, M2). A source ends
    // its calls before it answers, so a landed page's scope holds nothing;
    // it is kept while the page shows, cancelled once the next page lands,
    // and the last one as the controller goes.
    //
    // Page 0 landed on this key above, so its list is kept (plan 3E): it is
    // cleared, so that the controller built again loads page 0 as before.
    container.read(keptListsProvider).clear();
    final shown = container.listen(
      gridPageControllerProvider(_target, _page),
      (_, _) {},
    );
    final page0 = source.fetches[3];
    page0.answer(gridItems(3), more: true);
    await pumpEventQueue();
    expect(page0.request.scope.isCancelled, isFalse, reason: 'shown');
    _controller(container).loadMore();
    final page1 = source.fetches[4];
    expect(_asked(page1.request), (1, 3, null));
    page1.answer(gridItems(2, from: 3));
    await pumpEventQueue();
    expect(page0.request.scope.isCancelled, isTrue, reason: 'page 1 landed');
    expect(page1.request.scope.isCancelled, isFalse, reason: 'shown');
    shown.close();
    await pumpEventQueue();
    expect(page1.request.scope.isCancelled, isTrue, reason: 'gone');
  });

  test('a new source restarts from page 0', () async {
    final first = FakeGridSource(filters: _filters, initialFilter: 'drama');
    final second = FakeGridSource(initialFilter: 'comedy');
    final sources = [first, second];
    var built = 0;
    final container = ProviderContainer.test(
      overrides: [
        gridSourceProvider.overrideWith((ref, target) => sources[built++]),
      ],
    );
    final states = _listen(container);
    first.fetches[0].answer(gridItems(3), more: true);
    await pumpEventQueue();
    _controller(container).loadMore();
    final inFlight = first.fetches[1];

    container.invalidate(gridSourceProvider(_target));
    await pumpEventQueue();
    expect(inFlight.request.scope.isCancelled, isTrue);
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
    );
    expect(states.last, _state(container));
    expect(_asked(second.requests.single), (0, 0, 'comedy'));

    // The old source's late page is dropped, and it is asked nothing more.
    inFlight.answer(gridItems(2, from: 3));
    await pumpEventQueue();
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
    );

    final items = gridItems(5, from: 20);
    second.fetches[0].answer(items, more: true);
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded(items, paging: GridPaging.more, filter: 'comedy'),
    );
    _controller(container).loadMore();
    expect(_asked(second.requests[1]), (1, 5, 'comedy'));
    expect(first.fetches, hasLength(2));

    // An old page that settles in the same turn as the source changes, before
    // the controller has built again, is dropped as well: page 0 or a later
    // one, an answer or a failure.
    final races = <String, (bool, void Function(FakeGridFetch))>{
      'a later page answering': (true, (fetch) => fetch.answer(gridItems(2))),
      'a later page failing': (
        true,
        (fetch) => fetch.fail(const GridFetchFailed(FailureReason.offline)),
      ),
      'page 0 answering': (false, (fetch) => fetch.answer(gridItems(2))),
      'page 0 failing': (false, (fetch) => fetch.fail(StateError('late'))),
    };
    for (final MapEntry(key: what, value: (later, settle)) in races.entries) {
      talker.cleanHistory();
      final old = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final next = FakeGridSource(initialFilter: 'comedy');
      final queue = [old, next];
      var given = 0;
      final raced = ProviderContainer.test(
        overrides: [
          gridSourceProvider.overrideWith((ref, target) => queue[given++]),
        ],
      );
      final racedStates = _listen(raced);
      if (later) {
        old.fetches[0].answer(gridItems(3, from: 50), more: true);
        await pumpEventQueue();
        _controller(raced).loadMore();
      }
      raced.invalidate(gridSourceProvider(_target));
      settle(old.fetches.last);
      await pumpEventQueue();
      expect(
        _state(raced),
        const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
        reason: what,
      );
      expect(
        racedStates.last,
        const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
        reason: '$what: no state after it',
      );
      expect(_asked(next.requests.single), (0, 0, 'comedy'), reason: what);
      expect(_warnings(), isEmpty, reason: '$what: nothing logged');
      final items = gridItems(4, from: 70);
      next.fetches.single.answer(items, more: true);
      await pumpEventQueue();
      expect(
        _state(raced),
        _loaded(items, paging: GridPaging.more, filter: 'comedy'),
        reason: what,
      );
      _controller(raced).loadMore();
      expect(_asked(next.requests.last), (1, 4, 'comedy'), reason: what);
      raced.dispose();
    }

    // A source provider that runs again and gives the same source restarts
    // nothing: only a new source does.
    final same = FakeGridSource();
    var runs = 0;
    final sameContainer = ProviderContainer.test(
      overrides: [
        gridSourceProvider.overrideWith((ref, target) {
          runs++;
          return same;
        }),
      ],
    );
    _listen(sameContainer);
    same.fetches[0].answer(gridItems(3), more: true);
    await pumpEventQueue();
    _controller(sameContainer).loadMore();
    sameContainer.invalidate(gridSourceProvider(_target));
    await pumpEventQueue();
    expect(runs, 2, reason: 'the source provider ran again');
    expect(
      _state(sameContainer),
      _loaded(gridItems(3), paging: GridPaging.loading),
    );
    expect(same.fetches, hasLength(2));
    expect(same.fetches[1].request.scope.isCancelled, isFalse);
  });

  // Ruling 3B-41 (I1): a SynchronousFuture is a legal answer, as a source's
  // cache may give, and its await resumes inside the caller. Each page lands
  // after the turn that asked for it all the same: never within the build,
  // nor within the call whose state would then be set over it.
  test('a source that answers at once, with a SynchronousFuture, lands like '
      'any other, after the turn that asked: page 0, a later page and a '
      'filter change', () async {
    final source = FakeGridSource.answersAtOnce();
    final container = ProviderContainer.test(
      overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
    );
    final states = _listen(container);

    // Page 0, asked for in the build.
    expect(states, [const GridPageState(phase: GridPhase.loading)]);
    await pumpEventQueue();
    final page0 = FakeGridSource.atOnceItems(0, null);
    expect(_state(container), _loaded(page0, paging: GridPaging.more));

    // A later page: loadMore shows it loading, and it lands after.
    _controller(container).loadMore();
    expect(_state(container), _loaded(page0, paging: GridPaging.loading));
    await pumpEventQueue();
    final page1 = FakeGridSource.atOnceItems(1, null);
    expect(
      _state(container),
      _loaded([...page0, ...page1], paging: GridPaging.more),
    );

    // A filter change: the grid empties, and page 0 under the filter lands
    // after.
    _controller(container).selectFilter('drama');
    expect(
      _state(container),
      const GridPageState(phase: GridPhase.loading, filter: 'drama'),
    );
    await pumpEventQueue();
    expect(
      _state(container),
      _loaded(
        FakeGridSource.atOnceItems(0, 'drama'),
        paging: GridPaging.more,
        filter: 'drama',
      ),
    );
    expect(source.requests.map(_asked), [
      (0, 0, null),
      (1, 2, null),
      (0, 0, 'drama'),
    ]);
    expect(states, [
      const GridPageState(phase: GridPhase.loading),
      _loaded(page0, paging: GridPaging.more),
      _loaded(page0, paging: GridPaging.loading),
      _loaded([...page0, ...page1], paging: GridPaging.more),
      const GridPageState(phase: GridPhase.loading, filter: 'drama'),
      _loaded(
        FakeGridSource.atOnceItems(0, 'drama'),
        paging: GridPaging.more,
        filter: 'drama',
      ),
    ]);
  });

  // Plan 3E, Ruling 3E-3: the write-through. Every loaded state with items
  // is kept under the page's route key: the items, the next page's number,
  // whether more may come, the filter, and when page 0 landed.
  test("a loaded grid is kept under its route's key: its items, the next "
      'page, more, its filter and when page 0 landed', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      _show(container);
      expect(_keptOf(container), isNull, reason: 'nothing while page 0 loads');
      final page0 = gridItems(40);
      await _answer(source, page0);
      expect(_keptOf(container), _keptList(page0, pages: 1, at: _ten));
      expect(
        identical(_keptOf(container)!.items, _state(container).items),
        isTrue,
        reason: "the state's own list, never a copy",
      );

      // A later page keeps page 0's time: page 0 alone stamps the list.
      at(_past(5));
      _controller(container).loadMore();
      final page1 = gridItems(20, from: 40);
      await _answer(source, page1, more: false);
      expect(
        _keptOf(container),
        _keptList([...page0, ...page1], pages: 2, more: false, at: _ten),
      );
      expect((_kept(container).length, _kept(container).itemCount), (1, 60));
    });
  });

  test('a controller built again under the same key starts from its kept '
      'list, loaded, and asks no page', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final page0 = gridItems(40);
      await _answer(source, page0);
      final (_, states) = await _switch(container, shown);
      expect(states, [
        _loaded(page0, paging: GridPaging.more, filter: 'drama'),
      ]);
      expect(source.fetches, hasLength(1), reason: 'no page asked');

      // A list that ended comes back done, and asks nothing more.
      final ended = FakeGridSource();
      final endedContainer = _container(ended);
      final endedShown = _show(endedContainer);
      await _answer(ended, gridItems(7), more: false);
      final (_, endedStates) = await _switch(endedContainer, endedShown);
      expect(endedStates, [_loaded(gridItems(7))]);
      _controller(endedContainer).loadMore();
      expect(ended.fetches, hasLength(1));
    });
  });

  test('it pages on from the kept list: loadMore asks the next page with the '
      'kept count loaded', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final page0 = gridItems(40);
      await _answer(source, page0);
      final (_, states) = await _switch(container, shown);

      _controller(container).loadMore();
      final request = source.requests.last;
      expect(_asked(request), (1, 40, 'drama'));
      expect(request.background, isFalse, reason: 'a person scrolled to it');
      expect(
        _state(container),
        _loaded(page0, paging: GridPaging.loading, filter: 'drama'),
      );
      final page1 = gridItems(20, from: 40);
      await _answer(source, page1, more: false);
      expect(_state(container), _loaded([...page0, ...page1], filter: 'drama'));
      expect(
        _keptOf(container),
        _keptList([...page0, ...page1], pages: 2, more: false, at: _ten),
      );
      expect(states.map((state) => state.paging), [
        GridPaging.more,
        GridPaging.loading,
        GridPaging.done,
      ]);
    });
  });

  test('a kept list of another target is not used: page 0 is asked', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      _kept(container).keep(
        _page,
        KeptList(
          target: const ProviderSectionGrid(
            'home-providers',
            'popular',
            name: 'Popular',
          ),
          items: gridItems(40),
          pages: 1,
          more: true,
          filter: 'drama',
          fetchedAt: _ten,
        ),
      );
      final states = _listen(container);
      expect(states, [
        const GridPageState(phase: GridPhase.loading, filter: 'drama'),
      ]);
      expect(_asked(source.requests.single), (0, 0, 'drama'));
      expect(
        _keptOf(container),
        isNull,
        reason: "one list a page: its page 0 loading forgets the other's",
      );
      final items = gridItems(5, from: 100);
      await _answer(source, items, more: false);
      expect(
        _keptOf(container),
        _keptList(items, pages: 1, more: false, at: _ten),
      );
    });
  });

  // I1: a build run again on the same element, for a new source, reads
  // nothing kept, so it starts page 0 as 3B's "a new source restarts from
  // page 0" pins; and it cancels a background refresh.
  test('a new source restarts from page 0 and forgets the kept list', () {
    return _atTen((at) async {
      var source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = ProviderContainer.test(
        overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
      );
      final shown = _show(container);
      final controller = _controller(container);
      await _answer(source, gridItems(40));
      expect(_keptOf(container), isNotNull);

      final second = source = FakeGridSource(initialFilter: 'comedy');
      container.invalidate(gridSourceProvider(_target));
      await pumpEventQueue();
      expect(
        identical(_controller(container), controller),
        isTrue,
        reason: 'the same element, built again',
      );
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
      );
      expect(_asked(second.requests.single), (0, 0, 'comedy'));
      expect(_keptOf(container), isNull);
      // The new source's page 0 is kept as it lands.
      final comedy = gridItems(30, from: 200);
      await _answer(second, comedy, more: false);
      expect(
        _keptOf(container),
        _keptList(comedy, pages: 1, more: false, filter: 'comedy', at: _ten),
      );

      // A new source during a background refresh cancels it, and the list
      // it was refreshing goes.
      at(_past(31));
      await _switch(container, shown);
      final refresh = second.fetches.last;
      expect(refresh.request.background, isTrue);
      expect(_asked(refresh.request), (0, 0, 'comedy'));
      final third = source = FakeGridSource(initialFilter: 'horror');
      container.invalidate(gridSourceProvider(_target));
      await pumpEventQueue();
      expect(refresh.request.scope.isCancelled, isTrue);
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.loading, filter: 'horror'),
      );
      expect(_asked(third.requests.single), (0, 0, 'horror'));
      expect(_keptOf(container), isNull);
      // Its late page lands nowhere.
      refresh.answer(gridItems(30, from: 500));
      await pumpEventQueue();
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.loading, filter: 'horror'),
      );
      expect(_keptOf(container), isNull);
    });
  });

  test('a filter change, and page 0 asked again by a retry, forget the kept '
      'list until the new list lands', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      await _answer(source, gridItems(40));
      expect(_keptOf(container), isNotNull);

      _controller(container).selectFilter('comedy');
      expect(
        _keptOf(container),
        isNull,
        reason: 'the old list goes as the grid empties',
      );
      // A switch before comedy's page 0 lands never brings the old list
      // back: the grid loads page 0 again, under the source's own filter.
      final (_, states) = await _switch(container, shown);
      expect(states, [
        const GridPageState(phase: GridPhase.loading, filter: 'drama'),
      ]);
      expect(source.requests.map(_asked), [
        (0, 0, 'drama'),
        (0, 0, 'comedy'),
        (0, 0, 'drama'),
      ]);

      // A failed page 0 keeps nothing, nor does its retry until it lands.
      source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
      await pumpEventQueue();
      expect(_keptOf(container), isNull, reason: 'failed');
      _controller(container).retry();
      expect(_asked(source.requests.last), (0, 0, 'drama'));
      expect(_keptOf(container), isNull, reason: 'page 0 asked again');
      final items = gridItems(10, from: 100);
      await _answer(source, items, more: false);
      expect(
        _keptOf(container),
        _keptList(items, pages: 1, more: false, at: _ten),
      );
    });
  });

  test('a later page loading or failed is kept as more', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final page0 = gridItems(40);
      await _answer(source, page0);
      final kept = _keptList(page0, pages: 1, at: _ten);

      _controller(container).loadMore();
      expect(_state(container).paging, GridPaging.loading);
      expect(_keptOf(container), kept, reason: 'page 1 loading');
      source.fetches.last.fail(const GridFetchFailed(FailureReason.timeout));
      await pumpEventQueue();
      expect(_state(container).paging, GridPaging.failed);
      expect(_keptOf(container), kept, reason: 'page 1 failed');

      // So the grid comes back with more, and its pager asks page 1 again.
      final (_, states) = await _switch(container, shown);
      expect(states, [
        _loaded(page0, paging: GridPaging.more, filter: 'drama'),
      ]);
      _controller(container).loadMore();
      expect(_asked(source.requests.last), (1, 40, 'drama'));
    });
  });

  test('an empty, failed or unavailable grid keeps nothing', () {
    return _atTen((at) async {
      final ends = <String, void Function(FakeGridFetch)>{
        'empty': (fetch) => fetch.answer(const []),
        'failed': (fetch) =>
            fetch.fail(const GridFetchFailed(FailureReason.offline)),
        'unavailable': (fetch) => fetch.fail(const GridUnavailable()),
        'loaded with nothing yet': (fetch) =>
            fetch.answer(const [], more: true),
      };
      for (final MapEntry(key: what, value: end) in ends.entries) {
        final source = FakeGridSource(
          filters: _filters,
          initialFilter: 'drama',
        );
        final container = _container(source);
        final shown = _show(container);
        end(source.fetches.single);
        await pumpEventQueue();
        expect(_kept(container).length, 0, reason: what);
        // So a return loads page 0 again.
        final (_, states) = await _switch(container, shown);
        expect(states, [
          const GridPageState(phase: GridPhase.loading, filter: 'drama'),
        ], reason: what);
        expect(source.fetches, hasLength(2), reason: what);
        container.dispose();
      }
    });
  });

  // I2: the generation moves at each replacement of the grid's list, and at
  // nothing else.
  test("the state's generation moves at page 0's landing and at the "
      "background refresh's, and not at a later page", () {
    return _atTen((at) async {
      var source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = ProviderContainer.test(
        overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
      );
      final shown = _show(container);
      int generation() => _state(container).generation;
      expect(generation(), 0, reason: 'page 0 loading');
      await _answer(source, gridItems(40));
      expect(generation(), 1, reason: "page 0's landing");

      _controller(container).loadMore();
      expect(generation(), 1, reason: 'a later page loading');
      source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
      await pumpEventQueue();
      expect(generation(), 1, reason: 'a later page failed');
      _controller(container).retry();
      await _answer(source, gridItems(40, from: 40));
      expect(generation(), 1, reason: 'a later page appended');

      _controller(container).selectFilter('comedy');
      expect(generation(), 1, reason: 'page 0 loading under a filter');
      await _answer(source, gridItems(40, from: 200));
      expect(generation(), 2, reason: "a filter's page 0");

      _controller(container).selectFilter('horror');
      source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
      await pumpEventQueue();
      expect(generation(), 2, reason: 'a failed page 0');
      _controller(container).retry();
      final horror = gridItems(40, from: 300);
      await _answer(source, horror);
      expect(generation(), 3, reason: "a retry's page 0");

      // A fresh element starts again from 0, and its refresh's landing moves
      // it, though the new list equals the old: an equal state, which nobody
      // is told of, while the kept list is stamped all the same.
      at(_past(31));
      final (_, states) = await _switch(container, shown);
      expect(generation(), 0, reason: 'a fresh element, from its kept list');
      await _answer(source, horror);
      expect(generation(), 1, reason: "the refresh's landing");
      expect(states, hasLength(1), reason: 'an equal state: nobody is told');
      expect(
        _keptOf(container),
        _keptList(horror, pages: 1, filter: 'horror', at: _past(31)),
      );

      source = FakeGridSource(initialFilter: 'drama');
      container.invalidate(gridSourceProvider(_target));
      await pumpEventQueue();
      expect(generation(), 1, reason: "a new source's page 0 loading");
      await _answer(source, gridItems(3), more: false);
      expect(generation(), 2, reason: "a new source's page 0");
    });
  });

  // N1: so 3B's expectations, which give no generation, still hold.
  test('two states that differ only in generation are equal, with one hash '
      'code', () {
    final first = GridPageState(
      phase: GridPhase.loaded,
      items: gridItems(3),
      paging: GridPaging.more,
      filter: 'drama',
      generation: 1,
    );
    final second = GridPageState(
      phase: GridPhase.loaded,
      items: gridItems(3),
      paging: GridPaging.more,
      filter: 'drama',
      generation: 2,
    );
    expect(first, second);
    expect(first.hashCode, second.hashCode);
    expect((first.generation, second.generation), (1, 2));
    expect(
      const GridPageState(phase: GridPhase.loading).generation,
      0,
      reason: '0 unless given',
    );
  });

  test('a kept list older than 30 minutes shows at once, and its pages are '
      'asked again one at a time; the new list replaces it whole when the '
      'last lands, stamped then', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final old = await _scrolled(source, container, 3);
      expect(_keptOf(container), _keptList(old, pages: 3, at: _ten));

      // At 10:31 it is older: shown at once, and asked again behind it. The
      // boundary, 30 minutes exactly, is the next case's (Ruling 3E-30(a)).
      at(_past(31));
      var (back, states) = await _switch(container, shown);
      expect(states, [
        _loaded(old, paging: GridPaging.more, filter: 'drama'),
      ], reason: 'the kept items, at once');
      List<(int, int, String?)> refreshed() =>
          source.requests.skip(3).map(_asked).toList();
      expect(refreshed(), [(0, 0, 'drama')], reason: 'one page at a time');
      final fresh = gridItems(120, from: 1000);
      await _answer(source, fresh.sublist(0, 40));
      expect(refreshed(), [(0, 0, 'drama'), (1, 40, 'drama')]);
      await _answer(source, fresh.sublist(40, 80));
      expect(refreshed(), [
        (0, 0, 'drama'),
        (1, 40, 'drama'),
        (2, 80, 'drama'),
      ]);
      expect(states, hasLength(1), reason: 'nothing replaced before the last');
      expect(_keptOf(container), _keptList(old, pages: 3, at: _ten));
      await _answer(source, fresh.sublist(80));
      expect(states, [
        _loaded(old, paging: GridPaging.more, filter: 'drama'),
        _loaded(fresh, paging: GridPaging.more, filter: 'drama'),
      ], reason: 'replaced whole, once');
      expect(_keptOf(container), _keptList(fresh, pages: 3, at: _past(31)));
      expect(source.fetches, hasLength(6), reason: 'nothing more asked');
      _controller(container).loadMore();
      expect(_asked(source.requests.last), (
        3,
        120,
        'drama',
      ), reason: 'it pages on from the new list');

      // Then is when the last page lands: a refresh that takes two minutes
      // is stamped at its end.
      await _answer(source, gridItems(10, from: 1120), more: false);
      at(_past(62));
      (back, states) = await _switch(container, back);
      for (var page = 0; page < 3; page++) {
        await _answer(source, gridItems(40, from: 2000 + 40 * page));
      }
      at(_past(64));
      await _answer(source, gridItems(10, from: 2120), more: false);
      expect(
        _keptOf(container),
        _keptList(
          gridItems(130, from: 2000),
          pages: 4,
          more: false,
          at: _past(64),
        ),
      );
    });
  });

  // Ruling 3E-30(a): one rule for Home and the grids. 3D's feed refreshes
  // once it is 30 minutes old or more (kHomeFeedMaxAge; Ruling 3D-16, "at
  // least"), and so does a kept list.
  test('a kept list 30 minutes old or more is stale: built at 10:30 exactly '
      'its pages are asked again, and at 10:29:59 it comes back as it is', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final old = await _scrolled(source, container, 2);
      expect(_keptOf(container), _keptList(old, pages: 2, at: _ten));

      // At 10:29:59 the list is a second short of 30 minutes old: it comes
      // back with no page asked.
      at(_ten.add(const Duration(minutes: 29, seconds: 59)));
      var (back, states) = await _switch(container, shown);
      expect(states, [_loaded(old, paging: GridPaging.more, filter: 'drama')]);
      expect(source.fetches, hasLength(2), reason: 'nothing asked');

      // At 10:30 it is 30 minutes old: shown at once, and asked again behind
      // it, at background priority.
      at(_past(30));
      (back, states) = await _switch(container, back);
      expect(states, [_loaded(old, paging: GridPaging.more, filter: 'drama')]);
      expect(
        [
          for (final request in source.requests.skip(2))
            (_asked(request), request.background),
        ],
        [((0, 0, 'drama'), true)],
        reason: "the refresh's page 0",
      );
    });
  });

  // M9: a refresh nobody waits for asks at background priority, through its
  // requests, and a person's pages never do.
  test('a background refresh asks each page with background set, and a '
      "person's pages ask without it", () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      await _scrolled(source, container, 2);
      expect(source.requests.map((request) => request.background), [
        false,
        false,
      ], reason: "a person's pages");

      at(_past(31));
      await _switch(container, shown);
      await _answer(source, gridItems(40, from: 500));
      await _answer(source, gridItems(40, from: 540));
      expect(source.requests.skip(2).map((request) => request.background), [
        true,
        true,
      ], reason: "the refresh's pages");
      // Named in a request's text.
      expect(
        '${source.requests[2]}',
        'GridRequest(page: 0, loaded: 0, filter: drama, background: true)',
      );
      expect(
        '${source.requests[0]}',
        'GridRequest(page: 0, loaded: 0, filter: drama, background: false)',
      );

      // A person's again once it has landed.
      _controller(container)
        ..loadMore()
        ..selectFilter('comedy');
      expect(
        [
          for (final request in source.requests.skip(4))
            (request.background, _asked(request)),
        ],
        [(false, (2, 80, 'drama')), (false, (0, 0, 'comedy'))],
      );
    });
  });

  test('a background refresh that fails keeps the kept list and its stamp, '
      'and is logged by its type', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final old = await _scrolled(source, container, 2);
      at(_past(31));
      final (back, states) = await _switch(container, shown);
      await _answer(source, gridItems(40, from: 500));
      expect(_asked(source.requests.last), (1, 40, 'drama'));
      talker.cleanHistory();
      final failure = StateError('a message with private words');
      source.fetches.last.fail(failure);
      await pumpEventQueue();
      expect(
        _state(container),
        _loaded(old, paging: GridPaging.more, filter: 'drama'),
        reason: 'the kept list stays shown',
      );
      expect(states, hasLength(1));
      expect(
        _keptOf(container),
        _keptList(old, pages: 2, at: _ten),
        reason: 'with its stamp',
      );
      _expectLoggedByType(failure, words: 'private words', reason: 'refresh');

      // The person pages on from it, and a later page keeps the old stamp.
      _controller(container).loadMore();
      final request = source.requests.last;
      expect((_asked(request), request.background), ((2, 80, 'drama'), false));
      final page2 = gridItems(10, from: 80);
      await _answer(source, page2, more: false);
      expect(
        _keptOf(container),
        _keptList([...old, ...page2], pages: 3, more: false, at: _ten),
      );

      // So the next return tries again.
      at(_past(40));
      await _switch(container, back);
      expect(
        (_asked(source.requests.last), source.requests.last.background),
        ((0, 0, 'drama'), true),
      );
    });
  });

  // The refresh follows the source's paging rules, as a person's pages do: a
  // page that says no more, or a later page with no items, ends it early.
  test('a background refresh that ends early replaces the list with the '
      'pages that came, and asks no more', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      await _scrolled(source, container, 3);

      // Its page 1 says no more: two pages, done, and no page 2 asked.
      at(_past(31));
      var (back, _) = await _switch(container, shown);
      final shorter = gridItems(50, from: 1000);
      await _answer(source, shorter.sublist(0, 40));
      await _answer(source, shorter.sublist(40), more: false);
      expect(source.fetches, hasLength(5), reason: 'pages 0 and 1 alone');
      expect(_state(container), _loaded(shorter, filter: 'drama'));
      expect(
        _keptOf(container),
        _keptList(shorter, pages: 2, more: false, at: _past(31)),
      );

      // Its page 1 has no items: the list ends there, whatever it says of
      // more.
      at(_past(62));
      (back, _) = await _switch(container, back);
      final first = gridItems(40, from: 2000);
      await _answer(source, first);
      await _answer(source, const [], more: true);
      expect(source.fetches, hasLength(7));
      expect(_state(container), _loaded(first, filter: 'drama'));
      expect(
        _keptOf(container),
        _keptList(first, pages: 2, more: false, at: _past(62)),
      );

      // Its page 0 has none and no more: the grid is empty, and keeps
      // nothing.
      at(_past(93));
      await _switch(container, back);
      await _answer(source, const [], more: false);
      expect(source.fetches, hasLength(8));
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.empty, filter: 'drama'),
      );
      expect(_kept(container).length, 0);
    });
  });

  test('loadMore does nothing while a background refresh runs', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final old = await _scrolled(source, container, 2);
      at(_past(31));
      final (_, states) = await _switch(container, shown);
      expect(source.fetches, hasLength(3), reason: "the refresh's page 0");
      _controller(container).loadMore();
      expect(source.fetches, hasLength(3), reason: 'while page 0 is asked');
      await _answer(source, gridItems(40, from: 500));
      expect(source.fetches, hasLength(4), reason: "the refresh's page 1");
      _controller(container)
        ..loadMore()
        ..loadMore();
      expect(source.fetches, hasLength(4), reason: 'while page 1 is asked');
      expect(states, [_loaded(old, paging: GridPaging.more, filter: 'drama')]);

      // Once it has landed, the pager's ask is asked, once (Ruling 3E-31).
      await _answer(source, gridItems(40, from: 540));
      expect(
        _state(container),
        _loaded(
          gridItems(80, from: 500),
          paging: GridPaging.loading,
          filter: 'drama',
        ),
      );
      expect(source.fetches, hasLength(5));
      expect(_asked(source.requests.last), (
        2,
        80,
        'drama',
      ), reason: 'once it has landed');
    });
  });

  // I1: a refresh never lands over the list that replaced its own.
  test('a filter change or a retry during a background refresh cancels it, '
      'and the new list stands', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      await _scrolled(source, container, 2);
      at(_past(31));
      final (back, _) = await _switch(container, shown);
      await _answer(source, gridItems(40, from: 500));
      final last = source.fetches.last;
      expect(_asked(last.request), (1, 40, 'drama'));
      expect(last.request.background, isTrue);

      _controller(container).selectFilter('comedy');
      expect(
        last.request.scope.isCancelled,
        isTrue,
        reason: "the refresh's scope, at the change",
      );
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.loading, filter: 'comedy'),
      );
      final asked = source.requests.last;
      expect((_asked(asked), asked.background), ((0, 0, 'comedy'), false));
      final comedy = gridItems(30, from: 300);
      await _answer(source, comedy, more: false);
      // The refresh's last page, answered late, changes nothing.
      last.answer(gridItems(40, from: 540));
      await pumpEventQueue();
      expect(_state(container), _loaded(comedy, filter: 'comedy'));
      expect(
        _keptOf(container),
        _keptList(
          comedy,
          pages: 1,
          more: false,
          filter: 'comedy',
          at: _past(31),
        ),
      );

      // A retry. The list a refresh shows is loaded, where a retry asks
      // nothing, so the retry a refresh meets is page 0's, asked again after
      // a change cut the refresh: its late page lands neither while the
      // retried page is asked nor after.
      at(_past(62));
      await _switch(container, back);
      final refresh = source.fetches.last;
      expect(_asked(refresh.request), (0, 0, 'comedy'));
      expect(refresh.request.background, isTrue);
      _controller(container).selectFilter('horror');
      expect(refresh.request.scope.isCancelled, isTrue);
      source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
      await pumpEventQueue();
      _controller(container).retry();
      expect(_asked(source.requests.last), (0, 0, 'horror'));
      refresh.answer(gridItems(30, from: 600), more: false);
      await pumpEventQueue();
      expect(
        _state(container),
        const GridPageState(phase: GridPhase.loading, filter: 'horror'),
      );
      final horror = gridItems(20, from: 400);
      await _answer(source, horror, more: false);
      expect(_state(container), _loaded(horror, filter: 'horror'));
      expect(
        _keptOf(container),
        _keptList(
          horror,
          pages: 1,
          more: false,
          filter: 'horror',
          at: _past(62),
        ),
      );
    });
  });

  test('the controller going away cancels its background refresh', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final old = await _scrolled(source, container, 2);
      at(_past(31));
      final (back, _) = await _switch(container, shown);
      await _answer(source, gridItems(40, from: 500));
      final refreshing = source.fetches.last;
      expect(refreshing.request.background, isTrue);
      expect(refreshing.request.scope.isCancelled, isFalse);

      back.close();
      await pumpEventQueue();
      expect(refreshing.request.scope.isCancelled, isTrue);
      // Its late page lands nowhere, and throws nothing.
      refreshing.answer(gridItems(40, from: 540));
      await pumpEventQueue();
      expect(
        _keptOf(container),
        _keptList(old, pages: 2, at: _ten),
        reason: 'the old list and its stamp',
      );
    });
  });

  // -- Task 3E-1a's review fixes (Ruling 3E-31) -------------------------------

  // I1: the pager's ask that meets a refresh is remembered, not dropped. A
  // refresh that lands an equal list tells the page nothing (N1), and one
  // that fails sets no state, so a grid that came back at its end would never
  // page on.
  for (final (how, refreshed) in <(String, List<BrowseItem>?)>[
    ('lands an equal list', gridItems(80)),
    ('changes the list', gridItems(80, from: 500)),
    ('fails', null),
  ]) {
    test('a loadMore during a background refresh that $how is asked once '
        'the refresh ends, and only once', () {
      return _atTen((at) async {
        final source = FakeGridSource(
          filters: _filters,
          initialFilter: 'drama',
        );
        final container = _container(source);
        final shown = _show(container);
        final old = await _scrolled(source, container, 2);
        at(_past(31));
        await _switch(container, shown);
        // The pager asks while each of the refresh's pages is out: nothing is
        // asked meanwhile.
        _controller(container)
          ..loadMore()
          ..loadMore();
        await _answer(source, (refreshed ?? gridItems(40)).sublist(0, 40));
        _controller(container).loadMore();
        expect(source.fetches, hasLength(4), reason: "the refresh's pages");
        if (refreshed == null) {
          source.fetches.last.fail(StateError('offline'));
          await pumpEventQueue();
        } else {
          await _answer(source, refreshed.sublist(40));
        }
        final list = refreshed ?? old;
        expect(
          [
            for (final request in source.requests.skip(4))
              (_asked(request), request.background),
          ],
          [((2, 80, 'drama'), false)],
          reason: 'asked once the refresh ended',
        );
        expect(
          _state(container),
          _loaded(list, paging: GridPaging.loading, filter: 'drama'),
        );
        _controller(container).loadMore();
        final page2 = gridItems(10, from: 2000);
        await _answer(source, page2, more: false);
        expect(source.fetches, hasLength(5), reason: 'never twice');
        expect(
          _state(container),
          _loaded([...list, ...page2], filter: 'drama'),
        );
      });
    });
  }

  // I2 (3E-1a's concern 7): a grid whose source went while it was hidden
  // comes back as 3B's reload showed it, never as the gone source's list.
  test('a grid whose provider was removed while it was hidden comes back '
      'unavailable: no page asked, and its kept list gone', () {
    return _atTen((at) async {
      final gone = FakeGridSource(filters: _filters, initialFilter: 'drama');
      GridSource current = gone;
      final container = _containerOf(() => current);
      final shown = _show(container);
      await _scrolled(gone, container, 2);
      expect(_keptOf(container), isNotNull);

      // Removed, or Home set to None, while the page is hidden.
      current = const UnavailableGridSource();
      final (_, states) = await _switch(container, shown);
      await pumpEventQueue();
      expect(states, const [
        GridPageState(phase: GridPhase.loading),
        GridPageState(phase: GridPhase.unavailable),
      ]);
      expect(
        gone.fetches,
        hasLength(2),
        reason: 'the gone source asked nothing',
      );
      expect(_keptOf(container), isNull);
    });
  });

  // Plan 3G (Ruling 3G-69, I1): the case above for a Search grid, over the
  // real gridSourceProvider. A section the view no longer lists, with no
  // plugin-wide entry of its plugin to wait on, gets 3E's
  // UnavailableGridSource, so the controller reads no kept list over it.
  test('a Search grid whose section the view no longer lists comes back '
      'unavailable: no page asked, and its kept list gone', () {
    return _atTen((at) async {
      final films = skyEntry('pkg-a', sub: 'films', name: 'Films');
      final grid = _SearchGrid(
        SearchSectionGrid('dune', films.id, name: 'Films'),
        held: _heldDune(films, ['Dune', 'Dune: Part Two']),
      );
      await grid.give([films]);
      // The search's kept hits, at once: loaded, and kept.
      final (:page, states: _) = grid.show();
      await pumpEventQueue();
      expect(grid.state.phase, GridPhase.loaded);
      expect(_titlesOf(grid.state), ['Dune', 'Dune: Part Two']);
      expect(grid.kept, isNotNull);

      // The plugin removed, or switched off, while the page is hidden: the
      // view lists none of its entries.
      await grid.hide(page);
      await grid.give([skyEntry('pkg-b')]);
      final (page: again, :states) = grid.show();
      await pumpEventQueue();
      expect(states, const [
        GridPageState(phase: GridPhase.loading),
        GridPageState(phase: GridPhase.unavailable),
      ]);
      expect(grid.askedAny, isFalse, reason: 'nothing asked');
      expect(grid.kept, isNull);
      again.close();
    });
  });

  // Ruling 3G-69, I2: until a SkyStream or CloudStream plugin's providers are
  // known, the view lists only its plugin-wide entry, pending. A section of
  // it waits, as 3E's provider section does (HomeWaiting).
  test("a SkyStream sub-provider's Search grid waits while its plugin "
      'registers, then searches its section once the entry is listed', () {
    return _waitsThenSearches(
      pending: skyEntry('pkg-a', state: SearchableState.pending),
      entry: skyEntry('pkg-a', sub: 'films', name: 'Films'),
      sibling: skyEntry('pkg-a', sub: 'series', name: 'Series'),
    );
  });

  test("a CloudStream provider's Search grid waits while its plugin "
      'registers, then searches its section once the entry is listed', () {
    return _waitsThenSearches(
      pending: csEntry('Example', state: SearchableState.pending),
      entry: csEntry('Example', provider: 'Example Provider'),
      sibling: csEntry('Example', provider: 'Other Provider'),
    );
  });

  // Ruling 3G-69: the wait is no UnavailableGridSource, so the controller's
  // check passes it by, and a grid back while its plugin registers again
  // keeps its list, as a provider section's does (Ruling 3E-31).
  test('a Search grid back on its tab while its plugin registers keeps its '
      'list', () {
    return _atTen((at) async {
      final films = skyEntry('pkg-a', sub: 'films', name: 'Films');
      final grid = _SearchGrid(
        SearchSectionGrid('dune', films.id, name: 'Films'),
        held: _heldDune(films, ['Dune', 'Dune: Part Two']),
      );
      await grid.give([films]);
      final (:page, states: _) = grid.show();
      await pumpEventQueue();
      expect(grid.state.phase, GridPhase.loaded);
      final kept = grid.kept;
      expect(kept, isNotNull);

      // The plugin registers again while the page is hidden, as after an
      // update: the view lists its plugin-wide entry, pending.
      await grid.hide(page);
      await grid.give([skyEntry('pkg-a', state: SearchableState.pending)]);
      final (page: again, :states) = grid.show();
      await pumpEventQueue();
      expect([for (final state in states) state.phase], [GridPhase.loaded]);
      expect(_titlesOf(states.single), ['Dune', 'Dune: Part Two']);
      expect(grid.askedAny, isFalse, reason: 'nothing asked');
      expect(grid.kept, kept);
      again.close();
    });
  });

  test('a background refresh that finds the grid unavailable shows it '
      'unavailable, and forgets the kept list', () {
    return _atTen((at) async {
      // At the refresh's page 0, and at a later one.
      for (final page in [0, 1]) {
        talker.cleanHistory();
        final source = FakeGridSource(
          filters: _filters,
          initialFilter: 'drama',
        );
        final container = _container(source);
        final shown = _show(container);
        at(_ten);
        final old = await _scrolled(source, container, 2);
        at(_past(31));
        final (back, states) = await _switch(container, shown);
        if (page == 1) await _answer(source, gridItems(40, from: 500));
        expect(source.requests.last.page, page);
        // The provider no longer lists the section, say.
        source.fetches.last.fail(const GridUnavailable());
        await pumpEventQueue();
        expect(states, [
          _loaded(old, paging: GridPaging.more, filter: 'drama'),
          const GridPageState(phase: GridPhase.unavailable, filter: 'drama'),
        ], reason: 'page $page');
        expect(_keptOf(container), isNull, reason: 'page $page');
        expect(_warnings(), isEmpty, reason: 'page $page: shown, not logged');
        back.close();
        container.dispose();
      }
    });
  });

  // Ruling 3E-30(b): a provider registered again gives its grid a new source
  // that can show it: the kept list comes back, and pages on from it.
  test('a grid whose provider was registered again while it was hidden '
      'comes back from its kept list, and pages on from the new source', () {
    return _atTen((at) async {
      final first = FakeGridSource(filters: _filters, initialFilter: 'drama');
      GridSource current = first;
      final container = _containerOf(() => current);
      final shown = _show(container);
      final old = await _scrolled(first, container, 2);

      final again = FakeGridSource(filters: _filters, initialFilter: 'drama');
      current = again;
      final (_, states) = await _switch(container, shown);
      expect(states, [_loaded(old, paging: GridPaging.more, filter: 'drama')]);
      expect(again.fetches, isEmpty, reason: 'a fresh list: nothing asked');
      _controller(container).loadMore();
      expect(_asked(again.requests.single), (2, 80, 'drama'));
      expect(first.fetches, hasLength(2));
    });
  });

  // M2: as 3B's same-turn races pin for a person's pages, a refresh's page
  // that settles in the turn its source changes, before the controller has
  // built again, is dropped, whichever comes first.
  test("a background refresh's page that settles in the turn its source "
      "changes never lands over the new source's page 0, whichever comes "
      'first', () {
    return _atTen((at) async {
      for (final answerFirst in [true, false]) {
        final reason = answerFirst ? 'the answer first' : 'the source first';
        final old = FakeGridSource(initialFilter: 'drama');
        GridSource current = old;
        final container = _containerOf(() => current);
        final shown = _show(container);
        at(_ten);
        await _answer(old, gridItems(40));
        at(_past(31));
        final (back, _) = await _switch(container, shown);
        final refresh = old.fetches.last;
        expect(refresh.request.background, isTrue, reason: reason);

        // In one turn: the refresh's one page answers, and the source
        // changes.
        final next = FakeGridSource(initialFilter: 'horror');
        void land() => refresh.answer(gridItems(40, from: 500));
        void change() {
          current = next;
          container.invalidate(gridSourceProvider(_target));
        }

        if (answerFirst) {
          land();
          change();
        } else {
          change();
          land();
        }
        await pumpEventQueue();
        expect(
          _state(container),
          const GridPageState(phase: GridPhase.loading, filter: 'horror'),
          reason: reason,
        );
        expect(_keptOf(container), isNull, reason: reason);
        expect(_asked(next.requests.single), (0, 0, 'horror'), reason: reason);
        final items = gridItems(20, from: 700);
        await _answer(next, items, more: false);
        expect(
          _state(container),
          _loaded(items, filter: 'horror'),
          reason: reason,
        );
        back.close();
        container.dispose();
      }
    });
  });

  // M3: a clean empty answer ends as a load does (Ruling 3D-33(c)): a
  // refresh's page 0 with no items but more replaces the list with nothing
  // yet, as a person's page 0 would, and the pager asks page 1 of it.
  test('a background refresh that lands an empty page 0 with more replaces '
      'the list with nothing yet, forgets the kept list, and pages on from '
      'page 1', () {
    return _atTen((at) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'drama');
      final container = _container(source);
      final shown = _show(container);
      final old = await _scrolled(source, container, 1);
      at(_past(31));
      final (_, states) = await _switch(container, shown);
      await _answer(source, const [], more: true);
      expect(source.fetches, hasLength(2), reason: 'its one page');
      expect(states, [
        _loaded(old, paging: GridPaging.more, filter: 'drama'),
        _loaded(const [], paging: GridPaging.more, filter: 'drama'),
      ]);
      expect(
        states.last.generation,
        states.first.generation + 1,
        reason: 'a replacement',
      );
      expect(_keptOf(container), isNull, reason: 'nothing to keep');
      _controller(container).loadMore();
      expect(_asked(source.requests.last), (1, 0, 'drama'));
    });
  });

  // Ruling 3E-48 (Task 3E-8's review, M1): Home's View all over its real
  // source. A section the provider has dropped since Home held it, as a
  // daily "Airing today", ends the seeded grid at what it shows: nothing
  // more to load, nothing failed, no Retry that could never work, and no
  // warning of a failure no source throws. Page 0 of a gone section, as a
  // restored grid's with no seed, still shows the grid unavailable.
  test('a seeded provider section gone by its next page ends the list at its '
      'seed, with no failure and nothing logged; page 0 of a gone section is '
      'still unavailable (Ruling 3E-48)', () async {
    final seed = gridItems(40);
    // Home's sources, which no longer list the section.
    final sources = FakeHomeSources();
    var source = ProviderSectionGridSource(
      provider: alphaBase,
      section: _target.section,
      name: _target.name,
      seed: seed,
      sources: sources,
      checks: FakeHostChecks(),
    );
    final container = ProviderContainer.test(
      overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
    );
    final states = _listen(container);
    await pumpEventQueue();
    expect(states.last.phase, GridPhase.loaded);
    expect(states.last.items, seed);
    expect(states.last.paging, GridPaging.more, reason: 'the feed cut it');
    // Scrolled to its end: page 1 reads the section, which has gone.
    _controller(container).loadMore();
    await pumpEventQueue();
    final ended = _state(container);
    expect(
      [ended.phase, ended.items, ended.paging, ended.reason],
      [GridPhase.loaded, seed, GridPaging.done, null],
      reason: "the end of the list, not Couldn't load more",
    );
    expect(sources.sectionReads, hasLength(1));
    expect(_warnings(), isEmpty, reason: 'nothing failed');
    // Nothing more is asked.
    _controller(container).loadMore();
    await pumpEventQueue();
    expect(sources.sectionReads, hasLength(1));

    // Page 0 of a gone section, with no seed: the grid is unavailable.
    source = ProviderSectionGridSource(
      provider: alphaBase,
      section: _target.section,
      name: _target.name,
      sources: sources,
      checks: FakeHostChecks(),
    );
    container.invalidate(gridSourceProvider(_target));
    await pumpEventQueue();
    expect(_state(container).phase, GridPhase.unavailable);
    expect(sources.sectionReads, hasLength(2));
    expect(_warnings(), isEmpty);
  });
  // Batch 2, part E: "Not interested" on the page of "For you".
  test('a title that is taken out goes at once and asks for nothing, and comes '
      'back to its place', () async {
    final source = FakeGridSource();
    final (:container, states: _) = _open(source);
    final items = gridItems(3);
    await _answer(source, items, more: false);
    final before = _state(container).generation;

    final putBack = _controller(container).takeOut(items[1].target);
    expect(_state(container).items, [items[0], items[2]]);
    expect(_state(container).generation, isNot(before));
    putBack();
    expect(_state(container).items, items);
    putBack();
    expect(_state(container).items, items, reason: 'it is there already');
    expect(source.fetches, hasLength(1));
  });

  test('without its last title a list is empty, and one that it has not is no '
      'change', () async {
    final source = FakeGridSource();
    final (:container, states: _) = _open(source);
    final items = gridItems(1);
    await _answer(source, items, more: false);
    final shown = _state(container);
    _controller(container).takeOut(gridItems(1, from: 9).single.target)();
    expect(_state(container), same(shown));

    final putBack = _controller(container).takeOut(items.single.target);
    expect(
      (_state(container).phase, _state(container).paging),
      (GridPhase.empty, GridPaging.done),
    );
    putBack();
    expect(_state(container).phase, GridPhase.loaded);
    expect(_state(container).items, items);
  });
}
