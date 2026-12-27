import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:skystream/common/tracking/sync_progress_item.dart';

part 'watch_tracker.g.dart';

/// The services a person has signed in to, as the player sees them: what it
/// tells them of a play, and what they know of one on another device.
///
/// **Nothing here throws into a play or holds one up.** What goes wrong is
/// logged where it does, or tried again later.
abstract interface class WatchTracker {
  /// [item] plays, from [fraction] of its length on. Told once, now.
  Future<void> scrobbleStart(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  );

  /// [item] pauses at [fraction]. Told once, now.
  Future<void> scrobblePause(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  );

  /// [item] was left at [fraction]. Kept until each service has it.
  ///
  /// [sessionKey] names the play: the same end is told once, however often it is
  /// reported, and another play of the title is another end.
  Future<void> scrobbleStop(
    MultimediaItem item,
    Episode? episode,
    double fraction, {
    required String sessionKey,
  });

  /// [item] was watched to its end. Kept until each service has it, with
  /// [sessionKey] as [scrobbleStop]'s. A play has one of the two and never both.
  Future<void> markWatched(
    MultimediaItem item,
    Episode? episode, {
    required String sessionKey,
  });

  /// Completes once every [scrobbleStop] and [markWatched] so far is kept, and what
  /// nobody keeps of them is told. Whoever ends the app waits for it, for a moment:
  /// what is kept goes out after the next start.
  Future<void> settled();

  /// Where other devices stopped: every film and every episode once, at its
  /// newest place, the newest first. Empty when no service answers in time.
  ///
  /// It only tells. It writes nothing, and moves no place of this device
  /// (Ruling 6E-R19): whoever asks compares with what this device knows itself.
  Future<List<SyncProgressItem>> progress();

  /// AniList's id for [item], looked up by its other ids, where it names
  /// [episode]. Null where it doesn't, and when no answer came.
  ///
  /// For a service that knows titles by that id alone, when [item] brings none,
  /// as one that is opened from the history. Nobody has to be signed in, and
  /// nothing is written.
  Future<String?> lookUpAniListId(MultimediaItem item, Episode? episode);
}

/// The app's [WatchTracker].
///
/// `lib/app` supplies it: `trackingOverrides()` overrides this provider before
/// the first frame. Until then it throws a [StateError], which a reader gets
/// wrapped in Riverpod's `ProviderException`.
@Riverpod(keepAlive: true)
WatchTracker watchTracker(Ref ref) => throw StateError(
  'watchTrackerProvider is overridden by trackingOverrides() in lib/app',
);
