// The Nuvio runtime's memory (plan 2E-6): the result cache (Ruling 2E-12),
// its key, and the TMDB ids' memo (Ruling 2E-13). The result cache's four
// cases are v2's (`test/core/nuvio/nuvio_test.dart`, "scraper result cache"),
// over keys of the new shape.

import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart' show sha1;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show RamClass, SubtitleFile;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/src/nuvio/nuvio_cache.dart';
import 'package:sky_extensions/src/nuvio/nuvio_models.dart';

void main() {
  /// One stream at [url].
  NuvioStream stream(String url) => NuvioStream(url: url, title: 'T');

  /// The scraper [scraperId] of the repository at [repo], at [version].
  NuvioScraper scraper(
    String scraperId, {
    String repo = 'https://repo.test/manifest.json',
    String version = '1.0.0',
  }) => NuvioScraper(
    repositoryUrl: repo,
    scraperId: scraperId,
    name: scraperId.toUpperCase(),
    version: version,
    filename: '$scraperId.js',
  );

  /// The key of scraper `s`'s answer for the movie [id].
  NuvioResultKey key(
    String id, {
    String scraperId = 's',
    Map<String, Object?> settings = const {},
  }) => nuvioResultKey(
    scraper(scraperId),
    id: id,
    type: 'movie',
    settings: settings,
  );

  group("the result cache's byte budget (the final review's M2)", () {
    test('a stream weighs 2 bytes a code unit of its text, every field\'s, '
        'and 64 bytes for the rest', () {
      expect(nuvioStreamsWeight(const []), 0);
      expect(nuvioStreamsWeight([NuvioStream(url: 'abc')]), 2 * 3 + 64);
      final full = NuvioStream(
        url: 'u1',
        title: 't',
        name: 'n',
        quality: 'q',
        size: 's',
        language: 'l',
        provider: 'p',
        type: 'y',
        infoHash: 'i',
        headers: const {'Hh': 'vv'},
        subtitles: [SubtitleFile(url: 'su', label: 'sl', lang: 'en')],
        scraperName: 'sc',
      );
      // 2 + 8 single letters + 4 of the header + 6 of the subtitle + 2, and
      // what was read out of them: "n · t", and the quality, which says no
      // height.
      expect((full.ownText, full.qualityWords), ('n · t', 'q'));
      expect(nuvioStreamsWeight([full]), 2 * (22 + 5 + 1) + 64);
      // A title that is all the text there is weighs once.
      expect(nuvioStreamsWeight([stream('abc')]), 2 * (3 + 1) + 64);
      // One the player gets without its scraper's name weighs with it.
      final named = NuvioStream(
        url: 'abc',
        title: 'UHD Flicks · Film',
        scraperName: 'UHD Flicks',
      );
      expect(named.playerTitle, 'Film');
      expect(nuvioStreamsWeight([named]), 2 * (3 + 17 + 10 + 4) + 64);
      // A surrogate pair is two code units.
      expect(nuvioStreamsWeight([NuvioStream(url: '😀')]), 2 * 2 + 64);
      expect(
        nuvioStreamsWeight([full, NuvioStream(url: 'abc')]),
        (2 * 28 + 64) + (2 * 3 + 64),
      );
    });

    test('4, 8 or 16 MiB by RAM class, as Stremio\'s answer cache', () {
      expect(nuvioResultCacheBytes(RamClass.low), 4 * 1024 * 1024);
      expect(nuvioResultCacheBytes(RamClass.mid), 8 * 1024 * 1024);
      expect(nuvioResultCacheBytes(RamClass.high), 16 * 1024 * 1024);
      expect(NuvioResultCache().maxBytes, 4 * 1024 * 1024);
    });

    test('the least recently used go until both bounds hold', () {
      // Each answer below weighs 1,000 bytes: 468 code units and a stream.
      List<NuvioStream> weighing1000(String tag) => [
        NuvioStream(url: tag.padRight(468, '.')),
      ];
      expect(nuvioStreamsWeight(weighing1000('a')), 1000);
      final cache = NuvioResultCache(maxBytes: 3500);
      for (final tag in ['a', 'b', 'c']) {
        cache.store(key(tag), weighing1000(tag));
      }
      expect(cache.bytes, 3000);
      // A hit makes a the youngest; d then pushes out b, the oldest.
      expect(cache.lookup(key('a')), isNotNull);
      cache.store(key('d'), weighing1000('d'));
      expect(cache.keys.map((k) => k.id), ['c', 'a', 'd']);
      expect(cache.bytes, 3000);
      // One of 2,000 bytes pushes out the two oldest.
      cache.store(key('e'), [NuvioStream(url: 'e'.padRight(968, '.'))]);
      expect(cache.keys.map((k) => k.id), ['d', 'e']);
      expect(cache.bytes, 3000);
      // The count bound still holds beside it.
      final counted = NuvioResultCache(maxEntries: 2, maxBytes: 1 << 20);
      for (final tag in ['a', 'b', 'c']) {
        counted.store(key(tag), weighing1000(tag));
      }
      expect(counted.keys.map((k) => k.id), ['b', 'c']);
      expect(counted.bytes, 2000);
    });

    test('an answer heavier than the whole budget is not kept, and pushes out '
        'nothing', () {
      final cache = NuvioResultCache(maxBytes: 1000);
      cache.store(key('a'), [stream('http://a')]);
      final before = cache.bytes;
      cache.store(key('huge'), [NuvioStream(url: 'h' * 1000)]);
      expect(cache.lookup(key('huge')), isNull);
      expect(cache.keys.map((k) => k.id), ['a']);
      expect(cache.bytes, before);
      // Its own earlier answer goes, as a store of the key replaces it.
      cache.store(key('a'), [NuvioStream(url: 'h' * 1000)]);
      expect(cache.length, 0);
      expect(cache.bytes, 0);
    });

    test('what goes gives its weight back: expiry, a dropped scraper, '
        'clear', () {
      var now = DateTime(2026);
      final cache = NuvioResultCache(clock: Clock(() => now));
      cache.store(key('a'), [stream('http://a')]);
      cache.store(key('b', scraperId: 't'), [stream('http://b')]);
      final one = nuvioStreamsWeight([stream('http://a')]);
      expect(cache.bytes, 2 * one);
      now = now.add(const Duration(minutes: 11));
      expect(cache.lookup(key('a')), isNull);
      expect(cache.bytes, one, reason: 'the expired read gave its weight back');
      now = DateTime(2026);
      cache.dropScraper(scraper('t').id, isShared: false);
      expect(cache.bytes, 0);
      cache.store(key('c'), [stream('http://c')]);
      cache.clear();
      expect(cache.bytes, 0);
    });
  });

  group('the result cache (v2: one entry per scraper, title, season, '
      'episode and settings, bounded, expired entries dropped on write)', () {
    test('expired entries are evicted on write, not merely ignored', () {
      var now = DateTime(2026);
      final cache = NuvioResultCache(
        ttl: const Duration(minutes: 10),
        clock: Clock(() => now),
      );

      for (var i = 0; i < 5; i++) {
        cache.store(key('old-$i'), [stream('http://old/$i')]);
      }
      expect(cache.length, 5);

      now = now.add(const Duration(minutes: 11));
      expect(cache.lookup(key('old-0')), isNull, reason: 'past the ttl');

      cache.store(key('new'), [stream('http://new')]);
      expect(
        cache.length,
        1,
        reason: 'the five stale entries should be gone, not just unreadable',
      );
    });

    test('the newest maxEntries survive; the map never exceeds it', () {
      final cache = NuvioResultCache(maxEntries: 4);
      for (var i = 0; i < 40; i++) {
        cache.store(key('k$i'), [stream('http://$i')]);
        expect(cache.length, lessThanOrEqualTo(4));
      }
      expect(cache.length, 4);
      expect(cache.lookup(key('k39')), isNotNull);
      expect(cache.lookup(key('k0')), isNull);
    });

    test('a hit is least-recently-used, not least-recently-written', () {
      final cache = NuvioResultCache(maxEntries: 3);
      cache.store(key('a'), [stream('http://a')]);
      cache.store(key('b'), [stream('http://b')]);
      cache.store(key('c'), [stream('http://c')]);

      expect(cache.lookup(key('a')), isNotNull); // touch the oldest write
      cache.store(key('d'), [stream('http://d')]);

      expect(cache.lookup(key('a')), isNotNull, reason: 'used most recently');
      expect(cache.lookup(key('b')), isNull, reason: 'genuinely the coldest');
    });

    test('refreshing an entry evicts nobody', () {
      final cache = NuvioResultCache(maxEntries: 3);
      cache.store(key('a'), [stream('http://a')]);
      cache.store(key('b'), [stream('http://b')]);
      cache.store(key('c'), [stream('http://c')]);

      // A scraper re-run overwrites its own key: one entry in, one out, so it
      // must not cost an unrelated entry its place.
      cache.store(key('c'), [stream('http://c2')]);

      expect(cache.length, 3);
      expect(cache.lookup(key('a')), isNotNull, reason: 'not the one written');
      expect(cache.lookup(key('c'))!.single.url, 'http://c2');
    });

    test("v2's bounds: 120 entries for 10 minutes", () {
      final cache = NuvioResultCache();
      expect(cache.maxEntries, 120);
      expect(cache.ttl, const Duration(minutes: 10));
    });

    test('an entry just short of the ttl still answers, and one at it '
        'misses', () {
      var now = DateTime(2026);
      final cache = NuvioResultCache(clock: Clock(() => now));
      cache.store(key('a'), [stream('http://a')]);
      now = now.add(const Duration(minutes: 9, seconds: 59));
      expect(cache.lookup(key('a')), isNotNull);
      now = now.add(const Duration(seconds: 1));
      expect(cache.lookup(key('a')), isNull);
    });

    test("dropScraper drops every answer of that scraper, and of another "
        "repository's with its id only where they share settings", () {
      final cache = NuvioResultCache();
      final here = nuvioResultKey(
        scraper('s'),
        id: '1',
        type: 'movie',
        settings: const {},
      );
      final there = nuvioResultKey(
        scraper('s', repo: 'https://other.test/manifest.json'),
        id: '1',
        type: 'movie',
        settings: const {},
      );
      final other = key('1', scraperId: 't');
      cache
        ..store(here, [stream('http://a')])
        ..store(there, [stream('http://b')])
        ..store(other, [stream('http://c')]);
      cache.dropScraper(here.scraper, isShared: false);
      expect(cache.keys, [there, other]);
      cache.store(here, [stream('http://a')]);
      cache.dropScraper(here.scraper, isShared: true);
      expect(cache.keys, [other]);
      cache.clear();
      expect(cache.length, 0);
    });
  });

  group("the key (Ruling 2E-12): the scraper, the title, the version, and "
      "the settings' hash, never the settings", () {
    test('two maps in different key orders, at every depth, share an '
        'entry', () {
      final cache = NuvioResultCache();
      cache.store(
        key(
          '603',
          settings: {
            'debridKey': 'x',
            'quality': {'max': '1080p', 'min': '480p'},
            'langs': [
              {'b': 2, 'a': 1},
            ],
          },
        ),
        [stream('http://kept')],
      );
      final found = cache.lookup(
        key(
          '603',
          settings: {
            'langs': [
              {'a': 1, 'b': 2},
            ],
            'quality': {'min': '480p', 'max': '1080p'},
            'debridKey': 'x',
          },
        ),
      );
      expect(found?.single.url, 'http://kept');
    });

    test("the hash is the SHA-1 of the settings' JSON with sorted keys", () {
      expect(
        nuvioSettingsHash({'b': 2, 'a': 1}),
        '${sha1.convert(utf8.encode('{"a":1,"b":2}'))}',
      );
      expect(nuvioSettingsHash(const {}), '${sha1.convert(utf8.encode('{}'))}');
    });

    test('other settings, another version, another season or episode, '
        'another scraper: another entry', () {
      final base = nuvioResultKey(
        scraper('s'),
        id: '1',
        type: 'tv',
        season: 1,
        episode: 2,
        settings: const {'k': 'a'},
      );
      expect(
        base,
        nuvioResultKey(
          scraper('s'),
          id: '1',
          type: 'tv',
          season: 1,
          episode: 2,
          settings: const {'k': 'a'},
        ),
      );
      for (final other in [
        nuvioResultKey(
          scraper('s'),
          id: '1',
          type: 'tv',
          season: 1,
          episode: 2,
          settings: const {'k': 'b'},
        ),
        nuvioResultKey(
          scraper('s', version: '1.0.1'),
          id: '1',
          type: 'tv',
          season: 1,
          episode: 2,
          settings: const {'k': 'a'},
        ),
        nuvioResultKey(
          scraper('s'),
          id: '1',
          type: 'tv',
          season: 1,
          episode: 3,
          settings: const {'k': 'a'},
        ),
        nuvioResultKey(
          scraper('t'),
          id: '1',
          type: 'tv',
          season: 1,
          episode: 2,
          settings: const {'k': 'a'},
        ),
      ]) {
        expect(other, isNot(base));
      }
    });

    test('a key holds no settings value, only its hash', () {
      final held = nuvioResultKey(
        scraper('s'),
        id: '603',
        type: 'movie',
        settings: const {'debridKey': 's3cr3t'},
      );
      expect('$held', isNot(contains('s3cr3t')));
      expect(held.settings, nuvioSettingsHash(const {'debridKey': 's3cr3t'}));
    });
  });

  test("a Nuvio id's scraper id is what follows its first /", () {
    final id = ExtensionIds.nuvio('https://repo.test/manifest.json', 'a/b:c');
    expect(nuvioScraperIdOf(id), 'a/b:c');
  });

  group("the TMDB ids' memo (Ruling 2E-13)", () {
    test('it holds 256, the least recently used going first', () {
      final memo = NuvioIdMemo();
      expect(memo.maxEntries, 256);
      for (var i = 0; i < 256; i++) {
        memo.store('tt$i', 'movie', '$i');
      }
      expect(memo.length, 256);
      // A hit makes tt0 the youngest: tt1 is now the coldest.
      expect(memo.lookup('tt0', 'movie'), '0');
      memo.store('tt256', 'movie', '256');
      expect(memo.length, 256);
      expect(memo.lookup('tt0', 'movie'), '0');
      expect(memo.lookup('tt1', 'movie'), isNull);
      expect(memo.lookup('tt256', 'movie'), '256');
    });

    test('an id is kept by its type: a show and a film are told apart', () {
      final memo = NuvioIdMemo()..store('tt1', 'tv', '7');
      expect(memo.lookup('tt1', 'tv'), '7');
      expect(memo.lookup('tt1', 'movie'), isNull);
      memo.clear();
      expect(memo.lookup('tt1', 'tv'), isNull);
    });
  });
}
