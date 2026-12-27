// The title page on a device (plan 4B, §6): the first build of a series with
// 1,200 episodes, its details landing, the return to it with 1,200 places in
// the history, the D-pad held through its episodes, and the page at rest.
//
// The real app starts through bootstrap(). TitleSteps installs a made-up
// SkyStream plugin of long series, whose titles are asked for over the
// loopback, so each comes from the script's isolate as a real one does. The
// suite reports, under `title_page`:
// - open_max_gap_ms: the longest time the UI isolate went without a turn from
//   the card's open until the page stands, the largest of three titles opened
//   for the first time. That holds the page's first build (spec §7: 50 ms);
// - first_frame_ms: from the open to the end of the raster of the first frame
//   that shows the page, the largest of the three;
// - details_max_gap_ms: the longest gap from then until the page has its
//   details and is at rest;
// - loaded_ms: from the open until the details are there, the largest;
// - places_max_gap_ms: the longest gap of an open of a title with a place in
//   every one of its 1,200 episodes, from the open until it is at rest;
// - return_max_gap_ms: the longest gap of Back to that page from one that
//   covered it, a place having been written meanwhile, as when the player
//   closes;
// and on their own idle_title.requests_5s, the frames asked for in 5 s by the
// page at rest; and on a TV alone title_hold_timeline and title_hold_frames,
// Down held through the rows of the twenty episodes shown and Up held back,
// twice, and title_key_to_focus, ten single presses down and up again, each from
// its key event to the end of the raster of the first frame built after it. Off
// a TV there is no first focus to press from.
//
// It runs only through `flutter drive`, as explore_dpad_hold_test.dart says:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/title_page_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```

import 'dart:developer' show Timeline;
import 'dart:math' as math;
import 'dart:ui' show FramePhase;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine;
import 'package:sky_test/sky_test.dart' show MaxGapProbe, focusedStopId, press;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';
import 'support/title_steps.dart';

double _ms(Duration time) => time.inMicroseconds / 1000;

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    'a series of 1,200 episodes opens, fills in, is walked by a held key, is '
    'returned to, and rests',
    (tester) async {
      final steps = await TitleSteps.serve();
      addTearDown(steps.close);
      final app = await startApp(tester, binding);
      expectAnimationsOn(tester, find.byType(AppShell));
      final tv = app.container.read(deviceFactsProvider).isTv;
      try {
        await steps.install(app.container);
        await waitForIdle(binding);

        // Three titles, each for the first time.
        var openGap = Duration.zero;
        var detailsGap = Duration.zero;
        var firstFrameMs = 0.0;
        var loadedMs = 0.0;
        for (final n in const [1, 2, 3]) {
          final recorder = FrameRecorder()..start();
          final opening = MaxGapProbe.start();
          final sent = Timeline.now;
          final clock = Stopwatch()..start();
          steps.open(n);
          await pollUntil(
            () => steps.pages > 0,
            within: const Duration(seconds: 5),
            what: 'the page to stand',
          );
          final opened = opening.stop();
          final landing = MaxGapProbe.start();
          await steps.untilLoaded(n);
          loadedMs = math.max(loadedMs, _ms(clock.elapsed));
          await waitForIdle(binding, what: 'the page to rest');
          final landed = landing.stop();
          final frame = await recorder.firstFrameBuiltAfter(sent);
          await recorder.stop();
          final shownMs =
              (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) /
              1000;
          printGaps('open $n', {
            'open': _ms(opened),
            'open_at': _ms(opening.largestGapStart),
            'details': _ms(landed),
            'details_at': _ms(landing.largestGapStart),
            'first_frame': shownMs,
          });
          if (opened > openGap) openGap = opened;
          if (landed > detailsGap) detailsGap = landed;
          firstFrameMs = math.max(firstFrameMs, shownMs);
          if (n < 3) {
            await steps.leave(tester);
            await waitForIdle(binding);
          }
        }
        reportPerf(binding, 'title_page', {
          'open_max_gap_ms': _ms(openGap),
          'first_frame_ms': firstFrameMs,
          'details_max_gap_ms': _ms(detailsGap),
          'loaded_ms': loadedMs,
        });

        final before = binding.requests.total;
        await realDelay(const Duration(seconds: 5));
        reportPerf(binding, 'idle_title', {
          'requests_5s': binding.requests.total - before,
        });

        if (tv) await _walk(tester, binding);
        await steps.leave(tester);
        await waitForIdle(binding);

        // A place in every episode, then the page of that title.
        await steps.watchAll(4);
        await waitForIdle(binding);
        final placing = MaxGapProbe.start();
        steps.open(4);
        await steps.untilLoaded(4);
        await waitForIdle(binding, what: 'the watched page to rest');
        final placed = placing.stop();
        // Covered, a place written, and back.
        steps.open(5);
        await steps.untilLoaded(5);
        await waitForIdle(binding, what: 'the page on top to rest');
        await steps.watch(4, episode: 7);
        await waitForIdle(binding);
        final returning = MaxGapProbe.start();
        await steps.leave(tester);
        await waitForIdle(binding, what: 'the page returned to, to rest');
        final returned = returning.stop();
        printGaps('return', {
          'places': _ms(placed),
          'places_at': _ms(placing.largestGapStart),
          'return': _ms(returned),
          'return_at': _ms(returning.largestGapStart),
        });
        reportPerf(binding, 'title_page', {
          'places_max_gap_ms': _ms(placed),
          'return_max_gap_ms': _ms(returned),
        });
        await steps.leave(tester);
        await waitForIdle(binding);
      } finally {
        await steps.remove();
      }
      app.restore();
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

/// How many rows the twenty episodes shown fill on a TV: three stand side by side
/// (`episode_grid_tv.dart`).
const int _rows = (20 + 3 - 1) ~/ 3;

/// Down held from the first row of episodes to the last and Up back, twice, then
/// ten single presses, each timed.
Future<void> _walk(WidgetTester tester, PerfBinding binding) async {
  // From Play down to the first episode: past the season's chips, when there
  // are any.
  for (var i = 0; i < 6 && !_onEpisode(); i++) {
    await press(tester, 'D');
    await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
  }
  expect(
    _onEpisode(),
    isTrue,
    reason: 'Down leads from Play to an episode, not to ${focusedStopId()}',
  );
  final engine = FocusEngine.of(tester.element(find.byType(TitleScreen)));
  final first = focusedStopId();
  final recorder = FrameRecorder()..start();
  await binding.traceAction(
    () async {
      for (var round = 1; round <= 2; round++) {
        for (final key in const ['D', 'U']) {
          final presses = await holdReadingPresses(
            tester,
            key,
            // From the first row to the last: the key's own press and these.
            repeats: _rows - 2,
            initialDelay: const Duration(milliseconds: 400),
            wait: realDelay,
            lastPress: () => engine.debugLastPress,
          );
          expectRepeatsJumped(presses, reason: '$key held, round $round');
          final at = focusedStopId();
          expect(_onEpisode(), isTrue, reason: '$key held ends on $at');
          expect(at, key == 'U' ? first : isNot(first));
          await realDelay(const Duration(milliseconds: 400));
        }
      }
    },
    streams: const ['Dart', 'Embedder', 'GC'],
    reportKey: 'title_hold_timeline',
  );
  final frames = await recorder.stop();
  reportPerf(binding, 'title_hold_frames', FrameStats.of(frames).toMetrics());

  await waitForIdle(binding);
  final timed = FrameRecorder()..start();
  final latencies = <double>[];
  for (var i = 0; i < 10; i++) {
    // A profile build can't look up the physical key for a logical one, so
    // both are given.
    final (key, physicalKey) = i < 5
        ? (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown)
        : (LogicalKeyboardKey.arrowUp, PhysicalKeyboardKey.arrowUp);
    final sent = Timeline.now;
    await tester.sendKeyEvent(
      key,
      platform: 'android',
      physicalKey: physicalKey,
    );
    final frame = await timed.firstFrameBuiltAfter(sent);
    expect(frame, isNotNull, reason: 'press ${i + 1} of 10 drew no frame');
    latencies.add(
      (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) / 1000,
    );
    await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
  }
  await timed.stop();
  expect(focusedStopId(), first);
  latencies.sort();
  reportPerf(binding, 'title_key_to_focus', {
    'p90_ms': latencies[8],
    'max_ms': latencies.last,
  });
}

bool _onEpisode() => focusedStopId()?.startsWith('title-episode-') ?? false;
