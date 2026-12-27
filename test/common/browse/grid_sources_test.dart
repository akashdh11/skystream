// Plan 3B (Task 3B-4; Ruling 3B-9) and plan 3E (Task 3E-8; Ruling 3E-16,
// with 3B's M15): gridSourceProvider, the source of each grid by its
// target's kind. A provider section's source is built over its provider's
// ready entry in the Home-providers view, listened to: it waits while the
// view has no value or the entry is pending, and is unavailable for a
// provider that isn't available, or under safe start. It is built again only
// when that resolution changes, never for another plugin's change. It takes
// the seed Home handed over once, as it is built over a ready entry.
//
// Every case runs over FakeHomeSources and a Home-providers view the case
// gives. Every package, provider, title and address is made up.
//
// Plan 3G (Task 3G-9; Ruling 3G-11): a Search section's source listens to
// the searchable-providers view, which its case gives over the search fakes,
// and is built again only when the section's own entry changes. Its fix
// round 1 (Ruling 3G-69): the section is placed as HomeProviders.resolve
// places a Home provider. A section the view has no place for is
// UnavailableGridSource, and the wait for a registering plugin is the wait
// for the view's first value.
//
// Plan 3F (Task 3F-4; Ruling 3F-4): a TMDB list's grid has a
// TmdbListGridSource, and an AniList section's an AniListSectionGridSource,
// each equal by its target. Each reads its client and the app's language
// through the container at each call, so neither case is built again when the
// TMDB key, either client or the locale changes (3E's rebuild rule). The TMDB
// key set there is made up, and no request is sent.
import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show AniListSection, TmdbList;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/browse/provider_section_seeds.dart';
import 'package:skystream/common/browse/provider_section_source.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/data/data_providers.dart'
    show homeSnapshotStoreProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart' show SearchHit;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        searchableProvidersProvider;
import 'package:skystream/common/home/home_feed.dart' show HomeSection;
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart';
import 'package:skystream/common/l10n/app_locale.dart'
    show AppLocale, appLocaleProvider;
import 'package:skystream/common/metadata/anilist_section_grid_source.dart'
    show AniListSectionGridSource;
import 'package:skystream/common/metadata/explore_row_titles.dart'
    show exploreAnimeRowTitleOf, exploreTmdbRowTitleOf;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, tmdbClientProvider;
import 'package:skystream/common/metadata/tmdb_list_grid_source.dart'
    show TmdbListGridSource;
import 'package:skystream/common/search/search_results.dart'
    show SearchResultsState, searchResultsProvider;
import 'package:skystream/common/search/search_section_grid_source.dart'
    show SearchSectionGridSource, browseItemOfHit;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/search_fakes.dart'
    show
        FakeSearchSources,
        addonEntry,
        csEntry,
        searchOverrides,
        skyEntry,
        viewOf;
import '../../app/support/test_preferences.dart';
import '../home/support/feed_helpers.dart' show homeViews, snapshotOf;
import '../home/support/home_fakes.dart';

final _l10n = AppLocalizationsEn();

/// Alpha's section `Popular`, as Home's View all opens it.
final _target = ProviderSectionGrid(alphaBase.id, 'Popular', name: 'Popular');

/// Alpha's plugin while it registers: its plugin-wide entry, pending.
final _pending = HomeProvider(
  id: alphaBase.id,
  plugin: alphaBase.plugin,
  name: 'Alpha',
  state: SearchableState.pending,
);

/// Alpha's base provider, failed.
final _failed = HomeProvider(
  id: alphaBase.id,
  plugin: alphaBase.plugin,
  name: 'Alpha',
  state: SearchableState.failed,
);

/// Another plugin's base provider, ready at its [registration].
HomeProvider _beta({String registration = '1'}) => HomeProvider(
  id: 'skystream:dev.skystream.home.beta',
  plugin: const ExtensionId(
    ExtensionSystem.skystream,
    'dev.skystream.home.beta',
  ),
  name: 'Beta',
  registration: registration,
  state: SearchableState.ready,
);

/// Alpha's base provider, ready at its [registration].
HomeProvider _alpha({String registration = '1'}) => HomeProvider(
  id: alphaBase.id,
  plugin: alphaBase.plugin,
  name: alphaBase.name,
  registration: registration,
  state: SearchableState.ready,
);

/// Alpha's section `Popular` of [count] titles, `Popular 1` up.
List<BrowseItem> _popular(int count) =>
    homeSection('Popular', count, of: alphaBase).items;

/// A container whose Home-providers view is what [views] gives, and whose
/// Home's sources are [sources]; disposed at the test's end.
ProviderContainer _container(
  StreamController<HomeProviders> views,
  HomeSources sources,
) => ProviderContainer.test(
  overrides: [
    homeProvidersProvider.overrideWith((ref) => views.stream),
    homeSourcesProvider.overrideWithValue(sources),
  ],
);

/// Every source [target]'s grid is given from now, the first included, as
/// its page's controller hears them: a new one only when it differs (`==`).
List<GridSource> _heard(ProviderContainer container, GridTarget target) {
  final heard = <GridSource>[];
  container.listen(
    gridSourceProvider(target),
    (_, next) => heard.add(next),
    fireImmediately: true,
  );
  return heard;
}

/// Gives [view], and lets the view's value and the source's rebuild land.
Future<void> _give(
  StreamController<HomeProviders> views,
  HomeProviders view,
) async {
  views.add(view);
  await pumpEventQueue();
}

/// A container over the search fakes (plan 3G): [views] the
/// searchable-providers view's, asked through [sources], the app in English,
/// and a holder that holds [held]: by default no query, so no page is a kept
/// one. Its view is listened to as the app's others listen.
ProviderContainer _searchContainer(
  Stream<SearchableProviders> views, {
  FakeSearchSources? sources,
  SearchResultsState held = const SearchResultsState(),
}) {
  final container = ProviderContainer.test(
    overrides: [
      ...searchOverrides(sources: sources ?? FakeSearchSources(), views: views),
      appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
      searchResultsProvider.overrideWithBuild((ref, _) => held),
    ],
  );
  container.listen(searchableProvidersProvider, (_, _) {});
  return container;
}

/// Whether [source]'s page 0 has answered once the microtasks queued now,
/// and a few turns, have run.
Future<bool> _answers(GridSource source) async {
  var answered = false;
  unawaited(
    source
        .fetch(
          GridRequest(page: 0, loaded: 0, filter: null, scope: CallScope()),
        )
        .then<void>((_) => answered = true, onError: (Object _) {}),
  );
  await pumpEventQueue();
  return answered;
}

/// The app's language, which [moveTo] moves while the app runs, as Settings
/// would (plan 3F).
final class _MovingLocale extends AppLocale {
  _MovingLocale(this._first);

  final Locale _first;

  @override
  Locale build() => _first;

  /// Moves the app to [locale].
  void moveTo(Locale locale) => state = locale;
}

/// A container whose app's language is [language], English unless it is
/// given, disposed at the test's end (plan 3F): an Explore kind's case reads
/// nothing as it builds its source.
ProviderContainer _exploreContainer([_MovingLocale? language]) =>
    ProviderContainer.test(
      overrides: [
        appLocaleProvider.overrideWith(
          () => language ?? _MovingLocale(const Locale('en')),
        ),
      ],
    );

const _posters = RowShape.posters;
const _wide = RowShape.wide;

void main() {
  // The grid page's controller keeps its lists over the app's memory
  // pressure, which reads the binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  test("a provider section's source is built over its ready entry, and waits "
      'while the view has no value or the entry is pending', () async {
    final views = homeViews();
    final sources = FakeHomeSources()..sectionItems['Popular'] = _popular(50);
    final container = _container(views, sources);
    final heard = _heard(container, _target);
    // Its page, on a fresh element, as the grid opens.
    final page = container.listen(
      gridPageControllerProvider(_target, 'route-1'),
      (_, _) {},
    );

    // No value yet: a source whose fetch waits, its layout known already.
    final waiting = heard.single;
    expect(waiting, isNot(isA<ProviderSectionGridSource>()));
    expect(waiting, isNot(isA<UnavailableGridSource>()));
    expect(waiting.title, 'Popular');
    expect(waiting.filters, isEmpty);
    expect(waiting.initialFilter, isNull);
    expect(waiting.captionLines, 1);
    expect(await _answers(waiting), isFalse);
    expect(page.read().phase, GridPhase.loading);

    // Alpha registering: still waiting, the page on the fetch it asked.
    await _give(views, HomeProviders([_pending, _beta()]));
    final stillWaiting = container.read(gridSourceProvider(_target));
    expect(stillWaiting, isNot(isA<ProviderSectionGridSource>()));
    expect(stillWaiting, isNot(isA<UnavailableGridSource>()));
    expect(await _answers(stillWaiting), isFalse);
    expect(heard, hasLength(1), reason: 'the same wait: no restart');
    expect(page.read().phase, GridPhase.loading);
    expect(sources.sectionReads, isEmpty);

    // Ready: the source over its entry, and the page loads from it.
    await _give(views, HomeProviders([_alpha(), _beta()]));
    final ready = container.read(gridSourceProvider(_target));
    expect(ready, isA<ProviderSectionGridSource>());
    ready as ProviderSectionGridSource;
    expect(ready.provider, _alpha());
    expect(ready.section, 'Popular');
    expect(ready.name, 'Popular');
    expect(ready.seed, isNull);
    expect(heard, [waiting, ready]);
    await pumpEventQueue();
    expect(page.read().phase, GridPhase.loaded);
    expect(page.read().items, _popular(40));
    expect(sources.sectionReads.single.key, 'Popular');
  });

  test("a provider that isn't available, or safe start, gives the unavailable "
      'source', () async {
    for (final (view, what) in [
      (HomeProviders([_failed, _beta()]), 'failed'),
      (HomeProviders([_beta()]), 'gone'),
      (const HomeProviders([]), 'nothing installed'),
      (const HomeProviders([], safeStart: true), 'safe start'),
    ]) {
      final views = homeViews();
      final container = _container(views, FakeHomeSources());
      final heard = _heard(container, _target);
      await _give(views, view);
      final source = container.read(gridSourceProvider(_target));
      expect(source, isA<UnavailableGridSource>(), reason: what);
      expect(heard.last, source, reason: what);
      await expectLater(
        source.fetch(
          GridRequest(page: 0, loaded: 0, filter: null, scope: CallScope()),
        ),
        throwsA(isA<GridUnavailable>()),
        reason: what,
      );
    }

    // A target whose provider names no SkyStream or CloudStream one.
    final views = homeViews();
    final container = _container(views, FakeHomeSources());
    const nobody = ProviderSectionGrid('home-providers', 'trending');
    _heard(container, nobody);
    await _give(views, HomeProviders([_alpha()]));
    expect(
      container.read(gridSourceProvider(nobody)),
      isA<UnavailableGridSource>(),
    );

    // An auto-dispose family: a grid's source lives while its page does.
    expect(gridSourceProvider(_target).isAutoDispose, isTrue);
    expect(
      gridSourceProvider(_target),
      gridSourceProvider(
        ProviderSectionGrid(alphaBase.id, 'Popular', name: 'Popular'),
      ),
    );
  });

  test("another plugin's change builds no new source; the section's own "
      'provider going, or its registration changing, does', () async {
    final views = homeViews();
    final container = _container(views, FakeHomeSources());
    final heard = _heard(container, _target);
    await _give(views, HomeProviders([_alpha(), _beta()]));
    final first = container.read(gridSourceProvider(_target));
    expect(first, isA<ProviderSectionGridSource>());
    heard.clear();

    // Another plugin registered again, then a third installed, then a view
    // made again equal: no new source, not even an equal one.
    for (final view in [
      HomeProviders([_alpha(), _beta(registration: '2')]),
      HomeProviders([_alpha(), _beta(registration: '2'), homeCs]),
      HomeProviders([_alpha(), _beta(registration: '2'), homeCs]),
    ]) {
      await _give(views, view);
      expect(
        container.read(gridSourceProvider(_target)),
        same(first),
        reason: '$view',
      );
    }
    expect(heard, isEmpty, reason: 'the page heard of no new source');

    // Alpha registered again: a new source over its new entry.
    await _give(views, HomeProviders([_alpha(registration: '2'), homeCs]));
    final again = container.read(gridSourceProvider(_target));
    expect(again, isA<ProviderSectionGridSource>());
    expect(
      (again as ProviderSectionGridSource).provider,
      _alpha(registration: '2'),
    );
    expect(again, isNot(first));

    // Alpha gone: unavailable.
    await _give(views, const HomeProviders([homeCs]));
    final gone = container.read(gridSourceProvider(_target));
    expect(gone, isA<UnavailableGridSource>());
    expect(heard, [again, gone]);
  });

  test('the seed is taken once, and where its section goes on stays for a '
      'source built again', () async {
    final seed = _popular(40);
    const paging = (request: 2, hasNext: true);
    final views = homeViews();
    final sources = FakeHomeSources()..sectionItems['Popular'] = _popular(60);
    final container = _container(views, sources);
    final seeds = container.read(providerSectionSeedsProvider);
    const other = ProviderSectionGrid('skystream:other', 'Popular');
    seeds.put(_target, seed, paging: paging);
    _heard(container, _target);
    await _give(views, HomeProviders([_alpha()]));

    final source = container.read(
      gridSourceProvider(_target),
    ) as ProviderSectionGridSource;
    expect(source.seed, seed);
    expect(source.paging, paging);
    final first = await source.fetch(
      GridRequest(page: 0, loaded: 0, filter: null, scope: CallScope()),
    );
    expect(first.items, seed);
    expect(sources.sectionReads, isEmpty, reason: 'page 0 is the seed');
    expect(seeds.take(_target), isNull, reason: 'taken');

    // Built again, as for Alpha registered again: no seed, page 0 reads.
    await _give(views, HomeProviders([_alpha(registration: '2')]));
    final again = container.read(
      gridSourceProvider(_target),
    ) as ProviderSectionGridSource;
    expect(again.seed, isNull);
    expect(again.paging, paging);
    await again.fetch(
      GridRequest(page: 0, loaded: 0, filter: null, scope: CallScope()),
    );
    expect(sources.sectionReads, hasLength(1));

    // A View all opened while its provider registers: the wait leaves the
    // seed for the source over the entry once it is ready. A seed held for
    // another grid is left for it.
    final later = homeViews();
    final fresh = _container(later, FakeHomeSources());
    fresh.read(providerSectionSeedsProvider).put(_target, seed);
    _heard(fresh, _target);
    await _give(later, HomeProviders([_pending]));
    expect(
      fresh.read(gridSourceProvider(_target)),
      isNot(isA<ProviderSectionGridSource>()),
    );
    await _give(later, HomeProviders([_alpha()]));
    expect(
      (fresh.read(
        gridSourceProvider(_target),
      ) as ProviderSectionGridSource).seed,
      seed,
    );
    final elsewhere = homeViews();
    final third = _container(elsewhere, FakeHomeSources());
    final otherSeeds = third.read(providerSectionSeedsProvider)
      ..put(other, seed);
    _heard(third, _target);
    await _give(elsewhere, HomeProviders([_alpha()]));
    expect(
      (third.read(
        gridSourceProvider(_target),
      ) as ProviderSectionGridSource).seed,
      isNull,
    );
    expect(otherSeeds.pagingOf(_target), isNull);
    expect(otherSeeds.take(other), seed);
  });

  // Plan 3I, decision 24.
  test("a section opens in the shape of the row it was opened from; with no "
      "seed, in the one Home's saved rows have for it; with neither, of "
      'posters, and is not asked again for it', () async {
    Future<({List<BrowseItem> first, List<BrowseItem> rest, int sources})>
    opened({
      RowShape? seeded,
      RowShape? saved,
      String section = 'Popular',
    }) async {
      final views = homeViews();
      final container = homeContainer(
        preferences: await testPreferences(),
        sources: FakeHomeSources()..sectionItems['Popular'] = _popular(60),
        providers: views.stream,
      );
      if (saved != null) {
        final items = homeSection(section, 3, of: alphaBase).items;
        await container
            .read(homeSnapshotStoreProvider)
            .save(
              snapshotOf(alphaBase, [
                HomeSection(section, items, shape: saved),
              ]),
            );
      }
      if (seeded != null) {
        container
            .read(providerSectionSeedsProvider)
            .put(_target, _popular(40), shape: seeded);
      }
      final heard = _heard(container, _target);
      await _give(views, HomeProviders([_alpha()]));
      final source = container.read(gridSourceProvider(_target));
      GridRequest page(int page, int loaded) => GridRequest(
        page: page,
        loaded: loaded,
        filter: null,
        scope: CallScope(),
      );
      final first = await source.fetch(page(0, 0));
      final rest = await source.fetch(page(1, first.items.length));
      await pumpEventQueue();
      return (first: first.items, rest: rest.items, sources: heard.length);
    }

    for (final (why, seeded, saved, section, wide) in [
      ('a wide row', _wide, null, 'Popular', true),
      ('a row of posters', _posters, _wide, 'Popular', false),
      ('restored, saved wide', null, _wide, 'Popular', true),
      (
        'restored, its mark in the saved name',
        null,
        _wide,
        '\uFEFFPopular',
        true,
      ),
      ('restored, saved as posters', null, _posters, 'Popular', false),
      ('restored, another section saved', null, _wide, 'Trending', false),
      ('restored, nothing saved', null, null, 'Popular', false),
    ]) {
      final seen = await opened(seeded: seeded, saved: saved, section: section);
      expect(seen.first, hasLength(40), reason: why);
      expect(seen.rest, hasLength(20), reason: why);
      expect(
        {
          for (final item in [...seen.first, ...seen.rest]) item.landscape,
        },
        {wide},
        reason: why,
      );
      expect(seen.sources, 2, reason: '$why: the wait and the source, no more');
    }
  });

  test("the search kind's source is built again only when its own entry "
      'changes', () async {
    final views = StreamController<SearchableProviders>.broadcast();
    addTearDown(views.close);
    final container = ProviderContainer.test(
      overrides: [
        ...searchOverrides(sources: FakeSearchSources(), views: views.stream),
        appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
        // A holder that holds no query, so no page is a kept one.
        searchResultsProvider.overrideWithBuild(
          (ref, _) => const SearchResultsState(),
        ),
      ],
    );
    // The app's others, which hear the view before any grid does.
    container.listen(searchableProvidersProvider, (_, _) {});
    Future<void> give(List<SearchableProvider> entries) async {
      views.add(viewOf(entries));
      await pumpEventQueue();
    }

    final alpha = skyEntry('pkg-a', name: 'Alpha');
    final beta = skyEntry('pkg-b', name: 'Beta');
    final example = csEntry('Example', provider: 'Example Provider');
    final target = SearchSectionGrid('dune', alpha.id, name: 'Alpha');
    final heard = _heard(container, target);

    // No view yet: a source whose fetch waits.
    final waiting = heard.single;
    expect(waiting, isA<SearchSectionGridSource>());
    expect((waiting as SearchSectionGridSource).entry, isNull);
    expect(await _answers(waiting), isFalse);

    // The view: a source over Alpha's entry.
    await give([alpha, beta]);
    final first = container.read(gridSourceProvider(target));
    expect((first as SearchSectionGridSource).entry, alpha);
    expect(heard, [waiting, first]);
    heard.clear();

    // Another entry failing, then a provider joining, then one leaving, then
    // the entries in another order, then a view made again equal: no new
    // source, not even an equal one.
    for (final entries in [
      [alpha, skyEntry('pkg-b', name: 'Beta', state: SearchableState.failed)],
      [alpha, beta, example],
      [alpha, example],
      [example, alpha],
      [example, alpha],
    ]) {
      await give(entries);
      expect(
        container.read(gridSourceProvider(target)),
        same(first),
        reason: '$entries',
      );
    }
    expect(heard, isEmpty, reason: 'the page heard of no new source');

    // Its own entry pending: the wait, as HomeProviders.resolve gives one
    // for a pending entry (lens A's Q2), equal to the wait for the view, its
    // page waiting. Then ready again, then renamed: a new source over each.
    final pending = skyEntry(
      'pkg-a',
      name: 'Alpha',
      state: SearchableState.pending,
    );
    await give([example, pending]);
    final wait = container.read(gridSourceProvider(target));
    expect(wait, isNot(same(first)));
    expect((wait as SearchSectionGridSource).entry, isNull);
    expect(wait, waiting);
    expect(await _answers(wait), isFalse);
    final renamed = skyEntry('pkg-a', name: 'Alpha Films');
    for (final entry in [alpha, renamed]) {
      await give([example, entry]);
      final source = container.read(gridSourceProvider(target));
      expect(source, isNot(same(first)), reason: '$entry');
      expect((source as SearchSectionGridSource).entry, entry);
    }

    // Its own entry gone, with no plugin-wide entry of its plugin to wait
    // on: 3E's unavailable source, whose page is unavailable (Ruling 3G-69).
    await give([example]);
    final gone = container.read(gridSourceProvider(target));
    expect(gone, isA<UnavailableGridSource>());
    await expectLater(
      gone.fetch(
        GridRequest(page: 0, loaded: 0, filter: null, scope: CallScope()),
      ),
      throwsA(isA<GridUnavailable>()),
    );
    expect(heard, hasLength(4));
    expect(heard.last, same(gone));
  });

  // 6D-R1: a provider inside an extension has a switch of its own.
  test("an open section's grid ends when its provider is switched off, while "
      'its plugin registers too; the other providers of it wait', () async {
    final views = StreamController<SearchableProviders>.broadcast();
    addTearDown(views.close);
    final container = _searchContainer(views.stream);
    final plugin = skyEntry('pkg-a', state: SearchableState.pending);
    GridTarget gridOf(String sub) =>
        SearchSectionGrid('dune', 'skystream:pkg-a::$sub', name: 'Alpha');
    final off = _heard(container, gridOf('sub1'));
    final on = _heard(container, gridOf('sub2'));

    views.add(viewOf([plugin]));
    await pumpEventQueue();
    expect(off.last, isNot(isA<UnavailableGridSource>()));

    views.add(
      SearchableProviders(
        [plugin],
        switchedOff: {
          plugin.plugin: const {'sub1'},
        },
      ),
    );
    await pumpEventQueue();
    expect(off.last, isA<UnavailableGridSource>());
    expect(on, hasLength(1), reason: 'the same wait');
    expect(on.last, isNot(isA<UnavailableGridSource>()));
  });

  // Ruling 3G-69: a section the view has no place for, with no pending
  // plugin-wide entry of its plugin to wait on, is 3E's UnavailableGridSource,
  // which the grid page's controller reads no kept list over (I1).
  test('a SkyStream plugin that no longer serves the sub-provider, and a '
      'removed Stremio add-on, read unavailable', () async {
    final views = StreamController<SearchableProviders>.broadcast();
    addTearDown(views.close);
    final fake = FakeSearchSources();
    final container = _searchContainer(views.stream, sources: fake);
    Future<void> give(List<SearchableProvider> entries) async {
      views.add(viewOf(entries));
      await pumpEventQueue();
    }

    final films = skyEntry('pkg-a', sub: 'films', name: 'Films');
    final addon = addonEntry('addon.test');
    final ofFilms = SearchSectionGrid('dune', films.id, name: 'Films');
    final ofAddon = SearchSectionGrid('dune', addon.id, name: 'addon.test');
    Future<void> expectUnavailable(
      SearchSectionGrid target,
      String what,
    ) async {
      final source = container.read(gridSourceProvider(target));
      expect(source, isA<UnavailableGridSource>(), reason: what);
      await expectLater(
        source.fetch(
          GridRequest(page: 0, loaded: 0, filter: null, scope: CallScope()),
        ),
        throwsA(isA<GridUnavailable>()),
        reason: what,
      );
    }

    // Both listed: a search source each.
    await give([films, addon]);
    for (final target in [ofFilms, ofAddon]) {
      expect(
        container.read(gridSourceProvider(target)),
        isA<SearchSectionGridSource>(),
      );
    }

    // The plugin listed and ready, serving other sub-providers; the add-on
    // removed.
    await give([
      skyEntry('pkg-a', sub: 'series'),
      skyEntry('pkg-a', sub: 'shows'),
      skyEntry('pkg-b'),
    ]);
    await expectUnavailable(ofFilms, 'a sub-provider no longer served');
    await expectUnavailable(ofAddon, 'a removed add-on');

    // A pending entry of the plugin that isn't its plugin-wide one is no
    // wait: the wait is for the plugin-wide entry alone, as
    // HomeProviders.resolve's is.
    await give([
      skyEntry('pkg-a', sub: 'series', state: SearchableState.pending),
    ]);
    await expectUnavailable(ofFilms, "another sub-provider's pending entry");

    // Nor is another plugin's registration: the wait is for the section's
    // own plugin (3G-9's re-review, N1).
    await give([skyEntry('pkg-b', state: SearchableState.pending)]);
    await expectUnavailable(ofFilms, "another plugin's registration");

    // Nor is a plugin that failed, its plugin-wide entry failed.
    await give([skyEntry('pkg-a', state: SearchableState.failed)]);
    await expectUnavailable(ofFilms, 'a failed plugin');

    expect(fake.searches, isEmpty);
    expect(fake.stremio, isEmpty);
    expect(fake.tmdb, isEmpty);
  });

  // Ruling 3G-69: the wait for a registering plugin is equal to the wait for
  // the view's first value. So when that value finds the plugin registering,
  // the page sees the same wait and doesn't restart, as 3E's wait doesn't
  // (Ruling 3E-16).
  test('the wait for a registering plugin is the same source as the wait for '
      "the view's first value", () async {
    final target = SearchSectionGrid(
      'dune',
      skyEntry('pkg-a', sub: 'films').id,
      name: 'Films',
    );
    final registering = viewOf([
      skyEntry('pkg-a', state: SearchableState.pending),
    ]);

    // The view's first value finds the plugin registering: no new source.
    final views = StreamController<SearchableProviders>.broadcast();
    addTearDown(views.close);
    final container = _searchContainer(views.stream);
    final heard = _heard(container, target);
    final noView = heard.single;
    expect(noView, isA<SearchSectionGridSource>());
    expect(await _answers(noView), isFalse);
    views.add(registering);
    await pumpEventQueue();
    expect(container.read(gridSourceProvider(target)), same(noView));
    expect(heard, [noView], reason: 'the page heard of no new source');

    // Built apart, over the registering view: equal to the wait for the
    // view, and waiting too.
    final apart = _searchContainer(Stream.value(registering));
    await pumpEventQueue();
    final waiting = apart.read(gridSourceProvider(target));
    expect(identical(waiting, noView), isFalse);
    expect(waiting == noView, isTrue);
    expect(waiting.hashCode, noView.hashCode);
    expect(await _answers(waiting), isFalse);
  });

  // Ruling 3G-75: page 0 reads the holder's kept hits before the entry, so a
  // grid opened while its section's place isn't known shows them at once.
  test('a Search grid opened over a registering view while the holder holds '
      "the section's hits shows them at once, asking nothing; so does its own "
      "pending entry's wait, and the source once the entry comes (3G-9's "
      "re-review, N2; lens A's Q2)", () async {
    final films = skyEntry('pkg-a', sub: 'films', name: 'Films');
    final hits = [
      for (var i = 0; i < 3; i++)
        SearchHit(
          title: 'Hit $i',
          target: ProviderTitle(
            films.plugin,
            'https://site.test/films/$i',
            provider: films.provider,
            name: 'Hit $i',
          ),
        ),
    ];
    final kept = [for (final hit in hits) browseItemOfHit(hit)];
    final views = StreamController<SearchableProviders>.broadcast();
    addTearDown(views.close);
    final fake = FakeSearchSources();
    final container = _searchContainer(
      views.stream,
      sources: fake,
      held: SearchResultsState(
        query: 'dune',
        sections: [
          SearchSection(
            provider: films,
            status: SearchSectionStatus.results,
            hits: hits,
          ),
        ],
      ),
    );
    final target = SearchSectionGrid('dune', films.id, name: 'Films');
    views.add(viewOf([skyEntry('pkg-a', state: SearchableState.pending)]));
    await pumpEventQueue();

    /// Whether [source]'s page 0 answers at once.
    bool atOnce(GridSource source) => source.fetch(
      GridRequest(page: 0, loaded: 0, filter: null, scope: CallScope()),
    ) is SynchronousFuture<GridBatch>;

    // Opened while the plugin registers: the wait, whose page 0 is the kept
    // hits, at once.
    final heard = _heard(container, target);
    final page = container.listen(
      gridPageControllerProvider(target, 'route-n2'),
      (_, _) {},
    );
    final waiting = heard.single;
    expect((waiting as SearchSectionGridSource).entry, isNull);
    expect(atOnce(waiting), isTrue);
    await pumpEventQueue();
    expect(page.read().phase, GridPhase.loaded);
    expect(page.read().items, kept);

    // Its own entry pending: the same wait, so the page doesn't restart.
    views.add(
      viewOf([
        skyEntry(
          'pkg-a',
          sub: 'films',
          name: 'Films',
          state: SearchableState.pending,
        ),
      ]),
    );
    await pumpEventQueue();
    expect(container.read(gridSourceProvider(target)), same(waiting));
    expect(heard, [waiting]);

    // The entry comes: a source over it, whose page 0 is the kept hits
    // again, at once.
    views.add(viewOf([films, skyEntry('pkg-a', sub: 'series')]));
    await pumpEventQueue();
    final listed = container.read(gridSourceProvider(target));
    expect((listed as SearchSectionGridSource).entry, films);
    expect(heard, [waiting, listed]);
    expect(atOnce(listed), isTrue);
    await pumpEventQueue();
    expect(page.read().phase, GridPhase.loaded);
    expect(page.read().items, kept);

    expect(fake.searches, isEmpty, reason: 'nothing asked');
    expect(fake.stremio, isEmpty);
    expect(fake.tmdb, isEmpty);
  });

  // Plan 3F (Task 3F-4; Ruling 3F-4): the two Explore kinds.
  test("a TmdbListGrid's source is a TmdbListGridSource, equal for an equal "
      'target', () {
    final container = _exploreContainer();
    const target = TmdbListGrid(
      'popularMovies',
      genre: '28',
      year: 2024,
      minRating: 7.5,
      language: 'kn-IN',
      name: 'Popular movies',
    );
    final source = _heard(container, target).single;
    expect(source, isA<TmdbListGridSource>());
    expect((source as TmdbListGridSource).target, target);

    // An equal target, built at run time: the same provider's source.
    final equal = TmdbListGrid(
      ['popular', 'Movies'].join(),
      genre: '28',
      year: 2024,
      minRating: 7.5,
      language: 'kn-IN',
      name: _l10n.popularMovies,
    );
    expect(equal, isNot(same(target)));
    expect(container.read(gridSourceProvider(equal)), same(source));
    // Another app's source for it: equal, with the same hash.
    final other = _exploreContainer().read(gridSourceProvider(target));
    expect(other, isNot(same(source)));
    expect(other, source);
    expect(other.hashCode, source.hashCode);

    // A target that differs in one field: a source that isn't equal.
    for (final unequal in const [
      TmdbListGrid(
        'popularTv',
        genre: '28',
        year: 2024,
        minRating: 7.5,
        language: 'kn-IN',
        name: 'Popular movies',
      ),
      TmdbListGrid(
        'popularMovies',
        genre: '18',
        year: 2024,
        minRating: 7.5,
        language: 'kn-IN',
        name: 'Popular movies',
      ),
      TmdbListGrid(
        'popularMovies',
        genre: '28',
        year: 2023,
        minRating: 7.5,
        language: 'kn-IN',
        name: 'Popular movies',
      ),
      TmdbListGrid(
        'popularMovies',
        genre: '28',
        year: 2024,
        minRating: 7,
        language: 'kn-IN',
        name: 'Popular movies',
      ),
      TmdbListGrid(
        'popularMovies',
        genre: '28',
        year: 2024,
        minRating: 7.5,
        language: 'hi-IN',
        name: 'Popular movies',
      ),
      TmdbListGrid(
        'popularMovies',
        genre: '28',
        year: 2024,
        minRating: 7.5,
        language: 'kn-IN',
      ),
    ]) {
      final unlike = container.read(gridSourceProvider(unequal));
      expect(unlike, isA<TmdbListGridSource>(), reason: '$unequal');
      expect(unlike, isNot(source), reason: '$unequal');
    }
    // A list no TmdbList names: the unavailable source.
    expect(
      container.read(gridSourceProvider(const TmdbListGrid('popular'))),
      isA<UnavailableGridSource>(),
    );
  });

  test("an AniListSectionGrid's source is an AniListSectionGridSource, equal "
      'for an equal target', () {
    final container = _exploreContainer();
    const target = AniListSectionGrid(
      'trending',
      genre: 'Action',
      year: 2025,
      minScore: 70,
      titleLanguage: 'romaji',
      name: 'Trending right now',
    );
    final source = _heard(container, target).single;
    expect(source, isA<AniListSectionGridSource>());
    expect((source as AniListSectionGridSource).target, target);

    // An equal target, built at run time: the same provider's source.
    final equal = AniListSectionGrid(
      ['trend', 'ing'].join(),
      genre: 'Action',
      year: 2025,
      minScore: 70,
      titleLanguage: 'romaji',
      name: 'Trending right now',
    );
    expect(equal, isNot(same(target)));
    expect(container.read(gridSourceProvider(equal)), same(source));
    // Another app's source for it: equal, with the same hash.
    final other = _exploreContainer().read(gridSourceProvider(target));
    expect(other, isNot(same(source)));
    expect(other, source);
    expect(other.hashCode, source.hashCode);

    // A target that differs in one field: a source that isn't equal.
    for (final unequal in const [
      AniListSectionGrid(
        'movies',
        genre: 'Action',
        year: 2025,
        minScore: 70,
        titleLanguage: 'romaji',
        name: 'Trending right now',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Drama',
        year: 2025,
        minScore: 70,
        titleLanguage: 'romaji',
        name: 'Trending right now',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        year: 2024,
        minScore: 70,
        titleLanguage: 'romaji',
        name: 'Trending right now',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        year: 2025,
        minScore: 60,
        titleLanguage: 'romaji',
        name: 'Trending right now',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        year: 2025,
        minScore: 70,
        titleLanguage: 'native',
        name: 'Trending right now',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        year: 2025,
        minScore: 70,
        titleLanguage: 'romaji',
      ),
    ]) {
      final unlike = container.read(gridSourceProvider(unequal));
      expect(unlike, isA<AniListSectionGridSource>(), reason: '$unequal');
      expect(unlike, isNot(source), reason: '$unequal');
    }
    // A section no AniListSection names: the unavailable source.
    expect(
      container.read(gridSourceProvider(const AniListSectionGrid('popular'))),
      isA<UnavailableGridSource>(),
    );
  });

  test('neither case is built again when the TMDB key, the AniList client or '
      'the locale changes', () async {
    addTearDown(() => TmdbConfig.setUserApiKey(null));
    final language = _MovingLocale(const Locale('en'));
    final container = _exploreContainer(language);
    const films = TmdbListGrid('popularMovies');
    const anime = AniListSectionGrid('trending');
    final heardFilms = _heard(container, films);
    final heardAnime = _heard(container, anime);
    final filmsSource = heardFilms.single;
    final animeSource = heardAnime.single;
    final en = lookupAppLocalizations(const Locale('en'));
    expect(
      filmsSource.title,
      exploreTmdbRowTitleOf(TmdbList.popularMovies, en),
    );
    expect(
      animeSource.title,
      exploreAnimeRowTitleOf(AniListSection.trending, en),
    );
    final tmdbClient = container.read(tmdbClientProvider);
    final aniListClient = container.read(aniListClientProvider);

    // The person's TMDB key changes, to a made-up one; both clients are
    // built again, as a new endpoint or memory-pressure bus builds them; and
    // the app moves to Hindi.
    TmdbConfig.setUserApiKey('made-up-3f-4-grid-key');
    container
      ..invalidate(tmdbClientProvider)
      ..invalidate(aniListClientProvider);
    expect(container.read(tmdbClientProvider), isNot(same(tmdbClient)));
    expect(container.read(aniListClientProvider), isNot(same(aniListClient)));
    language.moveTo(const Locale('hi'));
    await pumpEventQueue();

    // No case was built again, not even into an equal source.
    expect(container.read(gridSourceProvider(films)), same(filmsSource));
    expect(container.read(gridSourceProvider(anime)), same(animeSource));
    expect(heardFilms, [filmsSource]);
    expect(heardAnime, [animeSource]);
    // Each source reads the language as it is read: Hindi's titles now.
    final hi = lookupAppLocalizations(const Locale('hi'));
    expect(
      filmsSource.title,
      exploreTmdbRowTitleOf(TmdbList.popularMovies, hi),
    );
    expect(
      animeSource.title,
      exploreAnimeRowTitleOf(AniListSection.trending, hi),
    );
  });
}
