// Plan 4D (Task 4D-2a): what a title page needs of a Stremio meta beside its
// texts: how long it is, and which season a video that names none is in.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart' show StremioMeta;

StremioMeta _meta({Object? runtime, List<Object?>? videos, String? type}) =>
    StremioMeta.fromJson({
      'id': 'tt0111161',
      'type': type ?? 'series',
      'name': 'A title',
      'runtime': ?runtime,
      'videos': ?videos,
    });

Map<String, Object?> _video(int episode, {int? season}) => {
  'id': 'v$season:$episode',
  'name': 'Video $episode',
  'episode': episode,
  'season': ?season,
};

void main() {
  test('its length is the minutes in its runtime', () {
    const known = <Object?, int?>{
      '45 min': 45,
      '45min': 45,
      '1h 30min': 90,
      '1 h 30 m': 90,
      '2h': 120,
      '1 hr 5 mins': 65,
      '148 minutes': 148,
      '148': 148,
      148: 148,
      'PT1H30M': 90,
      '0 min': null,
      '0': null,
      '': null,
      'N/A': null,
      'long': null,
      '99999999999999999999': null,
      null: null,
    };
    for (final MapEntry(key: runtime, value: minutes) in known.entries) {
      expect(
        _meta(runtime: runtime).toMultimediaItem().duration,
        minutes,
        reason: '$runtime',
      );
    }
  });

  group('the seasons of a series', () {
    List<(int, int)> placesOf(List<Object?> videos, {String? type}) => [
      for (final episode in _meta(
        videos: videos,
        type: type,
      ).toMultimediaItem().episodes!)
        (episode.season, episode.episode),
    ];

    test('are one, season 1, when no video names any', () {
      expect(placesOf([_video(2), _video(1), _video(3)]), [
        (1, 1),
        (1, 2),
        (1, 3),
      ]);
    });

    test('are as named, and a video without one is a special', () {
      expect(
        placesOf([_video(1, season: 1), _video(1, season: 2), _video(7)]),
        [(0, 7), (1, 1), (2, 1)],
      );
    });

    test('are the Specials alone when every video says so', () {
      expect(placesOf([_video(1, season: 0), _video(2, season: 0)]), [
        (0, 1),
        (0, 2),
      ]);
    });
  });
}
