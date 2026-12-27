/// Where a live HLS or DASH stream can be moved: the stretch of the window
/// the server still lists, as the engine says it.
library;

import 'package:flutter/foundation.dart';

import 'playback_value.dart';

/// How far behind live still counts as live. It is the port's own measure too
/// (`PlayerSnapshot.atLiveEdge`).
const Duration kNearLive = Duration(seconds: 10);

/// A live window, and where playback is in it.
@immutable
class LiveWindow {
  const LiveWindow._({
    required this.start,
    required this.length,
    required this.fraction,
  });

  /// The window [value] reports, or null when there is none to move in: a
  /// feed that reports no window at all (TS, UDP), or one whose window hasn't
  /// arrived yet.
  static LiveWindow? of(PlaybackValue value) {
    final start = value.windowStart;
    final fraction = value.windowFraction;
    if (start == null || fraction == null || value.duration <= Duration.zero) {
      return null;
    }
    return LiveWindow._(
      start: start,
      length: value.duration,
      fraction: fraction,
    );
  }

  /// Where it begins, in the stream's own timeline, as
  /// [PlaybackValue.position] and a seek's target are.
  final Duration start;

  /// The window's length.
  final Duration length;

  /// Where playback is in it, 0..1.
  final double fraction;

  /// How far behind the live edge playback is.
  Duration get behind => length * (1 - fraction);

  /// Whether playback counts as live.
  bool get atLive => countsAsLive(behind);

  /// Whether [behind] the edge counts as live.
  static bool countsAsLive(Duration behind) => behind <= kNearLive;

  /// Where a step of [by] from [from] (this window's fraction by default)
  /// lands inside the window, or null when it doesn't move: a step back at
  /// the start, or forward at the end.
  double? step(Duration by, {double? from}) {
    final origin = from ?? fraction;
    final next = (origin + _share(by)).clamp(0, 1).toDouble();
    return (next - origin).abs() < _share(const Duration(milliseconds: 500))
        ? null
        : next;
  }

  /// The fraction of a [place] in the stream's own timeline.
  double fractionAt(Duration place) => _share(place - start);

  /// The place at [fraction], in the stream's own timeline.
  Duration placeAt(double fraction) => start + length * fraction;

  double _share(Duration part) => part.inMilliseconds / length.inMilliseconds;
}

/// How far behind live, as the clock shows it: "−0:42", with a real minus.
String behindLiveClock(Duration behind) {
  final seconds = behind.inSeconds;
  final hours = seconds ~/ 3600;
  final minutes = (seconds ~/ 60) % 60;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return hours > 0
      ? '−$hours:${minutes.toString().padLeft(2, '0')}:$rest'
      : '−$minutes:$rest';
}
