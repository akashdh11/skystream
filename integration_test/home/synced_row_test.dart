/// Home's synced row on a device (plan 3H, Task 3H-9; Ruling 3H-17):
/// `SYNCED-ROW`, the row "Synced from Trakt" over Trakt's stand-in, driven as
/// a person drives it, by the D-pad on a TV, by touch on a phone, and by the
/// pointer and keys on macOS.
///
/// The real app starts through `bootstrap()`, as Home's screen suite starts
/// it (`integration_test/home/home_screen_test.dart`), so it runs on the app's
/// own data: its support folder, its database and its preferences. Every site
/// is the suite's own process's, on the device's loopback, and every package,
/// title, token, client id, key and address is made up.
///
/// **Before anything** it fails at once, writing nothing, unless it runs as
/// the preview app (`expectPreviewApp`, by the app's own id: the production
/// app's data is never touched); and once the app is up, unless the extension
/// state is fresh (`expectFreshExtensionState`), as the core loop checks it.
///
/// **Sockets are held to the loopback** from then on, as the metadata clients'
/// suite holds its own (`integration_test/metadata/metadata_clients_test.dart`):
/// a socket to any other host is refused before it starts ([LoopbackOnly]),
/// so a wrong address fails the run rather than reach a host, and a loopback
/// host goes DIRECT whatever proxy the environment names ([LoopbackDirect]).
/// The run's last check is that no socket was asked off the loopback.
///
/// **The start,** on a fresh install:
/// 1. **The servers:** `HomeSteps` serves one synthetic SkyStream package,
///    `dev.skystream.test.synthetic00`, whose home is `Section 1` to
///    `Section 6` of 20 titles, with 7 backdrops; `SyncedSteps` serves
///    Trakt's stand-in, holding the nine entries below, TMDB's stand-in and a
///    poster server of its own, all on servers of the suite's own process.
///    The app starts signed out: the steps' store holds no token until
///    step 7.
/// 2. **The app:** `bootstrap()`'s root mounted again with CloudStream's
///    catalog reaching the package's site over http and with `SyncedSteps`'
///    overrides (`withRootOverrides`), none of which names a provider the
///    root overrides; the shell and the first idle waited for. Its secure
///    store is the steps' own, in memory: no run reads or writes a keychain.
/// 3. **The checks of the target,** before anything is installed: a phone
///    held upright, as Home's screen suite checks it; a TV of the low RAM
///    class (`deviceFactsProvider`: `isTv` and `RamClass.low`), TV-low, whose
///    lever 1 the steps judge (Ruling 3H-21). Either fails by name.
/// 4. **The rows:** the package installed through SkyStream's catalog; two
///    rows written through the history store (`historyStoreProvider`): a play
///    of the package's `Home 1.1`, stamped with its package name, and a TMDB
///    film's a second older, `tmdb:movie:7`, source `tmdb`, the film the
///    first entry is: Continue watching lists both, the package's title
///    first.
/// 5. **On a TV,** focus on the rail's Home item, Back from the page taking it
///    there when it is not, as Home's screen suite parks it, where a cold
///    start's shell parks it while Home loads. Back is never pressed with
///    focus on the rail.
/// 6. **The feed:** the package's provider chosen for Home, and the feed
///    loaded with its six sections live; first focus on a TV on the hero's
///    art.
/// 7. **The row, signed in once Home shows its rows** (Ruling 3H-17; M5):
///    the stand-in's token put into the steps' store and the floor waived
///    (`SyncedSteps.signIn`); Home shows, its controller the synced feed's
///    one listener, and the feed's next sync lands at an idle moment, before
///    the branch's first step key. `SyncedSteps.untilShown` waits for it,
///    listening weakly: the suite never listens to the feed itself.
///
/// **The entries** (Ruling 3H-17; M20), made by `TraktStandInEntry`'s
/// constructors against `TmdbStandIn`'s catalogue, each paused a minute
/// before the one above it: four films, the one Continue watching shows
/// (TMDB 7), one with a TMDB id (8), one with its IMDb id alone (9, which
/// TMDB's `/find` places) and one with no id; and five episodes of four
/// series with TMDB ids, 1002, 1003, 1001 and 1004, the third paused at two
/// episodes. So the row holds 6 cards, newest paused first: series 1002, film
/// 8, series 1003, series 1001 with its two playback ids, film 9 and series
/// 1004. The film with no id has no TMDB title, so no card, and the film
/// Continue watching shows is left out of the row.
///
/// **Then, by form factor,** each step an `expect` with its reason, the first
/// that fails ending the run:
/// - **A TV, by the D-pad,** TV-low at 1080p:
///   1. once the row lands while Home shows its rows, focus still on the
///      hero's art, and neither the row nor a provider rail built: under the
///      hero and Continue watching they lie past the view (Ruling 3H-21; plan
///      3S, decision 6);
///   2. Down through Continue watching enters the synced row, row 2, on
///      `home-synced.0`, built in view below Continue watching;
///   3. Right to `home-synced.3`, series 1001; OK held opens its menu as a
///      side panel, View details then Remove from Trakt; Remove asks its
///      confirm, Cancel focused (M23); Right and OK remove it: one DELETE
///      per playback id of the title, each bearing the stand-in's token,
///      compared as a truth value (`SyncedSteps.deletes`, Ruling 3H-40); the
///      card gone, and focus on the card now at its place, film 9 (M10);
///   4. Down to `home-row.0.0`, the first provider row on the browse keyline,
///      then Up, back on film 9's card;
///   5. Search and back through the rail: no playback request (the floor,
///      Ruling 3H-6), and focus back on film 9's card;
///   6. Search again, and there a critical warning on the app's memory
///      pressure bus, which drops Home's feed and the synced feed, Home being
///      hidden; then Home through the rail: Home fresh, focus on the hero's
///      art, the page at its top, and the synced row back once its sync
///      lands, one playback request more.
/// - **A phone, by touch,** held upright: a long press on the row's first
///   card, held as long as the device's Touch and hold delay asks, opens its
///   menu as a sheet, View details then Remove from Trakt; Remove from Trakt
///   asks its confirm, which a tap on Cancel closes, nothing removed; a tap
///   on the card opens its title page, a `TmdbTitle`'s, without auto-play,
///   and Back returns.
/// - **macOS, by the pointer and keys,** at the app's default window: a hover
///   over the row's first card shows its ⋯; a right click opens its menu at
///   the pointer, a popover with a corner there; Delete in the menu asks
///   Remove's confirm, and Esc cancels it, nothing removed.
///
/// A card the steps press is first brought into view, centred on the page, by
/// the page's own scroll. Every wait is bounded and names what it waited for,
/// with where focus stands. A step that waits for focus, a mount or an
/// overlay looks again every 100 ms, pumping, up to its bound.
///
/// **The row is read from Home's state** (`homeControllerProvider`'s
/// `synced`, the cards the row's view draws), only while Home shows: a read
/// with Home gone would build a controller of the suite's own, which would
/// listen to the feed and make a hidden Home read as shown (Ruling 3H-6).
///
/// **At the end,** on every target (Ruling 3H-9, the device; M3, N3): no file
/// under the app's support folder holds any of Ruling 3H-9's four needles,
/// the stand-in's token, its client id, `Bearer ` and the path
/// `/sync/playback` (`filesHolding`), nor does any preference's raw value,
/// every name of `PrefKeys.all` and of `SecureKeys.all`,
/// `trakt_access_token` among them, read with `peekRaw`. The token and the
/// client id are sought in every file. `Bearer ` and `/sync/playback`, the
/// generic needles, are sought in every file but one whose first bytes are
/// an executable's or a library's, ELF's, Mach-O's or PE's (`isExecutable`;
/// Ruling 3H-47): the app's own helpers hold such strings in their compiled
/// code, as the TorrServer helper it copies into its support folder on a
/// desktop does. The files so left out are printed as the scans begin, on a
/// line of their own, by their paths under the support folder, the list
/// empty when there are none:
///
/// ```
/// SYNCED-NEEDLES {"skipped":[…]}
/// ```
///
/// Preferences are no files, and are read for all four needles. On macOS the
/// preview's defaults lie outside the support folder, and the preference
/// read covers them. The token is read from the steps' store once signed in
/// and the client id from the app, and all four are compared as truth
/// values: a failure names each file with the needles it holds, by role
/// ("the token", "the client id", "a bearer", "the playback list's path"),
/// and each preference, never a value, and nothing prints any.
///
/// Besides that line, it prints one line, pass or fail, each figure recorded
/// the moment it is measured, and a second naming the hosts refused off the
/// loopback, by name alone, when there are any. A figure is null while its
/// step was not reached, and the string `"na"` when its target has no step
/// for it, so a null always reads as a step not reached:
///
/// ```
/// SYNCED-ROW {"target":…,"cards":…,"left_out":…,"no_card":…,"rails_built":…,"first_card":…,"removed":{"deletes":…,"focus":…},"below":…,"return":{"playback_gets":…,"focus":…},"drop":{"playback_gets":…}}
/// ```
///
/// - `target`: `tv`, `phone` or `macos`.
/// - `cards`: the cards of Home's synced row once Home's rows show: 6.
/// - `left_out`: the synced feed's titles the row leaves out, those
///   Continue watching shows (M20): 1, the shared film.
/// - `no_card`: the entries served that no title of the feed holds, those
///   with no TMDB title (M20): 1, the film with no id.
/// - `rails_built`: on a TV, the provider rails Home's page has built once
///   the row has landed, focus on the hero's art: 0 on TV-low, which builds
///   nothing past the view (Ruling 3H-21). `"na"` elsewhere.
/// - `first_card`: on a TV, the stop Down from Continue watching reaches:
///   `home-synced.0`. `"na"` elsewhere.
/// - `removed`: `deletes`, the DELETEs of a playback id Trakt's stand-in
///   answered over the step's Remove: on a TV the confirmed remove of series
///   1001, 2; on a phone and macOS, whose confirm is cancelled, 0. `focus`,
///   on a TV, the stop with focus once the card has gone, `home-synced.3`,
///   the card now at its place; `"na"` elsewhere.
/// - `below`: on a TV, the stop Down from the synced row reaches:
///   `home-row.0.0`, which the step checks is on the browse keyline. `"na"`
///   elsewhere.
/// - `return`: on a TV, the playback GETs Trakt's stand-in answered over the
///   switch to Search and back, 0, and the stop with focus after it,
///   `home-synced.3`. Both `"na"` elsewhere.
/// - `drop`: on a TV, the playback GETs from the critical warning until the
///   row is back and 3 s more have passed: 1. `"na"` elsewhere.
///
/// The playback GETs are counted by Trakt's stand-in's own record of every
/// request it answered (`SyncedSteps.playbackRequests`), 3 s after the step
/// ended: a sync that started reaches the stand-in well within it. The tab
/// return, whose count must find no sync, dwells 5 s ([_returnDwell]): a
/// sync starts only after the idle scheduler's 2 s of quiet, then queues
/// behind any other idle task.
///
/// **The end,** in a `finally`, after the line, whatever the run found: the
/// two history rows the start wrote removed, so the suites the round drives
/// on this install after it show no Continue watching rail; `HomeSteps`'
/// package taken off the app and Home's choice cleared, and its servers
/// closed; `SyncedSteps` removed, Home's synced-row hint noted false through
/// the app and its servers closed; then the sockets let go of the loopback.
///
/// **It stays out of CI's smoke step,** as Home's other device suites do: it
/// needs a fresh install of the preview app and the app's own data
/// (Ruling 3D-21; `.github/workflows/ci.yml` leaves `integration_test/home/*`
/// out).
///
/// **Running it,** as the plan's exit round runs it (Ruling 3H-18): one target
/// at a time, each on a fresh install of the preview app, each under the
/// controller's watchdog (`guarded PLATFORM LOG 1200 240 …`, sourced from
/// `.superpowers/sdd/3d-home-data/guard-lib.sh`). Every server is in the
/// suite's own process, so nothing is served from the Mac, and no Trakt or
/// TMDB define is passed: the suite takes the stand-ins' made-up values by
/// overrides.
///
/// ```
/// D='--flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true'
/// ```
///
/// - **macOS** (`-d macos`), under the preview-data guard, at the default
///   1,280 × 720 window. The suite keeps the display awake while it runs
///   ([_keepAwake]):
///
///   ```
///   flutter test integration_test/home/synced_row_test.dart -d macos $D
///   ```
///
/// - **The TV emulator** (`Television_4K`, `-d SERIAL`), at 1080p
///   through `tool/perf/at_1080p.sh`, with `--no-uninstall`, the preview app
///   uninstalled before the run, and its data cleared after it:
///
///   ```
///   bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/home/synced_row_test.dart -d SERIAL --no-uninstall $D
///   ```
///
/// - **The phone emulator** (`SkyStream_SignIn_Phone`), held upright, the
///   preview app uninstalled first:
///
///   ```
///   flutter test integration_test/home/synced_row_test.dart -d <serial> --no-uninstall $D
///   ```
///
/// `SKYSTREAM_NO_BACKGROUND_UPDATES` keeps the app's own update pass away from
/// the package.
// The printed line is the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRouterState;
import 'package:integration_test/integration_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        InputModality,
        NfDialogSurface,
        NfMenuRow,
        NfPopoverSurface,
        NfPosterCard,
        NfRail,
        NfSheetSurface,
        NfTvPanelSurface,
        tvPx;
import 'package:sky_core/sky_core.dart'
    show
        MemoryPressureLevel,
        ProviderTitle,
        RamClass,
        TitleTarget,
        TmdbKind,
        TmdbTitle,
        titleKeyOf,
        tmdbTitleKey;
import 'package:sky_data/sky_data.dart'
    show ExtensionIds, HistoryEntry, PrefKeys, SecureKeys;
import 'package:sky_test/sky_test.dart'
    show
        LoopbackDirect,
        LoopbackOnly,
        TraktStandInEntry,
        executablesUnder,
        filesHolding,
        findStop,
        focusedStopId,
        hold,
        press;
import 'package:skystream/app/background/idle_scheduler.dart'
    show AppIdleScheduler;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/router/route_extra_codec.dart' show TitlePushed;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        historyStoreProvider,
        preferencesProvider,
        secureStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, startupTimelineProvider;
import 'package:skystream/common/home/continue_watching.dart'
    show continueWatchingProvider;
import 'package:skystream/common/home/home_feed.dart'
    show
        HomeFeedDropped,
        HomeFeedPhase,
        HomeFeedShown,
        HomeFeedState,
        homeFeedProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/tracking/synced_item.dart' show SyncedItem;
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show SyncedShown;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider;
import 'package:skystream/features/home/application/home_controller.dart'
    show homeControllerProvider;
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

import '../perf/support/home_steps.dart' show HomeSteps;
import '../perf/support/synced_steps.dart' show SyncedSteps;
import '../support/device_steps.dart' show keepAwake, pumpUntil;
import '../support/memory_secure_store.dart' show MemorySecureStore;
import '../support/plain_app.dart'
    show
        expectFreshExtensionState,
        expectPreviewApp,
        plainCatalogFetcher,
        withRootOverrides;
import '../support/suite_steps.dart' show cornerGap, HomeSuiteSteps, SuiteSteps;

/// What `HomeSteps` serves here (Ruling 3H-17): a home of 6 sections of 20
/// titles, `Section 1` on, each title with a poster and a banner, from 7
/// backdrops.
const _sections = 6, _items = 20, _backdrops = 7;

/// `HomeSteps`' one package, the first of its batch
/// (`SyntheticSkyStream.packages`), which its history row is stamped with.
const _package = 'dev.skystream.test.synthetic00';

/// The film whose TMDB id a synced entry has and a history row too, so
/// Continue watching shows it and the row leaves it out (Ruling 3H-17), by
/// its TMDB id and `TmdbStandIn`'s name for it.
const _sharedFilm = 7;
const _sharedFilmName = 'Stand-in Film $_sharedFilm';

/// The playback ids of the entries served ([_entries]), 201 to 209 in the
/// list's order, newest paused first.
const _servedIds = [201, 202, 203, 204, 205, 206, 207, 208, 209];

/// The playback id of the film with no id: no TMDB title, so no card.
const _noTitle = 204;

/// The row Home shows (Ruling 3H-17), by each card's TMDB kind and id, newest
/// paused first: the shared film left out, the film with no id with no card,
/// and series 1001's two episodes one card.
const _rowTargets = [
  (TmdbKind.tv, 1002),
  (TmdbKind.movie, 8),
  (TmdbKind.tv, 1003),
  (TmdbKind.tv, 1001),
  (TmdbKind.movie, 9),
  (TmdbKind.tv, 1004),
];

/// The place of the card a TV removes: series 1001, paused at two episodes,
/// whose playback ids, newest first, are [_twoPaused].
const _removedAt = 3;
const _twoPaused = [206, 209];

/// The hero's art, Home's first focus over its rows on a TV, and the
/// provider pill (`home_hero.dart`, `home_header.dart`).
const _art = 'home-hero.art';
const _pill = 'home-pill';

/// The synced row's cards' stops, `home-synced.<i>` (`home_synced.dart`), and
/// the place the removed card leaves.
const _syncedPrefix = 'home-synced.';
const _firstCard = '${_syncedPrefix}0';
const _place = '$_syncedPrefix$_removedAt';

/// The first provider row, by its rail's id (`home_rails.dart`), and its
/// first card.
const _firstRow = 'home-row.0';
const _firstRowCard = '$_firstRow.0';

/// Search's field, which its screen gives first focus (`search_screen.dart`):
/// the stop that says Search shows.
const _searchField = 'search-field';

/// Where a TV's band reveal puts the top of a row past the first: the browse
/// keyline, 48 dp into the page's view (`home_screen.dart`'s `_keyline`).
final double _keyline = tvPx(96);

/// How long a wait looks before it looks again.
const _step = Duration(milliseconds: 100);

/// How long a step whose requests are counted waits once it has ended before
/// the stand-in's count is read: a sync or a remove a step started reaches
/// the stand-in well within it.
const _quiet = Duration(seconds: 3);

/// How long the tab return waits, focus back, before the stand-in's count is
/// read: the idle scheduler's quiet period and [_returnMargin], 5 s in all.
/// The return's count must find no sync, and a sync it asked for wrongly
/// would start late: a sync waits for 2 s of quiet since the last input
/// (`AppIdleScheduler.kQuietPeriod`), then queues behind any other idle
/// task. So [_quiet] alone, counted from focus's return, would leave it a
/// thin margin.
final Duration _returnDwell = AppIdleScheduler.kQuietPeriod + _returnMargin;

/// What [_returnDwell] waits past the quiet period: as long as [_quiet], in
/// which a sync that started reaches the stand-in.
const _returnMargin = _quiet;

/// Offsets and edges are the same within this, in dp.
const _offsetSlack = 0.5;

/// What the line gives a figure its target has no step for: never null,
/// which is a step not reached.
const _notApplying = 'na';

/// The form factors the suite drives, by the name its line gives each.
enum _Target { tv, phone, macos }

/// One of the end's needles (Ruling 3H-9): its `value`, compared as a truth
/// value and never printed; the `role` a failure names it by; and whether it
/// is `generic`, a string the app's own helpers may hold in their compiled
/// code, which the files' scan seeks in every file but an executable's or a
/// library's (Ruling 3H-47).
typedef _Needle = ({String value, String role, bool generic});

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    "Home's synced row over Trakt's stand-in, driven by a TV's D-pad, a "
    "phone's touch and macOS's pointer and keys: its cards, its menu, a "
    'Remove and its confirm, and on a TV its place by title through a '
    'Remove, a tab return and a drop; no secret kept on the device',
    (tester) async {
      // The SYNCED-ROW line's figures, in its order: null for a step not
      // reached, "na" for one its target has no step for (_markNotApplying).
      final removed = <String, Object?>{'deletes': null, 'focus': null};
      final returned = <String, Object?>{'playback_gets': null, 'focus': null};
      final drop = <String, Object?>{'playback_gets': null};
      final line = <String, Object?>{
        'target': null,
        'cards': null,
        'left_out': null,
        'no_card': null,
        'rails_built': null,
        'first_card': null,
        'removed': removed,
        'below': null,
        'return': returned,
        'drop': drop,
      };
      // bootstrap()'s error capture replaces both, and the binding checks
      // them as the test body ends, before any tear-down: they are put back
      // first.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      // What the sockets were held by before the run: put back once its
      // servers are closed.
      final httpBefore = HttpOverrides.current;
      final ioBefore = IOOverrides.current;
      final guard = LoopbackOnly();
      HomeSteps? steps;
      SyncedSteps? synced;
      ProviderContainer? app;
      keepAwake();
      try {
        // Before the app's own data is opened: the preview app's alone, never
        // the production app's.
        await expectPreviewApp();
        // Then the sockets: held to the loopback, and loopback hosts DIRECT,
        // whatever proxy the environment names.
        HttpOverrides.global = LoopbackDirect();
        IOOverrides.global = guard;
        final served = steps = await HomeSteps.serve(
          sections: _sections,
          items: _items,
          backdrops: _backdrops,
        );
        // Signed out: the row lands once Home shows its rows (`_Run.run`).
        final trakt = synced = await SyncedSteps.serve(
          entries: _entries(DateTime.now()),
          signedIn: false,
        );
        addTearDown(trakt.close);
        final container = app = await _startApp(
          tester,
          served.plainOrigins,
          trakt.overrides,
        );
        await expectFreshExtensionState(container);
        await _Run(
          tester,
          container,
          served,
          trakt,
          guard,
          line: line,
          removed: removed,
          returned: returned,
          drop: drop,
        ).run();
      } finally {
        print('SYNCED-ROW ${jsonEncode(line)}');
        // The hosts refused off the loopback, by name alone, so that a step
        // one of them failed early, as a wait that ran out, is explained.
        if (guard.refused.isNotEmpty) {
          print('SYNCED-ROW refused ${jsonEncode(guard.refused)}');
        }
        // None throws: what could not be taken back or stopped is printed.
        await _removeHistory(app, steps);
        await steps?.remove();
        await steps?.close();
        await synced?.remove(app);
        HttpOverrides.global = httpBefore;
        IOOverrides.global = ioBefore;
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// The nine entries Trakt's stand-in serves (Ruling 3H-17), made by
/// `TraktStandInEntry`'s constructors against `TmdbStandIn`'s catalogue, its
/// films 1 to 60 and series 1001 to 1030, whose IMDb ids are `tt90` and the
/// film's id in seven digits: each paused a minute before the one above it,
/// the first a minute before [now]. Their playback ids are [_servedIds].
List<TraktStandInEntry> _entries(DateTime now) {
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
  return [
    // The shared film: Continue watching shows it, so the row leaves it out.
    TraktStandInEntry.movie(
      id: 201,
      title: _sharedFilmName,
      tmdb: _sharedFilm,
      progress: 40,
      pausedAt: ago(1),
    ),
    TraktStandInEntry.episode(
      id: 202,
      show: 'Stand-in Series 1002',
      showTmdb: 1002,
      season: 1,
      number: 2,
      progress: 30,
      pausedAt: ago(2),
    ),
    // A film with a TMDB id.
    TraktStandInEntry.movie(
      id: 203,
      title: 'Stand-in Film 8',
      tmdb: 8,
      progress: 55,
      pausedAt: ago(3),
    ),
    // A film with no id: no TMDB title, so no card.
    TraktStandInEntry.movie(
      id: _noTitle,
      title: 'Stand-in Film With No Id',
      progress: 20,
      pausedAt: ago(4),
    ),
    TraktStandInEntry.episode(
      id: 205,
      show: 'Stand-in Series 1003',
      showTmdb: 1003,
      season: 2,
      number: 1,
      progress: 65,
      pausedAt: ago(5),
    ),
    // Series 1001, paused at two episodes: the newer, its card's place.
    TraktStandInEntry.episode(
      id: 206,
      show: 'Stand-in Series 1001',
      showTmdb: 1001,
      season: 1,
      number: 3,
      progress: 45,
      pausedAt: ago(6),
    ),
    // A film with its IMDb id alone, which TMDB's /find places.
    TraktStandInEntry.movie(
      id: 207,
      title: 'Stand-in Film 9',
      imdb: 'tt900000009',
      progress: 70,
      pausedAt: ago(7),
    ),
    TraktStandInEntry.episode(
      id: 208,
      show: 'Stand-in Series 1004',
      showTmdb: 1004,
      season: 1,
      number: 1,
      progress: 15,
      pausedAt: ago(8),
    ),
    // Series 1001's older episode: one card with the newer.
    TraktStandInEntry.episode(
      id: 209,
      show: 'Stand-in Series 1001',
      showTmdb: 1001,
      season: 1,
      number: 2,
      progress: 90,
      pausedAt: ago(9),
    ),
  ];
}

/// The run's steps, over the app's container, `HomeSteps`' package and
/// `SyncedSteps`' servers. Each records its figures in the line's maps the
/// moment it measures them.
final class _Run with SuiteSteps, HomeSuiteSteps {
  _Run(
    this.tester,
    this.container,
    this.steps,
    this.synced,
    this.guard, {
    required this.line,
    required this.removed,
    required this.returned,
    required this.drop,
  });

  @override
  final WidgetTester tester;
  @override
  final ProviderContainer container;
  final HomeSteps steps;
  final SyncedSteps synced;

  /// What holds the run's sockets to the loopback, and keeps the hosts it
  /// refused.
  final LoopbackOnly guard;

  /// The SYNCED-ROW line, and its `removed`, `return` and `drop`.
  final Map<String, Object?> line;
  final Map<String, Object?> removed;
  final Map<String, Object?> returned;
  final Map<String, Object?> drop;

  /// The chosen provider's id in the Home-providers view, once chosen.
  @override
  late final String providerId;

  /// The scans' needles, Ruling 3H-9's four ([_readNeedles]): the
  /// stand-in's token, its client id, `Bearer ` and the path
  /// `/sync/playback`, compared as truth values, never printed, each with
  /// the role a failure names it by. The last two are generic: the files'
  /// scan leaves executables and libraries out for them (Ruling 3H-47).
  late final List<_Needle> _needles;

  /// The app's strings, in the device's language: what the menus and the
  /// confirm say.
  late final AppLocalizations _l10n = AppLocalizations.of(
    tester.element(find.byType(AppShell)),
  )!;

  /// The start's last steps, the row's figures, then the form factor's
  /// steps, and at the end the scans.
  Future<void> run() async {
    final target = _target();
    line['target'] = target.name;
    _markNotApplying(target);
    if (target == _Target.phone) expectUpright();
    if (target == _Target.tv) _expectTvLow();
    await steps.install(container);
    await _history();
    if (target == _Target.tv) await _parkOnRail();
    providerId = (await steps.choose()).id;
    await steps.untilLoaded();
    await _firstFocus(target);
    // The row lands while Home shows its rows, a TV's focus on the hero's
    // art (Ruling 3H-17): signed in now, the feed's next sync, at the next
    // idle moment, waives the floor. The wait listens weakly, and nothing
    // else here listens to the feed.
    await synced.signIn(container);
    _readNeedles();
    final shown = await synced.untilShown(container);
    await _rowShown(shown, target);
    switch (target) {
      case _Target.tv:
        await _tv();
      case _Target.phone:
        await _phone();
      case _Target.macos:
        await _macos();
    }
    _secretsKept();
    expect(
      guard.refused,
      isEmpty,
      reason:
          'every socket the run asked for was on the loopback: these hosts '
          'were refused',
    );
  }

  /// Writes "na" for each figure of the line that [target] has no step for,
  /// so a null always reads as a step not reached: off a TV, nothing takes
  /// focus at rest, lever 1 is TV-low's, and the removal confirmed, the walk
  /// below the row, the tab return and the drop are a TV's steps.
  void _markNotApplying(_Target target) {
    if (target == _Target.tv) return;
    line['rails_built'] = _notApplying;
    line['first_card'] = _notApplying;
    removed['focus'] = _notApplying;
    line['below'] = _notApplying;
    returned['playback_gets'] = _notApplying;
    returned['focus'] = _notApplying;
    drop['playback_gets'] = _notApplying;
  }

  /// The form factor the shell is laid out for: a TV; a desktop on macOS; or a
  /// phone. Any other fails, naming it: the round runs on the TV emulator, the
  /// phone emulator and macOS (Ruling 3H-18), and `expectPreviewApp` has
  /// refused Windows and Linux.
  _Target _target() {
    final form = FormFactor.of(tester.element(find.byType(AppShell)));
    if (form.isTv) return _Target.tv;
    if (Platform.isMacOS && form.device == DeviceClass.desktop) {
      return _Target.macos;
    }
    if (form.device == DeviceClass.phone) return _Target.phone;
    fail(
      "the synced row's device suite drives a TV, a phone or macOS (Ruling "
      '3H-18), and this is a ${form.device.name} on '
      '${Platform.operatingSystem}',
    );
  }

  /// A TV's steps are TV-low's (Ruling 3H-17): lever 1, by which Home builds
  /// nothing that lies wholly past the view, holds on a TV of the low RAM
  /// class alone (Ruling 3H-21). Checked before the start's install, by the
  /// device's facts, as Home's screen reads them.
  void _expectTvLow() {
    final facts = container.read(deviceFactsProvider);
    expect(
      (facts.isTv, facts.ramClass),
      (true, RamClass.low),
      reason:
          "a TV's steps are TV-low's, a TV of the low RAM class (Rulings "
          '3H-17 and 3H-21), and this one is of the ${facts.ramClass.name} '
          'class, ${facts.totalRamMb} MB: run on the TV emulator at 1080p',
    );
  }

  /// Reads the needles the end's scans look for, once signed in: Ruling
  /// 3H-9's four, the token in the steps' store, which the app reads as its
  /// own, the client id the app sends, `Bearer ` and the playback list's
  /// path, `/sync/playback`, each with its role. The token and the client id
  /// are made-up values; all four are kept to be compared as truth values.
  /// `Bearer ` and the path are generic, strings the app's own helpers may
  /// hold in their compiled code (Ruling 3H-47).
  void _readNeedles() {
    final store = container.read(secureStoreProvider);
    expect(
      store,
      isA<MemorySecureStore>(),
      reason: "the app's secure store is the steps' own, in memory",
    );
    final token =
        (store as MemorySecureStore).entries[SecureKeys.traktAccessToken];
    final clientId = container.read(traktClientIdProvider);
    expect(
      token != null && token.isNotEmpty && clientId.trim().isNotEmpty,
      isTrue,
      reason: "signed in: the store holds a token, and the app a client id",
    );
    _needles = List.unmodifiable(<_Needle>[
      (value: token!, role: 'the token', generic: false),
      (value: clientId, role: 'the client id', generic: false),
      (value: 'Bearer ', role: 'a bearer', generic: true),
      (
        value: '/sync/playback',
        role: "the playback list's path",
        generic: true,
      ),
    ]);
  }

  // -- The start --------------------------------------------------------------

  /// Two rows written through the history store, as Home's screen suite
  /// writes its rows: a play of the package's `Home 1.1`, stamped with its
  /// package name, and the shared film's a second older, its TMDB id the
  /// first entry's, each with no poster. Then Continue watching, listened to
  /// while it is waited for, lists both, the package's title first.
  Future<void> _history() async {
    final history = container.read(historyStoreProvider);
    final [title, film] = _historyKeys(steps);
    final now = DateTime.now().millisecondsSinceEpoch;
    await history.saveProgress(
      HistoryEntry(
        titleUrl: title,
        title: 'Home 1.1',
        posterUrl: '',
        contentType: 'movie',
        provider: _package,
        positionMs: 600000,
        durationMs: 6000000,
        updatedAtMs: now,
      ),
    );
    await history.saveProgress(
      HistoryEntry(
        titleUrl: film,
        title: _sharedFilmName,
        posterUrl: '',
        contentType: 'movie',
        provider: 'Unknown',
        tmdbId: _sharedFilm,
        source: 'tmdb',
        positionMs: 600000,
        durationMs: 6000000,
        updatedAtMs: now - 1000,
      ),
    );
    final list = container.listen(continueWatchingProvider, (_, _) {});
    try {
      await until(
        () => (list.read().value?.length ?? 0) >= 2,
        "Continue watching's two rows",
      );
      expect(
        [for (final item in list.read().value!) item.target],
        <TitleTarget>[
          ProviderTitle(
            ExtensionIds.skyStream(_package),
            title,
            name: 'Home 1.1',
          ),
          const TmdbTitle(TmdbKind.movie, _sharedFilm, name: _sharedFilmName),
        ],
        reason:
            "Continue watching lists the two rows newest first: the package's "
            'title, then the shared film',
      );
    } finally {
      list.close();
    }
  }

  /// A TV's focus on the rail's Home item before Home loads, as a cold start
  /// leaves it and as Home's screen suite parks it: Back from Home's page
  /// moves it there when it is elsewhere, the TV ladder's first rung. Back is
  /// never pressed with focus on the rail: on the default tab it would leave
  /// the app.
  Future<void> _parkOnRail() async {
    await dwell(const Duration(milliseconds: 500));
    if (!onRail()) await press(tester, 'B');
    await focusOn(
      'rail.home',
      "Back from Home's page moves focus to the rail's Home item, the TV "
          "ladder's first rung, where a cold start's shell parks it while Home "
          'loads',
    );
  }

  /// Waits for Home's rows, its pill and its hero's art mounted; on a TV, then
  /// for first focus on the hero's art (Ruling 3E-14). Off a TV nothing takes
  /// focus at rest.
  Future<void> _firstFocus(_Target target) async {
    await until(
      () =>
          findStop(_pill).evaluate().isNotEmpty &&
          findStop(_art).evaluate().isNotEmpty,
      "Home's rows, its pill and its hero's art mounted",
    );
    if (target != _Target.tv) {
      await dwell(const Duration(seconds: 1));
      return;
    }
    await settle(() => focusedStopId() == _art, const Duration(seconds: 15));
    expect(
      focusedStopId(),
      _art,
      reason:
          "a TV's first focus over Home's rows is the hero's art, from the "
          'rail where the shell parked it (Rulings 3E-14 and 3E-37(a))',
    );
  }

  /// The row once it lands while Home shows its rows, on every target (Ruling
  /// 3H-17; M20): its cards, newest paused first; the feed's titles it leaves
  /// out, against the list [shown] the wait gave; and the entries no title
  /// holds. On a TV, focus still on the hero's art, and neither the row nor a
  /// provider rail built, past the view (Ruling 3H-21).
  Future<void> _rowShown(SyncedShown shown, _Target target) async {
    await until(() => _row().isNotEmpty, "Home's synced row over its rows");
    final row = _row();
    final rowTitles = {for (final item in row) titleKeyOf(item.target)};
    final leftOut = [
      for (final item in shown.items)
        if (!rowTitles.contains(titleKeyOf(item.target)))
          titleKeyOf(item.target),
    ];
    final noCard = [
      for (final id in _servedIds)
        if (!shown.items.any((item) => item.playbackIds.contains(id))) id,
    ];
    line['cards'] = row.length;
    line['left_out'] = leftOut.length;
    line['no_card'] = noCard.length;
    expect(
      [for (final item in row) (item.target.kind, item.target.id)],
      _rowTargets,
      reason:
          "Home's synced row holds 6 cards, newest paused first, series "
          "1001's two episodes one card (Ruling 3H-17)",
    );
    expect(
      row[_removedAt].playbackIds,
      _twoPaused,
      reason:
          'series 1001 holds its two playback ids, newest first (Ruling '
          '3H-5)',
    );
    expect(
      leftOut,
      [tmdbTitleKey(TmdbKind.movie, _sharedFilm)],
      reason:
          'the row leaves out the title Continue watching shows, the shared '
          'film, and no other (M20; Ruling 3H-10)',
    );
    expect(
      noCard,
      [_noTitle],
      reason:
          'the entry with no TMDB title, the film with no id, has no card, '
          'and every other has (M20)',
    );
    if (target != _Target.tv) return;
    await settle(() => _builtRails().isEmpty, const Duration(seconds: 5));
    line['rails_built'] = _builtRails().length;
    expect(
      focusedStopId(),
      _art,
      reason: "once the row lands, focus is still on the hero's art",
    );
    expect(
      line['rails_built'],
      0,
      reason:
          'on TV-low the provider rails lie wholly past the view, under the '
          'hero, Continue watching and the synced row, and Home builds none '
          'of them (lever 1, Ruling 3H-21): built ${_builtRails()}',
    );
    expect(
      findStop(_firstCard).evaluate(),
      isEmpty,
      reason:
          "nor the synced row, under the hero's card and Continue watching "
          '(plan 3S, decision 6)',
    );
  }

  // -- A TV -------------------------------------------------------------------

  /// A TV's steps, by the D-pad (Ruling 3H-17), from the hero's art.
  Future<void> _tv() async {
    await move(
      'D',
      'home-continue.0',
      "Down from the hero, its one stop, reaches Continue watching's first "
          'card',
    );
    await press(tester, 'D');
    await settle(
      () => focusedStopId() == _firstCard,
      const Duration(seconds: 10),
    );
    line['first_card'] = focusedStopId();
    expect(
      line['first_card'],
      _firstCard,
      reason:
          'Down from Continue watching enters the synced row, row 2, on its '
          'first card (Rulings 3H-10 and 3H-13)',
    );
    await _pageHeld();
    _expectInViewBelowContinue();
    for (var i = 1; i <= _removedAt; i++) {
      await move(
        'R',
        '$_syncedPrefix$i',
        "Right moves along the synced row's cards one at a time",
      );
    }
    final now = await _tvRemove();
    await _tvBelow(now);
    await _tvReturn(now);
    await _tvDrop();
  }

  /// The synced row's first card, with focus, built in view below Continue
  /// watching's: inside the page's view, its top below the bottom of
  /// Continue watching's first card.
  void _expectInViewBelowContinue() {
    final view = tester.getRect(pageScrollable);
    final card = tester.getRect(findStop(_firstCard));
    final watching = tester.getRect(findStop('home-continue.0'));
    expect(
      card.top >= view.top - _offsetSlack &&
          card.bottom <= view.bottom + _offsetSlack,
      isTrue,
      reason:
          "the synced row's first card is built in view: the card $card, "
          "the page's view $view",
    );
    expect(
      card.top >= watching.bottom - _offsetSlack,
      isTrue,
      reason:
          'the synced row lies below Continue watching: its first card '
          "$card, Continue watching's $watching",
    );
  }

  /// OK held on series 1001's card opens its menu as a side panel; Remove
  /// from Trakt asks first, Cancel focused (M23); Right and OK remove it.
  /// Then one DELETE per playback id of the title, newest first, each
  /// bearing the stand-in's token, compared as a truth value (Ruling 3H-40);
  /// the card gone; and focus on the card now at its place (M10, TVN-41).
  /// Gives the item of that card, film 9's.
  Future<SyncedItem> _tvRemove() async {
    final before = _row();
    final gone = before[_removedAt];
    final next = before[_removedAt + 1];
    final panel = find.byType(NfTvPanelSurface);
    await hold(
      tester,
      'O',
      repeats: 1,
      initialDelay: const Duration(milliseconds: 400),
    );
    await settle(() => opened(panel), const Duration(seconds: 15));
    expect(
      _menuRowsIn(panel),
      [_l10n.viewDetailsAction, _l10n.removeFromTraktAction],
      reason:
          "OK held on a TV opens the card's menu as a side panel: View "
          'details, then Remove from Trakt (Ruling 3H-11)',
    );
    await focusOn('menu.0', 'the panel opens on its first row');
    await move(
      'D',
      _menuStopOf(panel, _l10n.removeFromTraktAction),
      'Down in the panel reaches Remove from Trakt',
    );
    await press(tester, 'O');
    final alert = find.byType(NfDialogSurface);
    await settle(
      () => panel.evaluate().isEmpty && opened(alert),
      const Duration(seconds: 15),
    );
    expect(
      find.text(_l10n.removeFromTraktTitle(gone.title)),
      findsOneWidget,
      reason: "Remove from Trakt asks first: 'Remove <title> from Trakt?'",
    );
    await focusOn(
      'confirm.cancel',
      "Remove's confirm opens with Cancel focused, a destructive alert's "
          '(M23)',
    );
    await move('R', 'confirm.ok', 'Right in the confirm reaches Remove');
    final asked = synced.deletes.length;
    await press(tester, 'O');
    // Recorded before the waits and again after them, so that a wait that
    // runs out still leaves the DELETEs that went out on the line.
    removed['deletes'] = synced.deletes.length - asked;
    try {
      await until(() => alert.evaluate().isEmpty, 'the confirm to close');
      await until(
        () => !_row().any((item) => _sameTitle(item, gone)),
        "the removed title gone from Home's row",
      );
    } finally {
      removed['deletes'] = synced.deletes.length - asked;
    }
    await settle(() => focusedStopId() == _place, const Duration(seconds: 10));
    final deletes = synced.deletes.sublist(asked);
    removed['deletes'] = deletes.length;
    removed['focus'] = focusedStopId();
    expect(
      [for (final delete in deletes) delete.id],
      gone.playbackIds,
      reason:
          'the remove sends one DELETE per playback id of the title, newest '
          'first (Ruling 3H-7)',
    );
    expect(
      deletes.every((delete) => delete.bearsToken),
      isTrue,
      reason: "each DELETE bore the stand-in's token, as a bearer",
    );
    expect(
      _cardShown(gone.title),
      isFalse,
      reason: "the removed title's card is gone from the row",
    );
    expect(
      removed['focus'],
      _place,
      reason:
          'focus is on the card now at its place, the kit recovery (M10, '
          'TVN-41)',
    );
    expect(
      _cardTitle(_place),
      next.title,
      reason: 'the card now at that place is the one that came after it',
    );
    return next;
  }

  /// Down from the synced row reaches the first provider row's first card,
  /// that row on the browse keyline (Ruling 3H-13); Up returns to the synced
  /// row on [now]'s card, the card it left.
  Future<void> _tvBelow(SyncedItem now) async {
    await press(tester, 'D');
    await settle(
      () => focusedStopId() == _firstRowCard,
      const Duration(seconds: 10),
    );
    line['below'] = focusedStopId();
    expect(
      line['below'],
      _firstRowCard,
      reason:
          "Down from the synced row reaches the first provider row's first "
          'card',
    );
    await _pageHeld();
    final (:pixels, :keyline) = _keylineOf(_firstRow);
    expect(
      pixels,
      moreOrLessEquals(keyline, epsilon: _offsetSlack),
      reason:
          "the first provider row lies on the browse keyline, its slot's top "
          "48 dp into the page's view (Ruling 3H-13): the page at $pixels, "
          'the keyline at $keyline',
    );
    await move(
      'U',
      _place,
      'Up from the first provider row returns to the synced row on the card '
          'it left',
    );
    expect(
      _cardTitle(_place),
      now.title,
      reason: 'that card is still the one now at the removed card\'s place',
    );
  }

  /// A switch to Search and back through the rail, from [now]'s card: Trakt
  /// is asked nothing, the feed's last sync under its floor (Ruling 3H-6),
  /// and focus comes back to that card's title (Ruling 3H-13).
  Future<void> _tvReturn(SyncedItem now) async {
    final asked = synced.playbackRequests;
    await _tvToSearch();
    await tvBackHome();
    await settle(() => focusedStopId() == _place, const Duration(seconds: 15));
    returned['focus'] = focusedStopId();
    // The quiet period and a margin: a sync waits for 2 s of quiet, then
    // queues behind any other idle task (`_returnDwell`).
    await dwell(_returnDwell);
    returned['playback_gets'] = synced.playbackRequests - asked;
    expect(
      returned['focus'],
      _place,
      reason: 'a tab return brings the synced card back with focus',
    );
    expect(
      _cardTitle(_place),
      now.title,
      reason: "the card focus came back to is the remembered title's",
    );
    expect(
      returned['playback_gets'],
      0,
      reason:
          'a tab return asks Trakt for nothing: its last sync is under the '
          "feed's floor (Ruling 3H-6)",
    );
  }

  /// A critical warning while Search shows drops Home's feed and the synced
  /// feed at once, Home being hidden; then Home comes back fresh, focus on
  /// the hero's art and the page at its top (Rulings 3E-5 and 3E-55), and the
  /// synced row back once its sync lands, Trakt asked once more (Ruling
  /// 3H-6). Home's feed is heard through a weak listener, which neither
  /// builds it nor keeps it listened to; the synced feed only through
  /// `untilShown`.
  Future<void> _tvDrop() async {
    await _tvToSearch();
    await snapshotSaved();
    final asked = synced.playbackRequests;
    final heard = <HomeFeedState>[];
    final weak = container.listen<HomeFeedState>(
      homeFeedProvider,
      (_, next) => heard.add(next),
      weak: true,
    );
    try {
      container
          .read(memoryPressureBusProvider)
          .emit(MemoryPressureLevel.critical, source: 'synced row suite');
      await settle(
        () => heard.contains(const HomeFeedDropped()),
        const Duration(seconds: 10),
      );
      expect(
        heard,
        contains(const HomeFeedDropped()),
        reason:
            'a critical warning while another tab shows drops the feed at '
            'once (Ruling 3D-16)',
      );
      await tvBackHome();
      await until(
        () => heard.any(_liveLoaded),
        "Home's feed loaded live again after the drop",
        within: const Duration(seconds: 60),
      );
    } finally {
      weak.close();
    }
    await settle(() => focusedStopId() == _art, const Duration(seconds: 15));
    expect(
      focusedStopId(),
      _art,
      reason:
          "after the drop Home comes back fresh, focus on the hero's art "
          '(Rulings 3E-5 and 3E-55)',
    );
    expect(
      pageOffset(),
      moreOrLessEquals(0, epsilon: _offsetSlack),
      reason: 'after the drop the page is at its top (Ruling 3E-5)',
    );
    // The synced feed, dropped, is built again by Home's controller, and its
    // first sync lands the row. Recorded before the wait and again after it,
    // so that a sync that never lands still leaves the GETs that went out on
    // the line.
    drop['playback_gets'] = synced.playbackRequests - asked;
    try {
      await synced.untilShown(container);
    } finally {
      drop['playback_gets'] = synced.playbackRequests - asked;
    }
    await until(() => _row().isNotEmpty, "the synced row back on Home's page");
    await dwell(_quiet);
    drop['playback_gets'] = synced.playbackRequests - asked;
    expect(
      drop['playback_gets'],
      1,
      reason:
          'after the drop the synced feed, built again, asks Trakt once '
          '(Ruling 3H-6)',
    );
  }

  /// From Home's page to Search through the rail: Back to the rail's Home
  /// item, Up to Search, the rail's first item, and OK. Search shows, its
  /// field given focus, and Home is released with its tab.
  Future<void> _tvToSearch() async {
    await move(
      'B',
      'rail.home',
      "Back from Home's page moves focus to the rail's Home item",
    );
    await move('U', 'rail.search', 'Up on the rail reaches Search, its first');
    await press(tester, 'O');
    await until(
      () =>
          find.byType(HomeScreen).evaluate().isEmpty &&
          focusedStopId() == _searchField,
      'Search, its field with focus, and Home released with its tab',
    );
  }

  // -- A phone ----------------------------------------------------------------

  /// A phone's steps, by touch (Ruling 3H-17), on a phone held upright, which
  /// [run] checked before the start's install: a long press on the row's
  /// first card opens its menu as a sheet; Remove from Trakt asks its
  /// confirm, which Cancel closes, nothing removed; a tap on the card opens
  /// its title page, a `TmdbTitle`'s, without auto-play, which Back closes.
  ///
  /// While the long press's touch is held, from before the menu's push to
  /// after the lift, a device's live binding passes device-path pointer
  /// events on to the app (Ruling 3H-51), for the cancel the root
  /// navigator's push sends the touch, which a person's own touch gets: the
  /// cancel frees the card's recognizers. Otherwise the live binding keeps
  /// it from the app yet drops the touch's hit-test record, so not even the
  /// lift reaches the recognizers: they stay bound to the gone touch, and
  /// the later tap is swallowed.
  Future<void> _phone() async {
    final item = _row().first;
    final card = findStop(_firstCard);
    await _reveal(card);

    // A touch held as long as the person's own Touch and hold delay asks,
    // which the kit's long press follows (`InputModality.longPressTimeout`,
    // Android's setting), and 300 ms more.
    //
    // While it is held, a live binding, as a device's is, passes device-path
    // pointer events on to the app (`shouldPropagateDevicePointerEvents`;
    // Ruling 3H-51). The one that counts is the navigator's cancel. The menu
    // is a route, pushed while the finger is down, and the root navigator's
    // push cancels the pointers that are down
    // (`NavigatorState._cancelActivePointers`), from a microtask, outside the
    // test's own dispatch. A person's own touch gets that cancel. Passed on,
    // it reaches the card's recognizers and frees them, its long press and
    // its ink well's tap, for the later tap. Without the pass-on, the live
    // binding takes the cancel for a device's event and keeps it from the
    // app: the long press stays bound to the gone touch and the ink well's
    // tap defunct, and the later tap on the card is swallowed. Either way the
    // cancel drops the touch's hit-test record, so `touch.up()` then reaches
    // nothing, as a person's lift after the cancel reaches nothing. The
    // pass-on must therefore span the menu's push, not the lift alone.
    // Another binding, as the host's, hands the cancel to the app. For the
    // hold alone, never suite-wide: on macOS a pass-on would let the host's
    // real mouse reach the app. The binding's own value comes back in the
    // `finally`, whatever fails in between.
    final sheet = find.byType(NfSheetSurface);
    final holdFor = InputModality.of(tester.element(card)).longPressTimeout;
    final binding = tester.binding;
    final live = binding is LiveTestWidgetsFlutterBinding;
    final own = binding.shouldPropagateDevicePointerEvents;
    if (live) binding.shouldPropagateDevicePointerEvents = true;
    try {
      final touch = await tester.startGesture(tester.getCenter(card));
      await tester.pump(holdFor + const Duration(milliseconds: 300));
      await touch.up();
      await tester.pump();
    } finally {
      if (live) binding.shouldPropagateDevicePointerEvents = own;
    }
    await settle(() => opened(sheet), const Duration(seconds: 15));
    expect(
      _menuRowsIn(sheet),
      [_l10n.viewDetailsAction, _l10n.removeFromTraktAction],
      reason:
          "a long press on a synced card opens its menu, a phone's sheet: "
          'View details, then Remove from Trakt (Ruling 3H-11)',
    );

    // Remove from Trakt asks first; Cancel removes nothing.
    await tapStop(_menuStopOf(sheet, _l10n.removeFromTraktAction));
    final alert = find.byType(NfDialogSurface);
    await settle(
      () => sheet.evaluate().isEmpty && opened(alert),
      const Duration(seconds: 15),
    );
    expect(
      find.text(_l10n.removeFromTraktTitle(item.title)),
      findsOneWidget,
      reason: "Remove from Trakt asks first: 'Remove <title> from Trakt?'",
    );
    await tapStop('confirm.cancel');
    await until(
      () => alert.evaluate().isEmpty,
      'the confirm to close on Cancel',
    );
    await dwell(_quiet);
    removed['deletes'] = synced.deletes.length;
    expect(removed['deletes'], 0, reason: 'Cancel sends no DELETE');
    expect(
      _row().length,
      _rowTargets.length,
      reason: 'Cancel removes nothing: the row keeps every card',
    );

    // A tap opens the card's title page, without auto-play; Back closes it.
    await tapStop(_firstCard);
    final title = find.byType(TitleScreen);
    await settle(() => opened(title), const Duration(seconds: 15));
    final shown = title.evaluate().isEmpty
        ? null
        : tester.widget<TitleScreen>(title).target;
    expect(
      shown is TmdbTitle
          ? (shown.kind, shown.id)
          : 'no TMDB title: ${shown.runtimeType}',
      (item.target.kind, item.target.id),
      reason:
          "a tap on a synced card opens its title page, its TmdbTitle's "
          '(Ruling 3H-8)',
    );
    // Auto-play rides the page's route, in the marker the navigator pushes
    // it with (`AppNavigator.openTitle`), never in its target.
    expect(
      GoRouterState.of(tester.element(title)).extra,
      isA<TitlePushed>().having(
        (pushed) => pushed.autoPlay,
        'autoPlay',
        isFalse,
      ),
      reason:
          'a tap on a synced card opens its title page without auto-play: '
          "the page's route carries the pushed title's marker, its "
          'autoPlay false (Ruling 3H-8)',
    );
    await press(tester, 'B');
    await until(
      () =>
          title.evaluate().isEmpty &&
          find.byType(HomeScreen).evaluate().isNotEmpty,
      'the title page to close on Back, Home shown again',
    );
  }

  // -- macOS ------------------------------------------------------------------

  /// macOS's steps, by the pointer and keys, at the app's default window
  /// (Ruling 3H-17): a hover over the row's first card shows its ⋯; a right
  /// click opens its menu at the pointer; Delete in the menu asks Remove's
  /// confirm, and Esc cancels it, nothing removed.
  Future<void> _macos() async {
    final item = _row().first;
    final card = findStop(_firstCard);
    await _reveal(card);
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    try {
      // A hover shows the card's ⋯.
      await mouse.addPointer(location: Offset.zero);
      final at = tester.getCenter(card);
      await mouse.moveTo(at);
      await settle(() => moreOn(card), const Duration(seconds: 5));
      expect(
        moreOn(card),
        isTrue,
        reason:
            'a hover over a synced card shows its ⋯, More options (Ruling '
            '3H-11)',
      );

      // A right click opens its menu at the pointer.
      await mouse.down(at);
      await mouse.up();
      final menu = find.byType(NfPopoverSurface);
      await settle(() => opened(menu), const Duration(seconds: 15));
      expect(
        menu,
        findsOneWidget,
        reason: 'a right click on a synced card opens its menu (Ruling 3H-11)',
      );
      final box = tester.getRect(menu);
      expect(
        cornerGap(box, at),
        lessThan(2),
        reason:
            "a right click opens the card's menu at the pointer, a corner of "
            'it there (showNfPopover): the pointer at $at, the menu $box',
      );
      expect(_menuRowsIn(menu), [
        _l10n.viewDetailsAction,
        _l10n.removeFromTraktAction,
      ], reason: 'the menu holds View details, then Remove from Trakt');

      // Delete in the menu asks Remove's confirm; Esc cancels it.
      await focusOn(
        'menu.0',
        'the menu opens with its first row, View details, focused',
      );
      await tester.sendKeyEvent(
        LogicalKeyboardKey.delete,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.delete,
      );
      await tester.pump();
      final alert = find.byType(NfDialogSurface);
      await settle(
        () => menu.evaluate().isEmpty && opened(alert),
        const Duration(seconds: 15),
      );
      expect(
        find.text(_l10n.removeFromTraktTitle(item.title)),
        findsOneWidget,
        reason:
            "Delete in the menu picks Remove from Trakt, which asks first "
            '(R3-35)',
      );
      await tester.sendKeyEvent(
        LogicalKeyboardKey.escape,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.escape,
      );
      await tester.pump();
      await until(
        () => alert.evaluate().isEmpty,
        'the confirm to close on Esc',
      );
      await dwell(_quiet);
      removed['deletes'] = synced.deletes.length;
      expect(removed['deletes'], 0, reason: 'Esc cancels: no DELETE is sent');
      expect(
        _row().length,
        _rowTargets.length,
        reason: 'Esc removes nothing: the row keeps every card',
      );
    } finally {
      await mouse.removePointer();
    }
  }

  // -- The end ----------------------------------------------------------------

  /// No file under the app's support folder holds any of the four needles,
  /// the stand-in's token, its client id, `Bearer ` and the path
  /// `/sync/playback`, nor does any preference's raw value, every name of
  /// `PrefKeys.all` and of `SecureKeys.all` read with `peekRaw`, as Ruling
  /// 3H-9 reads them (M3, N3).
  ///
  /// The token and the client id are sought in every file. The generic
  /// needles, `Bearer ` and the path, are sought in every file but an
  /// executable's or a library's, told by its first bytes (`isExecutable`;
  /// Ruling 3H-47), as the app's TorrServer helper is: the files so left out
  /// are printed first, on the `SYNCED-NEEDLES` line, by their paths under
  /// the support folder. Preferences are no files, and are read for all four.
  /// A failure names each file with the needles it holds, by role, and each
  /// preference, never a value.
  void _secretsKept() {
    final support = container.read(appSupportDirectoryProvider);
    print(
      'SYNCED-NEEDLES ${jsonEncode({'skipped': executablesUnder(support)})}',
    );
    final roles = <String, List<String>>{};
    for (final needle in _needles) {
      for (final file in filesHolding(
        support,
        needle.value,
        skipExecutables: needle.generic,
      )) {
        (roles[file] ??= <String>[]).add(needle.role);
      }
    }
    expect(
      {for (final file in roles.keys.toList()..sort()) file: roles[file]!},
      isEmpty,
      reason:
          "no file under the app's support folder holds the stand-in's "
          "token, its client id, a bearer or the playback list's path "
          "(Ruling 3H-9's four needles; the last two sought in no executable "
          'or library, Ruling 3H-47): these do, each with the needles it '
          'holds',
    );
    final preferences = container.read(preferencesProvider);
    final holding = [
      for (final name in [
        for (final key in PrefKeys.all) key.name,
        ...SecureKeys.all,
      ])
        if (preferences.peekRaw(name) case final raw?
            when _needles.any((needle) => '$raw'.contains(needle.value)))
          name,
    ];
    expect(
      holding,
      isEmpty,
      reason:
          "no preference's raw value holds the stand-in's token, its client "
          "id, a bearer or the playback list's path (Ruling 3H-9's four "
          'needles), every name of PrefKeys.all and SecureKeys.all read with '
          'peekRaw (M3, N3): these do',
    );
  }

  // -- Driving ----------------------------------------------------------------

  /// Brings [finder]'s one widget, on Home's page, to the middle of the page
  /// by the page's own scroll: the page jumps on 300 dp at a time until the
  /// lazy list has built it, then centres it (`Scrollable.ensureVisible`).
  Future<void> _reveal(Finder finder) async {
    final page = tester.state<ScrollableState>(pageScrollable).position;
    while (finder.evaluate().isEmpty && page.pixels < page.maxScrollExtent) {
      page.jumpTo(math.min(page.pixels + 300, page.maxScrollExtent));
      await tester.pump(_step);
    }
    expect(
      finder,
      findsOneWidget,
      reason: 'built once Home has scrolled to it',
    );
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await _pageHeld();
  }

  // -- Reading ----------------------------------------------------------------

  /// Home's synced row as Home's state holds it, the cards its view draws
  /// (`HomeViewState.synced`). Read only while Home shows, whose controller
  /// it is: with Home gone the read would build a controller of the suite's
  /// own, which would listen to the feed and make a hidden Home read as
  /// shown (Ruling 3H-6).
  List<SyncedItem> _row() {
    if (find.byType(HomeScreen).evaluate().isEmpty) {
      throw TestFailure("Home's synced row was to be read with Home gone");
    }
    return container.read(homeControllerProvider).synced;
  }

  /// The provider rails Home's page has built, by their rows' indexes, as
  /// Home's screen tests count them: lever 1 on TV-low builds none that lies
  /// wholly past the view (Ruling 3H-21).
  List<int> _builtRails() => [
    for (final rail in tester.widgetList<NfRail>(
      find.byWidgetPredicate(
        (widget) => widget is NfRail && widget.id.startsWith('home-row.'),
        skipOffstage: false,
      ),
    ))
      int.parse(rail.id.substring('home-row.'.length)),
  ]..sort();

  /// The title on the synced card whose stop is [stopId], or null when no
  /// such card is built.
  String? _cardTitle(String stopId) {
    final found = find
        .byWidgetPredicate(
          (widget) => widget is NfPosterCard && widget.stopId == stopId,
        )
        .evaluate();
    return found.isEmpty ? null : (found.first.widget as NfPosterCard).title;
  }

  /// Whether a card of the synced row shows [title].
  bool _cardShown(String title) => find
      .byWidgetPredicate(
        (widget) =>
            widget is NfPosterCard &&
            (widget.stopId?.startsWith(_syncedPrefix) ?? false) &&
            widget.title == title,
        skipOffstage: false,
      )
      .evaluate()
      .isNotEmpty;

  /// The labels of the rows of the menu in [surface], in order.
  List<String> _menuRowsIn(Finder surface) => [
    for (final row in tester.widgetList<NfMenuRow>(
      find.descendant(of: surface, matching: find.byType(NfMenuRow)),
    ))
      row.label,
  ];

  /// The stop of the row of the menu in [surface] that says [label].
  String _menuStopOf(Finder surface, String label) {
    final stops = [
      for (final row in tester.widgetList<NfMenuRow>(
        find.descendant(of: surface, matching: find.byType(NfMenuRow)),
      ))
        if (row.label == label) row.stopId,
    ];
    expect(stops, hasLength(1), reason: 'the menu has one row $label');
    final stop = stops.single;
    if (stop == null) fail('the row $label of the menu has no stop');
    return stop;
  }

  /// Home's page's offset once it has held still for 400 ms: a scroll the
  /// steps' last move may still animate.
  Future<double> _pageHeld() async {
    final clock = Stopwatch()..start();
    final still = Stopwatch()..start();
    var last = pageOffset();
    while (still.elapsed < const Duration(milliseconds: 400)) {
      if (clock.elapsed >= const Duration(seconds: 10)) {
        throw TestFailure(
          "Timed out after 10 s waiting for Home's page to hold still: "
          '$last.',
        );
      }
      await tester.pump(_step);
      final now = pageOffset();
      if (now != last) {
        last = now;
        still.reset();
      }
    }
    return last;
  }

  /// The page's offset, and the offset that puts the top of the slot of the
  /// rail [railId], its row gap and its rail, on the browse keyline: where a
  /// TV's band reveal puts a row past the first (Ruling 3H-13). It is the
  /// viewport's own maths, as the focus engine places a band
  /// (`ScrollReveal`): the slot is the outermost box between the rail and
  /// the page's list, and the offset is clamped to the page's extents.
  ({double pixels, double keyline}) _keylineOf(String railId) {
    var slot = tester.renderObject<RenderBox>(
      find.byWidgetPredicate(
        (widget) => widget is NfRail && widget.id == railId,
      ),
    );
    for (var at = slot.parent; at is RenderBox; at = at.parent) {
      slot = at;
    }
    final position = tester.state<ScrollableState>(pageScrollable).position;
    final lead = RenderAbstractViewport.of(slot)
        .getOffsetToReveal(slot, 0, axis: position.axis)
        .offset;
    return (
      pixels: position.pixels,
      keyline: clampDouble(
        lead - _keyline,
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  // -- Waiting ----------------------------------------------------------------
}

/// Whether [a] and [b] are cards of one title, by their TMDB kind and id.
bool _sameTitle(SyncedItem a, SyncedItem b) =>
    a.target.kind == b.target.kind && a.target.id == b.target.id;

/// The history keys of the two rows the start writes (`_Run._history`): a
/// play of the package's `Home 1.1`, at its title's address on the package's
/// site, and the shared film's, `tmdb:movie:7`.
List<String> _historyKeys(HomeSteps steps) => [
  'http://${steps.plainOrigins.single}/title/home/1/1',
  tmdbTitleKey(TmdbKind.movie, _sharedFilm),
];

/// Takes the two rows the start wrote back off the app of [container],
/// whatever the run found: the round drives other suites on this install
/// after this one, and a Continue watching rail left on it would move Home's
/// rows down under them. With no app started, or no servers, nothing was
/// written.
///
/// Each removal is bounded at 10 s and never throws, since the suite calls it
/// in its `finally`, where a throw would hide the run's own failure: one that
/// fails is printed as a `PERF_HOME` line, HomeSteps' clean-up lines, by its
/// type alone, never the key, which holds an address.
Future<void> _removeHistory(
  ProviderContainer? container,
  HomeSteps? steps,
) async {
  if (container == null || steps == null) return;
  for (final key in _historyKeys(steps)) {
    try {
      await container
          .read(historyStoreProvider)
          .remove(key)
          .timeout(const Duration(seconds: 10));
    } on Object catch (error) {
      print(
        'PERF_HOME could not remove a history row it wrote '
        '(${error.runtimeType})',
      );
    }
  }
}

/// Whether [state] is Home's feed loaded live: every one of the home's
/// sections landed live.
bool _liveLoaded(HomeFeedState state) =>
    state is HomeFeedShown &&
    state.phase == HomeFeedPhase.loaded &&
    state.sections.length == _sections &&
    state.sections.every((section) => section.live);

/// Starts the real app through bootstrap(), as Home's screen suite does, its
/// root mounted again with CloudStream's catalog reaching [plainOrigins] over
/// http ([plainCatalogFetcher]) and with [overrides], `SyncedSteps`' own
/// ([withRootOverrides]); waits for the shell and the first idle, and gives
/// the app's provider container, the shell's.
Future<ProviderContainer> _startApp(
  WidgetTester tester,
  Set<String> plainOrigins,
  List<Override> overrides,
) async {
  unawaited(
    bootstrap(
      BootstrapDeps(
        run: (root) =>
            // The root is bootstrap()'s ProviderScope, mounted again with the
            // plain fetcher and the steps' overrides: a ProviderScope at the
            // root still.
            // ignore: riverpod_lint/missing_provider_scope
            runApp(
              withRootOverrides(root, [
                plainCatalogFetcher(plainOrigins),
                ...overrides,
              ]),
            ),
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
