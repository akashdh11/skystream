import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_net/testing.dart';

void main() {
  test('MemoryHttpCacheStore passes the shared conformance checks', () async {
    await checkHttpCacheStoreConformance(MemoryHttpCacheStore.new);
  });
  test('prune keeps the newest maxEntries by storedAt', () async {
    final store = MemoryHttpCacheStore();
    for (var i = 0; i < 5; i++) {
      await store.write(
        'k$i',
        _entry(storedAt: DateTime.utc(2026, 1, 1, 0, i)),
      );
    }
    await store.prune(maxEntries: 2);
    expect(await store.read('k0'), isNull);
    expect(await store.read('k4'), isNotNull);
    expect(await store.read('k3'), isNotNull);
  });

  // The cases below pin what the two above leave open.

  test('prune goes by storedAt, not by the order of the writes', () async {
    final store = MemoryHttpCacheStore();
    // Written out of order, so that a prune that kept the first two writes,
    // the last two writes or the two oldest entries would keep the wrong pair.
    for (final (key, minute) in [('c', 2), ('a', 0), ('b', 1), ('d', 3)]) {
      await store.write(key, _entry(storedAt: _minute(minute)));
    }
    await store.prune(maxEntries: 2);
    expect(await store.read('d'), isNotNull);
    expect(await store.read('c'), isNotNull);
    expect(await store.read('b'), isNull);
    expect(await store.read('a'), isNull);
  });
  test('prune with room to spare removes nothing', () async {
    final store = MemoryHttpCacheStore();
    for (var i = 0; i < 3; i++) {
      await store.write('k$i', _entry(storedAt: _minute(i)));
    }
    await store.prune(maxEntries: 3);
    await store.prune(maxEntries: 1000);
    for (var i = 0; i < 3; i++) {
      expect(await store.read('k$i'), isNotNull, reason: 'k$i');
    }
  });
  test('prune with a maxEntries of 0 or less empties the store', () async {
    for (final maxEntries in [0, -1]) {
      final store = MemoryHttpCacheStore();
      for (var i = 0; i < 3; i++) {
        await store.write('k$i', _entry(storedAt: _minute(i)));
      }
      await store.prune(maxEntries: maxEntries);
      for (var i = 0; i < 3; i++) {
        expect(
          await store.read('k$i'),
          isNull,
          reason: 'k$i after prune(maxEntries: $maxEntries)',
        );
      }
    }
  });
  test(
    'among entries with one storedAt, prune drops the one written first',
    () async {
      final store = MemoryHttpCacheStore();
      for (var i = 0; i < 5; i++) {
        await store.write('k$i', _entry(storedAt: _minute(0)));
      }
      await store.prune(maxEntries: 3);
      expect(await store.read('k0'), isNull);
      expect(await store.read('k1'), isNull);
      for (final key in ['k2', 'k3', 'k4']) {
        expect(await store.read(key), isNotNull, reason: key);
      }
    },
  );
  test('a rewritten key counts by its new storedAt', () async {
    final store = MemoryHttpCacheStore();
    await store.write('k0', _entry(storedAt: _minute(0)));
    await store.write('k1', _entry(storedAt: _minute(1)));
    await store.write('k0', _entry(storedAt: _minute(2)));
    await store.prune(maxEntries: 1);
    expect((await store.read('k0'))?.storedAt, _minute(2));
    expect(await store.read('k1'), isNull);
  });
  test('an expired entry is still read, and survives a prune', () async {
    // Freshness is the interceptor's job, not the store's.
    final store = MemoryHttpCacheStore();
    await store.write(
      'old',
      _entry(storedAt: DateTime.utc(2020), expiresAt: DateTime.utc(2020, 1, 2)),
    );
    expect(await store.read('old'), isNotNull);
    await store.prune(maxEntries: 10);
    expect(await store.read('old'), isNotNull);
  });
  test('two stores do not share their entries', () async {
    final a = MemoryHttpCacheStore();
    final b = MemoryHttpCacheStore();
    await a.write('k', _entry(storedAt: _minute(0)));
    expect(await b.read('k'), isNull);
  });
}

DateTime _minute(int minute) => DateTime.utc(2026, 1, 1, 0, minute);

CachedResponse _entry({required DateTime storedAt, DateTime? expiresAt}) =>
    CachedResponse(
      statusCode: 200,
      headers: const {
        'content-type': ['application/json'],
      },
      body: Uint8List.fromList([1, 2, 3]),
      storedAt: storedAt,
      expiresAt: expiresAt ?? storedAt.add(const Duration(hours: 1)),
    );
