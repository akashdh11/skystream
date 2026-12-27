/// When a title's next episode airs, and how long that still is (plan 4B, Task
/// 4B-5; DET-06). Pure: it is handed the time.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show NextAiring;

/// The next episode of a title, and when it airs in the time of this device.
@immutable
final class NextEpisode {
  const NextEpisode({required this.at, this.season, this.episode});

  final DateTime at;

  /// Its season and its number, or null where the provider sent none.
  final int? season;
  final int? episode;

  @override
  bool operator ==(Object other) =>
      other is NextEpisode &&
      other.at == at &&
      other.season == season &&
      other.episode == episode;

  @override
  int get hashCode => Object.hash(at, season, episode);
}

/// No episode is announced longer ahead than this: a later date is a mistake,
/// or stands for "nobody knows".
const Duration _farthest = Duration(days: 2 * 366);

/// The next episode as [sent], or null when there is none to show at [now]: no
/// date was sent, or one that has passed or makes no sense. Only CloudStream's
/// runtime leaves those out by itself.
///
/// A provider sends seconds; one that sends milliseconds is understood too.
NextEpisode? nextEpisodeOf(NextAiring? sent, DateTime now) {
  if (sent == null) return null;
  final nowMs = now.millisecondsSinceEpoch;
  final farthestMs = nowMs + _farthest.inMilliseconds;
  bool isAhead(int ms) => ms > nowMs && ms <= farthestMs;
  final time = sent.unixTime;
  // Compared before it is multiplied: a number out of range stays senseless.
  final inSeconds = time <= farthestMs ~/ 1000 ? time * 1000 : 0;
  final atMs = isAhead(inSeconds) ? inSeconds : time;
  if (!isAhead(atMs)) return null;
  int? own(int? number) => number == null || number <= 0 ? null : number;
  return NextEpisode(
    at: DateTime.fromMillisecondsSinceEpoch(atMs),
    season: own(sent.season),
    episode: own(sent.episode),
  );
}

/// How long it is until something begins, as the page counts it: days and
/// hours, then hours and minutes, then minutes. A part minute counts whole, so
/// "0 minutes" is never said. All three are 0 once it has begun.
typedef TimeLeft = ({int days, int hours, int minutes});

/// The time left at [now] until [at].
TimeLeft timeLeftUntil(DateTime at, DateTime now) {
  final minutes = _minutesUntil(at, now);
  if (minutes >= Duration.minutesPerDay) {
    return (
      days: minutes ~/ Duration.minutesPerDay,
      hours: minutes % Duration.minutesPerDay ~/ Duration.minutesPerHour,
      minutes: 0,
    );
  }
  return (
    days: 0,
    hours: minutes ~/ Duration.minutesPerHour,
    minutes: minutes % Duration.minutesPerHour,
  );
}

/// How long [timeLeftUntil] stays as it is at [now], or null once [at] has
/// come: nothing changes after that. The page waits this long and no less:
/// about an hour while days are left, else up to a minute.
Duration? timeLeftHolds(DateTime at, DateTime now) {
  final minutes = _minutesUntil(at, now);
  if (minutes == 0) return null;
  // What is counted: whole hours while days are left. The count is gone when
  // a minute less than it is left.
  final counted = minutes >= Duration.minutesPerDay
      ? minutes - minutes % Duration.minutesPerHour
      : minutes;
  return at.difference(now) - Duration(minutes: counted - 1);
}

int _minutesUntil(DateTime at, DateTime now) {
  final left = at.difference(now).inMicroseconds;
  return left <= 0 ? 0 : (left / Duration.microsecondsPerMinute).ceil();
}
