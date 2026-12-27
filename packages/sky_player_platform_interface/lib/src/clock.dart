import 'package:meta/meta.dart';

import 'value_type.dart';

final Stopwatch _stopwatch = Stopwatch()..start();

/// Tests set this to control time. It is null in production.
@visibleForTesting
int? debugMonotonicMicros;

/// Microseconds on a clock that never goes backwards. Every anchor in this
/// package is taken from this one clock, so anchors compare.
int skyMonotonicMicros() =>
    debugMonotonicMicros ?? _stopwatch.elapsedMicroseconds;

/// Where playback was at one moment, and how fast it moves. Dart works out the
/// position between snapshots from this, so nothing has to be sent per frame.
@immutable
final class PlaybackClock with ValueType {
  const PlaybackClock({
    required this.anchor,
    required this.anchorMicros,
    this.rate = 1.0,
    this.playing = false,
  });

  static const zero = PlaybackClock(anchor: Duration.zero, anchorMicros: 0);

  /// The position when [anchorMicros] was read.
  final Duration anchor;

  /// [skyMonotonicMicros] when [anchor] was true.
  final int anchorMicros;
  final double rate;

  /// Whether the position is moving now. It stands still while paused, while
  /// buffering and during a seek.
  final bool playing;

  Duration positionAt(int nowMicros) {
    if (!playing) return anchor;
    final micros =
        anchor.inMicroseconds + ((nowMicros - anchorMicros) * rate).round();
    return Duration(microseconds: micros < 0 ? 0 : micros);
  }

  /// The position now.
  Duration get now => positionAt(skyMonotonicMicros());

  /// This clock standing still where it is now.
  PlaybackClock stopped() => stoppedAt(now);

  /// This clock standing still at [position].
  PlaybackClock stoppedAt(Duration position) => PlaybackClock(
    anchor: position,
    anchorMicros: skyMonotonicMicros(),
    rate: rate,
  );

  PlaybackClock copyWith({
    Duration? anchor,
    int? anchorMicros,
    double? rate,
    bool? playing,
  }) => PlaybackClock(
    anchor: anchor ?? this.anchor,
    anchorMicros: anchorMicros ?? this.anchorMicros,
    rate: rate ?? this.rate,
    playing: playing ?? this.playing,
  );

  @override
  List<Object?> get fields => [anchor, anchorMicros, rate, playing];
}
