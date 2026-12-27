/// Catalog and meta objects from an add-on, and their conversion to the app's
/// own [MultimediaItem], so add-on content reuses the existing screens.
///
/// Every scalar is read through [asString] and [asInt] (Ruling 2G-4): ids come
/// back as ints, episode numbers as strings, ratings as either, and a wrongly
/// typed field is absent rather than a failed parse.
library;

import 'package:sky_core/sky_core.dart'
    show
        Actor,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        TmdbConfig,
        Trailer,
        isReservedProviderName;

import 'stremio_json.dart';

/// `MultimediaItem.source` marker for anything that came from an add-on.
const String kStremioItemSource = 'addon';

/// The most items a catalog answer keeps. The rest are dropped, silently.
const int kStremioMaxCatalogItems = 5000;

/// The most videos a meta keeps. The rest are dropped, silently.
const int kStremioMaxVideos = 20000;

/// The most entries each of a meta's other lists keeps (its cast, directors,
/// writers, companies, trailers and genres), and the most of its `links` it
/// reads. The rest are dropped, silently. A catalog entry's genres too.
const int kStremioMaxMetaListLength = 500;

// Text caps (Ruling 2G-4, as Ruling 2G-33 amends it): tolerance keeps more of
// what add-ons send, never unbounded text. Each field is cut to its cap, in
// UTF-16 code units, when it is read, on a boundary that splits no surrogate
// pair.

/// The most of a meta's or a catalog entry's `name` kept.
const int kStremioMaxMetaNameLength = 512;

/// The most of a meta's or a catalog entry's `description` kept.
const int kStremioMaxMetaDescriptionLength = 16384;

/// What a title of an add-on's [type] is to the app (plan 6G, 6G-5b): the one
/// answer for a card, a preview's item and a title's details. The type's case
/// doesn't count.
///
/// With no [videos] it is a preview's: the type's own word, `tv` and `channel`
/// live, and null for a type nobody knows. Else it is a title's whose details
/// are here:
/// - one its add-on says [isLive] is live, but for one of another type than
///   `tv` and `channel` that lists episodes: no flag takes those away;
/// - `tv` is Stremio's type for live channels, and what some add-ons call a
///   show. It is a show when two or more of its videos are no broadcasts
///   ([StremioVideo.isBroadcast]), or when the only one has a number, as a
///   show's first episode has; else it is live;
/// - a `channel` is a list of videos when it has one that is no broadcast; else
///   it is live;
/// - `series` and `show` are shows, and any other type is one when a video has
///   a season and an episode, else a film: bridges publish shows as `other`.
///
/// Under [hasScheduledVideos] the videos of a `tv` or a `channel` are all
/// broadcasts: a guide of what is on. For the other types neither that flag nor
/// a video's times count: Cinemeta sets the flag on every series, one that has
/// ended too, and its videos are episodes.
MultimediaContentType? stremioContentTypeOf(
  String type, {
  List<StremioVideo>? videos,
  bool isLive = false,
  bool hasScheduledVideos = false,
}) {
  final name = _typeName(type);
  if (videos == null) {
    return switch (name) {
      'movie' => MultimediaContentType.movie,
      'series' || 'show' => MultimediaContentType.series,
      'anime' => MultimediaContentType.anime,
      'tv' || 'channel' => MultimediaContentType.livestream,
      _ => null,
    };
  }
  final hasNoList = isLive || hasScheduledVideos;
  final isShow = switch (name) {
    'tv' => !hasNoList && _isShowOnTv(videos),
    'channel' => !hasNoList && videos.any((video) => !video.isBroadcast),
    'series' || 'show' => !isLive || videos.isNotEmpty,
    _ => videos.any(_isInASeason),
  };
  if (isShow) return MultimediaContentType.series;
  return isLive || name == 'tv' || name == 'channel'
      ? MultimediaContentType.livestream
      : MultimediaContentType.movie;
}

/// Whether [videos], those of a `tv` title, are a show's.
bool _isShowOnTv(List<StremioVideo> videos) {
  var entries = 0;
  for (final video in videos) {
    if (video.isBroadcast) continue;
    if (video.hasNumber || ++entries > 1) return true;
  }
  return false;
}

bool _isInASeason(StremioVideo video) =>
    (video.season ?? 0) > 0 && (video.episode ?? 0) > 0;

/// Whether an add-on's video or episode of [season] and [episode] has a number:
/// one of the two is above 0.
bool stremioHasNumber(int? season, int? episode) =>
    (season ?? 0) > 0 || (episode ?? 0) > 0;

/// Whether the name of a title that its add-on published as [type] is a film's
/// or a show's, so that the title may be looked up by it (in Cinemeta, at TMDB).
///
/// A `channel`'s never is, nor is one of the `events`, nor a `tv` title's whose
/// entry has no number ([hasNumber]; [stremioHasNumber]): a show that happens to
/// be called what the channel is called is not that channel, and a film of a
/// match's name not that match. What counts is the type the add-on published,
/// not what the app takes the title for: a live channel that lists two copies of
/// itself is a show to the app, and its name still a channel's.
bool stremioNameIsATitles(String type, {required bool hasNumber}) =>
    switch (_typeName(type)) {
      'channel' || 'events' => false,
      'tv' => hasNumber,
      _ => true,
    };

/// An add-on's [type] as types are compared.
String _typeName(String type) => type.trim().toLowerCase();

/// A cast member of a meta.
final class StremioCastMember {
  const StremioCastMember({
    required this.name,
    required this.character,
    this.photo,
  });

  final String name;
  final String character;

  /// A photo address, or a TMDB profile path.
  final String? photo;

  /// [photo] as an address: one that starts with `http` as it is, a path on
  /// TMDB's profile host, or null when there is none.
  String? get photoUrl {
    final path = photo?.trim();
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http')) return path;
    return '${TmdbConfig.profileSizeUrl}$path';
  }
}

/// A trailer of a meta, as a YouTube key.
final class StremioTrailer {
  const StremioTrailer({
    required this.key,
    required this.type,
    required this.name,
  });

  final String key;
  final String type;
  final String name;
}

/// A production company of a meta.
final class StremioCompany {
  const StremioCompany({required this.name, this.logoPath});

  final String name;
  final String? logoPath;
}

/// A catalog entry: enough to draw a poster tile and to ask for a title.
class StremioMetaPreview {
  const StremioMetaPreview({
    required this.id,
    required this.type,
    required this.name,
    this.poster,
    this.posterShape,
    this.background,
    this.logo,
    this.description,
    this.releaseInfo,
    this.imdbRating,
    this.imdbIdField,
    this.yearField,
    this.yearText,
    this.genres = const [],
  });

  final String id;
  final String type;
  final String name;
  final String? poster;

  /// The shape of [poster] as the add-on wrote it: `poster`, `landscape` or
  /// `square`. Null for none given, which is a poster.
  final String? posterShape;
  final String? background;
  final String? logo;
  final String? description;
  final String? releaseInfo;
  final String? imdbRating;

  /// The IMDb id the meta names (`imdb_id`, `imdbId` or `imdb`), when the
  /// add-on bothers to send one. Scraper bridges usually do not: [imdbId]
  /// falls back to a `tt` primary id.
  final String? imdbIdField;
  final int? yearField;

  /// The `year` field as the add-on wrote it, a number or text, so a range
  /// such as `2005–2013` is kept for [pickImdbId], which looks for a year in
  /// it.
  final String? yearText;
  final List<String> genres;

  static StremioMetaPreview fromJson(Map<String, Object?> json) {
    // Each once: Cinemeta sends the same genres in both.
    final genres = <String>{};
    genres:
    for (final key in const ['genres', 'genre']) {
      final raw = asList(json[key]);
      if (raw == null) continue;
      for (final entry in raw) {
        if (genres.length >= kStremioMaxMetaListLength) break genres;
        final genre = asString(entry)?.trim() ?? '';
        if (genre.isNotEmpty) genres.add(genre);
      }
    }

    return StremioMetaPreview(
      id: asString(json['id']) ?? '',
      type: asString(json['type']) ?? 'movie',
      name: asString(json['name'], max: kStremioMaxMetaNameLength) ?? '',
      poster: asString(json['poster']),
      posterShape: asString(json['posterShape']),
      background: asString(json['background']),
      logo: asString(json['logo']),
      description: asString(
        json['description'],
        max: kStremioMaxMetaDescriptionLength,
      ),
      releaseInfo: asString(json['releaseInfo']),
      imdbRating: asString(json['imdbRating']),
      imdbIdField:
          asString(json['imdb_id']) ??
          asString(json['imdbId']) ??
          asString(json['imdb']),
      yearField: asInt(json['year']),
      yearText: asString(json['year']),
      genres: genres.toList(),
    );
  }

  /// What the title is ([stremioContentTypeOf]), as far as its type says: null
  /// for a type nobody knows.
  MultimediaContentType? get contentType => stremioContentTypeOf(type);

  /// The type handed to `/stream/{type}/{id}` requests.
  ///
  /// Canonical Stremio types are `movie` and `series`. Scraping bridges
  /// publish catalogs as `other` or `tv` and only answer stream requests on
  /// those same types, so whatever the meta declared is kept, lower-cased; it
  /// falls back only when the type is blank.
  String get streamRequestType {
    final name = _typeName(type);
    return name.isEmpty ? 'movie' : name;
  }

  /// The year field when it is strictly between 1800 and 2100, else the first
  /// four digits of [releaseInfo].
  int? get year {
    final field = yearField;
    if (field != null && field > 1800 && field < 2100) return field;
    final info = releaseInfo;
    if (info == null) return null;
    final match = RegExp(r'(\d{4})').firstMatch(info);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// The `tt` id of the title: the explicit field's, else the id's when it
  /// starts with `tt`.
  String? get imdbId {
    final explicit = imdbIdField?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      final match = RegExp(
        r'(tt\d{5,})',
        caseSensitive: false,
      ).firstMatch(explicit);
      if (match != null) return match.group(1)!.toLowerCase();
      if (explicit.toLowerCase().startsWith('tt')) {
        return explicit.split(':').first.toLowerCase();
      }
    }
    if (id.startsWith('tt')) return id.split(':').first;
    return null;
  }

  /// The title as the app's own item. [addonUrl] is the manifest address of
  /// the add-on to ask for this title's links later, and [addonName] its name,
  /// which becomes the item's provider (`Add-on` when it is blank, or a name
  /// the player uses itself, [isReservedProviderName]). A type nobody knows is
  /// a film's.
  MultimediaItem toMultimediaItem({String? addonUrl, String? addonName}) =>
      _itemAs(
        contentType ?? MultimediaContentType.movie,
        addonUrl: addonUrl,
        addonName: addonName,
      );

  /// Whether the item of this title, a [contentType], holds its IMDb and TMDB
  /// ids. The trackers are told of whatever has one, and neither a live title
  /// nor a channel's video is a film or an episode of theirs.
  bool _keepsIds(MultimediaContentType contentType) =>
      contentType != MultimediaContentType.livestream &&
      streamRequestType != 'channel';

  MultimediaItem _itemAs(
    MultimediaContentType contentType, {
    required String? addonUrl,
    required String? addonName,
  }) {
    final named =
        addonName != null &&
        addonName.isNotEmpty &&
        !isReservedProviderName(addonName);
    return MultimediaItem(
      title: name,
      url: id,
      posterUrl: poster ?? '',
      bannerUrl: background,
      logoUrl: logo,
      description: description,
      contentType: contentType,
      provider: named ? addonName : 'Add-on',
      year: year,
      score: double.tryParse(imdbRating ?? ''),
      tags: genres.isEmpty ? null : genres,
      imdbId: _keepsIds(contentType) ? imdbId : null,
      // Marks the item as add-on owned, so Continue Watching reopens it in
      // the add-on stack rather than the plugin's details screen.
      source: kStremioItemSource,
      addonUrl: addonUrl,
      addonType: streamRequestType,
    );
  }
}

/// One video (an episode, or the film itself) a meta lists.
final class StremioVideo {
  const StremioVideo({
    required this.id,
    required this.title,
    this.season,
    this.episode,
    this.released,
    this.thumbnail,
    this.overview,
    this.startTime,
    this.endTime,
  });

  final String id;
  final String title;
  final int? season;
  final int? episode;
  final String? released;
  final String? thumbnail;
  final String? overview;

  /// When it is on, for a programme of a channel's guide. Null for a time that
  /// is no text, or that can't be read.
  final DateTime? startTime;
  final DateTime? endTime;

  /// Whether it is a programme that is on at its time, and no entry of a list
  /// to play from: it starts, and ends later. A channel's links are asked for
  /// by the channel's id, never by a programme's.
  bool get isBroadcast {
    final start = startTime;
    return start != null && (endTime?.isAfter(start) ?? false);
  }

  /// Whether it has a number ([stremioHasNumber]).
  bool get hasNumber => stremioHasNumber(season, episode);

  static StremioVideo fromJson(Map<String, Object?> json) {
    final number = asInt(json['episode']) ?? asInt(json['number']);
    return StremioVideo(
      id: asString(json['id']) ?? '',
      title:
          asString(json['title']) ??
          asString(json['name']) ??
          (number != null ? 'Episode $number' : 'Video'),
      season: asInt(json['season']),
      episode: number,
      released: asString(json['released']) ?? asString(json['firstAired']),
      thumbnail: asString(json['thumbnail']),
      overview: asString(json['overview']) ?? asString(json['description']),
      startTime: _timeOf(json['startTime']),
      endTime: _timeOf(json['endTime']),
    );
  }

  static DateTime? _timeOf(Object? value) =>
      DateTime.tryParse(asTextOnly(value)?.trim() ?? '');

  /// The video as the app's episode, in [season], or in [unnamedSeason] when it
  /// names none: 0, the Specials. One that isn't [numbered] is season 0,
  /// episode 0, whatever it says.
  ///
  /// v2 knew every video by what it says, with 0 for a season it doesn't name.
  /// Where that is another entry than today's, the episode has it too: the
  /// marks a person set in v2 are under it. A channel whose numbers are only
  /// places in its list ticks a new video by an old one's mark, as v2 did.
  Episode toEpisode({int unnamedSeason = 0, bool numbered = true}) {
    final number = episode ?? 0;
    final inV2 = season ?? 0;
    final inSeason = numbered ? season ?? unnamedSeason : 0;
    final moved = number > 0 && (!numbered || inSeason != inV2);
    return Episode(
      name: title,
      url: id,
      season: inSeason,
      episode: numbered ? number : 0,
      v2Number: moved ? number : null,
      v2Season: moved && inSeason != inV2 ? inV2 : null,
      description: overview,
      posterUrl: thumbnail,
      airDate: released,
    );
  }
}

/// A full meta: the preview with its videos, cast and credits.
class StremioMeta extends StremioMetaPreview {
  const StremioMeta({
    required super.id,
    required super.type,
    required super.name,
    super.poster,
    super.posterShape,
    super.background,
    super.logo,
    super.description,
    super.releaseInfo,
    super.imdbRating,
    super.imdbIdField,
    super.yearField,
    super.yearText,
    super.genres,
    this.videos = const [],
    this.cast = const [],
    this.castMembers = const [],
    this.trailers = const [],
    this.productionCompanies = const [],
    this.directors = const [],
    this.writers = const [],
    this.runtime,
    this.country,
    this.awards,
    this.moviedbId,
    this.defaultVideoId,
    this.isLive = false,
    this.hasScheduledVideos = false,
  });

  /// The videos with an id, by season then episode, missing numbers as 0. A
  /// `channel`'s are in the add-on's order, and so are any none of which has a
  /// number. At most [kStremioMaxVideos] are kept.
  final List<StremioVideo> videos;
  final List<String> cast;
  final List<StremioCastMember> castMembers;
  final List<StremioTrailer> trailers;
  final List<StremioCompany> productionCompanies;
  final List<String> directors;
  final List<String> writers;

  /// How long it is, as the add-on writes it: [runtimeMinutes] reads it.
  final String? runtime;
  final String? country;
  final String? awards;
  final int? moviedbId;

  /// The video that stands for the whole title (`behaviorHints.defaultVideoId`),
  /// or null: what its links are asked by, in place of its own [id].
  final String? defaultVideoId;

  /// Whether the add-on says that it is live (`behaviorHints.isLive`).
  final bool isLive;

  /// Whether the add-on says that its videos are on at their times
  /// (`behaviorHints.hasScheduledVideos`).
  final bool hasScheduledVideos;

  static StremioMeta fromJson(Map<String, Object?> json) {
    final preview = StremioMetaPreview.fromJson(json);

    final videos = <StremioVideo>[];
    for (final entry in asList(json['videos']) ?? const <Object?>[]) {
      if (videos.length >= kStremioMaxVideos) break;
      final map = asMap(entry);
      if (map == null) continue;
      final video = StremioVideo.fromJson(map);
      if (video.id.isNotEmpty) videos.add(video);
    }
    if (preview.streamRequestType != 'channel' &&
        videos.any((video) => video.hasNumber)) {
      // List.sort is not stable, and videos with no numbers tie at 0:0.
      final order = {for (var i = 0; i < videos.length; i++) videos[i]: i};
      videos.sort((a, b) {
        final bySeason = (a.season ?? 0).compareTo(b.season ?? 0);
        if (bySeason != 0) return bySeason;
        final byEpisode = (a.episode ?? 0).compareTo(b.episode ?? 0);
        if (byEpisode != 0) return byEpisode;
        return order[a]!.compareTo(order[b]!);
      });
    }

    final cast = <String>[];
    final castMembers = <StremioCastMember>[];
    final seenCast = <String>{};
    bool castFull() => cast.length >= kStremioMaxMetaListLength;

    void addCastMember(String name, {String character = '', String? photo}) {
      final clean = name.trim();
      if (castFull() || clean.isEmpty || !seenCast.add(clean.toLowerCase())) {
        return;
      }
      cast.add(clean);
      castMembers.add(
        StremioCastMember(
          name: clean,
          character: character.trim(),
          photo: photo,
        ),
      );
    }

    final rawCast = asList(json['cast']) ?? asList(json['app_cast']);
    for (final entry in rawCast ?? const <Object?>[]) {
      if (castFull()) break;
      if (entry is String) {
        addCastMember(entry);
      } else {
        final map = asMap(entry);
        if (map == null) continue;
        addCastMember(
          asString(map['name']) ?? '',
          character: asString(map['character']) ?? '',
          photo:
              asString(map['profile_path']) ??
              asString(map['photo']) ??
              asString(map['avatar']),
        );
      }
    }

    var rawLinks = asList(json['links']) ?? const <Object?>[];
    if (rawLinks.length > kStremioMaxMetaListLength) {
      rawLinks = rawLinks.sublist(0, kStremioMaxMetaListLength);
    }
    for (final link in rawLinks) {
      if (castFull()) break;
      final map = asMap(link);
      if (map == null) continue;
      if (asString(map['category'])?.toLowerCase() == 'cast') {
        addCastMember(asString(map['name']) ?? '');
      }
    }

    final trailers = <StremioTrailer>[];
    final seenTrailers = <String>{};
    bool trailersFull() => trailers.length >= kStremioMaxMetaListLength;

    void addTrailer(String? source, {String? type, String? name}) {
      if (source == null || trailersFull()) return;
      var key = source.trim();
      if (key.isEmpty) return;
      if (key.contains('youtube.com/watch?v=')) {
        key = _watchKey(key);
      } else if (key.contains('youtu.be/')) {
        key = key.split('youtu.be/').last.split('?').first;
      }
      if (key.isNotEmpty && seenTrailers.add(key)) {
        trailers.add(
          StremioTrailer(
            key: key,
            type: type ?? 'Trailer',
            name: name ?? 'Trailer',
          ),
        );
      }
    }

    for (final entry in asList(json['trailers']) ?? const <Object?>[]) {
      if (trailersFull()) break;
      if (entry is String) {
        addTrailer(entry);
      } else {
        final map = asMap(entry);
        if (map == null) continue;
        addTrailer(
          asString(map['source']),
          type: asString(map['type']),
          name: asString(map['name']) ?? asString(map['title']),
        );
      }
    }
    for (final entry in asList(json['trailerStreams']) ?? const <Object?>[]) {
      if (trailersFull()) break;
      final map = asMap(entry);
      if (map == null) continue;
      addTrailer(
        asString(map['ytId']) ?? asString(map['source']),
        type: 'Trailer',
        name: asString(map['title']),
      );
    }
    addTrailer(asString(json['trailer']));

    final productionCompanies = <StremioCompany>[];
    final seenCompanies = <String>{};
    bool companiesFull() =>
        productionCompanies.length >= kStremioMaxMetaListLength;

    void addCompany(String? name, {String? logoPath}) {
      if (name == null || companiesFull()) return;
      final clean = name.trim();
      if (clean.isEmpty || !seenCompanies.add(clean.toLowerCase())) return;
      productionCompanies.add(StremioCompany(name: clean, logoPath: logoPath));
    }

    for (final key in const [
      'productionCompanies',
      'productionCompany',
      'production',
    ]) {
      final raw = json[key];
      if (raw is List) {
        for (final entry in raw) {
          if (companiesFull()) break;
          if (entry is String) {
            addCompany(entry);
          } else {
            final map = asMap(entry);
            if (map == null) continue;
            addCompany(
              asString(map['name']),
              logoPath: asString(map['logo_path']) ?? asString(map['logo']),
            );
          }
        }
      } else if (raw is String) {
        for (final part in raw.split(',')) {
          if (companiesFull()) break;
          addCompany(part);
        }
      }
    }

    final directors = _names(json['director'], json['directors']);
    final writers = _names(json['writer'], json['writers']);
    final seenDirectors = {...directors};
    final seenWriters = {...writers};

    // Directors and writers named only in `links` count too.
    for (final link in rawLinks) {
      final map = asMap(link);
      if (map == null) continue;
      final category = asString(map['category'])?.toLowerCase();
      final name = asString(map['name']) ?? '';
      if (name.isEmpty) continue;
      if (category == 'directors' || category == 'director') {
        if (directors.length < kStremioMaxMetaListLength &&
            seenDirectors.add(name)) {
          directors.add(name);
        }
      } else if (category == 'writers' || category == 'writer') {
        if (writers.length < kStremioMaxMetaListLength &&
            seenWriters.add(name)) {
          writers.add(name);
        }
      }
    }

    int? moviedbId = asInt(json['moviedb_id']) ?? asInt(json['tmdb_id']);
    if (moviedbId == null && preview.id.startsWith('tmdb:')) {
      moviedbId = int.tryParse(preview.id.split(':').last);
    }

    final hints = asMap(json['behaviorHints']);
    return StremioMeta(
      id: preview.id,
      type: preview.type,
      name: preview.name,
      poster: preview.poster,
      posterShape: preview.posterShape,
      background: preview.background,
      logo: preview.logo,
      description: preview.description,
      releaseInfo: preview.releaseInfo,
      imdbRating: preview.imdbRating,
      imdbIdField: preview.imdbIdField,
      yearField: preview.yearField,
      yearText: preview.yearText,
      genres: preview.genres,
      videos: videos,
      cast: cast,
      castMembers: castMembers,
      trailers: trailers,
      productionCompanies: productionCompanies,
      directors: directors,
      writers: writers,
      runtime: asString(json['runtime']),
      country: asString(json['country']),
      awards: asString(json['awards']),
      moviedbId: moviedbId,
      defaultVideoId: _given(asString(hints?['defaultVideoId'])),
      isLive: asBool(hints?['isLive']) ?? false,
      hasScheduledVideos: asBool(hints?['hasScheduledVideos']) ?? false,
    );
  }

  static String? _given(String? text) =>
      text == null || text.trim().isEmpty ? null : text.trim();

  /// Names from the first of [first] and [second] that is a list or a string:
  /// a list's entries, or a string's comma-separated parts, trimmed, blanks
  /// and repeats dropped, the first [kStremioMaxMetaListLength] kept.
  static List<String> _names(Object? first, Object? second) {
    final raw = (first is List || first is String) ? first : second;
    final out = <String>[];
    final seen = <String>{};
    void add(String clean) {
      if (clean.isNotEmpty && seen.add(clean)) out.add(clean);
    }

    if (raw is List) {
      for (final entry in raw) {
        if (out.length >= kStremioMaxMetaListLength) break;
        add(asString(entry)?.trim() ?? '');
      }
    } else if (raw is String) {
      for (final part in raw.split(',')) {
        if (out.length >= kStremioMaxMetaListLength) break;
        add(part.trim());
      }
    }
    return out;
  }

  /// The minutes in [runtime], such as "45 min", "1h 30min" or "148", or null
  /// when it holds none.
  int? get runtimeMinutes {
    final text = runtime;
    if (text == null) return null;
    int? before(String unit) {
      final match = RegExp(
        '(\\d{1,4})\\s*$unit',
        caseSensitive: false,
      ).firstMatch(text);
      return match == null ? null : int.parse(match[1]!);
    }

    final hours = before('h');
    final minutes = before('m');
    final total = hours == null && minutes == null
        ? int.tryParse(text.trim())
        : (hours ?? 0) * 60 + (minutes ?? 0);
    return total == null || total <= 0 ? null : total;
  }

  /// What the title is ([stremioContentTypeOf]), by its type, its videos and its
  /// add-on's flags.
  @override
  MultimediaContentType get contentType =>
      stremioContentTypeOf(
        type,
        videos: videos,
        isLive: isLive,
        hasScheduledVideos: hasScheduledVideos,
      ) ??
      MultimediaContentType.movie;

  /// The meta as the app's item, with [_episodes] when it is a show, or a
  /// channel with videos.
  @override
  MultimediaItem toMultimediaItem({String? addonUrl, String? addonName}) {
    final contentType = this.contentType;
    final base = _itemAs(contentType, addonUrl: addonUrl, addonName: addonName);
    return base.copyWith(
      // The player's next episode and history's per-episode progress both go
      // by a series type and the episode list.
      episodes: contentType == MultimediaContentType.series
          ? _episodes()
          : null,
      duration: runtimeMinutes,
      tmdbId: _keepsIds(contentType) ? moviedbId : null,
      cast: castMembers.isNotEmpty
          ? [
              for (final c in castMembers)
                Actor(
                  name: c.name,
                  role: c.character.isNotEmpty ? c.character : null,
                  image: c.photoUrl,
                ),
            ]
          : base.cast,
      trailers: trailers.isNotEmpty
          ? [
              for (final t in trailers)
                Trailer(url: 'https://www.youtube.com/watch?v=${t.key}'),
            ]
          : base.trailers,
    );
  }

  /// The videos of a show as its episodes. When none names a season, they are
  /// season 1. When some do, one without is a special, season 0. But:
  /// - a `channel`'s have no number, whatever they say: season 0, episode 0;
  /// - nor has a `tv` title's that names none, as the parts of a live channel;
  /// - no broadcast of either is among them.
  List<Episode> _episodes() {
    final type = streamRequestType;
    final onAir = type == 'tv' || type == 'channel';
    final listed = onAir ? videos.where((video) => !video.isBroadcast) : videos;
    final unnamed = listed.any((video) => video.season != null) ? 0 : 1;
    return [
      for (final video in listed)
        video.toEpisode(
          unnamedSeason: unnamed,
          numbered: !onAir || type == 'tv' && video.hasNumber,
        ),
    ];
  }

  /// The seasons the videos fall in, above 0, in order.
  List<int> get seasons {
    final set = <int>{};
    for (final video in videos) {
      final season = video.season;
      if (season != null && season > 0) set.add(season);
    }
    return set.toList()..sort();
  }

  List<StremioVideo> episodesForSeason(int season) =>
      videos.where((v) => (v.season ?? 0) == season).toList();
}

/// The `v` parameter of a YouTube watch link, or [link] when it has none or
/// its query will not decode (`%FF` is no UTF-8: `queryParameters` throws).
String _watchKey(String link) {
  try {
    return Uri.tryParse(link)?.queryParameters['v'] ?? link;
  } on FormatException {
    return link;
  }
}

/// One answer of a catalog: its entries, and how many the add-on sent.
final class StremioCatalogPage {
  const StremioCatalogPage({this.items = const [], this.sent = 0});

  /// The entries with an id and a name, in the add-on's order, the first
  /// [kStremioMaxCatalogItems] of them.
  final List<StremioMetaPreview> items;

  /// How many entries the add-on sent, those [items] leaves out too: what a
  /// `skip` for the next page counts.
  final int sent;
}

/// Reads a catalog answer: a map whose `metas` is a list, else null.
///
/// An entry needs a non-empty id and name; one that is not a map is skipped.
/// The first [kStremioMaxCatalogItems] kept entries are the page's items.
StremioCatalogPage? parseStremioCatalogPage(Object? json) {
  final metas = asList(asMap(json)?['metas']);
  if (metas == null) return null;
  final out = <StremioMetaPreview>[];
  for (final entry in metas) {
    if (out.length >= kStremioMaxCatalogItems) break;
    try {
      final map = asMap(entry);
      if (map == null) continue;
      final preview = StremioMetaPreview.fromJson(map);
      if (preview.id.isNotEmpty && preview.name.isNotEmpty) out.add(preview);
    } on Object {
      // One bad entry must not sink the answer.
    }
  }
  return StremioCatalogPage(items: out, sent: metas.length);
}

/// The items of [parseStremioCatalogPage]'s page, or null for its null.
List<StremioMetaPreview>? parseStremioCatalog(Object? json) =>
    parseStremioCatalogPage(json)?.items;

/// Reads a meta answer: a map whose `meta` is a map, else null.
StremioMeta? parseStremioMeta(Object? json) {
  final meta = asMap(asMap(json)?['meta']);
  if (meta == null) return null;
  return StremioMeta.fromJson(meta);
}
