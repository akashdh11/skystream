// What `NfArtwork` does with a box that cannot be drawn in (empty, or with a
// side that has no end) and with a size that a parent forces on a fixed one
// (1F Rulings 11 and 15).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';
import '../support/probes.dart';

void main() {
  // 1F Ruling 11: a box that is empty or unbounded builds the placeholder and
  // fetches nothing, so no width reaches `artworkDecodeTarget` that its asserts
  // refuse, and release, where they are gone, never meets infinity.
  group('a box that cannot be drawn', () {
    testWidgets('an empty box fetches nothing', (tester) async {
      for (final (width, height) in const [(0.0, 100.0), (100.0, 0.0)]) {
        final r = RecordingArtworkResolver();
        final cache = await scoped(
          tester,
          SizedBox(
            width: width,
            height: height,
            child: const NfArtwork.expand(url: u, kind: ArtworkKind.poster),
          ),
          resolver: r,
        );
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          [
            cache.requests,
            r.widths,
            find.byType(Image).evaluate().length,
            surfaceColor(tester, find.byType(NfArtwork)),
          ],
          [isEmpty, isEmpty, 0, const Color(0xFF141414)],
          reason: '$width × $height',
        );
      }
      // The fixed box is refused as the expanding one is.
      final cache = await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: 0,
          height: 168,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        [cache.requests, find.byType(Image).evaluate().length],
        [isEmpty, 0],
      );
    });

    testWidgets(
      'an unbounded box shows the placeholder, fetches nothing and reports it',
      (tester) async {
        final r = RecordingArtworkResolver();
        final cache = await scoped(
          tester,
          const Row(
            children: [NfArtwork.expand(url: u, kind: ArtworkKind.poster)],
          ),
          resolver: r,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          [
            cache.requests,
            r.widths,
            find.byType(Image).evaluate().length,
            surfaceColor(tester, find.byType(NfArtwork)),
          ],
          [isEmpty, isEmpty, 0, const Color(0xFF141414)],
        );
        final error = tester.takeException();
        expect(error, isA<FlutterError>());
        final text = error.toString();
        expect(
          [text.contains('NfArtwork.expand'), text.contains('width')],
          [true, true],
          reason: text,
        );
      },
    );

    testWidgets(
      'the report names the side that is unbounded, or both, and is made once for each state',
      (tester) async {
        final reports = <FlutterErrorDetails>[];
        final handler = FlutterError.onError;
        FlutterError.onError = reports.add;
        try {
          // What the report says it is about, which is its first line: the
          // hints under it speak of both sides.
          String summary() => (reports.last.exception as FlutterError)
              .diagnostics
              .first
              .toString();
          final redraw = ValueNotifier(0);
          // A column's child has an unbounded height.
          await scoped(
            tester,
            ValueListenableBuilder<int>(
              valueListenable: redraw,
              builder: (c, n, _) => Column(
                children: [
                  NfArtwork.expand(
                    url: u,
                    kind: ArtworkKind.poster,
                    semanticLabel: '$n',
                  ),
                ],
              ),
            ),
          );
          // The same state is built and laid out again, and reports nothing
          // more.
          for (var i = 0; i < 3; i++) {
            redraw.value++;
            await tester.pump();
          }
          expect(reports, hasLength(1));
          expect(summary(), contains('NfArtwork.expand'));
          expect(
            [summary().contains('height'), summary().contains('width')],
            [true, false],
          );
          reports.clear();
          // A row's child, an unbounded width.
          await scoped(
            tester,
            const Row(
              children: [NfArtwork.expand(url: u, kind: ArtworkKind.poster)],
            ),
          );
          expect(reports, hasLength(1));
          expect(
            [summary().contains('height'), summary().contains('width')],
            [false, true],
          );
          reports.clear();
          // Neither side is bounded.
          await scoped(
            tester,
            const UnconstrainedBox(
              child: NfArtwork.expand(url: u, kind: ArtworkKind.poster),
            ),
          );
          expect(reports, hasLength(1));
          expect(
            [summary().contains('height'), summary().contains('width')],
            [true, true],
          );
          // A bounded box is no mistake.
          reports.clear();
          await scoped(
            tester,
            const SizedBox(
              width: 100,
              height: 150,
              child: NfArtwork.expand(url: u, kind: ArtworkKind.poster),
            ),
          );
          expect(reports, isEmpty);
        } finally {
          FlutterError.onError = handler;
        }
      },
    );

    testWidgets(
      'a fixed box that is not finite is refused as an unbounded one is',
      (tester) async {
        final r = RecordingArtworkResolver();
        final cache = await scoped(
          tester,
          const SizedBox(
            width: 200,
            child: NfArtwork(
              url: u,
              kind: ArtworkKind.poster,
              width: double.infinity,
              height: 100,
            ),
          ),
          resolver: r,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          [cache.requests, r.widths, find.byType(Image).evaluate().length],
          [isEmpty, isEmpty, 0],
        );
        final text = tester.takeException().toString();
        expect(
          [text.contains('NfArtwork'), text.contains('width')],
          [true, true],
          reason: text,
        );
        // In a parent that gives no limit along the side the box is 0 there, as
        // an expanding artwork's is, and the report is the only error. A second
        // would turn the one that is taken here into a message that says there
        // were several.
        for (final (parent, side, size) in [
          (
            const Row(
              children: [
                NfArtwork(
                  url: u,
                  kind: ArtworkKind.poster,
                  width: double.infinity,
                  height: 100,
                ),
              ],
            ),
            'width',
            const Size(0, 100),
          ),
          (
            const Column(
              children: [
                NfArtwork(
                  url: u,
                  kind: ArtworkKind.poster,
                  width: 100,
                  height: double.infinity,
                ),
              ],
            ),
            'height',
            const Size(100, 0),
          ),
        ]) {
          await scoped(tester, parent);
          final error = tester.takeException();
          expect(error, isA<FlutterError>(), reason: '$error');
          expect(
            [
              error.toString().contains(side),
              tester.getSize(find.byType(NfArtwork)),
            ],
            [true, size],
            reason: '$error',
          );
        }
      },
    );

    testWidgets(
      'a box that goes empty and comes back shows the image at once',
      (tester) async {
        final width = ValueNotifier(300.0);
        final cache = await scoped(
          tester,
          growingSlot(width, height: 450),
          preset: FormFactorPreset.desktop,
        );
        await settle(tester);
        await tester.pumpAndSettle();
        width.value = 0;
        await tester.pump();
        expect(
          [find.byType(Image).evaluate().length, cache.requests.length],
          [0, 1],
        );
        width.value = 300;
        await tester.pump();
        expect(
          [
            shownImage(tester).opacity!.value,
            shownRaw(tester).image != null,
            tester.binding.hasScheduledFrame,
            cache.requests.length,
          ],
          [1.0, true, false, 1],
        );
      },
    );
  });

  // 1F Ruling 15: a fixed artwork decides from the size it is given, as `Image`'s
  // `cacheWidth` does. A parent that forces another size on it gets a decode made
  // for the declared one, soft or too large, and the audit records the declared
  // box. A debug build says so, once.
  group('the size a fixed artwork is laid out at', () {
    testWidgets('a fixed artwork forced to another size reports it, once', (
      tester,
    ) async {
      final declared = ValueNotifier(168.0);
      final redraw = ValueNotifier(0);
      Widget slot(double width, double height) => ListenableBuilder(
        listenable: Listenable.merge([declared, redraw]),
        builder: (c, _) => SizedBox(
          width: width,
          height: height,
          child: NfArtwork(
            url: u,
            kind: ArtworkKind.poster,
            width: 112,
            height: declared.value,
            semanticLabel: '${redraw.value}',
          ),
        ),
      );
      await scoped(tester, slot(200, 300));
      final error = tester.takeException();
      expect(error, isA<FlutterError>());
      final report = error! as FlutterError;
      expect(
        [
          report.diagnostics.first.toString().startsWith('NfArtwork '),
          report.toString().contains('NfArtwork.expand'),
        ],
        [true, true],
        reason: report.toString(),
      );
      // The state has said it. A rebuild, a frame, and another decision (the
      // artwork's own height changes) say nothing more.
      redraw.value++;
      await tester.pump();
      declared.value = 170;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a size that decodes the same reports nothing, and one that decodes another thing does, whichever side differs',
      (tester) async {
        Future<Object?> reportOf(Widget child) async {
          await scoped(tester, child);
          return tester.takeException();
        }

        // The same decode: 112.2 dp is 336.6 px, which is on the rung of
        // 336 px, and the width that the resolver is asked for, which
        // differs, is left out of it.
        expect(
          await reportOf(
            const SizedBox(width: 112.2, height: 168, child: posterArtwork),
          ),
          isNull,
        );
        expect(
          await reportOf(
            const SizedBox(width: 112, height: 168, child: posterArtwork),
          ),
          isNull,
        );
        // Another width.
        expect(
          await reportOf(
            const SizedBox(width: 120, height: 168, child: posterArtwork),
          ),
          isA<FlutterError>(),
        );
        // A fit that reads both sides: the height alone differs.
        expect(
          await reportOf(
            const SizedBox(
              width: 240,
              height: 120,
              child: NfArtwork(
                url: u,
                kind: ArtworkKind.logo,
                width: 240,
                height: 96,
                fit: BoxFit.contain,
              ),
            ),
          ),
          isA<FlutterError>(),
        );
        // An expanding artwork decides from the box it has.
        expect(
          await reportOf(
            const SizedBox(
              width: 200,
              height: 300,
              child: NfArtwork.expand(url: u, kind: ArtworkKind.poster),
            ),
          ),
          isNull,
        );
      },
    );
  });
}
