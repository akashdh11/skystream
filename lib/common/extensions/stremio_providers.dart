import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart' show StremioRuntime;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider, extensionSchedulerProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

part 'stremio_providers.g.dart';

/// Stremio's runtime (plan 2G-7): the add-ons the person installed, the two
/// built-ins, and every call to them, on [extensionSchedulerProvider]'s
/// `http` lane.
///
/// - **Its HTTP** is [AppExtensionHttp] over `skyDioProvider`'s client, read
///   at each request, never kept: the client is built again when a provider
///   it rests on changes. Its bot-check clearance is [AppClearanceAccess].
/// - **Its caches** follow the device's RAM class ([deviceFactsProvider]):
///   late facts of another class build the runtime again, closing the old
///   one, and start-up gives the new one its add-ons.
/// - **It has no switch**: Stremio is always on.
/// - **A launch that leaves extensions out** (safe start,
///   `SafeStartDecision.skipExtensions`) gets a runtime closed from the
///   start: it sends no request, and every call on it fails
///   `ExtensionCancelled`.
///
/// Start-up registers the installed add-ons once the data layer is ready,
/// and puts it in `runtimeHubProvider`'s hub. It is closed when the provider
/// is disposed or built again.
@Riverpod(keepAlive: true)
StremioRuntime stremioRuntime(Ref ref) {
  final runtime = StremioRuntime(
    scheduler: ref.watch(extensionSchedulerProvider),
    http: AppExtensionHttp(() => ref.read(skyDioProvider)),
    clearance: const AppClearanceAccess(),
    ramClass: ref.watch(deviceFactsProvider.select((facts) => facts.ramClass)),
    log: ref.watch(extensionLogProvider),
  );
  ref.onDispose(runtime.close);
  if (ref.read(safeStartDecisionProvider).skipExtensions) {
    // This launch follows several that never finished starting, and leaves
    // extensions out: nothing is asked of any add-on.
    unawaited(runtime.close());
  }
  return runtime;
}
