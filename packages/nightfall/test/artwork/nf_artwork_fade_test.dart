// The fade of `NfArtwork`, once for each URL, and the surface that leaves with
// it (1F Rulings 1 and 16): what is read of what it paints is read with
// `paints`, and not from the widgets.

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show OpacityLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';
import '../support/kit_harness.dart';

void main() {
  group('one decode, one fade', () {
    testWidgets(
      'a box that changes after the first decode swaps the image with no second fade',
      (tester) async {
        recordDecodes();
        final width = ValueNotifier(300.0);
        await scoped(
          tester,
          growingSlot(width),
          preset: FormFactorPreset.desktop,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        expect(shownRaw(tester).image!.width, 305);

        width.value = 330;
        await tester.pump();
        // The decode for the new box is on its way, and the old image holds
        // the place at full strength.
        expect(
          [shownRaw(tester).image!.width, shownImage(tester).opacity!.value],
          [305, 1.0],
        );
        await settle(tester, until: () => shownRaw(tester).image!.width == 332);
        expect(
          [
            shownRaw(tester).image!.width,
            shownImage(tester).opacity!.value,
            tester.binding.hasScheduledFrame,
          ],
          [332, 1.0, false],
        );
        // One record for each decode, and none for a rebuild.
        await tester.pump(const Duration(seconds: 1));
        expect(
          [for (final r in ArtworkDecodeAudit.records) r.requestedWidth],
          [305, 332],
        );
      },
    );

    testWidgets('a rebuild in the middle of the first fade leaves it running', (
      tester,
    ) async {
      final label = ValueNotifier('one');
      await scoped(
        tester,
        ValueListenableBuilder<String>(
          valueListenable: label,
          builder: (c, text, _) => NfArtwork(
            url: u,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
            semanticLabel: text,
          ),
        ),
      );
      double opacity() => shownImage(tester).opacity!.value;
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 60));
      expect(opacity(), closeTo(.5, .05));
      // The `Image` builds again, with the same frame: it is the same image.
      label.value = 'two';
      await tester.pump();
      expect(opacity(), closeTo(.5, .05));
      await tester.pump(const Duration(milliseconds: 30));
      expect(opacity(), closeTo(.75, .05));
      await tester.pumpAndSettle();
      expect(opacity(), 1.0);
    });
  });

  // 1F Ruling 16: the loading surface leaves with the fade. What is read here is
  // what the artwork paints, from its render objects, and not its widgets.
  group('the surface under a picture', () {
    // The elements of the artwork that were built while [action] ran, which the
    // framework's own hook says (`debugOnRebuildDirtyWidget`).
    Future<List<Element>> builtWhile(
      WidgetTester tester,
      Future<void> Function() action,
    ) async {
      final built = <Element>[];
      debugOnRebuildDirtyWidget = (element, builtOnce) => built.add(element);
      try {
        await action();
      } finally {
        debugOnRebuildDirtyWidget = null;
      }
      final artworkElement = find.byType(NfArtwork).evaluate().single;
      bool within(Element e) {
        var found = identical(e, artworkElement);
        e.visitAncestorElements((a) {
          found = found || identical(a, artworkElement);
          return !found;
        });
        return found;
      }

      return built.where(within).toList();
    }

    testWidgets('the surface leaves with the fade', (tester) async {
      // A slot of the poster's size, which can change.
      final width = ValueNotifier(112.0);
      await scoped(tester, growingSlot(width));
      // Loading: the surface, whole, and no picture yet.
      expect(artworkRender(tester), paints..something(surfaceAt(1)));
      expect(artworkRender(tester), isNot(paints..drawImageRect()));
      await settle(tester);
      // The picture's first frame: it is not there yet, and the surface is whole.
      expect(
        artworkRender(tester),
        paints
          ..something(surfaceAt(1))
          ..something(pictureAt(0)),
      );
      // 60 ms in, the surface is as much as the picture is not.
      await tester.pump(const Duration(milliseconds: 60));
      final shown = shownImage(tester).opacity!.value;
      expect(shown, closeTo(.5, .2));
      expect(
        artworkRender(tester),
        paints
          ..something(surfaceAt(1 - shown))
          ..something(pictureAt(shown)),
      );
      // The fade is paint alone: nothing is built for a frame of it, and no
      // layer is pushed.
      final built = await builtWhile(tester, () async {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 20));
      });
      expect(built, isEmpty);
      // The app has opacity layers of its own, and they are whole. A fade
      // through a layer would be one that is not.
      expect(
        tester.layers.whereType<OpacityLayer>().where((l) => l.alpha != 255),
        isEmpty,
      );
      // Once it is over, nothing is painted under the picture.
      await tester.pumpAndSettle();
      expect(artworkRender(tester), isNot(paints..rect()));
      expect(artworkRender(tester), paints..something(pictureAt(1)));
      // A box that changes is decoded again under the old picture, which holds
      // the place, whole: the surface does not come back for it.
      expect(shownRaw(tester).image!.width, 347);
      width.value = 135;
      await tester.pump();
      expect(shownRaw(tester).image!.width, 347);
      expect(artworkRender(tester), isNot(paints..rect()));
      expect(artworkRender(tester), paints..something(pictureAt(1)));
      await settle(tester, until: () => shownRaw(tester).image!.width == 413);
      expect(shownRaw(tester).image!.width, 413);
      expect(artworkRender(tester), isNot(paints..rect()));
      expect(artworkRender(tester), paints..something(pictureAt(1)));
    });

    testWidgets(
      'what counts the builds of the artwork sees one when there is one',
      (tester) async {
        // The control of "nothing is built for a frame of the fade": a build
        // that there is, is seen.
        final redraw = ValueNotifier(0);
        await scoped(
          tester,
          ValueListenableBuilder<int>(
            valueListenable: redraw,
            builder: (c, n, _) => NfArtwork(
              url: u,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
              semanticLabel: '$n',
            ),
          ),
        );
        await settle(tester);
        await tester.pumpAndSettle();
        final built = await builtWhile(tester, () async {
          redraw.value++;
          await tester.pump();
        });
        expect(built, isNotEmpty);
      },
    );

    testWidgets('a memory-cache hit paints no surface', (tester) async {
      final cache = await scoped(tester, posterArtwork);
      await settle(tester);
      await tester.pumpAndSettle();
      await pumpKit(
        tester,
        const SizedBox(),
      ); // unmount; the decode stays in memory
      await scoped(tester, posterArtwork, reuse: cache);
      // From its first frame: the picture, whole, and nothing under it.
      expect(artworkRender(tester), isNot(paints..rect()));
      expect(artworkRender(tester), paints..something(pictureAt(1)));
      expect(cache.requests.length, 1);
    });

    testWidgets(
      'a logo has none: its box is empty while it loads, it fades in over what lies behind it, and one in the memory cache is whole at once',
      (tester) async {
        // Plan 3S, Task 3S-1a: a hero's logo lies on a backdrop, where a grey
        // box looks broken.
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          for (final reduceMotion in [false, true]) {
            final why = '${preset.name}, Reduce Motion $reduceMotion';
            final cache = await scoped(
              tester,
              logoArtwork,
              preset: preset,
              reduceMotion: reduceMotion,
              w: 600,
              h: 280,
            );
            expect(artworkRender(tester), paintsNothing, reason: why);
            await settle(tester);
            // Its first frame, half the fade, and its end.
            for (final (elapsed, opacity) in [(0, 0.0), (60, .5), (60, 1.0)]) {
              await tester.pump(Duration(milliseconds: elapsed));
              expect(
                artworkRender(tester),
                paints..something(pictureAt(opacity)),
                reason: '$why at $opacity',
              );
              expect(
                artworkRender(tester),
                isNot(paints..rect()),
                reason: '$why at $opacity',
              );
            }
            await pumpKit(tester, const SizedBox());
            await scoped(
              tester,
              logoArtwork,
              preset: preset,
              reduceMotion: reduceMotion,
              reuse: cache,
            );
            expect(
              artworkRender(tester),
              paints..something(pictureAt(1)),
              reason: why,
            );
            expect(artworkRender(tester), isNot(paints..rect()), reason: why);
            expect(cache.requests, hasLength(1), reason: why);
          }
        }
      },
    );

    testWidgets(
      'a new URL brings the surface back, until its own picture has faded in',
      (tester) async {
        const second = 'https://img.example/q.png';
        final url = ValueNotifier<String>(u);
        final cache = await scoped(
          tester,
          ValueListenableBuilder<String>(
            valueListenable: url,
            builder: (c, value, _) => NfArtwork(
              url: value,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
            ),
          ),
        );
        cache.files[second] = [await pngFile(tester, 600, 600)];
        await settle(tester);
        await tester.pumpAndSettle();
        expect(artworkRender(tester), isNot(paints..rect()));
        url.value = second;
        await tester.pump();
        // Nothing of the first picture, and the surface whole under what comes.
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        expect(artworkRender(tester), isNot(paints..drawImageRect()));
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 60));
        final shown = shownImage(tester).opacity!.value;
        expect(
          artworkRender(tester),
          paints
            ..something(surfaceAt(1 - shown))
            ..something(pictureAt(shown)),
        );
        await tester.pumpAndSettle();
        expect(artworkRender(tester), isNot(paints..rect()));
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      },
    );

    testWidgets(
      'a URL that was shown and loads again has the surface while it loads, and none when it comes',
      (tester) async {
        final width = ValueNotifier(300.0);
        final cache = await scoped(
          tester,
          growingSlot(width, height: 450),
          preset: FormFactorPreset.desktop,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        // The box goes, and with it the picture, and the decode leaves memory.
        width.value = 0;
        await tester.pump();
        PaintingBinding.instance.imageCache.clear();
        width.value = 300;
        await tester.pump();
        // Loading again: the surface, whole, and no picture.
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        expect(artworkRender(tester), isNot(paints..drawImageRect()));
        await settle(tester);
        // It has been shown: no fade, and so no surface when it comes.
        expect(
          [cache.requests.length, shownImage(tester).opacity!.value],
          [2, 1.0],
        );
        expect(artworkRender(tester), isNot(paints..rect()));
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      },
    );
  });
}
