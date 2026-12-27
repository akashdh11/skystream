/// How an episode stands with the person, as its card shows it (plan 4C,
/// 4C-R5). Pure.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show Episode, kCompletedFraction, kMinResumeFraction;
import 'package:sky_data/sky_data.dart' show EpisodeMark;
import 'package:skystream/features/title/domain/air_date.dart';
import 'package:skystream/features/title/domain/play_plan.dart'
    show EpisodePoint;

/// How an episode stands with the person.
@immutable
sealed class EpisodeStanding {
  const EpisodeStanding();
}

/// There is nothing to say of it.
final class EpisodeUntouched extends EpisodeStanding {
  const EpisodeUntouched();
}

/// It isn't out before [at].
final class EpisodeUpcoming extends EpisodeStanding {
  const EpisodeUpcoming(this.at);

  final DateTime at;

  @override
  bool operator ==(Object other) => other is EpisodeUpcoming && other.at == at;

  @override
  int get hashCode => Object.hash(EpisodeUpcoming, at);
}

/// It was begun, and left at [positionMs] of [durationMs].
final class EpisodeUnderWay extends EpisodeStanding {
  const EpisodeUnderWay(this.positionMs, this.durationMs);

  final int positionMs;
  final int durationMs;

  /// How far it is, 0 to 1.
  double get fraction => positionMs / durationMs;

  @override
  bool operator ==(Object other) =>
      other is EpisodeUnderWay &&
      other.positionMs == positionMs &&
      other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(EpisodeUnderWay, positionMs, durationMs);
}

final class EpisodeWatched extends EpisodeStanding {
  const EpisodeWatched();
}

/// The person was at it last, and there is nothing else to say of it.
final class EpisodeLastWatched extends EpisodeStanding {
  const EpisodeLastWatched();
}

/// How [episode] stands at [now], by its [mark], the [point] the player left it
/// at, and whether it [isLast], the one the person was at last.
///
/// Of the mark and the point the later one counts. An episode the person has
/// ticked is watched wherever it was left before, and one they have begun again
/// since is under way: so says the page's Play, which resumes it.
EpisodeStanding standingOf(
  Episode episode, {
  required DateTime now,
  EpisodeMark? mark,
  EpisodePoint? point,
  bool isLast = false,
}) {
  if (point != null &&
      point.durationMs > 0 &&
      (mark == null || point.atMs > mark.atMs)) {
    final fraction = point.positionMs / point.durationMs;
    if (fraction >= kCompletedFraction) return const EpisodeWatched();
    if (fraction >= kMinResumeFraction) {
      return EpisodeUnderWay(point.positionMs, point.durationMs);
    }
  }
  if (mark?.watched ?? false) return const EpisodeWatched();
  if (!hasAired(episode, now)) return EpisodeUpcoming(airsAt(episode)!);
  return isLast && mark == null
      ? const EpisodeLastWatched()
      : const EpisodeUntouched();
}
