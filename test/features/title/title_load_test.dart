// A title page's load (plan 2J, Task 2J-8; Rulings 2J-7, 2J-19 and 2J-40;
// Ruling 2J-23's I4 and M15; Review Focus 3). It hears the searchable-providers
// view and never watches it, so it loads once, when its provider is ready, and
// a view that changes later neither loads it again nor cancels its load. A
// missing title, or one whose extension couldn't load, asks nothing. Popping
// the page cancels its load.
//
// Plan 4B (Task 4B-1; 4B-R1 and 4B-R3): what the card that opened the page knew
// is taken once, as the page is built, by the page of that title alone, and
// every state has it. The page is named as its card was.
//
// The runtimes are faked at the provider level: titleServiceProvider gives a
// FakeTitleService, whose resolve is the app's own and whose loads the test
// answers, and searchableProvidersProvider the views of the test's stream.
// The missing cases build their views from rows, with searchableProvidersOf.
//
// Plan 3K (Tasks 3K-4b and 3K-5; Rulings 3K-13 to 3K-16; Review Focus 4): each
// of TMDB's and AniList's failures shows as the page's state by its kind: the
// key's, with nothing to retry; no details; or a failure, with Retry, a cancel
// the page did not ask for cut short. A TMDB series' seasons are no part of the
// load: title_opening_test.dart has the first of them, title_shelf_test.dart
// the others.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show
        AniListNotFound,
        AniListOffline,
        AniListRateLimited,
        AniListRefused,
        AniListUnreadable,
        ExtensionPluginRecord,
        MetadataCancelled,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRateLimited,
        TmdbRefused,
        TmdbUnreadable;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/metadata/tmdb_key.dart' show keepTmdbKey;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/device_network.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/title.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../developer/support/fakes.dart';
import 'support/network_fakes.dart';
import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// A ready SkyStream base provider, its title, and that title's page.
final _entry = skyEntry('com.example.plugin');
final _title = titleOf(_entry);
final _page = TitlePageKey(_title, 'the route');

/// What a card of [target] knew: its name, a poster and a year.
TitleSeed _card(
  TitleTarget target, {
  String title = 'Glass Harbor: Part One',
}) => TitleSeed(
  BrowseItem(
    title: title,
    target: target,
    posterUrl: 'https://img.test/card.jpg',
    year: 2021,
  ),
);

/// A plugin row, installed and switched on unless told otherwise.
ExtensionPluginRecord _row(
  ExtensionId id, {
  bool installed = true,
  bool enabled = true,
}) => ExtensionPluginRecord(
  id: id,
  installedVersion: installed ? '1' : null,
  enabled: enabled,
);

void main() {
  test("loading shows the target's name, then loaded", () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    expect(
      page.load,
      const TitleLoading(name: 'Glass Harbor'),
      reason: 'before the view comes',
    );
    expect(service.loads, isEmpty);

    await give(views, viewOf([_entry]));
    expect(page.load, const TitleLoading(name: 'Glass Harbor'));
    final load = service.loads.single;
    expect(load.target, _title);
    expect(load.ready, ResolutionReady(provider: _entry));

    final title = loadedTitle(title: 'Glass Harbor (2021)');
    load.answer(title);
    await pumpEventQueue();
    final loaded = page.load as TitleLoaded;
    expect(loaded.title, title);
    expect(
      loaded.name,
      'Glass Harbor (2021)',
      reason: "the loaded title's name",
    );
    expect(page.loadStates.whereType<TitleLoading>(), hasLength(1));
  });

  // Ruling 2J-51 (3): a plugin or an add-on can answer with no name.
  test("a loaded title with a blank name takes the target's, so the page "
      'always names it', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    await give(views, viewOf([_entry]));
    final blank = loadedTitle(title: '  ', episodes: episodesOf(2));
    service.loads.single.answer(blank);
    await pumpEventQueue();
    final loaded = page.load as TitleLoaded;
    expect(loaded.name, 'Glass Harbor');
    expect(
      loaded.title.item.title,
      'Glass Harbor',
      reason: 'its poster and its player',
    );
    // The rest is as it loaded.
    expect(loaded.title.item.url, blank.item.url);
    expect(loaded.title.item.provider, blank.item.provider);
    expect(loaded.title.item.description, blank.item.description);
    expect(loaded.title.origin, blank.origin);
    expect(loaded.title.item.episodes, episodesOf(2));

    // A target with no name of its own leaves the blank as it is.
    const nameless = ProviderTitle(
      ExtensionId(ExtensionSystem.skystream, 'com.example.plugin'),
      'https://site.test/com.example.plugin/title',
    );
    final second = FakeTitleService();
    final other = openPageOf(nameless, second, views);
    await give(views, viewOf([_entry]));
    second.loads.single.answer(blank);
    await pumpEventQueue();
    final unnamed = other.load as TitleLoaded;
    expect(unnamed.name, isNull);
    expect(unnamed.title.item.title, '  ');
  });

  test('a failure shows its reason, and Retry loads once more', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    await give(views, viewOf([_entry]));
    service.loads.single.fail(
      ExtensionTimedOut(_entry.plugin, const Duration(seconds: 90)),
    );
    await pumpEventQueue();
    expect(
      page.load,
      const TitleFailed(ExtensionProblem.tooSlow, name: 'Glass Harbor'),
    );

    page.loader.retry();
    expect(page.load, const TitleLoading(name: 'Glass Harbor'));
    expect(service.loads, hasLength(2), reason: 'once more');
    expect(service.loads.last.ready, ResolutionReady(provider: _entry));

    // Anything else that fails is "other", never its own words.
    service.loads.last.fail(StateError('the plugin threw'));
    await pumpEventQueue();
    expect(
      page.load,
      const TitleFailed(ExtensionProblem.other, name: 'Glass Harbor'),
    );
    page.loader.retry();
    expect(service.loads, hasLength(3));
    service.loads.last.answer(loadedTitle());
    await pumpEventQueue();
    expect(page.load, isA<TitleLoaded>());

    // Retry does nothing once the title is loaded.
    page.loader.retry();
    await pumpEventQueue();
    expect(service.loads, hasLength(3));
    expect(page.load, isA<TitleLoaded>());
  });

  // Ruling 2J-51 (4): a cancel is no failure a person is shown as one
  // (failureReasonOf's callers tell it apart), and the page's own cancel never
  // lands. One it did not ask for, its runtime closed or its plugin gone, is
  // told as cut short.
  test('a cancel the page did not ask for reads cut short, and Retry loads '
      'again', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    await give(views, viewOf([_entry]));
    service.loads.single.fail(ExtensionCancelled(_entry.plugin));
    await pumpEventQueue();
    expect(
      page.load,
      const TitleFailed(ExtensionProblem.cutShort, name: 'Glass Harbor'),
    );
    expect(
      page.load,
      isNot(const TitleFailed(ExtensionProblem.other, name: 'Glass Harbor')),
      reason: 'not "something went wrong"',
    );

    page.loader.retry();
    expect(service.loads, hasLength(2));
    service.loads.last.answer(loadedTitle());
    await pumpEventQueue();
    expect(page.load, isA<TitleLoaded>());
  });

  test('Retry while its extension loads again waits, and loads once it is '
      'ready', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    await give(views, viewOf([_entry]));
    service.loads.single.fail(
      ExtensionCrashed(_entry.plugin, 'the worker died'),
    );
    await pumpEventQueue();
    expect(page.load, isA<TitleFailed>());

    // Meanwhile its plugin loads again: Retry waits for it, asking nothing.
    await give(
      views,
      viewOf([skyEntry('com.example.plugin', state: SearchableState.pending)]),
    );
    expect(page.load, isA<TitleFailed>(), reason: 'the view moves nothing');
    page.loader.retry();
    expect(page.load, const TitleWaiting(name: 'Glass Harbor'));
    expect(service.loads, hasLength(1));

    await give(views, viewOf([_entry]));
    expect(service.loads, hasLength(2));
    await give(views, viewOf([_entry, skyEntry('com.other')]));
    expect(service.loads, hasLength(2), reason: 'once');
  });

  // Review Focus 3: at launch, before the join registers the plugin, or from
  // a link or a restore.
  test('a waiting title loads once when its provider registers', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    final pending = skyEntry(
      'com.example.plugin',
      state: SearchableState.pending,
    );
    await give(views, viewOf([pending]));
    expect(page.load, const TitleWaiting(name: 'Glass Harbor'));
    expect(service.loads, isEmpty);

    // Another plugin moves, and this one still loads.
    await give(views, viewOf([pending, skyEntry('com.other')]));
    expect(page.load, const TitleWaiting(name: 'Glass Harbor'));
    expect(service.loads, isEmpty);

    await give(views, viewOf([_entry, skyEntry('com.other')]));
    expect(service.loads, hasLength(1));
    expect(page.load, const TitleLoading(name: 'Glass Harbor'));
    await give(views, viewOf([_entry]));
    await give(views, viewOf([_entry, skyEntry('com.third')]));
    expect(service.loads, hasLength(1), reason: 'once');

    service.loads.single.answer(loadedTitle());
    await pumpEventQueue();
    expect(page.load, isA<TitleLoaded>());
    expect(page.loadStates.whereType<TitleMissing>(), isEmpty);
  });

  // Ruling 2J-51 (5): the usual path from a search card, whose screen keeps
  // the keep-alive view loaded. The page resolves the view's value in its
  // build, and its first state is that one's: no other state comes first.
  test('a page opened over a view already loaded resolves it in its build: '
      'a ready title loads at once, a pending one waits, a missing one says '
      'so', () async {
    for (final (what, entry, first, loads) in [
      ('ready', _entry, const TitleLoading(name: 'Glass Harbor'), 1),
      (
        'pending',
        skyEntry('com.example.plugin', state: SearchableState.pending),
        const TitleWaiting(name: 'Glass Harbor'),
        0,
      ),
      (
        'missing',
        skyEntry('com.other'),
        const TitleMissing(name: 'Glass Harbor'),
        0,
      ),
    ]) {
      final service = FakeTitleService();
      final container = ProviderContainer.test(
        overrides: titleOverrides(
          service: service,
          views: Stream.value(viewOf([entry])),
        ),
      );
      // The search screen keeps the view loaded before any page opens.
      container.listen(searchableProvidersProvider, (_, _) {});
      await pumpEventQueue();
      expect(container.read(searchableProvidersProvider).hasValue, isTrue);

      final page = HeldPage(container, _page);
      expect(page.loadStates, [
        first,
      ], reason: '$what: its first state, and alone');
      expect(service.loads, hasLength(loads), reason: what);
      if (loads == 1) {
        service.loads.single.answer(loadedTitle());
        await pumpEventQueue();
        expect(page.load, isA<TitleLoaded>(), reason: what);
      }
      container.dispose();
    }
  });

  // Review Focus 3: after an uninstall or a switch-off.
  test('a missing title says so and asks nothing', () async {
    const sky = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');
    const cs = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Alpha');
    final registered = SkyStreamRegistered(
      plugin: sky,
      name: 'Example',
      registration: 1,
      providers: [
        SkyStreamServed(
          namespace: SkyStreamRuntime.baseNamespaceOf(sky.id),
          name: 'Example',
        ),
      ],
    );
    final cases = <(String, TitleTarget, SearchableInputs)>[
      (
        'an uninstalled plugin',
        const ProviderTitle(sky, 'https://site.test/1', name: 'Glass Harbor'),
        SearchableInputs(
          skyStreamPlugins: [_row(sky, installed: false)],
          skyStreamRegistered: [registered],
        ),
      ),
      (
        'a switched-off plugin',
        const ProviderTitle(sky, 'https://site.test/1', name: 'Glass Harbor'),
        SearchableInputs(
          skyStreamPlugins: [_row(sky, enabled: false)],
          skyStreamRegistered: [registered],
        ),
      ),
      (
        'CloudStream off',
        const ProviderTitle(
          cs,
          'https://alpha.test/1',
          provider: 'Alpha',
          name: 'Glass Harbor',
        ),
        SearchableInputs(
          cloudStreamPlugins: [_row(cs)],
          cloudStreamOn: false,
          cloudStreamProviders: const [(plugin: cs, name: 'Alpha')],
        ),
      ),
    ];
    for (final (what, target, inputs) in cases) {
      final service = FakeTitleService();
      final views = viewStream();
      final page = openPageOf(target, service, views);
      final view = searchableProvidersOf(inputs);
      expect(
        view.entryFor(target is ProviderTitle ? target.plugin : sky),
        isNull,
      );
      await give(views, view);
      expect(page.load, const TitleMissing(name: 'Glass Harbor'), reason: what);
      // A later view of the same asks nothing either.
      await give(views, viewOf([skyEntry('com.other')]));
      expect(page.load, const TitleMissing(name: 'Glass Harbor'), reason: what);
      expect(service.loads, isEmpty, reason: '$what: asks nothing');
      expect(
        page.loadStates.whereType<TitleLoading>(),
        hasLength(1),
        reason: what,
      );
      page.container.dispose();
    }
  });

  test('popping the page cancels its load', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    await give(views, viewOf([_entry]));
    final load = service.loads.single;
    expect(load.scope.isCancelled, isFalse);

    page.close();
    await pumpEventQueue();
    expect(load.scope.isCancelled, isTrue);
    // A late answer lands nowhere, and throws nothing.
    load.answer(loadedTitle());
    await pumpEventQueue();
  });

  // Ruling 2J-23, I4.
  test('a view change after a load loads nothing, and one during a load '
      'cancels nothing', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    await give(views, viewOf([_entry]));
    final load = service.loads.single;

    // During the load: the plugin loads again, others move, and it goes.
    for (final view in [
      viewOf([skyEntry('com.example.plugin', state: SearchableState.pending)]),
      viewOf([_entry, skyEntry('com.other')]),
      viewOf(const []),
    ]) {
      await give(views, view);
      expect(load.scope.isCancelled, isFalse);
      expect(service.loads, hasLength(1));
      expect(page.load, const TitleLoading(name: 'Glass Harbor'));
    }

    final title = loadedTitle(episodes: episodesOf(3));
    load.answer(title);
    await pumpEventQueue();
    final loaded = page.load;
    expect(loaded, isA<TitleLoaded>());

    // After it: nothing loads again, and nothing goes missing.
    for (final view in [
      viewOf(const []),
      viewOf([_entry]),
      viewOf([skyEntry('com.example.plugin', state: SearchableState.failed)]),
    ]) {
      await give(views, view);
      expect(service.loads, hasLength(1));
      expect(page.load, loaded);
    }
  });

  // Ruling 2J-39 (5): a runtime built again builds the view again, which
  // passes through AsyncLoading with its last value.
  test('a view built again shows what the page showed: no flash of missing '
      'or waiting', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    final pending = skyEntry(
      'com.example.plugin',
      state: SearchableState.pending,
    );
    await give(views, viewOf([pending]));
    expect(page.load, const TitleWaiting(name: 'Glass Harbor'));
    page.loadStates.clear();

    page.container.invalidate(searchableProvidersProvider);
    await pumpEventQueue();
    expect(page.container.read(searchableProvidersProvider).isLoading, isTrue);
    expect(page.load, const TitleWaiting(name: 'Glass Harbor'));
    expect(page.loadStates, isEmpty);

    await give(views, viewOf([_entry]));
    expect(service.loads, hasLength(1));
    service.loads.single.answer(loadedTitle());
    await pumpEventQueue();
    final loaded = page.load;
    page.loadStates.clear();

    page.container.invalidate(searchableProvidersProvider);
    await pumpEventQueue();
    expect(page.load, loaded);
    expect(page.loadStates, isEmpty);
  });

  group('extensions whose list can\'t be read', () {
    test("a provider's title fails, and Retry reads the list again", () async {
      final service = FakeTitleService();
      final views = viewStream();
      final page = openPageOf(_title, service, views);
      views.addError(StateError('made up'));
      await pumpEventQueue();
      const failed = TitleFailed(ExtensionProblem.other, name: 'Glass Harbor');
      expect(page.load, failed);
      expect(service.loads, isEmpty);

      page.container.read(page.key.load.notifier).retry();
      await pumpEventQueue();
      views.addError(StateError('made up'));
      await pumpEventQueue();
      expect(page.load, failed);

      page.container.read(page.key.load.notifier).retry();
      await pumpEventQueue();
      await give(views, viewOf([_entry]));
      expect(page.load, const TitleLoading(name: 'Glass Harbor'));
      service.loads.single.answer(loadedTitle());
      await pumpEventQueue();
      expect(page.load, isA<TitleLoaded>());
    });

    test('it loads by itself once the list is there', () async {
      final service = FakeTitleService();
      final views = viewStream();
      final page = openPageOf(_title, service, views);
      views.addError(StateError('made up'));
      await pumpEventQueue();
      await give(views, viewOf([_entry]));
      expect(page.load, const TitleLoading(name: 'Glass Harbor'));
      expect(service.loads, hasLength(1));
    });

    test('a title of TMDB, AniList or an add-on loads all the same, once, and '
        'its own Retry asks for it again', () async {
      for (final target in <TitleTarget>[
        targetOf(tmdbLoaded()).target,
        const AniListTitle(1),
        // Stremio knows its add-ons.
        const StremioTitle('movie', 'tt1'),
      ]) {
        final service = FakeTitleService();
        final views = viewStream();
        final page = openPageOf(
          target,
          service,
          views,
          more: sourcesOverrides(FakeSourcesCalls()),
        );
        expect(service.loads, isEmpty, reason: '$target');
        views.addError(StateError('made up'));
        await pumpEventQueue();
        expect(service.loads, hasLength(1), reason: '$target');
        await give(views, viewOf([_entry]));
        expect(service.loads, hasLength(1), reason: '$target');
        service.loads.single.fail(StateError('made up'));
        await pumpEventQueue();
        page.container.read(page.key.load.notifier).retry();
        await pumpEventQueue();
        expect(service.loads, hasLength(2), reason: '$target');
      }
    });

    test('a title of an add-on fails while Stremio knows none of them yet, and '
        'asks nobody', () async {
      final service = FakeTitleService();
      final views = viewStream();
      final calls = FakeSourcesCalls()..startSlowly(ExtensionSystem.stremio);
      final page = openPageOf(
        const StremioTitle('movie', 'tt1', name: 'Glass Harbor'),
        service,
        views,
        more: sourcesOverrides(calls),
      );
      views.addError(StateError('made up'));
      await pumpEventQueue();
      const failed = TitleFailed(ExtensionProblem.other, name: 'Glass Harbor');
      expect(page.load, failed);
      expect(service.loads, isEmpty);

      calls.started(ExtensionSystem.stremio);
      page.container.read(page.key.load.notifier).retry();
      await pumpEventQueue();
      expect(service.loads, hasLength(1), reason: 'they are known now');
    });

    test(
      'one that fails for a moment is read again by itself, and nobody hears '
      'of it',
      () {
        fakeAsync((async) {
          final service = FakeTitleService();
          var reads = 0;
          final views = StreamController<SearchableProviders>.broadcast(
            onListen: () => reads++,
          );
          final page = openPageOf(_title, service, views);
          async.flushMicrotasks();
          // As a database throws. An Error is never tried again.
          views.addError(const FormatException('made up'));
          async.elapse(const Duration(milliseconds: 300));
          expect(reads, 2);
          views.add(viewOf([_entry]));
          async.elapse(const Duration(seconds: 1));
          expect(page.load, const TitleLoading(name: 'Glass Harbor'));
          expect(page.loadStates.whereType<TitleFailed>(), isEmpty);
          expect(service.loads, hasLength(1));
          unawaited(views.close());
        });
      },
    );

    test(
      'one that fails again and again says so after half a second, until the '
      'list is there',
      () {
        fakeAsync((async) {
          final service = FakeTitleService();
          late final StreamController<SearchableProviders> views;
          var fails = true;
          views = StreamController<SearchableProviders>.broadcast(
            onListen: () => scheduleMicrotask(
              () => fails
                  ? views.addError(const FormatException('made up'))
                  : views.add(viewOf([_entry])),
            ),
          );
          final page = openPageOf(_title, service, views);
          async.elapse(const Duration(milliseconds: 490));
          expect(page.load, const TitleLoading(name: 'Glass Harbor'));
          async.elapse(const Duration(milliseconds: 20));
          expect(page.load, isA<TitleFailed>());
          page.loadStates.clear();
          // Two more reads, which fail as well.
          async.elapse(const Duration(seconds: 2));
          expect(page.loadStates, isEmpty);
          fails = false;
          async.elapse(const Duration(seconds: 3));
          expect(page.loadStates, [const TitleLoading(name: 'Glass Harbor')]);
          expect(service.loads, hasLength(1));
          unawaited(views.close());
        });
      },
    );

    test('its own Retry works while the list still can\'t be read', () async {
      final service = FakeTitleService();
      final views = viewStream();
      final page = openPageOf(targetOf(tmdbLoaded()).target, service, views);
      views.addError(StateError('made up'));
      await pumpEventQueue();
      service.loads.single.fail(const TmdbUnreadable());
      await pumpEventQueue();
      expect(page.load, isA<TitleFailed>());
      page.container.read(page.key.load.notifier).retry();
      await pumpEventQueue();
      expect(service.loads, hasLength(2));
      expect(page.load, isA<TitleLoading>());
    });

    test('a list that came once and then fails changes nothing', () async {
      final service = FakeTitleService();
      final views = viewStream();
      final page = openPageOf(_title, service, views);
      final pending = skyEntry(
        'com.example.plugin',
        state: SearchableState.pending,
      );
      await give(views, viewOf([pending]));
      views.addError(StateError('made up'));
      await pumpEventQueue();
      expect(page.load, const TitleWaiting(name: 'Glass Harbor'));
    });
  });

  // Ruling 2J-23, M15: there is nothing to load again.
  testWidgets('a plugin the view marks failed shows the Extensions button and '
      'no Retry, and asks nothing', (tester) async {
    final service = FakeTitleService();
    final navigator = FakeNavigator();
    final failed = skyEntry(
      'com.example.plugin',
      state: SearchableState.failed,
    );
    await pumpAppScreen(
      tester,
      TitleScreen(target: _title),
      overrides: [
        ...titleOverrides(
          service: service,
          views: Stream.value(viewOf([failed])),
        ),
        appNavigatorProvider.overrideWithValue(navigator),
      ],
    );
    await tester.pump();
    final screen = tester.element(find.byType(TitleScreen));
    expect(
      ProviderScope.containerOf(
        screen,
        listen: false,
      ).read(titlePageOf(screen).load),
      const TitleExtensionFailed(name: 'Glass Harbor'),
    );
    expect(find.text("Its extension couldn't load"), findsOneWidget);
    expect(findStop('title-extensions'), findsOneWidget);
    expect(findStop('title-retry'), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(service.loads, isEmpty);

    await tester.tap(findStop('title-extensions'));
    await tester.pump();
    expect(navigator.pages, [SettingsPage.skystream]);
    expect(service.loads, isEmpty);
  });

  // -- What the card knew (plan 4B, 4B-R3; contract 4) ----------------------

  test('every state has what the card knew, each way a load can go', () async {
    final film = tmdbLoaded();
    final (target: filmTarget, view: filmView) = targetOf(film);
    SearchableProviders entryAs(SearchableState state) =>
        viewOf([skyEntry('com.example.plugin', state: state)]);
    final ways =
        <
          (
            String,
            TitleTarget,
            SearchableProviders,
            void Function(FakeTitleLoad load)?,
            TitleViewState Function(TitleSeed seed),
          )
        >[
          (
            'it waits for its extension',
            _title,
            entryAs(SearchableState.pending),
            null,
            (seed) => TitleWaiting(name: 'Glass Harbor', seed: seed),
          ),
          (
            "its extension couldn't load",
            _title,
            entryAs(SearchableState.failed),
            null,
            (seed) => TitleExtensionFailed(name: 'Glass Harbor', seed: seed),
          ),
          (
            'its extension is missing',
            _title,
            viewOf(const []),
            null,
            (seed) => TitleMissing(name: 'Glass Harbor', seed: seed),
          ),
          (
            'a safe start',
            _title,
            const SearchableProviders([], safeStart: true),
            null,
            (seed) => TitleOffThisLaunch(name: 'Glass Harbor', seed: seed),
          ),
          (
            'it loads',
            _title,
            viewOf([_entry]),
            (_) {},
            (seed) => TitleLoading(name: 'Glass Harbor', seed: seed),
          ),
          (
            'it has loaded',
            _title,
            viewOf([_entry]),
            (load) => load.answer(loadedTitle()),
            (seed) => TitleLoaded(loadedTitle(), seed: seed),
          ),
          (
            'nobody describes it',
            _title,
            viewOf([_entry]),
            (load) => load.answer(null),
            (seed) => TitleNotDescribed(name: 'Glass Harbor', seed: seed),
          ),
          (
            'it failed',
            _title,
            viewOf([_entry]),
            (load) => load.fail(
              ExtensionTimedOut(_entry.plugin, const Duration(seconds: 90)),
            ),
            (seed) => TitleFailed(
              ExtensionProblem.tooSlow,
              name: 'Glass Harbor',
              seed: seed,
            ),
          ),
          (
            'it was cut short',
            _title,
            viewOf([_entry]),
            (load) => load.fail(ExtensionCancelled(_entry.plugin)),
            (seed) => TitleFailed(
              ExtensionProblem.cutShort,
              name: 'Glass Harbor',
              seed: seed,
            ),
          ),
          (
            'TMDB needs a key',
            filmTarget,
            filmView,
            (load) => load.fail(const TmdbNoKey()),
            (seed) => TitleNeedsTmdbKey(name: 'Stand-in Film 1', seed: seed),
          ),
        ];
    for (final (what, target, view, end, shown) in ways) {
      final service = FakeTitleService();
      final views = viewStream();
      final seed = _card(target);
      final page = openPageOf(target, service, views, seed: seed);
      expect(
        page.load,
        TitleLoading(name: target.name, seed: seed),
        reason: '$what: from its first state',
      );
      await give(views, view);
      if (end != null) end(service.loads.single);
      await pumpEventQueue();
      expect(page.load, shown(seed), reason: what);
      expect(
        [for (final state in page.loadStates) state.seed],
        everyElement(same(seed)),
        reason: what,
      );
      page.container.dispose();
    }
  });

  // Plan 6E, Ruling 6E-R11: nobody has to come back and press anything.
  test(
    'another TMDB key loads a title that waits for one, and no other',
    () async {
      addTearDown(() => TmdbConfig.setUserApiKey(null));
      final film = tmdbLoaded();
      for (final (loaded, end, again) in <(LoadedTitle, Object?, bool)>[
        (film, const TmdbNoKey(), true),
        (film, const TmdbRefused(), true),
        (film, const TmdbOffline(), false),
        (film, null, false),
        (aniListLoaded(why: AniListNoSources.needsTmdbKey), null, true),
        (aniListLoaded(why: AniListNoSources.tmdbKeyRefused), null, true),
        (aniListLoaded(), null, false),
      ]) {
        final what = '${loaded.origin}, $end';
        final service = FakeTitleService();
        final views = viewStream();
        final (:target, :view) = targetOf(loaded);
        final container = ProviderContainer.test(
          overrides: [
            ...titleOverrides(service: service, views: views.stream),
            preferencesProvider.overrideWithValue(await testPreferences({})),
          ],
        );
        final page = HeldPage(container, TitlePageKey(target, 'the route'));
        await give(views, view);
        if (end == null) {
          service.loads.single.answer(loaded);
        } else {
          service.loads.single.fail(end);
        }
        await pumpEventQueue();
        await keepTmdbKey(container.read, 'fixture-one');
        await pumpEventQueue();
        expect(service.loads, hasLength(again ? 2 : 1), reason: what);
        if (again) {
          expect(page.load, isA<TitleLoading>(), reason: what);
          service.loads.last.answer(film);
          await pumpEventQueue();
          expect(page.load, isA<TitleLoaded>(), reason: what);
        }
        page.close();
        await pumpEventQueue();
        await keepTmdbKey(container.read, 'fixture-other');
        expect(
          service.loads,
          hasLength(again ? 2 : 1),
          reason: '$what, closed',
        );
      }
    },
  );

  test('a retry keeps what the card knew, and takes nothing that another card '
      'has put since', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final seed = _card(_title);
    final page = openPageOf(_title, service, views, seed: seed);
    await give(views, viewOf([_entry]));
    service.loads.single.fail(StateError('the plugin threw'));
    await pumpEventQueue();

    final later = _card(_title, title: 'Glass Harbor, from another card');
    final seeds = page.container.read(titleSeedsProvider)..put(later);
    page.loader.retry();
    expect(page.load, TitleLoading(name: 'Glass Harbor', seed: seed));
    service.loads.last.answer(loadedTitle());
    await pumpEventQueue();
    expect(page.load, TitleLoaded(loadedTitle(), seed: seed));
    expect(seeds.take(_title), same(later), reason: 'for the next page');
  });

  test("a page takes what its own title's card knew, once: nothing of "
      'another title, and nothing for a second page of the same', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final other = titleOf(skyEntry('com.other'), title: 'Heat');
    final seed = _card(other, title: 'Heat');
    final page = openPageOf(_title, service, views, seed: seed);
    expect(page.load, const TitleLoading(name: 'Glass Harbor'));

    // It is still there for its own title's page, and for one page alone.
    final container = page.container;
    final first = HeldPage(container, TitlePageKey(other, 'route 2'));
    expect(first.load, TitleLoading(name: 'Heat', seed: seed));
    final second = HeldPage(container, TitlePageKey(other, 'route 3'));
    expect(second.load, const TitleLoading(name: 'Heat'));
  });

  test('a page pushed, left and opened again takes no old seed', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views, seed: _card(_title));
    expect(page.load.seed, isNotNull);
    page.close();
    await pumpEventQueue();
    // On another route, as each push is; and on the same, as a restored one.
    for (final route in ['route 2', 'the route']) {
      final again = HeldPage(page.container, TitlePageKey(_title, route));
      expect(
        again.load,
        const TitleLoading(name: 'Glass Harbor'),
        reason: route,
      );
      again.close();
      await pumpEventQueue();
    }
  });

  test('a load started over keeps what the card knew', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final seed = _card(_title);
    final page = openPageOf(_title, service, views, seed: seed);
    await give(views, viewOf([_entry]));
    page.container.invalidate(page.key.load);
    await pumpEventQueue();
    expect(service.loads, hasLength(2));
    expect(service.loads.first.scope.isCancelled, isTrue);
    service.loads.last.answer(loadedTitle());
    await pumpEventQueue();
    expect(page.load, TitleLoaded(loadedTitle(), seed: seed));
  });

  test(
    'the page is named as its card was, before the title has loaded and '
    'after; the title itself keeps its own name, which the player takes',
    () async {
      for (final (card, before, after) in [
        (
          'Glass Harbor: Part One',
          'Glass Harbor: Part One',
          'Glass Harbor: Part One',
        ),
        // A card with a blank name says nothing.
        ('  ', 'Glass Harbor', 'Glass Harbor (2021)'),
      ]) {
        final service = FakeTitleService();
        final views = viewStream();
        final page = openPageOf(
          _title,
          service,
          views,
          seed: _card(_title, title: card),
        );
        expect(page.load.name, before);
        await give(views, viewOf([_entry]));
        service.loads.single.answer(loadedTitle(title: 'Glass Harbor (2021)'));
        await pumpEventQueue();
        final loaded = page.load as TitleLoaded;
        expect(loaded.name, after);
        expect(loaded.title.item.title, 'Glass Harbor (2021)');
        page.container.dispose();
      }
    },
  );

  // By hand (Ruling 2J-11): a screen hears a state only when it is unequal to
  // the last.
  test('a state is equal, hashed and said by its seed too', () {
    final states = <TitleViewState Function(TitleSeed? seed)>[
      (seed) => TitleLoading(name: 'Glass Harbor', seed: seed),
      (seed) => TitleWaiting(name: 'Glass Harbor', seed: seed),
      (seed) => TitleMissing(name: 'Glass Harbor', seed: seed),
      (seed) => TitleExtensionFailed(name: 'Glass Harbor', seed: seed),
      (seed) => TitleNotDescribed(name: 'Glass Harbor', seed: seed),
      (seed) => TitleOffThisLaunch(name: 'Glass Harbor', seed: seed),
      (seed) =>
          TitleFailed(ExtensionProblem.other, name: 'Glass Harbor', seed: seed),
      (seed) => TitleNeedsTmdbKey(name: 'Glass Harbor', seed: seed),
      (seed) => TitleLoaded(loadedTitle(), seed: seed),
    ];
    for (final state in states) {
      final one = state(_card(_title));
      expect(one, state(_card(_title)));
      expect(one.hashCode, state(_card(_title)).hashCode);
      expect(one, isNot(state(null)));
      expect(one, isNot(state(_card(_title, title: 'Glass Harbor'))));
      expect('$one', contains('TitleSeed('));
      expect('${state(null)}', isNot(contains('TitleSeed(')));
    }
  });

  // -- TMDB's titles and AniList's (plan 3K) --------------------------------

  // Plan 4B, Task 4B-2: which season comes first is what Play goes on in, so
  // no season is any part of the load (title_opening_test.dart).
  test('a TMDB series has loaded once its details are there', () async {
    final service = FakeTitleService();
    final series = tmdbSeries();
    final page = await openTmdb(service, series);
    expect(page.loadStates, [
      const TitleLoading(name: 'Stand-in Series 1001'),
      TitleLoaded(series),
    ]);
  });

  // Ruling 3K-14: what each of TMDB's and AniList's failures shows, by its
  // kind, caught before 2J's own catches. An AniList title's
  // TmdbNoKey, TmdbRefused and TmdbNotFound are its fallbacks inside the
  // load (Rulings 3K-9 and 3K-26), so they never reach its page, and its
  // rows hold the TMDB failures that do: an outage fails, with Retry, and is
  // never "not linked" (Review Focus 4).
  test("TMDB's and AniList's failures become the page's states", () async {
    final film = tmdbLoaded();
    final anime = aniListLoaded();
    const filmName = 'Stand-in Film 1';
    const animeName = 'Stand-in Anime 3';
    // The title whose page opens, what its load fails with, and what the page
    // shows.
    final rows = <(LoadedTitle, Object, TitleViewState)>[
      // A TMDB film's load.
      (film, const TmdbNoKey(), const TitleNeedsTmdbKey(name: filmName)),
      (
        film,
        const TmdbRefused(),
        const TitleNeedsTmdbKey(refused: true, name: filmName),
      ),
      (film, const TmdbNotFound(), const TitleNotDescribed(name: filmName)),
      (
        film,
        const TmdbOffline(),
        const TitleFailed(ExtensionProblem.noNetwork, name: filmName),
      ),
      (
        film,
        const TmdbRateLimited(retryAfter: Duration(seconds: 2)),
        const TitleFailed(ExtensionProblem.other, name: filmName),
      ),
      (
        film,
        const TmdbUnreadable(),
        const TitleFailed(ExtensionProblem.other, name: filmName),
      ),
      // Not the page's own cancel. None is known, since only the page's own
      // scope cancels its calls; one would show cut short (Ruling 3K-14).
      (
        film,
        const MetadataCancelled(),
        const TitleFailed(ExtensionProblem.cutShort, name: filmName),
      ),
      // An AniList title's load: AniList's failures, ani.zip's among them.
      (
        anime,
        const AniListNotFound(),
        const TitleNotDescribed(name: animeName),
      ),
      (
        anime,
        const AniListOffline(),
        const TitleFailed(ExtensionProblem.noNetwork, name: animeName),
      ),
      (
        anime,
        const AniListRefused(),
        const TitleFailed(ExtensionProblem.other, name: animeName),
      ),
      (
        anime,
        const AniListRateLimited(retryAfter: Duration(seconds: 2)),
        const TitleFailed(ExtensionProblem.other, name: animeName),
      ),
      (
        anime,
        const AniListUnreadable(),
        const TitleFailed(ExtensionProblem.other, name: animeName),
      ),
      // ... and the TMDB failures its check lets through.
      (
        anime,
        const TmdbOffline(),
        const TitleFailed(ExtensionProblem.noNetwork, name: animeName),
      ),
      (
        anime,
        const TmdbRateLimited(),
        const TitleFailed(ExtensionProblem.other, name: animeName),
      ),
      (
        anime,
        const TmdbUnreadable(),
        const TitleFailed(ExtensionProblem.other, name: animeName),
      ),
      (
        anime,
        const MetadataCancelled(),
        const TitleFailed(ExtensionProblem.cutShort, name: animeName),
      ),
    ];
    for (final (subject, failure, shown) in rows) {
      final what = '${subject.origin.runtimeType}, $failure';
      final service = FakeTitleService();
      final (:target, :view) = targetOf(subject);
      final views = viewStream();
      final page = openPageOf(target, service, views);
      await give(views, view);
      service.loads.single.fail(failure);
      await pumpEventQueue();
      expect(page.load, shown, reason: what);
      expect(page.loadStates, [
        TitleLoading(name: target.name),
        shown,
      ], reason: what);
      page.container.dispose();
    }
  });

  // Ruling 3K-13: a key's state is no failure. There is nothing to retry
  // until the key changes, a setting Phase 6 owns.
  test("Retry does nothing in a key's state", () async {
    const noKey = TitleNeedsTmdbKey(name: 'Stand-in Film 1');
    const refused = TitleNeedsTmdbKey(refused: true, name: 'Stand-in Film 1');
    for (final (failure, expected) in const [
      (TmdbNoKey(), noKey),
      (TmdbRefused(), refused),
    ]) {
      final service = FakeTitleService();
      final (:target, :view) = targetOf(tmdbLoaded());
      final views = viewStream();
      final page = openPageOf(target, service, views);
      await give(views, view);
      service.loads.single.fail(failure);
      await pumpEventQueue();
      final shown = page.load;
      expect(shown, expected, reason: '$failure');
      expect(shown.hashCode, expected.hashCode, reason: '$failure');

      page.loader.retry();
      await pumpEventQueue();
      expect(service.loads, hasLength(1), reason: '$failure: it asks nothing');
      expect(page.load, same(shown), reason: '$failure');
      // Nor does a view heard after it.
      await give(views, view);
      expect(service.loads, hasLength(1), reason: '$failure');
      expect(page.load, same(shown), reason: '$failure');
      page.container.dispose();
    }

    // Equal by refused and name, by hand (Ruling 2J-11). Its text says
    // which, and cuts an address in a name to its host.
    expect(noKey, isNot(refused));
    expect(noKey, isNot(const TitleNeedsTmdbKey(name: 'Stand-in Film 2')));
    expect(noKey, isNot(const TitleNeedsTmdbKey()));
    expect(
      noKey,
      isNot(const TitleFailed(ExtensionProblem.other, name: 'Stand-in Film 1')),
    );
    expect('$noKey', 'TitleNeedsTmdbKey(no key, Stand-in Film 1)');
    expect('$refused', 'TitleNeedsTmdbKey(refused, Stand-in Film 1)');
    final addressed =
        '${const TitleNeedsTmdbKey(name: 'https://site.test/a?k=made-up')}';
    expect(
      addressed,
      startsWith('TitleNeedsTmdbKey(no key, https://site.test'),
    );
    expect(addressed, isNot(contains('made-up')));
  });

  // Rulings 3K-13 and 3K-16, and plan 4D's R12: an anime shown from AniList's
  // own details is a series whose page has no Play, here with no episode to
  // list, and nothing it is asked asks for more.
  test('an AniList title shown from its own details is loaded, with no '
      'season and nothing more asked', () async {
    for (final why in AniListNoSources.values) {
      final service = FakeTitleService();
      final anime = aniListLoaded(why: why);
      final (:target, :view) = targetOf(anime);
      final views = viewStream();
      final page = openPageOf(target, service, views);
      await give(views, view);
      service.loads.single.answer(anime);
      await pumpEventQueue();
      final loaded = TitleLoaded(anime);
      const shelf = TitleShelfState(TitleKind.series);
      expect(page.load, loaded, reason: why.name);
      expect(page.shelf, shelf, reason: why.name);
      expect(service.episodeLoads, isEmpty, reason: why.name);

      page.seasons
        ..selectSeason(1)
        ..retrySeason();
      page.loader.retry();
      await pumpEventQueue();
      expect(service.loads, hasLength(1), reason: why.name);
      expect(service.episodeLoads, isEmpty, reason: why.name);
      expect(page.load, loaded, reason: why.name);
      expect(page.shelf, shelf, reason: why.name);
      expect(page.loadStates, [TitleLoading(name: target.name), loaded]);
      page.container.dispose();
    }
  });

  // Plan 4B, Task 4B-6: what no network is the reason for, the network's
  // return and the key's, and a title that loads again though it has loaded.
  group('the device has no network', () {
    /// The page of [target], its load asked for, on a device whose network is
    /// [network]'s.
    Future<(FakeTitleService, HeldPage)> ask(
      FakeNetwork network, [
      LoadedTitle? of,
    ]) async {
      final service = FakeTitleService();
      final (:target, :view) = targetOf(of ?? skyLoaded());
      final views = viewStream();
      final page = openPageOf(
        target,
        service,
        views,
        more: [deviceNetworkProvider.overrideWithValue(network)],
      );
      await give(views, view);
      return (service, page);
    }

    const plugin = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');
    final isOffline = isA<TitleFailed>().having(
      (load) => load.isOffline,
      'isOffline',
      isTrue,
    );

    test('a failure is told as that, whatever its runtime made of it, but one '
        'that a site or TMDB has answered', () async {
      for (final (of, failure, expected) in <(LoadedTitle, Object?, Matcher)>[
        (skyLoaded(), const ExtensionNetworkFailed(plugin, 'x'), isOffline),
        (
          skyLoaded(),
          const ExtensionTimedOut(plugin, Duration(seconds: 90)),
          isOffline,
        ),
        (skyLoaded(), StateError('the plugin threw'), isOffline),
        (tmdbLoaded(), const TmdbOffline(), isOffline),
        (aniListLoaded(), const AniListOffline(), isOffline),
        // No add-on could be asked for its details.
        (stremioLoaded(), null, isOffline),
        (
          skyLoaded(),
          const ExtensionNeedsPerson(plugin, 'vega.test'),
          isNot(isOffline),
        ),
        (tmdbLoaded(), const TmdbNotFound(), isA<TitleNotDescribed>()),
        (tmdbLoaded(), const TmdbNoKey(), isA<TitleNeedsTmdbKey>()),
      ]) {
        final network = FakeNetwork()..say(isUp: false);
        final (service, page) = await ask(network, of);
        expect(network.asked, 1, reason: 'as it began, for what is saved');
        final load = service.loads.single;
        failure == null ? load.answer(null) : load.fail(failure);
        await pumpEventQueue();
        expect(page.load, expected, reason: '$failure');
        expect(page.load.name, isNotNull);
        page.container.dispose();
      }
    });

    test(
      'a device that answers late holds nothing back for longer than a '
      'moment, and what it says then lands while the page still says why',
      () {
        fakeAsync((async) {
          for (final isRetried in [false, true]) {
            final network = FakeNetwork();
            final answer = network.answer = Completer<bool>();
            late HeldPage page;
            late FakeTitleService service;
            unawaited(ask(network).then((opened) => (service, page) = opened));
            async.elapse(Duration.zero);
            service.loads.single.fail(
              const ExtensionNetworkFailed(plugin, 'x'),
            );
            async.elapse(const Duration(milliseconds: 299));
            expect(page.load, isA<TitleLoading>());
            async.elapse(const Duration(milliseconds: 1));
            expect(
              page.load,
              const TitleFailed(
                ExtensionProblem.noNetwork,
                name: 'Glass Harbor',
              ),
            );
            if (isRetried) page.loader.retry();
            answer.complete(false);
            async.flushMicrotasks();
            expect(page.load, isRetried ? isA<TitleLoading>() : isOffline);
            page.container.dispose();
            async.flushMicrotasks();
          }
        });
      },
    );

    test('its return loads the title once, until it has gone again; nothing '
        'else does it', () async {
      final network = FakeNetwork()..say(isUp: false);
      final (service, page) = await ask(network);
      Future<void> fail() async {
        service.loads.last.fail(const ExtensionNetworkFailed(plugin, 'x'));
        await pumpEventQueue();
      }

      page.loader.networkIs(isUp: true);
      expect(service.loads, hasLength(1), reason: 'it loads already');
      await fail();
      page.loader.networkIs(isUp: false);
      expect(service.loads, hasLength(1));
      page.loader.networkIs(isUp: true);
      expect(service.loads, hasLength(2));
      await fail();
      page.loader.networkIs(isUp: true);
      expect(service.loads, hasLength(2), reason: 'once a return');
      page.loader
        ..networkIs(isUp: false)
        ..networkIs(isUp: true);
      expect(service.loads, hasLength(3));
      network.say(isUp: true);
      await fail();
      expect(page.load, isNot(isOffline));
      page.loader
        ..networkIs(isUp: false)
        ..networkIs(isUp: true);
      expect(service.loads, hasLength(3), reason: 'it failed for another');
    });
  });

  test('another TMDB key loads a title that waited for one, once, and none '
      'that has loaded', () async {
    addTearDown(() => TmdbConfig.setUserApiKey(null));
    final prefs = await testPreferences();
    final service = FakeTitleService();
    final film = tmdbLoaded();
    final (:target, :view) = targetOf(film);
    final views = viewStream();
    final page = openPageOf(
      target,
      service,
      views,
      more: [preferencesProvider.overrideWithValue(prefs)],
    );
    await give(views, view);
    for (final (index, failure) in const [TmdbNoKey(), TmdbRefused()].indexed) {
      service.loads.last.fail(failure);
      await pumpEventQueue();
      expect(page.load, isA<TitleNeedsTmdbKey>());
      await keepTmdbKey(page.container.read, 'made-up-$index');
      await pumpEventQueue();
      expect(page.load, isA<TitleLoading>());
      expect(service.loads, hasLength(index + 2));
    }
    service.loads.last.answer(film);
    await pumpEventQueue();
    await keepTmdbKey(page.container.read, 'made-up-2');
    await pumpEventQueue();
    expect(page.load, isA<TitleLoaded>());
    expect(service.loads, hasLength(3));
  });

  test("another TMDB key loads an anime again that AniList's own details stand "
      'for want of one, and no other', () async {
    addTearDown(() => TmdbConfig.setUserApiKey(null));
    for (final why in AniListNoSources.values) {
      final prefs = await testPreferences();
      final service = FakeTitleService();
      final anime = aniListLoaded(why: why);
      final (:target, :view) = targetOf(anime);
      final views = viewStream();
      final page = openPageOf(
        target,
        service,
        views,
        more: [preferencesProvider.overrideWithValue(prefs)],
      );
      await give(views, view);
      service.loads.single.answer(anime);
      await pumpEventQueue();
      expect(page.load, isA<TitleLoaded>());
      await keepTmdbKey(page.container.read, 'made-up');
      await pumpEventQueue();
      expect(
        service.loads,
        hasLength(switch (why) {
          .needsTmdbKey || .tmdbKeyRefused => 2,
          .notLinked || .tmdbUnreachable => 1,
        }),
        reason: why.name,
      );
      page.container.dispose();
    }
  });

  test('a title that has loaded loads anew when its page asks for that, and '
      'one that has not is left alone', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    await give(views, viewOf([_entry]));
    page.loader.reload();
    expect(service.loads, hasLength(1));
    service.loads.last.answer(loadedTitle());
    await pumpEventQueue();
    page.loader.reload();
    expect(page.load, const TitleLoading(name: 'Glass Harbor'));
    expect(service.loads, hasLength(2));
    service.loads.last.answer(loadedTitle(title: 'Glass Harbor (2021)'));
    await pumpEventQueue();
    expect(page.load.name, 'Glass Harbor (2021)');
  });
}
