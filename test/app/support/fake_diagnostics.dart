// In-memory diagnostics for the tests of start-up (task 1G-13): an
// `AppDiagnostics` whose parts touch no disk, for the tests whose subject is
// the wiring and not 1B's files (1G Ruling 2). 1G-14's tests use it too.
import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:sky_core/sky_core.dart'
    show
        CrashRecord,
        CrashStore,
        ExitReason,
        LogEntry,
        LogFileSink,
        SafeStartDecision;
import 'package:skystream/app/diagnostics/app_diagnostics.dart';
import 'package:skystream/app/diagnostics/exit_reason_reader.dart';
import 'package:skystream/app/diagnostics/safe_start.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';

/// Diagnostics that live in memory and do no file I/O, as bootstrap would hand
/// them to start-up:
///
/// - the crash store is a [MemoryCrashStore], which keeps its `records`;
/// - the exit-reason reader is a [FakeExitReasonReader], which answers [exits]
///   from its first `sinceLastCheck()` and nothing after that;
/// - safe start is a [FakeSafeStart], which counts `markStartupComplete`;
/// - the marker is a [FakeUncleanExitMarker], which counts `arm` and `disarm`;
/// - the log sink is a [QuietLogFileSink], which drops what it is given.
///
/// [decision] is the safe-start decision of the launch, and [fallbackFacts]
/// says whether the device facts are bootstrap's fallback. The directory is a
/// path that nothing reads or writes.
AppDiagnostics fakeDiagnostics({
  List<ExitReason> exits = const [],
  SafeStartDecision decision = SafeStartDecision.normal,
  bool fallbackFacts = false,
}) => AppDiagnostics(
  directory: Directory('fake-diagnostics'),
  logSink: QuietLogFileSink(),
  crashStore: MemoryCrashStore(),
  safeStart: FakeSafeStart(),
  decision: decision,
  exitReasons: FakeExitReasonReader(exits),
  marker: FakeUncleanExitMarker(),
  fallbackFacts: fallbackFacts,
);

/// A [CrashStore] that keeps its [records] in memory, the oldest first.
class MemoryCrashStore extends Fake implements CrashStore {
  /// Every record it was given, in the order it was given them.
  final List<CrashRecord> records = [];

  @override
  Future<void> record(CrashRecord r) async => records.add(r);

  @override
  Future<List<CrashRecord>> recent({int limit = 20}) async =>
      limit <= 0 ? <CrashRecord>[] : records.reversed.take(limit).toList();

  @override
  Future<bool> clear() async {
    records.clear();
    return true;
  }
}

/// An [ExitReasonReader] that answers the exits it is made with from its first
/// `sinceLastCheck()`, and none after that, as a real check marks what it
/// reports as seen.
class FakeExitReasonReader extends Fake implements ExitReasonReader {
  FakeExitReasonReader(this._unseen);

  List<ExitReason> _unseen;

  /// How many times `sinceLastCheck()` was called.
  int checks = 0;

  @override
  Future<List<ExitReason>> sinceLastCheck() async {
    checks++;
    final fresh = _unseen;
    _unseen = const [];
    return fresh;
  }
}

/// A [SafeStart] that counts the calls of `markStartupComplete`.
class FakeSafeStart extends Fake implements SafeStart {
  /// How many times `markStartupComplete` was called.
  int completions = 0;

  @override
  Future<void> markStartupComplete() async => completions++;
}

/// An [UncleanExitMarker] that counts its calls of `arm` and `disarm`.
class FakeUncleanExitMarker extends Fake implements UncleanExitMarker {
  /// How many times `arm` was called.
  int arms = 0;

  /// How many times `disarm` was called.
  int disarms = 0;

  @override
  Future<void> arm() async => arms++;

  @override
  Future<void> disarm() async => disarms++;
}

/// A [LogFileSink] that drops what it is given: no buffer, no timer, no file.
class QuietLogFileSink extends Fake implements LogFileSink {
  @override
  void write(LogEntry entry) {}

  @override
  Future<void> clear() async {}

  @override
  Future<void> flushNow() async {}

  @override
  Future<void> close() async {}
}
