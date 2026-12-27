import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:skystream/app/desktop/foreground.dart' show passForegroundOn;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// The file in the support folder that the first instance keeps locked.
const String kInstanceLockFile = 'instance.lock';

/// The file a second launch leaves beside the lock, to ask the first instance
/// to come forward.
const String kFocusRequestFile = 'focus.request';

/// This process's claim on a support folder, as the first instance on it.
///
/// Desktop runs as one instance per support folder (1G Ruling 18): one user per
/// diagnostics folder, since safe start's count and the unclean-exit marker
/// allow only one. A second launch cannot take the lock, so it leaves a request
/// ([requestFocusFromRunningInstance]) and exits, and the first instance, which
/// watches for it ([watchFocusRequests]), comes forward.
///
/// It is an interface so that a test of start-up can hand in a claim that takes
/// no lock and watches nothing.
abstract interface class SingleInstance {
  /// The support folder this claim is on.
  Directory get support;

  /// Calls [onRequest] for each request that a second launch leaves in
  /// [support], with the activation token the request carries, or null, and
  /// then deletes the request.
  ///
  /// A request that is already there, written before this began, is handled
  /// first. The folder is then watched for [kFocusRequestFile] being created
  /// or modified: events from the file system, with no timer. Requests are
  /// served one at a time, and one call covers every request written before
  /// the file is deleted, so a request that the folder reports more than once,
  /// as macOS does, is served once. When [onRequest] throws, the error is
  /// logged, the request is deleted and the watch goes on.
  ///
  /// A watch that cannot start, because the platform has none to give or has
  /// run out of them, is logged as a warning and is not an error: a second
  /// launch cannot then bring the window forward, which is all that is lost.
  /// What is returned can still be cancelled, and a request that is already
  /// there is still served.
  ///
  /// Cancel the subscription to stop watching.
  StreamSubscription<FileSystemEvent> watchFocusRequests(
    Future<void> Function(String? activationToken) onRequest,
  );

  /// Unlocks and closes the lock file, which lets the next launch take the
  /// claim, and takes the file out of the set that keeps the lock. A second
  /// call does nothing. A running app never calls it: the operating system
  /// releases the lock when the process ends, a crash included.
  ///
  /// The claim is the process's, shared by every start that claimed the folder
  /// ([claimSingleInstance]), so a release ends it for all of them. A claim on
  /// the folder made while the release is under way waits for it to end, and
  /// then asks for the lock afresh.
  Future<void> release();
}

/// Claims [support] for this process, or answers null when another process
/// holds it.
///
/// It opens [kInstanceLockFile] in [support], creating it, and asks [tryLock]
/// for the lock; [tryLock] is [tryExclusiveLock] unless a test gives another.
/// The folder has to exist. When the lock is another process's, the file is
/// closed again and the answer is null. When [tryLock] throws, the file is
/// closed and the error goes on to the caller.
///
/// **What keeps the lock.** A lock lasts as long as its file is open. The claim
/// keeps the file open, and with it the lock, for as long as the process runs:
/// the locked file itself goes into a set that nothing empties but
/// [SingleInstance.release]. Keeping the claim is not enough, and neither is a
/// field of the claim that only `release` reads: a release build leaves out a
/// field that nothing reachable reads, and the app never calls `release`. The
/// file is then collected, its finalizer closes the descriptor, and the
/// operating system drops the lock, seconds into start-up. Debug runs and tests
/// cannot show it.
///
/// **A second claim from this process.** A claim on a folder that this
/// process holds, or is claiming, answers that claim and asks for no lock: the
/// process is the instance however often it starts the app, as every QoE row
/// and every CloudStream test does with `main()`. Asked again, Windows would
/// refuse the lock, since a lock there belongs to a handle and not to the
/// process, and the app would exit as a second instance of itself (plan 2A's
/// Windows round). On Linux and macOS, where a lock belongs to the process,
/// closing a second descriptor would drop the lock the first one holds. Two
/// paths are one folder when they canonicalize alike (`p.canonicalize`). A
/// test that needs a refusal gives [tryLock] one, on a folder this process
/// does not hold.
Future<SingleInstance?> claimSingleInstance(
  Directory support, {
  Future<bool> Function(RandomAccessFile file) tryLock = tryExclusiveLock,
}) {
  final key = p.canonicalize(support.path);
  return _claims[key] ??= _lock(support, key, tryLock);
}

/// Opens [support]'s lock file and asks [tryLock] for its lock, for
/// [claimSingleInstance]. [key] is the claim's entry in [_claims], which it
/// takes out again unless the claim ends up held.
Future<SingleInstance?> _lock(
  Directory support,
  String key,
  Future<bool> Function(RandomAccessFile file) tryLock,
) async {
  var held = false;
  try {
    // A release of this folder that is under way finishes first, so this
    // claim never asks for the lock while the old handle still holds it
    // (Windows would refuse it as another instance), and the old handle's
    // close never drops the lock this claim gets (Linux and macOS).
    await _releasing[key];
    // Not FileMode.write, which empties the file as it opens it: the first
    // instance holds a lock on it, and Windows may refuse to empty a locked
    // file.
    final file = await File(p.join(support.path, kInstanceLockFile))
        .open(mode: FileMode.append);
    try {
      held = await tryLock(file);
    } finally {
      if (!held) await file.close();
    }
    if (!held) return null;
    _lockedFiles.add(file);
    return _LockedInstance(support, file, key);
  } finally {
    // The entry is this very claim: nothing waits on it here.
    if (!held) unawaited(_claims.remove(key));
  }
}

/// How long an app that has started itself again waits for the one before it to
/// end. Its runner ends it for sure five seconds after it has started this one
/// (`windows/runner/graphics_loss.cpp`).
const Duration kPredecessorLimit = Duration(seconds: 10);

/// Asks [claim] again until the folder is free: for an app that has started
/// itself again (`graphics_loss.dart`), while the one before it still ends.
///
/// Null when the folder is held for longer than [kPredecessorLimit]. Then it is
/// somebody else's, as of an app that a person has started in between, and this
/// launch ends like any second one.
Future<SingleInstance?> claimAfterPredecessor(
  Future<SingleInstance?> Function() claim,
) async {
  final waited = clock.stopwatch()..start();
  while (true) {
    final answer = await claim();
    if (answer != null || waited.elapsed >= kPredecessorLimit) return answer;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// Asks for [file]'s exclusive lock without waiting for it, and answers whether
/// it was given.
///
/// A lock that another process holds is a [FileSystemException] whose
/// `osError.errorCode` is [platform]'s code for it (1G Ruling 33), and the
/// answer is then false:
///
///  - macOS 35, `EAGAIN`, from `fcntl(F_SETLK)`;
///  - Linux 11, `EAGAIN`, from `fcntl(F_SETLK)`;
///  - Windows 33, `ERROR_LOCK_VIOLATION`, from `LockFileEx` without waiting,
///    which dart:io raises as a `PathAccessException`.
///
/// The codes belong to the platform, because 11 and 35 swap meaning between
/// macOS and Linux (`EDEADLK` on the one is `EAGAIN` on the other). `EACCES`
/// (13) is left out, so that a security module's refusal is not read as another
/// instance, and `ERROR_SHARING_VIOLATION` (32) is about opening a file, not
/// locking one. There is no code off the desktops, so there everything is
/// thrown.
///
/// Every other failure is thrown to the caller: an error with no `osError`, a
/// file system that cannot lock (`ENOLCK`), a bad descriptor. The claim then
/// fails, and the app runs unguarded with a warning. A lock error must never
/// make every launch end without a word.
///
/// [platform] is the host's, read from `Platform.operatingSystem`, unless a test
/// gives one, so that the table can be tested on any host. It is not
/// `defaultTargetPlatform`: that is the host in a release build, but `flutter
/// test` makes it android and a debug override changes it, and the codes belong
/// to the operating system the lock is asked of (backlog g24).
Future<bool> tryExclusiveLock(
  RandomAccessFile file, {
  TargetPlatform? platform,
}) async {
  try {
    // Not blockingExclusive: a second launch would wait for the first to quit.
    await file.lock(FileLock.exclusive);
    return true;
  } on FileSystemException catch (error) {
    final contention = _lockContentionCode(platform ?? _hostPlatform());
    if (contention != null && error.osError?.errorCode == contention) {
      return false;
    }
    rethrow;
  }
}

/// The platform this process runs on, as the operating system names it.
TargetPlatform _hostPlatform() => switch (Platform.operatingSystem) {
  'macos' => TargetPlatform.macOS,
  'linux' => TargetPlatform.linux,
  'windows' => TargetPlatform.windows,
  'ios' => TargetPlatform.iOS,
  'fuchsia' => TargetPlatform.fuchsia,
  _ => TargetPlatform.android,
};

/// The error code that means another process holds a lock, on [platform], or
/// null where there is none. See [tryExclusiveLock].
int? _lockContentionCode(TargetPlatform platform) => switch (platform) {
  TargetPlatform.macOS => 35,
  TargetPlatform.linux => 11,
  TargetPlatform.windows => 33,
  TargetPlatform.android ||
  TargetPlatform.iOS ||
  TargetPlatform.fuchsia => null,
};

/// Asks the instance that holds [support] to come forward, by writing
/// [kFocusRequestFile] beside the lock, flushed: the current time, and on a
/// second line the token the desktop started this process with, where it gave
/// one.
///
/// window_manager controls only this process's own window, so the request goes
/// through the folder.
///
/// **The right to come forward.** The person started this process, so the
/// desktop lets this one take the foreground, and not the one that has been
/// running behind other windows. It is handed on in the way each system has:
/// [passForeground] on Windows, before the request is written, and on Linux the
/// token of the XDG activation protocol, which a launcher puts into
/// `XDG_ACTIVATION_TOKEN`. macOS lets a running app come forward by itself.
Future<void> requestFocusFromRunningInstance(
  Directory support, {
  Future<void> Function() passForeground = passForegroundOn,
  Map<String, String>? environment,
}) async {
  await passForeground();
  final given = environment ?? Platform.environment;
  final token = _usableToken(given['XDG_ACTIVATION_TOKEN']);
  await File(p.join(support.path, kFocusRequestFile)).writeAsString(
    [clock.now().toUtc().toIso8601String(), ?token].join('\n'),
    flush: true,
  );
}

/// [token] when it can be handed to the desktop, or null: one line without
/// control characters, and short, since a Wayland message holds 4,096 bytes and
/// a longer one would end the app's connection to the desktop, and the app with
/// it.
///
/// Blanks and other scripts belong to it: while X11 apps can run, GNOME's token
/// is `gnome-shell/NAME/PID-NUMBER-HOST_TIMEMILLISECONDS`, with the NAME that
/// the launcher shows ("SkyStream Preview").
String? _usableToken(String? token) =>
    token != null &&
        RegExp(r'^[^\x00-\x1f\x7f]+$').hasMatch(token) &&
        utf8.encode(token).length <= 512
    ? token
    : null;

/// The locked files of the claims that are held and not released. It is this
/// set that keeps the locks: see [claimSingleInstance].
final Set<RandomAccessFile> _lockedFiles = {};

/// This process's claims, held or being made, by the canonical path of their
/// folder: a second claim on a folder answers the first (see
/// [claimSingleInstance]). A claim leaves when it is refused, fails or is
/// released.
final Map<String, Future<SingleInstance?>> _claims = {};

/// The releases under way, by the canonical path of their folder: a claim on
/// the folder waits for its release to let go of the lock before it opens the
/// file (see [_lock]).
final Map<String, Future<void>> _releasing = {};

/// How many locked files are held: one for each claim, until it is released.
/// Tests read it to see that the set is used.
@visibleForTesting
int get lockedFileCount => _lockedFiles.length;

class _LockedInstance implements SingleInstance {
  _LockedInstance(this.support, this._file, this._key);

  @override
  final Directory support;

  /// The lock file, open and locked.
  final RandomAccessFile _file;

  /// The claim's entry in [_claims].
  final String _key;

  @override
  StreamSubscription<FileSystemEvent> watchFocusRequests(
    Future<void> Function(String? activationToken) onRequest,
  ) {
    final request = File(p.join(support.path, kFocusRequestFile));

    // Requests are served one at a time. One that comes while another is being
    // served sets [again], so that the loop looks once more after it.
    var running = false;
    var again = false;
    Future<void> serve() async {
      if (running) {
        again = true;
        return;
      }
      running = true;
      try {
        do {
          again = false;
          // An event does not mean there is a request: macOS reports a file
          // again after it was deleted, and every write more than once.
          if (await request.exists()) await _serveOne(request, onRequest);
        } while (again);
      } finally {
        running = false;
      }
    }

    void watchFailed(Object error, StackTrace stack) => talker.warning(
      'Single instance: the support folder cannot be watched, so a second '
      'launch cannot bring this window forward',
      error,
      stack,
    );

    // The watch comes first, and the look at what is already there after it, so
    // that a request written in between is not missed.
    //
    // A watch that cannot start does not always say so with an error event. It
    // may throw when it is asked for, and on Linux it throws when it is listened
    // to (`inotify_init1` fails when the instances run out), which the stream
    // reports to the zone as an error nobody handles. The listen takes the error
    // events itself, and the guard takes those two: all three are the one
    // warning. (The guard would take the events too, so the listen's handler is
    // there to be seen, not to be needed.)
    //
    // The guard is the watch's start, and nothing after it: the requests are
    // served in its zone, so an error that work started by a request leaves
    // unhandled would land there too, as a watch that cannot start. Once the
    // listen has returned, the guard hands such an error on to the zone the
    // watch was asked for in, the app's, where the error capture records it
    // (backlog g23).
    final parent = Zone.current;
    var starting = true;
    final subscription = runZonedGuarded(
      () => support
          .watch(events: FileSystemEvent.create | FileSystemEvent.modify)
          // The folder holds other files, and writes to them come here too.
          .where((event) => p.basename(event.path) == kFocusRequestFile)
          .listen((_) => unawaited(serve()), onError: watchFailed),
      (error, stack) => starting
          ? watchFailed(error, stack)
          : parent.handleUncaughtError(error, stack),
    );
    starting = false;
    unawaited(serve());
    return subscription ?? const Stream<FileSystemEvent>.empty().listen(null);
  }

  @override
  Future<void> release() async {
    // A second call finds the file gone from the set, and does nothing.
    if (!_lockedFiles.remove(_file)) return;
    unawaited(_claims.remove(_key));
    final done = Completer<void>();
    _releasing[_key] = done.future;
    try {
      await _file.unlock();
    } finally {
      try {
        await _file.close();
      } finally {
        // A claim waiting for this release goes on, whatever the release met.
        if (identical(_releasing[_key], done.future)) {
          unawaited(_releasing.remove(_key));
        }
        done.complete();
      }
    }
  }
}

/// Calls [onRequest] for [request], and then deletes it.
///
/// The call comes first, and it takes a moment, which is time for the second
/// launch to finish writing the file: Windows will not delete a file that is
/// open. A file that cannot be deleted is logged, and the next request or
/// launch finds it again, which is no harm.
Future<void> _serveOne(
  File request,
  Future<void> Function(String? activationToken) onRequest,
) async {
  try {
    await onRequest(await _tokenIn(request));
  } on Object catch (error, stack) {
    talker.error(
      'Single instance: a request to come forward failed',
      error,
      stack,
    );
  } finally {
    try {
      await request.delete();
    } on PathNotFoundException {
      // Gone already, which is what was asked for.
    } on FileSystemException catch (error, stack) {
      talker.warning(
        'Single instance: could not delete the focus request',
        error,
        stack,
      );
    }
  }
}

/// The activation token on [request]'s second line, or null when it has none
/// or cannot be read: the window then comes forward as far as the desktop lets
/// it.
///
/// The folder reports the file as soon as it is there, which is before the
/// second launch has written into it. An empty one is looked at once more after
/// a moment. One that stays empty is still a request: on a full disk the file
/// is made, and nothing can be written into it.
Future<String?> _tokenIn(File request) async {
  try {
    var text = await request.readAsString();
    if (text.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      text = await request.readAsString();
    }
    final lines = text.split('\n');
    return lines.length > 1 ? _usableToken(lines[1]) : null;
  } on FileSystemException {
    return null;
  }
}
