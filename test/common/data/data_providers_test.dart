import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:dio/dio.dart' show Dio, Interceptor, Options;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart'
    show Override, ProviderException, ProviderListenable;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, HttpCacheInterceptor, HttpCachePolicy, SkyNetExtra;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/data/known_channels.dart';
import 'package:skystream/common/data/legacy_prefs_source.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/common/playback/last_film.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' show LogLevel;

import '../../data/v2_fixtures.dart';

// The data wiring of lib/common/data/data_providers.dart. The installs come
// from the 1I-14 fixtures: the `bookmarks` shape (120 bookmarks) is written once
// in setUpAll and copied into each test's own directory. The database goes in
// that same directory, as it does in the app, where the support directory holds
// both v2's boxes and skystream.db.
//
// Never import v2's lib/features/search/data/search_history_store.dart into this
// file without a prefix: its provider and its class share their names with the
// ones of the data layer.

/// A trigger that makes the database refuse the library step's rows: the import
/// then fails in that step with a [V2ImportException], as a full disk would
/// make it fail.
const String _refuseBookmarks =
    'CREATE TRIGGER refuse_library BEFORE INSERT ON bookmarks '
    "BEGIN SELECT RAISE(ABORT, 'library refused'); END";

/// A request that opts in to the HTTP cache.
final Options _cached = Options(
  extra: {SkyNetExtra.cache: const HttpCachePolicy(ttl: Duration(hours: 1))},
);

/// A clearance hook that is ready at once and has no interceptor, so that the
/// client the test builds stays off the real `Clearance`.
class _IdleHook implements ClearanceHook {
  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) => null;
}

/// A reader whose folder can't be listed.
class _Unlisted extends V2BoxReader {
  _Unlisted(super.dir);

  @override
  Future<bool> hasV2Data() async => throw const FileSystemException('x', 'y');
}

/// An importer that notes every call of [run], to tell who ran the import.
class _SpyImporter extends V2Importer {
  _SpyImporter({
    required super.db,
    required super.prefs,
    required super.secure,
    required super.copies,
    required super.v2Directory,
    super.debugReader,
  });

  /// What each call of [run] returned, in order.
  final List<Future<ImportReport>> runs = [];

  /// Completes with the second call of [run].
  final Completer<void> secondRun = Completer<void>();

  @override
  Future<ImportReport> run({
    void Function(ImportProgress progress)? onProgress,
  }) {
    final future = super.run(onProgress: onProgress);
    runs.add(future);
    if (runs.length == 2) secondRun.complete();
    return future;
  }
}

/// A reader that notes every read, and holds the first read of one box until
/// [release], so that a test can do something else while that run is in
/// flight.
class _GatedReader extends V2BoxReader {
  _GatedReader(super.dir, this.gated);

  final V2Box gated;

  /// Completes when the read of [gated] has started.
  final Completer<void> reached = Completer<void>();
  final Completer<void> _released = Completer<void>();

  /// The boxes read, in order.
  final List<V2Box> reads = [];

  void release() => _released.complete();

  @override
  Future<R> readWith<R>(
    V2Box box,
    R Function(V2BoxSnapshot snapshot) map,
  ) async {
    reads.add(box);
    if (box == gated && !reached.isCompleted) {
      reached.complete();
      await _released.future;
    }
    return super.readWith(box, map);
  }
}

/// Whether each store's view is warm, by store. `DownloadRecordStore` has no
/// view.
Map<String, bool> _warmth(ProviderContainer c) => {
  'history': c.read(historyStoreProvider).isWarm,
  'episodeWatch': c.read(episodeWatchStoreProvider).isWarm,
  'bookmarks': c.read(bookmarkStoreProvider).isWarm,
  'searchHistory': c.read(searchHistoryStoreProvider).isWarm,
  'extensionData': c.read(extensionDataStoreProvider).isWarm,
  'trackerSync': c.read(trackerSyncStoreProvider).isWarm,
};

/// Expects every store's view to be [warm], or none to be.
void _expectWarm(ProviderContainer c, {required bool warm}) {
  final warmth = _warmth(c);
  expect(warmth, {for (final store in warmth.keys) store: warm});
}

void main() {
  late V2Template template;
  late Directory dir;
  late Preferences prefs;
  final containers = <ProviderContainer>[];

  setUpAll(() async {
    template = await V2Template.write(V2Shape.bookmarks);
  });

  tearDownAll(() => template.delete());

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('data_providers_');
    // The legacy store, which the DoH settings of skyDioProvider read.
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await Preferences.open();
  });

  // Disposing a container closes the database it opened (ref.onDispose), on the
  // database's own isolate and with nothing waiting for it. The next test may
  // open its database while the last is still closing, and drift would warn:
  // its warning is about two instances over one file, and each test's database
  // has a directory of its own.
  final warnedAboutSeveral = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  tearDownAll(
    () =>
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = warnedAboutSeveral,
  );

  tearDown(() {
    for (final c in containers) {
      c.dispose();
    }
    containers.clear();
    dir.deleteSync(recursive: true);
  });

  /// A container over the test's directory and preferences, as start-up makes
  /// it, with [overrides] on top. It is disposed in the tear-down.
  ProviderContainer container({List<Override> overrides = const []}) {
    final c = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(dir),
        preferencesProvider.overrideWithValue(prefs),
        ...overrides,
      ],
    );
    containers.add(c);
    return c;
  }

  /// Makes the importer of the container a [_SpyImporter] over the same
  /// database, preferences, secure store and directory the provider would
  /// give it, reading with [reader] when one is given.
  Override spying({V2BoxReader? reader}) => v2ImporterProvider.overrideWith(
    (ref) => _SpyImporter(
      db: ref.watch(appDatabaseProvider),
      prefs: ref.watch(preferencesProvider),
      secure: ref.watch(platformSecureStoreProvider),
      copies: ref.watch(secretCopiesProvider),
      v2Directory: ref.watch(appSupportDirectoryProvider),
      debugReader: reader,
    ),
  );

  group('the start-up providers', () {
    test('without an override, the support directory and the preferences '
        'throw', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);

      // Riverpod 3.4.3 wraps what a provider throws in a ProviderException,
      // so a reader cannot tell the UnimplementedError by its type.
      expect(
        () => c.read(appSupportDirectoryProvider),
        throwsA(
          isA<ProviderException>().having(
            (e) => '$e',
            'text',
            contains('appSupportDirectoryProvider is overridden at start-up'),
          ),
        ),
      );
      expect(
        () => c.read(preferencesProvider),
        throwsA(
          isA<ProviderException>().having(
            (e) => '$e',
            'text',
            contains('preferencesProvider is overridden at start-up'),
          ),
        ),
      );
    });
  });

  group('appDatabaseProvider', () {
    test('the database opens in the support directory, once', () async {
      final c = container();
      final db = c.read(appDatabaseProvider);
      expect(identical(db, c.read(appDatabaseProvider)), isTrue);
      await db.customSelect('SELECT 1').get();
      expect(File(p.join(dir.path, 'skystream.db')).existsSync(), isTrue);
    });

    test('disposing the container closes the database', () async {
      final c = container();
      final db = c.read(appDatabaseProvider);
      await db.customSelect('SELECT 1').get();

      c.dispose();

      // The database closes on its own isolate a moment later. A closed one
      // refuses every statement.
      Future<bool> refuses() async {
        try {
          await db.customSelect('SELECT 1').get();
          return false;
        } catch (_) {
          return true;
        }
      }

      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (!await refuses()) {
        if (DateTime.now().isAfter(deadline)) {
          fail('the database is still open');
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });

    // The whole-phase review's Minor 4: start-up's Restart waits for it.
    test('the close of a database it lets go is kept until it ends', () async {
      final closes = DatabaseCloses();
      final c = container(
        overrides: [databaseClosesProvider.overrideWithValue(closes)],
      );
      final db = c.read(appDatabaseProvider);
      await db.customSelect('SELECT 1').get();

      c.dispose();
      var settled = false;
      unawaited(
        closes.settle(const Duration(seconds: 10)).then((_) => settled = true),
      );
      await Future<void>.delayed(Duration.zero);
      expect(settled, isFalse, reason: 'the close runs on its own isolate');
      await closes.settle(const Duration(seconds: 10));
      await expectLater(
        db.customSelect('SELECT 1').get(),
        throwsA(anything),
        reason: 'closed by the time the wait ends',
      );
    });
  });

  test('the wait for the closes says whether they have ended', () async {
    final closes = DatabaseCloses();
    const limit = Duration(milliseconds: 50);
    expect(await closes.settle(limit), isTrue);
    final running = Completer<void>();
    closes
      ..add(Future<void>.error(StateError('it had ended already')))
      ..add(running.future);
    expect(await closes.settle(limit), isFalse);
    running.complete();
    expect(await closes.settle(limit), isTrue);
  });

  group('the stores and the importer', () {
    test('Windows alone gets the store that looks at its one file first, and '
        'Linux the one that asks for a password once', () {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      for (final platform in TargetPlatform.values) {
        debugDefaultTargetPlatformOverride = platform;
        final store = container().read(platformSecureStoreProvider);
        expect(
          (store is OneFileSecureStore, store is KeyRingStore),
          (
            platform == TargetPlatform.windows,
            platform == TargetPlatform.linux,
          ),
          reason: platform.name,
        );
      }
      // The file has one keeper, and the key ring's no holds, also after a
      // restart inside the app.
      for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(
          container().read(platformSecureStoreProvider),
          same(container().read(platformSecureStoreProvider)),
          reason: platform.name,
        );
      }
    });

    test('each is one instance, kept when nobody listens', () async {
      final c = container();
      final providers = <(String, ProviderListenable<Object>)>[
        ('appDatabase', appDatabaseProvider),
        ('platformSecureStore', platformSecureStoreProvider),
        ('secureStore', secureStoreProvider),
        ('v2Importer', v2ImporterProvider),
        ('history', historyStoreProvider),
        ('episodeWatch', episodeWatchStoreProvider),
        ('bookmark', bookmarkStoreProvider),
        ('downloadRecord', downloadRecordStoreProvider),
        ('searchHistory', searchHistoryStoreProvider),
        ('extensionData', extensionDataStoreProvider),
        ('trackerSync', trackerSyncStoreProvider),
        ('extensionRepository', extensionRepositoryStoreProvider),
        ('extensionPlugin', extensionPluginStoreProvider),
        ('extensionFailure', extensionFailureStoreProvider),
        ('extensionCatalog', extensionCatalogStoreProvider),
        ('homeSnapshot', homeSnapshotStoreProvider),
      ];
      final first = [for (final (_, provider) in providers) c.read(provider)];

      // Nobody listens. A provider that is not kept alive would be built
      // again, and a store built again has a view of its own: it sees only
      // its own writes.
      await c.pump();

      for (var i = 0; i < providers.length; i++) {
        final (name, provider) = providers[i];
        expect(identical(c.read(provider), first[i]), isTrue, reason: name);
      }
      // The importer has the platform's store as it is, and everything else has
      // what keeps a plain copy of what that store refuses (ruling 6E-R5).
      expect(first[1], isA<FlutterSecureStore>());
      expect(first[2], isA<AppSecrets>());
    });

    test(
      'a title that leaves the history is no known channel any more, and the '
      'player keeps nothing of the last film',
      () async {
        var forgotten = 0;
        final c = container(
          overrides: [
            forgetLastFilmProvider.overrideWithValue(() async => ++forgotten),
          ],
        );
        final known = KnownChannels(c.read(preferencesProvider))
          ..keep('one', 'one')
          ..keep('two', 'two');
        final history = c.read(historyStoreProvider);
        for (final url in ['one', 'two']) {
          await history.saveProgress(
            HistoryEntry(
              titleUrl: url,
              title: url,
              posterUrl: '',
              contentType: 'movie',
              positionMs: 1,
              durationMs: 0,
              updatedAtMs: 1,
            ),
          );
        }
        expect(forgotten, 0);
        await history.remove('one');
        expect(forgotten, 1);
        expect(known.has('one', 'one'), isFalse);
        expect(known.has('two', 'two'), isTrue);
        await history.clear();
        expect(forgotten, 2);
        expect(known.has('two', 'two'), isFalse);
      },
    );

    test('the snapshot store is rebuilt when the database is', () {
      final c = container();
      final before = c.read(homeSnapshotStoreProvider);
      final db = c.read(appDatabaseProvider);

      c.invalidate(appDatabaseProvider);

      expect(identical(c.read(appDatabaseProvider), db), isFalse);
      expect(identical(c.read(homeSnapshotStoreProvider), before), isFalse);
    });
  });

  group('the extension stores and the legacy source', () {
    test('the extension stores are rebuilt when the database is', () {
      final c = container();
      final before = [
        c.read(extensionRepositoryStoreProvider),
        c.read(extensionPluginStoreProvider),
        c.read(extensionFailureStoreProvider),
        c.read(extensionCatalogStoreProvider),
      ];
      final db = c.read(appDatabaseProvider);

      c.invalidate(appDatabaseProvider);

      expect(identical(c.read(appDatabaseProvider), db), isFalse);
      expect(
        identical(c.read(extensionRepositoryStoreProvider), before[0]),
        isFalse,
      );
      expect(
        identical(c.read(extensionPluginStoreProvider), before[1]),
        isFalse,
      );
      expect(
        identical(c.read(extensionFailureStoreProvider), before[2]),
        isFalse,
      );
      expect(
        identical(c.read(extensionCatalogStoreProvider), before[3]),
        isFalse,
      );
    });

    test('AppLegacyPrefsSource reads a value of the legacy store', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.extension_repo_urls': ['https://a.test/repo.json'],
        'flutter.cloudstream_enabled_v1': false,
      });
      const source = AppLegacyPrefsSource();
      expect(await source.get('extension_repo_urls'), [
        'https://a.test/repo.json',
      ]);
      expect(await source.get('cloudstream_enabled_v1'), false);
    });

    test('AppLegacyPrefsSource gives null for a missing key', () async {
      expect(await const AppLegacyPrefsSource().get('nope'), isNull);
    });

    test('the importer the provider builds runs the extensions step', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.extension_repo_urls': ['https://a.test/repo.json'],
      });
      await template.copyTo(dir);
      final c = container();

      final report = await c.read(v2ImporterProvider).run();

      expect(report.steps, contains(ImportStep.extensions));
      final repos = await c
          .read(extensionRepositoryStoreProvider)
          .list(ExtensionSystem.skystream);
      expect(repos.map((r) => r.url), ['https://a.test/repo.json']);
    });
  });

  group('dataReadyProvider', () {
    test(
      'dataReady imports a pending install, then every view is warm',
      () async {
        await template.copyTo(dir);
        final c = container();

        await c.read(dataReadyProvider.future);

        final bookmarks = c.read(bookmarkStoreProvider);
        expect(bookmarks.isWarm, isTrue);
        expect(
          bookmarks.peekAllInLegacyOrder(),
          hasLength(template.expect.bookmarks),
        );
        _expectWarm(c, warm: true);
        expect(await c.read(v2ImporterProvider).status(), ImportStatus.done);
        expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
      },
    );

    test(
      'dataReady joins a run already started by the migration screen',
      () async {
        await template.copyTo(dir);
        final reader = _GatedReader(dir, V2Box.library);
        final c = container(overrides: [spying(reader: reader)]);
        final importer = c.read(v2ImporterProvider) as _SpyImporter;
        final bookmarks = c.read(bookmarkStoreProvider);

        // The migration screen's run, held in the middle of the import.
        final screen = importer.run();
        await reader.reached.future;
        var ready = false;
        final data = c
            .read(dataReadyProvider.future)
            .whenComplete(() => ready = true);
        await importer.secondRun.future;

        // dataReady is waiting on that run, and warmed nothing: a view built
        // now would miss the library the run is about to write. The wait is
        // long enough for a warm-up that wrongly started to have finished.
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(ready, isFalse);
        _expectWarm(c, warm: false);

        reader.release();
        await Future.wait([screen, data]);

        expect(importer.runs, hasLength(2));
        expect(
          identical(importer.runs[0], importer.runs[1]),
          isTrue,
          reason: 'one run: dataReady joined it',
        );
        expect(
          reader.reads.where((box) => box == V2Box.library),
          hasLength(1),
          reason: 'the library box was read once',
        );
        _expectWarm(c, warm: true);
        expect(
          bookmarks.peekAllInLegacyOrder(),
          hasLength(template.expect.bookmarks),
        );
      },
    );

    test(
      'dataReady on a done install warms the views without importing',
      () async {
        // v2's boxes are there, and a run would import them.
        await template.copyTo(dir);
        await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
        final c = container(overrides: [spying()]);
        final importer = c.read(v2ImporterProvider) as _SpyImporter;

        await c.read(dataReadyProvider.future);

        expect(importer.runs, isEmpty, reason: 'no import ran');
        final db = c.read(appDatabaseProvider);
        expect(await db.select(db.importCheckpoints).get(), isEmpty);
        expect(await db.select(db.bookmarks).get(), isEmpty);
        _expectWarm(c, warm: true);
        expect(c.read(bookmarkStoreProvider).peekAllInLegacyOrder(), isEmpty);
      },
    );

    test(
      'dataReady on an install with nothing to import only marks it done',
      () async {
        // The directory holds none of v2's boxes: v2 never ran here.
        final c = container(overrides: [spying()]);
        final importer = c.read(v2ImporterProvider) as _SpyImporter;
        expect(await importer.status(), ImportStatus.notNeeded);

        await c.read(dataReadyProvider.future);

        expect(importer.runs, hasLength(1), reason: 'run() marked it done');
        expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
        final db = c.read(appDatabaseProvider);
        expect(await db.select(db.importCheckpoints).get(), isEmpty);
        _expectWarm(c, warm: true);
        expect(c.read(bookmarkStoreProvider).peekAllInLegacyOrder(), isEmpty);
      },
    );

    // Plan 6G, 6G-2s: those that were there before the update share what v2 had
    // for a scraper's id, and nobody who comes after it does.
    test('dataReady notes which Nuvio repositories the import brought, before '
        'anybody can add one', () async {
      const had = [
        'https://one.test/manifest.json',
        'https://two.test/manifest.json',
      ];
      const later = 'https://later.test/manifest.json';
      SharedPreferences.setMockInitialValues({
        'flutter.nuvio_repos_v1': [
          for (final url in had)
            jsonEncode({
              'manifestUrl': url,
              'manifest': {
                'scrapers': [
                  {'id': 'a'},
                ],
              },
            }),
        ],
        'flutter.nuvio_scraper_settings_a': '{"quality":"hd"}',
      });
      await template.copyTo(dir);
      final c = container();

      await c.read(dataReadyProvider.future);

      final settings = c.read(nuvioSettingsStoreProvider);
      expect(await settings.openShares(), had);
      await c
          .read(extensionRepositoryStoreProvider)
          .upsert(
            ExtensionRepository(
              system: ExtensionSystem.nuvio,
              url: later,
              kind: ExtensionRepository.repositoryKind,
              state: ExtensionRepository.activeState,
              addedAt: DateTime.utc(2026),
            ),
          );
      Future<String?> has(String url) async =>
          (await settings.read(ExtensionIds.nuvio(url, 'a'))).value;
      for (final url in had) {
        expect(await has(url), '{"quality":"hd"}');
      }
      expect(await has(later), isNull);
    });

    test('dataReady goes on when that can not be noted, and says so in the '
        'log', () async {
      await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
      talker.cleanHistory();
      final c = container();
      await c
          .read(appDatabaseProvider)
          .customStatement(
            'CREATE TRIGGER refuse_note BEFORE INSERT ON extension_data '
            "WHEN NEW.owner = '/shared/' BEGIN SELECT RAISE(ABORT, 'full'); "
            'END',
          );

      await c.read(dataReadyProvider.future);

      _expectWarm(c, warm: true);
      final said = [
        for (final entry in talker.history)
          if (entry.message case final String message
              when message.startsWith("Data: whose Nuvio's settings"))
            (entry.logLevel, message.contains('full')),
      ];
      expect(said, [(LogLevel.warning, false)]);
    });

    test(
      'dataReady completes with the error of a failed warm-up as it is',
      () async {
        // A done install: there is no import to fail. The database is closed
        // under the stores, so that reading their tables fails.
        await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
        final c = container();
        final db = c.read(appDatabaseProvider);
        await db.customSelect('SELECT 1').get();
        await db.close();

        // The warm-up's own error, unwrapped: drift's, for a statement sent to
        // a closed connection, which the value-free errors pass as they are
        // (1I's b11: any error but the importer's passed here).
        await expectLater(
          c.read(dataReadyProvider.future),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('the connection was closed'),
            ),
          ),
        );

        _expectWarm(c, warm: false);
      },
    );

    group('when the import fails', () {
      /// The container of an install whose library step the database refuses,
      /// after `dataReady` has failed on it.
      Future<ProviderContainer> failed({
        List<Override> overrides = const [],
      }) async {
        await template.copyTo(dir);
        final c = container(overrides: overrides);
        await c.read(appDatabaseProvider).customStatement(_refuseBookmarks);
        await expectLater(
          c.read(dataReadyProvider.future),
          throwsA(isA<V2ImportException>()),
        );
        return c;
      }

      test('dataReady completes with the V2ImportException, warms nothing and '
          'does not try again by itself', () async {
        await template.copyTo(dir);
        final c = container(overrides: [spying()]);
        final importer = c.read(v2ImporterProvider) as _SpyImporter;
        await c.read(appDatabaseProvider).customStatement(_refuseBookmarks);
        // As start-up's page listens: Riverpod tries a failed provider again
        // only while somebody does.
        final said = <AsyncValue<void>>[];
        c.listen(dataReadyProvider, (_, now) => said.add(now));

        await expectLater(
          c.read(dataReadyProvider.future),
          throwsA(
            isA<V2ImportException>().having(
              (e) => e.step,
              'step',
              ImportStep.library,
            ),
          ),
        );

        expect(c.read(dataReadyProvider), isA<AsyncError<void>>());
        _expectWarm(c, warm: false);
        expect(await importer.status(), ImportStatus.interrupted);
        // Riverpod's own retry of a failed provider would start in 200 ms,
        // and run the import again.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(importer.runs, hasLength(1));
        expect(said, [isA<AsyncError<void>>()]);
        expect(c.read(dataReadyProvider), isA<AsyncError<void>>());
      });

      // The run says so, behind its own page: start-up's look at the folder fails
      // too, and counts as "there may be data".
      test(
        'a folder of v2 that can not be listed is a V2ImportException, too',
        () async {
          final c = container(overrides: [spying(reader: _Unlisted(dir))]);
          await expectLater(
            c.read(dataReadyProvider.future),
            throwsA(
              isA<V2ImportException>()
                  .having((it) => it.step, 'step', isNull)
                  .having(
                    (it) => it.reason,
                    'reason',
                    V2ImportTrouble.outsideSteps,
                  ),
            ),
          );
          _expectWarm(c, warm: false);
        },
      );

      test('"Try again" invalidates dataReady: the import goes on from where '
          'it stopped, and then the views are warm', () async {
        final c = await failed(overrides: [spying()]);
        final importer = c.read(v2ImporterProvider) as _SpyImporter;
        await c
            .read(appDatabaseProvider)
            .customStatement('DROP TRIGGER refuse_library');

        c.invalidate(dataReadyProvider);
        await c.read(dataReadyProvider.future);

        expect(importer.runs, hasLength(2));
        expect(await importer.status(), ImportStatus.done);
        _expectWarm(c, warm: true);
        expect(
          c.read(bookmarkStoreProvider).peekAllInLegacyOrder(),
          hasLength(template.expect.bookmarks),
        );
      });

      test('"Not now" puts the import off for this launch: the views are warm '
          'without another run, and a run after it brings the rest', () async {
        final c = await failed(overrides: [spying()]);
        final importer = c.read(v2ImporterProvider) as _SpyImporter;

        importer.postpone();
        c.invalidate(dataReadyProvider);
        await c.read(dataReadyProvider.future);

        expect(importer.runs, hasLength(1));
        expect(await importer.status(), ImportStatus.interrupted);
        expect((await importer.missing()).isEmpty, isTrue);
        _expectWarm(c, warm: true);

        // The importer of a root that is built anew in the same process.
        c
          ..invalidate(v2ImporterProvider)
          ..invalidate(dataReadyProvider);
        await c.read(dataReadyProvider.future);
        final next = c.read(v2ImporterProvider) as _SpyImporter;
        expect(next, isNot(same(importer)));
        expect(next.runs, isEmpty);

        await c
            .read(appDatabaseProvider)
            .customStatement('DROP TRIGGER refuse_library');
        await importer.run();

        expect(await importer.status(), ImportStatus.done);
        expect(
          await c.read(bookmarkStoreProvider).all(),
          hasLength(template.expect.bookmarks),
        );
      });

      test('without that part: it is given up on, dataReady invalidated, and '
          'the run after it brings the rest', () async {
        final c = await failed(overrides: [spying()]);
        final importer = c.read(v2ImporterProvider) as _SpyImporter;

        expect(await importer.giveUpOnNext(), ImportStep.library);
        c.invalidate(dataReadyProvider);
        await c.read(dataReadyProvider.future);

        expect(importer.runs, hasLength(2));
        expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
        _expectWarm(c, warm: true);
        expect(
          c.read(bookmarkStoreProvider).peekAllInLegacyOrder(),
          isEmpty,
          reason: 'the library step was the one given up on',
        );
      });

      test('the importer logs to the app logger at the level it gave, and the '
          'cause text stays out of the log', () async {
        talker.cleanHistory();
        final c = await failed();
        await c.read(v2ImporterProvider).giveUpOnNext();

        final lines = [
          for (final entry in talker.history)
            if (entry.message case final String message
                when message.startsWith('v2 import: '))
              (entry.logLevel, message),
        ];
        Iterable<String> at(LogLevel level) => [
          for (final (logLevel, message) in lines)
            if (logLevel == level) message,
        ];
        expect(at(LogLevel.info), contains('v2 import: starting'));
        expect(
          at(LogLevel.error),
          contains(startsWith('v2 import: the library step failed (')),
        );
        expect(
          at(LogLevel.warning),
          contains(
            'v2 import: library: skipped by the user after a failed import',
          ),
        );
        for (final (_, message) in lines) {
          expect(message, isNot(contains('library refused')), reason: message);
        }
      });
    });
  });

  group('skyDioProvider over the database', () {
    test('skyDio now caches in drift', () async {
      final c = container(
        overrides: [clearanceHookProvider.overrideWithValue(_IdleHook())],
      );
      final dio = c.read(skyDioProvider);
      expect(dio.interceptors.whereType<HttpCacheInterceptor>(), hasLength(1));
      final site = ScriptedAdapter()
        ..enqueue(ScriptedAnswer.json({'title': 'Heat'}));
      dio.httpClientAdapter = site;
      final db = c.read(appDatabaseProvider);

      final first = await dio.get<dynamic>(
        'http://cache.test/movie',
        options: _cached,
      );
      // The cache saves an answer without holding the response back for it,
      // and the database is on its own isolate: wait for the row.
      final saved = await db
          .select(db.httpCacheEntries)
          .watch()
          .firstWhere((rows) => rows.isNotEmpty)
          .timeout(const Duration(seconds: 10));
      final second = await dio.get<dynamic>(
        'http://cache.test/movie',
        options: _cached,
      );

      expect(first.extra[SkyNetExtra.cacheResult], 'stored');
      expect(saved, hasLength(1));
      expect(second.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(second.data, {'title': 'Heat'});
      expect(site.calls, hasLength(1), reason: 'the second came from drift');
    });
  });
}
