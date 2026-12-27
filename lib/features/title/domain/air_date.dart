/// When an episode airs, in the time of this device (plans 4B and 4C).
library;

import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/extensions/air_time.dart';

/// When [episode] airs or aired, or null when nobody said, or said it in words.
/// One that is known by its day alone airs as that day begins here
/// ([airTimeHere]).
DateTime? airsAt(Episode episode) {
  final at =
      episode.airedAt ?? DateTime.tryParse(episode.airDate?.trim() ?? '');
  return at == null ? null : airTimeHere(at);
}

/// Whether [episode] is out at [now]. One that nobody has a date for is.
bool hasAired(Episode episode, DateTime now) =>
    !(airsAt(episode)?.isAfter(now) ?? false);
