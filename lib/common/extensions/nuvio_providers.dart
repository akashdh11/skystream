import 'dart:async';
import 'dart:io' show Directory;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart' show AppSecrets, PrefKeys, Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show NuvioCodeStore, NuvioRuntime, NuvioSettingsVault;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        nuvioSettingsStoreProvider,
        preferencesProvider,
        secureStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider, extensionSchedulerProvider, jsPoolProvider;
import 'package:skystream/common/extensions/nuvio_passwords.dart'
    show nuvioPasswordsFoundProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

part 'nuvio_providers.g.dart';

/// Nuvio's runtime (plan 2E-7): the scrapers of the repositories the person
/// added, each run in a fresh `nuvio` slot of [jsPoolProvider]'s pool, on
/// [extensionSchedulerProvider]'s `js` lane.
///
/// - **Its HTTP** is [AppExtensionHttp] over `skyDioProvider`'s client, read
///   at each request, never kept. The pool's own bridge carries the app's
///   HTTP, clearance and log to every slot, so a scraper's requests and
///   bot checks go through the app's too.
/// - **Its code** is [nuvioCodeStoreProvider]'s, kept where v2 kept it,
///   `<support>/nuvio_plugins/` (Ruling 2E-11), so the files v2 fetched are
///   used in place. The catalog prunes the same store, so a run's hold on
///   its file is seen by the prune (Ruling 2H-16).
/// - **Its TMDB key** is read at each run, as v2's `effectiveNuvioTmdbKey`
///   read it: `PrefKeys.nuvioTmdbApiKey` when set and not blank, else the
///   app's own key. It is a secret: it is never logged.
/// - **Its platform** is the name v2's repository matched a scraper's
///   platforms against (`android`, `ios`, `macos`, `windows`, `linux`).
/// - **Its caches** follow the device's RAM class ([deviceFactsProvider]):
///   late facts of another class build the runtime again, closing the old
///   one, and start-up hands its registry on to the new one.
/// - **Its switch** (`PrefKeys.nuvioEnabled`) reaches it through
///   `setEnabled`, as it stands and on each change: off, no scraper is run.
/// - **The passwords it can't read any more** go to
///   [nuvioPasswordsFoundProvider] as it finds them.
/// - **A launch that leaves extensions out** (safe start,
///   `SafeStartDecision.skipExtensions`) gets a runtime closed from the
///   start: it opens no slot and sends no request, and every call on it
///   fails `ExtensionCancelled`.
///
/// Start-up registers the repositories and the person's choices once the
/// data layer is ready, and puts it in `runtimeHubProvider`'s hub. It is
/// closed when the provider is disposed or built again.
@Riverpod(keepAlive: true)
NuvioRuntime nuvioRuntime(Ref ref) {
  final scheduler = ref.watch(extensionSchedulerProvider);
  final log = ref.watch(extensionLogProvider);
  final prefs = ref.watch(preferencesProvider);
  final http = AppExtensionHttp(() => ref.read(skyDioProvider));
  final runtime = NuvioRuntime(
    pool: ref.watch(jsPoolProvider),
    scheduler: scheduler,
    http: http,
    vault: ref.watch(nuvioSettingsVaultProvider),
    code: ref.watch(nuvioCodeStoreProvider),
    tmdbKey: () => nuvioTmdbKeyOf(prefs),
    platform: nuvioPlatformName(),
    ramClass: ref.watch(deviceFactsProvider.select((facts) => facts.ramClass)),
    log: log,
  );
  ref.onDispose(runtime.close);
  if (ref.read(safeStartDecisionProvider).skipExtensions) {
    // This launch follows several that never finished starting, and leaves
    // extensions out: no scraper runs, and nothing is asked.
    unawaited(runtime.close());
    return runtime;
  }
  // The stream's first value comes a moment later, so the switch as it
  // stands is applied now.
  if (!prefs.peek(PrefKeys.nuvioEnabled)) runtime.setEnabled(false);
  final switched = prefs
      .watch(PrefKeys.nuvioEnabled)
      .listen(runtime.setEnabled);
  ref.onDispose(switched.cancel);
  final passwords = ref.read(nuvioPasswordsFoundProvider.notifier);
  final found = runtime.withoutPasswordChanged.listen(
    (_) => passwords.take(runtime.withoutPassword),
  );
  ref.onDispose(found.cancel);
  return runtime;
}

/// Nuvio's code store (Ruling 2H-16): each scraper's code, in v2's folder,
/// `<support>/nuvio_plugins/` (Ruling 2E-11), fetched through the app's
/// HTTP ([AppExtensionHttp] over `skyDioProvider`'s client, read at each
/// request) on [extensionSchedulerProvider]'s `http` lane.
///
/// It is one for the app, kept alive: [nuvioRuntimeProvider]'s runtime reads
/// its code from it, and Nuvio's catalog prunes it and deletes a removed
/// repository's files in it, so the holds a run takes, and the fetches in
/// flight, are the ones a prune leaves alone. A runtime built again (a new
/// RAM class, say) reads the same store.
@Riverpod(keepAlive: true)
NuvioCodeStore nuvioCodeStore(Ref ref) => NuvioCodeStore(
  Directory(
    p.join(ref.watch(appSupportDirectoryProvider).path, 'nuvio_plugins'),
  ),
  http: AppExtensionHttp(() => ref.read(skyDioProvider)),
  scheduler: ref.watch(extensionSchedulerProvider),
  log: ref.watch(extensionLogProvider),
);

/// What is saved for Nuvio's scrapers, their passwords encrypted with a key that
/// lies in [secureStoreProvider]'s store (6G-R1).
///
/// It is one for the app, kept alive, since it alone makes that key:
/// [nuvioRuntimeProvider]'s runtime reads and saves through it, and Nuvio's
/// catalog has it encrypt what v2 left in the clear, and clear what of that no
/// repository shares any more. It asks the store for nothing until something is
/// encrypted, or has to be.
///
/// Android's store answers a write before it is on the disk
/// (`SharedPreferences.apply`, which writes a tenth of a second later). So a new
/// key rests there before anything is encrypted with it: an app that is killed
/// in between must not leave a password that nothing reads.
@Riverpod(keepAlive: true)
NuvioSettingsVault nuvioSettingsVault(Ref ref) {
  final secrets = ref.watch(secureStoreProvider);
  return NuvioSettingsVault(
    secrets: secrets,
    rows: ref.watch(nuvioSettingsStoreProvider),
    keyMayHide: () => secrets is AppSecrets && secrets.copiesFailed,
    newKeyRests: defaultTargetPlatform == TargetPlatform.android
        ? const Duration(seconds: 1)
        : Duration.zero,
    log: ref.watch(extensionLogProvider),
  );
}

/// The TMDB key a Nuvio run uses (v2's `effectiveNuvioTmdbKey`): the one the
/// person set for Nuvio when it is not blank, else the app's own.
///
/// It is read each time, so a key set while the app runs is the next run's.
/// The value is a secret: callers never log it.
String nuvioTmdbKeyOf(Preferences prefs) {
  final own = prefs.peek(PrefKeys.nuvioTmdbApiKey)?.trim() ?? '';
  return own.isNotEmpty ? own : TmdbConfig.apiKey;
}

/// The name a scraper's `supportedPlatforms` and `disabledPlatforms` are
/// matched against, as v2's repository computed it (Nuvio's
/// `currentPluginPlatform()`).
String nuvioPlatformName() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    TargetPlatform.macOS => 'macos',
    TargetPlatform.windows => 'windows',
    TargetPlatform.linux => 'linux',
    TargetPlatform.fuchsia => 'fuchsia',
  };
}
