import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry;

import '../support/artwork_fixtures.dart';

void main() {
  // The image cache outlives a test, and what these tests count is in it.
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  group('a decision, a copy and a move while hidden', () {
    testWidgets('a new decision while hidden waits until the artwork shows', (
      tester,
    ) async {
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
      final shownKey = await artworkKey(tester);
      // Hidden, inside its second, the URL changes: it lets go at once, of the
      // image it showed too, and fetches nothing.
      shown.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      url.value = otherUrl;
      await tester.pump();
      expect(
        [
          artworkImage().evaluate().length,
          cache.requestedUrls,
          imageCache.containsKey(shownKey),
        ],
        [
          0,
          [u],
          false,
        ],
      );
      // Shown, it fetches the new URL once.
      shown.value = true;
      await tester.pump();
      await settle(tester);
      expect(
        [artworkImage().evaluate().length, cache.requestedUrls],
        [
          1,
          [u, otherUrl],
        ],
      );
      // A failed artwork: not released after its second, and its URL changes.
      url.value = missingUrl;
      await tester.pump();
      await settle(tester);
      final glyph = find.byIcon(NfIcons.imageOff, skipOffstage: false);
      expect(
        [glyph.evaluate().length, cache.requestedUrls],
        [
          1,
          [u, otherUrl, missingUrl],
        ],
      );
      shown.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect([glyph.evaluate().length, cache.requestedUrls.length], [1, 3]);
      url.value = u;
      await tester.pump();
      expect(
        [glyph.evaluate().length, artworkImage().evaluate().length],
        [0, 0],
      );
      expect(
        cache.requestedUrls.length,
        3,
      ); // nothing was fetched while it was hidden
      shown.value = true;
      await tester.pump();
      await settle(tester);
      expect(
        [artworkImage().evaluate().length, cache.requestedUrls],
        [
          1,
          [u, otherUrl, missingUrl, u],
        ],
      );
      // What failed is no longer its decision, so it is released again, as any
      // artwork is.
      shown.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(artworkImage().evaluate().length, 0);
    });

    testWidgets('a copy hidden later keeps the key until its own release', (
      tester,
    ) async {
      final first = ValueNotifier(true);
      final second = ValueNotifier(true);
      final cache = await scoped(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            hideable(first, posterArtwork),
            hideable(second, posterArtwork),
          ],
        ),
      );
      await settle(tester);
      await tester.pumpAndSettle();
      final key = await artworkKey(tester);
      first.value = false;
      await tester.pump(); // the first copy is hidden: its second starts
      await tester.pump(const Duration(milliseconds: 500));
      second.value = false;
      await tester.pump(); // half a second later, the second copy is
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      // The first copy let go. The second is inside its second, still shows the
      // picture, and holds the key: nothing was evicted from under it.
      expect(
        [
          artworkImageAt(0).evaluate().length,
          artworkImageAt(1).evaluate().length,
          imageCache.containsKey(key),
        ],
        [0, 1, true],
      );
      // Shown again inside its second, it shows its picture at once, from the
      // cache, with no new request.
      second.value = true;
      await tester.pump();
      expect(
        [
          tester
                  .widget<RawImage>(
                    find.descendant(
                      of: find.byType(NfArtwork).at(1),
                      matching: find.byType(RawImage),
                    ),
                  )
                  .image !=
              null,
          cache.requests.length,
        ],
        [true, 1],
      );
    });

    testWidgets(
      'NfArtwork.expand moved by a GlobalKey is told its new mode, both ways',
      (tester) async {
        final moving = GlobalKey();
        final inside = ValueNotifier(true);
        final cache = await scoped(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: inside,
            builder: (c, hidden, _) {
              // An expanding artwork reads what it needs inside its
              // `LayoutBuilder`, so its state has no dependency, and is not told
              // of a move by `didChangeDependencies`.
              final moved = KeyedSubtree(
                key: moving,
                child: const SizedBox(
                  width: 112,
                  height: 168,
                  child: NfArtwork.expand(url: u, kind: ArtworkKind.poster),
                ),
              );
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
        final state = tester.state(find.byType(NfArtwork));
        // Mounted in the hidden subtree: nothing is fetched.
        expect(
          [artworkImage().evaluate().length, cache.requests.length],
          [0, 0],
        );
        // Out of it: it shows its picture.
        inside.value = false;
        await tester.pump();
        await settle(tester);
        expect(identical(tester.state(find.byType(NfArtwork)), state), isTrue);
        expect(
          [artworkImage().evaluate().length, cache.requests.length],
          [1, 1],
        );
        // Into it: released after a second.
        inside.value = true;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(
          [artworkImage().evaluate().length, cache.requests.length],
          [0, 1],
        );
        // And out of it again: made anew.
        inside.value = false;
        await tester.pump();
        await settle(tester);
        expect(
          [artworkImage().evaluate().length, cache.requests.length],
          [1, 2],
        );
      },
    );

    // Plan 3C, Ruling 3C-56: a decision dropped while hidden lets go of its
    // key after that frame, as a new one does, and leaves no timer behind. The
    // rule before kept the key for a quick re-show, with no holder, and a
    // hero's outgoing slot given a slide with no backdrop would then hold a
    // third backdrop (D7).
    testWidgets(
      'a decision dropped while hidden lets go of its key after that frame, inside its second or after it, and asks for no frame later',
      (tester) async {
        final shown = ValueNotifier(true);
        final url = ValueNotifier<String?>(u);
        final cache = await cacheFor(tester, [u]);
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
        await tester.pumpAndSettle();
        final key = await artworkKey(tester);
        // Dropped inside its second (no URL): it holds nothing, and its key is
        // evicted after that frame, with no fetch.
        shown.value = false;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        url.value = null;
        await tester.pump();
        expect(
          [
            ArtworkRegistry.holderCount(key),
            imageCache.containsKey(key),
            cache.requests.length,
          ],
          [0, false, 1],
        );
        // The frame that disposes the entry's handle, and then nothing: the
        // timer armed as it was hidden is gone.
        await tester.pump();
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse);
        // The URL returns, and the artwork shows: its picture is fetched again.
        url.value = u;
        await tester.pump();
        shown.value = true;
        await tester.pump();
        await settle(tester);
        expect(
          [
            artworkImage().evaluate().length,
            shownRaw(tester).image != null,
            cache.requests.length,
          ],
          [1, true, 2],
        );
        // Dropped after its second: it let go of the key at the second, and
        // the drop asks for nothing more. Showing again fetches.
        shown.value = false;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(imageCache.containsKey(key), isFalse);
        url.value = null;
        await tester.pump();
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse);
        url.value = u;
        await tester.pump();
        shown.value = true;
        await tester.pump();
        await settle(tester);
        expect(
          [
            artworkImage().evaluate().length,
            shownRaw(tester).image != null,
            cache.requests.length,
          ],
          [1, true, 3],
        );
      },
    );

    testWidgets(
      'hidden and given no URL in one build, an artwork lets go of its key after that frame, and asks for no frame later',
      (tester) async {
        // Plan 3C, Ruling 3C-56: the `TickerMode` tells the artwork first, so
        // its timer is armed, and the drop then cancels it.
        final shown = ValueNotifier(true);
        final url = ValueNotifier<String?>(u);
        final cache = await cacheFor(tester, [u]);
        await scoped(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([shown, url]),
            builder: (c, _) => TickerMode(
              enabled: shown.value,
              child: NfArtwork(
                url: url.value,
                kind: ArtworkKind.backdrop,
                width: 320,
                height: 180,
              ),
            ),
          ),
          reuse: cache,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        final key = await artworkKey(tester);
        shown.value = false;
        url.value = null;
        await tester.pump();
        expect(
          [
            ArtworkRegistry.holderCount(key),
            imageCache.containsKey(key),
            cache.requests.length,
          ],
          [0, false, 1],
        );
        await tester.pump();
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );
  });
}
