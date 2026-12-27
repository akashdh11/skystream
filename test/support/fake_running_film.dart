import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/playback/running_film.dart';

/// A film without a player, for tests of what follows and steers one. Put it
/// into `RunningFilms.came`, or override `runningFilmProvider`.
///
/// Presses go through [holder] as in the real one, and what takes effect stands
/// in [done]: `play`, `pause`, `jump 90000`, `next`, `previous`, `episode 2x3`,
/// `episode 2x3 at 90000 paused`, `nudge 1.05`, `subtitle en`, `subtitle off`,
/// `audio de`, `volume 40`, `leave`, `let go`. Its [pace] follows the commands; the rest
/// is set by the test.
class FakeRunningFilm implements RunningFilm {
  FakeRunningFilm(
    FilmNow now, {
    FilmPace? pace,
    FilmTracks tracks = const FilmTracks(),
    FilmVolume volume = const FilmVolume(),
  }) : now = ValueNotifier(now),
       pace = ValueNotifier(
         pace ??
             FilmPace(
               stage: FilmStage.ready,
               isMoving: true,
               readAt: clock.now(),
             ),
       ),
       tracks = ValueNotifier(tracks),
       volume = ValueNotifier(volume);

  @override
  final ValueNotifier<FilmNow> now;

  @override
  final ValueNotifier<FilmPace> pace;

  @override
  final ValueNotifier<FilmTracks> tracks;

  @override
  final ValueNotifier<FilmVolume> volume;

  final done = <String>[];

  /// Whether a jump finds a server that can go there.
  bool canJump = true;

  /// Who holds it, or null.
  FilmHolder? holder;

  /// Whether the holder had it stand last to wait for others.
  bool isWait = false;

  @override
  Duration get place => pace.value.placeNow;

  @override
  Duration? loadedTo;

  /// Something about how it plays changes, from now on.
  void turns({
    FilmStage? stage,
    bool? plays,
    bool? playsUnseen,
    bool? isMoving,
    double? rate,
    Duration? place,
  }) {
    final before = pace.value;
    pace.value = FilmPace(
      stage: stage ?? before.stage,
      plays: plays ?? before.plays,
      playsUnseen: playsUnseen ?? before.playsUnseen,
      isMoving:
          isMoving ??
          (stage ?? before.stage) == FilmStage.ready && (plays ?? before.plays),
      rate: rate ?? before.rate,
      place: place ?? before.placeNow,
      readAt: clock.now(),
    );
  }

  bool _may(ViewerAct act) => holder?.may(act) ?? true;

  void _play({required bool plays}) {
    done.add(plays ? 'play' : 'pause');
    turns(plays: plays);
  }

  Future<bool> _jump(Duration to) async {
    if (!canJump) return false;
    done.add('jump ${to.inMilliseconds}');
    turns(place: to);
    return true;
  }

  @override
  void play() {
    if (_may(const PlayAct())) _play(plays: true);
  }

  @override
  void pause() {
    if (_may(const PauseAct())) _play(plays: false);
  }

  @override
  void togglePlay() => pace.value.plays ? pause() : play();

  @override
  void jumpBy(Duration step) {
    final length = now.value.length;
    var to = place + step;
    if (to < Duration.zero) to = Duration.zero;
    if (length > Duration.zero && to > length) to = length;
    jumpTo(to).ignore();
  }

  @override
  Future<bool> jumpTo(Duration place) async =>
      _may(JumpAct(place)) && await _jump(place);

  @override
  void next() => _step(1, 'next');

  @override
  void previous() => _step(-1, 'previous');

  void _step(int by, String word) {
    final FilmNow(:item, :episode, :hasNext, :hasPrevious) = now.value;
    final episodes = item.episodes ?? const <Episode>[];
    if (!(by > 0 ? hasNext : hasPrevious) || episode == null) return;
    final to = episodes.elementAtOrNull(episodes.indexOf(episode) + by);
    if (to != null && _may(EpisodeAct(to))) done.add(word);
  }

  @override
  void chooseSubtitle(FilmTrack? track) {
    done.add('subtitle ${track?.id ?? 'off'}');
    tracks.value = FilmTracks(
      subtitles: _on(tracks.value.subtitles, track),
      audio: tracks.value.audio,
    );
  }

  @override
  void chooseAudio(FilmTrack track) {
    done.add('audio ${track.id}');
    tracks.value = FilmTracks(
      subtitles: tracks.value.subtitles,
      audio: _on(tracks.value.audio, track),
    );
  }

  static List<FilmTrack> _on(List<FilmTrack> all, FilmTrack? on) => [
    for (final FilmTrack(:id, :name) in all)
      FilmTrack(id: id, name: name, isOn: id == on?.id),
  ];

  int _beforeMute = 100;

  @override
  void setVolume(int percent) {
    final FilmVolume(:least, :most) = volume.value;
    final level = percent.clamp(least, most);
    done.add('volume $level');
    if (level > 0) _beforeMute = level;
    volume.value = FilmVolume(level: level, least: least, most: most);
  }

  @override
  void toggleMute() {
    final level = volume.value.level;
    if (level > 0) _beforeMute = level;
    setVolume(level > 0 ? 0 : _beforeMute);
  }

  @override
  void leave() => done.add('leave');

  @override
  FilmHold hold(FilmHolder holder) {
    if (this.holder != null) throw StateError('Somebody holds the film.');
    this.holder = holder;
    return _FakeHold(this);
  }

  void dispose() {
    now.dispose();
    pace.dispose();
    tracks.dispose();
    volume.dispose();
  }
}

class _FakeHold implements FilmHold {
  _FakeHold(this._film);

  final FakeRunningFilm _film;

  @override
  void play() => _film._play(plays: true);

  @override
  void pause({bool isWait = false}) {
    _film.isWait = isWait;
    if (_film.pace.value.plays) _film._play(plays: false);
  }

  @override
  Future<bool> jumpTo(Duration place) => _film._jump(place);

  @override
  void nudge(double rate) => _film.done.add('nudge $rate');

  @override
  void playEpisode(
    Episode episode, {
    Duration at = Duration.zero,
    bool isPaused = false,
  }) {
    _film.done.add(
      [
        'episode ${episode.season}x${episode.episode}',
        if (at > Duration.zero) 'at ${at.inMilliseconds}',
        if (isPaused) 'paused',
      ].join(' '),
    );
    final before = _film.now.value;
    _film.now.value = FilmNow(
      item: before.item,
      episode: episode,
      hasNext: before.hasNext,
      hasPrevious: before.hasPrevious,
    );
    _film.turns(stage: FilmStage.loading, plays: !isPaused, place: at);
  }

  @override
  void letGo() {
    _film
      ..done.add('let go')
      ..holder = null;
  }
}
