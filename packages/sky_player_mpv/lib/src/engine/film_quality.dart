import 'dart:ui' show Size;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'line_speed.dart';
import 'mpv_cache_state.dart';
import 'mpv_options.dart';
import 'mpv_quality.dart';
import 'mpv_tracks.dart';
import 'mpv_values.dart';

/// The least width and height, one of which a picture needs to cover the [screen]:
/// see [Quality.covers].
(int, int) enoughFor(Size screen) => (
  (screen.longestSide * 0.8 / 1.001).floor() + 1,
  (screen.shortestSide * 0.8 / 1.001).floor() + 1,
);

/// Which quality of a stream plays while the viewer leaves that to the engine.
///
/// One for each `open`. It tells an [AutoQuality] how the film goes, and keeps
/// what that wants until somebody [take]s it in a turn: the next seek may be
/// quicker than the turn that was asked for, and a pick of the viewer's ends it.
final class FilmQuality {
  /// [maxHeight] is the tallest picture that may play, [line] what is known of
  /// the way to the film, and [screens] tells how big each screen is.
  FilmQuality(
    this._values, {
    required this._maxHeight,
    required LineSpeed line,
    required this._screens,
  }) : _controller = AutoQuality(maxHeight: _maxHeight, line: line);

  final MpvValues _values;
  final int? _maxHeight;
  final List<Size> Function() _screens;
  final AutoQuality _controller;

  /// At double speed the line has to carry twice as much.
  AutoQuality get _auto =>
      _controller..speed = _values.number('speed') ?? _controller.speed;

  QualityChange? _wanted;

  /// Hands the change that is wanted over to whoever makes it. Null for none.
  QualityChange? take() {
    final change = _wanted;
    _wanted = null;
    return change;
  }

  /// Whether that change is wanted for the film's first picture, which waits.
  bool get isBeforePicture => _wanted?.isBeforePicture ?? false;

  /// The film is about to open at [start]: null for its beginning, or for the
  /// live edge. Answers the bits a second that its quality may need.
  int open(Duration? start) {
    _wanted = null;
    return _auto.open(skyMonotonicMicros(), at: start ?? Duration.zero);
  }

  /// What else mpv has to go by when it opens the film, so that it begins with the
  /// quality that [opened] would choose: a change costs a channel of DASH all that
  /// it has read. None where the viewer has picked one.
  QualityLimit? get limit => _isPicked
      ? null
      : QualityLimit(
          maxHeight: _maxHeight,
          enough: [for (final screen in _screens()) enoughFor(screen)],
        );

  bool _isPicked = false;

  /// mpv has opened it, and plays the first of [pictures] that is selected.
  /// Answers the one to play instead, if there is any: before the film's first
  /// picture that costs next to nothing. [serverOf] tells the number of the server
  /// that has a picture.
  TrackRef? opened(
    Iterable<TrackInfo> pictures, {
    required bool isDash,
    required int? Function(TrackRef picture) serverOf,
  }) {
    final change = _auto.opened(
      [
        for (final TrackInfo(:ref, :bitrate, :width, :height) in pictures)
          Quality(
            id: ref.id,
            bitrate: bitrate,
            width: width,
            height: height,
            server: serverOf(ref),
          ),
      ],
      playing: pictures.where((it) => it.selected).firstOrNull?.ref.id,
      isDash: isDash,
      screens: _screens(),
    );
    return change == null ? null : TrackRef(TrackType.video, change.id);
  }

  /// How it goes, a few times a second: mpv was just asked for all that moves.
  /// Answers whether that calls for another quality. The first picture comes once
  /// the film is loaded up to [awaited], a second of mpv's time. Null as long as
  /// nobody knows, and for what may be live. [budget] is what mpv may hold now.
  /// [goesUnseen]: see [AutoQuality].
  /// [isInOneList]: see [MpvTracks],
  /// [isOpenEnded] and [isAtEdge]: see `MpvState`.
  bool look(
    PlayerSnapshot snapshot, {
    required TrackRef? playing,
    required bool isInOneList,
    required bool isOpenEnded,
    required bool isAtEdge,
    required double? awaited,
    required bool goesUnseen,
    required BufferBudget? budget,
  }) {
    _controller.goesUnseen = goesUnseen;
    final change = _auto.tick(
      skyMonotonicMicros(),
      playing: playing?.id,
      picture: switch (snapshot) {
        PlayerSnapshot(paused: true) => PictureState.paused,
        PlayerSnapshot(state: PlaybackState.ready) => PictureState.plays,
        _ => PictureState.waits,
      },
      buffer: _bufferOf(_values[cacheState]),
      budget: budget,
      isLive: isOpenEnded,
      isAtEdge: isAtEdge,
      isInOneList: isInOneList,
      awaited: awaited == null ? null : _seconds(awaited),
      dropped: _values.number('frame-drop-count')?.round(),
    );
    _want(change);
    return change != null;
  }

  /// Whether to ask for the [cacheState] alone more often than that, and to
  /// [measure] by it how fast the line is.
  bool get wantsCloserLooks => _auto.wantsCloserLooks(skyMonotonicMicros());

  void measure(Object state) =>
      _auto.measure(skyMonotonicMicros(), _bufferOf(state));

  /// mpv's name for what is loaded.
  static const cacheState = 'demuxer-cache-state';

  static BufferState _bufferOf(Object? state) {
    final cache = MpvCacheState.of(state);
    return BufferState(
      loading: cache.hasReadAll
          ? Loading.done
          : cache.isIdle
          ? Loading.rests
          : Loading.runs,
      ahead: _seconds(cache.ahead),
      until: _seconds(cache.end ?? 0),
      bytes: cache.bytes,
      bytesPerSecond: cache.bytesPerSecond,
      lineRate: cache.lineRate,
    );
  }

  /// The viewer goes somewhere else, now. What would take them to the edge of a
  /// live stream is off.
  void seeking() {
    if (_wanted case final wanted? when wanted.isForEdge) {
      _controller.calledOff(wanted);
      _wanted = null;
    }
    _want(_auto.seeking(skyMonotonicMicros()));
  }

  /// The server that the picture comes from is lost. Answers whether that calls for
  /// another quality, which is on another one.
  bool serverLost() {
    final change = _auto.serverLost(skyMonotonicMicros());
    _want(change);
    return change != null;
  }

  /// The film leaves [server] with its sound alone.
  void lose(int server) => _controller.lose(server, skyMonotonicMicros());

  /// Whether [server] was lost so lately that it is no use to ask it again.
  bool isGone(int server) => _controller.isGone(server, skyMonotonicMicros());

  /// mpv is told to play another track, whoever wants that.
  void changing() => _controller.changing(skyMonotonicMicros());

  /// The viewer has picked [quality], or with auto leaves it to the engine again.
  void picked(TrackRef quality) {
    _wanted = null;
    _isPicked = !quality.isAuto;
    if (quality.isAuto) return _want(_auto.automatic(skyMonotonicMicros()));
    _controller.picked(quality.id);
  }

  /// Whether a better quality may still come though nothing moves: in a pause.
  bool get mayGoUp => _auto.mayGoUp(skyMonotonicMicros());

  /// A newer change takes the place of the one before.
  void _want(QualityChange? change) => _wanted = change ?? _wanted;

  static Duration _seconds(double seconds) => Duration(
    microseconds: (seconds * Duration.microsecondsPerSecond).round(),
  );
}
