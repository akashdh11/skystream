import 'dart:async';
import 'dart:io' show Directory;

import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        extensionDataStoreProvider,
        extensionFailureStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/extensions/app_stream_addresses.dart';
import 'package:skystream/common/net/local_proxy_provider.dart'
    show localProxyProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart';

part 'extension_providers.g.dart';

/// The extension runtime's log: a warning goes to the app log as a warning,
/// every other line as information.
@Riverpod(keepAlive: true)
ExtensionLog extensionLog(Ref ref) =>
    (line, {bool warning = false}) =>
        warning ? talker.warning(line) : talker.info(line);

/// The one scheduler of extension calls, sized from the device facts.
///
/// When late device facts arrive the scheduler is resized, never rebuilt: a
/// call that waits in its queue stays there.
@Riverpod(keepAlive: true)
ExtensionScheduler extensionScheduler(Ref ref) {
  LaneLimits lanesOf(DeviceFacts facts) =>
      LaneLimits.forDevice(facts.limits, facts.ramClass);
  final scheduler = LaneScheduler(
    limits: lanesOf(ref.read(deviceFactsProvider)),
    log: ref.read(extensionLogProvider),
  );
  ref.listen(deviceFactsProvider, (_, next) => scheduler.resize(lanesOf(next)));
  ref.onDispose(scheduler.close);
  return scheduler;
}

/// The hub that holds every extension runtime and tells each of the app's
/// memory and lifecycle signals.
@Riverpod(keepAlive: true)
RuntimeHub runtimeHub(Ref ref) {
  final hub = RuntimeHub(log: ref.read(extensionLogProvider));
  ref.onDispose(hub.close);
  return hub;
}

/// The pool of JS worker isolates where SkyStream's plugins run (plan 2D),
/// each in a runtime of its own, on [extensionSchedulerProvider]'s `js` lane.
///
/// - **Its size** is the device facts' limits: `jsConcurrency` workers, and
///   each runtime's memory from `jsHeapStartMb` up to `jsHeapSafeMaxMb`. Late
///   facts resize it, and never rebuild it, while something holds it: start-up
///   does, for the session.
/// - **Its bridge** answers what the plugins ask of the app, through the app's
///   own ports: HTTP on `skyDioProvider`'s client ([AppExtensionHttp]), the
///   bot-check clearance ([AppClearanceAccess]), and their storage and
///   preferences in [extensionDataStoreProvider]. It is the one bridge:
///   [skyStreamRuntimeProvider]'s runtime takes it from the pool
///   (Ruling 2D-49).
/// - **Its compiled scripts** are kept in `<support>/extensions/cache/js/`
///   (Ruling 2D-10). Start-up sweeps them when the app is idle
///   (Ruling 2D-38).
/// - **Its failures** go to [extensionFailureStoreProvider], and a worker's
///   crash to `workerErrorReporterProvider`.
/// - **A plugin's console** goes to the app log at debug level, as in v2,
///   already cut and limited in its worker (Ruling 2D-51).
/// - **A launch that leaves extensions out** (safe start,
///   `SafeStartDecision.skipExtensions`) gets a pool closed from the start: it
///   opens no slot and starts no worker, and every call on it fails
///   `ExtensionCancelled`, which is no plugin's failure and is never stored.
///
/// Start-up puts it in [runtimeHubProvider]'s hub, which tells it the app's
/// memory pressure and lifecycle. It is closed when the provider is disposed.
@Riverpod(keepAlive: true)
JsPool jsPool(Ref ref) {
  final log = ref.read(extensionLogProvider);
  final pool = JsPool(
    scheduler: ref.watch(extensionSchedulerProvider),
    limits: ref.read(deviceFactsProvider).limits,
    bridge: MainBridge(
      // Read at each request, never kept: the client is built again when a
      // provider it rests on changes.
      http: AppExtensionHttp(() => ref.read(skyDioProvider)),
      clearance: const AppClearanceAccess(),
      data: ref.watch(extensionDataStoreProvider),
      log: log,
    ),
    failures: ref.watch(extensionFailureStoreProvider),
    reportError: ref.read(workerErrorReporterProvider),
    log: log,
    // A plugin's own console, at debug level, as v2 logged it (Ruling 2D-51).
    debugLog: (line) => talker.debug(line),
    cache: ref.watch(jsBytecodeCacheProvider),
  );
  ref.listen(deviceFactsProvider, (_, next) => pool.resize(next.limits));
  ref.onDispose(pool.close);
  if (ref.read(safeStartDecisionProvider).skipExtensions) {
    // This launch follows several that never finished starting, and leaves
    // extensions out: no slot opens on it.
    unawaited(pool.close());
  }
  return pool;
}

/// The registry of SkyStream's plugins over [jsPoolProvider]'s pool (plan
/// 2D-12): each plugin a package with one runtime slot, opened on its first
/// call, and the provider of each of its namespaces.
///
/// Its slots take their preference snapshots from the pool's own bridge
/// (Ruling 2D-49). Its plugins' special stream addresses resolve through the
/// local proxy ([AppStreamAddresses] over [localProxyProvider]), with their
/// sites' clearance
/// ([AppClearanceAccess]), and it keeps the dynamic plugins' providers lists
/// in [extensionDataStoreProvider]. A plugin loaded again (6D-R7) has its
/// `load` row in [extensionFailureStoreProvider].
///
/// It is closed when the provider is disposed: its running calls end
/// `ExtensionCancelled`. With the container, it closes before the pool it
/// stands on. When the pool is built again, which closes the old one first,
/// it is built again over the new pool, and closes then: on a closed pool,
/// its own close finds every slot closed already.
@Riverpod(keepAlive: true)
SkyStreamRuntime skyStreamRuntime(Ref ref) {
  final runtime = SkyStreamRuntime(
    pool: ref.watch(jsPoolProvider),
    data: ref.watch(extensionDataStoreProvider),
    addresses: AppStreamAddresses(proxy: ref.watch(localProxyProvider)),
    clearance: const AppClearanceAccess(),
    log: ref.read(extensionLogProvider),
    failures: ref.watch(extensionFailureStoreProvider),
  );
  ref.onDispose(runtime.close);
  return runtime;
}

/// Where SkyStream's installed plugins are (plan 2H-5, Ruling 2H-2):
/// `<support>/extensions/plugin`, each plugin in the folder its package
/// names, where v2 installed them and the v2 import found them. Start-up's
/// join names each registered plugin's folder under it, where its `plugin.js`
/// is read at its first load.
@Riverpod(keepAlive: true)
Directory skyStreamPluginRoot(Ref ref) => Directory(
  p.join(ref.watch(appSupportDirectoryProvider).path, 'extensions', 'plugin'),
);

/// Where the JS pool keeps its compiled scripts (Ruling 2D-10):
/// `<support>/extensions/cache/js/`, beside v2's plugin folders and inside
/// none of them. "Clear cache" empties it (plan 6F).
@Riverpod(keepAlive: true)
JsBytecodeCache jsBytecodeCache(Ref ref) => JsBytecodeCache(
  Directory(
    p.join(
      ref.watch(appSupportDirectoryProvider).path,
      'extensions',
      'cache',
      'js',
    ),
  ),
);
