import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';
// The generated companions, to seed rows faster than the store writes them.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_net/sky_net.dart' show CachedResponse, HttpCachePolicy;
import 'package:sky_net/testing.dart';
import 'package:sky_test/sky_test.dart';

import '../support/open_file.dart';

const int mib = 1024 * 1024;

/// The instant the store's clock reads in these tests.
final DateTime now = DateTime.utc(2026, 10, 23, 12);

/// [d] before [now].
DateTime ago(Duration d) => now.subtract(d);

/// The instant [ms] milliseconds after the epoch.
DateTime atMs(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

/// [minute] minutes into the hour before [now]: a later minute is a newer time,
/// and a response stored then, for a day, is fresh.
DateTime at(int minute) =>
    ago(const Duration(hours: 1)).add(Duration(minutes: minute));

/// [size] bytes, every one [fill].
Uint8List bytes(int size, [int fill = 7]) =>
    Uint8List(size)..fillRange(0, size, fill);

/// A response stored at [storedAt] ([now] when omitted) that expires at
/// [expiresAt] (a day after it when omitted). A [Uint8List] body is held as it
/// is.
CachedResponse response({
  int statusCode = 200,
  Map<String, List<String>> headers = const {},
  List<int> body = const [],
  DateTime? storedAt,
  DateTime? expiresAt,
  String? etag,
  String? lastModified,
}) => CachedResponse(
  statusCode: statusCode,
  headers: headers,
  body: body is Uint8List ? body : Uint8List.fromList(body),
  storedAt: storedAt ?? now,
  expiresAt: expiresAt ?? (storedAt ?? now).add(const Duration(days: 1)),
  etag: etag,
  lastModified: lastModified,
);

/// The keys in the table, read without the bodies.
Future<Set<String>> keysOf(AppDatabase db) async {
  final entries = db.httpCacheEntries;
  final query = db.selectOnly(entries)..addColumns([entries.key]);
  return {for (final row in await query.get()) row.read(entries.key)!};
}

/// The key of `GET https://api.test/<name>`.
String key(String name) => 'GET https://api.test/$name';

/// The keys of each of [names].
Set<String> keys(Iterable<String> names) => {for (final n in names) key(n)};

/// Writes [count] responses with empty bodies faster than the store does:
/// `e00000` and up, the i-th stored i milliseconds after [firstMs] and fresh
/// for a day.
Future<void> seed(AppDatabase db, int count, {int? firstMs}) {
  final first = firstMs ?? at(0).millisecondsSinceEpoch;
  return db.batch((b) {
    b.insertAll(db.httpCacheEntries, [
      for (var i = 0; i < count; i++)
        HttpCacheEntriesCompanion.insert(
          key: key('e${i.toString().padLeft(5, '0')}'),
          statusCode: 200,
          headersJson: '{}',
          body: Uint8List(0),
          storedAtMs: first + i,
          expiresAtMs: first + i + const Duration(days: 1).inMilliseconds,
          sizeBytes: 0,
        ),
    ]);
  });
}

/// The test's in-memory database, made on first use: a test on a database file
/// then opens no second database, which drift's debug build would warn about.
AppDatabase? _memory;
AppDatabase get db => _memory ??= AppDatabase.memory();

/// A store over [db] whose clock reads [now].
DriftHttpCacheStore cacheOf({
  int maxBytes = 64 * mib,
  Duration maxStale = const Duration(days: 7),
}) => DriftHttpCacheStore(
  db,
  maxBytes: maxBytes,
  maxStale: maxStale,
  clock: () => now,
);

/// The databases the conformance checks made, one for each check.
final List<AppDatabase> created = [];

void main() {
  tearDown(() async {
    await _memory?.close();
    _memory = null;
    for (final database in created) {
      await database.close();
    }
    created.clear();
  });

  test('passes the shared conformance checks', () async {
    // Every check needs a store of its own that starts empty, and they run one
    // after the other, so the in-memory databases are open together until the
    // tear-down closes them. drift's debug build warns about a second database
    // of the same class, and that is by design here, so what drift prints is
    // dropped for this test.
    final before = driftRuntimeOptions.debugPrint;
    driftRuntimeOptions.debugPrint = (_) {};
    addTearDown(() => driftRuntimeOptions.debugPrint = before);

    await checkHttpCacheStoreConformance(() {
      final database = AppDatabase.memory();
      created.add(database);
      return DriftHttpCacheStore(database);
    });

    expect(created, isNotEmpty, reason: 'the checks made their stores here');
  });

  test('prune also drops entries past expiry plus 7 days, then the oldest beyond 64 MiB', () async {
    // The defaults: 7 days, 64 MiB.
    final cache = DriftHttpCacheStore(db, clock: () => now);
    final body = bytes(mib);
    // 70 fresh responses of 1 MiB, the first the newest.
    for (var i = 0; i < 70; i++) {
      await cache.write(
        key('fresh$i'),
        response(
          body: body,
          storedAt: ago(Duration(minutes: i)),
        ),
      );
    }
    // The newest response of all, but it expired 8 days ago.
    await cache.write(
      key('expired'),
      response(body: [1, 2, 3], expiresAt: ago(const Duration(days: 8))),
    );

    await cache.prune(maxEntries: HttpCachePolicy.defaultMaxEntries);

    // The expired response is gone, and with it the 3 bytes that would have
    // pushed the 64th big one out. 64 MiB is what the bound allows.
    expect(await keysOf(db), keys([for (var i = 0; i < 64; i++) 'fresh$i']));
    expect((await cache.read(key('fresh63')))!.body, hasLength(mib));
    expect(await cache.read(key('fresh64')), isNull);
    expect(await cache.read(key('expired')), isNull);
    final total = await db
        .customSelect('SELECT SUM(size_bytes) AS total FROM http_cache_entries')
        .getSingle();
    expect(total.read<int>('total'), 64 * mib);
  });

  test('headers come back with every value, in the order given', () async {
    final headers = {
      'set-cookie': ['b=2; Path=/', 'a=1; Path=/', 'c=3'],
      'x-empty': [''],
      'x-none': <String>[],
      'X-Mixed-Case': ['Value'],
      'x-title': ['Amélie "Poulain", 2001 \u{1F600}', 'line\nbreak', r'a\b'],
    };
    await cacheOf().write(key('h'), response(headers: headers));
    final read = (await cacheOf().read(key('h')))!;
    expect(read.headers, headers);
    expect(read.headers['set-cookie'], ['b=2; Path=/', 'a=1; Path=/', 'c=3']);
    expect(read.headers['x-none'], isEmpty);
  });

  test('times come back as the same instants, to the millisecond', () async {
    final local = DateTime.fromMillisecondsSinceEpoch(1700000000123);
    final utc = atMs(1700000999456);
    await cacheOf().write(key('t'), response(storedAt: local, expiresAt: utc));
    final read = (await cacheOf().read(key('t')))!;
    expect(read.storedAt.millisecondsSinceEpoch, 1700000000123);
    expect(read.expiresAt.millisecondsSinceEpoch, 1700000999456);

    // Below the millisecond is not kept.
    final fine = DateTime.fromMicrosecondsSinceEpoch(1700000000123456);
    await cacheOf().write(key('t'), response(storedAt: fine, expiresAt: fine));
    final coarse = (await cacheOf().read(key('t')))!;
    expect(coarse.storedAt.millisecondsSinceEpoch, 1700000000123);
    expect(coarse.expiresAt.millisecondsSinceEpoch, 1700000000123);
  });

  test('a row holds the columns the table names', () async {
    await cacheOf().write(
      key('row'),
      response(
        statusCode: 203,
        headers: {
          'content-type': ['text/plain'],
          'x-two': ['1', '2'],
        },
        body: [1, 2, 3, 4, 5],
        storedAt: atMs(1000),
        expiresAt: atMs(5000),
        etag: '"e"',
        lastModified: 'Wed, 21 Oct 2015 07:28:00 GMT',
      ),
    );
    final row = await db.select(db.httpCacheEntries).getSingle();
    expect(row.key, key('row'));
    expect(row.statusCode, 203);
    expect(jsonDecode(row.headersJson), {
      'content-type': ['text/plain'],
      'x-two': ['1', '2'],
    });
    expect(row.body, [1, 2, 3, 4, 5]);
    expect(row.etag, '"e"');
    expect(row.lastModified, 'Wed, 21 Oct 2015 07:28:00 GMT');
    expect(row.storedAtMs, 1000);
    expect(row.expiresAtMs, 5000);
    expect(row.sizeBytes, 5);
  });

  test('a second write replaces the whole row', () async {
    final cache = cacheOf();
    await cache.write(
      key('r'),
      response(
        headers: {
          'x-first': ['1'],
        },
        body: bytes(1000),
        etag: '"v1"',
        lastModified: 'then',
      ),
    );
    await cache.write(key('r'), response(statusCode: 204, storedAt: atMs(42)));

    final rows = await db.select(db.httpCacheEntries).get();
    expect(rows, hasLength(1), reason: 'one row for one key');
    final row = rows.single;
    expect(row.statusCode, 204);
    expect(row.headersJson, '{}');
    expect(row.body, isEmpty);
    expect(row.sizeBytes, 0);
    expect(row.etag, isNull);
    expect(row.lastModified, isNull);
    expect(row.storedAtMs, 42);
    final read = (await cache.read(key('r')))!;
    expect(read.headers, isEmpty);
    expect(read.etag, isNull);
    expect(read.lastModified, isNull);
  });

  test('keys are kept as they are, newlines and all', () async {
    final cache = cacheOf();
    final stored = [
      'GET https://api.test/x',
      'GET https://api.test/x\nen-US',
      'GET https://api.test/x\nen-US\n',
      'GET https://api.test/x?q=%E2%9C%93&r=it\'s "quoted"',
      'GET https://api.test/${'long/' * 2000}',
      'GET https://api.test/é\u{1F600}',
    ];
    for (var i = 0; i < stored.length; i++) {
      await cache.write(stored[i], response(body: [i]));
    }
    for (var i = 0; i < stored.length; i++) {
      expect((await cache.read(stored[i]))!.body, [i], reason: stored[i]);
    }
    expect(await keysOf(db), stored.toSet());
    expect(await cache.read('GET https://api.test/x\n'), isNull);
    expect(await cache.read('get https://api.test/x'), isNull);
  });

  group('prune, the expiry rule', () {
    test('drops a response once its expiry plus maxStale is past', () async {
      final cache = cacheOf();
      const week = Duration(days: 7);
      const ms = Duration(milliseconds: 1);
      Future<void> put(String name, DateTime expiresAt) =>
          cache.write(key(name), response(body: [1], expiresAt: expiresAt));
      await put('long-gone', ago(const Duration(days: 30)));
      await put('a-moment-too-late', ago(week + ms));
      await put('exactly-at-the-limit', ago(week));
      await put('a-moment-to-spare', ago(week - ms));
      await put('stale-and-recent', ago(const Duration(days: 1)));
      await put('fresh', now.add(const Duration(days: 1)));

      await cache.prune(maxEntries: 1000);

      expect(
        await keysOf(db),
        keys([
          'exactly-at-the-limit',
          'a-moment-to-spare',
          'stale-and-recent',
          'fresh',
        ]),
      );
    });

    test('a store made without a maxStale keeps a response a week', () async {
      final cache = DriftHttpCacheStore(db, clock: () => now);
      Future<void> put(String name, Duration expired) =>
          cache.write(key(name), response(body: [1], expiresAt: ago(expired)));
      await put('six-days-23-hours', const Duration(days: 6, hours: 23));
      await put('a-week', const Duration(days: 7));
      await put(
        'a-week-and-a-moment',
        const Duration(days: 7, milliseconds: 1),
      );
      await cache.prune(maxEntries: 1000);
      expect(await keysOf(db), keys(['six-days-23-hours', 'a-week']));
    });

    test('goes by the maxStale it was given', () async {
      final hour = cacheOf(maxStale: const Duration(hours: 1));
      Future<void> put(String name, Duration expired) =>
          hour.write(key(name), response(body: [1], expiresAt: ago(expired)));
      await put('over', const Duration(hours: 1, milliseconds: 1));
      await put('at', const Duration(hours: 1));
      await put('a-day-ago', const Duration(days: 1));
      await put('minutes-ago', const Duration(minutes: 5));
      await hour.prune(maxEntries: 1000);
      expect(await keysOf(db), keys(['at', 'minutes-ago']));

      // No allowance at all: a response is kept until the moment it expires.
      final none = cacheOf(maxStale: Duration.zero);
      await none.write(key('expires-now'), response(body: [1], expiresAt: now));
      await none.write(
        key('expired-a-moment-ago'),
        response(
          body: [1],
          expiresAt: now.subtract(const Duration(milliseconds: 1)),
        ),
      );
      await none.prune(maxEntries: 1000);
      expect(await keysOf(db), keys(['expires-now']));
    });

    test('reads the clock when it runs', () async {
      var reading = now;
      final cache = DriftHttpCacheStore(db, clock: () => reading);
      await cache.write(
        key('x'),
        response(body: [1], expiresAt: now.add(const Duration(hours: 1))),
      );
      await cache.prune(maxEntries: 1000);
      expect(await keysOf(db), keys(['x']));

      // A week and an hour and a millisecond past the expiry.
      reading = now.add(const Duration(days: 7, hours: 1, milliseconds: 1));
      await cache.prune(maxEntries: 1000);
      expect(await keysOf(db), isEmpty);
    });
  });

  group('prune, the entry count', () {
    test(
      'keeps the newest by storedAt, and of a tie the smaller keys',
      () async {
        final cache = cacheOf();
        Future<void> fill() async {
          await db.delete(db.httpCacheEntries).go();
          // Written in an order that is neither time order nor key order.
          for (final (name, minute) in [
            ('k5', 10),
            ('k2', 30),
            ('k1', 10),
            ('k4', 30),
            ('k3', 20),
          ]) {
            await cache.write(
              key(name),
              response(storedAt: at(minute), body: [minute]),
            );
          }
        }

        // Newest first: k2 and k4 (30), k3 (20), then k1 and k5 (10).
        for (final (keep, left) in [
          (5, ['k1', 'k2', 'k3', 'k4', 'k5']),
          (4, ['k1', 'k2', 'k3', 'k4']),
          (3, ['k2', 'k3', 'k4']),
          (2, ['k2', 'k4']),
          (1, ['k2']),
          (0, <String>[]),
        ]) {
          await fill();
          await cache.prune(maxEntries: keep);
          expect(await keysOf(db), keys(left), reason: 'maxEntries: $keep');
        }
      },
    );

    test('a maxEntries of 0 or less empties the store', () async {
      final cache = cacheOf();
      for (final keep in [0, -1, -2, -1000000, -(1 << 62)]) {
        await seed(db, 20);
        await cache.prune(maxEntries: keep);
        expect(await keysOf(db), isEmpty, reason: 'maxEntries: $keep');
      }
    });

    test('with room to spare removes nothing', () async {
      final cache = cacheOf();
      await seed(db, 20);
      for (final keep in [20, 21, 1000, 1 << 62]) {
        await cache.prune(maxEntries: keep);
        expect(await keysOf(db), hasLength(20), reason: 'maxEntries: $keep');
      }
      await cache.prune(maxEntries: 19);
      expect(await keysOf(db), hasLength(19));
      expect(await keysOf(db), isNot(contains(key('e00000'))));
    });

    test('prunes an empty store without a fuss', () async {
      await cacheOf().prune(maxEntries: 5);
      await cacheOf().prune(maxEntries: 0);
      await cacheOf().prune(maxEntries: -1);
      expect(await keysOf(db), isEmpty);
    });

    test('keeps the newest 1,000 of 2,500', () async {
      await seed(db, 2500);
      await cacheOf().prune(maxEntries: HttpCachePolicy.defaultMaxEntries);
      final left = await keysOf(db);
      expect(left, hasLength(1000));
      // storedAt grows with the number, so the newest are e01500 and up.
      expect(left, contains(key('e01500')));
      expect(left, contains(key('e02499')));
      expect(left, isNot(contains(key('e01499'))));
      await cacheOf().prune(maxEntries: HttpCachePolicy.defaultMaxEntries);
      expect(await keysOf(db), left, reason: 'pruning again changes nothing');
    });
  });

  group('prune, the byte bound', () {
    DriftHttpCacheStore hundred() => cacheOf(maxBytes: 100);

    // A response of [size] bytes stored at [minute] (a later one is newer).
    Future<void> put(
      DriftHttpCacheStore cache,
      String name,
      int size,
      int minute,
    ) => cache.write(
      key(name),
      response(body: bytes(size), storedAt: at(minute)),
    );

    test('drops the oldest until the bodies fit', () async {
      final cache = hundred();
      // Newest first: 40, 40, 20, 10 bytes, which add up to 40, 80, 100, 110.
      await put(cache, 'a', 40, 4);
      await put(cache, 'b', 40, 3);
      await put(cache, 'c', 20, 2);
      await put(cache, 'd', 10, 1);
      await cache.prune(maxEntries: 1000);
      expect(
        await keysOf(db),
        keys(['a', 'b', 'c']),
        reason: '100 is the bound',
      );

      // One byte older than all of them: 101 in all, so it goes.
      await put(cache, 'e', 1, 0);
      await cache.prune(maxEntries: 1000);
      expect(await keysOf(db), keys(['a', 'b', 'c']));

      // One byte newer than all of them: 101 again, and now c is the oldest.
      await put(cache, 'f', 1, 5);
      await cache.prune(maxEntries: 1000);
      expect(await keysOf(db), keys(['f', 'a', 'b']));
    });

    test('keeps the newest, however they were written', () async {
      final cache = hundred();
      await put(cache, 'old', 60, 1);
      await put(cache, 'new', 60, 3);
      await put(cache, 'mid', 30, 2);
      await cache.prune(maxEntries: 1000);
      // New (60) and mid (30) fit; old would make 150.
      expect(await keysOf(db), keys(['new', 'mid']));
    });

    test(
      'drops a response bigger than the bound, and the older ones with it',
      () async {
        final cache = hundred();
        await put(cache, 'huge', 150, 3);
        await put(cache, 'a', 10, 2);
        await put(cache, 'b', 10, 1);
        await cache.prune(maxEntries: 1000);
        // The newest is too big for the cache on its own, so nothing is left.
        expect(await keysOf(db), isEmpty);

        // When the oldest is the big one, only it goes.
        await put(cache, 'a', 10, 3);
        await put(cache, 'b', 10, 2);
        await put(cache, 'huge', 150, 1);
        await cache.prune(maxEntries: 1000);
        expect(await keysOf(db), keys(['a', 'b']));
      },
    );

    test('of a tie in time, the smaller key stays', () async {
      final cache = hundred();
      await put(cache, 'k2', 60, 1);
      await put(cache, 'k1', 60, 1);
      await cache.prune(maxEntries: 1000);
      expect(await keysOf(db), keys(['k1']));
    });

    test('counts bodies only: an empty body takes no room', () async {
      final cache = cacheOf(maxBytes: 0);
      await cache.write(
        key('empty-new'),
        response(
          headers: {
            'x-big': ['v' * 5000],
          },
          storedAt: at(3),
        ),
      );
      await put(cache, 'one-byte', 1, 2);
      await cache.write(key('empty-old'), response(storedAt: at(1)));
      await cache.prune(maxEntries: 1000);
      // Newest first the bodies run 0, 1, 0 bytes: only the first is within 0.
      expect(await keysOf(db), keys(['empty-new']));
    });

    test('goes by the maxBytes it was given', () async {
      final body = bytes(mib);
      for (var i = 0; i < 12; i++) {
        await cacheOf().write(
          key('m$i'),
          response(
            body: body,
            storedAt: ago(Duration(minutes: i)),
          ),
        );
      }
      // 12 MiB are stored, the first the newest.
      await cacheOf(maxBytes: 10 * mib).prune(maxEntries: 1000);
      expect(await keysOf(db), keys([for (var i = 0; i < 10; i++) 'm$i']));
      await cacheOf(maxBytes: 4 * mib).prune(maxEntries: 1000);
      expect(await keysOf(db), keys([for (var i = 0; i < 4; i++) 'm$i']));
      await cacheOf(maxBytes: mib - 1).prune(maxEntries: 1000);
      expect(await keysOf(db), isEmpty);
    });

    test('keeps the newest by storedAt, whenever they expire', () async {
      final cache = hundred();
      // The newer response expires sooner than the older one.
      await cache.write(
        key('newer-expires-sooner'),
        response(
          body: bytes(60),
          storedAt: at(2),
          expiresAt: now.add(const Duration(hours: 1)),
        ),
      );
      await cache.write(
        key('older-expires-later'),
        response(
          body: bytes(60),
          storedAt: at(1),
          expiresAt: now.add(const Duration(days: 10)),
        ),
      );
      await cache.prune(maxEntries: 1000);
      expect(await keysOf(db), keys(['newer-expires-sooner']));
    });
  });

  group('prune, the order of its rules', () {
    test('the expiry rule comes before the entry count', () async {
      final cache = cacheOf();
      // The newest response has expired long ago.
      await cache.write(
        key('stale'),
        response(body: [1], expiresAt: ago(const Duration(days: 9))),
      );
      await cache.write(
        key('a'),
        response(body: [1], storedAt: ago(const Duration(minutes: 1))),
      );
      await cache.write(
        key('b'),
        response(body: [1], storedAt: ago(const Duration(minutes: 2))),
      );
      await cache.prune(maxEntries: 2);
      // Counting first would keep stale and a, and then lose stale as well.
      expect(await keysOf(db), keys(['a', 'b']));
    });

    test('the expiry rule comes before the byte bound', () async {
      final cache = cacheOf(maxBytes: 100);
      await cache.write(
        key('stale'),
        response(body: bytes(100), expiresAt: ago(const Duration(days: 9))),
      );
      await cache.write(
        key('a'),
        response(body: bytes(40), storedAt: ago(const Duration(minutes: 1))),
      );
      await cache.write(
        key('b'),
        response(body: bytes(40), storedAt: ago(const Duration(minutes: 2))),
      );
      await cache.prune(maxEntries: 1000);
      // Counting the stale 100 bytes first would drop a and b to make room.
      expect(await keysOf(db), keys(['a', 'b']));
    });

    test('prune agrees with a plain model of its three rules', () async {
      // Random stores against the rules written out as a list: drop what is
      // stale, order the rest newest first (a tie by key), keep the first
      // maxEntries, then drop the oldest until the bodies fit.
      final random = math.Random(910);
      const durations = [
        Duration(days: -9),
        Duration(days: -7, milliseconds: -1),
        Duration(days: -7),
        Duration(days: -1),
        Duration.zero,
        Duration(days: 1),
      ];
      for (var scenario = 0; scenario < 150; scenario++) {
        final maxStale = const [
          Duration(days: 7),
          Duration(days: 1),
          Duration.zero,
        ][random.nextInt(3)];
        final maxBytes = const [0, 10, 30, 100, 1000][random.nextInt(5)];
        final maxEntries = const [-1, 0, 1, 3, 5, 100][random.nextInt(6)];
        final cache = cacheOf(maxBytes: maxBytes, maxStale: maxStale);
        await db.delete(db.httpCacheEntries).go();

        final count = random.nextInt(13);
        final names = [
          for (var i = 0; i < count; i++) 'k${i.toString().padLeft(2, '0')}',
        ]..shuffle(random);
        final entries =
            <
              ({String name, DateTime storedAt, DateTime expiresAt, int size})
            >[];
        for (final name in names) {
          final entry = (
            name: name,
            storedAt: at(random.nextInt(5)),
            expiresAt: now.add(durations[random.nextInt(durations.length)]),
            size: const [0, 1, 5, 10, 25, 60][random.nextInt(6)],
          );
          entries.add(entry);
          await cache.write(
            key(name),
            response(
              body: bytes(entry.size),
              storedAt: entry.storedAt,
              expiresAt: entry.expiresAt,
            ),
          );
        }

        await cache.prune(maxEntries: maxEntries);

        final kept =
            [
              for (final e in entries)
                if (!e.expiresAt.add(maxStale).isBefore(now)) e,
            ]..sort((a, b) {
              final byTime = b.storedAt.compareTo(a.storedAt);
              return byTime != 0 ? byTime : a.name.compareTo(b.name);
            });
        final within = kept.take(math.max(0, maxEntries)).toList();
        while (within.isNotEmpty &&
            within.fold(0, (sum, e) => sum + e.size) > maxBytes) {
          within.removeLast();
        }
        expect(
          await keysOf(db),
          keys(within.map((e) => e.name)),
          reason:
              'scenario $scenario: maxEntries $maxEntries, maxBytes $maxBytes, '
              'maxStale $maxStale, entries $entries',
        );
      }
    });
  });

  test('prune is one transaction', () async {
    final cache = cacheOf(maxBytes: 30);
    await cache.write(
      key('stale'),
      response(body: bytes(5), expiresAt: ago(const Duration(days: 9))),
    );
    await cache.write(
      key('k1'),
      response(body: bytes(20), storedAt: ago(const Duration(minutes: 1))),
    );
    await cache.write(
      key('k2'),
      response(body: bytes(20), storedAt: ago(const Duration(minutes: 2))),
    );
    await cache.write(
      key('k3'),
      response(body: bytes(20), storedAt: ago(const Duration(minutes: 3))),
    );
    final before = keys(['stale', 'k1', 'k2', 'k3']);
    expect(await keysOf(db), before);

    // The expiry rule removes stale, the count removes k3, and the byte bound
    // would remove k2: which SQLite refuses.
    await db.customStatement(
      'CREATE TRIGGER refuse_k2 BEFORE DELETE ON http_cache_entries '
      "WHEN old.key = '${key('k2')}' BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(cache.prune(maxEntries: 2), throwsA(anything));
    expect(await keysOf(db), before, reason: 'the first two rules are undone');

    await db.customStatement('DROP TRIGGER refuse_k2');
    await cache.prune(maxEntries: 2);
    expect(await keysOf(db), keys(['k1']));
  });

  test('without a clock a prune goes by the device\'s', () async {
    final cache = DriftHttpCacheStore(db);
    final real = DateTime.now();
    await cache.write(
      key('old'),
      response(
        body: [1],
        storedAt: real,
        expiresAt: real.subtract(const Duration(days: 8)),
      ),
    );
    await cache.write(
      key('new'),
      response(
        body: [1],
        storedAt: real,
        expiresAt: real.add(const Duration(days: 1)),
      ),
    );
    await cache.prune(maxEntries: 10);
    expect(await keysOf(db), keys(['new']));
  });

  test('a store with a negative bound is refused', () {
    expect(() => DriftHttpCacheStore(db, maxBytes: -1), throwsRangeError);
    expect(
      () => DriftHttpCacheStore(db, maxStale: const Duration(seconds: -1)),
      throwsArgumentError,
    );
    // Zero is a bound.
    expect(
      DriftHttpCacheStore(db, maxBytes: 0, maxStale: Duration.zero),
      isNotNull,
    );
  });

  test('the table is indexed by the time a response was stored', () async {
    final indexes = await db
        .customSelect("PRAGMA index_list('http_cache_entries')")
        .get();
    expect(
      indexes.map((row) => row.read<String>('name')),
      contains('http_cache_entries_stored_at_ms'),
    );
    final columns = await db
        .customSelect("PRAGMA index_info('http_cache_entries_stored_at_ms')")
        .get();
    expect(columns.map((row) => row.read<String>('name')), ['stored_at_ms']);
  });

  test('a prune gives the room of the bodies it removed back to the system', () async {
    final dir = Directory.systemTemp.createTempSync('sky_data_cache_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'cache.db');
    final file = AppDatabase.open(File(path));
    addTearDown(file.close); // tear-downs run last first: closed, then deleted
    final cache = DriftHttpCacheStore(file, clock: () => now);
    for (var i = 0; i < 8; i++) {
      await cache.write(
        key('big$i'),
        response(
          body: bytes(mib),
          storedAt: ago(Duration(minutes: i)),
        ),
      );
    }

    /// The size of the main file, once a checkpoint has moved the WAL into it.
    Future<int> mainFileSize() async {
      await file.customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();
      return File(path).lengthSync();
    }

    expect(await mainFileSize(), greaterThan(8 * mib));

    await cache.prune(maxEntries: 1);

    expect(await keysOf(file), keys(['big0']));
    expect(await mainFileSize(), lessThan(2 * mib), reason: 'one body left');
  });

  test('totalBytes is the bodies together, and clear empties the store, which '
      'goes on working', () async {
    final cache = cacheOf();
    expect(await cache.totalBytes(), 0);
    await cache.clear();
    await cache.write(key('a'), response(body: bytes(100)));
    await cache.write(key('b'), response(body: bytes(28)));
    await cache.write(key('empty'), response(body: bytes(0)));
    expect(await cache.totalBytes(), 128);

    // A response that arrives while the clear runs is kept or goes; the store
    // takes the next one all the same.
    final clear = cache.clear();
    expect(await cache.read(key('b')), anyOf(isNull, isNotNull));
    await clear;
    expect(await keysOf(db), isEmpty);
    expect(await cache.totalBytes(), 0);

    await cache.write(key('c'), response(body: bytes(5)));
    expect((await cache.read(key('c')))!.body, hasLength(5));
    expect(await cache.totalBytes(), 5);
  });

  test('a clear gives all the room back, more than one step of it', () async {
    final dir = Directory.systemTemp.createTempSync('sky_data_cache_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'cache.db');
    final file = AppDatabase.open(File(path));
    addTearDown(file.close);
    final cache = DriftHttpCacheStore(file, clock: () => now);
    for (var i = 0; i < 20; i++) {
      await cache.write(key('big$i'), response(body: bytes(mib)));
    }

    await cache.clear();

    await file.customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();
    expect(File(path).lengthSync(), lessThan(mib));
  });

  test(
    'reading and writing 1 MiB responses keeps the isolate responsive',
    () async {
      final file = openFile('gap.db');
      final cache = DriftHttpCacheStore(file, clock: () => now);
      final body = bytes(mib);
      // The first query starts the database's isolate: not part of the work.
      expect(await cache.read(key('nothing')), isNull);

      CachedResponse? read;
      final gap = await lowestMaxHold(() async {
        for (var i = 0; i < 6; i++) {
          await cache.write(
            key('big$i'),
            response(
              body: body,
              storedAt: ago(Duration(minutes: i)),
            ),
          );
        }
        read = await cache.read(key('big5'));
        await cache.prune(maxEntries: 3);
      });
      expect(gap, lessThan(kFrameBudget));
      expect(read!.body, hasLength(mib));
      expect(await cache.read(key('big0')), isNotNull);
      expect(await cache.read(key('big3')), isNull);
    },
  );
}
