import 'package:meta/meta.dart';

/// The most entries of Trakt's playback list the client reads (plan 3H,
/// Ruling 3H-2): the answer's first, any past them never looked at. A list
/// longer than this is read in part.
const int kTraktPlaybackMaxEntries = 1000;

/// The most UTF-16 units of a title the client keeps (Ruling 3H-2), cut on a
/// code-point boundary as Home's feed cuts a title (Ruling 3D-42(c)).
const int kTraktTitleMaxUnits = 512;

/// Where Trakt's client asks: Trakt's own addresses by default, a stand-in's in a
/// test or a device suite.
@immutable
final class TraktEndpoints {
  const TraktEndpoints({
    this.api = 'https://api.trakt.tv',
    this.auth = 'https://auth.trakt.tv',
    this.site = 'trakt.tv',
  });

  /// The API's root, with no trailing slash: a request is `'$api<path>'`.
  final String api;

  /// The root of what signs somebody in, which Trakt keeps apart since 2026.
  final String auth;

  /// The host whose pages a code may be typed at, and those under it.
  final String site;

  /// Where [userCode] is filled in already. Trakt doesn't send this address; it
  /// was seen to work with a real account on 2026-12-24.
  Uri pageWithCode(String userCode) =>
      Uri.parse(auth).replace(pathSegments: ['activate', userCode]);

  @override
  bool operator ==(Object other) =>
      other is TraktEndpoints &&
      other.api == api &&
      other.auth == auth &&
      other.site == site;

  @override
  int get hashCode => Object.hash(api, auth, site);
}

/// What a play does, as Trakt is told of it: its names are the addresses'.
enum TraktPlay { start, pause, stop }

/// What a paused entry of Trakt's playback list is: a film, or an episode of
/// a series.
enum TraktPlaybackKind { movie, episode }

/// One paused entry of Trakt's playback list, as the client reads it (Ruling
/// 3H-2).
///
/// A film's title and ids are its own. An episode's are its series': its
/// [title] is the show's, and its [tmdbId] and [imdbId] the show's, with the
/// episode's own IMDb id apart, as [episodeImdbId]. Equal by every field.
@immutable
final class TraktPlaybackItem {
  const TraktPlaybackItem({
    required this.playbackId,
    required this.kind,
    required this.title,
    this.tmdbId,
    this.imdbId,
    this.season,
    this.episode,
    this.episodeImdbId,
    required this.progress,
    required this.pausedAt,
  });

  /// The entry's playback id: what a remove names, 1 or more.
  final int playbackId;

  final TraktPlaybackKind kind;

  /// The film's title, or the episode's series', cut to
  /// [kTraktTitleMaxUnits] units.
  final String title;

  /// The film's TMDB id, or the series', from 1 to 999,999,999.
  final int? tmdbId;

  /// The film's IMDb id, or the series': `tt` and digits.
  final String? imdbId;

  /// The episode's season, 0 for the specials. A film has none.
  final int? season;

  /// The episode's number in its season. A film has none.
  final int? episode;

  /// The episode's own IMDb id: `tt` and digits. A film has none.
  final String? episodeImdbId;

  /// How much was watched, as a percentage from 0 to 100.
  final double progress;

  /// When it was paused, in UTC.
  final DateTime pausedAt;

  @override
  bool operator ==(Object other) =>
      other is TraktPlaybackItem &&
      other.playbackId == playbackId &&
      other.kind == kind &&
      other.title == title &&
      other.tmdbId == tmdbId &&
      other.imdbId == imdbId &&
      other.season == season &&
      other.episode == episode &&
      other.episodeImdbId == episodeImdbId &&
      other.progress == progress &&
      other.pausedAt == pausedAt;

  @override
  int get hashCode => Object.hash(
    playbackId,
    kind,
    title,
    tmdbId,
    imdbId,
    season,
    episode,
    episodeImdbId,
    progress,
    pausedAt,
  );

  /// Its kind, its TMDB id, an episode's season and number, and its progress:
  /// never its title or its playback id (Ruling 3H-2).
  @override
  String toString() {
    final at = kind == TraktPlaybackKind.episode
        ? ', S${season ?? '?'} E${episode ?? '?'}'
        : '';
    return 'TraktPlaybackItem(${kind.name}, tmdb ${tmdbId ?? 'none'}$at, '
        '$progress%)';
  }
}
