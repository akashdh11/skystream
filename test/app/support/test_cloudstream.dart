// CloudStream for the tests of the app's wiring (plan 2F-8), which build the
// app or its start-up but run no plugin: a runtime that starts no engine, a
// plugin store with nothing installed, and failure rows kept in memory, which
// the CloudStream join clears (plan 2H-7), and the SkyStream join writes and
// clears (plan 2J-5).
import 'dart:async' show Completer, unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureRecord,
        ExtensionFailureStore,
        ExtensionPluginRecord,
        ExtensionPluginStore;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamRuntime, CloudStreamWeb, Cs3EngineStarter;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;

import '../../support/no_stream_addresses.dart';

/// A real runtime, in place of `cloudStreamRuntimeProvider`'s, for a test of
/// what the app does with it: on the app's scheduler, sized from the device
/// facts, and closed with the provider.
///
/// Its starter throws, so it starts no engine, unless it is given
/// [startEngine]. It touches no disk and no database: its failure rows go to
/// a fake that only a failed load reaches, and its stream addresses to one
/// that only a provider's links reach. It has no web port, so it sets up no
/// clearance, unless it is given [web].
CloudStreamRuntime testCloudStreamRuntime(
  Ref ref, {
  Cs3EngineStarter? startEngine,
  ExtensionFailureStore? failures,
  CloudStreamWeb? web,
}) {
  final runtime = CloudStreamRuntime(
    scheduler: ref.read(extensionSchedulerProvider),
    startEngine:
        startEngine ??
        () => throw StateError('no CloudStream engine in these tests'),
    addresses: NoStreamAddresses(),
    failures: failures ?? _NoFailures(),
    appVersion: 'test',
    ramClass: ref.read(deviceFactsProvider).ramClass,
    web: web,
  );
  ref.onDispose(() => unawaited(runtime.close()));
  return runtime;
}

/// The plugin store of a test with no plugin installed: its bulk read finds
/// none, its watch (Nuvio's choice rows, plan 2E-7) holds none, and anything
/// else fails the test.
final class NoInstalledPlugins extends Fake implements ExtensionPluginStore {
  @override
  Future<List<(ExtensionPluginRecord, String?)>> installedWithDetails(
    ExtensionSystem system,
  ) async => const [];

  // Stream.value([]): a drift stream under fake time holds the database's
  // close, and the CloudStream start-up group hung without this.
  @override
  Stream<List<ExtensionPluginRecord>> watch(ExtensionSystem system) =>
      Stream.value(const []);
}

/// The extensions' failure rows, which only a failed load writes.
final class _NoFailures extends Fake implements ExtensionFailureStore {}

/// The extensions' failure rows of a test that has no database, kept in
/// memory by plugin and kind, as the store keeps them: what a CloudStream
/// join clears (plan 2H-7), and what the SkyStream join writes, lists and
/// clears of its `load` rows (plan 2J-5). Anything else fails the test.
final class MemoryFailureStore extends Fake implements ExtensionFailureStore {
  /// The rows: each one's message, by plugin and kind.
  final rows = <(ExtensionId, String), String>{};

  /// Each clear asked for: the plugin, and the kind or none.
  final clears = <(ExtensionId, String?)>[];

  /// While set, each [record] waits for it before it writes: a write already
  /// begun lands when the hold is released.
  Completer<void>? holdRecords;

  /// How many [record]s are waiting for [holdRecords].
  int recordsWaiting = 0;

  @override
  Future<void> record(
    ExtensionId id,
    String kind,
    String message, {
    String? appVersion,
    bool ifNone = false,
  }) async {
    if (holdRecords case final hold?) {
      recordsWaiting++;
      await hold.future;
      recordsWaiting--;
    }
    if (ifNone && rows.containsKey((id, kind))) return;
    rows[(id, kind)] = message;
  }

  @override
  Future<bool> has(ExtensionId id, {required String kind}) async =>
      rows.containsKey((id, kind));

  @override
  Future<void> clear(ExtensionId id, {String? kind}) async {
    clears.add((id, kind));
    rows.removeWhere(
      (key, _) => key.$1 == id && (kind == null || key.$2 == kind),
    );
  }

  /// The rows of [system], or of every system, each failed once, at the
  /// epoch: this store keeps no time.
  @override
  Future<List<ExtensionFailureRecord>> list({ExtensionSystem? system}) async =>
      [
        for (final MapEntry(key: (id, kind), value: message) in rows.entries)
          if (system == null || id.system == system)
            ExtensionFailureRecord(
              id: id,
              kind: kind,
              message: message,
              failedAt: DateTime.utc(1970),
              attempts: 1,
            ),
      ];
}
