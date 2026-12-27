// The wait Home's and Explore's hold suites give each press off a TV
// (realDelayAndFrame, integration_test/perf/support/perf_report.dart; plan 3F's
// final review, lens C's finding 1), on the host, where a case draws each frame
// itself and so can draw it late.
//
// - The wait takes its delay, and then waits for the frame of the press just
//   made while that frame is still due. A frame drawn in time leaves nothing to
//   wait for, and neither does a press that needs none, for which it asks for
//   no frame.
// - On a phone that draws a frame in time for every sixth Down alone, one for
//   each three rows, as a row takes two presses there, both suites' holds, over the real screens, end where the suites expect them to,
//   and each repeat still jumps. With realDelay, the key's own rate, both end
//   short, as Explore's did on a phone under load: off a TV a Down that finds
//   the next row not built yet moves nothing.
//
// The suites pass the wait to holdReadingPresses, which these cases hold with
// too, and put focus on each hold's first stop as the suites do. A TV takes
// realDelay (perf_suites_test.dart pins which device takes which).
import 'dart:async' show unawaited;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusPressStats,
        NfArtworkScope,
        PassThroughArtworkUrlResolver;
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show SyncedShown;
import 'package:skystream/features/explore/explore.dart' show ExploreScreen;
import 'package:skystream/features/home/home.dart' show HomeScreen;

import '../../integration_test/perf/support/explore_hold_ends.dart';
import '../../integration_test/perf/support/explore_steps.dart';
import '../../integration_test/perf/support/held_presses.dart';
import '../../integration_test/perf/support/home_steps.dart';
import '../../integration_test/perf/support/perf_report.dart';
import '../common/home/support/home_fakes.dart' show alphaBase;
import '../features/explore/support/explore_fakes.dart';
import '../features/home/support/home_screen_fakes.dart';
import '../support/app_golden.dart' show pumpAppScreen;
import '../support/silent_cache_manager.dart' show SilentCacheManager;

/// What a hold waits after each of its presses.
typedef _Wait = Future<void> Function(Duration time);

/// The time between a held key's repeats.
const _rate = Duration(milliseconds: 50);

/// A hold on a phone, over a screen with every row it walks.
typedef _Hold = ({
  Widget screen,
  List<Override> overrides,
  Future<void> Function(WidgetTester tester) start,
  String afterRight,
  int downRepeats,
  String afterDown,
  String short,
});

/// Explore's: TMDB mode, eight rows of 20 cards.
_Hold _explore() {
  final ends = exploreHoldEnds.offTv;
  return (
    screen: const ExploreScreen(),
    overrides: exploreScreenOverrides(
      state: exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          hero: exploreTmdbHero(3),
          every: exploreTmdbRow(20),
        ),
      ),
    ),
    start: (tester) => ExploreSteps.focusOn(tester, 'explore-tmdb.0.0'),
    afterRight: 'explore-tmdb.${ends.right.row}.${ends.right.kind}',
    downRepeats: ends.downRepeats,
    afterDown: 'explore-tmdb.${ends.down.row}.${ends.down.kind}',
    short: 'explore-tmdb.5.0',
  );
}

/// Home's: the synced row's 20 cards, then 12 provider rows of 20.
_Hold _home() => (
  screen: const HomeScreen(),
  overrides: homeScreenOverrides(
    choice: HomeChosen(alphaBase.id),
    view: const AsyncData(HomeProviders([alphaBase])),
    feed: rowsFeed(sections: 12),
    continueWatching: const [],
    synced: SyncedShown(
      items: [
        for (var id = 1; id <= 20; id++)
          syncedItem(id: id, title: 'Stand-in Film $id'),
      ],
      fetchedAt: DateTime.utc(2026, 11, 26, 10),
    ),
  ),
  start: (tester) => focusOnHome(tester, 'home-synced.0'),
  afterRight: 'home-synced.19',
  downRepeats: 18,
  afterDown: 'home-row.9.viewAll',
  short: 'home-row.5.viewAll',
);

/// [wait] on a phone that draws in time for every [every]th press alone: the
/// frame of any other press comes only once its delay is over, and only while
/// [wait] still waits. A press that doesn't wait leaves its frame to a later
/// one's.
_Wait _drawnFor(WidgetTester tester, _Wait wait, {required int every}) {
  var press = 0;
  return (time) async {
    press++;
    var over = false;
    unawaited(wait(time).whenComplete(() => over = true));
    if (press % every == 0) await tester.pump();
    // The time passes, and nothing is drawn.
    await tester.binding.delayed(time);
    if (over) return;
    await tester.pump();
    if (!over) fail('press $press still waits, its own frame drawn');
  };
}

/// Holds Right and then Down over [hold]'s screen as its suite does, on a
/// phone of CI's pixel_6 size, each press followed by [wait]: a frame in time
/// for every Right, and for every sixth Down alone. Gives the stop each hold
/// ended on, and Down's presses.
Future<({String? afterRight, String? afterDown, List<FocusPressStats> downs})>
_walk(WidgetTester tester, _Hold hold, _Wait wait) async {
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: hold.screen,
    ),
    overrides: hold.overrides,
  );
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.625;
  // The controller's state lands, and is drawn.
  await tester.pump();
  await tester.pump();
  await hold.start(tester);
  await tester.pumpAndSettle();
  final engine = FocusEngine.of(
    tester.element(find.byType(hold.screen.runtimeType)),
  );
  Future<List<FocusPressStats>> held(
    String direction,
    int repeats, {
    required int every,
  }) => holdReadingPresses(
    tester,
    direction,
    repeats: repeats,
    initialDelay: const Duration(milliseconds: 400),
    wait: _drawnFor(tester, wait, every: every),
    lastPress: () => engine.debugLastPress,
  );
  await held('R', 19, every: 1);
  final afterRight = focusedStopId();
  final downs = await held('D', hold.downRepeats, every: 6);
  return (afterRight: afterRight, afterDown: focusedStopId(), downs: downs);
}

void main() {
  group('realDelayAndFrame', () {
    /// A box to ask for a frame from, drawn once.
    Future<Element> pumpBox(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
      return tester.element(find.byType(SizedBox));
    }

    testWidgets('waits its delay, then for a frame that is still due, and '
        'says so', (tester) async {
      final box = await pumpBox(tester);
      var late = 0;
      var over = false;
      box.markNeedsBuild();
      unawaited(
        realDelayAndFrame(
          _rate,
          onLate: () => late++,
        ).whenComplete(() => over = true),
      );
      await tester.binding.delayed(_rate);
      expect((over, late), (false, 1), reason: 'the frame is still due');
      await tester.pump();
      expect((over, late), (true, 1), reason: 'the frame is drawn');
    });

    testWidgets('waits its delay alone when the frame was drawn in time, '
        'though another is due by then', (tester) async {
      final box = await pumpBox(tester);
      var late = 0;
      var over = false;
      box.markNeedsBuild();
      unawaited(
        realDelayAndFrame(
          _rate,
          onLate: () => late++,
        ).whenComplete(() => over = true),
      );
      await tester.pump(_rate ~/ 2);
      box.markNeedsBuild();
      expect(over, isFalse, reason: 'its delay is not over');
      await tester.binding.delayed(_rate ~/ 2);
      expect((over, late), (true, 0));
      await tester.pump();
    });

    testWidgets('waits its delay alone when no frame is due, and asks for '
        'none', (tester) async {
      await pumpBox(tester);
      var late = 0;
      var over = false;
      unawaited(
        realDelayAndFrame(
          _rate,
          onLate: () => late++,
        ).whenComplete(() => over = true),
      );
      await tester.binding.delayed(_rate);
      expect((over, late), (true, 0));
      expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    });
  });

  group('on a phone that draws in time for every sixth Down alone,', () {
    for (final (suite, holdOf) in [
      ("Explore's", _explore),
      ("Home's", _home),
    ]) {
      testWidgets('$suite hold ends on its last row when each press waits for '
          'its own frame, and every repeat jumps', (tester) async {
        final hold = holdOf();
        var waited = 0;
        final walk = await _walk(
          tester,
          hold,
          (time) => realDelayAndFrame(time, onLate: () => waited++),
        );
        expect(
          (walk.afterRight, walk.afterDown),
          (hold.afterRight, hold.afterDown),
        );
        // Five of each six Downs waited, and no Right.
        final presses = hold.downRepeats + 1;
        expect(walk.downs, hasLength(presses));
        expect(waited, presses - presses ~/ 6);
        expectRepeatsJumped(walk.downs, reason: 'Down held, frames late');
        await tester.pumpAndSettle();
        expect(focusedStopId(), hold.afterDown, reason: 'and focus stays');
      });

      testWidgets("$suite hold ends short at the key's own rate", (
        tester,
      ) async {
        final hold = holdOf();
        final walk = await _walk(tester, hold, realDelay);
        expect(
          (walk.afterRight, walk.afterDown),
          (hold.afterRight, hold.short),
          reason:
              'the phone these cases make is slow enough to lose a press, so '
              'the case above shows what the wait does',
        );
        await tester.pumpAndSettle();
      });
    }
  });
}
