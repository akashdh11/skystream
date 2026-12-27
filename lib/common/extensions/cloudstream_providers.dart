import 'dart:async';
import 'dart:io' show Directory;
import 'dart:ui' show Locale;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamPages, CloudStreamRuntime;
import 'package:skystream/common/app_info/app_version.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        databaseClosesProvider,
        extensionFailureStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/app_cloudstream_web.dart';
import 'package:skystream/common/extensions/app_stream_addresses.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider, extensionSchedulerProvider;
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/net/local_proxy_provider.dart'
    show localProxyProvider;
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHookProvider, dohResolverProvider;

part 'cloudstream_providers.g.dart';

/// The name a CloudStream worker's death is reported under: the client's
/// worker isolate's.
const String _engineWorker = 'cs3-engine';

/// Where CloudStream keeps its files: `<support>/extensions/cloudstream`,
/// where v2 kept them and the v2 import found them (Ruling 2C-8). Its
/// `plugins/` hold the installed `.cs3` files, which a row's `file` is
/// relative to, and its `engine/` the engine's data: converted plugins and
/// the plugins' own settings.
@Riverpod(keepAlive: true)
Directory cloudStreamRoot(Ref ref) => Directory(
  p.join(
    ref.watch(appSupportDirectoryProvider).path,
    'extensions',
    'cloudstream',
  ),
);

/// The pages a CloudStream plugin's screen shows on the JVM engines, the
/// desktops' and iOS's (plan 2F-11, Rulings 2F-13 and 2F-74): v2's
/// `ExtensionPages.shared`, each page in the app's own browser engine. On
/// Android none opens here: the plugin's own WebView shows instead.
///
/// [cloudStreamRuntimeProvider] hands them to the runtime, unless the launch
/// leaves extensions out: the runtime then has none, and answers a page
/// request at once. The screens' page views draw them, and start-up
/// (`lib/app/`) shows their toasts in them and gives them SkyStream's dialog
/// for a page's own.
///
/// Kept for the app's life, across the runtimes built again. When the
/// provider is disposed, its pages close, and it lets go of its listeners.
@Riverpod(keepAlive: true)
CloudStreamPages cloudStreamPages(Ref ref) {
  final pages = CloudStreamPages();
  ref.onDispose(() {
    unawaited(pages.closeAll());
    pages.dispose();
  });
  return pages;
}

/// CloudStream's runtime (plan 2F-8): the `.cs3` plugins, their one engine,
/// and every call to them, on [extensionSchedulerProvider]'s `cloudstream`
/// lane.
///
/// - **Its engine** starts on the first call that needs it, with
///   `Cs3Client.start` in `<support>/extensions/cloudstream/engine`
///   ([cloudStreamRootProvider]). A worker of the engine's client that dies
///   is reported through `workerErrorReporterProvider` by the client, with
///   its own error and stack; the runtime reports only an engine that
///   stopped by itself otherwise, so each death is reported once (Ruling
///   2F-49).
/// - **Its loaded set** follows the device's RAM class
///   ([deviceFactsProvider]): late facts of another class build the runtime
///   again, and start-up gives the new one its plugins.
/// - **Its failure rows** go to [extensionFailureStoreProvider], with the
///   app's version (`keptAppVersionProvider`), which start-up reads before it
///   builds the runtime: a runtime built before that is built again once the
///   version is known.
/// - **Its web port** is [AppCloudStreamWeb]: the app's language
///   (`appLocaleProvider`) and each change of it, the CloudStream rows of
///   [extensionRepositoryStoreProvider], and the bot-check clearance, set up
///   through the app's clearance hook (`clearanceHookProvider`).
/// - **The stream addresses** of its links are the local proxy's
///   ([AppStreamAddresses] over [localProxyProvider], Ruling 2F-34).
/// - **Its pages** are [cloudStreamPagesProvider]'s: the pages its plugins'
///   screens show on the JVM engines (plan 2F-11, Ruling 2F-74).
/// - **DNS over HTTPS** is the app's ([dohResolverProvider], plan NP-05): while
///   it is on, the engine's requests find their hosts through its resolver.
/// - **CloudStream's switch** (`PrefKeys.cloudStreamEnabled`) reaches it
///   through `setEnabled`, as it stands and on each change: off refuses its
///   calls and unloads its plugins (Ruling 2F-11).
/// - **A launch that leaves extensions out** (safe start,
///   `SafeStartDecision.skipExtensions`) gets a runtime closed from the
///   start, with no web port, no pages and no resolver: it starts no engine,
///   and every call on it fails `ExtensionCancelled`, which is no plugin's
///   failure and is never stored.
///
/// Start-up registers the installed plugins once the data layer is ready,
/// and puts it in `runtimeHubProvider`'s hub. It is closed when the provider
/// is disposed or built again: its calls then end `ExtensionCancelled`. On a
/// desktop the engine is a process of its own, so its close is one of those a
/// reset waits for ([databaseClosesProvider]).
@Riverpod(keepAlive: true)
CloudStreamRuntime cloudStreamRuntime(Ref ref) {
  final log = ref.read(extensionLogProvider);
  final reportError = ref.read(workerErrorReporterProvider);
  final dataDir = p.join(ref.watch(cloudStreamRootProvider).path, 'engine');
  final prefs = ref.watch(preferencesProvider);
  final skipExtensions = ref.read(safeStartDecisionProvider).skipExtensions;
  final runtime = CloudStreamRuntime(
    scheduler: ref.watch(extensionSchedulerProvider),
    startEngine: () => Cs3Client.start(
      dataDir: dataDir,
      onWorkerError: (error, stack) => reportError(_engineWorker, error, stack),
    ),
    addresses: AppStreamAddresses(
      proxy: skipExtensions ? null : ref.watch(localProxyProvider),
    ),
    failures: ref.watch(extensionFailureStoreProvider),
    appVersion:
        ref.watch(keptAppVersionProvider.select((version) => version.value)) ??
        '',
    ramClass: ref.watch(deviceFactsProvider.select((facts) => facts.ramClass)),
    log: log,
    reportError: reportError,
    web: skipExtensions ? null : _web(ref),
    pages: skipExtensions ? null : ref.watch(cloudStreamPagesProvider),
    doh: skipExtensions ? null : ref.watch(dohResolverProvider),
  );
  final closes = ref.watch(databaseClosesProvider);
  ref.onDispose(() => closes.add(runtime.close()));
  if (skipExtensions) {
    // This launch follows several that never finished starting, and leaves
    // extensions out: no engine starts.
    unawaited(runtime.close());
    return runtime;
  }
  // The stream's first value comes a moment later, so the switch as it
  // stands is applied now.
  if (!prefs.peek(PrefKeys.cloudStreamEnabled)) {
    unawaited(runtime.setEnabled(false));
  }
  final switched = prefs
      .watch(PrefKeys.cloudStreamEnabled)
      .listen((on) => unawaited(runtime.setEnabled(on)));
  ref.onDispose(switched.cancel);
  return runtime;
}

/// The engine's web port over the app: its language as it stands and as it
/// changes, without building the runtime again, its CloudStream
/// repositories, and its clearance's set-up.
AppCloudStreamWeb _web(Ref ref) {
  final repositories = ref.watch(extensionRepositoryStoreProvider);
  final clearance = ref.watch(clearanceHookProvider);
  var locale = ref.read(appLocaleProvider);
  final localeChanges = StreamController<Locale>.broadcast();
  ref
    ..listen<Locale>(appLocaleProvider, (_, next) {
      locale = next;
      localeChanges.add(next);
    })
    ..onDispose(localeChanges.close);
  return AppCloudStreamWeb(
    locale: () => locale,
    localeChanges: localeChanges.stream,
    repositoryRows: () => repositories.list(ExtensionSystem.cloudstream),
    clearanceReady: clearance.ready,
    log: ref.read(extensionLogProvider),
  );
}
