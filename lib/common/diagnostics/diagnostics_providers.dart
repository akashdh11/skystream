import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/logger/app_logger.dart' show appLogRing;

part 'diagnostics_providers.g.dart';

/// Where the app keeps its crash records.
///
/// Start-up opens the store in the diagnostics folder and overrides this
/// provider with it. Until then the provider throws an [UnimplementedError],
/// which a reader gets wrapped in Riverpod's `ProviderException`.
@Riverpod(keepAlive: true)
CrashStore crashStore(Ref ref) =>
    throw UnimplementedError('crashStoreProvider is overridden at start-up');

/// What this launch does about extensions, as the safe-start check decided it.
///
/// Start-up overrides this provider with the decision. Until then the provider
/// throws an [UnimplementedError], which a reader gets wrapped in Riverpod's
/// `ProviderException`.
@Riverpod(keepAlive: true)
SafeStartDecision safeStartDecision(Ref ref) => throw UnimplementedError(
  'safeStartDecisionProvider is overridden at start-up',
);

/// The ring that holds the newest log entries: [appLogRing], which the app's
/// logger adds to.
@Riverpod(keepAlive: true)
LogRing logRing(Ref ref) => appLogRing;

/// Where a supervised worker's uncaught error goes: the app's error capture,
/// which records, redacts and throttles it. The extension runtimes are handed
/// this.
///
/// `lib/common/` may not import `lib/app/`, where `reportWorkerError` lives, so
/// start-up overrides this provider with it. Until then the provider throws an
/// [UnimplementedError], which a reader gets wrapped in Riverpod's
/// `ProviderException`.
@Riverpod(keepAlive: true)
WorkerErrorReporter workerErrorReporter(Ref ref) => throw UnimplementedError(
  'workerErrorReporterProvider is overridden at start-up',
);
