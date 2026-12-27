import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show episodeMarkKey, episodeMarkKeyByPlace;

import 'history_repository.dart';
import 'storage_service.dart';

final episodeWatchRevisionProvider =
    NotifierProvider<EpisodeWatchRevision, int>(EpisodeWatchRevision.new);

class EpisodeWatchRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() {
    state++;
  }
}

final episodeWatchRepositoryProvider = Provider<EpisodeWatchRepository>((ref) {
  return EpisodeWatchRepository(
    ref.watch(storageServiceProvider),
    ref.watch(historyRepositoryProvider),
    () => ref.read(episodeWatchRevisionProvider.notifier).bump(),
  );
});

class EpisodeWatchRepository {
  EpisodeWatchRepository(
    this._storageService,
    this._historyRepository,
    this._notifyChanged,
  );

  final StorageService _storageService;
  final HistoryRepository _historyRepository;
  final void Function() _notifyChanged;

  /// The mark a person set on [episode], or null.
  ///
  /// v2 took an entry's place in the whole list for its number, and had some in
  /// another season, and kept its marks under those ([Episode.v2Number]). They
  /// count, as they did there, until the episode has a mark of its own.
  bool? getExplicitState(String mainUrl, Episode episode) {
    final own = _storageService.getEpisodeWatchOverride(
      episodeMarkKey(mainUrl, episode),
    );
    if (own != null) return own;
    final byPlace = episodeMarkKeyByPlace(mainUrl, episode);
    return byPlace == null
        ? null
        : _storageService.getEpisodeWatchOverride(byPlace);
  }

  bool isWatched(String mainUrl, Episode episode) {
    final explicit = getExplicitState(mainUrl, episode);
    if (explicit != null) {
      return explicit;
    }

    final place = _historyRepository.placeOfEpisode(mainUrl, episode);
    return place != null &&
        place.durationMs > 0 &&
        place.positionMs / place.durationMs >= kCompletedFraction;
  }

  Future<void> setWatched(String mainUrl, Episode episode, bool watched) async {
    await _storageService.setEpisodeWatchOverrides({
      episodeMarkKey(mainUrl, episode): watched,
    });
    _notifyChanged();
  }
}
