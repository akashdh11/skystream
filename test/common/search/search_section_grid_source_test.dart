// Plan 3G (Task 3G-9; Ruling 3G-11, with Ruling 3G-7's return and Ruling
// 3G-45's priming): the Search-section grid's source, which a section's View
// all opens. Page 0 is the holder's kept hits, at once, when its query and
// the section match. Else that one section is searched alone, by a fan-out
// over its entry, under the page's scope and at the page's priority: one
// page, with no more. A failed section fails the page with its reason, a
// section not in the view makes the grid unavailable, and none is an empty
// page. Its title, subtitle and caption lines are known before any page, the
// subtitle in the app's language as it is read (Ruling 3G-70). A cancel of
// the page's scope ends the search and the page, and the source never
// cancels it.
//
// Every case holds the source as the grid page's controller does, through
// gridSourceProvider, in a container over the search fakes
// (test/support/search_fakes.dart): the views a stream the case feeds, a
// scheduler of fixed lanes, a memory-pressure bus of the case's own, host
// checks that hold none, a history that holds nothing, and the app's language
// fixed. The holder is the real one, its sections what its fan-out made of
// the fake's answers. Search's controller runs it: Search shows while the
// case's own listener holds, and a page covers it while that listener is
// paused, as the grid page pauses the screen's watch. A weak listener hears
// each state the holder gives, neither building it nor keeping it listened
// to. Every provider, title, query and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        MemoryPressureLevel,
        MultimediaContentType,
        ProviderTitle,
        SearchSectionGrid,
        StremioTitle;
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionCancelled,
        ExtensionFailed,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionTimedOut,
        LaneLimits;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/search_sources.dart'
    show SearchHit, kSearchSectionMax;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show MemoryPressureBus, memoryPressureBusProvider;
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_section_grid_source.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';

import '../../support/search_fakes.dart';

/// The lanes of every case unless it says otherwise: two JavaScript slots,
/// one CloudStream slot.
const _lanes = LaneLimits(js: 2, cloudstream: 1, http: 4);

/// One JavaScript slot: a query's second SkyStream call waits for the first.
const _oneSlot = LaneLimits(js: 1, cloudstream: 1, http: 4);

/// A case's container: the grid's sources over the holder and [fake]'s
/// answers, the views the case gives ([give]), a scheduler of [lanes], a
/// memory-pressure bus of the case's own ([warn]), and the app in [locale]
/// until the case changes it ([speak]). Search shows while the case's own
/// listener holds ([show]); a page covers it while that listener is paused
/// ([cover]), until it is resumed ([uncover]).
final class _Rig {
  _Rig({
    LaneLimits lanes = _lanes,
    int catalogs = 1,
    Locale locale = const Locale('en'),
  }) : fake = FakeSearchSources(catalogs: catalogs),
       bus = _bus(),
       _locale = locale {
    addTearDown(_views.close);
    container = ProviderContainer.test(
      overrides: [
        ...searchOverrides(sources: fake, views: _views.stream, limits: lanes),
        memoryPressureBusProvider.overrideWithValue(bus),
        hostChecksProvider.overrideWithValue(checks),
        searchHistoryProvider.overrideWith(_NoHistory.new),
        appLocaleProvider.overrideWithBuild((ref, _) => _locale),
      ],
    );
    container
      // The app's others, which hear the view before Search does.
      ..listen(searchableProvidersProvider, (_, _) {})
      ..listen<SearchResultsState>(
        searchResultsProvider,
        (_, next) => held.add(next),
        weak: true,
      );
  }

  final FakeSearchSources fake;
  final checks = FakeSearchHostChecks();
  final MemoryPressureBus bus;
  final _views = StreamController<SearchableProviders>.broadcast();
  late final ProviderContainer container;

  /// The app's language, as `appLocaleProvider` gives it.
  Locale _locale;

  /// Every state the holder gave, in order.
  final held = <SearchResultsState>[];

  ProviderSubscription<SearchViewState>? _screen;

  /// Search's controller, as [show] made it.
  late SearchScreenController controller;

  /// Search shows: its screen's watch of its controller.
  void show() {
    _screen = container.listen<SearchViewState>(
      searchScreenControllerProvider,
      (_, _) {},
    );
    controller = container.read(searchScreenControllerProvider.notifier);
  }

  /// A page covers Search: its screen's watch paused.
  void cover() => _screen!.pause();

  /// The page is popped: the screen's watch resumed.
  void uncover() => _screen!.resume();

  /// The view of [entries] comes, and is heard.
  Future<void> give(List<SearchableProvider> entries) =>
      giveView(viewOf(entries));

  /// [view] comes, and is heard.
  Future<void> giveView(SearchableProviders view) async {
    _views.add(view);
    await pumpEventQueue();
  }

  /// Waits until [provider]'s section of the holder has titles. An answer of 30
  /// or more is judged on a worker isolate, which on a busy machine takes longer
  /// than any count of turns here.
  Future<void> landed(SearchableProvider provider) async {
    bool hasTitles() => held.last.sections.any(
      (section) =>
          section.provider.id == provider.id && section.hits.isNotEmpty,
    );
    while (!hasTitles()) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// Tells [bus] a warning at [level], with talker's line kept off the
  /// console.
  void warn(MemoryPressureLevel level) => _quietly(() => bus.emit(level));

  /// The app's language changes to [locale], as a choice in Settings, or the
  /// system's that the app follows, changes it.
  void speak(Locale locale) {
    _locale = locale;
    container.invalidate(appLocaleProvider);
  }

  /// [target]'s source, as its grid page's controller holds it: watched.
  GridSource sourceOf(SearchSectionGrid target) =>
      container.listen(gridSourceProvider(target), (_, _) {}).read();
}

/// The search history, holding nothing and writing nothing.
final class _NoHistory extends SearchHistory {
  @override
  Stream<List<String>> build() => Stream.value(const []);

  @override
  Future<void> add(String query) async {}

  @override
  Future<void> remove(String query) async {}

  @override
  Future<void> clear() async {}
}

/// A memory-pressure bus of a case's own, on iOS, where a warning's level
/// comes from the foreground: no trim channel. Disposed at the case's end.
MemoryPressureBus _bus() {
  final bus = MemoryPressureBus(
    foreground: ValueNotifier(true),
    platform: TargetPlatform.iOS,
  );
  addTearDown(bus.dispose);
  return bus;
}

/// Runs [body] with talker's console lines silenced and its history emptied
/// after.
void _quietly(void Function() body) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    body();
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

/// Page 0, as the grid page asks for it under [scope]: a background one when
/// [background].
GridRequest _page0(CallScope scope, {bool background = false}) => GridRequest(
  page: 0,
  loaded: 0,
  filter: null,
  scope: scope,
  background: background,
);

/// The titles of [batch]'s items, in order.
List<String> _titles(GridBatch batch) => [
  for (final item in batch.items) item.title,
];

/// What [page] gave by the time the microtasks queued now have run, and a
/// few turns: its batch, its failure, or null while it waits.
Future<Object?> _settled(Future<GridBatch> page) async {
  Object? given;
  unawaited(
    page.then<void>(
      (batch) => given = batch,
      onError: (Object failure) => given = failure,
    ),
  );
  await pumpEventQueue();
  return given;
}

void main() {
  // The bus adds itself to the binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  test('page 0 comes from the kept hits at once when the query and the '
      'section match', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a', name: 'Alpha');
    final b = skyEntry('pkg-b', name: 'Beta');
    await rig.give([a, b]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(a).answer(['Dune', 'Dune: Part Two']);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id]);
    final kept = rig.held.last.sections.first.hits;
    expect(kept, hasLength(2));

    // a's grid, of the holder's query: its kept hits, in the call that asked,
    // with nothing asked.
    final source = rig.sourceOf(SearchSectionGrid('dune', a.id, name: 'Alpha'));
    GridBatch? page;
    unawaited(source.fetch(_page0(CallScope())).then((batch) => page = batch));
    expect(page, isNotNull, reason: 'at once');
    expect(page!.items, [for (final hit in kept) browseItemOfHit(hit)]);
    expect(_titles(page!), ['Dune', 'Dune: Part Two']);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id]);

    // The same section's grid of another query: the section searched alone,
    // for that query, never given the holder's hits.
    final other = rig
        .sourceOf(SearchSectionGrid('arrival', a.id, name: 'Alpha'))
        .fetch(_page0(CallScope()));
    expect(await _settled(other), isNull, reason: 'it waits for its search');
    expect(rig.fake.asked, [a.id, b.id, a.id]);
    expect(rig.fake.searches.last.query, 'arrival');
    rig.fake.searches.last.answer(['Arrival']);
    expect(_titles(await other), ['Arrival']);

    // The query's grid of a section with no hits yet: b searched alone.
    final waiting = rig
        .sourceOf(SearchSectionGrid('dune', b.id, name: 'Beta'))
        .fetch(_page0(CallScope()));
    expect(await _settled(waiting), isNull, reason: 'it waits for its search');
    expect(rig.fake.asked, [a.id, b.id, a.id, b.id]);
    final alone = rig.fake.searches.last;
    expect(alone.query, 'dune');
    expect(identical(alone, rig.fake.searchOf(b)), isTrue);
    expect(identical(alone, rig.fake.searches[1]), isFalse);
    alone.answer(['Dune']);
    expect(_titles(await waiting), ['Dune']);

    // A hit as a grid's item: its title, target, poster with its headers,
    // type and year.
    final target = ProviderTitle(
      a.plugin,
      'https://site.test/watch/dune',
      name: 'Dune',
    );
    expect(
      browseItemOfHit(
        SearchHit(
          title: 'Dune',
          target: target,
          posterUrl: 'https://image.site.test/dune.jpg',
          posterHeaders: const {'Referer': 'https://site.test/'},
          type: MultimediaContentType.movie,
          year: 2021,
        ),
      ),
      BrowseItem(
        title: 'Dune',
        target: target,
        posterUrl: 'https://image.site.test/dune.jpg',
        artHeaders: const {'Referer': 'https://site.test/'},
        type: MultimediaContentType.movie,
        year: 2021,
      ),
    );
  });

  test("page 0, read while Search is covered, starts none of the query's "
      'calls', () async {
    // A live holder. Under the cover its fan-out is paused: b waits for the
    // one JavaScript slot behind a, which lands, and Nuvio's request, its
    // entry joining meanwhile, is held.
    final rig = _Rig(lanes: _oneSlot)..show();
    final a = skyEntry('pkg-a', name: 'Alpha');
    final b = skyEntry('pkg-b', name: 'Beta');
    await rig.give([a, b]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    final fanOut = rig.container
        .read(searchResultsProvider.notifier)
        .debugFanOut!;
    expect(rig.fake.asked, [a.id]);
    rig.cover();
    await rig.give([a, b, nuvioEntry]);
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    expect(fanOut.debugPacer.paused, isTrue);
    expect(rig.fake.asked, [a.id]);
    expect(rig.fake.tmdb, isEmpty);

    // The grid's page 0, its page over Search: the kept hits, at once.
    final source = rig.sourceOf(SearchSectionGrid('dune', a.id, name: 'Alpha'));
    GridBatch? page;
    unawaited(source.fetch(_page0(CallScope())).then((batch) => page = batch));
    expect(_titles(page!), ['Dune']);
    // Through the next microtask, the holder's return among those queued
    // before it, and after: nothing starts.
    await Future<void>.microtask(() {});
    expect(rig.fake.asked, [a.id]);
    expect(rig.fake.tmdb, isEmpty);
    expect(fanOut.debugPacer.paused, isTrue);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id]);
    expect(rig.fake.tmdb, isEmpty);
    expect(fanOut.debugPacer.paused, isTrue);

    // The pop: Search's return resumes the holder, and b and Nuvio's request
    // go, once each.
    rig.uncover();
    await pumpEventQueue();
    expect(fanOut.debugPacer.paused, isFalse);
    expect(rig.fake.asked, [a.id, b.id]);
    expect([for (final search in rig.fake.tmdb) search.query], ['dune']);

    // A dropped holder. A critical warning under the cover drops it at once,
    // and the grid's read builds it again, empty, with its priming a
    // microtask on (Ruling 3G-45). Neither asks anything: the one call is
    // the grid's own, its section alone, under its page's scope. The run of
    // the kept query that Search's controller owes waits for the pop (Ruling
    // 3G-48).
    final dropped = _Rig()..show();
    await dropped.give([a, b]);
    dropped.controller.submit('dune');
    await pumpEventQueue();
    dropped.fake.searchOf(a).answer(['Dune']);
    dropped.fake.searchOf(b).answer(['Dune']);
    await pumpEventQueue();
    expect(dropped.fake.asked, [a.id, b.id]);
    dropped.cover();
    dropped.warn(MemoryPressureLevel.critical);
    await pumpEventQueue();
    expect(dropped.held.last.dropped, isTrue);

    final scope = CallScope();
    final grid = dropped
        .sourceOf(SearchSectionGrid('dune', a.id, name: 'Alpha'))
        .fetch(_page0(scope));
    expect(dropped.held.last.dropped, isFalse, reason: 'built again');
    expect(dropped.held.last.query, isEmpty);
    await Future<void>.microtask(() {});
    expect(dropped.fake.asked, [a.id, b.id, a.id]);
    expect(dropped.fake.tmdb, isEmpty);
    await pumpEventQueue();
    expect(dropped.fake.asked, [a.id, b.id, a.id]);
    expect(dropped.held.last.query, isEmpty);
    final own = dropped.fake.searches.last;
    expect(own.query, 'dune');
    expect(own.scope.isCancelled, isFalse);
    own.answer(['Dune']);
    expect(_titles(await grid), ['Dune']);
    // It was the grid's: its page's scope reaches it.
    scope.cancel();
    expect(own.scope.isCancelled, isTrue);

    // The pop: the controller runs the kept query, once, through the holder.
    dropped.uncover();
    await pumpEventQueue();
    expect(dropped.held.last.query, 'dune');
    expect(dropped.fake.asked, [a.id, b.id, a.id, a.id, b.id]);
  });

  test('else that one section is searched alone under the page\'s scope, at '
      'onScreen, or at background for a background page', () async {
    final rig = _Rig();
    final a = skyEntry('pkg-a', name: 'Alpha');
    final b = skyEntry('pkg-b', name: 'Beta');
    await rig.give([a, b, nuvioEntry]);
    final source = rig.sourceOf(SearchSectionGrid('dune', b.id, name: 'Beta'));
    for (final (background, priority) in [
      (false, CallPriority.onScreen),
      (true, CallPriority.background),
    ]) {
      final reason = background ? 'a background page' : 'a page asked for';
      final scope = CallScope();
      final page = source.fetch(_page0(scope, background: background));
      expect(await _settled(page), isNull, reason: reason);
      // b alone, for the query, at the page's priority: none of a's calls,
      // nor Nuvio's request.
      final search = rig.fake.searches.last;
      expect(search.provider, b, reason: reason);
      expect(search.query, 'dune', reason: reason);
      expect(search.priority, priority, reason: reason);
      // Under the page's scope: the search's own scope is its one child.
      expect(scope.debugChildCount, 1, reason: reason);
      // The title words judge it as they judge the row: Arrival holds none
      // of the query's words.
      search.answer(['Dune', 'Arrival', 'Dune: Part Two']);
      final batch = await page;
      expect(_titles(batch), ['Dune', 'Dune: Part Two'], reason: reason);
      // The page's scope reaches the call.
      expect(search.scope.isCancelled, isFalse, reason: reason);
      scope.cancel();
      expect(search.scope.isCancelled, isTrue, reason: reason);
    }
    expect(rig.fake.asked, [b.id, b.id]);
    expect(rig.fake.tmdb, isEmpty);
    expect(rig.fake.stremio, isEmpty);
  });

  test("a SkyStream, a CloudStream, a Stremio and Nuvio's section, each "
      'searched alone', () async {
    final rig = _Rig(catalogs: 2);
    final sky = skyEntry('pkg-a', sub: 'films', name: 'Films');
    final cs = csEntry('Example', provider: 'Example Provider');
    final addon = addonEntry('addon.test');
    await rig.give([sky, skyEntry('pkg-b'), cs, addon, nuvioEntry]);

    // SkyStream's sub-provider.
    var page = rig
        .sourceOf(SearchSectionGrid('dune', sky.id))
        .fetch(_page0(CallScope()));
    await pumpEventQueue();
    expect(rig.fake.asked, [sky.id]);
    rig.fake.searchOf(sky).answer(['Dune']);
    expect(
      (await page).items.single.target,
      ProviderTitle(
        sky.plugin,
        'https://site.test/${sky.plugin.id}/0',
        provider: 'films',
        name: 'Dune',
      ),
    );

    // CloudStream's provider.
    page = rig
        .sourceOf(SearchSectionGrid('dune', cs.id))
        .fetch(_page0(CallScope()));
    await pumpEventQueue();
    expect(rig.fake.asked, [sky.id, cs.id]);
    rig.fake.searchOf(cs).answer(['Dune']);
    expect(_titles(await page), ['Dune']);

    // Stremio's add-on, in a stream narrowed to it, its two catalogs'
    // answers gathered: the page answers once its stream has closed.
    page = rig
        .sourceOf(SearchSectionGrid('dune', addon.id))
        .fetch(_page0(CallScope()));
    expect(await _settled(page), isNull);
    final stremio = rig.fake.stremio.single;
    expect(stremio.query, 'dune');
    expect(stremio.addons, {addon.plugin});
    stremio.batch(addon.plugin, ['Dune']);
    expect(await _settled(page), isNull, reason: 'a catalog owes its answer');
    stremio.batch(addon.plugin, ['Dune: Part Two']);
    expect(await _settled(page), isNull, reason: 'its stream is still open');
    await stremio.close();
    final gathered = await _settled(page);
    expect(gathered, isA<GridBatch>());
    gathered as GridBatch;
    expect(_titles(gathered), ['Dune', 'Dune: Part Two']);
    expect(gathered.items.first.target, isA<StremioTitle>());

    // Nuvio's section: TMDB's search, its hits with their type and year.
    page = rig
        .sourceOf(
          const SearchSectionGrid('dune', kNuvioSectionId, name: 'Nuvio'),
        )
        .fetch(_page0(CallScope()));
    await pumpEventQueue();
    expect([for (final search in rig.fake.tmdb) search.query], ['dune']);
    rig.fake.tmdb.single.answer(['Dune']);
    final tmdb = (await page).items.single;
    expect(tmdb.type, MultimediaContentType.movie);
    expect(tmdb.year, 2024);

    // None asked another's.
    expect(rig.fake.asked, [sky.id, cs.id]);
    expect(rig.fake.stremio, hasLength(1));
    expect(rig.fake.tmdb, hasLength(1));
  });

  test('it shows every title the section holds, more than its row does, and '
      'more is false', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a', name: 'Alpha');
    await rig.give([a]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    // 125 titles, of which the section keeps its most: its row shows 20.
    rig.fake.searchOf(a).answer([for (var n = 1; n <= 125; n++) 'Dune $n']);
    await rig.landed(a);
    final source = rig.sourceOf(SearchSectionGrid('dune', a.id));

    // The kept hits: all of them, and no more, with nothing asked.
    final page0 = source.fetch(_page0(CallScope()));
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id]);
    final kept = await page0;
    expect(kept.items, hasLength(kSearchSectionMax));
    expect(kept.more, isFalse);

    // A search alone: as many, and no more.
    final page = rig
        .sourceOf(SearchSectionGrid('arrival', a.id))
        .fetch(_page0(CallScope()));
    await pumpEventQueue();
    rig.fake.searches.last.answer([
      for (var n = 1; n <= 125; n++) 'Arrival $n',
    ]);
    final searched = await page;
    expect(searched.items, hasLength(kSearchSectionMax));
    expect(searched.more, isFalse);

    // A later page, which no page asks for after none more, ends the list
    // at once, asking nothing.
    final asked = rig.fake.searches.length;
    final later = await source.fetch(
      GridRequest(page: 1, loaded: 20, filter: null, scope: CallScope()),
    );
    expect(later.items, isEmpty);
    expect(later.more, isFalse);
    expect(rig.fake.searches, hasLength(asked));
  });

  // Only an add-on says itself that a check stopped it; Search's page reads the
  // app's checks for the others, and so does See all.
  test(
    "a section that ends without titles is its site's check when the search "
    'met one that a person can pass, and an older one explains nothing',
    () async {
      final now = DateTime(2026, 12, 23, 9);
      await withClock(Clock.fixed(now), () async {
        final rig = _Rig()..show();
        final a = skyEntry('pkg-a', name: 'Alpha');
        await rig.give([a]);
        final source = rig.sourceOf(SearchSectionGrid('dune', a.id));
        HostCheck check(HostCheckState state, DateTime met, {String? of}) =>
            HostCheck(
              host: 'site.test',
              state: state,
              since: met,
              metAt: met,
              sources: {of ?? checkSourceOfProvider(a.plugin, a.provider)},
            );
        final before = now.subtract(const Duration(seconds: 1));
        for (final (failure, reason) in [
          (
            ExtensionFailed(a.plugin, 'A made-up failure.'),
            FailureReason.other,
          ),
          (
            ExtensionTimedOut(a.plugin, const Duration(seconds: 30)),
            FailureReason.timeout,
          ),
          (ExtensionCancelled(a.plugin), FailureReason.other),
          (null, null),
        ]) {
          for (final (met, waits) in [
            (check(HostCheckState.needsPerson, now), true),
            (check(HostCheckState.opening, now), true),
            (check(HostCheckState.needsPerson, before), false),
            (check(HostCheckState.needsPerson, now, of: 'js:another'), false),
            (check(HostCheckState.cleared, now), false),
          ]) {
            rig.checks.put(met);
            final page = source.fetch(_page0(CallScope()));
            await pumpEventQueue();
            failure == null
                ? rig.fake.searches.last.answer(const [])
                : rig.fake.searches.last.fail(failure);
            final why = '$failure, $met';
            if (!waits && reason == null) {
              expect((await page).items, isEmpty, reason: why);
              continue;
            }
            final given = (await _settled(page))! as GridFetchFailed;
            expect(
              (given.reason, given.host),
              waits ? (FailureReason.needsCheck, 'site.test') : (reason, null),
              reason: why,
            );
          }
        }
      });
    },
  );

  test('a failed section is GridFetchFailed with its reason, a section not in '
      'the view GridUnavailable, none an empty page', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a', name: 'Alpha');
    final gone = skyEntry('pkg-gone', name: 'Gone');
    final broken = skyEntry(
      'pkg-broken',
      name: 'Broken',
      state: SearchableState.failed,
    );
    await rig.give([a, gone, broken, nuvioEntry]);
    final source = rig.sourceOf(SearchSectionGrid('dune', a.id));

    // A failed call: its reason.
    for (final (failure, reason) in [
      (
        ExtensionTimedOut(a.plugin, const Duration(seconds: 30)),
        FailureReason.timeout,
      ),
      (ExtensionNeedsPerson(a.plugin, 'site.test'), FailureReason.needsCheck),
      (ExtensionNetworkFailed(a.plugin, 'made-up'), FailureReason.offline),
      (ExtensionFailed(a.plugin, 'A made-up failure.'), FailureReason.other),
    ]) {
      final page = source.fetch(_page0(CallScope()));
      await pumpEventQueue();
      rig.fake.searches.last.fail(failure);
      final given = await _settled(page);
      expect(given, isA<GridFetchFailed>(), reason: '$reason');
      expect((given! as GridFetchFailed).reason, reason);
    }
    // TMDB offline: offline.
    final nuvio = rig
        .sourceOf(const SearchSectionGrid('dune', kNuvioSectionId))
        .fetch(_page0(CallScope()));
    await pumpEventQueue();
    rig.fake.tmdb.single.fail(const TmdbOffline());
    final offline = await _settled(nuvio);
    expect((offline! as GridFetchFailed).reason, FailureReason.offline);
    // An entry that couldn't load: failed, reason other, asking nothing.
    final asked = rig.fake.searches.length;
    final unloaded = await _settled(
      rig
          .sourceOf(SearchSectionGrid('dune', broken.id))
          .fetch(_page0(CallScope())),
    );
    expect((unloaded! as GridFetchFailed).reason, FailureReason.other);
    expect(rig.fake.searches, hasLength(asked));
    // A call cut short, as when its runtime closed: failed, reason other.
    final cut = source.fetch(_page0(CallScope()));
    await pumpEventQueue();
    rig.fake.searches.last.fail(ExtensionCancelled(a.plugin));
    expect(
      ((await _settled(cut))! as GridFetchFailed).reason,
      FailureReason.other,
    );

    // None: an empty page, and so are titles the words keep none of.
    for (final titles in [
      <String>[],
      ['Arrival'],
    ]) {
      final page = source.fetch(_page0(CallScope()));
      await pumpEventQueue();
      rig.fake.searches.last.answer(titles);
      final none = await page;
      expect(none.items, isEmpty, reason: '$titles');
      expect(none.more, isFalse, reason: '$titles');
    }

    // A section not in the view: unavailable, asking nothing. One whose
    // provider left the view after the query, its section kept with no hits,
    // one never in it, and under safe start; and Nuvio's while TMDB has no
    // key, which the fan-out gives no section.
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(gone).answer(const []);
    await pumpEventQueue();
    expect([
      for (final section in rig.held.last.sections) section.provider.id,
    ], contains(gone.id));
    await rig.give([a, broken, nuvioEntry]);
    final calls = (rig.fake.searches.length, rig.fake.tmdb.length);
    for (final section in [gone.id, 'skystream:pkg-never']) {
      final given = await _settled(
        rig
            .sourceOf(SearchSectionGrid('dune', section))
            .fetch(_page0(CallScope())),
      );
      expect(given, isA<GridUnavailable>(), reason: section);
    }
    rig.fake.canSearchTmdb = false;
    final keyless = await _settled(
      rig
          .sourceOf(const SearchSectionGrid('arrival', kNuvioSectionId))
          .fetch(_page0(CallScope())),
    );
    expect(keyless, isA<GridUnavailable>());
    expect((rig.fake.searches.length, rig.fake.tmdb.length), calls);
    await rig.giveView(const SearchableProviders([], safeStart: true));
    final safe = await _settled(
      rig
          .sourceOf(SearchSectionGrid('arrival', a.id))
          .fetch(_page0(CallScope())),
    );
    expect(safe, isA<GridUnavailable>());
    expect((rig.fake.searches.length, rig.fake.tmdb.length), calls);
  });

  test("its title is the given name, else the entry's; its subtitle Results "
      'for the query; two caption lines', () async {
    final rig = _Rig();
    final a = skyEntry('pkg-a', name: 'Alpha');
    final before = rig.sourceOf(SearchSectionGrid('dune', a.id));
    // Before the view's first value: no name of its own to give.
    expect(before.title, isNull);
    await rig.give([a]);

    final named = rig.sourceOf(
      SearchSectionGrid('dune', a.id, name: 'Alpha films'),
    );
    expect(named.title, 'Alpha films');
    expect(named.subtitle, 'Results for “dune”');
    expect(named.filters, isEmpty);
    expect(named.initialFilter, isNull);
    expect(named.captionLines, 2);
    // Its text names its target and its entry, never the query.
    expect('$named'.contains('dune'), isFalse);

    final unnamed = rig.sourceOf(SearchSectionGrid('dune', a.id));
    expect(unnamed.title, 'Alpha');
    expect(unnamed.subtitle, 'Results for “dune”');
    expect(unnamed.captionLines, 2);
    // A section not in the view, unnamed: no title of its own, so the page
    // gives its own.
    expect(
      rig
          .sourceOf(const SearchSectionGrid('dune', 'skystream:pkg-never'))
          .title,
      isNull,
    );

    // In the app's language.
    for (final (locale, subtitle) in [
      (const Locale('hi'), '“dune” के परिणाम'),
      (const Locale('kn'), '“dune” ಗಾಗಿ ಫಲಿತಾಂಶಗಳು'),
    ]) {
      final other = _Rig(locale: locale);
      await other.give([a]);
      final source = other.sourceOf(SearchSectionGrid('dune', a.id));
      expect(source.subtitle, subtitle, reason: '$locale');
      expect(source.title, 'Alpha', reason: '$locale');
    }
  });

  // Ruling 3G-70, M1: the subtitle is formatted as the page reads it, in the
  // app's language then. A language change reaches a grid that stays
  // mounted, with no new source, so nothing restarts.
  test(
    "the subtitle follows the app's language without a new source",
    () async {
      final rig = _Rig();
      final a = skyEntry('pkg-a', name: 'Alpha');
      await rig.give([a]);
      final target = SearchSectionGrid('dune', a.id);
      final heard = <GridSource>[];
      rig.container.listen(
        gridSourceProvider(target),
        (_, next) => heard.add(next),
        fireImmediately: true,
      );
      final source = heard.single;
      expect(source.subtitle, 'Results for “dune”');
      for (final (locale, subtitle) in [
        (const Locale('hi'), '“dune” के परिणाम'),
        (const Locale('kn'), '“dune” ಗಾಗಿ ಫಲಿತಾಂಶಗಳು'),
        (const Locale('en'), 'Results for “dune”'),
      ]) {
        rig.speak(locale);
        await pumpEventQueue();
        expect(source.subtitle, subtitle, reason: '$locale');
        expect(
          rig.container.read(gridSourceProvider(target)),
          same(source),
          reason: '$locale',
        );
      }
      expect(heard, [source], reason: 'the page heard of no new source');
    },
  );

  test("a cancel of the page's scope cancels the search, and the source "
      'never cancels it', () async {
    final rig = _Rig();
    final a = skyEntry('pkg-a', name: 'Alpha');
    final addon = addonEntry('addon.test');
    await rig.give([a, addon, nuvioEntry]);

    // Each kind's search, cut by its page's cancel: its call's scope at once,
    // through the scopes' tree; and the page ends on the cancel itself, with
    // no answer to wait for, as a cancel, which the page drops.
    for (final (section, callScope) in [
      (a.id, () => rig.fake.searches.last.scope),
      (addon.id, () => rig.fake.stremio.last.scope),
      (kNuvioSectionId, () => rig.fake.tmdb.last.scope),
    ]) {
      final scope = CallScope();
      final page = rig
          .sourceOf(SearchSectionGrid('dune', section))
          .fetch(_page0(scope));
      expect(await _settled(page), isNull, reason: section);
      final call = callScope();
      expect(call.isCancelled, isFalse, reason: section);
      scope.cancel();
      expect(call.isCancelled, isTrue, reason: section);
      expect(await _settled(page), isA<ExtensionCancelled>(), reason: section);
    }
    // A page whose scope was cancelled before it asked: nothing asked, and a
    // cancel.
    final asked = rig.fake.searches.length;
    final cancelled = await _settled(
      rig
          .sourceOf(SearchSectionGrid('arrival', a.id))
          .fetch(_page0(CallScope()..cancel())),
    );
    expect(cancelled, isA<ExtensionCancelled>());
    expect(rig.fake.searches, hasLength(asked));

    // The source never cancels it: a page answered, failed or empty leaves
    // its scope, and its call's, as they were, and only the page's own cancel
    // ends them.
    final source = rig.sourceOf(SearchSectionGrid('dune', a.id));
    for (final (what, settle) in [
      ('answered', (FakeSearch search) => search.answer(['Dune'])),
      (
        'failed',
        (FakeSearch search) =>
            search.fail(ExtensionFailed(a.plugin, 'A made-up failure.')),
      ),
      ('empty', (FakeSearch search) => search.answer(const <String>[])),
    ]) {
      final scope = CallScope();
      final page = source.fetch(_page0(scope));
      await pumpEventQueue();
      final search = rig.fake.searches.last;
      settle(search);
      expect(await _settled(page), isNotNull, reason: what);
      await pumpEventQueue();
      expect(scope.isCancelled, isFalse, reason: what);
      expect(search.scope.isCancelled, isFalse, reason: what);
      scope.cancel();
      expect(search.scope.isCancelled, isTrue, reason: what);
    }
    // Nor does an unavailable page.
    final scope = CallScope();
    expect(
      await _settled(
        rig
            .sourceOf(const SearchSectionGrid('dune', 'skystream:pkg-never'))
            .fetch(_page0(scope)),
      ),
      isA<GridUnavailable>(),
    );
    expect(scope.isCancelled, isFalse);
  });
}
