// The search sign before the name of Home's provider (the owner, 28 December 2026), over
// the app's real router: its press shows Search for a new search of that provider alone.
// What stood in Search before goes, its choice of a provider is an ordinary one, and what
// is typed there afterwards is Search's own.
//
// Which signs stand before the name, and where, is home_search_sign_test's.
//
// Every provider and title is made up.
import 'dart:async';

import 'package:flutter/widgets.dart' show EditableText, SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, NfPickerPill;
import 'package:sky_core/sky_core.dart' show AppDestination, SearchSectionGrid;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/browse/grid_page_body.dart' show GridPageBody;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_field_call.dart';
import 'package:skystream/common/search/search_handover.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/features/search/search.dart' show SearchScreen;

import '../../features/home/support/home_screen_fakes.dart';
import '../../support/app_golden.dart';
import '../../support/grid_fakes.dart' show FakeGridSource;
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';

/// The provider that Home shows, and another beside it.
final _harbor = skyEntry('com.test.harbor', name: 'Harbor Films');
final _lantern = csEntry('Lantern', provider: 'Lantern Shows');

final Finder _screen = find.byType(SearchScreen);

/// [entry] as Home lists it.
HomeProvider _homeOf(SearchableProvider entry) => HomeProvider(
  id: entry.id,
  plugin: entry.plugin,
  provider: entry.provider,
  name: entry.name,
  registration: '1',
  state: entry.state,
);

final class _App {
  _App(this.tester, this.router, this.sources, this.views, {required this.tv});

  final WidgetTester tester;
  final bool tv;
  final RouterHarness router;
  final FakeSearchSources sources;
  final StreamController<SearchableProviders> views;

  SearchResultsState get results =>
      router.container.read(searchResultsProvider);

  SearchChoice get choice => router.container.read(searchLastChoiceProvider);

  EditableText get field => tester.widget<EditableText>(
    find.descendant(of: _screen, matching: find.byType(EditableText)),
  );

  String get typed => field.controller.text;

  /// What Search's provider pill reads.
  String get pill => tester
      .widget<NfPickerPill>(
        find.ancestor(
          of: findStop('search-provider'),
          matching: find.byType(NfPickerPill),
        ),
      )
      .label;

  Future<void> goTab(AppDestination tab) async {
    router.container.read(appNavigatorProvider).goTab(tab);
    await tester.pumpAndSettle();
  }

  void _focus(String stop) {
    final page = tester.element(
      stop.startsWith('home') ? find.byType(HomeScreen) : _screen,
    );
    FocusEngine.of(page).focusStop(FocusMemory.routeKeyOf(page), stop);
  }

  /// Types [text] into the field and searches for it: on a TV by OK on the field, whose
  /// panel then has the text.
  Future<void> search(String text) async {
    if (tv) {
      _focus('search-field');
      await tester.pump();
      field.controller.text = text;
      await tester.pump();
      await press(tester, 'O');
      expectFocus('ime.field');
    } else {
      await tester.enterText(find.byType(EditableText), text);
    }
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  /// Presses the sign, on a TV with its remote.
  Future<void> pressSign() async {
    if (tv) {
      _focus('home-pill');
      await tester.pump();
      await press(tester, 'L');
      expectFocus('home-search');
      await press(tester, 'O');
    } else {
      await tester.tap(findStop('home-search'));
    }
    await tester.pumpAndSettle();
  }

  /// That Search stands as its new search of [only] alone does.
  void expectNew(SearchableProvider only, {required String why}) {
    expect(router.location, '/search', reason: why);
    expect(typed, isEmpty, reason: why);
    // The cursor stands in it, and on a TV the focus, whose OK opens the keyboard.
    expect(focusedStopId(), 'search-field', reason: why);
    if (!tv) expect(field.focusNode.hasFocus, isTrue, reason: why);
    expect(results.query, isEmpty, reason: why);
    expect(results.sections, isEmpty, reason: why);
    expect(choice.only, ChosenProvider.of(only), reason: why);
    expect(pill, 'Only ${only.name}', reason: why);
    // Nothing is left for a later return.
    expect(router.container.read(searchHandoverProvider), isNull, reason: why);
    expect(
      router.container.read(searchFieldCallProvider),
      isFalse,
      reason: why,
    );
  }
}

/// Pumps the app on Home, which shows [chosen], while Search has [entries].
Future<_App> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  SearchableProvider? chosen,
  List<SearchableProvider>? entries,
}) async {
  final provider = _homeOf(chosen ?? _harbor);
  final sources = FakeSearchSources();
  final views = StreamController<SearchableProviders>.broadcast();
  addTearDown(views.close);
  final first = viewOf(entries ?? [_harbor, _lantern]);
  final router = await pumpRouterApp(
    tester,
    preset: preset,
    overrides: [
      for (final override in homeScreenOverrides(
        choice: HomeChosen(provider.id),
        view: AsyncData(HomeProviders([provider])),
        feed: rowsFeed(provider: provider, posters: false),
        continueWatching: const [],
      ))
        // The router harness gives its own.
        if (override.origin != appNavigatorProvider) override,
      searchSourcesProvider.overrideWithValue(sources),
      searchableProvidersProvider.overrideWith((ref) async* {
        yield first;
        yield* views.stream;
      }),
      gridSourceProvider.overrideWith((ref, target) => FakeGridSource()),
    ],
  );
  return _App(tester, router, sources, views, tv: preset.isTv);
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    testWidgets('it shows Search with the field empty and ready, and Home\'s '
        'provider alone chosen; what was searched before is gone, and what is '
        'searched then is asked of that one (${preset.name})', (tester) async {
      final app = await _pump(tester, preset: preset);
      // Search still has a query of every provider, with its titles.
      await app.goTab(AppDestination.search);
      await app.search('glass');
      expect(app.sources.asked, [_harbor.id, _lantern.id]);
      app.sources.searchOf(_harbor).answer(['Glass One', 'Glass Two']);
      await tester.pumpAndSettle();
      expect(app.results.query, 'glass');
      expect(app.choice.only, isNull);

      await app.goTab(AppDestination.home);
      await app.pressSign();
      app.expectNew(_harbor, why: 'the first time');

      app.sources.searches.clear();
      await app.search('harbor');
      expect(app.sources.asked, [_harbor.id]);

      // From then on it is Search's own: it comes back as it was left.
      await app.goTab(AppDestination.library);
      await app.goTab(AppDestination.search);
      expect(app.typed, 'harbor');
      expect(app.results.query, 'harbor');
      expect(app.choice.only, ChosenProvider.of(_harbor));

      // And once more; the empty field comes back too, not the text before it.
      await app.goTab(AppDestination.home);
      await app.pressSign();
      app.expectNew(_harbor, why: 'the second time');
      await app.goTab(AppDestination.library);
      await app.goTab(AppDestination.search);
      expect(app.typed, isEmpty);
      expect(app.results.query, isEmpty);
      expect(app.choice.only, ChosenProvider.of(_harbor));
    });
  }

  testWidgets('a whole list left open over Search is gone too', (tester) async {
    final app = await _pump(tester);
    await app.goTab(AppDestination.search);
    await app.search('glass');
    unawaited(
      app.router.container
          .read(appNavigatorProvider)
          .openGrid(SearchSectionGrid('glass', _lantern.id, name: 'Lantern')),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(GridPageBody), findsOneWidget);
    app.router.container.read(appNavigatorProvider).goTab(AppDestination.home);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await app.pressSign();
    expect(find.byType(GridPageBody, skipOffstage: false), findsNothing);
    app.expectNew(_harbor, why: 'over a list');
  });

  testWidgets('it takes the place of another provider chosen there, and leaves '
      'Movies & Shows or Live TV as it was', (tester) async {
    for (final live in [false, true]) {
      final app = await _pump(
        tester,
        entries: [
          _harbor,
          _lantern,
          skyEntry('com.test.channels', kinds: liveKinds),
        ],
      );
      app.router.container
          .read(searchLastChoiceProvider.notifier)
          .keep(SearchChoice(live: live).withOnly(_lantern));
      await app.pressSign();
      app.expectNew(_harbor, why: 'live: $live');
      expect(app.choice, SearchChoice(live: live).withOnly(_harbor));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a provider that still loads is chosen by its name, and searched '
      'once it is there', (tester) async {
    // Its plugin alone is known, by an entry of its own.
    final loading = csEntry('Lantern', state: SearchableState.pending);
    final app = await _pump(
      tester,
      chosen: _lantern,
      entries: [_harbor, loading],
    );
    await app.pressSign();
    app.expectNew(_lantern, why: 'while it loads');
    app.views.add(viewOf([_harbor, _lantern]));
    await tester.pumpAndSettle();
    app.expectNew(_lantern, why: 'once it is there');
    await app.search('glass');
    expect(app.sources.asked, [_lantern.id]);
  });
}
