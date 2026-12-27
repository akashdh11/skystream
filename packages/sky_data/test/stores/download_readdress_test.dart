import 'dart:async';
import 'dart:isolate';

import 'package:drift/drift.dart' show ApplyInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
// The row builders, to seed rows faster than the store writes them.
import 'package:sky_data/src/stores/download_record_store.dart'
    show downloadRecordRow, downloadSnapshotRow;
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;

import '../support/open_file.dart';
import '../support/rows_text.dart';
import '../support/select_log.dart';

// An add-on's address can hold a person's key, and so do these, made up as they
// are: no matcher gets one, or a record with one. Ask with a bool and name the
// place.
const _key = 'made-up-key-one';
const _otherKey = 'made-up-key-two';
const _one = 'https://one.test/$_key/manifest.json';
const _two = 'https://one.test/$_otherKey/manifest.json';
const _oldForm = 'stremio://one.test/$_key/';

/// A film's or, with [episodes], a series' item, listed by the add-on at
/// [addon] and with links of the one at [stream].
MultimediaItem _item(
  String id, {
  String? addon,
  String? stream,
  int episodes = 0,
}) => MultimediaItem(
  title: 'Title $id',
  url: id,
  posterUrl: 'https://img.test/$id.jpg',
  contentType: episodes == 0
      ? MultimediaContentType.movie
      : MultimediaContentType.series,
  syncData: const {'imdb': 'tt1'},
  source: 'stremio',
  addonUrl: addon,
  streamAddonUrl: stream,
  addonType: 'channel',
  episodes: episodes == 0
      ? null
      : [
          for (var e = 1; e <= episodes; e++)
            Episode(name: 'E$e', url: '$id:1:$e', season: 1, episode: e),
        ],
);

/// A download that is paused half way, with its link.
DownloadRecord _record(
  String taskId,
  MultimediaItem item, {
  Episode? episode,
  int at = 0,
}) => DownloadRecord.of(
  taskId: taskId,
  item: item,
  episode: episode,
  createdAtMs: at,
  phase: DownloadPhase.paused,
  totalBytes: 100,
  receivedBytes: 40,
  link: DownloadLink({'url': 'https://cdn.test/$taskId'}),
);

void main() {
  late AppDatabase db;
  late DownloadRecordStore store;
  setUp(() {
    db = AppDatabase.memory();
    store = DownloadRecordStore(db);
  });
  tearDown(() => db.close());

  /// Each download's two addresses, by the names given to them here: none is
  /// in a failure's text.
  Future<Map<String, String>> addresses([DownloadRecordStore? from]) async {
    String nameOf(String? address) => switch (address) {
      null => '-',
      _one => 'one',
      _two => 'two',
      _ when address.contains(_key) => 'an old form of one',
      _ => 'something else',
    };
    return {
      for (final record in await (from ?? store).all())
        record.taskId:
            '${nameOf(record.title.addonUrl)} '
            '${nameOf(record.title.streamAddonUrl)}',
    };
  }

  Future<int> snapshots() async =>
      (await db.customSelect('SELECT 1 FROM download_titles').get()).length;

  Future<String> rows() async =>
      '${await rowsText(db, 'download_titles')}\n'
      '${await rowsText(db, 'download_records')}';

  Future<void> expectNowhere(String key) async =>
      expect(await columnsHolding(db, key), isEmpty);

  /// One download for each way the two columns can be.
  Future<void> seed() async {
    await store.save(_record('both', _item('m1', addon: _one, stream: _one)));
    await store.save(_record('listed', _item('m2', addon: _one, stream: _two)));
    await store.save(_record('links', _item('m3', addon: _two, stream: _one)));
    await store.save(_record('old', _item('m4', addon: _oldForm)));
    await store.save(_record('other', _item('m5', addon: _two, stream: _two)));
    await store.save(_record('none', _item('m6')));
  }

  group('an address that is forgotten', () {
    test('is in neither column any more, each looked at by itself', () async {
      await seed();
      final rows = await store.readdress(_one, null);
      await expectNowhere(_key);
      expect(await addresses(), {
        'both': '- -',
        'listed': '- two',
        'links': 'two -',
        'old': '- -',
        'other': 'two two',
        'none': '- -',
      });
      expect(rows.count, 4);
      expect(await snapshots(), 6);
    });

    test('leaves the rest of a download as it is: its link, how far it is, its '
        'episodes, and the time its title was kept', () async {
      final item = _item('s1', addon: _one, stream: _one, episodes: 3);
      final episode = item.episodes![1];
      await store.save(_record('d', item, episode: episode, at: 77));
      await store.readdress(_one, null);
      final now = await store.record('d');
      expect(
        now == _record('d', _item('s1', episodes: 3), episode: episode, at: 77),
        isTrue,
        reason: 'the record, as one saved without the address',
      );
      final title = await db
          .customSelect('SELECT item_hash, updated_at_ms FROM download_titles')
          .getSingle();
      expect(title.data['updated_at_ms'], 77);
      expect(
        title.data['item_hash'],
        DownloadTitle.fromItem(_item('s1', episodes: 3)).itemHash,
        reason: 'the key a save of the same title would make',
      );
      // So the next episode shares it.
      await store.save(_record('e', _item('s1', episodes: 3), at: 80));
      expect(await snapshots(), 1);
    });

    test(
      'is taken out of the title parsed before, and a list hears of it',
      () async {
        await seed();
        await store.all();
        final lists = StreamIterator(store.watchList());
        addTearDown(lists.cancel);
        await lists.moveNext();
        await store.readdress(_one, null);
        expect(await lists.moveNext(), isTrue);
        expect(
          lists.current.any((row) => row.addonUrl?.contains(_key) ?? false),
          isFalse,
          reason: 'the list',
        );
        expect(
          (await store.record('both'))?.title.addonUrl == null,
          isTrue,
          reason: 'the record',
        );
      },
    );

    test('leaves downloads that share a title sharing one', () async {
      final item = _item('s1', addon: _one, episodes: 2);
      for (final (i, episode) in item.episodes!.indexed) {
        await store.save(_record('e$i', item, episode: episode));
      }
      expect(await snapshots(), 1);
      final rows = await store.readdress(_one, null);
      await expectNowhere(_key);
      expect(rows.count, 2);
      expect(await snapshots(), 1);
      expect(await addresses(), {'e0': '- -', 'e1': '- -'});
    });

    test(
      'is gone from a download that is being removed, which stays so',
      () async {
        await seed();
        await store.markRemoving(['both']);
        await store.readdress(_one, null);
        await expectNowhere(_key);
        expect([for (final r in await store.removing()) r.taskId], ['both']);
        await store.unmark(['both']);
        expect((await addresses())['both'], '- -');
      },
    );

    test('is gone from a title that no download points at', () async {
      await seed();
      await db.customStatement(
        "DELETE FROM download_records WHERE task_id = 'both'",
      );
      await store.readdress(_one, null);
      await expectNowhere(_key);
      expect(await snapshots(), 5);
    });

    test(
      'is taken out of a download whose save was called just before',
      () async {
        final save = store.save(_record('late', _item('m1', addon: _one)));
        final rows = await store.readdress(_one, null);
        await save;
        await expectNowhere(_key);
        expect(rows.count, 1);
      },
    );

    test(
      'a second time finds nothing, and the first answer still puts it back',
      () async {
        await seed();
        final before = await addresses();
        final first = await store.readdress(_one, null);
        final once = await rows();
        expect((await store.readdress(_oldForm, null)).count, 0);
        expect(await rows() == once, isTrue);
        await store.restore(first, _one);
        expect(await addresses(), {...before, 'old': 'one -'});
      },
    );

    test('that is blank is none', () async {
      await store.save(_record('blank', _item('m0', addon: '', stream: ' ')));
      await seed();
      final before = await rows();
      expect((await store.readdress('', null)).count, 0);
      expect((await store.readdress(' ', _two)).count, 0);
      expect(await rows() == before, isTrue);
    });

    test(
      'of a title with 150 episodes has the new key made on a worker',
      () async {
        var runs = 0;
        Future<R> run<R>(FutureOr<R> Function() computation) {
          runs++;
          return Isolate.run(computation);
        }

        store = DownloadRecordStore(db, runInWorker: run);
        await store.save(
          _record('big', _item('s', addon: _one, episodes: 150)),
        );
        runs = 0;
        await store.readdress(_one, null);
        expect(runs, 1);
        expect((await store.record('big'))?.title.episodes, hasLength(150));
      },
    );
  });

  group('stopped in the middle', () {
    const stops = {
      'a title is written':
          'BEFORE INSERT ON download_titles '
          "WHEN new.title_url = 'm3'",
      'a download is pointed at it':
          'BEFORE UPDATE ON download_records '
          "WHEN old.task_id = 'links'",
      'the old title goes':
          'BEFORE DELETE ON download_titles '
          "WHEN old.title_url = 'm3'",
    };
    for (final MapEntry(key: moment, value: trigger) in stops.entries) {
      test(
        'as $moment, everything is as it was, and it can be done after that',
        () async {
          await seed();
          final before = await rows();
          final named = await addresses();
          await db.customStatement(
            'CREATE TRIGGER refuse $trigger '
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
            expect(await rows() == before, isTrue, reason: 'the tables');
            expect(await addresses(), named, reason: 'what is read');
          }
          await db.customStatement('DROP TRIGGER refuse');
          // Its add-on is still there, so it may be written.
          await store.save(_record('since', _item('m9', addon: _one)));
          expect((await addresses())['since'], 'one -');

          final changed = await store.readdress(_one, null);
          await expectNowhere(_key);
          expect(changed.count, 5);

          final forgotten = await rows();
          await db.customStatement(
            'CREATE TRIGGER refuse $trigger '
            "BEGIN SELECT RAISE(ABORT, 'refused'); END",
          );
          await expectLater(
            store.restore(changed, _one),
            throwsA(isA<DataStoreException>()),
          );
          expect(await rows() == forgotten, isTrue, reason: 'putting it back');
          await db.customStatement('DROP TRIGGER refuse');
          await store.restore(changed, _one);
          expect(await addresses(), {
            ...named,
            'old': 'one -',
            'since': 'one -',
          });
        },
      );
    }
  });

  test('an address that another takes the place of is the new one in both '
      'columns, and joins a title that has it already', () async {
    await seed();
    await store.save(_record('twin', _item('m1', addon: _two, stream: _two)));
    expect(await snapshots(), 7);
    final rows = await store.readdress(
      _one,
      'stremio://one.test/$_otherKey/manifest.json',
    );
    await expectNowhere(_key);
    expect(await addresses(), {
      'both': 'two two',
      'listed': 'two two',
      'links': 'two two',
      'old': 'two -',
      'other': 'two two',
      'none': '- -',
      'twin': 'two two',
    });
    expect(rows.count, 4);
    expect(await snapshots(), 6, reason: 'the twins share one');
    expect((await store.readdress(_one, _two)).count, 0);
  });

  group('an address that comes back', () {
    test('is in the downloads and the columns it was in, and in no other, '
        'though they share a title by now', () async {
      await store.save(_record('had', _item('m1', addon: _one)));
      await store.save(_record('had not', _item('m1')));
      expect(await snapshots(), 2);
      final rows = await store.readdress(_one, null);
      expect(await snapshots(), 1);
      await store.save(_record('new', _item('m1'), at: 5));
      await store.restore(rows, _oldForm);
      expect(await addresses(), {
        'had': 'one -',
        'had not': '- -',
        'new': '- -',
      });
      expect(await snapshots(), 2);
      await store.restore(rows, _one);
      expect(await addresses(), {
        'had': 'one -',
        'had not': '- -',
        'new': '- -',
      });
    });

    test('is not in a download that is gone, nor where another add-on is by '
        'now', () async {
      await seed();
      final rows = await store.readdress(_one, null);
      await store.remove('old');
      await store.save(_record('both', _item('m1', stream: _two)));
      await store.restore(rows, _one);
      expect(await addresses(), {
        'both': 'one two',
        'listed': 'one two',
        'links': 'two one',
        'other': 'two two',
        'none': '- -',
      });
    });

    test('takes the place of the one that had taken its own', () async {
      await seed();
      final before = await addresses();
      final rows = await store.readdress(_one, _two);
      await store.restore(rows, _one);
      expect(await addresses(), {...before, 'old': 'one -'});
    });
  });

  group('a page that still holds an address', () {
    test('writes none that is forgotten, until its add-on is back', () async {
      final item = _item('m1', addon: _one, stream: _oldForm);
      final before = _record('d', item);
      await store.save(before);
      await store.readdress(_one, null);

      await store.save(_record('new', item));
      // The download manager puts back the record it had read.
      await store.save(before);
      // One from before schema 4 learns how it stands.
      await store.save(
        DownloadRecord.of(taskId: 'state', item: item, createdAtMs: 0),
      );
      await store.saveState(_record('state', item));
      await expectNowhere(_key);
      expect(await addresses(), {'d': '- -', 'new': '- -', 'state': '- -'});

      // Added by its address, and not by "Add again".
      await store.restore(ReaddressedDownloads.none, _one);
      await store.save(_record('new', _item('m1', addon: _one)));
      expect(await addresses(), {'d': '- -', 'new': 'one -', 'state': '- -'});
    });

    test('writes the new one where it was replaced', () async {
      await store.readdress(_one, _two);
      await store.save(_record('new', _item('m1', addon: _one, stream: _one)));
      expect(await addresses(), {'new': 'two two'});
    });
  });

  test('the titles that were read before are let go of, the address with '
      'them', () async {
    await seed();
    final read = (await store.record('both'))!.title;
    expect(identical((await store.record('both'))!.title, read), isTrue);
    final rows = await store.readdress(_one, null);
    await store.restore(rows, _one);
    // The same snapshot again, by its name too, and parsed anew: nothing held
    // the old one meanwhile.
    final back = (await store.record('both'))!.title;
    expect(back.snapshotKey == read.snapshotKey, isTrue);
    expect(identical(back, read), isFalse);
  });

  test('its answer shows no address', () async {
    await seed();
    final rows = await store.readdress(_one, _two);
    expect('$rows'.contains('made-up'), isFalse);
  });

  test(
    'asks for many titles at once, and leaves no download without its own',
    () async {
      final log = SelectLog();
      final logged = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(logged.close);
      final many = DownloadRecordStore(logged);
      const count = 120;
      for (var i = 0; i < count; i++) {
        await many.save(_record('t$i', _item('m$i', addon: _one)));
      }
      // Two downloads of one title.
      await many.save(_record('t0 again', _item('m0', addon: _one)));
      log.statements.clear();
      final rows = await many.readdress(_one, null);
      // It used to ask twice for each title.
      expect(log.statements.length, lessThan(count ~/ 4));
      expect(rows.count, count + 1);
      // One that lost its title isn't told at all.
      final ids = [for (var i = 0; i < count; i++) 't$i', 't0 again'];
      expect(await addresses(many), {for (final id in ids) id: '- -'});
      log.statements.clear();
      await many.restore(rows, _one);
      expect(log.statements.length, lessThan(count ~/ 4));
      expect(await addresses(many), {for (final id in ids) id: 'one -'});
    },
  );

  test('1,000 downloads keep the isolate responsive', () async {
    final file = openFile('readdress.db');
    final big = DownloadRecordStore(file);
    await file.batch((b) {
      for (var i = 0; i < 1000; i++) {
        final record = _record('t$i', _item('m$i', addon: _one, stream: _one));
        final key = record.title.snapshotKey;
        b
          ..insert(
            file.downloadTitles,
            downloadSnapshotRow(record.title, key, addedAtMs: i),
          )
          ..insert(
            file.downloadRecords,
            downloadRecordRow(record, key.itemHash),
          );
      }
    });
    var changed = 0;
    final hold = await lowestMaxHold(() async {
      final rows = await big.readdress(_one, null);
      changed = rows.count;
      await big.restore(rows, _one);
    }, attempts: 3);
    expect(changed, 1000);
    expect(hold, lessThan(kFrameBudget));
  });
}
