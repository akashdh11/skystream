/// One card of Home's synced row (plan 3H, Ruling 3H-5): a title Trakt holds
/// paused, mapped to its TMDB title, with its newest paused entry's place.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart' show TmdbTitle;

/// A title of Trakt's playback list, as the synced feed shows it: one card a
/// title, however many of its episodes are paused (Ruling 3H-5).
///
/// A hand-written value (Ruling 2J-11): equal by every field, its playback
/// ids item by item. Its [toString] names its target's kind and id, its
/// progress, an episode's S E and how many playback ids it holds: never its
/// title, its target's name or its poster's address (Ruling 3H-9).
@immutable
final class SyncedItem {
  const SyncedItem({
    required this.target,
    required this.title,
    required this.playbackIds,
    this.posterUrl,
    required this.progress,
    this.season,
    this.episode,
    this.imdbId,
    required this.pausedAt,
  });

  /// The TMDB title a tap opens, without auto-play (Ruling 3H-8):
  /// `TmdbTitle(kind, id, name: title)`.
  final TmdbTitle target;

  /// Trakt's title: the film's, or the episode's series'.
  final String title;

  /// Every paused entry of the title, newest first, and never none: what
  /// Remove from Trakt deletes (Ruling 3H-7).
  final List<int> playbackIds;

  /// TMDB's poster at `w500`, from the title's details, or null when it has
  /// none or its details failed.
  final String? posterUrl;

  /// How much of the newest entry was watched, from 0 to 1.
  final double progress;

  /// The newest episode's season and number. A film has neither.
  final int? season;
  final int? episode;

  /// The film's IMDb id, or the series': what Continue watching's match
  /// reads (Ruling 3H-10).
  final String? imdbId;

  /// When the newest entry was paused, in UTC.
  final DateTime pausedAt;

  @override
  bool operator ==(Object other) =>
      other is SyncedItem &&
      other.target == target &&
      other.title == title &&
      listEquals(other.playbackIds, playbackIds) &&
      other.posterUrl == posterUrl &&
      other.progress == progress &&
      other.season == season &&
      other.episode == episode &&
      other.imdbId == imdbId &&
      other.pausedAt == pausedAt;

  @override
  int get hashCode => Object.hash(
    target,
    title,
    Object.hashAll(playbackIds),
    posterUrl,
    progress,
    season,
    episode,
    imdbId,
    pausedAt,
  );

  @override
  String toString() {
    final at = season == null && episode == null
        ? ''
        : ', S${season ?? '?'} E${episode ?? '?'}';
    final ids = playbackIds.length == 1
        ? '1 playback id'
        : '${playbackIds.length} playback ids';
    return 'SyncedItem(${target.kind.name} ${target.id}, progress $progress'
        '$at, $ids)';
  }
}
