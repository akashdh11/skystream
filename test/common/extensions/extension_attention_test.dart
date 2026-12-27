// The count of what waits for the person (plan 6C-12, R13; contract 3), over
// the real stores with a database in memory: what counts and what doesn't, by
// the one rule the hub's line counts by; nothing read before it is told to
// start; no list read while nothing can count; the count made when the app is
// idle, and gone at once when nothing is left.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory;
import 'dart:isolate' show TransferableTypedData;

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/background/idle_scheduler_provider.dart';
import 'package:skystream/common/data/data_providers.dart' as data;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/debrid_answer.dart'
    show DebridProvider;
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/extensions/extension_attention.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_waits.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/nuvio_passwords.dart'
    show nuvioPasswordsMissingProvider;

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../app/support/test_js_pool.dart'
    show testJsPool, testSkyStreamRuntime;
import '../../support/recording_idle_scheduler.dart';
import '../home/support/home_fakes.dart' show FakeHostChecks;

const _sky = ExtensionSystem.skystream;
const _task = 'extensions.attention.skystream';
const _repo = 'https://one.test/repo.json';
const _nuvio = ExtensionSystem.nuvio;
const _stremio = ExtensionSystem.stremio;
const _manifest = 'https://two.test/manifest.json';

/// The scraper [id] of the repository at [_manifest].
ExtensionId _scraper(String id) => ExtensionIds.nuvio(_manifest, id);

/// Nuvio's passwords that can't be read, as a run would find them out.
final _missing = NotifierProvider<_Missing, Set<ExtensionId>>(_Missing.new);

final class _Missing extends Notifier<Set<ExtensionId>> {
  @override
  Set<ExtensionId> build() => const {};

  void now(Set<ExtensionId> ids) => state = ids;
}

/// How debrid stands, as a play would find it out.
final class _Debrid extends DebridStandingNotifier {
  void say(DebridStanding standing) => state = standing;
}

/// The protected store, which nobody may ask here.
final class _Secrets extends Fake implements SecureStore {
  int asked = 0;

  @override
  Future<String?> read(String key) {
    asked++;
    throw StateError('the store was asked');
  }
}

/// The settings of the test that runs.
late Preferences _prefs;

ExtensionId _id(String name) => ExtensionId(_sky, name);

String _needsPerson(String host) => CatalogFault(
  kind: CatalogErrorKind.needsPerson,
  code: CatalogFaultCode.needsPerson,
  host: host,
).stored('a check');

final String _lost = CatalogFault(
  kind: CatalogErrorKind.unexpected,
  code: CatalogFaultCode.filesMissing,
).stored('files missing');

final String _damaged = CatalogFault(
  kind: CatalogErrorKind.unexpected,
  code: CatalogFaultCode.badDownload,
).stored('a bad download');

String _fileOf(String id) => 'https://one.test/$id.sky';

/// Serves each extension's archive, and nothing else.
final class _Files implements ExtensionHttp {
  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    final id = request.url.pathSegments.last.replaceFirst('.sky', '');
    final bytes = ZipEncoder().encodeBytes(
      Archive()
        ..add(
          ArchiveFile.string(
            'plugin.json',
            jsonEncode({'packageName': id, 'name': id, 'version': 1}),
          ),
        )
        ..add(ArchiveFile.string('plugin.js', '// $id')),
    );
    return ExtensionHttpResponse(
      statusCode: 200,
      headers: const {
        'content-type': ['application/zip'],
      },
      finalUrl: request.url,
      body: TransferableTypedData.fromList([bytes]),
      head: bytes,
    );
  }
}

/// No site of this test shows a check to a fetch.
final class _NoClearance extends Fake implements ClearanceAccess {
  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => false;
}

final class _Repositories extends ExtensionRepositoryStore {
  _Repositories(super.db, this._app);

  final _App _app;

  @override
  Stream<List<ExtensionRepository>> watch(ExtensionSystem system) {
    _app.reads++;
    return super.watch(system);
  }

  @override
  Future<({ExtensionRepository row, String? listingJson})?> withListing(
    ExtensionSystem system,
    String url,
  ) {
    _app.lists++;
    _app.onList?.call();
    if (_app.fault case final fault?) throw fault;
    return super.withListing(system, url);
  }
}

final class _Failures extends ExtensionFailureStore {
  _Failures(super.db, this._app);

  final _App _app;

  @override
  Stream<List<ExtensionFailureRecord>> watch({ExtensionSystem? system}) {
    _app.reads++;
    return super.watch(system: system);
  }
}

final class _App {
  _App() : db = AppDatabase.memory() {
    container = ProviderContainer(
      overrides: [
        data.appDatabaseProvider.overrideWithValue(db),
        data.extensionRepositoryStoreProvider.overrideWithValue(
          _Repositories(db, this),
        ),
        data.extensionFailureStoreProvider.overrideWithValue(
          _Failures(db, this),
        ),
        idleSchedulerProvider.overrideWithValue(idle),
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: false,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 4000,
          ),
        ),
        hostChecksProvider.overrideWithValue(checks),
        data.preferencesProvider.overrideWithValue(_prefs),
        nuvioPasswordsMissingProvider.overrideWith(
          (ref) => ref.watch(_missing),
        ),
        debridStandingProvider.overrideWith(_Debrid.new),
        data.secureStoreProvider.overrideWithValue(secrets),
        jsPoolProvider.overrideWith(testJsPool),
        skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
        extensionLogProvider.overrideWithValue(
          (line, {warning = false}) => log.add(line),
        ),
      ],
    );
    container.listen(extensionAttentionProvider, (_, next) => told.add(next));
  }

  final AppDatabase db;
  final idle = RecordingIdleScheduler();
  final checks = FakeHostChecks();
  final log = <String>[];
  final secrets = _Secrets();
  late final ProviderContainer container;

  _Debrid get debrid =>
      container.read(debridStandingProvider.notifier) as _Debrid;

  /// How often a table was followed, and a stored list read.
  int reads = 0, lists = 0;

  /// What reading a list fails with, when set.
  Object? fault;

  /// Told as a list is read.
  void Function()? onList;

  /// Every count a reader was told.
  final told = <Map<ExtensionSystem, int>>[];

  Map<ExtensionSystem, int> get waits =>
      container.read(extensionAttentionProvider);
  ExtensionPluginStore get plugins =>
      container.read(data.extensionPluginStoreProvider);
  ExtensionRepositoryStore get repositories =>
      container.read(data.extensionRepositoryStoreProvider);
  ExtensionFailureStore get failures =>
      container.read(data.extensionFailureStoreProvider);

  Future<void> start() async {
    container.read(extensionAttentionProvider.notifier).start();
    await settle();
  }

  /// Lets the tables tell what was written.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  /// The app is idle: what waits for that runs.
  Future<void> rest([ExtensionSystem system = _sky]) async {
    await settle();
    final task = 'extensions.attention.${system.name}';
    if (idle.pending(task) != null) await idle.run(task);
  }

  /// Nuvio's repository at [_manifest], with [scrapers].
  Future<void> nuvio(List<Map<String, Object?>> scrapers) async {
    final at = DateTime.utc(2026);
    await repositories.upsert(
      ExtensionRepository(
        system: _nuvio,
        url: _manifest,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.utc(2025),
      ),
    );
    await repositories.recordCheck(
      _nuvio,
      _manifest,
      at: at,
      updatedAt: at,
      listingJson: jsonEncode({
        'name': 'Two',
        'version': '1.0.0',
        'scrapers': [
          for (final one in scrapers)
            {
              'name': one['id'],
              'version': '1.0.0',
              'filename': '${one['id']}.js',
              'enabled': true,
              ...one,
            },
        ],
      }),
    );
  }

  /// The Stremio add-on called [name], at an address of the person's own. [at] is when
  /// its manifest was written, and [error] what its last check came to.
  Future<void> addOn(
    String name, {
    String path = 'mine',
    bool needsSetup = false,
    bool enabled = true,
    String? error,
    String state = ExtensionRepository.activeState,
    DateTime? at,
  }) async {
    final url = 'https://$name.test/$path/manifest.json';
    final when = at ?? DateTime.utc(2026);
    await repositories.upsert(
      ExtensionRepository(
        system: _stremio,
        url: url,
        kind: ExtensionRepository.addonKind,
        state: state,
        addedAt: DateTime.utc(2025),
        enabled: enabled,
      ),
    );
    await repositories.recordCheck(
      _stremio,
      url,
      at: when,
      updatedAt: when,
      listingJson: jsonEncode({
        'id': 'test.$name.$path',
        'name': name,
        'version': '1.0.0',
        'resources': ['stream'],
        'types': ['movie'],
        'catalogs': <Object?>[],
        'behaviorHints': {'configurationRequired': needsSetup},
      }),
    );
    if (error != null) {
      await repositories.recordCheck(_stremio, url, at: when, error: error);
    }
  }

  /// A check of the add-on [name] that found nothing new.
  Future<void> checked(String name, {required DateTime at}) => repositories
      .recordCheck(_stremio, 'https://$name.test/mine/manifest.json', at: at);

  /// A scraper's code fails to load, twice in a row.
  Future<void> breaks(ExtensionId id) async {
    for (var i = 0; i < 2; i++) {
      await failures.record(id, ExtensionFailureKinds.load, 'it threw');
    }
  }

  Future<void> repository(
    List<String> plugins, {
    String url = _repo,
    String? error,
    bool enabled = true,
  }) async {
    final at = DateTime.utc(2026);
    await repositories.upsert(
      ExtensionRepository(
        system: _sky,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.utc(2025),
        enabled: enabled,
      ),
    );
    await repositories.recordCheck(
      _sky,
      url,
      at: at,
      updatedAt: at,
      listingJson: jsonEncode({
        'manifest': {
          'name': 'One',
          'id': 'one',
          'pluginLists': ['https://one.test/l.json'],
        },
        'lists': [
          {
            'url': 'https://one.test/l.json',
            'plugins': [
              for (final id in plugins)
                {'packageName': id, 'version': 1, 'url': _fileOf(id)},
            ],
          },
        ],
      }),
    );
    if (error != null) {
      await repositories.recordCheck(_sky, url, at: at, error: error);
    }
  }

  Future<void> installs(
    String id, {
    String? from = _repo,
    String version = '1',
  }) async {
    await plugins.upsert(
      ExtensionPluginRecord(id: _id(id), repositoryUrl: from),
    );
    await plugins.setInstalled(_id(id), version: version);
  }

  Future<void> fails(
    String id,
    String kind, {
    String message = 'it threw',
    int times = 1,
  }) async {
    for (var i = 0; i < times; i++) {
      await failures.record(_id(id), kind, message);
    }
  }

  void siteCheck(HostCheckState state, {Set<String> by = const {}}) =>
      siteChecks(state, {'site.test': by});

  /// The sites that are in [state], each with the sources that met it.
  void siteChecks(HostCheckState state, Map<String, Set<String>> sites) {
    checks
      ..checks.clear()
      ..checks.addAll([
        for (final MapEntry(key: host, value: by) in sites.entries)
          HostCheck(
            host: host,
            state: state,
            since: DateTime.utc(2026),
            metAt: DateTime.utc(2026),
            sources: by,
          ),
      ])
      ..emit();
  }

  /// [id] runs, with the provider [sub] of its own, or as one.
  Future<void> registers(String id, {String? sub}) => container
      .read(skyStreamRuntimeProvider)
      .register(
        SkyStreamPluginSource(
          packageName: id,
          version: 1,
          manifest: {
            'packageName': id,
            'name': id,
            'version': 1,
            if (sub != null)
              'providers': [
                {'id': sub, 'name': sub},
              ],
          },
          script: '',
        ),
      );
}

_App _app() {
  final app = _App();
  addTearDown(() async {
    app.container.dispose();
    await app.db.close();
  });
  return app;
}

void main() {
  setUp(() async => _prefs = await testPreferences());

  test('nothing is read before it is told to start', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.installs('x.one');
    await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
    app.checks.emit();
    await app.settle();
    expect(app.waits, isEmpty);
    expect(app.reads, 0);
    expect(app.idle.scheduled, isEmpty);
    expect(app.checks.listening, isFalse);

    await app.start();
    await app.rest();
    expect(app.waits, {_sky: 1});
  });

  group('counts by itself, and as the hub does:', () {
    void counts(String what, int count, Future<void> Function(_App app) set) =>
        test('$what: $count', () async {
          final app = _app();
          await app.repository(['x.one', 'x.two']);
          await app.installs('x.one');
          await set(app);
          await app.start();
          await app.rest();
          expect(app.waits[_sky] ?? 0, count);

          final shelf = SkyStreamShelf(
            repositories: () => app.repositories,
            plugins: () => app.plugins,
            failures: () => app.failures,
          );
          final checks = hubChecksOf(
            app.checks.checks,
            registered: () =>
                app.container.read(skyStreamRuntimeProvider).registered,
          );
          expect(hubWaiting(await shelf.read().last, checks), count);
        });

    counts('nothing at all', 0, (_) async {});
    counts(
      'an update that failed once',
      0,
      (app) => app.fails('x.one', ExtensionFailureKinds.update),
    );
    counts(
      'an update that failed twice in a row',
      1,
      (app) => app.fails('x.one', ExtensionFailureKinds.update, times: 2),
    );
    counts(
      'one that failed to load once',
      0,
      (app) => app.fails('x.one', ExtensionFailureKinds.load),
    );
    counts(
      'one that failed to load twice in a row',
      1,
      (app) => app.fails('x.one', ExtensionFailureKinds.load, times: 2),
    );
    counts(
      'one that hung, which it is told of the second time',
      1,
      (app) => app.fails(
        'x.one',
        ExtensionFailureKinds.load,
        message: storedLoadFault(CatalogFaultCode.hung, 'it hung'),
      ),
    );
    counts('one that is off', 0, (app) async {
      await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
      await app.plugins.setEnabled(_id('x.one'), false);
    });
    counts('an update that failed twice, of one that is off', 0, (app) async {
      await app.fails('x.one', ExtensionFailureKinds.update, times: 2);
      await app.plugins.setEnabled(_id('x.one'), false);
    });
    counts('an update that a site stopped, of one that is off', 0, (app) async {
      await app.fails(
        'x.one',
        ExtensionFailureKinds.update,
        message: _needsPerson('site.test'),
      );
      await app.plugins.setEnabled(_id('x.one'), false);
    });
    counts(
      'files that are gone, which the next pass gets',
      0,
      (app) =>
          app.fails('x.one', ExtensionFailureKinds.install, message: _lost),
    );
    counts(
      "files that are gone and couldn't be fetched",
      1,
      (app) => app.fails(
        'x.one',
        ExtensionFailureKinds.install,
        message: _lost,
        times: 2,
      ),
    );
    counts('files that are gone, of one that nobody lists', 1, (app) async {
      await app.installs('x.gone');
      await app.fails('x.gone', ExtensionFailureKinds.install, message: _lost);
    });
    counts("a person's own install that failed", 0, (app) async {
      await app.plugins.upsert(
        ExtensionPluginRecord(id: _id('x.two'), repositoryUrl: _repo),
      );
      await app.fails('x.two', ExtensionFailureKinds.install);
    });
    counts(
      "a repository that didn't answer",
      0,
      (app) => app.repository(
        ['x.one'],
        url: 'https://two.test/repo.json',
        error: CatalogFault(
          kind: CatalogErrorKind.unreachable,
          code: CatalogFaultCode.timeout,
        ).stored('no answer'),
      ),
    );
    counts(
      'a repository whose site wants to see a person',
      1,
      (app) => app.repository(
        ['x.one'],
        url: 'https://two.test/repo.json',
        error: _needsPerson('two.test'),
      ),
    );
    counts('the same site for two repositories', 1, (app) async {
      for (final path in ['a', 'b']) {
        await app.repository(
          ['x.one'],
          url: 'https://two.test/$path.json',
          error: _needsPerson('two.test'),
        );
      }
    });
    counts(
      "such a site's repository that is off",
      0,
      (app) => app.repository(
        ['x.one'],
        url: 'https://two.test/repo.json',
        error: _needsPerson('two.test'),
        enabled: false,
      ),
    );
    counts('a site an extension met, which wants a person', 1, (app) async {
      await app.registers('x.one');
      app.siteCheck(HostCheckState.needsPerson, by: {'js:x_one'});
    });
    counts('a site an extension met, which nobody can pass', 0, (app) async {
      await app.registers('x.one');
      app.siteCheck(HostCheckState.blocked, by: {'js:x_one'});
    });
    counts(
      'a site that only the artwork met',
      0,
      (app) async => app.siteCheck(HostCheckState.needsPerson),
    );
    counts('two extensions, each for its own reason', 2, (app) async {
      await app.installs('x.two');
      await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
      await app.fails('x.two', ExtensionFailureKinds.update, times: 3);
    });
  });

  group("counts Stremio's as its page does:", () {
    void counts(String what, int count, Future<void> Function(_App app) set) =>
        test('$what: $count', () async {
          final app = _app();
          await app.addOn('one');
          await set(app);
          await app.start();
          await app.rest(_stremio);
          expect(app.waits, {if (count > 0) _stremio: count});
          expect(app.log.where((line) => line.contains('mine')), isEmpty);

          final view = await StremioShelf(
            repositories: () => app.repositories,
            plugins: () => app.plugins,
            failures: () => app.failures,
          ).read().last;
          final checks = hubChecksOf(
            app.checks.checks,
            registered: () => const [],
            addOns: [
              for (final one in view.repositories!)
                ExtensionIds.stremio(one.url),
            ],
          );
          expect(hubWaiting(view, checks), count);
        });

    counts('nothing at all', 0, (_) async {});
    counts(
      'one to set up on its website',
      1,
      (app) => app.addOn('two', needsSetup: true),
    );
    counts(
      'one to set up, which is off',
      0,
      (app) => app.addOn('two', needsSetup: true, enabled: false),
    );
    counts(
      'one whose site wants to see a person',
      1,
      (app) => app.addOn('two', error: _needsPerson('two.test')),
    );
    counts(
      "such a site's add-on that is off",
      0,
      (app) =>
          app.addOn('two', error: _needsPerson('two.test'), enabled: false),
    );
    counts('two add-ons at one such site', 1, (app) async {
      for (final path in ['a', 'b']) {
        await app.addOn('two', path: path, error: _needsPerson('two.test'));
      }
    });
    counts(
      'one to set up whose site wants a person as well',
      1,
      (app) =>
          app.addOn('two', needsSetup: true, error: _needsPerson('two.test')),
    );
    counts(
      "one that didn't answer",
      0,
      (app) => app.addOn(
        'two',
        error: CatalogFault(
          kind: CatalogErrorKind.unreachable,
          code: CatalogFaultCode.timeout,
        ).stored('no answer'),
      ),
    );
    counts(
      'one whose own calls met such a site',
      1,
      (app) async =>
          app.siteCheck(HostCheckState.needsPerson, by: {'stremio:one.test'}),
    );
    counts('two at the host whose site one of them met', 1, (app) async {
      await app.addOn('one', path: 'b');
      app.siteCheck(HostCheckState.needsPerson, by: {'stremio:one.test'});
    });
    counts('a site met by one that is off', 0, (app) async {
      await app.addOn('two', enabled: false);
      app.siteCheck(HostCheckState.needsPerson, by: {'stremio:two.test'});
    });
    counts(
      'a site that one met and nobody can pass',
      0,
      (app) async =>
          app.siteCheck(HostCheckState.blocked, by: {'stremio:one.test'}),
    );
    counts(
      'one that was removed',
      0,
      (app) => app.addOn(
        'two',
        needsSetup: true,
        error: _needsPerson('two.test'),
        state: ExtensionRepository.removedState,
      ),
    );
    counts(
      'a debrid code that is refused, which waits on Accounts',
      0,
      (app) async =>
          app.debrid.say(const DebridRefused(DebridProvider.realDebrid)),
    );
    counts('one to set up, and a site', 2, (app) async {
      await app.addOn('two', needsSetup: true);
      await app.addOn('three', error: _needsPerson('three.test'));
    });
  });

  group("of Stremio's,", () {
    test(
      'a manifest is read once, and again only when it is another',
      () async {
        final app = _app();
        await app.addOn('one');
        await app.addOn('two');
        await app.start();
        expect(app.lists, 0, reason: 'the app is not idle yet');
        await app.rest(_stremio);
        expect(app.lists, 2);

        // The day's check, which brings nothing new.
        await app.checked('one', at: DateTime.utc(2026, 2));
        await app.checked('two', at: DateTime.utc(2026, 2));
        await app.settle();
        expect(app.idle.pending('extensions.attention.stremio'), isNull);
        expect(app.lists, 2);

        await app.addOn('two', needsSetup: true, at: DateTime.utc(2026, 3));
        await app.rest(_stremio);
        expect(app.waits, {_stremio: 1});
        await app.addOn('two', at: DateTime.utc(2026, 4));
        await app.rest(_stremio);
        expect(app.waits, isEmpty);
      },
    );

    for (final (what, set, clear)
        in <
          (
            String,
            Future<void> Function(_App app),
            Future<void> Function(_App app),
          )
        >[
          (
            'the one to set up is switched off',
            (app) => app.addOn('two', needsSetup: true),
            (app) => app.repositories.setEnabled(
              _stremio,
              'https://two.test/mine/manifest.json',
              false,
            ),
          ),
          (
            'the site of its last check is passed',
            (app) async {
              await app.addOn('two', error: _needsPerson('site.test'));
              app.siteCheck(HostCheckState.needsPerson);
            },
            (app) async => app.siteCheck(HostCheckState.cleared),
          ),
          (
            'the site that its calls met is passed',
            (app) async => app.siteCheck(
              HostCheckState.needsPerson,
              by: {'stremio:one.test'},
            ),
            (app) async =>
                app.siteCheck(HostCheckState.cleared, by: {'stremio:one.test'}),
          ),
        ]) {
      test('the count goes at once when $what', () async {
        final app = _app();
        await app.addOn('one');
        await set(app);
        await app.start();
        await app.rest(_stremio);
        expect(app.waits, {_stremio: 1});
        final lists = app.lists;

        await clear(app);
        await app.settle();
        expect(app.waits, isEmpty);
        expect(app.lists, lists);
        expect(app.idle.pending('extensions.attention.stremio'), isNull);
      });
    }
  });

  group('a page that opens before its shelf is read has an empty one', () {
    ShelfView? ahead(_App app, ExtensionSystem system) => app.container
        .read(extensionAttentionProvider.notifier)
        .shelfAhead(system);

    test('once the tables have told that nothing is there', () async {
      final app = _app();
      for (final system in ExtensionSystem.values) {
        expect(ahead(app, system), isNull, reason: 'before the start');
      }
      app.container.read(extensionAttentionProvider.notifier).start();
      for (final system in ExtensionSystem.values) {
        expect(ahead(app, system), isNull, reason: 'before they told');
      }
      await app.settle();
      for (final system in ExtensionSystem.values) {
        final shelf = ahead(app, system)!;
        expect(shelf.installed, isEmpty);
        expect(shelf.repositories, isEmpty);
      }
    });

    test('and none where a repository, an add-on that is off or an installed '
        'extension is there', () async {
      final app = _app();
      await app.installs('x.one', from: null);
      await app.nuvio(const []);
      await app.addOn('mine', enabled: false);
      await app.start();
      expect(ahead(app, _sky), isNull);
      expect(ahead(app, _nuvio), isNull);
      expect(ahead(app, _stremio), isNull);
      expect(ahead(app, ExtensionSystem.cloudstream), isNotNull);
    });

    test('and none any more as soon as something is added', () async {
      final app = _app();
      await app.start();
      await app.addOn('mine');
      await app.settle();
      expect(ahead(app, _stremio), isNull);
      expect(ahead(app, _sky), isNotNull);
    });
  });

  test('while nothing can count no list is read, and nothing waits for the '
      'app to be idle', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.installs('x.one');
    await app.start();
    await app.fails('x.one', ExtensionFailureKinds.load);
    await app.settle();
    app.siteCheck(HostCheckState.blocked);
    await app.settle();

    expect(app.idle.scheduled, isEmpty);
    expect(app.lists, 0);
    expect(app.told, isEmpty);
  });

  test('many changes are counted once, when the app is idle', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.start();
    for (final id in ['x.one', 'x.two', 'x.three']) {
      await app.installs(id);
      await app.fails(id, ExtensionFailureKinds.load, times: 2);
    }
    await app.settle();
    expect(app.waits, isEmpty, reason: 'the person is at the app');
    expect(app.lists, 0);

    final asked = app.idle.pending(_task)!;
    expect(asked.priority, IdlePriority.low);
    expect(
      asked.notBefore!.isAfter(DateTime.now()),
      isTrue,
      reason: 'more may come',
    );
    await app.rest();
    expect(app.told, [
      {_sky: 3},
    ]);
    expect(app.idle.pending(_task), isNull);
  });

  test('it goes at once when nothing is left that counts, and is told only '
      'when it changes', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.installs('x.one');
    await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
    await app.start();
    await app.rest();
    await app.fails('x.one', ExtensionFailureKinds.load);
    await app.rest();
    expect(app.told, [
      {_sky: 1},
    ]);

    await app.fails('x.one', ExtensionFailureKinds.load);
    await app.settle();
    expect(app.idle.pending(_task), isNotNull);
    await app.failures.clear(_id('x.one'));
    await app.settle();
    expect(app.told, [
      {_sky: 1},
      <ExtensionSystem, int>{},
    ]);
    expect(app.idle.pending(_task), isNull);
  });

  test('what was put right while it counted is not told', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.installs('x.one');
    await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
    await app.start();
    await app.settle();
    final counted = app.idle.run(_task);
    await app.failures.clear(_id('x.one'));
    await counted;
    await app.rest();
    expect(app.waits, isEmpty);
  });

  test(
    'a database that fails leaves the count, and names no address',
    () async {
      final app = _app();
      await app.repository(['x.one']);
      await app.installs('x.one');
      await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
      await app.start();
      await app.rest();

      app.fault = StateError('no rows of https://one.test/k3y7q2m9x/repo.json');
      await app.fails('x.one', ExtensionFailureKinds.update, times: 2);
      await app.rest();
      expect(app.waits, {_sky: 1});
      expect(app.log, ['attention: skystream not read: StateError']);

      app.fault = null;
      await app.failures.clear(_id('x.one'));
      await app.settle();
      expect(app.waits, isEmpty);
    },
  );

  for (final (what, act) in <(String, Future<void> Function(_App app))>[
    ('switched off', (app) => app.plugins.setEnabled(_id('x.one'), false)),
    ('removed', (app) => app.plugins.setUninstalled(_id('x.one'))),
  ]) {
    test('the site that an extension met waits no more once that is $what, as '
        'on the hub', () async {
      final app = _app();
      await app.repository(['x.one']);
      await app.installs('x.one');
      await app.registers('x.one');
      await app.start();
      app.siteCheck(HostCheckState.needsPerson, by: {'js:x_one'});
      await app.rest();
      expect(app.waits, {_sky: 1});

      // At once, though it is registered for a moment longer.
      await act(app);
      await app.settle();
      expect(app.waits, isEmpty);
    });
  }

  test('the site of one that is switched off and on again waits again, though '
      'it is registered a moment after its row', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.installs('x.one');
    await app.registers('x.one');
    await app.start();
    app.siteCheck(HostCheckState.needsPerson, by: {'js:x_one'});
    await app.rest();
    expect(app.waits, {_sky: 1});

    // As SkyStream's join does it: it follows the same rows, and reads first.
    await app.plugins.setEnabled(_id('x.one'), false);
    await app.settle();
    await app.container.read(skyStreamRuntimeProvider).unregister('x.one');
    await app.rest();
    expect(app.waits, isEmpty);

    await app.plugins.setEnabled(_id('x.one'), true);
    await app.settle();
    await app.registers('x.one');
    await app.rest();
    expect(app.waits, {_sky: 1});
  });

  group('while a site wants a person that an extension met, one that '
      'registers', () {
    Future<_App> met() async {
      final app = _app();
      await app.repository(['x.one', 'x.two']);
      await app.installs('x.one');
      await app.installs('x.two');
      await app.registers('x.one');
      await app.start();
      app.siteCheck(HostCheckState.needsPerson, by: {'js:x_one', 'js:x_two'});
      await app.rest();
      expect(app.waits, {_sky: 1});
      return app;
    }

    // What an update pass does, one after another.
    test(
      'and has nothing to do with it has no list read, forty in a row',
      () async {
        final app = await met();
        final read = app.lists;
        for (var i = 0; i < 40; i++) {
          await app.registers('y.n$i');
          await Future<void>.delayed(Duration.zero);
          if (app.idle.pending(_task) != null) await app.idle.run(_task);
        }
        // The one it is about, anew: a version, say.
        await app.registers('x.one');
        await app.rest();
        expect(app.lists, read);
        expect(app.waits, {_sky: 1});
      },
    );

    test('and has met it too is counted, by one reading', () async {
      final app = await met();
      final read = app.lists;
      // The other one goes: nobody that is there has met it.
      await app.container.read(skyStreamRuntimeProvider).unregister('x.one');
      await app.rest();
      expect(app.waits, isEmpty);
      expect(app.lists, read);

      await app.registers('x.two');
      await app.rest();
      expect(app.waits, {_sky: 1});
      expect(app.lists, read + 1);
    });
  });

  // 6C-13c's review, 3: whom the sites are about is the same two before and
  // after, but one of the sites is nobody's any more.
  test('an update that drops the provider which met one of two sites is '
      'counted', () async {
    final app = _app();
    await app.repository(['x.one', 'x.two']);
    await app.installs('x.one');
    await app.installs('x.two');
    await app.registers('x.one', sub: 'old');
    await app.registers('x.two');
    await app.start();
    String met(String id) => app.container
        .read(skyStreamRuntimeProvider)
        .registered
        .singleWhere((one) => one.plugin.id == id)
        .providers!
        .map((one) => 'js:${one.namespace}')
        .single;
    app.siteChecks(HostCheckState.needsPerson, {
      'first.test': {met('x.one')},
      'second.test': {'js:x_one', met('x.two')},
    });
    await app.rest();
    expect(app.waits, {_sky: 2});

    await app.registers('x.one', sub: 'new');
    await app.rest();
    expect(app.waits, {_sky: 1});
  });

  test('a press while the lists are read: what was read is counted', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.installs('x.one');
    await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
    await app.start();
    final idle = FakeIdleContext();
    app.onList = () => idle.shouldYield = true;
    await app.idle.run(_task, context: idle);
    expect(app.lists, 1);
    expect(app.waits, {_sky: 1});
  });

  for (final (system, add) in [
    (
      _sky,
      (_App app, String name) async {
        await app.repository(['x.$name'], url: 'https://$name.test/repo.json');
        await app.installs('x.$name');
        await app.fails('x.$name', ExtensionFailureKinds.load, times: 2);
      },
    ),
    (_stremio, (_App app, String name) => app.addOn(name, needsSetup: true)),
  ]) {
    test('a film that starts between two lists has the device to itself, and '
        'after it ${system.name} is read on from there', () async {
      final task = 'extensions.attention.${system.name}';
      final app = _app();
      await add(app, 'one');
      await add(app, 'two');
      await app.start();
      final idle = FakeIdleContext();
      app.onList = () => idle.shouldYield = true;
      final run = app.idle.run(task, context: idle);
      await idle.whenWaiting();
      expect(app.lists, 1);
      expect(app.waits, isEmpty);

      app.onList = null;
      idle.shouldYield = false;
      await run;
      expect(app.lists, 2);
      expect(app.waits, {system: 2});
    });
  }

  test("a site's check that changes nothing that counts has no list read "
      'again', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.installs('x.one');
    await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
    await app.start();
    await app.rest();
    expect(app.waits, {_sky: 1});
    final read = app.lists;
    for (var i = 0; i < 3; i++) {
      app.siteCheck(HostCheckState.checking);
      await app.rest();
    }
    expect(app.lists, read);
  });

  // As the hub's buttons call it. What each state offers is the detail's test.
  group('nothing waits any more, over the real catalog, once', () {
    Future<SkyStreamCatalog> catalogOf(_App app) async {
      final root = await Directory.systemTemp.createTemp('attention_');
      final scheduler = LaneScheduler(
        limits: const LaneLimits(js: 1, cloudstream: 1, http: 2),
      );
      addTearDown(() async {
        await scheduler.close();
        await root.delete(recursive: true);
      });
      final http = _Files();
      return SkyStreamCatalog(
        fetcher: CatalogFetcher(
          http: http,
          scheduler: scheduler,
          clearance: _NoClearance(),
        ),
        shortcodes: CatalogShortcodes(http: http, scheduler: scheduler),
        pluginRoot: () => root,
        repositories: () => app.repositories,
        plugins: () => app.plugins,
        failures: () => app.failures,
        data: () => ExtensionDataStore(app.db),
        writes: () => ExtensionCatalogStore(app.db),
        githubProxy: () => false,
        log: (line, {bool warning = false}) {},
      );
    }

    final one = _id('x.one');
    Future<void> again(_App app, SkyStreamCatalog catalog) =>
        catalog.install(one, repositoryUrl: _repo, scope: CallScope());
    Future<void> off(_App app, SkyStreamCatalog catalog) =>
        catalog.setEnabled(one, false);
    Future<void> away(_App app, SkyStreamCatalog catalog) =>
        catalog.uninstall(one);
    Future<void> passed(_App app, SkyStreamCatalog catalog) async =>
        app.siteCheck(HostCheckState.cleared, by: {'js:x_one'});
    Future<void> gone(_App app, SkyStreamCatalog catalog) =>
        catalog.removeRepository(_repo);

    for (final (what, set, ways)
        in <
          (
            String,
            Future<void> Function(_App),
            Map<String, Future<void> Function(_App, SkyStreamCatalog)>,
          )
        >[
          (
            'an update that failed twice',
            (app) async {
              await app.installs('x.one', version: '0');
              await app.fails('x.one', ExtensionFailureKinds.update, times: 2);
            },
            {
              'is tried again': again,
              'is of one switched off': off,
              'is of one removed': away,
            },
          ),
          (
            "one whose files are gone and couldn't be fetched",
            (app) => app.fails(
              'x.one',
              ExtensionFailureKinds.install,
              message: _lost,
              times: 2,
            ),
            {'is fetched again': again, 'is removed': away},
          ),
          (
            'one that did not load twice, its files being damaged',
            (app) => app.fails(
              'x.one',
              ExtensionFailureKinds.load,
              message: _damaged,
              times: 2,
            ),
            {
              'is installed again': again,
              'is switched off': off,
              'is removed': away,
            },
          ),
          (
            'one whose site wants a person',
            (app) async {
              await app.registers('x.one');
              app.siteCheck(HostCheckState.needsPerson, by: {'js:x_one'});
            },
            {
              'has its site passed': passed,
              'is switched off': off,
              'is removed': away,
            },
          ),
          (
            'a repository whose site wants a person',
            (app) =>
                app.repository(['x.one'], error: _needsPerson('site.test')),
            {'has its site passed': passed, 'is removed': gone},
          ),
        ]) {
      for (final MapEntry(key: way, value: press) in ways.entries) {
        test('$what $way', () async {
          final app = _app();
          await app.repository(['x.one']);
          await app.installs('x.one');
          await set(app);
          await app.start();
          await app.rest();
          expect(app.waits, {_sky: 1});

          await press(app, await catalogOf(app));
          await app.rest();
          expect(app.waits, isEmpty);
        });
      }
    }
  });

  group("counts CloudStream's as its hub does:", () {
    const cloud = ExtensionSystem.cloudstream;
    ExtensionId idOf(String name) => ExtensionIds.cloudStream(_repo, name);

    void counts(String what, int count, Future<void> Function(_App app) set) =>
        test('$what: $count', () async {
          final app = _app();
          final at = DateTime.utc(2026);
          await app.repositories.upsert(
            ExtensionRepository(
              system: cloud,
              url: _repo,
              kind: ExtensionRepository.repositoryKind,
              state: ExtensionRepository.activeState,
              addedAt: at,
            ),
          );
          await app.repositories.recordCheck(
            cloud,
            _repo,
            at: at,
            updatedAt: at,
            listingJson: jsonEncode({
              'url': _repo,
              'name': 'One',
              'plugins': [
                for (final name in ['One', 'Two'])
                  {
                    'internalName': name,
                    'name': name,
                    'version': 1,
                    'url': 'https://one.test/$name.cs3',
                    'status': 1,
                  },
              ],
            }),
          );
          for (final name in ['One', 'Two']) {
            await app.plugins.setInstalled(
              idOf(name),
              version: '1',
              repositoryUrl: _repo,
              name: name,
            );
          }
          await set(app);
          await app.start();
          await app.rest(cloud);
          expect(app.waits, {if (count > 0) cloud: count});

          final shelf = CloudStreamShelf(
            repositories: () => app.repositories,
            plugins: () => app.plugins,
            failures: () => app.failures,
          );
          final checks = hubChecksOf(
            app.checks.checks,
            registered: () => const [],
          );
          expect(hubWaiting(await shelf.read().last, checks), count);
          expect(app.log.any((line) => line.contains(idOf('One').id)), isFalse);
        });

    Future<void> fails(_App app, String name, String kind, int times) async {
      for (var i = 0; i < times; i++) {
        await app.failures.record(idOf(name), kind, 'it threw');
      }
    }

    counts('nothing at all', 0, (_) async {});
    counts(
      'one that never loads',
      1,
      (app) => fails(app, 'One', ExtensionFailureKinds.load, 2),
    );
    counts('one that never loads, and one whose update fails', 2, (app) async {
      await fails(app, 'One', ExtensionFailureKinds.load, 2);
      await fails(app, 'Two', ExtensionFailureKinds.update, 3);
    });
    counts('a repository whose site wants a person', 1, (app) async {
      await app.repositories.recordCheck(
        cloud,
        _repo,
        at: DateTime.utc(2026, 2),
        error: _needsPerson('site.test'),
      );
      app.siteCheck(HostCheckState.needsPerson);
    });
  });

  group('of Nuvio, which installs nothing, it counts', () {
    void counts(
      String what,
      int count,
      Future<void> Function(_App app) set, {
      Map<String, Object?> more = const {},
    }) => test('$what: $count', () async {
      final app = _app();
      await app.nuvio([
        {'id': 'one', ...more},
        {'id': 'two'},
      ]);
      await set(app);
      await app.start();
      await app.rest(_nuvio);
      expect(app.waits[_nuvio] ?? 0, count);
    });

    final one = _scraper('one');
    counts('a scraper that failed to load twice', 1, (app) => app.breaks(one));
    counts('one that somebody switched off', 0, (app) async {
      await app.breaks(one);
      await app.plugins.setAllEnabled({one: false});
    });
    counts(
      'one that is off by itself',
      0,
      (app) => app.breaks(one),
      more: {'enabled': false},
    );
    counts('one that is off by itself, and switched on', 1, (app) async {
      await app.breaks(one);
      await app.plugins.setAllEnabled({one: true});
    }, more: {'enabled': false});
    counts(
      'one that is not for this device',
      0,
      (app) => app.breaks(one),
      more: {
        'disabledPlatforms': ['android'],
      },
    );
    counts('one whose password is missing', 1, (app) async {
      app.container.read(_missing.notifier).now({one});
    });
    counts('such a one that is off', 0, (app) async {
      app.container.read(_missing.notifier).now({one});
      await app.plugins.setAllEnabled({one: false});
    });
    counts('a site that one met, which wants a person', 1, (app) async {
      app.siteCheck(HostCheckState.needsPerson, by: {one.label});
    });
    counts('such a site of one that is off', 0, (app) async {
      app.siteCheck(HostCheckState.needsPerson, by: {one.label});
      await app.plugins.setAllEnabled({one: false});
    });
  });

  test('a password that is typed again waits no more', () async {
    final app = _app();
    await app.nuvio([
      {'id': 'one'},
    ]);
    final missing = app.container.read(_missing.notifier)
      ..now({_scraper('one')});
    await app.start();
    await app.rest(_nuvio);
    expect(app.waits, {_nuvio: 1});
    missing.now(const {});
    await app.settle();
    expect(app.waits, isEmpty);
  });

  for (final (system, key) in [
    (ExtensionSystem.cloudstream, PrefKeys.cloudStreamEnabled),
    (_nuvio, PrefKeys.nuvioEnabled),
  ]) {
    test('nothing of ${system.name} counts while it is off, from the start or '
        'by its switch, and it is counted again once it is on', () async {
      await _prefs.set(key, false);
      final app = _app();
      final id = switch (system) {
        _nuvio => _scraper('one'),
        _ => ExtensionId(system, 'x.one'),
      };
      if (system == _nuvio) {
        await app.nuvio([
          {'id': 'one'},
        ]);
      } else {
        await app.plugins.upsert(ExtensionPluginRecord(id: id));
        await app.plugins.setInstalled(id, version: '1');
      }
      await app.breaks(id);
      await app.start();
      await app.rest(system);
      expect(app.waits, isEmpty);
      expect(app.lists, 0, reason: 'no list is read for it');

      await _prefs.set(key, true);
      await app.rest(system);
      expect(app.waits, {system: 1});
      await _prefs.set(key, false);
      await app.settle();
      expect(app.waits, isEmpty);
    });
  }

  test('it ends with the app', () async {
    final app = _app();
    await app.repository(['x.one']);
    await app.installs('x.one');
    await app.fails('x.one', ExtensionFailureKinds.load, times: 2);
    await app.start();
    await app.settle();
    expect(app.idle.pending(_task), isNotNull);
    app.container.dispose();
    expect(app.idle.pending(_task), isNull);
    expect(app.checks.listening, isFalse);
  });
}
