import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
// The row builder, to seed rows faster than the store writes them.
import 'package:sky_data/src/stores/history_store.dart' show historyTitleRow;
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;

import '../support/open_file.dart';
import '../support/rows_text.dart';

// An add-on's address can hold a person's key, and so do these, made up as they
// are: no matcher gets one, or an entry with one, since its text would show it.
// Ask with a bool and name the place.
const _key = 'made-up-key-one';
const _otherKey = 'made-up-key-two';
const _one = 'https://one.test/$_key/manifest.json';
const _two = 'https://one.test/$_otherKey/manifest.json';

/// [_one] in the forms an older version may have stored.
const _oldForms = [
  'stremio://one.test/$_key/manifest.json',
  'one.test/$_key/',
  ' https://one.test/$_key/manifest.json#top ',
];

HistoryEntry _title(String id, {String? address, int at = 0, int pos = 1}) =>
    HistoryEntry(
      titleUrl: id,
      title: 'Title $id',
      posterUrl: 'https://img.test/$id.jpg',
      contentType: 'movie',
      source: 'stremio',
      addonUrl: address,
      addonType: 'channel',
      positionMs: pos,
      durationMs: 100,
      updatedAtMs: at,
    );

void main() {
  late AppDatabase db;
  late HistoryStore store;
  setUp(() async {
    db = AppDatabase.memory();
    store = HistoryStore(db);
    await store.warm();
  });
  tearDown(() => db.close());

  /// The titles whose row holds exactly [address], finished ones too.
  Future<Set<String>> titlesAt(String? address) async => {
    for (final (:entry, isFinished: _)
        in await store.watchAll(limit: 5000).first)
      if (entry.addonUrl == address) entry.titleUrl,
  };

  Future<List<String>> order() async => [
    for (final (:entry, isFinished: _)
        in await store.watchAll(limit: 5000).first)
      entry.titleUrl,
  ];

  Future<void> expectNowhere(String key, {String? reason}) async =>
      expect(await columnsHolding(db, key), isEmpty, reason: reason);

  /// Three titles of [_one], a finished one of it, one of [_two] and one of no
  /// add-on.
  Future<void> seed() async {
    await store.saveProgress(_title('a', address: _one, at: 10));
    await store.saveProgress(_title('b', address: _oldForms[0], at: 60));
    await store.saveProgress(_title('c', address: _oldForms[1], at: 30));
    await store.saveProgress(_title('done', address: _oldForms[2], at: 40));
    await store.finish('done', atMs: 41);
    await store.saveProgress(_title('other', address: _two, at: 50));
    await store.saveProgress(_title('none', at: 20));
  }

  group('an address that is forgotten', () {
    test(
      'is in no row any more, in whatever form it was stored and in finished '
      'titles too, and nothing else changes',
      () async {
        await seed();
        final before = await order();
        final rows = await store.readdress(_one, null);
        await expectNowhere(_key);
        expect(rows.count, 4);
        expect(await titlesAt(_two), {'other'});
        expect(await titlesAt(null), {'a', 'b', 'c', 'done', 'none'});
        expect(await order(), before, reason: 'the order of the list');
        expect(
          await store.title('b') == _title('b', at: 60),
          isTrue,
          reason: 'the rest of the row',
        );
        expect(
          [
            for (final (:entry, :isFinished)
                in await store.watchAll(limit: 9).first)
              if (isFinished) entry.titleUrl,
          ],
          ['done'],
        );
      },
    );

    test(
      'is gone from the synchronous view as well, whose order stays',
      () async {
        await seed();
        final before = [for (final t in store.peekNewestFirst()) t.titleUrl];
        await store.readdress(_one, null);
        expect(store.peekTitle('a')?.addonUrl == null, isTrue, reason: 'a');
        expect(store.peekTitle('a')?.addonType, 'channel');
        expect(store.peekTitle('done') == null, isTrue, reason: 'finished');
        expect(
          store.peekNewestFirst().any(
            (t) => t.addonUrl?.contains(_key) ?? false,
          ),
          isFalse,
          reason: 'the list',
        );
        expect([for (final t in store.peekNewestFirst()) t.titleUrl], before);
      },
    );

    test('is found in whatever form it is asked for', () async {
      await seed();
      final rows = await store.readdress(_oldForms[0], null);
      await expectNowhere(_key);
      expect(rows.count, 4);
    });

    test('is taken out of a row whose save was called just before', () async {
      final save = store.saveProgress(_title('late', address: _one));
      final rows = await store.readdress(_one, null);
      await save;
      await expectNowhere(_key);
      expect(rows.count, 1);
    });

    test(
      'a second time finds nothing, and the first answer still puts it back',
      () async {
        await seed();
        final rows = await store.readdress(_one, null);
        final once = await rowsText(db, 'history_entries');
        expect((await store.readdress(_one, null)).count, 0);
        expect(await rowsText(db, 'history_entries') == once, isTrue);
        await store.restore(rows, _one);
        expect(await titlesAt(_one), {'a', 'b', 'c', 'done'});
      },
    );

    test('that is blank is none: rows with a blank one stay', () async {
      await store.saveProgress(_title('blank', address: ''));
      await seed();
      final before = await rowsText(db, 'history_entries');
      for (final blank in ['', '  ']) {
        expect((await store.readdress(blank, null)).count, 0);
        expect((await store.readdress(blank, _two)).count, 0);
      }
      expect(await rowsText(db, 'history_entries') == before, isTrue);
      expect(store.addressNow(''), '');
    });

    test('stopped in the middle is in every row it was in, and can be '
        'forgotten after that', () async {
      await db.batch((b) {
        b.insertAll(db.historyEntries, [
          for (var i = 1000; i < 1600; i++)
            historyTitleRow(_title('t$i', address: _one, at: i)),
        ]);
      });
      store = HistoryStore(db);
      await store.warm();
      final before = await rowsText(db, 'history_entries');
      await db.customStatement(
        'CREATE TRIGGER refuse BEFORE UPDATE ON history_entries '
        "WHEN old.title_url = 't1599' "
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
      for (final to in [null, _two]) {
        Object? error;
        try {
          await store.readdress(_one, to);
        } on Object catch (e) {
          error = e;
        }
        expect(error is DataStoreException, isTrue, reason: 'it says so');
        expect('$error'.contains('made-up'), isFalse, reason: 'its text');
        expect(
          await rowsText(db, 'history_entries') == before,
          isTrue,
          reason: 'the table',
        );
        expect(
          store.peekNewestFirst().every((t) => t.addonUrl == _one),
          isTrue,
          reason: 'the view',
        );
        expect(
          store.addressNow(_one) == _one,
          isTrue,
          reason: 'its add-on is still there, so it may be written',
        );
      }
      await db.customStatement('DROP TRIGGER refuse');
      expect((await store.readdress(_one, null)).count, 600);
      await expectNowhere(_key);
    });
  });

  test('an address that another takes the place of is the new one in every row '
      'it was in, a second time too', () async {
    await seed();
    final before = await order();
    // As a person pastes it: what is written is the stored form.
    final rows = await store.readdress(
      _one,
      'stremio://one.test/$_otherKey/manifest.json',
    );
    await expectNowhere(_key);
    expect(rows.count, 4);
    expect(await titlesAt(_two), {'a', 'b', 'c', 'done', 'other'});
    expect(await order(), before);
    expect((await store.readdress(_one, _two)).count, 0);
    expect(await titlesAt(_two), {'a', 'b', 'c', 'done', 'other'});
  });

  test('an address that takes its own place changes nothing', () async {
    await seed();
    final before = await rowsText(db, 'history_entries');
    expect((await store.readdress(_one, _oldForms[0])).count, 0);
    expect(await rowsText(db, 'history_entries') == before, isTrue);
    expect(store.addressNow(_one) == _one, isTrue);
  });

  group('an address that comes back', () {
    test('is in the rows it was in, and in no other', () async {
      await seed();
      final rows = await store.readdress(_one, null);
      await store.saveProgress(_title('new', at: 70));
      await store.restore(rows, _oldForms[0]);
      expect(await titlesAt(_one), {'a', 'b', 'c', 'done'});
      expect(await titlesAt(null), {'none', 'new'});
      expect(await titlesAt(_two), {'other'});
      expect(
        store.peekTitle('a')?.addonUrl == _one,
        isTrue,
        reason: 'the view',
      );
      final once = await rowsText(db, 'history_entries');
      await store.restore(rows, _one);
      expect(await rowsText(db, 'history_entries') == once, isTrue);
    });

    test('is not in a row that is gone, nor in one that another add-on has '
        'by now', () async {
      await seed();
      final rows = await store.readdress(_one, null);
      await store.remove('a');
      await store.saveProgress(_title('b', address: _two, at: 80));
      await store.restore(rows, _one);
      expect(await titlesAt(_one), {'c', 'done'});
      expect(await titlesAt(_two), {'b', 'other'});
      expect(await order(), isNot(contains('a')));
    });

    test('takes the place of the one that had taken its own', () async {
      await seed();
      final rows = await store.readdress(_one, _two);
      await store.restore(rows, _one);
      expect(await titlesAt(_one), {'a', 'b', 'c', 'done'});
      expect(await titlesAt(_two), {'other'}, reason: 'it had it before');
    });

    test(
      'stopped in the middle is in none, and can come back after that',
      () async {
        await db.batch((b) {
          b.insertAll(db.historyEntries, [
            for (var i = 1000; i < 1600; i++)
              historyTitleRow(_title('t$i', address: _one, at: i)),
          ]);
        });
        store = HistoryStore(db);
        await store.warm();
        final rows = await store.readdress(_one, null);
        await db.customStatement(
          'CREATE TRIGGER refuse BEFORE UPDATE ON history_entries '
          "WHEN old.title_url = 't1599' "
          "BEGIN SELECT RAISE(ABORT, 'refused'); END",
        );
        await expectLater(
          store.restore(rows, _one),
          throwsA(isA<DataStoreException>()),
        );
        await expectNowhere(_key);
        expect(
          store.peekNewestFirst().every((t) => t.addonUrl == null),
          isTrue,
          reason: 'the view',
        );
        await db.customStatement('DROP TRIGGER refuse');
        await store.restore(rows, _one);
        expect(await titlesAt(_one), hasLength(600));
      },
    );
  });

  test('says what a page that still holds an address may write', () async {
    const three = 'https://one.test/made-up-key-three/manifest.json';
    bool gives(String? address, String? now) =>
        store.addressNow(address) == now;
    expect(gives(null, null), isTrue, reason: 'none');
    expect(gives(_oldForms[0], _oldForms[0]), isTrue, reason: 'not asked');

    final replaced = store.readdress(_one, _two);
    expect(gives(_one, _two), isTrue, reason: 'from the call on');
    await replaced;
    expect(gives(_oldForms[1], _two), isTrue, reason: 'in an older form');
    expect(gives(_two, _two), isTrue, reason: 'the new one');

    await store.readdress(_two, three);
    expect(gives(_one, three), isTrue, reason: 'replaced twice');
    await store.readdress(three, null);
    expect(gives(_one, null), isTrue, reason: 'then forgotten');
    expect(gives(three, null), isTrue, reason: 'the last one');

    // Added by its address, and not by "Add again".
    await store.restore(ReaddressedHistory.none, _oldForms[0]);
    expect(gives(_one, _one), isTrue, reason: 'it is back');
    expect(gives(_two, null), isTrue, reason: 'the others are not');

    await store.readdress(_one, _two);
    await store.readdress(_two, _one);
    expect(gives(_one, _one), isTrue, reason: 'there and back');
    expect(gives(_two, _one), isTrue, reason: 'there and back, the other');
  });

  test('neither its answer nor an entry shows an address as text', () async {
    await seed();
    final rows = await store.readdress(_one, _two);
    expect('$rows'.contains('made-up'), isFalse, reason: 'the answer');
    const link = 'https://cdn.test/$_key/film.mkv';
    const title = HistoryEntry(
      titleUrl: 'a',
      title: 'Title a',
      posterUrl: '',
      contentType: 'series',
      addonUrl: _one,
      positionMs: 1,
      durationMs: 2,
      lastStreamUrl: link,
      updatedAtMs: 3,
    );
    expect('$title'.contains('made-up'), isFalse, reason: 'a title');
    const episode = EpisodeProgressEntry(
      episodeUrl: 'a:1:1',
      titleUrl: 'a',
      lastStreamUrl: link,
      positionMs: 1,
      durationMs: 2,
      updatedAtMs: 3,
    );
    expect('$episode'.contains('made-up'), isFalse, reason: 'an episode');
  });

  test('a history of 1,000 titles keeps the isolate responsive', () async {
    final file = openFile('readdress.db');
    final big = HistoryStore(file);
    await file.batch((b) {
      b.insertAll(file.historyEntries, [
        for (var i = 0; i < 1000; i++)
          historyTitleRow(_title('t$i', address: _one, at: i)),
      ]);
    });
    await big.warm();
    var changed = 0;
    final hold = await lowestMaxHold(() async {
      final rows = await big.readdress(_one, null);
      changed = rows.count;
      await big.restore(rows, _one);
    });
    expect(changed, 1000);
    expect(hold, lessThan(kFrameBudget));
  });
}
