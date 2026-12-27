/// Where the viewer is in what plays: looked up as a session begins, stored and
/// told to the trackers as it goes on.
library;

import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks;

import '../../../core/models/tmdb_details.dart';
import '../../../core/storage/history_repository.dart'
    show historyRepositoryProvider;
import '../../library/library.dart' show watchHistoryProvider;
import '../domain/playback_progress.dart';
import '../domain/playback_tracker.dart';
import '../domain/stream_resolver.dart' show ProviderReader;
import 'resume_lookup.dart';

/// The longest thing that can be a clip in the title's place
/// ([PlaybackHistory.isStandIn]).
const Duration _kLongestStandIn = Duration(minutes: 5);

/// How far apart two ends of the same file may be told.
const Duration _kSameEnd = Duration(seconds: 5);

/// One player's history: a session for each thing it plays, a film once and
/// each episode, with the recorder and the tracker made for it.
class PlaybackHistory {
  PlaybackHistory({
    required ProviderReader read,
    required MultimediaItem item,
    required bool moreEpisodes,
    Iterable<Duration> Function()? credits,
  }) : _read = read,
       _item = item,
       _moreEpisodes = moreEpisodes,
       _credits = credits ?? _unknown;

  static Iterable<Duration> _unknown() => const [];

  final ProviderReader _read;
  final MultimediaItem _item;
  final bool _moreEpisodes;

  /// Where the closing credits of what plays start, as far as anybody knows by
  /// now: that is looked up while it plays, and can come late.
  final Iterable<Duration> Function() _credits;

  PlaybackProgressRecorder? _recorder;
  PlaybackTracker? _tracker;

  /// Whether a session has begun. Before it, a report describes nothing.
  bool get hasSession => _recorder != null;

  /// Identifies this media session. Stamped onto every sample so a value that
  /// still describes the previous media cannot be written against this one.
  int get token => _token;
  int _token = 0;

  /// What the store or a tracker knew when the session began.
  ResumePoint? initialResume;

  /// How much of the title another device saw, while that is all that is known
  /// of where this session picks up ([findShare]).
  double? get share => _share?.share;
  ResumePoint? _share;

  /// Whether the source that opens is to be sent to [share]. Not one that has
  /// played without it: it goes on where it was.
  bool get goesToShare => _share != null && _shortAt == null;

  /// Where playback should pick up: the last position actually observed, or
  /// the stored resume point until the first sample lands.
  ///
  /// Survives failover: the engine's own position is gone by the time a retry
  /// runs.
  ///
  /// The title's. A file beside it, out of the same torrent, has one of its own
  /// ([placeIn]).
  Duration resumePosition = Duration.zero;

  /// How long the title is: what the source before this one had, once that had
  /// settled, or what was stored with the place this session picks up from.
  /// Zero while nobody knows.
  Duration get titleLength => _titleLength;
  Duration _titleLength = Duration.zero;

  /// How long its page says it is. Zero where it doesn't.
  Duration _saidLength = Duration.zero;

  /// Whether something [length] long is a clip in the title's place, such as a
  /// host's half a minute that says the file was removed.
  ///
  /// Where the viewer is in it says nothing about the title, and its end is not
  /// the title's. Only what is short is taken for one: a cut version is the
  /// title still, and the first length an engine gives can be an estimate.
  ///
  /// With no length to compare with, a title that another device has left at a
  /// [share] is taken to be longer than that: resumed in a clip, it would be
  /// watched to its end within a minute. So is one that [mayGoElsewhere], to a
  /// place that the session doesn't know of.
  bool isStandIn(Duration length, {bool mayGoElsewhere = false}) {
    if (length <= Duration.zero || length >= _kLongestStandIn) return false;
    final title = _titleLength > Duration.zero ? _titleLength : _saidLength;
    return title == Duration.zero
        ? _share != null || mayGoElsewhere
        : length < title * kSameTitleFraction;
  }

  /// Where a link has ended last, short of its length or without one.
  ({String? url, Duration at, Duration length})? _endedAt;

  /// Whether that was the link that plays, at [position].
  bool hasEndedAt(Duration position) => switch (_endedAt) {
    (:final url, :final at, length: _) =>
      url == lastStreamUrl && (position - at).abs() <= _kSameEnd,
    null => false,
  };

  /// How long it said it was then, zero when it hasn't.
  Duration get endedLength => _endedAt?.length ?? Duration.zero;

  /// It ends at [position] now, [length] long by its own word. Says whether it has
  /// ended there before.
  bool endsAgainAt(Duration position, {Duration length = Duration.zero}) {
    final again = hasEndedAt(position);
    _endedAt = (url: lastStreamUrl, at: position, length: length);
    return again;
  }

  /// Whether what has ended at [position], and never said how long it is, is over
  /// there and hasn't broken off: about as much of it has come as the title is
  /// long. Where nobody knows that, the same link ends there a second time.
  ///
  /// [played] is whether it has shown a picture since it was opened last.
  bool isOverAt(Duration position, {required bool played}) {
    final again = endsAgainAt(position);
    final title = _titleLength > Duration.zero ? _titleLength : _saidLength;
    if (title > Duration.zero && !_isBesideTitle) {
      return played && position >= title * kSameTitleFraction;
    }
    return position >= _kLongestStandIn && again;
  }

  /// Where the viewer is in each file beside the title that they picked out of
  /// its torrent, by its address.
  final Map<String, Duration> _filePlaces = {};

  /// The viewer picked the file at [url] out of a torrent, and it isn't the
  /// title: an extra, or another film. It plays from its start and has a place of
  /// its own from then on. However long it is, nothing of it is stored or told to
  /// the trackers, and the title's place stays where it was.
  void filePicked(String url) {
    _filePlaces[url] = Duration.zero;
    // For the trackers the title waits meanwhile.
    _tracker?.onPaused();
  }

  /// Whether what plays is such a file.
  bool get _isBesideTitle => _filePlaces.containsKey(lastStreamUrl);

  /// Where the source at [url] goes on.
  Duration placeIn(String? url) => isLiveLink(url)
      ? Duration.zero
      : (url == lastStreamUrl ? _shortAt : null) ??
            _filePlaces[url] ??
            resumePosition;

  /// The links that their engine calls live. The others of the title keep the
  /// place: such a word can be wrong, as of a film whose playlist lacks its
  /// end.
  final Set<String> _liveLinks = {};

  /// Whether the engine has called the link that opens live, also where another
  /// one has played since.
  bool get opensLive => isLiveLink(lastStreamUrl);

  /// Whether the engine has called the link at [url] live.
  bool isLiveLink(String? url) => _liveLinks.contains(url);

  /// The source at [from] has the address [to] from now on.
  void linkMoved({required String from, required String to}) {
    if (isLiveLink(from)) _liveLinks.add(to);
  }

  /// What plays goes on from [url], the new address of the same file. It is no
  /// other link and no other open: all that is known of it stands.
  void goesOnFrom(String url) {
    if (_endedAt case (url: final old, :final at, :final length)
        when old == lastStreamUrl) {
      _endedAt = (url: url, at: at, length: length);
    }
    lastStreamUrl = url;
  }

  /// Where the title stood when the link that plays was opened first in this
  /// session, and how long it was. Null until one has been.
  ResumePoint? _before;

  /// The session picks up from [point], or from the start without one.
  void resumeFrom(ResumePoint? point) {
    _share = point?.share == null ? null : point;
    initialResume = _share == null ? point : null;
    resumePosition = point?.position ?? Duration.zero;
    _titleLength = point?.total ?? Duration.zero;
    final isFinished = point?.isFinished ?? false;
    _recorder?.resumesFinished(isFinished ? resumePosition : null);
    _tracker?.resumesFinished(isFinished);
  }

  /// The title is [length] long: the session picks up from [share] of that. Null
  /// when nothing that long is picked up there.
  Duration? findShare(Duration length) {
    final point = isStandIn(length) ? null : _share?.within(length);
    if (point != null) resumeFrom(point);
    return point?.position;
  }

  /// The viewer went somewhere else before the place was reached.
  void dropShare() => _share = initialResume = null;

  /// The next open goes on from [position], a place in something [length] long.
  ///
  /// Of a file beside the title that is its own place, and never the title's.
  void goOnFrom(Duration position, {required Duration length}) {
    if (_fallsShort(position, length)) return;
    if (_isBesideTitle) {
      _filePlaces[lastStreamUrl!] = position;
    } else if (!isStandIn(length)) {
      resumePosition = position;
    }
  }

  /// The place that the source playing was to go on from, while it hasn't come
  /// there: some films can only start at their beginning, wherever they are
  /// opened. Until this one has passed the place by itself, or the viewer has
  /// sought, where it stands is no place to keep. The one before stays, in the
  /// store, for the next source, and with the trackers.
  Duration? _ahead;

  /// Where the source playing is meanwhile. Only a reopen of itself goes on
  /// there, so that nothing moves under the viewer.
  Duration? _shortAt;

  /// Whether the source playing began nearer to its start than to that place.
  bool get beganAnew => _beganAnew;
  bool _beganAnew = false;

  /// The source playing shows its first picture, at [position].
  void beginsAt(Duration position) {
    final place = _ahead ?? placeIn(lastStreamUrl);
    if (position < place) _ahead = place;
    _beganAnew = position < place ~/ 2;
  }

  /// The viewer has sought: the place is where they go.
  void sought() => _share = _ahead = _shortAt = null;

  bool _fallsShort(Duration position, Duration length) {
    // A share of the title that the source wasn't sent to is such a place too,
    // once there is a length to tell which.
    if (_share != null && !_isBesideTitle) {
      _ahead = findShare(length);
      if (_ahead == null) {
        _shortAt = position;
        return true;
      }
    }
    if (_ahead case final place? when position < place) {
      _shortAt = position;
      return true;
    }
    _ahead = _shortAt = null;
    return false;
  }

  /// The last position/duration pair observed while playback was actually
  /// running. Teardown writes this rather than asking the engine, which may
  /// have let go of the film by then — see playback_progress.dart.
  ///
  /// Scoped to one attempt: a sample left over from the previous source would
  /// answer for the wrong media. Where to resume outlives the attempt and is
  /// kept in [resumePosition].
  ProgressSample? get sample => _sample;
  ProgressSample? _sample;
  set sample(ProgressSample? value) {
    _sample = value;
    _heading = null;
  }

  /// Where playback goes on from while nothing plays: a seek's target, on the
  /// way there or paused. Stored in place of [sample], for that is where the
  /// viewer wanted to be. The trackers never hear of it: it wasn't watched.
  ProgressSample? _heading;

  /// Nothing plays, and [position] of something [length] long is where it would
  /// go on. A target near the end changes nothing: the title isn't finished by
  /// it, and the place before it stays.
  void headsFor(Duration position, {required Duration length}) {
    if (position == placeIn(lastStreamUrl) ||
        _isBesideTitle ||
        isStandIn(length) ||
        _fallsShort(position, length)) {
      return;
    }
    final place = ProgressSample(
      position: position,
      duration: length,
      token: _token,
    );
    if (place.isWritable && !place.isComplete) _heading = place;
  }

  /// What plays broke where the viewer went: the place to store is the last one
  /// that played.
  void forgetHeading() => _heading = null;

  /// The last position observed, used to tell real playback from a stuck state
  /// enum.
  Duration lastSeenPosition = Duration.zero;

  /// The address of the link that plays, as the list has it: what the
  /// resolver's saved-source lookup matches on. Not the proxied one.
  String? lastStreamUrl;

  /// Which file of the torrent at [lastStreamUrl] it is.
  int? _lastFile;

  /// A livestream has no position worth sampling, so it is written to history
  /// once per session rather than on every tick. Once more when a film turns
  /// into one ([turnedLive]).
  bool _recordedLivestream = false;

  /// What has played in this player, by the address the resume point is looked
  /// up with. Its place is this device's from then on, also where the store has
  /// none: a finished title starts over.
  final Set<String> _played = {};
  String _videoUrl = '';

  /// Whether what is looked up with [videoUrl] has played in this player.
  bool hasPlayed(String videoUrl) => _played.contains(videoUrl);

  /// What the viewer chose of the title's tracks before this player was opened,
  /// here or on another device of theirs. Null where they chose nothing, and where
  /// it can't be read: the settings decide then.
  ChosenTracks? get chosenTracks {
    try {
      return _read(historyRepositoryProvider).tracksOf(_item.url);
    } on Object catch (e) {
      if (kDebugMode) debugPrint('chosen tracks not read: $e');
      return null;
    }
  }

  /// What was chosen since the title was stored last. The first time it is watched
  /// it has no row before that, and nothing to keep a choice on.
  ChosenTracks? _choseSinceStored;

  /// The viewer has chosen [tracks]: the title has them the next time. In a file
  /// beside it they say nothing of the title ([filePicked]).
  void choseTracks(ChosenTracks tracks) {
    if (_isBesideTitle) return;
    final before = _choseSinceStored;
    _choseSinceStored = (
      audio: tracks.audio ?? before?.audio,
      subtitle: tracks.subtitle ?? before?.subtitle,
    );
    _keep(tracks);
  }

  /// The title is about to be stored, and has a row from then on.
  void _isStored() {
    if (_choseSinceStored case final tracks?) _keep(tracks);
    _choseSinceStored = null;
  }

  void _keep(ChosenTracks tracks) =>
      _read(watchHistoryProvider.notifier).keepTracks(_item.url, tracks);

  /// Where a session of [episode] picks up. A lookup that fails doesn't fail
  /// playback: that starts at this device's place, or from the top.
  ///
  /// With [passesSeen] it starts over where only its last minutes are left: who
  /// comes to an episode from the one before watches it again.
  ResumeLookup lookupResume({
    required Episode? episode,
    required String videoUrl,
    bool passesSeen = false,
  }) {
    ResumePoint? begins(ResumePoint? point) =>
        passesSeen && (point?.isSeen ?? false) ? null : point;
    ResumePoint? here;
    ResumePoint? failed(Object e) {
      if (kDebugMode) debugPrint('resume lookup failed: $e');
      return here;
    }

    try {
      here = begins(
        resumePointFor(
          read: _read,
          item: _item,
          episode: episode,
          videoUrl: videoUrl,
        ),
      );
    } on Object catch (e) {
      failed(e);
    }
    // Asked now: the answer can come once this session itself has played.
    final sharesCount = !hasPlayed(videoUrl);
    return ResumeLookup(
      here: here,
      answer:
          resolveResumePoint(
            read: _read,
            item: _item,
            episode: episode,
            videoUrl: videoUrl,
          ).then(
            (point) =>
                point?.share != null && !sharesCount ? null : begins(point),
            onError: failed,
          ),
    );
  }

  /// What plays from here on is [episode], or the film.
  void beginSession({required Episode? episode, required String videoUrl}) {
    _token++;
    _videoUrl = videoUrl;
    _ahead = _shortAt = null;
    _recordedLivestream = false;
    _titleLength = Duration.zero;
    _before = null;
    _endedAt = null;
    // Retry opens the same links again, and what their engine said of them
    // stands. Another episode has links of its own.
    if (lastStreamUrl == null) _liveLinks.clear();
    _filePlaces.clear();
    final recorder = _recorder = PlaybackProgressRecorder(
      read: _read,
      item: _item,
      episode: episode,
      videoUrl: videoUrl,
      token: _token,
    );
    // Not what a series says of itself: a special is shorter than its episodes.
    _saidLength = Duration(
      minutes: recorder.isSeries || episode != null
          ? episode?.runtime ?? 0
          : _item.duration ??
                switch (_item) {
                  TmdbDetails(:final runtime) => runtime,
                  _ => 0,
                },
    );
    // One tracker for the whole screen, deliberately: failing over to another
    // source is still the same episode, so the watched latch must survive it.
    _tracker = PlaybackTracker(
      read: _read,
      item: _item,
      episode: episode,
      videoUrl: videoUrl,
      token: _token,
      moreEpisodes: _moreEpisodes,
    );
  }

  /// What played plays again: the viewing before is over, and this is one of
  /// its own. How long the title is stays known.
  void beginAgain({required Episode? episode, required String videoUrl}) {
    finish();
    final length = _titleLength;
    beginSession(episode: episode, videoUrl: videoUrl);
    _titleLength = length;
  }

  /// What plays is live, and until now it was taken for a film. There is no
  /// place in it, and what was taken for one goes, neither written nor told. The
  /// place from before it stays the title's.
  void turnedLive() {
    sample = null;
    initialResume = null;
    _ahead = _shortAt = null;
    resumePosition = _before?.position ?? Duration.zero;
    _tracker?.forget();
    _recordedLivestream = false;
  }

  /// The engine calls the link that plays live. Not what is only taken for live
  /// because its title was so another day: whoever is told so says it again.
  void saidLive() {
    if (lastStreamUrl case final url?) _liveLinks.add(url);
  }

  /// What plays is a film after all, and has places.
  void turnedFilm() => _liveLinks.remove(lastStreamUrl);

  /// Hears of [said], a report of something that plays, and answers whether it
  /// was taken as a place: then it is stored (every five per cent) and the
  /// trackers know.
  ///
  /// [counts] is false for a report that says no place the viewer has watched.
  /// A clip in the title's place ([isStandIn]) has none either, nor has a file
  /// beside the title.
  /// [saidLive] is whether the engine calls it live.
  bool recordRunning(
    ProgressSample said, {
    required bool counts,
    bool saidLive = false,
  }) {
    // record() refuses a livestream because there is no position to store,
    // but Continue Watching still needs the row: the card deletes its entry
    // on tap and relies on playback putting it back.
    //
    // Gated on the content type and the engine's word rather than on what the
    // source looks like, which is also live for a film served over rtsp:// -
    // that still wants ordinary progress.
    if (!_recordedLivestream &&
        (saidLive || _item.contentType == MultimediaContentType.livestream)) {
      _recordedLivestream = true;
      _recorder?.recordLivestream(
        saidLive: saidLive,
        lastStreamUrl: lastStreamUrl,
        keeps: _before,
      );
      _isStored();
    }

    if (!said.isWritable || !counts) return false;
    goOnFrom(said.position, length: said.duration);
    if (_isBesideTitle ||
        isStandIn(said.duration) ||
        _fallsShort(said.position, said.duration)) {
      return false;
    }
    _played.add(_videoUrl);
    sample = said;
    if (_recorder?.record(said, lastStreamUrl: lastStreamUrl) ?? false) {
      _isStored();
    }
    _tracker?.onPlaying(said);
    return true;
  }

  /// Pausing is the user's own save point, so flush past the rate limit.
  void paused() {
    flush();
    _tracker?.onPaused();
  }

  /// The link at [url] opens now, and out of a torrent the [file] with that
  /// number. Answers whether it is another one than the one before.
  ///
  /// Another one has a length of its own, which the tracker has to learn
  /// ([PlaybackTracker.sourceChanged]); a reopen of the same one keeps what is
  /// known.
  bool opens(String url, {int? file}) {
    final another = url != lastStreamUrl || file != _lastFile;
    _lastFile = file;
    if (another) {
      _titleLength = _tracker?.settledLength ?? _titleLength;
      _tracker?.sourceChanged();
    }
    lastStreamUrl = url;
    if (another) _ahead = _shortAt = null;
    // Also for the first link of a session that is the last one of the session
    // before, as after Retry.
    if (another || _before == null) {
      _before = ResumePoint(position: resumePosition, total: _titleLength);
    }
    _beganAnew = false;
    return another;
  }

  /// Where playback goes on, or else the last known-good sample.
  ///
  /// A target in the closing credits is no such place, as one near the end isn't
  /// ([headsFor]): the title isn't seen by it, and the place before it stays.
  ProgressSample? get _place => switch (_heading) {
    final to? when !to.isSeen(_credits()) => to,
    _ => sample,
  };

  /// Writes [_place], bypassing the rate limit.
  void flush() => _write(_place);

  void _write(ProgressSample? place) {
    if (place == null) return;
    final isStored = _recorder?.record(
      place,
      lastStreamUrl: lastStreamUrl,
      force: true,
    );
    if (isStored ?? false) _isStored();
  }

  /// The session ends: its last place is written, which can be minutes past the
  /// last one, and the trackers get its single terminal event. Both while the
  /// recorder and the tracker still describe what played.
  ///
  /// Whoever leaves once the closing credits have begun has seen it, as whoever
  /// comes to its end ([isSeenAt]). It is judged here alone, and not while it
  /// plays: a viewer who looks at the credits and goes back hasn't. Nor has one
  /// who only dragged there, so both the place and what the trackers heard last
  /// have to be past that line.
  ///
  /// Who leaves before the credits can come back for the last minutes, so the
  /// place stays what it is. In known credits there is nothing to come back for,
  /// nor for a viewer who [goesOn] to another episode: the next time it starts
  /// over.
  void finish({bool goesOn = false}) {
    final seen = _seen;
    // The store is told a place that says so by itself: the library, the title's
    // page and other devices go by that.
    final isOver = seen != null && (goesOn || seen.isIn(_credits()));
    _write(isOver ? seen.onceSeen : _place);
    _tracker?.finish(seen: seen != null);
  }

  /// The last place, if whoever leaves now has seen the title. It can have been
  /// played by a source that has let go of it since: one that failed, or the one
  /// before the one that opens.
  ProgressSample? get _seen {
    final credits = _credits();
    final played = _tracker?.seenWith(credits);
    if (played == null || _isBesideTitle) return null;
    // All that says where it would go on. Of a way back to the very start
    // [_heading] knows nothing.
    final goesOn = [_heading?.position, _sample?.position, resumePosition];
    return goesOn.nonNulls.every(
          (at) => isSeenAt(at, duration: played.duration, credits: credits),
        )
        ? _sample ?? played
        : null;
  }

  /// The last this player writes: as [finish], and nothing the engine reports
  /// after it, while the route leaves, is stored. A second call does nothing.
  void end() {
    finish();
    _recorder?.close();
  }
}
