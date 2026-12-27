/// The decisions the player makes when playback is not, or may not be, healthy.
///
/// All are pure, and all live here rather than in the screen, because the
/// screen owns a native surface that no test can drive.
library;

import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show immutable;

import 'playback_value.dart';
import 'stream_resolver.dart' show ProbeOutcome;

/// What to do about a picture that has stopped moving.
enum StallAction {
  /// Nothing yet. Either playback is fine or the stall is too young to act on.
  none,

  /// "Reconnecting…" is up: the engine is at the source again by itself.
  told,

  /// Hand the source to the failover ladder, which decides between reopening
  /// it and moving on.
  recover,
}

/// How long a picture has to have stood still for the network's return to be
/// taken as the end of a lost connection: an ordinary rebuffer on a slow one is
/// over before that.
const Duration kStallOfLostNetwork = Duration(seconds: 10);

/// How long any source may make no progress at all before it is abandoned.
const Duration kStallRecoverAfter = Duration(seconds: 25);

/// [kStallRecoverAfter] for a stall that began with a seek. One that lands
/// outside the buffer fetches its keyframe run-up and a fresh buffer before the
/// picture moves, which takes long at 4K remux bitrates on an ordinary line.
const Duration kStallRecoverAfterSeek = Duration(seconds: 40);

/// How long a source still delivering bytes may sit at one position before
/// it is abandoned anyway.
///
/// Room for the slowest refill worth waiting for - a 4K remux's keyframe
/// run-up and buffer after a seek, on a line barely faster than its bitrate -
/// and no more: a source trickling bytes it can never play at is as good as
/// dead, and the failover ladder has others to try.
const Duration kStallRecoverWhileArrivingAfter = Duration(seconds: 60);

/// How long a source may take to read its film through to a place, as long as
/// the film comes in meanwhile.
///
/// Some films don't say where in them something is, and some servers send them
/// from the start only. An engine gets to a place in such a one by reading all
/// that lies before it, of which nothing shows: on a line ten times as fast as
/// the film needs, this is enough for fifty minutes of it. To open it anew would
/// have it begin all over. There is an end to it nevertheless, for a server may
/// send the same again and again.
const Duration kStallRecoverWhileReadingAfter = Duration(minutes: 5);

/// How long a source may go, from the moment it starts opening, without a
/// sign of progress before it is given up on: see [FirstFrameWatch].
///
/// Counted by the attempt's own watch rather than by the stall watchdog: the
/// watchdog stands down while the engine reports paused, stopped or ended, and
/// before the screen reaches its playing stage, and a source stuck in any of
/// those said "Opening…" for minutes.
const Duration kFirstFrameDeadline = Duration(seconds: 30);

/// A torrent's first frame waits on pieces arriving, not on a socket, and on a
/// cold magnet that is measured in minutes. The ordinary deadline would
/// abandon every torrent before it had a chance to seed.
const Duration kTorrentStallRecoverAfter = Duration(minutes: 3);

/// Whether a stall of [stalledFor] warrants doing something about it yet.
///
/// The input is elapsed-time-since-progress rather than the engine's state: an
/// advancing position is the only trustworthy sign of playback.
///
/// [lastAction] is the highest rung already fired for this stall window, so
/// recovery is asked for once; the caller clears it the moment the position
/// moves.
///
/// [arriving] is whether the source has delivered bytes in the last few
/// seconds. A frozen picture over a source that is still delivering is a
/// refill, not a source gone quiet: a seek that has to fetch its keyframe
/// run-up and a fresh buffer takes long on an ordinary line at 4K remux
/// bitrates. It gets [kStallRecoverWhileArrivingAfter] before it is given up
/// on.
///
/// [afterSeek] is whether the stall began with a seek, which gets
/// [kStallRecoverAfterSeek] for its refill.
///
/// [cameInAgo] is how long ago the film came in last with nothing of it loaded at
/// its place, or null where it hasn't. After a seek the wait counts from there,
/// for the engine may be reading its way to the place, up to
/// [kStallRecoverWhileReadingAfter] in all.
StallAction stallActionFor({
  required Duration stalledFor,
  required StallAction lastAction,
  Duration recoverAfter = kStallRecoverAfter,
  bool arriving = false,
  bool afterSeek = false,
  Duration? cameInAgo,
}) {
  var giveUpAfter = recoverAfter;
  if (afterSeek && giveUpAfter < kStallRecoverAfterSeek) {
    giveUpAfter = kStallRecoverAfterSeek;
  }
  if (arriving && giveUpAfter < kStallRecoverWhileArrivingAfter) {
    giveUpAfter = kStallRecoverWhileArrivingAfter;
  }
  if (afterSeek &&
      cameInAgo != null &&
      cameInAgo < giveUpAfter &&
      stalledFor < kStallRecoverWhileReadingAfter) {
    return StallAction.none;
  }
  if (stalledFor >= giveUpAfter && lastAction != StallAction.recover) {
    return StallAction.recover;
  }
  return StallAction.none;
}

/// The stall watchdog's clock (spec 2, *Detection*): how long, on the wall
/// clock, the position has stood still.
///
/// A minute the device slept counts as a minute, so a connection that died
/// while a laptop slept is caught the moment it wakes. A clock set back counts
/// as nothing. And a jump over playback that moved counts as nothing either: a
/// position that changed since the last tick starts the count again, however
/// much time the clock says passed. An NTP correction or a television leaving
/// standby with playback running is not a stall.
class StallClock {
  DateTime? _lastTick;
  Duration? _position;
  Duration _stalledFor = Duration.zero;

  Duration get stalledFor => _stalledFor;

  /// One watchdog tick, with the position playback is at. True when it moved
  /// since the last tick.
  bool tick(Duration position) {
    final now = clock.now();
    final last = _lastTick;
    _lastTick = now;
    final moved = _position != null && position != _position;
    _position = position;
    if (moved) {
      _stalledFor = Duration.zero;
      return true;
    }
    if (last == null) return false;
    final elapsed = now.difference(last);
    if (elapsed > Duration.zero) _stalledFor += elapsed;
    return false;
  }

  /// Starts the count again from now: the position moved between ticks, a
  /// seek was asked for, or playback stopped being expected. The time before
  /// it is nobody's stall: ten minutes paused is not ten minutes stalled the
  /// moment play resumes.
  void restart() {
    _lastTick = clock.now();
    _stalledFor = Duration.zero;
  }

  /// Forgets everything, for a new attempt.
  void reset() {
    _lastTick = null;
    _position = null;
    _stalledFor = Duration.zero;
  }
}

/// How much may be missing of a film that is over all the same: some files say a
/// length that is a little too long. It is a share of the length.
const double kMayBeMissing = 0.05;

/// Whether an end at [position] is a failure dressed as one: further short of the
/// [duration] than that, or than a minute, as a truncated download is; or with no
/// duration at all, which can't be measured, and "cannot tell" is treated as a
/// failure so recovery still gets its turn.
bool isFalseEnd({required Duration position, required Duration duration}) {
  if (duration <= Duration.zero) return true;
  var short = duration * kMayBeMissing;
  if (short > const Duration(minutes: 1)) short = const Duration(minutes: 1);
  if (short < const Duration(seconds: 2)) short = const Duration(seconds: 2);
  return position < duration - short;
}

/// How long a wait over the picture keeps the display awake: past it, a wait
/// that may never end lets the phone sleep.
const Duration kWaitKeepsAwakeFor = Duration(minutes: 30);

/// How long a channel's last picture may stand while the channel opens again. It
/// is there in a few seconds, or something is wrong, and the start-up view says
/// more than a still picture.
const Duration kPictureHeldFor = Duration(seconds: 10);

/// The longest an open may take, progress or not, before it is given up on.
/// The same as [kStallRecoverWhileArrivingAfter]: room for the slowest start
/// worth waiting for, and no more.
const Duration kFirstFrameCap = Duration(seconds: 60);

/// What an opening attempt has to show for itself at one tick.
@immutable
class OpeningSample {
  const OpeningSample({
    this.state,
    this.buffered = Duration.zero,
    this.cameInAt,
  });

  final PlaybackPhase? state;

  /// How far the buffer reaches.
  final Duration buffered;

  /// When the film came in last though nothing of it was loaded, or null.
  final Duration? cameInAt;

  @override
  String toString() =>
      'OpeningSample(state: ${state?.name}, buffered: $buffered, '
      'cameInAt: $cameInAt)';
}

/// Whether to go on waiting for an opening attempt's first picture.
enum FirstFrameVerdict { wait, giveUp }

/// The first-frame deadline, counted from progress.
///
/// A live stream's start can say nothing for half a minute, then fetch four
/// segments and show its first picture; a deadline counted from the open would
/// throw that picture away a second later. Counted from the last sign of
/// progress, a start that is getting somewhere is left to finish, up to
/// [kFirstFrameCap]. Torrents keep [kTorrentStallRecoverAfter] from the open:
/// their progress is pieces arriving, which the engine can't see.
class FirstFrameWatch {
  FirstFrameWatch({this.torrent = false}) {
    restart();
  }

  final bool torrent;

  late DateTime _openedAt;
  late DateTime _progressAt;
  OpeningSample _last = const OpeningSample();

  /// Starts again from now: a new attempt, or a wait that was nobody's (the
  /// app off screen, a remounted player).
  void restart() {
    _openedAt = _progressAt = clock.now();
    _last = const OpeningSample();
  }

  /// Records [sample]. True when it shows progress since the last one: the
  /// state moving on, the buffer reaching further, or the film coming in while
  /// the engine reads its way to the place it opens at.
  bool sample(OpeningSample sample) {
    final last = _last;
    _last = sample;
    final progress =
        _rank(sample.state) > _rank(last.state) ||
        sample.buffered > last.buffered ||
        sample.cameInAt != null && sample.cameInAt != last.cameInAt;
    if (progress) _progressAt = clock.now();
    return progress;
  }

  FirstFrameVerdict get verdict {
    final now = clock.now();
    final open = now.difference(_openedAt);
    if (torrent) {
      return open >= kTorrentStallRecoverAfter
          ? FirstFrameVerdict.giveUp
          : FirstFrameVerdict.wait;
    }
    if (open >= kFirstFrameCap ||
        now.difference(_progressAt) >= kFirstFrameDeadline) {
      return FirstFrameVerdict.giveUp;
    }
    return FirstFrameVerdict.wait;
  }

  static int _rank(PlaybackPhase? state) => switch (state) {
    PlaybackPhase.opening => 1,
    PlaybackPhase.buffering => 2,
    PlaybackPhase.playing || PlaybackPhase.paused => 3,
    _ => 0,
  };
}

/// The next candidate to open after [from], or null once every one has had a
/// turn.
///
/// Walks the ring rather than counting upwards: the first source opened is
/// whichever the resolver picked, routinely not zero, so counting upwards
/// leaves every candidate before it permanently unreachable by failover.
///
/// [tried] is what stops the ring becoming a loop. It is a *walk's* memory,
/// not the session's — a source that plays for an hour before the network
/// drops has earned a fresh walk.
///
/// [unreachable] are the candidates the reachability check found dead. They
/// are walked last rather than dropped: a slow host, or one that refuses the
/// probe's HEAD and ranged GET, reads as dead and still streams. Before
/// everything else, though, they would each cost the full stall deadline.
///
/// [cannotSeek] are the candidates whose servers ignore byte ranges, for a
/// walk that resumes mid-film: one of them would start it again from the
/// top. Walked after the rest, but before the ones found dead - a film from
/// the start still beats none.
int? nextFailoverIndex({
  required int from,
  required int total,
  required Set<int> tried,
  Set<int> unreachable = const <int>{},
  Set<int> cannotSeek = const <int>{},
}) {
  if (total <= 0) return null;
  int? fromTheStart;
  int? lastResort;
  for (var step = 1; step <= total; step++) {
    final candidate = (from + step) % total;
    if (tried.contains(candidate)) continue;
    if (unreachable.contains(candidate)) {
      lastResort ??= candidate;
    } else if (cannotSeek.contains(candidate)) {
      fromTheStart ??= candidate;
    } else {
      return candidate;
    }
  }
  return fromTheStart ?? lastResort;
}

/// The source to resume on: [preferred], unless the check found its server
/// ignores byte ranges - it would start from the top, losing the viewer's
/// place - and has vouched for one that can seek.
///
/// Only a settled answer moves it: a probe still out may yet say the same.
int resumeSourceIndex({
  required int preferred,
  required int total,
  required Map<int, ProbeOutcome> probes,
}) {
  if (probes[preferred] != ProbeOutcome.unseekable) return preferred;
  for (var index = 0; index < total; index++) {
    if (probes[index] == ProbeOutcome.healthy) return index;
  }
  return preferred;
}

/// Where to go when the source at [except] turns out unreachable while it
/// opens: the first candidate the check has vouched for that has not failed,
/// or null when none has.
///
/// Back to a known-good source rather than on down the list: the next
/// candidate is as unproven as the one just abandoned. Null means there is
/// nowhere proven to go, and the caller should keep opening rather than
/// abandon a source on the probe's word alone - it is wrong about slow hosts.
///
/// One that can be sought in comes first; one whose server ignores byte
/// ranges plays too, only from its start.
int? firstReachableIndex({
  required int total,
  required Map<int, ProbeOutcome> probes,
  required Set<int> failed,
  required int except,
}) {
  int? fromTheStart;
  for (var index = 0; index < total; index++) {
    if (index == except || failed.contains(index)) continue;
    final probe = probes[index];
    if (probe == ProbeOutcome.healthy) return index;
    if (probe == ProbeOutcome.unseekable) fromTheStart ??= index;
  }
  return fromTheStart;
}

/// The tallest picture that automatic quality takes once this device has shown
/// that it can't keep up with a taller one, or can't decode it.
const int kLighterHeight = 1080;

/// The tallest rendition a source is opened with, or null for no limit: then the
/// engine chooses by the decoder, the screen and the line.
///
/// [pick] is the viewer's choice from the player's Quality tab, null for
/// Auto. It is taken as it is, above [heldTo] too.
///
/// Auto is the smaller of [heldTo], what the device could keep up with where a
/// taller picture was too much for it, and [preferenceHeight], the height of the
/// Wi-Fi or mobile data quality preference in force (null for Any and
/// Automatic). A preference below a stream's lowest rendition plays that lowest
/// one.
int? renditionCapFor({int? heldTo, int? pick, int? preferenceHeight}) {
  if (pick != null) return pick;
  if (heldTo == null || preferenceHeight == null) {
    return heldTo ?? preferenceHeight;
  }
  return math.min(heldTo, preferenceHeight);
}
