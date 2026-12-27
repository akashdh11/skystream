/// Completion and remote scrobbling for one playback session.
///
/// Every write here is an irreversible write to somebody's account: Trakt,
/// Simkl, MyAnimeList and AniList all accept a "watched" signal and none of
/// them offers an undo through this app. Getting one of these rules wrong
/// corrupts real user data the app cannot repair.
///
///   1. The latch is set before the write is dispatched, never after. An
///      `await` between the check and the set is a window in which a second
///      call passes the same check.
///   2. Exactly one terminal event per session — `markWatched` or
///      `scrobbleStop`, never both. Two of them either duplicate the Trakt play
///      or resurrect the episode in Continue Watching.
///   3. Completion is judged only from a sample taken while playing: at the end
///      or after a stop an engine may be nowhere in the title, and a ratio
///      computed then is none.
///   4. The duration must have settled first. An engine may revise its reported
///      duration during startup, and any ratio against a provisional duration
///      marks a title watched seconds after it opens. Another source of the
///      title has a length of its own, which settles anew
///      ([PlaybackTracker.sourceChanged]).
///   5. The latch never resets on failover or retry; only a genuinely new
///      episode gets a new session.
///   6. The terminal write is durable and therefore needs an identity.
///      The [WatchTracker] keeps `markWatched`/`scrobbleStop` and sends them
///      until they land, so a session key travels with the write: a replay must
///      collapse onto the queued entry while a genuinely new viewing queues a
///      new one.
library;

import 'dart:async';

import 'package:sky_core/sky_core.dart';

import '../../../common/playback/filler_marks.dart' show passedNow;
import '../../../common/tracking/watch_tracker.dart';
import '../../../core/logger/app_logger.dart';
import '../../../core/storage/episode_watch_repository.dart';
import '../../library/library.dart' show watchHistoryProvider;
import 'episode_navigator.dart';
import 'playback_progress.dart';
import 'stream_resolver.dart' show ProviderReader;

/// How many consecutive identical readings make a duration trustworthy.
const int _kDurationSettleTicks = 2;

/// How far a reading may be from the settled duration and still mean the same
/// length: another quality of a stream is some frames longer or shorter. Less
/// than any segment a playlist grows by.
const Duration _kSameDuration = Duration(seconds: 1);

/// How much of the settled duration another source must have to be the same
/// title. Recaps and credits come and go between two copies; a clip that says
/// the file was removed is far shorter, and its end is no "watched".
const double kSameTitleFraction = 0.8;

class PlaybackTracker {
  PlaybackTracker({
    required this.read,
    required this.item,
    required this.episode,
    required this.videoUrl,
    required this.token,
    this.moreEpisodes = false,
  });

  final ProviderReader read;
  final MultimediaItem item;
  final Episode? episode;

  /// The route's token, only ever used as [nextEpisodeFor]'s last resort for
  /// locating the current episode when [episode] is null.
  final String videoUrl;

  /// Session identity, matching [ProgressSample.token]. Samples from a
  /// superseded session are ignored rather than attributed to this one.
  final int token;

  /// Whether the series goes on after the last of [item]'s episodes, for
  /// [nextEpisodeFor].
  final bool moreEpisodes;

  bool _scrobbleStarted = false;
  bool _markedWatched = false;

  /// Whether Continue Watching has moved on from what plays.
  ///
  /// Unlike [_markedWatched] it goes back: before the line the title is being
  /// watched again, and the recorder puts its row back. The next time past the
  /// line moves the history on once more, on this device only: the accounts
  /// have heard of it (rules 2 and 5).
  bool _historyMoved = false;

  /// Whether the title was watched before this session, which goes on with its
  /// last minutes ([resumesFinished]).
  bool _wasFinished = false;

  /// Whether it is still on its way through those, as the recorder has it
  /// ([PlaybackProgressRecorder.resumesFinished]): the history stays moved on.
  bool _isRest = false;

  bool _finished = false;
  bool _pauseReported = false;

  Duration? _settledDuration;
  Duration? _durationCandidate;
  int _durationTicks = 0;

  /// What another source is too short under - see [sourceChanged].
  Duration _shortest = Duration.zero;

  /// The most recent sample taken while playback was genuinely running. The
  /// only thing any terminal decision is allowed to consult.
  ProgressSample? _lastGood;

  /// Whether the length in [_lastGood] had settled when another source took over,
  /// whose own hasn't yet.
  bool _lastWasTrusted = false;

  bool get markedWatched => _markedWatched;

  /// The length of what plays, once it can be trusted.
  Duration? get settledLength => _settledDuration;

  bool get _isSeries =>
      item.contentType == MultimediaContentType.series ||
      item.contentType == MultimediaContentType.anime;

  /// The session goes on with something that [isFinished]: it has its mark, the
  /// history has moved on, and every account has heard of it. None of that is done
  /// again for its last minutes. Whoever goes back to its beginning watches it anew.
  ///
  /// Before anything was fed, and again when the place turns out to be another.
  void resumesFinished(bool isFinished) {
    if (isFinished == _wasFinished) return;
    _wasFinished = _isRest = _markedWatched = _historyMoved = isFinished;
  }

  /// Feed every sample observed while `state == playing`.
  void onPlaying(ProgressSample sample) {
    // The length of a live channel is its window's, and whoever watches live
    // stands at the end of it: taken for watched, it left Continue Watching.
    if (item.contentType == MultimediaContentType.livestream) return;
    if (_finished || sample.token != token) return;
    if (!sample.isWritable) return;
    // Another source's clip in the title's place: near its end it would be
    // told as a stop at 99 %, which Trakt counts as watched.
    if (sample.duration < _shortest) return;

    _lastGood = sample;
    _lastWasTrusted = false;
    _settleDuration(sample.duration);

    if (!sample.isBegun) resumesFinished(false);
    if (_markedWatched) return _followHistory(sample);

    if (!_scrobbleStarted || _pauseReported) {
      _dispatch(
        _pauseReported ? 'scrobbleStart (resume)' : 'scrobbleStart',
        (m) => m.scrobbleStart(item, episode, sample.fraction),
      );
      _scrobbleStarted = true;
      _pauseReported = false;
    }
    _evaluateCompletion(sample);
  }

  /// Of something that has been marked: the history comes back to it with a viewer
  /// who goes back, and moves on again with them.
  void _followHistory(ProgressSample sample) {
    if (_isRest && !sample.isAgain) return;
    _isRest = false;
    if (!sample.isComplete) {
      _historyMoved = false;
    } else if (!_historyMoved) {
      _rollHistoryForward(episode);
    }
  }

  /// Feed the transition into `paused` — not `buffering`, which comes and goes
  /// and is not a user pause.
  void onPaused() {
    if (_finished || !_scrobbleStarted || _markedWatched) return;
    if (_pauseReported) return;
    final sample = _lastGood;
    if (sample == null) return;
    _pauseReported = true;
    _dispatch(
      'scrobblePause',
      (m) => m.scrobblePause(item, episode, sample.fraction),
    );
  }

  /// Ends the session, emitting at most one terminal event.
  ///
  /// With [seen] the viewer has seen it, though they leave before the line
  /// ([seenWith]). That is told as it is at the line.
  ///
  /// Safe to call more than once; only the first call does anything.
  void finish({bool seen = false}) {
    if (_finished) return;
    _finished = true;

    final sample = _lastGood;
    if (seen && !_markedWatched) {
      _complete();
    } else if (seen && !_historyMoved) {
      // They had been past the line, and gone back.
      _rollHistoryForward(episode);
    }
    // A media that ran to its end may never have produced a sample past the
    // line if the duration settled late, so give completion one last look
    // before falling back to a stop.
    if (sample != null && !_markedWatched) _evaluateCompletion(sample);

    if (_markedWatched) return; // markWatched was the terminal event.
    if (!_scrobbleStarted || sample == null) return;

    _dispatch(
      'scrobbleStop',
      (m) => m.scrobbleStop(item, episode, sample.fraction, sessionKey: _key),
    );
  }

  /// Where the title played last, if whoever leaves there has seen it, given that
  /// its closing [credits] start there. As at the line, only by a length that
  /// can be trusted. Null once this session has ended: what plays on after that is
  /// told to nobody.
  ProgressSample? seenWith(Iterable<Duration> credits) {
    final sample = _lastGood;
    return !_finished &&
            sample != null &&
            (_lastWasTrusted || _isTrusted(sample)) &&
            sample.isSeen(credits)
        ? sample
        : null;
  }

  /// This session's identity, handed to [WatchTracker] so its queue can tell a
  /// retry of this write apart from a genuinely new viewing: stable across the
  /// retries, different across sessions.
  ///
  /// Deliberately not [token] on its own. [token] counts stream resolutions
  /// inside one player screen and every launch builds a fresh screen, so the
  /// first — usually only — resolution of every viewing produced the same
  /// value; two viewings of the same episode on two launches then shared an
  /// outbox key and the newer terminal write was dropped as a duplicate of the
  /// queued one.
  ///
  /// [token] is kept on the end for diagnostics only. The wall clock plus the
  /// process-local [_sessionSeq] carries the uniqueness, so the value holds
  /// even if the clock stands still or steps backwards.
  late final String _key =
      '${DateTime.now().microsecondsSinceEpoch}-${++_sessionSeq}-$token';

  /// Tie-breaker for two trackers minted inside the same microsecond.
  static int _sessionSeq = 0;

  /// Another source plays from now on, whose length settles anew. One far
  /// shorter than the last never counts ([kSameTitleFraction]).
  ///
  /// Not for a reconnect to the same source. A playlist that still grows has a
  /// new length each time, and settling on it would mark the title watched at
  /// the end of what there is so far.
  void sourceChanged() {
    final settled = _settledDuration;
    final last = _lastGood;
    _lastWasTrusted = _lastWasTrusted || last != null && _isTrusted(last);
    if (settled != null) {
      final floor = settled * kSameTitleFraction;
      // Never up: one source with a wrong length would rule out the next.
      if (_shortest == Duration.zero || floor < _shortest) _shortest = floor;
    }
    _unsettle();
  }

  /// What was heard so far was no place in the title: a live stream was taken
  /// for a film. Nothing is told of it any more.
  void forget() {
    _lastGood = null;
    _unsettle();
  }

  void _unsettle() {
    _settledDuration = null;
    _durationCandidate = null;
    _durationTicks = 0;
  }

  /// The duration may change during startup, so a value is only trusted once it
  /// has been reported unchanged several times running.
  void _settleDuration(Duration duration) {
    if (duration <= Duration.zero) return;
    if (_settledDuration != null) return;
    if (_durationCandidate == duration) {
      _durationTicks++;
      if (_durationTicks >= _kDurationSettleTicks) _settledDuration = duration;
      return;
    }
    _durationCandidate = duration;
    _durationTicks = 1;
  }

  bool _isTrusted(ProgressSample sample) => switch (_settledDuration) {
    final settled? => (sample.duration - settled).abs() <= _kSameDuration,
    null => false,
  };

  void _evaluateCompletion(ProgressSample sample) {
    if (_markedWatched || !_isTrusted(sample) || !sample.isComplete) return;
    _complete();
  }

  void _complete() {
    // Set first, dispatch second. Everything below is fire-and-forget, so any
    // await here would leave the gate open.
    _markedWatched = true;

    final currentEpisode = episode;
    if (_isSeries && currentEpisode != null) {
      unawaited(
        read(episodeWatchRepositoryProvider)
            .setWatched(item.url, currentEpisode, true)
            .catchError((Object e) {
              talker.error('Failed to save local watched state', e);
            }),
      );
    }

    _dispatch(
      'markWatched',
      (m) => m.markWatched(item, currentEpisode, sessionKey: _key),
    );
    _rollHistoryForward(currentEpisode);
  }

  /// Moves Continue Watching off the thing that has just finished.
  ///
  /// Here rather than in the screen's advance path because that line
  /// ([kCompletedFraction]) is the moment the viewer is done with this episode,
  /// and the credits are exactly when they back out: leaving the rollover to
  /// end-of-media left the finished episode on offer.
  ///
  /// Runs once each time the line is passed ([_historyMoved]), after the
  /// recorder's last write for this episode, and is idempotent with the advance
  /// path, which asks the same question again when the media actually ends.
  void _rollHistoryForward(Episode? currentEpisode) {
    _historyMoved = true;
    if (_isSeries) {
      final lookup = nextEpisodeFor(
        item: item,
        current: currentEpisode,
        videoUrl: videoUrl,
        moreEpisodes: moreEpisodes,
        passes: passedNow(read, item),
      );
      final next = lookup.next;
      if (next != null) {
        rollForwardHistory(read: read, item: item, next: next);
        return;
      }
      // Not located in the list, or more to come after it, means "don't know",
      // not "the series ended". The delete below cascades across every
      // per-episode row for this title.
      if (!lookup.isFinalEpisode) return;
    }

    unawaited(
      read(watchHistoryProvider.notifier)
          .removeFromHistory(item.url)
          .catchError((Object e) {
            talker.error('Failed to clear finished item from history', e);
          }),
    );
  }

  void _dispatch(String label, Future<void> Function(WatchTracker) call) {
    unawaited(
      call(read(watchTrackerProvider)).catchError((Object e) {
        talker.error('$label failed', e);
      }),
    );
  }
}
