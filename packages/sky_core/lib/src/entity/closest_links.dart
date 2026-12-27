/// The order of another episode's links, the closest to the one that was
/// playing first (plan 4A, contract 3).
library;

import 'multimedia_item.dart' show StreamResult;
import 'stream_quality.dart';

/// [ranked], the links of another episode in their usual order, with those
/// closest to [playing] first. Whoever plays 1080p, since their line or their
/// screen carries no more, is then not given 4K by Next.
///
/// First come the links that aren't known to be higher than [playing], then
/// those that are, whatever their source. Both stand in this order, each group
/// as [ranked] has it:
/// 1. the same [StreamResult.bingeGroup]: the add-on says it is the same
///    release;
/// 2. the same source at the same height;
/// 3. the rest of that source;
/// 4. everyone else's.
///
/// The source is the add-on or the scraper ([StreamResult.finder]). Where one
/// of the two links has none, as a provider's own have none, it is the
/// [StreamResult.providerName].
///
/// Heights count as [StreamQualityTier]s, so 1072 lines are 1080p. A link's
/// height is its [StreamResult.quality], else what its label says; that of an
/// adaptive link is unknown. A link of unknown height is never taken for a
/// higher one, and when [playing]'s own height is unknown, no link is.
///
/// It reads nothing but the links, so any title's next episode can use it.
/// [ranked] is left as it is, and is the answer itself when nothing is playing.
List<StreamResult> closestFirst(
  List<StreamResult> ranked, {
  StreamResult? playing,
}) {
  if (playing == null) return ranked;
  final group = playing.bingeGroup;
  final hasGroup = group != null && group.trim().isNotEmpty;
  final tier = tierOfLink(playing);

  // Four groups that are no higher, then the same four of the higher ones.
  final groups = List.generate(8, (_) => <StreamResult>[]);
  for (final link in ranked) {
    final linkTier = tierOfLink(link);
    final isHigher = _isHigher(linkTier, than: tier);
    final place = hasGroup && link.bingeGroup == group
        ? 0
        : !_sameSource(link, playing)
        ? 3
        : linkTier == tier
        ? 1
        : 2;
    groups[isHigher ? 4 + place : place].add(link);
  }
  return [for (final group in groups) ...group];
}

/// Whether [link] is from the source of [playing] and isn't known to be higher
/// than it, both as [closestFirst] has it.
///
/// With such a link there, a link of that source, or of the same release, is
/// the first of [closestFirst]'s answer, whatever anybody else still finds. So
/// whoever looks for the next episode needn't wait for the others.
bool isCloseEnough(StreamResult link, {required StreamResult playing}) =>
    _sameSource(link, playing) &&
    !_isHigher(tierOfLink(link), than: tierOfLink(playing));

/// Whether [tier] is known to be higher than [than].
bool _isHigher(StreamQualityTier tier, {required StreamQualityTier than}) =>
    than != StreamQualityTier.unknown && tier.index > than.index;

/// Whether [a] and [b] were found by the same add-on, scraper or provider.
bool _sameSource(StreamResult a, StreamResult b) =>
    a.finder != null && b.finder != null
    ? a.finder == b.finder
    : a.providerName == b.providerName;

/// How high [link] is, read as the player's own sorter reads it: a height it
/// states, and no height for an adaptive link (0), whose label is not asked.
StreamQualityTier tierOfLink(StreamResult link) => switch (link.quality) {
  null => detectStreamQualityTier(link.source),
  final height when height > 0 => streamQualityTierForHeight(height),
  _ => StreamQualityTier.unknown,
};
