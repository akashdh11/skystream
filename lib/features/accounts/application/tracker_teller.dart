import 'dart:async';
import 'dart:math' show max;

import 'package:clock/clock.dart' show clock;
import 'package:dio/dio.dart' show CancelToken;
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, kCompletedFraction;
import 'package:sky_data/sky_data.dart'
    show
        AniListAccountClient,
        AnimeListEntry,
        ListChange,
        MalClient,
        SimklClient,
        SimklIds,
        SimklNumbers,
        TrackerAlreadyThere,
        TrackerBlocked,
        TrackerEnded,
        TrackerFailure,
        TrackerNotFound,
        TrackerOffline,
        TrackerRateLimited,
        TrackerRefused,
        TrackerTitle,
        TrackerUnreadable,
        TrackerWrongApp,
        TraktClient,
        TraktPlay,
        TraktPlaybackItem,
        TraktPlaybackKind,
        listNumberOf;
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerAccess, TrackerAccount, TrackerSession;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/application/title_ids.dart';
import 'package:skystream/features/accounts/application/tracker_pace.dart';
import 'package:skystream/features/accounts/domain/sync_ids.dart'
    show EpisodeNumbering, hasOwnId, withLookedUpIds;
import 'package:skystream/features/accounts/domain/tracker_report.dart'
    show TrackerReport, WatchEvent;

/// The wait between two things that one service is told in a row: Trakt and Simkl
/// each take one write a second from a person, and Simkl shuts out who sends more
/// (their documentation, read on 2026-12-24).
const Duration kTrackerBreath = Duration(seconds: 1);

/// Under this Trakt refuses a stop, and nothing changes there: from 1 % to 79 % it
/// takes one as a pause.
const double _traktsLeast = 0.01;

/// From here on Trakt takes a stop as a play by itself. The app's line is later
/// ([kCompletedFraction]), so what is left between the two goes there as a pause:
/// that is what apps with a later line are told to send, so that no second play
/// comes of it, and Trakt keeps its place (trakt.py's documentation, read on
/// 2026-12-29; Trakt's own says it of a stop below 80 % alone).
const double _traktsPlay = 0.80;

/// Tells each service what becomes of a play, in its own way (Rulings 6E-R14
/// and 6E-R15).
///
/// | | started | paused | stopped | watched |
/// | --- | --- | --- | --- | --- |
/// | Trakt | the play | the play | its place | a stop at its end |
/// | Simkl | on the list of what is watched | | | in the history |
/// | MyAnimeList, AniList | the entry, read first | | | the entry, read first |
///
/// **Watched is one line for all of them,** the app's own ([kCompletedFraction]).
/// Whoever leaves before it has a place at Trakt, and the others hear nothing.
///
/// **What Trakt was told the start of it is told the end of,** also when it was
/// left within the first percent, where nobody has a place yet: it would show the
/// play as on until its length is over (task 6E-9).
///
/// **One thing at a time for each service,** in the order it was asked for: a
/// film that is resumed near its end is marked a moment after its start, and the
/// start, a read and a write, would undo the mark.
///
/// **To one person:** all of a [tell] goes out under the sign-in of the moment it
/// was called in, however long it waited for its turn, and else not at all.
final class TrackerTeller {
  /// A teller over the app's clients, each asked for when it is used.
  /// [session] gives a service's sign-in, and [breath] is for a test that doesn't
  /// ask when things are told.
  TrackerTeller({
    required this._session,
    required this._trakt,
    required this._simkl,
    required this._mal,
    required this._aniList,
    this._breath = kTrackerBreath,
  });

  final TrackerSession Function(Tracker tracker) _session;
  final TraktClient Function() _trakt;
  final SimklClient Function() _simkl;
  final MalClient Function() _mal;
  final AniListAccountClient Function() _aniList;
  final Duration _breath;

  late final TitleIds _ids = TitleIds(_lookUp);
  final Map<Tracker, TrackerPace> _paces = {
    for (final tracker in Tracker.values) tracker: TrackerPace(),
  };
  final Map<Tracker, Future<void>> _turns = {};

  /// When each was last told something, of those that take one a second.
  final Map<Tracker, DateTime> _toldAt = {};

  /// When each may be asked again whose the sign-in there is: a wait of its own,
  /// since what may be sent without that isn't put off because of it.
  final Map<Tracker, TrackerPace> _ownerPaces = {
    for (final tracker in Tracker.values) tracker: TrackerPace(),
  };

  /// The last start that Trakt was to be told of.
  _Start? _asked;

  /// The last start that Trakt has, until it has the end of that play as well: what
  /// it shows as on. Null too where nobody knows, as of a play of an earlier
  /// launch.
  _Start? _on;

  /// The seasons that Trakt has as a part of one long one, each by its title's id
  /// and its number.
  final Set<(Object?, int)> _inOneSeason = {};

  /// The sign-in, by its number, that each has said nothing useful about.
  final Map<Tracker, int> _unclear = {};

  /// When [tracker] may be asked again.
  TrackerPace paceOf(Tracker tracker) => _paces[tracker]!;

  /// The device has a network again.
  void networkBack() {
    for (final pace in [..._paces.values, ..._ownerPaces.values, _ids.pace]) {
      pace.networkBack();
    }
  }

  /// Somebody is signed in at [tracker] again: what failed without that is tried
  /// now. Simkl's sign-in is good for lookups too.
  void signedIn(Tracker tracker) {
    paceOf(tracker).answered();
    _ownerPaces[tracker]!.answered();
    if (tracker == Tracker.simkl) _ids.pace.answered();
  }

  /// Whether [tracker] is told of [event], and can be told which title and which
  /// episode it is about. A service that can't isn't owed it.
  ///
  /// The play stands at [progress], from 0 to 1. [numbering] is what
  /// `numberingOf` said of the whole title.
  bool canTell(
    Tracker tracker,
    WatchEvent event,
    MultimediaItem item,
    Episode? episode, {
    required double progress,
    required EpisodeNumbering numbering,
  }) {
    if (item.contentType == MultimediaContentType.livestream) return false;
    switch (tracker) {
      case Tracker.trakt:
        return (!_isHardlyBegun(event, progress) ||
                _mayBeOnAtTrakt(item, episode)) &&
            _isNumbered(item, episode) &&
            TraktClient.canName(_titleOf(item, episode));
      case Tracker.simkl:
        final title = _titleOf(item, episode, simklId: _ownSimklId(item));
        return switch (event) {
          // It has no list of films that somebody is watching.
          WatchEvent.started => !title.isFilm && SimklClient.canName(title),
          WatchEvent.watched =>
            _isNumbered(item, episode) &&
                title.isPlayable &&
                SimklClient.canName(title),
          WatchEvent.paused || WatchEvent.stopped => false,
        };
      case Tracker.myAnimeList || Tracker.aniList:
        final number = listNumberOf(item, episode);
        final hasNumber = number == null || number > 0;
        return switch (event) {
              WatchEvent.started => true,
              WatchEvent.watched => hasNumber,
              WatchEvent.paused || WatchEvent.stopped => false,
            } &&
            (hasOwnId(item, tracker.storedName)
                ? _numberIn(item.syncData, tracker) != null
                : numbering.lookedUpFit && TitleIds.canLookUp(item));
    }
  }

  /// When the lookup that [tracker] needs for [item] may be tried again, or null
  /// when it needs none, or may have it now.
  DateTime? lookupWait(Tracker tracker, MultimediaItem item) =>
      _isList(tracker) &&
          !hasOwnId(item, tracker.storedName) &&
          _ids.known(item) == null
      ? _ids.pace.next
      : null;

  /// Tells [tracker] of [event], with the play at [progress], from 0 to 1. What
  /// is told later than it was says when that was, by [at].
  ///
  /// True once it knows, also when it knew before, or when its list says more
  /// already. False when nothing went out: it has no such title, as Simkl was
  /// asked and knows no id of the list's for it, or there is nothing it should
  /// hear of this. Throws [TitleLookupFailed] when Simkl gave no answer
  /// to that, else what the client or the session throws. When somebody has
  /// signed in or out since this was called, nothing goes out, and that is
  /// [TrackerRefused].
  Future<bool> tell(
    Tracker tracker,
    WatchEvent event,
    MultimediaItem item,
    Episode? episode, {
    required double progress,
    required EpisodeNumbering numbering,
    DateTime? at,
  }) {
    final session = _session(tracker);
    final signIn = session.signIn;
    final madeAt = at ?? clock.now();
    final start = tracker == Tracker.trakt && event == WatchEvent.started
        ? _asked = _Start(
            TrackerReport.subjectOf(item, episode),
            at: madeAt,
            signIn: signIn,
          )
        : null;
    return _inTurn(
      tracker,
      () => _noting(start, () async {
        final pace = paceOf(tracker);
        _expectNoQuiet(pace);
        await _expectSomebody(tracker);
        try {
          // Before the lookup of a title, which would be for nothing.
          _expectSignIn(session, signIn);
          final told = await switch (tracker) {
            Tracker.trakt => _tellTrakt(
              signIn,
              event,
              item,
              episode,
              progress,
              numbering: numbering,
              madeAt: madeAt,
            ),
            Tracker.simkl => _tellSimkl(
              signIn,
              event,
              item,
              episode,
              numbering: numbering,
            ),
            Tracker.myAnimeList || Tracker.aniList => _tellList(
              tracker,
              signIn,
              event,
              item,
              episode,
              lookedUpFit: numbering.lookedUpFit,
            ),
          };
          if (told) pace.answered();
          return told;
        } on TrackerAlreadyThere {
          pace.answered();
          return true;
        } on TrackerFailure catch (why) {
          // Another sign-in says nothing of the service.
          final isOver = why is TrackerRefused && session.signIn != signIn;
          if (!isOver) _failed(tracker, why);
          rethrow;
        }
      }),
    );
  }

  /// Runs [tell], and notes what became of [start], which it is to tell of, before
  /// the next one has its turn. One that failed takes no other's place: Trakt
  /// still shows the play from before as on.
  Future<bool> _noting(_Start? start, Future<bool> Function() tell) async {
    if (start == null) return tell();
    try {
      final told = await tell();
      start.isTold = true;
      _on = start;
      return told;
    } finally {
      start.isTold ??= false;
    }
  }

  /// [tracker] failed over [why]. What it says while it wants quiet is about
  /// that.
  void _failed(Tracker tracker, TrackerFailure why) {
    final pace = paceOf(tracker);
    if (pace.isQuiet) return;
    pace.failed(why);
    // Lookups are Simkl's too.
    if (tracker == Tracker.simkl && why is TrackerRateLimited) {
      _ids.pace.failed(why);
    }
  }

  // -- Whose a sign-in is ------------------------------------------------------

  /// When [tracker] may be asked whose the sign-in there is, or null for now: not
  /// before a report that waits would be sent, nor right after a question that got
  /// no answer.
  DateTime? ownerWait(Tracker tracker) {
    final own = _ownerPaces[tracker]!.next;
    final service = paceOf(tracker).next;
    if (own == null || service == null) return own ?? service;
    return own.isAfter(service) ? own : service;
  }

  /// Whether [tracker] may be asked that now, for what waits.
  bool mayLearnOwner(Tracker tracker) =>
      !isOwnerUnclear(tracker) && ownerWait(tracker) == null;

  /// Whether [tracker] has answered, and nobody could tell from that whose the
  /// sign-in is. It isn't asked again then before the next round.
  bool isOwnerUnclear(Tracker tracker) =>
      _unclear[tracker] == _session(tracker).signIn;

  /// Has [tracker]'s session learn whose sign-in it is, with [claim] as there,
  /// unless that is known, nobody is signed in, or it may not be asked now
  /// ([ownerWait], [isOwnerUnclear]). [anew], for a new sign-in and in the round,
  /// only a service that wants quiet isn't asked: what failed before may be over.
  ///
  /// It waits for no turn, and never throws. What came of it is the session's to
  /// say.
  Future<void> learnOwner(
    Tracker tracker, {
    required Future<bool> Function(String owner) claim,
    bool anew = false,
  }) async {
    final session = _session(tracker);
    final isSomebody = switch (session.account) {
      TrackerAccount.connected || TrackerAccount.stuck => true,
      _ => false,
    };
    if (!isSomebody || session.owner != null) return;
    if (anew ? paceOf(tracker).isQuiet : !mayLearnOwner(tracker)) return;
    _unclear.remove(tracker);
    final at = session.signIn;
    final pace = _ownerPaces[tracker]!;
    try {
      await session.learnOwner((access) {
        // A renewal may have come first, and a 429 with it.
        _expectNoQuiet(paceOf(tracker));
        return _accountIdAt(tracker, access);
      }, claim: claim);
      pace.answered();
    } on TrackerFailure catch (why) {
      if (session.signIn != at) return;
      switch (why) {
        case TrackerRateLimited():
          _failed(tracker, why);
        case TrackerOffline() ||
            TrackerBlocked() ||
            TrackerWrongApp() ||
            TrackerEnded():
          pace.failed(why);
        // It is there and says nothing of use. A refusal is one of those: each has
        // cost a renewal, and nobody renews over and over for this alone.
        case TrackerUnreadable() ||
            TrackerNotFound() ||
            TrackerAlreadyThere() ||
            TrackerRefused():
          _unclear[tracker] = at;
      }
    } on Object catch (error) {
      talker.warning(
        '${tracker.title}: whose the sign-in is could not be learned '
        '(${error.runtimeType})',
      );
      _unclear[tracker] = at;
    }
  }

  Future<String> _accountIdAt(Tracker tracker, TrackerAccess access) =>
      switch (tracker) {
        Tracker.trakt => _trakt().accountId(token: access.token),
        Tracker.simkl => _simkl().accountId(access: access.simkl),
        Tracker.myAnimeList => _mal().accountId(token: access.token),
        Tracker.aniList => _aniList().accountId(token: access.token),
      };

  // -- Telling -----------------------------------------------------------------

  /// The plays Trakt holds paused, in its order.
  ///
  /// It waits for no turn, as somebody waits for it before their film starts, and
  /// for the answer until [cancelToken] is cancelled. It throws what the client
  /// and the session throw. Only a 429 counts for what is still to be told: a
  /// look that got no answer puts no report off.
  Future<List<TraktPlaybackItem>> pausedPlays(CancelToken cancelToken) async {
    final pace = paceOf(Tracker.trakt);
    _expectNoQuiet(pace);
    try {
      return await _session(Tracker.trakt).call(
        (access) =>
            _trakt().playback(token: access.token, cancelToken: cancelToken),
        cancelToken: cancelToken,
      );
    } on TrackerRateLimited catch (why) {
      pace.failed(why);
      rethrow;
    }
  }

  /// The ids of [item] by the services' stored names, for one that is no tracker.
  /// Nobody has to be signed in for it. Throws [TitleLookupFailed].
  Future<Map<String, String>> lookedUpIds(MultimediaItem item) =>
      _lookedUp(item);

  Future<bool> _tellTrakt(
    int at,
    WatchEvent event,
    MultimediaItem item,
    Episode? episode,
    double progress, {
    required EpisodeNumbering numbering,
    required DateTime madeAt,
  }) async {
    final subject = TrackerReport.subjectOf(item, episode);
    final isHardlyBegun = _isHardlyBegun(event, progress);
    if (isHardlyBegun && !_mayEndAtTrakt(at, event, subject, madeAt)) {
      return false;
    }
    final isLeftAtOnce = isHardlyBegun && event == WatchEvent.stopped;
    final (play, place) = switch (event) {
      WatchEvent.started => (TraktPlay.start, progress),
      WatchEvent.paused => (TraktPlay.pause, max(progress, _traktsLeast)),
      WatchEvent.stopped
          when progress >= _traktsPlay && progress < kCompletedFraction =>
        (TraktPlay.pause, progress),
      WatchEvent.stopped => (TraktPlay.stop, max(progress, _traktsLeast)),
      WatchEvent.watched => (TraktPlay.stop, 1.0),
    };
    var isSent = true;
    await _sendAsTraktCounts(at, item, episode, numbering.overall, (
      title,
      access,
    ) async {
      // The start would have taken such a place away. So it never got there, or
      // somebody has watched on elsewhere since: the end would cost them that.
      isSent = !isLeftAtOnce || !(await _placesOf(title, access)).any(_isReal);
      if (!isSent) return;
      await _trakt().scrobble(
        play,
        title,
        progress: place,
        token: access.token,
      );
      _toldAt[Tracker.trakt] = clock.now();
      // Whoever has only paused may go on.
      if (isLeftAtOnce) await _forgetPlace(title, access);
    });
    if (!isSent) return false;
    if (event == WatchEvent.stopped || event == WatchEvent.watched) {
      if (_on case final on? when on.isOf(subject, at, until: madeAt)) {
        _on = null;
      }
    }
    return true;
  }

  /// Whether [event] ends or pauses a play so early that it is no place to go on
  /// from.
  static bool _isHardlyBegun(WatchEvent event, double progress) =>
      progress < _traktsLeast &&
      (event == WatchEvent.paused || event == WatchEvent.stopped);

  /// Whether Trakt shows a play of [item] and its [episode] as on, or may do so in
  /// a moment, for whoever is signed in there now.
  bool _mayBeOnAtTrakt(MultimediaItem item, Episode? episode) {
    final subject = TrackerReport.subjectOf(item, episode);
    final signIn = _session(Tracker.trakt).signIn;
    final asked = _asked;
    return (_on?.isOf(subject, signIn) ?? false) ||
        asked != null && asked.isTold == null && asked.isOf(subject, signIn);
  }

  /// Whether there may be something to end or to pause at Trakt, under the sign-in
  /// [at], of the play of [subject] that was left at [leftAt] when it had hardly
  /// begun. There isn't when its start never got there, or when another one has
  /// taken its place, which this would end. After a later start that failed only
  /// an end goes out: a pause would take the place of an end that still waits.
  ///
  /// Of an end that waited over a launch nobody knows here. It goes on, and stops at
  /// a place that its start would have taken away.
  bool _mayEndAtTrakt(
    int at,
    WatchEvent event,
    String subject,
    DateTime leftAt,
  ) {
    final on = _on;
    final asked = _asked;
    if (on != null && on.signIn == at) {
      return on.isOf(subject, at, until: leftAt) &&
          (event == WatchEvent.stopped || asked?.isTold != false);
    }
    final hasFailed =
        asked != null &&
        asked.isTold == false &&
        asked.isOf(subject, at, until: leftAt);
    return event == WatchEvent.stopped && !hasFailed;
  }

  /// Takes away the place that Trakt has made of the end of a play that was hardly
  /// begun: its start has removed the one from before, so [title] has no other.
  ///
  /// One that stays does no harm, as the player offers none that early. So it
  /// isn't tried again, and the end counts as told.
  Future<void> _forgetPlace(TrackerTitle title, TrackerAccess access) async {
    try {
      await _breathe(Tracker.trakt);
      final places = await _placesOf(title, access);
      if (places.isEmpty || places.any(_isReal)) return;
      await _trakt().removePlayback(
        places.first.playbackId,
        token: access.token,
      );
    } on TrackerFailure catch (why) {
      // The client has logged its kind.
      if (why is TrackerRateLimited) paceOf(Tracker.trakt).failed(why);
    }
  }

  /// The places Trakt has for [title], in its order.
  Future<List<TraktPlaybackItem>> _placesOf(
    TrackerTitle title,
    TrackerAccess access,
  ) async => [
    for (final place in await _trakt().playback(token: access.token))
      if (_isPlaceOf(place, title)) place,
  ];

  /// Whether [place] is one to go on from, and not what the end of a play that had
  /// hardly begun leaves.
  static bool _isReal(TraktPlaybackItem place) =>
      place.progress > _traktsLeast * 100;

  static bool _isPlaceOf(TraktPlaybackItem place, TrackerTitle title) {
    if ((place.kind == TraktPlaybackKind.movie) != title.isFilm) return false;
    if (!title.isFilm &&
        (place.season != title.season || place.episode != title.episode)) {
      return false;
    }
    return title.tmdbId != null && place.tmdbId != null
        ? place.tmdbId == title.tmdbId
        : title.imdbId != null && place.imdbId == title.imdbId;
  }

  /// Runs [send] in Trakt's session, with [item] and [episode] as Trakt knows
  /// them.
  ///
  /// Trakt goes by TMDB, which has some series as one season that others split:
  /// told of an episode it doesn't know, it is asked once more, by [overall] in
  /// season 1. Which of the two it was holds for the season while the app runs.
  Future<void> _sendAsTraktCounts(
    int at,
    MultimediaItem item,
    Episode? episode,
    int? overall,
    Future<void> Function(TrackerTitle title, TrackerAccess access) send,
  ) async {
    Future<void> tell(TrackerTitle title) =>
        _send(Tracker.trakt, at, (access) => send(title, access));

    final own = _titleOf(item, episode);
    if (overall == null) return tell(own);
    final counted = _titleOf(item, episode, season: 1, number: overall);
    final season = (item.imdbId ?? item.tmdbId, own.season!);
    final isCounted = _inOneSeason.contains(season);
    try {
      return await tell(isCounted ? counted : own);
    } on TrackerNotFound {
      await tell(isCounted ? own : counted);
    }
    isCounted ? _inOneSeason.remove(season) : _inOneSeason.add(season);
  }

  Future<bool> _tellSimkl(
    int at,
    WatchEvent event,
    MultimediaItem item,
    Episode? episode, {
    required EpisodeNumbering numbering,
  }) async {
    final numbers = _simklNumbersOf(item, episode, numbering);
    if (event == WatchEvent.watched && numbers != SimklNumbers.own) {
      // The series by the id its numbers belong to. What a lookup finds may be
      // its first season alone.
      final byImdb = numbers == SimklNumbers.tvdb && item.imdbId != null;
      final title = TrackerTitle.series(
        imdbId: byImdb ? item.imdbId : null,
        tmdbId: byImdb ? null : item.tmdbId,
        season: episode?.season,
        episode: episode?.episode,
      );
      await _send(
        Tracker.simkl,
        at,
        (access) =>
            _simkl().markWatched(title, numbers: numbers, access: access.simkl),
      );
      return true;
    }
    var id = _ownSimklId(item);
    // An anime has a title there for each season, and a lookup finds the first's:
    // somebody who has finished it would be watching it again. The mark puts the
    // right one on the list. So nothing is said of a later season until it is known
    // that this is no anime, nor of a later episode of TMDB's, which has several of
    // those seasons as one.
    final isLaterStart =
        event == WatchEvent.started &&
        id == null &&
        episode != null &&
        (numbering.byTmdb
            ? episode.season != 1 || episode.episode != 1
            : episode.season > 1 && !numbering.lookedUpFit);
    if (id == null && (_ids.known(item) != null || _ids.pace.next == null)) {
      try {
        final ids = await _lookedUp(item);
        if (isLaterStart && _anime.any(ids.containsKey)) return false;
        id = ids[Tracker.simkl.storedName];
      } on TitleLookupFailed {
        if (isLaterStart) return false;
        // Its other ids name it too.
      }
      _expectNoQuiet(paceOf(Tracker.simkl));
    } else if (isLaterStart) {
      return false;
    }
    final title = _titleOf(
      item,
      episode,
      simklId: id,
      // Season 0 is the specials there. Where the source names no season, it is
      // the first.
      season: (episode?.season ?? 0) < 1 && numbering.lookedUpFit ? 1 : null,
    );
    await _send(
      Tracker.simkl,
      at,
      (access) => switch (event) {
        WatchEvent.started => _simkl().startWatching(
          title,
          access: access.simkl,
        ),
        _ => _simkl().markWatched(title, access: access.simkl),
      },
    );
    return true;
  }

  /// The services that know anime alone: a title that has an id there is one.
  static final Set<String> _anime = {
    Tracker.myAnimeList.storedName,
    Tracker.aniList.storedName,
  };

  /// Whose numbers Simkl is told of [episode].
  ///
  /// A title that brings its own id there has the numbers of that title. The
  /// others are TMDB's, or, from the second season on, taken for TheTVDB's: in
  /// the first the two and Simkl agree.
  static SimklNumbers _simklNumbersOf(
    MultimediaItem item,
    Episode? episode,
    EpisodeNumbering numbering,
  ) {
    if (episode == null ||
        item.contentType == MultimediaContentType.movie ||
        _ownSimklId(item) != null) {
      return SimklNumbers.own;
    }
    if (numbering.byTmdb && item.tmdbId != null) return SimklNumbers.tmdb;
    return episode.season > 1 &&
            !numbering.lookedUpFit &&
            (item.imdbId ?? item.tmdbId) != null
        ? SimklNumbers.tvdb
        : SimklNumbers.own;
  }

  Future<bool> _tellList(
    Tracker tracker,
    int at,
    WatchEvent event,
    MultimediaItem item,
    Episode? episode, {
    required bool lookedUpFit,
  }) async {
    final own = hasOwnId(item, tracker.storedName);
    final id = _numberIn(
      withLookedUpIds(
        item.syncData,
        own ? const {} : await _lookedUp(item),
        lookedUpFit: lookedUpFit,
      ),
      tracker,
    );
    if (id == null) return false;
    final number = listNumberOf(item, episode);
    // One call for both: what is written follows from what was read, and
    // somebody else may sign in between the two.
    await _send(tracker, at, (access) async {
      final entry = await _readEntry(tracker, id, access);
      final change = event == WatchEvent.started
          ? entry.afterStarting(number, ownId: own)
          : entry.afterWatching(number);
      if (change != null) await _writeEntry(tracker, id, change, access);
    });
    return true;
  }

  Future<AnimeListEntry> _readEntry(
    Tracker tracker,
    int id,
    TrackerAccess access,
  ) => tracker == Tracker.aniList
      ? _aniList().entry(id, token: access.token)
      : _mal().entry(id, token: access.token);

  Future<void> _writeEntry(
    Tracker tracker,
    int id,
    ListChange change,
    TrackerAccess access,
  ) => tracker == Tracker.aniList
      ? _aniList().write(id, change, token: access.token)
      : _mal().write(id, change, token: access.token);

  /// The ids Simkl knows for [item]. When Simkl asks for quiet over it, that
  /// holds for all it is asked.
  Future<Map<String, String>> _lookedUp(MultimediaItem item) async {
    try {
      return await _ids.of(item);
    } on TitleLookupFailed catch (failed) {
      if (failed.why is TrackerRateLimited) {
        paceOf(Tracker.simkl).failed(failed.why);
      }
      rethrow;
    }
  }

  /// Asks in the old app's name, which needs nobody, and when Simkl doesn't take
  /// that, for now or for good, in the name of whoever is signed in there.
  Future<SimklIds?> _lookUp(TrackerTitle title) async {
    try {
      return await _simkl().lookUp(title);
    } on TrackerFailure catch (why) {
      if (why is! TrackerRefused && why is! TrackerWrongApp) rethrow;
      final session = _session(Tracker.simkl);
      if (session.account != TrackerAccount.connected) rethrow;
      // Simkl takes only the new app's sign-ins there. The old app's isn't tried:
      // a refusal would end a sign-in that is good for all the rest.
      final answer = await session.call<({SimklIds? ids})?>(
        (access) async => access.old
            ? null
            : (ids: await _simkl().lookUp(title, access: access.simkl)),
      );
      if (answer == null) rethrow;
      return answer.ids;
    }
  }

  /// Waits until [tracker] takes the next thing it is told.
  Future<void> _breathe(Tracker tracker) async {
    final last = _toldAt[tracker];
    if (last == null) return;
    final left = _breath - clock.now().difference(last);
    // Never longer than one, should the device's clock have been put back.
    if (left > Duration.zero) {
      await Future<void>.delayed(left < _breath ? left : _breath);
    }
  }

  /// Runs [send] in [tracker]'s session, under the sign-in with the number [at]
  /// and no other. Trakt and Simkl have had a breath since the last time.
  Future<void> _send(
    Tracker tracker,
    int at,
    Future<void> Function(TrackerAccess access) send,
  ) async {
    final session = _session(tracker);
    await _breathe(tracker);
    // The session takes the sign-in of the moment, so nothing may come between.
    _expectSignIn(session, at);
    var isTaken = false;
    try {
      await session.call((access) async {
        await send(access);
        isTaken = true;
      });
    } on TrackerRefused {
      // Somebody signed in or out over the answer, and the service has it.
      if (!isTaken) rethrow;
    } finally {
      if (!_isList(tracker)) _toldAt[tracker] = clock.now();
    }
  }

  static void _expectSignIn(TrackerSession session, int at) {
    if (session.signIn != at) throw const TrackerRefused();
  }

  /// Runs [tell] once everything [tracker] was to be told before it is over.
  Future<T> _inTurn<T>(Tracker tracker, Future<T> Function() tell) async {
    final before = _turns[tracker];
    final over = Completer<void>();
    _turns[tracker] = over.future;
    if (before != null) await before;
    try {
      return await tell();
    } finally {
      over.complete();
    }
  }

  /// Goes on only for a service somebody is signed in at. One that isn't known
  /// yet is looked for first, and somebody may have signed out while this waited
  /// for its turn.
  ///
  /// It comes before the lookup of a title's ids, which needs no sign-in: Simkl
  /// would learn from it what somebody watches who uses none of the services.
  Future<void> _expectSomebody(Tracker tracker) async {
    final session = _session(tracker);
    final account = session.account == TrackerAccount.unknown
        ? await session.look()
        : session.account;
    switch (account) {
      case TrackerAccount.connected || TrackerAccount.stuck:
        return;
      case TrackerAccount.notConnected:
        throw const TrackerRefused();
      case TrackerAccount.ended:
        throw const TrackerEnded();
      case TrackerAccount.unknown:
        throw const TrackerOffline();
    }
  }

  static void _expectNoQuiet(TrackerPace pace) {
    if (pace.isQuiet) throw TrackerRateLimited(retryAfter: pace.quietLeft);
  }

  static bool _isList(Tracker tracker) =>
      tracker == Tracker.myAnimeList || tracker == Tracker.aniList;

  static String? _ownSimklId(MultimediaItem item) =>
      item.syncData?[Tracker.simkl.storedName];

  static int? _numberIn(Map<String, String>? ids, Tracker tracker) =>
      int.tryParse(ids?[tracker.storedName] ?? '');

  /// Whether a service that goes by season and number can find [episode]: many
  /// sources give neither, and both are 0 then. A film has nothing to find by
  /// them, though its source may list it as one episode.
  static bool _isNumbered(MultimediaItem item, Episode? episode) =>
      item.contentType == MultimediaContentType.movie ||
      episode != null && (episode.season > 0 || episode.episode > 0);

  /// [item] and [episode] as a client takes them, with [season] and [number] in
  /// place of the episode's own.
  static TrackerTitle _titleOf(
    MultimediaItem item,
    Episode? episode, {
    String? simklId,
    int? season,
    int? number,
  }) => item.contentType == MultimediaContentType.movie
      ? TrackerTitle.film(
          imdbId: item.imdbId,
          tmdbId: item.tmdbId,
          simklId: simklId,
        )
      : TrackerTitle.series(
          imdbId: item.imdbId,
          tmdbId: item.tmdbId,
          simklId: simklId,
          season: season ?? episode?.season,
          episode: number ?? episode?.episode,
        );
}

/// A start that Trakt was to be told of: of what, and when.
final class _Start {
  _Start(this.subject, {required this.at, required this.signIn});

  /// As a report has it.
  final String subject;
  final DateTime at;

  /// The number of the sign-in it was told under.
  final int signIn;

  /// Whether Trakt has it, or null while it is on its way.
  bool? isTold;

  /// Whether it is one of [subject], told under the sign-in with the number [at],
  /// and none later than [until].
  bool isOf(String subject, int at, {DateTime? until}) =>
      this.subject == subject &&
      signIn == at &&
      (until == null || !this.at.isAfter(until));
}
