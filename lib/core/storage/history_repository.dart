import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks;

import 'storage_service.dart';

part 'history_repository.g.dart';

class HistoryItem {
  final MultimediaItem item;
  final int position;
  final int duration;
  final String? lastStreamUrl;
  final String? lastEpisodeUrl;
  final int? season;
  final int? episode;
  final String? episodeTitle;
  final String? episodePosterUrl;
  final int timestamp;

  HistoryItem({
    required this.item,
    required this.position,
    required this.duration,
    this.lastStreamUrl,
    this.lastEpisodeUrl,
    this.season,
    this.episode,
    this.episodeTitle,
    this.episodePosterUrl,
    required this.timestamp,
  });

  double get progress => duration > 0 ? position / duration : 0;

  factory HistoryItem.fromMap(Map<String, dynamic> map) {
    return HistoryItem(
      item: MultimediaItem(
        title: (map['title'] as String?) ?? '',
        url: (map['url'] as String?) ?? '',
        posterUrl: (map['posterUrl'] as String?) ?? '',
        bannerUrl: map['bannerUrl'] as String?,
        description: map['description'] as String?,
        contentType: MultimediaItem.parseContentType(
          (map['type'] as String?) ??
              (map['contentType'] as String?) ??
              'movie',
        ),
        provider: map['provider'] as String?,
        tmdbId: map['tmdbId'] as int?,
        imdbId: map['imdbId'] as String?,
        source: map['source'] as String?,
        addonUrl: map['addonUrl'] as String?,
        addonType: map['addonType'] as String?,
      ),
      position: (map['position'] as int?) ?? 0,
      duration: (map['duration'] as int?) ?? 0,
      lastStreamUrl: map['lastStreamUrl'] as String?,
      lastEpisodeUrl: map['lastEpisodeUrl'] as String?,
      season: map['season'] as int?,
      episode: map['episode'] as int?,
      episodeTitle: map['episodeTitle'] as String?,
      episodePosterUrl: map['episodePosterUrl'] as String?,
      timestamp: (map['timestamp'] as int?) ?? 0,
    );
  }
}

@Riverpod(keepAlive: true)
HistoryRepository historyRepository(Ref ref) {
  return HistoryRepository(ref.watch(storageServiceProvider));
}

class HistoryRepository {
  final StorageService _storageService;

  HistoryRepository(this._storageService);

  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async {
    await _storageService.saveProgress(
      item,
      position,
      duration,
      lastStreamUrl: lastStreamUrl,
      lastEpisodeUrl: lastEpisodeUrl,
      season: season,
      episode: episode,
      episodeTitle: episodeTitle,
      episodePosterUrl: episodePosterUrl,
      moves: moves,
    );
  }

  /// Ends the title at [url]. With [startsOver] its place isn't one to go on
  /// from.
  Future<void> removeFromHistory(String url, {bool startsOver = false}) async {
    await _storageService.removeFromHistory(url, startsOver: startsOver);
  }

  /// Keeps what a person chose of the tracks of the title at [url] with its row,
  /// where it has one.
  Future<void> keepTracks(String url, ChosenTracks tracks) =>
      _storageService.keepTracks(url, tracks);

  /// What a person chose of the tracks of the title at [url], on this device or
  /// another one of theirs. Null where they chose nothing.
  ChosenTracks? tracksOf(String url) => _storageService.tracksOf(url);

  List<HistoryItem> getWatchHistory() {
    final rawItems = _storageService.getWatchHistory();
    return rawItems.map((map) => HistoryItem.fromMap(map)).toList();
  }

  /// Where this device left [item], and when it stored that: the title's own
  /// row or, given an [episode], what [placeOfEpisode] finds. Null when there
  /// is no row. What is finished has its place too.
  ///
  /// Ask for a film without an episode, also when its provider lists it as one:
  /// the title's row is the film's.
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => episode == null
      ? _storageService.getPlace(item.url)
      : placeOfEpisode(item.url, episode);

  /// Where this device left [episode] of the title at [mainUrl], and when: the
  /// episode's own row, else the title's when it was saved on this very
  /// episode. Null when there is neither.
  ///
  /// The own row is found by the episode's address. Some addresses are new on
  /// every visit, so the title's row is then known by its season and number.
  /// But a number that is only a place in a list is another episode's once the
  /// list has grown ([Episode.hasNumber]), and finds nothing.
  ({int positionMs, int durationMs, int updatedAtMs})? placeOfEpisode(
    String mainUrl,
    Episode episode,
  ) => _storageService.getEpisodePlace(
    episode.url,
    mainUrl: mainUrl,
    season: episode.hasNumber ? episode.season : null,
    episode: episode.hasNumber ? episode.episode : null,
  );

  /// Whether the film at [url] has been ended ([StorageService.isEnded]).
  bool isEnded(String url) => _storageService.isEnded(url);

  String? getLastStreamUrl(String url) {
    return _storageService.getLastStreamUrl(url);
  }
}
