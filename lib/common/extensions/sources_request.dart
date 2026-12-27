/// What a title's links are asked for, and what is played of it: the title as
/// its page loaded it, and the episode.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, redactAddresses;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show AniListOrigin, LoadedTitle;

/// What the links of a [SourcesRequest] are for.
enum SourcesPurpose {
  /// To play one, and to save one from beside it.
  play,

  /// To save one: the links that can't be are only counted (plan 4E, 4E-R9).
  download,
}

/// One open of a title's sources panel: the title as its page loaded it, and
/// the episode to play, or none for a film.
///
/// Equal only to itself: each open is its own, with a panel of its own.
@immutable
final class SourcesRequest {
  const SourcesRequest({
    required this.title,
    this.episode,
    this.purpose = SourcesPurpose.play,
  });

  /// The title, stamped for the player (Ruling 2J-9).
  final LoadedTitle title;

  /// The episode to play, or null for a film.
  final Episode? episode;

  /// What a link is picked for.
  final SourcesPurpose purpose;

  /// What is played (Ruling 2J-9), and what a provider's links are asked
  /// for: the episode's address; for a film, its one episode's, and for a live
  /// channel, which has no episodes (plan 4B, 4B-R2), the first of the entries
  /// it came with; else the title's own.
  String get videoUrl {
    final episode = this.episode;
    if (episode != null) return episode.url;
    final item = title.item;
    final entry =
        titleKindOf(title) == TitleKind.series || title.origin is AniListOrigin
        ? null
        : item.episodes?.firstOrNull;
    return entry?.url ?? item.url;
  }

  /// The episode the player is told it plays: [episode]; or, of a series or an
  /// anime that has one episode so far, that one. Its page is a film's, but the
  /// player has to mark the episode as watched, or the second one finds no trace
  /// of it next week. Null for a film and a live channel.
  Episode? get playedEpisode =>
      episode ??
      switch (title.item) {
        MultimediaItem(
          contentType: MultimediaContentType.series ||
              MultimediaContentType.anime,
          episodes: [final only],
        ) =>
          only,
        _ => null,
      };

  /// The title and the episode, every address cut to its host.
  @override
  String toString() {
    final episode = this.episode;
    return redactAddresses(
      'SourcesRequest($title, '
      '${episode == null ? 'film' : 'S${episode.season} E${episode.episode}'})',
    );
  }
}
