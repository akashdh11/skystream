// SkyStream's hub on a TV (plan 6C, §9): 40 repositories with 1,200 extensions,
// 40 of them installed, one from each. The hub's rows are "All installed" and the
// repositories; the extensions are what a search finds. It measures the page's
// first build, what holds the UI
// isolate while its lists come, while a search is typed and while a check runs,
// a single press's time to show its focus, ↓ held through the results, and the
// hub at rest. The app starts through bootstrap(), with the shelf and the
// catalogs of the hub's host tests in place of its own (`HubStage.onDevice`), so
// no list is fetched and nothing of the app's is written: reading the real shelf
// is memory_shelf_test's.
//
// In this order:
// - extension_hub_page.first_build_ms: MaxGapProbe's largest gap from opening the
//   page beside Settings' list, with "All installed" and no list read yet;
// - extension_hub_work.fill_max_gap_ms: the same as the 40 lists come;
// - extension_hub_key_to_focus, p90_ms and max_ms: ten single presses down from
//   "All installed" over the first ten repositories, each timed from its key
//   event to the raster end of the first frame built after it, the frame that
//   shows its focus;
// - extension_hub_work.check_max_gap_ms: a check that says a step for each list
//   and brings one update;
// - extension_hub_work.filter_max_gap_ms: a search typed letter by letter, until
//   all 1,200 are found;
// - under one traced action, Down held through those results: a key waits 400 ms
//   before it repeats, as Android's do, and then goes on every 50 ms, 200 times.
//   The driver writes the timeline summary (extension_hub_hold_timeline), which
//   tool/perf/compare.dart reads into extension_hub_hold.*, and the suite reports
//   the frame recorder's cross-check, extension_hub_hold_frames. Each press has
//   to move the focus by one result, and each repeat that reveals one to jump;
// - idle_extension_hub.requests_5s: the frames asked for in 5 s with the focus at
//   rest on a result.
//
// What it walks through, and where the hold ends, is in support/hub_steps.dart,
// and hub_hold_test.dart pins that on a host. Its lines are the plan's: 50 ms for the first build and for a press to show, 16
// for each hold of the isolate, 8 and 12 for the hold's 90th percentiles with no
// frame over 50, and none at rest. They want a quiet window.
//
// It is a TV's: elsewhere it is skipped, and reports nothing. The live binding's
// default timeout is Timeout.none, so the test passes its own: 6 minutes.
//
// It runs only through `flutter drive`, with the flags below. The 1J plan says
// why for each, in Global Constraints, "How the suites run"
// (docs/superpowers/redesign/phase-1/1j-performance-harness.md):
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/extension_hub_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```

import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, FocusPressStats, NfTextField;
import 'package:sky_core/sky_core.dart'
    show AppDestination, ExtensionSystem, SettingsPage;
import 'package:sky_test/sky_test.dart' show MaxGapProbe, focusedStopId;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/extensions/extensions.dart'
    show ExtensionHubPage;

import '../../test/features/extensions/support/hub_fakes.dart' show HubStage;
import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/hub_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

const String _group = 'settings-skystream';

const _down = (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown);
const _ok = (LogicalKeyboardKey.select, PhysicalKeyboardKey.select);

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('the hub of 1,200 extensions comes, fills, is searched and checked '
      'without holding the isolate, Down held through the results jumps on '
      'every repeat, and nothing is drawn at rest', (tester) async {
    final stage = HubStage(shelf: hubShelf(isRead: false));
    final app = await startApp(tester, binding, overrides: stage.onDevice);
    if (!app.container.read(deviceFactsProvider).isTv) {
      app.restore();
      markTestSkipped('the hub under a remote is measured on a TV');
      return;
    }
    expectAnimationsOn(tester, find.byType(AppShell));

    // The hub's own passes over its lists, which the stage leaves to its test,
    // and one that another ends in.
    Future<void> endPasses() async {
      for (var quiet = 0; quiet < 3;) {
        final running = [
          for (final pass in stage.passes)
            if (!pass.isOver) pass,
        ];
        quiet = running.isEmpty ? quiet + 1 : 0;
        for (final pass in running) {
          pass.end();
        }
        await realDelay(const Duration(milliseconds: 200));
      }
    }

    double msOf(MaxGapProbe probe) => probe.stop().inMicroseconds / 1000;

    final navigator = app.container.read(appNavigatorProvider);
    navigator.goTab(AppDestination.settings);
    await waitForIdle(binding, what: 'Settings');
    final hub = find.byType(ExtensionHubPage);
    final opening = MaxGapProbe.start();
    navigator.openSettings(SettingsPage.of(ExtensionSystem.skystream));
    await pollUntil(
      () => hub.evaluate().isNotEmpty,
      within: const Duration(seconds: 5),
      what: 'the hub',
    );
    // Its lists are being read, so its bar moves and it isn't idle.
    await realDelay(const Duration(seconds: 1));
    reportPerf(binding, 'extension_hub_page', {
      'first_build_ms': msOf(opening),
    });

    // Made before the probe, which is to see the page's work and not this one's.
    final full = hubShelf(isRead: true);
    final filling = MaxGapProbe.start();
    stage.shelve(full);
    await endPasses();
    await waitForIdle(binding, what: 'the hub with its lists');
    final fill = msOf(filling);

    Future<void> focusOn(String stop) => pollUntil(
      () {
        final context = tester.element(hub);
        return FocusEngine.of(context)
            .focusStop(FocusMemory.routeKeyOf(context), stop);
      },
      within: const Duration(seconds: 5),
      what: '$stop to be there and take the focus',
    );
    // A profile build can't look up the physical key for a logical one, so both
    // are given (settings_dpad_hold_test.dart).
    Future<void> send((LogicalKeyboardKey, PhysicalKeyboardKey) key) =>
        tester.sendKeyEvent(key.$1, platform: 'android', physicalKey: key.$2);

    // Ten single presses down the rows.
    await focusOn(hubFirstStop);
    await waitForIdle(binding);
    final timed = FrameRecorder()..start();
    final latenciesMs = <double>[];
    for (var i = 0; i < 10; i++) {
      final before = focusedStopId();
      final sent = Timeline.now;
      await send(_down);
      final frame = await timed.firstFrameBuiltAfter(sent);
      expect(frame, isNotNull, reason: 'press ${i + 1} of 10 drew no frame');
      latenciesMs.add(
        (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) / 1000,
      );
      await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
      expect(focusedStopId(), isNot(before), reason: 'press ${i + 1} of 10');
    }
    await timed.stop();
    latenciesMs.sort();
    reportPerf(binding, 'extension_hub_key_to_focus', {
      'p90_ms': latenciesMs[(latenciesMs.length * 0.9).ceil() - 1],
      'max_ms': latenciesMs.last,
    });

    // A check, with a step for each list, and one update that comes in it.
    await focusOn('$_group.check');
    await waitForIdle(binding);
    final passes = stage.passes.length;
    final checking = MaxGapProbe.start();
    await send(_ok);
    await pollUntil(
      () => stage.passes.length > passes,
      within: const Duration(seconds: 5),
      what: 'the check to begin',
    );
    for (var i = 1; i <= hubRepositories; i++) {
      stage.pass.checked(i, hubRepositories);
      if (i == 20) stage.pass.updating(hubExtension(0), '2');
      if (i == 30) stage.pass.updated(hubExtension(0), '2');
      await realDelay(const Duration(milliseconds: 50));
    }
    stage.pass.end(
      updated: [hubExtension(0)],
      checked: hubRepositories,
      unreached: 1,
    );
    await endPasses();
    await waitForIdle(binding, what: 'the hub after a check');
    final check = msOf(checking);

    // The search, letter by letter as a TV's keyboard hands it over: the field
    // itself takes no key there.
    final field = tester.widget<NfTextField>(
      find.byWidgetPredicate(
        (it) => it is NfTextField && it.stopId == '$_group.search',
      ),
    );
    await focusOn('$_group.search');
    await waitForIdle(binding);
    final typing = MaxGapProbe.start();
    for (var i = 1; i <= hubQuery.length; i++) {
      final typed = hubQuery.substring(0, i);
      field.controller.text = typed;
      field.onChanged!(typed);
      await realDelay(const Duration(milliseconds: 150));
    }
    await waitForIdle(binding, what: 'the results');
    reportPerf(binding, 'extension_hub_work', {
      'fill_max_gap_ms': fill,
      'check_max_gap_ms': check,
      'filter_max_gap_ms': msOf(typing),
    });

    // ↓ held through them.
    await send(_down);
    await waitForIdle(binding);
    final first = focusedStopId();
    expect(first, isNot('$_group.search'), reason: 'on the first result');
    // Found before the trace, so that no read of a press walks the tree in it.
    final engine = FocusEngine.of(tester.element(hub));
    final passed = <String?>[first];
    late final List<FocusPressStats> presses;
    final recorder = FrameRecorder()..start();
    await binding.traceAction(
      () async => presses = await holdReadingPresses(
        tester,
        'D',
        repeats: hubRepeats,
        initialDelay: const Duration(milliseconds: 400),
        wait: realDelay,
        lastPress: () {
          passed.add(focusedStopId());
          return engine.debugLastPress;
        },
      ),
      streams: const ['Dart', 'Embedder', 'GC'],
      reportKey: 'extension_hub_hold_timeline',
    );
    final frames = await recorder.stop();
    await waitForIdle(binding);
    // A press that waits for its row counts from it, so by the end none is lost,
    // though a slow frame may show two at once.
    expect(
      focusedStopId(),
      hubHoldEnd,
      reason: 'one result further with each of the ${hubRepeats + 1} presses',
    );
    expect(passed.toSet().length, greaterThan(hubRepeats ~/ 2));
    expectRepeatsJumped(presses, reason: 'Down held through the results');
    expect(frames, isNotEmpty);
    // A cross-check of the driver's timeline summary, which stays the source of
    // extension_hub_hold.*.
    reportPerf(
      binding,
      'extension_hub_hold_frames',
      FrameStats.of(frames).toMetrics(),
    );

    await waitForIdle(binding, quiet: const Duration(seconds: 2));
    final before = binding.requests.total;
    await Future<void>.delayed(const Duration(seconds: 5));
    final requests = binding.requests.total - before;
    reportPerf(binding, 'idle_extension_hub', {'requests_5s': requests});
    expect(
      requests,
      0,
      reason: 'nothing on the hub moves by itself (spec §7, idle screen)',
    );
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 6)));
}
