/// The recovery policy: what to do when playback fails, and when (spec 2,
/// *What happens next*).
///
/// Pure. It reads the time from `package:clock`, so a test moves it, and it
/// owns no timers. The screen tells it facts (a resolve's candidates, a probe,
/// an open, a picture, progress) and events (a failure with the sign that
/// noticed it, a check's answer, connectivity, the app's visibility, and the
/// time it asked to be woken at). It answers each event with one
/// [RecoveryStep], and [RecoveryPolicy.nextDue] says when it next wants
/// [RecoveryPolicy.due].
///
/// Where a reopen starts is not its business: the screen knows where playback
/// is going (`pendingSeekTarget ?? last played position`, spec 2, *The
/// reopen*). Only the way over a part of the film that its server doesn't have
/// is ([ReopenSource.pastHole]).
library;

import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show FailureKind;

import 'playback_recovery.dart'
    show firstReachableIndex, kStallRecoverWhileReadingAfter, nextFailoverIndex;
import 'source_check.dart';
import 'stream_resolver.dart' show ProbeOutcome;

/// How a failure was noticed (spec 2, *Detection*).
enum FailureSign {
  /// The engine said error.
  engineError,

  /// The engine said ended more than 2 s short of the length, or with no
  /// length.
  falseEnd,

  /// The stall ladder's recover rung.
  stalled,

  /// The first-frame verdict gave the attempt up.
  neverStarted,

  /// The check while opening found the source unreachable, before its first
  /// picture.
  unreachableWhileOpening,

  /// Nobody takes a connection where the source is, while the device's line
  /// works. It has shown no picture yet.
  nobodyThere,

  /// DRM, no playable address, a torrent that could not be prepared: today's
  /// rules, a failover with no check.
  unplayable,
}

/// What an engine's own word for a failure means for the source. A film that is
/// broken, or that nothing here can decode or unlock, is the same film on the
/// next try. So is one that its server only sends from its start, at any other
/// place: whether it begins anew is the session's to say.
FailureSign failureSignOf(FailureKind kind) => switch (kind) {
  FailureKind.source ||
  FailureKind.wholeFileOnly ||
  FailureKind.tls ||
  FailureKind.decoder ||
  FailureKind.drm ||
  FailureKind.unsupported => FailureSign.unplayable,
  FailureKind.network ||
  FailureKind.expired ||
  FailureKind.unknown => FailureSign.engineError,
};

/// What the screen shows over the picture while recovery is under way.
enum RecoveryLabel { none, reconnecting, waitingForNetwork }

/// Where recovery is.
enum RecoveryPhase {
  /// Nothing is wrong, or a reopen recovery asked for is opening.
  watching,

  /// The failed source's check is out.
  checking,

  /// No answer, or no network: waiting, and checking on a schedule.
  waiting,

  /// A reopen, a failover or a busy server's next check is due at a time.
  scheduled,

  /// Recovery gave up: the failed screen, until a reset or a new resolve.
  gaveUp,
}

/// Why recovery gave up.
enum GiveUpCause { noSourceLeft, sessionCap }

/// One candidate, as recovery sees it.
@immutable
class RecoveryCandidate {
  const RecoveryCandidate({required this.authority, this.checkable = true});

  /// `Uri.authority`, host and port: the "host" of the network-or-host rule.
  /// Two ports are two hosts.
  final String authority;

  /// False for torrents and local files, which no check can reach.
  final bool checkable;
}

/// What the screen does next.
sealed class RecoveryStep {
  const RecoveryStep();
}

/// Nothing now; [RecoveryPolicy.nextDue] says when to ask again.
final class Carry extends RecoveryStep {
  const Carry();
}

/// Check [source]'s server, and report with [RecoveryPolicy.checked].
final class RunCheck extends RecoveryStep {
  const RunCheck(this.source);

  final int source;
}

/// Open [source] again, at the screen's target or at [pastHole], with the
/// start-up view kept down. [keepPicture] is false when it never showed one.
final class ReopenSource extends RecoveryStep {
  const ReopenSource(
    this.source, {
    required this.live,
    required this.keepPicture,
    this.pastHole,
    this.isFar = false,
  });

  final int source;

  /// The place in the film behind a part that its server doesn't have. The
  /// screen's target stays what it was until something has played there.
  final Duration? pastHole;

  /// Whether that is so far on that the viewer has to hear why.
  final bool isFar;

  /// A live reconnect, which opens at the live start.
  final bool live;

  final bool keepPicture;
}

/// Open [source] instead, with the start-up view naming it (spec 2, *Decisions
/// taken* 6). [detail] is why the last one was given up, as the caller put it
/// to [RecoveryPolicy.failed]. [revert] when it goes back to the source a trial
/// pick interrupted.
final class FailOverTo extends RecoveryStep {
  const FailOverTo(this.source, {required this.detail, this.revert = false});

  final int source;
  final Object detail;
  final bool revert;
}

/// Wait over the picture, saying [label]. A dead source is parked meanwhile
/// (the screen's business).
final class WaitHere extends RecoveryStep {
  const WaitHere(this.label);

  final RecoveryLabel label;
}

/// What is left of the film, which is [length] long, is gone from its server: it
/// ends here, as one that has played to its end. One that is [cutShort] has not:
/// much of it is missing, and nobody has seen that.
final class EndHere extends RecoveryStep {
  const EndHere(this.length, {this.cutShort = false});

  final Duration length;
  final bool cutShort;
}

/// Give up: the failed screen, with [detail], the caller's own again. It still
/// offers Retry.
final class GiveUp extends RecoveryStep {
  const GiveUp(this.cause, {required this.detail});

  final GiveUpCause cause;
  final Object detail;
}

/// The spec's numbers (section 2), in one place.
@immutable
class RecoveryLimits {
  const RecoveryLimits({
    this.backoff = const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
    ],
    this.refusedChecks = const <Duration>[
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 15),
      Duration(seconds: 20),
    ],
    this.goneCheck = const Duration(seconds: 2),
    this.busyFor = const Duration(seconds: 60),
    this.turnedAwayRest = const Duration(seconds: 5),
    this.liveReconnects = 5,
    this.liveReconnectDelay = const Duration(seconds: 2),
    this.healthyPlayback = const Duration(seconds: 30),
    this.healthyStepCap = const Duration(seconds: 2),
    this.sessionReopens = 20,
    this.fastChecks = const Duration(seconds: 2),
    this.fastChecksFor = const Duration(minutes: 5),
    this.slowChecks = const Duration(seconds: 10),
    this.hostDownAfter = const Duration(seconds: 30),
    this.witnessEvery = const Duration(seconds: 10),
    this.witnessesInARow = 3,
    this.retryAfterCap = const Duration(seconds: 30),
    this.neverPlayedWait = const Duration(seconds: 30),
    this.unseenReopens = 2,
    this.silence = const Duration(seconds: 20),
    this.leap = const Duration(seconds: 12),
    this.leapsInARow = 3,
    this.holeAsks = const <Duration>[
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 15),
    ],
    this.lastLeap = const Duration(seconds: 72),
    this.sameHole = const Duration(seconds: 3),
    this.jumpLands = const Duration(seconds: 5),
    this.jumpTries = 2,
    this.offlineChecks = const Duration(seconds: 10),
    this.engineTries = const Duration(seconds: 60),
    this.engineTriesTorrent = const Duration(minutes: 3),
    this.engineLastWord = const Duration(seconds: 30),
  });

  /// "Reopen the same source, 1, 2, 4 and 8 s apart. Then fail over." A busy
  /// server is asked again on it too, and then every 8 s, for [busyFor].
  final List<Duration> backoff;

  /// How long a server may be busy with what has played, the engine's own asking
  /// included.
  final Duration busyFor;

  /// How long a server is left alone that has refused a source or was busy with
  /// it, before that has its last turn.
  final Duration turnedAwayRest;

  /// After how long a film that has played is asked for again whose server refuses
  /// it with a 403: some count what one asks of them, as each jump does, and let
  /// nobody in for up to a minute once it was too much.
  final List<Duration> refusedChecks;

  /// After how long what has played is asked for once more whose server says that
  /// it isn't there, or that nobody may have it.
  final Duration goneCheck;

  /// "Today's 5 reconnects, 2 s apart".
  final int liveReconnects;
  final Duration liveReconnectDelay;

  /// "the attempt budget resets after 30 s of healthy playback".
  final Duration healthyPlayback;

  /// The most one report of progress adds to healthy playback: a stall, a
  /// pause or a clock jump between two reports counts no more than this.
  final Duration healthyStepCap;

  /// "A session cap of 20 reopens".
  final int sessionReopens;

  /// "Check again every 2 s for five minutes, then every 10 s."
  final Duration fastChecks;
  final Duration fastChecksFor;
  final Duration slowChecks;

  /// "The same for 30 s, while another source's host answers: fail over."
  final Duration hostDownAfter;

  /// How often another host is checked during a wait. One that has no film for us
  /// isn't asked again before the others: after it comes the next.
  final Duration witnessEvery;

  /// How many of them are asked one after the other as the wait begins.
  final int witnessesInARow;

  /// The longest `Retry-After` honoured; a longer one fails over at once (the
  /// plan's decision 7).
  final Duration retryAfterCap;

  /// How long a source that never played waits on what looks like our
  /// network (the plan's decision 6).
  final Duration neverPlayedWait;

  /// How often the only source left is opened again that failed before its first
  /// picture, on the schedule of [backoff].
  final int unseenReopens;

  /// After how long an attempt that has shown nothing, and of which no server
  /// said why, was no bad moment any more.
  final Duration silence;

  /// How far behind a part that its server refuses the film goes on, and once
  /// more as far each time that this is refused too: parts are up to 10 or 12 s
  /// long, and hardly an engine says where one ends.
  final Duration leap;

  /// How many leaps there may be without [healthyPlayback] in between: a server
  /// that refuses everything is no walk through the film.
  final int leapsInARow;

  /// After how long the film is asked for again at the place where it stopped,
  /// once those are used up and nothing else has it: a server can be late with
  /// its parts.
  final List<Duration> holeAsks;

  /// How far behind that place the film goes on instead of being given up, once
  /// all of that was in vain: a playlist can lack a whole minute.
  final Duration lastLeap;

  /// How near to each other two failures are the same part's.
  final Duration sameHole;

  /// How long a film has to play after a jump for what fails then to have nothing
  /// to do with that any more.
  final Duration jumpLands;

  /// How often a source is opened again where a jump went that its engine calls
  /// broken there: it may only have lost its way in it.
  final int jumpTries;

  /// How often a wait checks while the device says it is offline, in case a
  /// connectivity event is missed (the plan's decision 9).
  final Duration offlineChecks;

  /// How long an engine tries a broken connection again while its picture
  /// stands still, and how long with a torrent. Then it gives the source up.
  final Duration engineTries;
  final Duration engineTriesTorrent;

  /// How much later than that its last word counts as lost.
  final Duration engineLastWord;
}

/// Decides what recovery does, one step at a time.
class RecoveryPolicy {
  RecoveryPolicy({
    this.limits = const RecoveryLimits(),
    bool Function()? resuming,
    bool Function()? hasLastResort,
  }) : _resuming = resuming ?? _no,
       _hasLastResort = hasLastResort ?? _no;

  static bool _no() => false;

  final RecoveryLimits limits;

  /// Whether a reopen picks playback up past its start: a failover then walks
  /// sources whose servers ignore byte ranges after the rest.
  final bool Function() _resuming;

  /// Whether the caller has a way of its own to play something once no source
  /// is left.
  final bool Function() _hasLastResort;

  // The resolve: each candidate's host, what the race found, the sources that
  // showed a picture, the ones that failed for good, and the failover walk.
  List<RecoveryCandidate> _candidates = const <RecoveryCandidate>[];
  final Map<int, ProbeOutcome> _probes = <int, ProbeOutcome>{};
  final Set<int> _played = <int>{};
  final Set<int> _failed = <int>{};
  final Set<int> _tried = <int>{};

  /// Same-source reopens and busy checks since the last healthy stretch.
  int _retries = 0;
  int _liveReconnects = 0;

  /// How often a server that refused the film has been asked again since then,
  /// and how long one was busy.
  int _refusals = 0;
  int _busyAsks = 0;
  Duration _busySince = Duration.zero;

  /// The part of the film that its server refuses, as long as the film hasn't
  /// played on: where the film stands before it, how long the film is, and how
  /// many leaps over it there were. And the leaps since the last healthy
  /// stretch, over whichever part.
  ({Duration at, Duration length, int leaps})? _hole;
  int _leaps = 0;

  /// How often the film was asked for again at its old place after them.
  int _holeAsks = 0;

  /// The viewer's last jump in the source playing, as long as the film hasn't
  /// played on after it: how much it has by now, and how often that has failed.
  ({Duration played, int failures})? _jump;

  /// Whether the engine's word for the failure can be about the way there and not
  /// about the film.
  bool _mayBeTheJump = false;

  /// Reopens and failovers recovery has asked for, toward the session cap.
  int _reopens = 0;

  /// How long a film is that has ended for good far from there, while the other
  /// sources are tried for the rest of it.
  Duration? _endsShortOf;

  /// The sources that a server refused or was busy with, and until when it is
  /// left alone. That may be over by the time no other source is left: then each
  /// of them has one more turn.
  final Map<int, DateTime> _turnedAway = <int, DateTime>{};

  /// Those that have had it, and the one that has it now, until its picture.
  final Set<int> _hadLastTurn = <int>{};
  int? _lastTurnOf;

  /// Those that opened once more because their server gave our check the film
  /// right after it had refused the engine ([_letIn]).
  final Set<int> _wereLetIn = <int>{};

  /// The source a trial pick interrupted, until the pick has played healthily.
  int? _revertTo;

  bool _online = true;
  bool _visible = true;

  // What the engine playing said of itself: that it tries the source again
  // ([engineTries]), how long the picture has stood still since without its
  // last word, and what the wait under it found out of the server.
  bool _engineTries = false;
  bool _engineTriesQuietly = false;
  bool _engineIsRefused = false;

  /// How long the picture had stood still under that as it gave up on this
  /// attempt.
  Duration _engineTried = Duration.zero;
  bool _engineOverdue = false;
  Duration _engineLimit = Duration.zero;
  Duration _engineStood = Duration.zero;

  /// How long it had stood when the film last came in.
  Duration _engineGotAt = Duration.zero;
  DateTime? _engineLookedAt;
  int? _engineSeeks;
  bool _engineWaitedFor = true;
  _Recovery? _heldBefore;

  // The attempt.
  int _current = -1;
  bool _live = false;
  DateTime? _openedAt;
  bool _attemptPictured = false;
  bool _failureHandled = false;
  Duration _healthy = Duration.zero;
  DateTime? _lastMoveAt;

  /// Whether the engine gave the attempt up for something that may be over in a
  /// moment ([engineFailed]).
  bool _mayPass = false;

  /// Whether its server's answer to the engine was a 403.
  bool _isRefused = false;

  /// Whether it did so at [_hole], and the film goes on behind that once the
  /// server has answered: no new link would help.
  bool get leapsNext => _leapsNext;
  bool _leapsNext = false;

  /// Whether the leaps are used up, and nothing else has the film: before it is
  /// asked for again at the place where it stopped, a new link may bring it.
  bool get leapsInVain =>
      _leapsNext &&
      _holeAsks == 0 &&
      _played.contains(_current) &&
      !_hasOtherWay &&
      switch (_hole) {
        // Where nothing of the film is left behind the next one it ends.
        final hole? =>
          hole.leaps >= limits.leapsInARow &&
              (hole.length <= Duration.zero ||
                  hole.at + limits.leap * (hole.leaps + 1) < hole.length),
        null => false,
      };

  RecoveryPhase _phase = RecoveryPhase.watching;
  _Recovery? _recovery;

  RecoveryPhase get phase => _phase;

  /// Whether what plays has yet to prove itself: if it fails, the source before
  /// it is opened again.
  bool get onTrial => _revertTo != null;

  /// The source that it goes back to then.
  int? get trialOf => _revertTo;

  /// Whether the failure at hand has met a server or a network that was away.
  bool get waited => _recovery?.waited ?? false;

  /// Whether the attempt has played for a real stretch, and not only shown a
  /// picture or two.
  bool get playsWell => _healthy >= limits.healthyPlayback;

  /// Whether the engine is trying the source again by itself. A picture that
  /// stalls meanwhile waits over itself, checked on as any other, with no park
  /// or same-source reopen. The hold ends as the picture moves, with the
  /// engine's last word ([engineGaveUp]) or, once that is overdue
  /// ([engineStands]), without it.
  bool get engineHolds => _engineTries;

  /// Whether a picture that stands still under the hold is to say so at once.
  /// Not while the engine changes its decoder, which is soon done and has
  /// nothing to do with the connection.
  bool get holdShows => engineHolds && !_engineTriesQuietly;

  /// Whether the engine asks a server that has refused it, until that lets it in
  /// ([engineIsLetIn]): also while the picture moves on what is loaded. Such a
  /// server counts what is asked of it, so nobody else asks it anything meanwhile.
  bool get engineIsRefused => engineHolds && _engineIsRefused;

  /// The source the last attempt opened.
  int get current => _current;

  /// Reopens and failovers recovery has asked for since the last reset.
  int get reopens => _reopens;

  bool hasPlayed(int source) => _played.contains(source);

  bool isFailed(int source) => _failed.contains(source);

  /// Whether the device has no network and the source needs one. True without a
  /// failure too: a film plays on from its buffer, and the engine may try again
  /// by itself for as long as this lasts.
  bool get offline => !_online && _checkable(_current);

  /// What the screen says over the picture: "Waiting for network…" while the
  /// device is offline, "Reconnecting…" while a source that played recovers,
  /// and nothing for one that never played - the start-up view says that.
  RecoveryLabel get label {
    if (_recovery == null) return RecoveryLabel.none;
    if (offline) return RecoveryLabel.waitingForNetwork;
    return _played.contains(_current)
        ? RecoveryLabel.reconnecting
        : RecoveryLabel.none;
  }

  /// When [due] next has something to do, or null when nothing is scheduled.
  /// A check still out is never due again until it answers.
  DateTime? get nextDue {
    final recovery = _recovery;
    if (recovery == null || recovery.heldWhileHidden || !_visible) return null;
    if (_engineRests) return null;
    var soonest = recovery.scheduledAt;
    DateTime? sooner(DateTime? a, DateTime? b) =>
        a == null ? b : (b == null || a.isBefore(b) ? a : b);
    if (_phase == RecoveryPhase.waiting) {
      if (!recovery.inFlight.containsKey(_current)) {
        soonest = sooner(soonest, recovery.nextCheckAt);
      }
      final witness = _online ? _witness() : null;
      if (witness != null && !recovery.inFlight.containsKey(witness)) {
        soonest = sooner(soonest, recovery.nextWitnessAt);
      }
    }
    return soonest;
  }

  /// A new resolve: everything learned about the last one goes.
  void candidatesChanged(List<RecoveryCandidate> candidates) {
    _candidates = List<RecoveryCandidate>.unmodifiable(candidates);
    _probes.clear();
    _played.clear();
    _failed.clear();
    _current = -1;
    reset();
  }

  /// The same sources at new addresses, in the same rows: some links ran out
  /// and were asked for again. What was found about the old addresses goes, and
  /// [probed] says again what still holds. All the rest stays: it was learned
  /// about the source, or it is what the viewer has sat through.
  ///
  /// Of the [untried] ones nothing but the old address was no good. They have
  /// their turn again.
  void addressesChanged(
    List<RecoveryCandidate> candidates, {
    Set<int> untried = const {},
  }) {
    _candidates = List<RecoveryCandidate>.unmodifiable(candidates);
    _probes.clear();
    _failed.removeAll(untried);
    _tried.removeAll(untried);
    _hadLastTurn.removeAll(untried);
    _wereLetIn.removeAll(untried);
  }

  /// What the race's probe found for [source].
  void probed(int source, ProbeOutcome outcome) => _probes[source] = outcome;

  /// An attempt began on [source]. [revertTo] is the source a trial pick
  /// interrupted. An open ends any recovery: the step that asked for it has
  /// been acted on, or the viewer chose something else.
  void opened({required int source, required bool live, int? revertTo}) {
    if (source != _lastTurnOf) _lastTurnOf = null;
    if (source != _current) {
      // Another source gets the whole schedule: the budgets are a source's.
      _retries = 0;
      _refusals = 0;
      _busyAsks = 0;
      _busySince = Duration.zero;
      _holeAsks = 0;
      _liveReconnects = 0;
      _hole = null;
      _leaps = 0;
      _jump = null;
    }
    _current = source;
    _live = live;
    _engineTries = _engineOverdue = false;
    _engineTried = Duration.zero;
    _heldBefore = null;
    _tried.add(source);
    if (revertTo != null) _revertTo = revertTo;
    _openedAt = clock.now();
    _attemptPictured = false;
    _failureHandled = false;
    _healthy = Duration.zero;
    _lastMoveAt = null;
    _mayPass = _isRefused = _leapsNext = _mayBeTheJump = false;
    _endRecovery();
  }

  /// The viewer goes to another place in the film. That is an act of theirs like
  /// a pick: however many jumps have failed before, this one gets all the tries
  /// there are.
  void jumped() => _jump = (played: Duration.zero, failures: 0);

  /// What plays turned out to be [live], or to be a film after all.
  void turned({required bool live}) => _live = live;

  /// The attempt showed its first picture: its source has played, for every
  /// decision from here (row 7 asks it of the source, not the attempt).
  void pictured() {
    if (_current < 0) return;
    _lastTurnOf = null;
    _attemptPictured = true;
    _played.add(_current);
  }

  /// The position advanced.
  void moved() {
    final now = clock.now();
    final last = _lastMoveAt;
    _lastMoveAt = now;
    // What moves is the loaded film: the server may refuse the rest as before.
    _engineTries = engineIsRefused;
    _engineOverdue = false;
    _engineTried = _engineStood = _engineGotAt = Duration.zero;
    final recovery = _recovery;
    if (recovery != null) {
      // The engine rode a stall out by itself: nothing to reopen, and the
      // attempt can fail again. A wait that its hold put up ends with it. So
      // does one for the last turn of another source, once the viewer has gone
      // back in a film that had ended.
      if (recovery.sign == FailureSign.stalled ||
          recovery.held ||
          recovery.sign == FailureSign.falseEnd && recovery.isLastTurn) {
        _endRecovery();
        _failureHandled = false;
      }
      return;
    }
    if (last == null) return;
    var step = now.difference(last);
    if (step <= Duration.zero) return;
    if (step > limits.healthyStepCap) step = limits.healthyStepCap;
    _healthy += step;
    if (_jump case (:final played, :final failures)) {
      final since = played + step;
      _jump = since < limits.jumpLands
          ? (played: since, failures: failures)
          : null;
    }
    if (_healthy > limits.sameHole) {
      _hole = null;
      _holeAsks = 0;
    }
    if (_healthy < limits.healthyPlayback) return;
    // A real stretch of playback has earned the budgets back. Not the first
    // picture: a source that plays three seconds after every reopen would
    // otherwise refill them for ever and never fail over.
    _retries = 0;
    _refusals = 0;
    _busyAsks = 0;
    _busySince = Duration.zero;
    _liveReconnects = 0;
    _leaps = 0;
    _endsShortOf = null;
    _revertTo = null;
    _tried
      ..clear()
      ..add(_current);
    _hadLastTurn.clear();
    _wereLetIn.clear();
  }

  /// Retry, a new episode, a hand pick not on trial, a torrent file pick: the
  /// budgets, the walk and the session cap start again.
  void reset() {
    _retries = 0;
    _refusals = 0;
    _busyAsks = 0;
    _busySince = Duration.zero;
    _liveReconnects = 0;
    _hole = null;
    _leaps = _holeAsks = 0;
    _jump = null;
    _reopens = 0;
    _endsShortOf = null;
    _revertTo = null;
    _tried.clear();
    _turnedAway.clear();
    _hadLastTurn.clear();
    _wereLetIn.clear();
    _lastTurnOf = null;
    _failureHandled = false;
    _endRecovery();
  }

  /// The engine gives the attempt up for a reason of [kind], and for the answer
  /// of its server where [status] is one, or the caller does so because nothing
  /// comes. It is a fact and no more: [failed] says what comes next, unless the
  /// caller knows a way of its own.
  ///
  /// [film] is where a film stands that comes in parts, HLS or DASH, and how
  /// long it is, zero when the engine hasn't said so. One of its parts can be
  /// gone while the rest is there. Null for anything else.
  void engineFailed(
    FailureKind kind, {
    int? status,
    ({Duration at, Duration length})? film,
  }) {
    final refused = kGoneStatuses.contains(status);
    _mayBeTheJump = kind == FailureKind.source || kind == FailureKind.decoder;
    final opened = _openedAt;
    final silent =
        status == null &&
        !_attemptPictured &&
        opened != null &&
        clock.now().difference(opened) >= limits.silence;
    _mayPass = kind == FailureKind.network && !refused && !silent;
    _isRefused = status == 403;
    if (film == null) return;
    final known = _hole;
    final again =
        known != null && (film.at - known.at).abs() <= limits.sameHole;
    if (!refused) {
      // An engine that is opened in the middle of such a part may wait for it
      // and never say why.
      _leapsNext =
          silent && again && failureSignOf(kind) == FailureSign.engineError;
      return;
    }
    // A source that has yet to show a picture may be refused altogether. Only
    // the last one goes on over a part that is gone: a viewer who comes back to
    // the place before it would never get past it.
    if (!_played.contains(_current) &&
        (status != 404 ||
            film.at <= Duration.zero ||
            _next() != null ||
            _revertTo != null ||
            _hasLastResort())) {
      return;
    }
    // A 404 says it at once: an engine asks more than once before it gives up.
    // Any other refusal mostly means that the link has run out. A new link or
    // the next open heals that.
    _leapsNext = status == 404 || again;
    // An attempt that has shown nothing may not know the length.
    _hole = again
        ? (
            at: film.at > known.at ? film.at : known.at,
            length: film.length > Duration.zero ? film.length : known.length,
            leaps: known.leaps,
          )
        : (at: film.at, length: film.length, leaps: 0);
  }

  /// The attempt failed, noticed by [sign]; [detail] is what the viewer is
  /// told if it comes to a failover or the failed screen. Never read here,
  /// only handed back. With [networkChanged] it is the device's network that
  /// took the connection: a source whose server answers opens again at once,
  /// also one that hasn't played, and it costs none of its tries.
  RecoveryStep failed(
    FailureSign sign, {
    required Object detail,
    bool networkChanged = false,
  }) {
    if (sign == FailureSign.nobodyThere) return _nobodyThere(detail);
    if (_failureHandled || _phase == RecoveryPhase.gaveUp || _current < 0) {
      // One failure per attempt: a stall reported over an error already
      // handled.
      return const Carry();
    }
    _failureHandled = true;
    final recovery = _recovery = _Recovery(_signNow(sign), detail)
      ..held = engineHolds && sign == FailureSign.stalled
      ..waited = networkChanged
      ..knowsServerFrom(_heldBefore);
    _heldBefore = null;
    if (!_visible) {
      // Off screen nothing is checked or reopened (spec 2, *Background*).
      recovery.heldWhileHidden = true;
      _phase = RecoveryPhase.waiting;
      return const Carry();
    }
    return _classify(recovery);
  }

  /// Nobody is where the source is. What has never shown a picture is given up,
  /// with all else that would come from there, whatever recovery was at. What has
  /// played is waited for as ever: a server can be away for a while.
  RecoveryStep _nobodyThere(Object detail) {
    if (_current < 0 ||
        _phase == RecoveryPhase.gaveUp ||
        !_online ||
        !_visible ||
        _played.contains(_current)) {
      return const Carry();
    }
    final server = _candidates[_current].authority;
    for (final (index, candidate) in _candidates.indexed) {
      if (candidate.checkable &&
          candidate.authority == server &&
          !_played.contains(index)) {
        _failed.add(index);
      }
    }
    _failureHandled = true;
    // One that was turned away before may have its last turn after it.
    _recovery ??= _Recovery(FailureSign.nobodyThere, detail);
    return _failOver(detail);
  }

  /// What plays has ended at the same place of its file a second time, short of
  /// its [length]: there is no more of it. Where it [missesMuch] of the film, a
  /// source that can go on from there takes over, for the reason in [detail].
  /// Else the film is over.
  RecoveryStep endedAgain({
    required Duration length,
    required bool missesMuch,
    required Object detail,
  }) {
    _failureHandled = true;
    if (missesMuch) {
      _endsShortOf = length;
      // One that no check has reached is worth a try: that is wrong about slow
      // servers, and what is missing isn't here.
      if (_nextMayGoOn) return _failOver(detail);
      final recovery = _recovery ??= _Recovery(FailureSign.falseEnd, detail);
      final step = _lastTurn(recovery, except: _current);
      if (step != null) return step;
    }
    return _endHere(length, cutShort: missesMuch);
  }

  /// The film is over. The engine still has it: a viewer who goes back in it
  /// plays on, and what fails then is a new failure.
  RecoveryStep _endHere(Duration length, {bool cutShort = false}) {
    _endsShortOf = null;
    _endRecovery();
    _failureHandled = false;
    return EndHere(length, cutShort: cutShort);
  }

  /// What [sign] stands for, right after a jump in a source that has played: its
  /// first failure gives the budgets back, and one that says that the film is
  /// broken there is a bad moment, up to [RecoveryLimits.jumpTries] times.
  FailureSign _signNow(FailureSign sign) {
    final jump = _jump;
    if (jump == null || !_played.contains(_current)) return sign;
    if (jump.failures == 0) {
      _retries = _refusals = _reopens = _busyAsks = 0;
      _busySince = Duration.zero;
    }
    _jump = (played: Duration.zero, failures: jump.failures + 1);
    return sign == FailureSign.unplayable && _mayBeTheJump && _failsWithJump
        ? FailureSign.engineError
        : sign;
  }

  /// Whether what has just failed is a jump whose tries aren't used up. The
  /// source has played, and is no pick that turned out to be no good.
  bool get _failsWithJump => switch (_jump) {
    (played: _, :final failures) =>
      failures > 0 &&
          failures <= limits.jumpTries &&
          _played.contains(_current),
    null => false,
  };

  /// The engine has lost the source for a reason of [kind] and tries it again
  /// by itself, a [torrent] for longer: then it plays on or gives up, and until
  /// then nothing takes the source from it. Told again it is the same hold,
  /// which gets no longer by it.
  ///
  /// Before the attempt's first picture the first-frame watch waits for it.
  RecoveryStep engineTries(FailureKind kind, {required bool torrent}) {
    final recovery = _recovery;
    if (!_attemptPictured ||
        _engineOverdue ||
        _phase == RecoveryPhase.gaveUp ||
        (recovery != null && recovery.sign != FailureSign.stalled)) {
      return const Carry();
    }
    if (!_engineTries) {
      _engineTries = true;
      _engineStood = _engineGotAt = Duration.zero;
      _engineLookedAt = null;
      _engineWaitedFor = true;
    }
    _engineTriesQuietly = failureSignOf(kind) == FailureSign.unplayable;
    _engineIsRefused = kind == FailureKind.expired;
    // A refusal is an answer: the network is there, whatever its last word was.
    if (_engineIsRefused) _online = true;
    _engineLimit =
        (torrent ? limits.engineTriesTorrent : limits.engineTries) +
        limits.engineLastWord;
    if (recovery == null) return const Carry();
    // It speaks after the stall was noticed.
    recovery.held = true;
    if (!_asksUnderHold) return _holdWait(recovery);
    if (recovery.scheduled == null &&
        (recovery.nextCheckAt != null ||
            recovery.inFlight.containsKey(_current))) {
      return const Carry();
    }
    // The reopen that was planned would take the source from it.
    recovery
      ..scheduled = null
      ..scheduledAt = null;
    return _heldAnswer(recovery, clock.now());
  }

  /// A look at the picture that stands still under [engineHolds], every second.
  /// True once the engine's last word is overdue: the hold is over then, and
  /// the caller says how it goes on with [failed].
  ///
  /// The engine's own time starts again after a pause, a trip off the screen
  /// and a lost network, so this does too. It starts again with a seek, the
  /// [seeks] so far say so, and leaves out time in which nobody looked, as
  /// while a laptop slept. [waitedFor] is whether the film is meant to play.
  ///
  /// While the film is [arriving] the engine is on its way to the place, and is
  /// waited for from then on, up to [kStallRecoverWhileReadingAfter] in all.
  ///
  /// While it isn't, nobody asks the server either ([nextDue]): the pause can
  /// last all night. What the server left unsaid until then is forgotten, and
  /// the first question after it goes out at once.
  bool engineStands({
    required bool waitedFor,
    required int seeks,
    bool arriving = false,
  }) {
    _engineWaitedFor = waitedFor;
    if (_engineRests) {
      _recovery
        ?..noAnswerSince = null
        ..ourNetworkSince = null;
    }
    final now = clock.now();
    final last = _engineLookedAt;
    _engineLookedAt = now;
    final sought = seeks != _engineSeeks;
    _engineSeeks = seeks;
    if (!waitedFor || !_online || !_visible || sought) {
      _engineStood = _engineGotAt = Duration.zero;
      return false;
    }
    if (last != null && now.isAfter(last)) {
      final step = now.difference(last);
      _engineStood += step < limits.healthyStepCap
          ? step
          : limits.healthyStepCap;
    }
    if (arriving) _engineGotAt = _engineStood;
    if (_engineStood - _engineGotAt < _engineLimit &&
        _engineStood < kStallRecoverWhileReadingAfter) {
      return false;
    }
    _engineOverdue = true;
    engineGaveUp();
    return true;
  }

  /// Whether nobody waits for the engine that tries again: the viewer has
  /// paused.
  bool get _engineRests => _engineTries && !_engineWaitedFor;

  /// The engine has the source again and stands at its picture, paused. Nothing
  /// moves to say so ([moved]), and there is nothing left to wait for.
  void engineIsBack() {
    final recovery = _recovery;
    if (!_engineTries || recovery == null || !recovery.held) return;
    _engineTries = engineIsRefused;
    _endRecovery();
    _failureHandled = false;
  }

  /// The server that refused the engine lets it in again. It is watched as any
  /// other is under a hold, until the picture moves.
  RecoveryStep engineIsLetIn() {
    if (!engineIsRefused) return const Carry();
    _engineIsRefused = false;
    final recovery = _recovery;
    if (recovery == null || !recovery.held || !_checkable(_current)) {
      return const Carry();
    }
    return _heldAnswer(recovery, clock.now());
  }

  /// The engine tries no longer. The wait under its hold ends here, or
  /// [failed], which the caller says next, would take the engine's last word
  /// for a second failure of the same attempt. What the wait found out of the
  /// server still counts: 30 s of silence are not waited for twice.
  void engineGaveUp() {
    if (!_engineTries) return;
    _engineTries = false;
    _engineTried = _engineStood;
    final held = _recovery;
    if (held == null || !held.held) return;
    _heldBefore = held;
    _endRecovery();
    _failureHandled = false;
  }

  /// The caller has taken the source from the engine, whatever that still tried:
  /// nothing holds the reopen up any more. A wait goes on as recovery's own, with
  /// what it has found out.
  void engineLetGo() {
    if (!_engineTries) return;
    _engineTries = false;
    _engineTried = _engineStood;
    _recovery?.held = false;
  }

  /// Whether the server of what the engine holds is asked by us as well: one that
  /// a check can reach, and that has neither refused it nor said that it is busy.
  /// Such a one hears from the engine alone.
  bool get _asksUnderHold =>
      _checkable(_current) && !engineIsRefused && !(_recovery?.isBusy ?? false);

  /// The engine is at a source that isn't checked under its hold: wait over the
  /// picture, with nothing scheduled.
  RecoveryStep _holdWait(_Recovery recovery) {
    recovery
      ..held = true
      ..scheduled = null
      ..scheduledAt = null
      ..nextCheckAt = null
      ..nextWitnessAt = null;
    if (_phase == RecoveryPhase.waiting) return const Carry();
    _phase = RecoveryPhase.waiting;
    return const WaitHere(RecoveryLabel.reconnecting);
  }

  /// What a check said of [source], whoever sent it and whatever comes of it.
  void heard(int source, CheckResult result) {
    final isTurnedAway =
        result.kind == CheckClass.busy ||
        result.kind == CheckClass.gone &&
            result.status == 403 &&
            !result.isSiteCheck;
    if (!isTurnedAway) {
      _turnedAway.remove(source);
      return;
    }
    var rest = limits.turnedAwayRest;
    if (result.retryAfter case final asked? when asked > rest) rest = asked;
    _turnedAway[source] = clock.now().add(rest);
  }

  /// What the check of [source] found.
  RecoveryStep checked(int source, CheckResult result) {
    heard(source, result);
    final recovery = _recovery;
    final began = recovery?.inFlight.remove(source);
    if (recovery == null || began == null) return const Carry();
    final now = clock.now();
    if (source != _current) {
      return _witnessAnswered(recovery, source, result, now);
    }
    if (recovery.heldWhileHidden || !_visible) {
      // Answered after the app went away: checked again on its return.
      recovery.heldWhileHidden = true;
      return const Carry();
    }
    if (result.kind != CheckClass.network) {
      // An answer proves the network, whatever the last event said.
      _online = true;
    } else if (!_online) {
      recovery.nextCheckAt = now.add(limits.offlineChecks);
      return const Carry();
    }
    // It was sent before the engine heard the refusal, or for the network's sake.
    if (engineIsRefused) return _holdWait(recovery);
    switch (result.kind) {
      case CheckClass.answers:
        // The engine is at the source: a reopen would only ask it again. A
        // failover the answer means stands.
        if (engineHolds && (_played.contains(_current) || recovery.waited)) {
          return _heldAnswer(recovery, now);
        }
        return _answered(recovery, result);
      case CheckClass.network:
        // A network that wants a login shows such a certificate for every site,
        // so one that has played is waited for all the same.
        if (result.fault == NetworkFault.certificate &&
            !_played.contains(_current)) {
          return _failOver(recovery.detail);
        }
        return _noAnswer(recovery, began, now);
      case CheckClass.gone:
        // The engine asks it again by itself, and has heard it or soon will.
        if (leavesToEngine(result)) {
          _engineIsRefused = true;
          return _holdWait(recovery..held = true);
        }
        return _refused(recovery, result) ?? _failOver(recovery.detail);
      case CheckClass.busy:
        // The engine asks it again by itself, and as often as it likes: that
        // is no attempt of ours, and two at a time make it no less busy.
        if (engineHolds) {
          recovery
            ..isBusy = true
            ..waited = true;
          return _holdWait(recovery);
        }
        // The time its answer took counts too.
        _busySince += result.elapsed;
        return _busy(recovery, result.retryAfter);
    }
  }

  /// Whether [result], of a check under the engine's hold, says that the server
  /// refuses what has played: the engine is the one that asks it again.
  bool leavesToEngine(CheckResult result) =>
      engineHolds &&
      result.status == 403 &&
      !result.isSiteCheck &&
      _played.contains(_current);

  /// The device's network, as connectivity reports it.
  RecoveryStep connectivity({required bool online}) {
    if (online == _online) return const Carry();
    _online = online;
    final recovery = _recovery;
    if (recovery == null || recovery.heldWhileHidden || !_visible) {
      return const Carry();
    }
    if (!_checkable(_current)) return const Carry();
    if (!online) return _waitForNetwork(recovery);
    // "Check at once when connectivity changes."
    recovery.noAnswerSince = null;
    recovery.ourNetworkSince = null;
    if (engineIsRefused) return _holdWait(recovery);
    return _check(recovery, _current);
  }

  /// Whether the app is on screen. Picture-in-picture is on screen.
  RecoveryStep foreground({required bool visible}) {
    if (visible == _visible) return const Carry();
    _visible = visible;
    final recovery = _recovery;
    if (!visible || recovery == null) return const Carry();
    final held = recovery.heldWhileHidden;
    recovery.heldWhileHidden = false;
    // A step scheduled before the app went away - a back-off's reopen, a busy
    // server's next check - keeps its time and the attempt it counted: it
    // runs now if its time passed while away ("one runs as soon as it
    // returns"), and otherwise when it comes. A network gone meanwhile is
    // waited for, as it would have been on screen.
    if (!held &&
        recovery.scheduled != null &&
        (_online || !_checkable(_current))) {
      return due();
    }
    recovery
      ..scheduled = null
      ..scheduledAt = null;
    return _classify(recovery);
  }

  /// The screen's wake-up, at or after [nextDue].
  RecoveryStep due() {
    final recovery = _recovery;
    if (recovery == null || recovery.heldWhileHidden || !_visible) {
      return const Carry();
    }
    final now = clock.now();
    final at = recovery.scheduledAt;
    if (at != null && !now.isBefore(at)) {
      final step = recovery.scheduled!;
      final isLastTurn = recovery.isLastTurn;
      recovery
        ..scheduled = null
        ..scheduledAt = null;
      if (step is RunCheck) return _check(recovery, step.source);
      if (isLastTurn) {
        _takesLastTurn(switch (step) {
          FailOverTo(:final source) => source,
          _ => _current,
        });
      }
      return _issue(step, recovery.detail);
    }
    if (_phase != RecoveryPhase.waiting) return const Carry();
    final next = recovery.nextCheckAt;
    if (next != null && !now.isBefore(next)) {
      recovery.nextCheckAt = null;
      return _check(recovery, _current);
    }
    final witness = _online ? _witness() : null;
    final witnessAt = recovery.nextWitnessAt;
    if (witness != null && witnessAt != null && !now.isBefore(witnessAt)) {
      recovery.nextWitnessAt = null;
      return _check(recovery, witness);
    }
    return const Carry();
  }

  RecoveryStep _classify(_Recovery recovery) {
    if (recovery.sign == FailureSign.unreachableWhileOpening) {
      return _abandonUnreachable(recovery);
    }
    if (recovery.held && engineHolds && !_asksUnderHold) {
      return _holdWait(recovery);
    }
    final revert = _revertTo;
    // A pick that will not play must cost the viewer nothing: back to the
    // session it interrupted rather than down the failover ladder. One that the
    // engine is still at has played, and is waited for like any other. So has one
    // that only a jump has stopped.
    final stoppedByJump =
        _failsWithJump && recovery.sign != FailureSign.unplayable;
    if (revert != null && !engineHolds && !stoppedByJump) {
      return _revert(revert, recovery.detail);
    }
    if (recovery.sign == FailureSign.unplayable) {
      return _failOver(recovery.detail);
    }
    if (!_checkable(_current)) return _ladderWithoutCheck(recovery);
    if (!_online) return _waitForNetwork(recovery);
    return _check(recovery, _current);
  }

  RecoveryStep _check(_Recovery recovery, int source) {
    if (recovery.inFlight.containsKey(source)) return const Carry();
    recovery.inFlight[source] = clock.now();
    if (source == _current) {
      recovery
        ..scheduled = null
        ..scheduledAt = null;
      if (_phase != RecoveryPhase.waiting) _phase = RecoveryPhase.checking;
    }
    return RunCheck(source);
  }

  /// The failed source's server answered, with [result].
  RecoveryStep _answered(_Recovery recovery, CheckResult result) {
    // Opened again, a file whose server serves no parts begins at its start.
    // Where another source can go on from here, the film goes there.
    if (!_live &&
        _resuming() &&
        _probes[_current] == ProbeOutcome.unseekable &&
        _nextKeepsPlace) {
      return _failOver(recovery.detail);
    }
    if (!_played.contains(_current)) {
      // One that never played and answers is a dead candidate, not our
      // network: on to the next at once (row 7), while there is one. One that
      // answered after a wait looked like our network, and the network is back:
      // it opens again, at once and behind the start-up view - there is no
      // picture to keep (rows 2 and 4). The session cap counts it.
      if (!recovery.waited) {
        return _atHole(recovery) ??
            _onceMore(recovery) ??
            _letIn(recovery, result) ??
            _failOver(recovery.detail);
      }
      return _reopenAfter(
        recovery,
        Duration.zero,
        live: _live,
        keepPicture: false,
      );
    }
    if (recovery.waited) {
      // After a wait the reopen goes at once and uses no attempt: the wait
      // was the server's or the network's, not the source's (rows 2 and 4).
      // The session cap still counts it.
      return _reopenAfter(
        recovery,
        Duration.zero,
        live: _live,
        keepPicture: true,
      );
    }
    if (_live) {
      if (_liveReconnects >= limits.liveReconnects) {
        return _failOver(recovery.detail);
      }
      _liveReconnects += 1;
      return _reopenAfter(
        recovery,
        limits.liveReconnectDelay,
        live: true,
        keepPicture: true,
      );
    }
    if (_atHole(recovery) case final step?) return step;
    if (_retries >= limits.backoff.length) return _failOver(recovery.detail);
    final wait = limits.backoff[_retries];
    _retries += 1;
    return _reopenAfter(recovery, wait, live: false, keepPicture: true);
  }

  /// What comes at a part of the film that its server refuses: the film goes on
  /// behind it. Where nothing of it is left there, it has ended. After enough
  /// leaps another source has its turn. Where there is none, the film is asked
  /// for at its old place again, and then goes on far behind it. Null when the
  /// attempt didn't fail at one, or nothing but its old place is left to try.
  RecoveryStep? _atHole(_Recovery recovery) {
    final hole = _hole;
    if (!_leapsNext || hole == null) return null;
    final played = _played.contains(_current);
    RecoveryStep leapTo(Duration place, {bool isFar = false}) {
      _hole = (at: hole.at, length: hole.length, leaps: hole.leaps + 1);
      _leaps += 1;
      return _issue(
        ReopenSource(
          _current,
          live: false,
          keepPicture: played,
          pastHole: place,
          isFar: isFar,
        ),
        recovery.detail,
      );
    }

    final place = hole.at + limits.leap * (hole.leaps + 1);
    if (place < hole.length && _leaps < limits.leapsInARow) {
      return leapTo(place);
    }
    final hasNext = _next() != null;
    // Another source may have the last half minute, but nobody wants to wait
    // for one because of the last seconds.
    if (played &&
        hole.length > Duration.zero &&
        place >= hole.length &&
        (!hasNext || hole.length - hole.at <= limits.leap)) {
      return _endHere(hole.length);
    }
    if (played &&
        hole.leaps >= limits.leapsInARow &&
        !_hasOtherWay &&
        _holeAsks < limits.holeAsks.length) {
      final wait = limits.holeAsks[_holeAsks];
      _holeAsks += 1;
      return _reopenAfter(recovery, wait, live: false, keepPicture: true);
    }
    final last = hole.at + limits.lastLeap;
    if (hole.leaps == limits.leapsInARow &&
        !_hasOtherWay &&
        last < hole.length) {
      return leapTo(last, isFar: true);
    }
    return hasNext || hole.leaps >= limits.leapsInARow
        ? _failOver(recovery.detail)
        : null;
  }

  /// The only source left, or the last one, had a bad moment before its first
  /// picture: it is opened again after a while, [retryAfter] or longer, a few
  /// times. Null where another way is left, or none is worth a try.
  RecoveryStep? _onceMore(_Recovery recovery, [Duration? retryAfter]) {
    if (!_mayPass || _retries >= limits.unseenReopens || _hasOtherWay) {
      return null;
    }
    if (retryAfter != null && retryAfter > limits.retryAfterCap) return null;
    var wait = limits.backoff[_retries];
    if (retryAfter != null && retryAfter > wait) wait = retryAfter;
    _retries += 1;
    return _reopenAfter(recovery, wait, live: _live, keepPicture: false);
  }

  /// The only source left, or the last one, was refused before its first
  /// picture, and a moment later its server gives our check the film: some refuse
  /// only now and then. It opens again at once, one time. Null for anything else,
  /// a web page in the film's place included, and any number that brings nothing.
  RecoveryStep? _letIn(_Recovery recovery, CheckResult result) {
    if (!_isRefused ||
        (result.status ?? 0) ~/ 100 != 2 ||
        result.outcome == ProbeOutcome.notVideo ||
        _hasOtherWay ||
        !_wereLetIn.add(_current)) {
      return null;
    }
    return _reopenAfter(
      recovery,
      Duration.zero,
      live: _live,
      keepPicture: false,
    );
  }

  /// The engine is at the source and its server answers: recovery waits over
  /// the picture, checking on as it would without an answer, so a host that
  /// goes quiet later still fails over. [after] is how long a busy server asked
  /// to be left alone.
  RecoveryStep _heldAnswer(
    _Recovery recovery,
    DateTime now, {
    Duration? after,
  }) {
    var wait = limits.fastChecks;
    if (after != null && after > wait) wait = after;
    if (wait > limits.retryAfterCap) wait = limits.retryAfterCap;
    recovery
      ..held = true
      ..waited = true
      ..noAnswerSince = null
      ..ourNetworkSince = null
      ..nextCheckAt = now.add(wait);
    if (_witness() != null) {
      recovery.nextWitnessAt ??= now.add(limits.witnessEvery);
    }
    if (_phase == RecoveryPhase.waiting) return const Carry();
    _phase = RecoveryPhase.waiting;
    return const WaitHere(RecoveryLabel.reconnecting);
  }

  /// The failed source's server didn't answer: a source that played waits,
  /// using no attempt, checking on the spec's schedule (row 2), and fails
  /// over only when another host answers through 30 s of this one's silence
  /// (row 3).
  RecoveryStep _noAnswer(_Recovery recovery, DateTime began, DateTime now) {
    recovery.waited = true;
    if (!_played.contains(_current)) return _neverPlayedNoAnswer(recovery, now);
    final since = recovery.noAnswerSince ??= now;
    final hostDown = _hostDown(recovery, now);
    if (hostDown != null) return hostDown;
    recovery.nextCheckAt = began.add(
      now.difference(since) < limits.fastChecksFor
          ? limits.fastChecks
          : limits.slowChecks,
    );
    if (_phase == RecoveryPhase.waiting) {
      // Without a network nobody else was asked, and now it is back.
      if (_witness() != null) recovery.nextWitnessAt ??= now;
      return const Carry();
    }
    _phase = RecoveryPhase.waiting;
    if (_witness() != null) recovery.nextWitnessAt = now;
    return const WaitHere(RecoveryLabel.reconnecting);
  }

  /// A source that never played got no answer: another host answering means
  /// this one is down; with none to ask, or none answering, it looks like our
  /// network, and is waited on for a while (row 7, decision 6).
  RecoveryStep _neverPlayedNoAnswer(_Recovery recovery, DateTime now) {
    if (_answering(recovery) case final other?) {
      return _hostIsDown(other, recovery.detail);
    }
    _phase = RecoveryPhase.waiting;
    final since = recovery.ourNetworkSince ??= now;
    final witness = _witness();
    if (witness != null && _asksOnAtOnce(recovery)) {
      return _check(recovery, witness);
    }
    if (now.difference(since) >= limits.neverPlayedWait) {
      return _failOver(recovery.detail);
    }
    recovery.nextCheckAt = now.add(limits.fastChecks);
    if (witness != null) {
      recovery.nextWitnessAt ??= now.add(limits.witnessEvery);
    }
    return const Carry();
  }

  RecoveryStep _witnessAnswered(
    _Recovery recovery,
    int witness,
    CheckResult result,
    DateTime now,
  ) {
    recovery.witnessesAsked += 1;
    if (result.kind == CheckClass.answers) {
      recovery
        ..answering = witness
        ..witnessAnsweredAt = now;
    } else {
      recovery.witnessTurn += 1;
    }
    recovery.nextWitnessAt = _asksOnAtOnce(recovery)
        ? now
        : now.add(limits.witnessEvery);
    if (recovery.heldWhileHidden || !_visible) return const Carry();
    if (!_played.contains(_current)) return _neverPlayedNoAnswer(recovery, now);
    return _hostDown(recovery, now) ?? const Carry();
  }

  /// Whether the next of the others is asked without a pause: the first few are,
  /// until one answers.
  bool _asksOnAtOnce(_Recovery recovery) =>
      recovery.witnessAnsweredAt == null &&
      recovery.witnessesAsked <
          math.min(limits.witnessesInARow, _others.length);

  /// The one of the others that answered last, unless it has failed since.
  int? _answering(_Recovery recovery) => switch (recovery.answering) {
    final other? when !_failed.contains(other) => other,
    _ => null,
  };

  /// 30 s of no answer from this host while another answered within them.
  RecoveryStep? _hostDown(_Recovery recovery, DateTime now) {
    final other = _answering(recovery);
    final since = recovery.noAnswerSince;
    final answered = recovery.witnessAnsweredAt;
    if (other == null || since == null || answered == null) return null;
    if (now.difference(since) < limits.hostDownAfter) return null;
    if (now.difference(answered) > limits.hostDownAfter) return null;
    return _hostIsDown(other, recovery.detail);
  }

  RecoveryStep _hostIsDown(int witness, Object detail) {
    // A pick on trial that was waited for all the same ([_classify]).
    if (_revertTo case final back?) return _revert(back, detail);
    _failed.add(_current);
    return _issue(FailOverTo(witness, detail: detail), detail);
  }

  RecoveryStep _busy(_Recovery recovery, Duration? retryAfter) {
    if (!_played.contains(_current)) {
      return _onceMore(recovery, retryAfter) ?? _failOver(recovery.detail);
    }
    final wantsLonger = retryAfter != null && retryAfter > limits.retryAfterCap;
    if (_isLastTurn || wantsLonger && _hasOtherWay) {
      return _failOver(recovery.detail);
    }
    // The engine's own asking counts for ours.
    _busySince += _engineTried;
    _engineTried = Duration.zero;
    var wait = limits.backoff[math.min(_busyAsks, limits.backoff.length - 1)];
    if (retryAfter != null && retryAfter > wait) wait = retryAfter;
    // It may be free sooner than it says, and there is nothing else.
    if (wantsLonger) wait = limits.retryAfterCap;
    if (_busySince + wait > limits.busyFor) return _failOver(recovery.detail);
    _busySince += wait;
    _busyAsks += 1;
    // The answer after a busy one reopens at once.
    recovery.waited = true;
    _schedule(recovery, RunCheck(_current), wait);
    return const Carry();
  }

  /// The server refuses what has played, and nobody has a new link for it. With a
  /// 403 it is asked again a few times, on [RecoveryLimits.refusedChecks], with
  /// any other such answer once, after [RecoveryLimits.goneCheck]; and it opens at
  /// its place once it is let in. Null for anything else, and once that has come
  /// to nothing: then it is gone.
  RecoveryStep? _refused(_Recovery recovery, CheckResult result) {
    if (result.isSiteCheck ||
        _isLastTurn ||
        !_played.contains(_current) ||
        !kGoneStatuses.contains(result.status)) {
      return null;
    }
    final checks = result.status == 403
        ? limits.refusedChecks
        : [limits.goneCheck];
    // The engine's own asking counts for ours, as far as it went.
    var tried = _engineTried;
    _engineTried = Duration.zero;
    while (_refusals < checks.length && tried >= checks[_refusals]) {
      tried -= checks[_refusals];
      _refusals += 1;
    }
    if (_refusals >= checks.length) return null;
    final wait = checks[_refusals];
    _refusals += 1;
    recovery.waited = true;
    _schedule(recovery, RunCheck(_current), wait);
    return const Carry();
  }

  RecoveryStep _waitForNetwork(_Recovery recovery) {
    recovery
      ..waited = true
      ..scheduled = null
      ..scheduledAt = null
      ..noAnswerSince = null
      ..ourNetworkSince = null
      ..nextWitnessAt = null
      ..nextCheckAt = clock.now().add(limits.offlineChecks);
    _phase = RecoveryPhase.waiting;
    return const WaitHere(RecoveryLabel.waitingForNetwork);
  }

  /// Torrents and local files: no check can reach them, so the ladder runs as
  /// today, with the spec's back-off between its reopens.
  RecoveryStep _ladderWithoutCheck(_Recovery recovery) {
    if (!_played.contains(_current) || _retries >= limits.backoff.length) {
      return _failOver(recovery.detail);
    }
    final wait = limits.backoff[_retries];
    _retries += 1;
    return _reopenAfter(recovery, wait, live: _live, keepPicture: true);
  }

  /// The check while opening found the source unreachable. Only before the
  /// attempt's first picture - one on screen was reached, whatever the check
  /// says - and only when there is somewhere proven to go: the probe is wrong
  /// about slow hosts, and its word alone must not end the only hope left.
  RecoveryStep _abandonUnreachable(_Recovery recovery) {
    final revert = _revertTo;
    final proven = _attemptPictured
        ? null
        : revert ??
              firstReachableIndex(
                total: _candidates.length,
                // A torrent and a file pass the check unasked, which proves
                // nothing: the viewer who left one that was still being
                // prepared isn't sent back to it.
                probes: {
                  for (final entry in _probes.entries)
                    if (_checkable(entry.key)) entry.key: entry.value,
                },
                failed: _failed,
                except: _current,
              );
    if (proven == null) {
      _endRecovery();
      _failureHandled = false;
      return const Carry();
    }
    if (revert != null) return _revert(revert, recovery.detail);
    _failed.add(_current);
    return _issue(FailOverTo(proven, detail: recovery.detail), recovery.detail);
  }

  RecoveryStep _revert(int to, Object detail) {
    _revertTo = null;
    _failed.add(_current);
    return _issue(FailOverTo(to, detail: detail, revert: true), detail);
  }

  RecoveryStep _reopenAfter(
    _Recovery recovery,
    Duration wait, {
    required bool live,
    required bool keepPicture,
  }) {
    final step = ReopenSource(_current, live: live, keepPicture: keepPicture);
    if (wait <= Duration.zero) return _issue(step, recovery.detail);
    _schedule(recovery, step, wait);
    return const Carry();
  }

  void _schedule(_Recovery recovery, RecoveryStep step, Duration wait) {
    recovery
      ..isLastTurn = false
      ..scheduled = step
      ..scheduledAt = clock.now().add(wait);
    _phase = RecoveryPhase.scheduled;
  }

  RecoveryStep _failOver(Object detail) {
    // A pick on trial that was waited for all the same ([_classify]).
    if (_revertTo case final back?) return _revert(back, detail);
    _failed.add(_current);
    final next = _next();
    if (next == null) {
      return switch (_recovery) {
            final recovery? => _lastTurn(recovery),
            null => null,
          } ??
          // None had the rest of the film: that is how it ends, and no failure.
          switch (_endsShortOf) {
            final length? => _endHere(length, cutShort: true),
            null => _giveUp(GiveUpCause.noSourceLeft, detail),
          };
    }
    return _issue(FailOverTo(next, detail: detail), detail);
  }

  /// No source is left, but for those whose servers had turned them away: the one
  /// that is free first and hasn't had its last turn. Null when all have, or want
  /// to be left alone for longer than anybody waits. Not the one it is [except].
  RecoveryStep? _lastTurn(_Recovery recovery, {int? except}) {
    final now = clock.now();
    ({int source, Duration wait})? first;
    for (final MapEntry(key: source, value: until) in _turnedAway.entries) {
      if (source == except ||
          source >= _candidates.length ||
          _hadLastTurn.contains(source)) {
        continue;
      }
      var wait = until.difference(now);
      if (wait < Duration.zero) wait = Duration.zero;
      if (wait > limits.retryAfterCap) continue;
      final isSooner =
          first == null ||
          wait < first.wait ||
          wait == first.wait && source < first.source;
      if (isSooner) first = (source: source, wait: wait);
    }
    if (first == null) return null;
    final (:source, :wait) = first;
    final detail = recovery.detail;
    final step = source == _current
        ? ReopenSource(source, live: _live, keepPicture: false)
        : FailOverTo(source, detail: detail);
    if (wait == Duration.zero) {
      _takesLastTurn(source);
      return _issue(step, detail);
    }
    _schedule(recovery, step, wait);
    recovery.isLastTurn = true;
    return const Carry();
  }

  /// [source] opens for the last time. Until it does, that isn't used up: the
  /// network can go in the meantime, and what was planned with it.
  void _takesLastTurn(int source) {
    _hadLastTurn.add(source);
    _lastTurnOf = source;
  }

  /// Whether there is something else to open than what has failed.
  bool get _hasOtherWay =>
      _revertTo != null || _next() != null || _hasLastResort();

  /// Whether what is open has its last turn, and has shown nothing in it: its
  /// server's next no is the last one.
  bool get _isLastTurn => _lastTurnOf == _current;

  /// The source a failover goes to, or null when none is left.
  int? _next() => nextFailoverIndex(
    from: _current,
    total: _candidates.length,
    tried: <int>{..._tried, ..._failed, _current},
    // Known dead before anything opened them: walked last, not dropped -
    // the probe is wrong about slow hosts.
    unreachable: <int>{
      for (final entry in _probes.entries)
        if (_dead.contains(entry.value)) entry.key,
    },
    // Picking up mid-film: a source that cannot seek would start it again
    // from the top.
    cannotSeek: _resuming()
        ? <int>{
            for (final entry in _probes.entries)
              if (entry.value == ProbeOutcome.unseekable) entry.key,
          }
        : const <int>{},
  );

  /// Whether a failover would go to a source that may begin in mid-film: one
  /// comes before all others, so the next one tells.
  bool get _nextKeepsPlace => switch (_next()) {
    null => false,
    final next => !const {
      ..._dead,
      ProbeOutcome.unseekable,
    }.contains(_probes[next]),
  };

  /// The same for a film that is over here, though much of it is missing.
  bool get _nextMayGoOn => switch (_next()) {
    null => false,
    final next => !const {
      ProbeOutcome.gone,
      ProbeOutcome.notVideo,
      ProbeOutcome.unseekable,
    }.contains(_probes[next]),
  };

  /// What a check says of a source that nobody expects to play.
  static const _dead = {
    ProbeOutcome.unhealthy,
    ProbeOutcome.gone,
    ProbeOutcome.notVideo,
  };

  /// Hands out a reopen or a failover, against the session cap. The screen
  /// opens what this asks for and says so with [opened]; until then nothing
  /// more is scheduled.
  RecoveryStep _issue(RecoveryStep step, Object detail) {
    if (_reopens >= limits.sessionReopens) {
      return _giveUp(GiveUpCause.sessionCap, detail);
    }
    _reopens += 1;
    _endRecovery();
    return step;
  }

  RecoveryStep _giveUp(GiveUpCause cause, Object detail) {
    _recovery = null;
    _engineTries = false;
    _phase = RecoveryPhase.gaveUp;
    return GiveUp(cause, detail: detail);
  }

  void _endRecovery() {
    _recovery = null;
    _phase = RecoveryPhase.watching;
  }

  bool _checkable(int source) =>
      source >= 0 &&
      source < _candidates.length &&
      _candidates[source].checkable;

  /// The candidates on other hosts and ports that a check can reach and that
  /// haven't failed, one for each host, from the next in the ring on.
  List<int> get _others {
    final total = _candidates.length;
    if (_current < 0 || _current >= total) return const [];
    final hosts = {'', _candidates[_current].authority};
    return [
      for (var step = 1; step < total; step++)
        if ((_current + step) % total case final index
            when _candidates[index].checkable &&
                !_failed.contains(index) &&
                hosts.add(_candidates[index].authority))
          index,
    ];
  }

  /// The one of [_others] whose turn it is to be asked, or null when there is
  /// none. Two servers may be down at once, and a third one have the film.
  int? _witness() {
    final others = _others;
    if (others.isEmpty) return null;
    return others[(_recovery?.witnessTurn ?? 0) % others.length];
  }
}

/// One recovery, from a failure until an open or a give-up ends it.
class _Recovery {
  _Recovery(this.sign, this.detail);

  final FailureSign sign;
  final Object detail;

  /// Checks out, by source, and when each began.
  final Map<int, DateTime> inFlight = <int, DateTime>{};

  /// A step due at a time: a back-off's reopen, a busy server's next check.
  RecoveryStep? scheduled;
  DateTime? scheduledAt;

  /// Whether that is the last turn of a source whose server had turned it away.
  bool isLastTurn = false;

  /// When the waiting source and another host are next checked.
  DateTime? nextCheckAt;
  DateTime? nextWitnessAt;

  /// When the failed source first got no answer, and when another host last
  /// answered, with the source it has.
  DateTime? noAnswerSince;
  DateTime? witnessAnsweredAt;
  int? answering;

  /// How often another host was asked, and how many of them had nothing for us.
  int witnessesAsked = 0;
  int witnessTurn = 0;

  /// When a source that never played began waiting on what looks like our
  /// network.
  DateTime? ourNetworkSince;

  /// Recovery has waited: the reopen after the next answer goes at once.
  bool waited = false;

  /// Reported while the app was away, and handled on its return.
  bool heldWhileHidden = false;

  /// A wait that the engine's hold put up: ended by the picture moving, by the
  /// engine giving up, or by a failover.
  bool held = false;

  /// Whether the server has said under that hold that it is busy.
  bool isBusy = false;

  /// Goes on with what [before] had found out of this server and the others.
  void knowsServerFrom(_Recovery? before) {
    if (before == null) return;
    noAnswerSince = before.noAnswerSince;
    nextWitnessAt = before.nextWitnessAt;
    witnessAnsweredAt = before.witnessAnsweredAt;
    answering = before.answering;
    witnessesAsked = before.witnessesAsked;
    witnessTurn = before.witnessTurn;
  }
}
