// A keyboard on Explore while its rows land: a row shows its skeletons first, or why it
// failed, so its cards' focus group is there before its heading is a stop. The heading
// comes before the cards all the same (`kRowHeadingOrder`): Down goes from a row's cards
// to the next row, by its heading, and never back up. What has focus keeps it as rows
// come under it.
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfArtworkScope,
        PassThroughArtworkUrlResolver;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/features/explore/presentation/explore_screen.dart';

import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import 'support/explore_fakes.dart';

final _shown = exploreTmdbRow(20);

ExploreFeedState _page(ExploreRowLoad every, {int generation = 1}) =>
    exploreLive(
      tmdb: exploreModeFeed(
        ExploreMode.tmdb,
        hero: exploreTmdbHero(3),
        generation: generation,
        every: every,
      ),
    );

/// Explore on a window of [preset] with [state], and how to give it another.
Future<Future<void> Function(ExploreFeedState)> _pump(
  WidgetTester tester,
  FormFactorPreset preset,
  ExploreFeedState state,
) async {
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: const ExploreScreen(),
    ),
    preset: preset,
    overrides: exploreScreenOverrides(state: state),
  );
  await tester.pumpAndSettle();
  final feed = ProviderScope.containerOf(
    tester.element(find.byType(ExploreScreen)),
  ).read(exploreFeedProvider.notifier) as FixedExploreFeed;
  return (ExploreFeedState next) async {
    feed.emit(next);
    await tester.pumpAndSettle();
  };
}

Future<void> _focus(WidgetTester tester, String stop) async {
  final context = tester.element(find.byType(ExploreScreen));
  FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop);
  await tester.pumpAndSettle();
  expect(focusedStopId(), stop);
}

/// Where [presses] of [key] lead, one after the other, without the mode's prefix.
Future<List<String?>> _way(WidgetTester tester, String key, int presses) async {
  final way = <String?>[];
  for (var at = 0; at < presses; at++) {
    await press(tester, key);
    await tester.pumpAndSettle();
    way.add(focusedStopId()?.replaceFirst('explore-tmdb.', ''));
  }
  return way;
}

/// The way from the cards of the first row on, a heading and a card for each.
final _down = [
  for (var row = 1; row <= 4; row++) ...['$row.viewAll', '$row.0'],
];

void main() {
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    for (final (name, before) in <(String, ExploreRowLoad)>[
      ('loaded in sight', const ExploreRowLoading()),
      ('failed at first', const ExploreRowFailed(FailureReason.offline)),
    ]) {
      testWidgets(
        '${preset.name}, rows that $name: Down goes from the first row\'s cards '
        'through the heading and the cards of each, and Up back',
        (tester) async {
          final give = await _pump(tester, preset, _page(before));
          await give(_page(_shown));
          await _focus(tester, 'explore-tmdb.0.0');
          expect(await _way(tester, 'D', 8), _down);
          expect(await _way(tester, 'U', 8), [
            ..._down.reversed.skip(1),
            '0.0',
          ]);
        },
      );
    }

    testWidgets(
      '${preset.name}, focus on a card stays there as the rows under it '
      'land, and Down is right from it',
      (tester) async {
        ExploreFeedState page(ExploreRowLoad rest) => exploreLive(
          tmdb: exploreModeFeed(
            ExploreMode.tmdb,
            hero: exploreTmdbHero(3),
            rows: {0: _shown},
            every: rest,
          ),
        );
        final give = await _pump(
          tester,
          preset,
          _page(const ExploreRowLoading()),
        );
        await give(page(const ExploreRowLoading()));
        await _focus(tester, 'explore-tmdb.0.0');
        await give(page(_shown));
        expect(focusedStopId(), 'explore-tmdb.0.0');
        expect(await _way(tester, 'D', 8), _down);
      },
    );

    testWidgets(
      '${preset.name}, focus on Filters stays there as a filter loads '
      'every row again, and Down is right from there',
      (tester) async {
        final give = await _pump(tester, preset, _page(_shown));
        await _focus(tester, 'explore-filters');
        await give(_page(const ExploreRowLoading(), generation: 3));
        expect(focusedStopId(), 'explore-filters');
        await give(_page(_shown, generation: 3));
        expect(focusedStopId(), 'explore-filters');
        final way = await _way(tester, 'D', 12);
        // On a phone the hero's last stop stands far from the first heading, and Down
        // from there enters the row's cards.
        expect(way.skipWhile((stop) => stop != '0.0').take(5), [
          '0.0',
          ..._down.take(4),
        ], reason: '$way');
      },
    );
  }
}
