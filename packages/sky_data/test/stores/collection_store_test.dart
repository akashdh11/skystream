import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:sky_data/sky_data.dart';

import '../support/one_device.dart';
import '../support/stepping_clock.dart';

Bookmark _bookmark(String url, {int at = 1}) => Bookmark(
  url: url,
  title: 'Title $url',
  posterUrl: 'poster $url',
  contentType: MultimediaContentType.movie.name,
  addedAtMs: at,
);

void main() {
  late AppDatabase db;
  late BookmarkStore bookmarks;
  late CollectionStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    bookmarks = BookmarkStore(db);
    store = CollectionStore(db, clock: steppingClock());
  });

  Future<void> marked(Iterable<String> urls) async {
    for (final url in urls) {
      await bookmarks.add(_bookmark(url));
    }
  }

  Future<List<TitleCollection>> all() => store.watchAll().first;
  Future<List<String>> titles(String id, {int? limit}) async => [
    for (final (:bookmark, progress: _)
        in await store.watchTitles(id, limit: limit).first)
      bookmark.url,
  ];
  Future<int> marks() async => (await db.select(db.changeMarks).get()).length;
  Future<List<String>> told(int after) async => [
    for (final mark in await ChangeLog.of(db).after(after, most: 100))
      '${mark.kind} ${mark.key}${mark.deleted ? ' gone' : ''}',
  ];

  test('collections stand in the order they were made, each with its count and '
      'its first three titles', () async {
    await marked(['a', 'b', 'c', 'd']);
    final kids = await store.make('  Kids ');
    final later = await store.make('Later');
    for (final url in ['d', 'a', 'c', 'b']) {
      await store.put(url, into: {kids});
    }
    final [first, second] = await all();
    expect((first.id, first.name, first.count), (kids, 'Kids', 4));
    expect(
      [for (final poster in first.first) poster.posterUrl],
      ['poster d', 'poster a', 'poster c'],
    );
    expect((second.id, second.count), (later, 0));
    expect(second.first, isEmpty);
    expect(await titles(kids), ['d', 'a', 'c', 'b']);
    expect(await titles(kids, limit: 2), ['d', 'a']);
    expect(await titles(later), isEmpty);
  });

  test('a list says only what is another now', () async {
    await marked(['a', 'b']);
    final kids = await store.make('Kids');
    final seen = <List<TitleCollection>>[];
    final heard = store.watchAll().listen(seen.add);
    addTearDown(heard.cancel);
    Future<void> settled() =>
        Future<void>.delayed(const Duration(milliseconds: 20));
    await settled();
    await store.put('a', into: {kids});
    await settled();
    await bookmarks.noteMadeFrom('b', 'elsewhere');
    await settled();
    expect([for (final list in seen) list.single.count], [0, 1]);
  });

  test('a name has 1 to 50 characters', () async {
    final id = await store.make('नई सूची');
    await expectLater(() => store.make('   '), throwsArgumentError);
    await expectLater(() => store.rename(id, 'x' * 51), throwsArgumentError);
    // Nobody sees a mark of direction or a joiner.
    await expectLater(
      () => store.rename(id, '\u200F \u200D'),
      throwsArgumentError,
    );
    await store.rename(id, 'x' * 50);
    expect((await all()).single.name, 'x' * 50);
    expect('${(await all()).single}', isNot(contains('x' * 50)));
  });

  test('a title goes into some and out of others in one go, once', () async {
    await marked(['a']);
    final one = await store.make('One'), two = await store.make('Two');
    await store.put('a', into: {one});
    await store.put('a', into: {one, two});
    expect(await store.having('a'), {one, two});
    final before = await ChangeLog.of(db).lastSeq();
    await store.put('a', outOf: {one});
    await store.put('a', into: {two});
    expect(await store.having('a'), {two});
    expect(await told(before), ['collectionTitle $one/a gone']);
    expect(await bookmarks.contains('a'), isTrue);
  });

  test(
    'a title that is put back is where it was, and there is only one of it',
    () async {
      await marked(['a', 'b', 'c']);
      final id = await store.make('One');
      for (final url in ['a', 'b', 'c']) {
        await store.put(url, into: {id});
      }
      await store.put('a', outOf: {id});
      await store.put('b', outOf: {id});
      await store.put('a', into: {id});
      expect(await titles(id), ['a', 'c']);
      await store.put('b', into: {id});
      await store.put('b', into: {id});
      expect(await titles(id), ['a', 'b', 'c']);
    },
  );

  test('a collection is made with its title, or not at all', () async {
    await marked(['a']);
    final one = await store.make('One', url: 'a');
    expect(await titles(one), ['a']);
    await db.customStatement(
      'CREATE TRIGGER full BEFORE INSERT ON collection_titles '
      "BEGIN SELECT RAISE(ABORT, 'no room'); END",
    );
    await expectLater(store.make('Two', url: 'a'), throwsA(anything));
    expect([for (final it in await all()) it.name], ['One']);
  });

  test('a deleted collection takes no bookmark with it', () async {
    await marked(['a']);
    final one = await store.make('One'), two = await store.make('Two');
    await store.put('a', into: {one, two});
    final before = await ChangeLog.of(db).lastSeq();
    await store.remove(one);
    expect([for (final it in await all()) it.id], [two]);
    expect(await store.having('a'), {two});
    expect(await bookmarks.contains('a'), isTrue);
    expect(await told(before), [
      'collection $one gone',
      'collectionTitle $one/a gone',
    ]);
    final again = await marks();
    await store.remove(one);
    await store.rename(one, 'Nobody');
    expect(await marks(), again);
  });

  test('a bookmark that goes leaves every collection, and is back in them with '
      'its Undo', () async {
    await marked(['a', 'b', 'c']);
    final one = await store.make('One'), two = await store.make('Two');
    for (final url in ['a', 'b', 'c']) {
      await store.put(url, into: {one, two});
    }
    final [gone] = await bookmarks.removeTitle(_bookmark('b'));
    expect(await titles(one), ['a', 'c']);
    expect((await all()).first.count, 2);
    expect(await store.having('b'), isEmpty);

    await store.remove(two);
    final before = await ChangeLog.of(db).lastSeq();
    await bookmarks.add(gone);
    expect(await titles(one), ['a', 'b', 'c']);
    expect(await store.having('b'), {one});
    expect(await told(before), ['bookmark b', 'collectionTitle $one/b']);

    // The title page's own way, off and on again.
    await bookmarks.remove('a');
    expect(await bookmarks.addOrKeep(_bookmark('a', at: 9)), isTrue);
    expect(await titles(one), ['a', 'b', 'c']);
  });

  test('without bookmarks every collection is empty, and stays', () async {
    await marked(['a']);
    final one = await store.make('One');
    await store.put('a', into: {one});
    await bookmarks.clear();
    expect((await all()).single.count, 0);
    await marked(['a']);
    expect((await all()).single.count, 0);
  });

  test('what came by a sync without its bookmark or its collection is neither '
      'shown nor counted', () async {
    await marked(['a']);
    final one = await store.make('One');
    await store.put('a', into: {one, 'elsewhere'});
    await store.put('missing', into: {one});
    expect((await all()).single.count, 1);
    expect(await titles(one), ['a']);
  });

  group('the order', () {
    late String id;

    setUp(() async {
      await marked(['a', 'b', 'c', 'd']);
      id = await store.make('One');
      for (final url in ['a', 'b', 'c', 'd']) {
        await store.put(url, into: {id});
      }
    });

    test('is what a person makes of it, and one title moves alone', () async {
      final before = await ChangeLog.of(db).lastSeq();
      expect(await store.move(id, 'd', before: 'b'), isTrue);
      expect(await titles(id), ['a', 'd', 'b', 'c']);
      await store.move(id, 'a');
      expect(await titles(id), ['d', 'b', 'c', 'a']);
      await store.move(id, 'c', before: 'd');
      expect(await titles(id), ['c', 'd', 'b', 'a']);
      expect(await told(before), [
        for (final url in ['d', 'a', 'c']) 'collectionTitle $id/$url',
      ]);
    });

    test(
      'stays as it is for a title that is there already, or nowhere',
      () async {
        final before = await marks();
        final last = await ChangeLog.of(db).lastSeq();
        expect(await store.move(id, 'b', before: 'c'), isFalse);
        expect(await store.move(id, 'd'), isFalse);
        expect(await store.move(id, 'nobody', before: 'a'), isFalse);
        expect(await store.move(id, 'a', before: 'nobody'), isFalse);
        expect(await titles(id), ['a', 'b', 'c', 'd']);
        expect(
          (await marks(), await ChangeLog.of(db).lastSeq()),
          (before, last),
        );
      },
    );

    test('holds when there is no room left between two', () async {
      final expected = ['a', 'b', 'c', 'd'];
      for (var i = 0; i < 40; i++) {
        // The last one goes between the first two, again and again.
        final last = expected.removeLast();
        expected.insert(1, last);
        await store.move(id, last, before: expected[2]);
        expect(await titles(id), expected);
      }
    });

    test('holds when two devices have given one place twice', () async {
      await db.customStatement('UPDATE collection_titles SET position = 7');
      await store.move(id, 'd', before: 'b');
      expect(await titles(id), ['a', 'd', 'b', 'c']);
      await store.move(id, 'a', before: 'c');
      expect(await titles(id), ['d', 'b', 'a', 'c']);
    });
  });

  test(
    'a collection whose name cannot be one is refused, whoever sends it',
    () async {
      final phone = await OneDevice.open(clock: DateTime.now);
      for (final (index, name) in [
        '',
        '  ',
        '\u200F',
        'x' * 51,
        'Kids',
      ].indexed) {
        final outcome = await phone.take([
          PortableRecord(
            kind: PortableKind.collection,
            key: '$index' * 32,
            profile: Profile.firstId,
            changedAtMs: 1,
            body: {
              PortableFields.name: name,
              PortableFields.position: 1,
              'madeAt': 1,
            },
          ),
        ]);
        expect(outcome.refused, name == 'Kids' ? 0 : 1, reason: '"$name"');
      }
      final there = await CollectionStore(phone.shared).watchAll().first;
      expect([for (final it in there) it.name], ['Kids']);
    },
  );

  test(
    'two devices have the same collections once they have told each other, and '
    'who sorts a title in keeps its bookmark',
    () async {
      var now = DateTime.utc(2026, 12, 28, 12);
      DateTime clock() => now = now.add(const Duration(seconds: 1));
      final phone = await OneDevice.open(clock: clock);
      final tv = await OneDevice.open(clock: clock);
      final onPhone = CollectionStore(phone.shared, clock: clock);
      final onTv = CollectionStore(tv.shared, clock: clock);
      for (final url in ['a', 'b', 'c']) {
        await phone.bookmark(url);
      }
      final id = await onPhone.make('Kids');
      for (final url in ['a', 'b']) {
        await onPhone.put(url, into: {id});
      }
      await onPhone.move(id, 'b', before: 'a');
      await phone.tell(tv);
      Future<List<String>> on(CollectionStore store) async => [
        for (final it in await store.watchTitles(id).first) it.bookmark.url,
      ];
      expect(await on(onTv), ['b', 'a']);

      // Taken away on the phone, sorted in on the TV after that.
      await phone.data.bookmarks.remove('c');
      await onTv.put('c', into: {id});
      await onTv.rename(id, 'For Kids');
      await phone.data.bookmarks.remove('b');
      await tv.tell(phone);
      await phone.tell(tv);
      for (final store in [onPhone, onTv]) {
        expect(await on(store), ['a', 'c']);
        expect((await store.watchAll().first).single.name, 'For Kids');
      }
      expect(await phone.state(), await tv.state());

      await onTv.remove(id);
      await tv.tell(phone);
      expect(await onPhone.watchAll().first, isEmpty);
      expect(await phone.bookmarks(), {'a', 'c'});
    },
  );

  group('a collection that one device has deleted', () {
    var now = DateTime.utc(2026, 12, 28, 12);
    DateTime clock() => now = now.add(const Duration(seconds: 1));
    late OneDevice phone, tv;
    late CollectionStore onPhone, onTv;
    late String id;

    /// Both have the collection with `a` and `b` in it.
    setUp(() async {
      now = DateTime.utc(2026, 12, 28, 12);
      phone = await OneDevice.open(clock: clock);
      tv = await OneDevice.open(clock: clock);
      onPhone = CollectionStore(phone.shared, clock: clock);
      onTv = CollectionStore(tv.shared, clock: clock);
      for (final url in ['a', 'b', 'c']) {
        await phone.bookmark(url);
      }
      id = await onPhone.make('Kids');
      for (final url in ['a', 'b']) {
        await onPhone.put(url, into: {id});
      }
      await phone.tell(tv);
      await tv.tell(phone);
    });

    Future<List<String>> on(CollectionStore store) async => [
      for (final it in await store.watchTitles(id).first) it.bookmark.url,
    ];
    Future<int> rowsOn(OneDevice device) async =>
        (await device.shared.select(device.shared.collectionTitles).get())
            .length;

    test('comes back with its titles once another one gives it a new name '
        'later, whoever tells first', () async {
      for (final isPhoneFirst in [true, false]) {
        await onPhone.remove(id);
        expect(await onPhone.watchAll().first, isEmpty);
        expect(await on(onPhone), isEmpty);
        expect(await onPhone.having('a'), isEmpty);
        // Without a network.
        await onTv.put('c', into: {id});
        await onTv.rename(id, 'For Kids');
        await onTv.put('b', outOf: {id});
        for (final (from, to) in [
          if (isPhoneFirst) (phone, tv),
          (tv, phone),
          (phone, tv),
        ]) {
          await from.tell(to);
        }
        for (final store in [onPhone, onTv]) {
          expect((await store.watchAll().first).single.name, 'For Kids');
          expect(await on(store), ['a', 'c']);
          expect(await store.having('c'), {id});
        }
        expect(await phone.state(), await tv.state());
        // As it was.
        await onTv.put('b', into: {id});
        await onTv.put('c', outOf: {id});
        await tv.tell(phone);
      }
    });

    test('stays away from all of them where the name is older, and nothing is '
        'left of it once the deletion is forgotten', () async {
      await onTv.rename(id, 'For Kids');
      await onPhone.remove(id);
      await tv.tell(phone);
      await phone.tell(tv);
      for (final (device, store) in [(phone, onPhone), (tv, onTv)]) {
        expect(await store.watchAll().first, isEmpty);
        expect(await on(store), isEmpty);
        expect(await store.having('a'), isEmpty);
        expect(await device.bookmarks(), {'a', 'b', 'c'});
        expect(await rowsOn(device), 2);
      }
      final (:records, :next) = await phone.read();
      expect(
        records.where((it) => it.kind == PortableKind.collection).single.body,
        isNull,
      );
      now = now.add(ChangeLog.keepsDeletions);
      await phone.read(after: next);
      expect(await rowsOn(phone), 0);
      final log = ChangeLog.of(phone.shared);
      expect(await log.all(PortableKind.collection), isEmpty);
      expect(await log.all(PortableKind.collectionTitle), isEmpty);
      expect(await phone.bookmarks(), {'a', 'b', 'c'});
    });

    test('is gone with its titles at once on a device in no sync', () async {
      final alone = await OneDevice.open(clock: clock);
      final store = CollectionStore(alone.shared, clock: clock);
      await alone.bookmark('a');
      final one = await store.make('One', url: 'a');
      expect(await rowsOn(alone), 1);
      await store.remove(one);
      expect(await rowsOn(alone), 0);
    });

    test('keeps them in a profile of its own too', () async {
      const maya = '00000000000000000000000000000001';
      await phone.take([
        PortableRecord(
          kind: PortableKind.profile,
          key: maya,
          changedAtMs: clock().millisecondsSinceEpoch,
          body: const {PortableFields.name: 'Maya'},
        ),
      ]);
      Future<R> of<R>(
        OneDevice device,
        Future<R> Function(CollectionStore store) work,
      ) => device.files.on(
        maya,
        (data) => work(CollectionStore(data.db, clock: clock)),
      );
      await phone.files.on(maya, (data) => phone.bookmark('m', on: data));
      final hers = await of(phone, (store) => store.make('Hers', url: 'm'));
      await phone.tell(tv);
      await of(phone, (store) => store.remove(hers));
      await of(tv, (store) => store.rename(hers, 'Still Hers'));
      await tv.tell(phone);
      await phone.tell(tv);
      for (final device in [phone, tv]) {
        final [there] = await of(device, (store) => store.watchAll().first);
        expect((there.name, there.count), ('Still Hers', 1));
      }
    });
  });
}
