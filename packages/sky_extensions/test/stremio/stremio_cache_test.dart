// The answer cache alone (plan 2G-4, Ruling 2G-6): v2's times, least
// recently used first out, the two bounds, and an add-on's invalidation.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show RamClass;
import 'package:sky_extensions/src/stremio/stremio_cache.dart';

/// A clock that stands still until a test moves it.
final class _Time {
  DateTime now = DateTime(2026, 11, 13, 12);

  late final clock = Clock(() => now);
}

void main() {
  const catalog = StremioAnswerKind.catalog;

  Uri at(String address) => Uri.parse(address);

  StremioAnswerCache cacheOf({
    int entries = 100,
    int bytes = 1 << 20,
    _Time? time,
  }) => StremioAnswerCache(
    limits: StremioCacheLimits(entries: entries, bytes: bytes),
    clock: (time ?? _Time()).clock,
  );

  /// The value kept for [address], or null.
  Object? valueAt(
    StremioAnswerCache cache,
    String address, {
    StremioAnswerKind kind = catalog,
  }) => switch (cache.read(kind, at(address))) {
    StremioFound(:final value) => value,
    StremioAbsent() => 'absent',
    null => null,
  };

  test("each kind keeps v2's time", () {
    expect(
      {for (final kind in StremioAnswerKind.values) kind: kind.ttl},
      {
        StremioAnswerKind.manifest: const Duration(hours: 6),
        StremioAnswerKind.catalog: const Duration(minutes: 15),
        StremioAnswerKind.meta: const Duration(minutes: 45),
        StremioAnswerKind.stream: const Duration(minutes: 5),
        StremioAnswerKind.subtitles: const Duration(minutes: 30),
        StremioAnswerKind.imdb: const Duration(hours: 12),
        StremioAnswerKind.directory: const Duration(hours: 3),
      },
    );
  });

  test('the limits follow the RAM class: 128, 256 or 512 answers, and 4, 8 '
      'or 16 MiB', () {
    final limits = {
      for (final ramClass in RamClass.values)
        ramClass: StremioCacheLimits.forRamClass(ramClass),
    };
    expect(
      {
        for (final MapEntry(:key, :value) in limits.entries)
          key: (value.entries, value.bytes),
      },
      {
        RamClass.low: (128, 4 * 1024 * 1024),
        RamClass.mid: (256, 8 * 1024 * 1024),
        RamClass.high: (512, 16 * 1024 * 1024),
      },
    );
  });

  // The final review's M1: the objects a kept answer holds weigh more than
  // its body, by kind (streams 2.8 to 5.4 times, catalogs 1.6).
  test('each kind weighs its body so many times: a stream 4, a meta, a '
      'catalog or subtitles 2, any other 1', () {
    expect(
      {for (final kind in StremioAnswerKind.values) kind: kind.weightPerByte},
      {
        StremioAnswerKind.manifest: 1,
        StremioAnswerKind.catalog: 2,
        StremioAnswerKind.meta: 2,
        StremioAnswerKind.stream: 4,
        StremioAnswerKind.subtitles: 2,
        StremioAnswerKind.imdb: 1,
        StremioAnswerKind.directory: 1,
      },
    );
  });

  // The final review's M3: eight 8 MiB answers parsed at once on a low
  // device could pass spec §7's peak.
  test('the body cap follows the RAM class: 4 MiB on a low device, 8 on a '
      'mid or high one', () {
    expect(
      {
        for (final ramClass in RamClass.values)
          ramClass: StremioCacheLimits.forRamClass(ramClass).bodyBytes,
      },
      {
        RamClass.low: 4 * 1024 * 1024,
        RamClass.mid: 8 * 1024 * 1024,
        RamClass.high: 8 * 1024 * 1024,
      },
    );
    expect(
      const StremioCacheLimits(entries: 1, bytes: 1).bodyBytes,
      8 * 1024 * 1024,
      reason: "the port's cap unless given",
    );
  });

  test('an answer reads back, found or absent, under its kind and address '
      'alone', () {
    final cache = cacheOf()
      ..write(
        catalog,
        at('https://a.invalid/x/catalog/movie/top.json'),
        const StremioFound('films'),
        weight: 10,
      )
      ..write(
        StremioAnswerKind.meta,
        at('https://a.invalid/x/meta/movie/tt1.json'),
        const StremioAbsent<Never>(),
        weight: 64,
      );
    expect(
      valueAt(cache, 'https://a.invalid/x/catalog/movie/top.json'),
      'films',
    );
    expect(
      valueAt(
        cache,
        'https://a.invalid/x/meta/movie/tt1.json',
        kind: StremioAnswerKind.meta,
      ),
      'absent',
    );
    // Another kind at the same address is another answer.
    expect(
      valueAt(
        cache,
        'https://a.invalid/x/catalog/movie/top.json',
        kind: StremioAnswerKind.imdb,
      ),
      isNull,
    );
    expect(
      valueAt(cache, 'https://a.invalid/x/catalog/movie/other.json'),
      isNull,
    );
    expect((cache.length, cache.bytes), (2, 74));
  });

  test('a write replaces the answer at its address, and its weight', () {
    final cache = cacheOf()
      ..write(
        catalog,
        at('https://a.invalid/x/c.json'),
        const StremioFound(1),
        weight: 10,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/c.json'),
        const StremioFound(2),
        weight: 30,
      );
    expect(valueAt(cache, 'https://a.invalid/x/c.json'), 2);
    expect((cache.length, cache.bytes), (1, 30));
  });

  test("an answer expires at its kind's time from its write", () {
    final time = _Time();
    final cache = cacheOf(time: time)
      ..write(
        catalog,
        at('https://a.invalid/x/c.json'),
        const StremioFound(1),
        weight: 10,
      )
      ..write(
        StremioAnswerKind.manifest,
        at('https://a.invalid/x/m.json'),
        const StremioFound(2),
        weight: 10,
      );
    time.now = time.now.add(
      const Duration(minutes: 15) - const Duration(microseconds: 1),
    );
    expect(valueAt(cache, 'https://a.invalid/x/c.json'), 1);
    time.now = time.now.add(const Duration(microseconds: 1));
    expect(valueAt(cache, 'https://a.invalid/x/c.json'), isNull);
    expect((cache.length, cache.bytes), (1, 10), reason: 'it is dropped');
    // A manifest keeps its six hours.
    expect(
      valueAt(
        cache,
        'https://a.invalid/x/m.json',
        kind: StremioAnswerKind.manifest,
      ),
      2,
    );
  });

  test('the least recently used goes first: a read makes an answer the most '
      'recently used', () {
    final cache = cacheOf(entries: 2)
      ..write(
        catalog,
        at('https://a.invalid/x/a.json'),
        const StremioFound('a'),
        weight: 1,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/b.json'),
        const StremioFound('b'),
        weight: 1,
      );
    expect(valueAt(cache, 'https://a.invalid/x/a.json'), 'a');
    cache.write(
      catalog,
      at('https://a.invalid/x/c.json'),
      const StremioFound('c'),
      weight: 1,
    );
    expect(valueAt(cache, 'https://a.invalid/x/b.json'), isNull);
    expect(valueAt(cache, 'https://a.invalid/x/a.json'), 'a');
    expect(valueAt(cache, 'https://a.invalid/x/c.json'), 'c');
  });

  test('the least recently used goes first: a write makes an answer the most '
      'recently used', () {
    final cache = cacheOf(entries: 2)
      ..write(
        catalog,
        at('https://a.invalid/x/a.json'),
        const StremioFound('a'),
        weight: 1,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/b.json'),
        const StremioFound('b'),
        weight: 1,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/a.json'),
        const StremioFound('a2'),
        weight: 1,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/c.json'),
        const StremioFound('c'),
        weight: 1,
      );
    expect(valueAt(cache, 'https://a.invalid/x/b.json'), isNull);
    expect(valueAt(cache, 'https://a.invalid/x/a.json'), 'a2');
    expect(valueAt(cache, 'https://a.invalid/x/c.json'), 'c');
  });

  test('the entry bound evicts', () {
    final cache = cacheOf(entries: 3);
    for (var i = 0; i < 5; i++) {
      cache.write(
        catalog,
        at('https://a.invalid/x/$i.json'),
        StremioFound(i),
        weight: 1,
      );
    }
    expect(cache.length, 3);
    expect(
      [
        for (var i = 0; i < 5; i++)
          valueAt(cache, 'https://a.invalid/x/$i.json'),
      ],
      [null, null, 2, 3, 4],
    );
  });

  test('the byte bound evicts, until both bounds hold', () {
    final cache = cacheOf(bytes: 100)
      ..write(
        catalog,
        at('https://a.invalid/x/a.json'),
        const StremioFound('a'),
        weight: 40,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/b.json'),
        const StremioFound('b'),
        weight: 40,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/c.json'),
        const StremioFound('c'),
        weight: 40,
      );
    expect(valueAt(cache, 'https://a.invalid/x/a.json'), isNull);
    expect((cache.length, cache.bytes), (2, 80));
    cache.write(
      catalog,
      at('https://a.invalid/x/d.json'),
      const StremioFound('d'),
      weight: 90,
    );
    expect((cache.length, cache.bytes), (1, 90), reason: 'b and c both go');
    expect(valueAt(cache, 'https://a.invalid/x/d.json'), 'd');
  });

  test('an answer heavier than the whole byte bound is not kept, and evicts '
      'nothing, though it drops the answer it replaces', () {
    final cache = cacheOf(bytes: 100)
      ..write(
        catalog,
        at('https://a.invalid/x/a.json'),
        const StremioFound('a'),
        weight: 40,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/b.json'),
        const StremioFound('b'),
        weight: 40,
      )
      ..write(
        catalog,
        at('https://a.invalid/x/big.json'),
        const StremioFound('big'),
        weight: 101,
      );
    expect(valueAt(cache, 'https://a.invalid/x/big.json'), isNull);
    expect((cache.length, cache.bytes), (2, 80));
    cache.write(
      catalog,
      at('https://a.invalid/x/a.json'),
      const StremioFound('a-big'),
      weight: 101,
    );
    expect(valueAt(cache, 'https://a.invalid/x/a.json'), isNull);
    expect(valueAt(cache, 'https://a.invalid/x/b.json'), 'b');
  });

  test("invalidate drops the add-on's resource answers, under its base and "
      "the resource each one's kind names, and keeps every other", () {
    final cache = cacheOf();
    final kept = <(StremioAnswerKind, String)>[
      (StremioAnswerKind.manifest, 'https://a.invalid/x/manifest.json'),
      (
        StremioAnswerKind.imdb,
        'https://a.invalid/x/catalog/movie/top/search=a.json',
      ),
      (
        StremioAnswerKind.directory,
        'https://a.invalid/x/addonscollection.json',
      ),
      (catalog, 'https://a.invalid/xy/catalog/movie/top.json'),
      (StremioAnswerKind.meta, 'https://a.invalid/xy/meta/movie/tt1.json'),
      (catalog, 'https://b.invalid/x/catalog/movie/top.json'),
      // The resource comes from the answer's kind, not from its address.
      (catalog, 'https://a.invalid/x/meta/movie/tt1.json'),
    ];
    final dropped = <(StremioAnswerKind, String)>[
      (catalog, 'https://a.invalid/x/catalog/movie/top.json?k=v'),
      (StremioAnswerKind.meta, 'https://a.invalid/x/meta/movie/tt1.json'),
      (StremioAnswerKind.stream, 'https://a.invalid/x/stream/movie/tt1.json'),
      (
        StremioAnswerKind.subtitles,
        'https://a.invalid/x/subtitles/movie/tt1.json',
      ),
    ];
    for (final (kind, address) in [...kept, ...dropped]) {
      cache.write(kind, at(address), const StremioFound(1), weight: 1);
    }
    cache.invalidate('https://a.invalid/x/manifest.json?k=v');
    expect([
      for (final (kind, address) in dropped)
        valueAt(cache, address, kind: kind),
    ], everyElement(isNull));
    expect([
      for (final (kind, address) in kept) valueAt(cache, address, kind: kind),
    ], everyElement(1));
    expect((cache.length, cache.bytes), (kept.length, kept.length));
  });

  test("invalidating an add-on at a host's root leaves the answers of an "
      'add-on nested under it on that host', () {
    final cache = cacheOf()
      ..write(
        catalog,
        at('https://a.invalid/cfg/catalog/movie/top.json'),
        const StremioFound('nested'),
        weight: 1,
      )
      ..write(
        catalog,
        at('https://a.invalid/catalog/movie/top.json'),
        const StremioFound('root'),
        weight: 1,
      )
      ..invalidate('https://a.invalid/manifest.json');
    expect(
      valueAt(cache, 'https://a.invalid/cfg/catalog/movie/top.json'),
      'nested',
    );
    expect(valueAt(cache, 'https://a.invalid/catalog/movie/top.json'), isNull);
  });

  test('invalidate reaches answers whose address Uri wrote with a lower-case '
      'host', () {
    final cache = cacheOf()
      ..write(
        catalog,
        at('https://Addon.Invalid/x/catalog/movie/top.json'),
        const StremioFound(1),
        weight: 1,
      );
    expect(cache.length, 1);
    cache.invalidate('https://Addon.Invalid/x/manifest.json');
    expect(cache.length, 0);
  });

  test('clear empties it', () {
    final cache = cacheOf()
      ..write(
        catalog,
        at('https://a.invalid/x/a.json'),
        const StremioFound(1),
        weight: 10,
      )
      ..write(
        StremioAnswerKind.manifest,
        at('https://a.invalid/x/m.json'),
        const StremioFound(2),
        weight: 10,
      )
      ..clear();
    expect((cache.length, cache.bytes), (0, 0));
    expect(valueAt(cache, 'https://a.invalid/x/a.json'), isNull);
  });
}
