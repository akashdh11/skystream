import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:skystream/common/playback/running_film.dart';

import '../../support/fake_running_film.dart';

final _episodes = [
  for (var i = 1; i < 4; i++)
    Episode(name: 'Part $i', url: 'part:$i', season: 1, episode: i),
];

FilmNow _now(int episode) => FilmNow(
  item: MultimediaItem(
    title: 'Series',
    url: 'series:1',
    posterUrl: '',
    episodes: _episodes,
  ),
  episode: _episodes[episode - 1],
  length: const Duration(minutes: 40),
  hasNext: episode < 3,
  hasPrevious: episode > 1,
);

class _Holder implements FilmHolder {
  final asked = <ViewerAct>[];
  bool says = false;

  @override
  bool may(ViewerAct act) {
    asked.add(act);
    return says;
  }
}

void main() {
  test('the film that came last counts, told after the build', () async {
    final films = RunningFilms();
    final seen = <RunningFilm?>[];
    films.addListener(() => seen.add(films.value));
    final (first, second) = (
      FakeRunningFilm(_now(1)),
      FakeRunningFilm(_now(2)),
    );
    films.came(first);
    expect(films.value, isNull);
    await pumpEventQueue();
    films
      ..came(second)
      ..went(first);
    await pumpEventQueue();
    films.went(second);
    await pumpEventQueue();
    expect(seen, [first, second, null]);

    films
      ..came(first)
      ..dispose();
    await pumpEventQueue();
  });

  group('a pace', () {
    final at = DateTime(2026);
    FilmPace pace(int seconds, {int after = 0, bool runs = true}) => FilmPace(
      stage: FilmStage.ready,
      plays: runs,
      isMoving: runs,
      place: Duration(seconds: seconds),
      readAt: at.add(Duration(seconds: after)),
    );

    test('goes on with the time while the picture runs', () {
      final later = at.add(const Duration(seconds: 5));
      expect(pace(60).placeAt(later), const Duration(seconds: 65));
      expect(pace(60, runs: false).placeAt(later), const Duration(seconds: 60));
    });

    test('foretells the steady run, and neither a jump nor a pause', () {
      expect(pace(60).foretells(pace(65, after: 5)), isTrue);
      expect(pace(60).foretells(pace(75, after: 5)), isFalse);
      expect(pace(60).foretells(pace(65, after: 5, runs: false)), isFalse);
    });
  });

  test('who holds a film is asked of a press, and not of their own', () async {
    final film = FakeRunningFilm(_now(1));
    final holder = _Holder();
    final hold = film.hold(holder);
    film
      ..togglePlay()
      ..next();
    expect(await film.jumpTo(const Duration(minutes: 2)), isFalse);
    expect(film.done, isEmpty);
    expect(holder.asked, [
      isA<PauseAct>(),
      isA<EpisodeAct>().having((it) => it.episode, 'episode', _episodes[1]),
      isA<JumpAct>().having((it) => it.place.inMinutes, 'place', 2),
    ]);

    holder.says = true;
    film.pause();
    hold.play();
    await hold.jumpTo(const Duration(minutes: 3));
    hold
      ..nudge(1.05)
      ..playEpisode(_episodes[2], isPaused: true)
      ..letGo();
    film.togglePlay();
    expect(film.done, [
      'pause',
      'play',
      'jump 180000',
      'nudge 1.05',
      'episode 1x3 paused',
      'let go',
      'play',
    ]);
    expect(holder.asked, hasLength(4));
    expect(film.pace.value.stage, FilmStage.loading);
    expect(film.now, isA<ValueListenable<FilmNow>>());
  });
}
