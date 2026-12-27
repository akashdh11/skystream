// What finding a long title's downloads among its episodes costs (plan 5B, title_watch.dart). It measures time, so it
// stands in a file of its own, which tool/check.sh runs after the rest, alone.
@Tags(['alone'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/downloads/title_watch.dart';

import 'support/download_bench.dart';

void main() {
  test('ten thousand entries that are all saved are found in one go, also by '
      'their address alone', () {
    // Each looked for among all the others, this took many seconds.
    final item = seriesOf(
      1,
      episodes: [
        for (var number = 1; number <= 10000; number++) episodeOf(number),
      ],
    );
    final rows = [
      for (final episode in item.episodes!)
        DownloadRow(
          taskId: episode.url,
          key: (title: item.url, episode: '1:${episode.episode}:none'),
          titleUrl: item.url,
          title: item.title,
          posterUrl: '',
          contentType: item.contentType,
          episode: DownloadEpisode.fromEpisode(episode),
          phase: DownloadPhase.done,
          createdAtMs: 0,
        ),
    ];
    final unread = MultimediaItem(title: '', url: item.url, posterUrl: '');
    final clock = Stopwatch()..start();
    expect(TitleEntries(item).among(rows), hasLength(10000));
    expect(TitleEntries(unread).among(rows), hasLength(10000));
    expect(clock.elapsed, lessThan(const Duration(seconds: 1)));
  });
}
