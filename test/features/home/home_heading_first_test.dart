// A keyboard on Home as its rows change: the heading of a provider's row is a stop only
// while the row has more titles than the window shows, so it may become one after the
// cards. It comes before them all the same (`kRowHeadingOrder`): Down goes from a row's
// cards to the next row, by its heading, and never back up. What has focus keeps it.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncData, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfArtworkScope,
        NfToastHost,
        PassThroughArtworkUrlResolver;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/features/home/home.dart';

import '../../common/home/support/home_fakes.dart';
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import 'support/home_screen_fakes.dart';

/// Home on a window of [preset] with [feed], and how to give it another.
Future<Future<void> Function(HomeFeedState)> _pump(
  WidgetTester tester,
  FormFactorPreset preset,
  HomeFeedState feed,
) async {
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
        feed: feed,
        continueWatching: const [],
      ),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ],
  );
  await tester.pumpAndSettle();
  final notifier = ProviderScope.containerOf(
    tester.element(find.byType(HomeScreen)),
  ).read(homeFeedProvider.notifier) as FixedHomeFeed;
  return (HomeFeedState next) async {
    notifier.emit(next);
    await tester.pumpAndSettle();
  };
}

Future<void> _focus(WidgetTester tester, String stop) async {
  final context = tester.element(find.byType(HomeScreen));
  FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop);
  await tester.pumpAndSettle();
  expect(focusedStopId(), stop);
}

/// Where [presses] of Down lead, one after the other.
Future<List<String?>> _down(WidgetTester tester, int presses) async {
  final way = <String?>[];
  for (var at = 0; at < presses; at++) {
    await press(tester, 'D');
    await tester.pumpAndSettle();
    way.add(focusedStopId());
  }
  return way;
}

/// The way through the rows [from] on, a heading and a card for each.
List<String> _rows(int from) => [
  for (var row = from; row < 4; row++) ...[
    'home-row.$row.viewAll',
    'home-row.$row.0',
  ],
];

void main() {
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    testWidgets('${preset.name}, focus on the provider stays there as another '
        "provider's rows load and land, and Down goes through the heading and the "
        'cards of each', (tester) async {
      final give = await _pump(tester, preset, rowsFeed(sections: 5));
      await _focus(tester, 'home-pill');
      await give(
        HomeFeedShown(
          providerId: alphaBase.id,
          name: alphaBase.name,
          phase: HomeFeedPhase.restoring,
        ),
      );
      expect(focusedStopId(), 'home-pill');
      await give(rowsFeed(sections: 5));
      expect(focusedStopId(), 'home-pill');
      final way = await _down(tester, 12);
      // On a phone the hero's last stop stands far from the first heading, and Down
      // from there enters the row's cards.
      expect(way.skipWhile((stop) => stop != 'home-row.0.0').take(7), [
        'home-row.0.0',
        ..._rows(1),
      ], reason: '$way');
    });
  }

  testWidgets(
    'focus on a card stays there as Refresh brings more titles than the '
    'window shows, and Down is right from it',
    (tester) async {
      final give = await _pump(
        tester,
        FormFactorPreset.desktop,
        rowsFeed(sections: 5, items: 4),
      );
      await _focus(tester, 'home-row.0.0');
      await give(rowsFeed(sections: 5));
      expect(focusedStopId(), 'home-row.0.0');
      expect(await _down(tester, 6), _rows(1));
    },
  );

  testWidgets(
    'focus on a card stays there as the window gets too narrow for the '
    'row, and Down is right from it',
    (tester) async {
      await _pump(
        tester,
        FormFactorPreset.desktop,
        rowsFeed(sections: 5, items: 5),
      );
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(1600, 1000);
      await tester.pumpAndSettle();
      await _focus(tester, 'home-row.0.0');
      expect(await _down(tester, 1), [
        'home-row.1.0',
      ], reason: 'all titles are in sight, so no heading opens a page');
      await _focus(tester, 'home-row.0.0');
      tester.view.physicalSize = const Size(700, 1000);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'home-row.0.0');
      expect(await _down(tester, 6), _rows(1));
    },
  );
}
