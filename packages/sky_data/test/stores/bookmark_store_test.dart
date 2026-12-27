import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show ApplyInterceptor, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
// The generated companions, to seed rows faster than the store writes them.
import 'package:sky_data/src/db/app_database.dart';

import '../support/not_warm.dart';
import '../support/open_file.dart';
import '../support/select_log.dart';

/// A bookmark with only the required fields, titled after its URL.
Bookmark bookmark(
  String url, {
  int at = 0,
  String? legacyKey,
  String? madeFrom,
}) => Bookmark(
  url: url,
  title: 'Title of $url',
  posterUrl: 'https://img.test/poster.jpg',
  contentType: 'movie',
  addedAtMs: at,
  legacyKey: legacyKey,
  madeFrom: madeFrom,
);

/// Every field set, so a lost or crossed field shows. The type is a string v2
/// could have written, but no [Bookmark] knows it.
final full = Bookmark(
  url: 'https://p.test/show',
  title: 'Show',
  posterUrl: 'https://p.test/poster.jpg',
  bannerUrl: 'https://p.test/banner.jpg',
  description: 'A show',
  contentType: 'Something-V2-Wrote',
  provider: 'Provider',
  addedAtMs: 1700000000000,
  legacyKey: 'the-hive-key',
  madeFrom: 'https://p.test/list',
  source: 'addon',
  addonType: 'series',
  addonRef: '0123456789abcdef',
);

String urlOf(Bookmark b) => b.url;

String md5Of(String url) => md5.convert(utf8.encode(url)).toString();

/// The bookmarks in the order v2 listed them: its Hive keys, compared as
/// `String.compareTo` compares them. A copy of what the store must do, written
/// out here as the test's own oracle.
List<Bookmark> inKeyOrder(Iterable<Bookmark> bookmarks) =>
    [...bookmarks]..sort((a, b) {
      final byKey = a.legacyKey.compareTo(b.legacyKey);
      return byKey != 0 ? byKey : a.url.compareTo(b.url);
    });

/// Writes [count] bookmarks (`https://s.test/<i>`, added at [at] + `i`) faster
/// than the store does.
Future<void> seed(AppDatabase db, int count, {int at = 0}) => db.batch((b) {
  b.insertAll(db.bookmarks, [
    for (var i = 0; i < count; i++)
      BookmarksCompanion.insert(
        url: 'https://s.test/${i.toString().padLeft(5, '0')}',
        legacyKey: 'https://s.test/${i.toString().padLeft(5, '0')}',
        title: 'Seeded $i',
        posterUrl: 'https://img.test/s$i.jpg',
        contentType: 'series',
        addedAtMs: at + i,
      ),
  ]);
});

/// Checks the synchronous view against the database: the whole list in v2's
/// order, and for each of [urls], and every stored one, whether it is in.
Future<void> expectViewMatches(
  BookmarkStore store,
  AppDatabase db, {
  Iterable<String> urls = const [],
  String? step,
}) async {
  final all = await store.all();
  expect(store.peekAllInLegacyOrder(), inKeyOrder(all), reason: step);
  for (final url in {...all.map(urlOf), ...urls}) {
    expect(
      store.peekContains(url),
      await store.contains(url),
      reason: '$step: $url',
    );
  }
  expect(
    store.peekAllInLegacyOrder(),
    hasLength((await db.select(db.bookmarks).get()).length),
    reason: step,
  );
}

/// The test's in-memory database and a store over it, made on first use: a
/// test on a database file then opens no second database, which drift's debug
/// build would warn about.
AppDatabase? _memory;
BookmarkStore? _store;
AppDatabase get db => _memory ??= AppDatabase.memory();
BookmarkStore get store => _store ??= BookmarkStore(db);

void main() {
  tearDown(() async {
    await _memory?.close();
    _memory = null;
    _store = null;
  });

  test('legacyKeyFor is the url up to 250 characters, else its md5', () {
    expect(Bookmark.legacyKeyFor('https://a'), 'https://a');
    final long = 'https://x/${'a' * 300}';
    expect(
      Bookmark.legacyKeyFor(long),
      md5.convert(utf8.encode(long)).toString(),
    );
  });

  test('legacyKeyFor counts UTF-16 code units, as v2 counted String.length', () {
    // 'https://x/' is 10 characters, so 240 more make 250.
    final at250 = 'https://x/${'a' * 240}';
    final at251 = 'https://x/${'a' * 241}';
    expect(at250.length, 250);
    expect(Bookmark.legacyKeyFor(at250), at250);
    expect(at251.length, 251);
    expect(Bookmark.legacyKeyFor(at251), md5Of(at251));

    // 210 UTF-16 units, but 410 bytes in UTF-8: it is the length in units that
    // counts, so the URL stays whole.
    final accented = 'https://x/${'é' * 200}';
    expect(accented.length, 210);
    expect(utf8.encode(accented).length, greaterThan(250));
    expect(Bookmark.legacyKeyFor(accented), accented);

    // An emoji is two units and one code point. 250 units stay; 252 units are
    // only 131 code points, and still hash.
    final emoji250 = 'https://x/${'😀' * 120}';
    final emoji252 = 'https://x/${'😀' * 121}';
    expect(emoji250.length, 250);
    expect(Bookmark.legacyKeyFor(emoji250), emoji250);
    expect(emoji252.length, 252);
    expect(emoji252.runes.length, lessThan(250));
    expect(Bookmark.legacyKeyFor(emoji252), md5Of(emoji252));
  });

  test('a bookmark keys itself as v2 did, unless it brings the key it had', () {
    final long = 'https://x/${'a' * 300}';
    expect(bookmark('https://a').legacyKey, 'https://a');
    expect(bookmark(long).legacyKey, md5Of(long));
    // An import brings the key of the Hive box, whatever it was.
    expect(bookmark('https://a', legacyKey: 'odd-key').legacyKey, 'odd-key');
  });

  test('add stores a bookmark whole, and remove takes it out', () async {
    expect(await store.contains(full.url), isFalse);
    await store.add(full);
    expect(await store.contains(full.url), isTrue);
    expect(await store.all(), [full]);

    // Over v2's 250-character key limit the URL is still the key, in full.
    final long = bookmark('https://x/${'a' * 300}', at: 1);
    await store.add(long);
    expect(await store.contains(long.url), isTrue);
    expect(
      await store.contains('https://x/${'a' * 250}'),
      isFalse,
      reason: 'a prefix is not the URL',
    );
    expect((await store.all()).map(urlOf), [full.url, long.url]);

    await store.remove(full.url);
    expect(await store.contains(full.url), isFalse);
    expect(await store.all(), [long]);
    await store.remove('https://nothing.test');
    expect(await store.all(), [long], reason: 'removing nothing is no error');
  });

  test('add replaces the whole row, as Hive put did', () async {
    await store.add(full);
    expect((await store.all()).single, full);

    // Every optional field is null now, and the key is the url's own: none of
    // the old values may survive.
    final bare = bookmark(full.url, at: 5);
    await store.add(bare);
    expect(await store.all(), [bare]);
    expect((await store.all()).single.legacyKey, full.url);
  });

  test('all and watchAll are newest first, then in v2\'s key order', () async {
    // Time first. b and a tie at 2, and a's key sorts first. 'q' and 'r' tie at
    // 5: their keys, not their URLs, decide.
    await store.add(bookmark('https://b', at: 2));
    await store.add(bookmark('https://a', at: 2));
    await store.add(bookmark('https://c', at: 3));
    await store.add(bookmark('https://d', at: 1));
    await store.add(bookmark('https://r', at: 5, legacyKey: 'key-1'));
    await store.add(bookmark('https://q', at: 5, legacyKey: 'key-2'));
    const order = [
      'https://r',
      'https://q',
      'https://c',
      'https://a',
      'https://b',
      'https://d',
    ];
    expect((await store.all()).map(urlOf), order);
    expect((await store.watchAll().first).map(urlOf), order);
  });

  test('ties are broken as Hive compared keys: by UTF-16 code units', () async {
    // U+E000 sorts before U+10000 in SQLite's order (UTF-8 bytes), but after it
    // in String.compareTo (UTF-16 units), which is how Hive ordered v2's keys.
    // Imported bookmarks share one time, so v2's order is what they keep.
    await store.add(bookmark('https://e000', at: 7, legacyKey: '\u{E000}'));
    await store.add(bookmark('https://10000', at: 7, legacyKey: '\u{10000}'));
    await store.add(bookmark('https://z', at: 7, legacyKey: 'z'));
    await store.add(bookmark('https://a', at: 7, legacyKey: 'a'));
    const order = ['https://a', 'https://z', 'https://10000', 'https://e000'];
    expect((await store.all()).map(urlOf), order);
    expect((await store.watchAll().first).map(urlOf), order);
    await store.warm();
    expect(store.peekAllInLegacyOrder().map(urlOf), order);
  });

  test('bookmarks that share a key and a time come in URL order', () async {
    // Only a damaged v2 box could hold two rows under one key, but the order
    // must not depend on which was written first.
    await store.add(bookmark('https://b', at: 4, legacyKey: 'same'));
    await store.add(bookmark('https://a', at: 4, legacyKey: 'same'));
    expect((await store.all()).map(urlOf), ['https://a', 'https://b']);
    await store.warm();
    expect(store.peekAllInLegacyOrder().map(urlOf), ['https://a', 'https://b']);
  });

  test('peekAllInLegacyOrder sorts by the v2 key', () async {
    final long = 'https://x/${'a' * 300}';
    await store.add(bookmark('https://b', at: 3));
    await store.add(bookmark('https://a', at: 2));
    await store.add(bookmark(long, at: 1));
    await store.warm();

    // md5 hex digits all sort before 'h', so the long URL's key comes first.
    // all() is by time instead, so the two orders differ.
    expect(store.peekAllInLegacyOrder().map(urlOf), [
      long,
      'https://a',
      'https://b',
    ]);
    expect(store.peekAllInLegacyOrder().map((b) => b.legacyKey), [
      md5Of(long),
      'https://a',
      'https://b',
    ]);
    expect((await store.all()).map(urlOf), ['https://b', 'https://a', long]);
  });

  test('watchContains follows add and remove', () async {
    final seen = <bool>[];
    final subscription = store.watchContains('https://a').listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    await store.add(bookmark('https://other'));
    await pumpEventQueue();
    await store.add(bookmark('https://a'));
    await pumpEventQueue();
    // The row changes, the answer does not.
    await store.add(bookmark('https://a', at: 9));
    await pumpEventQueue();
    await store.remove('https://other');
    await pumpEventQueue();
    await store.remove('https://a');
    await pumpEventQueue();

    expect(seen, [false, true, false]);
  });

  test('watchCount follows add and remove, and says nothing while the number '
      'stays', () async {
    final seen = <int>[];
    final subscription = store.watchCount().listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    await store.add(bookmark('https://a'));
    await pumpEventQueue();
    // The row changes, the number does not.
    await store.add(bookmark('https://a', at: 9));
    await pumpEventQueue();
    await store.add(bookmark('https://b'));
    await pumpEventQueue();
    await store.remove('https://nothing.test');
    await pumpEventQueue();
    await store.remove('https://a');
    await store.remove('https://b');
    await pumpEventQueue();

    expect(seen.take(3), [0, 1, 2]);
    expect(seen.last, 0);
    expect(
      [for (var i = 1; i < seen.length; i++) seen[i] == seen[i - 1]],
      everyElement(isFalse),
      reason: 'the same number twice: $seen',
    );
  });

  test('watchCount counts in the database and reads no bookmark', () async {
    final log = SelectLog();
    final logged = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(logged.close);
    await seed(logged, 1200);
    log.statements.clear();

    expect(await BookmarkStore(logged).watchCount().first, 1200);

    expect(log.statements, hasLength(1));
    expect(log.statements.single, contains('COUNT(*)'));
  });

  test('watchAll emits each different list, not each write', () async {
    final seen = <List<Bookmark>>[];
    final subscription = store.watchAll().listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    final a = bookmark('https://a', at: 1);
    await store.add(a);
    await pumpEventQueue();
    await store.add(a); // the same row again
    await pumpEventQueue();
    final b = bookmark('https://b', at: 2);
    await store.add(b);
    await pumpEventQueue();
    await store.remove('https://nothing.test');
    await pumpEventQueue();
    await store.remove('https://a');
    await pumpEventQueue();

    expect(seen, [
      <Bookmark>[],
      [a],
      [b, a],
      [b],
    ]);
  });

  test('peeks agree with the database and throw before warm', () async {
    await store.add(bookmark('https://a', at: 1));
    expect(store.isWarm, isFalse);
    expect(() => store.peekContains('https://a'), throwsStateError);
    expect(store.peekAllInLegacyOrder, throwsStateError);

    await store.warm();
    expect(store.isWarm, isTrue);
    const urls = ['https://a', 'https://b', 'https://c', 'https://d'];
    Future<void> check(String step) =>
        expectViewMatches(store, db, urls: urls, step: step);
    await check('warm');
    expect(store.peekContains('https://a'), isTrue);
    expect(store.peekContains('https://b'), isFalse);

    final steps = <String, Future<Object?> Function()>{
      'add': () => store.add(bookmark('https://c', at: 2)),
      'add before the others in key order': () =>
          store.add(bookmark('https://b', at: 3)),
      'add over a row': () => store.add(bookmark('https://c', at: 9)),
      'add with an imported key': () =>
          store.add(bookmark('https://d', at: 4, legacyKey: '0-first')),
      'remove': () => store.remove('https://c'),
      'remove what is not there': () => store.remove('https://nothing.test'),
      'remove the first in key order': () => store.remove('https://d'),
      'add after removing': () => store.add(bookmark('https://c', at: 5)),
    };
    for (final MapEntry(key: step, value: write) in steps.entries) {
      await write();
      await check(step);
    }
  });

  test('every peek before warm throws an error that names the store', () {
    expect(
      () => store.peekContains('https://a'),
      throwsNotWarm('BookmarkStore'),
    );
    expect(store.peekAllInLegacyOrder, throwsNotWarm('BookmarkStore'));
  });

  test('peekAllInLegacyOrder is the same list until a write', () async {
    await store.add(bookmark('https://a', at: 1));
    await store.warm();
    final a = store.peekAllInLegacyOrder();
    expect(identical(store.peekAllInLegacyOrder(), a), isTrue);

    await store.add(bookmark('https://b', at: 2));
    final b = store.peekAllInLegacyOrder();
    expect(identical(b, a), isFalse);
    expect(b.map(urlOf), ['https://a', 'https://b']);
    expect(a.map(urlOf), [
      'https://a',
    ], reason: 'a list handed out never changes');
    expect(() => a.add(bookmark('x')), throwsUnsupportedError);

    await store.remove('https://a');
    expect(store.peekAllInLegacyOrder().map(urlOf), ['https://b']);
    expect((await store.all()).map(urlOf), ['https://b']);
    final listed = await store.all();
    expect(() => listed.add(bookmark('x')), throwsUnsupportedError);
  });

  test('a failed warm leaves the view cold, and can be tried again', () async {
    await store.add(bookmark('https://a'));
    await db.customStatement('ALTER TABLE bookmarks RENAME TO hidden');
    await expectLater(store.warm(), throwsA(anything));
    expect(store.isWarm, isFalse);
    expect(() => store.peekContains('https://a'), throwsStateError);

    await db.customStatement('ALTER TABLE hidden RENAME TO bookmarks');
    await store.warm();
    expect(store.peekContains('https://a'), isTrue);
  });

  test('warm reads the bookmarks in pages of 500 rows', () async {
    final log = SelectLog();
    final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(counted.close);
    // 1,200 bookmarks: two full pages, then the short page that ends the read.
    await seed(counted, 1200);
    log.statements.clear();

    final paged = BookmarkStore(counted);
    await paged.warm();
    expect(log.statements, hasLength(3), reason: log.statements.join('\n'));
    expect(paged.peekAllInLegacyOrder(), hasLength(1200));
    expect(paged.peekContains('https://s.test/01199'), isTrue);
  });

  test('a write that lands while warm pages is in the view', () async {
    final file = openFile('race.db');
    // Several pages, so the warm-up takes many turns.
    await seed(file, 2000);
    final racing = BookmarkStore(file);

    final warming = racing.warm();
    var warmed = false;
    final marked = warming.then((_) => warmed = true);
    // Four pages take more than one turn of the event loop, and until the last
    // is in, the view does not answer.
    await Future<void>.delayed(Duration.zero);
    expect(racing.isWarm, isFalse);
    expect(() => racing.peekContains('https://a/0'), throwsStateError);
    // One write per turn of the event loop until the warm-up is done. Their
    // URLs sort before every seeded one, behind pages already read.
    final writes = <Future<void>>[];
    while (!warmed && writes.length < 1000) {
      writes.add(racing.add(bookmark('https://a/${writes.length}', at: 1)));
      await Future<void>.delayed(Duration.zero);
    }
    await marked;
    await Future.wait(writes);

    expect(writes, isNotEmpty);
    for (var i = 0; i < writes.length; i++) {
      expect(racing.peekContains('https://a/$i'), isTrue, reason: 'a/$i');
    }
    await expectViewMatches(racing, file);
  });

  test('a remove issued while warm pages lands in the view', () async {
    final file = openFile('remove_race.db');
    // Several pages, so the warm-up takes many turns.
    await seed(file, 2000);
    final racing = BookmarkStore(file);

    final warming = racing.warm();
    var warmed = false;
    final marked = warming.then((_) => warmed = true);
    await Future<void>.delayed(Duration.zero);
    expect(racing.isWarm, isFalse);
    expect(warmed, isFalse);
    // It waits behind the warm-up, so it removes a row the warm-up has read (it
    // is in the first page), and the view must lose it too.
    final removing = racing.remove('https://s.test/00000');
    await marked;
    await removing;

    expect(await racing.contains('https://s.test/00000'), isFalse);
    expect(racing.peekContains('https://s.test/00000'), isFalse);
    expect(racing.peekAllInLegacyOrder(), hasLength(1999));
    await expectViewMatches(racing, file);
  });

  test(
    'peekContains answers for a URL over 250 characters by the URL itself',
    () async {
      // v2 looked a long URL up by its md5. The synchronous answer is keyed by the
      // URL, as the table is: the md5 is not a URL.
      final long = 'https://x/${'a' * 300}';
      await store.add(bookmark(long, at: 1));
      await store.warm();
      expect(await store.contains(long), isTrue);
      expect(store.peekContains(long), isTrue);
      expect(store.peekContains(Bookmark.legacyKeyFor(long)), isFalse);

      await store.add(bookmark('$long-2', at: 2));
      expect(store.peekContains('$long-2'), isTrue);
      await store.remove(long);
      expect(store.peekContains(long), isFalse);
      expect(store.peekContains('$long-2'), isTrue);
    },
  );

  test('the view holds the row the database returned, which can differ from the bookmark given', () async {
    // The database keeps text as UTF-8, and a lone surrogate cannot be: it
    // comes back as U+FFFD. So the row returned is not the bookmark given, and
    // a view built from the bookmark would not be what the database holds.
    await store.warm();
    await store.add(
      Bookmark(
        url: 'https://x',
        title: 'a\uD800b',
        posterUrl: 'https://img.test/poster.jpg',
        contentType: 'movie',
        addedAtMs: 1,
      ),
    );
    final stored = (await store.all()).single;
    expect(stored.title, 'a\uFFFDb');
    expect(store.peekAllInLegacyOrder(), [stored]);
  });

  test('a failed write leaves the view as it was', () async {
    await store.add(full);
    await store.warm();
    final before = store.peekAllInLegacyOrder();

    // From here SQLite refuses every write to the table.
    for (final op in ['INSERT', 'UPDATE', 'DELETE']) {
      await db.customStatement(
        'CREATE TRIGGER refuse_$op BEFORE $op ON bookmarks '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
    }
    final writes = <String, Future<Object?> Function()>{
      'add a new row': () => store.add(bookmark('https://new', at: 9)),
      'add over a row': () => store.add(bookmark(full.url, at: 9)),
      'remove': () => store.remove(full.url),
    };
    for (final MapEntry(key: name, value: write) in writes.entries) {
      await expectLater(write(), throwsA(anything), reason: name);
      expect(await store.all(), [full], reason: '$name: database');
      expect(store.peekContains(full.url), isTrue, reason: '$name: view');
      expect(store.peekContains('https://new'), isFalse, reason: name);
      expect(
        identical(store.peekAllInLegacyOrder(), before),
        isTrue,
        reason: name,
      );
    }

    // The failures leave the store working.
    for (final op in ['INSERT', 'UPDATE', 'DELETE']) {
      await db.customStatement('DROP TRIGGER refuse_$op');
    }
    await store.remove(full.url);
    expect(store.peekContains(full.url), isFalse);
    expect(await store.all(), isEmpty);
  });

  test('the value class compares by every field', () {
    Bookmark build({
      String url = 'https://p.test/show',
      String title = 'Show',
      String posterUrl = 'https://p.test/poster.jpg',
      String? bannerUrl = 'https://p.test/banner.jpg',
      String? description = 'A show',
      String contentType = 'series',
      String? provider = 'Provider',
      int addedAtMs = 1700000000000,
      String? legacyKey = 'the-hive-key',
      String? madeFrom = 'https://p.test/list',
      String? source = 'addon',
      String? addonType = 'movie',
      String? addonRef = '0123456789abcdef',
    }) => Bookmark(
      url: url,
      title: title,
      posterUrl: posterUrl,
      bannerUrl: bannerUrl,
      description: description,
      contentType: contentType,
      provider: provider,
      addedAtMs: addedAtMs,
      legacyKey: legacyKey,
      madeFrom: madeFrom,
      source: source,
      addonType: addonType,
      addonRef: addonRef,
    );

    final base = build();
    expect(build(), base);
    expect(build().hashCode, base.hashCode);
    final changed = <String, Bookmark>{
      'url': build(url: 'https://p.test/other'),
      'title': build(title: 'Other'),
      'posterUrl': build(posterUrl: 'https://p.test/other.jpg'),
      'bannerUrl': build(bannerUrl: 'https://p.test/other.jpg'),
      'bannerUrl to null': build(bannerUrl: null),
      'description': build(description: 'Other'),
      'description to null': build(description: null),
      'contentType': build(contentType: 'movie'),
      'provider': build(provider: 'Other'),
      'provider to null': build(provider: null),
      'addedAtMs': build(addedAtMs: 1),
      'legacyKey': build(legacyKey: 'another-key'),
      'madeFrom': build(madeFrom: 'https://p.test/other-list'),
      'madeFrom to null': build(madeFrom: null),
      'source': build(source: 'tmdb'),
      'source to null': build(source: null),
      'addonType': build(addonType: 'series'),
      'addonType to null': build(addonType: null),
      'addonRef': build(addonRef: 'fedcba9876543210'),
      'addonRef to null': build(addonRef: null),
    };
    for (final MapEntry(key: field, value: other) in changed.entries) {
      expect(other, isNot(base), reason: field);
    }

    // toString names every field, with every address cut to its host: a
    // title's or a listing's address can carry a key in its path or its
    // query, which a log's own redaction cannot see (Ruling 3D-26). The key
    // here is made up.
    const key = '5f0c9a1e7b3d4c2a8e6f1b0d9c7a3e5f';
    final keyed = build(
      url: 'https://p.test/$key/show',
      posterUrl: 'https://img.p.test/$key/poster.jpg',
      bannerUrl: 'https://img.p.test/$key/banner.jpg',
      legacyKey: null,
      madeFrom: 'https://lists.test/$key/catalog/top.json?api_key=$key',
    );
    expect(keyed.legacyKey, keyed.url, reason: 'v2 kept a short URL whole');
    final text = keyed.toString();
    expect(text, isNot(contains(key)));
    expect(text, isNot(contains('api_key')));
    expect(
      text,
      allOf([
        contains('url: https://p.test/'),
        contains('legacyKey: https://p.test/'),
        contains('posterUrl: https://img.p.test/'),
        contains('bannerUrl: https://img.p.test/'),
        contains('madeFrom: https://lists.test/'),
        contains('title: Show'),
        contains('description: A show'),
        contains('contentType: series'),
        contains('provider: Provider'),
        contains('addedAtMs: 1700000000000'),
        contains('source: addon'),
        contains('addonType: movie'),
        contains('addonRef: 0123456789abcdef'),
      ]),
    );
    expect(base.toString(), contains('legacyKey: the-hive-key'));
  });

  // --- The address a bookmark was made from (plan 3D, Ruling 3D-4) ---

  test('a bookmark keeps the address it was made from, and one made from '
      'none reads back none', () async {
    final made = Bookmark(
      url: 'https://site.test/details/1',
      title: 'One',
      posterUrl: '',
      contentType: 'movie',
      addedAtMs: 1,
      madeFrom: 'https://site.test/list/1',
    );
    final none = Bookmark(
      url: 'https://site.test/details/2',
      title: 'Two',
      posterUrl: '',
      contentType: 'movie',
      addedAtMs: 2,
    );
    await store.add(made);
    await store.add(none);

    final all = await store.all();
    expect(all, [none, made]);
    expect(all.last.madeFrom, 'https://site.test/list/1');
    expect(all.first.madeFrom, isNull);
  });

  test('two bookmarks that differ only in madeFrom are unequal and hash '
      'apart', () {
    final fromOne = bookmark('https://p.test/show', madeFrom: 'https://l/1');
    final fromTwo = bookmark('https://p.test/show', madeFrom: 'https://l/2');
    final fromNone = bookmark('https://p.test/show');
    final pairs = {
      'one and two': (fromOne, fromTwo),
      'one and none': (fromOne, fromNone),
      'two and none': (fromTwo, fromNone),
    };
    for (final MapEntry(key: pair, value: (a, b)) in pairs.entries) {
      expect(a, isNot(b), reason: pair);
      expect(a.hashCode, isNot(b.hashCode), reason: pair);
    }
    // The same fields again: equal, with the same hash.
    final again = bookmark('https://p.test/show', madeFrom: 'https://l/1');
    expect(again, fromOne);
    expect(again.hashCode, fromOne.hashCode);
  });

  test('watchMadeFrom gives the newest bookmark made from an address, then '
      'each change', () async {
    const list = 'https://site.test/list/1';
    final older = bookmark(
      'https://site.test/details/1',
      at: 1,
      madeFrom: list,
    );
    final newer = bookmark(
      'https://site.test/details/2',
      at: 2,
      madeFrom: list,
    );

    final seen = <Bookmark?>[];
    final subscription = store.watchMadeFrom(list).listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(seen, [null], reason: 'nothing made from it yet');

    // The newer first: it is the answer by its time, not by the order of the
    // writes, so the older one changes nothing.
    await store.add(newer);
    await pumpEventQueue();
    await store.add(older);
    await pumpEventQueue();
    expect(seen, [null, newer]);

    // Writes to bookmarks made from another address, or from none, give no
    // event.
    await store.add(
      bookmark(
        'https://site.test/details/3',
        at: 3,
        madeFrom: 'https://site.test/list/2',
      ),
    );
    await pumpEventQueue();
    await store.add(bookmark('https://site.test/details/4', at: 4));
    await pumpEventQueue();
    await store.remove('https://site.test/details/3');
    await pumpEventQueue();
    expect(seen, [null, newer]);

    await store.remove(newer.url);
    await pumpEventQueue();
    expect(seen, [null, newer, older]);

    await store.remove(older.url);
    await pumpEventQueue();
    expect(seen, [null, newer, older, null]);
  });

  test('watchMadeFrom gives an event when the answering bookmark itself '
      'changes, and none for a rewrite that changes nothing', () async {
    const list = 'https://site.test/list/1';
    final first = bookmark(
      'https://site.test/details/1',
      at: 1,
      madeFrom: list,
    );
    await store.add(first);

    final seen = <Bookmark?>[];
    final subscription = store.watchMadeFrom(list).listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(seen, [first]);

    // Re-added with another title: the same URL, so an answer told apart by
    // its URL alone would keep the old title.
    final retitled = Bookmark(
      url: first.url,
      title: 'Another title',
      posterUrl: first.posterUrl,
      contentType: first.contentType,
      addedAtMs: first.addedAtMs,
      madeFrom: list,
    );
    await store.add(retitled);
    await pumpEventQueue();
    expect(seen, [first, retitled]);
    expect(seen.last?.title, 'Another title');

    // Re-added as it is: no event.
    await store.add(retitled);
    await pumpEventQueue();
    expect(seen, [first, retitled]);
  });

  test('watchMadeFrom breaks a tie in time by URL', () async {
    const list = 'https://site.test/list/1';
    // Written in the reverse of URL order, at one time.
    await store.add(
      bookmark('https://site.test/details/b', at: 5, madeFrom: list),
    );
    await store.add(
      bookmark('https://site.test/details/a', at: 5, madeFrom: list),
    );
    expect(
      (await store.watchMadeFrom(list).first)?.url,
      'https://site.test/details/a',
    );
  });

  test('watchMadeFrom finds nothing for a blank address', () async {
    // Bookmarks made from blank addresses are there, and still not found.
    await store.add(
      bookmark('https://site.test/details/1', at: 1, madeFrom: ''),
    );
    await store.add(
      bookmark('https://site.test/details/2', at: 2, madeFrom: ' \t'),
    );
    for (final blank in ['', ' \t', '   ']) {
      expect(
        await store.watchMadeFrom(blank).first,
        isNull,
        reason: '"$blank"',
      );
    }
  });

  test('watchMadeFrom gives a blank address one null, then ends, to each '
      'listener', () async {
    for (final blank in ['', ' \t', '   ']) {
      final stream = store.watchMadeFrom(blank);
      expect(stream.isBroadcast, isTrue, reason: '"$blank"');
      // Two listeners at once, as drift's own streams allow: each gets its
      // null, then the end.
      await Future.wait([
        expectLater(stream, emitsInOrder([isNull, emitsDone])),
        expectLater(stream, emitsInOrder([isNull, emitsDone])),
      ]);
    }
  });

  test('the synchronous view keeps madeFrom', () async {
    const url = 'https://site.test/details/1';
    // Read by the warm-up.
    await store.add(bookmark(url, at: 1, madeFrom: 'https://site.test/list/1'));
    await store.warm();
    expect(
      store.peekAllInLegacyOrder().single.madeFrom,
      'https://site.test/list/1',
    );

    // Then a write the view takes from the row the database returned.
    await store.add(bookmark(url, at: 2, madeFrom: 'https://site.test/list/2'));
    expect(
      store.peekAllInLegacyOrder().single.madeFrom,
      'https://site.test/list/2',
    );
  });

  // --- Added again (plan 5A, 5A-R16) ---

  group('addOrKeep', () {
    test('adds a new one, and says so', () async {
      expect(await store.addOrKeep(full), isTrue);
      expect(await store.all(), [full]);
    });

    test('one that is there keeps its date, its place and its words, and shows '
        'on the card that was pressed', () async {
      // As v2 left it: no address it was made from, and its md5 for a key.
      final there = Bookmark(
        url: 'https://p.test/show',
        title: 'Its title',
        posterUrl: 'https://p.test/its.jpg',
        bannerUrl: 'https://p.test/its-banner.jpg',
        description: 'Its words',
        contentType: 'series',
        provider: 'dev.example',
        addedAtMs: 5,
        legacyKey: 'the-hive-key',
      );
      await store.add(there);
      await store.warm();
      Bookmark again(String card) => Bookmark(
        url: there.url,
        title: 'Another title',
        posterUrl: 'https://p.test/another.jpg',
        bannerUrl: 'https://p.test/another-banner.jpg',
        description: 'Other words',
        contentType: 'movie',
        provider: 'dev.example',
        addedAtMs: 9,
        madeFrom: card,
      );
      for (final card in ['https://p.test/list/1', 'https://p.test/list/2']) {
        expect(await store.addOrKeep(again(card)), isFalse);
        final kept = (await store.all()).single;
        expect(kept.toString(), contains('madeFrom: https://p.test/'));
        expect(kept.madeFrom, card);
        expect(_but(kept, madeFrom: null), there);
        expect(await store.watchMadeFrom(card).first, kept);
        await expectViewMatches(store, db);
      }
      // Without a card there is nothing to change.
      expect(await store.addOrKeep(_but(there, madeFrom: null)), isFalse);
      expect((await store.all()).single.madeFrom, 'https://p.test/list/2');
    });

    test('fills in what is missing', () async {
      await store.add(
        Bookmark(
          url: full.url,
          title: ' ',
          posterUrl: '',
          description: '',
          contentType: 'other',
          addedAtMs: 5,
        ),
      );
      expect(await store.addOrKeep(full), isFalse);
      expect(
        (await store.all()).single,
        Bookmark(
          url: full.url,
          title: full.title,
          posterUrl: full.posterUrl,
          bannerUrl: full.bannerUrl,
          description: full.description,
          contentType: full.contentType,
          provider: full.provider,
          addedAtMs: 5,
          madeFrom: full.madeFrom,
          source: full.source,
          addonType: full.addonType,
          addonRef: full.addonRef,
        ),
      );
    });

    test('what opens a title is never mixed from two answers', () async {
      Bookmark from({
        String? provider,
        String? source,
        String? type,
        String? ref,
      }) => Bookmark(
        url: 'tt0000001',
        title: 'One',
        posterUrl: '',
        contentType: 'movie',
        addedAtMs: 1,
        provider: provider,
        source: source,
        addonType: type,
        addonRef: ref,
      );
      final provider = from(provider: 'dev.example');
      final addon = from(source: 'addon', type: 'movie', ref: 'a' * 16);
      final cases = {
        "a provider's stays its provider's": (provider, addon, provider),
        "an add-on's stays its add-on's": (addon, provider, addon),
        "an add-on's gets what schema 4 couldn't know": (
          from(source: 'addon'),
          addon,
          addon,
        ),
        'another add-on does not take it over': (
          addon,
          from(source: 'addon', type: 'tv', ref: 'b' * 16),
          addon,
        ),
        'one that nothing opens gets all of it': (from(), addon, addon),
      };
      for (final MapEntry(key: name, value: (there, added, expected))
          in cases.entries) {
        await store.clear();
        await store.add(there);
        await store.addOrKeep(added);
        expect((await store.all()).single, expected, reason: name);
      }
    });

    test('writes nothing when nothing changes', () async {
      await store.add(full);
      var writes = 0;
      final updates = db.tableUpdates().listen((_) => writes++);
      addTearDown(updates.cancel);
      expect(await store.addOrKeep(full), isFalse);
      await pumpEventQueue();
      expect(writes, 0);
      await store.addOrKeep(_but(full, madeFrom: 'https://p.test/other'));
      await pumpEventQueue();
      expect(writes, 1, reason: 'the log hears a write');
    });
  });

  // The first press on a title's page comes before its load has told its key.
  group('settle', () {
    const card = 'https://p.test/list/1';
    final early = bookmark(card, at: 5, madeFrom: card);
    final loaded = _but(full, madeFrom: card);

    test(
      "gives a card's bookmark the title's key, and it keeps its time",
      () async {
        await store.warm();
        await store.add(bookmark('https://p.test/newer', at: 6));
        await store.addOrKeep(early);
        final seen = <String?>[];
        final counts = <int>[];
        final listening = [
          store.watchMadeFrom(card).listen((row) => seen.add(row?.url)),
          store.watchCount().listen(counts.add),
        ];
        await pumpEventQueue();
        await store.settle(card, loaded);
        await pumpEventQueue();
        for (final one in listening) {
          await one.cancel();
        }
        final all = await store.all();
        expect(all.map(urlOf), ['https://p.test/newer', loaded.url]);
        expect(all.last.addedAtMs, 5);
        expect(all.last.provider, loaded.provider);
        expect(seen, [card, loaded.url], reason: 'never without one');
        expect(counts, [2]);
        await expectViewMatches(store, db);
        final marks = await ChangeLog.of(db).all(PortableKind.bookmark);
        expect(marks[card]!.isDeleted, isTrue);
        expect(marks[loaded.url]!.isDeleted, isFalse);
      },
    );

    test('its collections go with it', () async {
      final collections = CollectionStore(db);
      await store.addOrKeep(early);
      final id = await collections.make('Later', url: card);
      await store.settle(card, loaded);
      expect(await collections.having(loaded.url), {id});
      expect(
        [
          for (final row in await collections.watchTitles(id).first)
            row.bookmark.url,
        ],
        [loaded.url],
      );
      final marks = await ChangeLog.of(db).all(PortableKind.collectionTitle);
      expect(marks['$id/$card']!.isDeleted, isTrue);
      expect(marks['$id/${loaded.url}']!.isDeleted, isFalse);
    });

    // The sheet with the collections holds the key it was opened with.
    test(
      'who still has the card for it sorts it in and out all the same',
      () async {
        final collections = CollectionStore(db);
        await store.addOrKeep(early);
        final id = await collections.make('Later', url: card);
        await store.settle(card, loaded);
        expect(await collections.having(card), {id});
        final other = await collections.make('Other', url: card);
        await collections.put(card, outOf: {id});
        expect(await collections.having(loaded.url), {other});
        await collections.put(card, into: {id});
        expect(await collections.having(loaded.url), {id, other});
        expect(
          [
            for (final row in await db.select(db.collectionTitles).get())
              row.titleUrl,
          ],
          [loaded.url, loaded.url],
        );
      },
    );

    test(
      'one that is under the key already stays as it is, and both are one',
      () async {
        final collections = CollectionStore(db);
        final kept = _but(full, madeFrom: 'https://p.test/list/2');
        await store.add(kept);
        final id = await collections.make('Later', url: kept.url);
        await store.addOrKeep(early);
        await collections.put(card, into: {id});
        await store.settle(card, loaded);
        expect(await store.all(), [_but(kept, madeFrom: card)]);
        expect(await collections.having(kept.url), {id});
      },
    );

    test(
      'taken out under the card and added again under the key, it is back in '
      'its collections',
      () async {
        final collections = CollectionStore(db);
        await store.addOrKeep(early);
        final id = await collections.make('Later', url: card);
        await store.remove(card);
        await store.addOrKeep(loaded);
        expect(await collections.having(loaded.url), {id});
        await store.remove(loaded.url);
        await store.addOrKeep(early);
        await store.settle(card, loaded);
        expect(await collections.having(loaded.url), {id});
      },
    );

    test("v2's bookmark under a card's address stays there", () async {
      final old = bookmark(card);
      await store.add(old);
      await store.settle(card, loaded);
      expect(await store.all(), [old]);
    });

    test('what the loaded title lacks stays as its card had it', () async {
      await store.addOrKeep(
        Bookmark(
          url: card,
          title: 'Show',
          posterUrl: 'https://p.test/card.jpg',
          contentType: 'anime',
          addedAtMs: 5,
          madeFrom: card,
        ),
      );
      await store.settle(
        card,
        Bookmark(
          url: full.url,
          title: 'Show',
          posterUrl: '',
          contentType: 'other',
          addedAtMs: 9,
          madeFrom: card,
        ),
      );
      final row = (await store.all()).single;
      expect(
        (row.url, row.posterUrl, row.contentType, row.addedAtMs),
        (full.url, 'https://p.test/card.jpg', 'anime', 5),
      );
    });

    test('nothing comes back that a person has taken out meanwhile', () async {
      await store.addOrKeep(early);
      await store.remove(card);
      await store.settle(card, loaded);
      expect(await store.all(), isEmpty);
      expect((await ChangeLog.of(db).all(PortableKind.bookmark)).keys, [card]);
    });

    test('under one address for both it gets what the card lacked', () async {
      final thin = Bookmark(
        url: full.url,
        title: 'Show',
        posterUrl: '',
        contentType: 'other',
        addedAtMs: 5,
        madeFrom: full.url,
      );
      await store.addOrKeep(thin);
      await store.settle(full.url, _but(full, madeFrom: full.url));
      final row = (await store.all()).single;
      expect(
        (row.addedAtMs, row.posterUrl, row.contentType, row.provider),
        (5, full.posterUrl, full.contentType, full.provider),
      );
      await store.settle('https://nothing.test', full);
      expect(await store.all(), [row]);
    });
  });

  test('noteMadeFrom tells a bookmark of v2 the card that lists it, and only '
      'one that knows none', () async {
    const url = 'https://p.test/details/1';
    const card = 'https://p.test/list/1';
    await store.add(bookmark(url, at: 1));
    await store.add(bookmark('https://p.test/details/2', at: 2));
    await store.warm();
    for (final nothing in ['', '  ', url]) {
      await store.noteMadeFrom(url, nothing);
    }
    expect((await store.all()).map((b) => b.madeFrom), [null, null]);

    await store.noteMadeFrom(url, card);
    expect(
      await store.watchMadeFrom(card).first,
      bookmark(url, at: 1, madeFrom: card),
    );
    await store.noteMadeFrom(url, 'https://p.test/list/2');
    await store.noteMadeFrom('https://p.test/not/bookmarked', card);
    expect((await store.all()).map((b) => b.madeFrom), [null, card]);
    await expectViewMatches(store, db);
  });

  test('the very bookmark that was removed comes back to its place', () async {
    for (var at = 1; at <= 3; at++) {
      await store.add(_but(full, url: 'https://p.test/$at', at: at));
    }
    final before = await store.all();
    await store.remove(before[1].url);
    await store.add(bookmark('https://p.test/new', at: 9));
    // Undo pressed twice is one bookmark.
    await store.add(before[1]);
    await store.add(before[1]);
    expect((await store.all()).skip(1), before);
  });

  test("removeTitle takes both of v2's bookmarks of one title, and gives them "
      'back', () async {
    const card = 'https://p.test/list/1', page = 'https://p.test/title/1';
    const other = 'https://p.test/title/2';
    for (final first in [card, page]) {
      await store.add(bookmark(card, at: 1));
      await store.add(bookmark(page, at: 2));
      await store.add(bookmark(other, at: 3));
      await store.noteMadeFrom(page, card);
      final before = await store.all();
      final removed = await store.removeTitle(
        before.firstWhere((one) => one.url == first),
      );
      expect(removed.map((one) => one.url), unorderedEquals([card, page]));
      expect((await store.all()).map((one) => one.url), [other]);
      expect(await store.watchMadeFrom(card).first, isNull);
      for (final one in removed) {
        await store.addOrKeep(one);
      }
      expect(await store.all(), before);
      await store.clear();
    }
    // One without a listing address, or with a blank one, goes alone.
    await store.add(bookmark(card, at: 1));
    await store.add(bookmark(page, at: 2, madeFrom: ' '));
    await store.add(bookmark(other, at: 3, madeFrom: ' '));
    await store.removeTitle(
      (await store.all()).firstWhere((one) => one.url == page),
    );
    expect((await store.all()).map((one) => one.url), [other, card]);
  });

  test('clear removes every bookmark, from the view too', () async {
    await seed(db, 3);
    await store.warm();
    await store.clear();
    expect(await store.all(), isEmpty);
    expect(store.peekAllInLegacyOrder(), isEmpty);
    expect(store.peekContains('https://s.test/00000'), isFalse);
    await store.add(full);
    await expectViewMatches(store, db);
  });

  // --- A card's bookmark (plan 5A, 5A-R16) ---

  test("watchMadeFrom finds v2's bookmark by its own address, and of two the "
      'newest', () async {
    const card = 'https://p.test/show';
    final byKey = bookmark(card, at: 5);
    await store.add(byKey);
    expect(await store.watchMadeFrom(card).first, byKey);
    final older = bookmark('https://p.test/details/1', at: 4, madeFrom: card);
    await store.add(older);
    expect(await store.watchMadeFrom(card).first, byKey);
    final newer = bookmark('https://p.test/details/2', at: 6, madeFrom: card);
    await store.add(newer);
    expect(await store.watchMadeFrom(card).first, newer);
  });

  test("a card's bookmark is found without reading the others", () async {
    final log = SelectLog();
    final logged = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(logged.close);
    await seed(logged, 2000);
    log.statements.clear();
    await BookmarkStore(logged).watchMadeFrom('https://s.test/00007').first;
    final plan = await logged
        .customSelect(
          'EXPLAIN QUERY PLAN ${log.statements.single}',
          variables: const [
            Variable('https://s.test/00007'),
            Variable('https://s.test/00007'),
          ],
        )
        .map((row) => row.read<String>('detail'))
        .get();
    expect(
      plan.where((step) => step.contains('SCAN')),
      isEmpty,
      reason: '$plan',
    );
  });

  // --- A page of the grid (plan 5A, 5A-R3 and R18) ---

  group('watchNewest', () {
    test('has the order of the whole list, and stops at the limit', () async {
      // Two times, keys that share one, and the characters for which SQLite's
      // order is not Dart's left out.
      final bookmarks = [
        bookmark('https://p.test/c', at: 7, legacyKey: 'k2'),
        bookmark('https://p.test/b', at: 7, legacyKey: 'k1'),
        bookmark('https://p.test/a', at: 7, legacyKey: 'k1'),
        _but(full, at: 9),
        bookmark('https://p.test/\u0915', at: 1),
        bookmark('https://p.test/z', at: 1),
      ];
      for (final b in bookmarks) {
        await store.add(b);
      }
      final all = await store.all();
      expect((await store.watchNewest(limit: 100).first).bookmarks, all);
      for (final limit in [0, 1, 4, 6]) {
        expect(
          (await store.watchNewest(limit: limit).first).bookmarks,
          all.take(limit),
          reason: '$limit',
        );
      }
    });

    test('has how much of a film was watched, and of nothing else', () async {
      final rows = {
        // position, duration, type, finished
        'begun': (30, 120, 'movie', false),
        'past its end': (130, 120, 'movie', false),
        'of no known length': (30, 0, 'movie', false),
        'not begun': (0, 120, 'movie', false),
        'finished': (60, 120, 'movie', true),
        'finished by its place': (102, 120, 'movie', false),
        'nearly finished': (101, 120, 'movie', false),
        'a show': (30, 120, 'series', false),
      };
      final history = HistoryStore(db);
      var at = rows.length;
      for (final MapEntry(key: url, value: (position, length, type, finished))
          in rows.entries) {
        await store.add(
          Bookmark(
            url: url,
            title: url,
            posterUrl: '',
            contentType: type,
            addedAtMs: at--,
          ),
        );
        await history.saveProgress(
          HistoryEntry(
            titleUrl: url,
            title: url,
            posterUrl: '',
            contentType: type,
            positionMs: position,
            durationMs: length,
            updatedAtMs: 1,
          ),
        );
        if (finished) {
          await db.customStatement(
            'UPDATE history_entries SET finished_at_ms = 1 WHERE title_url = ?',
            [url],
          );
        }
      }
      await store.add(bookmark('never played', at: -1));
      expect(
        (await store.watchNewest(limit: 10).first).map((it) => it.progress),
        [0.25, null, null, null, null, null, 101 / 120, null, null],
      );
    });

    test('follows both tables, and says nothing while its page stays the '
        'same', () async {
      await store.add(bookmark('a', at: 3));
      await store.add(bookmark('b', at: 2));
      final seen = <List<ListedBookmark>>[];
      final page = store.watchNewest(limit: 2).listen(seen.add);
      addTearDown(page.cancel);
      await pumpEventQueue();
      expect(seen, hasLength(1));
      final history = HistoryStore(db);
      HistoryEntry played(String url) => HistoryEntry(
        titleUrl: url,
        title: url,
        posterUrl: '',
        contentType: 'movie',
        positionMs: 1,
        durationMs: 2,
        updatedAtMs: 1,
      );
      // Neither is on the page.
      await store.add(bookmark('c', at: 1));
      await history.saveProgress(played('elsewhere'));
      await pumpEventQueue();
      expect(seen, hasLength(1));
      await history.saveProgress(played('b'));
      await pumpEventQueue();
      expect(seen.last.map((it) => it.progress), [null, 0.5]);
      await store.remove('a');
      await pumpEventQueue();
      expect(seen.last.bookmarks.map(urlOf), ['b', 'c']);
      expect(seen, hasLength(3));
      expect(() => seen.last.clear(), throwsUnsupportedError);
    });
  });
}

extension on List<ListedBookmark> {
  List<Bookmark> get bookmarks => [for (final it in this) it.bookmark];
}

/// [b] with another address or time, and with [madeFrom] in place of its own.
Bookmark _but(Bookmark b, {String? url, int? at, String? madeFrom}) => Bookmark(
  url: url ?? b.url,
  title: b.title,
  posterUrl: b.posterUrl,
  bannerUrl: b.bannerUrl,
  description: b.description,
  contentType: b.contentType,
  provider: b.provider,
  addedAtMs: at ?? b.addedAtMs,
  legacyKey: url == null ? b.legacyKey : null,
  madeFrom: madeFrom,
  source: b.source,
  addonType: b.addonType,
  addonRef: b.addonRef,
);
