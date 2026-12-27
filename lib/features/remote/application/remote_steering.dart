import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, AppNavigator, Episode, MultimediaItem;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/remote/application/remote_app.dart';
import 'package:skystream/features/remote/data/field_typer.dart';
import 'package:skystream/features/remote/data/key_presser.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';
import 'package:skystream/features/remote/data/tv_sound.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';

/// One phone's line on the device that it steers: does what the phone says, and
/// tells it what plays, how loud it is, and whether a text is asked for.
///
/// It begins with [run] and ends with the line, by whichever side. A key that the
/// phone still held comes up then.
final class RemoteSteering {
  RemoteSteering({
    required this._line,
    required this.name,
    required this.isTv,
    required this._films,
    required this._navigator,
    required this._app,
    required this._sound,
    required this._lineOf,
    required this._pictureOf,
    this._onNamed,
  });

  final SealedLine _line;

  /// What this device is called.
  final String name;
  final bool isTv;
  final RunningFilms _films;
  final AppNavigator _navigator;
  final RemoteApp _app;

  /// The TV's own; null on a computer, where a phone sets the film's alone.
  final TvSound? _sound;

  /// How an episode is written here.
  final String Function(Episode episode) _lineOf;

  /// The file of a film's picture, or null.
  final Future<Uint8List?> Function(MultimediaItem item) _pictureOf;

  /// Hears what the phone calls itself.
  final void Function(String name)? _onNamed;

  /// Without a word for so long, the phone has gone. It says one every
  /// [kRemotePing].
  static const silence = Duration(seconds: 15);

  late final KeyPresser _keys = KeyPresser(isTv: isTv);
  late final FieldTyper _typer = FieldTyper(onChange: _say);
  StreamSubscription<int>? _soundChanges;
  RunningFilm? _film;
  FilmTracks _tracks = const FilmTracks();
  int _picture = 0;
  MultimediaItem? _pictured;

  void _say(RemoteNews news) => _line.send(news.toJson());

  Future<void> run() async {
    _say(HelloNews(name: name, isTv: isTv));
    _films.addListener(_filmChanged);
    _filmChanged();
    _typer.start();
    if (_sound case final sound?) {
      _soundChanges = sound.changes.listen(_sayVolume, onError: (Object _) {});
      unawaited(sound.read().then(_sayVolume));
    }
    try {
      while (true) {
        final json = await _line.next(within: silence);
        if (json == null) return;
        if (RemoteOrder.fromJson(json) case final order?) {
          // One after the other: a window that has to come forward first keeps
          // the key's way up waiting too.
          try {
            await _do(order);
          } on Object catch (error) {
            // Only of what kind: it may quote what was typed.
            talker.warning(
              'Remote: an order was not done (${error.runtimeType})',
            );
          }
        }
      }
    } finally {
      _keys.releaseAll();
      _typer.stop();
      _films.removeListener(_filmChanged);
      _leave(_film);
      _film = null;
      unawaited(_soundChanges?.cancel());
      _line.close();
    }
  }

  // -- What the phone says ----------------------------------------------------

  Future<void> _do(RemoteOrder order) async {
    switch (order) {
      case HelloOrder(:final name):
        if (name != null) _onNamed?.call(name);
      case PingOrder():
        _say(const PongNews());
        // The phone counts the film on by itself: this puts it right.
        if (_film != null) _sayPace();
      case KeyOrder(:final key, :final isDown):
        if (!isDown) return _keys.up(key);
        await _app.comeForward();
        _keys.down(key);
      case ButtonOrder(:final button):
        await _app.comeForward();
        _keys.releaseAll();
        switch (button) {
          case RemoteButton.back:
            _films.value == null ? _keys.escape() : _app.leavePlayer();
          case RemoteButton.home:
            _navigator.openTab(AppDestination.home);
          case RemoteButton.search:
            _navigator.openTab(AppDestination.search);
        }
      case FilmActOrder(:final act):
        final film = _film;
        switch (act) {
          case FilmOrder.play:
            film?.play();
          case FilmOrder.pause:
            film?.pause();
          case FilmOrder.next:
            film?.next();
          case FilmOrder.previous:
            film?.previous();
          case FilmOrder.leave:
            film?.leave();
        }
      case JumpByOrder(:final by):
        _film?.jumpBy(by);
      case JumpToOrder(:final to):
        if (_film case final film?) {
          final length = film.now.value.length;
          film
              .jumpTo(length > Duration.zero && to > length ? length : to)
              .ignore();
        }
      case SubtitleOrder(:final id):
        final track = _trackOf(_tracks.subtitles, id);
        if (id == null || track != null) _film?.chooseSubtitle(track);
      case AudioOrder(:final id):
        if (_trackOf(_tracks.audio, id) case final track?) {
          _film?.chooseAudio(track);
        }
      case VolumeOrder(:final level):
        if (_sound case final sound?) {
          unawaited(
            sound
                .write(level.clamp(0, 100))
                .then((_) => sound.read())
                .then(_sayVolume),
          );
        } else if (_film case final film?) {
          film.setVolume(level.clamp(0, film.volume.value.most));
        }
      case TextOrder():
        await _app.comeForward();
        _type(order);
      case PlayOrder(:final number, :final title, :final left):
        // By this device's clock, and before anything is waited for.
        final leftAt = left == null
            ? null
            : clock.now().subtract(left.ago).millisecondsSinceEpoch;
        await _app.comeForward();
        _app.play(
          title,
          left: leftAt == null ? null : (place: left!.place, atMs: leftAt),
        );
        // It has come: the search for it takes longer than a phone waits.
        _say(PlayNews(number, isTaken: true));
    }
  }

  /// What was typed last and has no field yet.
  TextOrder? _untyped;

  /// Types [order] where the focus is. Where nobody asks for a text, it is one
  /// to search for: Search opens, and has it as soon as its field is there.
  void _type(TextOrder order) {
    if (order.only case final only?) {
      _typer.type(order.text, isDone: order.isDone, only: only);
      return;
    }
    if (_untyped != null) {
      _untyped = order;
      return;
    }
    if (_typer.type(order.text, isDone: order.isDone)) return;
    _untyped = order;
    _app.openSearchField();
    unawaited(
      _typer.fieldSoon().then((_) {
        final TextOrder(:text, :isDone) = _untyped!;
        _untyped = null;
        _typer.type(text, isDone: isDone);
      }),
    );
  }

  // -- What it is told ---------------------------------------------------------

  void _sayVolume(int? level) =>
      _say(level == null ? const VolumeNews.none() : VolumeNews(level: level));

  void _filmChanged() {
    final film = _films.value;
    if (identical(film, _film)) return;
    _leave(_film);
    _film = film;
    _pictured = null;
    if (film == null) {
      _picture++;
      _say(const FilmNews(null));
      if (_sound == null) _sayVolume(null);
      return;
    }
    film.now.addListener(_sayNow);
    film.pace.addListener(_sayPace);
    film.tracks.addListener(_sayTracks);
    if (_sound == null) film.volume.addListener(_sayFilmVolume);
    _sayNow();
    _sayPace();
    _sayTracks();
    if (_sound == null) _sayFilmVolume();
  }

  void _leave(RunningFilm? film) {
    film?.now.removeListener(_sayNow);
    film?.pace.removeListener(_sayPace);
    film?.tracks.removeListener(_sayTracks);
    film?.volume.removeListener(_sayFilmVolume);
  }

  void _sayNow() {
    final now = _film!.now.value;
    if (now.item != _pictured) {
      _pictured = now.item;
      unawaited(_sayPicture(++_picture, now.item));
    }
    _say(
      FilmNews(
        RemoteFilm(
          name: now.item.title,
          line: switch (now.episode) {
            final episode? => _lineOf(episode),
            null => null,
          },
          length: now.length,
          isLive: now.isLive,
          hasNext: now.hasNext,
          picture: _picture,
        ),
      ),
    );
  }

  void _sayPace() {
    final film = _film!;
    final pace = film.pace.value;
    _say(
      PaceNews(
        stage: RemoteStage.values.byName(pace.stage.name),
        plays: pace.plays,
        isMoving: pace.isMoving,
        rate: pace.rate,
        place: film.place,
        loadedTo: film.loadedTo,
      ),
    );
  }

  /// A track goes by its place in the list and not by its id: a subtitle's can be
  /// its address.
  void _sayTracks() {
    _tracks = _film!.tracks.value;
    List<RemoteTrack> told(List<FilmTrack> tracks) => [
      for (final (index, track) in tracks.indexed)
        RemoteTrack(id: '$index', name: track.name, isOn: track.isOn),
    ];
    _say(
      TracksNews(
        subtitles: told(_tracks.subtitles),
        audio: told(_tracks.audio),
      ),
    );
  }

  static FilmTrack? _trackOf(List<FilmTrack> tracks, String? id) {
    final index = int.tryParse(id ?? '') ?? -1;
    return index >= 0 && index < tracks.length ? tracks[index] : null;
  }

  void _sayFilmVolume() {
    final volume = _film!.volume.value;
    _say(VolumeNews(level: volume.level, most: volume.most));
  }

  Future<void> _sayPicture(int number, MultimediaItem item) async {
    Uint8List? file;
    try {
      file = await _pictureOf(item);
    } on Object {
      // The phone shows the film without one.
    }
    if (file == null || file.isEmpty || file.length > PictureNews.most) return;
    for (var at = 0; at < file.length; at += PictureNews.piece) {
      // Another film has come, or the phone has gone.
      if (_picture != number || _line.isClosed) return;
      _say(
        PictureNews(
          number,
          at: at,
          of: file.length,
          bytes: Uint8List.sublistView(
            file,
            at,
            at + PictureNews.piece < file.length
                ? at + PictureNews.piece
                : file.length,
          ),
        ),
      );
      // Sealing takes a weak TV a moment: a frame may come between two pieces.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
}

/// How often a phone says that it is there.
const Duration kRemotePing = Duration(seconds: 5);
