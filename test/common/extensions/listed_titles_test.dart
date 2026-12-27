// Which title of the history a listing means, where the plugin's details give a
// title another address than its listing (docs: PLAN "all in 3.0", hubs 4).
//
// Every plugin, provider, title and address is made up.
import 'dart:convert' show utf8;
import 'dart:typed_data' show Uint8List;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, ProviderTitle, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        DriftHttpCacheStore,
        HistoryEntry,
        ListedTitlesStore,
        PrefKeys,
        Preferences,
        kListedTitlesRow;
import 'package:sky_net/sky_net.dart' show CachedResponse;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider, preferencesProvider, profileDatabaseProvider;
import 'package:skystream/common/extensions/listed_titles.dart';

import '../../app/support/test_preferences.dart' show testPreferences;

const _plugin = ExtensionId(ExtensionSystem.cloudstream, 'made.up');
const _listed = ProviderTitle(
  _plugin,
  'https://listing.test/a',
  provider: 'Alpha',
  name: 'As the listing calls it',
);
const _played = ProviderTitle(
  _plugin,
  'https://details.test/a',
  provider: 'Alpha',
  name: 'As the details call it',
);

void main() {
  late AppDatabase db;
  late Preferences preferences;

  setUp(() async {
    db = AppDatabase.memory();
    addTearDown(db.close);
    preferences = await testPreferences();
  });

  ProviderContainer app() {
    final container = ProviderContainer(
      overrides: [
        profileDatabaseProvider.overrideWithValue(db),
        preferencesProvider.overrideWithValue(preferences),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('a title that was played is found by its listing, and after a restart '
      'too', () async {
    final first = app();
    expect(await first.read(listedTitlesProvider.future), isEmpty);
    expect(listedAs(_listed, _played, const {}), isFalse);
    await first
        .read(listedTitlesProvider.notifier)
        .note(_listed, _played.address);
    expect(
      listedAs(_listed, _played, await first.read(listedTitlesProvider.future)),
      isTrue,
    );

    final titles = await app().read(listedTitlesProvider.future);
    expect(listedAs(_listed, _played, titles), isTrue);
    // Neither another title, nor the same address at another provider or plugin.
    for (final other in [
      const ProviderTitle(_plugin, 'https://details.test/b', provider: 'Alpha'),
      ProviderTitle(_plugin, _played.address, provider: 'Beta'),
      ProviderTitle(_plugin, _played.address),
      ProviderTitle(
        const ExtensionId(ExtensionSystem.skystream, 'made.up'),
        _played.address,
        provider: 'Alpha',
      ),
      const TmdbTitle(TmdbKind.movie, 1),
    ]) {
      expect(listedAs(_listed, other, titles), isFalse, reason: '$other');
    }
  });

  test('the same address needs no word, and none is kept', () async {
    final container = app();
    final notes = container.read(listedTitlesProvider.notifier);
    await notes.note(_listed, _listed.address);
    await notes.note(_listed, ' ');
    expect(await container.read(listedTitlesProvider.future), isEmpty);
    expect(await DriftHttpCacheStore(db).read(kListedTitlesRow), isNull);
    expect(
      listedAs(
        _listed,
        ProviderTitle(_plugin, _listed.address, provider: 'Alpha'),
        const {},
      ),
      isTrue,
    );
  });

  test('two at once are both kept, the last one played last, and a new address '
      'takes the place of the old one', () async {
    final container = app();
    final notes = container.read(listedTitlesProvider.notifier);
    const other = ProviderTitle(_plugin, 'https://listing.test/b');
    await Future.wait([
      notes.note(_listed, 'https://details.test/old'),
      notes.note(other, 'https://details.test/b'),
      notes.note(_listed, _played.address),
    ]);
    final titles = await ListedTitlesStore(db).read(now: DateTime.now());
    expect(titles, await container.read(listedTitlesProvider.future));
    expect(titles.keys, [titleMarkOf(other), titleMarkOf(_listed)]);
    expect(listedAs(_listed, _played, titles), isTrue);
  });

  Future<String?> kept() async {
    final row = await DriftHttpCacheStore(db).read(kListedTitlesRow);
    return row == null ? null : utf8.decode(row.body);
  }

  test('nothing is kept while the watch history is off', () async {
    await preferences.set(PrefKeys.watchHistoryEnabled, false);
    final container = app();
    await container
        .read(listedTitlesProvider.notifier)
        .note(_listed, _played.address);
    expect(await kept(), isNull);
    expect(await container.read(listedTitlesProvider.future), isEmpty);
  });

  test("a title's marks go with its row in the history, and all of them with "
      'the whole of it', () async {
    final container = app();
    final notes = container.read(listedTitlesProvider.notifier);
    final history = container.read(historyStoreProvider);
    const other = ProviderTitle(_plugin, 'https://listing.test/b');
    await notes.note(_listed, _played.address);
    await notes.note(other, 'https://details.test/b');
    await history.saveProgress(
      HistoryEntry(
        titleUrl: _played.address,
        title: 'Glass Harbor',
        posterUrl: '',
        contentType: 'movie',
        positionMs: 10,
        durationMs: 100,
        updatedAtMs: 1,
      ),
    );
    await history.remove(_played.address);
    await pumpEventQueue();
    expect(await kept(), isNot(contains(titleMarkOf(_listed))));
    expect(await kept(), contains(titleMarkOf(other)));

    // The next play brings none of them back.
    const third = ProviderTitle(_plugin, 'https://listing.test/c');
    await notes.note(third, 'https://details.test/c');
    expect(await kept(), isNot(contains(titleMarkOf(_listed))));

    await history.clear();
    await pumpEventQueue();
    expect(await kept(), isNull);
  });

  test('what "Clear cache" took stays gone at the next play', () async {
    final container = app();
    final notes = container.read(listedTitlesProvider.notifier);
    await notes.note(_listed, _played.address);
    await DriftHttpCacheStore(db).clear();
    const other = ProviderTitle(_plugin, 'https://listing.test/b');
    await notes.note(other, 'https://details.test/b');
    expect(await kept(), isNot(contains(titleMarkOf(_listed))));
    expect(await kept(), contains(titleMarkOf(other)));
  });

  test("the web's newer answers don't push it out", () async {
    await app()
        .read(listedTitlesProvider.notifier)
        .note(_listed, _played.address);
    final answers = DriftHttpCacheStore(db);
    final later = DateTime.now().add(const Duration(hours: 1));
    await answers.write(
      'GET https://listing.test/',
      CachedResponse(
        statusCode: 200,
        headers: const {},
        body: Uint8List(10),
        storedAt: later,
        expiresAt: later,
      ),
    );
    await answers.prune(maxEntries: 1);
    expect(await kept(), isNotNull);
  });

  test('neither an address nor a name is kept', () async {
    await app()
        .read(listedTitlesProvider.notifier)
        .note(_listed, _played.address);
    final row = await DriftHttpCacheStore(db).read(kListedTitlesRow);
    final kept = utf8.decode(row!.body);
    expect(kept, matches(RegExp(r'^\{"[0-9a-f]{16}":"[0-9a-f]{16}"\}$')));
  });
}
