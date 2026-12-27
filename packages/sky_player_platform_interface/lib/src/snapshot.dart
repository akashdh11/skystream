import 'package:meta/meta.dart';

import 'clock.dart';
import 'value_type.dart';

enum PlaybackState {
  /// Nothing is open.
  idle,

  /// A source is being opened. Nothing of it has shown yet.
  opening,

  /// It waits for data, or a seek has not landed yet.
  buffering,

  /// It plays, or would if it were not paused: the picture at this position is
  /// on the screen. Where there is no picture to show, as in the background or
  /// for a source without video, it is ready once its sound can start.
  ready,

  /// It played to its end, and the event `Ended` follows: the app starts the next
  /// episode. A connection that broke off or a link that expired is no end. The
  /// engine says [buffering] while it tries again, and [failed] when it gives up.
  /// After a seek away from the end it says `ended` only once it is there again.
  ended,

  /// The engine gave this source up. The `Failed` event says why.
  failed,
}

/// The engine's whole state at one moment. Sent at most 4 times a second.
@immutable
final class PlayerSnapshot with ValueType {
  const PlayerSnapshot({
    this.state = PlaybackState.idle,
    this.paused = false,
    this.clock = PlaybackClock.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.bufferedFrom,
    this.isSeekable = false,
    this.isLive = false,
    this.seekableStart,
    this.seekableEnd,
    this.atLiveEdge = false,
    this.liveOffset,
    this.videoWidth,
    this.videoHeight,
    this.volume = 1.0,
    this.route = '',
    this.isDormant = false,
  });

  static const idle = PlayerSnapshot();

  final PlaybackState state;

  /// Whether it is paused, whoever did it: the app, the system's controls, or
  /// the engine, as in a phone call or in the background. It ends with `play`,
  /// or when the engine plays on by itself. It is known in every state, so a
  /// pause shows while a stream still buffers. `clock.playing` says whether the
  /// position moves now.
  final bool paused;

  /// During a seek, and while a source opens, the position is the target.
  ///
  /// In a live stream positions count from one point that stays the same for the
  /// whole open. When its window moves on, [seekableStart] and [seekableEnd]
  /// grow.
  final PlaybackClock clock;

  /// Zero when it is not known, as for a live stream.
  final Duration duration;

  /// How far the forward buffer reaches, as a position.
  final Duration buffered;

  /// Where that begins which the engine still holds, as a position. A step back
  /// to a place from there on asks the server for nothing. Null when the engine
  /// doesn't know.
  final Duration? bufferedFrom;

  /// Whether `seekTo` works on what is open. False at the end of a source that
  /// only another `open` can start again. True without a [duration] where only
  /// what lies between [seekableStart] and [seekableEnd] can be gone to.
  final bool isSeekable;
  final bool isLive;

  /// The seekable window of a live stream. Null when there is none.
  ///
  /// Of a stream without an end that may still be a film in the making ([isLive]
  /// is false, [duration] zero) it is what there is by now, up to where its last
  /// part begins. It grows, and is no length to show.
  final Duration? seekableStart;
  final Duration? seekableEnd;

  /// Whether it plays at most ten seconds behind the place `seekToLiveEdge`
  /// goes to.
  final bool atLiveEdge;

  /// How far behind that place it plays. Null when that is not known.
  final Duration? liveOffset;

  /// The picture's size as it is shown, pixel shape and rotation applied.
  final int? videoWidth;
  final int? videoHeight;

  /// 1.0 is 100 %.
  final double volume;

  /// Which path inside the engine plays this: `media3`, `aether.loopback`,
  /// `aether.bypass`, `aether.software`, `aether.audio`, `mpv`. For logs and
  /// the stats view.
  final String route;

  /// Whether the engine has put down what is open, because nobody watches or
  /// listens: it loads nothing and holds no decoder. [paused] is true then, and
  /// the state and the position stand still. It goes on when somebody is back.
  /// See rule 15. Always false for an engine that never does this.
  final bool isDormant;

  /// The snapshot an engine sends when `open` is called: the new source, at its
  /// start. Of the old one only the volume and the speed stay. While nobody is
  /// there ([isDormant]) the new one waits as the old one did.
  PlayerSnapshot opening({Duration? start, bool autoPlay = true}) =>
      PlayerSnapshot(
        state: PlaybackState.opening,
        paused: isDormant || !autoPlay,
        clock: clock.stoppedAt(start ?? Duration.zero),
        volume: volume,
        isDormant: isDormant,
      );

  /// The snapshot an engine sends when `seekTo` is called, and shows until it
  /// has landed. It is this one where there is nothing to seek in. In a live
  /// stream the edge stays where it is, so [liveOffset] is the target's. Behind a
  /// target that the engine doesn't hold nothing is held either.
  PlayerSnapshot seeking(Duration target) => switch (state) {
    PlaybackState.idle || PlaybackState.failed => this,
    PlaybackState.opening => copyWith(clock: clock.stoppedAt(target)),
    PlaybackState.buffering ||
    PlaybackState.ready ||
    PlaybackState.ended => _seeking(target),
  };

  PlayerSnapshot _seeking(Duration target) {
    final from = liveOffset;
    var offset = from == null ? null : from + clock.now - target;
    if (offset != null && offset < Duration.zero) offset = Duration.zero;
    final first = bufferedFrom;
    final isHeld = first == null || first <= target && target <= buffered;
    return copyWith(
      state: PlaybackState.buffering,
      clock: clock.stoppedAt(target),
      bufferedFrom: isHeld ? null : target,
      liveOffset: offset,
      atLiveEdge: offset == null ? null : offset <= _nearLiveEdge,
    );
  }

  static const _nearLiveEdge = Duration(seconds: 10);

  /// The snapshot an engine sends once `stop` has let go of the media. Only the
  /// volume and the speed stay.
  PlayerSnapshot stopped() => PlayerSnapshot(
    clock: PlaybackClock.zero.copyWith(rate: clock.rate),
    volume: volume,
  );

  PlayerSnapshot copyWith({
    PlaybackState? state,
    bool? paused,
    PlaybackClock? clock,
    Duration? duration,
    Duration? buffered,
    Duration? bufferedFrom,
    bool? isSeekable,
    bool? isLive,
    Duration? seekableStart,
    Duration? seekableEnd,
    bool? atLiveEdge,
    Duration? liveOffset,
    int? videoWidth,
    int? videoHeight,
    double? volume,
    String? route,
    bool? isDormant,
  }) => PlayerSnapshot(
    state: state ?? this.state,
    paused: paused ?? this.paused,
    clock: clock ?? this.clock,
    duration: duration ?? this.duration,
    buffered: buffered ?? this.buffered,
    bufferedFrom: bufferedFrom ?? this.bufferedFrom,
    isSeekable: isSeekable ?? this.isSeekable,
    isLive: isLive ?? this.isLive,
    seekableStart: seekableStart ?? this.seekableStart,
    seekableEnd: seekableEnd ?? this.seekableEnd,
    atLiveEdge: atLiveEdge ?? this.atLiveEdge,
    liveOffset: liveOffset ?? this.liveOffset,
    videoWidth: videoWidth ?? this.videoWidth,
    videoHeight: videoHeight ?? this.videoHeight,
    volume: volume ?? this.volume,
    route: route ?? this.route,
    isDormant: isDormant ?? this.isDormant,
  );

  @override
  List<Object?> get fields => [
    state,
    paused,
    clock,
    duration,
    buffered,
    bufferedFrom,
    isSeekable,
    isLive,
    seekableStart,
    seekableEnd,
    atLiveEdge,
    liveOffset,
    videoWidth,
    videoHeight,
    volume,
    route,
    isDormant,
  ];
}
