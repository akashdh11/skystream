/// The qualities a stream offers, as the player's Quality tab lists them, and
/// which of them plays.
///
/// Pure, so the arithmetic is tested without an engine: the engine lists its
/// tracks, and the panel draws the rows.
library;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackInfo, TrackRef, TrackType;

/// The heights of an engine's video [tracks], tallest first, each once: of
/// several at one height the one with the highest bitrate plays, so one row
/// says it. A track that says no height is left out, so a stream without them
/// offers no choice.
List<int> videoLadderOf(Iterable<TrackInfo> tracks) => <int>{
  for (final track in tracks)
    if (track.ref.type == TrackType.video)
      if (track.height case final height? when height > 0) height,
}.toList()..sort((a, b) => b.compareTo(a));

/// What to ask an engine for when the viewer picked [height], or Auto with
/// null: of the tracks as tall as the one that plays under that pick
/// ([heightUnderCap]), the one with the highest bitrate. Null when no track
/// says how tall it is.
TrackRef? videoTrackFor(int? height, Iterable<TrackInfo> tracks) {
  if (height == null) return const TrackRef.auto(TrackType.video);
  final rung = heightUnderCap(height, videoLadderOf(tracks));
  if (rung == null) return null;
  TrackInfo? best;
  for (final track in tracks) {
    if (track.ref.type != TrackType.video || track.height != rung) continue;
    if (best == null || (track.bitrate ?? 0) > (best.bitrate ?? 0)) {
      best = track;
    }
  }
  return best?.ref;
}

/// The height of [ladder] (tallest first) that plays under a cap of [cap]:
/// the tallest at or below it, or the lowest when every height is taller. Null
/// for an empty ladder.
int? heightUnderCap(int cap, List<int> ladder) {
  if (ladder.isEmpty) return null;
  for (final height in ladder) {
    if (height <= cap) return height;
  }
  return ladder.last;
}

/// The height of [ladder] nearest [videoHeight], the picture's height as the
/// engine reports it: a 1088-line decode is the 1080p rendition. Null when
/// either is unknown.
int? nearestLadderHeight(double? videoHeight, List<int> ladder) {
  if (videoHeight == null || videoHeight <= 0 || ladder.isEmpty) return null;
  var nearest = ladder.first;
  for (final height in ladder) {
    if ((height - videoHeight).abs() < (nearest - videoHeight).abs()) {
      nearest = height;
    }
  }
  return nearest;
}
