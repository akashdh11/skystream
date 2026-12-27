/// The compatibility suite's device rig (plan 2K, Task 2K-8; Rulings 2K-4,
/// 2K-26 and 2K-27): the app's real providers in a container of the suite's
/// own, over a temporary support folder, as the CloudStream runtime suite
/// builds one (`integration_test/cloudstream/cloudstream_runtime_test.dart`),
/// and the loopback server the suite's own data is on.
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show CancelToken, Options, ResponseType;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart' show SafeStartDecision;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_extensions/sky_extensions.dart' show StremioBuiltIns;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        databaseClosesProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider, readDeviceFacts;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHookProvider, dohResolverProvider, skyDioProvider;

import '../support/bare_container.dart' show NoClearanceHook, SuiteDohResolver;
import '../support/plain_app.dart' show plainCatalogFetcher;
import 'compat_rows.dart' show attachJoins;
import 'compat_set.dart' show compatTests;

/// How long the network probe waits for Cinemeta's manifest (Ruling 2K-4).
const _probeBound = Duration(seconds: 15);

/// The app's providers in the suite's own container, over a temporary
/// support folder (Ruling 2K-4), as cloudstream_runtime_test.dart:950-1064
/// builds one, with the plain catalog fetcher and the three joins.
///
/// The app's real providers are built: the four runtimes, their catalogs,
/// the JS pool, the database (in the support folder), the stores and the
/// app's own client. The overrides stand where start-up gives a value, or
/// where the app would read its own data:
/// - the device's facts, read as start-up reads them;
/// - the support folder, a fresh temporary folder, where the database and
///   every system's files live;
/// - a normal safe start, and a worker-error recorder ([workerErrors]);
/// - DoH off, or on by the suite's define ([SuiteDohResolver]), a clearance hook
///   with nothing to load ([NoClearanceHook]), and CloudStream's catalog
///   reaching the test's own servers over http ([plainCatalogFetcher]);
/// - the preferences, which start-up opens: an empty store in memory, never
///   the app's own, whose platform instance is put back after, as the JS
///   pool's rig replaces it.
///
/// **The clearance's singleton is left unset.** The app's clearance hook is
/// what sets it up, and [NoClearanceHook] never does: CloudStream's web port
/// waits on the hook's `ready`, and before its set-up the singleton reads
/// nothing and writes nothing. So, unlike the JS pool's rig, this one imports
/// none of the clearance's legacy files and keeps no clearance at all.
///
/// SkyStream's, Nuvio's and Stremio's joins are attached as start-up attaches
/// them ([attachJoins]); a CloudStream row registers its install itself
/// (Ruling 2K-27). The app's version is read before any runtime is built, as
/// start-up reads it: CloudStream's runtime built before it is built again
/// once it is known, dropping what a row registered on it.
///
/// [open] adds to its undo what takes each part back, as it is made: the
/// joins first, then the runtimes and the pool, so their workers and the
/// engine stop before the folder goes, then the container and its database,
/// the preferences' platform instance, the server, and the folder.
final class CompatRig {
  CompatRig._(this.container, this.server, this.dns, this._workerErrors);

  /// The rig, opened as [open] opens it, but only under the suite's define
  /// ([compatTests], `COMPAT_E2E`): null without it, having set nothing up,
  /// added nothing to [undo] and started no server (Ruling 2K-41, m1). So
  /// CI's smoke, which starts every device suite, sets nothing up here.
  static Future<CompatRig?> openUnderGate(
    List<Future<void> Function()> undo, {
    required Set<String> plain,
  }) async {
    if (!compatTests) return null;
    return open(undo, plain: plain);
  }

  /// Opens the rig, and adds to [undo] what undoes each part, as it is made.
  ///
  /// [plain] is the origins (`host:port`) CloudStream's catalog reaches over
  /// http, read at each request: the suite gives the fixture's and the
  /// fetched set's, and the rig adds its own [server]'s.
  static Future<CompatRig> open(
    List<Future<void> Function()> undo, {
    required Set<String> plain,
  }) async {
    final facts = await readDeviceFacts();
    final support = await Directory.systemTemp.createTemp('compat_test_');
    undo.add(() async {
      try {
        await support.delete(recursive: true);
      } on FileSystemException {
        // Left for the system's own sweep of its temporary folder.
      }
    });
    final server = await TestHttpServer.start();
    undo.add(server.close);
    plain.add(server.base.authority);

    // The preferences, which start-up opens: an empty store in memory, never
    // the app's own, where the catalogs read the person's switches. The
    // platform's own instance is put back once the container has gone.
    final platform = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    undo.add(() async {
      SharedPreferencesAsyncPlatform.instance = platform;
    });
    final preferences = await Preferences.open();

    final workerErrors = <String>[];
    final dns = SuiteDohResolver();
    undo.add(dns.close);
    final container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(facts),
        appSupportDirectoryProvider.overrideWithValue(support),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        workerErrorReporterProvider.overrideWithValue(
          (worker, error, stack) => workerErrors.add(worker),
        ),
        dohResolverProvider.overrideWithValue(dns),
        clearanceHookProvider.overrideWithValue(const NoClearanceHook()),
        plainCatalogFetcher(plain),
        preferencesProvider.overrideWithValue(preferences),
      ],
    );
    undo.add(() async {
      final closes = container.read(databaseClosesProvider);
      // The runtimes, then the pool, close first, so the engine and the
      // workers stop and let go of their files before the folder goes.
      if (container.read(cloudStreamRuntimeProvider.exists)) {
        await container.read(cloudStreamRuntimeProvider).close();
      }
      if (container.read(nuvioRuntimeProvider.exists)) {
        await container.read(nuvioRuntimeProvider).close();
      }
      if (container.read(stremioRuntimeProvider.exists)) {
        await container.read(stremioRuntimeProvider).close();
      }
      if (container.read(skyStreamRuntimeProvider.exists)) {
        await container.read(skyStreamRuntimeProvider).close();
      }
      if (container.read(jsPoolProvider.exists)) {
        await container.read(jsPoolProvider).close();
      }
      container.dispose();
      await closes.settle(const Duration(seconds: 10));
    });

    // The version first, as start-up reads it: a runtime built before it is
    // built again once it is known.
    await container.read(keptAppVersionProvider.future);

    undo.add(attachJoins(container));
    return CompatRig._(container, server, dns, workerErrors);
  }

  /// The app's providers: its catalogs, joins and runtimes among them.
  final ProviderContainer container;

  /// The loopback server the suite's own data is on: the fixture's
  /// repository, the template's, the set's listing and manifests.
  final TestHttpServer server;

  /// The app's resolver: it counts the hosts CloudStream's engine asks for.
  final SuiteDohResolver dns;

  final List<String> _workerErrors;

  /// The worker of each crash report the app's reporter heard, in order.
  List<String> get workerErrors => List.unmodifiable(_workerErrors);

  /// Whether the network is up: Cinemeta's manifest answered, through the
  /// container's own client, within 15 s, as a JSON object (Ruling 2K-4). No
  /// answer in time, an error, or a page that is no manifest (a captive
  /// portal's) is no network.
  Future<bool> networkUp() async {
    final cancel = CancelToken();
    try {
      final response = await container
          .read(skyDioProvider)
          .get<String>(
            StremioBuiltIns.cinemetaUrl,
            options: Options(responseType: ResponseType.plain),
            cancelToken: cancel,
          )
          .timeout(_probeBound);
      final body = response.data;
      return response.statusCode == HttpStatus.ok &&
          body != null &&
          jsonDecode(body) is Map<String, Object?>;
    } on Exception {
      // Past the bound the request is still out: it goes.
      cancel.cancel();
      return false;
    }
  }
}
