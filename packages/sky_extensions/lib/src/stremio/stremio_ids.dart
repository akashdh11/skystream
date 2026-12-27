/// The ids add-ons are asked for a title under, and the IMDb id a title name
/// resolves to.
library;

import 'stremio_meta.dart' show StremioMetaPreview;

/// Everything needed to ask add-ons for the links to one movie or episode.
final class StremioStreamRequest {
  const StremioStreamRequest({
    required this.type,
    required this.contentId,
    this.videoId,
    this.season,
    this.episode,
    this.imdbId,
    this.tmdbId,
    this.title,
    this.year,
  });

  /// `movie`, `series`, `other`, `tv`, …
  final String type;

  /// The id of the meta item the person opened (`tt0111161`, `kitsu:1376`).
  final String contentId;

  /// The exact video id the meta add-on published for an episode
  /// (`tt0944947:1:5`), or for a film whose links it keeps under an id of their
  /// own. Authoritative when present.
  final String? videoId;

  final int? season;
  final int? episode;
  final String? imdbId;
  final int? tmdbId;

  /// The display title, used to look up an IMDb id when [contentId] is an
  /// opaque scraper token (`qrs:…`) that answers with empty stream lists.
  final String? title;

  /// The release year, a hint for that lookup.
  final int? year;

  bool get isEpisode => season != null && episode != null;

  /// True unless [contentId] is a universal id (IMDb, TMDB, kitsu, mal, anidb
  /// or tvdb) that every stream add-on understands. Scraper bridges mint
  /// per-provider tokens that often answer 200 with an empty list. An empty
  /// id is opaque.
  bool get hasOpaqueContentId {
    final id = contentId.trim().toLowerCase();
    if (id.isEmpty) return true;
    if (id.startsWith('tt') && RegExp(r'^tt\d').hasMatch(id)) return false;
    if (id.startsWith('tmdb:')) return false;
    if (id.startsWith('kitsu:')) return false;
    if (id.startsWith('mal:')) return false;
    if (id.startsWith('anidb:')) return false;
    if (id.startsWith('tvdb:')) return false;
    return true;
  }

  /// The ids to ask for, in order, repeats and blanks dropped.
  ///
  /// When the content id is a scraper token, the IMDb and TMDB ids go first,
  /// so one empty `qrs:…` answer does not spend an add-on's whole budget
  /// before the id that has links is tried. An opaque episode's last
  /// candidate is the show's own id.
  List<String> get idCandidates {
    final ids = <String>[];

    void add(String? value) {
      final v = value?.trim();
      if (v == null || v.isEmpty || ids.contains(v)) return;
      ids.add(v);
    }

    final base = contentId.split(':').first;
    final imdb = imdbId ?? (contentId.startsWith('tt') ? base : null);
    final opaque = hasOpaqueContentId;

    if (isEpisode) {
      if (opaque) {
        if (imdb != null) add('$imdb:$season:$episode');
        if (tmdbId != null) add('tmdb:$tmdbId:$season:$episode');
        add(videoId);
        add(contentId);
      } else {
        add(videoId);
        if (base.isNotEmpty) add('$base:$season:$episode');
        if (imdb != null) add('$imdb:$season:$episode');
        if (tmdbId != null) add('tmdb:$tmdbId:$season:$episode');
      }
    } else {
      if (opaque) {
        add(imdb);
        if (tmdbId != null) add('tmdb:$tmdbId');
        add(videoId);
        add(contentId);
      } else {
        add(videoId);
        add(contentId);
        add(imdb);
        if (tmdbId != null) add('tmdb:$tmdbId');
      }
    }
    return ids;
  }

  StremioStreamRequest copyWith({
    String? type,
    String? contentId,
    String? videoId,
    int? season,
    int? episode,
    String? imdbId,
    int? tmdbId,
    String? title,
    int? year,
  }) => StremioStreamRequest(
    type: type ?? this.type,
    contentId: contentId ?? this.contentId,
    videoId: videoId ?? this.videoId,
    season: season ?? this.season,
    episode: episode ?? this.episode,
    imdbId: imdbId ?? this.imdbId,
    tmdbId: tmdbId ?? this.tmdbId,
    title: title ?? this.title,
    year: year ?? this.year,
  );
}

/// The IMDb id of the title called [title], among [candidates] a Cinemeta
/// search answered with, as the id with its [score]; null when none fits.
///
/// A candidate needs a name and a `tt` id of five digits or more in its
/// explicit IMDb id, else in its id. It scores 100 for the name exactly, 60
/// for one name containing the other, else its share of words (longer than
/// two letters) times 50, with a floor of 25 below which it is out. A release
/// whose `releaseInfo` (else its `year`), as the add-on wrote it, contains
/// [year] gains 20. The highest score wins, the first of equals.
///
/// `exact` is true when the winner's name is the title exactly, which ends
/// v2's search over the catalog types: the caller asks the next type only
/// when it is false.
///
/// One deliberate difference from v2: the explicit IMDb id is read from
/// `imdb_id`, `imdbId` and `imdb` (v2's scoring read `imdb_id` only).
({String imdbId, int score, bool exact})? pickImdbId(
  List<StremioMetaPreview> candidates, {
  required String title,
  int? year,
}) {
  final needle = title.trim().toLowerCase();
  if (needle.isEmpty) return null;

  String? best;
  var bestScore = -1;
  var bestExact = false;
  for (final candidate in candidates) {
    final name = candidate.name.trim();
    if (name.isEmpty) continue;
    final id = candidate.imdbIdField?.trim() ?? candidate.id.trim();
    final match = RegExp(r'tt\d{5,}', caseSensitive: false).firstMatch(id);
    if (match == null) continue;
    final imdb = match.group(0)!.toLowerCase();

    var score = 0;
    final lower = name.toLowerCase();
    final exact = lower == needle;
    if (exact) {
      score = 100;
    } else if (lower.contains(needle) || needle.contains(lower)) {
      score = 60;
    } else {
      final a = _words(needle);
      final b = _words(lower);
      if (a.isEmpty || b.isEmpty) continue;
      final overlap = a.intersection(b).length;
      score = ((overlap / a.length) * 50).round();
      if (score < 25) continue;
    }

    if (year != null) {
      final info = candidate.releaseInfo ?? candidate.yearText ?? '';
      if (info.contains('$year')) score += 20;
    }
    if (score > bestScore) {
      bestScore = score;
      best = imdb;
      bestExact = exact;
    }
  }
  if (best == null) return null;
  return (imdbId: best, score: bestScore, exact: bestExact);
}

Set<String> _words(String text) =>
    text.split(RegExp(r'[^a-z0-9]+')).where((s) => s.length > 2).toSet();
