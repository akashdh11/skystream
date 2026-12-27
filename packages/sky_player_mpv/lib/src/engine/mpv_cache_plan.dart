import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show BufferBudget;

/// How far mpv reads ahead in one file, and how much has to be there before it
/// plays.
///
/// Whether a stream is DASH, or live, may show only once it is open. Then make
/// the plan for what it is, and write what differs.
@immutable
final class MpvCachePlan {
  const MpvCachePlan(
    this.budget, {
    this.isDash = false,
    this.isLive = false,
    this.mayGrow = false,
  });

  final BufferBudget budget;
  final bool isDash;
  final bool isLive;

  /// Whether nobody knows yet whether the end of its playlist is that of the
  /// film.
  final bool mayGrow;

  /// The options for reading ahead.
  Map<String, String> get readAhead {
    final played =
        budget.backBuffer.inMicroseconds /
        Duration.microsecondsPerSecond *
        _playedBytesPerSecond;
    final back = math.min(budget.maxBytes / 3, played).toInt();
    return {
      'cache-secs': mpvSeconds(_isLiveDash ? _liveDashAhead : budget.maxBuffer),
      'demuxer-hysteresis-secs': mpvSeconds(_readOnAt),
      'demuxer-max-bytes': '${budget.maxBytes - back}',
      'demuxer-max-back-bytes': '$back',
    };
  }

  /// `cache-pause-wait` from the start, and from every seek, until it plays.
  String get startWait => mpvSeconds(startBuffer);

  /// How much of the film has to be there for the first picture.
  Duration get startBuffer {
    if (_isLiveDash) return _liveDashWait;
    final least = isLive ? _liveStart : _shortestStart;
    return budget.startBuffer < least ? least : budget.startBuffer;
  }

  /// `cache-pause-wait` while it plays, for the next stall after so many
  /// [stalls]. A line that is a little too slow for a film would else have it
  /// stand every half a minute, for ever the same few seconds.
  String stallWait([int stalls = 0]) {
    if (_isLiveDash) return mpvSeconds(_liveDashWait);
    final steps = isLive ? _liveStallWaits : _stallWaits;
    final step = steps[math.min(stalls, steps.length - 1)];
    // More than that it never holds.
    final wait = step < budget.maxBuffer ? step : budget.maxBuffer;
    return mpvSeconds(
      wait < budget.afterRebuffer ? budget.afterRebuffer : wait,
    );
  }

  bool get _isLiveDash => isDash && isLive;

  /// How much is left of a full buffer when mpv reads on. Zero means that it
  /// always keeps it full.
  Duration get _readOnAt {
    if (_isLiveDash) return _liveDashAhead;
    // A playlist is only fetched again while mpv reads. So it reads on at each
    // part that has played.
    if (mayGrow) return budget.maxBuffer;
    return budget.minBuffer < budget.maxBuffer
        ? budget.minBuffer
        : Duration.zero;
  }
}

/// How often a film has stood because too little of it was there. After five
/// minutes without that the line counts as well again.
final class RecentStalls {
  int _count = 0;
  int? _last;

  /// It stands at [now], in microseconds.
  void add(int now) {
    _count = countAt(now) + 1;
    _last = now;
  }

  int countAt(int now) => switch (_last) {
    final last? when now - last < _forgotten => _count,
    _ => 0,
  };

  static const _forgotten = 5 * Duration.microsecondsPerMinute;
}

/// [time] as mpv reads seconds: plain decimals, whatever the system's language.
/// Never below zero, since mpv counts a time with a minus from the film's end.
String mpvSeconds(Duration time) =>
    (math.max(0, time.inMicroseconds) / Duration.microsecondsPerSecond)
        .toStringAsFixed(6);

/// What a second that has played takes in memory, at about 20 Mbit/s.
const _playedBytesPerSecond = 2.5 * 1024 * 1024;

/// Whatever the budget says. A stall that follows a seek within a quarter of a
/// second mpv doesn't tell, since it looks at its cache no more often. With less
/// than this, one could come so soon when the film plays at four times its speed.
const _shortestStart = Duration(seconds: 1);

/// A live stream comes no faster than it plays, so what is there at the start
/// is all it has against a stall.
const _liveStart = Duration(seconds: 6);

/// How much has to be there again after the first stall, the second one and so
/// on. The first is the budget's.
const _stallWaits = [
  Duration.zero,
  Duration(seconds: 6),
  Duration(seconds: 10),
  Duration(seconds: 15),
];

/// To wait for more only makes the picture stand longer.
const _liveStallWaits = [Duration.zero, _liveStart];

/// For a live DASH stream, whatever the budget says. With more, mpv reads past
/// the live edge, asks for fragments that don't exist yet, and the stream ends
/// within seconds.
const _liveDashAhead = Duration(seconds: 5);
const _liveDashWait = Duration(seconds: 2);
