import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory;
import 'dart:typed_data' show Uint8List;

import 'package:dio/dio.dart'
    show Dio, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        extensionDataStoreProvider,
        nuvioSettingsStoreProvider,
        platformSecureStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/extension_form.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../../app/support/test_preferences.dart';

/// The device's protected store, which can refuse, or stay silent.
final class FakeKeychain implements SecureStore {
  final Map<String, String> held = {};

  /// How often it was asked for anything.
  int asked = 0;

  bool refuses = false;

  /// While set, no call is answered before it completes.
  Completer<void>? silence;

  Future<T> _asked<T>(T Function() land) async {
    asked++;
    if (silence case final silence?) await silence.future;
    if (refuses) throw StateError('the keychain refuses');
    return land();
  }

  @override
  Future<String?> read(String key) => _asked(() => held[key]);

  @override
  Future<void> write(String key, String value) =>
      _asked(() => held[key] = value);

  @override
  Future<void> delete(String key) => _asked(() => held.remove(key));
}

/// Answers a request for a script that it has, and 404 to everything else.
final class FakeWeb implements HttpClientAdapter {
  final Map<String, String> scripts = {};
  final List<Uri> asked = [];

  /// While set, no script is answered before it completes.
  Completer<void>? holds;

  /// How many requests were given up by whoever sent them.
  int givenUp = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
    unawaited(cancelFuture?.then((_) => givenUp++));
    await holds?.future;
    final script = scripts['${options.uri}'];
    return script == null
        ? ResponseBody.fromString('', 404)
        : ResponseBody.fromString(script, 200);
  }

  @override
  void close({bool force = false}) {}
}

/// What of the app the settings of a Nuvio scraper go through (plan 6G, 6G-2),
/// for its tests: the app's own providers of the stores, the secrets, the pool
/// and Nuvio's runtime, over a database in memory and a support folder of the
/// test's own. The scripts run in real workers. Its one repository was there
/// before the update, so it has what v2 left ([leave], [leaveOpen]).
final class NuvioFormApp {
  NuvioFormApp._(this.container, this.keychain, this.web);

  final ProviderContainer container;
  final FakeKeychain keychain;
  final FakeWeb web;

  static const String repository = 'https://repo.test/manifest.json';

  NuvioRuntime get runtime => container.read(nuvioRuntimeProvider);
  ExtensionDataStore get data => container.read(extensionDataStoreProvider);

  static Future<NuvioFormApp> start({
    SafeStartDecision decision = SafeStartDecision.normal,
    List<Override> overrides = const [],
  }) async {
    // What it logs is read by the tests, and printed by none.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    final support = await Directory.systemTemp.createTemp('nuvio_form_');
    final db = AppDatabase.memory();
    final keychain = FakeKeychain();
    final web = FakeWeb();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        appSupportDirectoryProvider.overrideWithValue(support),
        preferencesProvider.overrideWithValue(await testPreferences()),
        platformSecureStoreProvider.overrideWithValue(keychain),
        safeStartDecisionProvider.overrideWithValue(decision),
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: false,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 4096,
          ),
        ),
        workerErrorReporterProvider.overrideWithValue(
          (worker, error, stack) {},
        ),
        skyDioProvider.overrideWith((ref) {
          final dio = Dio()..httpClientAdapter = web;
          ref.onDispose(dio.close);
          return dio;
        }),
        ...overrides,
      ],
    );
    // As the import writes it: past the stores, which would note whose v2's
    // settings are before it is there.
    await db.customStatement(
      'INSERT INTO extension_repositories '
      '(system, url, kind, state, added_at_ms) '
      "VALUES ('nuvio', ?, 'repository', 'active', 0)",
      [repository],
    );
    final app = NuvioFormApp._(container, keychain, web);
    addTearDown(() async {
      web.holds?.complete();
      web.holds = null;
      keychain.silence?.complete();
      keychain.silence = null;
      if (container.read(nuvioRuntimeProvider.exists)) {
        await app.runtime.close();
      }
      if (container.read(jsPoolProvider.exists)) {
        await container.read(jsPoolProvider).close();
      }
      container.dispose();
      await db.close();
      await support.delete(recursive: true);
    });
    return app;
  }

  /// Installs a repository with a scraper for each of [scripts], by its id. Each
  /// has settings, unless [hasSettings] says otherwise.
  List<ExtensionId> install(
    Map<String, String> scripts, {
    bool hasSettings = true,
  }) {
    for (final MapEntry(key: id, value: script) in scripts.entries) {
      web.scripts['https://repo.test/$id.js'] = script;
    }
    runtime.setRepositories([
      NuvioRepository(
        manifestUrl: repository,
        manifest: NuvioManifest.parse({
          'name': 'Repo',
          'version': '1.0.0',
          'scrapers': [
            for (final id in scripts.keys)
              {
                'id': id,
                'name': id,
                'version': '1.0.0',
                'filename': '$id.js',
                'hasSettings': hasSettings,
              },
          ],
        }, repositoryUrl: repository),
      ),
    ]);
    return [for (final id in scripts.keys) ExtensionIds.nuvio(repository, id)];
  }

  /// The row of the scraper [scraperId]'s settings, as it lies there.
  Future<String?> rowOf(String scraperId) async =>
      (await container
              .read(nuvioSettingsStoreProvider)
              .read(ExtensionIds.nuvio(repository, scraperId)))
          .value;

  /// Leaves [values] as an earlier launch did: the passwords encrypted, those
  /// that their names tell, with a key that this launch hasn't asked for yet.
  Future<void> leave(String scraperId, Map<String, Object?> values) async {
    final row = 'nuvio/$scraperId';
    await data.setOwned(row, jsonEncode(values), owner: row);
    await NuvioSettingsVault(
      secrets: keychain,
      rows: container.read(nuvioSettingsStoreProvider),
    ).moveAll();
    expect(
      (await data.get(row))!.startsWith('["sealed"'),
      isTrue,
      reason: 'a password of [values] is known as one',
    );
  }

  /// Leaves [values] as v2 did, all of them in the clear.
  Future<void> leaveOpen(String scraperId, Map<String, Object?> values) =>
      data.setOwned(
        'nuvio/$scraperId',
        jsonEncode(values),
        owner: 'nuvio/$scraperId',
      );

  /// Saves [form] as it opened.
  Future<bool> saveAll(ExtensionForm form) => container.read(
    saveExtensionFormProvider,
  )(form, const SkyStreamFormEdits());

  /// Takes the key away, as on a new phone that was set up from a backup.
  void loseKey() => keychain.held.clear();

  /// What the settings form of [id] gives from its opening on, up to its last.
  /// It is closed then.
  Future<List<ExtensionForm>> formsOf(ExtensionId id) async {
    final given = <ExtensionForm>[];
    final done = Completer<void>();
    final open = container.listen(extensionFormProvider(id), (_, next) {
      switch (next) {
        case AsyncData(:final value):
          given.add(value);
          if (!value.asksScript ||
              value.form.complete ||
              value.form.fault != null) {
            done.complete();
          }
        case AsyncError(:final error, :final stackTrace):
          done.completeError(error, stackTrace);
        case _:
      }
    }, fireImmediately: true);
    try {
      await done.future.timeout(const Duration(seconds: 30));
    } finally {
      open.close();
    }
    return given;
  }

  /// Opens the form of [id] and saves [fields] in it.
  Future<bool> save(
    ExtensionId id, [
    Map<String, String> fields = const {},
  ]) async => container.read(saveExtensionFormProvider)(
    (await formsOf(id)).last,
    SkyStreamFormEdits(fields: fields),
  );

  /// Whether a run of [id] ends with a stream.
  Future<bool> runs(ExtensionId id) async => await seenBy(id) != null;

  /// The settings that a run of [id] gets, by a script that names its stream by
  /// them; null where it doesn't run. They hold passwords: a test compares them
  /// as truth values.
  Future<String?> seenBy(ExtensionId id) async {
    final last =
        (await runtime
                .streams(
                  const NuvioStreamRequest(tmdbId: '603', mediaType: 'movie'),
                  scope: CallScope(),
                  only: {id},
                  fresh: true,
                )
                .toList())
            .last;
    return last.streams.firstOrNull?.name;
  }
}
