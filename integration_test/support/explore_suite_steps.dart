/// What Explore's two screen suites share: how the real app starts, Explore
/// opened from Home, a source picked, a stop brought into reach and pressed,
/// and what Explore shows. [ExploreSuiteSteps] goes over [SuiteSteps]; each
/// suite's run mixes both in, and keeps what is its own.
library;

import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, FormFactor, reduceMotionOf;
import 'package:sky_test/sky_test.dart' show findStop, press;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, startupTimelineProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show ExploreFeedLive, exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/features/explore/application/explore_controller.dart'
    show exploreControllerProvider;
import 'package:skystream/features/explore/application/explore_view_state.dart'
    show ExploreViewState;
import 'package:skystream/features/explore/explore.dart' show ExploreScreen;
import 'package:skystream/features/home/application/home_controller.dart'
    show homeControllerProvider;
import 'package:skystream/features/home/application/home_view_state.dart'
    show HomeLoadingBody;
import 'package:skystream/features/home/home.dart' show HomeScreen;

import 'device_steps.dart' show pumpUntil;
import 'plain_app.dart' show withRootOverrides;
import 'suite_steps.dart' show SuiteSteps;

/// The form factors the suite drives, and the drivers: touch on a phone and a
/// tablet, the pointer and keys on macOS, the D-pad on a TV.
enum SuiteForm { tv, phone, tablet, macos }

/// The header's source, which names the mode and opens the picker of modes
/// (plan 3S, decision 10).
const kSourceStop = 'explore-source';

/// How long a measured drag holds still before it lets go, so that it ends
/// with no fling: past the velocity tracker's 40 ms with no move.
const kHeldStill = Duration(milliseconds: 300);

/// The picker's row of [mode].
String sourceRow(ExploreMode mode) => 'explore-sources.${mode.name}';

/// The steps both of Explore's suites take.
mixin ExploreSuiteSteps on SuiteSteps {
  /// The app's container.
  ProviderContainer get container;

  /// The form factor the shell is laid out for, and so the driver
  /// ([formDriven]).
  SuiteForm get suiteForm;

  /// The form factor the shell is laid out for: a TV; a desktop on macOS; a
  /// phone; or a tablet. Any other fails, naming it: the round runs on the
  /// TV emulator, the tablet and phone emulators and macOS (Ruling 3F-32),
  /// and `expectPreviewApp` has refused Windows and Linux.
  SuiteForm formDriven() {
    final form = FormFactor.of(tester.element(find.byType(AppShell)));
    if (form.isTv) return SuiteForm.tv;
    if (Platform.isMacOS && form.device == DeviceClass.desktop) {
      return SuiteForm.macos;
    }
    if (form.device == DeviceClass.phone) return SuiteForm.phone;
    if (form.device == DeviceClass.tablet) return SuiteForm.tablet;
    fail(
      "Explore's device suite drives a phone, a tablet, macOS or a TV (Ruling "
      '3F-32), and this is a ${form.device.name} on '
      '${Platform.operatingSystem}',
    );
  }

  /// Every target's steps need motion that is not reduced and no screen
  /// reader, either of which holds the hero still with no pause toggle
  /// (Ruling 3C-62): TV step 1 and touch step 8 wait for it to turn its
  /// slide. Both are read as the hero reads them, Reduce Motion by
  /// `reduceMotionOf` (`NfMotion.reduced`) and a screen reader by
  /// `MediaQuery.accessibleNavigationOf`, as the memory suites read motion
  /// (`expectAnimationsOn`, `integration_test/perf/support/perf_report.dart`).
  /// An Android device whose animation scales are 0, as an emulator started
  /// with its animations off has them, reads as Reduce Motion.
  void expectMotionAndNoReader() {
    final shell = tester.element(find.byType(AppShell));
    final mac = suiteForm == SuiteForm.macos;
    expect(
      reduceMotionOf(shell),
      isFalse,
      reason: mac
          ? 'Reduce Motion is on, which holds the hero still with no pause '
                "toggle (Ruling 3C-62): turn it off in macOS's "
                'Accessibility settings'
          : 'Reduce Motion is on: the animation scales are 0, as an '
                'emulator started with its animations off has them, which '
                'holds the hero still (Ruling 3C-62): set the window, '
                'transition and animator scales to 1 and run again',
    );
    expect(
      MediaQuery.accessibleNavigationOf(shell),
      isFalse,
      reason:
          'a screen reader is on, which holds the hero still with no pause '
          "toggle (Ruling 3C-62): turn ${mac ? 'VoiceOver' : 'TalkBack'} off",
    );
  }

  /// Explore, from Home: on a TV through the rail, from its Home item, Down to
  /// Explore's and OK; elsewhere by Explore in the pill. It shows in TMDB
  /// mode, its feed live, as on a fresh install.
  Future<void> openExplore() async {
    if (suiteForm == SuiteForm.tv) {
      await parkOnRail();
      await move(
        'D',
        'rail.explore',
        "Down on the rail from Home reaches Explore: Search, the rail's "
            'first, is above Home',
      );
      await press(tester, 'O');
    } else {
      await hit('nav.explore');
    }
    await until(
      () => onExplore() && find.byType(HomeScreen).evaluate().isEmpty,
      'Explore, and Home released with its tab',
    );
    expect(
      container.read(exploreFeedProvider),
      isA<ExploreFeedLive>().having(
        (feed) => feed.mode,
        'mode',
        ExploreMode.tmdb,
      ),
      reason:
          'Explore opens in TMDB mode, its feed live, as on a fresh install: '
          'an install left in Anime mode was not uninstalled before the run',
    );
  }

  /// A TV's focus on the rail's Home item: Back from Home's page moves it
  /// there, the TV ladder's first rung, as Home's screen suite's start does.
  /// Back is never pressed with focus on the rail: on the default tab it
  /// would leave the app.
  ///
  /// It waits first for Home past its loading, as a fresh install shows
  /// it: on a TV, Home's entry takes focus to a stop of Home's a frame
  /// after Home shows what it holds, unless a key has gone down since
  /// Home began to load (Rulings 3E-37(a) and 3E-40(c)), so a park
  /// before it would lose focus to it between the park and the Down.
  Future<void> parkOnRail() async {
    await until(
      () => container.read(homeControllerProvider).body is! HomeLoadingBody,
      'Home past its loading, as a fresh install shows it',
    );
    // Home's entry has come and gone: focus settles where it left it.
    await dwell(const Duration(milliseconds: 500));
    if (!onRail()) await press(tester, 'B');
    await focusOn(
      'rail.home',
      "Back from Home's page moves focus to the rail's Home item, the TV "
          "ladder's first rung, where a cold start's shell parks it while Home "
          'loads',
    );
  }

  /// Brings the stop [id] into reach and taps it, or clicks it on macOS.
  Future<void> hit(String id) async {
    final stop = await revealStop(id, 'the stop $id');
    if (suiteForm == SuiteForm.macos) {
      await click(tester.getCenter(stop));
    } else {
      await tester.tap(stop);
      await tester.pump();
    }
  }

  /// Taps or clicks the header's source, then [mode] in its picker, and waits
  /// for Explore to show it (R3-44; plan 3S, decision 10).
  Future<void> chooseSource(ExploreMode mode) async {
    final row = sourceRow(mode);
    await hit(kSourceStop);
    await until(
      () => findStop(row).evaluate().isNotEmpty,
      'the source to open its picker',
    );
    await hit(row);
    await until(
      () => modeShown() == mode && findStop(row).evaluate().isEmpty,
      '${mode.name} picked, and the picker closed',
    );
  }

  /// Brings the stop [id], [what], into reach ([reveal]) and gives its
  /// finder. The stop is waited for as built wherever it is: one scrolled
  /// past its view is none of the page's onstage widgets, which a finder
  /// passes over.
  Future<Finder> revealStop(String id, String what) async {
    final stop = findStop(id);
    await reveal(stop, what, built: findStop(id, skipOffstage: false));
    return stop;
  }

  /// Waits for [finder]'s widget, [what], built, as [built] finds it when
  /// it is given, on a route at rest, and for a tap at its centre to reach
  /// it. Only one out of reach is brought to the middle of what scrolls it
  /// (`Scrollable.ensureVisible`), so a tap leaves every offset it can as
  /// it was.
  Future<void> reveal(Finder finder, String what, {Finder? built}) async {
    final any = built ?? finder;
    await until(() => any.evaluate().isNotEmpty, '$what built');
    await until(() => routeAtRest(any), '$what on a route at rest');
    if (finder.hitTestable().evaluate().isEmpty) {
      await Scrollable.ensureVisible(tester.element(any), alignment: 0.5);
      await tester.pump();
    }
    await until(
      () => finder.hitTestable().evaluate().isNotEmpty,
      '$what to take a tap',
    );
  }

  /// A touch dragged from [on]'s centre by [by] in twelve moves a frame
  /// apart, then held still before it lifts, so the drag ends with no fling:
  /// a scroll the suite measures by moves the page by the drag alone, less
  /// the touch slop.
  Future<void> heldDrag(Finder on, Offset by) async {
    final touch = await tester.startGesture(tester.getCenter(on));
    for (var i = 0; i < 12; i++) {
      await touch.moveBy(by / 12);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(kHeldStill);
    await touch.up();
    await tester.pump();
  }

  /// Back as a touch device's person presses it: the system's Back,
  /// `handlePopRoute`, which the app takes; on macOS, Esc ([macEsc]).
  Future<void> back() async {
    if (suiteForm == SuiteForm.macos) {
      await macEsc();
      return;
    }
    expect(
      await tester.binding.handlePopRoute(),
      isTrue,
      reason: "the system's Back is the app's",
    );
    await tester.pump();
  }

  /// Whether Explore's screen shows, its route on top.
  bool onExplore() => find.byType(ExploreScreen).evaluate().isNotEmpty;

  /// Whether Explore's screen is built, shown or under a page.
  bool exploreBuilt() =>
      find.byType(ExploreScreen, skipOffstage: false).evaluate().isNotEmpty;

  /// Explore's view, read while Explore is built: a read with Explore gone
  /// would build its controller afresh.
  ExploreViewState exploreView() {
    expect(
      exploreBuilt(),
      isTrue,
      reason: "Explore's view is read while it shows",
    );
    return container.read(exploreControllerProvider);
  }

  /// The mode Explore shows, or null while it isn't built.
  ExploreMode? modeShown() =>
      exploreBuilt() ? container.read(exploreControllerProvider).mode : null;

  /// [mode]'s page: its one scroll view, keyed by its mode (Ruling 3F-18).
  Finder explorePage(ExploreMode mode) =>
      find.byKey(PageStorageKey<String>('explore.${mode.name}'));

  /// [mode]'s page's scroll position: its own scrollable, the first under it,
  /// above the chips' and the rails'.
  ScrollPosition explorePosition(ExploreMode mode) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: explorePage(mode),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  /// [mode]'s page's offset.
  double exploreOffset(ExploreMode mode) => explorePosition(mode).pixels;
}

/// Starts the real app through bootstrap(), as Search's screen suite does,
/// its root mounted again with [overrides] ([withRootOverrides]); waits for
/// the shell and the first idle, and gives the app's provider container, the
/// shell's. `startApp` itself takes the perf suites' `PerfBinding`, which
/// `flutter drive` alone installs.
Future<ProviderContainer> startRealApp(
  WidgetTester tester,
  List<Override> overrides,
) async {
  unawaited(
    bootstrap(
      BootstrapDeps(
        run: (root) =>
            // The root is bootstrap()'s ProviderScope, mounted again with more
            // overrides: a ProviderScope at the root still.
            // ignore: riverpod_lint/missing_provider_scope
            runApp(withRootOverrides(root, overrides)),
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
