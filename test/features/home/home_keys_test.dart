// Plan 7C, Task 0 (Ruling 3E-57(e)): off a TV the arrows reach every heading and
// every card of Home, and go through a row as it looks (`rowGroupOf`): Down goes
// from the hero to a row's heading, from there to its cards, and on to the next
// row's heading, and Up back the same way. From a card that no heading lies over
// Down enters the next row's cards. Where the hold suite's Down ends off a TV
// (home_dpad_hold_test) follows from it.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfArtworkScope, NfToastHost, PassThroughArtworkUrlResolver;
import 'package:sky_data/sky_data.dart' show ForYouTitle;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, hold, press;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatchingItem;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show SyncedProgressState, SyncedShown, SyncedSignedOut;
import 'package:skystream/features/home/home.dart';

import '../../../integration_test/perf/support/home_steps.dart'
    show focusOnHome;
import '../../common/for_you/support/for_you_fakes.dart' show suggestion;
import '../../common/home/support/home_fakes.dart';
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import 'support/home_screen_fakes.dart';

/// Pumps Home laid out like [preset], Alpha's [sections] rows of [items] titles
/// under [continueWatching] and the synced row [synced], and settles it.
Future<void> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.desktop,
  int sections = 3,
  int items = 12,
  List<ContinueWatchingItem> continueWatching = const [],
  SyncedProgressState synced = const SyncedSignedOut(),
  List<ForYouTitle> forYou = const [],
}) async {
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: HomeScreen(openPicker: (_, {required choice}) async => null),
      ),
    ),
    preset: preset,
    overrides: [
      ...homeScreenOverrides(
        choice: HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: rowsFeed(sections: sections, items: items),
        continueWatching: continueWatching,
        synced: synced,
        forYou: forYou,
      ),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ],
  );
  await tester.pumpAndSettle();
}

/// Presses the keys of [way] one after the other, and fails unless each led to
/// its stop. Every stop is read before any is judged, so a failure shows the
/// whole way.
Future<void> _expectWay(WidgetTester tester, List<(String, String)> way) async {
  final met = <(String, String?)>[];
  for (final (key, _) in way) {
    await press(tester, key);
    await tester.pumpAndSettle();
    met.add((key, focusedStopId()));
  }
  expect(met, way);
}

void main() {
  // The app's own letters: how far a heading reaches decides where Down goes.
  setUpAll(loadAppTestFonts);

  testWidgets('with the arrows alone a keyboard goes down from the hero through '
      'the heading and the cards of each row, and back up', (tester) async {
    await _pump(tester);
    await _expectWay(tester, [
      ('D', 'home-pill'),
      ('D', 'home-hero.art'),
      ('D', 'home-hero.play'),
      for (var row = 0; row < 3; row++) ...[
        ('D', 'home-row.$row.viewAll'),
        ('D', 'home-row.$row.0'),
      ],
      for (var row = 2; row >= 0; row--) ...[
        ('U', 'home-row.$row.viewAll'),
        ('U', row > 0 ? 'home-row.${row - 1}.0' : 'home-hero.play'),
      ],
      // Along a row, and from a card far from any heading: the next row's
      // cards, on the one left there. Up again it is the row's own heading, and
      // over that the card left in the row above.
      ('D', 'home-row.0.viewAll'),
      ('D', 'home-row.0.0'),
      for (var card = 1; card <= 5; card++) ('R', 'home-row.0.$card'),
      ('D', 'home-row.1.0'),
      ('R', 'home-row.1.1'),
      ('L', 'home-row.1.0'),
      ('U', 'home-row.1.viewAll'),
      ('U', 'home-row.0.5'),
      ('U', 'home-row.0.viewAll'),
      ('U', 'home-hero.play'),
    ]);
  });

  testWidgets('Continue watching is walked too: its cards, its Clear all over '
      'them, and the next heading', (tester) async {
    await _pump(
      tester,
      sections: 2,
      continueWatching: [continueItem(at: 3), continueItem(at: 2)],
    );
    await _expectWay(tester, [
      ('D', 'home-pill'),
      ('D', 'home-hero.art'),
      ('D', 'home-hero.play'),
      ('D', 'home-continue.0'),
      ('D', 'home-row.0.viewAll'),
      ('D', 'home-row.0.0'),
      ('U', 'home-row.0.viewAll'),
      ('U', 'home-continue.0'),
      ('U', 'home-continue.action'),
      ('D', 'home-continue.0'),
      ('R', 'home-continue.1'),
      ('U', 'home-continue.action'),
      ('U', 'home-hero.play'),
    ]);
  });

  // Where home_dpad_hold_test's Down ends off a TV: from the synced row's
  // twentieth card, two presses for each provider row, its heading and then its
  // first card. Two ends are right, the tenth row's heading and its first card,
  // since the first Down decides between them. The twentieth card stands at the
  // window's right edge and the first heading at its left: in a narrow phone the
  // heading is near enough and Down takes it, and in a wider window it lies too
  // far to the side, so Down takes the row's first card, one stop further. The
  // turn is between 393 and 411 dp here.
  const phone = FormFactorPreset.phonePortrait;
  const desktop = FormFactorPreset.desktop;
  for (final (window, preset, first) in const [
    (Size(360, 780), phone, 'viewAll'),
    (Size(393, 852), phone, 'viewAll'),
    (Size(411, 914), phone, '0'),
    (Size(440, 956), phone, '0'),
    (Size(600, 960), desktop, '0'),
    (Size(744, 1133), desktop, '0'),
    (Size(800, 1280), desktop, '0'),
    (Size(1280, 720), desktop, '0'),
    (Size(1728, 1000), desktop, '0'),
  ]) {
    testWidgets('in a window of ${window.width.round()} x '
        '${window.height.round()} Down held 18 repeats from the end of the '
        'synced row walks from home-row.0.$first to home-row.9.$first', (
      tester,
    ) async {
      await _pump(
        tester,
        preset: preset,
        sections: 12,
        items: 20,
        synced: SyncedShown(
          items: [
            for (var id = 1; id <= 20; id++)
              syncedItem(id: id, title: 'Stand-in Film $id'),
          ],
          fetchedAt: DateTime.utc(2026, 11, 26, 10),
        ),
      );
      tester.view.physicalSize = window * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      await focusOnHome(tester, 'home-synced.0');
      await tester.pumpAndSettle();
      final landed = <String?>[];
      Future<void> drawn(Duration time) async {
        await tester.pump();
        await tester.pump(time);
        landed.add(focusedStopId());
      }

      await hold(tester, 'R', repeats: 19, wait: drawn);
      expect(landed.last, 'home-synced.19');
      landed.clear();
      await hold(tester, 'D', repeats: 18, wait: drawn);
      expect(landed, [
        'home-row.0.$first',
        if (first == 'viewAll') 'home-row.0.0',
        for (var row = 1; row < 9; row++) ...[
          'home-row.$row.viewAll',
          'home-row.$row.0',
        ],
        'home-row.9.viewAll',
        if (first == '0') 'home-row.9.0',
      ]);
      await tester.pumpAndSettle();
    });
  }
  testWidgets(
    '"For you" is walked as a row of a provider is: its View all, its '
    'cards, and the next heading',
    (tester) async {
      await _pump(
        tester,
        sections: 1,
        forYou: [for (var id = 1; id <= 12; id++) suggestion(id)],
      );
      await _expectWay(tester, [
        ('D', 'home-pill'),
        ('D', 'home-hero.art'),
        ('D', 'home-hero.play'),
        ('D', 'home-for-you.viewAll'),
        ('D', 'home-for-you.0'),
        ('R', 'home-for-you.1'),
        ('D', 'home-row.0.viewAll'),
        ('D', 'home-row.0.0'),
        ('U', 'home-row.0.viewAll'),
        ('U', 'home-for-you.1'),
        ('U', 'home-for-you.viewAll'),
        ('U', 'home-hero.play'),
      ]);
    },
  );
}
