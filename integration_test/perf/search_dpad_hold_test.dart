// The D-pad held on the real Search, and on a TV a single press's time on its
// letter grid, on a device (plan 3T, Ruling 3T-17). The app starts through
// bootstrap(), and SearchSteps' set is served, installed and warmed as
// Search's memory check starts it (memory_search_test.dart): five SkyStream
// packages of 20 titles each, a Stremio add-on of 5 and TMDB's section over
// its stand-in, whose key is made up, all served from the suite's own process
// on the loopback and put on the app by startApp's overrides. Search is shown
// and SearchSteps.query confirmed through the field's own path, its search
// settled and its list built, seven sections with hits, with no step line
// printed (SearchSteps.confirmQuery).
//
// From the first section's first card, put there as code outside the focus
// engine asks (focusStop), under one traced action, Right is held 19 repeats,
// twenty moves along a section of 20, then Down through the sections to the
// seventh, held by the device's count beside its end stops (holdEnds,
// support/search_hold_ends.dart; Rulings 3T-17 and 3T-51). On a TV Down is
// held 5 repeats, six moves, each onto the next section's first card, the
// entry rule's: the hold ends on the first section's View all tile, then on
// the seventh section's first card. On a phone Down is held 10 repeats, eleven
// moves, two for each section, its heading and then its row's first card: the
// hold ends on the first section's twentieth card, the twentieth press moving
// nothing, then on the seventh section's heading. In a wider window, a tablet's
// or a desktop's, Down is held 10 repeats too, but the second section's heading
// lies too far to the side of the card that Right ends on, so the first press
// enters that section on its first card, and the hold ends on the seventh's
// first card.
// Each hold goes through holdReadingPresses, as Home's and Explore's do, and
// every repeat that revealed a stop must have jumped (Ruling 3F-23; plan 3I,
// Task 3I-3). A TV keeps the key's own rate; off one a press waits for its own
// frame while that is still due, and the suite prints how many did
// (realDelayAndFrame). Then, on a TV alone, U3 being a TV's,
// the suite writes one made-up recent, the query and five a's
// (SearchSteps.plant; Ruling 3T-53), and waits until the app's history holds it
// and the app is idle. From the grid's a, ten single presses
// along its top row, five Right and five Left, each timed from its key to the
// raster end of the first frame built after it, the frame that shows its
// focus; and ten OKs, five on a and five on Backspace, each timed so, the
// frame whose field shows the change. Each text the OKs make holds the
// planted recent, so the first OK's frame starts the edit's panel over the
// held results, and the fifth Backspace's frame, the query's text again, ends
// it: the suite checks each flip once the app is idle after its OK, outside
// the timed window. Each press must find its frame, and each list holds its
// ten times before it is sorted, so on a TV the suite fails unless it
// measured all twenty.
//
// The driver, test_driver/perf_driver.dart, writes the hold's timeline summary
// (search_hold_timeline), which tool/perf/compare.dart reads into
// search_hold.*, and the reported metrics to build/perf/: search_hold_frames,
// the frame recorder's cross-check of the hold, on every device, and on a TV
// search_key_to_focus and search_type, each p90_ms and max_ms. The hold
// records only the streams the timeline summary reads (Ruling F5), so that
// the whole hold fits in the trace (tool/perf/README.md, "The suites"). Right
// after the start it checks that the extension state is fresh
// (expectFreshExtensionState), so the set's seven entries are Search's alone,
// and fails naming what is not. SearchSteps takes the set and the history
// rows its confirm and its plant wrote off the app in a finally, whatever the
// test found, so the suites after it start fresh (M12), and stops its servers
// in a tear-down registered as soon as they are up (M6). The live binding's
// default timeout is Timeout.none, so the test passes its own: 6 minutes.
//
// It runs only through `flutter drive`, with the flags below. The 1J plan says
// why for each, in Global Constraints, "How the suites run"
// (docs/superpowers/redesign/phase-1/1j-performance-harness.md). On Android,
// --keep-app-running keeps the drive from uninstalling, as it ends, an app id
// it worked out before the build: on a fresh tree, the production app's. The
// force-stop then stops the app it leaves running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/search_dpad_hold_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/search_dpad_hold_test.dart -d macos
// ```

import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase;

import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusPressStats;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart'
    show findStop, focusedStopId, letterGridPath, press;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/search/presentation/search_screen.dart'
    show SearchScreen;

import '../support/plain_app.dart' show expectFreshExtensionState;
import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/search_hold_ends.dart';
import 'support/search_steps.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    "holding the D-pad along Search's first section and down through its "
    'sections ends where Ruling 3T-17 says, and on a TV a single press on the '
    'letter grid shows its focus, and an OK its text, in the next frame',
    (tester) async {
      final search = await SearchSteps.start();
      addTearDown(search.close);
      final app = await startApp(
        tester,
        binding,
        plainOrigins: search.plainOrigins,
        overrides: search.orderedOverrides,
      );
      expectAnimationsOn(tester, find.byType(AppShell));
      // Nothing installed before the set: its seven entries are Search's
      // alone, and a search reaches no host but the loopback's.
      await expectFreshExtensionState(app.container);
      try {
        await search.install(app.container);
        await search.warm();
        app.container.read(appNavigatorProvider).goTab(AppDestination.search);
        await search.confirmQuery();
        // The sections with hits, in the order Search shows them: the set's
        // seven, the first a package's of 20.
        final sections = search.sections;
        expect(
          sections,
          hasLength(7),
          reason: 'the set has seven sections with hits',
        );
        expect(
          sections.first.cards,
          SearchSteps.searchItems,
          reason: "the first section is a package's, of 20 cards",
        );
        // Where the hold ends on the device, and Down's count to get there
        // (Rulings 3T-17 and 3T-51), off a TV by the window's width, each stop
        // read on the sections Search shows once the hold is over.
        final tv = app.container.read(deviceFactsProvider).isTv;
        final width =
            tester.view.physicalSize.width / tester.view.devicePixelRatio;
        final ends = tv
            ? holdEnds.tv
            : width < holdWideFrom
            ? holdEnds.phone
            : holdEnds.wide;
        // What each press waits. Off a TV a Down that finds the next section
        // not built yet moves nothing, so there a press waits past its delay
        // for its own frame while that is still due, and is counted. A TV
        // keeps the key's own rate: a wait would slow the presses just when
        // frames fall behind, which is what its budget judges.
        var waited = 0;
        final wait = tv
            ? realDelay
            : (Duration time) =>
                  realDelayAndFrame(time, onLate: () => waited++);
        // The first section's first card, whatever first focus took as the
        // list landed, and the app idle.
        await SearchSteps.focusOn(tester, '${sections.first.group}.0');
        // Search's focus engine, found before the trace, so that no read of a
        // press walks the tree inside it: each hold reads every press's record
        // from it (Ruling 3F-23).
        final engine = FocusEngine.of(
          tester.element(find.byType(SearchScreen)),
        );
        await waitForIdle(binding);
        final recorder = FrameRecorder()..start();
        String? afterRight;
        late final List<FocusPressStats> rightPresses;
        late final List<FocusPressStats> downPresses;
        await binding.traceAction(
          () async {
            // The key's own press and 19 repeats: 20 presses, from card 0
            // along the section's 20 cards, onto its View all tile on a TV,
            // and off one to its last card, where the twentieth moves
            // nothing.
            rightPresses = await holdReadingPresses(
              tester,
              'R',
              repeats: 19,
              initialDelay: const Duration(milliseconds: 400),
              wait: wait,
              lastPress: () => engine.debugLastPress,
            );
            afterRight = focusedStopId();
            // From the first section down through the next six, to the
            // seventh, the list revealing each as it comes in: on a TV 5
            // repeats, six moves, a section each; off one 10, eleven moves,
            // each section's heading and then its first card, but in a wider
            // window the second section's first card alone.
            downPresses = await holdReadingPresses(
              tester,
              'D',
              repeats: ends.downRepeats,
              initialDelay: const Duration(milliseconds: 400),
              wait: wait,
              lastPress: () => engine.debugLastPress,
            );
          },
          streams: const ['Dart', 'Embedder', 'GC'],
          reportKey: 'search_hold_timeline',
        );
        final frames = await recorder.stop();
        // Said before anything is expected of the hold, so one that ends short
        // says it too.
        printWaited(
          'search_hold',
          waited: waited,
          presses: rightPresses.length + downPresses.length,
        );
        // Where the presses lead, each stop read on the sections Search
        // shows, by the device.
        expect(
          afterRight,
          search.stopOf(ends.right),
          reason:
              'Right held 19 repeats from the first card: on a TV onto the '
              "section's View all tile, off one to its twentieth card",
        );
        expect(
          focusedStopId(),
          search.stopOf(ends.down),
          reason:
              'Down held ${ends.downRepeats} repeats, each moving focus: on a '
              "TV onto the next section's first card, off one onto each "
              "section's heading and then its first card, in a wider window "
              "but for the second section's heading, to the seventh",
        );
        // Each hold judged press by press, once the trace is over (Ruling
        // 3F-23): every repeat that revealed a stop jumped, and at least one
        // revealed. A press that revealed nothing has nothing to judge.
        expectRepeatsJumped(
          rightPresses,
          reason: 'Right held along the first section',
        );
        expectRepeatsJumped(
          downPresses,
          reason: 'Down held through the sections',
        );
        expect(frames, isNotEmpty);
        // A cross-check of the driver's timeline summary, which stays the
        // source of search_hold.*.
        reportPerf(
          binding,
          'search_hold_frames',
          FrameStats.of(frames).toMetrics(),
        );

        if (tv) {
          // The made-up recent each text the OKs below make holds, written
          // and heard by the app's history before any timed press (Ruling
          // 3T-53): the panel holds a row from the first OK on, so its frame
          // starts the edit's panel over the held results, and the fifth
          // Backspace's, the query's text again, ends it.
          await search.plant();
          // Ten single presses along the grid's top row, from a: five Right
          // to f, then five Left back to a, each to the frame that shows its
          // focus.
          await SearchSteps.focusOn(tester, 'search-grid.a');
          await waitForIdle(binding);
          final timed = FrameRecorder()..start();
          final toFocusMs = <double>[];
          for (var i = 0; i < 10; i++) {
            final right = i < 5;
            final sent = Timeline.now;
            // A profile build can't look up a physical key that is not given.
            await tester.sendKeyEvent(
              right
                  ? LogicalKeyboardKey.arrowRight
                  : LogicalKeyboardKey.arrowLeft,
              platform: 'android',
              physicalKey: right
                  ? PhysicalKeyboardKey.arrowRight
                  : PhysicalKeyboardKey.arrowLeft,
            );
            final frame = await timed.firstFrameBuiltAfter(sent);
            expect(
              frame,
              isNotNull,
              reason:
                  'press ${i + 1} of 10: no frame was built within the 3 s '
                  'that FrameRecorder.firstFrameBuiltAfter waits after the key '
                  'was sent',
            );
            toFocusMs.add(
              (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) /
                  1000,
            );
            await waitForIdle(
              binding,
              quiet: const Duration(milliseconds: 300),
            );
            expect(
              focusedStopId(),
              'search-grid.${'abcdef'[right ? i + 1 : 9 - i]}',
              reason: 'press ${i + 1} of 10 moved focus one key along the row',
            );
          }
          // Ten OKs: five on a, each adding an a to the field's text, then,
          // Backspace reached untimed, five on it, each taking one off, each
          // to the frame whose field shows the change. The text was the
          // query's, confirmed above. The first OK's frame also starts the
          // edit's panel over the held results, the planted recent its row,
          // and the fifth Backspace's ends it, the results shown again.
          final typedFrom = app.container
              .read(searchScreenControllerProvider)
              .panel
              .text;
          final typeMs = <double>[];
          for (var i = 0; i < 10; i++) {
            if (i == 5) {
              await press(tester, letterGridPath('a', 'backspace'));
              await waitForIdle(binding);
              expect(
                focusedStopId(),
                'search-grid.backspace',
                reason: 'the grid walked from a to Backspace',
              );
            }
            final sent = Timeline.now;
            await tester.sendKeyEvent(
              LogicalKeyboardKey.select,
              platform: 'android',
              physicalKey: PhysicalKeyboardKey.enter,
            );
            final frame = await timed.firstFrameBuiltAfter(sent);
            expect(
              frame,
              isNotNull,
              reason:
                  'OK ${i + 1} of 10: no frame was built within the 3 s that '
                  'FrameRecorder.firstFrameBuiltAfter waits after the key was '
                  'sent',
            );
            typeMs.add(
              (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) /
                  1000,
            );
            await waitForIdle(binding);
            expect(
              app.container.read(searchScreenControllerProvider).panel.text,
              '$typedFrom${'a' * (i < 5 ? i + 1 : 9 - i)}',
              reason: 'OK ${i + 1} of 10 typed into the field',
            );
            // The two flips the OKs time, read once the app is idle, outside
            // the timed window, as search_tv_test's case of these OKs reads
            // their frames: OK 1 starts the edit's panel, the planted recent
            // its row, over the results, built still and offstage.
            if (i == 0) {
              expect(
                find.descendant(
                  of: findStop('search-panel.recent.0'),
                  matching: find.text(SearchSteps.planted),
                ),
                findsOneWidget,
                reason:
                    "OK 1 started the edit's panel, the planted recent its row",
              );
              expect(
                find.byKey(const ValueKey<String>('search-sections')),
                findsNothing,
                reason: 'OK 1 put the results offstage, under the panel',
              );
              expect(
                find.byKey(
                  const ValueKey<String>('search-sections'),
                  skipOffstage: false,
                ),
                findsOneWidget,
                reason: 'the results stay built under the panel',
              );
            }
            // Backspace 5, the query's text again, ends it: no panel row, and
            // the results back onstage.
            if (i == 9) {
              expect(
                findStop('search-panel.recent.0'),
                findsNothing,
                reason: "Backspace 5 ended the edit's panel",
              );
              expect(
                find.byKey(const ValueKey<String>('search-sections')),
                findsOneWidget,
                reason: 'Backspace 5 put the results back onstage',
              );
            }
          }
          await timed.stop();
          // Every press recorded its time: a statement beside an add that
          // dropped one would leave nine (Ruling 3T-57).
          expect(
            toFocusMs,
            hasLength(10),
            reason: 'each of the ten single presses recorded its time',
          );
          expect(
            typeMs,
            hasLength(10),
            reason: 'each of the ten OKs recorded its time',
          );
          toFocusMs.sort();
          typeMs.sort();
          reportPerf(binding, 'search_key_to_focus', {
            'p90_ms': toFocusMs[8],
            'max_ms': toFocusMs.last,
          });
          reportPerf(binding, 'search_type', {
            'p90_ms': typeMs[8],
            'max_ms': typeMs.last,
          });
        }
      } finally {
        await search.remove();
      }
      app.restore();
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
