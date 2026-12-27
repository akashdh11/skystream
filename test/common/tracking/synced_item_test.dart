// A synced card's value (plan 3H, Task 3H-3a; Ruling 3H-5): equal by every
// field, its playback ids item by item, and its text names its target's kind
// and id, its progress, an episode's S E and how many playback ids it holds,
// never its title or its poster's address (Ruling 3H-9). Every title, id and
// address is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind, TmdbTitle;
import 'package:skystream/common/tracking/synced_item.dart';

/// When the episode below was paused: made up.
final _pausedAt = DateTime.utc(2026, 12, 2, 9, 30);

/// An episode's card, with any field given changed.
SyncedItem _episode({
  TmdbTitle target = const TmdbTitle(
    TmdbKind.tv,
    1003,
    name: 'Stand-in Series 1003',
  ),
  String title = 'Stand-in Series 1003',
  List<int> playbackIds = const [103, 102, 101],
  String? posterUrl = 'https://images.example.test/w500/poster/t1003.png',
  double progress = 0.625,
  int? season = 2,
  int? episode = 5,
  String? imdbId = 'tt910001003',
  DateTime? pausedAt,
}) => SyncedItem(
  target: target,
  title: title,
  playbackIds: playbackIds,
  posterUrl: posterUrl,
  progress: progress,
  season: season,
  episode: episode,
  imdbId: imdbId,
  pausedAt: pausedAt ?? _pausedAt,
);

void main() {
  test('equal by every field, each list item by item', () {
    final item = _episode();
    // Equal lists that are other objects: equal by value, item by item.
    final same = _episode(playbackIds: [103, 102, 101]);
    expect(same, item);
    expect(same.hashCode, item.hashCode);

    // Each field changed alone makes another value.
    final others = {
      'target': _episode(
        target: const TmdbTitle(
          TmdbKind.tv,
          1004,
          name: 'Stand-in Series 1003',
        ),
      ),
      "target's kind": _episode(
        target: const TmdbTitle(
          TmdbKind.movie,
          1003,
          name: 'Stand-in Series 1003',
        ),
      ),
      "target's name": _episode(
        target: const TmdbTitle(TmdbKind.tv, 1003, name: 'Another'),
      ),
      'title': _episode(title: 'Stand-in Series 1003 (2026)'),
      'playbackIds, one more': _episode(
        playbackIds: const [103, 102, 101, 100],
      ),
      'playbackIds, one fewer': _episode(playbackIds: const [103, 102]),
      'playbackIds, in another order': _episode(
        playbackIds: const [101, 102, 103],
      ),
      'posterUrl': _episode(
        posterUrl: 'https://images.example.test/w500/poster/t1004.png',
      ),
      'no posterUrl': _episode(posterUrl: null),
      'progress': _episode(progress: 0.626),
      'season': _episode(season: 1),
      'no season': _episode(season: null),
      'episode': _episode(episode: 6),
      'no episode': _episode(episode: null),
      'imdbId': _episode(imdbId: 'tt910001004'),
      'no imdbId': _episode(imdbId: null),
      'pausedAt': _episode(
        pausedAt: _pausedAt.add(const Duration(microseconds: 1)),
      ),
    };
    for (final MapEntry(key: field, value: other) in others.entries) {
      expect(other == item, isFalse, reason: field);
      expect(item == other, isFalse, reason: field);
    }
  });

  test('its toString names its target, progress, S E and playback count, and '
      'no title', () {
    final episode = _episode().toString();
    for (final named in ['tv', '1003', '0.625', 'S2 E5', '3 playback ids']) {
      expect(episode, contains(named));
    }
    final film = SyncedItem(
      target: const TmdbTitle(TmdbKind.movie, 7, name: 'Stand-in Film 7'),
      title: 'Stand-in Film 7',
      playbackIds: const [104],
      posterUrl: 'https://images.example.test/w500/poster/m7.png',
      progress: 0.4,
      imdbId: 'tt900000007',
      pausedAt: _pausedAt,
    ).toString();
    for (final named in ['movie', '7', '0.4', '1 playback id']) {
      expect(film, contains(named));
    }
    expect(film, isNot(contains(' E')), reason: 'a film has no S E');
    // No title, no name and no address, in either.
    for (final text in [episode, film]) {
      for (final held in ['Stand-in', 'example.test', 'poster', 'http']) {
        expect(text, isNot(contains(held)));
      }
    }
  });
}
