import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';

void main() {
  test('the old path still names every type the player and the app use', () {
    final item = MultimediaItem(
      title: 'Show',
      url: 'https://example.test/show',
      posterUrl: 'p',
      contentType: MultimediaContentType.series,
      status: ShowStatus.ongoing,
      cast: [Actor(name: 'Lead')],
      trailers: [Trailer(url: 'https://example.test/t')],
      nextAiring: NextAiring(episode: 2, unixTime: 0),
      seasonNames: const [SeasonName(season: 1)],
      episodes: [
        Episode(
          name: 'One',
          url: 'https://example.test/1',
          dubStatus: DubStatus.dubbed,
        ),
      ],
      streams: [
        StreamResult(
          url: 's',
          source: 'Main',
          subtitles: [SubtitleFile(url: 'v', label: 'English')],
        ),
      ],
    );
    expect(MultimediaItem.fromJson(item.toJson()), item);
    expect(parseStreamQuality('1080p'), 1080);
  });
}
