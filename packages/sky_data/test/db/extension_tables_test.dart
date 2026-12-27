import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:drift/native.dart' show SqliteException;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show DataStoreException;
// The generated companions and row classes.
import 'package:sky_data/src/db/app_database.dart';

/// The addresses are on synthetic hosts, which point nowhere.
const skyRepoUrl = 'https://repo.example.test/skystream/repo.json';
const skyCollectionUrl = 'https://repo.example.test/skystream/collection.json';
const cloudRepoUrl = 'https://repo.example.test/cloudstream/repo.json';
const nuvioRepoUrl = 'https://repo.example.test/nuvio/manifest.json';
const addonUrl = 'https://addon.example.test/manifest.json';

/// The time the importer would stamp the legacy rows with.
const importedAtMs = 1700000000000;

/// A second row under a key, which SQLite refuses: its error comes in the
/// exception the database throws in its place, which holds no value.
final Matcher _duplicateRefused = throwsA(
  isA<DataStoreException>().having(
    (e) => e.cause,
    'cause',
    isA<SqliteException>(),
  ),
);

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.memory());
  tearDown(() => db.close());

  group('the Phase 2 tables accept the shapes Phase 2 imports', () {
    test('a repository: SkyStream, collection, removed CloudStream, Nuvio, Stremio add-on', () async {
      await db.batch((b) {
        b.insertAll(db.extensionRepositories, [
          // A SkyStream repository, as a later refresh fills it in.
          ExtensionRepositoriesCompanion.insert(
            system: 'skystream',
            url: skyRepoUrl,
            kind: 'repository',
            state: 'active',
            addedAtMs: importedAtMs,
            name: const Value('Example repository'),
            lastCheckedAtMs: const Value(importedAtMs + 60000),
            etag: const Value('"v1"'),
          ),
          // One of v2's collections: a list of repositories.
          ExtensionRepositoriesCompanion.insert(
            system: 'skystream',
            url: skyCollectionUrl,
            kind: 'collection',
            state: 'active',
            addedAtMs: importedAtMs,
          ),
          // A repository the user removed, as v2 kept the address only.
          ExtensionRepositoriesCompanion.insert(
            system: 'cloudstream',
            url: cloudRepoUrl,
            kind: 'repository',
            state: 'removed',
            addedAtMs: importedAtMs,
          ),
          ExtensionRepositoriesCompanion.insert(
            system: 'nuvio',
            url: nuvioRepoUrl,
            kind: 'repository',
            state: 'active',
            addedAtMs: importedAtMs,
          ),
          // A Stremio add-on is kept by the address of its manifest.
          ExtensionRepositoriesCompanion.insert(
            system: 'stremio',
            url: addonUrl,
            kind: 'addon',
            state: 'active',
            addedAtMs: importedAtMs,
            name: const Value('Example add-on'),
          ),
        ]);
      });

      expect(
        await db.select(db.extensionRepositories).get(),
        unorderedEquals(const [
          ExtensionRepositoryRow(
            system: 'skystream',
            url: skyRepoUrl,
            kind: 'repository',
            state: 'active',
            name: 'Example repository',
            addedAtMs: importedAtMs,
            lastCheckedAtMs: importedAtMs + 60000,
            etag: '"v1"',
            position: 0,
            enabled: true,
          ),
          ExtensionRepositoryRow(
            system: 'skystream',
            url: skyCollectionUrl,
            kind: 'collection',
            state: 'active',
            addedAtMs: importedAtMs,
            position: 0,
            enabled: true,
          ),
          ExtensionRepositoryRow(
            system: 'cloudstream',
            url: cloudRepoUrl,
            kind: 'repository',
            state: 'removed',
            addedAtMs: importedAtMs,
            position: 0,
            enabled: true,
          ),
          ExtensionRepositoryRow(
            system: 'nuvio',
            url: nuvioRepoUrl,
            kind: 'repository',
            state: 'active',
            addedAtMs: importedAtMs,
            position: 0,
            enabled: true,
          ),
          ExtensionRepositoryRow(
            system: 'stremio',
            url: addonUrl,
            kind: 'addon',
            state: 'active',
            name: 'Example add-on',
            addedAtMs: importedAtMs,
            position: 0,
            enabled: true,
          ),
        ]),
      );
    });

    test(
      'a plugin: with a customBaseUrl, disabled and pinned, only seen',
      () async {
        await db.batch((b) {
          b.insertAll(db.extensionPlugins, [
            // An installed plugin whose base address the user changed.
            ExtensionPluginsCompanion.insert(
              system: 'skystream',
              packageName: 'com.example.one',
              repositoryUrl: const Value(skyRepoUrl),
              installedVersion: const Value('3'),
              enabled: const Value(true),
              pinned: const Value(false),
              customBaseUrl: const Value('https://mirror.example.test'),
              seenAtMs: const Value(importedAtMs),
              lastCheckedAtMs: const Value(importedAtMs + 60000),
            ),
            ExtensionPluginsCompanion.insert(
              system: 'cloudstream',
              packageName: 'com.example.two',
              installedVersion: const Value('1.2.0'),
              enabled: const Value(false),
              pinned: const Value(true),
            ),
            // A plugin only seen in a listing: nothing but its key.
            ExtensionPluginsCompanion.insert(
              system: 'nuvio',
              packageName: 'example_three',
              seenAtMs: const Value(importedAtMs),
            ),
          ]);
        });

        expect(
          await db.select(db.extensionPlugins).get(),
          unorderedEquals(const [
            ExtensionPluginRow(
              system: 'skystream',
              packageName: 'com.example.one',
              repositoryUrl: skyRepoUrl,
              installedVersion: '3',
              enabled: true,
              pinned: false,
              customBaseUrl: 'https://mirror.example.test',
              seenAtMs: importedAtMs,
              lastCheckedAtMs: importedAtMs + 60000,
            ),
            ExtensionPluginRow(
              system: 'cloudstream',
              packageName: 'com.example.two',
              installedVersion: '1.2.0',
              enabled: false,
              pinned: true,
            ),
            ExtensionPluginRow(
              system: 'nuvio',
              packageName: 'example_three',
              enabled: true,
              pinned: false,
              seenAtMs: importedAtMs,
            ),
          ]),
        );
      },
    );

    test(
      'a plugin is enabled and not pinned unless it says otherwise',
      () async {
        await db
            .into(db.extensionPlugins)
            .insert(
              ExtensionPluginsCompanion.insert(
                system: 'stremio',
                packageName: 'example_addon',
              ),
            );
        final row = await db.select(db.extensionPlugins).getSingle();
        expect(row.enabled, isTrue);
        expect(row.pinned, isFalse);
        expect(row.repositoryUrl, isNull);
        expect(row.installedVersion, isNull);
        expect(row.customBaseUrl, isNull);
        expect(row.seenAtMs, isNull);
        expect(row.lastCheckedAtMs, isNull);
      },
    );

    test('a failure: one row for each kind of failure of a plugin', () async {
      await db.batch((b) {
        b.insertAll(db.extensionFailures, [
          ExtensionFailuresCompanion.insert(
            system: 'skystream',
            packageName: 'com.example.one',
            kind: 'load',
            message: 'The plugin did not load: SyntaxError',
            failedAtMs: importedAtMs,
            attempts: 2,
          ),
          // The same plugin failing in another way is another row.
          ExtensionFailuresCompanion.insert(
            system: 'skystream',
            packageName: 'com.example.one',
            kind: 'update',
            message: 'The update could not be downloaded',
            failedAtMs: importedAtMs + 1000,
            attempts: 1,
          ),
        ]);
      });

      expect(
        await db.select(db.extensionFailures).get(),
        unorderedEquals(const [
          ExtensionFailureRow(
            system: 'skystream',
            packageName: 'com.example.one',
            kind: 'load',
            message: 'The plugin did not load: SyntaxError',
            failedAtMs: importedAtMs,
            attempts: 2,
          ),
          ExtensionFailureRow(
            system: 'skystream',
            packageName: 'com.example.one',
            kind: 'update',
            message: 'The update could not be downloaded',
            failedAtMs: importedAtMs + 1000,
            attempts: 1,
          ),
        ]),
      );
    });
  });

  test(
    'a repository is found by its system and its address together',
    () async {
      ExtensionRepositoriesCompanion repository(String system, String name) =>
          ExtensionRepositoriesCompanion.insert(
            system: system,
            url: skyRepoUrl,
            kind: 'repository',
            state: 'active',
            addedAtMs: importedAtMs,
            name: Value(name),
          );

      // The same address under two systems is two repositories.
      await db
          .into(db.extensionRepositories)
          .insert(repository('skystream', 'a'));
      await db
          .into(db.extensionRepositories)
          .insert(repository('cloudstream', 'b'));
      expect(await db.select(db.extensionRepositories).get(), hasLength(2));

      // Under one system it is one: a second row for it is refused, and a
      // replacing write takes the whole row, name included.
      await expectLater(
        db.into(db.extensionRepositories).insert(repository('skystream', 'c')),
        _duplicateRefused,
      );
      await db
          .into(db.extensionRepositories)
          .insert(
            ExtensionRepositoriesCompanion.insert(
              system: 'skystream',
              url: skyRepoUrl,
              kind: 'repository',
              state: 'removed',
              addedAtMs: importedAtMs + 5,
            ),
            mode: InsertMode.insertOrReplace,
          );
      final rows = await db.select(db.extensionRepositories).get();
      expect(rows, hasLength(2));
      final replaced = rows.singleWhere((r) => r.system == 'skystream');
      expect(replaced.state, 'removed');
      expect(replaced.name, isNull);
      expect(replaced.addedAtMs, importedAtMs + 5);
    },
  );

  test(
    'the version 2 columns hold their defaults on a row that names none',
    () async {
      await db
          .into(db.extensionRepositories)
          .insert(
            ExtensionRepositoriesCompanion.insert(
              system: 'skystream',
              url: skyRepoUrl,
              kind: 'repository',
              state: 'active',
              addedAtMs: importedAtMs,
            ),
          );
      await db
          .into(db.extensionPlugins)
          .insert(
            ExtensionPluginsCompanion.insert(
              system: 'skystream',
              packageName: 'p',
            ),
          );
      await db
          .into(db.extensionFailures)
          .insert(
            ExtensionFailuresCompanion.insert(
              system: 'skystream',
              packageName: 'p',
              kind: 'load',
              message: 'm',
              failedAtMs: importedAtMs,
              attempts: 1,
            ),
          );
      final repo = await db.select(db.extensionRepositories).getSingle();
      expect(repo.position, 0);
      expect(repo.enabled, isTrue);
      expect(repo.lastError, isNull);
      expect(repo.lastUpdatedAtMs, isNull);
      expect(repo.listingJson, isNull);
      final plugin = await db.select(db.extensionPlugins).getSingle();
      expect(plugin.name, isNull);
      expect(plugin.detailsJson, isNull);
      final failure = await db.select(db.extensionFailures).getSingle();
      expect(failure.appVersion, isNull);
    },
  );

  test('the version 2 columns round-trip the values written to them', () async {
    await db
        .into(db.extensionRepositories)
        .insert(
          ExtensionRepositoriesCompanion.insert(
            system: 'nuvio',
            url: nuvioRepoUrl,
            kind: 'repository',
            state: 'active',
            addedAtMs: importedAtMs,
            position: const Value(3),
            enabled: const Value(false),
            lastError: const Value('offline'),
            lastUpdatedAtMs: const Value(importedAtMs + 1),
            listingJson: const Value('{"scrapers":[]}'),
          ),
        );
    await db
        .into(db.extensionPlugins)
        .insert(
          ExtensionPluginsCompanion.insert(
            system: 'cloudstream',
            packageName: 'p',
            name: const Value('Plugin'),
            detailsJson: const Value('{"hasSettings":true}'),
          ),
        );
    await db
        .into(db.extensionFailures)
        .insert(
          ExtensionFailuresCompanion.insert(
            system: 'cloudstream',
            packageName: 'p',
            kind: 'load',
            message: 'm',
            failedAtMs: importedAtMs,
            attempts: 1,
            appVersion: const Value('3.0.0'),
          ),
        );
    final repo = await db.select(db.extensionRepositories).getSingle();
    expect(repo.position, 3);
    expect(repo.enabled, isFalse);
    expect(repo.lastError, 'offline');
    expect(repo.lastUpdatedAtMs, importedAtMs + 1);
    expect(repo.listingJson, '{"scrapers":[]}');
    expect((await db.select(db.extensionPlugins).getSingle()).name, 'Plugin');
    expect(
      (await db.select(db.extensionPlugins).getSingle()).detailsJson,
      '{"hasSettings":true}',
    );
    expect(
      (await db.select(db.extensionFailures).getSingle()).appVersion,
      '3.0.0',
    );
  });

  test('a plugin is found by its system and its package name', () async {
    ExtensionPluginsCompanion plugin(String system, String packageName) =>
        ExtensionPluginsCompanion.insert(
          system: system,
          packageName: packageName,
        );

    await db
        .into(db.extensionPlugins)
        .insert(plugin('skystream', 'com.example.one'));
    await db
        .into(db.extensionPlugins)
        .insert(plugin('cloudstream', 'com.example.one'));
    await db
        .into(db.extensionPlugins)
        .insert(plugin('skystream', 'com.example.two'));
    expect(await db.select(db.extensionPlugins).get(), hasLength(3));
    await expectLater(
      db
          .into(db.extensionPlugins)
          .insert(plugin('skystream', 'com.example.one')),
      _duplicateRefused,
    );
  });

  test('a failure is found by its system, package name and kind', () async {
    ExtensionFailuresCompanion failure(String system, String kind) =>
        ExtensionFailuresCompanion.insert(
          system: system,
          packageName: 'com.example.one',
          kind: kind,
          message: 'm',
          failedAtMs: 1,
          attempts: 1,
        );

    await db.into(db.extensionFailures).insert(failure('skystream', 'load'));
    await db.into(db.extensionFailures).insert(failure('skystream', 'update'));
    await db.into(db.extensionFailures).insert(failure('nuvio', 'load'));
    expect(await db.select(db.extensionFailures).get(), hasLength(3));
    await expectLater(
      db.into(db.extensionFailures).insert(failure('skystream', 'load')),
      _duplicateRefused,
    );
  });

  test('extension data is indexed by its owner', () async {
    final indexes = await db
        .customSelect("PRAGMA index_list('extension_data')")
        .get();
    final owner = indexes.where(
      (row) => row.read<String>('name') == 'extension_data_owner',
    );
    expect(owner, hasLength(1));
    final columns = await db
        .customSelect("PRAGMA index_info('extension_data_owner')")
        .get();
    expect(columns.map((row) => row.read<String>('name')), ['owner']);
  });

  test(
    'an extension data row has a nullable owner and a value of any text',
    () async {
      await db.batch((b) {
        b.insertAll(db.extensionData, [
          ExtensionDataCompanion.insert(
            key: 'com.example.one:quality',
            owner: const Value('com.example.one'),
            value: '1080p',
            updatedAtMs: importedAtMs,
          ),
          ExtensionDataCompanion.insert(
            key: 'flat',
            value: '',
            updatedAtMs: importedAtMs,
          ),
        ]);
      });
      expect(
        await db.select(db.extensionData).get(),
        unorderedEquals(const [
          ExtensionDataRow(
            key: 'com.example.one:quality',
            owner: 'com.example.one',
            value: '1080p',
            updatedAtMs: importedAtMs,
          ),
          ExtensionDataRow(key: 'flat', value: '', updatedAtMs: importedAtMs),
        ]),
      );
    },
  );
}
