// A season's episodes on the page, twenty at a time (plan 4C, Task 4C-1): what
// a row says, and the way on under the last of them (4C-R8). Which twenty are
// shown is title_shelf_range_test.dart's to test, and a TV's cards are
// title_tv_episodes_test.dart's.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/features/title/presentation/episode_card.dart'
    show EpisodeCard;
import 'package:skystream/features/title/presentation/episode_list.dart';
import 'package:skystream/features/title/presentation/episode_tools.dart';

import 'support/sources_fakes.dart';
import 'support/watch_fakes.dart';

final _long = skyLoaded(episodes: episodesAt('https://site.test', 45));

/// The same, but that the names from the 21st on take several lines.
final _wordy = skyLoaded(
  episodes: [
    for (var n = 1; n <= 45; n++)
      Episode(
        name: n > 20 ? 'The long way round to the harbor, ' * 3 : 'Name $n',
        url: 'https://site.test/$n',
        season: 1,
        episode: n,
      ),
  ],
);

void main() {
  /// The list of the page.
  Finder scrollable() => find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      )
      .first;

  for (final (which, loaded) in [('', _long), (', higher ones too', _wordy)]) {
    testWidgets('the button under the last opens the next twenty in their '
        'place$which', (tester) async {
      await pumpLoadedTitle(tester, loaded: loaded, calls: FakeSourcesCalls());
      expect(findStop('title-episode-1-1'), findsOneWidget);
      for (final (says, first) in [
        ('Episodes 21–40', 21),
        ('Episodes 41–45', 41),
      ]) {
        await tester.scrollUntilVisible(
          findStop(nextEpisodesStop),
          300,
          scrollable: scrollable(),
        );
        expect(find.text(says), findsOneWidget);
        // It may show by a line of it so far.
        await tester.ensureVisible(findStop(nextEpisodesStop));
        await tester.pump();
        await tester.tap(findStop(nextEpisodesStop));
        await tester.pumpAndSettle();
        expect(findStop('title-episode-1-${first - 1}'), findsNothing);
        // Its heading stands under the page's bar, and not behind it; that of a
        // short one as high as the page goes.
        final position = tester.state<ScrollableState>(scrollable()).position;
        final bar = tester.getRect(findStop('title-back')).bottom;
        expect(
          tester.getRect(find.byType(EpisodeTools)).top,
          position.pixels < position.maxScrollExtent
              ? inInclusiveRange(bar, bar + 60)
              : greaterThanOrEqualTo(bar),
        );
      }
      await tester.scrollUntilVisible(
        findStop('title-episode-1-45'),
        300,
        scrollable: scrollable(),
      );
      expect(findStop(nextEpisodesStop), findsNothing);
    });
  }

  testWidgets('a row says what its episode is called, and how it stands with '
      'the person', (tester) async {
    final loaded = skyLoaded(
      episodes: [
        for (var n = 1; n <= 3; n++)
          Episode(
            name: 'Name $n',
            url: 'https://site.test/$n',
            season: 1,
            episode: n,
            runtime: 60,
          ),
      ],
    );
    final history = FakeHistory();
    await pumpLoadedTitle(
      tester,
      loaded: loaded,
      calls: FakeSourcesCalls(),
      history: history,
    );
    await makeTall(tester);
    expect(find.text('1. Name 1'), findsOneWidget);
    expect(find.text('60 min'), findsNWidgets(3));
    history.row.say(rowOf(loaded.item.url, loaded.item.episodes![1]));
    await tester.pumpAndSettle();
    // Resume says it too.
    expect(
      find.descendant(
        of: find.byType(EpisodeCard),
        matching: find.text('36 min left'),
      ),
      findsOneWidget,
    );
    expect(find.text('60 min'), findsNWidgets(3));
  });
}
