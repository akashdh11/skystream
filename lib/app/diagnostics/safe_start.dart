import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Counts the launches that never finished starting, so that the launch after
/// two of them in a row can leave extensions out.
///
/// **The count.** `startup_attempts` in the directory holds, as plain text, how
/// many launches in a row did not reach [markStartupComplete]. [evaluate] reads
/// it, decides from it, and writes it up by one: a launch counts as failed
/// until it says that it finished. [markStartupComplete] writes 0. So a launch
/// that crashes, hangs or is killed before the end of start-up leaves the count
/// one higher, and the launch after it finds out.
///
/// **The decision.** A launch that finds a count of `n` reports it as its
/// `failedStarts`, and skips extensions when `n` is at least the `threshold`,
/// which is two unless given. A launch that skips extensions and does not
/// finish counts like any other, so the next one skips them too. Only a launch
/// that finishes starting ends it.
///
/// **One at a time, and once.** [evaluate] and [markStartupComplete] run one at
/// a time, in the order they were called, each waiting for the one before it,
/// whether or not the caller waits for any of them. The atomic write does not
/// serialise calls, and [evaluate] reads before it writes, so a reset made right
/// after it could land first and then be overwritten by its count: a launch that
/// finished would be counted as one that did not. Each runs at most once in an
/// instance. A second call returns the first call's future, and so its result,
/// so a launch counts once however often it asks. A run uses one instance, and
/// only one instance may use a directory.
///
/// **No failure throws.** Neither method throws: they run in the middle of
/// start-up, where a failure to keep a count would do more harm than a count
/// that is not kept. A count that cannot be read reads as 0, whether the file
/// is missing, is no whole number, is below 0 or cannot be opened, so a first
/// launch and a disk that cannot be used both start normally. A count that
/// cannot be written is lost, and [evaluate] still gives its decision. The
/// count is written with [writeFileAtomically], so a launch that dies in the
/// middle of the write leaves the old count, and not an empty file that would
/// read as 0 and hide a crash loop.
///
/// Each kind of failure, to read or to write the count, is logged as one
/// `talker` warning the first time it happens on an instance, so the log can
/// explain a skip that comes too soon, or a crash loop that was never counted.
/// A file that is simply not there is no failure, and neither is one that
/// holds no count. No error hook calls safe start, so its warning cannot feed
/// back into one.
///
/// The directory has to exist, which `diagnosticsDirectory` makes sure of when
/// it can. The counter does not create it, and in a directory that is not there
/// it can never keep a count.
class SafeStart {
  /// A counter that keeps its count in [dir], and skips extensions once
  /// [threshold] launches in a row did not finish starting.
  ///
  /// Nothing touches the file system until the first call.
  SafeStart(Directory dir, {int threshold = 2})
    : _threshold = threshold,
      _file = File(p.join(dir.path, 'startup_attempts'));

  final int _threshold;

  /// `startup_attempts`, the file the count is kept in.
  final File _file;

  /// The calls run in a chain: each waits for the one before it.
  Future<void> _tail = Future<void>.value();

  /// The kinds of failure this instance has logged: it logs each kind once.
  final Set<String> _failuresLogged = {};

  /// The first call's future, which every call returns. The first call to
  /// [evaluate] queues the work, and no later call does.
  late final Future<SafeStartDecision> _decision = _queued(_decide);

  /// The first call's future, which every call returns. The first call to
  /// [markStartupComplete] queues the work, and no later call does.
  late final Future<void> _completion = _queued(_complete);

  /// Decides what this launch does about extensions, from the count of failed
  /// starts, and counts this launch as a failed start until
  /// [markStartupComplete] says that it was not.
  ///
  /// The future completes once the count is on the disk, so a launch that dies
  /// right after is counted. A count that cannot be written is lost, and the
  /// future completes all the same. It never completes with an error.
  Future<SafeStartDecision> evaluate() => _decision;

  /// Says that this launch finished starting: writes a count of 0.
  ///
  /// Call it once start-up is done, and after [evaluate]: called before it, the
  /// reset comes first, and [evaluate] then counts this launch as a failed
  /// start. The future never completes with an error.
  Future<void> markStartupComplete() => _completion;

  /// Takes the last launch out of the count: the app ended it on purpose and has
  /// started itself again. One that had finished starting has left 0, which
  /// stays. Call it before [evaluate]. It never completes with an error.
  Future<void> excuseLastRun() => _queued(() async {
    final failedStarts = await _read();
    if (failedStarts > 0) await _write(failedStarts - 1);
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

  /// The work of [evaluate].
  Future<SafeStartDecision> _decide() async {
    final failedStarts = await _read();
    final decision = SafeStartDecision(
      skipExtensions: failedStarts >= _threshold,
      failedStarts: failedStarts,
    );
    await _write(failedStarts + 1);
    return decision;
  }

  /// The work of [markStartupComplete].
  Future<void> _complete() => _write(0);

  /// The count in the file, or 0 when there is none to read: the file is not
  /// there, cannot be opened or decoded, holds no whole number, or holds one
  /// below 0.
  Future<int> _read() async {
    try {
      final count = int.tryParse((await _file.readAsString()).trim());
      return count == null || count < 0 ? 0 : count;
    } on PathNotFoundException {
      // No count yet: a first launch, or a directory that is not there.
      return 0;
    } on Object catch (error) {
      _logFailure('read', error);
      return 0;
    }
  }

  /// Writes [count] to the file. A count that cannot be written is lost.
  Future<void> _write(int count) async {
    try {
      await writeFileAtomically(_file, '$count');
    } on Object catch (error) {
      // The count stays as it was, so the next launch finds a failed start
      // uncounted, or a finished one still counted. There is nothing to do about
      // that here but say so.
      _logFailure('write', error);
    }
  }

  /// Logs a failure to [action] the count, `read` or `write`, unless this
  /// instance has logged that kind of failure before.
  void _logFailure(String action, Object error) {
    if (!_failuresLogged.add(action)) return;
    talker.warning('Safe start: could not $action startup_attempts', error);
  }
}
