import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show IdleScheduler;

part 'idle_scheduler_provider.g.dart';

/// What features and packages schedule deferred work through: the app's idle
/// scheduler, which runs one task at a time while the app is idle.
///
/// `lib/app` owns the scheduler (`AppIdleScheduler`), and `lib/common` may not
/// import it, so this provider only names the seam. Start-up overrides it with
/// the app's scheduler. Until then the provider throws an [UnimplementedError],
/// which a reader gets wrapped in Riverpod's `ProviderException`.
@Riverpod(keepAlive: true)
IdleScheduler idleScheduler(Ref ref) => throw UnimplementedError(
  'idleSchedulerProvider is overridden by lib/app at start-up',
);
