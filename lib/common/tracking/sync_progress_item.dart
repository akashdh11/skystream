import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show MultimediaContentType;

/// Where somebody stopped a film or an episode, as a service keeps it for every
/// device that person has.
@immutable
final class SyncProgressItem {
  const SyncProgressItem({
    required this.title,
    required this.type,
    required this.progressPercentage,
    required this.pausedAt,
    this.tmdbId,
    this.imdbId,
    this.season,
    this.episode,
  });

  /// The film's title, or the episode's series'. It is a name for want of an id,
  /// and never for the log.
  final String title;

  /// A film, or a series: no service keeps anime apart.
  final MultimediaContentType type;

  /// How much was watched, from 0 to 100.
  final double progressPercentage;

  /// When it was stopped, in UTC.
  final DateTime pausedAt;

  /// The film's TMDB number, or the series'.
  final String? tmdbId;

  /// The film's IMDb id, or the series'.
  final String? imdbId;

  /// The episode's season and its number there. A film has neither.
  final int? season;
  final int? episode;
}
