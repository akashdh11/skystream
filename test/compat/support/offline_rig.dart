// The compatibility suite's offline rig (plan 2K, Task 2K-7; Ruling 2K-3):
// the container the offline layer's rows run on (test/compat/), and the
// loopback server their data is on.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart'
    show Dio, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show AppDatabase;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, appSupportDirectoryProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHookProvider, dohSettingsStoreProvider, skyDioProvider;

import '../../../integration_test/compat/compat_rows.dart' show attachJoins;
import '../../../integration_test/support/bare_container.dart'
    show DefaultDohSettings, NoClearanceHook;
import '../../app/support/test_preferences.dart';

/// A phone with 4 GB, the middle class: the fixed facts the rows run under.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// The offline layer's rig (Ruling 2K-3): the app's real providers in a
/// container of their own, as `catalog_providers_test.dart` builds one, but
/// with the app's real client and its real JS pool:
/// - a database in memory (a new one each time the provider is built) and a
///   temporary support folder;
/// - a fixed 4 GB phone's device facts, and the stored preferences, empty;
/// - a normal safe start, a worker-error recorder ([workerErrors]), DoH off
///   ([DefaultDohSettings]) and a clearance hook with nothing to load
///   ([NoClearanceHook]), so the clearance's singleton is never set up;
/// - the host QuickJS library, `LIBQUICKJSC_TEST_PATH`, which tool/check.sh
///   sets;
/// - SkyStream's, Nuvio's and Stremio's joins attached as start-up attaches
///   them ([attachJoins]).
///
/// **One host** (Ruling 2K-34). The rows reach no host but [server], at two
/// layers:
/// - **the app's client** (`skyDioProvider`'s, which every runtime and
///   catalog asks through) refuses a request to any other before it goes;
/// - **plain sockets** (dart:io's `Socket.connect` and `Socket.startConnect`,
///   through `IOOverrides`) refuse a connection off the loopback interface.
///   The app's client connects through those (its DoH factory's
///   `Socket.startConnect`, then `SecureSocket.secure` over the socket), so
///   it is refused at both layers, each alone enough. `SecureSocket.connect`,
///   `RawSocket.connect` and a plain `HttpClient` over https open their
///   sockets beneath `IOOverrides` and pass this layer: none is in a row's
///   reach today (Ruling 2K-38, m1).
///
/// Each refused host is kept in [refusedHosts], by its name alone, so a case
/// pins that none was asked. flutter_test's binding answers every request
/// with a 400 and opens no connection, so [open] lifts that, for these real
/// loopback sockets, and puts it back after.
///
/// [open] runs inside a test, and registers what takes each part back as it
/// is made: the joins first, then the runtimes and the pool, so their
/// workers stop before the folder goes, then the container and its
/// databases, the server, the folder, and the network as it was. The app's
/// log, which prints outside a release build, is quiet meanwhile.
final class OfflineRig {
  OfflineRig._(this.container, this.server, this._workerErrors, this._refused);

  /// Opens the rig, its tear-downs registered.
  static Future<OfflineRig> open() async {
    TestWidgetsFlutterBinding.ensureInitialized();

    // The app's log goes through talker to debugPrint.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);

    // Real loopback sockets, and no other.
    final refused = <String>[];
    final mocked = HttpOverrides.current;
    final io = IOOverrides.current;
    HttpOverrides.global = null;
    IOOverrides.global = _LoopbackSockets(refused);
    addTearDown(() {
      HttpOverrides.global = mocked;
      IOOverrides.global = io;
    });

    final support = await Directory.systemTemp.createTemp('compat_offline_');
    addTearDown(() async {
      try {
        await support.delete(recursive: true);
      } on FileSystemException {
        // Left for the system's own sweep of its temporary folder.
      }
    });
    final server = await TestHttpServer.start();
    addTearDown(server.close);

    final workerErrors = <String>[];
    final databases = <AppDatabase>[];
    final container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(_phone),
        appSupportDirectoryProvider.overrideWithValue(support),
        appDatabaseProvider.overrideWith((ref) {
          final db = AppDatabase.memory();
          databases.add(db);
          return db;
        }),
        preferencesProvider.overrideWithValue(await testPreferences()),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        workerErrorReporterProvider.overrideWithValue(
          (worker, error, stack) => workerErrors.add(worker),
        ),
        dohSettingsStoreProvider.overrideWithValue(const DefaultDohSettings()),
        clearanceHookProvider.overrideWithValue(const NoClearanceHook()),
      ],
    );
    addTearDown(() async {
      // The runtimes, then the pool, close first, so their workers stop and
      // their cache writes end before the folder goes.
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
      for (final db in databases) {
        await db.close();
      }
    });

    // The app's client, as its provider builds it, each time it does, held
    // to the server.
    container.listen<Dio>(skyDioProvider, (_, dio) {
      if (dio.httpClientAdapter is _ServerOnly) return;
      dio.httpClientAdapter = _ServerOnly(
        dio.httpClientAdapter,
        server.base,
        refused,
      );
    }, fireImmediately: true);

    final detach = attachJoins(container);
    addTearDown(detach);
    return OfflineRig._(container, server, workerErrors, refused);
  }

  /// The app's providers, its catalogs, joins and runtimes among them.
  final ProviderContainer container;

  /// The loopback server the rows' data is on: the one host they reach.
  final TestHttpServer server;

  final List<String> _workerErrors;
  final List<String> _refused;

  /// The worker of each crash report the app's reporter heard, in order.
  List<String> get workerErrors => List.unmodifiable(_workerErrors);

  /// Every host a request or a connection was refused for, in order: by its
  /// name alone, never its address, which can hold a key.
  List<String> get refusedHosts => List.unmodifiable(_refused);
}

/// The app's client's adapter, held to one server, [_base]'s host and port:
/// a request to any other fails before it goes, its host kept in
/// [_refused]. The failure is no outage (no socket's error), so the client
/// sends it no second time.
final class _ServerOnly implements HttpClientAdapter {
  _ServerOnly(this._adapter, this._base, this._refused);

  final HttpClientAdapter _adapter;
  final Uri _base;
  final List<String> _refused;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final url = options.uri;
    if (url.host != _base.host || url.port != _base.port) {
      _refused.add(url.host);
      return Future.error(_Refused(url.host));
    }
    return _adapter.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => _adapter.close(force: force);
}

/// Plain sockets held to the loopback interface: a `Socket.connect` or
/// `Socket.startConnect` anywhere else is refused before it starts, its host
/// kept in [_refused]. The app's client connects through them, so it is
/// refused here as well as at its adapter. A `SecureSocket.connect`, a
/// `RawSocket.connect` or a plain `HttpClient` over https opens its socket
/// beneath `IOOverrides`, unseen.
final class _LoopbackSockets extends IOOverrides {
  _LoopbackSockets(this._refused);

  final List<String> _refused;

  @override
  Future<Socket> socketConnect(
    host,
    int port, {
    sourceAddress,
    int sourcePort = 0,
    Duration? timeout,
  }) {
    if (!_isLoopback(host)) return Future.error(_refuse(host));
    return super.socketConnect(
      host,
      port,
      sourceAddress: sourceAddress,
      sourcePort: sourcePort,
      timeout: timeout,
    );
  }

  @override
  Future<ConnectionTask<Socket>> socketStartConnect(
    host,
    int port, {
    sourceAddress,
    int sourcePort = 0,
  }) {
    if (!_isLoopback(host)) return Future.error(_refuse(host));
    return super.socketStartConnect(
      host,
      port,
      sourceAddress: sourceAddress,
      sourcePort: sourcePort,
    );
  }

  SocketException _refuse(Object? host) {
    final name = host is InternetAddress ? host.address : '$host';
    _refused.add(name);
    return SocketException('refused: $name is off the loopback interface');
  }

  static bool _isLoopback(Object? host) => switch (host) {
    InternetAddress(:final isLoopback) => isLoopback,
    final String name =>
      name == 'localhost' ||
          (InternetAddress.tryParse(name)?.isLoopback ?? false),
    _ => false,
  };
}

/// A request the rig's client refused: [host] is not the server's.
final class _Refused implements Exception {
  const _Refused(this.host);

  final String host;

  @override
  String toString() => 'refused: $host is not the rig server';
}
