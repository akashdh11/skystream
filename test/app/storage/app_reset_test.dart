/// What Reset Data does between two roots of the app (plan 6F, Task 6F-8b): over
/// a real database file and real settings. Which name goes and which stays is
/// data_fates_test.dart's, and the screen and the root's coming back are
/// test/app/bootstrap/'s.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart'
    show LazyDatabase, QueryExecutor, TableOrViewStatements;
import 'package:flutter/foundation.dart' show TargetPlatform, debugPrint;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart'
    show SharedPreferences;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart'
    show
        CrashKind,
        CrashRecord,
        CrashStore,
        ExtensionSystem,
        FileCrashStore,
        LogFileSink;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart' show NuvioSettingsState;
import 'package:sky_net/sky_net.dart' show CachedResponse;
import 'package:skystream/app/storage/app_caches.dart' show appCachesProvider;
import 'package:skystream/app/storage/app_reset.dart';
import 'package:skystream/app/storage/data_fates.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show crashStoreProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioSettingsVaultProvider;
import 'package:skystream/common/net/net_providers.dart'
    show httpCacheStoreProvider;
import 'package:skystream/common/profiles/last_restore.dart';
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/profiles/profiles.dart'
    show profileEraserProvider, profileStoreProvider;
import 'package:skystream/common/storage/app_cache.dart';
import 'package:skystream/core/logger/app_logger.dart'
    show attachLogFileSink, flushAppLog, talker;

import '../../support/memory_secure_store.dart';
import '../support/fake_diagnostics.dart' show QuietLogFileSink;

/// The names of the secure store that Reset Data deletes.
final _passwords = [
  for (final MapEntry(key: name, value: fate) in secretFates.entries)
    if (fate == Fate.cleared) name,
];

/// A store of settings that holds a write back, or refuses to remove a name.
final class _Settings extends InMemorySharedPreferencesAsync {
  _Settings(super.data) : super.withData();

  /// The writes of [slow] wait for this one.
  Completer<void>? gate;
  String? slow;

  /// The name that can't be removed.
  String? stuck;

  /// The name whose removal never ends.
  String? endless;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    if (key == slow) await gate!.future;
    return super.setString(key, value, options);
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    if (parameters.filter.allowList?.contains(stuck) ?? false) {
      throw const FileSystemException('no space left on the device');
    }
    if (parameters.filter.allowList?.contains(endless) ?? false) {
      await Completer<void>().future;
    }
    return super.clear(parameters, options);
  }
}

/// A secure store that reads, and refuses to delete.
base class _Refusing implements SecureStore {
  _Refusing(this.inner);

  final MemorySecureStore inner;

  @override
  Future<String?> read(String key) => inner.read(key);

  @override
  Future<void> write(String key, String value) => inner.write(key, value);

  @override
  Future<void> delete(String key) => throw StateError('locked');
}

/// A secure store that reads, and never comes back from a delete, as a key ring
/// whose window nobody answers.
final class _Endless extends _Refusing {
  _Endless(super.inner);

  @override
  Future<void> delete(String key) => Completer<void>().future;
}

/// A key ring whose password nobody types while it is locked.
final class _Locked extends _Refusing {
  _Locked(super.inner);

  bool isLocked = true;
  int questions = 0;

  Future<T> _open<T>(Future<T> Function() act) async {
    if (!isLocked) return act();
    questions++;
    throw PlatformException(code: KeyRingStore.lockedCode);
  }

  @override
  Future<String?> read(String key) => _open(() => inner.read(key));

  @override
  Future<void> write(String key, String value) =>
      _open(() => inner.write(key, value));

  @override
  Future<void> delete(String key) => _open(() => inner.delete(key));
}

/// The records of crashes on a disk that never answers.
final class _EndlessCrashes implements CrashStore {
  @override
  Future<void> record(CrashRecord r) async {}

  @override
  Future<List<CrashRecord>> recent({int limit = 20}) async => const [];

  @override
  Future<bool> clear() => Completer<bool>().future;
}

/// A cache beside those in the database.
final class _Files implements AppCache {
  bool stuck = false;
  bool endless = false;
  bool isEmpty = false;

  @override
  String get id => 'files';

  @override
  Future<int> bytes() async => isEmpty ? 0 : 1;

  @override
  Future<void> clear() async {
    if (stuck) throw const FileSystemException('in use');
    if (endless) await Completer<void>().future;
    isEmpty = true;
  }
}

/// The mark of an import that is done: it stays.
final _imported = PrefKeys.v2ImportVersion.name;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late _Settings store;
  late Preferences settings;
  late DatabaseCloses closes;
  late MemorySecureStore secrets;
  late _Files files;

  /// What stands behind the app's secure store.
  late SecureStore platformStore;

  late CrashStore crashes;

  setUp(() async {
    support = Directory.systemTemp.createTempSync('sky_reset_');
    store = _Settings({
      'default_home_screen': '/settings',
      'doh_enabled': true,
      'doh_provider': 'quad9',
      _imported: V2Importer.version,
    });
    SharedPreferencesAsyncPlatform.instance = store;
    SharedPreferences.setMockInitialValues({
      'doh_provider': 'custom',
      'doh_custom_url': 'https://dns.example/me',
      'something_else': 1,
    });
    settings = await Preferences.open();
    closes = DatabaseCloses();
    secrets = MemorySecureStore({for (final name in _passwords) name: 'x'});
    platformStore = secrets;
    files = _Files();
    crashes = FileCrashStore(support);
    final print = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() async {
      debugPrint = print;
      talker.cleanHistory();
      await closes.settle(const Duration(seconds: 10));
      support.deleteSync(recursive: true);
    });
  });

  // Each root of the app is a container over the same overrides.
  List<Override> overrides() => [
    appSupportDirectoryProvider.overrideWithValue(support),
    preferencesProvider.overrideWithValue(settings),
    // As start-up does before a reset.
    profileChoiceProvider.overrideWithValue(
      ProfileChoice()..ask(Profile.firstId),
    ),
    databaseClosesProvider.overrideWithValue(closes),
    platformSecureStoreProvider.overrideWithValue(platformStore),
    crashStoreProvider.overrideWithValue(crashes),
    // Those in the database are the app's own. Its folders are
    // app_caches_test.dart's.
    appCachesProvider.overrideWith((ref) {
      final snapshots = ref.watch(homeSnapshotStoreProvider);
      final answers = ref.watch(httpCacheStoreProvider)! as DriftHttpCacheStore;
      return AppCaches([
        files,
        OwnedCache(
          'snapshots',
          bytes: snapshots.totalBytes,
          clear: snapshots.clear,
        ),
        OwnedCache('answers', bytes: answers.totalBytes, clear: answers.clear),
      ]);
    }),
  ];

  Future<ResetOutcome> clear({
    String openId = Profile.firstId,
    Duration patience = const Duration(seconds: 15),
    Duration limit = const Duration(seconds: 15),
    List<Override> and = const [],
  }) => clearAppData(
    overrides: [...overrides(), ...and],
    settings: settings,
    closes: closes,
    platform: TargetPlatform.android,
    openId: openId,
    patience: patience,
    limit: limit,
  );

  /// The databases that there are.
  List<String> databases() => [
    for (final entity in support.listSync())
      if (entity.path.endsWith('.db')) p.basename(entity.path),
  ];

  /// How many rows each table has that has any.
  Future<Map<String, int>> rows() async {
    await closes.settle(const Duration(seconds: 10));
    final root = ProviderContainer(overrides: overrides());
    final db = root.read(appDatabaseProvider);
    final counts = {
      for (final table in db.allTables)
        table.actualTableName: await table.count().getSingle(),
    };
    root.dispose();
    await closes.settle(const Duration(seconds: 10));
    return counts..removeWhere((_, count) => count == 0);
  }

  /// What a root writes, with its database open. Without [wait] nobody waits for
  /// any of it, as when the root goes: a write that comes too late for the
  /// database fails, and that is nobody's either.
  Future<void> writeEverywhere(
    ProviderContainer root, {
    required bool wait,
  }) async {
    await root.read(appDatabaseProvider).customSelect('SELECT 1').get();
    final now = DateTime.now();
    final writes = Future.wait([
      root
          .read(historyStoreProvider)
          .saveProgress(
            HistoryEntry(
              titleUrl: 'https://a.example/1',
              title: 'One',
              posterUrl: '',
              contentType: 'movie',
              positionMs: 60000,
              durationMs: 600000,
              updatedAtMs: now.millisecondsSinceEpoch,
            ),
          ),
      root.read(searchHistoryStoreProvider).add('one'),
      root
          .read(homeSnapshotStoreProvider)
          .save(
            HomeSnapshot(
              providerId: 'skystream:a',
              plugin: 'skystream:a',
              savedAtMs: 1,
              sections: [
                HomeSnapshotSection('New', const [
                  HomeSnapshotItem(
                    address: 'https://a.example/1',
                    title: 'One',
                  ),
                ]),
              ],
            ),
          ),
      root
          .read(httpCacheStoreProvider)!
          .write(
            'GET https://api.example/a',
            CachedResponse(
              statusCode: 200,
              headers: const {},
              body: Uint8List(100),
              storedAt: now,
              expiresAt: now.add(const Duration(days: 1)),
            ),
          ),
    ]);
    if (wait) {
      await writes;
    } else {
      writes.ignore();
    }
  }

  test("a Nuvio scraper's saved password can be read after it: its row stays, "
      'and so does the key', () async {
    const values = {'apiKey': 'made-up-key', 'quality': '1080p'};
    final id = ExtensionIds.nuvio('https://repo.test/manifest.json', 'a');
    final root = ProviderContainer(overrides: overrides());
    await root.read(nuvioSettingsVaultProvider).save(id, values);
    root.dispose();
    expect(await clear(), ResetOutcome.done);
    final next = ProviderContainer(overrides: overrides());
    final saved = await next.read(nuvioSettingsVaultProvider).open(id);
    next.dispose();
    expect(saved.state, NuvioSettingsState.fine);
    expect(saved.values['apiKey'] == values['apiKey'], isTrue);
  });

  test('whose the settings are that v2 left is still known after it', () async {
    const had = 'https://had.test/manifest.json';
    const later = 'https://later.test/manifest.json';
    ExtensionRepository repository(String url) => ExtensionRepository(
      system: ExtensionSystem.nuvio,
      url: url,
      kind: ExtensionRepository.repositoryKind,
      state: ExtensionRepository.activeState,
      addedAt: DateTime.utc(2026),
    );
    final root = ProviderContainer(overrides: overrides());
    // As the import writes them, past the stores.
    await root.read(appDatabaseProvider).customStatement(
      'INSERT INTO extension_repositories '
      '(system, url, kind, state, added_at_ms) '
      "VALUES ('nuvio', ?, 'repository', 'active', 0)",
      [had],
    );
    await root
        .read(extensionDataStoreProvider)
        .setOwned('nuvio/a', '{"quality":"1080p"}', owner: 'nuvio/a');
    await root.read(nuvioSettingsStoreProvider).noteShares();
    await root.read(extensionRepositoryStoreProvider).upsert(repository(later));
    root.dispose();
    expect(await clear(), ResetOutcome.done);

    final next = ProviderContainer(overrides: overrides());
    final settings = next.read(nuvioSettingsStoreProvider);
    await settings.noteShares();
    final shared = await settings.read(ExtensionIds.nuvio(had, 'a'));
    final own = await settings.read(ExtensionIds.nuvio(later, 'a'));
    next.dispose();
    expect(shared.value, isNotNull);
    expect(own.value, isNull);
  });

  test('what the root that goes still writes does not outlive it', () async {
    final root = ProviderContainer(overrides: overrides());
    await writeEverywhere(root, wait: true);
    root.dispose();
    expect(await rows(), {
      'history_entries': 1,
      'search_history': 1,
      'home_snapshots': 1,
      'http_cache_entries': 1,
      'change_marks': 1,
    });

    final next = ProviderContainer(overrides: overrides());
    await writeEverywhere(next, wait: false);
    next.dispose();
    expect(await clear(), ResetOutcome.done);
    expect(await rows(), isEmpty);
    expect(files.isEmpty, isTrue);
  });

  test('it waits for the root that is gone to end', () async {
    final root = ProviderContainer(overrides: overrides());
    await writeEverywhere(root, wait: false);
    root.dispose();
    final engine = Completer<void>();
    closes.add(engine.future);
    var ended = false;
    final clearing = clear().whenComplete(() => ended = true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect([ended, files.isEmpty], [false, false]);
    expect(settings.peekRaw('default_home_screen'), '/settings');
    engine.complete();
    expect(await clearing, ResetOutcome.done);
    expect(await rows(), isEmpty);
  });

  test('one that does not end: nothing is changed', () async {
    final root = ProviderContainer(overrides: overrides());
    await writeEverywhere(root, wait: true);
    root.dispose();
    await closes.settle(const Duration(seconds: 10));
    final engine = Completer<void>();
    closes.add(engine.future);
    expect(
      await clear(patience: const Duration(milliseconds: 20)),
      ResetOutcome.refused,
    );
    engine.complete();
    expect(await rows(), hasLength(5));
    expect(settings.peekRaw('default_home_screen'), '/settings');
    expect(files.isEmpty, isFalse);
    expect(secrets.entries, hasLength(_passwords.length));
  });

  test('data that cannot be cleared: nothing is changed', () async {
    File(p.join(support.path, kDatabaseFileName)).writeAsStringSync('no data');
    expect(await clear(), ResetOutcome.refused);
    expect(settings.peekRaw('default_home_screen'), '/settings');
    expect(files.isEmpty, isFalse);
    expect(secrets.entries, hasLength(_passwords.length));
  });

  test("a database that never answers keeps nobody waiting: what became of the "
      "data isn't known, and nothing else goes but the undo of a restore, which "
      'could bring it back', () async {
    addTearDown(LastRestore.forget);
    LastRestore.keep(
      LastRestore(
        packed: Uint8List(1),
        kinds: const {},
        profiles: const {},
        leavesSecrets: false,
      ),
    );
    final silent = AppDatabase(
      LazyDatabase(() => Completer<QueryExecutor>().future),
    );
    expect(
      await clear(
        limit: const Duration(milliseconds: 50),
        and: [appDatabaseProvider.overrideWithValue(silent)],
      ),
      ResetOutcome.partly,
    );
    expect(LastRestore.last.value, isNull);
    expect(settings.peekRaw('default_home_screen'), '/settings');
    expect(files.isEmpty, isFalse);
    expect(secrets.entries, hasLength(_passwords.length));
  });

  test("the settings go, a write that is under way too, and v2's own of DNS "
      'over HTTPS', () async {
    store
      ..slow = 'late'
      ..gate = Completer<void>();
    unawaited(settings.setRaw('late', 'x'));
    final clearing = clear();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    store.gate!.complete();
    expect(await clearing, ResetOutcome.done);

    expect(
      {for (final name in settings.names) name: settings.peekRaw(name)},
      {'doh_enabled': false, _imported: V2Importer.version},
    );
    final stored = await Preferences.open();
    expect(stored.names, {'doh_enabled', _imported});
    final v2 = await SharedPreferences.getInstance();
    expect(v2.getKeys(), {'something_else'});
  });

  test("the two passwords and the sync's key go, also from a store that "
      'refuses', () async {
    expect(_passwords, hasLength(3));
    expect(await clear(), ResetOutcome.done);
    expect(secrets.entries, isEmpty);

    secrets.entries.addAll({for (final name in _passwords) name: 'x'});
    platformStore = _Refusing(secrets);
    expect(await clear(), ResetOutcome.done);
    final root = ProviderContainer(overrides: overrides());
    addTearDown(root.dispose);
    for (final name in _passwords) {
      expect(await root.read(secureStoreProvider).read(name) == null, isTrue);
    }

    // And from the settings, where a store that refuses leaves them.
    for (final name in _passwords) {
      await settings.setRaw(name, 'x');
    }
    expect(await clear(), ResetOutcome.done);
    for (final name in _passwords) {
      expect(settings.peekRaw(name), anyOf(isNull, isEmpty), reason: name);
    }
  });

  test('a key ring that was left locked is asked once more for them, and gives '
      'them up when it is open by now', () async {
    final ring = _Locked(secrets);
    platformStore = KeyRingStore(ring);
    Future<void> refused() => expectLater(
      platformStore.read(_passwords.first),
      throwsA(isA<PlatformException>()),
    );
    await refused();
    expect(await clear(), ResetOutcome.done);
    expect(ring.questions, 2);
    expect(secrets.entries, hasLength(_passwords.length));

    ring.isLocked = false;
    expect(await clear(), ResetOutcome.done);
    expect(secrets.entries, isEmpty);
  });

  test('what cannot be cleared keeps nothing else', () async {
    files.stuck = true;
    store.stuck = 'default_home_screen';
    final root = ProviderContainer(overrides: overrides());
    await writeEverywhere(root, wait: false);
    root.dispose();
    expect(await clear(), ResetOutcome.partly);
    expect(await rows(), isEmpty);
    expect(settings.names, {'default_home_screen', 'doh_enabled', _imported});
    expect(secrets.entries, isEmpty);

    // Pressed again, it does the rest.
    files.stuck = false;
    store.stuck = null;
    expect(await clear(), ResetOutcome.done);
    expect(settings.names, {'doh_enabled', _imported});
    expect(files.isEmpty, isTrue);
  });

  test('the log goes, and the new one says what went wrong', () async {
    final folder = Directory(p.join(support.path, 'diagnostics'));
    final sink = LogFileSink(dir: folder);
    attachLogFileSink(sink);
    addTearDown(() async {
      await sink.close();
      attachLogFileSink(QuietLogFileSink());
    });
    talker.info('Player: One, 0:42');
    await flushAppLog();
    files.stuck = true;
    expect(await clear(), ResetOutcome.partly);
    await flushAppLog();
    final log = File(p.join(folder.path, 'app.log')).readAsStringSync();
    expect(log, isNot(contains('Player: One')));
    expect(talker.history.map((entry) => entry.message), isNotEmpty);
    expect([
      for (final entry in talker.history) entry.message,
    ], isNot(contains('Player: One, 0:42')));
  });

  test('steps that never end keep neither the others nor the app: a rest is '
      'left, and the settings are written again', () async {
    files.endless = true;
    crashes = _EndlessCrashes();
    store.endless = 'default_home_screen';
    platformStore = _Endless(secrets);
    final root = ProviderContainer(overrides: overrides());
    await writeEverywhere(root, wait: false);
    root.dispose();
    expect(
      await clear(limit: const Duration(milliseconds: 500)),
      ResetOutcome.partly,
    );
    expect(await rows(), isEmpty);
    await settings.setRaw('written_after_it', true);
    expect(settings.peekRaw('written_after_it'), isTrue);
  });

  test('the records of crashes go: a message can name a film', () async {
    await FileCrashStore(support).record(
      CrashRecord(
        time: DateTime.utc(2026, 12, 23),
        kind: CrashKind.flutter,
        message: 'One could not be opened',
        stack: '',
      ),
    );
    expect(await clear(), ResetOutcome.done);
    expect(await FileCrashStore(support).recent(), isEmpty);
  });

  test("v2's boxes of what was watched and set go, and those of the extensions "
      'and the downloads stay', () async {
    for (final box in V2Box.values) {
      File(p.join(support.path, '${box.fileName}.hive')).writeAsStringSync('x');
    }
    Set<String> boxes() => {
      for (final entity in support.listSync())
        if (entity.path.endsWith('.hive')) p.basename(entity.path),
    };
    expect(await clear(), ResetOutcome.done);
    expect(boxes(), {'extension_data_box.hive', 'download_metadata_box.hive'});
  });

  test('but not before the import is done, which still needs them', () async {
    await settings.setRaw(_imported, null);
    final history = File(p.join(support.path, 'history_box.hive'))
      ..writeAsStringSync('x');
    expect(await clear(), ResetOutcome.partly);
    expect(history.existsSync(), isTrue);
  });

  test("a sign-in that is renewed while the settings are cleared isn't lost, "
      'where its plain copy lies among them', () async {
    final copy = secretFates.entries
        .firstWhere((entry) => entry.value == Fate.kept)
        .key;
    await settings.setRaw(copy, 'old');
    store
      ..slow = 'late'
      ..gate = Completer<void>();
    unawaited(settings.setRaw('late', 'x'));
    final clearing = clear();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await settings.setRaw(copy, 'new');
    await settings.setRaw('default_home_screen', '/explore');
    store.gate!.complete();
    expect(await clearing, ResetOutcome.done);
    final stored = await Preferences.open();
    expect(stored.peekRaw(copy) == 'new', isTrue);
    expect(stored.names, {'doh_enabled', _imported, copy});
  });

  group('the profiles', () {
    /// Two of them, with a film, a sign-in, a setting and a file each; the first
    /// one's PIN is [pin]. The answer is the second one's id.
    Future<String> two({String? pin}) async {
      final root = ProviderContainer(overrides: overrides());
      final profiles = root.read(profileStoreProvider);
      final maya = await profiles.make(name: 'Maya');
      if (pin != null) await profiles.setPin(Profile.firstId, pin);
      for (final id in [Profile.firstId, maya.id]) {
        await root
            .read(profileFilesProvider)
            .on(id, (data) => data.searches.add('one'));
        await settings.of(id).set(PrefKeys.playerAudioLanguage, 'hi');
        await root
            .read(secureStoreProvider)
            .write(ProfileNames.own(id, SecureKeys.traktAccessToken), 'x');
      }
      root.dispose();
      await closes.settle(const Duration(seconds: 10));
      expect(databases(), hasLength(2));
      return maya.id;
    }

    test('the others go whole, and the first one keeps its sign-ins', () async {
      await settings.set(PrefKeys.openProfile, await two());
      expect(await clear(), ResetOutcome.done);
      expect(databases(), hasLength(1));
      expect(await rows(), isEmpty);
      expect(secrets.entries.keys, {SecureKeys.traktAccessToken});
      expect(settings.names, {'doh_enabled', _imported});
    });

    test('one that a reset has left goes at the next start', () async {
      final maya = await two();
      expect(
        await clear(
          and: [
            profileEraserProvider.overrideWithValue(
              (_) async => throw StateError('locked'),
            ),
          ],
        ),
        ResetOutcome.partly,
      );
      expect(databases(), hasLength(2));
      expect(settings.profilesToErase, {maya});
      final root = ProviderContainer(overrides: overrides());
      await root.read(profileStoreProvider).eraseLeft();
      root.dispose();
      await closes.settle(const Duration(seconds: 10));
      expect(databases(), hasLength(1));
      expect(secrets.entries.keys, {SecureKeys.traktAccessToken});
      expect(settings.names, {'doh_enabled', _imported});
    });

    test('one that has no row any more is found by its file', () async {
      final maya = await two();
      final root = ProviderContainer(overrides: overrides());
      await root
          .read(appDatabaseProvider)
          .customStatement('DELETE FROM profiles');
      root.dispose();
      expect(await clear(), ResetOutcome.done);
      expect(databases(), hasLength(1));
      expect(
        secrets.entries.keys.where((name) => name.contains(maya)),
        isEmpty,
      );
    });

    test("somebody else's reset takes the sign-ins of a first one with a PIN "
        "too, and its own doesn't", () async {
      var maya = await two(pin: '1234');
      expect(await clear(), ResetOutcome.done);
      expect(secrets.entries.keys, {SecureKeys.traktAccessToken});
      expect(await rows(), isEmpty);

      maya = await two(pin: '1234');
      expect(await clear(openId: maya), ResetOutcome.done);
      expect(secrets.entries, isEmpty);
      expect(await rows(), isEmpty);
    });

    test("the PIN stays as long as those sign-ins can't go", () async {
      final maya = await two(pin: '1234');
      expect(
        await clear(
          openId: maya,
          and: [
            profileEraserProvider.overrideWithValue(
              (_) async => throw StateError('locked'),
            ),
          ],
        ),
        ResetOutcome.partly,
      );
      final root = ProviderContainer(overrides: overrides());
      final left = await root.read(profileStoreProvider).list();
      root.dispose();
      expect(
        [for (final one in left) (one.id, one.hasPin)],
        [(Profile.firstId, true)],
      );
    });
  });

  group('AppReset', () {
    test('runs once at a time, and again after that', () async {
      final running = <Completer<void>>[];
      final reset = AppReset(
        clearData: (_) {
          running.add(Completer<void>());
          return running.last.future;
        },
      );
      final first = reset.clearData(const Locale('en'));
      await reset.clearData(const Locale('en'));
      expect(running, hasLength(1));
      running.single.complete();
      await first;
      unawaited(reset.clearData(const Locale('en')));
      expect(running, hasLength(2));
    });

    test('tells what became of it once', () {
      final reset = AppReset(clearData: (_) async {})
        ..leave(ResetOutcome.partly);
      expect(reset.take(), ResetOutcome.partly);
      expect(reset.take(), isNull);
    });
  });
}
