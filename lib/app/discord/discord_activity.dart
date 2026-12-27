import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

/// How the names of films' files end, for a pattern.
const String filmFileEndings =
    'mkv|mp4|m4v|avi|mov|wmv|flv|webm|ts|m2ts|mpe?g|m3u8?|mpd|torrent';

/// What friends on Discord see of a film: "Watching", its title, which episode it
/// is, and the time that is left.
///
/// There is nothing else in it, and nothing else may come: no address, no name of
/// an extension, a file or an episode, and nothing of a watch party. Whether a title
/// may be shown at all is asked before (`discordTitleCheck`).
@immutable
final class DiscordActivity {
  const DiscordActivity._({
    required this.title,
    this.line,
    this.poster,
    this.start,
    this.end,
  });

  /// What is shown of a film that is [now] like this, at [pace], at the moment
  /// [at]. Null for one without a title that can be shown.
  static DiscordActivity? of(
    FilmNow now,
    FilmPace pace, {
    required DateTime at,
    required AppLocalizations l10n,
  }) {
    final title = _titleOf(now.item.title);
    if (title == null) return null;
    final line = [
      ?_episodeOf(now.episode, l10n),
      if (!pace.plays) l10n.paused,
    ].join(' · ');
    final left = now.length - pace.placeAt(at);
    final runs =
        pace.isMoving && !now.isLive && pace.rate > 0 && left > Duration.zero;
    return DiscordActivity._(
      title: title,
      line: line.isEmpty ? null : line,
      poster: _posterOf(now.item.posterUrl),
      start: runs ? at.subtract(pace.placeAt(at) * (1 / pace.rate)) : null,
      end: runs ? at.add(left * (1 / pace.rate)) : null,
    );
  }

  final String title;

  /// The episode, "Paused", or both.
  final String? line;

  /// TMDB's public address of the poster. Without one Discord shows the app's own
  /// picture.
  final String? poster;

  /// When the film would have begun and when it will be over, if it runs on from
  /// here. Null while it stands, and for a channel.
  final DateTime? start;
  final DateTime? end;

  /// As Discord names it.
  Map<String, Object?> toJson() => {
    // "Watching", and the title beside the person's name.
    'type': 3,
    'status_display_type': 2,
    'details': title,
    'state': ?line,
    if ((start, end) case (final start?, final end?))
      'timestamps': {
        'start': start.millisecondsSinceEpoch,
        'end': end.millisecondsSinceEpoch,
      },
    if (poster case final poster?) 'assets': {'large_image': poster},
  };

  /// Whether [other] looks the same. The times are worked out anew each time, and
  /// may lie a little apart.
  bool looksLike(DiscordActivity other) =>
      other.title == title &&
      other.line == line &&
      other.poster == poster &&
      _isSame(other.start, start) &&
      _isSame(other.end, end);

  static bool _isSame(DateTime? a, DateTime? b) => a == null || b == null
      ? a == b
      : a.difference(b).abs() <= const Duration(seconds: 2);

  /// Discord takes 2 to 128. No film has a name of more than 250, and the patterns
  /// take their time with one.
  static String? _titleOf(String title) {
    if (title.length > 250) return null;
    final words = title.replaceAll(_gaps, ' ').trim();
    if (words.isEmpty || _isNoTitle.hasMatch(words)) return null;
    final kept = StringBuffer();
    for (final character in words.characters) {
      if (kept.length + character.length > 128) break;
      kept.write(character);
    }
    return kept.toString().padRight(2);
  }

  /// Spaces of any kind, and what isn't seen but turns the words around it.
  static final RegExp _gaps = RegExp(
    '[\\s\\x00-\\x1F\\x7F-\\x9F\\u202A-\\u202E\\u2066-\\u2069\\uFEFF]+',
  );

  /// What some extensions have in a title's place: an address, or a file's name,
  /// also without its ending ("The.Film.2020", "The Film 1080p WEB-DL"). Or in it: a
  /// site's name ("The Film - made-up.to").
  static final RegExp _isNoTitle = RegExp(
    r'://|^magnet:|'
    '\\.($filmFileEndings)\$|'
    r'^\S*[^\s.]{2,}\.[^\s.]{2,}\.\S*$|'
    r'[^\s.]{3}\.[a-z]{2}|'
    r'^\S*_\S*$|'
    r'\b(\d{3,4}p|[xh]\.?26[45]|hevc|web-?(dl|rip)|blu-?ray|(br|hd|dvd)-?rip|'
    r'hdtv|remux|10-?bit|amzn|ddp?\d|dts|aac|flac|mp3)\b',
    caseSensitive: false,
  );

  /// Its numbers alone. Its name can be a file's.
  static String? _episodeOf(Episode? episode, AppLocalizations l10n) =>
      switch (episode) {
        Episode(hasNumber: true, :final season, :final episode) =>
          season > 0
              ? l10n.playerSeasonEpisode(season, episode)
              : l10n.playerEpisodeNumber(episode),
        _ => null,
      };

  /// Made anew from the file's name, so that nothing else of [address] goes along.
  static String? _posterOf(String address) =>
      switch (_tmdbPicture.firstMatch(address)) {
        final match? => 'https://image.tmdb.org/t/p/w500/${match[1]}',
        null => null,
      };

  static final RegExp _tmdbPicture = RegExp(
    r'^https://image\.tmdb\.org/t/p/\w+/(\w+\.(?:jpg|png|webp))$',
  );
}
