// Plan 6G, task 6G-3b (R8, R9): the address of a Stremio add-on that is gone, or
// that another setup replaced, is nowhere the app keeps anything: in no table, no
// preference and no file. All over the app's own providers.
//
// An address can hold a person's key, and so do these, made up as they are: no
// matcher gets one, nor a row's text. A place is told by its name alone.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart'
    show Dio, Headers, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/storage/storage_service.dart';

import '../../../packages/sky_data/test/support/rows_text.dart';
import '../../app/support/test_preferences.dart';

const _paths = MethodChannel('plugins.flutter.io/path_provider');

/// What the clearance asks the platform's browser once its solver is there.
const _abilities =
    'dev.flutter.pigeon.challenge_browser.PageHostApi.capabilities';

/// Made up, and only in the first address and its links, with its site's name
/// after it.
const _key = 'made-up-key-of-the-first';

/// Made up, and only in the links that the first add-on gave.
const _inLink = 'made-up-key-in-a-link';

const _other = 'https://other.test/manifest.json';

/// What the add-on at [address] serves: both setups of the one are one add-on.
String _manifestAt(String address) {
  final id = address == _other ? 'test.other' : 'test.one';
  return jsonEncode({
    'id': id,
    'name': 'Add-on $id',
    'version': '1.0.0',
    'resources': ['meta', 'stream'],
    'types': ['series'],
  });
}

/// Serves the add-ons' manifests, and nothing else.
final class _Addons implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    _manifestAt('${options.uri}'),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

/// A show as its page has it: listed by the add-on at [address], in an older
/// form of its address, and played from it.
MultimediaItem _show(String address) => MultimediaItem(
  title: 'A Show',
  url: 'tt1',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  source: 'stremio',
  addonUrl: address,
  streamAddonUrl: address.replaceFirst('https://', 'stremio://'),
  addonType: 'series',
  episodes: [
    Episode(name: 'Part 1', url: 'tt1:1:1', season: 1, episode: 1),
    Episode(name: 'Part 2', url: 'tt1:1:2', season: 1, episode: 2),
  ],
);

final class _App {
  _App(this._container, this.db, this.prefs, this.support, this.site);

  final ProviderContainer _container;
  final AppDatabase db;
  final Preferences prefs;
  final Directory support;

  /// The site of the add-on: another one in each test, and with it another key,
  /// since the app's one clearance remembers for good which addresses it was told
  /// to forget, and finds a key of theirs on any host.
  final String site;

  /// The add-on's two setups.
  String get first {
    final key = '$_key-${site.split('.').first}';
    return 'https://addon.$site/$key/manifest.json?token=$key';
  }

  String get second =>
      'https://addon.$site/made-up-of-the-second/manifest.json';

  StremioAddonCatalog get catalog =>
      _container.read(stremioAddonCatalogProvider);
  HistoryStore get history => _container.read(historyStoreProvider);
  DownloadRecordStore get downloads =>
      _container.read(downloadRecordStoreProvider);
  ExtensionRepositoryStore get repositories =>
      _container.read(extensionRepositoryStoreProvider);
  ExtensionFailureStore get failures =>
      _container.read(extensionFailureStoreProvider);

  /// The add-on at [address] in its row, checked: once well, then not.
  Future<void> install(String address, {int position = 0}) async {
    await repositories.upsert(
      ExtensionRepository(
        system: ExtensionSystem.stremio,
        url: address,
        kind: ExtensionRepository.addonKind,
        state: ExtensionRepository.activeState,
        name: 'Named ${Uri.parse(address).path}',
        addedAt: DateTime.utc(2026, 11),
        position: position,
      ),
    );
    await repositories.recordCheck(
      ExtensionSystem.stremio,
      address,
      at: DateTime.utc(2026, 11, 2),
      etag: '"$address"',
      listingJson: _manifestAt(address),
      updatedAt: DateTime.utc(2026, 11, 2),
    );
    for (final kind in [
      ExtensionFailureKinds.load,
      ExtensionFailureKinds.install,
      ExtensionFailureKinds.update,
      ExtensionFailureKinds.repository,
    ]) {
      await failures.record(ExtensionIds.stremio(address), kind, 'it broke');
    }
  }

  /// What a person does with the add-on at [address]: they keep a show of it,
  /// watch a part, download two, and pass the check of its site.
  Future<void> use(String address) async {
    final show = _show(address);
    await _container
        .read(bookmarkStoreProvider)
        .add(
          Bookmark(
            url: show.url,
            title: show.title,
            posterUrl: show.posterUrl,
            contentType: show.contentType.name,
            addedAtMs: 1,
          ),
        );
    await watch(address);
    for (final episode in show.episodes!) {
      await download(address, episode);
    }
    await meetCheck(address);
  }

  Future<void> meetCheck(String address) {
    // Before the app has read them, it is what an earlier start saved.
    final store = Clearance.instance.isReady
        ? Clearance.instance.store
        : ClearanceStore(
            file: File(p.join(support.path, 'clearance', 'clearances.json')),
          );
    store.recordCheck(site, address);
    return store.flush();
  }

  Future<void> watch(String address) => _container
      .read(storageServiceProvider)
      .saveProgress(
        _show(address),
        100,
        1000,
        lastStreamUrl: 'https://cdn.test/$_inLink/1.mkv',
        lastEpisodeUrl: 'tt1:1:1',
        season: 1,
        episode: 1,
      );

  Future<void> download(String address, Episode episode) => downloads.save(
    DownloadRecord.of(
      taskId: 'd-${episode.episode}',
      item: _show(address),
      episode: episode,
      createdAtMs: 1,
      phase: DownloadPhase.paused,
      link: DownloadLink(const {
        'address': 'https://cdn.test/$_inLink/1.mkv',
        'site': 'cdn.test',
      }),
    ),
  );

  /// Every place that holds [text]: the tables' columns, the preferences and the
  /// files, by their names.
  Future<Set<String>> placesOf(String text) async => {
    ...await columnsHolding(db, text),
    for (final pref in PrefKeys.all)
      if ('${prefs.peek(pref)}'.contains(text)) 'the preference ${pref.name}',
    for (final file in support.listSync(recursive: true).whereType<File>())
      if (latin1.decode(file.readAsBytesSync()).contains(text))
        'the file ${p.basename(file.path)}',
  };

  /// Whether the show, watched and downloaded, is from [address] everywhere.
  Future<bool> isFrom(String? address) async {
    final titles = [
      for (final id in ['d-1', 'd-2']) (await downloads.record(id))!.title,
    ];
    return (await history.title('tt1'))!.addonUrl == address &&
        titles.every((title) => title.addonUrl == address) &&
        titles.every((title) => title.streamAddonUrl == address);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory support;

  /// What the folder of the site checks waits for, while a test holds it.
  Future<void>? held;

  // The app's clearance is one object, which loads once.
  setUpAll(() {
    support = Directory.systemTemp.createTempSync('forgotten_address_');
    binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(_paths, (_) async {
        await held;
        return support.path;
      })
      // A platform without a browser says so at once.
      ..setMockMessageHandler(_abilities, (_) async => null);
  });
  tearDownAll(() => support.deleteSync(recursive: true));

  Future<_App> app(String site, {bool isRead = true}) async {
    // The catalogs log through talker, which prints outside a release build.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    final preferences = await testPreferences();
    final db = AppDatabase.memory();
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
        appDatabaseProvider.overrideWithValue(db),
        preferencesProvider.overrideWithValue(preferences),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        skyDioProvider.overrideWith((ref) {
          final dio = Dio()..httpClientAdapter = _Addons();
          ref.onDispose(dio.close);
          return dio;
        }),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await container.read(dataReadyProvider.future);
    if (isRead) {
      await Clearance.instance.init();
      Clearance.instance.store.clear();
    }
    final app = _App(container, db, preferences, support, site);
    await app.install(app.first);
    await app.install(_other, position: 1);
    await app.use(app.first);
    expect(await app.placesOf(_key), {
      'extension_repositories.url',
      'extension_repositories.name',
      'extension_repositories.etag',
      'extension_failures.package_name',
      'history_entries.addon_url',
      'download_titles.addon_url',
      'download_titles.stream_addon_url',
      'the file clearances.json',
    }, reason: 'where it stands before');
    return app;
  }

  /// A title page and a player that were open before still have the old address,
  /// and save it.
  Future<void> saveLate(_App app) async {
    await app.watch(app.first);
    await app.download(app.first, _show(app.first).episodes!.first);
    await app.meetCheck(app.first);
  }

  // The first one here: the app's one clearance is read once.
  test('removed before the app has read its site checks, it is not in their '
      'file either; while they can not be read, it stays as it was', () async {
    final run = await app('early.test', isRead: false);
    expect(Clearance.instance.isReady, isFalse);

    final before = await run.placesOf(_key);
    final folder = Completer<void>();
    held = folder.future;
    final waits = <Duration>[];
    await runZoned(
      () => expectLater(
        run.catalog.forget(run.first).then((_) {}),
        throwsA(isA<TimeoutException>()),
      ),
      // Its long wait ends at once.
      zoneSpecification: ZoneSpecification(
        createTimer: (_, parent, zone, wait, fire) {
          final isLong = wait >= const Duration(seconds: 5);
          if (isLong) waits.add(wait);
          return parent.createTimer(zone, isLong ? Duration.zero : wait, fire);
        },
      ),
    );
    expect(waits, [const Duration(seconds: 10)]);
    expect(await run.placesOf(_key), before);
    final rows = await run.repositories.list(ExtensionSystem.stremio);
    expect(
      [for (final row in rows) row.state],
      [ExtensionRepository.activeState, ExtensionRepository.activeState],
    );
    folder.complete();
    held = null;

    expect(await run.catalog.forget(run.first) == null, isFalse);
    expect(await run.placesOf(_key), isEmpty);
  });

  test('removed, it is nowhere, and stays so', () async {
    final run = await app('removed.test');
    expect(await run.catalog.forget(run.first) == null, isFalse);
    expect(await run.placesOf(_key), isEmpty);
    expect(await run.isFrom(null), isTrue);
    await saveLate(run);
    expect(await run.placesOf(_key), isEmpty, reason: 'saved late');
    expect(await run.isFrom(null), isTrue);
    expect(await run.placesOf(_inLink), {
      'history_entries.last_stream_url',
      'episode_progress.last_stream_url',
      'download_records.link_json',
    }, reason: 'the links themselves stay, and are what R8 calls not reached');
  });

  test('replaced by another setup, it is nowhere, and what was watched and '
      'downloaded is from the new one', () async {
    final run = await app('replaced.test');
    final view = await run.catalog.addRepository(
      run.second,
      scope: CallScope(),
    );
    expect(view.replaced, isTrue);
    expect(await run.placesOf(_key), isEmpty);
    expect(await run.isFrom(run.second), isTrue);
    await saveLate(run);
    expect(await run.placesOf(_key), isEmpty, reason: 'saved late');
    expect(await run.isFrom(run.second), isTrue);
  });

  test('left in a row that nobody sees, it goes with the next pass', () async {
    final run = await app('left.test');
    await run.catalog.removeRepository(run.first);
    expect(await run.placesOf(_key), isNotEmpty);
    await run.catalog.update(
      CatalogPass(
        scope: CallScope(),
        priority: CallPriority.background,
        beforeStep: () async => true,
      ),
    );
    expect(await run.placesOf(_key), isEmpty);
    expect(await run.isFrom(null), isTrue);
  });
}
