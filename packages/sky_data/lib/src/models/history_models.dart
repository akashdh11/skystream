import 'package:meta/meta.dart';

/// The sound and the subtitle that a person chose by hand in a title, in the
/// player's own words: a language and what kind it is of, or that there are to be no
/// subtitles.
///
/// Null says nothing of the one, and an empty text that there is no choice any more.
typedef ChosenTracks = ({String? audio, String? subtitle});

/// A title in the watch history: what v2's `saveProgress` stored under the
/// title's URL in `history_box` (`storage_service.dart:516-546`).
///
/// The writer stamps [updatedAtMs]; the store never reads a clock. Equality
/// covers every field.
@immutable
class HistoryEntry {
  const HistoryEntry({
    required this.titleUrl,
    required this.title,
    required this.posterUrl,
    this.bannerUrl,
    this.description,
    required this.contentType,
    this.provider,
    this.tmdbId,
    this.imdbId,
    this.source,
    this.addonUrl,
    this.addonType,
    required this.positionMs,
    required this.durationMs,
    this.lastStreamUrl,
    this.lastEpisodeUrl,
    this.season,
    this.episode,
    this.episodeTitle,
    this.episodePosterUrl,
    required this.updatedAtMs,
  });

  /// The title's URL in full: the key, v2's `url`.
  final String titleUrl;
  final String title;
  final String posterUrl;
  final String? bannerUrl;
  final String? description;

  /// The string v2 wrote, `MultimediaContentType.name` (such as `'series'`),
  /// kept as it is so a v2 map reads back unchanged.
  final String contentType;
  final String? provider;
  final int? tmdbId;
  final String? imdbId;

  /// Where a Stremio title came from, so it can be reopened through that
  /// add-on.
  final String? source;
  final String? addonUrl;
  final String? addonType;

  /// v2's `position`.
  final int positionMs;

  /// v2's `duration`.
  final int durationMs;
  final String? lastStreamUrl;

  /// The episode played last, for a series; its own row in the episode table
  /// has the same URL.
  final String? lastEpisodeUrl;
  final int? season;
  final int? episode;
  final String? episodeTitle;
  final String? episodePosterUrl;

  /// When the row was written, in milliseconds since the epoch: v2's
  /// `timestamp`.
  final int updatedAtMs;

  /// The map v2 stored for this title, with all 21 of its keys present, null
  /// or not, as v2's maps always were. `url` is [titleUrl], `position`
  /// [positionMs], `duration` [durationMs] and `timestamp` [updatedAtMs]; the
  /// other keys are the fields of the same name.
  Map<String, Object?> toV2Map() => {
    'title': title,
    'url': titleUrl,
    'posterUrl': posterUrl,
    'bannerUrl': bannerUrl,
    'description': description,
    'contentType': contentType,
    'provider': provider,
    'tmdbId': tmdbId,
    'imdbId': imdbId,
    'source': source,
    'addonUrl': addonUrl,
    'addonType': addonType,
    'position': positionMs,
    'duration': durationMs,
    'lastStreamUrl': lastStreamUrl,
    'lastEpisodeUrl': lastEpisodeUrl,
    'season': season,
    'episode': episode,
    'episodeTitle': episodeTitle,
    'episodePosterUrl': episodePosterUrl,
    'timestamp': updatedAtMs,
  };

  @override
  bool operator ==(Object other) =>
      other is HistoryEntry &&
      other.titleUrl == titleUrl &&
      other.title == title &&
      other.posterUrl == posterUrl &&
      other.bannerUrl == bannerUrl &&
      other.description == description &&
      other.contentType == contentType &&
      other.provider == provider &&
      other.tmdbId == tmdbId &&
      other.imdbId == imdbId &&
      other.source == source &&
      other.addonUrl == addonUrl &&
      other.addonType == addonType &&
      other.positionMs == positionMs &&
      other.durationMs == durationMs &&
      other.lastStreamUrl == lastStreamUrl &&
      other.lastEpisodeUrl == lastEpisodeUrl &&
      other.season == season &&
      other.episode == episode &&
      other.episodeTitle == episodeTitle &&
      other.episodePosterUrl == episodePosterUrl &&
      other.updatedAtMs == updatedAtMs;

  @override
  int get hashCode => Object.hashAll([
    titleUrl,
    title,
    posterUrl,
    bannerUrl,
    description,
    contentType,
    provider,
    tmdbId,
    imdbId,
    source,
    addonUrl,
    addonType,
    positionMs,
    durationMs,
    lastStreamUrl,
    lastEpisodeUrl,
    season,
    episode,
    episodeTitle,
    episodePosterUrl,
    updatedAtMs,
  ]);

  /// Without the add-on's address and the link: both can hold a person's key.
  @override
  String toString() =>
      'HistoryEntry(titleUrl: $titleUrl, title: $title, '
      'posterUrl: $posterUrl, bannerUrl: $bannerUrl, '
      'description: $description, contentType: $contentType, '
      'provider: $provider, tmdbId: $tmdbId, imdbId: $imdbId, '
      'source: $source, addonType: $addonType, '
      'positionMs: $positionMs, durationMs: $durationMs, '
      'lastEpisodeUrl: $lastEpisodeUrl, '
      'season: $season, episode: $episode, episodeTitle: $episodeTitle, '
      'episodePosterUrl: $episodePosterUrl, updatedAtMs: $updatedAtMs)';
}

/// An episode's progress: what v2 stored under `EP_` + the episode's URL in
/// `history_box` (`storage_service.dart:548-553`), without the title's fields.
///
/// The writer stamps [updatedAtMs]; the store never reads a clock. Equality
/// covers every field.
@immutable
class EpisodeProgressEntry {
  const EpisodeProgressEntry({
    required this.episodeUrl,
    required this.titleUrl,
    this.season,
    this.episode,
    this.episodeTitle,
    this.episodePosterUrl,
    this.lastStreamUrl,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAtMs,
  });

  /// The episode's URL in full: the key, unique across titles as v2's `EP_`
  /// key was. v2's `lastEpisodeUrl` in the row.
  final String episodeUrl;

  /// The title the episode belongs to: v2's `url` in the row. The title's own
  /// row may be gone (v2 kept such orphans).
  final String titleUrl;
  final int? season;
  final int? episode;
  final String? episodeTitle;
  final String? episodePosterUrl;
  final String? lastStreamUrl;

  /// v2's `position`.
  final int positionMs;

  /// v2's `duration`.
  final int durationMs;

  /// When the row was written, in milliseconds since the epoch: v2's
  /// `timestamp`.
  final int updatedAtMs;

  /// v2's 21 keys, as far as this row holds them: `url` is [titleUrl],
  /// `lastEpisodeUrl` [episodeUrl], `position` [positionMs], `duration`
  /// [durationMs] and `timestamp` [updatedAtMs]; the episode fields keep their
  /// names.
  ///
  /// The title-only keys (`title`, `posterUrl`, `bannerUrl`, `description`,
  /// `contentType`, `provider`, `tmdbId`, `imdbId`, `source`, `addonUrl`,
  /// `addonType`) are present and null. v2 stored the title's values there,
  /// but no v2 read returns an `EP_` row's map: `getWatchHistory` skips those
  /// rows, the position and duration getters read only `position` and
  /// `duration`, and `removeFromHistory` reads only `url`.
  Map<String, Object?> toV2Map() => {
    'title': null,
    'url': titleUrl,
    'posterUrl': null,
    'bannerUrl': null,
    'description': null,
    'contentType': null,
    'provider': null,
    'tmdbId': null,
    'imdbId': null,
    'source': null,
    'addonUrl': null,
    'addonType': null,
    'position': positionMs,
    'duration': durationMs,
    'lastStreamUrl': lastStreamUrl,
    'lastEpisodeUrl': episodeUrl,
    'season': season,
    'episode': episode,
    'episodeTitle': episodeTitle,
    'episodePosterUrl': episodePosterUrl,
    'timestamp': updatedAtMs,
  };

  @override
  bool operator ==(Object other) =>
      other is EpisodeProgressEntry &&
      other.episodeUrl == episodeUrl &&
      other.titleUrl == titleUrl &&
      other.season == season &&
      other.episode == episode &&
      other.episodeTitle == episodeTitle &&
      other.episodePosterUrl == episodePosterUrl &&
      other.lastStreamUrl == lastStreamUrl &&
      other.positionMs == positionMs &&
      other.durationMs == durationMs &&
      other.updatedAtMs == updatedAtMs;

  @override
  int get hashCode => Object.hash(
    episodeUrl,
    titleUrl,
    season,
    episode,
    episodeTitle,
    episodePosterUrl,
    lastStreamUrl,
    positionMs,
    durationMs,
    updatedAtMs,
  );

  /// Without the link, which can hold a person's key.
  @override
  String toString() =>
      'EpisodeProgressEntry(episodeUrl: $episodeUrl, titleUrl: $titleUrl, '
      'season: $season, episode: $episode, episodeTitle: $episodeTitle, '
      'episodePosterUrl: $episodePosterUrl, '
      'positionMs: $positionMs, durationMs: $durationMs, '
      'updatedAtMs: $updatedAtMs)';
}
