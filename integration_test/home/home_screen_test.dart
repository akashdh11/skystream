/// Home's screen on a device (plan 3E, Task 3E-12; Rulings 3E-23 and 3E-25):
/// `HOME-SCREEN`, the real app's Home driven as a person drives it, by the
/// D-pad on a TV, by touch on a phone and a tablet, and by the pointer and keys
/// on macOS.
///
/// The real app starts through `bootstrap()`, as plan 3D's Home suite starts
/// it (`integration_test/home/home_data_test.dart`), so it runs on the app's
/// own data: its support folder, its database and its preferences. Every site
/// is the suite's own process's, on the device's loopback, and every package,
/// title and address is made up.
///
/// **Before anything** it fails at once, writing nothing, unless it runs as
/// the preview app (`expectPreviewApp`, by the app's own id: the production
/// app's data is never touched); and once the app is up, unless the extension
/// state is fresh (`expectFreshExtensionState`), as the core loop checks it.
///
/// **The start,** on a fresh install:
/// 1. **The servers:** `HomeSteps` (Task 3E-10b) serves one synthetic
///    SkyStream package, `dev.skystream.test.synthetic00`, whose home is
///    `Section 1` to `Section 6` of 20 titles, `Home <s>.<i>`, each with a
///    poster and a banner from 7 backdrops, on servers of its own.
/// 2. **The app:** `bootstrap()`'s root mounted again with CloudStream's
///    catalog reaching the package's site over http (`withRootOverrides`,
///    `plainCatalogFetcher(plainOrigins)`); the shell and the first idle
///    waited for.
/// 3. **The rows:** the package installed through SkyStream's catalog; two
///    rows written through the history store (`historyStoreProvider`), as
///    3D's suite writes its rows: a play of the package's `Home 1.1`, stamped
///    with its package name, and a TMDB film's, `tmdb:movie:1`, source `tmdb`,
///    a second older, each with no poster; Continue watching lists both, the
///    package's title first.
/// 4. **On a TV,** focus on the rail's Home item, Back from the page taking it
///    there when it is not (the TV ladder's first rung): where the shell parks
///    it while Home loads with no stop at a cold start, and from where Home's
///    own entry takes it once the rows land (Rulings 3E-14 and 3E-37(a)).
///    Back is never pressed with focus on the rail, where it would leave the
///    app.
/// 5. **The feed:** the package's provider chosen for Home, as the picker
///    chooses it, and the feed loaded with its six sections live.
///
/// **Then, by form factor** (Ruling 3E-23), each step an `expect` with its
/// reason, the first that fails ending the run:
/// - **A TV, by the D-pad:**
///   1. first focus on the hero's art, once the rows show;
///   2. Right pages the hero to its next slide, the art keeping focus;
///   3. Up reaches the pill; OK opens the provider picker as a side panel;
///      Back closes it, focus back on the pill; Left is Refresh, and OK there
///      asks the site for the home again under the rows; Right is the pill;
///   4. Down enters the hero's art (Ruling 3E-43(b)), its one stop (plan 3S,
///      decision 6), then Continue watching's first card, then the first
///      provider row's;
///   5. Right along the row's 20 cards to its end tile; OK opens its View
///      all, whose grid shows the section's 20 titles; Back returns to the
///      tile;
///   6. a switch to Search and back, through the rail: Back to the rail's
///      Home item, Up to Search and OK; Back to the rail again, Down to Home
///      and OK. The tile has focus again, the page's and the row's offsets
///      are kept, and the site received no request for the home;
///   7. Search again, and there a critical warning on the app's memory
///      pressure bus (`memoryPressureBusProvider`), which drops the feed at
///      once, Home being hidden; then Home, through the rail: the feed shows
///      the snapshot's six rows, none live, then loads them live, and focus
///      is on the hero's art, the page at its top: a fresh Home (Rulings 3E-5
///      and 3E-55).
/// - **A phone, by touch,** held upright, which it checks once the app is
///   up, before the start's install, failing by name when the phone is held
///   sideways (Ruling 3E-65, m3; Ruling 3E-67, N3):
///   1. a tap on the pill opens the picker as a sheet, which Back closes;
///   2. a long press on the first provider row's first card, held as long as
///      the device's Touch and hold delay asks, opens its menu, a sheet with
///      View details first, which Back closes;
///   3. a tap on the row's heading opens its grid page, the section's
///      20 titles, which Back closes;
///   4. Home dragged to its top, the bottom pill at full size; a pull down
///      there asks the site for the home again under the rows; then dragged
///      down: the pill shrinks (HOME-28);
///   5. a tap on Search, then on Home: the page's offset is kept, and the
///      site received no request for the home.
/// - **A tablet, by touch** (plan 3I, 3I-11): the phone's steps, held either
///   way, with the picker a dialog and the card's menu a popover, and without
///   the bottom pill's shrink, since a tablet has none.
/// - **macOS, by the pointer and keys,** at the app's default window, 1,280 ×
///   720 (`lib/app/desktop/desktop_window.dart`), a large one:
///   1. the hero shows its desktop queue and its pause toggle (R3-17);
///   2. a hover over the first provider row's first card shows its ⋯;
///   3. a right click on the card opens its menu at the pointer, a popover
///      with a corner there;
///   4. Enter in the menu is View details: the menu closes and the card's
///      title page opens; Back closes it.
///
/// A card the steps press is first brought into view, centred on the page, by
/// the page's own scroll. Every wait is bounded and names what it waited for,
/// with where focus stands. A step that waits for focus, a mount or an
/// overlay looks again every 100 ms, pumping, up to its bound, so none races
/// the frame that mounts what it waits for (Ruling 3E-57(c)).
///
/// **The requests for the home** are counted at the synthetic site, by its
/// server's own record of every request (`HomeSteps.homeRequests`): before
/// the tab return, and once it has ended and 3 s more have passed. Home's feed
/// is kept and under 30 minutes old, so a return asks for nothing (Rulings
/// 3D-16 and 3E-5). A View all asks for nothing either: its page 0 is the
/// rail's seed (Ruling 3E-16).
///
/// It prints one line, pass or fail, each figure recorded the moment it is
/// measured. A figure is null while its step was not reached, and the string
/// `"na"` when its target has no step for it, so a null always reads as a
/// step not reached (Ruling 3E-65, m1):
///
/// ```
/// HOME-SCREEN {"target":…,"first_focus":…,"return":{"requests":…,"focus":…,"offset_kept":…},"drop":{"restored":…},"view_all":{"items":…}}
/// ```
///
/// - `target`: `tv`, `phone`, `tablet` or `macos`.
/// - `first_focus`: on a TV, the stop that had focus once Home showed its
///   rows, judged against the hero's art. `"na"` off a TV, where nothing
///   takes focus at rest.
/// - `return`: the tab return's requests for the home at the site; on a TV,
///   the stop with focus after it, judged against the row's end tile, `"na"`
///   by touch, where nothing takes focus at rest; and whether the offsets
///   were kept, within 0.5 dp: a TV's page and row, else the page. All three
///   `"na"` on macOS, which makes no tab return.
/// - `drop`: on a TV, how many rows the feed's first showing after the drop
///   held: the snapshot's. `"na"` elsewhere.
/// - `view_all`: how many titles the View all's grid shows, on a TV and by
///   touch. `"na"` on macOS.
///
/// **The end,** in a `finally`, after the line, whatever the run found: the
/// two history rows the start wrote removed (Ruling 3E-64(b), I2), so the
/// perf suites the round drives on this install after it show no Continue
/// watching rail; the package taken off the app and Home's choice cleared
/// (`HomeSteps.remove`, M12); and both servers closed.
///
/// **It stays out of CI's smoke step,** as plan 3D's Home suites do: it needs
/// a fresh install of the preview app and the app's own data, and the smoke
/// legs share one install (Ruling 3D-21; `.github/workflows/ci.yml` leaves
/// `integration_test/home/*` out).
///
/// **Running it,** as the exit's round runs it (Ruling 3E-25): one target at a
/// time, each on a fresh install of the preview app, each line under the
/// controller's watchdog (`guarded PLATFORM LOG DEADLINE_S 240 …`, sourced
/// from `.superpowers/sdd/3d-home-data/guard-lib.sh`, `macos` or `android`).
/// Every server is in the suite's own process, so nothing is served from the
/// Mac:
///
/// ```
/// D='--flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true'
/// ```
///
/// - **macOS** (`-d macos`), under the preview-data guard: before the run, the
///   preview's support folder,
///   `~/Library/Application Support/dev.akash.skystream.preview`, is moved
///   aside, and its preferences, which live in its user defaults, are
///   exported (`defaults export dev.akash.skystream.preview FILE`, when
///   `defaults read` finds the domain) and deleted. After the run, the run's
///   folder and defaults are deleted and the owner's put back, then
///   `build/macos` is removed. The window opens at the app's default size.
///   The suite keeps the display awake while it runs ([keepAwake]):
///
///   ```
///   flutter test integration_test/home/home_screen_test.dart -d macos $D
///   ```
///
/// - **The TV emulator** (`Television_4K`, `-d SERIAL`), at 1080p
///   through `tool/perf/at_1080p.sh`, with `--no-uninstall`, the preview app
///   uninstalled before the run and after it:
///
///   ```
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/home/home_screen_test.dart -d SERIAL --no-uninstall $D
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   ```
///
/// - **The phone emulator, or the tablet's** (`-d SERIAL`, the TV's stopped),
///   the same without the wrapper; an iPhone's or an iPad's simulator needs
///   neither `adb` line:
///
///   ```
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   flutter test integration_test/home/home_screen_test.dart -d SERIAL --no-uninstall $D
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   ```
///
/// On macOS, Reduce Motion and a screen reader hide the hero's pause toggle,
/// so the macOS steps fail first, saying so, when either is on.
/// `SKYSTREAM_NO_BACKGROUND_UPDATES` keeps the app's own update pass away from
/// the package.
///
/// **Opt-in steps for the device round** (Task 3F-18; Rulings 3F-95 and
/// 3F-96), as Explore's screen suite has them
/// (`integration_test/explore/explore_screen_test.dart`): each driven by one of
/// the round's scripts, under `.superpowers/sdd/3f-explore/`, and run only in a
/// build that passes its define. A run takes one at most: the start, then that
/// step alone, in place of the form factor's steps, the line above null where
/// the step measures nothing. Both defines at once, or one on a form it isn't
/// for, fail the run as it starts, naming them:
///
/// | Define | Runs on | Script |
/// |---|---|---|
/// | `--dart-define=HOME_SCREEN_COVERED_DROP=true` | a TV, a phone held upright | `device/covered-drop.sh` |
/// | `--dart-define=HOME_SCREEN_CAPTURE=true` | a TV, left to right | `device/capture.sh` |
///
/// Each stage prints one line of counts, stop ids, offsets and flags alone,
/// then holds the screen for the round's screenshot and what the round does
/// next, 6 s in the covered drop and 3 s in the capture
/// (`integration_test/support/round_steps.dart`, shared with Explore's suite).
///
/// - **The covered drop** (Rulings 3F-82 and 3F-85): the hero paged on, a
///   card's title page over Home, the one cover it takes (Ruling 3F-96), and
///   the round's trim, a critical memory warning, under it. On a TV the card is
///   row 2's card 4, `home-row.1.3`; on a phone row 1's first, `home-row.0.0`,
///   the page scrolled down to it. The site serves no title of the home's, so
///   the title page says its load failed, and covers Home all the same. The
///   suite waits up to 120 s for the drop, and 30 s for each turn of the
///   phone. `requests` counts the site's for the home alone, never Trakt's
///   (Ruling 3F-96):
///
///   | Line | What the suite has checked | What the round does at it |
///   |---|---|---|
///   | `HOME-SCREEN {"covered":"ready","focus":…,"cover":"title","requests":…}` | the title page is on top, its load ended, and the feed is heard from here; `requests` is the count so far | a screenshot; on a TV, `dumpsys meminfo`; then `am send-trim-memory dev.akash.skystream.preview RUNNING_CRITICAL`, again every 0.5 s while it is refused, never once it is taken |
///   | `HOME-SCREEN {"covered":"dropped","cover":"title","requests":0}` | the feed dropped, and 3 s on the title page is still on top, Home built afresh under it, and nothing asked: no live load heard since the drop, and no request | on a TV, `dumpsys meminfo` and a screenshot; on a phone, a screenshot, then the phone turned on its side (`user_rotation 1`) |
///   | `HOME-SCREEN {"covered":"turned","requests":0}` | on a phone, on its side: the title page still on top, and nothing asked | a screenshot, then the phone turned upright (`user_rotation 0`) |
///   | `HOME-SCREEN {"covered":"upright","requests":0}` | on a phone, upright again: the same | a screenshot |
///   | `HOME-SCREEN {"covered":"back","focus":…,"offset":…,"requests":…}` | nothing asked up to the suite's own Back; then Home at its top, as Back first shows it, the hero on its first slide, and at rest (`offset`), its feed loaded live again, asked afresh; on a TV alone `focus`, on `home-hero.art`; `requests` counts from Back | on a TV, `dumpsys meminfo` and a screenshot; on a phone, a screenshot |
///   | `HOME-SCREEN {"covered":"return","focus":…,"offset_kept":true,"rail_kept":true,"requests":0}` | after a walk to row 2's card 7, then Search and back, on a phone another 300 dp, then Library and back: the page's offset kept and nothing asked, no state of the feed heard and no request; on a TV alone `focus`, on `home-row.1.6`, and `rail_kept`, row 2's offset | a screenshot |
///
/// - **The capture** (Rulings 3F-79 and 3C-37), focus on the first provider
///   row's first card and the page at rest, each place in dp from the left
///   edge. The round takes a screenshot at each line, and the suite checks the
///   line's figures after its hold, so the screenshot shows a stage that fails
///   too:
///
///   | Line | What the suite checks |
///   |---|---|
///   | `HOME-SCREEN {"capture":"rows","dir":"ltr","title_start":…,"card_start":…,"pill_end":…}` | the row's title and its first card each start at 88, the card clear of the rail's pill |
///   | `HOME-SCREEN {"capture":"scrolled","rail_offset":…,"card0_start":…,"card0_built":true}` | Right along the row until it scrolls: its first card, still built, starts under the pill |
///   | `HOME-SCREEN {"capture":"hero","focus":…,"ring_start":…,"pill_end":…}` | Up from the row to the hero's art, `home-hero.art`: its focus ring, drawn 5 dp outside the hero's card, which starts at 88, starts at 83, clear of the pill |
///
/// Each step mirrors these host cases, under `test/features/home/`:
///
/// | Step | Host case |
/// |---|---|
/// | The covered drop, on a TV | "TV: focus on a card, its title page opened, a critical warning, then Back: Home fresh on the hero's art at its top, the hero on its first slide; a walk and a tab return then keep the card and the place" (`home_return_test.dart:3732`) |
/// | The covered drop, on a phone | "phone: a title page over Home, a critical warning, then Back: Home fresh at its top, the hero on its first slide; a scroll and a tab return then keep the place" (`home_return_test.dart:3666`) |
/// | The capture | "on a TV inside the shell's chrome, each row's first card and title sit on the page's line, as the skeleton's row does, in both directions" (`home_rails_test.dart:1431`) |
// The printed line is the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        InputModality,
        NfDialogSurface,
        NfHero,
        NfHeroQueue,
        NfPopoverSurface,
        NfPosterGrid,
        NfRail,
        NfSheetSurface,
        NfTvPanelSurface,
        WindowClass,
        reduceMotionOf;
import 'package:sky_core/sky_core.dart'
    show MemoryPressureLevel, ProviderTitle, TitleTarget, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show ExtensionIds, HistoryEntry;
import 'package:sky_test/sky_test.dart' show findStop, focusedStopId, press;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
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
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/features/library/library.dart' show LibraryScreen;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../perf/support/home_steps.dart' show HomeSteps;
import '../support/device_steps.dart' show holdTouch, keepAwake, pumpUntil;
import '../support/plain_app.dart'
    show
        expectFreshExtensionState,
        expectPreviewApp,
        plainCatalogFetcher,
        withRootOverrides;
import '../support/round_steps.dart' show CoveredDrop, TvCapture, expectOptIn;
import '../support/suite_steps.dart' show cornerGap, HomeSuiteSteps, SuiteSteps;

/// What `HomeSteps` serves here (Ruling 3E-23): a home of 6 sections of 20
/// titles, `Section 1` on, each title with a poster and a banner, from 7
/// backdrops. With no section called Trending, the hero shows `Section 1`'s
/// first 7 titles.
const _sections = 6, _items = 20, _backdrops = 7;

/// `HomeSteps`' one package, the first of its batch
/// (`SyntheticSkyStream.packages`), which its history row is stamped with.
const _package = 'dev.skystream.test.synthetic00';

/// The hero's art, Home's first focus over its rows on a TV, and the
/// provider pill with Refresh beside it (`home_hero.dart`, `home_header.dart`).
const _art = 'home-hero.art';
const _pill = 'home-pill';
const _refresh = 'home-refresh';
const _search = 'home-search';

/// The first provider row's first card and its end, by its id `home-row.0`
/// (`home_rails.dart`; the kit's `NfRail`): the end tile on a TV, the
/// row's heading elsewhere.
const _card = 'home-row.0.0';
const _endTile = 'home-row.0.end';
const _heading = 'home-row.0.viewAll';

/// Search's field, which its screen gives first focus (`search_screen.dart`):
/// the stop that says Search shows.
const _searchField = 'search-field';

/// How long a wait looks before it looks again.
const _step = Duration(milliseconds: 100);

/// How long a step that must ask for no home waits once it has ended before
/// the site's count is read: a fetch Home's return started, a microtask on
/// (Ruling 3D-16), reaches the site well within it.
const _quiet = Duration(seconds: 3);

/// The offsets kept are the same within this, in dp.
const _offsetSlack = 0.5;

/// What the line gives a figure its target has no step for (Ruling 3E-65,
/// m1): never null, which is a step not reached.
const _notApplying = 'na';

/// The opt-in steps for the device round (the header's part of that name),
/// each off unless the build passes its define: a run takes one, the start
/// then that step, in the flow's place.
const _coveredDrop = bool.fromEnvironment('HOME_SCREEN_COVERED_DROP');
const _capture = bool.fromEnvironment('HOME_SCREEN_CAPTURE');

/// Where the focus ring of a TV's hero starts, in dp: 5 outside its card, which
/// starts on the content's line, at 88 (plan 3S, decision 6).
const _heroRingStart = 83.0;

/// The form factors the suite drives, by the name its line gives each.
enum _Target { tv, phone, tablet, macos }

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    "Home's screen: a home of 6 sections of 20 driven by a TV's D-pad, a "
    "phone's and a tablet's touch and macOS's pointer and keys, its picker, a "
    "card's menu, "
    'a View all, a tab return that asks for nothing, and on a TV a drop that '
    'brings Home back fresh',
    (tester) async {
      // The HOME-SCREEN line's figures, in its order: null for a step not
      // reached, "na" for one its target has no step for (_markNotApplying).
      final returned = <String, Object?>{
        'requests': null,
        'focus': null,
        'offset_kept': null,
      };
      final drop = <String, Object?>{'restored': null};
      final viewAll = <String, Object?>{'items': null};
      final line = <String, Object?>{
        'target': null,
        'first_focus': null,
        'return': returned,
        'drop': drop,
        'view_all': viewAll,
      };
      // bootstrap()'s error capture replaces both, and the binding checks
      // them as the test body ends, before any tear-down: they are put back
      // first.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      HomeSteps? steps;
      ProviderContainer? app;
      keepAwake();
      try {
        // Before the app's own data is opened: the preview app's alone, never
        // the production app's.
        await expectPreviewApp();
        final served = steps = await HomeSteps.serve(
          sections: _sections,
          items: _items,
          backdrops: _backdrops,
        );
        final container = app = await _startApp(tester, served.plainOrigins);
        await expectFreshExtensionState(container);
        await _Run(
          tester,
          container,
          served,
          line: line,
          returned: returned,
          drop: drop,
          viewAll: viewAll,
        ).run();
      } finally {
        print('HOME-SCREEN ${jsonEncode(line)}');
        // None throws: what could not be taken back or stopped is printed.
        await _removeHistory(app, steps);
        await steps?.remove();
        await steps?.close();
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// The run's steps, over the app's container and `HomeSteps`' package. Each
/// records its figures in the line's maps the moment it measures them.
final class _Run with SuiteSteps, HomeSuiteSteps {
  _Run(
    this.tester,
    this.container,
    this.steps, {
    required this.line,
    required this.returned,
    required this.drop,
    required this.viewAll,
  });

  @override
  final WidgetTester tester;
  @override
  final ProviderContainer container;
  final HomeSteps steps;

  /// The HOME-SCREEN line, and its `return`, `drop` and `view_all`.
  final Map<String, Object?> line;
  final Map<String, Object?> returned;
  final Map<String, Object?> drop;
  final Map<String, Object?> viewAll;

  /// The chosen provider's id in the Home-providers view, once chosen.
  @override
  late final String providerId;

  /// The start's last steps, then the form factor's, or in their place the
  /// opt-in step the build's define asks for.
  Future<void> run() async {
    final target = _target();
    line['target'] = target.name;
    _markNotApplying(target);
    expectOptIn(
      'HOME_SCREEN',
      coveredDrop: _coveredDrop,
      capture: _capture,
      form: target.name,
    );
    if (target == _Target.phone) expectUpright();
    await steps.install(container);
    await _history();
    if (target == _Target.tv) await _parkOnRail();
    providerId = (await steps.choose()).id;
    await steps.untilLoaded();
    await _firstFocus(target);
    if (_coveredDrop) {
      if (target == _Target.tv) {
        await _tvCoveredDrop();
      } else {
        await _phoneCoveredDrop();
      }
    } else if (_capture) {
      await _tvCapture();
    } else {
      switch (target) {
        case _Target.tv:
          await _tv();
        case _Target.phone || _Target.tablet:
          await _touch();
        case _Target.macos:
          await _macos();
      }
    }
  }

  /// Writes "na" for each figure of the line that [target] has no step for
  /// (Ruling 3E-65, m1), so a null always reads as a step not reached: off a
  /// TV nothing takes focus at rest, so neither focus figure applies; the
  /// drop is a TV's step; and macOS returns to no tab and opens no View all.
  void _markNotApplying(_Target target) {
    if (target == _Target.tv) return;
    line['first_focus'] = _notApplying;
    returned['focus'] = _notApplying;
    drop['restored'] = _notApplying;
    if (target != _Target.macos) return;
    returned['requests'] = _notApplying;
    returned['offset_kept'] = _notApplying;
    viewAll['items'] = _notApplying;
  }

  /// The form factor the shell is laid out for: a TV; a desktop on macOS; a
  /// phone; or a tablet. Any other fails, naming it: the round runs on the TV,
  /// phone and tablet emulators, the simulators and macOS (Ruling 3E-25; plan
  /// 3I, 3I-11), and `expectPreviewApp` has refused Windows and Linux.
  _Target _target() {
    final form = FormFactor.of(tester.element(find.byType(AppShell)));
    if (form.isTv) return _Target.tv;
    if (Platform.isMacOS && form.device == DeviceClass.desktop) {
      return _Target.macos;
    }
    if (form.device == DeviceClass.phone) return _Target.phone;
    if (form.device == DeviceClass.tablet) return _Target.tablet;
    fail(
      "Home's device suite drives a TV, a phone, a tablet or macOS (Ruling "
      '3E-25), and this is a ${form.device.name} on '
      '${Platform.operatingSystem}',
    );
  }

  // -- The start --------------------------------------------------------------

  /// Two rows written through the history store, as plan 3D's suite writes its
  /// rows (`home_data_test.dart`): a play of the package's `Home 1.1`, stamped
  /// with its package name, and a TMDB film's a second older, each with no
  /// poster, so its card shows the kit's placeholder with its title. Then
  /// Continue watching, listened to while it is waited for, lists both, the
  /// package's title first, before Home loads: its rail is there as the rows
  /// first show, and moves nothing down after.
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
        title: 'Synthetic TMDB Film',
        posterUrl: '',
        contentType: 'movie',
        provider: 'Unknown',
        tmdbId: 1,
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
          const TmdbTitle(TmdbKind.movie, 1, name: 'Synthetic TMDB Film'),
        ],
        reason:
            "Continue watching lists the two rows newest first: the package's "
            'title, then the TMDB film',
      );
    } finally {
      list.close();
    }
  }

  /// A TV's focus on the rail's Home item before Home loads, as a cold start
  /// leaves it: the shell parks it there while Home loads with no stop, and
  /// Home's entry takes it to the hero's art once the rows land (Rulings
  /// 3E-14 and 3E-37(a)). After the install's states, focus is wherever they
  /// left it; Back from Home's page moves it to the rail's item, the TV
  /// ladder's first rung (`ShellBackController`). Back is never pressed with
  /// focus on the rail: on the default tab it would leave the app.
  Future<void> _parkOnRail() async {
    // The install's states have come and gone: focus settles where they left
    // it.
    await dwell(const Duration(milliseconds: 500));
    if (!onRail()) await press(tester, 'B');
    await focusOn(
      'rail.home',
      "Back from Home's page moves focus to the rail's Home item, the TV "
          "ladder's first rung, where a cold start's shell parks it while Home "
          'loads',
    );
  }

  /// First focus once Home shows its rows, recorded and judged on a TV: the
  /// hero's art (Ruling 3E-14). Off a TV nothing takes focus at rest, so the
  /// figure is "na" there ([_markNotApplying]), and the step waits for the
  /// rows alone. A SkyStream home lands whole, before the frame that mounts
  /// the rows, so the art is waited for first, and then focus.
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
    line['first_focus'] = focusedStopId();
    expect(
      line['first_focus'],
      _art,
      reason:
          "a TV's first focus over Home's rows is the hero's art, from the "
          'rail where the shell parked it (Rulings 3E-14 and 3E-37(a))',
    );
  }

  // -- A TV -------------------------------------------------------------------

  /// A TV's steps, by the D-pad (Ruling 3E-23).
  Future<void> _tv() async {
    await _pages();
    await move('U', _pill, 'Up on the art reaches the pill (TVN-12, R3-10)');
    await _tvPicker();
    await move('L', _search, 'Left from the pill reaches Search');
    await move('L', _refresh, 'and once more Refresh');
    await _asksAgain(() => press(tester, 'O'), 'OK on Refresh');
    await move('R', _search, 'Right from Refresh is Search again');
    await move('R', _pill, 'and after it the pill');
    await move(
      'D',
      _art,
      "Down from the pill enters the hero's art (Ruling 3E-43(b))",
    );
    await move(
      'D',
      'home-continue.0',
      "Down from the hero, its one stop, reaches Continue watching's first "
          'card',
    );
    await move(
      'D',
      _card,
      "Down from Continue watching reaches the first provider row's first "
          'card',
    );
    for (var i = 1; i < _items; i++) {
      await move(
        'R',
        'home-row.0.$i',
        "Right moves along the row's cards one at a time",
      );
    }
    await move(
      'R',
      _endTile,
      "Right past the row's last card reaches its end tile (TVN-10)",
    );
    await press(tester, 'O');
    await _viewAllShows();
    await press(tester, 'B');
    await _gridCloses();
    await focusOn(_endTile, 'Back from the View all returns to its end tile');
    await _tvReturn();
    await _tvDrop();
  }

  /// Right on the hero's art pages to its next slide, which its content shows
  /// at once, and the art keeps focus (Ruling 3C-7).
  Future<void> _pages() async {
    final slides = [
      for (final slide in tester.widget<NfHero>(find.byType(NfHero)).slides)
        slide.title,
    ];
    final shown = _shownTitle();
    final at = shown == null ? -1 : slides.indexOf(shown);
    expect(
      at,
      inInclusiveRange(0, slides.length - 2),
      reason: 'the hero shows a slide with one after it: $shown of $slides',
    );
    await press(tester, 'R');
    await settle(() => _shownTitle() != shown, const Duration(seconds: 5));
    expect(
      _shownTitle(),
      slides[at + 1],
      reason: "Right on the hero's art pages to the next slide (Ruling 3C-7)",
    );
    expect(focusedStopId(), _art, reason: 'the art keeps focus as it pages');
  }

  /// OK on the pill opens the provider picker as a TV's side panel, and Back
  /// closes it, giving focus back to the pill (Ruling 3E-12).
  Future<void> _tvPicker() async {
    await press(tester, 'O');
    final panel = find.byType(NfTvPanelSurface);
    await settle(() => opened(panel), const Duration(seconds: 15));
    expect(
      find.descendant(of: panel, matching: findStop('home-picker.none')),
      findsOneWidget,
      reason:
          "OK on the pill opens the provider picker as a TV's side panel "
          '(Ruling 3E-12)',
    );
    await press(tester, 'B');
    await until(() => panel.evaluate().isEmpty, 'the panel to close on Back');
    await focusOn(_pill, 'Back closes the picker, focus back on the pill');
  }

  /// [ask], a person's own refresh, has the site asked for the home again, and
  /// the feed loaded live again, Home's rows there all the while (plan 3S,
  /// decision 14). [what] names it.
  Future<void> _asksAgain(Future<void> Function() ask, String what) async {
    final asked = steps.homeRequests;
    final heard = <HomeFeedState>[];
    final weak = container.listen<HomeFeedState>(
      homeFeedProvider,
      (_, next) => heard.add(next),
      weak: true,
    );
    try {
      await ask();
      await until(
        () => steps.homeRequests > asked && heard.any(_liveLoaded),
        '$what to have the home asked for again and loaded',
        within: const Duration(seconds: 60),
      );
      expect(
        heard,
        everyElement(
          isA<HomeFeedShown>().having(
            (state) => state.sections.length,
            'its rows',
            _sections,
          ),
        ),
        reason: "$what keeps Home's rows on screen while it loads",
      );
    } finally {
      weak.close();
    }
  }

  /// A finger's pull from the page's middle, six tenths of its height long: on
  /// iOS the page follows a pull past its top about half the way, and the
  /// spinner arms once the page is a sixth of its height down.
  Future<void> _pullDown() => tester.timedDrag(
    pageScrollable,
    Offset(0, tester.getSize(pageScrollable).height * 0.6),
    const Duration(milliseconds: 600),
  );

  /// A switch to Search and back through the rail, from the row's end tile:
  /// the tile has focus again, the page's and the row's offsets are kept, and
  /// the site received no request for the home (Ruling 3E-5).
  Future<void> _tvReturn() async {
    final before = await _offsets(row: true);
    final asked = steps.homeRequests;
    await _tvToSearch();
    await tvBackHome();
    await settle(
      () => focusedStopId() == _endTile,
      const Duration(seconds: 15),
    );
    returned['focus'] = focusedStopId();
    await dwell(_quiet);
    returned['requests'] = steps.homeRequests - asked;
    final after = await _offsets(row: true);
    returned['offset_kept'] = _same(before, after);
    expect(
      returned['focus'],
      _endTile,
      reason: "a tab return brings the row's end tile back with focus",
    );
    expect(
      returned['offset_kept'],
      isTrue,
      reason:
          "a tab return keeps the page's and the row's offsets: $before, then "
          '$after',
    );
    expect(
      returned['requests'],
      0,
      reason:
          "a tab return asks for no home: the feed is kept and under 30 "
          'minutes old (Rulings 3D-16 and 3E-5)',
    );
  }

  /// A critical warning while Search shows drops the feed at once, Home being
  /// hidden; then Home comes back fresh: the snapshot's rows, none live, then
  /// live, and focus on the hero's art, the page at its top (Rulings 3E-5 and
  /// 3E-55). The feed is heard through a weak listener, which neither builds
  /// it nor keeps it listened to, so Home stays hidden to it.
  Future<void> _tvDrop() async {
    await _tvToSearch();
    await snapshotSaved();
    final heard = <HomeFeedState>[];
    final weak = container.listen<HomeFeedState>(
      homeFeedProvider,
      (_, next) => heard.add(next),
      weak: true,
    );
    try {
      container
          .read(memoryPressureBusProvider)
          .emit(MemoryPressureLevel.critical, source: 'home screen suite');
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
      final shown = heard.skip(heard.indexOf(const HomeFeedDropped()) + 1);
      final restored = shown.whereType<HomeFeedShown>().firstWhere(
        (state) => state.sections.isNotEmpty,
        orElse: () => fail('the feed showed no rows after the drop: $heard'),
      );
      drop['restored'] = restored.sections.length;
      expect(
        [for (final section in restored.sections) section.live],
        List.filled(_sections, false),
        reason:
            "after the drop Home shows the snapshot's six rows first, none "
            'live, then live (Ruling 3E-5): $restored',
      );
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
    } finally {
      weak.close();
    }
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
    await move('U', 'rail.search', "Up on the rail reaches Search, its first");
    await press(tester, 'O');
    await until(
      () =>
          find.byType(HomeScreen).evaluate().isEmpty &&
          focusedStopId() == _searchField,
      "Search, its field with focus, and Home released with its tab",
    );
  }

  // -- A phone and a tablet ---------------------------------------------------

  /// A phone's and a tablet's steps, by touch (Ruling 3E-23), on a phone held
  /// upright, which [run] checked before the start's install
  /// ([expectUpright]), and on a tablet as it is held.
  Future<void> _touch() async {
    final phone = _target() == _Target.phone;

    // The pill opens the picker, a phone's sheet or a tablet's dialog.
    final picker = find.byType(phone ? NfSheetSurface : NfDialogSurface);
    await tapStop(_pill);
    await settle(() => opened(picker), const Duration(seconds: 15));
    expect(
      find.descendant(of: picker, matching: findStop('home-picker.none')),
      findsOneWidget,
      reason:
          "a tap on the pill opens the provider picker, a phone's sheet or a "
          "tablet's dialog (Ruling 3E-12)",
    );
    await press(tester, 'B');
    await until(() => picker.evaluate().isEmpty, 'the picker to close on Back');

    // A card's long press opens its menu: a touch held as long as the
    // person's own Touch and hold delay asks, which the kit's long press
    // follows (`InputModality.longPressTimeout`, Android's setting), and
    // 300 ms more, where flutter_test's own long press holds a fixed 600 ms.
    // holdTouch passes a device's pointer events on while it holds (Ruling
    // 3H-51), for the cancel the menu's push sends the touch.
    final card = findStop(_card);
    await _reveal(card);
    await holdTouch(
      tester,
      card,
      hold:
          InputModality.of(tester.element(card)).longPressTimeout +
          const Duration(milliseconds: 300),
    );
    final menu = find.byType(phone ? NfSheetSurface : NfPopoverSurface);
    await settle(() => opened(menu), const Duration(seconds: 15));
    expect(
      find.descendant(of: menu, matching: findStop('menu.0')),
      findsOneWidget,
      reason:
          "a long press on a card opens its menu, a phone's sheet or a "
          "tablet's popover, with View details first (Ruling 3E-11)",
    );
    await press(tester, 'B');
    await until(() => menu.evaluate().isEmpty, 'the menu to close on Back');

    // The row's heading opens the grid page.
    await tapStop(_heading);
    await _viewAllShows();
    await press(tester, 'B');
    await _gridCloses();

    // A scroll of Home shrinks a phone's bottom pill (HOME-28), from the top,
    // where it is at full size. Not by a drag: on iOS that would take the page
    // far past its top, and be a pull down of its own.
    tester.state<ScrollableState>(pageScrollable).position.jumpTo(0);
    await until(
      () =>
          pageOffset().abs() <= _offsetSlack &&
          !(phone && bottomPill().compact),
      "Home at its top, a phone's bottom pill at full size",
    );
    await _asksAgain(_pullDown, 'a pull down at the top');
    await tester.drag(pageScrollable, const Offset(0, -400));
    if (phone) {
      await settle(() => bottomPill().compact, const Duration(seconds: 5));
      expect(
        bottomPill().compact,
        isTrue,
        reason:
            'a scroll of Home down shrinks the bottom pill (HOME-28, R3-65)',
      );
    }

    // A tab return keeps the offset, and asks for no home.
    final before = await _offsets(row: false);
    final asked = steps.homeRequests;
    await tapStop('nav.search');
    await until(
      () =>
          find.byType(HomeScreen).evaluate().isEmpty &&
          findStop(_searchField).evaluate().isNotEmpty,
      'Search, and Home released with its tab',
    );
    await tapStop('nav.home');
    await until(
      () => find.byType(HomeScreen).evaluate().isNotEmpty,
      'Home shown again',
    );
    await dwell(_quiet);
    returned['requests'] = steps.homeRequests - asked;
    final after = await _offsets(row: false);
    returned['offset_kept'] = _same(before, after);
    expect(
      returned['offset_kept'],
      isTrue,
      reason: "a tab return keeps the page's offset: $before, then $after",
    );
    expect(
      returned['requests'],
      0,
      reason:
          "a tab return asks for no home: the feed is kept and under 30 "
          'minutes old (Rulings 3D-16 and 3E-5)',
    );
  }

  // -- macOS ------------------------------------------------------------------

  /// macOS's steps, by the pointer and keys, at the app's default window
  /// (Ruling 3E-23).
  Future<void> _macos() async {
    final shell = tester.element(find.byType(AppShell));
    final form = FormFactor.of(shell);
    expect(
      form.window,
      WindowClass.large,
      reason:
          "the app's default window, 1,280 × 720 (desktop_window.dart), is a "
          'large one: ${form.windowSize}',
    );
    expect(
      reduceMotionOf(shell),
      isFalse,
      reason:
          "Reduce Motion is on, which holds the hero still with no pause "
          "toggle (Ruling 3C-62): turn it off in macOS's Accessibility "
          'settings',
    );
    expect(
      MediaQuery.accessibleNavigationOf(shell),
      isFalse,
      reason:
          'a screen reader is on, which holds the hero still with no pause '
          'toggle (Ruling 3C-62): turn VoiceOver off',
    );

    // At a large window the hero shows its queue and its pause toggle.
    final queue = find.byType(NfHeroQueue);
    final toggle = findStop('home-hero.pause');
    await settle(
      () => queue.evaluate().isNotEmpty && toggle.evaluate().isNotEmpty,
      const Duration(seconds: 15),
    );
    expect(
      queue,
      findsOneWidget,
      reason: 'at a large window the hero shows its desktop queue (R3-17)',
    );
    expect(
      toggle,
      findsOneWidget,
      reason: 'at a large window the hero shows its pause toggle (R3-17)',
    );

    final card = findStop(_card);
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
            'a hover over a card shows its ⋯, More options (Ruling 3C-17, '
            'HOME-15)',
      );

      // A right click opens its menu at the pointer.
      await mouse.down(at);
      await mouse.up();
      final menu = find.byType(NfPopoverSurface);
      await settle(() => opened(menu), const Duration(seconds: 15));
      expect(
        menu,
        findsOneWidget,
        reason: "a right click on a card opens its menu (Ruling 3E-11)",
      );
      final box = tester.getRect(menu);
      expect(
        cornerGap(box, at),
        lessThan(2),
        reason:
            "a right click opens the card's menu at the pointer, a corner of "
            'it there (showNfPopover): the pointer at $at, the menu $box',
      );

      // Enter in the menu is View details.
      await focusOn(
        'menu.0',
        'the menu opens with its first row, View details, focused',
      );
      await tester.sendKeyEvent(
        LogicalKeyboardKey.enter,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.enter,
      );
      await tester.pump();
      final title = find.byType(TitleScreen);
      await settle(
        () => menu.evaluate().isEmpty && opened(title),
        const Duration(seconds: 15),
      );
      final shown = title.evaluate().isEmpty
          ? null
          : tester.widget<TitleScreen>(title).target;
      expect(
        shown is ProviderTitle &&
            shown.address ==
                'http://${steps.plainOrigins.single}/title/home/1/1',
        isTrue,
        reason:
            "Enter in a card's menu is View details, which opens the card's "
            'title, `Home 1.1` (Ruling 3E-11): $shown',
      );
      await press(tester, 'B');
      await until(
        () => title.evaluate().isEmpty,
        'the title page to close on Back',
      );
    } finally {
      await mouse.removePointer();
    }
  }

  // -- The device round's opt-in steps ----------------------------------------

  /// The covered drop over Home, its requests for the home counted. The feed
  /// has asked once its live load has begun: while it restores or waits, as it
  /// does under the cover, it shows the snapshot alone.
  late final _covered = CoveredDrop<HomeFeedState, HomeFeedDropped>(
    tester,
    container,
    homeFeedProvider,
    suite: 'HOME-SCREEN',
    screen: HomeScreen,
    hasAsked: (state) =>
        state is HomeFeedShown &&
        state.phase != HomeFeedPhase.restoring &&
        state.phase != HomeFeedPhase.waiting,
    requests: () => steps.homeRequests,
  );

  /// The covered drop on a TV (Rulings 3F-82 and 3F-95): the hero paged on,
  /// row 2's card 4 opens its title page, and the round's trim drops the feed
  /// under it. Back shows Home fresh, focus on the hero's art; then row 2's
  /// card 7 and both offsets are kept through Search and back. The site serves
  /// no title of the home's, so the title page says its load failed: it covers
  /// Home all the same.
  Future<void> _tvCoveredDrop() async {
    const card = 'home-row.1.6';
    await _pages();
    await _tvToRow(1, card: 3);
    await snapshotSaved();
    try {
      await press(tester, 'O');
      await _covered.ready(loaded: false);
      await _covered.dropped();
      await _covered.pressBack(() => press(tester, 'B'));
      final first = await _expectFresh();
      await focusOn(
        _art,
        "after the drop Home comes back fresh, focus on the hero's art "
        '(Rulings 3E-5 and 3E-55)',
      );
      await _covered.back(
        first: first,
        atRest: (await _offsets(row: false)).single,
        entry: _art,
      );

      await _tvToRow(1, card: 6);
      _covered.left(await _offsets(row: true, rail: 1));
      await _tvToSearch();
      await tvBackHome();
      await focusOn(card, 'a tab return brings the card back with focus');
      await dwell(_quiet);
      await _covered.returned(
        after: await _offsets(row: true, rail: 1),
        card: card,
      );
    } finally {
      _covered.close();
    }
  }

  /// The covered drop on a phone (Rulings 3F-82 and 3F-95): the hero paged on
  /// and the page dragged down, a card opens its title page, as on a TV, and
  /// under it the round drops the feed, then turns the phone on its side and
  /// upright again. Back shows Home fresh; then a dragged page's offset is kept
  /// through Library and back.
  Future<void> _phoneCoveredDrop() async {
    await tester.fling(findStop(_art), const Offset(-300, 0), 1500);
    await until(() {
      final shown = _shownTitle();
      return shown != null && shown != _firstTitle();
    }, "a fling on the hero's art to page it past its first slide");
    await tester.drag(pageScrollable, const Offset(0, -300));
    await _reveal(findStop(_card));
    expect(
      pageOffset(),
      greaterThan(_offsetSlack),
      reason: 'the title page covers Home scrolled past its top',
    );
    await snapshotSaved();
    await tapStop(_card);
    try {
      await _covered.ready(loaded: false);
      await _covered.dropped();
      await _covered.turned();
      await _covered.upright();
      await _covered.pressBack(() => press(tester, 'B'));
      final first = await _expectFresh();
      await _covered.back(
        first: first,
        atRest: (await _offsets(row: false)).single,
      );

      await tester.drag(pageScrollable, const Offset(0, -300));
      _covered.left(await _offsets(row: false));
      await tapStop('nav.library');
      await until(
        () =>
            find.byType(HomeScreen).evaluate().isEmpty &&
            find.byType(LibraryScreen).evaluate().isNotEmpty,
        'Library, and Home released with its tab',
      );
      await tapStop('nav.home');
      await until(
        () => find.byType(HomeScreen).evaluate().isNotEmpty,
        'Home shown again',
      );
      await dwell(_quiet);
      await _covered.returned(after: await _offsets(row: false));
    } finally {
      _covered.close();
    }
  }

  /// The capture on a TV (Rulings 3F-79 and 3F-95): the first provider row's
  /// title and its first card start on one line, clear of the rail's pill;
  /// along the row the card slides under the pill; and up on the hero's art its
  /// ring starts at [_heroRingStart], clear of the pill. The header's controls
  /// stand at its end (plan 3S, decision 9), so none is on that line.
  Future<void> _tvCapture() async {
    await _tvToRow(0);
    await _offsets(row: true);
    await dwell(_quiet);
    final capture = TvCapture(tester, suite: 'HOME-SCREEN', rail: 'home-row.0');
    await capture.rows();
    await capture.scrolled();
    await capture.hero(_art, ringAt: _heroRingStart);
  }

  /// From the hero's art, Down through Continue watching to the provider row
  /// [row]'s first card, then Right to its card [card].
  Future<void> _tvToRow(int row, {int card = 0}) async {
    for (final stop in [
      'home-continue.0',
      for (var i = 0; i <= row; i++) 'home-row.$i.0',
    ]) {
      await move('D', stop, 'Down the page reaches $stop');
    }
    for (var i = 1; i <= card; i++) {
      await move(
        'R',
        'home-row.$row.$i',
        "Right moves along the row's cards one at a time",
      );
    }
  }

  /// Home after the drop as Back first shows it, under the title page as it
  /// closes and well before the hero's next turn, 5 s on: the hero on its
  /// first slide. Then the title page closed, and Home's feed loaded live
  /// again, asked since Back (Ruling 3E-5). Gives the page's offset as Back
  /// first showed it.
  Future<double> _expectFresh() async {
    await until(
      () => _shownTitle() != null,
      "Home's hero to show again on Back",
    );
    final offset = pageOffset();
    expect(
      _shownTitle(),
      _firstTitle(),
      reason: 'after the drop the hero is on its first slide (Ruling 3F-82)',
    );
    await until(
      () =>
          find.byType(TitleScreen).evaluate().isEmpty &&
          _covered.sinceDrop.any(_liveLoaded),
      "the title page to close on Back, and Home's feed loaded live again",
      within: const Duration(seconds: 60),
    );
    expect(
      _covered.asked,
      greaterThan(0),
      reason: 'Back asks for the home afresh, which the drop forgot',
    );
    return offset;
  }

  // -- Shared steps -----------------------------------------------------------

  /// The View all's grid page, once it is on top and its grid shows: it shows
  /// the section's 20 titles, its page 0 the rail's seed (Ruling 3E-16).
  Future<void> _viewAllShows() async {
    final page = find.byType(GridPage);
    final grid = find.descendant(of: page, matching: find.byType(NfPosterGrid));
    await settle(
      () => opened(page) && grid.evaluate().isNotEmpty,
      const Duration(seconds: 30),
    );
    expect(
      grid,
      findsOneWidget,
      reason: "View all opens the section's grid page (Ruling 3E-16)",
    );
    final items = tester.widget<NfPosterGrid>(grid).itemCount;
    viewAll['items'] = items;
    expect(
      items,
      _items,
      reason:
          "the View all's grid shows the section's 20 titles, its page 0 the "
          "rail's seed (Ruling 3E-16)",
    );
  }

  /// Waits for the grid page to close on Back, Home shown again under it.
  Future<void> _gridCloses() => until(
    () =>
        find.byType(GridPage).evaluate().isEmpty &&
        find.byType(HomeScreen).evaluate().isNotEmpty,
    'the grid page to close on Back, Home shown again',
  );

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
    await _offsets(row: false);
  }

  // -- Reading ----------------------------------------------------------------

  /// The offset along the provider row [rail], the first unless given: the
  /// kit's `NfRail`, its row's own `Scrollable`.
  double _rowOffset([int rail = 0]) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) => widget is NfRail && widget.id == 'home-row.$rail',
              ),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position
      .pixels;

  /// Home's page's offset, with the provider row [rail]'s, the first unless
  /// given, when [row], once they have held still for 400 ms: each a scroll
  /// the steps' last move may still animate.
  Future<List<double>> _offsets({required bool row, int rail = 0}) async {
    List<double> read() => [pageOffset(), if (row) _rowOffset(rail)];
    final clock = Stopwatch()..start();
    final still = Stopwatch()..start();
    var last = read();
    while (still.elapsed < const Duration(milliseconds: 400)) {
      if (clock.elapsed >= const Duration(seconds: 10)) {
        throw TestFailure(
          "Timed out after 10 s waiting for Home's offsets to hold: $last.",
        );
      }
      await tester.pump(_step);
      final now = read();
      if (!listEquals(now, last)) {
        last = now;
        still.reset();
      }
    }
    return last;
  }

  /// The title the hero's content shows: its slide's, drawn in the title's
  /// box (the kit's `nf.hero.title`), since no synthetic slide has a logo.
  String? _shownTitle() {
    final found = find
        .descendant(
          of: find.byKey(const ValueKey<String>('nf.hero.title')),
          matching: find.byType(Text),
        )
        .evaluate();
    return found.isEmpty ? null : (found.first.widget as Text).data;
  }

  /// The title of the hero's first slide, which a fresh Home starts on.
  String _firstTitle() =>
      tester.widget<NfHero>(find.byType(NfHero)).slides.first.title;

  // -- Waiting ----------------------------------------------------------------
}

/// The history keys of the two rows the start writes (`_Run._history`): a
/// play of the package's `Home 1.1`, at its title's address on the package's
/// site, and a TMDB film's, `tmdb:movie:1`.
List<String> _historyKeys(HomeSteps steps) => [
  'http://${steps.plainOrigins.single}/title/home/1/1',
  'tmdb:movie:1',
];

/// Takes the two rows the start wrote back off the app of [container]
/// (Ruling 3E-64(b), the final review's I2), whatever the run found: the
/// exit's round drives the perf suites on this install after the suite, and
/// a Continue watching rail left on it would move Home's first provider row
/// down under them. With no app started, or no servers, nothing was written.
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

/// Whether the offsets [after] are [before]'s, each within the slack.
bool _same(List<double> before, List<double> after) =>
    before.length == after.length &&
    [
      for (var i = 0; i < before.length; i++)
        (after[i] - before[i]).abs() <= _offsetSlack,
    ].every((same) => same);

/// Starts the real app through bootstrap(), as plan 3D's Home suite does, its
/// root mounted again with CloudStream's catalog reaching [plainOrigins] over
/// http ([withRootOverrides], [plainCatalogFetcher]), waits for the shell and
/// the first idle, and gives the app's provider container, the shell's.
Future<ProviderContainer> _startApp(
  WidgetTester tester,
  Set<String> plainOrigins,
) async {
  unawaited(
    bootstrap(
      BootstrapDeps(
        run: (root) =>
            // The root is bootstrap()'s ProviderScope, mounted again with the
            // plain fetcher: a ProviderScope at the root still.
            // ignore: riverpod_lint/missing_provider_scope
            runApp(
              withRootOverrides(root, [plainCatalogFetcher(plainOrigins)]),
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
