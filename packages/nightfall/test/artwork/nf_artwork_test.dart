// The tests of the brief of `NfArtwork` (1F-3), and the golden of its four
// states. The rest of what it does is in `nf_artwork_decision_test.dart`,
// `nf_artwork_fade_test.dart`, `nf_artwork_placeholders_test.dart`,
// `nf_artwork_boxes_test.dart` and `nf_artwork_audit_test.dart`. Plan 3E's
// lever 2 adds the decode scale's two (Task 3E-13).

import 'dart:async';
import 'dart:convert' show base64Decode;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show FileResponse;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';
import '../support/kit_harness.dart';
import '../support/probes.dart';

void main() {
  testWidgets(
    'decode width for every kind on the phone, desktop and TV presets',
    (tester) async {
      const boxes = {
        ArtworkKind.poster: Size(112, 168),
        ArtworkKind.card: Size(200, 113),
        ArtworkKind.backdrop: Size(390, 219),
        ArtworkKind.logo: Size(240, 96),
        ArtworkKind.avatar: Size(72, 72),
        ArtworkKind.still: Size(128, 72),
      };
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final MapEntry(key: kind, value: box) in boxes.entries) {
          final r = RecordingArtworkResolver();
          final fit = kind == ArtworkKind.logo ? BoxFit.contain : BoxFit.cover;
          await scoped(
            tester,
            NfArtwork(
              url: u,
              kind: kind,
              width: box.width,
              height: box.height,
              fit: fit,
            ),
            preset: preset,
            resolver: r,
          );
          final want = artworkDecodeTarget(
            box: box,
            devicePixelRatio: preset.devicePixelRatio,
            kind: kind,
            fit: fit,
          );
          expect(
            [
              provider(tester).width,
              provider(tester).height,
              provider(tester).allowUpscaling,
              r.widths.single,
            ],
            [want.width, want.height, false, want.resolverWidth],
            reason: '${preset.name} $kind',
          );
        }
      }
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
        ),
        preset: FormFactorPreset.tv,
      );
      expect(provider(tester).width, 224); // 112 dp × DPR 2, no TV scaling
    },
  );

  // Plan 3E's lever 2 (Task 3E-13; Ruling 3E-24): a decode scale, the
  // fraction of the drawn width a picture is decoded at, on the ladder, as a
  // TV-low hero's backdrops under its scrim are. The picture is still drawn
  // across its box, and a fixed artwork's laid-out size checks against the
  // scaled decode, so nothing is reported.
  testWidgets(
    'a decode scale decodes the picture at that fraction of its drawn width, on the decode ladder, and draws it at its box',
    (tester) async {
      const scale = 0.75;
      const box = Size(390, 219);
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final expand in [false, true]) {
          final why = '${preset.name}${expand ? ', expanding' : ''}';
          await scoped(
            tester,
            expand
                ? SizedBox.fromSize(
                    size: box,
                    child: const NfArtwork.expand(
                      url: u,
                      kind: ArtworkKind.backdrop,
                      decodeScale: scale,
                    ),
                  )
                : const NfArtwork(
                    url: u,
                    kind: ArtworkKind.backdrop,
                    width: 390,
                    height: 219,
                    decodeScale: scale,
                  ),
            preset: preset,
            w: 1280,
            h: 720,
          );
          // A backdrop crops to fill: drawn as wide as the box, or as its
          // height at 16:9 when that is wider, in device pixels.
          final drawn =
              math.max(
                box.width,
                box.height * ArtworkKind.backdrop.nominalAspect!,
              ) *
              preset.devicePixelRatio;
          final width = quantizeDecodeWidth(drawn * scale);
          expect(
            [
              provider(tester).width,
              provider(tester).height,
              provider(tester).policy,
              provider(tester).allowUpscaling,
            ],
            [width, null, ResizeImagePolicy.exact, false],
            reason: why,
          );
          expect(
            width,
            lessThan(quantizeDecodeWidth(drawn)),
            reason: '$why: less than the whole decode',
          );
          // Drawn at its box, from the smaller decode.
          await settle(tester);
          expect(
            [
              tester.getSize(find.byType(NfArtwork)),
              tester.getSize(find.byType(Image)),
              shownRaw(tester).image!.width,
              shownImage(tester).fit,
            ],
            [box, box, width, BoxFit.cover],
            reason: why,
          );
          expect(tester.takeException(), isNull, reason: '$why: no report');
        }
      }
    },
  );

  testWidgets(
    'a scale of 1 decodes as before, and one outside (0, 1] is an assertion',
    (tester) async {
      const box = Size(390, 219);
      final want = artworkDecodeTarget(
        box: box,
        devicePixelRatio: FormFactorPreset.tv.devicePixelRatio,
        kind: ArtworkKind.backdrop,
      );
      for (final given in [false, true]) {
        final r = RecordingArtworkResolver();
        await scoped(
          tester,
          given
              ? const NfArtwork(
                  url: u,
                  kind: ArtworkKind.backdrop,
                  width: 390,
                  height: 219,
                  decodeScale: 1,
                )
              : const NfArtwork(
                  url: u,
                  kind: ArtworkKind.backdrop,
                  width: 390,
                  height: 219,
                ),
          preset: FormFactorPreset.tv,
          resolver: r,
        );
        expect(
          [
            provider(tester).width,
            provider(tester).height,
            provider(tester).policy,
            r.widths.single,
          ],
          [want.width, want.height, want.policy, want.resolverWidth],
          reason: given ? 'a scale of 1' : 'no scale',
        );
      }
      // None, a negative, more than whole, and no number at all.
      for (final scale in [0.0, -0.5, 1.5, double.infinity, double.nan]) {
        expect(
          () => NfArtwork(
            url: u,
            kind: ArtworkKind.backdrop,
            width: 390,
            height: 219,
            decodeScale: scale,
          ),
          throwsAssertionError,
          reason: '$scale',
        );
        expect(
          () => NfArtwork.expand(
            url: u,
            kind: ArtworkKind.backdrop,
            decodeScale: scale,
          ),
          throwsAssertionError,
          reason: '$scale, expanding',
        );
      }
    },
  );

  testWidgets(
    'a real decode stays within 5 % of the drawn size and is audited',
    (tester) async {
      // Two statements: a cascade on a class name works on its `Type`, and not
      // on its statics, so `ArtworkDecodeAudit..recording = true..clear()` of
      // the brief does not compile.
      ArtworkDecodeAudit.recording = true;
      ArtworkDecodeAudit.clear();
      addTearDown(() => ArtworkDecodeAudit.recording = false);
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
        ),
      );
      await settle(tester);
      final rec = ArtworkDecodeAudit.records.single;
      expect(
        [rec.decoded.width, rec.requestedWidth, rec.excess <= 1.05],
        [347, 347, true],
      ); // a 780 × 1170 source drawn 336 px wide
    },
  );

  testWidgets(
    'the first decode fades in over 120 ms with no layer; a memory-cache hit shows at once',
    (tester) async {
      final cache = await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
        ),
      );
      await settle(tester);
      final img = tester.widget<Image>(find.byType(Image));
      expect(img.opacity!.value, lessThan(1));
      await tester.pump(const Duration(milliseconds: 60));
      expect(img.opacity!.value, closeTo(.5, .2));
      await tester.pumpAndSettle();
      Finder inArt(Type t) =>
          find.descendant(of: find.byType(NfArtwork), matching: find.byType(t));
      expect(
        [
          img.opacity!.value,
          inArt(FadeTransition).evaluate().length,
          inArt(Opacity).evaluate().length,
        ],
        [1.0, 0, 0],
      );
      await pumpKit(
        tester,
        const SizedBox(),
      ); // unmount; the decoded image stays in the memory cache
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
        ),
        reuse: cache,
      );
      expect(
        [
          tester.widget<Image>(find.byType(Image)).opacity!.value,
          tester.binding.hasScheduledFrame,
          cache.requests.length,
        ],
        [1.0, false, 1],
      );
    },
  );

  testWidgets(
    'placeholders are static: #141414 while loading; failed = image-off at 32 % + title; no URL = the title in caps',
    (tester) async {
      await scoped(
        tester,
        const NfArtwork(
          url: null,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
          fallbackTitle: 'Hollow Peak',
        ),
      );
      expect(
        [
          surfaceColor(tester, find.byType(NfArtwork)),
          find.text('HOLLOW PEAK').evaluate().length,
          tester.binding.hasScheduledFrame,
        ],
        [const Color(0xFF141414), 1, false],
      );
      await scoped(
        tester,
        const NfArtwork(
          url: 'https://img.example/404.png',
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
          fallbackTitle: 'Hollow Peak',
        ),
      );
      await settle(tester);
      expect(
        [
          tester.widget<Icon>(find.byIcon(NfIcons.imageOff)).color!.a,
          tester.getSize(find.byIcon(NfIcons.imageOff)).width,
          find.text('Hollow Peak').evaluate().length,
        ],
        [closeTo(.32, .01), 32, 1],
      );
    },
  );

  testWidgets(
    'an animated source stops on its first frame: no idle animation',
    (tester) async {
      final gif = base64Decode(twoFrameGifBase64);
      expect(
        (await tester.runAsync(() => ui.instantiateImageCodec(gif)))!
            .frameCount,
        2,
      );
      final cache = FakeArtworkCacheManager(
        files: {
          u: [await gifFile(tester)],
        },
      ); // 1F-2's fixture
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
        ),
        reuse: cache,
      );
      await settle(tester);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'a box growing 300 → 330 dp decodes three times, keeping the old image meanwhile',
    (tester) async {
      final width = ValueNotifier(300.0);
      await scoped(
        tester,
        ValueListenableBuilder<double>(
          valueListenable: width,
          builder: (c, w, _) => SizedBox(
            width: w,
            height: w * 1.5,
            child: const NfArtwork.expand(url: u, kind: ArtworkKind.poster),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      final seen = <int?>{};
      for (var w = 300.0; w <= 330; w++) {
        width.value = w;
        await tester.pump();
        seen.add(provider(tester).width);
      }
      expect(
        [seen, tester.widget<Image>(find.byType(Image)).gaplessPlayback],
        [
          {305, 318, 332},
          true,
        ],
      );
    },
  );

  testWidgets(
    'semantics: a labelled image when given a label, otherwise hidden; Reduce Motion keeps the fade',
    (tester) async {
      final handle = tester.ensureSemantics();
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
          semanticLabel: 'Glass Harbor poster',
        ),
        reduceMotion: true,
      );
      expect(
        tester.getSemantics(find.byType(NfArtwork)),
        matchesSemantics(isImage: true, label: 'Glass Harbor poster'),
      );
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester.widget<Image>(find.byType(Image)).opacity!.value,
        closeTo(.5, .2),
      );
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
        ),
      );
      expect(
        find.descendant(
          of: find.byType(NfArtwork),
          matching: find.byType(ExcludeSemantics),
        ),
        findsOneWidget,
      );
      handle.dispose();
    },
  );

  testWidgets(
    'alignment places the picture in its box, centred unless it is given',
    (tester) async {
      // Plan 3C, Ruling 3C-56: a hero's logo starts where its title would.
      // The placeholders stay centred: alignment is the picture's.
      for (final (given, expected) in const [
        (null, Alignment.center),
        (AlignmentDirectional.topStart, AlignmentDirectional.topStart),
      ]) {
        await scoped(
          tester,
          given == null
              ? const NfArtwork(
                  url: u,
                  kind: ArtworkKind.logo,
                  width: 200,
                  height: 100,
                  fit: BoxFit.contain,
                )
              : NfArtwork(
                  url: u,
                  kind: ArtworkKind.logo,
                  width: 200,
                  height: 100,
                  fit: BoxFit.contain,
                  alignment: given,
                ),
        );
        expect(
          tester.widget<NfArtwork>(find.byType(NfArtwork)).alignment,
          expected,
        );
        expect(shownImage(tester).alignment, expected);
      }
    },
  );

  group('the specimen of the golden', () {
    testWidgets('shows its four states on every preset, in both directions', (
      tester,
    ) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final shot = await pumpSpecimen(
            tester,
            const _ArtworkSpecimen(),
            preset: preset,
            direction: direction,
          );
          final reason = '${preset.name} ${direction.name}';
          expect(tester.takeException(), isNull, reason: reason);
          final size = tester.getSize(shot);
          expect(
            size.width <= preset.logicalSize.width &&
                size.height <= preset.logicalSize.height,
            isTrue,
            reason: '$reason: $size',
          );
          // Loading: no glyph and no text. No URL: its title in caps. Failed:
          // the glyph with a title, and the glyph alone under 70 dp. Of the
          // four, only the loading artwork builds an `Image`: a failed artwork
          // shows its placeholder itself (1F Ruling 22).
          expect(
            [
              find.byIcon(NfIcons.imageOff).evaluate().length,
              find.textContaining('LONG WAY').evaluate().length,
              find.textContaining('Long Way').evaluate().length,
              find.byType(Image).evaluate().length,
            ],
            [2, 1, 1, 1],
            reason: reason,
          );
        }
      }
    });
  });

  kitGolden(
    'nf_artwork',
    () => const _ArtworkSpecimen(),
  ); // loading, no URL + title, failed + title, failed under 70 dp
}

/// The URL whose load never gives a file, so that its artwork stays loading.
const String _never = 'https://img.example/never.png';

/// A cache manager whose [_never] URL gives nothing, ever, and whose other URLs
/// are the fake's: a 404, since no file is held for them.
class _SpecimenCacheManager extends ScriptedArtworkCacheManager {
  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) =>
      url == _never ? StreamController<FileResponse>().stream : null;
}

/// The golden's specimen: a poster that is loading, one with no URL and a long
/// title, one that failed with the same title, and a box under 70 dp high that
/// failed. Nothing decodes: the loading one waits for ever and the failed ones
/// are 404s.
class _ArtworkSpecimen extends StatefulWidget {
  const _ArtworkSpecimen();

  @override
  State<_ArtworkSpecimen> createState() => _ArtworkSpecimenState();
}

class _ArtworkSpecimenState extends State<_ArtworkSpecimen> {
  final _cache = _SpecimenCacheManager();

  static const _title = 'The Long Way Round to Glass Harbor';

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(width: 12, height: 12);
    return NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: _cache,
      child: const Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfArtwork(
                  url: _never,
                  kind: ArtworkKind.poster,
                  width: 112,
                  height: 168,
                  fallbackTitle: _title,
                ),
                gap,
                NfArtwork(
                  url: null,
                  kind: ArtworkKind.poster,
                  width: 112,
                  height: 168,
                  fallbackTitle: _title,
                ),
              ],
            ),
            gap,
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NfArtwork(
                  url: 'https://img.example/404.png',
                  kind: ArtworkKind.poster,
                  width: 112,
                  height: 168,
                  fallbackTitle: _title,
                ),
                gap,
                NfArtwork(
                  url: 'https://img.example/404-wide.png',
                  kind: ArtworkKind.still,
                  width: 112,
                  height: 63,
                  fallbackTitle: _title,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
