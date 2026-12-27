// What the dot on Settings counts of Stremio's and Nuvio's, where that stands on
// the page the dot leads to, and which press there clears it (plan 6G, 6G-6;
// 6C-R13). It runs over the app's own catalogs, shelves, updates and runtimes, a
// database in memory and sites that answer what a test put there. The same table
// for SkyStream is in `test/common/extensions/extension_attention_test.dart`
// ("nothing waits any more"), whose rules CloudStream's hub shares.
//
// The app never gets idle here but where a test says so: what goes at once goes
// without a list being read.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory;

import 'package:dio/dio.dart'
    show Dio, Headers, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/app/extensions/nuvio_join.dart';
import 'package:skystream/app/extensions/stremio_join.dart';
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider,
        secureStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/extension_attention.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider, jsPoolProvider;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart';
import 'package:skystream/common/extensions/stremio_providers.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/stremio_page_controller.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/stremio_detail.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';

import '../../../app/support/test_preferences.dart';
import '../../../common/home/support/home_fakes.dart' show FakeHostChecks;
import '../../../support/memory_secure_store.dart';
import '../../../support/recording_idle_scheduler.dart';

const _stremio = ExtensionSystem.stremio;
const _nuvio = ExtensionSystem.nuvio;

/// The person's add-on, and what its website makes of it once it is set up.
const _addOn = 'https://films.test/plain/manifest.json';
const _setUp = 'https://films.test/done/manifest.json';
const _repository = 'https://orbit.test/manifest.json';

const _paths = MethodChannel('plugins.flutter.io/path_provider');

/// What the app asks the platform's browser before it shows a site's check.
const _abilities =
    'dev.flutter.pigeon.challenge_browser.PageHostApi.capabilities';

/// Answers each address with what a test put there, and everything else with
/// 404.
final class _Sites implements HttpClientAdapter {
  final Map<String, String> pages = {};

  void addOn(String url, {bool needsSetup = false, String id = 'test.films'}) =>
      pages[url] = jsonEncode({
        'id': id,
        'name': 'Films',
        'version': '1.0.0',
        'resources': ['stream'],
        'types': ['movie'],
        'catalogs': <Object?>[],
        'behaviorHints': {
          'configurable': true,
          'configurationRequired': needsSetup,
        },
      });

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

final class _App {
  _App(this.container, this.sites, this.checks, this.idle);

  final ProviderContainer container;
  final _Sites sites;
  final FakeHostChecks checks;
  final RecordingIdleScheduler idle;

  Map<ExtensionSystem, int> get waits =>
      container.read(extensionAttentionProvider);

  ExtensionRepositoryStore get repositories =>
      container.read(extensionRepositoryStoreProvider);
  ExtensionFailureStore get failures =>
      container.read(extensionFailureStoreProvider);

  static HubSystem hubOf(ExtensionSystem system) =>
      system == _nuvio ? HubSystem.nuvio : HubSystem.stremio;

  HubController hub(ExtensionSystem system) =>
      container.read(hubControllerProvider(hubOf(system)).notifier);

  /// How many wait by the page's own status line.
  int onPage(ExtensionSystem system) =>
      switch (container.read(hubControllerProvider(hubOf(system))).status) {
        HubNeedsPerson(:final count) => count,
        _ => 0,
      };

  // Stremio's page.

  StremioPageController get page =>
      container.read(stremioPageControllerProvider.notifier);
  StremioAddonRow get row =>
      container.read(stremioPageControllerProvider).rows.addons.single;

  /// What the add-on's row says, and what its detail offers.
  ({StremioNote? note, Set<StremioActKind> acts, bool? isOn}) get shown {
    final state = container.read(stremioPageControllerProvider);
    final detail = stremioDetailOf(
      state.rows,
      state.works,
      row.token,
      opensSites: true,
      isSafeStart: false,
    )!;
    return (
      note: row.note,
      acts: {for (final act in detail.own + detail.others) act.kind},
      isOn: detail.isOn,
    );
  }

  Future<void> add(String url) async {
    final added = await page.add(url, scope: CallScope());
    expect(added.outcome, isA<AddDone>());
    await until('the add-on', () => rowOf(url) != null);
  }

  StremioAddonRow? rowOf(String url) => container
      .read(stremioPageControllerProvider)
      .rows
      .addon(shelfTokenOf(url));

  /// The check of `films.test` is at [state], met [by] these.
  void site(HostCheckState state, {Set<String> by = const {}}) {
    checks.checks
      ..clear()
      ..add(
        HostCheck(
          host: 'films.test',
          state: state,
          since: DateTime.utc(2026),
          metAt: DateTime.utc(2026),
          sources: by,
        ),
      );
    checks.emit();
  }

  // Nuvio's page.

  /// The one scraper, as its repository's page has it, once there is one.
  HubExtensionRow? get scraper {
    final hub = container.read(hubControllerProvider(HubSystem.nuvio).notifier);
    if (_repository case final one? when !_isOpen) {
      _isOpen = true;
      hub.openRepository(one.key);
    }
    final page = container
        .read(hubControllerProvider(HubSystem.nuvio))
        .repository;
    return page?.rows.sections.firstOrNull?.rows.first as HubExtensionRow?;
  }

  bool _isOpen = false;

  HubRepositoryRow get repository => _repository!;

  HubRepositoryRow? get _repository => [
    for (final section
        in container.read(hubControllerProvider(HubSystem.nuvio)).rows.sections)
      for (final row in section.rows)
        if (row is HubRepositoryRow) row,
  ].firstOrNull;

  // The dot.

  /// Completes once [done] holds, asked over and over for 20 s at most.
  Future<void> until(String what, bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) fail('$what never happened');
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// The app is idle: [system] is counted.
  Future<void> rest(ExtensionSystem system) async {
    final task = 'extensions.attention.${system.name}';
    await until('the ask for a count', () => idle.pending(task) != null);
    await idle.run(task);
  }
}

Future<_App> _app() async {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  final support = await Directory.systemTemp.createTemp('waiting_presses_');
  addTearDown(() => support.delete(recursive: true));
  final sites = _Sites();
  final checks = FakeHostChecks();
  final idle = RecordingIdleScheduler();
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
      secureStoreProvider.overrideWithValue(MemorySecureStore()),
      safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      workerErrorReporterProvider.overrideWithValue((worker, error, stack) {}),
      hostChecksProvider.overrideWithValue(checks),
      idleSchedulerProvider.overrideWithValue(idle),
      extensionLogProvider.overrideWithValue((line, {warning = false}) {}),
      skyDioProvider.overrideWith((ref) {
        final dio = Dio()..httpClientAdapter = sites;
        ref.onDispose(dio.close);
        return dio;
      }),
    ],
  );
  final app = _App(container, sites, checks, idle);
  ExtensionRepositoryStore repositories() => app.repositories;
  void log(String line, {bool warning = false}) {}
  final stremio = StremioJoin.attach(
    container.read(stremioRuntimeProvider),
    store: repositories,
    preferences: () => preferences,
    log: log,
  );
  final nuvio = NuvioJoin.attach(
    container.read(nuvioRuntimeProvider),
    repositories: repositories,
    plugins: () => container.read(extensionPluginStoreProvider),
    log: log,
  );
  final kept = [
    container.listen(extensionAttentionProvider, (_, _) {}),
    container.listen(stremioPageControllerProvider, (_, _) {}),
    for (final system in [_stremio, _nuvio])
      container.listen(hubControllerProvider(_App.hubOf(system)), (_, _) {}),
  ];
  addTearDown(() async {
    for (final one in kept) {
      one.close();
    }
    await stremio.dispose();
    await nuvio.dispose();
    await container.read(nuvioRuntimeProvider).close();
    if (container.read(jsPoolProvider.exists)) {
      await container.read(jsPoolProvider).close();
    }
    container.dispose();
    await database.close();
  });
  app.page.opened();
  for (final system in [_stremio, _nuvio]) {
    app.hub(system).opened();
  }
  return app;
}

/// One press on the page, and whether the dot goes without the app being idle.
typedef _Press = ({Future<void> Function(_App app) act, bool atOnce});

_Press _press(Future<void> Function(_App app) act, {bool atOnce = true}) =>
    (act: act, atOnce: atOnce);

/// One thing that counts: how it comes about, how the page shows it with the
/// presses it has for it, and what each does.
final class _Thing {
  const _Thing(
    this.what,
    this.system, {
    required this.set,
    required this.stands,
    required this.presses,
  });

  final String what;
  final ExtensionSystem system;
  final Future<void> Function(_App app) set;
  final void Function(_App app) stands;
  final Map<String, _Press> presses;
}

final _off = _press((app) async {
  expect(app.shown.isOn, isTrue);
  expect(await app.page.setEnabled(app.row, on: false), isNull);
});

final _remove = _press((app) async {
  expect(app.shown.acts, contains(StremioActKind.remove));
  expect(await app.page.remove(app.row.token), isNull);
});

/// The person passes the site's check, and then the add-on answers.
final _verify = _press((app) async {
  app.checks.verifyAnswer = (host) async {
    app.site(HostCheckState.cleared);
    return true;
  };
  await app.page.verify(app.row.token);
  expect(app.checks.verifyCalls, ['films.test']);
});

final List<_Thing> _table = [
  _Thing(
    'an add-on that has to be set up',
    _stremio,
    set: (app) async {
      app.sites.addOn(_addOn, needsSetup: true);
      await app.add(_addOn);
    },
    stands: (app) {
      expect(app.shown.note, const StremioNeedsSetup());
      expect(app.shown.acts, contains(StremioActKind.setUp));
    },
    presses: {
      // The new manifest is read when the app is idle.
      'the link that its website gives is added': _press((app) async {
        app.sites.addOn(_setUp);
        final added = await app.page.add(_setUp, scope: CallScope());
        expect((added.replaced, added.needsSetup), (true, false));
      }, atOnce: false),
      'its switch is turned off': _off,
      'it is removed': _remove,
    },
  ),
  _Thing(
    'an add-on whose last check met a site that wants a person',
    _stremio,
    set: (app) async {
      app.sites.addOn(_addOn);
      await app.add(_addOn);
      await app.repositories.recordCheck(
        _stremio,
        _addOn,
        at: DateTime.now(),
        error: CatalogFault(
          kind: CatalogErrorKind.needsPerson,
          code: CatalogFaultCode.needsPerson,
          host: 'films.test',
        ).stored('a check'),
      );
      app.site(HostCheckState.needsPerson);
    },
    stands: (app) {
      expect(app.shown.note, isA<StremioAtSite>());
      expect(app.shown.acts, contains(StremioActKind.verify));
    },
    presses: {
      'Verify': _verify,
      'its switch is turned off': _off,
      'it is removed': _remove,
    },
  ),
  _Thing(
    'an add-on whose own calls met such a site',
    _stremio,
    set: (app) async {
      app.sites.addOn(_addOn);
      await app.add(_addOn);
      app.site(HostCheckState.needsPerson, by: {'stremio:films.test'});
    },
    stands: (app) {
      expect(app.shown.note, isA<StremioAtSite>());
      expect(app.shown.acts, contains(StremioActKind.verify));
    },
    presses: {
      'Verify': _verify,
      'its switch is turned off': _off,
      'it is removed': _remove,
    },
  ),
  _Thing(
    'a scraper that failed to load twice',
    _nuvio,
    set: (app) async {
      app.sites.pages[_repository] = jsonEncode({
        'name': 'Orbit',
        'version': '1.0.0',
        'scrapers': [
          {
            'id': 'a',
            'name': 'A',
            'version': '1.0.0',
            'filename': 'a.js',
            'enabled': true,
            'supportedTypes': ['movie'],
          },
        ],
      });
      app.sites.pages['https://orbit.test/a.js'] =
          'module.exports = { getStreams: function () { return []; } };';
      final added = await app.hub(_nuvio).add(_repository, scope: CallScope());
      expect(added, isA<AddDone>());
      await app.until('the scraper', () => app.scraper != null);
      final id = app.scraper!.item.id;
      for (var i = 0; i < 2; i++) {
        await app.failures.record(id, ExtensionFailureKinds.load, 'it threw');
      }
    },
    stands: (app) =>
        expect(app.scraper!.toggle, isNot(const HubSwitch(isOn: false))),
    presses: {
      // Its Retry is a test of it.
      'Retry': _press((app) async {
        final id = app.scraper!.item.id;
        await app.hub(_nuvio).test(id);
      }),
      'it is switched off': _press((app) async {
        final id = app.scraper!.item.id;
        expect(await app.hub(_nuvio).setEnabled(id, false), isNull);
      }),
      'its repository is removed': _press((app) async {
        final token = app.repository.key;
        final plan = await app.hub(_nuvio).planRemoval(token);
        final done = await app
            .hub(_nuvio)
            .removeRepository(token, planned: plan!);
        expect(done.error, isNull);
      }),
    },
  ),
];

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory support;

  // An address that is removed goes from the sites' checks too, which the app
  // keeps in one object and a file.
  setUpAll(() {
    support = Directory.systemTemp.createTempSync('waiting_presses_');
    binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(_paths, (_) async => support.path)
      // A platform without a browser says so at once.
      ..setMockMessageHandler(_abilities, (_) async => null);
  });
  tearDownAll(() => support.deleteSync(recursive: true));

  for (final thing in _table) {
    for (final MapEntry(key: name, value: press) in thing.presses.entries) {
      test('${thing.what} counts until: $name', () async {
        final app = await _app();
        await thing.set(app);
        app.container.read(extensionAttentionProvider.notifier).start();
        await app.rest(thing.system);
        expect(app.waits, {thing.system: 1});
        await app.until('the line', () => app.onPage(thing.system) == 1);
        thing.stands(app);

        await press.act(app);
        if (!press.atOnce) await app.rest(thing.system);
        await app.until('the dot goes', () => app.waits.isEmpty);
        await app.until('the line goes', () => app.onPage(thing.system) == 0);
      });
    }
  }

  test(
    'a site that was met before the add-on came stands on both all the same',
    () async {
      final app = await _app();
      app.container.read(extensionAttentionProvider.notifier).start();
      app.site(HostCheckState.needsPerson, by: {'stremio:films.test'});
      app.sites.addOn(_addOn);
      await app.add(_addOn);
      await app.rest(_stremio);
      expect(app.waits, {_stremio: 1});
      await app.until('the line', () => app.onPage(_stremio) == 1);
      expect(app.shown.note, isA<StremioAtSite>());
    },
  );

  test('two things are two, and one press takes one of them', () async {
    final app = await _app();
    await _table.first.set(app);
    const other = 'https://series.test/plain/manifest.json';
    app.sites.addOn(other, needsSetup: true, id: 'test.series');
    await app.add(other);
    app.container.read(extensionAttentionProvider.notifier).start();
    await app.rest(_stremio);
    expect(app.waits, {_stremio: 2});
    await app.until('the line', () => app.onPage(_stremio) == 2);

    expect(await app.page.remove(app.rowOf(other)!.token), isNull);
    await app.until('the line', () => app.onPage(_stremio) == 1);
    await app.rest(_stremio);
    expect(app.waits, {_stremio: 1});
  });
}
