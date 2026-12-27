// The app harness over the real router (1E-6): what the tests of the shell, the
// Back ladder, the deep links and the player route pump. It is the app's
// MaterialApp.router, its theme and its localisations, around the real
// `appRouterProvider`, with only the player replaced by a stand-in.
import 'dart:async' show StreamController;

import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform;
import 'package:flutter/services.dart'
    show MethodCall, MethodChannel, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfArtworkScope,
        NfScrollBehavior,
        NfTextScaling,
        NfTheme,
        NfToastHost,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        DeviceFacts,
        Episode,
        ExtensionId,
        ExtensionSystem,
        SafeStartDecision,
        StreamResult,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/in_memory.dart' show InMemoryProfileStore;
import 'package:sky_data/sky_data.dart'
    show
        AniListTitleLanguage,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepositoryStore,
        ForYouTitle,
        Preferences,
        TmdbSeasonDetails;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallResult,
        CallScope,
        CatalogRepositoryView,
        ExtensionCatalog,
        FanOutPacer,
        LaneLimits,
        LaneScheduler,
        NuvioStreamRequest,
        NuvioStreamsProgress,
        ShelfView,
        StremioSearchBatch,
        StremioStreamRequest,
        StremioStreamsGap,
        StremioStreamsProgress;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, pumpNfRouter;
import 'package:skystream/app/router/app_router.dart';
import 'package:skystream/app/router/navigation_overrides.dart';
import 'package:skystream/app/router/player_on_top.dart';
import 'package:skystream/app/router/player_screen_builder.dart';
import 'package:skystream/app/shell/back_shortcuts.dart';
import 'package:skystream/app/shell/desktop_title_bar.dart';
import 'package:skystream/app/shell/page_top.dart' show StatusBarPageTop;
import 'package:skystream/common/browse/grid_source.dart' show GridSource;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupTimeline, startupTimelineProvider;
import 'package:skystream/common/downloads/download_manager.dart'
    show downloadManagerProvider;
import 'package:skystream/common/downloads/left_overs.dart'
    show RemovalsLeftOver, removalsLeftOverProvider;
import 'package:skystream/common/downloads/removal.dart'
    show savedRemovalProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/extension_shelves.dart'
    show extensionShelfProvider;
import 'package:skystream/common/extensions/search_sources.dart'
    show ProviderAnswer, SearchHit, SearchSources, searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        searchableProvidersProvider;
import 'package:skystream/common/extensions/sources_calls.dart'
    show FindersOn, SourcesCalls, sourcesCallsProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/extensions/title_facts.dart' show TitleTrailer;
import 'package:skystream/common/extensions/title_service.dart'
    show
        AskedAddon,
        LoadedTitle,
        ProviderOrigin,
        ResolutionReady,
        ResolutionWaiting,
        TitleResolution,
        TitleService,
        titleServiceProvider;
import 'package:skystream/common/extensions/tmdb_addition.dart'
    show TmdbAddition;
import 'package:skystream/common/for_you/for_you.dart'
    show ForYou, forYouProvider;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatching, ContinueWatchingItem, continueWatchingProvider;
import 'package:skystream/common/home/home_choice.dart'
    show
        HomeChoice,
        HomeChoiceState,
        HomeChosen,
        HomeShowsNothing,
        HomeUnchosen,
        homeChoiceProvider;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, HomeProviders, homeProvidersProvider;
import 'package:skystream/common/l10n/app_localizations_delegates.dart'
    show appLocalizationsDelegates;
import 'package:skystream/common/metadata/explore_feed.dart'
    show
        ExploreFeed,
        ExploreFeedLive,
        ExploreFeedState,
        ExploreHeroIdle,
        ExploreKeyState,
        ExploreModeFeed,
        ExploreRowIdle,
        ExploreRowLoad,
        exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart'
    show
        ExploreFilters,
        ExploreMode,
        kExploreAnimeRows,
        kExploreDefaultLanguage,
        kExploreTmdbRows;
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/common/player/player_row_facts.dart'
    show PlayerRowFacts, playerRowFactsProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show profileStoreProvider;
import 'package:skystream/common/tmdb_account/tmdb_account.dart'
    show signedInTmdbAccountProvider;
import 'package:skystream/features/extensions/application/extension_settings.dart'
    show extensionSettingsProvider;
import 'package:skystream/features/extensions/application/hub_runtime.dart'
    show hubLeftOutProvider;
import 'package:skystream/features/home/application/home_synced_hint.dart'
    show HomeSyncedRowHint, homeSyncedRowHintProvider;
import 'package:skystream/features/library/application/library_bookmarks.dart'
    show libraryBookmarksProvider;
import 'package:skystream/features/library/application/library_collections.dart'
    show libraryCollectionsProvider;
import 'package:skystream/features/library/application/library_history.dart'
    show libraryHistoryProvider;
import 'package:skystream/features/library/application/library_downloads.dart'
    show libraryDownloadsProvider;
import 'package:skystream/features/library/application/library_tab.dart'
    show LibraryCounts, libraryCountsProvider;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/remote/application/remote_providers.dart'
    show foundHostsProvider;
import 'package:skystream/features/remote/domain/nearby.dart' show NearbyFault;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../app/support/test_preferences.dart';
import 'fake_download_manager.dart';
import 'new_engines.dart';
import 'no_remote.dart';
import 'player_probe.dart';
import 'player_settings_store.dart';

/// Pumps the app on its real router, laid out like [preset], and settles.
///
/// It is [pumpNfRouter] with the app's theme for the preset's device class,
/// Nightfall's scroll behaviour, the app's localisations, and state restoration
/// under `app`, so `WidgetTester.restartAndRestore` restarts it as a killed
/// process is restarted: with a new container and a new router, made from the
/// saved state.
///
/// - **The router** is `appRouterProvider`'s, read from the one
///   `ProviderScope` above the app. [defaultHome] is the Default Home Screen
///   tab it starts on. [overrides] go to that scope with this harness's own, so
///   the app and every route pushed later read them. A scope takes one override
///   of a provider, so a test overrides none of the four this harness does:
///   `defaultHomeDestinationProvider` (it passes [defaultHome]),
///   `playerScreenBuilderProvider`, `appNavigatorProvider` and
///   `playerUpProvider` (all three below).
/// - **Plan 2J's seams** that the real router's screens read have defaults
///   ([_defaults]; Ruling 2J-23, I1), so a test that reaches those screens
///   needs no start-up: a launch as usual (`safeStartDecisionProvider`), a
///   Search tab with nothing to search, over a scheduler of fixed lanes,
///   title pages whose titles wait for their extensions and load nothing,
///   and sources panels that find none, their gathers given the player's
///   language table, as start-up gives it (plan 2I); and since plan 3E
///   (Task 3E-3), a Home of a fresh install, nothing installed and nothing
///   chosen, so its first-run state; and since plan 3F (Task 3F-13b), an
///   Explore with no TMDB key, so its no-key state. A test replaces a default
///   by overriding the same provider or family in [overrides]: the harness
///   then leaves its own out, by the override's `origin`.
/// - **The navigator** is the app's own: `navigationOverrides()` gives
///   `appNavigatorProvider` the `GoRouterAppNavigator` on this router, so a
///   feature's `goTab` and `openPlayer` move the app as they do on a device,
///   and `playerUpProvider` the router's `playerPresenceProvider`, so a play
///   sees the player that is up, or still leaves.
/// - **The start.** A platform deep link wins over the default tab, as it does
///   in the app. [location] starts the app there, as a link would: it is set as
///   the platform's initial route, and cleared when the test ends.
/// - **The player** is `PlayerProbe` (`playerScreenBuilderProvider` is replaced
///   with it), so that no engine is needed.
/// - **Right to left** is the locale Arabic (1E Ruling 30): the strings, the
///   direction and the mirroring come from it, as in the app. A [textDirection]
///   of `TextDirection.rtl` is how a test asks for it.
/// - **A language that changes** (plan 3G, Task 3G-15a): [locale], when a
///   test gives one, is the language every page shows, from the first frame,
///   and the test changes it while the app runs, as the app's language
///   setting does on a device. It is a `Localizations.override` of the app's
///   own delegates round the chain below, built again at each change, so the
///   strings and the direction come from it. Without it the app's language
///   stays the one [textDirection] picks.
/// - **Around the navigator**, below `FocusEngine`, the rest of the app's
///   builder chain (contract §3.6) in its order: `NfTextScaling` (the app puts
///   it above the input scopes, which [pumpNfRouter] places first),
///   `NfToastHost`, so `NfToasts.of` finds a host from any page and a toast
///   draws over the routes, standing down while the player is on top
///   (`playerOnTopProvider`), `BackShortcuts`, so Esc, Alt+← and the mouse's
///   back button pop here as they do in the app, and `DesktopTitleBar`, so F11
///   works on a desktop platform and Windows and Linux have the window's buttons
///   over the app. The platform is the test's to set (1E Ruling 50): they are there
///   when a test makes it Windows or Linux. Round them all is
///   `StatusBarPageTop`, so a tap on iOS's status bar takes the page to its top
///   as in the app. `NfArtworkScope` is there, between the host and
///   `BackShortcuts`, when a test gives the [pictures] it answers with. Two scopes
///   of that chain are not here yet: `IdleActivityScope` and `StartupGate` (1G's;
///   they go inside the bar, round the router).
/// - **The window** is answered: the `window_manager` channel is mocked for the
///   test, so the bar's questions about the window have an answer. It says
///   `false` to each `is…` question (not maximised, not full screen, not on
///   top) and null to every other call. A test that needs another answer, or
///   wants to see the calls, installs its own handler after the pump.
/// - **The platform** is recorded: `SystemChannels.platform` is mocked for the
///   test, and the harness counts [RouterHarness.exits] and keeps the last
///   [RouterHarness.frameworkHandlesBack]. Every other call on that channel is
///   answered with null, so a test that needs an answer, `Clipboard`'s say,
///   installs its own handler after the pump. That handler replaces the
///   recorder, which then hears nothing: `exits` and `frameworkHandlesBack` stop
///   updating. So a test whose handler also counts exits answers the calls it
///   cares about and forwards the rest to
///   [RouterHarness.forwardPlatformCall]. A second [pumpRouterApp] in one test
///   installs a new recorder, and the first harness's `exits` and
///   `frameworkHandlesBack` stop updating.
Future<RouterHarness> pumpRouterApp(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  bool reduceMotion = false,
  AppDestination defaultHome = AppDestination.home,
  String? location,
  List<Override> overrides = const [],
  ValueListenable<Locale>? locale,
  BaseCacheManager? pictures,
}) async {
  final platform = _PlatformCalls();
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, platform.handle);
  messenger.setMockMethodCallHandler(_windowChannel, _answerWindow);
  addTearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    messenger.setMockMethodCallHandler(_windowChannel, null);
  });
  if (location != null) {
    tester.platformDispatcher.defaultRouteNameTestValue = location;
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
  }
  // A widget test starts with no app lifecycle state, and the app reports
  // SystemNavigator.setFrameworkHandlesBack only once it has one (WidgetsApp,
  // app.dart:1442-1456). A device is in the foreground when the app starts.
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  // What the test overrides itself: the providers and the families its
  // overrides name, whose defaults the harness then leaves out.
  final named = {for (final override in overrides) override.origin};
  final defaults = _defaults(await testPreferences(), preset.device);
  // riverpod_lint takes a ProviderScope for the root only as the direct
  // argument of runApp or pumpWidget, and it checks literal override lists.
  // This scope is the root in fact, so the list is built here and the scope
  // gets a variable (1E Ruling 35).
  final all = <Override>[
    playerScreenBuilderProvider.overrideWithValue(
      (launch) => PlayerProbe(launch: launch),
    ),
    defaultHomeDestinationProvider.overrideWithValue(defaultHome),
    ...navigationOverrides(),
    for (final fallback in defaults)
      if (!named.contains(fallback.origin)) fallback,
    ...overrides,
  ];
  await pumpNfRouter(
    tester,
    (context) => ProviderScope.containerOf(
      context,
      listen: false,
    ).read(appRouterProvider),
    preset: preset,
    textDirection: textDirection,
    reduceMotion: reduceMotion,
    theme: NfTheme.build(device: preset.device),
    locale: textDirection == TextDirection.rtl
        ? const Locale('ar')
        : const Locale('en'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    restorationScopeId: 'app',
    scrollBehavior: const NfScrollBehavior(),
    above: (app) => ProviderScope(overrides: all, child: app),
    around: (navigator) {
      final Widget pages = BackShortcuts(
        child: DesktopTitleBar(child: navigator),
      );
      final Widget scopes = NfTextScaling(
        // The toast host reads the player's state from the container, so it is
        // a Consumer; the rest of the chain is passed through it unbuilt.
        child: Consumer(
          builder: (context, ref, chain) => NfToastHost(
            suppressed: ref.watch(playerOnTopProvider),
            child: chain!,
          ),
          child: pictures == null
              ? pages
              : NfArtworkScope(
                  resolver: const PassThroughArtworkUrlResolver(),
                  cacheManager: pictures,
                  child: pages,
                ),
        ),
      );
      final Widget chain = StatusBarPageTop(child: scopes);
      if (locale == null) return chain;
      // The language the test gives, and changes: the chain is passed
      // through unbuilt, and every page below reads the strings anew.
      return ValueListenableBuilder<Locale>(
        valueListenable: locale,
        builder: (context, shown, chain) => Localizations.override(
          context: context,
          locale: shown,
          child: chain,
        ),
        child: chain,
      );
    },
  );
  await tester.pumpAndSettle();
  return RouterHarness._(tester, platform);
}

/// [pumpRouterApp], with [source] the source of every grid
/// (`gridSourceProvider`), as the tests of the grid routes and of the chrome
/// on a push pump the app (plan 3B, Ruling 3B-68). The source's items carry
/// no poster, since the harness has no artwork scope (Ruling 3B-33, M3).
Future<RouterHarness> pumpGridRouterApp(
  WidgetTester tester,
  GridSource source, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  bool reduceMotion = false,
  String? location,
}) => pumpRouterApp(
  tester,
  preset: preset,
  textDirection: textDirection,
  reduceMotion: reduceMotion,
  location: location,
  overrides: [
    gridSourceProvider.overrideWith((ref, target) => source),
    noRemote,
  ],
);

/// The defaults [pumpRouterApp] gives each of plan 2J's seams that the real
/// router's screens read (Ruling 2J-23, I1), unless a test overrides the same
/// provider or family itself:
/// - `preferencesProvider`: the app's preferences over memory, with nothing
///   stored ([testPreferences]), which Settings' list and its pages of rows read
///   (plan 6A). What else reads them on a device has a default of its own
///   below;
/// - `safeStartDecisionProvider`: [SafeStartDecision.normal], a launch that
///   loads extensions as usual. Start-up decides it on a device;
/// - `extensionCatalogsProvider`: the four systems' catalogs, in the update
///   pass's order, each with no repository ([_NoRepositories]). On a device
///   they stand on the database and the support folder, which this harness
///   does not open;
/// - `extensionPluginStoreProvider`: no extension installed ([_NoPlugins]). On a
///   device it stands on the database;
/// - `extensionRepositoryStoreProvider`: no extension added a repository
///   ([_NobodyAdded]), which CloudStream's hub reads (plan 6D). On a device it
///   stands on the database;
/// - `extensionShelfProvider`: nothing installed and no repository, for every
///   system, so an extension hub shows its first run (plan 6C). On a device it
///   reads the extension stores;
/// - `extensionSettingsProvider`: nobody knows which extensions have settings of
///   their own (plan 6D). On a device it asks SkyStream's runtime;
/// - `hubLeftOutProvider`: no scraper is left out beside another one (plan 6G).
///   On a device it follows Nuvio's runtime;
/// - `searchableProvidersProvider`: nothing to search, a fresh install's view
///   (Task 2J-7). On a device it follows the extension rows and the
///   runtimes;
/// - `searchSourcesProvider`: sources that answer nothing ([_NoAnswers]). On
///   a device they ask the runtimes;
/// - `extensionSchedulerProvider`: a scheduler of fixed lanes,
///   `LaneLimits(js: 2, cloudstream: 1, http: 4)`, closed with its container
///   (Ruling 2J-25, C-M1). On a device it is sized from the device facts,
///   which start-up reads and this harness does not;
/// - `titleServiceProvider`: every title waits for its extension
///   ([_WaitingTitles]), so a title page shows its frame and loads nothing,
///   as it did before the page read providers (Task 2J-8). On a device it
///   asks the runtimes;
/// - `sourcesCallsProvider`: sources that answer none ([_NoSources]), so a
///   sources panel a test opens over its own title service finds none
///   (Task 2J-9). On a device they ask the runtimes;
/// - `subtitleLanguageNameProvider`: the player's language table,
///   `languageNameOf`, which a sources panel's gather names a Stremio
///   stream's subtitles by (plan 2I, Ruling 2I-6). Start-up gives the same
///   on a device; unset, the provider throws;
/// - Home's four, which its screen's controller reads (plan 3E, Task 3E-3;
///   plan 3H, Task 3H-5), so the real Home shows a fresh install's first run:
///   - `homeProvidersProvider`: an empty view, there from the first frame. On
///     a device it waits for the data layer, which this harness doesn't open;
///   - `homeChoiceProvider`: nothing chosen, and a choice made through it
///     held and noted, nothing written ([_Unchosen];
///     [RouterHarness.homeChoices]). On a device it reads and writes the
///     preferences; the feed, left real, reads nothing for nothing chosen or
///     None;
///   - `continueWatchingProvider`: no rows, fixed, from its build
///     ([_NoHistory]). On a device it reads the history over the database;
///   - `forYouProvider`: nothing, fixed ([_NothingForYou]). On a device it reads
///     the history and the list that is kept over the database;
///   - `homeSyncedRowHintProvider`: false, a fresh install's, and a note made
///     through it held, nothing written ([_NoSyncedRowShown]). On a device it
///     reads and writes the preferences; the synced feed, left real, is signed
///     out, the test run having no client id, and reads nothing more.
/// - `startupTimelineProvider`: a new [StartupTimeline] each pump, the
///   launch's, which Home's rails read on the first frame of its rows (plan
///   3E, Ruling 3E-22; Ruling 3E-64(c), M3). On a device start-up makes it;
///   unset, the provider throws;
/// - `deviceFactsProvider`: a phone of 4 GB ([_phoneFacts]), of the middle
///   RAM class, which Home's screen and hero read for TV-low (plan 3E's
///   levers, Ruling 3E-24): no TV-low rule takes it for TV-low, so a TV
///   preset lays Home out as a TV of another class does. On a device
///   start-up reads them; unset, the provider throws. A case of TV-low gives
///   its own;
/// - `playerRowFactsProvider`: what the platform's engine can do on a device of
///   the preset's kind, one that turns its screen when asked, for the player's
///   rows of Settings. On a device it follows the engine, the facts and the
///   device's profile;
/// - `secureStoreProvider`: an empty one, for the passwords that go with the
///   player's settings ([playerSettingsInPreferences]). On a device it is the
///   platform's;
/// - `exploreFeedProvider`: Explore with no TMDB key, held ([_NoKeyExplore];
///   plan 3F, Task 3F-13b; Ruling 3F-21), so the real Explore shows its
///   no-key state and asks nothing. On a device the feed reads the
///   preferences, and its Anime mode asks AniList. A test of the real feed
///   overrides it with `ExploreFeed.new`, with the preferences and the clients
///   it reads;
/// - `foundHostsProvider`: a home network that nobody can look into, for the
///   phone remote's page in Settings, which would otherwise look for as long as
///   it is open. On a device the platform looks;
/// - `libraryCountsProvider`: nothing downloaded, bookmarked or watched, as on
///   a fresh install, known from the first frame (plan 5A, Task 5A-5), so
///   Library opens on Downloads and says it is empty. On a device it reads the
///   stores over the database;
/// - `libraryDownloadsProvider`, `libraryBookmarksProvider`,
///   `libraryCollectionsProvider` and `libraryHistoryProvider`: no download, no
///   bookmark, no collection and nothing watched, for the same reason (Tasks 5A-6,
///   5A-7 and 5A-9);
/// - `signedInTmdbAccountProvider`: nobody is signed in at TMDB. On a device it reads
///   the sign-in's mark in the database;
/// - `profileStoreProvider`: the one profile of a fresh install. On a device it
///   stands on the database;
/// - `downloadManagerProvider`: one that downloads nothing
///   ([FakeDownloadManager]; plan 5B, Task 5B-13). A removal goes to the case's
///   own `savedRemovalProvider`.
List<Override> _defaults(Preferences preferences, DeviceClass device) => [
  preferencesProvider.overrideWithValue(preferences),
  safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
  extensionCatalogsProvider.overrideWithValue(
    List<ExtensionCatalog>.unmodifiable([
      for (final system in ExtensionSystem.values) _NoRepositories(system),
    ]),
  ),
  extensionPluginStoreProvider.overrideWithValue(_NoPlugins()),
  extensionRepositoryStoreProvider.overrideWithValue(_NobodyAdded()),
  extensionShelfProvider.overrideWith(
    (ref, system) =>
        Stream.value(const ShelfView(installed: [], repositories: [])),
  ),
  extensionSettingsProvider.overrideWithBuild((_, _) => const {}),
  hubLeftOutProvider.overrideWith((_, _) => const {}),
  searchableProvidersProvider.overrideWith(
    (ref) => Stream.value(const SearchableProviders([])),
  ),
  searchSourcesProvider.overrideWithValue(const _NoAnswers()),
  extensionSchedulerProvider.overrideWith((ref) {
    final scheduler = LaneScheduler(
      limits: const LaneLimits(js: 2, cloudstream: 1, http: 4),
    );
    ref.onDispose(scheduler.close);
    return scheduler;
  }),
  titleServiceProvider.overrideWithValue(const _WaitingTitles()),
  sourcesCallsProvider.overrideWithValue(const _NoSources()),
  subtitleLanguageNameProvider.overrideWithValue(languageNameOf),
  homeProvidersProvider.overrideWithValue(const AsyncData(HomeProviders([]))),
  homeChoiceProvider.overrideWith(_Unchosen.new),
  continueWatchingProvider.overrideWith(_NoHistory.new),
  forYouProvider.overrideWith(_NothingForYou.new),
  homeSyncedRowHintProvider.overrideWith(_NoSyncedRowShown.new),
  startupTimelineProvider.overrideWithValue(StartupTimeline()),
  deviceFactsProvider.overrideWithValue(_phoneFacts),
  playerRowFactsProvider.overrideWith(
    (_) => PlayerRowFacts.of(
      newEngineOn(defaultTargetPlatform),
      DeviceFacts(
        isTv: device == DeviceClass.tv,
        isDesktopOs: device == DeviceClass.desktop,
        osLowRamFlag: false,
        is32BitUserland: false,
        totalRamMb: 4096,
      ),
      defaultTargetPlatform,
      turns: true,
    ),
  ),
  ...playerSettingsInPreferences,
  exploreFeedProvider.overrideWith(_NoKeyExplore.new),
  foundHostsProvider.overrideWith(
    (ref) => Stream.error(NearbyFault.unavailable),
  ),
  libraryCountsProvider.overrideWithValue(
    const LibraryCounts(
      downloads: AsyncData(0),
      bookmarks: AsyncData(0),
      history: AsyncData(false),
    ),
  ),
  libraryDownloadsProvider.overrideWith((ref) => Stream.value(const [])),
  profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
  removalsLeftOverProvider.overrideWith(NoRemovalsLeftOver.new),
  downloadManagerProvider.overrideWith(
    (ref) => FakeDownloadManager(removal: () => ref.read(savedRemovalProvider)),
  ),
  libraryBookmarksProvider.overrideWith((ref) => Stream.value(const [])),
  libraryCollectionsProvider.overrideWith((ref) => Stream.value(const [])),
  libraryHistoryProvider.overrideWith((ref) => Stream.value(const [])),
  signedInTmdbAccountProvider.overrideWithValue(null),
];

/// A phone of 4 GB, of the middle RAM class: the device facts of
/// [pumpRouterApp]'s app unless a test gives its own.
const _phoneFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// Home's choice with nothing chosen, held: the default of [pumpRouterApp]'s
/// Home, which reads no preferences. A choice made through it is noted in
/// [calls], as `choose <id>` or `chooseNothing`, and held as the real one
/// holds it, and nothing is written (Ruling 3E-38, M3).
///
/// Like the real choice, [choose] throws an [ArgumentError] at the call for
/// an entry that isn't ready (Ruling 3D-42(a)), noting nothing and holding
/// what it held.
final class _Unchosen extends HomeChoice {
  /// Each choice made through it, in order.
  final calls = <String>[];

  @override
  HomeChoiceState build() => const HomeUnchosen();

  @override
  Future<void> choose(HomeProvider provider) {
    if (provider.state != SearchableState.ready) {
      throw ArgumentError.value(
        provider,
        'provider',
        'not ready (${provider.state.name}): a picker offers ready entries '
            'alone',
      );
    }
    calls.add('choose ${provider.id}');
    state = HomeChosen(provider.id);
    return Future<void>.value();
  }

  @override
  Future<void> chooseNothing() {
    calls.add('chooseNothing');
    state = const HomeShowsNothing();
    return Future<void>.value();
  }
}

/// "For you" with nothing, from its build: the default of [pumpRouterApp]'s Home,
/// which reads no history and asks nobody.
final class _NothingForYou extends ForYou {
  @override
  List<ForYouTitle>? build() => const [];
}

/// Continue watching with no rows, from its build: the default of
/// [pumpRouterApp]'s Home, which reads no history. Its stream gives nothing.
final class _NoHistory extends ContinueWatching {
  @override
  Stream<List<ContinueWatchingItem>> build() {
    final held = StreamController<List<ContinueWatchingItem>>();
    ref.onDispose(held.close);
    state = const AsyncData([]);
    return held.stream;
  }
}

/// No removal that a kill has cut off, so that no test asks a real store for one.
class NoRemovalsLeftOver extends RemovalsLeftOver {
  @override
  Future<int> build() async => 0;
}

/// Home's synced-row hint at false, a fresh install's: the default of
/// [pumpRouterApp]'s Home, which reads no preferences (plan 3H, Task 3H-5).
/// A note made through it is held, as the real one holds it, and nothing is
/// written.
final class _NoSyncedRowShown extends HomeSyncedRowHint {
  @override
  bool build() => false;

  @override
  Future<void> note(bool shown) {
    state = shown;
    return Future<void>.value();
  }
}

/// Explore's feed with no TMDB key, held: the default of [pumpRouterApp]'s
/// Explore (plan 3F, Task 3F-13b), which reads no preferences and asks
/// nothing. It is TMDB mode in en-US with the key missing, as a run with no
/// key gives it, both modes' rows and heroes idle, and AniList's titles in
/// English: so Explore shows its no-key state, as Ruling 3F-21's guard reads
/// it. A mode chosen through it is held, and nothing is written; every other
/// call does nothing, as the real feed's do with no holder. The real feed's
/// Anime mode asks AniList.
final class _NoKeyExplore extends ExploreFeed {
  @override
  ExploreFeedState build() => ExploreFeedLive(
    mode: ExploreMode.tmdb,
    language: kExploreDefaultLanguage,
    titleLanguage: AniListTitleLanguage.english,
    tmdb: _idleFeed(kExploreTmdbRows.length, 1, ExploreKeyState.missing),
    anime: _idleFeed(kExploreAnimeRows.length, 2, ExploreKeyState.usable),
  );

  @override
  void setMode(ExploreMode mode) {
    final shown = state;
    if (shown is! ExploreFeedLive || shown.mode == mode) return;
    state = ExploreFeedLive(
      mode: mode,
      language: shown.language,
      titleLanguage: shown.titleLanguage,
      tmdb: shown.tmdb,
      anime: shown.anime,
    );
  }
}

/// A mode's feed of [rows] rows at [generation], with [state] its key's: no
/// filters, and every row and the hero idle.
ExploreModeFeed _idleFeed(int rows, int generation, ExploreKeyState state) =>
    ExploreModeFeed(
      filters: const ExploreFilters(),
      generation: generation,
      key: state,
      hero: const ExploreHeroIdle(),
      rows: List.unmodifiable(
        List<ExploreRowLoad>.filled(rows, const ExploreRowIdle()),
      ),
    );

/// A title service whose every title waits for its extension: the default of
/// [pumpRouterApp]'s title pages, which load nothing, and so ask no season's
/// episodes. A test that loads a title gives its own.
final class _WaitingTitles implements TitleService {
  const _WaitingTitles();

  @override
  TitleResolution resolve(TitleTarget target, SearchableProviders providers) =>
      const ResolutionWaiting();

  @override
  Future<LoadedTitle?> load(
    TitleTarget target,
    ResolutionReady ready, {
    required CallScope scope,
  }) => Future.error(StateError('a title that waits loads nothing'));

  @override
  List<AskedAddon> askedAddons(StremioTitle target, ResolutionReady ready) =>
      const [];

  @override
  Future<List<Episode>> episodes(
    LoadedTitle title,
    int season, {
    required CallScope scope,
  }) => Future.error(StateError('a title that waits has no episodes'));

  @override
  Future<List<Episode>> seasonOf(
    TmdbTitle target,
    int season, {
    required CallScope scope,
  }) => Future.error(StateError('a title that waits asks for no season'));

  @override
  Future<List<TitleTrailer>> trailers(
    LoadedTitle title, {
    required CallScope scope,
  }) => Future.error(StateError('a title that waits has no trailers'));

  @override
  bool get mayAdd => false;

  @override
  Future<TmdbAddition?> addition(
    LoadedTitle title, {
    required CallScope scope,
  }) => Future.error(StateError('nothing is added to a title that waits'));

  @override
  Future<TmdbSeasonDetails> tmdbSeason(
    int tmdbId,
    int season, {
    required CallScope scope,
  }) => Future.error(StateError('a title that waits has no scores'));
}

/// Sources that answer none: a provider's links are none, no Stremio add-on
/// serves streams, and Nuvio has no scraper to run, so it never joins. The
/// default of [pumpRouterApp]'s sources panels; a test that gathers sources
/// gives its own.
final class _NoSources implements SourcesCalls {
  const _NoSources();

  @override
  Future<({List<StreamResult> streams, bool screenTookPlay})> providerStreams(
    ProviderOrigin origin,
    String url, {
    required CallScope scope,
  }) async => (streams: const <StreamResult>[], screenTookPlay: false);

  @override
  Stream<StremioStreamsProgress> stremioStreams(
    StremioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool forceRefresh = false,
  }) => Stream.value(
    const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
  );

  @override
  Stream<NuvioStreamsProgress> nuvioStreams(
    NuvioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool fresh = false,
  }) => Stream.value(const NuvioStreamsProgress());

  @override
  Future<void>? untilReady(ExtensionSystem system) => null;

  @override
  bool get nuvioActive => false;

  @override
  int countFor(ExtensionSystem system, {TmdbKind? kind}) => 0;

  @override
  FindersOn findersOn(ExtensionSystem system) => FindersOn.none;

  @override
  Set<ExtensionId> idsOn(ExtensionSystem system) => const {};

  @override
  Stream<void> get registriesChanged => const Stream.empty();

  @override
  bool get hasTmdbKey => false;
}

/// Search sources that answer nothing: no title from any provider, no
/// catalog from any add-on, and no TMDB key, so no TMDB search. The default
/// of [pumpRouterApp]'s Search tab, whose view lists nothing to ask them of;
/// a test that searches gives its own.
final class _NoAnswers implements SearchSources {
  const _NoAnswers();

  @override
  bool get canSearchTmdb => false;

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async => const _NoTitles();

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) => const [];

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) => const Stream.empty();

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) => const [];

  @override
  Future<List<SearchHit>> searchTmdb(
    String query, {
    required CallScope scope,
  }) async => const [];
}

/// An answer with no title.
final class _NoTitles implements ProviderAnswer {
  const _NoTitles();

  @override
  List<String> get titles => const [];

  @override
  SearchHit hitAt(int index) => throw RangeError.index(index, titles);
}

/// A catalog of [system] with no repository, as a fresh install's: the
/// default of [pumpRouterApp]'s extension pages. It is asked for its
/// repositories alone; anything else is a test's to fake.
final class _NoRepositories extends Fake implements ExtensionCatalog {
  _NoRepositories(this.system);

  @override
  final ExtensionSystem system;

  @override
  Future<List<CatalogRepositoryView>> repositories() async => const [];
}

/// The plugins of a fresh install, none: asked for the installed ones alone.
final class _NoPlugins extends Fake implements ExtensionPluginStore {
  @override
  Future<List<ExtensionPluginRecord>> installed(ExtensionSystem system) async =>
      const [];
}

/// The repositories of a fresh install: no extension added one.
final class _NobodyAdded extends Fake implements ExtensionRepositoryStore {
  @override
  Stream<Map<String, String>> addedBy(ExtensionSystem system) =>
      Stream.value(const {});
}

/// The app that [pumpRouterApp] pumped: its router, its container, where it
/// is, and what it told the platform.
///
/// The router and the container are read from the tree each time, so after
/// `restartAndRestore` they are the new ones, the restored app's.
class RouterHarness {
  RouterHarness._(this._tester, this._platform);

  final WidgetTester _tester;
  final _PlatformCalls _platform;

  /// The container of the app's `ProviderScope`.
  ProviderContainer get container => ProviderScope.containerOf(
    _tester.element(find.byType(MaterialApp)),
    listen: false,
  );

  /// The app's router: the one `appRouterProvider` holds in [container].
  GoRouter get router => container.read(appRouterProvider);

  /// Each choice made through Home's choice, the harness's own while a test
  /// gives none ([_Unchosen]), in order: `choose <id>` or `chooseNothing`.
  List<String> get homeChoices =>
      (container.read(homeChoiceProvider.notifier) as _Unchosen).calls;

  /// Where the router is: the location of the page on top, as go_router matched
  /// it. A router that has drawn nothing yet has none to give.
  String get location => router.state.matchedLocation;

  /// How many times the app asked the system to exit, with
  /// `SystemNavigator.pop`.
  int get exits => _platform.exits;

  /// The last `SystemNavigator.setFrameworkHandlesBack` the app sent: true
  /// while the framework has a page or a guard to take Back before the system
  /// does, false when the system may take Back, as Android 14's back-to-home
  /// animation. Null before it sent any.
  bool? get frameworkHandlesBack => _platform.frameworkHandlesBack;

  /// Hands [call] to the recorder that [pumpRouterApp] installed, and answers
  /// as it does. For a test whose own handler on `SystemChannels.platform`
  /// replaces the recorder: it forwards the calls it does not answer here, so
  /// [exits] and [frameworkHandlesBack] keep counting.
  Future<Object?> forwardPlatformCall(MethodCall call) =>
      _platform.handle(call);
}

/// The `window_manager` plugin's channel, which the desktop title bar asks
/// about the window.
const MethodChannel _windowChannel = MethodChannel('window_manager');

/// The window manager's answer to the title bar: `false` to each `is…` question,
/// which the plugin types as a `bool`, and null to every other call.
Future<Object?> _answerWindow(MethodCall call) async =>
    call.method.startsWith('is') ? false : null;

/// What the app says to the platform on `SystemChannels.platform`, which the
/// harness mocks: the two calls that tests count, and nothing else. Every other
/// call is answered with null. Each [pumpRouterApp] makes one; a later call
/// installs its own, and this one hears nothing more.
class _PlatformCalls {
  int exits = 0;
  bool? frameworkHandlesBack;

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'SystemNavigator.pop':
        exits++;
      case 'SystemNavigator.setFrameworkHandlesBack':
        frameworkHandlesBack = call.arguments as bool;
    }
    return null;
  }
}
