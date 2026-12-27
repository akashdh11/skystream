/// Reading and writing "where was I" for one playback session.
///
/// Engine-agnostic on purpose: it takes a [ProgressSample] and never touches a
/// player. That matters more here than elsewhere, because **the engine's own
/// reported position is not safe to read at the moments progress most needs
/// saving**.
///
/// A stop leaves an engine nowhere in the film, at zero. And until the engine
/// has the next media its value still describes the *previous* one — long
/// enough to write the old episode's position under the new episode's key.
///
/// The answer to both is the same and is why [ProgressSample] carries a
/// [ProgressSample.token]: sample only while playback is actually running,
/// stamp the sample with the session it belongs to, and write the last good
/// sample rather than asking the engine at teardown.
library;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        kCompletedFraction,
        isSeenAt,
        kMinResumableDuration,
        kMinResumeFraction,
        kStartsOverFraction,
        kWatchedAgainFraction,
        isInCredits,
        placeOnceSeen,
        resumablePosition;

import '../../../common/tracking/sync_progress_item.dart';
import '../../../common/tracking/watch_tracker.dart';
import '../../../core/storage/episode_watch_repository.dart';
import '../../../core/storage/history_repository.dart';
import '../../library/library.dart' show watchHistoryProvider;
import 'stream_resolver.dart' show ProviderReader;

/// A position/duration pair known to belong to one specific media session.
@immutable
class ProgressSample {
  const ProgressSample({
    required this.position,
    required this.duration,
    required this.token,
  });

  final Duration position;
  final Duration duration;

  /// The playback session this was measured during. A sample whose token no
  /// longer matches the live session describes different media and must be
  /// discarded rather than written.
  final int token;

  /// Long enough to be real, and actually started.
  bool get isWritable =>
      duration >= kMinResumableDuration && position > Duration.zero;

  /// Position as a fraction of duration, clamped — a stream that overruns its
  /// reported duration should read as finished, not as 103%.
  double get fraction {
    final total = duration.inMilliseconds;
    if (total <= 0) return 0;
    return (position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  bool get isComplete => fraction >= kCompletedFraction;

  /// Whether it is far enough into the title to be more than a look at it.
  bool get isBegun => fraction >= kMinResumeFraction;

  /// Whether a finished title is watched again from here.
  bool get isAgain => fraction < kWatchedAgainFraction;

  /// Whether whoever leaves here has seen the title, whose closing [credits] start
  /// there.
  bool isSeen(Iterable<Duration> credits) =>
      isSeenAt(position, duration: duration, credits: credits);

  /// Whether it is in the closing [credits], which start there.
  bool isIn(Iterable<Duration> credits) =>
      isInCredits(position, duration: duration, credits: credits);

  /// The place to store for whoever is done with it: it starts over from there.
  ProgressSample get onceSeen => ProgressSample(
    position: placeOnceSeen(position, duration: duration),
    duration: duration,
    token: token,
  );
}

/// Where a session should start, resolved once before the engine is handed the
/// media so there is no seek to schedule and nothing to race.
@immutable
class ResumePoint {
  const ResumePoint({
    required this.position,
    required this.total,
    this.isElsewhere = false,
    this.isFinished = false,
  }) : share = null;

  /// A place that only another device has: a [share] of the title, whose length
  /// nobody here knows before it plays.
  const ResumePoint.atShare(double this.share)
    : position = Duration.zero,
      total = Duration.zero,
      isElsewhere = true,
      isFinished = false;

  final Duration position;

  /// The stored duration the position was recorded against, for display.
  final Duration total;

  /// How much of the title was seen, where that is all there is to go by.
  final double? share;

  /// Whether another device was here, and not this one.
  final bool isElsewhere;

  /// Whether the title was finished here: it goes on for its last minutes, and
  /// every list and every service has it as watched already.
  final bool isFinished;

  /// Whether nothing but the last minutes are left to see from here.
  bool get isSeen => switch (share) {
    final share? => share >= kCompletedFraction,
    null => total > Duration.zero && position >= total * kCompletedFraction,
  };

  /// The same place in a source that is [total] long. Null while that is too
  /// short to resume in: the first length of some films is a few seconds.
  ResumePoint? within(Duration total) => total < kMinResumableDuration
      ? null
      : ResumePoint(
          position:
              total *
              (share ?? position.inMicroseconds / this.total.inMicroseconds),
          total: total,
          isElsewhere: isElsewhere,
        );
}

/// Reads the stored resume point for [item]/[episode], or null when there is
/// nothing worth resuming ([resumablePosition]).
///
/// The rule is asked on the read side, and deliberately: a place is stored to the
/// very end, and what is past the last one to go on from starts over.
ResumePoint? resumePointFor({
  required ProviderReader read,
  required MultimediaItem item,
  required Episode? episode,
  required String videoUrl,
}) {
  final stored = _storedPlace(
    read: read,
    item: item,
    episode: episode,
    videoUrl: videoUrl,
  );
  if (stored == null) return null;
  final point = _resumeAt(
    Duration(milliseconds: stored.positionMs),
    Duration(milliseconds: stored.durationMs),
    live: item.contentType == MultimediaContentType.livestream,
  );
  if (point == null || !_isEnded(read, item, episode, videoUrl, point)) {
    return point;
  }
  return ResumePoint(
    position: point.position,
    total: point.total,
    isFinished: true,
  );
}

/// Whether what is about to play at [point] was watched to its end before, by its
/// mark and not by its place: one that an older version left there wasn't.
///
/// A film loses its mark once it is watched again. An episode keeps its tick, so
/// one that is left in its middle is being watched again, unless the viewer had
/// only gone back a little in it: then its series still stands on another one.
bool _isEnded(
  ProviderReader read,
  MultimediaItem item,
  Episode? episode,
  String videoUrl,
  ResumePoint point,
) {
  if (!_isSeries(item)) {
    return read(historyRepositoryProvider).isEnded(item.url);
  }
  if (point.position < point.total * kWatchedAgainFraction) return false;
  final its = episode ?? Episode(name: '', url: videoUrl);
  final marks = read(episodeWatchRepositoryProvider);
  if (!(marks.getExplicitState(item.url, its) ?? false)) return false;
  return point.position >= point.total * kCompletedFraction ||
      !_standsOn(read, item, its);
}

/// Whether Continue watching has the series [item] at [episode].
bool _standsOn(ProviderReader read, MultimediaItem item, Episode episode) {
  final row = read(watchHistoryProvider)
      .firstWhereOrNull((row) => row.item.url == item.url);
  return row != null &&
      (row.lastEpisodeUrl == episode.url ||
          episode.hasNumber &&
              row.season == episode.season &&
              row.episode == episode.episode);
}

/// The place this device has on disk for what is about to play, and when it
/// was stored: a series keeps one for each episode, a film its own.
({int positionMs, int durationMs, int updatedAtMs})? _storedPlace({
  required ProviderReader read,
  required MultimediaItem item,
  required Episode? episode,
  required String videoUrl,
}) => read(historyRepositoryProvider).placeOf(
  item,
  // Of an episode opened by its address alone, that is all there is to go by.
  _isSeries(item) ? episode ?? Episode(name: '', url: videoUrl) : null,
);

/// The resume point at [position] of [total], for the local and the
/// cross-device paths alike, or null where playback starts over.
ResumePoint? _resumeAt(
  Duration position,
  Duration total, {
  bool live = false,
  bool isElsewhere = false,
}) {
  final place = resumablePosition(
    position: position,
    duration: total,
    live: live,
  );
  return place == null
      ? null
      : ResumePoint(position: place, total: total, isElsewhere: isElsewhere);
}

/// Resolves where to start, preferring whichever device wrote most recently:
/// for an episode, the time of its own place and not that of its series.
///
/// [resumePointFor] only ever sees this device's Hive, so a viewer who paused
/// on the television and picked up their phone would start from scratch. So
/// what the trackers know is asked too ([WatchTracker.progress]), and compared
/// here, the one place where that is done: the trackers move no stored place.
///
/// Remote progress arrives as a bare percentage. Without a stored duration to
/// scale it against it is handed on as it is ([ResumePoint.atShare]), and the
/// source that plays says what it is a share of.
///
/// The answer can come long after the film has started, and the trackers have
/// their own limit for it. It goes by what this device knew when it was asked:
/// the play that has begun since stores places as well.
Future<ResumePoint?> resolveResumePoint({
  required ProviderReader read,
  required MultimediaItem item,
  required Episode? episode,
  required String videoUrl,
}) async {
  final local = resumePointFor(
    read: read,
    item: item,
    episode: episode,
    videoUrl: videoUrl,
  );
  if (item.contentType == MultimediaContentType.livestream) return local;
  final stored = _storedPlace(
    read: read,
    item: item,
    episode: episode,
    videoUrl: videoUrl,
  );

  final List<SyncProgressItem> synced;
  try {
    synced = await read(watchTrackerProvider).progress();
  } catch (e) {
    // Trackers are optional and the pull is a network call. A tracker being
    // down must not cost the viewer the position this device already knows.
    if (kDebugMode) debugPrint('resolveResumePoint: synced pull failed: $e');
    return local;
  }
  final remote = _syncedMatch(synced, item, episode);
  if (remote == null) return local;

  final fraction = remote.progressPercentage / 100;
  // An accidental tap on another device is no place to resume from.
  if (fraction < kMinResumeFraction) return local;

  // A row without a place counts as none, however new it is: finishing the
  // episode before this one stamps it.
  if (stored != null &&
      stored.positionMs > 0 &&
      stored.updatedAtMs >= remote.pausedAt.millisecondsSinceEpoch) {
    return local;
  }

  final total = Duration(milliseconds: stored?.durationMs ?? 0);
  if (total < kMinResumableDuration) {
    return fraction < kStartsOverFraction
        ? ResumePoint.atShare(fraction)
        : null;
  }

  // Null rather than [local] when the remote says finished: the remote entry is
  // the newer of the two, so resuming this device's stale mid-point would drop
  // the viewer back into something they have already watched elsewhere.
  return _resumeAt(total * fraction, total, isElsewhere: true);
}

/// The remote entry describing this exact episode, or null.
///
/// Every arm requires the identifier it compares to be present on both sides.
/// The old controller wrote `p.tmdbId == _item.tmdbId?.toString()`, which is
/// true when neither has one — so an untagged local title matched the first
/// untagged remote entry and resumed at a stranger's position.
///
/// An episode is told by its number, so one whose number is only its place in
/// the list ([Episode.numberIsPlace]) has none: the entry at that place on the
/// day the tracker heard of it can be another one.
SyncProgressItem? _syncedMatch(
  List<SyncProgressItem> synced,
  MultimediaItem item,
  Episode? episode,
) {
  final isSeries = _isSeries(item);
  if (isSeries && (episode?.numberIsPlace ?? false)) return null;
  final tmdb = item.tmdbId?.toString();
  final imdb = item.imdbId;
  final title = item.title.toLowerCase();
  return synced.firstWhereOrNull((p) {
    // Trackers have no separate anime type; an anime item is a series to them.
    final wantType = isSeries
        ? MultimediaContentType.series
        : MultimediaContentType.movie;
    if (p.type != wantType) return false;
    if (isSeries &&
        (p.season != episode?.season || p.episode != episode?.episode)) {
      return false;
    }
    if (tmdb != null && p.tmdbId != null) return p.tmdbId == tmdb;
    if (imdb != null && p.imdbId != null) return p.imdbId == imdb;
    return p.title.toLowerCase() == title;
  });
}

bool _isSeries(MultimediaItem item) =>
    item.contentType == MultimediaContentType.series ||
    item.contentType == MultimediaContentType.anime;

/// Points Continue Watching at [next] after the previous episode finished.
///
/// **Deliberately preserves whatever progress [next] already has.** The old
/// path wrote position 0 / duration 0 here, and because `lastEpisodeUrl` is
/// non-null for a series, storage mirrors that same map into a second row keyed
/// by the next episode. Hive `put` is a full replace, so a viewer who had
/// already watched twenty minutes of the next episode lost it by finishing the
/// previous one.
///
/// Reading the stored values back and rewriting them keeps the card pointing at
/// the right episode without touching its position. A place where [next] was
/// finished is none to come to from the episode before: it starts over.
void rollForwardHistory({
  required ProviderReader read,
  required MultimediaItem item,
  required Episode next,
}) {
  final stored = read(historyRepositoryProvider).placeOf(item, next);
  final place =
      stored != null &&
          stored.positionMs >= stored.durationMs * kCompletedFraction
      ? null
      : stored;

  read(watchHistoryProvider.notifier).saveProgress(
    item.copyWith(provider: item.provider ?? 'Unknown'),
    place?.positionMs ?? 0,
    place?.durationMs ?? 0,
    // The next episode's source is unknown until it resolves; leaving this null
    // makes the resolver pick fresh rather than reuse the finished episode's.
    lastStreamUrl: null,
    lastEpisodeUrl: next.url,
    season: next.season,
    episode: next.episode,
    episodeTitle: next.name,
    episodePosterUrl: next.posterUrl,
  );
}

/// Drops a finished title from Continue Watching.
///
/// Only safe when the caller *knows* the series ended — see
/// [NextEpisodeLookup.isFinalEpisode]. The underlying delete cascades across
/// every per-episode row for this title, so calling it because the current
/// episode merely could not be located erases the whole series' progress.
void clearFinishedFromHistory({
  required ProviderReader read,
  required MultimediaItem item,
}) {
  read(watchHistoryProvider.notifier).removeFromHistory(item.url);
}

/// Writes progress for one playback session.
///
/// Owns the write-rate limiting and every correctness guard, so callers only
/// have to supply honest samples.
class PlaybackProgressRecorder {
  PlaybackProgressRecorder({
    required this.read,
    required this.item,
    required this.episode,
    required this.videoUrl,
    required this.token,
  });

  final ProviderReader read;
  final MultimediaItem item;
  final Episode? episode;
  final String videoUrl;

  /// Session identity. Samples stamped with anything else are rejected.
  final int token;

  /// Only write again once the position has moved this much of the whole, so a
  /// per-tick listener does not hammer storage. Matches the old controller.
  static const double _writeThresholdFraction = 0.05;

  /// Whether the last write was of a place far enough in to count
  /// ([ProgressSample.isBegun]). The first one that is goes past the rate limit.
  bool _isIn = false;

  /// The place of the last write, which the next one has to move away from.
  /// Null when the viewer has gone back into a finished title: the history has
  /// moved on, so there may be no row left.
  Duration? _lastWritten = Duration.zero;

  bool get isSeries =>
      item.contentType == MultimediaContentType.series ||
      item.contentType == MultimediaContentType.anime;

  /// True once this session has been recorded as finished, so the caller can
  /// avoid re-running completion side effects. Set before any write is
  /// dispatched, never after.
  bool get isCompleted => _completed;
  bool _completed = false;

  /// Whether [_completed] was so before this session.
  bool _wasFinished = false;

  /// The session goes on from [place], where the title was finished before, so it
  /// stays so: the place is all that changes, until the viewer is back in its
  /// first half ([ProgressSample.isAgain]). Null takes that back.
  void resumesFinished(Duration? place) {
    if (place == null && !_wasFinished) return;
    _wasFinished = _completed = _isIn = place != null;
    _lastWritten = place ?? Duration.zero;
  }

  bool _closed = false;

  /// Ends the session: nothing is recorded any more. The engine reports on
  /// until the player's page has faded out.
  void close() => _closed = true;

  /// Records [sample] if it is worth recording.
  ///
  /// [force] skips the rate limit — use it at pause, teardown and episode
  /// change, where this is the last chance to write.
  ///
  /// The first sample past [kCompletedFraction] skips it too, and is the last
  /// one that moves anything: the history moves on from the title at that line,
  /// and must not come back to it. The place alone is written on, for whoever
  /// opens the title again to see its last minutes.
  ///
  /// So does the first one past [kMinResumeFraction]: from there on the title is
  /// in Continue watching, and its series on this episode. What is before it is a
  /// look at it, which is only written over a place of this very film or episode.
  ///
  /// Returns true when the title has a row in the history from this write on.
  bool record(
    ProgressSample sample, {
    String? lastStreamUrl,
    bool force = false,
  }) {
    if (_closed || sample.token != token) return false;
    if (item.contentType == MultimediaContentType.livestream) return false;
    if (!sample.isWritable) return false;

    // A live sample from behind the completion line is the viewer rewinding —
    // position only goes backwards on a seek — so the episode is being watched
    // again and its row is worth writing again.
    //
    // Only an unforced sample may reopen the latch, and that is the whole
    // distinction. force() is the teardown/pause flush of whatever [_sample]
    // the screen last held, which after completion still describes the finished
    // episode; letting that reopen the latch is exactly the bug the latch
    // exists for. A real rewind always announces itself on the live path first.
    //
    // What was finished an earlier day takes more than a look back at what was
    // before ([resumesFinished]).
    if (_completed &&
        !force &&
        (_wasFinished ? sample.isAgain : !sample.isComplete)) {
      _completed = _wasFinished = false;
      _lastWritten = null;
    }

    // Once this episode is finished, Continue Watching has been rolled forward
    // to the next one. A later write that moved it - and dispose() always forces
    // one - would point the row back at the episode just completed.
    final moves = sample.isBegun && !_completed;
    if (_completed && !_wasFinished && !sample.isComplete) return false;

    final last = _lastWritten;
    final isFirst =
        sample.isBegun && !_isIn || sample.isComplete && !_completed;
    if (!force && !isFirst && last != null) {
      final moved = (sample.position - last).abs();
      final threshold =
          sample.duration.inMilliseconds * _writeThresholdFraction;
      if (moved.inMilliseconds < threshold) return false;
    }

    // A stream can report a position past its own duration; store the honest
    // ceiling rather than dropping the write.
    final position = sample.position > sample.duration
        ? sample.duration
        : sample.position;
    // It would change nothing but the time.
    if (!moves && position == last) return false;

    _lastWritten = position;
    _isIn = sample.isBegun;
    if (sample.isComplete) _completed = true;

    _save(sample, position, lastStreamUrl: lastStreamUrl, moves: moves);
    return moves;
  }

  /// Stores [position] of what [sample] says. Unless it [moves] the history, only
  /// over a place that this has there already.
  void _save(
    ProgressSample sample,
    Duration position, {
    required String? lastStreamUrl,
    required bool moves,
  }) {
    // Found again by a number only where that says which episode it is.
    final byNumber = moves || (episode?.hasNumber ?? false);
    read(watchHistoryProvider.notifier).saveProgress(
      item.copyWith(provider: item.provider ?? 'Unknown'),
      position.inMilliseconds,
      sample.duration.inMilliseconds,
      lastStreamUrl: lastStreamUrl,
      // A series has a row for each episode as well, by this address: without
      // it none is written, and resume falls back to the title's.
      lastEpisodeUrl: isSeries ? (episode?.url ?? videoUrl) : null,
      season: byNumber ? episode?.season : null,
      episode: byNumber ? episode?.episode : null,
      episodeTitle: episode?.name,
      episodePosterUrl: episode?.posterUrl,
      moves: moves,
    );
  }

  /// Records that a livestream was watched, without a position.
  ///
  /// One that its source calls a film or a series is one only by the engine's
  /// word, [saidLive]. It keeps [lastStreamUrl], the link that played, and its
  /// episode, as any other of its kind does. Should it become a recording, its
  /// first place is written at once.
  ///
  /// [keeps] is a place that the title had before: the row is all there is of
  /// it, and the word can be wrong.
  void recordLivestream({
    bool saidLive = false,
    String? lastStreamUrl,
    ResumePoint? keeps,
  }) {
    final typed = item.contentType == MultimediaContentType.livestream;
    if (_closed || !(typed || saidLive)) return;
    _completed = false;
    _lastWritten = null;
    final provider = item.provider ?? 'Unknown';
    final place = typed || keeps?.total == Duration.zero ? null : keeps;
    read(watchHistoryProvider.notifier).saveProgress(
      item.copyWith(provider: provider),
      place?.position.inMilliseconds ?? 0,
      place?.total.inMilliseconds ?? 0,
      lastStreamUrl: typed ? null : lastStreamUrl,
      lastEpisodeUrl: isSeries ? (episode?.url ?? videoUrl) : null,
      season: episode?.season,
      episode: episode?.episode,
      episodeTitle: episode?.name,
      episodePosterUrl: episode?.posterUrl,
    );
  }
}
