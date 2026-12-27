import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import 'unclean_exit_marker.dart';

/// The channel the Android runner (`MainActivity.kt`) answers the system's
/// exit reasons on.
///
/// Its method `exitReasons` takes `{'max': <count>}`. It answers null
/// below Android 11 and when reading the record failed, and otherwise a list
/// of how the app's own process ended, newest first, each a map of:
///
/// * `reason`, `status` and `importance`, ints: why it ended, its exit code or
///   signal, and how important the system held it to be;
/// * `timestamp`, an int: when it ended, in milliseconds since the epoch;
/// * `pssKb` and `rssKb`, ints: the memory it held, in kilobytes;
/// * `description`, a string or null: the system's own words;
/// * `trace`, a string or null: for an ANR, the first 8 KiB of the trace the
///   system took.
///
/// Three more of its methods take nothing: `processAgeMs`, which start-up reads,
/// `runSession`, which `readRunSession` does, and `clearAppData`, which deletes
/// all of the app's data and ends it (`SystemReset`).
///
/// [ExitReasonReader] reads it.
const MethodChannel diagnosticsChannel = MethodChannel('skystream/diagnostics');

/// How many reasons the reader asks the system for.
const int _maxReasons = 10;

/// `ApplicationExitInfo.REASON_LOW_MEMORY`: the system ended the process to get
/// its memory back.
const int _reasonLowMemory = 3;

/// `ApplicationExitInfo.REASON_CRASH`: an exception that nothing caught.
const int _reasonCrash = 4;

/// `ApplicationExitInfo.REASON_CRASH_NATIVE`: a crash in native code.
const int _reasonCrashNative = 5;

/// `ApplicationExitInfo.REASON_ANR`: the app stopped responding.
const int _reasonAnr = 6;

/// `IMPORTANCE_PERCEPTIBLE`, the least important a process can be at and still
/// count as in front of the user: the user can see or hear it.
const int _lastForegroundImportance = 230;

/// `IMPORTANCE_FOREGROUND`: the app is on the screen, with somebody in front of
/// it. A service that runs on with its notification, as a download does, is at
/// 125.
const int _onScreenImportance = 100;

/// What the reason says when only the marker can tell that the last run ended
/// badly.
const String _uncleanDescription =
    'The last run ended while the app was in the foreground';

/// Tells how the runs of the app before this one ended.
///
/// **Where the answer comes from.** From Android 11 the system keeps a record
/// of why each process of an app ended, and the Android runner passes on the
/// app's own over [diagnosticsChannel]: at most 10 of them, with the start of
/// the trace for an ANR. Below Android 11, on every other platform, and
/// whenever the channel gives no answer (it answers null, it is not there, it
/// fails, or it answers something that is no list), the [UncleanExitMarker]
/// answers instead. It can say only that the last run ended in the foreground,
/// as one reason of kind [ExitReasonKind.unclean], and says nothing when the
/// power, a shutdown, a logout or an update of the app ended it
/// ([UncleanExitMarker.wasLeftInThisSession]), but for a line in the log: a
/// crash may have come before. Its time is when that run last armed the marker
/// (see [UncleanExitMarker.leftArmedAt]), and not the time the file was last
/// touched, which by now is this run's.
///
/// **The system has the last word.** A channel that answers an empty list has
/// answered: no run ended since, and the marker is not asked.
///
/// **Backgrounded is not broken.** Android reclaims an app that nobody is
/// looking at as a matter of course, and a TV stick does so overnight. Such a
/// low-memory kill is reported all the same, with [ExitReason.foreground] false
/// when the process was less important than perceptible, and then it is not
/// abnormal ([ExitReason.isAbnormal]). The caller keeps the abnormal reasons.
///
/// **Nothing here throws.** An entry the reader cannot make sense of is left
/// out and the others are kept. A check file that cannot be read or written is
/// dealt with in [sinceLastCheck].
class ExitReasonReader {
  /// A reader that keeps its check file in [dir], and falls back on [marker].
  ///
  /// [dir] is the diagnostics directory, where the marker lives as well. The
  /// reader asks [channel], and does so only when [android] is true. [android]
  /// is whether this is Android, which is `defaultTargetPlatform` unless given.
  /// A test gives it, and its own [channel].
  ExitReasonReader({
    required Directory dir,
    required UncleanExitMarker marker,
    MethodChannel channel = diagnosticsChannel,
    bool? android,
  }) : _marker = marker,
       _channel = channel,
       _android = android ?? defaultTargetPlatform == TargetPlatform.android,
       _checkFile = File(p.join(dir.path, 'last_exit_check'));

  final UncleanExitMarker _marker;
  final MethodChannel _channel;
  final bool _android;

  /// `last_exit_check`: a JSON list of the identities of the reasons the last
  /// check saw (see [sinceLastCheck]).
  final File _checkFile;

  /// Whether the log says already that the last run ended with its session.
  bool _noted = false;

  /// How the runs that ended after [lastLaunch] ended, newest first.
  ///
  /// On Android this is the system's record, kept to the reasons strictly after
  /// [lastLaunch]. The marker has no record to go through and only ever speaks
  /// of the last run, so it answers whatever [lastLaunch] is: one reason when
  /// the last run left it armed, and none when it did not.
  ///
  /// Never throws.
  Future<List<ExitReason>> since(DateTime lastLaunch) async =>
      (await _look(after: lastLaunch)).reasons;

  /// The reasons that are new since the last check, newest first, and then
  /// records what this check saw.
  ///
  /// A reason is known by its identity: its kind and the millisecond it ended
  /// at, such as `crash@1792454405000`. The check file, `last_exit_check`, holds
  /// a JSON list of the identities of the reasons the last check saw. This
  /// check looks at the same reasons [since] would give for all time (all of the
  /// system's answer, or the marker's one), reports those whose identity is not
  /// in the file, and then writes the identities of everything it saw, the
  /// reported reasons and the others, in place of the list. So an exit is
  /// reported once, and an identity that has left the system's history leaves
  /// the file with it.
  ///
  /// **A call that failed forgets nothing.** When the system gave no answer (it
  /// answered null, it is not there, it failed, or it answered something that
  /// is no list), the reasons are the marker's, and the check does not replace
  /// the whole list. It keeps the identities in the file that are not the
  /// marker's, those of the system's reasons, and replaces only the marker's
  /// with its own. So a call that fails once does not make the next check that
  /// works report the system's whole history as new. When the system does
  /// answer, the list is replaced as a whole, and an identity of the marker's
  /// from an earlier check goes with the rest. Below Android 11, and on every
  /// other platform, the file holds nothing but the marker's identities, and
  /// nothing changes.
  ///
  /// **No clock is compared.** A TV box without a clock battery starts with the
  /// wrong date until it has network time. A check that compared times would
  /// report old exits again, or miss new ones, after a start with the clock set
  /// wrong, whichever way it was wrong. An identity holds the time the system
  /// stamped on the exit and nothing of the time of the check, so an exit
  /// stamped by a wrong clock is reported once like any other.
  ///
  /// **The first check reports nothing.** With no readable file (there is none,
  /// or it is no text, no JSON, or no list of strings) the answer is empty. On
  /// the first launch of a new version Android still holds the exit records of
  /// the version before, whose runs were never watched for crashes: reporting
  /// them would show the user crash notices for sessions from another version.
  /// The check saves what it saw all the same, so those are never reported
  /// later. An empty list is a readable file: nothing was there, and what comes
  /// next is new.
  ///
  /// **The marker.** When only the marker can answer, its reason has the
  /// identity `unclean@<the time the last run armed it>`. A marker that could
  /// not be cleared keeps that time, so it is reported once and not at every
  /// launch.
  ///
  /// A write that fails does not cost the reasons: they are returned all the
  /// same. The file keeps what it held, so the next check reports them once
  /// more, which is better than never.
  ///
  /// Calling this again reports nothing new. The app calls it once per run,
  /// after the first frame.
  ///
  /// Never throws.
  Future<List<ExitReason>> sinceLastCheck() async {
    final (:reasons, :fromSystem) = await _look();
    final saved = await _savedCheck();
    final fresh = saved == null
        ? <ExitReason>[]
        : [
            for (final reason in reasons)
              if (!saved.contains(_identityOf(reason))) reason,
          ];
    final identities = [
      // The system gave no answer: its identities from the last check stay.
      if (!fromSystem && saved != null)
        for (final identity in saved)
          if (!_isUncleanIdentity(identity)) identity,
      for (final reason in reasons) _identityOf(reason),
    ];
    try {
      await writeFileAtomically(_checkFile, jsonEncode(identities));
    } on Object {
      // The reasons are in hand, and the file stays what it was.
    }
    return fresh;
  }

  /// The identities the last check saw, or null when there is no check to go
  /// by: the file is not there, cannot be read, is no JSON, or is no list of
  /// strings.
  Future<Set<String>?> _savedCheck() async {
    try {
      final decoded = jsonDecode(await _checkFile.readAsString());
      if (decoded is List<Object?> && decoded.every((item) => item is String)) {
        return decoded.cast<String>().toSet();
      }
    } on Object {
      // Not there, not readable, or not JSON: the same as no check.
    }
    return null;
  }

  /// What the system has to say of the runs that ended, or the marker when the
  /// system has nothing to go by, newest first, and which of the two it was.
  /// With [after], the system's reasons are only those strictly after it; the
  /// marker's are not filtered.
  Future<_Look> _look({DateTime? after}) async {
    if (_android) {
      final fromSystem = await _fromSystem(after);
      if (fromSystem != null) return (reasons: fromSystem, fromSystem: true);
    }
    return (reasons: await _fromMarker(), fromSystem: false);
  }

  /// The system's reasons, newest first, or null when the system gave no answer
  /// to go by. With [after], only those strictly after it.
  Future<List<ExitReason>?> _fromSystem(DateTime? after) async {
    final Object? answer;
    try {
      answer = await _channel.invokeMethod<Object?>('exitReasons', {
        'max': _maxReasons,
      });
    } on Object {
      // Not there (a runner without the channel), failing, or a reply that did
      // not decode. The marker is all that is left.
      return null;
    }
    if (answer is! List<Object?>) return null;
    final reasons = <ExitReason>[];
    for (final entry in answer) {
      if (entry is! Map<Object?, Object?>) continue;
      try {
        final reason = exitReasonFromChannel(entry);
        if (after == null || reason.time.isAfter(after)) reasons.add(reason);
      } on Object {
        // An entry that is no exit reason must not cost the ones beside it.
      }
    }
    // The system lists the latest first already. The order is part of what
    // this class promises, so it does not depend on that.
    reasons.sort((a, b) => b.time.compareTo(a.time));
    return reasons;
  }

  /// What the marker says of the last run.
  Future<List<ExitReason>> _fromMarker() async {
    if (!await _marker.wasLeftArmed()) return <ExitReason>[];
    if (!await _marker.wasLeftInThisSession()) {
      if (!_noted) {
        _noted = true;
        talker.info(
          'The last run never said goodbye, and since then the device was '
          'started anew, somebody logged in anew or the app was updated',
        );
      }
      return <ExitReason>[];
    }
    // A marker that was left armed always has a time. The fallback is for a
    // marker that cannot say, and then the end is taken to be now.
    final armedAt = await _marker.leftArmedAt() ?? clock.now().toUtc();
    return [
      ExitReason(
        kind: ExitReasonKind.unclean,
        time: armedAt,
        description: _uncleanDescription,
      ),
    ];
  }
}

/// One entry of the channel's answer as an [ExitReason].
///
/// `reason` is the system's code: 3 (low memory) is
/// [ExitReasonKind.lowMemory], 6 (an ANR) is [ExitReasonKind.anr], 5 (a native
/// crash) is [ExitReasonKind.nativeCrash], 4 (a crash) is
/// [ExitReasonKind.crash], and any other is [ExitReasonKind.other]. `timestamp`
/// is when the process ended, and the time is in UTC. The process was in the
/// foreground when its `importance` is 230 or lower (perceptible, or more
/// important): a missing `importance` counts as background, so an entry that
/// does not say can never raise an alarm by it. It was on the screen at an
/// `importance` of 100 or lower. `pssKb`, `rssKb`, `description`
/// and `trace` are optional, and one of the wrong type is left out. `status` is
/// not read: an [ExitReason] has no use for it.
///
/// Throws a [FormatException] when `reason` or `timestamp` is not an int, and a
/// [RangeError] for a timestamp beyond what a [DateTime] can hold.
@visibleForTesting
ExitReason exitReasonFromChannel(Map<Object?, Object?> raw) {
  final reason = raw['reason'];
  final timestamp = raw['timestamp'];
  if (reason is! int || timestamp is! int) {
    throw FormatException(
      'An exit reason needs an int reason and an int timestamp',
      raw,
    );
  }
  final importance = raw['importance'];
  final pssKb = raw['pssKb'];
  final rssKb = raw['rssKb'];
  final description = raw['description'];
  final trace = raw['trace'];
  return ExitReason(
    kind: switch (reason) {
      _reasonLowMemory => ExitReasonKind.lowMemory,
      _reasonAnr => ExitReasonKind.anr,
      _reasonCrashNative => ExitReasonKind.nativeCrash,
      _reasonCrash => ExitReasonKind.crash,
      _ => ExitReasonKind.other,
    },
    time: DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true),
    description: description is String ? description : null,
    foreground: importance is int && importance <= _lastForegroundImportance,
    onScreen: importance is int && importance <= _onScreenImportance,
    pssKb: pssKb is int ? pssKb : null,
    rssKb: rssKb is int ? rssKb : null,
    trace: trace is String ? trace : null,
  );
}

/// What tells one reason from another from one check to the next: its kind and
/// the millisecond it ended at, such as `crash@1792454405000`.
String _identityOf(ExitReason reason) =>
    '${reason.kind.name}@${reason.time.millisecondsSinceEpoch}';

/// Whether [identity] is one of the marker's: its kind is unclean. The others
/// are the system's.
bool _isUncleanIdentity(String identity) =>
    identity.startsWith('${ExitReasonKind.unclean.name}@');

/// What a look at the runs that ended found, and whether the system or, for
/// want of an answer, the marker gave it.
typedef _Look = ({List<ExitReason> reasons, bool fromSystem});
