import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

import 'download_file.dart';

// What v2's `download_metadata_box` held per download was
// `{item: MultimediaItem.toJson(), episode: Episode.toJson()?, timestamp: ms}`
// (`storage_service.dart:916-927`), the whole item with its episodes, cast,
// streams and recommendations. These classes hold what the downloads path
// reads of it, and write it back in the keys `MultimediaItem.fromJson` and
// `Episode.fromJson` read, so a reader of `getDownloadMetadata` parses it
// unchanged, as v2's downloads list did (`downloads_provider.dart` at
// f5523ae0).

/// The `DubStatus` of each name, built once: `DownloadEpisode.fromJson` runs
/// for every episode of a title.
final Map<String, DubStatus> _dubStatuses = DubStatus.values.asNameMap();

/// The id of a download, made by `downloadKeyOf` (`sky_core`) and nothing else:
/// the title, and the episode, which a film has none of. Two downloads can have
/// one.
typedef DownloadKey = ({String title, String? episode});

/// What a snapshot keeps of a title's episodes, and the key it is stored under:
/// see [DownloadTitle.itemHash].
@internal
typedef SnapshotKey = ({String episodesJson, String itemHash});

/// Makes the [SnapshotKey] of a title whose fields other than the episodes are
/// the JSON text [headerJson] ([DownloadTitle.headerJson]) and whose episodes
/// are [episodes].
///
/// This is the one place the episodes JSON and the hash are made, so whichever
/// isolate runs it gives the same bytes. It is a function of plain data so that
/// the store can run it on a worker isolate, where encoding and hashing a
/// large title is not on the main isolate: a closure over [headerJson] and
/// [episodes] alone can be sent to a worker, where one over a title, or over
/// the store, cannot.
@internal
SnapshotKey snapshotKeyOf(String headerJson, List<DownloadEpisode> episodes) {
  final episodesJson = jsonEncode([for (final e in episodes) e.toJson()]);
  final itemHash = sha256
      .convert(utf8.encode('$headerJson\n$episodesJson'))
      .toString();
  return (episodesJson: episodesJson, itemHash: itemHash);
}

/// An episode of a downloaded title, as the downloads path reads an `Episode`:
/// the downloads tab and `DownloadService.getDownloadedFile` (name, season,
/// episode), the player's Episodes tab (name, numbers, poster, runtime, air
/// date, dub status) and its up-next card (name, poster, numbers, rating,
/// runtime, description).
///
/// Not kept: the episode's headers, streams, playback policy and `airedAt`,
/// which nothing on that path reads. Equality covers every field.
@immutable
class DownloadEpisode {
  const DownloadEpisode({
    required this.name,
    required this.url,
    this.season = 0,
    this.episode = 0,
    this.numberIsPlace = false,
    this.v2Number,
    this.v2Season,
    this.description,
    this.posterUrl,
    this.rating,
    this.runtime,
    this.airDate,
    this.dubStatus = DubStatus.none,
  });

  /// The slim copy of [e]. A rating that is NaN or infinite becomes no rating:
  /// JSON cannot hold one, so the title's text could not be made with it.
  factory DownloadEpisode.fromEpisode(Episode e) {
    final rating = e.rating;
    return DownloadEpisode(
      name: e.name,
      url: e.url,
      season: e.season,
      episode: e.episode,
      numberIsPlace: e.numberIsPlace,
      v2Number: e.v2Number,
      v2Season: e.v2Season,
      description: e.description,
      posterUrl: e.posterUrl,
      rating: rating != null && rating.isFinite ? rating : null,
      runtime: e.runtime,
      airDate: e.airDate,
      dubStatus: e.dubStatus,
    );
  }

  /// Reads what [toJson] wrote. A `dubStatus` it does not know reads as
  /// [DubStatus.none]. A value of the wrong type throws a [TypeError].
  factory DownloadEpisode.fromJson(Map<String, Object?> json) =>
      DownloadEpisode(
        name: json['name'] as String? ?? '',
        url: json['url'] as String? ?? '',
        season: json['season'] as int? ?? 0,
        episode: json['episode'] as int? ?? 0,
        numberIsPlace: json['numberIsPlace'] as bool? ?? false,
        v2Number: json['v2Number'] as int?,
        v2Season: json['v2Season'] as int?,
        description: json['description'] as String?,
        posterUrl: json['posterUrl'] as String?,
        rating: (json['rating'] as num?)?.toDouble(),
        runtime: json['runtime'] as int?,
        airDate: json['airDate'] as String?,
        dubStatus: _dubStatuses[json['dubStatus']] ?? DubStatus.none,
      );

  final String name;
  final String url;
  final int season;

  /// The episode's number in its season.
  final int episode;

  /// Whether [episode] is only the place the entry had in its list, since its
  /// provider gave it no number (`Episode.numberIsPlace`): it is there to be
  /// shown, and no entry is known by it.
  final bool numberIsPlace;

  /// Where v2 had the episode, when that was elsewhere (`Episode.v2Number`,
  /// `Episode.v2Season`): the marks a person set in v2 are kept under it.
  final int? v2Number;
  final int? v2Season;
  final String? description;
  final String? posterUrl;

  /// Out of 10, as `Episode.rating` is. Never NaN or infinite: see
  /// [DownloadEpisode.fromEpisode].
  final double? rating;

  /// In minutes.
  final int? runtime;
  final String? airDate;
  final DubStatus dubStatus;

  /// The episode it was made from, with the fields kept.
  Episode toEpisode() => Episode(
    name: name,
    url: url,
    season: season,
    episode: episode,
    numberIsPlace: numberIsPlace,
    v2Number: v2Number,
    v2Season: v2Season,
    description: description,
    posterUrl: posterUrl,
    rating: rating,
    runtime: runtime,
    airDate: airDate,
    dubStatus: dubStatus,
  );

  /// The map `Episode.fromJson` reads: `Episode.toJson`'s keys for the fields
  /// kept. `dubStatus` is the enum's `name`.
  Map<String, Object?> toJson() => {
    'name': name,
    'url': url,
    'season': season,
    'episode': episode,
    // Only when it is, as in `Episode.toJson`: the text of a title that was
    // saved before, and so its hash, stays as it was.
    if (numberIsPlace) 'numberIsPlace': true,
    'v2Number': ?v2Number,
    'v2Season': ?v2Season,
    'description': description,
    'posterUrl': posterUrl,
    'rating': rating,
    'runtime': runtime,
    'airDate': airDate,
    'dubStatus': dubStatus.name,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DownloadEpisode &&
          other.name == name &&
          other.url == url &&
          other.season == season &&
          other.episode == episode &&
          other.numberIsPlace == numberIsPlace &&
          other.v2Number == v2Number &&
          other.v2Season == v2Season &&
          other.description == description &&
          other.posterUrl == posterUrl &&
          other.rating == rating &&
          other.runtime == runtime &&
          other.airDate == airDate &&
          other.dubStatus == dubStatus;

  @override
  int get hashCode => Object.hash(
    name,
    url,
    season,
    episode,
    numberIsPlace,
    v2Number,
    v2Season,
    description,
    posterUrl,
    rating,
    runtime,
    airDate,
    dubStatus,
  );

  /// Without its address, as the texts of its title and its record are.
  @override
  String toString() =>
      'DownloadEpisode(name: $name, season: $season, episode: $episode, '
      'dubStatus: ${dubStatus.name})';
}

/// A downloaded title as one download was saved from it, shared by the
/// downloads saved from an identical item: the fields of a `MultimediaItem`
/// that the downloads path reads, and its episodes as [DownloadEpisode]s. Its
/// [itemHash] names the snapshot the store keeps it under.
///
/// What each field is for:
/// - the downloads tab: [title], [posterUrl], [contentType], [tmdbId] (it
///   groups downloads by TMDB id, else by title);
/// - `DownloadService.getDownloadPath`: [title], [contentType], and the
///   seasons among [episodes];
/// - the player a download opens in: [url], [provider], [source], [addonUrl],
///   [streamAddonUrl], [addonType], [year], [imdbId], [tmdbId], [syncData]
///   (the AniList and IMDb ids), [logoUrl], [bannerUrl], [duration], and
///   [episodes] for the next and previous episode;
/// - the watch history row a played download writes: [description] and the
///   fields above;
/// - what may leave the device: [isAdult].
///
/// Not kept: the cast, trailers, recommendations, streams, tags, headers,
/// score, status, content rating, playback policy, next airing, coming-soon
/// flag and season names. They come back as `MultimediaItem`'s
/// defaults. Equality covers every field.
///
/// The [syncData] map and the [episodes] list cannot be modified.
@immutable
class DownloadTitle {
  DownloadTitle({
    required this.url,
    required this.title,
    required this.posterUrl,
    this.bannerUrl,
    this.logoUrl,
    this.description,
    required this.contentType,
    this.provider,
    this.year,
    this.duration,
    Map<String, String>? syncData,
    this.tmdbId,
    this.imdbId,
    this.source,
    this.addonUrl,
    this.streamAddonUrl,
    this.addonType,
    List<DownloadEpisode> episodes = const [],
  }) : syncData = syncData == null ? null : Map.unmodifiable(syncData),
       episodes = List.unmodifiable(episodes);

  /// The slim copy of [item].
  factory DownloadTitle.fromItem(MultimediaItem item) => DownloadTitle(
    url: item.url,
    title: item.title,
    posterUrl: item.posterUrl,
    bannerUrl: item.bannerUrl,
    logoUrl: item.logoUrl,
    description: item.description,
    contentType: item.contentType,
    provider: item.provider,
    year: item.year,
    duration: item.duration,
    syncData: item.isAdult
        ? {...?item.syncData, _adultMark: 'true'}
        : item.syncData,
    tmdbId: item.tmdbId,
    imdbId: item.imdbId,
    source: item.source,
    addonUrl: item.addonUrl,
    streamAddonUrl: item.streamAddonUrl,
    addonType: item.addonType,
    episodes: [
      for (final e in item.episodes ?? const <Episode>[])
        DownloadEpisode.fromEpisode(e),
    ],
  );

  /// The same title, whose links the Stremio add-on at [address] gives now, or
  /// none does. The address can hold a person's own key.
  DownloadTitle withStreamAddon(String? address) =>
      withAddons(addonUrl: addonUrl, streamAddonUrl: address);

  /// The same title, listed by the Stremio add-on at [addonUrl] and with links of
  /// the one at [streamAddonUrl], or by none. An address can hold a person's own
  /// key.
  DownloadTitle withAddons({
    required String? addonUrl,
    required String? streamAddonUrl,
  }) => addonUrl == this.addonUrl && streamAddonUrl == this.streamAddonUrl
      ? this
      : DownloadTitle(
          url: url,
          title: title,
          posterUrl: posterUrl,
          bannerUrl: bannerUrl,
          logoUrl: logoUrl,
          description: description,
          contentType: contentType,
          provider: provider,
          year: year,
          duration: duration,
          syncData: syncData,
          tmdbId: tmdbId,
          imdbId: imdbId,
          source: source,
          addonUrl: addonUrl,
          streamAddonUrl: streamAddonUrl,
          addonType: addonType,
          episodes: episodes,
        );

  /// The title's URL in full: the key, `MultimediaItem.url`.
  final String url;
  final String title;
  final String posterUrl;
  final String? bannerUrl;
  final String? logoUrl;
  final String? description;
  final MultimediaContentType contentType;
  final String? provider;
  final int? year;

  /// In minutes, as the player reads `MultimediaItem.duration`.
  final int? duration;

  /// The title's ids elsewhere, and the mark of one for adults ([isAdult]), which
  /// has no column of its own.
  final Map<String, String>? syncData;
  final int? tmdbId;
  final String? imdbId;

  static const String _adultMark = 'isAdult';

  /// Whether the title said that it is for adults.
  bool get isAdult => syncData?[_adultMark] == 'true';

  /// [syncData] as the title had it.
  Map<String, String>? get _ids {
    if (!isAdult) return syncData;
    final ids = {...?syncData}..remove(_adultMark);
    return ids.isEmpty ? null : ids;
  }

  /// Where a Stremio title came from: see `MultimediaItem.source`.
  final String? source;
  final String? addonUrl;
  final String? streamAddonUrl;
  final String? addonType;

  /// In `MultimediaItem`'s order, by season then episode. Empty for a film,
  /// and for an item that had none.
  final List<DownloadEpisode> episodes;

  /// The first of the two texts [itemHash] hashes: the title's fields other
  /// than the episodes, as a JSON array (see [itemHash] for the order). Small,
  /// whatever the number of episodes.
  @internal
  String get headerJson {
    final sync = syncData;
    return jsonEncode(<Object?>[
      url,
      title,
      posterUrl,
      bannerUrl,
      logoUrl,
      description,
      contentType.name,
      provider,
      year,
      duration,
      sync == null
          ? null
          : [
              for (final key in sync.keys.toList()..sort()) [key, sync[key]],
            ],
      tmdbId,
      imdbId,
      source,
      addonUrl,
      streamAddonUrl,
      addonType,
    ]);
  }

  /// The episodes' JSON text and the hash, made on the isolate that first asks
  /// for either, and kept. The store does not ask this for a large title: it has
  /// a worker isolate make the same [SnapshotKey] ([snapshotKeyOf]) and uses
  /// that, so the main isolate does not pay for the encoding and the hashing.
  late final SnapshotKey _key = snapshotKeyOf(headerJson, episodes);

  /// This title's [SnapshotKey], made here on the calling isolate on first use.
  @internal
  SnapshotKey get snapshotKey => _key;

  /// The [episodes] as the JSON array text the store keeps in `episodes_json`:
  /// each one's [DownloadEpisode.toJson], in order. The store writes it and
  /// [itemHash] covers it.
  @internal
  String get episodesJson => _key.episodesJson;

  /// The key of this title's snapshot: the sha256 hex of a fixed encoding of
  /// every field the store keeps.
  ///
  /// The encoding is the UTF-8 of two JSON texts joined by a newline. The first
  /// is [headerJson], an array of the title's fields in the order `url, title,
  /// posterUrl, bannerUrl, logoUrl, description, contentType` (its `name`),
  /// `provider, year, duration, syncData, tmdbId, imdbId, source, addonUrl,
  /// streamAddonUrl, addonType`, with `syncData` as an array of `[key, value]`
  /// pairs sorted by key (or null), so the order of its entries does not
  /// matter. The second is [episodesJson], so the order of the episodes does.
  /// Equal titles therefore have one hash, and a title that differs in any
  /// field or any episode has another; nothing the store does not keep is in
  /// it.
  ///
  /// It is worked out on the isolate that asks, once. For a title of many
  /// episodes that takes milliseconds, so code on the main isolate that saves
  /// such titles should leave the work to the store.
  ///
  /// Another importer of download metadata must key its rows the same way, by
  /// this getter.
  String get itemHash => _key.itemHash;

  /// The item it was made from, with the fields kept, and no `episodes` (null)
  /// when there are none. It makes an `Episode` of each of [episodes].
  MultimediaItem toItem() => MultimediaItem(
    title: title,
    url: url,
    posterUrl: posterUrl,
    bannerUrl: bannerUrl,
    logoUrl: logoUrl,
    description: description,
    contentType: contentType,
    episodes: episodes.isEmpty
        ? null
        : [for (final e in episodes) e.toEpisode()],
    provider: provider,
    year: year,
    duration: duration,
    syncData: _ids,
    isAdult: isAdult,
    tmdbId: tmdbId,
    imdbId: imdbId,
    source: source,
    addonUrl: addonUrl,
    streamAddonUrl: streamAddonUrl,
    addonType: addonType,
  );

  /// The map `MultimediaItem.fromJson` reads: `MultimediaItem.toJson`'s keys
  /// for the fields kept, the content type under `type`, and `episodes` left
  /// out (null) when there are none.
  Map<String, Object?> toItemJson() => {
    'title': title,
    'url': url,
    'posterUrl': posterUrl,
    'bannerUrl': bannerUrl,
    'logoUrl': logoUrl,
    'description': description,
    'type': contentType.name,
    'episodes': episodes.isEmpty
        ? null
        : [for (final e in episodes) e.toJson()],
    'provider': provider,
    'year': year,
    'duration': duration,
    'syncData': _ids,
    if (isAdult) 'isAdult': true,
    'tmdbId': tmdbId,
    'imdbId': imdbId,
    'source': source,
    'addonUrl': addonUrl,
    'streamAddonUrl': streamAddonUrl,
    'addonType': addonType,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DownloadTitle &&
          other.url == url &&
          other.title == title &&
          other.posterUrl == posterUrl &&
          other.bannerUrl == bannerUrl &&
          other.logoUrl == logoUrl &&
          other.description == description &&
          other.contentType == contentType &&
          other.provider == provider &&
          other.year == year &&
          other.duration == duration &&
          const MapEquality<String, String>().equals(
            other.syncData,
            syncData,
          ) &&
          other.tmdbId == tmdbId &&
          other.imdbId == imdbId &&
          other.source == source &&
          other.addonUrl == addonUrl &&
          other.streamAddonUrl == streamAddonUrl &&
          other.addonType == addonType &&
          const ListEquality<DownloadEpisode>().equals(
            other.episodes,
            episodes,
          );

  @override
  int get hashCode => Object.hashAll([
    url,
    title,
    posterUrl,
    bannerUrl,
    logoUrl,
    description,
    contentType,
    provider,
    year,
    duration,
    const MapEquality<String, String>().hash(syncData),
    tmdbId,
    imdbId,
    source,
    addonUrl,
    streamAddonUrl,
    addonType,
    const ListEquality<DownloadEpisode>().hash(episodes),
  ]);

  @override
  String toString() =>
      'DownloadTitle(title: $title, contentType: ${contentType.name}, '
      'episodes: ${episodes.length})';
}

/// Whether a download in [phase] can have a `DownloadProblem`: one that failed,
/// and one that waits. No other row has any.
@internal
bool phaseHasProblem(DownloadPhase? phase) =>
    phase == DownloadPhase.failed || phase == DownloadPhase.waiting;

/// Throws an [ArgumentError] when a download in [phase] can't have [problem].
@internal
void checkProblem(DownloadPhase? phase, DownloadProblem? problem) {
  if (problem == null || phaseHasProblem(phase)) return;
  throw ArgumentError.value(
    problem.name,
    'problem',
    'Only a download that failed or waits has one',
  );
}

/// One download: its task id, the title it belongs to, the episode it is of
/// (none for a film), when it was made, how far it has come and where its file
/// is.
///
/// The caller stamps [createdAtMs]; the store never reads a clock. It is v2's
/// `timestamp`, and the order of the downloads tab, newest first. Equality
/// covers every field.
///
/// A record made without a [phase] is what v2 saved: its title and its episode
/// alone. v2's storage calls still make one.
@immutable
class DownloadRecord {
  /// A record of [title], and of [episode] when it is a download of one.
  ///
  /// The record keeps its episode's name, URL, numbers, poster and dub status.
  /// Its runtime, air date, description and rating are those of the entry in
  /// [title]'s episodes with the same URL, and null when [title] lists none (or
  /// the episode has no URL). So [episode] is always what a saved record reads
  /// back as, but for a film's one entry: whether a number is only a place in
  /// the list is read from the [key], which has no episode there.
  ///
  /// Without a [key] it is worked out from [title] and [episode] when it is
  /// first asked for.
  ///
  /// A finished download has the time it was done: [createdAtMs] when no
  /// [finishedAtMs] is known. Throws an [ArgumentError] for a [finishedAtMs] of
  /// any other, and for a [problem] of one that neither failed nor waits.
  DownloadRecord({
    required this.taskId,
    required this.title,
    DownloadEpisode? episode,
    required this.createdAtMs,
    DownloadKey? key,
    this.phase,
    this.problem,
    this.file,
    this.totalBytes,
    this.receivedBytes,
    int? finishedAtMs,
    List<DownloadSideFile> sideFiles = const [],
    this.link,
  }) : episode = _withTitleDetails(episode, title),
       finishedAtMs = phase == DownloadPhase.done
           ? finishedAtMs ?? createdAtMs
           : finishedAtMs,
       sideFiles = List.unmodifiable(sideFiles),
       _givenKey = key {
    checkProblem(phase, problem);
    if (finishedAtMs != null && phase != DownloadPhase.done) {
      throw ArgumentError.value(
        finishedAtMs,
        'finishedAtMs',
        'Only a download that is done has one',
      );
    }
  }

  /// A record of [item] and [episode] from the full objects the download was
  /// started with, as `DownloadService.startDownload` has them. Without a [key]
  /// it is worked out from them here, so that nothing is made twice of a title
  /// with many episodes.
  factory DownloadRecord.of({
    required String taskId,
    required MultimediaItem item,
    Episode? episode,
    required int createdAtMs,
    DownloadKey? key,
    DownloadPhase? phase,
    DownloadProblem? problem,
    DownloadFile? file,
    int? totalBytes,
    int? receivedBytes,
    int? finishedAtMs,
    List<DownloadSideFile> sideFiles = const [],
    DownloadLink? link,
  }) => DownloadRecord(
    taskId: taskId,
    title: DownloadTitle.fromItem(item),
    episode: episode == null ? null : DownloadEpisode.fromEpisode(episode),
    createdAtMs: createdAtMs,
    key: key ?? downloadKeyOf(item, episode),
    phase: phase,
    problem: problem,
    file: file,
    totalBytes: totalBytes,
    receivedBytes: receivedBytes,
    finishedAtMs: finishedAtMs,
    sideFiles: sideFiles,
    link: link,
  );

  final String taskId;
  final DownloadTitle title;

  /// The episode this download is of, or null for a film. See the constructor
  /// for which of its fields the record keeps. v2 saved a film's one entry as
  /// its episode, so [key] says whether it is an episode.
  final DownloadEpisode? episode;

  /// When the download was made, in milliseconds since the epoch.
  final int createdAtMs;

  /// The download's id. It is made from the title's whole list, which changes,
  /// so it is made once and kept: a record the store reads has the one it was
  /// saved with. Only one from before schema 4 has none, and gets it when it is
  /// saved again.
  late final DownloadKey key =
      _givenKey ?? downloadKeyOf(title.toItem(), episode?.toEpisode());
  final DownloadKey? _givenKey;

  /// How far it has come, or null when nobody has said so yet.
  final DownloadPhase? phase;

  /// Why it failed or waits, when that is known.
  final DownloadProblem? problem;

  /// Its file, or for one that isn't done the place it is going to. Null when
  /// it has none, or nobody knows it.
  final DownloadFile? file;
  final int? totalBytes;
  final int? receivedBytes;

  /// When it was done, in milliseconds since the epoch, and null for any other.
  final int? finishedAtMs;

  /// The files that go with it, as its subtitles do. The list cannot be
  /// modified.
  final List<DownloadSideFile> sideFiles;

  /// What going on with it, or trying again, needs. It can hold cookies and
  /// tokens, which nothing here shows.
  final DownloadLink? link;

  /// The same record with [title], which must equal its own: so that records
  /// saved from an identical item can share one.
  @internal
  DownloadRecord withTitle(DownloadTitle title) => DownloadRecord(
    taskId: taskId,
    title: title,
    episode: episode,
    createdAtMs: createdAtMs,
    key: _givenKey,
    phase: phase,
    problem: problem,
    file: file,
    totalBytes: totalBytes,
    receivedBytes: receivedBytes,
    finishedAtMs: finishedAtMs,
    sideFiles: sideFiles,
    link: link,
  );

  static DownloadEpisode? _withTitleDetails(
    DownloadEpisode? own,
    DownloadTitle title,
  ) {
    if (own == null) return null;
    // An episode with no URL would match any other entry that has none.
    final listed = own.url.isEmpty
        ? null
        : title.episodes.firstWhereOrNull((e) => e.url == own.url);
    return DownloadEpisode(
      name: own.name,
      url: own.url,
      season: own.season,
      episode: own.episode,
      numberIsPlace: own.numberIsPlace,
      v2Number: listed?.v2Number,
      v2Season: listed?.v2Season,
      posterUrl: own.posterUrl,
      dubStatus: own.dubStatus,
      description: listed?.description,
      rating: listed?.rating,
      runtime: listed?.runtime,
      airDate: listed?.airDate,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DownloadRecord &&
          other.taskId == taskId &&
          other.title == title &&
          other.episode == episode &&
          other.createdAtMs == createdAtMs &&
          other.phase == phase &&
          other.problem == problem &&
          other.file == file &&
          other.totalBytes == totalBytes &&
          other.receivedBytes == receivedBytes &&
          other.finishedAtMs == finishedAtMs &&
          const ListEquality<DownloadSideFile>().equals(
            other.sideFiles,
            sideFiles,
          ) &&
          other.link == link &&
          other.key == key;

  // Without [key], which may still have to be worked out.
  @override
  int get hashCode => Object.hash(
    taskId,
    title,
    episode,
    createdAtMs,
    phase,
    problem,
    file,
    totalBytes,
    receivedBytes,
    finishedAtMs,
    const ListEquality<DownloadSideFile>().hash(sideFiles),
    link,
  );

  @override
  String toString() =>
      'DownloadRecord(taskId: $taskId, title: $title, episode: $episode, '
      'createdAtMs: $createdAtMs, phase: ${phase?.name}, '
      'problem: ${problem?.name}, file: $file, '
      'bytes: $receivedBytes of $totalBytes, finishedAtMs: $finishedAtMs, '
      'sideFiles: $sideFiles, link: $link)';
}
