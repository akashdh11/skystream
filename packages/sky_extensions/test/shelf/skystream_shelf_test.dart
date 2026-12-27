// SkyStream's shelf over real stores (plan 6C-4): its steps, what it decodes
// and what it never decodes twice, and what becomes of a repository that goes
// or changes while its list is read.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/shelf/shelf_list.dart' show kShelfMaxItems;
import 'package:sky_test/sky_test.dart' show lowestMaxHold;

import '../catalog/catalog_rig.dart';

const _sky = ExtensionSystem.skystream;
const _a = 'https://a.test/k3y7q2m9x/repo.json';
const _b = 'https://b.test/repo.json';
const _c = 'https://c.test/all.json';

ExtensionId _id(String name) => ExtensionId(_sky, name);

Map<String, Object?> _entry(
  String id,
  int version, [
  Map<String, Object?>? m,
]) => {'packageName': id, 'name': id.toUpperCase(), 'version': version, ...?m};

String _listing(
  String name,
  List<Object?> entries, {
  Map<String, Object?> manifest = const {},
}) => jsonEncode({
  'manifest': {
    'name': name,
    'id': 'id.$name',
    'pluginLists': ['https://lists.test/$name.json'],
    ...manifest,
  },
  'lists': [
    {'url': 'https://lists.test/$name.json', 'plugins': entries},
  ],
});

/// The stores, and a shelf over them whose reads of one list a test can hold.
final class _Rig {
  _Rig({AppDatabase? db}) : stores = catalogRig(db: db);

  final CatalogRig stores;
  var _minute = 0;

  /// Runs before the text of a list is read, with its address.
  Future<void> Function(String url)? beforeList;

  late final SkyStreamShelf shelf = SkyStreamShelf(
    repositories: () => _HeldRepositories(stores.db, this),
    plugins: () => stores.plugins,
    failures: () => stores.failures,
  );

  DateTime tick() => DateTime.utc(2026, 1, 1, 0, ++_minute);

  Future<void> repo(
    String url, {
    int position = 0,
    String kind = ExtensionRepository.repositoryKind,
    String state = ExtensionRepository.activeState,
    bool enabled = true,
    String? listing,
    String? name,
  }) async {
    await stores.repositories.upsert(
      ExtensionRepository(
        system: _sky,
        url: url,
        kind: kind,
        state: state,
        addedAt: DateTime.utc(2025),
        position: position,
        enabled: enabled,
      ),
    );
    if (listing != null) await store(url, listing, name: name);
  }

  Future<void> store(String url, String listing, {String? name}) {
    final at = tick();
    return stores.repositories.recordCheck(
      _sky,
      url,
      at: at,
      updatedAt: at,
      listingJson: listing,
      name: name,
    );
  }

  Future<void> install(
    String name, {
    String version = '1',
    String? from,
    String? title,
    String? details,
  }) => stores.plugins.setInstalled(
    _id(name),
    version: version,
    repositoryUrl: from,
    name: title,
    detailsJson: details,
  );

  Future<List<ShelfView>> read({ShelfView? last}) =>
      shelf.read(last: last).toList();

  Future<ShelfView> view() async => (await read()).last;
}

final class _HeldRepositories extends ExtensionRepositoryStore {
  _HeldRepositories(super.db, this._rig);

  final _Rig _rig;

  @override
  Future<({ExtensionRepository row, String? listingJson})?> withListing(
    ExtensionSystem system,
    String url,
  ) async {
    final read = await super.withListing(system, url);
    await _rig.beforeList?.call(url);
    return read;
  }
}

List<String> _ids(Iterable<ShelfItem>? items) => [
  for (final item in items ?? const <ShelfItem>[]) item.id.id,
];

void main() {
  group('the steps', () {
    test('first what is installed, from the rows alone, then the rest '
        'together', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 2)]));
      await r.repo(
        _b,
        position: 1,
        listing: _listing('B', [_entry('x.two', 1)]),
      );
      await r.install('x.one', from: _a, title: 'One');

      final steps = await r.read();

      expect(steps, hasLength(2));
      expect(steps.first.repositories, isNull);
      expect(steps.first.installed.single.item.name, 'One');
      expect(steps.first.installed.single.version, '1');
      expect(steps.first.installed.single.listedNowhere, isFalse);
      expect(
        [for (final one in steps.last.repositories!) one.name],
        ['A', 'B'],
      );
      expect(steps.last.installed.single.offered, '2');
      expect(
        steps.last.installed.single.repository,
        steps.last.repositories!.first.token,
      );
    });

    test('a step takes back no row and moves none', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      await r.repo(
        _b,
        position: 1,
        listing: _listing('B', [_entry('x.two', 1)]),
      );
      // Its row's name sorts apart from the name its list gives.
      await r.install('x.one', from: _a, title: 'Zebra');
      await r.install('x.two', from: _b, title: 'Mole');
      final shown = await r.view();
      await r.store(
        _a,
        _listing('A', [_entry('x.one', 1), _entry('x.new', 1)]),
      );
      await r.stores.plugins.markSeen([_id('x.new')]);

      final steps = [shown, ...await r.read(last: shown)];

      for (final step in steps) {
        expect(
          [for (final one in step.installed) one.item.name],
          ['Mole', 'Zebra'],
        );
        expect([for (final one in step.repositories!) one.name], ['A', 'B']);
      }
      expect(_ids(steps[1].repositories!.first.items), ['x.one']);
      expect(_ids(steps.last.repositories!.first.items), ['x.new', 'x.one']);
    });

    test('a repository that came since is said to be coming, until its list is '
        'read, or when nobody has fetched it', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      final shown = await r.view();
      await r.repo(
        _b,
        position: 1,
        listing: _listing('B', [_entry('x.two', 1)]),
      );
      await r.repo(_c, position: 2);

      final steps = await r.read(last: shown);

      List<(bool, bool)> said(ShelfView step) => [
        for (final one in step.repositories!) (one.isComing, one.isRead),
      ];
      expect(steps, hasLength(2));
      expect(said(steps.first), [(false, true), (true, false), (false, false)]);
      expect(said(steps.last), [(false, true), (false, true), (false, false)]);
      expect(said((await _Rig(db: r.stores.db).read(last: steps.last)).first), [
        (false, true),
        (false, true),
        (false, false),
      ], reason: 'what a view showed is there');
    });

    test('one that no repository lists is said to be so in each step, until '
        'one lists it', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      await r.repo(_b, position: 1, listing: _listing('B', const []));
      await r.install('x.gone', from: _a);
      List<bool> said(List<ShelfView> steps) => [
        for (final step in steps)
          step.installed
              .singleWhere((one) => one.item.id == _id('x.gone'))
              .listedNowhere,
      ];
      var steps = await r.read();
      expect(said(steps), [false, true], reason: 'not known at first');

      // Another repository's list changed.
      await r.store(_b, _listing('B', [_entry('x.two', 1)]));
      steps = await r.read(last: steps.last);
      expect(said(steps), [true, true]);

      // Another extension's details have to be read.
      await r.install('x.other', details: '{"name": "Other"}');
      steps = await r.read(last: steps.last);
      expect(said(steps), [true, true]);

      // A repository whose list was never read could list it.
      await r.repo(_c, position: 2);
      steps = await r.read(last: steps.last);
      expect(said(steps), [true, false], reason: 'not known until it is read');

      await r.store(_c, _listing('C', const []));
      steps = await r.read(last: steps.last);
      expect(said(steps), [false, true], reason: 'read, and it does not');

      await r.store(_c, _listing('C', [_entry('x.gone', 1)]));
      steps = await r.read(last: steps.last);
      expect(said(steps), [true, false], reason: 'one lists it');
    });

    test('one that no repository lists is said to be so no more beside a '
        'list that was never read, or is too long to be shown whole', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      await r.install('x.lost', title: 'Lost');
      final shown = await r.view();
      expect(shown.installed.single.listedNowhere, isTrue);

      await r.repo(_b, position: 1);
      final unread = (await r.read(last: shown)).last;
      expect(unread.repositories!.last.isRead, isFalse);
      expect(unread.installed.single.listedNowhere, isFalse);

      await r.store(
        _b,
        _listing('B', [
          for (var i = 0; i <= kShelfMaxItems; i++) _entry('x.p$i', 1),
        ]),
      );
      final cut = (await r.read(last: shown)).last;
      expect(cut.repositories!.last.items, hasLength(kShelfMaxItems));
      expect(cut.installed.single.listedNowhere, isFalse);
    });

    test('a shelf made anew keeps what the page shows', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      final shown = await r.view();
      final anew = SkyStreamShelf(
        repositories: () => r.stores.repositories,
        plugins: () => r.stores.plugins,
        failures: () => r.stores.failures,
      );

      final first = await anew.read(last: shown).first;

      expect(first.repositories!.single.name, 'A');
      expect(_ids(first.repositories!.single.items), ['x.one']);
    });
  });

  group('what is decoded', () {
    test('nothing again after an install, a switch, a seen mark or a '
        'failure', () async {
      final r = _Rig();
      await r.repo(
        _a,
        listing: _listing('A', [_entry('x.one', 1), _entry('x.two', 1)]),
      );
      await r.repo(
        _b,
        position: 1,
        listing: _listing('B', [_entry('x.six', 1)]),
      );
      await r.view();
      expect(r.shelf.debugListsRead, 2);

      await r.install('x.one', from: _a);
      expect((await r.read()).single.installed, hasLength(1));
      await r.stores.plugins.setEnabled(_id('x.one'), false);
      expect((await r.read()).single.installed.single.enabled, isFalse);
      await r.stores.plugins.markSeen([_id('x.two')]);
      final seen = (await r.read()).single.repositories!;
      expect(seen.first.items!.any((item) => item.isNew), isFalse);
      expect(seen.last.items!.single.isNew, isTrue);
      // On again: one that is off is never loaded, and keeps no such failure.
      await r.stores.plugins.setEnabled(_id('x.one'), true);
      expect((await r.read()).single.installed.single.enabled, isTrue);
      await r.stores.failures.record(_id('x.one'), 'load', 'it threw');
      expect((await r.read()).single.installed.single.failure!.kind, 'load');

      expect(r.shelf.debugListsRead, 2);
      expect(r.shelf.debugDetailsRead, 0);
    });

    test('a list without a date of its own once for each check', () async {
      final r = _Rig();
      await r.repo(_a);
      Future<void> check([String? listing]) => r.stores.repositories
          .recordCheck(_sky, _a, at: r.tick(), listingJson: listing);
      await check(_listing('A', [_entry('x.one', 1)]));
      expect(_ids((await r.view()).repositories!.single.items), ['x.one']);
      expect(r.shelf.debugListsRead, 1);

      await r.install('x.one', from: _a);
      await r.stores.plugins.setEnabled(_id('x.one'), false);
      expect(await r.read(), hasLength(1));
      expect(r.shelf.debugListsRead, 1);

      await check(_listing('A', [_entry('x.two', 1)]));
      expect(_ids((await r.view()).repositories!.single.items), ['x.two']);
      expect(r.shelf.debugListsRead, 2);
    });

    test(
      'a repository that was never read is asked for its list once',
      () async {
        final r = _Rig();
        await r.repo(_a);
        var asked = 0;
        r.beforeList = (_) async => asked++;
        await r.view();
        expect(asked, 1);
        await r.install('x.one', from: _a);
        await r.view();
        expect(asked, 1);
      },
    );

    test('one list when one changed', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      await r.repo(
        _b,
        position: 1,
        listing: _listing('B', [_entry('x.two', 1)]),
      );
      await r.view();

      await r.store(_b, _listing('B', [_entry('x.two', 2)]));
      final view = await r.view();

      expect(r.shelf.debugListsRead, 3);
      expect(view.repositories!.last.items!.single.version, '2');
    });

    test('none by a check that found nothing new, or failed', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      await r.view();

      await r.stores.repositories.recordCheck(_sky, _a, at: r.tick());
      expect((await r.view()).repositories!.single.fault, isNull);
      await r.stores.repositories.recordCheck(
        _sky,
        _a,
        at: r.tick(),
        error: 'unreachable: [timeout a.test] no answer',
      );
      final failed = (await r.view()).repositories!.single;

      expect(failed.fault!.code, CatalogFaultCode.timeout);
      expect(_ids(failed.items), ['x.one'], reason: 'it keeps its last list');
      expect(r.shelf.debugListsRead, 1);
    });

    test(
      'two readings at once read each list once, one after another',
      () async {
        final r = _Rig();
        await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
        await r.repo(
          _b,
          position: 1,
          listing: _listing('B', [_entry('x.two', 1)]),
        );
        var out = 0;
        var most = 0;
        r.beforeList = (_) async {
          most = ++out > most ? out : most;
          await pumpEventQueue();
          out--;
        };

        final views = await Future.wait([r.view(), r.view()]);

        expect(r.shelf.debugListsRead, 2);
        expect(most, 1);
        for (final view in views) {
          expect(view.repositories!.every((one) => one.items != null), isTrue);
        }
      },
    );
  });

  group('never read, empty and failed', () {
    test('are three things', () async {
      final r = _Rig();
      await r.repo(_a);
      await r.repo(_b, position: 1, listing: _listing('B', const []));
      await r.repo(_c, position: 2);
      await r.stores.repositories.recordCheck(
        _sky,
        _c,
        at: r.tick(),
        error: 'unreachable: [noHost c.test] no such host',
      );

      final [never, empty, failed] = (await r.view()).repositories!;

      expect((never.items, never.fault), (null, null));
      expect(empty.items, isEmpty);
      expect(empty.fault, isNull);
      expect(failed.items, isNull);
      expect(failed.fault!.code, CatalogFaultCode.noHost);
    });

    test('ten repositories as the import leaves them: their hosts, and no '
        'word of an extension being listed nowhere', () async {
      final r = _Rig();
      for (var i = 0; i < 10; i++) {
        await r.repo('https://r$i.test/repo.json', position: i);
      }
      await r.install('x.one', from: 'https://r1.test/repo.json');

      final view = await r.view();

      expect(
        [for (final one in view.repositories!) one.host],
        [for (var i = 0; i < 10; i++) 'r$i.test'],
      );
      expect(view.repositories!.every((one) => !one.isRead), isTrue);
      expect(view.installed.single.repository, isNull);
      expect(view.installed.single.listedNowhere, isFalse);
      expect(r.shelf.debugListsRead, 0);

      // Nine of ten are read: still not known.
      for (var i = 0; i < 9; i++) {
        await r.store('https://r$i.test/repo.json', _listing('R$i', const []));
      }
      expect((await r.view()).installed.single.listedNowhere, isFalse);
      await r.store('https://r9.test/repo.json', _listing('R9', const []));
      expect((await r.view()).installed.single.listedNowhere, isTrue);
    });
  });

  group('an installed extension', () {
    test('no repository lists says what its details say, and what its row '
        'says when they can not be read', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.other', 1)]));
      await r.install(
        'x.gone',
        title: 'Gone',
        details: jsonEncode({
          'name': 'Another name',
          'description': 'What it was',
          'authors': ['Ann'],
        }),
      );
      await r.install('x.torn', title: 'Torn', details: '{"name": ');

      final steps = await r.read();
      expect(steps.first.installed, hasLength(2), reason: 'the rows alone');
      expect(steps.first.repositories, isNull);
      final [gone, torn] = steps.last.installed;

      expect((gone.item.name, gone.item.description), ('Gone', 'What it was'));
      expect(gone.item.authors, ['Ann']);
      expect((torn.item.name, torn.item.description), ('Torn', null));
      expect([gone.listedNowhere, torn.listedNowhere], [true, true]);
      expect(await r.read(last: steps.last), hasLength(1));
      expect(r.shelf.debugDetailsRead, 1);
    });

    test('is offered a version by its own repository alone', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 9)]));
      await r.repo(
        _b,
        position: 1,
        listing: _listing('B', [_entry('x.one', 1)]),
      );
      await r.install('x.one', from: 'https://B.test:443/repo.json/');

      var one = (await r.view()).installed.single;
      expect(one.offered, isNull);
      expect((one.repository, one.fromOwn), (shelfTokenOf(_b), true));

      await r.store(_b, _listing('B', [_entry('x.one', 2)]));
      one = (await r.view()).installed.single;
      expect(one.offered, '2');

      // Its own lists it no more: another does, and offers nothing.
      await r.store(_b, _listing('B', const []));
      one = (await r.view()).installed.single;
      expect((one.repository, one.offered), (shelfTokenOf(_a), null));
      expect(one.fromOwn, isFalse);
      expect(one.listedNowhere, isFalse);
    });

    test('shows its newest failure', () async {
      final r = _Rig();
      var now = DateTime.utc(2026);
      final failures = ExtensionFailureStore(r.stores.db, clock: () => now);
      await r.install('x.one');
      await failures.record(_id('x.one'), 'update', 'unreachable: [timeout] a');
      now = DateTime.utc(2026, 2);
      await failures.record(_id('x.one'), 'load', 'it threw');

      expect((await r.view()).installed.single.failure!.kind, 'load');

      now = DateTime.utc(2026, 3);
      await failures.record(_id('x.one'), 'update', 'unreachable: [timeout] a');
      final failure = (await r.view()).installed.single.failure!;
      expect((failure.kind, failure.attempts), ('update', 2));
      expect(failure.fault.code, CatalogFaultCode.timeout);
      expect(failure.words, isNull);
    });

    test('says why it does not load: in its own words where it has any, on '
        'one line and cut', () async {
      final r = _Rig();
      await r.install('x.one');
      Future<ShelfFailure> after(String stored) async {
        await r.stores.failures.record(_id('x.one'), 'load', stored);
        return (await r.view()).installed.single.failure!;
      }

      final threw = await after(
        storedLoadFailure(
          ExtensionFailed(_id('x.one'), 'no search\n\u202Ehere ${'x' * 500}'),
        ),
      );
      expect(threw.fault.code, CatalogFaultCode.loadFailed);
      expect(threw.words, startsWith('no search here xxx'));
      expect(threw.words, hasLength(failureWordsLength));

      // A row of v2's import is all words, and one of ours has none to show.
      final old = await after('it threw');
      expect(
        (old.fault.code, old.words),
        (CatalogFaultCode.loadFailed, 'it threw'),
      );
      final hung = await after(
        storedLoadFault(CatalogFaultCode.hung, 'it wedged its worker'),
      );
      expect((hung.fault.code, hung.words), (CatalogFaultCode.hung, null));
    });
  });

  test('a repository says which collection lists it', () async {
    final r = _Rig();
    await r.repo(_a, listing: _listing('A', const []));
    await r.repo(
      _c,
      position: 1,
      kind: ExtensionRepository.collectionKind,
      listing: jsonEncode({
        'manifest': {
          'name': 'All of them',
          'id': 'all',
          'repos': ['https://A.test/k3y7q2m9x/repo.json/', _b],
        },
        'lists': const <Object?>[],
      }),
    );

    final [a, c] = (await r.view()).repositories!;

    expect((a.from, a.follows), ('All of them', null));
    expect((c.from, c.items, c.follows), (null, null, 2));
  });

  group('while a list is read', () {
    test('its repository is removed: its answer is dropped', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      await r.repo(
        _b,
        position: 1,
        listing: _listing('B', [_entry('x.two', 1)]),
      );
      r.beforeList = (url) async {
        if (url == _a) {
          await r.stores.repositories.setState(
            _sky,
            _a,
            ExtensionRepository.removedState,
          );
        }
      };

      final view = await r.view();

      expect([for (final one in view.repositories!) one.name], ['B']);
    });

    test('its repository is switched off: its answer is dropped', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
      r.beforeList = (_) => r.stores.repositories.setEnabled(_sky, _a, false);

      final one = (await r.view()).repositories!.single;

      expect((one.enabled, one.items), (false, null));
    });

    test('it changes: the new one is read, and the old never shown', () async {
      final r = _Rig();
      await r.repo(_a, listing: _listing('A', [_entry('x.old', 1)]));
      var changed = false;
      r.beforeList = (_) async {
        if (changed) return;
        changed = true;
        await r.store(_a, _listing('A', [_entry('x.new', 1)]));
      };

      final steps = await r.read();

      expect(steps, hasLength(2));
      expect(_ids(steps.last.repositories!.single.items), ['x.new']);
    });

    test('whoever asked wants no more: the stream ends without its last step, '
        'and the next reading goes on from there', () async {
      final r = _Rig();
      for (var i = 0; i < 3; i++) {
        await r.repo(
          'https://r$i.test/repo.json',
          position: i,
          listing: _listing('R$i', const []),
        );
      }

      final steps = await r.shelf
          .read(goesOn: () async => r.shelf.debugListsRead < 1)
          .toList();

      expect(steps.single.repositories, isNull);
      expect(r.shelf.debugListsRead, 1);
      expect((await r.view()).repositories, hasLength(3));
      expect(r.shelf.debugListsRead, 3);
    });

    test('its listener goes: nothing more is read', () async {
      final r = _Rig();
      for (var i = 0; i < 5; i++) {
        await r.repo(
          'https://r$i.test/repo.json',
          position: i,
          listing: _listing('R$i', const []),
        );
      }
      final reached = Completer<void>();
      final go = Completer<void>();
      r.beforeList = (_) async {
        if (!reached.isCompleted) reached.complete();
        await go.future;
      };
      final listener = r.shelf.read().listen((_) {});
      await reached.future;

      final gone = listener.cancel();
      go.complete();
      await gone;
      await pumpEventQueue(times: 200);

      expect(r.shelf.debugListsRead, 0);
      // And whoever comes next is not kept waiting by it.
      r.beforeList = null;
      expect((await r.view()).repositories, hasLength(5));
    });
  });

  // A weak TV takes 10 to 20 times as long as this Mac, and a frame has 16 ms:
  // here no turn may be much longer than a millisecond, whatever is installed.
  // The probe itself looks once a millisecond, so that is the least it sees of
  // an isolate that is busy. On a slower machine it may take twice as long as
  // it does there with one extension installed.
  //
  // The database is a file's, on its own isolate as the app's is: in memory it
  // would run on this one.
  for (final count in [300, 1200]) {
    test('$count installed, 40 lists and one of 4 MiB leave the isolate free, '
        'and so does an install after them', () async {
      final folder = Directory.systemTemp.createTempSync('sky_shelf_test_');
      addTearDown(() => folder.deleteSync(recursive: true));
      final db = AppDatabase.open(File('${folder.path}/shelf.db'));
      addTearDown(db.close);
      final r = _Rig(db: db);
      String url(int i) => 'https://r$i.test/repo.json';
      Map<String, Object?> entry(String id) => _entry(id, 2, {
        'description':
            'What $id does, in the words of the one who made it. ' * 3,
        'authors': ['Someone', 'Someone else'],
        'languages': ['en', 'hi'],
      });
      for (var i = 0; i < 40; i++) {
        await r.repo(
          url(i),
          position: i,
          listing: _listing('R$i', [
            for (var p = 0; p < 31; p++) entry('x.r$i.p$p'),
          ]),
        );
      }
      final each = jsonEncode(entry('x.large.p00000')).length + 1;
      final large = _listing('Large', [
        for (var i = 0; i < 4 * 1024 * 1024 ~/ each; i++)
          entry('x.large.p${'$i'.padLeft(5, '0')}'),
      ]);
      expect(large.length, greaterThan(4 * 1024 * 1024 - each));
      await r.repo(_a, position: 40, listing: large);
      Future<void> install(int i) => r.install(
        'x.r${i % 40}.p${i ~/ 40}',
        from: url(i % 40),
        title: 'The name of $i',
      );

      /// The longest hold of the isolate in the best of a few runs of [work],
      /// the first of which compile it.
      Future<Duration> hold(Future<void> Function() work) async {
        final holds = [
          for (var run = 0; run < 6; run++)
            await lowestMaxHold(work, attempts: 1),
        ]..sort();
        return holds.first;
      }

      late SkyStreamShelf shelf;
      late ShelfView view;
      Future<void> openIt() async {
        // A new one each time, which has read nothing yet.
        shelf = SkyStreamShelf(
          repositories: () => r.stores.repositories,
          plugins: () => r.stores.plugins,
          failures: () => r.stores.failures,
        );
        view = await shelf.read().last;
      }

      var installed = 0;
      Future<void> installOne() async {
        await install(installed++);
        view = await shelf.read(last: view).last;
      }

      Duration most(Duration here, Duration alone) =>
          alone * 2 > here ? alone * 2 : here;

      await install(installed++);
      final openAlone = await hold(openIt);
      final installAlone = await hold(installOne);
      while (installed < count) {
        await install(installed++);
      }

      final open = await hold(openIt);
      expect(shelf.debugListsRead, 41);
      expect(view.repositories, hasLength(41));
      expect(view.repositories!.last.items!.length, greaterThan(8000));
      expect(view.installed, hasLength(count));
      expect(view.installed.every((one) => one.offered == '2'), isTrue);
      expect(open, lessThan(most(const Duration(milliseconds: 4), openAlone)));

      final again = await hold(installOne);
      expect(shelf.debugListsRead, 41);
      expect(view.installed, hasLength(count + 6));
      expect(
        again,
        lessThan(most(const Duration(milliseconds: 2), installAlone)),
      );
    }, timeout: const Timeout(Duration(minutes: 3)));
  }

  test('no text of it holds an address', () async {
    final r = _Rig();
    await r.repo(_a, listing: _listing('A', [_entry('x.one', 1)]));
    await r.install('x.one', from: _a);
    final view = await r.view();
    final repository = view.repositories!.single;

    expect(repository.token, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(repository.host, 'a.test');
    for (final text in [
      '$view',
      '$repository',
      '${repository.items!.single}',
      '${view.installed.single}',
    ]) {
      expect(text, isNot(contains('a.test')));
      expect(text, isNot(contains('k3y7q2m9x')));
    }
  });
}
