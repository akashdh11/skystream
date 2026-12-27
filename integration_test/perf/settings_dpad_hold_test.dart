// Settings on a device (plan 6A, §9): the tab's first build, a single press's
// time to show its focus, the page that shows beside the list, the D-pad held
// through the list and down a page, and Settings at rest. The app starts through
// bootstrap(), with one override: its own Settings have one section more, whose
// page has 40 rows (withLongPage, support/settings_steps.dart). The app's own
// pages are short now and grow, so the hold has one that stays as it is.
//
// In this order:
// - settings_page.first_build_ms: MaxGapProbe's largest gap from goTab to
//   Settings until the app is idle: the list, and with two panes General's page
//   beside it. A page's first build, so its budget is that one's, 50 ms;
// - ten single presses down the list, and up again once it ends, each timed from
//   its key event to the raster end of the first frame built after it, the
//   frame that shows its focus: settings_key_to_focus, p90_ms and max_ms. With
//   two panes → from each section into its page, which shows by then, is timed
//   with them: that page becomes the place in the same frame;
// - settings_preview.build_worst_ms, where there are two panes: the longest
//   build among all other frames of those ten presses. After each press the
//   focus rests, and the page of its section is built beside the list, while
//   the person looks at the list and may press on. So a page keeps to a frame
//   here. The suite fails when a press moved nothing, or when no page came after
//   it. A phone has one pane and reports none;
// - under one traced action, Down held from the first section to the last, the
//   long page's, then into that page, → with two panes and OK with one, and Down
//   held 19 repeats, twenty rows. The page of the second section is built in
//   it: a key waits 400 ms before it repeats, as Android's do, longer than the
//   focus has to rest. From the first repeat on the list passes every section
//   and builds no page. The driver, test_driver/perf_driver.dart, writes the
//   timeline summary (settings_hold_timeline), which tool/perf/compare.dart
//   reads into settings_hold.*, and the suite reports the frame recorder's
//   cross-check, settings_hold_frames. Each repeat that revealed a stop, in the
//   list and on the page, has to have jumped (expectRepeatsJumped);
// - idle_settings.requests_5s: the frames asked for in 5 s with the focus at
//   rest on the page.
//
// Off a TV no first focus shows, so the suite puts it on the first section, and
// with one pane on the page's first row. There each held press waits past its
// delay for its own frame while that is still due (realDelayAndFrame), and the
// suite prints how many did, on a PERF_HOLD line; a TV keeps the key's own rate.
// The live binding's default timeout is Timeout.none, so the test passes its
// own: 6 minutes. It writes nothing of the app's.
//
// It runs only through `flutter drive`, with the flags below. The 1J plan says
// why for each, in Global Constraints, "How the suites run"
// (docs/superpowers/redesign/phase-1/1j-performance-harness.md):
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/settings_dpad_hold_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running and with -d macos.

import 'dart:developer' show Timeline;
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, FocusPressStats, FormFactor;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show MaxGapProbe, focusedStopId;
import 'package:skystream/app/router/settings_spelling.dart'
    show settingsTwoPanesProvider;
import 'package:skystream/app/settings/app_settings.dart' show appSettings;
import 'package:skystream/app/settings/settings_tree_provider.dart'
    show settingsTreeProvider;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/settings/settings.dart' show SettingsScope;
import 'package:skystream/features/settings/presentation/settings_page_view.dart'
    show SettingsPageView;
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage, SettingsScreen;

import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/settings_steps.dart';
import 'support/start_app.dart';

/// Puts the focus on [stopId], a stop of the page that [screen] finds, once it
/// can take it. It never pumps.
Future<void> _focusOn(Finder screen, String stopId) => pollUntil(
  () {
    final shown = screen.evaluate();
    if (shown.isEmpty) return false;
    final context = shown.first;
    return FocusEngine.of(context)
        .focusStop(FocusMemory.routeKeyOf(context), stopId);
  },
  within: const Duration(seconds: 5),
  what: '$stopId to be there and take the focus',
);

const _up = (LogicalKeyboardKey.arrowUp, PhysicalKeyboardKey.arrowUp);
const _down = (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown);
const _right = (LogicalKeyboardKey.arrowRight, PhysicalKeyboardKey.arrowRight);
const _ok = (LogicalKeyboardKey.select, PhysicalKeyboardKey.select);

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("holding Down through Settings' list and down a long page jumps on every "
      'repeat, a single press shows its focus in the next frame, and nothing is '
      'drawn at rest', (tester) async {
    final app = await startApp(
      tester,
      binding,
      overrides: [
        settingsTreeProvider.overrideWith((_) => withLongPage(appSettings)),
      ],
    );
    expectAnimationsOn(tester, find.byType(AppShell));

    final opening = MaxGapProbe.start();
    app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
    await waitForIdle(binding, what: 'Settings');
    reportPerf(binding, 'settings_page', {
      'first_build_ms': opening.stop().inMicroseconds / 1000,
    });

    final list = find.byType(SettingsScreen);
    final formFactor = FormFactor.peek(tester.element(list));
    final twoPanes = app.container.read(settingsTwoPanesProvider)(formFactor);
    final sections = app.container
        .read(settingsTreeProvider)
        .shown(
          SettingsScope(
            device: formFactor.device,
            platform: defaultTargetPlatform,
            watch: app.container.read,
          ),
        );
    final first = 'settings-list.${sections.first.id}';

    // Ten single presses in the list, each after the last one's page has come.
    await _focusOn(list, first);
    await waitForIdle(binding);
    final timed = FrameRecorder()..start();
    final latenciesMs = <double>[];
    final focusFrames = <FrameTiming>{};
    final downs = math.min(10, sections.length - 1);
    // The section whose page shows beside the list.
    String? besideTheList() => tester
        .widgetList<SettingsPageView>(find.byType(SettingsPageView))
        .singleOrNull
        ?.place
        .section;
    // A profile build can't look up the physical key for a logical one (the
    // lookup compares debug names, null outside a debug build), so both are
    // given.
    Future<void> send((LogicalKeyboardKey, PhysicalKeyboardKey) key) =>
        tester.sendKeyEvent(key.$1, platform: 'android', physicalKey: key.$2);
    Future<void> time(
      (LogicalKeyboardKey, PhysicalKeyboardKey) key,
      String press,
    ) async {
      final sent = Timeline.now;
      await send(key);
      final frame = await timed.firstFrameBuiltAfter(sent);
      expect(
        frame,
        isNotNull,
        reason:
            '$press: no frame was built within the 3 s that '
            'FrameRecorder.firstFrameBuiltAfter waits after the key was sent',
      );
      focusFrames.add(frame!);
      latenciesMs.add(
        (frame.timestampInMicroseconds(FramePhase.rasterFinish) - sent) / 1000,
      );
      await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
    }

    for (var i = 0; i < 10; i++) {
      await time(i < downs ? _down : _up, 'press ${i + 1} of 10');
      final section = sections[i < downs ? i + 1 : 2 * downs - i - 1].id;
      expect(
        [focusedStopId(), if (twoPanes) besideTheList()],
        ['settings-list.$section', if (twoPanes) section],
        reason: 'press ${i + 1} of 10: where the focus went, and its page',
      );
    }
    final pressed = await timed.stop();
    if (twoPanes) {
      await _focusOn(list, first);
      timed.start();
      for (final section in sections) {
        // A key goes before each rest: ↑ on the first section stays on it.
        await send(section == sections.first ? _up : _down);
        await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
        await time(_right, "→ into ${section.id}'s page");
        expect(
          (focusedStopId()?.startsWith('settings-list.'), besideTheList()),
          (false, section.id),
          reason: '→ goes into the page beside ${section.id}',
        );
        // Not by ←, which a page's first row may keep for its own value.
        await _focusOn(list, 'settings-list.${section.id}');
      }
      await timed.stop();
    }
    latenciesMs.sort();
    reportPerf(binding, 'settings_key_to_focus', {
      'p90_ms': latenciesMs[(latenciesMs.length * 0.9).ceil() - 1],
      'max_ms': latenciesMs.last,
    });
    if (twoPanes) {
      final previews = [
        for (final frame in pressed)
          if (!focusFrames.contains(frame)) frame,
      ];
      expect(
        previews.length,
        greaterThanOrEqualTo(10),
        reason: 'each page came in a frame of its own, after the focus',
      );
      reportPerf(binding, 'settings_preview', {
        'build_worst_ms': FrameStats.of(previews).buildWorstMs,
      });
    }

    // The hold, from the first section.
    final tv = app.container.read(deviceFactsProvider).isTv;
    var waited = 0;
    final wait = tv
        ? realDelay
        : (Duration time) => realDelayAndFrame(time, onLate: () => waited++);
    const firstRepeat = Duration(milliseconds: 400);
    await _focusOn(list, first);
    // Found before the trace, so that no read of a press walks the tree in it.
    final engine = FocusEngine.of(tester.element(list));
    await waitForIdle(binding);
    final recorder = FrameRecorder()..start();
    String? afterList;
    late final List<FocusPressStats> listPresses;
    late final List<FocusPressStats> pagePresses;
    await binding.traceAction(
      () async {
        listPresses = await holdReadingPresses(
          tester,
          'D',
          repeats: sections.length - 2,
          initialDelay: firstRepeat,
          wait: wait,
          lastPress: () => engine.debugLastPress,
        );
        afterList = focusedStopId();
        await send(twoPanes ? _right : _ok);
        if (twoPanes) {
          await pollUntil(
            () => focusedStopId() == longPageStart,
            within: const Duration(seconds: 5),
            what: '→ to go into the long page',
          );
        } else {
          // Only once the page stands: a page that opens takes the focus for
          // itself, and the hold would begin at its back button.
          await waitForIdle(binding);
          await _focusOn(find.byType(SettingsPlacePage), longPageStart);
        }
        pagePresses = await holdReadingPresses(
          tester,
          'D',
          repeats: longRepeats,
          initialDelay: firstRepeat,
          wait: wait,
          lastPress: () => engine.debugLastPress,
        );
      },
      streams: const ['Dart', 'Embedder', 'GC'],
      reportKey: 'settings_hold_timeline',
    );
    final frames = await recorder.stop();
    printWaited(
      'settings_hold',
      waited: waited,
      presses: listPresses.length + pagePresses.length,
    );
    expect(
      afterList,
      'settings-list.$longSection',
      reason: 'Down passed every section, to the last',
    );
    expect(
      focusedStopId(),
      longPageEnd,
      reason: 'and twenty rows of its page, one at each press',
    );
    // Judged as one: the list is short enough to stand still on a tall screen,
    // and then only the page's repeats reveal. The page's key-down comes first,
    // since a hold's first press may glide.
    expectRepeatsJumped([
      ...pagePresses,
      ...listPresses.skip(1),
    ], reason: 'Down held on the long page, and before it through the list');
    expect(frames, isNotEmpty);
    // A cross-check of the driver's timeline summary, which stays the source
    // of settings_hold.*.
    reportPerf(
      binding,
      'settings_hold_frames',
      FrameStats.of(frames).toMetrics(),
    );

    await waitForIdle(binding, quiet: const Duration(seconds: 2));
    final before = binding.requests.total;
    await Future<void>.delayed(const Duration(seconds: 5));
    final requests = binding.requests.total - before;
    reportPerf(binding, 'idle_settings', {'requests_5s': requests});
    expect(
      requests,
      0,
      reason: 'nothing in Settings moves by itself (spec §7, idle screen)',
    );
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 6)));
}
