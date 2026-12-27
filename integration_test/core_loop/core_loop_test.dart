/// The core loop on a device (plan 2J, Task 2J-10; Rulings 2J-14, 2J-20,
/// 2J-21, 2J-23 (M6, M7) and 2J-53): from a fresh install of the preview app
/// to playing, through the plain screens, over SkyStream's own template,
/// CloudStream's test fixture, and a synthetic Stremio add-on and Nuvio
/// scraper, every one served by the test's own process or the Mac. Then the
/// player's own next and previous episodes, and a Stremio retry (plan 2I, Task
/// 2I-8; Ruling 2I-18), which the player resolves through its registry over
/// the new runtime. Last, with the fetched compatibility set, a real title
/// played (plan 2K, Task 2K-16).
///
/// The real app starts through `bootstrap()`, as the start-up suites start it
/// (`integration_test/perf/support/start_app.dart`), so it runs on the app's
/// own data: its support folder, its database and its preferences.
///
/// **Before anything** it checks a fresh extension state, and fails at once,
/// writing nothing, unless the four systems' repository and plugin rows are
/// empty, this launch leaves extensions in (`safeStartDecisionProvider`, as
/// `integration_test/perf/memory_tour_test.dart` checks), and CloudStream's
/// and Nuvio's switches are on. That is what the cases need, and no proof of a
/// fresh install: the app's own start-up has run on the install by then, and
/// one with history or settings but none of those passes, to have rows added
/// and titles played into it. So it runs on a fresh install alone, which
/// "Running it" below makes for each target.
///
/// **What it serves.** Every extension the repository holds is SkyStream's
/// own, served by the test's process or the Mac: a sky_test `TestHttpServer`
/// holds SkyStream's template as a repository (`TemplateRepository`, Ruling
/// 2J-21) and the synthetic extensions (`SyntheticExtensions`), and a
/// `PosterServer` the silent WAV their streams play. CloudStream's one plugin
/// is SkyStream's own fixture, which the Mac serves (`CS3_TEST_EXTENSION`, as
/// `integration_test/cloudstream/cloudstream_runtime_test.dart` reads it).
/// With `COMPAT_SET`, the seventh case installs Internet Archive's plugin from
/// the fetched set, fetched at test time and never committed (the owner's
/// rule; Ruling 2K-5), and it reaches archive.org for its search, its title
/// and its stream.
///
/// **One override.** CloudStream's catalog fetches over https alone
/// (`cloudStreamFetchAddress`), and the test server, the Mac's fixture server
/// and the set's server speak http. So the root that `bootstrap()` makes is
/// mounted with one more override, `catalogFetcherProvider` over the app's
/// HTTP but for the plain origins, which it reaches over http ([PlainOrigins],
/// shared with `integration_test/extensions/js_pool_test.dart`'s keep case):
/// the test server's, the fixture's, and the set's, `COMPAT_SET`'s, when the
/// seventh case runs. Every other address goes as the app sends it.
///
/// **How it drives the app:** as a person does, with taps, `enterText` into
/// the fields, and the keyboard's action (`testTextInput.receiveAction`). On a
/// TV a field takes no text in place: a tap on it opens the system entry's
/// panel, as OK does, and that panel's field takes the text. The tabs are
/// switched with `AppNavigator.goTab`, and an extension system's page in
/// Settings is opened with `openSettings`, as the chrome and Search's Extensions
/// button do.
///
/// **The cases, in order**, each from the Search tab and back to it:
/// 1. **SkyStream:** the template's repository is added on SkyStream's hub,
///    which opens the repository's own page, and the template installed there
///    with "Install all". A search for "example" opens "Example Movie (Search
///    Result)", a series of one season and two episodes; Episode 1 plays at
///    once (plan 4A, Task 4A-4): the player comes up with no sources panel
///    before it, asks the template for its links through its registry, and asks
///    for the WAV. Then the player's own buttons, found by their keys in its
///    bars, which come with the picture and which a tap on the picture shows
///    again once they have gone: Next plays Episode 2, whose links the player
///    asks the template for through its registry, and Previous plays Episode 1
///    again the same way. Each asks for the WAV again, and the bars that come
///    with each episode say which it is: Episode 1's have Next and no Previous,
///    Episode 2's Previous and no Next. Each tap comes before the 10 s WAV
///    ends, whose end would move on by itself; one that would come later fails,
///    saying so. The 10 s are counted from playback, which the episode's bars
///    first showing marks, and the first episode's bars wait out the run's
///    first open, however long that takes (Ruling 2I-52).
/// 2. **CloudStream:** the repository is added on CloudStream's hub, which opens
///    the repository's own page, and the fixture installed there by its row. A
///    search for "big" brings two full sections, "SkyStream Test A" and
///    "SkyStream Test B" (its two providers, M6), and the first card of A
///    opens a film. Play opens the player at once, which asks the plugin for
///    its links: the plugin's "Pick a server" window shows in the plain host,
///    over the player, "Server 1" is tapped, and the player opens the link it
///    gives, by its host and its name (Ruling 2J-20; plan 4A, Task 4A-4). The
///    link is `skystream.invalid`'s, so it plays nothing.
/// 3. **CloudStream's game** (Ruling 2J-53): a search for "game" opens the
///    fixture's game. Play opens the player, and the game's full-screen window
///    takes Play, over it; Back twice saves and ends the game, its own way
///    out, and neither reaches the player. Once the game's window has gone, the
///    player goes by itself, having opened no media, the title page stays, and
///    no other player opens. It then waits out the engine's 5 s after a call
///    the person waited on, in which a window the plugin shows opens in the app
///    (`ExtensionUi.WAITING_GRACE_MS`), so the check pages of the next
///    searches are the background's (case 4).
///
///    Cases 2 and 3 are skipped, with the reason printed, when
///    `CS3_TEST_EXTENSION` is empty.
/// 4. **Stremio:** the add-on is added, and a search for "local" waits for the
///    add-on's section alone: the fixture's providers answer "local" with a
///    check page of their own, which the engine closes, so theirs read none
///    (M6). "Local Film" opens, and Play plays the add-on's own link, with no
///    panel: the player comes up and asks for the WAV.
/// 5. **Nuvio:** the manifest is added on Nuvio's page. The search for "local"
///    runs again, since a tab's results don't outlive a switch to another tab
///    (Ruling 2J-6). "Local Film" opens, and its search button opens the panel,
///    which has the scraper's link too, asked by the film's TMDB id, 1001; it is
///    picked: the player comes up and asks for the WAV.
/// 6. **A Stremio retry** (Ruling 2I-23, M12): "Local Film" is searched for
///    and opened again, and so is the panel. What the player kept of the WAV on
///    the disk is cleared, and then the WAV fails, a 404
///    that counts no request (`PosterServer.failSilence`), and the add-on's link
///    is picked: every source the panel handed the player is the WAV, so the
///    player offers Try again (within 60 s). The WAV is served again, and that is
///    tapped: it drops the links the panel handed over, as it does for an
///    add-on's title, and asks the add-on again, which the player's registry
///    finds, and the player asks for the WAV. On 2J's tree, with no registry,
///    Retry said "No provider selected.".
/// 7. **A real title** (plan 2K, Task 2K-16; Rulings 2K-16 and 2K-29 (1)):
///    Internet Archive's public-domain *His Girl Friday* (1940), from the
///    fetched set. The test server lists Internet Archive's plugin alone, at
///    its file in the set, and CloudStream's page adds that listing, its
///    second repository after case 2's fixture (its first when
///    `CS3_TEST_EXTENSION` is empty), and installs the plugin. A search for
///    "His Girl Friday 1940" waits up to 3 minutes for Internet Archive's
///    section alone: the fixture's providers answer it with a check page each
///    first, as in case 4, and on the low class CloudStream's lane takes one
///    call at a time. The first title whose name holds "His Girl Friday" opens,
///    one with no name skipped: a search for the title alone finds an
///    unrelated show first (Ruling 2K-40 (1)). Play opens the player, which
///    asks the plugin for its links and opens one within a minute. The title's
///    first frame comes within the run's first open's wait; a give-up
///    before it fails at once, where an error doesn't, since a failover may still recover it. Then it plays for 10 s
///    from the first frame, the player up, and no error or give-up after its
///    open.
///
///    It is skipped, with the reason printed, when `COMPAT_SET` is empty, when
///    the set can't be read, and when Internet Archive moved on, left the
///    listing or wasn't fetched. With the plugin pinned or rebuilt in the
///    set, a failure at the search, the open, the sources or the play fails
///    the run, saying which.
///
/// **Each play plays.** Every play that asks for the WAV, SkyStream's, Next's,
/// Previous's, Stremio's, Nuvio's and Retry's, opens its media after the pick
/// or the tap, and comes past its first position. CloudStream's play opens a link
/// that plays nothing of the test's, and the game's player opens nothing. What
/// was opened is read from the player's own record of its session
/// (`QoeLog.latest`; `opensAfter`, `integration_test/support/play_opens.dart`).
///
/// It prints one line, pass or fail, each case's time in ms from its search's
/// submit to the player up (the game's: to its player gone), and Next's,
/// Previous's and Retry's from the tap to the player asking for the WAV,
/// recorded the moment it is measured, so a case that got that far and then
/// failed still has its figure; null for a case that never got that far or
/// was skipped. A provider's title's player comes up before it asks for the
/// links, so since plan 4A `sky`, `cs`, `csGame` and `real` are not the same figures as
/// in earlier lines, whose panel gathered the links first:
///
/// ```
/// CORE_LOOP {"sky":{"ms":…},"cs":{"ms":…},"csGame":{"ms":…},"stremio":{"ms":…},"nuvio":{"ms":…},"next":{"ms":…},"previous":{"ms":…},"retry":{"ms":…},"real":{"ms":…}}
/// ```
///
/// **Running it.** Each run is on a fresh install of the preview app, with the
/// Mac serving the fixture, and, for the seventh case, the fetched set,
/// `build/compat` (which `dart run tool/compat/fetch.dart fetch` writes), on any
/// two free ports, `PORT` and `PORT2` below:
///
/// ```
/// python3 -m http.server PORT --bind 127.0.0.1 \
///   --directory packages/cs3_engine/engine/test-fixtures
/// python3 -m http.server PORT2 --bind 127.0.0.1 --directory build/compat
/// flutter test integration_test/core_loop/core_loop_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true \
///   --dart-define=CS3_TEST_EXTENSION=http://127.0.0.1:PORT/SkyStreamTest.cs3 \
///   --dart-define=COMPAT_SET=http://127.0.0.1:PORT2
/// ```
///
/// Without `COMPAT_SET` the run is as before, with the seventh case's skip.
///
/// - **macOS:** the preview's support folder,
///   `~/Library/Application Support/dev.akash.skystream.preview`, is moved
///   aside first, and its preferences, which live in its user defaults outside
///   that folder (`SharedPreferencesAsyncFoundationOptions`), are exported
///   (`defaults export dev.akash.skystream.preview FILE`, when
///   `defaults read` finds the domain) and deleted. After the run the run's
///   folder and defaults are deleted, and the owner's put back. The test keeps
///   the display awake while it runs ([keepAwake]).
/// - **The iOS simulator:** the preview app is deleted first, and the run goes
///   under `caffeinate -di`, since the simulator's app can't keep the Mac's
///   display awake.
/// - **An Android emulator** reaches the Mac at `10.0.2.2`
///   (`CS3_TEST_EXTENSION=http://10.0.2.2:PORT/SkyStreamTest.cs3`,
///   `COMPAT_SET=http://10.0.2.2:PORT2`); the run takes `--no-uninstall` too,
///   and the preview app is uninstalled before and after by hand.
/// - **Windows and Linux** take the defines without `--flavor`. The VM rounds
///   run this file as their `coreloop` step (`tool/qoe/README.md`), with the
///   fixture on the round's file server at the Mac's Parallels address,
///   `http://10.211.55.2:PORT/SkyStreamTest.cs3`. When the tree holds
///   `build/compat/fetched.json`, the round serves the set there too, as
///   `compat/`, and passes `COMPAT_SET=http://10.211.55.2:PORT/compat`;
///   without it, the run is as before, with the seventh case's skip.
///
/// `SKYSTREAM_NO_BACKGROUND_UPDATES` keeps the app's own update pass away from
/// the rows the cases write.
// The printed lines are the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusGroup, FocusStop, FormFactor, NfButton;
import 'package:sky_core/sky_core.dart'
    show AppDestination, AppNavigator, ExtensionSystem, SettingsPage;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        StremioAddress,
        cloudStreamRepositoryAddress,
        shelfTokenOf;
import 'package:sky_test/sky_test.dart' show TestHttpServer, press;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/router/player_route_host.dart'
    show PlayerRouteHost;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/app/storage/app_caches.dart' show clearFilmCache;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, startupTimelineProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show catalogShortcodesProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart'
    show kSearchSectionMax;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/features/extensions/extensions.dart'
    show CloudStreamScreen;
import 'package:skystream/features/player/domain/qoe_log.dart'
    show QoeEvent, QoeLog;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart'
    show PlayerStop;
import 'package:skystream/features/player/presentation/view_models/startup_model.dart'
    show StartupModel;
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/title/title.dart'
    show TitleScreen, titlePageOf;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

import '../compat/compat_set.dart' show CompatSet;
import '../perf/support/poster_server.dart';
import '../support/device_steps.dart' show keepAwake, pumpUntil;
import '../support/film_binding.dart';
import '../support/local_http.dart' show PlainOrigins;
import '../support/plain_app.dart'
    show expectFreshExtensionState, withPlainOrigins;
import '../support/play_opens.dart' show latestOpen, opensAfter;
import '../support/player_controls.dart'
    show playerButton, playerControls, playerHas, playerHasBegun;
import '../support/real_title.dart'
    show
        framedOpenAfter,
        gaveUpAfter,
        playFailureAfter,
        playedThrough,
        realTitleListed,
        realTitlePick,
        realTitlePlugin,
        realTitleQuery,
        realTitleSkip,
        titleIndexOf;
import '../support/source_cards.dart';
import '../support/synthetic_extensions.dart';
import '../support/synthetic_set.dart' show CloudStreamCopies;
import '../support/template_repository.dart';

/// Where the Mac serves SkyStream's own CloudStream fixture:
/// `--dart-define=CS3_TEST_EXTENSION=<address>`. Empty, the CloudStream cases
/// are skipped.
const _cs3Address = String.fromEnvironment('CS3_TEST_EXTENSION');

/// Where the fetched compatibility set is served, the folder
/// `dart run tool/compat/fetch.dart fetch` writes, which `CompatSet.read`
/// reads (plan 2K, Task 2K-8): `--dart-define=COMPAT_SET=<address>`. Empty,
/// the seventh case is skipped.
const _compatSet = String.fromEnvironment('COMPAT_SET');

/// The template's card the SkyStream case opens.
const _templateCard = 'Example Movie (Search Result)';

/// The CloudStream fixture's two providers (`TestPlugin.kt`), the window its
/// links open, and the link "Server 1" gives (`TestProvider.kt`).
const _providerA = 'SkyStream Test A';
const _providerB = 'SkyStream Test B';
const _pickAServer = 'Pick a server';
const _server1 = 'Server 1';
const _server1Link = 'https://skystream.invalid/video/server-1.m3u8';

/// The group of [system]'s hub in Settings.
String _hubOf(ExtensionSystem system) => 'settings-${system.name}';

/// The group of Stremio's page there, and its "Add add-on".
const _addons = 'settings-stremio';
const _addonAdd = '$_addons.add';

/// How long a wait looks before it pumps again.
const _step = Duration(milliseconds: 100);

/// How long the WAV plays: `PosterServer`'s 10 s of silence. Its end moves
/// the player on by itself, so a tap on Next or Previous comes before it.
/// They are counted from playback (see `_Loop._sinceWav`).
const _wavLength = Duration(seconds: 10);

/// How long the run's first media may take to play (Ruling 2I-52): the first
/// open after a build can take many times as long as the next, most of all in
/// a VM. Two minutes is QoE's own open timeout (`_open` in
/// `integration_test/player/qoe_test.dart`).
const _firstOpen = Duration(minutes: 2);

/// How long the real title plays from its first frame, the player up, with no
/// error or give-up after its open (Ruling 2K-16).
const _realPlay = Duration(seconds: 10);

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  bindForFilms();

  testWidgets('from a fresh install to playing: SkyStream with its next and '
      "previous episodes, CloudStream and its game, Stremio, Nuvio's sources, "
      'a Stremio retry, and a real title', (tester) async {
    // The CORE_LOOP line's figures, in its order: null for a case not reached,
    // or skipped.
    final line = <String, Object?>{
      'sky': null,
      'cs': null,
      'csGame': null,
      'stremio': null,
      'nuvio': null,
      'next': null,
      'previous': null,
      'retry': null,
      'real': null,
    };
    // The origins CloudStream's catalog reaches over http: the servers', once
    // they are up, and the fetched set's when the seventh case runs.
    final plain = <String>{};
    // bootstrap()'s error capture replaces both, and the binding checks them
    // as the test body ends, before any tear-down: they are put back first.
    final errorWidgetBuilder = ErrorWidget.builder;
    final debugPrintBefore = debugPrint;
    keepAwake();
    try {
      final container = await _startApp(tester, plain);
      await expectFreshExtensionState(container);

      final posters = await PosterServer.start(count: 0);
      addTearDown(posters.close);
      final server = await TestHttpServer.start();
      addTearDown(server.close);
      plain.add(server.base.authority);
      if (_cs3Address.isNotEmpty) plain.add(Uri.parse(_cs3Address).authority);
      // The fetched set, read once: the seventh case runs on it unless it is
      // skipped, and then CloudStream's catalog fetches its plugin from the
      // set's origin.
      final set = await CompatSet.read(_compatSet);
      final realSkip = realTitleSkip(set);
      if (realSkip == null) plain.add(Uri.parse(_compatSet).authority);
      final media = Uri.parse('${posters.baseUrl}/media/silence.wav');
      final template = await TemplateRepository.start(server, media: media);
      final synthetic = SyntheticExtensions.start(
        server,
        media: media,
        cloudStreamPlugin: _cs3Address,
      );
      final loop = _Loop(tester, container, posters, line);

      await loop.skyStream(template);
      if (_cs3Address.isEmpty) {
        print(
          'CORE_LOOP_SKIP cs, csGame: CS3_TEST_EXTENSION is empty: serve '
          'packages/cs3_engine/engine/test-fixtures on a free port and pass '
          '--dart-define=CS3_TEST_EXTENSION=<the fixture address>',
        );
      } else {
        await loop.cloudStream(synthetic);
        await loop.cloudStreamGame();
      }
      await loop.stremio(synthetic);
      await loop.nuvio(synthetic);
      await loop.stremioRetry();
      if (realSkip != null) {
        // With no define, how to give one, as cases 2 and 3's line says.
        final how = _compatSet.isEmpty
            ? ': fetch the set with dart run tool/compat/fetch.dart fetch, '
                  'serve build/compat on 8766 and pass '
                  '--dart-define=COMPAT_SET=<the set address>'
            : '';
        print('CORE_LOOP_SKIP real: $realSkip$how');
      } else {
        await loop.realTitle(set!, server);
      }
    } finally {
      print('CORE_LOOP ${jsonEncode(line)}');
      ErrorWidget.builder = errorWidgetBuilder;
      debugPrint = debugPrintBefore;
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}

/// Starts the real app through bootstrap(), as the start-up suites do, its
/// root mounted with CloudStream's catalog reaching [plain]'s origins over
/// http ([withPlainOrigins]), waits for the shell and the first idle, and gives
/// the app's provider container, the shell's.
Future<ProviderContainer> _startApp(
  WidgetTester tester,
  Set<String> plain,
) async {
  unawaited(
    bootstrap(
      BootstrapDeps(
        run: (root) =>
            // The root is bootstrap()'s ProviderScope, mounted with one more
            // override: a ProviderScope at the root still.
            // ignore: riverpod_lint/missing_provider_scope
            runApp(withPlainOrigins(root, plain)),
      ),
    ),
  );
  await pumpUntil(
    tester,
    () => find.byType(AppShell).evaluate().isNotEmpty,
    reason: 'the shell',
    timeout: const Duration(seconds: 60),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  final timeline = container.read(startupTimelineProvider);
  await pumpUntil(
    tester,
    () => timeline[StartupMarks.firstIdle] != null,
    reason: 'first idle',
    timeout: const Duration(seconds: 30),
  );
  return container;
}

/// The cases' steps, over the app's container and the WAV's server. Each case
/// records its figure in [line] the moment it measures it.
final class _Loop {
  _Loop(this.tester, this.container, this.posters, this.line)
    : l10n = AppLocalizations.of(tester.element(find.byType(AppShell)))!;

  final WidgetTester tester;
  final ProviderContainer container;
  final PosterServer posters;

  /// The CORE_LOOP line's figures, by case.
  final Map<String, Object?> line;

  /// The app's strings, in the language it runs in.
  final AppLocalizations l10n;

  /// The time since the episode playing began to play, which
  /// [_expectTemplateEpisode] starts as the episode's bars first show. Its
  /// WAV ends [_wavLength] after, so a tap on the player's Next or Previous
  /// comes before it (Ruling 2I-41).
  ///
  /// It counts from playback, not from the player's ask for the WAV (Ruling
  /// 2I-52). The player's check of a source fetches the WAV before it opens
  /// it, and the run's first open can take long: on the Windows VM a clock
  /// started at the fetch has read about 30 s as the WAV began. The bars come
  /// with the first position, so their first showing marks the start.
  final _sinceWav = Stopwatch();

  AppNavigator get _navigator => container.read(appNavigatorProvider);

  /// Whether the player is up: from its push until its page has gone from the
  /// tree, its exit included.
  bool get _playerUp => container.read(playerUpProvider).value;

  /// Whether the player is the page on top, which a Back goes to. It is not
  /// once the player begins to leave.
  bool get _playerOnTop => container.read(playerOnTopProvider).value;

  // -- The cases --------------------------------------------------------------

  /// Case 1: the template, from its repository to the player playing its
  /// WAV, then its next episode and its previous one from the player's own
  /// buttons. Its figures are `sky`, `next` and `previous`.
  Future<void> skyStream(TemplateRepository template) async {
    await _openSystemPage(ExtensionSystem.skystream);
    const system = ExtensionSystem.skystream;
    final page = await _addToHub(system, template.repositoryUrl);
    await _installAll(page);

    final watch = await _search('example');
    final section = template.plugin.key;
    await _until(
      () => _section(section)?.status == SearchSectionStatus.results,
      "the template's section to answer",
      within: const Duration(seconds: 60),
    );
    await _openCard(section, _templateCard);

    // A series of one season and two episodes: two rows, and no season chip.
    await _until(
      () => _stop('title-episode-1-1').evaluate().isNotEmpty,
      'the title page to load',
    );
    expect(_stop('title-episode-1-2'), findsOneWidget);
    expect(_stops('title-episode-'), findsNWidgets(2));
    expect(_stops('title-season-'), findsNothing, reason: 'one season');

    await _pickAndPlay('title-episode-1-1', watch, 'sky');
    await _expectNoLinksGiven();

    // The player's own buttons (plan 2I, Task 2I-8), each episode's links
    // through its registry, and every tap within the 10 s of the WAV, whose
    // end would move on by itself. Episode 1 is the run's first open, which
    // can take long before it plays (Ruling 2I-52).
    await _expectTemplateEpisode(1, within: _firstOpen);
    await _playEpisode(PlayerStop.next, 'next');
    await _expectTemplateEpisode(2);
    await _playEpisode(PlayerStop.previous, 'previous');
    await _expectTemplateEpisode(1);
    await _closePlayer();
    await _leaveTitle();
  }

  /// Case 2: CloudStream's fixture, from its repository to the player opening
  /// the link its "Pick a server" gave. Its figure is `cs`. That the
  /// link opens is all there is to see: it plays nothing of the test's.
  Future<void> cloudStream(SyntheticExtensions synthetic) async {
    const system = ExtensionSystem.cloudstream;
    await _openSystemPage(system);
    await _installFirst(
      await _addToHub(system, synthetic.cloudStreamRepository),
    );

    final watch = await _search('big');
    // The fixture's two providers, each its own full section (M6). Its
    // first load can start the engine, so this may take a while.
    await _until(
      () {
        final sections = _cloudStreamSections();
        return sections.length == 2 &&
            sections.every(
              (section) =>
                  section.status == SearchSectionStatus.results &&
                  section.hits.length == kSearchSectionMax,
            );
      },
      'two full CloudStream sections',
      within: const Duration(minutes: 3),
    );
    expect(
      [for (final section in _cloudStreamSections()) section.provider.name],
      [_providerA, _providerB],
    );
    await _openCardAt(_cloudStreamSection(_providerA).provider.id, 0);

    await _until(
      _titleShows,
      'the film to load',
      within: const Duration(seconds: 60),
    );
    final before = latestOpen();
    await _pick('title-play');
    final measured = <String, Object?>{'ms': watch.elapsedMilliseconds};
    line['cs'] = measured;
    // The player asks the plugin, whose own window comes over it.
    final server1 = find.widgetWithText(NfButton, _server1);
    await _until(
      () => server1.evaluate().isNotEmpty,
      'the plugin\'s "$_pickAServer" window',
      within: const Duration(seconds: 60),
    );
    expect(find.byType(CloudStreamScreen), findsOneWidget);
    // The window's title is a text node in its tree.
    expect(find.text(_pickAServer, findRichText: true), findsWidgets);
    await _expectNoLinksGiven();
    await _tap(server1, '"$_server1"');
    await _until(
      () => find.byType(CloudStreamScreen).evaluate().isEmpty,
      'the window to go',
      within: const Duration(seconds: 60),
    );
    await _expectOpens(before);
    // The player's record keeps an open's host alone, and the fixture's two
    // servers share it: the link is told by its name, which they don't share.
    expect(latestOpen()?.fields['host'], Uri.parse(_server1Link).host);
    await _until(
      () => _inPlayer(find.textContaining(_server1)).evaluate().isNotEmpty,
      'the player to name the link "$_server1" gave',
    );
    await _closePlayer();
    await _leaveTitle();
  }

  /// Case 3: CloudStream's game takes Play (Ruling 2J-53). Its figure is
  /// `csGame`: its search's submit to its player gone.
  Future<void> cloudStreamGame() async {
    final watch = await _search('game');
    await _until(
      () {
        final sections = _cloudStreamSections();
        return sections.length == 2 &&
            sections.every(
              (section) => section.status == SearchSectionStatus.results,
            );
      },
      "the fixture's game in both CloudStream sections",
      within: const Duration(seconds: 60),
    );
    await _openCard(_cloudStreamSection(_providerA).provider.id, 'Test Game');
    await _until(
      _titleShows,
      'the game to load',
      within: const Duration(seconds: 60),
    );

    // How often a player came up from here: each comes on top, also one that
    // opens as the first leaves, which playerUpProvider would not tell.
    final onTop = container.read(playerOnTopProvider);
    var players = 0;
    void heard() {
      if (onTop.value) players++;
    }

    onTop.addListener(heard);
    try {
      await _pick('title-play');
      await _until(
        _gameUp,
        "the game's full-screen window over the player",
        within: const Duration(seconds: 60),
      );
      // The game's own way out: Back, which it answers with a toast, then
      // Back again within 2.5 s, which saves and ends it. Both reach the
      // game's window: it is still up when the second goes. Neither reaches
      // the player under it.
      await press(tester, 'B');
      await _settle(() => false, const Duration(milliseconds: 800));
      expect(_gameUp(), isTrue, reason: 'one Back leaves the game up');
      expect(_playerOnTop, isTrue, reason: 'and the player under it');
      await press(tester, 'B');
      await _until(
        () => !_gameUp(),
        "the game's window to go after the second Back",
        within: const Duration(seconds: 20),
      );
      // Nothing else is done: the player goes by itself.
      await _until(
        () => !_playerUp,
        'the player to go once the game had taken Play',
        within: const Duration(seconds: 20),
      );
      line['csGame'] = {'ms': watch.elapsedMilliseconds};
      // Room for a player that would come late, and past the engine's 5 s
      // after a call the person waited on, in which a window the plugin shows
      // still opens in the app (the check sheet's rule,
      // `ExtensionUi.WAITING_GRACE_MS`): the next searches' check pages are
      // then the background's, which the engine closes as if closed (M6).
      await _settle(() => false, const Duration(seconds: 6));
      expect(players, 1, reason: 'no other player opened');
      // The newest record is this player's: each screen starts its own.
      expect(latestOpen(), isNull, reason: 'and it opened no media');
      expect(find.byType(PlayerRouteHost, skipOffstage: false), findsNothing);
      expect(_panelUp(), isFalse, reason: 'nor a sources panel');
      expect(
        _stop('title-play'),
        findsOneWidget,
        reason: 'the title page stays',
      );
      await _leaveTitle();
    } finally {
      onTop.removeListener(heard);
    }
  }

  /// Case 4: the Stremio add-on's film, from the add to the player playing its
  /// WAV by the film's own Play, with no panel (plan 4D, 4D-R9). Its figure is
  /// `stremio`.
  Future<void> stremio(SyntheticExtensions synthetic) async {
    await _openSystemPage(ExtensionSystem.stremio);
    await _addAddon(synthetic.stremioAddon);

    final watch = await _search('local');
    await _openLocalFilm();
    await _pickAndPlay('title-play', watch, 'stremio');
    expect(_panelUp(), isFalse, reason: 'no sources panel before the player');
    await _closePlayer();
    await _leaveTitle();
  }

  /// Case 5: Nuvio's scraper's stream for the Stremio film, asked by its TMDB
  /// id, to the player playing its WAV. Its figure is `nuvio`.
  Future<void> nuvio(SyntheticExtensions synthetic) async {
    await _openSystemPage(ExtensionSystem.nuvio);
    // What it lists is on at once, but for what its maker leaves off.
    await _addToHub(ExtensionSystem.nuvio, synthetic.nuvioManifest);
    await _until(
      () => container.read(nuvioRuntimeProvider).activeScrapers.isNotEmpty,
      "Nuvio's join to register the scraper",
    );

    // The tab's results went with the switch to Nuvio's page: search again.
    final watch = await _search('local');
    final link = await _openLocalFilmPanel(SyntheticExtensions.scraperName);
    expect(
      synthetic.nuvioAsked,
      contains('${SyntheticExtensions.filmTmdbId}'),
      reason: 'the scraper was run with the TMDB id',
    );
    await _pickAndPlay(link, watch, 'nuvio');
    await _closePlayer();
    await _leaveTitle();
  }

  /// Case 6: a Stremio retry (Ruling 2I-23, M12). The Stremio film is opened
  /// again, the WAV fails from then on, and its stream is picked, until the
  /// player offers Try again; then the WAV is served again, and that asks the add-on
  /// again, through the player's registry, for the WAV. Its figure is
  /// `retry`: the tap to the WAV asked. What Try again opens has to play
  /// ([_begins]).
  ///
  /// The WAV asked is the proof: for an add-on's title, it drops the links
  /// the panel handed over, so only the add-on, found again, gives the WAV.
  /// The test server sees no second ask of the add-on's stream, which the
  /// runtime keeps for 5 minutes (Ruling 2G-6).
  Future<void> stremioRetry() async {
    try {
      await _search('local');
      final link = await _openLocalFilmPanel(SyntheticExtensions.addonName);
      // Phones, tablets and Apple's devices have the WAV from the cases before,
      // and would play it to its end without the server.
      await clearFilmCache();
      // Before the pick, so that the player's first try fails too. The panel
      // doesn't test an add-on's link.
      posters.failSilence = true;
      await _pick(link);
      // Every source the panel handed over, Stremio's and Nuvio's, is the
      // WAV: the player runs out of them, and offers Try again.
      // By its stop: the ink of the button lies over its words.
      final retry = _inPlayer(_stop('player-startup-tryAgain'));
      await _until(
        () =>
            retry.evaluate().isNotEmpty &&
            retry.hitTestable().evaluate().isNotEmpty,
        'Try again, once every source failed',
        within: const Duration(seconds: 60),
      );
      final asked = posters.silenceRequests;
      // The last failed attempt's open: Try again's comes after it.
      final before = latestOpen();
      posters.failSilence = false;
      // On a TV the button has taken the focus by itself, and a press counts for
      // nothing until that has settled.
      await _settle(() => false, StartupModel.settles + _step);
      final watch = Stopwatch()..start();
      await _tap(retry, '"${l10n.playerStartupTryAgain}"');
      await _until(
        () => posters.silenceRequests > asked,
        'the player to ask for the WAV after Try again',
      );
      final measured = <String, Object?>{'ms': watch.elapsedMilliseconds};
      line['retry'] = measured;
      await _begins(before);
    } finally {
      posters.failSilence = false;
    }
    await _closePlayer();
    await _leaveTitle();
  }

  /// Case 7 (Ruling 2K-16): Internet Archive's His Girl Friday, from a
  /// listing of the set to 10 s of play. Its figure is
  /// `real`: the submit to the player up.
  ///
  /// [server] lists Internet Archive's plugin alone, at its file in [set],
  /// and CloudStream's hub adds that listing, whose page it opens, and installs
  /// the plugin. The play is judged once the player has been up
  /// [_realPlay] past its first frame ([playedThrough]). Nothing is taken back: every
  /// case's rows stay on the run's fresh install.
  Future<void> realTitle(CompatSet set, TestHttpServer server) async {
    final listing = CloudStreamCopies.serve(
      server,
      count: 0,
      also: [realTitleListed(set)],
    );
    const system = ExtensionSystem.cloudstream;
    await _openSystemPage(system);
    await _installFirst(await _addToHub(system, listing.repositoryUrl));
    // The plugin's id hashes the listing's address as CloudStream's catalog
    // stores it.
    final plugin = ExtensionIds.cloudStream(
      await _storedAddress(system, listing.repositoryUrl),
      realTitlePlugin,
    );

    final watch = await _search(realTitleQuery);
    // Internet Archive's section alone (M6): the fixture's providers answer
    // the query with a check page each first, which the engine closes, and on
    // the low class CloudStream's lane takes one call at a time.
    SearchSection? archive() {
      for (final section in _cloudStreamSections()) {
        if (section.provider.plugin == plugin) return section;
      }
      return null;
    }

    await _until(
      () {
        final status = archive()?.status;
        return status != null && status != SearchSectionStatus.searching;
      },
      "Internet Archive's section to answer",
      within: const Duration(minutes: 3),
    );
    final section = archive()!;
    if (section.status != SearchSectionStatus.results) {
      final failure = section.failure;
      fail(
        'Internet Archive\'s search for "$realTitleQuery" answered '
        '${section.status.name}${failure == null ? '' : ' (${failure.name})'}',
      );
    }
    final index = titleIndexOf([
      for (final hit in section.hits) hit.title,
    ], realTitlePick);
    if (index < 0) {
      fail("no title holding $realTitlePick among Internet Archive's results");
    }
    await _openCardAt(section.provider.id, index);
    await _until(
      _titleShows,
      "the title page's Play",
      within: const Duration(seconds: 60),
    );
    // The last open before the play: the title's own is the newest log's
    // after it, never the last case's.
    final before = latestOpen();
    await _pick('title-play');
    final measured = <String, Object?>{'ms': watch.elapsedMilliseconds};
    line['real'] = measured;
    await _until(
      () {
        final open = latestOpen();
        return open != null && !identical(open, before);
      },
      "the player to open one of the title's sources",
      within: const Duration(seconds: 60),
    );

    // The first frame, within the run's first open's wait: the media is the
    // title's own, so none of the WAV's waits apply. A give-up first ends the
    // wait at once; an error doesn't, since a failover may still recover it
    // (Ruling 2K-56, M5).
    QoeEvent? framed;
    QoeEvent? gaveUp;
    await _until(
      () {
        final events = _events;
        framed = framedOpenAfter(events, before);
        gaveUp = framed == null ? gaveUpAfter(events, before) : null;
        return framed != null || gaveUp != null;
      },
      "the title's first frame",
      within: _firstOpen,
    );
    if (gaveUp case final event?) {
      fail('the title gave up before its first frame: ${_named(event)}');
    }
    final playing = Stopwatch()..start();
    // Then [_realPlay] from the first frame, ended early by the player going,
    // or by an error or a gaveUp after the open the frame came after.
    QoeEvent? failure;
    final ended = await _settle(() {
      failure = playFailureAfter(_events, framed!);
      return failure != null || !_playerOnTop;
    }, _realPlay - playing.elapsed);
    if (ended || !_playerOnTop || !playedThrough(_events)) {
      final why = switch (failure) {
        final QoeEvent event => _named(event),
        null when !_playerOnTop => 'the player closed',
        null => 'no first frame since its last open',
      };
      fail('the title did not play ${_realPlay.inSeconds} s: $why');
    }
    await _closePlayer();
    await _leaveTitle();
  }

  // -- The extension pages ----------------------------------------------------

  /// Opens [system]'s page in Settings.
  Future<void> _openSystemPage(ExtensionSystem system) async {
    _navigator.openSettings(SettingsPage.of(system));
    await _until(
      () =>
          _group('settings-${system.name}').evaluate().isNotEmpty &&
          _stop(switch (system) {
            ExtensionSystem.skystream ||
            ExtensionSystem.cloudstream ||
            ExtensionSystem.nuvio => '${_hubOf(system)}.add',
            ExtensionSystem.stremio => _addonAdd,
          }).evaluate().isNotEmpty,
      "${system.name}'s page",
    );
  }

  /// The address that [system]'s catalog stores for [address]: CloudStream's makes
  /// http https (cloudStreamRepositoryAddress), with no lookup for one that is no
  /// code.
  Future<String> _storedAddress(ExtensionSystem system, String address) async =>
      system == ExtensionSystem.cloudstream
      ? await cloudStreamRepositoryAddress(
          address,
          container.read(catalogShortcodesProvider),
          priority: CallPriority.onScreen,
          scope: CallScope(),
        )
      : address;

  /// Adds [address] on [system]'s hub, whose form opens the repository's own page
  /// once it is added, and gives the group of that page: what each of its stops
  /// begins with.
  Future<String> _addToHub(ExtensionSystem system, String address) async {
    const field = 'form.address';
    final stored = await _storedAddress(system, address);
    final page = '${_hubOf(system)}-${shelfTokenOf(stored)}';
    await _tapStop('${_hubOf(system)}.add');
    await _type(field, address, TextInputAction.done);
    await _until(
      () =>
          _stop(field).evaluate().isEmpty &&
          _stops('$page.').evaluate().isNotEmpty,
      'the add to finish, and the page of the repository to open',
      within: const Duration(seconds: 60),
    );
    return page;
  }

  /// Installs all that the repository of [page] has, with its one button.
  Future<void> _installAll(String page) async {
    final all = _stop('$page.install-all');
    await _tapStop('$page.install-all');
    await _until(
      () => find
          .descendant(of: all, matching: find.text(l10n.extAllInstalled))
          .evaluate()
          .isNotEmpty,
      'the plugins to install',
      within: const Duration(minutes: 2),
    );
  }

  /// Adds the add-on at [address] on Stremio's page: its form closes once it is
  /// added, and the page goes to its row.
  Future<void> _addAddon(String address) async {
    const field = 'form.address';
    final token = shelfTokenOf(StremioAddress.normalize(address));
    await _tapStop(_addonAdd);
    await _type(field, address, TextInputAction.done);
    await _until(
      () =>
          _stop(field).evaluate().isEmpty &&
          _stop('$_addons.addon-$token').evaluate().isNotEmpty,
      'the add to finish, and its row to show',
      within: const Duration(seconds: 60),
    );
  }

  /// Installs the first extension of the repository of [page], by its row's own
  /// button, until the row says that it is installed.
  Future<void> _installFirst(String page) async {
    final control = find.byWidgetPredicate(
      (widget) =>
          widget is FocusStop &&
          widget.id.startsWith('$page.') &&
          widget.id.endsWith('.open.control'),
    );
    await _until(
      () => control.evaluate().isNotEmpty,
      "the first extension's row",
      within: const Duration(seconds: 60),
    );
    final stop = tester.widget<FocusStop>(control.first).id;
    await _tapStop(stop);
    final note = find.byKey(
      ValueKey<String>(
        '${stop.substring(0, stop.length - '.control'.length)}.note',
      ),
    );
    await _until(
      () => find
          .descendant(
            of: note,
            matching: find.textContaining(l10n.installed, findRichText: true),
            matchRoot: true,
          )
          .evaluate()
          .isNotEmpty,
      'the extension to install',
      within: const Duration(minutes: 2),
    );
  }

  // -- Search -----------------------------------------------------------------

  /// Goes to the Search tab and searches [query], and gives a watch started as
  /// it is submitted.
  ///
  /// It waits for this submit's own state (Ruling 2I-48). A submit cancels the
  /// last search and starts another, whose sections begin with no cards, even
  /// for the query the tab shows already, as case 6's does after case 5's. On
  /// a TV the page's field submits only once the system entry's panel has
  /// answered, after the typing has returned, so the last search's state, with
  /// the same query and its results, would answer a wait for the query alone.
  /// So the state before the typing is kept, and the search is in once the
  /// state is another one with this query.
  Future<Stopwatch> _search(String query) async {
    _navigator.goTab(AppDestination.search);
    final before = container.read(searchScreenControllerProvider);
    final watch = Stopwatch();
    await _type(
      'search-field',
      query,
      TextInputAction.search,
      beforeSubmit: watch.start,
    );
    // Its sections are this submit's, never the last one's.
    await _until(
      () {
        final state = container.read(searchScreenControllerProvider);
        return !identical(state, before) && state.query == query;
      },
      'the search for "$query" to be submitted',
      within: const Duration(seconds: 5),
    );
    return watch;
  }

  /// The section keyed [id] of the query on the Search tab, or null.
  SearchSection? _section(String id) =>
      container.read(searchScreenControllerProvider).sectionOf(id);

  /// The query's CloudStream sections, in their order.
  List<SearchSection> _cloudStreamSections() => [
    for (final section
        in container.read(searchScreenControllerProvider).sections)
      if (section.provider.system == ExtensionSystem.cloudstream) section,
  ];

  /// The query's CloudStream section named [name].
  SearchSection _cloudStreamSection(String name) => _cloudStreamSections()
      .singleWhere((section) => section.provider.name == name);

  /// Waits for the Stremio add-on's section to answer, alone of the query's
  /// (M6), and gives its id.
  Future<String> _stremioResults() async {
    SearchSection? stremio() {
      for (final section
          in container.read(searchScreenControllerProvider).sections) {
        if (section.provider.system == ExtensionSystem.stremio) return section;
      }
      return null;
    }

    await _until(
      () => stremio()?.status == SearchSectionStatus.results,
      "the Stremio add-on's section to answer",
      within: const Duration(seconds: 60),
    );
    return stremio()!.provider.id;
  }

  /// Opens the card titled [title] of the section keyed [id].
  Future<void> _openCard(String id, String title) {
    final index = _section(id)!.hits.indexWhere((hit) => hit.title == title);
    expect(index, isNonNegative, reason: '"$title" is among $id\'s results');
    return _openCardAt(id, index);
  }

  /// Opens the card at [index] of the section keyed [id], scrolled to on the
  /// Search tab, and waits for its title page.
  ///
  /// The card is scrolled to again for as long as it takes no tap (Ruling
  /// 2I-48): on a TV, where the sections run past the fold, a section that
  /// answers after a scroll, or the list laid out again, can leave the card
  /// below the fold, or take it away for a moment.
  Future<void> _openCardAt(String id, int index) async {
    final card = _stop('search-$id.$index');
    final lists = find.descendant(
      of: find.byKey(const ValueKey<String>('search-sections')),
      matching: find.byType(Scrollable),
    );
    // Nothing over the list: a drag would land on what covers it. The list is
    // looked for first: `.first` of nothing throws, where the wait must poll.
    await _until(
      () =>
          lists.evaluate().isNotEmpty &&
          lists.first.hitTestable().evaluate().isNotEmpty,
      'the sections to take a drag',
    );
    await _until(
      () =>
          card.evaluate().isNotEmpty &&
          card.hitTestable().evaluate().isNotEmpty,
      'the card $index of $id to take a tap',
      between: () => _scrollTo(card, lists),
    );
    await _tap(card, 'the card $index of $id');
    await _until(
      () => find.byType(TitleScreen).evaluate().isNotEmpty,
      'the title page',
    );
  }

  /// Brings [card] into view, once: a card that is built is scrolled to where
  /// it shows, in the sections' list and in its own row; one that isn't, below
  /// the fold of the lazy list, is scrolled to through the first of [lists], a
  /// few steps at a time. A card that no step finds is left to the next turn.
  Future<void> _scrollTo(Finder card, Finder lists) async {
    try {
      if (card.evaluate().isNotEmpty) {
        await tester.ensureVisible(card);
      } else if (lists.evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(
          card,
          200,
          scrollable: lists.first,
          maxScrolls: 5,
        );
      }
    } on StateError {
      // The `element` of a finder that found nothing: the card went, or no
      // step built it. The next turn looks again.
    }
    await tester.pump();
  }

  // -- The title page, its panel and the player ------------------------------

  /// Whether the title page on top knows what its Play plays. Play stands there
  /// before that, and a press on it waits.
  bool _titleShows() {
    final page = find.byType(TitleScreen).evaluate().firstOrNull;
    return page != null && container.read(titlePageOf(page).plan) != null;
  }

  /// Opens the Stremio add-on's film from the search for "local" that has run.
  Future<void> _openLocalFilm() async {
    final section = await _stremioResults();
    await _openCard(section, SyntheticExtensions.filmName);
    await _until(
      _titleShows,
      'the film to load',
      within: const Duration(seconds: 60),
    );
  }

  /// Opens the Stremio add-on's film ([_openLocalFilm]) and the panel with the
  /// links of all add-ons, then waits until the link that [finder] gave is there
  /// and no test of it is under way, and gives its stop: the steps cases 5 and 6
  /// share.
  Future<String> _openLocalFilmPanel(String finder) async {
    await _openLocalFilm();
    await _tapStop('title-find-streams');
    await _until(
      () => settledLinkOf(finder) != null,
      "$finder's link in the panel, and no test of it under way",
      within: const Duration(seconds: 60),
    );
    return settledLinkOf(finder)!;
  }

  /// Taps [stop], a source in the panel, or a provider's title's Play or
  /// episode, which plays at once, and waits for the player to come up.
  Future<void> _pick(String stop) async {
    await _tapStop(stop);
    await _until(
      () => _playerUp,
      'the player to come up',
      within: const Duration(seconds: 30),
    );
  }

  /// Taps [stop] ([_pick]), and waits for the player: up, whose time on
  /// [watch] goes into the line as the case's figure, [figure], at once (Ruling
  /// 2J-55: a case that reached the player and then failed still has its
  /// figure); then asking for the WAV, which has to play ([_begins]).
  Future<void> _pickAndPlay(String stop, Stopwatch watch, String figure) async {
    final asked = posters.silenceRequests;
    final before = latestOpen();
    await _pick(stop);
    final measured = <String, Object?>{'ms': watch.elapsedMilliseconds};
    line[figure] = measured;
    await _until(
      () => posters.silenceRequests > asked,
      'the player to ask for the WAV',
      within: const Duration(seconds: 30),
    );
    await _begins(before);
  }

  /// Expects the player that is up to have been handed no links, with no
  /// sources panel under it: it asks the title's provider itself (plan 4A, R1).
  Future<void> _expectNoLinksGiven() async {
    // Its route can be offstage still in the frame it comes up in.
    final host = find.byType(PlayerRouteHost, skipOffstage: false);
    await _until(() => host.evaluate().isNotEmpty, "the player's route");
    final launch = tester.widget<PlayerRouteHost>(host).launch;
    expect(launch, isNotNull);
    expect(launch!.preloadedStreams, isNull);
    expect(_panelUp(), isFalse, reason: 'no sources panel before the player');
  }

  /// Taps the player's own button [stop], Next or Previous, as a person does:
  /// its bars shown first ([_showPlayerBars]). Where mpv draws the bars, they
  /// are asked for the button and told of its press.
  /// Then waits for the player to ask for the WAV again, which it does once
  /// the episode's links have come: the time from the tap goes into the line
  /// as [figure], at once, and the player opens it ([_expectOpens]).
  ///
  /// The tap comes before the WAV that plays ends ([_wavLength] after it
  /// began to play, which [_sinceWav] counts from the episode's bars first
  /// showing, so [_expectTemplateEpisode] runs for the episode first), which
  /// would move on by itself: Next's end plays the next episode, Previous's
  /// shows the ended card, and either takes the button away. So every wait
  /// before the tap ends there, and fails saying so: a slow target fails on
  /// the WAV's end, not on a wait for a button that has gone (Ruling 2I-41).
  Future<void> _playEpisode(PlayerStop stop, String figure) async {
    void beforeTheWavEnds() => expect(
      _sinceWav.elapsed,
      lessThan(_wavLength),
      reason:
          'the tap on "${stop.name}" comes before the WAV ends, '
          '${_wavLength.inSeconds} s after it began to play',
    );
    if (filmHasItsWindow) {
      await _until(() {
        beforeTheWavEnds();
        return playerHas(tester, stop);
      }, "the player's \"${stop.name}\"");
    } else {
      await _showPlayerBars(stop, inTime: beforeTheWavEnds);
    }
    beforeTheWavEnds();
    final asked = posters.silenceRequests;
    final before = latestOpen();
    final watch = Stopwatch()..start();
    if (filmHasItsWindow) {
      playerControls(tester)!.press(stop);
    } else {
      await _tap(playerButton(stop), 'the player\'s "${stop.name}"');
    }
    await _until(
      () => posters.silenceRequests > asked,
      'the player to ask for the WAV after "${stop.name}"',
    );
    final measured = <String, Object?>{'ms': watch.elapsedMilliseconds};
    line[figure] = measured;
    // Whether it plays is for the caller to see, by the episode's own bars: the
    // one before it can play on, past its first position, until the engine has
    // the new media.
    await _expectOpens(before);
  }

  /// Expects the player to open media after [before], the last open before the
  /// pick or the tap that asks for it ([opensAfter]; Ruling 2K-53), each look a
  /// pump of the app.
  Future<void> _expectOpens(QoeEvent? before) async {
    if (await opensAfter(before, look: () => tester.pump(_step))) return;
    fail('the player opened nothing after it');
  }

  /// Expects the player's open after [before] ([_expectOpens]), and waits until
  /// it plays: a player that has only asked for its media can still fail to
  /// open it. For a player that is new, or whose last attempt failed.
  Future<void> _begins(QoeEvent? before) async {
    await _expectOpens(before);
    await _until(
      () => playerHasBegun(tester),
      'the play, past its first position',
      within: _firstOpen,
    );
  }

  /// The newest player screen's QoE log's events: none before a screen has
  /// made one.
  List<QoeEvent> get _events => QoeLog.latest?.events ?? const <QoeEvent>[];

  /// [event], an error or a gaveUp, named by its kind and the fixed word that
  /// says why, its sign or its cause: never an error's detail, which can hold
  /// an address.
  static String _named(QoeEvent event) {
    final why = event.fields['sign'] ?? event.fields['cause'];
    return why == null ? event.kind.name : '${event.kind.name} ($why)';
  }

  /// Shows the player's bars, the button [stop] among them, as a person does.
  /// They come with the picture, and go 3 s into playback; a tap on the picture
  /// brings them back. That tap toggles them, so it is made only while the
  /// button takes no tap. Each look of each wait checks [inTime] first, which
  /// fails it once the bars would come too late.
  Future<void> _showPlayerBars(
    PlayerStop stop, {
    required void Function() inTime,
  }) async {
    final button = playerButton(stop);
    final what = '"${stop.name}"';
    await _until(() {
      inTime();
      return playerHas(tester, stop);
    }, "the player's bars, with $what");
    if (button.hitTestable().evaluate().isNotEmpty) return;
    await tester.tapAt(tester.getCenter(find.byType(PlayerRouteHost)));
    await tester.pump();
    await _until(
      () {
        inTime();
        return button.hitTestable().evaluate().isNotEmpty;
      },
      'a tap on the picture to show the bars, with $what',
      within: const Duration(seconds: 5),
    );
  }

  /// Waits for the player's bars over the template's Episode [number], of its
  /// two, for up to [within], and expects them to be that episode's: each of
  /// Next and Previous is there only when its episode is, so the first
  /// episode's have Next and no Previous, the second's Previous and no Next.
  ///
  /// The bars come with the episode's first position, so their first showing
  /// is when its WAV began to play: [_sinceWav] starts there (Ruling 2I-52).
  Future<void> _expectTemplateEpisode(
    int number, {
    Duration within = const Duration(seconds: 30),
  }) async {
    bool has(PlayerStop stop) => playerHas(tester, stop);
    await _until(
      () => has(PlayerStop.next) || has(PlayerStop.previous),
      "the player's bars over Episode $number",
      within: within,
    );
    _sinceWav
      ..reset()
      ..start();
    final first = number == 1;
    expect(has(PlayerStop.next), first, reason: 'Next over Episode $number');
    expect(
      has(PlayerStop.previous),
      !first,
      reason: 'Previous over Episode $number',
    );
  }

  /// [finder]'s widgets inside the player's page.
  Finder _inPlayer(Finder finder) =>
      find.descendant(of: find.byType(PlayerRouteHost), matching: finder);

  /// Back until the player closes: on a TV the first may put its bars away,
  /// so up to four, 2 s apart, while it is on top. One more as it leaves would
  /// go to the page under it. Then waits until it has gone.
  Future<void> _closePlayer() async {
    for (var presses = 0; presses < 4 && _playerOnTop; presses++) {
      await press(tester, 'B');
      await _settle(() => !_playerOnTop, const Duration(seconds: 2));
    }
    await _until(
      () => !_playerUp,
      'the player to close on Back',
      within: const Duration(seconds: 10),
    );
  }

  /// Back from the title page, once it is on top again, to the Search tab.
  Future<void> _leaveTitle() async {
    final title = find.byType(TitleScreen, skipOffstage: false);
    await _until(() {
      final found = title.evaluate();
      return found.isNotEmpty &&
          (ModalRoute.of(found.first)?.isCurrent ?? false);
    }, 'the title page on top');
    await press(tester, 'B');
    await _until(
      () => title.evaluate().isEmpty,
      'the title page to close on Back',
    );
    await _until(
      () => _stop('search-field').hitTestable().evaluate().isNotEmpty,
      'the Search tab under it',
    );
  }

  /// Whether the sources panel is up, under whatever covers it: any of its
  /// stops.
  bool _panelUp() =>
      _stops('sources-', skipOffstage: false).evaluate().isNotEmpty;

  /// Whether a CloudStream plugin's full-screen window shows.
  bool _gameUp() => find
      .byWidgetPredicate(
        (widget) => widget is CloudStreamScreen && widget.fullScreen,
        skipOffstage: false,
      )
      .evaluate()
      .isNotEmpty;

  // -- Driving ----------------------------------------------------------------

  /// Types [text] into the field of [stop], and submits it as the keyboard's
  /// [action] does, after [beforeSubmit]. The field is tapped first, as a
  /// person does: off a TV that gives it focus and the keyboard's connection,
  /// which a field that lost them to a page over it lacks (`enterText` asks
  /// for them only for another field than the last), and it takes the text in
  /// place. On a TV the tap opens the system entry's panel, as OK does, and
  /// its field, `ime.field`, takes the text.
  Future<void> _type(
    String stop,
    String text,
    TextInputAction action, {
    void Function()? beforeSubmit,
  }) async {
    var field = _stop(stop);
    await _until(() => field.evaluate().isNotEmpty, 'the field $stop');
    final tv = FormFactor.of(tester.element(field)).isTv;
    await _tap(field, 'the field $stop');
    if (tv) {
      field = _stop('ime.field');
      await _until(
        () => field.evaluate().isNotEmpty,
        "the system entry's field",
      );
    }
    // Focus opens the field's connection, which the text goes through.
    final editable = find.descendant(
      of: field,
      matching: find.byType(EditableText),
    );
    await _until(
      () =>
          editable.evaluate().isNotEmpty &&
          tester.widget<EditableText>(editable).focusNode.hasFocus,
      'the field $stop to take focus',
    );
    await tester.enterText(editable, text);
    await tester.pump();
    beforeSubmit?.call();
    await tester.testTextInput.receiveAction(action);
    await tester.pump();
  }

  /// Taps the stop [id], once it shows, scrolled into view.
  Future<void> _tapStop(String id) async {
    final stop = _stop(id);
    await _until(() => stop.evaluate().isNotEmpty, 'the stop $id');
    await tester.ensureVisible(stop);
    await tester.pump();
    await _tap(stop, 'the stop $id');
  }

  /// Taps [target], [what], once a tap at its centre reaches it: a sheet or a
  /// menu that slides or fades in takes no tap until it has come.
  Future<void> _tap(Finder target, String what) async {
    await _until(
      () => target.hitTestable().evaluate().isNotEmpty,
      '$what to take a tap',
    );
    await tester.tap(target);
    await tester.pump();
  }

  Future<void> _until(
    bool Function() done,
    String what, {
    Duration within = const Duration(seconds: 30),
    Future<void> Function()? between,
  }) =>
      pumpUntil(tester, done, reason: what, timeout: within, between: between);

  /// Pumps until [done], or for [within]: whether [done] came.
  Future<bool> _settle(bool Function() done, Duration within) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed >= within) return false;
      await tester.pump(_step);
    }
    return true;
  }
}

/// The stop whose id is [id].
Finder _stop(String id) =>
    find.byWidgetPredicate((widget) => widget is FocusStop && widget.id == id);

/// The focus group [id], which a page of Settings has, named after its place.
Finder _group(String id) =>
    find.byWidgetPredicate((widget) => widget is FocusGroup && widget.id == id);

/// The stops whose id starts with [prefix].
Finder _stops(String prefix, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (widget) => widget is FocusStop && widget.id.startsWith(prefix),
      skipOffstage: skipOffstage,
    );
