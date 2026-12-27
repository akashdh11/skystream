import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

import '../../common/data/data_providers.dart';

part 'storage_service.g.dart';

/// Where the OpenSubtitles account password is kept: a reusable *account
/// password*, not a token that can be taken back, so it belongs in the secure
/// store.
const String kOsPasswordKey = SecureKeys.playerOsPass;

/// Where the SubDL account password is kept. See [kOsPasswordKey].
const String kSubDlPasswordKey = SecureKeys.playerSubdlPass;

/// The app's [StorageService], over the providers' own stores: a store's
/// synchronous view sees only the writes made through its own instance.
@Riverpod(keepAlive: true)
StorageService storageService(Ref ref) => StorageService(
  history: ref.watch(historyStoreProvider),
  episodeWatch: ref.watch(episodeWatchStoreProvider),
);

/// Where a title or an episode was left, and when that was stored. Both
/// positions are 0 in a row that only points at the episode to play next.
typedef StoredPlace = ({int positionMs, int durationMs, int updatedAtMs});

/// Where the player keeps what was watched: the history and the marks of
/// episodes, over the stores of `package:sky_data`.
///
/// `HistoryRepository` and `EpisodeWatchRepository` stand on it. Each member
/// answers as version 2's did, whose people came along with their history: the
/// contract in `test/core/storage/` holds this class and v2's own code to the
/// same answers, and `test/data/v2_import_parity_test.dart` does so over an
/// imported install. The tracks that were chosen are younger ([tracksOf]).
///
/// The reads are the stores' synchronous views. They throw a [StateError]
/// until `dataReadyProvider` has warmed them, so await that first. A write's
/// future completes once the view holds it: a read while a write is in flight
/// sees the old value.
///
/// **An add-on's address** that was forgotten or replaced since the page or the
/// player got its item is not written back by it ([HistoryStore.addressNow]).
/// The downloads' store looks to that itself, since the download manager saves
/// to it without this service.
class StorageService {
  /// The service over these stores, stamping [saveProgress] and
  /// [removeFromHistory] with [clock], the device's clock unless a test passes
  /// another.
  StorageService({
    required HistoryStore history,
    required EpisodeWatchStore episodeWatch,
    DateTime Function()? clock,
  }) : _history = history,
       _episodeWatch = episodeWatch,
       _clock = clock ?? DateTime.now;

  final HistoryStore _history;
  final EpisodeWatchStore _episodeWatch;
  final DateTime Function() _clock;

  int _now() => _clock().millisecondsSinceEpoch;

  // --- Episode-watch marks ---

  bool? getEpisodeWatchOverride(String key) => _episodeWatch.peek(key);

  /// Adds [overrides] to the marks kept, replacing a mark of the same key.
  Future<void> setEpisodeWatchOverrides(Map<String, bool> overrides) =>
      _episodeWatch.putAll(overrides);

  // --- Watch history ---

  /// Writes the title's row and, for an episode of a series or an anime, the
  /// episode's row (v2's `EP_` row), each with v2's fields and one reading of
  /// the clock.
  ///
  /// With [moves] false only a place that the history has already changes, and
  /// nothing moves by it ([HistoryStore.keepPlace]).
  Future<void> saveProgress(
    MultimediaItem item,
    int positionMillis,
    int durationMillis, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async {
    final now = _now();
    final isSeries =
        item.contentType == MultimediaContentType.series ||
        item.contentType == MultimediaContentType.anime;
    final save = moves ? _history.saveProgress : _history.keepPlace;
    await save(
      HistoryEntry(
        titleUrl: item.url,
        title: item.title,
        posterUrl: item.posterUrl,
        bannerUrl: item.bannerUrl,
        description: item.description,
        contentType: item.contentType.name,
        provider: item.provider,
        tmdbId: item.tmdbId,
        imdbId: item.imdbId,
        source: item.source,
        // The page or the player may have been open while its add-on went.
        addonUrl: _history.addressNow(item.addonUrl),
        addonType: item.addonType,
        positionMs: positionMillis,
        durationMs: durationMillis,
        lastStreamUrl: lastStreamUrl,
        lastEpisodeUrl: lastEpisodeUrl,
        season: season,
        episode: episode,
        episodeTitle: episodeTitle,
        episodePosterUrl: episodePosterUrl,
        updatedAtMs: now,
      ),
      episode: isSeries && lastEpisodeUrl != null
          ? EpisodeProgressEntry(
              episodeUrl: lastEpisodeUrl,
              titleUrl: item.url,
              season: season,
              episode: episode,
              episodeTitle: episodeTitle,
              episodePosterUrl: episodePosterUrl,
              lastStreamUrl: lastStreamUrl,
              positionMs: positionMillis,
              durationMs: durationMillis,
              updatedAtMs: now,
            )
          : null,
    );
  }

  /// Notes what a person chose of the tracks of the title at [url] on its row.
  /// Without one nothing is kept ([HistoryStore.keepTracks]).
  Future<void> keepTracks(String url, ChosenTracks tracks) =>
      _history.keepTracks(url, tracks);

  /// What they chose there, or null.
  ChosenTracks? tracksOf(String url) => _history.peekTracks(url);

  /// Ends the title: its row stays in the person's history, marked as watched to
  /// its end, and every episode row of the title goes ([HistoryStore.finish]).
  ///
  /// The name is v2's, which removed the row. Only the player still calls it, as
  /// a film or a series ends, and no reader of this service sees the title from
  /// then on. What a person removes, on Home or in Library, goes by
  /// [HistoryStore.remove].
  Future<void> removeFromHistory(String url, {bool startsOver = false}) =>
      _history.finish(url, atMs: _now(), startsOver: startsOver);

  /// The view's titles last listed, and their maps.
  List<HistoryEntry>? _listedTitles;
  List<Map<String, dynamic>> _listedMaps = const [];

  /// Every title's row as the map of v2's 21 fields, newest first; rows of one
  /// millisecond come in ascending URL order. The same list until a write
  /// changes the titles. It cannot be modified.
  List<Map<String, dynamic>> getWatchHistory() {
    final titles = _history.peekNewestFirst();
    if (!identical(titles, _listedTitles)) {
      _listedMaps = List.unmodifiable([
        for (final title in titles) title.toV2Map(),
      ]);
      _listedTitles = titles;
    }
    return _listedMaps;
  }

  /// The title's place, finished or not, else that of the episode at [url], else
  /// null.
  StoredPlace? getPlace(String url) =>
      _placeIn(_history.peekTitle(url)) ??
      _placeAtEnd(_history.peekFinished(url)) ??
      _ownPlace(url);

  /// Whether the title at [url] has been ended, here or on another device of the
  /// person's: a film, or a whole series. One that is finished by its place alone,
  /// as an older version left it, hasn't been.
  bool isEnded(String url) => _history.peekFinished(url)?.isMarked ?? false;

  /// The place in the episode's own row, else in the row of the title at
  /// [mainUrl] when that row stands on this [season] and [episode], else null.
  ///
  /// A finished series has no rows for its episodes. The title's is where its last
  /// one was left, which is told by its address too.
  StoredPlace? getEpisodePlace(
    String epUrl, {
    String? mainUrl,
    int? season,
    int? episode,
  }) =>
      _ownPlace(epUrl) ??
      _placeIn(_titleOn(mainUrl, season, episode)) ??
      _placeAtEnd(_endedOn(mainUrl, epUrl, season, episode));

  /// The place in the episode's own row, or null when it has none.
  StoredPlace? _ownPlace(String epUrl) => switch (_history.peekEpisode(epUrl)) {
    final row? => (
      positionMs: row.positionMs,
      durationMs: row.durationMs,
      updatedAtMs: row.updatedAtMs,
    ),
    null => null,
  };

  static StoredPlace? _placeIn(HistoryEntry? title) => title == null
      ? null
      : (
          positionMs: title.positionMs,
          durationMs: title.durationMs,
          updatedAtMs: title.updatedAtMs,
        );

  static StoredPlace? _placeAtEnd(FinishedPlace? title) => title == null
      ? null
      : (
          positionMs: title.positionMs,
          durationMs: title.durationMs,
          updatedAtMs: title.updatedAtMs,
        );

  /// The finished title at [mainUrl], when it was left on that episode.
  FinishedPlace? _endedOn(
    String? mainUrl,
    String epUrl,
    int? season,
    int? episode,
  ) {
    final title = mainUrl == null ? null : _history.peekFinished(mainUrl);
    if (title == null) return null;
    final isIts =
        epUrl.isNotEmpty && title.episodeUrl == epUrl ||
        season != null &&
            episode != null &&
            title.season == season &&
            title.episode == episode;
    return isIts ? title : null;
  }

  /// The title's row, when all three are given and it was saved on [season]
  /// and [episode]: v2's fallback for an episode with no row of its own.
  HistoryEntry? _titleOn(String? mainUrl, int? season, int? episode) {
    if (mainUrl == null || season == null || episode == null) return null;
    final title = _history.peekTitle(mainUrl);
    return title != null && title.season == season && title.episode == episode
        ? title
        : null;
  }

  /// The title's row only, finished or not: whoever comes back for the last
  /// minutes has them from the same source.
  String? getLastStreamUrl(String url) =>
      _history.peekTitle(url)?.lastStreamUrl ??
      _history.peekFinished(url)?.streamUrl;
}
