// The placeholders of `NfArtwork` (no URL, failed) and what a screen reader
// is told of it.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
// The painter of the surface is the kit's own, and not exported (1F Ruling 39).
import 'package:nightfall/src/artwork/artwork_placeholders.dart'
    show ArtworkSurfacePainter;
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';
import '../support/kit_harness.dart';

void main() {
  group('placeholders', () {
    testWidgets('the fit is the picture\'s: cover unless it is told another', (
      tester,
    ) async {
      await scoped(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            posterArtwork,
            NfArtwork(
              url: u,
              kind: ArtworkKind.logo,
              width: 240,
              height: 96,
              fit: BoxFit.contain,
            ),
          ],
        ),
      );
      expect(
        [
          for (final e in find.byType(Image).evaluate())
            (e.widget as Image).fit,
        ],
        [BoxFit.cover, BoxFit.contain],
      );
    });

    testWidgets(
      'a failed load under 70 dp high is the glyph alone, and with no title it is the glyph alone at any height',
      (tester) async {
        await scoped(
          tester,
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfArtwork(
                url: 'https://img.example/a.png',
                kind: ArtworkKind.still,
                width: 128,
                height: 69,
                fallbackTitle: 'Low Orbit',
              ),
              NfArtwork(
                url: 'https://img.example/b.png',
                kind: ArtworkKind.still,
                width: 128,
                height: 70,
                fallbackTitle: 'Glass Harbor',
              ),
              NfArtwork(
                url: 'https://img.example/c.png',
                kind: ArtworkKind.poster,
                width: 112,
                height: 168,
              ),
            ],
          ),
        );
        await settle(tester);
        expect(
          [
            find.byIcon(NfIcons.imageOff).evaluate().length,
            find.text('Low Orbit').evaluate().length,
            find.text('Glass Harbor').evaluate().length,
          ],
          [3, 0, 1],
        );
      },
    );

    testWidgets(
      'with marksFailure off a failed picture leaves the surface alone, '
      'in the same box',
      (tester) async {
        await scoped(
          tester,
          const NfArtwork(
            url: 'https://img.example/404.png',
            kind: ArtworkKind.still,
            width: 128,
            height: 72,
            fallbackTitle: 'Glass Harbor',
            marksFailure: false,
          ),
        );
        await settle(tester);
        expect(find.byType(Image), findsNothing);
        expect(find.byIcon(NfIcons.imageOff), findsNothing);
        expect(find.text('Glass Harbor'), findsNothing);
        expect(tester.getSize(find.byType(NfArtwork)), const Size(128, 72));
      },
    );

    testWidgets(
      'a failed load shows the glyph it is given: a person\'s for a photo',
      (tester) async {
        await scoped(
          tester,
          const NfArtwork(
            url: 'https://img.example/404.png',
            kind: ArtworkKind.avatar,
            width: 100,
            height: 100,
            failedIcon: NfIcons.person,
          ),
        );
        await settle(tester);
        expect(
          [
            find.byIcon(NfIcons.person).evaluate().length,
            find.byIcon(NfIcons.imageOff).evaluate().length,
          ],
          [1, 0],
        );
      },
    );

    testWidgets(
      'the failed glyph is 24 dp on a TV, and the title takes two lines at most',
      (tester) async {
        await scoped(
          tester,
          const NfArtwork(
            url: 'https://img.example/404.png',
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
            fallbackTitle: 'The Long Way Round to Glass Harbor and Back Again',
          ),
          preset: FormFactorPreset.tv,
        );
        await settle(tester);
        final title = tester.widget<Text>(find.textContaining('Long Way'));
        expect(
          [
            tester.getSize(find.byIcon(NfIcons.imageOff)).width,
            title.maxLines,
            title.overflow,
            title.textAlign,
          ],
          [24, 2, TextOverflow.ellipsis, TextAlign.center],
        );
      },
    );

    // Plan 3S, Task 3S-9: an add-on's icon of 15 to 20 dp.
    testWidgets(
      'in a box lower or narrower than its glyph, a failed load shows the glyph as large as the box takes it, and overflows nothing',
      (tester) async {
        for (final (preset, width, height, glyph) in [
          (FormFactorPreset.phonePortrait, 16.0, 16.0, 16.0),
          (FormFactorPreset.phonePortrait, 40.0, 20.0, 20.0),
          (FormFactorPreset.phonePortrait, 20.0, 40.0, 20.0),
          (FormFactorPreset.phonePortrait, 32.0, 32.0, 32.0),
          (FormFactorPreset.tv, 15.0, 15.0, 15.0),
          (FormFactorPreset.tv, 24.0, 24.0, 24.0),
        ]) {
          final why = '${preset.name}, $width by $height dp';
          await scoped(
            tester,
            NfArtwork(
              key: ValueKey((width, height)),
              url: missingUrl,
              kind: ArtworkKind.logo,
              width: width,
              height: height,
              fit: BoxFit.contain,
              fallbackTitle: 'Low Orbit',
            ),
            preset: preset,
          );
          await settle(tester);
          expect(tester.takeException(), isNull, reason: why);
          final icon = find.byIcon(NfIcons.imageOff);
          expect(
            [
              tester.widget<Icon>(icon).size,
              tester.getCenter(icon),
              find.text('Low Orbit').evaluate().length,
            ],
            [glyph, tester.getCenter(find.byType(NfArtwork)), 0],
            reason: why,
          );
        }
      },
    );

    testWidgets(
      'the title of a URL that is not there is bold caps in text-2, three lines at most',
      (tester) async {
        await scoped(
          tester,
          const NfArtwork(
            url: null,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
            fallbackTitle: 'The Long Way Round to Glass Harbor',
          ),
        );
        final title = tester.widget<Text>(
          find.text('THE LONG WAY ROUND TO GLASS HARBOR'),
        );
        expect(
          [
            title.maxLines,
            title.overflow,
            title.textAlign,
            title.style!.fontWeight,
            title.style!.color,
            title.style!.fontFamily,
          ],
          [
            3,
            TextOverflow.ellipsis,
            TextAlign.center,
            FontWeight.w700,
            const Color(0xFFABABAB),
            NfFonts.qualifiedFamily,
          ],
        );
        // The loading placeholder has no title: it stays a plain surface.
        await scoped(
          tester,
          const NfArtwork(
            url: u,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
            fallbackTitle: 'Hollow Peak',
          ),
        );
        expect(
          [
            find.byType(Text).evaluate().length,
            find.byType(Icon).evaluate().length,
          ],
          [0, 0],
        );
      },
    );

    for (final direction in TextDirection.values) {
      testWidgets('they sit in the middle of the box in ${direction.name}', (
        tester,
      ) async {
        await scoped(
          tester,
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfArtwork(
                url: null,
                kind: ArtworkKind.poster,
                width: 112,
                height: 168,
                fallbackTitle: 'Hollow Peak',
              ),
              NfArtwork(
                url: 'https://img.example/404.png',
                kind: ArtworkKind.poster,
                width: 112,
                height: 168,
                fallbackTitle: 'Hollow Peak',
              ),
            ],
          ),
          direction: direction,
        );
        await settle(tester);
        final boxes = find.byType(NfArtwork);
        for (final (i, text) in [(0, 'HOLLOW PEAK'), (1, 'Hollow Peak')]) {
          expect(
            tester.getCenter(find.text(text)).dx,
            closeTo(tester.getCenter(boxes.at(i)).dx, .5),
            reason: text,
          );
        }
        expect(
          tester.getCenter(find.byIcon(NfIcons.imageOff)).dx,
          closeTo(tester.getCenter(boxes.at(1)).dx, .5),
        );
      });
    }

    testWidgets(
      'whatever the text size, a failed placeholder never overflows its box',
      (tester) async {
        final cache = FakeArtworkCacheManager();
        for (final scale in [1.0, 2.0]) {
          for (final height in [40.0, 70.0, 80.0, 168.0]) {
            await pumpKit(
              tester,
              // A Center, so that the artwork has the size it is given: the
              // page's constraints are tight.
              Center(
                child: NfArtwork(
                  url: 'https://img.example/404.png',
                  kind: ArtworkKind.still,
                  width: 96,
                  height: height,
                  fallbackTitle: 'The Long Way Round to Glass Harbor',
                ),
              ),
              textScale: scale,
              around: (navigator) => NfArtworkScope(
                resolver: const PassThroughArtworkUrlResolver(),
                cacheManager: cache,
                child: navigator,
              ),
            );
            await settle(tester);
            expect(
              [
                tester.takeException(),
                tester.getSize(find.byType(NfArtwork)),
                find.byIcon(NfIcons.imageOff).evaluate().length,
              ],
              [isNull, Size(96, height), 1],
              reason: '$height dp at ×$scale',
            );
          }
        }
      },
    );
  });

  group('semantics', () {
    testWidgets(
      'a label names the image whatever it shows, and the title under it is not read twice',
      (tester) async {
        final handle = tester.ensureSemantics();
        await scoped(
          tester,
          const NfArtwork(
            url: 'https://img.example/404.png',
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
            semanticLabel: 'Hollow Peak poster',
            fallbackTitle: 'Hollow Peak',
          ),
        );
        await settle(tester);
        final node = tester.getSemantics(find.byType(NfArtwork));
        expect(
          node,
          matchesSemantics(isImage: true, label: 'Hollow Peak poster'),
        );
        // The title is not a node under the image, either.
        expect(node.childrenCount, 0);
        handle.dispose();
      },
    );

    testWidgets('without a label the artwork says nothing, whatever it shows', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await scoped(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfArtwork(
              url: null,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
              fallbackTitle: 'Hollow Peak',
            ),
            NfArtwork(
              url: 'https://img.example/404.png',
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
              fallbackTitle: 'Low Orbit',
            ),
          ],
        ),
      );
      await settle(tester);
      // The title is no node of its own and no part of another's label.
      for (final title in ['HOLLOW PEAK', 'Low Orbit']) {
        final node = tester.getSemantics(find.text(title));
        expect(
          [
            node.label.contains(title),
            node.getSemanticsData().flagsCollection.isImage,
          ],
          [false, false],
          reason: title,
        );
      }
      handle.dispose();
    });
  });

  // What the placeholders draw, in the detail that the cases above leave open:
  // the glyph's colour, the title's, the room between them, a title that says
  // nothing, and when the surface's painter repaints.
  group('the placeholders in detail', () {
    testWidgets(
      'the failed glyph is the text-1 colour at 32 %, its title is text-2, and 4 dp lie between them',
      (tester) async {
        await scoped(
          tester,
          const NfArtwork(
            url: missingUrl,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
            fallbackTitle: 'Low Orbit',
          ),
        );
        await settle(tester);
        final glyph = tester.widget<Icon>(find.byIcon(NfIcons.imageOff)).color!;
        final title = tester.widget<Text>(find.text('Low Orbit'));
        expect(
          [
            glyph.toARGB32() & 0x00FFFFFF,
            glyph.a,
            title.style!.color,
            tester.getRect(find.text('Low Orbit')).top -
                tester.getRect(find.byIcon(NfIcons.imageOff)).bottom,
          ],
          [0xF5F5F5, closeTo(.32, .005), const Color(0xFFABABAB), 4],
        );
      },
    );

    testWidgets(
      'a title that says nothing is no title: no URL shows the plain surface, and a failed load in a tall box shows its glyph alone',
      (tester) async {
        await scoped(
          tester,
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfArtwork(
                url: null,
                kind: ArtworkKind.poster,
                width: 112,
                height: 168,
                fallbackTitle: '',
              ),
              NfArtwork(
                url: missingUrl,
                kind: ArtworkKind.poster,
                width: 112,
                height: 168,
                fallbackTitle: '',
              ),
            ],
          ),
        );
        await settle(tester);
        expect(
          [
            find.byType(Text).evaluate().length,
            find.byIcon(NfIcons.imageOff).evaluate().length,
          ],
          [0, 1],
        );
      },
    );

    test('the painter of the surface repaints for another colour or another fade, and for neither of the same two', () {
      const colour = Color(0xFF141414);
      const another = Color(0xFF202020);
      const fade = AlwaysStoppedAnimation<double>(0);
      const otherFade = AlwaysStoppedAnimation<double>(1);
      ArtworkSurfacePainter painter(Color c, Animation<double> f) =>
          ArtworkSurfacePainter(color: c, fade: f);
      expect(
        [
          painter(colour, fade).shouldRepaint(painter(colour, fade)),
          painter(colour, fade).shouldRepaint(painter(another, fade)),
          painter(colour, fade).shouldRepaint(painter(colour, otherFade)),
        ],
        [false, true, true],
      );
    });
  });

  // What `NfArtwork` shows in place of a picture, and the debug checks it makes
  // of its box, are in files of their own that the kit keeps to itself (1F
  // Ruling 39).
  test('the barrel exports neither the placeholders nor the box checks', () {
    expect(
      barrelExports().keys.where(
        (path) =>
            path.endsWith('artwork_placeholders.dart') ||
            path.endsWith('artwork_box_checks.dart'),
      ),
      isEmpty,
    );
  });
}
