/// Sub and Dub, as a title page shows them and its Play follows them (plans 4B
/// and 4C). One rule for both, so that Play never plays what the page hides.
library;

import 'package:sky_core/sky_core.dart' show DubStatus, Episode;

/// The kind that is shown of a season with [episodes]: the [wanted] one, else
/// Sub. Null unless the season has both, and then all of it is shown.
DubStatus? kindIn(List<Episode> episodes, DubStatus? wanted) {
  var subbed = false, dubbed = false;
  for (final episode in episodes) {
    subbed |= episode.dubStatus == DubStatus.subbed;
    dubbed |= episode.dubStatus == DubStatus.dubbed;
    if (subbed && dubbed) {
      return wanted == DubStatus.dubbed ? DubStatus.dubbed : DubStatus.subbed;
    }
  }
  return null;
}

/// Those of [episodes] that are shown when [wanted] is, in their order. An
/// entry whose provider didn't say which it is stands under either.
Iterable<Episode> shownOf(List<Episode> episodes, DubStatus? wanted) {
  final kind = kindIn(episodes, wanted);
  return kind == null
      ? episodes
      : episodes.where(
          (episode) =>
              episode.dubStatus == kind || episode.dubStatus == DubStatus.none,
        );
}
