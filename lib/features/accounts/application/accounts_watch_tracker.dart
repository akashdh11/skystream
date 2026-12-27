import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:dio/dio.dart' show CancelToken;
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show
        MetadataCancelled,
        TrackerFailure,
        TraktPlaybackItem,
        TraktPlaybackKind;
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerAccount;
import 'package:skystream/common/tracking/watch_tracker.dart' show WatchTracker;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/application/film_watched.dart'
    show FilmWatched;
import 'package:skystream/features/accounts/application/title_ids.dart'
    show TitleLookupFailed;
import 'package:skystream/features/accounts/application/tracker_reports.dart';
import 'package:skystream/features/accounts/application/tracker_teller.dart';
import 'package:skystream/features/accounts/domain/sync_ids.dart'
    show lookedUpIdsFit, numberingOf;
import 'package:skystream/features/accounts/domain/tracker_report.dart'
    show WatchEvent;

/// How long [AccountsWatchTracker.progress] waits for Trakt. No film waits with
/// it: a place that comes late is offered while the film plays.
const Duration kPlacesLimit = Duration(seconds: 10);

/// How long [AccountsWatchTracker.lookUpAniListId] waits for Simkl. What
/// IntroDB knows of an episode waits with it, and an opening is soon over.
const Duration kLookupLimit = Duration(seconds: 15);

/// What the player tells of a play, passed on to every service somebody is
/// signed in at. Nothing here ever throws, and nobody has to wait for it.
final class AccountsWatchTracker implements WatchTracker {
  AccountsWatchTracker({
    required this._accountOf,
    required this._teller,
    required this._reports,
    required this._filmWatched,
  });

  final TrackerAccount Function(Tracker tracker) _accountOf;
  final TrackerTeller _teller;
  final TrackerReports _reports;
  final FilmWatched _filmWatched;

  /// The ends that are still on their way to the disk.
  final Set<Future<void>> _ends = {};

  Future<void> _end(Future<void> told) {
    _ends.add(told);
    return told.whenComplete(() => _ends.remove(told));
  }

  @override
  Future<void> settled() => Future.wait(_ends);

  // Never kept: sent hours later, "is watching this right now" would be a lie
  // over something newer.
  @override
  Future<void> scrobbleStart(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) => _tellNow(WatchEvent.started, item, episode, fraction);

  @override
  Future<void> scrobblePause(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) => _tellNow(WatchEvent.paused, item, episode, fraction);

  // It is the place somebody comes back to.
  @override
  Future<void> scrobbleStop(
    MultimediaItem item,
    Episode? episode,
    double fraction, {
    required String sessionKey,
  }) => _end(
    _reports.add(
      WatchEvent.stopped,
      item,
      episode,
      progress: fraction,
      session: sessionKey,
    ),
  );

  @override
  Future<void> markWatched(
    MultimediaItem item,
    Episode? episode, {
    required String sessionKey,
  }) => _end(
    Future.wait([
      _reports.add(
        WatchEvent.watched,
        item,
        episode,
        progress: 1,
        session: sessionKey,
      ),
      // Some extensions don't say that a title is a series. An episode does.
      if (episode == null) _filmWatched(item),
    ]),
  );

  /// Trakt's paused plays: no other service keeps a place. Asked anew each time,
  /// for [kPlacesLimit] at most.
  @override
  Future<List<SyncProgressItem>> progress() async {
    if (!_mayHear(Tracker.trakt)) return const [];
    final cancel = CancelToken();
    final limit = Timer(kPlacesLimit, cancel.cancel);
    try {
      return _newestOfEach(await _teller.pausedPlays(cancel));
    } on TrackerFailure {
      // The client has logged its kind.
      return const [];
    } on MetadataCancelled {
      return const [];
    } on Object catch (error) {
      talker.warning(
        '${Tracker.trakt.title}: the paused plays could not be read '
        '(${error.runtimeType})',
      );
      return const [];
    } finally {
      limit.cancel();
    }
  }

  // Whoever asks has switched on the service that wants it, so Simkl learns of
  // the title although nobody is signed in there. Only the wait ends at the
  // limit: a report may be waiting for the same answer.
  @override
  Future<String?> lookUpAniListId(MultimediaItem item, Episode? episode) async {
    if (!lookedUpIdsFit(item, episode)) return null;
    try {
      final ids = await _teller.lookedUpIds(item).timeout(kLookupLimit);
      return ids[Tracker.aniList.storedName];
    } on TitleLookupFailed {
      // The client has logged its kind.
      return null;
    } on Object catch (error) {
      talker.warning(
        "${Tracker.aniList.title}: a title's id could not be looked up "
        '(${error.runtimeType})',
      );
      return null;
    }
  }

  /// [plays] with every film and every episode once, the newest first.
  static List<SyncProgressItem> _newestOfEach(List<TraktPlaybackItem> plays) {
    final newest = <Object>{};
    return [
      for (final play in [
        ...plays,
      ]..sort((a, b) => b.pausedAt.compareTo(a.pausedAt)))
        if (newest.add((
          play.kind,
          play.tmdbId ?? play.imdbId ?? play.title.toLowerCase(),
          play.season,
          play.episode,
        )))
          SyncProgressItem(
            title: play.title,
            type: switch (play.kind) {
              TraktPlaybackKind.movie => MultimediaContentType.movie,
              TraktPlaybackKind.episode => MultimediaContentType.series,
            },
            progressPercentage: play.progress,
            pausedAt: play.pausedAt,
            tmdbId: play.tmdbId?.toString(),
            imdbId: play.imdbId,
            season: play.season,
            episode: play.episode,
          ),
    ];
  }

  Future<void> _tellNow(
    WatchEvent event,
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) async {
    final numbering = numberingOf(item, episode);
    final at = clock.now();
    await Future.wait([
      for (final tracker in Tracker.values)
        if (_mayHear(tracker) &&
            _teller.canTell(
              tracker,
              event,
              item,
              episode,
              progress: fraction,
              numbering: numbering,
            ))
          _tellOne(tracker, () async {
            final told = await _teller.tell(
              tracker,
              event,
              item,
              episode,
              progress: fraction,
              numbering: numbering,
            );
            // Trakt makes a place of a pause, and none of a start.
            if (told && event == WatchEvent.paused) {
              await _reports.overtake(tracker, item, episode, heard: at);
            }
          }),
    ]);
  }

  /// One that isn't known yet may: the session looks first, before anything goes
  /// out.
  bool _mayHear(Tracker tracker) => switch (_accountOf(tracker)) {
    TrackerAccount.unknown ||
    TrackerAccount.connected ||
    TrackerAccount.stuck => true,
    TrackerAccount.notConnected || TrackerAccount.ended => false,
  };

  static Future<void> _tellOne(
    Tracker tracker,
    Future<void> Function() tell,
  ) async {
    try {
      await tell();
    } on TrackerFailure {
      // The client has logged its kind, and what follows says more.
    } on TitleLookupFailed {
      // As above.
    } on Object catch (error) {
      talker.warning(
        '${tracker.title}: it could not be told of a play '
        '(${error.runtimeType})',
      );
    }
  }
}
