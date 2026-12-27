import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks, PrefKeys;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;

import '../../../../core/storage/history_repository.dart';
import '../../../../core/logger/app_logger.dart' show talker;

export '../../../../core/storage/history_repository.dart' show HistoryItem;

part 'history_provider.g.dart';

@Riverpod(keepAlive: true)
class WatchHistory extends _$WatchHistory {
  @override
  List<HistoryItem> build() {
    final repository = ref.watch(historyRepositoryProvider);
    return repository.getWatchHistory();
  }

  void refresh() {
    // The writes before a refresh are awaited, and the provider can be disposed meanwhile
    // (the app closing while the player saves its position).
    if (!ref.mounted) return;
    final repository = ref.read(historyRepositoryProvider);
    state = repository.getWatchHistory();
  }

  /// Ends the title at [url]. With the history switched off the place in it is an
  /// old one, from before that, and the title starts over.
  Future<void> removeFromHistory(String url) async {
    final repository = ref.read(historyRepositoryProvider);
    final enabled = ref
        .read(preferencesProvider)
        .peek(PrefKeys.watchHistoryEnabled);
    await repository.removeFromHistory(url, startsOver: !enabled);
    refresh();
  }

  /// Stores where the viewer is in [item]. With [moves] false only a place that
  /// the history has already changes: nothing new comes into it, no series goes on
  /// to another episode, and what is finished stays so.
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
    final enabled = ref
        .read(preferencesProvider)
        .peek(PrefKeys.watchHistoryEnabled);
    if (!enabled) return;

    // For livestreams, we don't save progress but we still want it in history
    final isLivestream = item.contentType == MultimediaContentType.livestream;
    final finalPosition = isLivestream ? 0 : position;
    final finalDuration = isLivestream ? 0 : duration;

    final repository = ref.read(historyRepositoryProvider);
    try {
      await repository.saveProgress(
        item,
        finalPosition,
        finalDuration,
        lastStreamUrl: lastStreamUrl,
        lastEpisodeUrl: lastEpisodeUrl,
        season: season,
        episode: episode,
        episodeTitle: episodeTitle,
        episodePosterUrl: episodePosterUrl,
        moves: moves,
      );
    } catch (error) {
      // Progress writes are periodic and best effort, and the player fires
      // them and forgets, so a failure here would be uncaught (plan 2A). A
      // store failure is logged, and the next write tries again. Once the
      // provider has gone, as the app exits or a test ends, the database may
      // have closed under the write, and drift says so with an Error too (a
      // StateError for a statement sent after the close): that is dropped as
      // well. Any other Error is a bug, and goes on.
      if (error is! Exception && ref.mounted) rethrow;
      talker.warning('History: progress not saved (${error.runtimeType})');
      return;
    }
    refresh();
  }

  /// Keeps what the viewer chose of the tracks of the title at [url], for the next
  /// time it is opened. With the history switched off nothing is kept, nor for a
  /// title that isn't in it.
  ///
  /// No list says anything of it, so nobody who watches the history hears of it. A
  /// failure is taken as in [saveProgress].
  Future<void> keepTracks(String url, ChosenTracks tracks) async {
    if (!ref.read(preferencesProvider).peek(PrefKeys.watchHistoryEnabled)) {
      return;
    }
    try {
      await ref.read(historyRepositoryProvider).keepTracks(url, tracks);
    } catch (error) {
      if (error is! Exception && ref.mounted) rethrow;
      talker.warning('History: tracks not kept (${error.runtimeType})');
    }
  }
}
