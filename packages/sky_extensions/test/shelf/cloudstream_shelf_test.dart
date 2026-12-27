// CloudStream's shelf over real stores (plan 6D-5). What every shelf does with
// its lists is SkyStream's test to show (skystream_shelf_test.dart); here is
// what is CloudStream's own.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/cloudstream_listing.dart'
    show cloudStreamDetails;
import 'package:sky_test/sky_test.dart' show lowestMaxHold;

import '../catalog/catalog_rig.dart';

const _cs = ExtensionSystem.cloudstream;
const _a = 'https://a.test/k3y7q2m9x/repo.json';
const _b = 'https://b.test/repo.json';

ExtensionId _id(String repo, String name) =>
    ExtensionId(_cs, '${ExtensionIds.cloudStreamSlug(repo)}/$name');

Map<String, Object?> _plugin(
  String name, {
  int version = 1,
  Map<String, Object?> more = const {},
}) => {
  'internalName': name,
  'name': name,
  'url': 'https://dl.test/$name.cs3',
  'version': version,
  'status': 1,
  'authors': ['Ann'],
  'tvTypes': ['Movie'],
  ...more,
};

String _listing(String url, String name, List<Object?> plugins) =>
    jsonEncode({'url': url, 'name': name, 'plugins': plugins});

final class _Rig {
  _Rig({AppDatabase? db}) : stores = catalogRig(db: db);

  final CatalogRig stores;
  var _minute = 0;

  late final CloudStreamShelf shelf = CloudStreamShelf(
    repositories: () => stores.repositories,
    plugins: () => stores.plugins,
    failures: () => stores.failures,
  );

  /// The repository at [url] with [listing]; as the import from v2 left it,
  /// with no date at all, when it wasn't [checked].
  Future<void> repo(
    String url,
    String listing, {
    int position = 0,
    bool checked = true,
  }) async {
    final at = DateTime.utc(2026, 1, 1, 0, ++_minute);
    await stores.repositories.upsert(
      ExtensionRepository(
        system: _cs,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.utc(2025),
        position: position,
      ),
    );
    await stores.repositories.recordCheck(
      _cs,
      url,
      at: at,
      updatedAt: checked ? at : null,
      listingJson: listing,
    );
    if (checked) return;
    await stores.db.customStatement(
      'UPDATE extension_repositories SET last_checked_at_ms = NULL '
      'WHERE url = ?',
      [url],
    );
  }

  Future<void> install(
    String repo,
    String name, {
    int version = 1,
    String? title,
  }) async => stores.plugins.setInstalled(
    _id(repo, name),
    version: '$version',
    repositoryUrl: repo,
    name: title ?? name,
    detailsJson: await cloudStreamDetails(
      info: _plugin(name, version: version, more: {'description': 'Its own'}),
      repositoryUrl: repo,
      file: 'plugins/x/$name@$version.cs3',
    ),
  );

  Future<ShelfView> view() => shelf.read().last;
}

void main() {
  test('first what is installed, from the rows alone, then the rest '
      'together', () async {
    final r = _Rig();
    await r.repo(_a, _listing(_a, 'A', [_plugin('One', version: 10)]));
    await r.install(_a, 'One', version: 9);

    final steps = await r.shelf.read().toList();

    expect(steps, hasLength(2));
    expect(steps.first.repositories, isNull);
    expect(steps.first.installed.single.item.name, 'One');
    final one = steps.last.installed.single;
    expect(one.offered, '10', reason: 'a number, not a text');
    expect(one.fromOwn, isTrue);
    final repository = steps.last.repositories!.single;
    expect((repository.name, repository.host), ('A', 'a.test'));
    expect(one.repository, repository.token);
  });

  test('two repositories with a plugin of one name have two plugins', () async {
    final r = _Rig();
    await r.repo(_a, _listing(_a, 'A', [_plugin('One', version: 2)]));
    await r.repo(
      _b,
      _listing(_b, 'B', [_plugin('One', version: 7)]),
      position: 1,
    );
    await r.install(_a, 'One');

    final view = await r.view();

    expect(view.installed.single.offered, '2', reason: 'its own, not 7');
    expect(
      [for (final one in view.repositories!) one.items!.single.isNew],
      [false, true],
    );
    await r.stores.plugins.markSeen([_id(_b, 'One')]);
    expect((await r.view()).repositories!.last.items!.single.isNew, isFalse);
  });

  test('one its repository dropped stays, and says what its install '
      'left', () async {
    final r = _Rig();
    await r.repo(_a, _listing(_a, 'A', [_plugin('Other')]));
    await r.install(_a, 'Gone', version: 3, title: 'Gone away');

    final one = (await r.view()).installed.single;

    expect(one.listedNowhere, isTrue);
    expect((one.item.name, one.version), ('Gone away', '3'));
    expect(one.item.description, 'Its own');
    expect(one.offered, isNull);
  });

  test('a list the import from v2 left is read once, and nothing in it is new '
      'until its first check', () async {
    final r = _Rig();
    await r.repo(
      _a,
      _listing(_a, 'A', [_plugin('One'), _plugin('Two')]),
      checked: false,
    );
    await r.view();
    final view = await r.view();
    final repository = view.repositories!.single;
    expect(repository.checkedAt, isNull, reason: 'as the import leaves it');
    expect([for (final one in repository.items!) one.isNew], [false, false]);
    expect(r.shelf.debugListsRead, 1);

    // The first check marks what was there, and dates the list.
    await r.stores.plugins.markSeen([_id(_a, 'One'), _id(_a, 'Two')]);
    await r.repo(
      _a,
      _listing(_a, 'A', [_plugin('One'), _plugin('Two'), _plugin('Three')]),
    );
    final after = (await r.view()).repositories!.single.items!;
    expect(
      {for (final one in after) one.name: one.isNew},
      {'One': false, 'Two': false, 'Three': true},
    );
  });

  test('a plugin without a name goes by its own, never by the slug of its '
      'repository', () async {
    final r = _Rig();
    await r.stores.plugins.setInstalled(
      _id(_a, 'Bare'),
      version: '1',
      repositoryUrl: _a,
    );
    final item = (await r.view()).installed.single.item;
    expect(item.name, 'Bare');
    expect(item.searchText, isNot(contains(ExtensionIds.cloudStreamSlug(_a))));
  });

  test('no text of it holds an address', () async {
    final r = _Rig();
    await r.repo(_a, _listing(_a, 'A', [_plugin('One')]));
    await r.install(_a, 'One');
    final view = await r.view();
    for (final text in [
      '$view',
      '${view.repositories!.single}',
      '${view.repositories!.single.items!.single}',
      '${view.installed.single}',
    ]) {
      expect(text, isNot(contains('a.test')));
      expect(text, isNot(contains('k3y7q2m9x')));
    }
  });

  // As SkyStream's: a weak TV takes 10 to 20 times as long as this Mac, and on a
  // slower machine, or a busy one, it may take twice as long as it does there
  // with one extension installed.
  test('300 installed and 40 lists of 1,200 leave the isolate free', () async {
    final folder = Directory.systemTemp.createTempSync('cs_shelf_test_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final db = AppDatabase.open(File('${folder.path}/shelf.db'));
    addTearDown(db.close);
    final r = _Rig(db: db);
    String url(int i) => 'https://r$i.test/repo.json';
    for (var i = 0; i < 40; i++) {
      await r.repo(
        url(i),
        _listing(url(i), 'R$i', [
          for (var p = 0; p < 30; p++)
            _plugin(
              'P$p',
              version: 2,
              more: {'description': 'What $p of $i does, in some words. ' * 5},
            ),
        ]),
        position: i,
      );
    }
    late ShelfView view;
    // The best of six runs, for the first one compiles them.
    Future<Duration> hold() => lowestMaxHold(() async {
      view = await CloudStreamShelf(
        repositories: () => r.stores.repositories,
        plugins: () => r.stores.plugins,
        failures: () => r.stores.failures,
      ).read().last;
    }, enough: Duration.zero);

    await r.install(url(0), 'P0');
    final alone = await hold();
    for (var i = 1; i < 300; i++) {
      await r.install(url(i % 40), 'P${i ~/ 40}');
    }
    final all = await hold();
    expect(view.installed, hasLength(300));
    expect(view.installed.every((one) => one.offered == '2'), isTrue);
    expect(view.repositories!.expand((one) => one.items!), hasLength(1200));
    const most = Duration(milliseconds: 4);
    expect(all, lessThan(alone * 2 > most ? alone * 2 : most));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
