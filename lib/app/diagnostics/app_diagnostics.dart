import 'dart:io' show Directory;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show CrashStore, LogFileSink, SafeStartDecision;
import 'package:skystream/app/diagnostics/exit_reason_reader.dart';
import 'package:skystream/app/diagnostics/safe_start.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';

part 'app_diagnostics.g.dart';

/// The diagnostics of this run, as bootstrap set them up before the first
/// frame: one of each part, for the life of the process.
///
/// Bootstrap makes each part once, on the one diagnostics directory, and hands
/// them on through [appDiagnosticsProvider]. They are the same instances that
/// error capture and the log ring were given: two crash stores or two log
/// sinks on one directory keep separate queues and counts, so one's trim or
/// rotation loses the other's lines (1B-8 review), and a second marker made
/// after [marker] was armed would read this run's own file as the last run's
/// (1B Ruling 9).
///
/// After the first frame `AppStartup` uses them: it disarms the [marker] and
/// flushes the log when the app leaves the foreground or exits, checks the
/// [exitReasons] at the first idle moment and keeps the abnormal ones in the
/// [crashStore], tells [safeStart] when start-up is complete, and writes the
/// session line, which says when the device facts are the fallback.
final class AppDiagnostics {
  const AppDiagnostics({
    required this.directory,
    required this.logSink,
    required this.crashStore,
    required this.safeStart,
    required this.decision,
    required this.exitReasons,
    required this.marker,
    required this.fallbackFacts,
  });

  /// The diagnostics directory, where every part below keeps its files.
  final Directory directory;

  /// The sink that writes the log ring to `app.log`.
  final LogFileSink logSink;

  /// Where the crash records are kept: the store error capture records to.
  final CrashStore crashStore;

  /// The count of the launches that did not finish starting, which this launch
  /// has read and raised (`evaluate`) and resets once it has started.
  final SafeStart safeStart;

  /// What this launch does about extensions, as [safeStart] decided it.
  final SafeStartDecision decision;

  /// How the runs before this one ended, over the same [marker].
  final ExitReasonReader exitReasons;

  /// The unclean-exit marker: there while the app is in the foreground.
  final UncleanExitMarker marker;

  /// Whether the launch began on stand-in device facts, because the real ones
  /// did not answer in time or failed (decision 30): the facts the last read
  /// that answered saved, or bootstrap's stand-in. A read that answers later
  /// is adopted, and logs a line of its own (Ruling P1).
  final bool fallbackFacts;
}

/// The diagnostics of this run.
///
/// Bootstrap sets them up before the first frame and overrides this provider
/// with them. Until then the provider throws an [UnimplementedError], which a
/// reader gets wrapped in Riverpod's `ProviderException`.
@Riverpod(keepAlive: true)
AppDiagnostics appDiagnostics(Ref ref) => throw UnimplementedError(
  'appDiagnosticsProvider is overridden at start-up',
);
