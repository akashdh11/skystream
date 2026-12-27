import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_title_band.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

/// What the top bar says it is playing.
///
/// The whole of what was chosen - the film, or the series *and* the episode
/// inside it - because a viewer scanning the bar is checking they are in the
/// right place, and a series title alone does not answer that on episode nine.
/// The film or the series has the first line, and the episode the one below it.
/// The source is named in the panel of the sources.
///
/// Each line ends in an ellipsis where it has no room, so the order inside the
/// second is load-bearing: the numbering, then the episode's own name.
void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  MultimediaItem series(List<Episode> episodes) => MultimediaItem(
    title: 'Legend of Exorcism',
    url: 'https://example.com/show',
    posterUrl: '',
    contentType: MultimediaContentType.series,
    episodes: episodes,
    provider: 'Remote',
  );

  Episode ep(int season, int number, {String name = ''}) => Episode(
    name: name,
    url: 'https://example.com/s${season}e$number.mp4',
    season: season,
    episode: number,
  );

  /// The lines of the title as they are drawn, and nothing over them.
  String title(WidgetTester tester) => [
    for (final line in tester.widgetList<Text>(
      find.descendant(
        of: find.descendant(
          of: find.byKey(PlayerKeys.topBar),
          matching: find.byType(PlayerTitleBand),
        ),
        matching: find.byType(Text),
      ),
    ))
      line.data!,
  ].join('\n');

  testWidgets('a film is its own title, and nothing is invented over it', (
    tester,
  ) async {
    await pumpPlayer(tester);
    await sendFirstFrame(tester);

    expect(title(tester), 'Channel One');

    await sendEvent(tester, snapshot(state: 'paused'));
  }, variant: texturePlatform);

  testWidgets('a film filed as a one-episode show is still just its title', (
    tester,
  ) async {
    // Plugins hand a film back as a single episode, and the bar read
    // "A Film · S1 E1 · Full Movie".
    final only = ep(1, 1, name: 'Full Movie');
    await pumpPlayer(
      tester,
      item: MultimediaItem(
        title: 'A Film',
        url: 'https://example.com/film',
        posterUrl: '',
        contentType: MultimediaContentType.movie,
        episodes: [only],
        provider: 'Remote',
      ),
      episode: only,
      videoUrl: only.url,
    );
    await sendFirstFrame(tester);

    expect(title(tester), 'A Film');

    await sendEvent(tester, snapshot(state: 'paused'));
  }, variant: texturePlatform);

  testWidgets('a series carries its episode in the title', (tester) async {
    final episodes = <Episode>[
      ep(1, 1, name: 'A Fated Meeting'),
      ep(1, 2, name: "Hongjun Encounters Jinglong in Chang'an"),
    ];
    await pumpPlayer(
      tester,
      item: series(episodes),
      episode: episodes[1],
      videoUrl: episodes[1].url,
    );
    await sendFirstFrame(tester);

    expect(
      title(tester),
      "Legend of Exorcism\nS1 E2 · Hongjun Encounters Jinglong in Chang'an",
      reason: 'series, then numbering, then the episode name, in that order',
    );

    await sendEvent(tester, snapshot(state: 'paused'));
  }, variant: texturePlatform);

  testWidgets('numbering a plugin never filled in is left out', (tester) async {
    // A great many plugins hand back zeroes, and `S0 E0` is worse than saying
    // nothing at all.
    final episodes = <Episode>[ep(0, 0, name: 'Pilot')];
    await pumpPlayer(
      tester,
      item: series(episodes),
      episode: episodes.first,
      videoUrl: episodes.first.url,
    );
    await sendFirstFrame(tester);

    expect(title(tester), 'Legend of Exorcism\nPilot');

    await sendEvent(tester, snapshot(state: 'paused'));
  }, variant: texturePlatform);

  testWidgets('an episode with no name of its own is just the numbering', (
    tester,
  ) async {
    final episodes = <Episode>[ep(2, 7)];
    await pumpPlayer(
      tester,
      item: series(episodes),
      episode: episodes.first,
      videoUrl: episodes.first.url,
    );
    await sendFirstFrame(tester);

    expect(title(tester), 'Legend of Exorcism\nS2 E7');

    await sendEvent(tester, snapshot(state: 'paused'));
  }, variant: texturePlatform);
}
