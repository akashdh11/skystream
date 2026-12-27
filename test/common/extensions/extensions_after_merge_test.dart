import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionPluginRecord,
        ExtensionPluginStore,
        MergeOutcome,
        PrefKeys,
        removedKeyOf;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CatalogPackageView,
        CatalogPass,
        CatalogRepositoryView,
        CatalogSystemReport,
        ExtensionCatalog;
import 'package:skystream/common/extensions/extension_updates.dart';
import 'package:skystream/common/extensions/extensions_after_merge.dart';

import '../../support/memory_preferences.dart';

const ExtensionSystem _sky = ExtensionSystem.skystream;
const ExtensionSystem _nuvio = ExtensionSystem.nuvio;

const ExtensionId _one = ExtensionId(_sky, 'made.up.one');
const ExtensionId _two = ExtensionId(_sky, 'made.up.two');
const ExtensionId _three = ExtensionId(_sky, 'made.up.three');
const ExtensionId _scraper = ExtensionId(_nuvio, 'made-up');

/// Where a test's extensions are from, unless it says otherwise.
const String _repository = 'https://one.example/repo.json';

/// A system whose repositories offer [offers].
final class _Catalog extends Fake implements ExtensionCatalog {
  _Catalog(this.system, this.offers);

  @override
  final ExtensionSystem system;

  /// What each repository has, by its address.
  final Map<String, List<ExtensionId>> offers;
  final Set<String> off = {};

  /// Those whose listing couldn't be read.
  final Set<String> unread = {};
  final Set<ExtensionId> broken = {};
  final Map<ExtensionId, String> installed = {};
  int asked = 0;

  /// How many installs run at once, at most.
  int most = 0;
  int _running = 0;

  /// Holds each install until it is completed.
  Completer<void>? hold;

  @override
  Future<CatalogSystemReport> update(CatalogPass pass) async =>
      CatalogSystemReport(system: system);

  @override
  Future<List<CatalogRepositoryView>> repositories() async => [
    for (final (place, MapEntry(key: url, value: ids))
        in offers.entries.indexed)
      CatalogRepositoryView(
        url: url,
        kind: 'repository',
        position: place,
        enabled: !off.contains(url),
        lastCheckedAt: DateTime.utc(2026),
        lastError: unread.contains(url) ? 'made up' : null,
        packages: [
          for (final id in ids)
            CatalogPackageView(
              id: id,
              name: id.id,
              version: '1',
              installedVersion: installed.containsKey(id) ? '1' : null,
              enabled: true,
              isNew: false,
              updateAvailable: false,
            ),
        ],
      ),
  ];

  @override
  Future<void> install(
    ExtensionId plugin, {
    required String repositoryUrl,
    required CallScope scope,
    Future<void>? turn,
  }) async {
    asked++;
    _running++;
    if (_running > most) most = _running;
    await hold?.future;
    await Future<void>.delayed(Duration.zero);
    _running--;
    if (broken.contains(plugin)) throw StateError('made up');
    installed[plugin] = repositoryUrl;
  }
}

/// The rows of the plugins: the scrapers that are switched [off].
final class _Plugins extends Fake implements ExtensionPluginStore {
  final Set<ExtensionId> off = {};

  @override
  Future<ExtensionPluginRecord?> get(ExtensionId id) async =>
      off.contains(id) ? ExtensionPluginRecord(id: id, enabled: false) : null;
}

void main() {
  late MemoryPreferences settings;
  late ValueNotifier<bool> playerUp;
  late _Catalog sky;
  late _Catalog nuvio;
  late _Plugins plugins;

  setUp(() {
    settings = MemoryPreferences();
    playerUp = ValueNotifier(false);
    sky = _Catalog(_sky, {});
    nuvio = _Catalog(_nuvio, {});
    plugins = _Plugins();
  });

  ExtensionsAfterMerge make({bool skipExtensions = false}) {
    final updates = ExtensionUpdates(
      catalogs: [sky, nuvio],
      skipExtensions: skipExtensions,
    );
    final after = ExtensionsAfterMerge(
      settings: settings,
      catalogs: () => [sky, nuvio],
      updates: () => updates,
      plugins: () => plugins,
      playerUp: playerUp,
      skipExtensions: skipExtensions,
    );
    addTearDown(() {
      after.close();
      updates.close();
    });
    return after;
  }

  /// The keys of what is still wanted.
  Set<String> wanted() => {
    for (final text in settings.peek(PrefKeys.extensionsWanted))
      text.split(' ').last,
  };

  /// [ids] are from [_repository], unless [from] says otherwise.
  MergeOutcome wants(
    Set<ExtensionId> ids, {
    bool repositories = false,
    Map<ExtensionId, String?> from = const {},
  }) => MergeOutcome(
    wantedExtensions: ids,
    wantedFrom: {
      for (final id in ids)
        if (from.containsKey(id) ? from[id] : _repository case final url?)
          id: removedKeyOf(url),
    },
    haveRepositoriesChanged: repositories,
  );

  test('each is installed from the repository that the person had it from, '
      'whoever else has one of its name', () async {
    sky.offers.addAll({
      'https://one.example/repo.json': [_one, _two],
      'https://two.example/repo.json': [_one, _two],
    });
    make().take(
      wants(
        {_one, _two},
        repositories: true,
        from: {
          _one: 'https://two.example/repo.json',
          _two: 'https://one.example/repo.json',
        },
      ),
    );
    await pumpEventQueue();
    expect(sky.installed, {
      _one: 'https://two.example/repo.json',
      _two: 'https://one.example/repo.json',
    });
    expect(sky.most, 1, reason: 'one after another');
    expect(wanted(), isEmpty);
  });

  test('another repository’s never takes its place', () async {
    sky.offers['https://two.example/repo.json'] = [_one];
    make().take(wants({_one}, from: {_one: 'https://one.example/repo.json'}));
    await pumpEventQueue();
    expect(sky.installed, isEmpty);
    // The next launch knows where it was from, too.
    final after = make()..start();
    await pumpEventQueue();
    expect(sky.installed, isEmpty);
    sky.offers['https://one.example/repo.json'] = [_one];
    after.take(wants({}, repositories: true));
    await pumpEventQueue();
    expect(sky.installed, {_one: 'https://one.example/repo.json'});
  });

  test('an origin stays, whatever a later merge leaves out', () async {
    sky.offers['https://two.example/repo.json'] = [_one];
    final after = make()
      ..take(wants({_one}, from: {_one: 'https://one.example/repo.json'}));
    await pumpEventQueue();
    after.take(wants({_one}, repositories: true, from: {_one: null}));
    await pumpEventQueue();
    expect(sky.installed, isEmpty);
    // Told anew, the new one counts.
    after.take(wants({_one}, from: {_one: 'https://two.example/repo.json'}));
    await pumpEventQueue();
    expect(sky.installed, {_one: 'https://two.example/repo.json'});
  });

  test('without its origin it is left to the person, though one repository '
      'alone has it', () async {
    sky.offers[_repository] = [_one, _two];
    final after = make()..take(wants({_one, _two}, from: {_one: null}));
    await pumpEventQueue();
    expect(sky.installed.keys, [_two]);
    expect(wanted(), isEmpty);
    // A device that knows it tells it later.
    after.take(wants({_one}));
    await pumpEventQueue();
    expect(sky.installed.keys, {_one, _two});
  });

  test('what can’t be read of what was kept is left out', () async {
    await settings.set(PrefKeys.extensionsWanted, [_one.key, 'made up']);
    sky.offers[_repository] = [_one, _two];
    make()
      ..start()
      ..take(wants({_two}));
    await pumpEventQueue();
    expect(sky.installed.keys, [_two]);
  });

  test('the end of a sync leaves what a backup wants', () async {
    final after = make();
    await after.want(wants({_one, _two}));
    await after.want(wants({_two, _three}), isSynced: true);
    expect(wanted(), {_one.key, _two.key, _three.key});
    // The next launch knows it too.
    await make().forgetSynced();
    expect(wanted(), {_one.key, _two.key});
  });

  test('what no repository has waits for one that does', () async {
    final after = make()..take(wants({_one}));
    await pumpEventQueue();
    expect(wanted(), {_one.key});
    sky
      ..offers['https://off.example/repo.json'] = [_one]
      ..off.add('https://off.example/repo.json');
    after.take(wants({}, repositories: true));
    await pumpEventQueue();
    expect(sky.installed, isEmpty, reason: 'that one is switched off');
    sky.offers
      ..remove('https://off.example/repo.json')
      ..['https://one.example/repo.json'] = [_one];
    after.take(wants({}));
    await pumpEventQueue();
    expect(sky.installed, isEmpty, reason: 'nothing new was told');
    after.take(wants({}, repositories: true));
    await pumpEventQueue();
    expect(sky.installed.keys, [_one]);
    expect(wanted(), isEmpty);
  });

  test('one that fails keeps no other, and comes again at the next '
      'start', () async {
    sky
      ..offers['https://one.example/repo.json'] = [_one, _two]
      ..broken.add(_one);
    final after = make()..take(wants({_one, _two}));
    await pumpEventQueue();
    expect(sky.installed.keys, [_two]);
    expect(wanted(), {_one.key});
    after.take(wants({}));
    await pumpEventQueue();
    expect(sky.asked, 2, reason: 'not again in this launch');
    sky.broken.clear();
    make().start();
    await pumpEventQueue();
    expect(sky.installed.keys, {_one, _two});
    expect(wanted(), isEmpty);
  });

  test('nothing is installed while the player is up', () async {
    sky.offers['https://one.example/repo.json'] = [_one, _two];
    sky.hold = Completer();
    make().take(wants({_one, _two}));
    await pumpEventQueue();
    expect(sky.asked, 1);
    playerUp.value = true;
    sky.hold!.complete();
    await pumpEventQueue();
    expect(sky.asked, 1);
    playerUp.value = false;
    await pumpEventQueue();
    expect(sky.installed, hasLength(2));
  });

  test('a scraper that is switched off elsewhere stays off', () async {
    const other = ExtensionId(_nuvio, 'made-up-too');
    nuvio.offers[_repository] = [_scraper, other];
    plugins.off.add(_scraper);
    make().take(wants({_scraper, other}));
    await pumpEventQueue();
    expect(nuvio.installed.keys, [other]);
    expect(wanted(), isEmpty);
  });

  test('an add-on is no extension to install, and its address, which can hold '
      'a key, is kept nowhere', () async {
    make().take(
      wants({
        const ExtensionId(
          ExtensionSystem.stremio,
          'https://addon.example/made-up-key/manifest.json',
        ),
      }),
    );
    await pumpEventQueue();
    expect(wanted(), isEmpty);
  });

  test('a launch without extensions keeps them for the next', () async {
    sky.offers['https://one.example/repo.json'] = [_one];
    make(skipExtensions: true).take(wants({_one}));
    await pumpEventQueue();
    expect(sky.asked, 0);
    expect(wanted(), {_one.key});
  });

  test('its end stops it', () async {
    sky.offers['https://one.example/repo.json'] = [_one, _two];
    sky.hold = Completer();
    final after = make()..take(wants({_one, _two}));
    await pumpEventQueue();
    after.close();
    sky.hold!.complete();
    await pumpEventQueue();
    expect(sky.asked, 1);
    after.take(wants({_two}));
    await pumpEventQueue();
    expect(sky.asked, 1);
  });
}
