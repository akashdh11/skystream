// CountingImageCache on the host (plan 3B, Ruling 3B-27): the perf suites'
// image cache, which counts the loads that missed it, per key and per the
// loaded completer's debugLabel. The decode audit can't tell a re-decode from
// a cache hit (F§5.5); a miss is the cache calling the loader it is handed,
// and a hit calls none (F§3.4). The label, not the key, says which image a
// miss was: NfArtwork's key is a ResizeImageKey, which says nothing of its
// image, while its completer's label holds the URL and the resize (Ruling
// 3B-33, I4). So cache_cap_test tells a poster's re-decode from a backdrop's.
//
// It keeps each load's key with its label too (plan 3E, M4): Home's memory
// check counts each image held or shown once, the cache's own bytes and each
// live image the cache let go at its decode's size, so it asks Flutter's
// statusForKey of every key that loaded, whatever the cache has let go since.
// heldImagesOf is that count (Ruling 3E-57, M2), over constructed decode
// records here.
//
// The first, third, fourth and last cases hand a cache of their own loads the
// test makes, finishing some by hand. The second mounts the kit's artwork under
// this file's binding, whose image cache is a CountingImageCache, as
// PerfBinding's is, over a cache manager that never answers: a load's label
// is set as its loader returns, before any byte comes. Every address is
// synthetic.
import 'package:flutter/painting.dart'
    show
        BoxFit,
        ImageCache,
        ImageCacheStatus,
        ImageInfo,
        ImageStreamCompleter,
        ImageStreamListener,
        ResizeImage,
        ResizeImageKey,
        Size;
import 'package:flutter/widgets.dart' show Column, Image, Key, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show ArtworkDecodeRecord, ArtworkKind, NfArtwork;

import '../../integration_test/perf/support/counting_image_cache.dart';
import '../../integration_test/perf/support/held_images.dart';
import '../../integration_test/perf/support/kit_rail_screen.dart'
    show kitPerfApp;
import '../support/silent_cache_manager.dart';

/// The host's test binding with a CountingImageCache for its image cache, as
/// PerfBinding has: the kit's artwork loads through it. PaintingBinding makes
/// the cache once, as the binding is made (F§3.4).
final class _CountingBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  ImageCache createImageCache() => CountingImageCache();
}

/// A load the test hands a cache: a completer with [label] for its
/// debugLabel, which the test may finish by hand.
final class _Load extends ImageStreamCompleter {
  _Load(String? label) {
    debugLabel = label;
  }

  /// Gives the load its image, as a decode that ends does.
  void finish(ImageInfo image) => setImage(image);
}

/// The loader handed with a key the cache holds: a hit never calls it.
ImageStreamCompleter _noLoad() => fail('a hit calls no loader');

/// Lets go of everything [cache] holds, live images too, so nothing a case
/// loaded is still tracked after it.
void _forget(ImageCache cache) => cache
  ..clear()
  ..clearLiveImages();

void main() {
  // Made before any test, so that every testWidgets runs under it: a process
  // has one binding.
  final binding = _CountingBinding();

  test(
    'a load that misses is counted once per miss, per key and per its '
    "completer's debugLabel; a hit is not; and resetLoads clears both",
    () async {
      final cache = CountingImageCache();
      addTearDown(() => _forget(cache));
      const a = 'https://img.test/poster/a.png - Resized(200×300)';
      const b = 'https://img.test/poster/b.png - Resized(200×300)';

      // A miss: the cache calls the loader, and the key and the label of the
      // completer it gave each count once.
      final load = cache.putIfAbsent('a', () => _Load(a))! as _Load;
      expect(cache.loads, {'a': 1});
      expect(cache.loadsByLabel, {a: 1});

      // A hit calls no loader and counts nothing: the load while it is
      // pending; kept alive once it has its image, held by a listener as an
      // `Image` holds it; and live alone, once the cache has let go of it while
      // it is held.
      expect(cache.putIfAbsent('a', _noLoad), same(load), reason: 'pending');
      final held = ImageStreamListener((image, _) => image.dispose());
      final image = await createTestImage(width: 2, height: 3);
      load
        ..addListener(held)
        ..finish(ImageInfo(image: image));
      final kept = cache.statusForKey('a');
      expect((kept.pending, kept.keepAlive, kept.live), (false, true, true));
      expect(cache.putIfAbsent('a', _noLoad), same(load), reason: 'kept alive');
      cache.clear();
      final live = cache.statusForKey('a');
      expect((live.pending, live.keepAlive, live.live), (false, false, true));
      expect(cache.putIfAbsent('a', _noLoad), same(load), reason: 'live');
      expect(cache.loads, {'a': 1}, reason: 'three hits, none counted');
      expect(cache.loadsByLabel, {a: 1}, reason: 'three hits, none counted');

      // Let go and evicted, the image's next load misses: counted again, under
      // its key and under its label.
      load.removeListener(held);
      cache
        ..evict('a')
        ..putIfAbsent('a', () => _Load(a));
      expect(cache.loads, {'a': 2});
      expect(cache.loadsByLabel, {a: 2});

      // The two tallies count apart: another key with another label, and a
      // third key whose completer has the first one's label, as one image
      // fetched under two keys has.
      cache
        ..putIfAbsent('b', () => _Load(b))
        ..putIfAbsent('a again', () => _Load(a));
      expect(cache.loads, {'a': 2, 'b': 1, 'a again': 1});
      expect(cache.loadsByLabel, {a: 3, b: 1});

      // What a suite reads is a copy, which nothing changes: neither a later
      // miss nor a write.
      final loads = cache.loads;
      final labels = cache.loadsByLabel;
      cache
        ..evict('b')
        ..putIfAbsent('b', () => _Load(b));
      expect(loads, {'a': 2, 'b': 1, 'a again': 1});
      expect(labels, {a: 3, b: 1});
      expect(() => loads['c'] = 1, throwsUnsupportedError);
      expect(() => labels['c'] = 1, throwsUnsupportedError);

      // resetLoads clears both, and the next miss counts from nothing.
      cache.resetLoads();
      expect(cache.loads, isEmpty);
      expect(cache.loadsByLabel, isEmpty);
      cache
        ..evict('b')
        ..putIfAbsent('b', () => _Load(b));
      expect(cache.loads, {'b': 1});
      expect(cache.loadsByLabel, {b: 1});
    },
  );

  testWidgets("loadsByLabel counts a miss under the loaded completer's label, "
      "as an NfArtwork's poster and backdrop give it, so labels with /poster/ "
      'are told from labels with /backdrop/', (tester) async {
    final cache = binding.imageCache as CountingImageCache;
    void forgetAll() {
      _forget(cache);
      cache.resetLoads();
    }

    forgetAll();
    addTearDown(forgetAll);
    final host = SilentCacheManager();
    const base = 'http://127.0.0.1:8123';
    const posterUrl = '$base/poster/7.png';
    const backdropUrl = '$base/backdrop/7.png';
    const poster = NfArtwork(
      key: Key('poster'),
      url: posterUrl,
      kind: ArtworkKind.poster,
      width: 120,
      height: 180,
    );
    const posterAgain = NfArtwork(
      key: Key('poster again'),
      url: posterUrl,
      kind: ArtworkKind.poster,
      width: 120,
      height: 180,
    );
    const backdrop = NfArtwork(
      key: Key('backdrop'),
      url: backdropUrl,
      kind: ArtworkKind.backdrop,
      width: 320,
      height: 180,
    );
    Future<void> show(List<NfArtwork> art) => tester.pumpWidget(
      kitPerfApp(
        cacheManager: host,
        home: Column(children: art),
      ),
    );

    // The label of the artwork keyed [key]: its URL, and the decode its
    // ResizeImage asks for, which a profile build adds too (F§5.5).
    String labelOf(String key, String url) {
      final image =
          tester
                  .widget<Image>(
                    find.descendant(
                      of: find.byKey(Key(key)),
                      matching: find.byType(Image),
                    ),
                  )
                  .image
              as ResizeImage;
      return '$url - Resized(${image.width}×${image.height})';
    }

    // A miss each, one load each, under keys that are ResizeImageKeys.
    await show([poster, backdrop]);
    final posterLabel = labelOf('poster', posterUrl);
    final backdropLabel = labelOf('backdrop', backdropUrl);
    expect(host.askedUrls, [posterUrl, backdropUrl]);
    expect(cache.loads.values, [1, 1]);
    expect(cache.loads.keys, everyElement(isA<ResizeImageKey>()));
    expect(cache.loadsByLabel, {posterLabel: 1, backdropLabel: 1});

    // A poster of the same URL and box while the first one loads: a hit,
    // which asks for nothing and counts nothing.
    await show([poster, posterAgain, backdrop]);
    expect(host.askedUrls, [posterUrl, backdropUrl]);
    expect(cache.loadsByLabel, {posterLabel: 1, backdropLabel: 1});

    // Gone from the cache and shown again, the poster misses again, under its
    // label: a re-decode, which leaves the backdrop's count alone.
    await tester.pumpWidget(const SizedBox());
    _forget(cache);
    await show([poster]);
    expect(host.askedUrls, [posterUrl, backdropUrl, posterUrl]);
    expect(cache.loadsByLabel, {posterLabel: 2, backdropLabel: 1});

    // cache_cap_test's count: for each label that holds [part], its misses
    // beyond the first, summed (Ruling 3B-23).
    int beyondFirst(String part) => [
      for (final MapEntry(key: label, value: misses)
          in cache.loadsByLabel.entries)
        if (label.contains(part)) misses - 1,
    ].fold(0, (sum, misses) => sum + misses);
    expect(beyondFirst('/poster/'), 1);
    expect(beyondFirst('/backdrop/'), 0);
    await tester.pumpWidget(const SizedBox());
  });

  test("each load's key is kept with its label, and a live image the cache "
      'let go is told apart from one it holds', () async {
    final cache = CountingImageCache();
    addTearDown(() => _forget(cache));
    const a = 'https://img.test/poster/a.png - Resized(200×300)';
    const b = 'https://img.test/backdrop/b.png - Resized(960×540)';
    const c = 'https://img.test/poster/c.png - Resized(200×300)';
    // Three loads, each finished and held by a listener, as an Image holds
    // the picture it shows.
    final held = ImageStreamListener((image, _) => image.dispose());
    final loads = <String, _Load>{};
    for (final (key, label) in [('a', a), ('b', b), ('c', c)]) {
      final load = cache.putIfAbsent(key, () => _Load(label))! as _Load;
      final image = await createTestImage(width: 2, height: 3);
      load
        ..addListener(held)
        ..finish(ImageInfo(image: image));
      loads[key] = load;
    }
    // The loads still held let go at the end, before the cache forgets them.
    addTearDown(() {
      for (final load in loads.values) {
        load.removeListener(held);
      }
    });
    expect(cache.labelsByKey, {'a': a, 'b': b, 'c': c});

    // What Home's memory check counts beside the cache's own bytes: each key's
    // label whose image is live and no longer held by the cache.
    List<String> letGo() => [
      for (final MapEntry(:key, value: label) in cache.labelsByKey.entries)
        if (cache.statusForKey(key) case ImageCacheStatus(
          live: true,
          keepAlive: false,
        ))
          label,
    ];
    expect(letGo(), isEmpty, reason: 'the cache holds all three');

    // The cache lets go of one while a widget still shows it, as an eviction
    // over its cap does: it is live, not kept alive, and still kept here with
    // its label, beside two the cache holds.
    cache.evict('a', includeLive: false);
    final a1 = cache.statusForKey('a');
    final b1 = cache.statusForKey('b');
    expect((a1.keepAlive, a1.live), (false, true), reason: 'let go, shown');
    expect((b1.keepAlive, b1.live), (true, true), reason: 'held, shown');
    expect(cache.labelsByKey, {'a': a, 'b': b, 'c': c});
    expect(letGo(), [a]);

    // Then one is shown no more, and the cache clears what it holds, as the
    // trim does: every key is still kept with its label, the two still shown
    // told apart from the one that is gone.
    loads.remove('c')!.removeListener(held);
    cache.clear();
    final c2 = cache.statusForKey('c');
    expect((c2.pending, c2.keepAlive, c2.live), (false, false, false));
    expect(cache.labelsByKey, {'a': a, 'b': b, 'c': c});
    expect(letGo(), [a, b]);

    // A key that loads again keeps the label of its latest load.
    const cAgain = 'https://img.test/poster/c.png - Resized(400×600)';
    cache.putIfAbsent('c', () => _Load(cAgain));
    expect(cache.labelsByKey, {'a': a, 'b': b, 'c': cAgain});

    // What a suite reads is a copy, which nothing changes, and resetLoads
    // forgets the keys with the counts.
    final labels = cache.labelsByKey;
    expect(() => labels['d'] = '', throwsUnsupportedError);
    cache.resetLoads();
    expect(cache.labelsByKey, isEmpty);
    expect(labels, {'a': a, 'b': b, 'c': cAgain});
  });

  // Ruling 3E-57 (M2): memhome's figures, which the controller adds to each
  // step's PSS, counted from the M4 case's loads and the audit's records: the
  // cache's own bytes, and each live image the cache let go once, at its
  // latest decode's size, found by the URL its label begins with.
  test("heldImagesOf counts the cache's own bytes and each live image the "
      "cache let go, once, at its latest decode's size, found by its label's "
      'URL', () async {
    final cache = CountingImageCache();
    addTearDown(() => _forget(cache));
    const a = 'https://img.test/poster/a.png';
    const b = 'https://img.test/backdrop/b.png';
    const c = 'https://img.test/poster/c.png';
    final held = ImageStreamListener((image, _) => image.dispose());
    final loads = <String, _Load>{};
    for (final (key, url, resize) in [
      ('a', a, '200×300'),
      ('b', b, '960×540'),
      ('c', c, '200×300'),
    ]) {
      final load =
          cache.putIfAbsent(key, () => _Load('$url - Resized($resize)'))!
              as _Load;
      final image = await createTestImage(width: 2, height: 3);
      load
        ..addListener(held)
        ..finish(ImageInfo(image: image));
      loads[key] = load;
    }
    addTearDown(() {
      for (final load in loads.values) {
        load.removeListener(held);
      }
    });
    // The audit's records, oldest first: a's twice, its latest counting, and
    // a URL no load gave.
    ArtworkDecodeRecord decode(String url, double width, double height) =>
        ArtworkDecodeRecord(
          url: url,
          kind: ArtworkKind.poster,
          box: const Size(100, 150),
          devicePixelRatio: 2,
          fit: BoxFit.cover,
          decoded: Size(width, height),
        );
    final records = [
      decode(a, 100, 150),
      decode(b, 960, 540),
      decode(a, 200, 300),
      decode(c, 200, 300),
      decode('https://img.test/poster/elsewhere.png', 400, 600),
    ];
    const mib = 1 << 20;

    // All held: the cache's own bytes alone, and three live.
    var images = heldImagesOf(cache, records);
    expect(images.cacheMb, cache.currentSizeBytes / mib);
    expect(images.decodedMb, cache.currentSizeBytes / mib);
    expect(images.live, 3);

    // a let go while it shows: its latest decode added, once.
    cache.evict('a', includeLive: false);
    images = heldImagesOf(cache, records);
    expect(images.cacheMb, cache.currentSizeBytes / mib);
    expect(images.decodedMb, (cache.currentSizeBytes + 200 * 300 * 4) / mib);
    expect(images.live, 3);

    // c shown no more, then the cache cleared, as the trim clears it: a and
    // b at their decodes, c at nothing.
    loads.remove('c')!.removeListener(held);
    cache.clear();
    images = heldImagesOf(cache, records);
    expect(images.cacheMb, 0);
    expect(images.decodedMb, (200 * 300 * 4 + 960 * 540 * 4) / mib);
    expect(images.live, 2);
  });

  // Ruling 3H-43 (the final review's I1): memhome's kept figure, the bytes of
  // the images the cache keeps and nothing shows, as the posters of a rail
  // lever 1 let go, kept for a scroll back (1F Ruling 18). Each counts once,
  // at its latest decode's size, found by the URL its label begins with.
  test("heldImagesOf's keptMb counts each image the cache keeps that is no "
      "longer live, at its latest decode's size: not one live and kept, nor "
      'one live and let go', () async {
    final cache = CountingImageCache();
    addTearDown(() => _forget(cache));
    const shown = 'https://img.test/poster/shown.png';
    const kept = 'https://img.test/poster/kept.png';
    const letGo = 'https://img.test/backdrop/let-go.png';
    final held = ImageStreamListener((image, _) => image.dispose());
    final loads = <String, _Load>{};
    for (final (key, url, resize) in [
      ('shown', shown, '200×300'),
      ('kept', kept, '200×300'),
      ('let-go', letGo, '960×540'),
    ]) {
      final load =
          cache.putIfAbsent(key, () => _Load('$url - Resized($resize)'))!
              as _Load;
      final image = await createTestImage(width: 2, height: 3);
      load
        ..addListener(held)
        ..finish(ImageInfo(image: image));
      loads[key] = load;
    }
    addTearDown(() {
      for (final load in loads.values) {
        load.removeListener(held);
      }
    });
    // The audit's records, oldest first: the kept image's twice, its latest
    // counting.
    ArtworkDecodeRecord decode(String url, double width, double height) =>
        ArtworkDecodeRecord(
          url: url,
          kind: ArtworkKind.poster,
          box: const Size(100, 150),
          devicePixelRatio: 2,
          fit: BoxFit.cover,
          decoded: Size(width, height),
        );
    final records = [
      decode(kept, 100, 150),
      decode(shown, 200, 300),
      decode(kept, 400, 600),
      decode(letGo, 960, 540),
    ];
    const mib = 1 << 20;

    // All three shown and kept: nothing kept that doesn't show.
    expect(heldImagesOf(cache, records).keptMb, 0);

    // One shown no more, which the cache keeps; one let go while it shows.
    loads.remove('kept')!.removeListener(held);
    cache.evict('let-go', includeLive: false);
    expect(
      [
        for (final key in ['shown', 'kept', 'let-go'])
          (cache.statusForKey(key).keepAlive, cache.statusForKey(key).live),
      ],
      [(true, true), (true, false), (false, true)],
      reason: 'live and kept, kept alone, live alone',
    );
    final images = heldImagesOf(cache, records);
    expect(images.keptMb, 400 * 600 * 4 / mib);
    expect(images.cacheMb, cache.currentSizeBytes / mib);
    expect(images.decodedMb, (cache.currentSizeBytes + 960 * 540 * 4) / mib);
    expect(images.live, 2);
  });

  test('a miss whose completer has no label counts under the empty label', () {
    final cache = CountingImageCache();
    addTearDown(() => _forget(cache));
    cache
      ..putIfAbsent('a', () => _Load(null))
      ..putIfAbsent('b', () => _Load(null));
    expect(cache.loads, {'a': 1, 'b': 1});
    expect(cache.loadsByLabel, {'': 2});
  });

  // The 3B-12a review's M2 (Ruling 3B-63): a loader that throws gives no
  // completer and decodes nothing, so nothing is counted, under its key or
  // under a label. Counted before the loader ran, the key would count with no
  // label beside it, and the two maps would disagree.
  test('a loader that throws counts nothing, under its key or a label', () {
    final cache = CountingImageCache();
    addTearDown(() => _forget(cache));
    final errors = <Object>[];
    final given = cache.putIfAbsent(
      'a',
      () => throw StateError('no load'),
      onError: (error, _) => errors.add(error),
    );
    expect(given, isNull);
    expect(errors, [isA<StateError>()]);
    expect([cache.loads, cache.loadsByLabel], [isEmpty, isEmpty]);
  });
}
