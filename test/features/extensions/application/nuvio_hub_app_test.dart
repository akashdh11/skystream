// Nuvio's hub over the app's own catalog, shelf, updates and runtime (plan 6G,
// 6G-2), a database in memory and a client that answers made-up lists: what a
// person does on the page, and what the page says after it. The other tests of
// the hub have a stage in place of all these.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:dio/dio.dart'
    show Dio, Headers, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, appSupportDirectoryProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_runtime.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';

import '../../../app/support/test_preferences.dart';
import '../../../common/home/support/home_fakes.dart' show FakeHostChecks;

const _address = 'https://orbit.test/manifest.json';

/// Answers each address with what a test put there, and everything else with
/// 404.
final class _Site implements HttpClientAdapter {
  final Map<String, String> pages = {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => switch (pages['${options.uri}']) {
    final page? => ResponseBody.fromString(
      page,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    ),
    null => ResponseBody.fromString('', 404),
  };

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _scraper(
  String id, {
  String version = '1.0.0',
  bool enabled = true,
  String? filename,
}) => {
  'id': id,
  'name': id.toUpperCase(),
  'version': version,
  'filename': filename ?? '$id.js',
  'enabled': enabled,
  'supportedTypes': ['movie'],
};

final class _App {
  _App(this.container, this.site);

  final ProviderContainer container;
  final _Site site;

  static final _hub = hubControllerProvider(HubSystem.nuvio);

  HubState get state => container.read(_hub);
  HubController get controller => container.read(_hub.notifier);
  Preferences get prefs => container.read(preferencesProvider);

  void lists(List<Map<String, Object?>> scrapers, {String version = '1.0.0'}) =>
      site.pages[_address] = jsonEncode({
        'name': 'Orbit',
        'version': version,
        'scrapers': scrapers,
      });

  /// Completes once [done] holds, asked over and over for 20 s at most.
  Future<void> until(String what, bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) fail('$what never happened');
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// The rows of the open repository's page.
  List<HubExtensionRow> get listed => [
    for (final section in state.repository?.rows.sections ?? <HubSection>[])
      for (final row in section.rows)
        if (row is HubExtensionRow) row,
  ];

  HubRepositoryRow? get repository => [
    for (final section in state.rows.sections)
      for (final row in section.rows)
        if (row is HubRepositoryRow) row,
  ].firstOrNull;
}

Future<_App> _app() async {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  final support = await Directory.systemTemp.createTemp('nuvio_hub_');
  addTearDown(() => support.delete(recursive: true));
  final site = _Site();
  final preferences = await testPreferences(const {});
  final database = AppDatabase.memory();
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(
        const DeviceFacts(
          isTv: false,
          isDesktopOs: false,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 8192,
        ),
      ),
      appSupportDirectoryProvider.overrideWithValue(support),
      appDatabaseProvider.overrideWithValue(database),
      preferencesProvider.overrideWithValue(preferences),
      safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      workerErrorReporterProvider.overrideWithValue((worker, error, stack) {}),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
      skyDioProvider.overrideWith((ref) {
        final dio = Dio()..httpClientAdapter = site;
        ref.onDispose(dio.close);
        return dio;
      }),
    ],
  );
  final app = _App(container, site);
  final kept = container.listen(_App._hub, (_, _) {});
  addTearDown(() async {
    kept.close();
    if (container.read(nuvioRuntimeProvider.exists)) {
      await container.read(nuvioRuntimeProvider).close();
    }
    if (container.read(jsPoolProvider.exists)) {
      await container.read(jsPoolProvider).close();
    }
    container.dispose();
    await database.close();
  });
  app.controller
    ..opened()
    ..choose();
  return app;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a repository is added, one of its scrapers switched off, all on, one '
      'brought to a new version, and it is removed', () async {
    final app = await _app();
    app.lists([_scraper('a'), _scraper('b'), _scraper('c', enabled: false)]);
    final done = await app.controller.add(_address, scope: CallScope());
    expect(done, isA<AddDone>().having((one) => one.lists, 'lists', 3));
    await app.until('the first list', () => app.repository?.lists == 3);

    // The manifest's own switch holds until the person's.
    expect(app.repository!.installed, 2);
    expect(app.state.rows.installed, 2);
    final token = app.repository!.key;
    app.controller.openRepository(token);
    await app.until('its page', () => app.listed.isNotEmpty);
    final row = app.listed.firstWhere((row) => row.item.name == 'A');
    expect(row.toggle, const HubSwitch(isOn: true));

    expect(await app.controller.setEnabled(row.item.id, false), isNull);
    await app.until('the switch', () => app.repository?.installed == 1);
    expect(app.state.rows.installed, 1);

    final all = await app.controller.setAllEnabled(token, true);
    expect((all!.count, all.error), (2, null));
    await app.until('all of them', () => app.repository?.installed == 3);

    app.lists([
      _scraper('a', version: '1.1.0'),
      _scraper('b'),
      _scraper('d'),
    ], version: '1.1.0');
    await app.controller.check();
    await app.until('the change', () => app.repository?.changed != null);
    final changed = app.repository!.changed!;
    expect(changed.updated.values, ['1.1.0']);
    expect((changed.fresh, changed.gone), (1, 1));

    final plan = await app.controller.planRemoval(token);
    expect(plan!.goes, hasLength(app.repository!.installed));
    final (:error, :left) = await app.controller.removeRepository(
      token,
      planned: plan,
    );
    expect((error, left), (null, null));
    await app.until('its end', () => app.state.rows.isFirstRun);
  });

  test('while Nuvio is off, a switch and "all off" are written, "all on" is '
      'not', () async {
    final app = await _app();
    app.lists([_scraper('a'), _scraper('b')]);
    await app.controller.add(_address, scope: CallScope());
    await app.until('the list', () => app.repository?.installed == 2);
    await app.prefs.set(PrefKeys.nuvioEnabled, false);
    await app.until('the switch', () => app.state.isOff);

    final token = app.repository!.key;
    app.controller.openRepository(token);
    await app.until('its page', () => app.listed.isNotEmpty);
    final one = app.listed.first.item.id;
    expect(await app.controller.setEnabled(one, false), isNull);
    await app.until('one off', () => app.repository?.installed == 1);
    expect(await app.controller.setAllEnabled(token, true), isNull);
    expect((await app.controller.setAllEnabled(token, false))!.count, 1);
    await app.until('all off', () => app.repository?.installed == 0);
  });

  test('one that runs beside no other is told by the name of the one that '
      'does', () async {
    final app = await _app();
    final runtime = app.container.read(nuvioRuntimeProvider);
    final left = app.container.listen(
      hubLeftOutProvider(ExtensionSystem.nuvio),
      (_, _) {},
    );
    addTearDown(left.close);
    expect(left.read(), isEmpty);
    // Their files' names are the same but for the case.
    final manifest = NuvioManifest.parse({
      'name': 'Orbit',
      'version': '1.0.0',
      'scrapers': [_scraper('films'), _scraper('Films')],
    }, repositoryUrl: _address)!;
    runtime
      ..setChoices(const {})
      ..setRepositories([
        NuvioRepository(manifestUrl: _address, manifest: manifest),
      ]);
    await app.until('the clash', () => left.read().isNotEmpty);
    expect(left.read(), {
      manifest.scrapers.last.id: manifest.scrapers.first.name,
    });
  });

  test('each answer of a test is told as the page says it', () {
    const id = ExtensionId(ExtensionSystem.nuvio, 'orbit/a');
    HubTest told(ExtensionFailure failure) =>
        hubTestOf(NuvioTestFailed(failure));
    CatalogFaultCode? codeOf(HubTest test) =>
        test is HubTestFailed ? test.fault.code : null;

    expect(hubTestOf(const NuvioTestNone()), const HubTestNone());
    expect(
      codeOf(told(const ExtensionHttpFailed(id, 503, 'films.test'))),
      CatalogFaultCode.unexpected,
    );
    final said = told(const ExtensionFailed(id, 'x is not\ndefined'));
    expect((said as HubTestFailed).words, 'x is not defined');
    final ours = told(const ExtensionFailed(id, 'it broke', isOurs: true));
    expect(codeOf(ours), CatalogFaultCode.unexpected);
    expect((ours as HubTestFailed).words, isNull);
    expect(
      codeOf(told(const ExtensionCancelled(id))),
      CatalogFaultCode.unexpected,
    );
    expect(
      told(const ExtensionPasswordUnread(id, missing: true)),
      const HubTestLocked(),
    );
    expect(
      told(const ExtensionPasswordUnread(id, missing: false)),
      const HubTestLocked(isLost: false),
      reason: 'it is there, so nobody is to type it again',
    );
  });
}
