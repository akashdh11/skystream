// Where "For you" keeps the list of a profile (batch 2, part E): one row beside
// the web's answers, for thirty days. Every title is made up.
import 'dart:convert' show utf8;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart';
import 'package:sky_net/sky_net.dart' show CachedResponse;

final _at = DateTime.utc(2026, 12, 28, 9);

final _list = ForYouList(
  reckonedAt: _at,
  seeds: const {'0123456789abcdef', 'fedcba9876543210'},
  fromHistory: true,
  titles: const [
    ForYouTitle(
      kind: TmdbKind.movie,
      id: 603,
      name: 'ಒಂದು ಚಿತ್ರ',
      posterUrl: 'https://img.test/603.jpg',
      year: 2020,
    ),
    ForYouTitle(
      kind: TmdbKind.tv,
      id: 9,
      name: 'A series',
      posterUrl: 'https://img.test/9.jpg',
    ),
  ],
);

void main() {
  late AppDatabase db;
  late ForYouStore store;

  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
    store = ForYouStore(db);
  });

  Future<void> keep(String body) => DriftHttpCacheStore(db).write(
    kForYouRow,
    CachedResponse(
      statusCode: 200,
      headers: const {},
      body: utf8.encode(body),
      storedAt: _at,
      expiresAt: _at.add(kForYouKept),
    ),
  );

  test(
    'there is none at first, and then the one that was written last',
    () async {
      expect(await store.read(now: _at), isNull);
      await store.write(ForYouList(reckonedAt: _at, seeds: const {}));
      await store.write(_list);
      expect(await store.read(now: _at), _list);
      expect(await store.totalBytes(), greaterThan(0));
    },
  );

  test('an empty list is a list too', () async {
    final none = ForYouList(reckonedAt: _at, seeds: const {'0123456789abcdef'});
    await store.write(none);
    expect(await store.read(now: _at), none);
  });

  test('after thirty days it is worth nothing', () async {
    await store.write(_list);
    expect(await store.read(now: _at.add(kForYouKept)), _list);
    expect(
      await store.read(now: _at.add(kForYouKept + const Duration(seconds: 1))),
      isNull,
    );
  });

  test(
    'what can not be read is no list, and a title that can not is left out',
    () async {
      await keep('{"version": 1');
      expect(await store.read(now: _at), isNull);
      await keep('{"version": 2, "at": 1, "seeds": [], "titles": []}');
      expect(await store.read(now: _at), isNull);
      await keep(
        '{"version": 1, "at": 1, "seeds": ["a", 5], "titles": [7, '
        '{"kind": "person", "id": 1, "name": "x", "poster": "y"}, '
        '{"kind": "tv", "id": 2, "name": "x", "poster": "y", "year": "z"}]}',
      );
      final read = await store.read(now: _at);
      expect(read!.seeds, {'a'});
      expect(read.titles.single.key, 'tv/2');
      expect(read.titles.single.year, isNull);
    },
  );

  test('"Clear cache" takes it, by the table and by itself', () async {
    await store.write(_list);
    await DriftHttpCacheStore(db).clear();
    expect(await store.read(now: _at), isNull);

    await store.write(_list);
    await store.clear();
    expect(await store.read(now: _at), isNull);
    expect(await store.totalBytes(), 0);
  });
}
