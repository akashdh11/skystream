import 'package:html_unescape/html_unescape.dart';
import 'package:collection/collection.dart';

import '../config/tmdb_config.dart';
import '../extensions/extension_id.dart';

enum MultimediaContentType { movie, series, anime, livestream, other }

/// A show's run. [unknown] when nothing said: no chip claims a status its
/// source never gave.
enum ShowStatus { completed, ongoing, upcoming, unknown }

enum DubStatus { none, dubbed, subbed }

class Actor {
  final String name;
  final String? image;
  final String? role;
  final Actor? voiceActor;

  /// Whether [role] is one of CloudStream's three role names (Main,
  /// Supporting, Background), which the screens translate, rather than free
  /// text an extension wrote, which they show as it is.
  final bool roleIsEnum;

  Actor({
    required this.name,
    this.image,
    this.role,
    this.voiceActor,
    this.roleIsEnum = false,
  });

  factory Actor.fromJson(Map<String, dynamic> json) {
    return Actor(
      name: (json['name'] as String?) ?? '',
      image: json['image'] as String?,
      role: (json['role'] as String?) ?? (json['roleString'] as String?),
      voiceActor: json['voiceActor'] != null
          ? Actor.fromJson(Map<String, dynamic>.from(json['voiceActor'] as Map))
          : null,
      roleIsEnum: (json['roleIsEnum'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'image': image,
      'role': role,
      'voiceActor': voiceActor?.toJson(),
      'roleIsEnum': roleIsEnum,
    };
  }
}

class Trailer {
  final String url;
  final Map<String, String>? headers;

  /// The URL is the video itself, not a page an extractor reads
  /// (CloudStream's `TrailerData.raw`).
  final bool raw;
  final String? referer;

  Trailer({required this.url, this.headers, this.raw = false, this.referer});

  factory Trailer.fromJson(Map<String, dynamic> json) {
    return Trailer(
      url: (json['url'] as String?) ?? (json['extractorUrl'] as String?) ?? '',
      headers: json['headers'] != null
          ? Map<String, String>.from(json['headers'] as Map)
          : null,
      raw: (json['raw'] as bool?) ?? false,
      referer: json['referer'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {'url': url, 'headers': headers, 'raw': raw, 'referer': referer};
  }
}

class NextAiring {
  final int episode;
  final int unixTime;
  final int? season;

  NextAiring({required this.episode, required this.unixTime, this.season});

  factory NextAiring.fromJson(Map<String, dynamic> json) {
    return NextAiring(
      episode: (json['episode'] as int?) ?? 0,
      unixTime: (json['unixTime'] as int?) ?? 0,
      season: json['season'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {'episode': episode, 'unixTime': unixTime, 'season': season};
  }
}

/// A season's own name, as an extension gives it (CloudStream's
/// `SeasonData`): shown as "Season [displaySeason]: [name]", or [name] alone
/// when there is no number to show.
class SeasonName {
  final int season;
  final String? name;
  final int? displaySeason;

  const SeasonName({required this.season, this.name, this.displaySeason});

  factory SeasonName.fromJson(Map<String, dynamic> json) => SeasonName(
    season: (json['season'] as num?)?.toInt() ?? 0,
    name: json['name'] as String?,
    displaySeason: (json['displaySeason'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'season': season,
    'name': name,
    'displaySeason': displaySeason,
  };
}

class MultimediaItem {
  static final _unescape = HtmlUnescape();
  final String title;
  final String url;
  final String posterUrl;
  final String? bannerUrl;
  final String? logoUrl;
  final String? description;
  final MultimediaContentType contentType;

  /// By season, then by number; those that share both in the order they were
  /// sent.
  final List<Episode>? episodes;
  final String? provider;
  final Map<String, String>? headers;

  // New parity fields
  final int? year;
  final double? score;
  final int? duration;
  final ShowStatus status;
  final List<String>? tags;
  final String? contentRating;
  final List<Actor>? cast;
  final List<Trailer>? trailers;
  final List<MultimediaItem>? recommendations;
  final Map<String, String>? syncData;
  final String? playbackPolicy;
  final bool isAdult;
  final NextAiring? nextAiring;

  /// Not out yet: nothing to play (CloudStream's `comingSoon`).
  final bool comingSoon;

  /// The extension's own names for its seasons.
  final List<SeasonName>? seasonNames;
  final List<StreamResult>? streams;

  final int? tmdbId;
  final String? imdbId;
  final String? source;

  /// The manifest URL of the Stremio add-on that described this title, for an
  /// add-on item: Continue Watching reopens the title through it, and the
  /// player asks it for the next episode's links unless [streamAddonUrl]
  /// names another.
  final String? addonUrl;

  /// The manifest URL of the Stremio add-on whose link is playing, when one
  /// is: the player asks it for the next episode's links, as Stremio goes on
  /// with the add-on a show started on. A link picked from another add-on's
  /// (Lumentrio's, for a title Cinemeta described) leaves [addonUrl] as it is.
  final String? streamAddonUrl;

  /// The type that add-on published the title as (`movie`, `series`, `other`,
  /// `tv`...). Bridges such as QRSVerse answer only on the type they published.
  final String? addonType;

  MultimediaItem({
    required this.title,
    required this.url,
    required this.posterUrl,
    this.bannerUrl,
    this.logoUrl,
    this.description,
    this.contentType = MultimediaContentType.movie,
    List<Episode>? episodes,
    this.provider,
    this.headers,
    this.year,
    this.score,
    this.duration,
    this.status = ShowStatus.unknown,
    this.tags,
    this.contentRating,
    this.cast,
    this.trailers,
    this.recommendations,
    this.syncData,
    this.playbackPolicy,
    this.isAdult = false,
    this.nextAiring,
    this.comingSoon = false,
    this.seasonNames,
    this.streams,
    this.tmdbId,
    this.imdbId,
    this.source,
    this.addonUrl,
    this.streamAddonUrl,
    this.addonType,
  }) : episodes = episodes == null ? null : _inOrder(episodes);

  /// A list of its own with [sent] by season, then by number. Episodes that
  /// share both, as those a source sent with no number do, keep the order they
  /// were sent in: Dart's `sort` shuffles equal elements once there are more
  /// than 32, and this runs at every copy of an item (plan 4B, 4B-R2). A list
  /// in order already, as every copy's is, is not sorted.
  static List<Episode> _inOrder(List<Episode> sent) {
    int compare(Episode a, Episode b) => a.season != b.season
        ? a.season.compareTo(b.season)
        : a.episode.compareTo(b.episode);
    final own = List<Episode>.of(sent);
    if (!own.isSorted(compare)) mergeSort(own, compare: compare);
    return own;
  }

  factory MultimediaItem.fromJson(Map<String, dynamic> json) {
    if (json.containsKey('media_type') &&
        json.containsKey('vote_average') &&
        !json.containsKey('posterUrl')) {
      return MultimediaItem.fromTmdbJson(json);
    }
    final title = json['title'] != null
        ? _unescape.convert(json['title'] as String)
        : '';

    final String? typeStr =
        (json['type'] as String?) ?? (json['contentType'] as String?);
    final MultimediaContentType type = MultimediaItem.parseContentType(typeStr);

    final Map<String, String>? syncData = json['syncData'] != null
        ? Map<String, String>.from(json['syncData'] as Map)
        : null;

    return MultimediaItem(
      title: title,
      url: (json['url'] as String?) ?? '',
      posterUrl: (json['posterUrl'] as String?) ?? '',
      bannerUrl:
          (json['backgroundPosterUrl'] as String?) ??
          (json['bannerUrl'] as String?),
      logoUrl: json['logoUrl'] as String?,
      description: json['description'] != null
          ? _unescape.convert(json['description'] as String)
          : null,
      contentType: type,
      episodes: json['episodes'] != null
          ? (json['episodes'] as List)
                .map<Episode>(
                  (e) => Episode.fromJson(Map<String, dynamic>.from(e as Map)),
                )
                .toList()
          : null,
      streams: json['streams'] != null
          ? (json['streams'] as List)
                .map<StreamResult>(
                  (s) => StreamResult.fromJson(
                    Map<String, dynamic>.from(s as Map),
                  ),
                )
                .toList()
          : null,
      provider: json['provider'] as String?,
      headers: json['headers'] != null
          ? Map<String, String>.from(json['headers'] as Map)
          : null,
      year: json['year'] as int?,
      score: (json['score'] as num?)?.toDouble(),
      duration: json['duration'] as int?,
      status: _parseShowStatus(json['status'] ?? json['showStatus']),
      tags: json['tags'] != null
          ? List<String>.from(json['tags'] as List)
          : null,
      cast: json['cast'] != null || json['actors'] != null
          ? ((json['cast'] ?? json['actors']) as List)
                .map<Actor>(
                  (a) => Actor.fromJson(Map<String, dynamic>.from(a as Map)),
                )
                .toList()
          : null,
      trailers: json['trailers'] != null
          ? (json['trailers'] as List)
                .map<Trailer>(
                  (t) => Trailer.fromJson(Map<String, dynamic>.from(t as Map)),
                )
                .toList()
          : null,
      recommendations: json['recommendations'] != null
          ? (json['recommendations'] as List)
                .map<MultimediaItem>(
                  (r) => MultimediaItem.fromJson(
                    Map<String, dynamic>.from(r as Map),
                  ),
                )
                .toList()
          : null,
      syncData: syncData,
      playbackPolicy:
          (json['playbackPolicy'] as String?) ?? (json['vpnStatus'] as String?),
      isAdult: (json['isAdult'] as bool?) ?? false,
      nextAiring: json['nextAiring'] != null
          ? NextAiring.fromJson(
              Map<String, dynamic>.from(json['nextAiring'] as Map),
            )
          : null,
      comingSoon: (json['comingSoon'] as bool?) ?? false,
      seasonNames: json['seasonNames'] != null
          ? (json['seasonNames'] as List)
                .map<SeasonName>(
                  (s) =>
                      SeasonName.fromJson(Map<String, dynamic>.from(s as Map)),
                )
                .toList()
          : null,
      // Top level first, then `syncData`.
      //
      // `syncData` is the DOCUMENTED way for a plugin to report external ids
      // - the developer guide specifies `{ mal: "123", tmdb: "456" }` and
      // describes no top-level id field at all - and every plugin in the
      // catalogue that carries ids follows it. Nothing here read them, so the
      // app behaved as though those plugins had sent nothing, went off to
      // TMDB to guess a title it had already been told the answer for, and
      // could land on a different film entirely.
      //
      // The top-level keys are kept ahead of it because items built inside
      // the app (from TMDB, from a details route) set them directly.
      tmdbId: (json['tmdbId'] as int?) ?? _syncTmdbId(syncData),
      imdbId: (json['imdbId'] as String?) ?? _syncImdbId(syncData),
      source: json['source'] as String?,
      addonUrl: json['addonUrl'] as String?,
      streamAddonUrl: json['streamAddonUrl'] as String?,
      addonType: json['addonType'] as String?,
    );
  }

  /// What plugins file a TMDB id under in `syncData`.
  static const _tmdbKeys = ['tmdb', 'tmdbId', 'tmdb_id', 'themoviedb'];

  /// The TMDB id a plugin filed under `syncData`, or null.
  ///
  /// Plugins send it as a string; anything that is not a plain number is
  /// ignored rather than guessed at.
  static int? _syncTmdbId(Map<String, String>? syncData) {
    if (syncData == null) return null;
    for (final key in _tmdbKeys) {
      final raw = syncData[key];
      if (raw == null || raw.isEmpty) continue;
      final parsed = int.tryParse(raw.trim());
      if (parsed != null && parsed > 0) return parsed;
    }
    return null;
  }

  /// The IMDb id a plugin filed under `syncData`, or null.
  ///
  /// Only a well-formed `tt` id is accepted: a malformed one would be
  /// promoted to authoritative and sent to the source scrapers and the
  /// tracking services, where a wrong id is worse than no id at all.
  static String? _syncImdbId(Map<String, String>? syncData) {
    if (syncData == null) return null;
    for (final key in const ['imdb', 'imdbId', 'imdb_id']) {
      final raw = syncData[key]?.trim();
      if (raw == null || raw.isEmpty) continue;
      // Stremio-style ids can carry a season and episode - `tt1234567:1:2` -
      // and the title's own id is the head of that. Same rule v2's AddonMeta
      // used.
      final head = raw.split(':').first;
      if (RegExp(r'^tt\d{6,}$').hasMatch(head)) return head;
    }
    return null;
  }

  factory MultimediaItem.fromTmdbJson(Map<String, dynamic> json) {
    final String mTypeStr =
        (json['media_type'] as String?) ??
        (json['title'] != null ? 'movie' : 'tv');
    final title = _unescape.convert(
      (json['title'] as String?) ?? (json['name'] as String?) ?? 'Unknown',
    );
    final date =
        (json['release_date'] as String?) ??
        (json['first_air_date'] as String?) ??
        '';
    final year = int.tryParse(date.split('-').first);
    final posterPath = json['poster_path'] as String?;
    final backdropPath = json['backdrop_path'] as String?;

    // Using simple logic for now, we'll eventually use AppImageFallbacks once we unify more
    final posterUrl = posterPath != null
        ? '${TmdbConfig.posterSizeUrl}$posterPath'
        : '';
    final bannerUrl = backdropPath != null
        ? '${TmdbConfig.backdropSizeUrl}$backdropPath'
        : posterUrl;

    return MultimediaItem(
      title: title,
      url: '', // Needs detail resolving
      posterUrl: posterUrl,
      bannerUrl: bannerUrl,
      description: json['overview'] as String?,
      contentType: MultimediaItem.parseContentType(mTypeStr),
      year: year,
      score: (json['vote_average'] as num?)?.toDouble(),
      tmdbId: json['id'] as int?,
      imdbId: json['imdbId'] as String?,
    );
  }

  /// A source's word for a show's run, CloudStream's and plugins' own as well
  /// as TMDB's, MAL's and AniList's. Any other word says nothing, so no chip
  /// claims a run the source never described.
  static ShowStatus _parseShowStatus(dynamic raw) {
    if (raw == null) return ShowStatus.unknown;
    final str = raw.toString().toLowerCase();
    bool any(List<String> words) => words.any(str.contains);
    if (any(['complet', 'ended', 'finish', 'cancel'])) {
      return ShowStatus.completed;
    }
    if (any(['upcoming', 'soon', 'not yet', 'not_yet', 'planned'])) {
      return ShowStatus.upcoming;
    }
    if (any(['ongoing', 'airing', 'releasing', 'returning', 'continuing'])) {
      return ShowStatus.ongoing;
    }
    return ShowStatus.unknown;
  }

  static MultimediaContentType parseContentType(String? raw) {
    if (raw == null) return MultimediaContentType.movie;
    switch (raw.toLowerCase()) {
      case 'movie':
        return MultimediaContentType.movie;
      case 'series':
      case 'tvseries':
      case 'tv':
        return MultimediaContentType.series;
      case 'anime':
        return MultimediaContentType.anime;
      case 'livestream':
      case 'live':
      case 'iptv':
        return MultimediaContentType.livestream;
      default:
        return MultimediaContentType.other;
    }
  }

  // Compatibility getters for TmdbItem migration
  int get id => tmdbId ?? 0;
  String get mediaType {
    return contentType.name.toUpperCase();
  }

  String get tmdbMediaType =>
      contentType == MultimediaContentType.series ? 'tv' : 'movie';

  String get backdropImageUrl => bannerUrl ?? posterUrl;
  String get posterImageUrl => posterUrl;
  String get thumbnailImageUrl => posterUrl;
  String get releaseDate => year?.toString() ?? '';
  String get overview => description ?? '';
  double get voteAverage => score ?? 0.0;
  String get genresStr => tags?.join(' | ') ?? '';

  /// A copy with what is given in place of its own.
  ///
  /// With [keepTmdbId] false the copy names no TMDB title, neither by
  /// [tmdbId] nor in [syncData], unless it is given one: TMDB numbers films
  /// and shows apart, so a film's number on a show is another title's.
  MultimediaItem copyWith({
    String? title,
    String? url,
    String? posterUrl,
    String? bannerUrl,
    String? logoUrl,
    String? description,
    MultimediaContentType? contentType,
    List<Episode>? episodes,
    String? provider,
    Map<String, String>? headers,
    int? year,
    double? score,
    int? duration,
    ShowStatus? status,
    List<String>? tags,
    String? contentRating,
    List<Actor>? cast,
    List<Trailer>? trailers,
    List<MultimediaItem>? recommendations,
    Map<String, String>? syncData,
    String? playbackPolicy,
    bool? isAdult,
    NextAiring? nextAiring,
    bool? comingSoon,
    List<SeasonName>? seasonNames,
    List<StreamResult>? streams,
    int? tmdbId,
    String? imdbId,
    String? source,
    String? addonUrl,
    String? streamAddonUrl,
    String? addonType,
    bool keepTmdbId = true,
  }) {
    final ids = syncData ?? this.syncData;
    return MultimediaItem(
      title: title ?? this.title,
      url: url ?? this.url,
      posterUrl: posterUrl ?? this.posterUrl,
      bannerUrl: bannerUrl ?? this.bannerUrl,
      logoUrl: logoUrl ?? this.logoUrl,
      description: description ?? this.description,
      contentType: contentType ?? this.contentType,
      episodes: episodes ?? this.episodes,
      provider: provider ?? this.provider,
      headers: headers ?? this.headers,
      year: year ?? this.year,
      score: score ?? this.score,
      duration: duration ?? this.duration,
      status: status ?? this.status,
      tags: tags ?? this.tags,
      contentRating: contentRating ?? this.contentRating,
      cast: cast ?? this.cast,
      trailers: trailers ?? this.trailers,
      recommendations: recommendations ?? this.recommendations,
      syncData: keepTmdbId || ids == null
          ? ids
          : {
              for (final MapEntry(:key, :value) in ids.entries)
                if (!_tmdbKeys.contains(key)) key: value,
            },
      playbackPolicy: playbackPolicy ?? this.playbackPolicy,
      isAdult: isAdult ?? this.isAdult,
      nextAiring: nextAiring ?? this.nextAiring,
      comingSoon: comingSoon ?? this.comingSoon,
      seasonNames: seasonNames ?? this.seasonNames,
      streams: streams ?? this.streams,
      tmdbId: tmdbId ?? (keepTmdbId ? this.tmdbId : null),
      imdbId: imdbId ?? this.imdbId,
      source: source ?? this.source,
      addonUrl: addonUrl ?? this.addonUrl,
      streamAddonUrl: streamAddonUrl ?? this.streamAddonUrl,
      addonType: addonType ?? this.addonType,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'url': url,
      'posterUrl': posterUrl,
      'bannerUrl': bannerUrl,
      'logoUrl': logoUrl,
      'description': description,
      'type': contentType.name,
      'episodes': episodes?.map((e) => e.toJson()).toList(),
      'provider': provider,
      'headers': headers,
      'year': year,
      'score': score,
      'duration': duration,
      'status': status.name,
      'tags': tags,
      'contentRating': contentRating,
      'cast': cast?.map((a) => a.toJson()).toList(),
      'trailers': trailers?.map((t) => t.toJson()).toList(),
      'recommendations': recommendations?.map((r) => r.toJson()).toList(),
      'syncData': syncData,
      'playbackPolicy': playbackPolicy,
      'isAdult': isAdult,
      'nextAiring': nextAiring?.toJson(),
      'comingSoon': comingSoon,
      'seasonNames': seasonNames?.map((s) => s.toJson()).toList(),
      'tmdbId': tmdbId,
      'imdbId': imdbId,
      'streams': streams?.map((s) => s.toJson()).toList(),
      'source': source,
      'addonUrl': addonUrl,
      'streamAddonUrl': streamAddonUrl,
      'addonType': addonType,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MultimediaItem &&
          runtimeType == other.runtimeType &&
          url == other.url &&
          title == other.title &&
          posterUrl == other.posterUrl &&
          provider == other.provider &&
          tmdbId == other.tmdbId &&
          imdbId == other.imdbId &&
          const MapEquality<String, String>().equals(syncData, other.syncData);

  @override
  int get hashCode =>
      url.hashCode ^
      title.hashCode ^
      posterUrl.hashCode ^
      (provider?.hashCode ?? 0) ^
      (tmdbId?.hashCode ?? 0) ^
      (imdbId?.hashCode ?? 0) ^
      const MapEquality<String, String>().hash(syncData);
}

class Episode {
  static final _unescape = HtmlUnescape();
  final String name;
  final String url;
  final int season;
  final int episode;

  /// The lowest number its [season] has, as the source lists it, or null where
  /// that isn't known. Above 1 past season 1, it says that the source numbers
  /// its seasons straight through.
  final int? seasonStart;

  /// Whether [episode] is only this entry's place in its list, since its
  /// provider gave it no number: once the list grows above it, the number is
  /// another entry's. It is there to be shown; `downloadKeyOf` doesn't know an
  /// entry by it.
  final bool numberIsPlace;

  /// The number v2 gave an entry that it knew by another one than today's. v2
  /// kept the marks a person set under it, in [v2Season]:
  /// - for one that has none of its own ([numberIsPlace]), its place in the
  ///   whole list, subs and dubs counted through;
  /// - for a video of a Stremio add-on, the number the add-on says, where the
  ///   app has the video in another season now, or without a number.
  ///
  /// Null for any other entry, and where another of its season and kind has
  /// that number itself: there the mark is that one's.
  final int? v2Number;

  /// The season v2 had the entry of [v2Number] in, or null when it is [season].
  final int? v2Season;

  /// Whether [episode] is this entry's own number, which it is known by: one
  /// above 0 that isn't only its place ([numberIsPlace]).
  bool get hasNumber => episode > 0 && !numberIsPlace;

  final String? description;
  final String? posterUrl;
  final Map<String, String>? headers;

  // Parity fields
  final double? rating;
  final int? runtime;
  final String? airDate;

  /// When it aired, or airs: CloudStream's `date`, kept in UTC. [airDate]
  /// keeps the text the player's episode list shows.
  final DateTime? airedAt;
  final DubStatus dubStatus;
  final String? playbackPolicy;
  final List<StreamResult>? streams;

  Episode({
    required this.name,
    required this.url,
    this.season = 0,
    this.episode = 0,
    this.seasonStart,
    this.numberIsPlace = false,
    this.v2Number,
    this.v2Season,
    this.description,
    this.posterUrl,
    this.headers,
    this.rating,
    this.runtime,
    this.airDate,
    this.airedAt,
    this.dubStatus = DubStatus.none,
    this.playbackPolicy,
    this.streams,
  });

  /// This episode with a [name] and a picture that its source didn't send, null for
  /// what stays as it is. Another picture is another host's, which doesn't get the
  /// [headers] that the source's own is asked for with.
  Episode withFound({String? name, String? posterUrl}) => Episode(
    name: name ?? this.name,
    url: url,
    season: season,
    episode: episode,
    seasonStart: seasonStart,
    numberIsPlace: numberIsPlace,
    v2Number: v2Number,
    v2Season: v2Season,
    description: description,
    posterUrl: posterUrl ?? this.posterUrl,
    headers: posterUrl == null ? headers : null,
    rating: rating,
    runtime: runtime,
    airDate: airDate,
    airedAt: airedAt,
    dubStatus: dubStatus,
    playbackPolicy: playbackPolicy,
    streams: streams,
  );

  factory Episode.fromJson(Map<String, dynamic> json) {
    final name = json['name'] != null
        ? _unescape.convert(json['name'] as String)
        : '';
    return Episode(
      name: name,
      url: (json['url'] as String?) ?? '',
      season: (json['season'] as int?) ?? 0,
      episode: (json['episode'] as int?) ?? 0,
      seasonStart: json['seasonStart'] is int
          ? json['seasonStart'] as int
          : null,
      numberIsPlace: json['numberIsPlace'] == true,
      v2Number: json['v2Number'] is int ? json['v2Number'] as int : null,
      v2Season: json['v2Season'] is int ? json['v2Season'] as int : null,
      description: json['description'] != null
          ? _unescape.convert(json['description'] as String)
          : null,
      posterUrl: json['posterUrl'] as String?,
      headers: json['headers'] != null
          ? Map<String, String>.from(json['headers'] as Map)
          : null,
      rating: (json['rating'] as num?)?.toDouble(),
      runtime: (json['runtime'] as int?) ?? (json['duration'] as int?),
      airDate: json['airDate'] as String?,
      airedAt: json['airedAt'] is num
          ? DateTime.fromMillisecondsSinceEpoch(
              (json['airedAt'] as num).toInt(),
              isUtc: true,
            )
          : null,
      dubStatus: _parseDubStatus(json['dubStatus']),
      playbackPolicy:
          (json['playbackPolicy'] as String?) ?? (json['vpnStatus'] as String?),
      streams: json['streams'] != null
          ? (json['streams'] as List)
                .map<StreamResult>(
                  (s) => StreamResult.fromJson(
                    Map<String, dynamic>.from(s as Map),
                  ),
                )
                .toList()
          : null,
    );
  }

  static DubStatus _parseDubStatus(dynamic raw) {
    if (raw == null) return DubStatus.none;
    if (raw is DubStatus) return raw;
    final str = raw.toString().trim().toLowerCase();
    if (str == 'dub' || str == 'dubbed') return DubStatus.dubbed;
    if (str == 'sub' || str == 'subbed') return DubStatus.subbed;
    return DubStatus.none;
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'url': url,
      'season': season,
      'episode': episode,
      'seasonStart': ?seasonStart,
      // Only when it is, so a stored episode with its own number stays as it
      // was.
      if (numberIsPlace) 'numberIsPlace': true,
      'v2Number': ?v2Number,
      'v2Season': ?v2Season,
      'description': description,
      'posterUrl': posterUrl,
      'headers': headers,
      'rating': rating,
      'runtime': runtime,
      'airDate': airDate,
      'airedAt': airedAt?.millisecondsSinceEpoch,
      'dubStatus': dubStatus.name,
      'playbackPolicy': playbackPolicy,
      'streams': streams?.map((s) => s.toJson()).toList(),
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Episode &&
          runtimeType == other.runtimeType &&
          url == other.url &&
          season == other.season &&
          episode == other.episode;

  @override
  int get hashCode => url.hashCode ^ season.hashCode ^ episode.hashCode;
}

/// A plugin's `quality`, as a height in lines: `0` is adaptive - an HLS
/// master that offers several, which the player lists in its Quality tab.
///
/// Plugins write it as a number (`1080`) or a string: `"1080p"`, `"720"`,
/// `"4K"`/`"UHD"` (2160), `"2K"` (1440), `"Auto"` (0). Anything else is
/// ignored, and so is the number 400: CloudStream's and skystream-extractors'
/// `Qualities.Unknown`, which a plugin passing an extractor's links on hands
/// over as it is.
int? parseStreamQuality(Object? value) {
  if (value is num) {
    if (!value.isFinite) return null;
    final height = value.round();
    if (height == 0) return 0;
    if (height == _kUnknownStreamQuality) return null;
    return _plausibleHeight(height);
  }
  if (value is! String) return null;
  final text = value.trim().toLowerCase();
  if (text == 'auto') return 0;
  if (text == '4k' || text == 'uhd') return 2160;
  if (text == '2k') return 1440;
  final match = _qualityDigits.firstMatch(text);
  return match == null ? null : _plausibleHeight(int.parse(match.group(1)!));
}

/// `Qualities.Unknown` in CloudStream and skystream-extractors.
const int _kUnknownStreamQuality = 400;

final RegExp _qualityDigits = RegExp(r'^(\d{3,4})\s*p?$');

/// [height] when a picture could be that tall: 144p up to 8K.
int? _plausibleHeight(int height) =>
    height >= 144 && height <= 4320 ? height : null;

/// The system that a link says it is protected with.
enum DrmKind {
  widevine,
  playready,
  clearKey;

  /// The one that a link's JSON calls [name]. Null for none, and for one that
  /// this version doesn't know.
  static DrmKind? named(Object? name) => values.asNameMap()[name];
}

class StreamResult {
  final String url;
  final String source;

  /// What its finder calls the file, where [source] doesn't say it: a Stremio
  /// add-on's [source] is made of facts ("1080p · 2.1 GB"), and two of its files
  /// can share them all. For showing only: nothing is known or chosen by it, and
  /// it isn't in the JSON. Null for every other link.
  final String? fileName;

  /// The stream's height in lines, or `0` for an adaptive stream - an HLS
  /// master offering several qualities, which the player lists in its
  /// Quality tab. Null when the plugin gave none; see [parseStreamQuality].
  final int? quality;

  /// Display name of the plugin/provider that produced this stream. It is shown
  /// in the player source list and used by cross-provider source switching.
  final String providerName;
  final Map<String, String>? headers;
  final List<SubtitleFile>? subtitles;
  final String? drmKid;
  final String? drmKey;
  final String? licenseUrl;

  /// Which protection the source says the stream has. Null when it says none, or
  /// one that nobody here knows: then the licence's address is all there is to
  /// go by.
  final DrmKind? drmKind;

  /// How the source says the stream is delivered: `hls`, `dash` or
  /// `progressive`. Null when it says nothing.
  final String? mediaType;

  /// Names the interceptor the extension wants the stream's requests to go
  /// through, for example `cs3:42`. Null for almost every stream.
  final String? interceptorHandle;

  /// An add-on's own sign for "the same release, another episode": of the
  /// next episode's links, the one with the same group goes on with this one.
  /// Stremio add-ons give one, and not all of them; null when there is none.
  /// `closestFirst` reads it, so a copy of a link has to keep it, as [copyWith]
  /// does.
  final String? bingeGroup;

  /// The add-on or the scraper that found this link, for a Stremio or a Nuvio
  /// one; null for a provider's own. [providerName] can also name a server
  /// inside the add-on, so `closestFirst` knows "the same source" by this one.
  ///
  /// Not in the JSON, and never logged as it stands: a Stremio add-on's id is
  /// its address, which can hold a person's key.
  final ExtensionId? finder;

  /// The torrent a debrid link was made from: its magnet, and the name of the
  /// file in it that was asked for. Null for every other link. With both, debrid
  /// can be asked for that very file again once the link has run out.
  ///
  /// Not in the JSON, and never logged: a magnet says what somebody watches.
  final ({String magnet, String? filename})? madeFrom;

  const StreamResult({
    required this.url,
    required this.source,
    this.fileName,
    this.providerName = 'Unknown',
    this.quality,
    this.headers,
    this.subtitles,
    this.drmKid,
    this.drmKey,
    this.licenseUrl,
    this.drmKind,
    this.mediaType,
    this.interceptorHandle,
    this.bingeGroup,
    this.finder,
    this.madeFrom,
  });

  String get displaySource =>
      providerName.trim().isEmpty ? source : '$providerName · $source';

  StreamResult copyWith({
    String? url,
    String? source,
    String? fileName,
    String? providerName,
    int? quality,
    Map<String, String>? headers,
    List<SubtitleFile>? subtitles,
    String? drmKid,
    String? drmKey,
    String? licenseUrl,
    DrmKind? drmKind,
    String? mediaType,
    String? interceptorHandle,
    String? bingeGroup,
    ExtensionId? finder,
    ({String magnet, String? filename})? madeFrom,
  }) {
    return StreamResult(
      url: url ?? this.url,
      source: source ?? this.source,
      fileName: fileName ?? this.fileName,
      providerName: providerName ?? this.providerName,
      quality: quality ?? this.quality,
      headers: headers ?? this.headers,
      subtitles: subtitles ?? this.subtitles,
      drmKid: drmKid ?? this.drmKid,
      drmKey: drmKey ?? this.drmKey,
      licenseUrl: licenseUrl ?? this.licenseUrl,
      drmKind: drmKind ?? this.drmKind,
      mediaType: mediaType ?? this.mediaType,
      interceptorHandle: interceptorHandle ?? this.interceptorHandle,
      bingeGroup: bingeGroup ?? this.bingeGroup,
      finder: finder ?? this.finder,
      madeFrom: madeFrom ?? this.madeFrom,
    );
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    'source': source,
    'providerName': providerName,
    'quality': quality,
    'headers': headers,
    'subtitles': subtitles?.map((x) => x.toJson()).toList(),
    'drmKid': drmKid,
    'drmKey': drmKey,
    'licenseUrl': licenseUrl,
    'mediaType': mediaType,
    'interceptorHandle': interceptorHandle,
    // Only when there is one, so a stored link without one stays as it was.
    'drmKind': ?drmKind?.name,
    'bingeGroup': ?bingeGroup,
  };

  factory StreamResult.fromJson(Map<String, dynamic> json) {
    return StreamResult(
      url: (json['url'] as String?) ?? '',
      source: (json['source'] as String?) ?? 'Unknown',
      providerName: (json['providerName'] as String?) ?? 'Unknown',
      quality: parseStreamQuality(json['quality']),
      headers: json['headers'] != null
          ? Map<String, String>.from(json['headers'] as Map)
          : null,
      subtitles: json['subtitles'] != null
          ? (json['subtitles'] as List)
                .map(
                  (x) => SubtitleFile.fromJson(
                    Map<String, dynamic>.from(x as Map),
                  ),
                )
                .toList()
          : null,
      drmKid: json['drmKid'] as String?,
      drmKey: json['drmKey'] as String?,
      licenseUrl: json['licenseUrl'] as String?,
      drmKind: DrmKind.named(json['drmKind']),
      mediaType: json['mediaType'] as String?,
      interceptorHandle: json['interceptorHandle'] as String?,
      // Plugins write this JSON too, and v2 read no group from it: one that is
      // no text must not fail the whole title.
      bingeGroup: switch (json['bingeGroup']) {
        final String group => group,
        _ => null,
      },
    );
  }
}

class SubtitleFile {
  final String url;
  final String label;
  final String? lang;

  SubtitleFile({required this.url, required this.label, this.lang});

  Map<String, dynamic> toJson() => {'url': url, 'label': label, 'lang': lang};

  factory SubtitleFile.fromJson(Map<String, dynamic> json) {
    return SubtitleFile(
      url: (json['url'] as String?) ?? '',
      label: (json['label'] as String?) ?? 'Unknown',
      lang: json['lang'] as String?,
    );
  }
}
