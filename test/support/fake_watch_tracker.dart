import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';

/// The trackers of a test: nobody hears what is played, and no other device has
/// been anywhere, unless the test says where ([places]).
///
/// One that wants to know what they were told extends it, a method at a time.
class FakeWatchTracker implements WatchTracker {
  /// What [progress] answers with, each time it is asked.
  Future<List<SyncProgressItem>> Function() places = () async => const [];

  @override
  Future<void> scrobbleStart(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) async {}

  @override
  Future<void> scrobblePause(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) async {}

  @override
  Future<void> scrobbleStop(
    MultimediaItem item,
    Episode? episode,
    double fraction, {
    required String sessionKey,
  }) async {}

  @override
  Future<void> markWatched(
    MultimediaItem item,
    Episode? episode, {
    required String sessionKey,
  }) async {}

  @override
  Future<void> settled() async {}

  @override
  Future<List<SyncProgressItem>> progress() => places();

  @override
  Future<String?> lookUpAniListId(
    MultimediaItem item,
    Episode? episode,
  ) async => null;
}
