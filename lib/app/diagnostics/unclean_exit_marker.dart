import 'dart:async' show unawaited;
import 'dart:convert' show LineSplitter;
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/app/diagnostics/run_session.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// A file that is there while the app is in the foreground, so that the next
/// run can tell whether the last one ended there.
///
/// The app arms the marker when it starts and when it resumes, and disarms it
/// when it pauses, hides and is asked to exit. A run that crashes or is killed
/// in the foreground never gets to disarm it, and leaves it behind. A run in
/// the background has disarmed it, so the system reclaiming an app that nobody
/// is looking at leaves no trace. Below Android 11 and on every other
/// platform, the marker is all there is to tell that a run ended badly.
///
/// **The first look.** The first call to run looks at the file with a single
/// stat, and the marker keeps what it saw for the rest of the run: whether a
/// file was there, and when it was last modified. [wasLeftArmed] and
/// [leftArmedAt] answer from that, and nothing this run does to the file
/// changes either answer. So the app can arm its marker first and let a reader
/// ask later, and still get the answer for the last run, with the time the
/// last run armed. Only a file counts: a directory, or anything else, at the
/// path reads as no marker. The look belongs to the marker that makes it, so a
/// run keeps one marker: a second one made after [arm] would take this run's
/// file for the last run's.
///
/// **The power, a shutdown, a logout, an update.** They end the app without a
/// word too, and are no crash. So the marker says in which boot, login and
/// installation it was armed, and [wasLeftInThisSession] whether that is this
/// one. Its first call to [arm] asks the system for that, and arms the marker
/// before it has the answer.
///
/// **One at a time.** Calls run one at a time, in the order they were made,
/// each waiting for the one before it, whether or not the caller waits for any
/// of them. So nothing touches the file before the first look has seen it, a
/// `disarm()` followed by an `arm()` always ends armed, and an `arm()` followed
/// by a `disarm()` always ends disarmed. That matters on a TV stick, where a
/// quick resume and pause could otherwise leave the file on the disk while the
/// app is in the background, and an ordinary overnight kill would then read as
/// a crash.
///
/// **No failure throws.** A file that cannot be read reads as a file that is
/// not there, and a marker that cannot be written is not armed, so a directory
/// that cannot be used reads as clean. A marker that is there and cannot be
/// deleted or rewritten is another matter: it stays armed, and every later
/// launch reads it as left armed, not as not there. No method throws: the
/// marker runs inside start-up and lifecycle hooks, where an error would do
/// more harm than a marker that is not there. Each kind of failure, to read,
/// write or delete the file, is logged as one `talker` warning the first time
/// it happens on a marker, so the log can explain a marker that is missing or
/// will not go. A file that is simply not there is no failure. No error hook
/// calls the marker, so its warning cannot feed back into one.
class UncleanExitMarker {
  /// A marker in [dir]. The directory has to exist, which
  /// `diagnosticsDirectory` makes sure of when it can: the marker does not
  /// create it, and in a directory that is not there it can never be armed.
  ///
  /// [session] reads where this run takes place, once. The marker waits a second
  /// for it, and writes an answer that comes later when it comes. Without one,
  /// or without an answer, it doesn't say.
  ///
  /// Nothing touches the file system until the first call.
  UncleanExitMarker(Directory dir, {Future<RunSession?> Function()? session})
    : file = File(p.join(dir.path, 'unclean_exit.marker')),
      _askSession = session;

  /// `unclean_exit.marker`, the file that is there while the marker is armed.
  final File file;

  final Future<RunSession?> Function()? _askSession;

  /// The session of this run: the first call that needs it asks for it. A weak
  /// device whose main thread is busy may take long.
  late final Future<RunSession?> _session = _readSession();

  /// [_session]'s answer, once [arm] has it.
  RunSession? _known;

  /// The time in the file while this run has the marker armed.
  String? _armedAt;

  /// Whether an answer that is late will be written.
  bool _awaitsSession = false;

  /// The calls run in a chain: each waits for the one before it.
  Future<void> _tail = Future<void>.value();

  /// The kinds of failure this marker has logged: it logs each kind once.
  final Set<String> _failuresLogged = {};

  /// What the first look found: the file's last-modified time in UTC when a
  /// file was there, or null when none was or it could not be read.
  ///
  /// The first call to run makes the look, and its future is kept, so no later
  /// call looks again.
  late final Future<DateTime?> _firstLook = _look();

  /// The session in which the last run armed the marker, or null when it left
  /// none, or didn't say.
  late final Future<RunSession?> _leftSession = _readLeft();

  /// Takes away what the last run has left, unseen: it ended on purpose, and may
  /// have had no time to disarm the marker. Goes before every other call, or it
  /// comes after the first look and changes nothing.
  Future<void> excuseLastRun() => _queued(() async {
    try {
      await file.delete();
    } on PathNotFoundException {
      // It has disarmed it.
    } on Object catch (error) {
      _logFailure('delete', error);
    }
  });

  /// Whether the last run left the marker armed: it ended in the foreground
  /// without disarming it, because it crashed or was killed there.
  ///
  /// This is the answer of the first look (see the class), so it does not
  /// change in this run, whatever the run does to the marker. A marker that
  /// cannot be read, or that is not a file, was not left armed.
  Future<bool> wasLeftArmed() => _queued(() async => await _firstLook != null);

  /// When the last run armed the marker for the last time, in UTC, or null when
  /// it did not leave the marker armed ([wasLeftArmed] is false).
  ///
  /// That is when the last run's final stay in the foreground began, and the
  /// run ended some time after it, in the foreground. It is the file's
  /// last-modified time at the first look (see the class), so it is the last
  /// run's even after this run has armed the marker.
  Future<DateTime?> leftArmedAt() => _queued(() => _firstLook);

  /// Whether the last run armed the marker in this boot of the device, this login
  /// and this installation of the app, so that no change of them ended it.
  ///
  /// It is true too when nobody can tell: the system doesn't say, or a version
  /// before this one armed the marker.
  Future<bool> wasLeftInThisSession() => _queued(() async {
    final left = await _leftSession;
    if (left == null) return true;
    final now = await _sessionSoon();
    return now == null || now.canBe(left);
  });

  /// Arms the marker: writes the current time, in UTC, to the file, which
  /// moves its last-modified time even when the marker is armed already. Under
  /// it stands the session of this run, once the marker knows it.
  ///
  /// The first look comes before the write, so the file this call writes is
  /// never taken for one that the last run left. The write is not flushed to
  /// the disk: the system keeps what a process wrote when the process dies,
  /// which is all the marker has to outlive, and a flush on every resume would
  /// cost I/O on a slow disk for nothing. A marker that cannot be written stays
  /// unarmed, and the call still completes.
  Future<void> arm() => _queued(() async {
    await _leftSession;
    final now = clock.now().toUtc().toIso8601String();
    _armedAt = now;
    await _write(now);
    if (_known != null) return;
    _known = await _sessionSoon();
    if (_known != null) {
      await _write(now);
    } else if (!_awaitsSession) {
      _awaitsSession = true;
      unawaited(_session.then(_writeLate));
    }
  });

  /// [session] has come after [arm] had stopped waiting for it.
  Future<void> _writeLate(RunSession? session) async {
    if (session == null) return;
    _known = session;
    await _queued(() async {
      if (_armedAt case final time?) await _write(time);
    });
  }

  Future<void> _write(String time) async {
    try {
      await file.writeAsString(
        _known == null ? time : '$time\n${_known!.encode()}',
      );
    } on Object catch (error) {
      // The marker is not armed, and the next run reads it as clean. There is
      // nothing to do about that here but say so.
      _logFailure('write', error);
    }
  }

  /// Disarms the marker: deletes the file. A file that is not there is not an
  /// error, and neither is one that cannot be deleted. A directory in its
  /// place is left as it is.
  ///
  /// The first look comes before the delete, so a marker that the last run
  /// left is still read as left, though this call removes it.
  Future<void> disarm() => _queued(() async {
    await _leftSession;
    _armedAt = null;
    try {
      await file.delete();
    } on PathNotFoundException {
      // Not there, which is what was asked for.
    } on Object catch (error) {
      // Not to be deleted, which nothing here can mend.
      _logFailure('delete', error);
    }
  });

  /// Runs [task] once every task queued before it has finished.
  ///
  /// A task catches its own errors. If one escaped, it would fail every task
  /// after it too.
  Future<T> _queued<T>(Future<T> Function() task) {
    final result = _tail.then((_) => task());
    _tail = result;
    return result;
  }

  /// Looks at the file once: its last-modified time in UTC, or null when there
  /// is no file at the path.
  ///
  /// A stat reports its own failure as nothing being there. The guard is for a
  /// stat that throws instead, which must not take every method down.
  Future<DateTime?> _look() async {
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) return null;
      return stat.modified.toUtc();
    } on Object catch (error) {
      _logFailure('read', error);
      return null;
    }
  }

  /// Reads the session that the last run left in the file.
  Future<RunSession?> _readLeft() async {
    if (await _firstLook == null) return null;
    try {
      final lines = const LineSplitter().convert(await file.readAsString());
      return lines.length < 2 ? null : RunSession.parse(lines[1]);
    } on Object {
      // The marker counts without it.
      return null;
    }
  }

  /// Asks for the session of this run. An error is no answer.
  Future<RunSession?> _readSession() async {
    try {
      return await _askSession?.call();
    } on Object {
      return null;
    }
  }

  /// [_session], waited for a second at most, since the other calls wait behind.
  Future<RunSession?> _sessionSoon() =>
      _session.timeout(const Duration(seconds: 1), onTimeout: () => null);

  /// Logs that the marker could not [action] its file, `read`, `write` or
  /// `delete`, unless this marker has logged that kind of failure before.
  void _logFailure(String action, Object error) {
    if (!_failuresLogged.add(action)) return;
    talker.warning(
      'Unclean-exit marker: could not $action ${p.basename(file.path)}',
      error,
    );
  }
}
