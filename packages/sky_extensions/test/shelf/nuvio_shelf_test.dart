// Nuvio's shelf over real stores (plan 6G-1b). What every shelf does with its
// lists is SkyStream's test to show (skystream_shelf_test.dart); here is what
// is Nuvio's own: no scraper is ever installed, so what is on stands there, and
// what is new is noted beside its repository.
@Tags(['alone'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show lowestMaxHold;

import '../catalog/catalog_rig.dart';
import '../nuvio/fake_secrets.dart';

const _nuvio = ExtensionSystem.nuvio;
const _a = 'https://a.test/k3y7q2m9x/manifest.json';
const _b = 'https://b.test/manifest.json';

ExtensionId _id(String scraper, {String of = _a}) =>
    ExtensionIds.nuvio(of, scraper);

Map<String, Object?> _scraper(
  String id, {
  bool enabled = true,
  Map<String, Object?> more = const {},
}) => {
  'id': id,
  'name': id,
  'version': '1.0.0',
  'filename': '$id.js',
  'enabled': enabled,
  ...more,
};

String _listing(String url, List<Object?> scrapers) => jsonEncode({
  'name': Uri.parse(url).host.substring(0, 1).toUpperCase(),
  'version': '1.0.0',
  'scrapers': scrapers,
});

final class _Rig {
  _Rig({AppDatabase? db}) : stores = catalogRig(db: db);

  final CatalogRig stores;
  var _minute = 0;

  late NuvioShelf shelf = newShelf();

  NuvioShelf newShelf() => NuvioShelf(
    platform: 'android',
    repositories: () => stores.repositories,
    plugins: () => stores.plugins,
    failures: () => stores.failures,
  );

  /// The repository at [url] with [scrapers], added with all of them seen; as
  /// the import from v2 left it, with neither a date of its list nor a note of
  /// what was seen, when it wasn't [added].
  Future<void> repo(
    List<Object?> scrapers, {
    String url = _a,
    int position = 0,
    bool added = true,
  }) => stores.writes.apply(
    ExtensionCatalogWrite(
      system: _nuvio,
      at: DateTime.utc(2025),
      added: [
        ExtensionRepository(
          system: _nuvio,
          url: url,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: DateTime.utc(2025),
          position: position,
        ),
      ],
      checks: [
        ExtensionRepositoryCheck(
          url: url,
          at: DateTime.utc(2025),
          updatedAt: added ? DateTime.utc(2025) : null,
          listingJson: _listing(url, scrapers),
        ),
      ],
      seenPackages: {
        if (added)
          url: {for (final one in scrapers) (one! as Map)['id']! as String},
      },
    ),
  );

  /// A check that brought [scrapers].
  Future<void> check(List<Object?> scrapers, {String url = _a}) {
    final at = DateTime.utc(2026, 1, 1, 0, ++_minute);
    return stores.repositories.recordCheck(
      _nuvio,
      url,
      at: at,
      updatedAt: at,
      listingJson: _listing(url, scrapers),
    );
  }

  /// The person's choice.
  Future<void> choose(ExtensionId id, {required bool on}) =>
      stores.plugins.setAllEnabled({id: on});

  Future<ShelfView> view({ShelfView? last}) => shelf.read(last: last).last;

  late final NuvioCatalog catalog = NuvioCatalog(
    fetcher: stores.fetcher,
    code: () => throw StateError('no code is asked for'),
    repositories: () => stores.repositories,
    plugins: () => stores.plugins,
    vault: () => NuvioSettingsVault(
      secrets: FakeSecrets(),
      rows: NuvioSettingsStore(stores.db),
    ),
    writes: () => stores.writes,
    enabled: () => true,
    platform: 'android',
  );
}

List<String> _on(ShelfView view) => [
  for (final one in view.installed) one.item.name,
];

List<String> _new(ShelfView view) => [
  for (final repository in view.repositories!)
    for (final item in repository.items!)
      if (item.isNew) item.name,
];

void main() {
  group('what is on', () {
    test('comes with the lists, in one step, by name over all '
        'repositories', () async {
      final r = _Rig();
      await r.repo([_scraper('delta'), _scraper('Alpha')]);
      await r.repo([_scraper('charlie')], url: _b, position: 1);
      await r.repo(
        [_scraper('Bravo')],
        url: 'https://c.test/manifest.json',
        position: 2,
      );

      final steps = await r.shelf.read().toList();

      expect(steps, hasLength(1), reason: 'a row that came later would be new');
      final view = steps.single;
      expect(_on(view), ['Alpha', 'Bravo', 'charlie', 'delta']);
      final alpha = view.installed.first;
      final a = view.repositories!.first;
      expect((a.name, a.host), ('A', 'a.test'));
      expect(alpha.item, same(a.items!.first));
      expect((alpha.version, alpha.enabled), ('1.0.0', true));
      expect((alpha.repository, alpha.fromOwn), (a.token, true));
      expect((alpha.listedNowhere, alpha.filesMissing), (false, false));
      expect((alpha.offered, alpha.failure), (null, null));
    });

    test("is what the person says, else the list, as far as it runs "
        'here', () async {
      final r = _Rig();
      const elsewhere = {
        'supportedPlatforms': ['ios'],
      };
      await r.repo([
        _scraper('a'),
        _scraper('b'),
        _scraper('c', enabled: false),
        _scraper('d', enabled: false),
        _scraper('e', more: elsewhere),
        _scraper('f', more: elsewhere),
      ]);
      await r.choose(_id('b'), on: false);
      await r.choose(_id('d'), on: true);
      await r.choose(_id('f'), on: true);

      final view = await r.view();

      expect(_on(view), ['a', 'd']);
      expect(view.installed.last.item.marks, {ShelfMark.offByDefault});
      expect(view.repositories!.single.items, hasLength(6));
    });

    test('follows a switch without a list being read again', () async {
      final r = _Rig();
      await r.repo([_scraper('a'), _scraper('b')]);
      final before = await r.view();
      await r.choose(_id('a'), on: false);
      final steps = await r.shelf.read(last: before).toList();
      expect(_on(steps.single), ['b']);
      expect(
        steps.single.repositories!.single.items,
        same(before.repositories!.single.items),
      );
      expect(r.shelf.debugListsRead, 1);
    });

    test('stays while a list is read again', () async {
      final r = _Rig();
      await r.repo([_scraper('a')]);
      await r.repo([_scraper('b')], url: _b, position: 1);
      final before = await r.view();
      await r.check([_scraper('a'), _scraper('c')]);

      final steps = await r.shelf.read(last: before).toList();
      expect(
        [for (final step in steps) _on(step)],
        [
          ['a', 'b'],
          ['a', 'b', 'c'],
        ],
      );

      // And in a shelf made anew, which has nothing kept.
      r.shelf = r.newShelf();
      final again = await r.shelf.read(last: steps.last).toList();
      expect(
        [for (final step in again) _on(step)],
        [
          ['a', 'b', 'c'],
          ['a', 'b', 'c'],
        ],
      );
    });

    test('goes with its repository', () async {
      final r = _Rig();
      await r.repo([_scraper('a')]);
      await r.repo([_scraper('b')], url: _b, position: 1);
      final before = await r.view();
      await r.stores.repositories.remove(_nuvio, _a);
      expect(_on(await r.view(last: before)), ['b']);
    });

    test('says why it failed last', () async {
      final r = _Rig();
      await r.repo([_scraper('a')]);
      await r.stores.failures.record(
        _id('a'),
        ExtensionFailureKinds.load,
        'SyntaxError: no such thing',
      );
      final failure = (await r.view()).installed.single.failure!;
      expect((failure.kind, failure.attempts), (ExtensionFailureKinds.load, 1));
    });
  });

  group('new is', () {
    test('nothing after the import from v2, and what a check brings '
        'then', () async {
      final r = _Rig();
      await r.repo([_scraper('a'), _scraper('b')], added: false);
      var view = await r.view();
      expect(_new(view), isEmpty);
      expect(_on(view), ['a', 'b']);

      // The check notes what was there before it.
      await r.stores.repositories.markPackagesSeen(_nuvio, _a, ['a', 'b']);
      await r.check([
        for (final id in ['a', 'b', 'c']) _scraper(id),
        _scraper('d', enabled: false),
      ]);
      view = await r.view(last: view);
      expect(_new(view), ['c', 'd'], reason: 'whatever its switch says');
      expect(view.installed.last.item.isNew, isTrue);

      // A restart.
      r.shelf = r.newShelf();
      view = await r.view();
      expect(_new(view), ['c', 'd']);

      await r.stores.repositories.markPackagesSeen(_nuvio, _a, ['c']);
      view = await r.view(last: view);
      expect(_new(view), ['d']);
      expect(r.shelf.debugListsRead, 1, reason: 'a mark decodes no list');
    });

    test('nothing that this device can not run', () async {
      final r = _Rig();
      await r.repo([_scraper('a')]);
      await r.check([
        _scraper('a'),
        _scraper(
          'b',
          more: {
            'disabledPlatforms': ['android'],
          },
        ),
      ]);
      expect(_new(await r.view()), isEmpty);
    });

    test('a mark that a choice leaves alone', () async {
      final r = _Rig();
      await r.repo([_scraper('a')]);
      await r.check([_scraper('a'), _scraper('b')]);
      await r.choose(_id('b'), on: false);
      expect(_new(await r.view()), ['b']);
    });

    test('what the catalog says is new', () async {
      final r = _Rig();
      await r.repo([_scraper('a')]);
      await r.repo([_scraper('a'), _scraper('b')], url: _b, added: false);
      for (final url in [_a, _b]) {
        await r.check([
          _scraper('a'),
          _scraper('c'),
          _scraper(
            'd',
            more: {
              'supportedPlatforms': ['ios'],
            },
          ),
        ], url: url);
      }
      final view = await r.view();
      expect(
        {
          for (final repository in view.repositories!)
            for (final item in repository.items!)
              if (item.isNew) item.id,
        },
        {
          for (final repository in await r.catalog.repositories())
            for (final package in repository.packages)
              if (package.isNew) package.id,
        },
      );
      expect(_new(view), ['c'], reason: 'nobody has looked at the other yet');
    });
  });

  test('two repositories with a scraper of one id have two', () async {
    final r = _Rig();
    await r.repo([_scraper('a')]);
    await r.repo([_scraper('a')], url: _b, position: 1);
    await r.choose(_id('a'), on: false);
    final view = await r.view();
    expect(view.installed.single.item.id, _id('a', of: _b));
    expect(view.installed.single.repository, view.repositories!.last.token);
  });

  test('no text of it holds an address', () async {
    final r = _Rig();
    await r.repo([_scraper('a')]);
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

  // As SkyStream's: a weak TV takes 10 to 20 times as long as this Mac. The
  // database is a file's, on its own isolate as the app's is. The best of a few
  // runs counts, for the first one compiles them.
  test('1,200 scrapers of one list and 1,200 of 40 leave the isolate free, '
      'and so does a switch after them', () async {
    const most = Duration(milliseconds: 4);
    final folder = Directory.systemTemp.createTempSync('nuvio_shelf_test_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final db = AppDatabase.open(File('${folder.path}/shelf.db'));
    addTearDown(db.close);
    final r = _Rig(db: db);
    List<Object?> some(int count) => [
      for (var i = 0; i < count; i++)
        _scraper(
          'scraper-number-$i',
          more: {'description': 'What $i does, in some words. ' * 5},
        ),
    ];
    await r.repo(some(1200));
    for (var i = 0; i < 40; i++) {
      await r.repo(
        some(30),
        url: 'https://r$i.test/manifest.json',
        position: i + 1,
      );
    }
    await r.check([...some(1200), _scraper('fresh')]);
    late ShelfView view;
    final open = await lowestMaxHold(() async {
      r.shelf = r.newShelf();
      view = await r.view();
    }, enough: most);
    expect(view.installed, hasLength(2401));
    expect(_new(view), ['fresh']);
    expect(open, lessThan(most));

    var on = true;
    final again = await lowestMaxHold(() async {
      await r.choose(_id('scraper-number-7'), on: on = !on);
      view = await r.view(last: view);
    }, enough: most);
    expect(view.installed, hasLength(on ? 2401 : 2400));
    expect(r.shelf.debugListsRead, 41);
    expect(again, lessThan(most));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
