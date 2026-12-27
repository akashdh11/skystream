// A JS pool for the tests of the app's wiring (plan 2D-13), which build the app
// or its start-up but run no plugin, and the runtimes on it that run none:
// Nuvio's (plan 2E-7) and SkyStream's (plan 2H-5).
import 'dart:async' show unawaited;
import 'dart:io' show Directory;

import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:sky_data/sky_data.dart'
    show ExtensionDataStore, ExtensionFailureStore, NuvioSettingsStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionHttp,
        JsBytecodeCache,
        JsPool,
        MainBridge,
        NuvioCodeStore,
        NuvioRuntime,
        NuvioSettingsVault,
        SkyStreamRuntime;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider;

import '../../support/memory_secure_store.dart';
import '../../support/no_stream_addresses.dart';

/// A real pool, in place of `jsPoolProvider`'s, for a test of what the app does
/// with it: sized from the device facts, on the app's scheduler, with the app's
/// ports, and closed with the provider.
///
/// It starts no worker until a slot is asked of it, and touches no disk and no
/// database: its stores are fakes that no test reaches, since only a slot uses
/// them, and its HTTP has no client unless it is given [http]. So it brings no
/// second app database beside the one a test's data layer opens. It has no
/// bytecode cache unless it is given [cache].
///
/// A test that runs a plugin gives it [data], the plugins' storage over the
/// test's own database: a slot reads its preferences from it as it opens
/// (plan 2J-6). One whose plugin asks a site gives it [http] too, the
/// bridge's client, which a plugin's `http_get` goes through (plan 2K-2).
JsPool testJsPool(
  Ref ref, {
  JsBytecodeCache? cache,
  ExtensionDataStore? data,
  ExtensionHttp? http,
}) {
  final pool = JsPool(
    scheduler: ref.read(extensionSchedulerProvider),
    limits: ref.read(deviceFactsProvider).limits,
    bridge: MainBridge(
      http:
          http ??
          AppExtensionHttp(
            () => throw StateError('no HTTP client in these tests'),
          ),
      clearance: const AppClearanceAccess(),
      data: data ?? _NoExtensionData(),
    ),
    failures: _NoFailures(),
    reportError: (worker, error, stack) {},
    cache: cache,
  );
  ref.onDispose(() => unawaited(pool.close()));
  return pool;
}

/// The plugins' storage and preferences, which only a slot reads or writes.
final class _NoExtensionData extends Fake implements ExtensionDataStore {}

/// The settings of Nuvio's scrapers, which only a run of one reads.
final class _NoNuvioSettings extends Fake implements NuvioSettingsStore {}

/// The extensions' failure rows, which only a slot's failure writes.
final class _NoFailures extends Fake implements ExtensionFailureStore {}

/// A real Nuvio runtime, in place of `nuvioRuntimeProvider`'s, for a test of
/// what the app does with it (plan 2E-7): on the app's scheduler and pool, over
/// [http] (one that has no client unless given), sized from the device facts,
/// and closed with the provider. It runs no scraper: its stores are fakes that
/// no test reaches, and its code folder is never read.
NuvioRuntime testNuvioRuntime(Ref ref, {ExtensionHttp? http}) {
  final port =
      http ??
      AppExtensionHttp(() => throw StateError('no HTTP client in these tests'));
  final scheduler = ref.read(extensionSchedulerProvider);
  final runtime = NuvioRuntime(
    pool: ref.read(jsPoolProvider),
    scheduler: scheduler,
    http: port,
    vault: NuvioSettingsVault(
      secrets: MemorySecureStore(),
      rows: _NoNuvioSettings(),
    ),
    code: NuvioCodeStore(
      Directory('${Directory.systemTemp.path}/nuvio_test_unused'),
      http: port,
      scheduler: scheduler,
    ),
    tmdbKey: () => '',
    platform: 'android',
    ramClass: ref.read(deviceFactsProvider).ramClass,
  );
  ref.onDispose(() => unawaited(runtime.close()));
  return runtime;
}

/// A real SkyStream runtime, in place of `skyStreamRuntimeProvider`'s, for a
/// test of what the app does with it (plan 2H-5): over the app's pool,
/// built again with it as the app's is, and closed with the provider. It runs
/// no plugin: its store and its stream addresses are fakes that no test
/// reaches, since only a plugin's call uses them.
SkyStreamRuntime testSkyStreamRuntime(Ref ref) {
  final runtime = SkyStreamRuntime(
    pool: ref.watch(jsPoolProvider),
    data: _NoExtensionData(),
    addresses: NoStreamAddresses(),
    clearance: const AppClearanceAccess(),
  );
  ref.onDispose(() => unawaited(runtime.close()));
  return runtime;
}
