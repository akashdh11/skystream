import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show FileResponse, HttpExceptionWithStatus;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry;
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';

/// Whether the artwork on screen paints a picture: a failed one builds no
/// `Image`, and has no `RawImage` to read.
bool pictureShown() => find
    .byType(RawImage)
    .evaluate()
    .any((element) => (element.widget as RawImage).image != null);

void main() {
  // The image cache outlives a test, and what these tests count is in it.
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  group('a failed artwork', () {
    testWidgets(
      'a failed artwork is not released, and fetches nothing when shown again',
      (tester) async {
        // Flutter's `Image` asks for a failed URL again whenever its
        // dependencies change, a `TickerMode` among them, so a failed artwork
        // builds no `Image` (1F Ruling 22).
        final cache = await scoped(
          tester,
          coverablePage(
            const NfArtwork(
              url: missingUrl,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
            ),
          ),
        );
        await settle(tester);
        final glyph = find.byIcon(NfIcons.imageOff, skipOffstage: false);
        expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
        await coverFor(tester, after: const Duration(seconds: 2));
        // Throughout the cover: the failed placeholder, and no second request.
        expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
        // Letting go of every hidden artwork at once leaves it alone too.
        ArtworkRegistry.releaseNow();
        await tester.pump();
        expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
        navigatorOf(tester).pop();
        await tester.pump();
        await settle(tester);
        expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
      },
    );

    testWidgets(
      'onFailed is told of each failed decision once, after the frame that takes it in, which shows the surface and no broken picture',
      (tester) async {
        // Plan 3S, Task 3S-1a: a hero's logo, whose place its title takes.
        final width = ValueNotifier(300.0);
        addTearDown(width.dispose);
        final cache = FakeArtworkCacheManager(); // no file: the URL is a 404
        final glyph = find.byIcon(NfIcons.imageOff);
        // Each call: where in the frame it came, and the glyphs on screen.
        final told = <(SchedulerPhase, int)>[];
        await scoped(
          tester,
          ValueListenableBuilder(
            valueListenable: width,
            builder: (context, width, _) => NfArtwork(
              url: u,
              kind: ArtworkKind.poster,
              width: width,
              height: width * 1.5,
              onFailed: () => told.add((
                SchedulerBinding.instance.schedulerPhase,
                glyph.evaluate().length,
              )),
            ),
          ),
          preset: FormFactorPreset.desktop,
          reuse: cache,
        );
        await settle(tester);
        // Once the frame is drawn, so the one told may build.
        expect(told, [(SchedulerPhase.postFrameCallbacks, 0)]);
        // It keeps the artwork, so the kit's placeholder shows, and nothing
        // tells it again.
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(glyph, findsOneWidget);
        expect([told.length, cache.requests.length], [1, 1]);
        // Another decision that fails is another failure.
        width.value = 340;
        await tester.pump();
        await settle(tester);
        expect([told.length, cache.requests.length], [2, 2]);
      },
    );

    testWidgets(
      'a logo that fails paints nothing in the frame its caller is told after, and with no caller, or one that leaves it there, shows the failed placeholder',
      (tester) async {
        // Plan 3S, Task 3S-1a: the caller has a title for the logo's place, and
        // no grey box comes between the two.
        final glyph = find.byIcon(NfIcons.imageOff);
        for (final heard in [true, false]) {
          final painted = <bool>[];
          await scoped(
            tester,
            NfArtwork(
              url: missingUrl,
              kind: ArtworkKind.logo,
              width: 300,
              height: 140,
              fit: BoxFit.contain,
              onFailed: heard
                  ? () => painted.add(
                      !paintsNothing.matches(artworkRender(tester), {}),
                    )
                  : null,
            ),
          );
          await settle(tester);
          expect(painted, heard ? [false] : isEmpty);
          await tester.pump();
          expect(glyph, findsOneWidget, reason: '$heard');
          expect(
            artworkRender(tester),
            paints..something(surfaceAt(1)),
            reason: '$heard',
          );
        }
      },
    );

    testWidgets(
      'a failed artwork fetches again when a decision is new, and only then',
      (tester) async {
        final width = ValueNotifier(300.0);
        final cache = FakeArtworkCacheManager(); // no file: the URL is a 404
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
          reuse: cache,
        );
        await settle(tester);
        final glyph = find.byIcon(NfIcons.imageOff);
        expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
        // Time passes, and the box moves inside the step of the ladder that it
        // decodes for: nothing is a new decision.
        await tester.pump(const Duration(seconds: 3));
        width.value = 303;
        await tester.pump();
        expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
        // The URL answers now, and the box moves to another step: a new
        // decision, which asks again, and shows its picture.
        cache.files[u] = [await pngFile(tester, 780, 1170)];
        width.value = 340;
        await tester.pump();
        await settle(tester);
        expect(
          [
            glyph.evaluate().length,
            cache.requests.length,
            shownRaw(tester).image != null,
          ],
          [0, 2, true],
        );
      },
    );

    testWidgets(
      'a decision made around the frame that a failure lands in is tried',
      (tester) async {
        // An `Image` keeps its failure across a change of provider, and would
        // show it for a decision that was never tried.
        final width = ValueNotifier(300.0);
        final cache = FakeArtworkCacheManager();
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
          reuse: cache,
        );
        await tester.idle(); // the failure lands
        final before = tester.element(find.byType(Image));
        cache.files[u] = [await pngFile(tester, 780, 1170)];
        width.value = 340; // and the box changes, in the frame that builds it
        await tester.pump();
        // The `Image` had shown nothing, so the new decision gets another one,
        // with no failure of a decision that was never tried (1F Ruling 26).
        expect(tester.element(find.byType(Image)), isNot(same(before)));
        await settle(tester);
        expect(
          [
            cache.requests.length,
            shownRaw(tester).image != null,
            find.byIcon(NfIcons.imageOff).evaluate().length,
          ],
          [2, true, 0],
        );
      },
    );

    testWidgets(
      'a failure that lands in the frame of a new decision belongs to the old one',
      (tester) async {
        // The box asks for a different URL at each size. The first decision
        // shows its picture, the second fails, and the third is made in the very
        // frame that builds the failure: the `Image` still holds the failure of
        // the second when it is given the third (1F Ruling 26).
        final width = ValueNotifier(300.0);
        final cache = FakeArtworkCacheManager(
          files: {
            '$u?w=300': [await pngFile(tester, 780, 1170)],
            '$u?w=380': [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
          resolver: TaggingArtworkResolver(),
          reuse: cache,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        width.value = 340; // no file under it: a 404
        await tester.pump(); // it fails: the error is in, and not yet built
        width.value = 380;
        await tester.pump(); // built together with the third decision
        // The error is the second decision's: the third shows the surface, as a
        // decision does while it loads, and not the failure.
        expect(find.byIcon(NfIcons.imageOff), findsNothing);
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        await tester.pump(); // a new `Image` takes the third decision
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        expect(artworkRender(tester), isNot(paints..drawImageRect()));
        await settle(tester, until: pictureShown);
        expect(
          [
            pictureShown(),
            find.byIcon(NfIcons.imageOff).evaluate().length,
            cache.requestedUrls,
          ],
          [
            true,
            0,
            ['$u?w=300', '$u?w=340', '$u?w=380'],
          ],
        );
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      },
    );

    // A decision of the same URL that replaces a failure that was taken in has
    // no picture on screen to stand in for it: the failed placeholder was all
    // there was. It shows the loading surface, whole, as every decision does
    // while it loads, and not an empty box. The fade was left at 1 by the picture
    // that this artwork showed before, and the surface is drawn at one minus the
    // fade (1F final review, f8).
    testWidgets(
      'a decision of the same URL that replaces a failure shows the loading surface while it loads, and its picture comes with no fade',
      (tester) async {
        final width = ValueNotifier(300.0);
        final cache = FakeArtworkCacheManager(
          files: {
            '$u?w=300': [await pngFile(tester, 780, 1170)],
            // Nothing under '$u?w=340': a 404.
            '$u?w=380': [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
          resolver: TaggingArtworkResolver(),
          reuse: cache,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        // A picture was shown, which is what leaves the fade at 1.
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        width.value = 340;
        await tester.pump();
        await settle(tester);
        await tester.pump(); // the failure is taken in, and built as it is
        expect(find.byIcon(NfIcons.imageOff), findsOneWidget);
        // The same URL again, at another step of the ladder.
        width.value = 380;
        await tester.pump();
        expect(find.byIcon(NfIcons.imageOff), findsNothing);
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        expect(artworkRender(tester), isNot(paints..drawImageRect()));
        await settle(tester, until: pictureShown);
        await tester.pump();
        // It was shown before, so there is no fade: the picture is whole at
        // once, and nothing is left under it.
        expect(
          [pictureShown(), find.byIcon(NfIcons.imageOff).evaluate().length],
          [true, 0],
        );
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        expect(artworkRender(tester), isNot(paints..rect()));
        expect(cache.requestedUrls, ['$u?w=300', '$u?w=340', '$u?w=380']);
      },
    );

    // The `Image` that takes the third decision in the hand-over has shown
    // nothing, and the next decision, which comes before its picture has, gives
    // it another `Image` rather than keeping it under a picture it never showed:
    // what the hand-over puts back is read by the next decision (1F Ruling 26).
    testWidgets(
      'after the hand-over the new Image has shown nothing: a decision that comes before its picture replaces it',
      (tester) async {
        final width = ValueNotifier(300.0);
        final cache = FakeArtworkCacheManager(
          files: {
            '$u?w=300': [await pngFile(tester, 780, 1170)],
            // Nothing under '$u?w=340': a 404.
            '$u?w=380': [await pngFile(tester, 780, 1170)],
            '$u?w=420': [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
          resolver: TaggingArtworkResolver(),
          reuse: cache,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        width.value = 340;
        await tester.pump(); // it fails: the error is in, and not yet built
        width.value = 380;
        await tester.pump(); // built with the third decision
        await tester.pump(); // a new `Image` takes the third decision
        final third = tester.element(find.byType(Image));
        // No real time has passed: the third decision has not landed.
        width.value = 420;
        await tester.pump();
        expect(tester.element(find.byType(Image)), isNot(same(third)));
        await settle(tester, until: pictureShown);
        expect(
          [pictureShown(), find.byIcon(NfIcons.imageOff).evaluate().length],
          [true, 0],
        );
      },
    );

    testWidgets(
      'a failure that another load of the same key hides is taken again by a fresh Image',
      (tester) async {
        // The second decision fails, and by the frame that builds the failure
        // another listener (another copy of the artwork, a precache) has its key
        // loading again, so the image cache tracks it. The error is taken for an
        // earlier decision's, and a fresh `Image` resolves the key anew and
        // shares that load: the old one listens to the stream that failed (1F
        // Ruling 26).
        final width = ValueNotifier(300.0);
        final cache = FakeArtworkCacheManager(
          files: {
            '$u?w=300': [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
          resolver: TaggingArtworkResolver(),
          reuse: cache,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        width.value = 340; // no file under it: a 404
        await tester.pump(); // it fails: the error is in, and not yet built
        cache.files['$u?w=340'] = [
          await pngFile(tester, 780, 1170),
        ]; // it recovers
        final stream = provider(tester).resolve(ImageConfiguration.empty);
        final listener = ImageStreamListener((info, _) => info.dispose());
        stream.addListener(listener);
        addTearDown(() => stream.removeListener(listener));
        await tester.pump(); // builds the error, with the key tracked again
        expect(find.byIcon(NfIcons.imageOff), findsNothing);
        await settle(
          tester,
          until: () => shownRaw(tester).image?.width == provider(tester).width,
        );
        expect(
          [
            shownRaw(tester).image!.width == provider(tester).width,
            find.byIcon(NfIcons.imageOff).evaluate().length,
            cache.requestedUrls,
          ],
          [
            true,
            0,
            ['$u?w=300', '$u?w=340', '$u?w=340'],
          ],
        );
      },
    );

    testWidgets('a failed artwork holds no key: it shows none', (tester) async {
      final showB = ValueNotifier(false);
      final hideB = ValueNotifier(true);
      final cache = FakeArtworkCacheManager(); // the URL fails
      await scoped(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            posterArtwork,
            ValueListenableBuilder<bool>(
              valueListenable: showB,
              builder: (c, show, _) =>
                  show ? hideable(hideB, posterArtwork) : const SizedBox(),
            ),
          ],
        ),
        reuse: cache,
      );
      await settle(tester); // the first copy fails
      expect(find.byIcon(NfIcons.imageOff), findsOneWidget);
      // The server recovers, and a second copy of the same key loads.
      cache.files[u] = [await pngFile(tester, 780, 1170)];
      showB.value = true;
      await tester.pump();
      await settle(tester);
      final key = await artworkKey(tester, 1);
      expect(ArtworkRegistry.holderCount(key), 1); // the copy that shows it
      // It is covered, and lets go: nothing shows the key, so it is evicted.
      hideB.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(
        [ArtworkRegistry.holderCount(key), imageCache.containsKey(key)],
        [0, false],
      );
    });
  });

  // Plan 4B, 4B-R3: a page that knows two pictures of one title shows the
  // second where the first fails.
  group('onFailed', () {
    testWidgets(
      'is called once, after the frame that shows the failure, so its owner can give another picture',
      (tester) async {
        var calls = 0;
        String shown = missingUrl;
        final cache = await cacheFor(tester, [otherUrl]);
        await scoped(
          tester,
          StatefulBuilder(
            builder: (context, setState) => NfArtwork(
              url: shown,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
              // Inside a build this would throw.
              onFailed: () => setState(() {
                calls++;
                shown = otherUrl;
              }),
            ),
          ),
          reuse: cache,
        );
        await settle(tester, until: pictureShown);
        expect([calls, pictureShown()], [1, true]);
        expect(cache.requestedUrls, [missingUrl, otherUrl]);
      },
    );

    testWidgets(
      'is not called again for a failure that stays, however often the artwork is built',
      (tester) async {
        var calls = 0;
        final built = ValueNotifier(0);
        await scoped(
          tester,
          ValueListenableBuilder<int>(
            valueListenable: built,
            builder: (context, count, _) => NfArtwork(
              url: missingUrl,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
              fallbackTitle: '$count',
              onFailed: () => calls++,
            ),
          ),
        );
        await settle(tester);
        expect(calls, 1);
        for (var i = 0; i < 3; i++) {
          built.value++;
          await tester.pump();
        }
        expect(calls, 1);
      },
    );

    testWidgets(
      'is not called for a picture that loads, nor for an artwork with no address',
      (tester) async {
        var calls = 0;
        await scoped(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final url in [u, null, ''])
                NfArtwork(
                  url: url,
                  kind: ArtworkKind.poster,
                  width: 112,
                  height: 168,
                  onFailed: () => calls++,
                ),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        await settle(tester, until: pictureShown);
        await tester.pumpAndSettle();
        expect([calls, pictureShown()], [0, true]);
      },
    );

    testWidgets(
      'is not called for a failure that a new decision has replaced: the picture that comes counts',
      (tester) async {
        var calls = 0;
        final width = ValueNotifier(300.0);
        final cache = FakeArtworkCacheManager(
          files: {
            '$u?w=300': [await pngFile(tester, 780, 1170)],
            // Nothing under '$u?w=340': a 404.
            '$u?w=380': [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(
          tester,
          ValueListenableBuilder<double>(
            valueListenable: width,
            builder: (context, w, _) => SizedBox(
              width: w,
              height: w * 1.5,
              child: NfArtwork.expand(
                url: u,
                kind: ArtworkKind.poster,
                onFailed: () => calls++,
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
          resolver: TaggingArtworkResolver(),
          reuse: cache,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        width.value = 340;
        await tester.pump(); // it fails: the error is in, and not yet built
        width.value = 380;
        await tester.pump(); // built with the third decision
        await settle(tester, until: pictureShown);
        await tester.pump();
        expect([calls, pictureShown()], [0, true]);
        // A decision's own failure, which stays, is one.
        width.value = 340;
        await tester.pump();
        final glyph = find.byIcon(NfIcons.imageOff);
        await settle(tester, until: () => glyph.evaluate().isNotEmpty);
        expect([calls, glyph.evaluate().length], [1, 1]);
      },
    );
  });

  group('decisions that have not loaded', () {
    testWidgets(
      'two decisions that have not loaded, in a row, keep the shown picture',
      (tester) async {
        final width = ValueNotifier(300.0);
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        // The `Image` that shows the picture is kept by every decision after it:
        // that is what keeps the picture up.
        final shown = tester.element(find.byType(Image));
        // The second decision is on its way: no real time passes, so it does
        // not land, and the old picture stays up under it.
        width.value = 340;
        await tester.pump();
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        expect(tester.element(find.byType(Image)), same(shown));
        // The third comes before the second has landed: the picture stays.
        width.value = 380;
        await tester.pump();
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        expect(tester.element(find.byType(Image)), same(shown));
        await settle(
          tester,
          until: () => shownRaw(tester).image?.width == provider(tester).width,
        );
        expect(shownRaw(tester).image!.width, provider(tester).width);
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        expect(tester.element(find.byType(Image)), same(shown));
      },
    );

    testWidgets(
      'a box that grows faster than its loads land paints a picture in every frame, and the last decision shows its own',
      (tester) async {
        final width = ValueNotifier(305.0);
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        // One step of the ladder at a time, 5 % wider each, and a round is
        // shorter than a load: some decisions land and most do not.
        var w = width.value;
        for (var round = 0; round < 10; round++) {
          w *= 1.05;
          width.value = w;
          await tester.pump();
          expect(
            artworkRender(tester),
            paints..something(pictureAt(1)),
            reason: 'round $round, at ${w.toStringAsFixed(1)} dp',
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 2)),
          );
          await tester.pump();
          expect(
            artworkRender(tester),
            paints..something(pictureAt(1)),
            reason: 'round $round, after its wait',
          );
        }
        await settle(
          tester,
          until: () => shownRaw(tester).image?.width == provider(tester).width,
        );
        expect(shownRaw(tester).image!.width, provider(tester).width);
      },
    );
  });

  // f6 (Ruling 3C-16). While a fling defers loads, Flutter's `Image` starts no
  // load (`ScrollAwareImageProvider`), so the key of a decision made during one
  // is untracked though nothing of it has failed. An `Image` that kept an
  // earlier decision's error shows it for that decision, and an untracked key
  // was taken for the decision's own failure: the failed placeholder stayed for
  // good. The two f6 cases hold every condition that reproduces it (the 1F
  // backlog's f6):
  //
  // - decision 3 keeps decision 2's URL, so the `Image` keeps its element,
  //   keyed by the URL and the epoch, and the error with it;
  // - the artwork has shown a picture before; otherwise the epoch is counted
  //   for decision 3, and a new `Image` takes it;
  // - decision 2's error lands in the frame where decision 3 is made: a
  //   `pumpWidget` with the new props right after the failure is delivered;
  // - the page's physics recommend deferring loads until the test ends the
  //   fling.
  //
  // The cases of the groups above have no fling: a failure is attributed as
  // before (1F Ruling 26).
  group('during a fling that defers loads', () {
    testWidgets(
      'f6: a picture of URL A shown; decision 2 of URL B failing; decision 3, URL B in a new box, made by a pumpWidget in the frame the failure is delivered, during a fling that defers loads; once the fling ends, decision 3\'s picture shows and never the failed placeholder',
      (tester) async {
        // The resolver tags the width it was asked for, so each box asks for a
        // URL of its own: B has a file for the 380 dp box and none for the
        // 340 dp one.
        const a = otherUrl, b = u;
        final cache = FakeArtworkCacheManager(
          files: {
            '$a?w=300': [await pngFile(tester, 780, 1170)],
            // Nothing under '$b?w=340': a 404.
            '$b?w=380': [await pngFile(tester, 780, 1170)],
          },
        );
        final page = _FlingPage(
          tester,
          cache: cache,
          resolver: TaggingArtworkResolver(),
        );
        Widget slot(String url, double width) => SizedBox(
          width: width,
          height: width * 1.5,
          child: NfArtwork.expand(url: url, kind: ArtworkKind.poster),
        );
        final failed = find.byIcon(NfIcons.imageOff);
        await page.show(slot(a, 300));
        await settle(tester);
        await tester.pumpAndSettle();
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        await page.show(slot(b, 340)); // it fails: the error is in, not built
        final kept = tester.element(find.byType(Image));
        page.flinging = true;
        await page.show(slot(b, 380)); // built together with decision 3
        // What f6 needs: the `Image` that holds decision 2's error is kept,
        // and the fling has not let decision 3's load start, so its key is
        // untracked.
        expect(tester.element(find.byType(Image)), same(kept));
        expect(ArtworkRegistry.cacheTracks(provider(tester)), isFalse);
        // The error is taken for decision 2's: the surface, as while a
        // decision loads, and not the failure.
        expect(failed, findsNothing);
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        await tester.pump(); // a new `Image` takes decision 3
        expect(tester.element(find.byType(Image)), isNot(same(kept)));
        // The fling holds its load, which Flutter asks for again at each frame.
        for (var frame = 0; frame < 3; frame++) {
          expect(failed, findsNothing, reason: 'fling frame $frame');
          expect(artworkRender(tester), paints..something(surfaceAt(1)));
          expect(artworkRender(tester), isNot(paints..drawImageRect()));
          await tester.pump();
        }
        expect(cache.requestedUrls, ['$a?w=300', '$b?w=340']);
        page.flinging = false; // the load starts in the next frame
        await settle(tester, until: pictureShown);
        await tester.pumpAndSettle();
        expect(
          [pictureShown(), failed.evaluate().length, cache.requestedUrls],
          [
            true,
            0,
            ['$a?w=300', '$b?w=340', '$b?w=380'],
          ],
        );
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      },
    );

    // The same for a box that keeps its size: `didUpdateWidget` decides
    // again. Here the headers change, as for a plugin's site that serves its
    // pictures only to a request with its `Referer`.
    testWidgets(
      'f6, a fixed box: new headers for URL B in the failure\'s frame, after a picture was shown, during a fling, show the new decision\'s picture',
      (tester) async {
        const a = otherUrl, b = u;
        final cache = _RefererHost(
          files: {
            a: [await pngFile(tester, 780, 1170)],
            b: [await pngFile(tester, 780, 1170)],
          },
        );
        final page = _FlingPage(tester, cache: cache);
        Widget poster(String url, {Map<String, String>? headers}) => NfArtwork(
          url: url,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
          headers: headers,
        );
        final failed = find.byIcon(NfIcons.imageOff);
        await page.show(poster(a));
        await settle(tester);
        await tester.pumpAndSettle();
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        // No `Referer`: refused. The error is in, and not yet built.
        await page.show(poster(b));
        final kept = tester.element(find.byType(Image));
        page.flinging = true;
        // Decision 3, with the `Referer`, built together with the error.
        await page.show(poster(b, headers: _RefererHost.referer));
        expect(tester.element(find.byType(Image)), same(kept));
        expect(ArtworkRegistry.cacheTracks(provider(tester)), isFalse);
        expect(failed, findsNothing);
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        await tester.pump(); // a new `Image` takes decision 3
        expect(tester.element(find.byType(Image)), isNot(same(kept)));
        await tester.pump(); // and the fling holds its load
        expect(failed, findsNothing);
        expect(cache.requests, hasLength(2));
        page.flinging = false;
        await settle(tester, until: pictureShown);
        await tester.pumpAndSettle();
        expect(
          [
            pictureShown(),
            failed.evaluate().length,
            [for (final r in cache.requests) (r.url, r.headers?['Referer'])],
          ],
          [
            true,
            0,
            [(a, null), (b, null), (b, _RefererHost.referer['Referer'])],
          ],
        );
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      },
    );

    // The cost of the rule: a decision's own failure that an `Image` shows
    // during a fling is taken for an earlier decision's, so it is asked for
    // once more when the fling is over, and taken then.
    testWidgets(
      'a decision that really fails during a fling, its load started before the deferral flag went on, shows its failed placeholder once the fling ends, after one more fetch',
      (tester) async {
        final cache = _SlowHost(); // no file: a 404, 100 ms after each request
        final page = _FlingPage(tester, cache: cache);
        final failed = find.byIcon(NfIcons.imageOff);
        // Made with no fling, so its load starts: a fling defers every start,
        // and a load that fails during one began before it.
        await page.show(
          const NfArtwork(
            url: missingUrl,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
          ),
        );
        expect(cache.requestedUrls, [missingUrl]);
        page.flinging = true;
        // The 404 lands during the fling, and the frame that builds it takes
        // it for an earlier decision's: the surface, as while a decision
        // loads, and a new `Image` after the frame.
        await tester.pump(_SlowHost.latency);
        expect(failed, findsNothing);
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        await tester.pump(); // the new `Image`, whose load the fling holds
        for (var frame = 0; frame < 3; frame++) {
          await tester.pump(_SlowHost.latency);
          expect(failed, findsNothing, reason: 'fling frame $frame');
          expect(artworkRender(tester), paints..something(surfaceAt(1)));
        }
        expect(cache.requestedUrls, [missingUrl]);
        page.flinging = false;
        await tester.pump(); // the load starts: one more fetch
        expect(cache.requestedUrls, [missingUrl, missingUrl]);
        await tester.pump(_SlowHost.latency); // its 404 lands, and is taken in
        await tester.pump(); // the artwork builds the placeholder itself
        expect(failed, findsOneWidget);
        expect(artworkImage(), findsNothing);
        // Nothing asks for it again (1F Ruling 22).
        await tester.pump(const Duration(seconds: 2));
        expect(cache.requestedUrls, [missingUrl, missingUrl]);
      },
    );

    testWidgets(
      'a logo that fails during a fling paints nothing while the fling holds its next load',
      (tester) async {
        // Plan 3S, Task 3S-1a: no surface behind a logo that loads.
        final page = _FlingPage(tester, cache: _SlowHost());
        await page.show(
          const NfArtwork(
            url: missingUrl,
            kind: ArtworkKind.logo,
            width: 300,
            height: 140,
            fit: BoxFit.contain,
          ),
        );
        page.flinging = true;
        for (var frame = 0; frame < 3; frame++) {
          await tester.pump(_SlowHost.latency);
          expect(artworkRender(tester), paintsNothing, reason: 'frame $frame');
        }
      },
    );

    // Ruling 3C-42: a decision is handed over once for each `Image`, so its
    // own failure, landing in one fling after another, is asked for again
    // after each, and taken in once it lands with no fling.
    testWidgets(
      'a real failure whose retry fails during a second fling shows its failed placeholder once that fling ends, after one more fetch',
      (tester) async {
        final cache = _SlowHost(); // no file: a 404, 100 ms after each request
        final page = _FlingPage(tester, cache: cache);
        final failed = find.byIcon(NfIcons.imageOff);
        // Request 1 is made with no fling, and 404 #1 lands in fling 1.
        await page.show(
          const NfArtwork(
            url: missingUrl,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
          ),
        );
        expect(cache.requestedUrls, [missingUrl]);
        page.flinging = true;
        await tester.pump(_SlowHost.latency);
        expect(failed, findsNothing);
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        await tester.pump(); // a new `Image`, whose load fling 1 holds
        // Fling 1 ends, and request 2 is made.
        page.flinging = false;
        await tester.pump();
        expect(cache.requestedUrls, [missingUrl, missingUrl]);
        // Fling 2 begins, and 404 #2 lands: the surface, and the `Image` that
        // showed it is handed over too.
        page.flinging = true;
        await tester.pump(_SlowHost.latency);
        expect(failed, findsNothing);
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        final second = tester.element(find.byType(Image));
        await tester.pump();
        expect(tester.element(find.byType(Image)), isNot(same(second)));
        for (var frame = 0; frame < 3; frame++) {
          await tester.pump(_SlowHost.latency);
          expect(failed, findsNothing, reason: 'fling 2, frame $frame');
          expect(cache.requestedUrls, hasLength(2));
        }
        // Fling 2 ends: request 3, then its 404, and the failed placeholder.
        page.flinging = false;
        await tester.pump();
        expect(cache.requestedUrls, [missingUrl, missingUrl, missingUrl]);
        await tester.pump(_SlowHost.latency); // its 404 lands, and is taken in
        await tester.pump(); // the artwork builds the placeholder itself
        expect(failed, findsOneWidget);
        expect(artworkImage(), findsNothing);
        await tester.pump(const Duration(seconds: 2));
        expect(cache.requestedUrls, hasLength(3));
      },
    );
  });
}

/// A page that scrolls, with artwork on it, whose fling a test turns on and
/// off: its physics recommend deferring loads while [flinging] is on, whatever
/// the page's velocity, and Flutter's `ScrollAwareImageProvider` and the
/// artwork ask them so.
///
/// [show] is a `pumpWidget` of the same tree each time, so the artwork that is
/// on the page takes the new props in the frame that the call draws, and
/// decides again in it. `scoped` starts from an empty tree at each call, which
/// would mount the artwork anew.
class _FlingPage {
  /// A page laid out in a desktop's window, at density 1, so that a box's
  /// width is the width its resolver is asked for. The resolver is a
  /// pass-through one when [resolver] is null.
  _FlingPage(this.tester, {required this.cache, ArtworkUrlResolver? resolver})
    : resolver = resolver ?? const PassThroughArtworkUrlResolver() {
    applyPreset(tester, FormFactorPreset.desktop);
  }

  final WidgetTester tester;

  /// The cache manager of the page's artwork scope.
  final FakeArtworkCacheManager cache;

  /// The resolver of the page's artwork scope.
  final ArtworkUrlResolver resolver;

  /// Whether the page is in a fling that defers loads. It is read each time
  /// it is asked, so turning it on or off asks for no frame.
  bool flinging = false;

  /// Pumps [artwork] on the page, centred, under the kit's theme and an
  /// [NfArtworkScope] of [cache] and [resolver].
  Future<void> show(Widget artwork) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Theme(
        data: NfTheme.build(device: FormFactorPreset.desktop.device),
        child: NfArtworkScope(
          resolver: resolver,
          cacheManager: cache,
          child: SingleChildScrollView(
            physics: _FlingPhysics(this),
            child: Center(child: artwork),
          ),
        ),
      ),
    ),
  );
}

/// The physics of a [_FlingPage]: they recommend deferring loads while its
/// fling is on.
class _FlingPhysics extends ScrollPhysics {
  const _FlingPhysics(this.page, {super.parent});

  final _FlingPage page;

  @override
  _FlingPhysics applyTo(ScrollPhysics? ancestor) =>
      _FlingPhysics(page, parent: buildParent(ancestor));

  @override
  bool recommendDeferredLoading(
    double velocity,
    ScrollMetrics metrics,
    BuildContext context,
  ) => page.flinging;
}

/// A cache manager whose host serves [u] only to a request that carries the
/// `Referer` its site wants, as the site of a CloudStream plugin does, and
/// refuses it to any other. Every other URL is answered as the fake answers it.
/// Every request is recorded, the refused ones too.
class _RefererHost extends ScriptedArtworkCacheManager {
  _RefererHost({super.files});

  /// The headers that the host wants.
  static const Map<String, String> referer = {
    'Referer': 'https://site.example/',
  };

  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) {
    if (url != u || headers?['Referer'] == referer['Referer']) return null;
    requests.add((url: url, headers: headers));
    return Stream<FileResponse>.error(
      HttpExceptionWithStatus(
        403,
        'Invalid statusCode: 403',
        uri: Uri.parse(url),
      ),
    );
  }
}

/// A cache manager that answers as the fake does, [latency] after it is asked,
/// as a network does: a URL with no file is a 404 that lands then. A request is
/// recorded when it is made.
class _SlowHost extends ScriptedArtworkCacheManager {
  /// How long an answer takes.
  static const Duration latency = Duration(milliseconds: 100);

  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) {
    final answer = fakeStream(url, headers: headers);
    return () async* {
      await Future<void>.delayed(latency);
      // Event by event, and not with `yield*`: a stream forwarded with
      // `addStream` hands its reader an error only once its cancel completes,
      // which waits on a future of the root zone, and a widget test's fake
      // clock never runs that zone's microtasks.
      await for (final response in answer) {
        yield response;
      }
    }();
  }
}
