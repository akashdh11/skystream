import 'dart:async' show Completer;
import 'dart:typed_data' show Uint8List;

import 'package:file/file.dart' show File;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show FileInfo, FileResponse;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry;
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';
import '../support/kit_harness.dart';

void main() {
  // The image cache outlives a test, and what these tests count is in it.
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  /// The brief's first test, for any motion setting and text direction: the
  /// page is covered for a second, lets its picture go, and has it back, from
  /// the disk cache, when it is uncovered.
  Future<void> releasedAndBack(
    WidgetTester tester, {
    bool reduceMotion = false,
    TextDirection direction = TextDirection.ltr,
  }) async {
    final cache = await scoped(
      tester,
      coverablePage(posterArtwork),
      reduceMotion: reduceMotion,
      direction: direction,
    );
    await settle(tester);
    await tester.pumpAndSettle();
    final key = await provider(tester).obtainKey(ImageConfiguration.empty);
    await tester.tap(find.text('cover'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(
      [
        artworkImage().evaluate().length,
        PaintingBinding.instance.imageCache.containsKey(key),
      ],
      [0, false],
    );
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await settle(tester);
    expect(
      [
        artworkImage().evaluate().length,
        tester.widget<Image>(artworkImage()).opacity!.value,
        cache.requests.length,
      ],
      [1, 1.0, 2],
    );
  }

  testWidgets(
    'released under a covering route, back on pop with no fade',
    (tester) => releasedAndBack(tester),
  );

  // A paused `Image` leaves the image cache's `live` set with nobody listening,
  // which a guard on `live` would take for a picture that is shown.
  testWidgets(
    'released under a covering route, back on pop with no fade, under Reduce Motion',
    (tester) => releasedAndBack(tester, reduceMotion: true),
  );

  testWidgets(
    'released under a covering route, back on pop with no fade, right to left',
    (tester) => releasedAndBack(tester, direction: TextDirection.rtl),
  );

  testWidgets(
    'covered for less than a second: nothing is released or fetched again',
    (tester) async {
      final cache = await scoped(tester, coverablePage(posterArtwork));
      await settle(tester);
      await tester.tap(find.text('cover'));
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect([artworkImage().evaluate().length, cache.requests.length], [1, 1]);
    },
  );

  testWidgets(
    'a hidden copy never evicts an image a visible copy still shows',
    (tester) async {
      final cache = await scoped(tester, coverablePage(posterArtwork));
      await settle(tester);
      final key = await provider(tester).obtainKey(ImageConfiguration.empty);
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              builder: (_) => const Center(child: posterArtwork),
            ),
          );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(
        [
          PaintingBinding.instance.imageCache.statusForKey(key).live,
          find.byType(Image, skipOffstage: false).evaluate().length,
          cache.requests.length,
        ],
        [true, 1, 1],
      ); // the hidden copy let go; the visible one kept the decoded image
    },
  );

  testWidgets(
    'a see-through route over the page releases nothing (the page stays visible)',
    (tester) async {
      await scoped(tester, coverablePage(posterArtwork));
      await settle(tester);
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            PageRouteBuilder<void>(
              opaque: false,
              pageBuilder: (_, _, _) => const SizedBox(),
            ),
          );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(artworkImage(), findsOneWidget);
    },
  );

  testWidgets(
    'mounted hidden: nothing is fetched until it shows; unmounting leaves no timer',
    (tester) async {
      final cache = await scoped(
        tester,
        const TickerMode(enabled: false, child: posterArtwork),
      );
      await settle(tester);
      expect(
        [
          cache.requests,
          find.byType(Image, skipOffstage: false).evaluate().length,
        ],
        [isEmpty, 0],
      );
      await pumpKit(tester, const SizedBox());
      expect(
        find.byType(NfArtwork),
        findsNothing,
      ); // flutter_test fails the test if the 1 s Timer is still pending
    },
  );

  testWidgets(
    'a hidden copy never evicts an image a visible copy still shows, under Reduce Motion too',
    (tester) async {
      // Under Reduce Motion a visible `Image` stops listening after its first
      // frame, so what the image cache calls live says nothing of what is
      // shown, and only the count of visible artwork can tell (1F Ruling 2).
      final cache = await scoped(
        tester,
        coverablePage(posterArtwork),
        reduceMotion: true,
      );
      await settle(tester);
      final key = await provider(tester).obtainKey(ImageConfiguration.empty);
      navigatorOf(tester).push(
        MaterialPageRoute<void>(
          builder: (_) => const Center(child: posterArtwork),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(
        [
          PaintingBinding.instance.imageCache.containsKey(key),
          find.byType(Image, skipOffstage: false).evaluate().length,
          cache.requests.length,
        ],
        [true, 1, 1],
      );
    },
  );

  testWidgets(
    'a box that changes before its first frame leaves no decode behind',
    (tester) async {
      // 1F Ruling 18: the first decode is still on its way when the box grows,
      // and the image cache's own listener would carry it to the end.
      final width = ValueNotifier(300.0);
      await scoped(
        tester,
        growingSlot(width),
        preset: FormFactorPreset.desktop,
      );
      final oldKey = await provider(tester).obtainKey(ImageConfiguration.empty);
      width.value = 340;
      await tester.pump();
      await settle(tester);
      final newKey = await provider(tester).obtainKey(ImageConfiguration.empty);
      expect(
        [
          newKey == oldKey,
          PaintingBinding.instance.imageCache.containsKey(newKey),
          PaintingBinding.instance.imageCache.statusForKey(oldKey).untracked,
        ],
        [false, true, true],
      );
    },
  );

  group('what is released, and what is not', () {
    testWidgets(
      'a load still on its way when the artwork is released is dropped, and lands nowhere',
      (tester) async {
        // The cache manager holds the load back until the test lets it go, so the
        // load is pending when the artwork is released: the image cache listens
        // to it for itself, which makes it live without anything showing it.
        final gate = await realCompleter<void>(tester);
        final read = await realCompleter<void>(tester);
        final cache = _HeldCacheManager(
          gate.future,
          read,
          files: {
            u: [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(tester, coverablePage(posterArtwork), reuse: cache);
        final key = await provider(tester).obtainKey(ImageConfiguration.empty);
        expect(imageCache.statusForKey(key).pending, isTrue);
        await coverFor(tester);
        expect(imageCache.statusForKey(key).untracked, isTrue);
        // The file comes, and the load reads it: what the test waits for, so that
        // what it finds afterwards is the load's doing and not the work that
        // never came.
        gate.complete();
        await settle(tester, until: () => read.isCompleted);
        expect(
          read.isCompleted,
          isTrue,
          reason: 'the load never read its file',
        );
        // What is left of the load is the decode, which it skips for want of a
        // listener, in a few turns of real time. A load that was not dropped
        // would land in the first of these rounds, and is found in it.
        for (var round = 0; round < 10; round++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
          expect(
            [
              imageCache.liveImageCount,
              imageCache.pendingImageCount,
              imageCache.currentSize,
            ],
            [0, 0, 0],
            reason: 'round $round: something landed',
          );
        }
        expect(
          [
            imageCache.statusForKey(key).untracked,
            imageCache.liveImageCount,
            imageCache.pendingImageCount,
            imageCache.currentSize,
            cache.requests.length,
          ],
          [true, 0, 0, 0, 1],
        );
      },
    );

    for (final reduceMotion in [false, true]) {
      testWidgets('a release frees the cache entry and every Dart handle on the decoded image, in the frames it asks for'
          '${reduceMotion ? ', under Reduce Motion' : ''}', (tester) async {
        // What it reads is the Dart side: the open handles of the `ui.Image`. The
        // covered page's own layers keep the last picture it painted until it
        // paints again, and that is outside this view (1F Ruling 25;
        // rendering/object.dart `_skippedPaintingOnLayer`).
        await scoped(
          tester,
          coverablePage(posterArtwork),
          reduceMotion: reduceMotion,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        final picture = shownRaw(tester).image!;
        expect(picture.debugGetOpenHandleStackTraces(), isNotEmpty);
        await tester.tap(find.text('cover'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        // The cache lets go of its hold on the picture in a callback after the
        // next frame, and nothing else would draw one on a page that is still:
        // the release asks for it.
        while (tester.binding.hasScheduledFrame) {
          await tester.pump();
        }
        expect(picture.debugGetOpenHandleStackTraces(), isEmpty);
      });
    }

    testWidgets('a released artwork keeps its box and shows the surface', (
      tester,
    ) async {
      await scoped(
        tester,
        coverablePage(
          const NfArtwork(
            url: u,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
            fallbackTitle: 'Hollow Peak',
          ),
        ),
      );
      await settle(tester);
      await coverFor(tester);
      final box = find.descendant(
        of: find.byType(NfArtwork, skipOffstage: false),
        matching: find.byType(SizedBox, skipOffstage: false),
        skipOffstage: false,
      );
      final surface = find.byKey(
        const ValueKey<String>('nf.surface'),
        skipOffstage: false,
      );
      expect(surface, findsOneWidget);
      // The title is for artwork that has no URL: this one is waiting for its.
      expect(
        find.descendant(
          of: find.byType(NfArtwork, skipOffstage: false),
          matching: find.byType(Text, skipOffstage: false),
          skipOffstage: false,
        ),
        findsNothing,
      );
      expect(
        [
          tester.widget<SizedBox>(box.first).width,
          tester.widget<SizedBox>(box.first).height,
          (tester.widget<DecoratedBox>(surface).decoration as BoxDecoration)
              .color,
        ],
        [112.0, 168.0, const Color(0xFF141414)],
      );
    });

    testWidgets('NfArtwork.expand is released, and made anew, as well', (
      tester,
    ) async {
      final cache = await scoped(
        tester,
        coverablePage(
          const SizedBox(
            width: 112,
            height: 168,
            child: NfArtwork.expand(url: u, kind: ArtworkKind.poster),
          ),
        ),
      );
      await settle(tester);
      await tester.pumpAndSettle();
      final key = await provider(tester).obtainKey(ImageConfiguration.empty);
      await coverFor(tester);
      expect(
        [artworkImage().evaluate().length, imageCache.containsKey(key)],
        [0, false],
      );
      navigatorOf(tester).pop();
      await tester.pump();
      await settle(tester);
      expect(
        [
          artworkImage().evaluate().length,
          tester.widget<Image>(artworkImage()).opacity!.value,
          cache.requests.length,
        ],
        [1, 1.0, 2],
      );
    });
  });

  group('when it is visible again', () {
    testWidgets(
      'the surface is whole while it loads again, and none is under the picture when it comes',
      (tester) async {
        await scoped(tester, coverablePage(posterArtwork));
        await settle(tester);
        await tester.pumpAndSettle();
        await coverFor(tester);
        navigatorOf(tester).pop();
        await tester.pump();
        // Loading again: the surface, whole, and no picture yet.
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        expect(artworkRender(tester), isNot(paints..drawImageRect()));
        await settle(tester);
        // The URL was shown before: no fade, and so no surface under it.
        expect(artworkRender(tester), isNot(paints..rect()));
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      },
    );

    testWidgets(
      'a logo leaves its box empty while it is hidden and while it loads again, and comes back whole',
      (tester) async {
        // Plan 3S, Task 3S-1a: a hero's logo, whose backdrop shows behind it.
        await scoped(tester, coverablePage(logoArtwork));
        await settle(tester);
        await tester.pumpAndSettle();
        await coverFor(tester);
        expect(
          [
            artworkImage().evaluate().length,
            find
                .byKey(
                  const ValueKey<String>('nf.surface'),
                  skipOffstage: false,
                )
                .evaluate()
                .length,
          ],
          [0, 0],
        );
        navigatorOf(tester).pop();
        await tester.pump();
        expect(artworkRender(tester), paintsNothing);
        expect(tester.getSize(find.byType(NfArtwork)), const Size(300, 140));
        await settle(tester);
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      },
    );

    testWidgets(
      'a copy that kept the image makes it show at once, with no new fetch',
      (tester) async {
        final cache = await scoped(tester, coverablePage(posterArtwork));
        await settle(tester);
        navigatorOf(tester).push(
          MaterialPageRoute<void>(
            builder: (_) => const Center(child: posterArtwork),
          ),
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        navigatorOf(tester).pop();
        await tester.pumpAndSettle();
        expect(
          [
            artworkImage().evaluate().length,
            tester.widget<Image>(artworkImage()).opacity!.value,
            cache.requests.length,
          ],
          [1, 1.0, 1],
        );
        expect(artworkRender(tester), isNot(paints..rect()));
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      },
    );
  });

  group('a box change', () {
    testWidgets(
      'evicts the decode it left, and a new URL or an unmount leaves its own',
      (tester) async {
        final width = ValueNotifier(300.0);
        final url = ValueNotifier(u);
        final cache = await cacheFor(tester, [u, otherUrl]);
        // Whether the first decode is in the cache as each frame paints: after
        // the build and the layout that decide, and before what follows a frame.
        Object? first;
        final seen = <bool>[];
        await scoped(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([width, url]),
            builder: (c, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: width.value,
                  height: width.value * 1.5,
                  child: NfArtwork.expand(
                    url: url.value,
                    kind: ArtworkKind.poster,
                  ),
                ),
                CustomPaint(
                  size: const Size(1, 1),
                  painter: _Probe(() {
                    final key = first;
                    if (key != null) seen.add(imageCache.containsKey(key));
                  }),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.desktop,
          reuse: cache,
        );
        int? decoded() => shownRaw(tester).image?.width;
        await settle(tester);
        first = await provider(tester).obtainKey(ImageConfiguration.empty);
        expect(imageCache.containsKey(first), isTrue);
        // The same URL in another box: the decode that was left goes, after
        // the frame that moved off it. That frame painted with it still there.
        width.value = 340;
        await tester.pump();
        expect(
          [seen.isNotEmpty && seen.last, imageCache.containsKey(first)],
          [true, false],
        );
        expect(imageCache.statusForKey(first).untracked, isTrue);
        await settle(tester, until: () => decoded() == provider(tester).width);
        final grown = await provider(tester)
            .obtainKey(ImageConfiguration.empty);
        expect(imageCache.containsKey(grown), isTrue);
        // Another URL: the decode it leaves stays, for a rail scrolled back.
        url.value = otherUrl;
        await tester.pump();
        await settle(tester);
        final other = await provider(tester)
            .obtainKey(ImageConfiguration.empty);
        expect(
          [imageCache.containsKey(grown), imageCache.containsKey(other)],
          [true, true],
        );
        // A dispose too: the hero's next turn finds it.
        await pumpKit(tester, const SizedBox());
        expect(
          [imageCache.containsKey(grown), imageCache.containsKey(other)],
          [true, true],
        );
      },
    );

    testWidgets('leaves the decode that another visible copy still shows', (
      tester,
    ) async {
      final width = ValueNotifier(300.0);
      // Under Reduce Motion the other copy's image is not listened to, so the
      // count of visible artwork is all that can tell that it is shown.
      await scoped(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            growingSlot(width),
            growingSlot(ValueNotifier(300.0)), // a slot that stays
          ],
        ),
        preset: FormFactorPreset.desktop,
        reduceMotion: true,
      );
      await settle(tester);
      final key = await artworkKey(tester);
      expect(await artworkKey(tester, 1), key);
      width.value = 340;
      await tester.pump();
      await settle(tester);
      expect(
        [imageCache.containsKey(key), await artworkKey(tester) == key],
        [true, false],
      );
    });
  });

  group('the registry', () {
    testWidgets(
      'counts the artwork that holds a key: visible, or hidden and inside its second',
      (tester) async {
        final shown = ValueNotifier(true);
        await scoped(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              posterArtwork,
              hideable(shown, posterArtwork),
              const TickerMode(enabled: false, child: posterArtwork),
            ],
          ),
        );
        final key = await artworkKey(tester);
        expect(ArtworkRegistry.attachedCount, 3);
        // The third was mounted hidden: it shows nothing, and holds nothing.
        expect(ArtworkRegistry.holderCount(key), 2);
        shown.value = false;
        await tester.pump();
        // Hidden, and inside its second: it still shows its picture, and holds
        // the key until its own release (1F Ruling 24).
        expect(ArtworkRegistry.holderCount(key), 2);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        // Its second is over: it let go, and holds nothing.
        expect(ArtworkRegistry.holderCount(key), 1);
        shown.value = true;
        await tester.pump();
        expect(ArtworkRegistry.holderCount(key), 2);
        await pumpKit(tester, const SizedBox());
        expect(
          [ArtworkRegistry.holderCount(key), ArtworkRegistry.attachedCount],
          [0, 0],
        );
      },
    );

    testWidgets('an eviction that evicts nothing asks for no frame', (
      tester,
    ) async {
      await scoped(tester, posterArtwork);
      await settle(tester);
      await tester.pumpAndSettle();
      final key = await artworkKey(tester);
      // A key that the cache does not have, and one that a visible artwork
      // holds: nothing is evicted, and no frame is asked for.
      ArtworkRegistry.evictUnheld(Object());
      ArtworkRegistry.evictUnheld(key);
      expect(
        [tester.binding.hasScheduledFrame, imageCache.containsKey(key)],
        [false, true],
      );
    });

    testWidgets(
      'cacheTracks says whether the image cache tracks the key of a provider',
      (tester) async {
        final cache = await cacheFor(tester, [u]);
        final provider = NfArtworkImage(u, cacheManager: cache);
        expect(ArtworkRegistry.cacheTracks(provider), isFalse); // not asked for
        final stream = provider.resolve(ImageConfiguration.empty);
        final listener = ImageStreamListener((info, _) => info.dispose());
        stream.addListener(listener);
        expect(ArtworkRegistry.cacheTracks(provider), isTrue); // loading
        // Decoded, with nothing listening to it: the image cache keeps it, and
        // it is not loading and not live.
        for (var i = 0; i < 100; i++) {
          if (imageCache.statusForKey(provider).keepAlive) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(); // each step of a load waits for a frame
        }
        expect(imageCache.statusForKey(provider).keepAlive, isTrue);
        stream.removeListener(listener);
        expect(
          [
            ArtworkRegistry.cacheTracks(provider),
            imageCache.statusForKey(provider).pending,
            imageCache.statusForKey(provider).live,
          ],
          [true, false, false],
        );
        imageCache.evict(provider);
        expect(ArtworkRegistry.cacheTracks(provider), isFalse); // let go of
      },
    );

    testWidgets('an artwork whose box is empty holds nothing', (tester) async {
      final width = ValueNotifier(112.0);
      await scoped(tester, growingSlot(width, height: 168));
      final key = await artworkKey(tester);
      expect(ArtworkRegistry.holderCount(key), 1);
      width.value = 0;
      await tester.pump();
      expect(ArtworkRegistry.holderCount(key), 0);
      width.value = 112;
      await tester.pump();
      expect(ArtworkRegistry.holderCount(key), 1);
    });

    testWidgets(
      'releaseNow lets every hidden artwork go at once, and no visible one',
      (tester) async {
        final shown = ValueNotifier(true);
        final cache = await cacheFor(tester, [u, otherUrl]);
        await scoped(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              posterArtwork,
              hideable(
                shown,
                const NfArtwork(
                  url: otherUrl,
                  kind: ArtworkKind.poster,
                  width: 112,
                  height: 168,
                ),
              ),
            ],
          ),
          reuse: cache,
        );
        await settle(tester);
        final visibleKey = await artworkKey(tester);
        final hiddenKey = await artworkKey(tester, 1);
        shown.value = false;
        await tester.pump(); // hidden: its second starts
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          artworkImageAt(1),
          findsOneWidget,
        ); // inside the second: not let go
        ArtworkRegistry.releaseNow();
        await tester.pump();
        expect(
          [
            artworkImageAt(0).evaluate().length,
            artworkImageAt(1).evaluate().length,
          ],
          [1, 0],
        );
        expect(
          [
            imageCache.containsKey(visibleKey),
            imageCache.containsKey(hiddenKey),
          ],
          [true, false],
        );
        // Its timer is gone with it (flutter_test fails a test that leaves one),
        // and it is made anew when it shows again.
        shown.value = true;
        await tester.pump();
        await settle(tester);
        expect(
          [artworkImageAt(1).evaluate().length, cache.requestedUrls],
          [
            1,
            [u, otherUrl, otherUrl],
          ],
        );
      },
    );
  });

  group('when it lets go', () {
    testWidgets(
      'a second after it is hidden to the millisecond, and in the frame after: the surface first, then the eviction',
      (tester) async {
        final shown = ValueNotifier(true);
        await scoped(tester, hideable(shown, posterArtwork));
        await settle(tester);
        await tester.pumpAndSettle(); // the fade is over: the page is at rest
        final key = await provider(tester).obtainKey(ImageConfiguration.empty);
        shown.value = false;
        await tester.pump();
        // Time passes without a frame: the timer has not run out, so nothing
        // has been asked for.
        await tester.binding.delayed(const Duration(milliseconds: 999));
        expect(
          [tester.binding.hasScheduledFrame, artworkImage().evaluate().length],
          [false, 1],
        );
        // It runs out, and the artwork asks for the frame that builds its
        // surface. The eviction comes after that frame, which lets go of the
        // `Image`.
        await tester.binding.delayed(const Duration(milliseconds: 1));
        expect(
          [
            tester.binding.hasScheduledFrame,
            artworkImage().evaluate().length,
            imageCache.containsKey(key),
          ],
          [true, 1, true],
        );
        await tester.pump();
        expect(
          [artworkImage().evaluate().length, imageCache.containsKey(key)],
          [0, false],
        );
      },
    );

    testWidgets(
      'mounted hidden, it fetches nothing until it shows, and then fades in as a first decode does',
      (tester) async {
        final shown = ValueNotifier(false);
        final cache = await scoped(tester, hideable(shown, posterArtwork));
        await settle(tester);
        expect(
          [cache.requests, artworkImage().evaluate().length],
          [isEmpty, 0],
        );
        shown.value = true;
        await tester.pump();
        await settle(tester);
        expect(
          [
            cache.requests.length,
            artworkImage().evaluate().length,
            tester.widget<Image>(artworkImage()).opacity!.value,
          ],
          [1, 1, lessThan(1)],
        );
        await tester.pumpAndSettle();
        expect(tester.widget<Image>(artworkImage()).opacity!.value, 1.0);
      },
    );

    testWidgets(
      'a URL that changes while it is hidden is the one it shows when it is visible again',
      (tester) async {
        final shown = ValueNotifier(true);
        final url = ValueNotifier(u);
        final cache = await cacheFor(tester, [u, otherUrl]);
        await scoped(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([shown, url]),
            builder: (c, _) => TickerMode(
              enabled: shown.value,
              child: NfArtwork(
                url: url.value,
                kind: ArtworkKind.poster,
                width: 112,
                height: 168,
              ),
            ),
          ),
          reuse: cache,
        );
        await settle(tester);
        shown.value = false;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(artworkImage().evaluate().length, 0);
        url.value = otherUrl;
        await tester.pump();
        expect(
          [artworkImage().evaluate().length, cache.requests.length],
          [0, 1],
        ); // still hidden: nothing is fetched for it
        shown.value = true;
        await tester.pump();
        await settle(tester);
        // Another URL is a first decode of its own: it fades in.
        expect(
          [
            cache.requestedUrls,
            artworkImage().evaluate().length,
            tester.widget<Image>(artworkImage()).opacity!.value,
          ],
          [
            [u, otherUrl],
            1,
            lessThan(1),
          ],
        );
      },
    );
  });

  group('the timer and the tree', () {
    testWidgets('hidden, then unmounted within the second: no timer is left', (
      tester,
    ) async {
      final shown = ValueNotifier(true);
      await scoped(tester, hideable(shown, posterArtwork));
      await settle(tester);
      shown.value = false;
      await tester.pump(); // hidden: its second starts
      await tester.pump(const Duration(milliseconds: 300));
      await pumpKit(tester, const SizedBox());
      expect(
        find.byType(NfArtwork),
        findsNothing,
      ); // flutter_test fails the test if the 1 s Timer is still pending
    });

    testWidgets(
      'an artwork that unmounts stops listening to the mode it was in',
      (tester) async {
        final shown = ValueNotifier(true);
        final present = ValueNotifier(true);
        await scoped(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([shown, present]),
            builder: (c, _) => TickerMode(
              enabled: shown.value,
              child: present.value ? posterArtwork : const SizedBox(),
            ),
          ),
        );
        await settle(tester);
        present.value = false;
        await tester.pump();
        expect(find.byType(NfArtwork), findsNothing);
        // The mode goes off, and no one is left to start a timer for it
        // (flutter_test fails a test that leaves one).
        shown.value = false;
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets(
      'hidden, then visible again within the second: nothing is released',
      (tester) async {
        final shown = ValueNotifier(true);
        final cache = await scoped(tester, hideable(shown, posterArtwork));
        await settle(tester);
        for (var i = 0; i < 3; i++) {
          shown.value = false;
          await tester.pump(); // hidden: its second starts
          await tester.pump(const Duration(milliseconds: 900));
          shown.value = true;
          await tester.pump();
        }
        await tester.pump(const Duration(seconds: 2));
        expect(
          [artworkImage().evaluate().length, cache.requests.length],
          [1, 1],
        );
      },
    );

    testWidgets(
      'a change of the mode that leaves it hidden starts no second timer',
      (tester) async {
        final shown = ValueNotifier(true);
        final force = ValueNotifier(false);
        await scoped(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([shown, force]),
            builder: (c, _) => TickerMode(
              enabled: shown.value,
              forceFrames: force.value,
              child: posterArtwork,
            ),
          ),
        );
        await settle(tester);
        await tester.pumpAndSettle();
        shown.value = false;
        await tester.pump(); // hidden: its second starts
        await tester.pump(const Duration(milliseconds: 300));
        // The mode changes, and the artwork is as hidden as it was.
        force.value = true;
        await tester.pump();
        // Visible again: that second is over, with whatever it started.
        shown.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        shown.value = false;
        await tester.pump(); // hidden again: a second of its own starts
        // 1.1 s after the first time it was hidden, and 0.5 s into this one.
        await tester.pump(const Duration(milliseconds: 500));
        expect(artworkImage().evaluate().length, 1);
        await tester.pump(const Duration(milliseconds: 500));
        expect(artworkImage().evaluate().length, 0);
      },
    );

    testWidgets(
      'an artwork that moves into a hidden subtree is released there',
      (tester) async {
        final key = GlobalKey();
        final inside = ValueNotifier(false);
        final cache = await scoped(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: inside,
            builder: (c, hidden, _) {
              final moved = KeyedSubtree(key: key, child: posterArtwork);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TickerMode(
                    enabled: true,
                    child: hidden ? const SizedBox() : moved,
                  ),
                  TickerMode(
                    enabled: false,
                    child: hidden ? moved : const SizedBox(),
                  ),
                ],
              );
            },
          ),
        );
        await settle(tester);
        final before = tester.state(find.byType(NfArtwork));
        inside.value = true;
        await tester.pump();
        expect(identical(tester.state(find.byType(NfArtwork)), before), isTrue);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(
          [artworkImage().evaluate().length, cache.requests.length],
          [0, 1],
        );
        // And back out of it: made anew.
        inside.value = false;
        await tester.pump();
        await settle(tester);
        expect(
          [artworkImage().evaluate().length, cache.requests.length],
          [1, 2],
        );
      },
    );
  });
}

/// Calls [onPaint] each time it paints: a way to look at the world at one point
/// of a frame, after its build and its layout and before what follows the frame.
class _Probe extends CustomPainter {
  _Probe(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_Probe oldDelegate) => true;
}

/// A cache manager that holds every answer back until [gate] opens, and then
/// answers as the fake does, with a file that completes [read] once its bytes
/// have been read: the point of the load that the test waits for.
class _HeldCacheManager extends ScriptedArtworkCacheManager {
  _HeldCacheManager(this.gate, this.read, {super.files});

  final Future<void> gate;
  final Completer<void> read;

  @override
  Stream<FileResponse>? streamFor(
    String url,
    Map<String, String>? headers,
  ) async* {
    await gate;
    await for (final response in fakeStream(url, headers: headers)) {
      yield response is FileInfo
          ? FileInfo(
              _SignalsRead(response.file, read),
              response.source,
              response.validTill,
              response.originalUrl,
            )
          : response;
    }
  }
}

/// A file that completes [read] when its bytes have been read. Only `length` and
/// `readAsBytes` are answered: they are all that a provider asks of a file.
class _SignalsRead extends Fake implements File {
  _SignalsRead(this._file, this._read);

  final File _file;
  final Completer<void> _read;

  @override
  Future<int> length() => _file.length();

  @override
  Future<Uint8List> readAsBytes() async {
    final bytes = await _file.readAsBytes();
    if (!_read.isCompleted) _read.complete();
    return bytes;
  }
}
