// The app harness over the real router (task 1E-6): what the tests of the
// shell, the Back ladder, the deep links and the player route stand on. It
// stands in test/support/ beside the helper it tests.
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show Clipboard, MethodChannel, SystemChannels, SystemNavigator;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:nightfall/nightfall.dart'
    show
        FocusStop,
        FormFactor,
        NfContext,
        NfLetterGrid,
        NfRail,
        NfScrollBehavior,
        NfTextScaling,
        NfToastClearance,
        NfToastHost;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, pumpNf;
import 'package:skystream/app/router/routes.dart';
import 'package:skystream/app/shell/back_shortcuts.dart';
import 'package:skystream/app/shell/desktop_title_bar.dart';
import 'package:skystream/app/shell/tab_memory.dart' show TabPage;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupTimeline, startupTimelineProvider;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, HomeProviders;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/extensions/application/hub_runtime.dart'
    show hubLeftOutProvider;
import 'package:skystream/features/home/home.dart';

import '../common/home/support/home_fakes.dart' show alphaBase;
import '../features/home/support/home_screen_fakes.dart'
    show homeScreenOverrides, rowsFeed;
import 'player_probe.dart';
import 'pump_router_app.dart';
import 'settings_stops.dart';

/// A provider that a test of the harness overrides, to see that its overrides
/// reach the app's scope.
final _answer = Provider<int>((ref) => 1);

/// The context of the Home screen, a place inside the app.
BuildContext _inApp(WidgetTester tester) =>
    tester.element(find.byType(HomeScreen));

void main() {
  testWidgets('it lays the app out like the preset: its theme, its form '
      'factor, Nightfall\'s scrolling and the app\'s language', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
      FormFactorPreset.desktop,
    ]) {
      await pumpRouterApp(tester, preset: preset);
      final context = _inApp(tester);
      expect(context.nf.device, preset.device, reason: preset.name);
      expect(FormFactor.of(context).isTv, preset.isTv, reason: preset.name);
      expect(
        ScrollConfiguration.of(context),
        isA<NfScrollBehavior>(),
        reason: preset.name,
      );
      expect(Localizations.localeOf(context), const Locale('en'));
      expect(Directionality.of(context), TextDirection.ltr);
    }
  });

  testWidgets('a text direction of right to left is the locale Arabic, and '
      'the direction that goes with it', (tester) async {
    await pumpRouterApp(tester, textDirection: TextDirection.rtl);
    final context = _inApp(tester);
    expect(Localizations.localeOf(context), const Locale('ar'));
    expect(Directionality.of(context), TextDirection.rtl);
  });

  testWidgets('Reduce Motion is off in the app unless the test asks for it, '
      'and on when it does', (tester) async {
    await pumpRouterApp(tester);
    expect(MediaQuery.disableAnimationsOf(_inApp(tester)), isFalse);
    await pumpRouterApp(tester, reduceMotion: true);
    expect(MediaQuery.disableAnimationsOf(_inApp(tester)), isTrue);
  });

  testWidgets('the text scale is limited by NfTextScaling, as it is in the '
      'app', (tester) async {
    const setting = 3.0;
    tester.platformDispatcher.textScaleFactorTestValue = setting;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      // What NfTextScaling makes of the setting in a tree of its own.
      late double limited;
      await pumpNf(
        tester,
        Builder(
          builder: (context) {
            limited = MediaQuery.textScalerOf(context).scale(10);
            return const SizedBox();
          },
        ),
        preset: preset,
        around: (navigator) => NfTextScaling(child: navigator),
      );
      expect(
        limited,
        lessThan(const TextScaler.linear(setting).scale(10)),
        reason: '${preset.name}: the limit is at work on the setting',
      );
      await pumpRouterApp(tester, preset: preset);
      expect(
        MediaQuery.textScalerOf(_inApp(tester)).scale(10),
        limited,
        reason: preset.name,
      );
    }
  });

  testWidgets('its overrides go to the one scope above the app, which the '
      'app and a route pushed later both read', (tester) async {
    final app = await pumpRouterApp(
      tester,
      overrides: [_answer.overrideWithValue(7)],
    );
    expect(app.container.read(_answer), 7);
    expect(ProviderScope.containerOf(_inApp(tester)), same(app.container));
    // The player is pushed after the app is up. It is the probe, which the
    // harness's own override of the player's builder gives, and not the real
    // player, so the pushed route reads that scope; the caller's override is
    // in it too.
    unawaited(
      app.router.push(
        kPlayerPath,
        extra: PlayerLaunch(
          item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
          videoUrl: 'v',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pushed = ProviderScope.containerOf(
      tester.element(find.byType(PlayerProbe)),
    );
    expect(pushed, same(app.container));
    expect(pushed.read(_answer), 7);
    final other = await pumpRouterApp(tester);
    expect(other.container.read(_answer), 1);
  });

  // Plan 2J (Ruling 2J-23, I1): the harness gives each of 2J's seams that the
  // real router's screens read a default, which a test's own override of the
  // same provider replaces: a scope takes one override of a provider.
  testWidgets('a test\'s own override replaces the harness\'s default', (
    tester,
  ) async {
    const skipping = SafeStartDecision(skipExtensions: true, failedStarts: 2);
    const offLine =
        'Extensions are off for this launch, because the app didn\'t start '
        'properly. They load again next time.';

    /// The extensions of [system] left out beside another one, in [app].
    Map<ExtensionId, String> leftOut(
      RouterHarness app,
      ExtensionSystem system,
    ) => app.container.read(hubLeftOutProvider(system));

    // The defaults: a launch as usual, and nothing left out in any system.
    final usual = await pumpRouterApp(tester, location: '/settings/skystream');
    expect(
      usual.container.read(safeStartDecisionProvider),
      same(SafeStartDecision.normal),
    );
    for (final system in ExtensionSystem.values) {
      expect(leftOut(usual, system), isEmpty, reason: system.name);
    }
    expect(find.text(offLine), findsNothing);

    // The test's own safe start replaces the default, and a system's page reads
    // it; the default it did not replace stays.
    final own = await pumpRouterApp(
      tester,
      location: '/settings/skystream',
      overrides: [safeStartDecisionProvider.overrideWithValue(skipping)],
    );
    expect(own.container.read(safeStartDecisionProvider), same(skipping));
    expect(find.text(offLine), findsOneWidget);
    expect(leftOut(own, ExtensionSystem.nuvio), isEmpty);

    // So does an override of a whole family.
    final beside = {const ExtensionId(ExtensionSystem.nuvio, 'one'): 'Two'};
    final family = await pumpRouterApp(
      tester,
      location: '/settings/skystream',
      overrides: [hubLeftOutProvider.overrideWith((_, _) => beside)],
    );
    for (final system in ExtensionSystem.values) {
      expect(leftOut(family, system), beside, reason: system.name);
    }
    expect(
      family.container.read(safeStartDecisionProvider).skipExtensions,
      isFalse,
    );
  });

  testWidgets('the Default Home Screen tab is where the app starts, and a '
      'location, when given, is where a link starts it', (tester) async {
    // Registered first, so it runs after the harness's own tear-down.
    addTearDown(
      () => expect(
        tester.platformDispatcher.defaultRouteName,
        '/',
        reason: 'the platform\'s initial route is cleared with the test',
      ),
    );
    final app = await pumpRouterApp(tester, defaultHome: AppDestination.search);
    expect(app.location, '/search');
    final linked = await pumpRouterApp(
      tester,
      defaultHome: AppDestination.search,
      location: settingsPage,
    );
    expect(linked.location, settingsPage);
  });

  testWidgets('it records what the app tells the platform: whether the '
      'framework handles Back, and how often the app exits', (tester) async {
    // Android is set by the variant: SystemNavigator tells the platform whether
    // the framework handles Back on Android alone (1E Ruling 50).
    //
    // Settings is the Default Home Screen tab, so its root is where the system
    // takes Back and leaves. At another tab's root the shell keeps Back, and
    // goes to the default tab first (1E-10).
    final app = await pumpRouterApp(
      tester,
      defaultHome: AppDestination.settings,
    );
    expect(tester.binding.lifecycleState, AppLifecycleState.resumed);
    expect(app.frameworkHandlesBack, isFalse);
    expect(app.exits, 0);
    app.router.go(settingsPage);
    await tester.pumpAndSettle();
    expect(app.frameworkHandlesBack, isTrue, reason: 'a page can be popped');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect((app.location, app.frameworkHandlesBack), ('/settings', false));
    expect(app.exits, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.exits, 1, reason: 'nothing to pop: the app asks to exit');
    unawaited(SystemNavigator.pop());
    await tester.pump();
    expect(app.exits, 2);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'the builder chain is in the order of contract 3.6 (text scaling, toast '
    'host, back shortcuts, title bar), the title bar is there on Windows and '
    'Linux only, and the window manager answers it',
    (tester) async {
      await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
      // The bar's first look at the window comes 150 ms after it is mounted, and
      // fails the test with a MissingPluginException if nobody answers.
      await tester.pump(const Duration(milliseconds: 300));
      final desktop = defaultTargetPlatform != TargetPlatform.android;
      expect(
        find.byKey(DesktopTitleBar.stripKey),
        desktop ? findsOneWidget : findsNothing,
      );
      expect(
        find.ancestor(
          of: find.byType(DesktopTitleBar),
          matching: find.byType(BackShortcuts),
        ),
        findsOneWidget,
      );
      // The toast host is above BackShortcuts, the bar and the routes, so that
      // a toast draws over them and NfToasts.of finds it from any page, and
      // below NfTextScaling, so that the card stays inside the text-scale limit
      // (the app's chain, contract §3.6).
      expect(
        find.ancestor(
          of: find.byType(BackShortcuts),
          matching: find.byType(NfToastHost),
        ),
        findsOneWidget,
        reason: 'the toast host is above BackShortcuts',
      );
      expect(
        find.ancestor(
          of: find.byType(NfToastHost),
          matching: find.byType(NfTextScaling),
        ),
        findsOneWidget,
        reason: 'NfTextScaling is above the toast host',
      );
      if (desktop) {
        // The order matters to the bar: the room it keeps clear at the top
        // reaches the toast host only when the host is above the bar.
        final clearance = find
            .descendant(
              of: find.byType(DesktopTitleBar),
              matching: find.byType(NfToastClearance),
            )
            .first;
        expect(
          find.ancestor(of: clearance, matching: find.byType(NfToastHost)),
          findsOneWidget,
        );
      }
      // The window manager says false to every question about the window, which
      // the plugin types as a bool, and null to every other call.
      const window = MethodChannel('window_manager');
      for (final question in ['isMaximized', 'isFullScreen', 'isAlwaysOnTop']) {
        expect(await window.invokeMethod<bool>(question), isFalse);
      }
      expect(await window.invokeMethod<Object?>('minimize'), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.android,
    }),
  );

  testWidgets('a restart gives the restored router and container, and the '
      'harness reads them', (tester) async {
    final app = await pumpRouterApp(tester);
    final router = app.router;
    final container = app.container;
    app.router.go(settingsPage);
    await tester.pumpAndSettle();
    await tester.restartAndRestore();
    expect(app.router, isNot(same(router)));
    expect(app.container, isNot(same(container)));
    expect(app.location, settingsPage);
  });

  // A test's own handler on the platform channel replaces the recorder, which
  // then hears nothing (e13 of the final wave): it forwards what it does not
  // answer, or it counts for itself.
  testWidgets('a test\'s own handler on the platform channel silences the '
      'recorder, unless it forwards the calls it does not answer', (
    tester,
  ) async {
    final app = await pumpRouterApp(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return <String, Object?>{'text': 'copied'};
        }
        return await app.forwardPlatformCall(call);
      },
    );
    expect((await Clipboard.getData(Clipboard.kTextPlain))?.text, 'copied');
    unawaited(SystemNavigator.pop());
    await tester.pump();
    expect(app.exits, 1, reason: 'forwarded to the recorder');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    unawaited(SystemNavigator.pop());
    await tester.pump();
    expect(app.exits, 1, reason: 'a handler that forwards nothing silences it');
  });

  // A guard for the tests that stand on the tabs' first stops (A3 of the final
  // wave). Settings has a stop for each of its sections, with General's first,
  // and beside them General's own rows (plan 6A). Since plan 2J (Task 2J-7)
  // Search is a screen of its own: its first stop is its field, then, since plan
  // 3G (Task 3G-11; plan 3I, decision 3), its bar's provider pill, All
  // providers, and with no extension (the harness's default view) its empty
  // state's Extensions button. Since plan 3T (Ruling 3T-7) a TV's bar is U3's
  // band, with no search button, the letter grid's Search key being U3's; and
  // since Task 3T-6 (Rulings 3T-2 and 3T-3) the grid's 41 keys follow the pills,
  // in the grid's own order,
  // `search-grid.<key>` for each of its rows' keys, then Space, Backspace,
  // Clear, Keyboard and Search, before the empty state's button, as U3 builds
  // its keyboard column before its results column. Since plan 3E (Task 3E-3)
  // Home is a screen of its own too: with the harness's defaults, nothing
  // installed and nothing chosen, it is the first-run state, which starts on
  // Add repository, then Go to Extensions. Since plan 3F (Task 3F-13b; Ruling
  // 3F-21) Explore is a screen of its own as well: with the harness's defaults,
  // TMDB mode with no TMDB key, it is the no-key state, whose stops are the
  // header's source and a button for each other source, Explore Anime, where it
  // starts, and Explore Stremio; since plan 6E (6E-R11) one for a TMDB key comes
  // after them. Since plan 5A
  // (Task 5A-5) Library is one too: with the harness's defaults, nothing in any
  // of its tabs, it is Downloads, empty, whose stops are the three tabs. So
  // every tab has a stop, and the assertions in the files named below that need
  // one with none put a made-up page in Library's place (`libraryWithoutStop`);
  // the ones about where Home starts name home-add-repository, and none of them
  // shows the real Search tab on a TV. When a tab's stops change they change
  // again, and this test is the one that says where.
  testWidgets('on a TV Home starts on its first-run state\'s Add repository, '
      'then Go to Extensions; Explore with no TMDB key has its source and its '
      'two other pages and starts on Explore Anime; Library has its three tabs '
      'and starts on '
      'Downloads; Search starts on its field; Settings has the rows of its '
      'list and of the page beside it', (tester) async {
    final stops = <AppDestination, List<String>>{};
    final starts = <AppDestination, String?>{};
    for (final destination in AppDestination.values) {
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: destination.path,
      );
      stops[destination] = [
        for (final stop in tester.widgetList<FocusStop>(
          find.descendant(
            of: find.byType(TabPage),
            matching: find.byType(FocusStop),
          ),
        ))
          stop.id,
      ];
      starts[destination] = focusedStopId();
    }
    const reason =
        'The assertions in test/app/shell/tv_shell_focus_test.dart, '
        'shell_back_test.dart and shell_back_controller_test.dart assume '
        'that Explore with no TMDB key starts on explore-state.anime, under '
        'its header, which holds the source alone, explore-source (since plan '
        '3F, Ruling 3F-21; plan 3S, decision 10), with explore-state.stremio '
        'after it (Task 3S-10) and then explore-state.key (6E-R11), that '
        "Home starts on its first-run state's home-add-repository, with "
        'home-go-extensions after it, that Settings has the rows of its '
        'list, settingsListStops, and starts on the first, with the page of '
        'that one beside it, settingsFirstPageStops, and that '
        'the real Search tab, which starts on search-field, is never shown on '
        'a TV there. A tab that has stops, or another first stop, changes '
        'where focus goes in each of them: update those assertions with it. '
        "Since plan 3T (Ruling 3T-7) Search's bar on a TV has no search-go, "
        'and since Task 3T-6 (Rulings 3T-2 and 3T-3) its letter grid, '
        "search-grid, holds 41 stops after the bar's, and with nothing "
        'installed to search the bar has no pill (plan 3I, Task 3I-5). Library '
        'starts on its selected tab while that is empty (plan 5A, 5A-R21); a '
        'case about a tab with no stop takes libraryWithoutStop.';
    expect(stops, {
      AppDestination.home: ['home-add-repository', 'home-go-extensions'],
      AppDestination.search: [
        'search-field',
        for (final row in NfLetterGrid.letterRows)
          for (final key in row.split('')) 'search-grid.$key',
        for (final key in ['space', 'backspace', 'clear', 'keyboard', 'submit'])
          'search-grid.$key',
        'search-extensions',
      ],
      AppDestination.explore: [
        'explore-source',
        'explore-state.anime',
        'explore-state.stremio',
        'explore-state.key',
      ],
      AppDestination.library: [
        'library-tabs.downloads',
        'library-tabs.bookmarks',
        'library-tabs.history',
      ],
      AppDestination.settings: [
        ...settingsListStops,
        ...settingsFirstPageStops,
      ],
    }, reason: reason);
    expect(starts, {
      AppDestination.home: 'home-add-repository',
      AppDestination.search: 'search-field',
      AppDestination.explore: 'explore-state.anime',
      AppDestination.library: 'library-tabs.downloads',
      AppDestination.settings: settingsFirstStop,
    }, reason: reason);
  });

  // Plan 3E (Ruling 3E-64(c), the final review's M3): Home's rails read the
  // launch's start-up timeline on the first frame of its rows (Ruling 3E-22),
  // which start-up gives on a device: the harness gives a fresh one each
  // pump, so a test that shows Home's rows needs none of its own.
  testWidgets("Home's rows show over the harness's own start-up timeline, a "
      "fresh one each pump, which a test's own replaces", (tester) async {
    List<Override> rows() => [
      for (final override in homeScreenOverrides(
        choice: HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: rowsFeed(sections: 2, items: 6, posters: false),
        continueWatching: const [],
      ))
        // The harness's own navigator, and no timeline of the test's.
        if (override.origin != appNavigatorProvider &&
            override.origin != startupTimelineProvider)
          override,
    ];
    final rail = find.byWidgetPredicate(
      (widget) => widget is NfRail && widget.id == 'home-row.0',
    );
    final app = await pumpRouterApp(tester, overrides: rows());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(rail, findsOneWidget, reason: "Home's rows show");
    final first = app.container.read(startupTimelineProvider);
    final again = await pumpRouterApp(tester, overrides: rows());
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(
      again.container.read(startupTimelineProvider),
      isNot(same(first)),
      reason: 'a fresh one each pump',
    );
    final own = StartupTimeline();
    final mine = await pumpRouterApp(
      tester,
      overrides: [...rows(), startupTimelineProvider.overrideWithValue(own)],
    );
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(mine.container.read(startupTimelineProvider), same(own));
    expect(tester.takeException(), isNull);
  });

  testWidgets("Home's choice holds a choice made through it and notes it, "
      'writing nothing; an entry that isn\'t ready throws at the call, as the '
      'real one does (Ruling 3E-38, M3)', (tester) async {
    final app = await pumpRouterApp(tester);
    final choice = app.container.read(homeChoiceProvider.notifier);
    expect(app.container.read(homeChoiceProvider), const HomeUnchosen());
    await choice.chooseNothing();
    expect(app.container.read(homeChoiceProvider), const HomeShowsNothing());
    await choice.choose(_ready);
    expect(app.container.read(homeChoiceProvider), HomeChosen(_ready.id));
    expect(() => choice.choose(_pending), throwsArgumentError);
    expect(app.container.read(homeChoiceProvider), HomeChosen(_ready.id));
    expect(app.homeChoices, ['chooseNothing', 'choose ${_ready.id}']);
  });
}

/// A SkyStream plugin's base provider, ready.
const _ready = HomeProvider(
  id: 'skystream:dev.skystream.harness.ready',
  plugin: ExtensionId(ExtensionSystem.skystream, 'dev.skystream.harness.ready'),
  name: 'Ready',
  registration: '1',
  state: SearchableState.ready,
);

/// A SkyStream plugin still loading: one entry for the whole of it.
const _pending = HomeProvider(
  id: 'skystream:dev.skystream.harness.pending',
  plugin: ExtensionId(
    ExtensionSystem.skystream,
    'dev.skystream.harness.pending',
  ),
  name: 'Pending',
  state: SearchableState.pending,
);
