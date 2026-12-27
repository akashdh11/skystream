import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/tokens/nf_type.dart' show scaledLineHeight;
import 'package:sky_test/drawn_contrast.dart' show DrawnWindow;
import 'package:sky_test/over_art.dart'
    show contrastOfBox, drawFine, expectReadsOverArt;
import 'package:sky_test/sky_test.dart';

import '../../support/artwork_fixtures.dart';
import '../../support/contrast.dart';
import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';

// The owner, 26 December 2026: the shade over the big picture is only as dark as
// its words need. They read on any picture all the same, and a plain white one is
// the worst: these draw the hero over one and measure every word and sign by the
// pixels, on every frame. `hero_scrim_test.dart`
// reads the shade as numbers, and the goldens at the end keep the look.

const Color _white = Color(0xFFFFFFFF);
const Color _text1 = Color(0xFFF5F5F5);

const String _picture = 'https://img.example/white.png';

const NfHeroSlide _slide = NfHeroSlide(
  key: 'glass-harbor',
  title: 'Glass Harbor',
  backdropUrl: _picture,
  provider: 'Nimbus',
  type: 'Movie',
  genres: 'Sci-Fi · Drama',
  year: '2024',
  rating: '7.9',
);

/// A slide whose words take all the room they have.
const NfHeroSlide _long = NfHeroSlide(
  key: 'lantern',
  title: 'The Lantern at the End of the Harbour and the Winter That Follows',
  backdropUrl: _picture,
  provider: 'Nimbus',
  type: 'Series',
  genres: 'Science Fiction · Mystery · Drama · Adventure',
  year: '2024',
  rating: '7.9',
);

/// The same slide with nothing over its title.
const NfHeroSlide _bare = NfHeroSlide(
  key: 'glass-harbor',
  title: 'Glass Harbor',
  backdropUrl: _picture,
  type: 'Movie',
);

/// What comes after it in the queue, over the same picture.
const List<NfHeroSlide> _next = [
  NfHeroSlide(key: 'b', title: 'Night Tide', backdropUrl: _picture),
  NfHeroSlide(key: 'c', title: 'Low Water', backdropUrl: _picture),
  NfHeroSlide(key: 'd', title: 'Salt Line', backdropUrl: _picture),
  NfHeroSlide(key: 'e', title: 'Paper Moon', backdropUrl: _picture),
];

/// The frames, each with a window of it.
const List<FormFactorPreset> _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletLandscape,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.desktopNarrow,
  FormFactorPreset.tv,
];

/// The hero as it is drawn, a pixel a dp unless [_draw] was asked for more.
final class _Shot {
  _Shot(this._bytes, this._width);

  final ByteData _bytes;
  final int _width;

  Color _at(int x, int y) {
    final i = (y * _width + x) * 4;
    return Color.fromARGB(
      255,
      _bytes.getUint8(i),
      _bytes.getUint8(i + 1),
      _bytes.getUint8(i + 2),
    );
  }

  /// The least contrast of [text] with the pixels 1 dp above and 1 dp below
  /// [box], all along it. Not with those beside it, which a title's last letter
  /// reaches into: a title is tracked tighter than its letters are wide.
  double around(Rect box, Color text) {
    var least = double.infinity;
    for (final y in [box.top.floor() - 1, box.bottom.ceil()]) {
      for (var x = box.left.floor(); x < box.right.ceil(); x++) {
        final contrast = contrastRatio(text, _at(x, y));
        if (contrast < least) least = contrast;
      }
    }
    return least;
  }

  /// How bright, of 255, the brightest pixel of the rows from [from] to [to] is.
  int brightest(int from, int to) {
    var most = 0;
    for (var i = from * _width * 4; i < to * _width * 4; i += 4) {
      most = math.max(most, _bytes.getUint8(i));
    }
    return most;
  }

  /// How bright, of 255, the darkest pixel of [row] is, but for its last, which
  /// the window may end part of the way through.
  int darkest(int row) {
    var least = 255;
    for (var i = row * _width * 4; i < ((row + 1) * _width - 1) * 4; i += 4) {
      least = math.min(least, _bytes.getUint8(i));
    }
    return least;
  }

  /// The lowest row with a pixel as bright as text.
  int get lowestInk {
    var y = _bytes.lengthInBytes ~/ (_width * 4) - 1;
    while (y >= 0 && brightest(y, y + 1) < 128) {
      y--;
    }
    return y;
  }

  /// The least contrast of [text] with any pixel of the first [height] rows.
  double over(int height, Color text) {
    var least = double.infinity;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < _width; x++) {
        final contrast = contrastRatio(text, _at(x, y));
        if (contrast < least) least = contrast;
      }
    }
    return least;
  }
}

/// Pumps [hero], over a white picture, at the top of a page, and answers what
/// finds its own picture, which starts where the page does.
Future<Finder> _pump(
  WidgetTester tester,
  Widget hero, {
  required FormFactorPreset preset,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
  bool fine = false,
}) async {
  final shot = GlobalKey();
  await pumpKit(
    tester,
    // As the app's own page: without it a `Text` is underlined in yellow.
    Material(
      type: MaterialType.transparency,
      child: SingleChildScrollView(
        child: RepaintBoundary(key: shot, child: hero),
      ),
    ),
    preset: preset,
    direction: direction,
    textScale: textScale,
    around: (navigator) => NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: _cache,
      child: navigator,
    ),
  );
  if (fine) await drawFine(tester);
  await settle(tester);
  // Past the picture's own fade.
  await tester.pump(const Duration(seconds: 1));
  expect(tester.takeException(), isNull);
  return find.byKey(shot);
}

/// Draws a hero of [slide], with [room] of its page round it, on [ground] where
/// the page is not to be black, and takes its picture, [pixels] to a dp.
Future<_Shot> _draw(
  WidgetTester tester,
  NfHeroSlide slide, {
  required FormFactorPreset preset,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
  double contentTopInset = 0,
  EdgeInsets room = EdgeInsets.zero,
  Color ground = const Color(0x00000000),
  double pixels = 1,
}) async {
  final hero = await _pump(
    tester,
    ColoredBox(
      color: ground,
      child: Padding(
        padding: room,
        child: NfHero(
          id: 'hero',
          slides: [slide],
          positionLabel: _position,
          contentTopInset: contentTopInset,
        ),
      ),
    ),
    preset: preset,
    direction: direction,
    textScale: textScale,
  );
  return _shoot(tester, hero, pixels);
}

/// The picture of what [hero] finds, as [_pump] answers it, [pixels] to a dp.
Future<_Shot> _shoot(
  WidgetTester tester,
  Finder hero, [
  double pixels = 1,
]) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(hero);
  final shot = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixels);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final shot = _Shot(bytes!, image.width);
    image.dispose();
    return shot;
  });
  return shot!;
}

String _position(int number, int count) => '$number of $count';

late FakeArtworkCacheManager _cache;

Future<void> _whitePicture(WidgetTester tester) async {
  _cache = FakeArtworkCacheManager(
    files: {
      _picture: [await pngFile(tester, 320, 180, color: _white)],
    },
  );
}

Finder _part(String name) => find.byKey(ValueKey<String>('nf.hero.$name'));

void main() {
  // The image cache outlives a test.
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  for (final preset in _presets) {
    testWidgets(
      '${preset.name}: over a plain white picture every word reads 4.5:1, a large title and a sign 3:1, at 100 and 200 % text, in both directions, with a long title and long facts too',
      (tester) async {
        await _whitePicture(tester);
        for (final slide in const [_slide, _long, _bare]) {
          for (final textScale in [1.0, 2.0]) {
            for (final direction in TextDirection.values) {
              final hero = await _pump(
                tester,
                NfHero(
                  id: 'hero',
                  slides: [slide, ..._next],
                  positionLabel: _position,
                ),
                preset: preset,
                direction: direction,
                textScale: textScale,
                fine: true,
              );
              final why =
                  '"${slide.title}", ${preset.name} ${direction.name} at '
                  '$textScale';
              await expectReadsOverArt(tester, hero, reason: why);
              // It is the white picture that was measured, and it is seen, in
              // the art's top end corner, over every shade of these windows.
              final art = tester.getRect(_part('art'));
              expect(
                (await DrawnWindow.of(tester)).luminanceAt(
                  Offset(
                    direction == TextDirection.ltr
                        ? art.right - 24
                        : art.left + 24,
                    art.top + 12,
                  ),
                ),
                greaterThan(.5),
                reason: why,
              );
            }
          }
        }
      },
    );
  }

  testWidgets(
    'the dashes read 3:1 over a plain white picture, the current one and the others',
    (tester) async {
      await _whitePicture(tester);
      for (final preset in _presets) {
        final hero = await _pump(
          tester,
          const NfHero(
            id: 'hero',
            slides: [_slide, ..._next],
            positionLabel: _position,
          ),
          preset: preset,
          fine: true,
        );
        expect(hero, findsOneWidget);
        final drawn = await DrawnWindow.of(tester);
        for (var i = 0; i < 5; i++) {
          final dash = find.byKey(ValueKey<String>('nf.hero.dash.$i'));
          if (dash.evaluate().isEmpty) continue;
          expect(
            contrastOfBox(drawn, tester.getRect(dash)),
            greaterThanOrEqualTo(3),
            reason: '${preset.name}, dash $i',
          );
        }
      }
    },
  );

  testWidgets(
    "the words that a page lays bare over the art's top read on a plain white picture by the shade that the hero has down to their foot, large ones 3:1 and small ones 4.5:1, at 100 and 200 % text",
    (tester) async {
      await _whitePicture(tester);
      for (final preset in _presets) {
        // A TV's page lays nothing over its card.
        if (preset == FormFactorPreset.tv) continue;
        for (final textScale in [1.0, 2.0]) {
          final hero = await _pump(
            tester,
            const _Specimen(),
            preset: preset,
            textScale: textScale,
            fine: true,
          );
          await expectReadsOverArt(
            tester,
            hero,
            reason: '${preset.name} at $textScale',
          );
        }
      }
    },
  );

  testWidgets(
    "the system's bar over the art's top reads 4.5:1 on a plain white picture down to its foot; a TV's card has no shade there",
    (tester) async {
      await _whitePicture(tester);
      addTearDown(tester.view.resetViewPadding);
      for (final (preset, bars) in const [
        (FormFactorPreset.phonePortrait, [24, 47, 59]),
        (FormFactorPreset.phoneLandscape, [24, 47, 59]),
        (FormFactorPreset.tabletLandscape, [24, 47, 59]),
        (FormFactorPreset.tabletPortrait, [24, 47, 59]),
        (FormFactorPreset.tv, [48]),
      ]) {
        for (final bar in bars) {
          tester.view.viewPadding = FakeViewPadding(
            top: bar * preset.devicePixelRatio,
          );
          final shot = await _draw(tester, _slide, preset: preset);
          if (preset == FormFactorPreset.tv) {
            final card = tester.getRect(_part('art'));
            expect(
              shot._at(card.right.round() - 32, card.top.round() + 8).r,
              greaterThan(.95),
            );
          } else {
            expect(
              shot.over(bar + 1, _text1),
              greaterThanOrEqualTo(4.5),
              reason: '${preset.name}, $bar dp',
            );
          }
        }
      }
    },
  );

  testWidgets(
    "the queue's words read 4.5:1 over a plain white picture, its heading, the position and each title, at 100 and 200 % text, in both directions, beside every word and beside a title alone, in a low window too",
    (tester) async {
      // They stand on a see-through black of their own, where no shade reaches.
      await _whitePicture(tester);
      for (final slide in const [
        _slide,
        NfHeroSlide(key: 'a', title: 'Low Tide', backdropUrl: _picture),
      ]) {
        for (final direction in TextDirection.values) {
          for (final (height, textScale) in [
            (900.0, 1.0),
            (900.0, 2.0),
            (640.0, 1.0),
            (640.0, 2.0),
          ]) {
            final why =
                '"${slide.title}" ${direction.name} in $height at $textScale';
            final hero = await _pump(
              tester,
              NfHero(
                id: 'hero',
                slides: [slide, ..._next],
                positionLabel: _position,
                queueLabel: 'Up Next',
              ),
              preset: FormFactorPreset.desktop,
              direction: direction,
              textScale: textScale,
              fine: true,
            );
            tester.view.physicalSize =
                Size(1440, height) * tester.view.devicePixelRatio;
            await tester.pump();
            await settle(tester);
            await tester.pump(const Duration(seconds: 1));
            final queue = find.byType(NfHeroQueue);
            expect(queue, findsOneWidget, reason: why);
            expect(find.descendant(of: hero, matching: queue), findsOneWidget);
            await expectReadsOverArt(tester, queue, reason: why);
          }
        }
      }
    },
  );

  testWidgets(
    'a title cut with an ellipsis keeps the feet of its letters, in one line and in two',
    (tester) async {
      await _whitePicture(tester);
      // A g and a y reach under display's line of 1.1, a comma under a letter,
      // as Latvian has it, lower still, and a cut text is clipped to its own
      // box. With no picture the title is all that is bright.
      NfHeroSlide titled(String title) => NfHeroSlide(key: 'cut', title: title);
      for (final word in const ['gy', 'ņķ']) {
        final cut = titled(List.filled(40, word).join(' '));
        for (final (preset, topInset, lines) in const [
          // Sideways, under a toolbar, the title has one line.
          (FormFactorPreset.phoneLandscape, 120.0, 1),
          (FormFactorPreset.phonePortrait, 0.0, 2),
          (FormFactorPreset.tv, 0.0, 2),
        ]) {
          final why = '$word, ${preset.name}';
          final whole = titled(List.filled(lines, '$word $word').join('\n'));
          final feet = <int>[];
          final boxes = <Rect>[];
          for (final slide in [whole, cut]) {
            final shot = await _draw(
              tester,
              slide,
              preset: preset,
              contentTopInset: topInset,
              pixels: 3,
            );
            feet.add(shot.lowestInk);
            boxes.add(tester.getRect(_part('title')));
          }
          // They stand in the same box, and their feet reach under it, into
          // the row that begins where it ends.
          expect(boxes[1], boxes[0], reason: why);
          expect(
            feet[0],
            greaterThanOrEqualTo(boxes[0].bottom * 3),
            reason: why,
          );
          expect(feet[1], feet[0], reason: why);
        }
      }
    },
  );

  testWidgets(
    'the art fades out into the page: its picture leaves no line at its foot, on whatever part of a pixel that ends',
    (tester) async {
      await _whitePicture(tester);
      for (final preset in _presets) {
        // A TV's is a card, which has an edge: the next test.
        if (preset == FormFactorPreset.tv) continue;
        // At its page's top, where a tablet's 542.1 dp end a tenth of a pixel
        // on, and where a scroll came to rest between two pixels.
        for (final above in [0.0, .3, .6]) {
          final shot = await _draw(
            tester,
            _slide,
            preset: preset,
            room: EdgeInsets.only(top: above, bottom: 4),
          );
          final foot = tester.getRect(_part('art')).bottom;
          expect(
            shot.brightest(foot.floor() - 1, foot.floor() + 4),
            // A gradient is drawn to the nearest step, and no line is seen in 3.
            lessThanOrEqualTo(3),
            reason: '${preset.name}, $above dp down its page',
          );
        }
      }
    },
  );

  testWidgets(
    'what follows the art is whole: the first row begins where the art ends, under the hero, and nothing of the hero lies over its first pixels',
    (tester) async {
      await _whitePicture(tester);
      for (final preset in _presets) {
        if (preset == FormFactorPreset.tv) continue;
        for (final above in [0.0, .3, .6]) {
          for (final pixels in [1.0, 2.625]) {
            final shot = await _draw(
              tester,
              _slide,
              preset: preset,
              room: EdgeInsets.only(top: above, bottom: 4),
              ground: _white,
              pixels: pixels,
            );
            final foot = tester.getRect(_part('art')).bottom * pixels;
            expect(
              shot.darkest(foot.ceil()),
              255,
              reason:
                  '${preset.name}, $above dp down its page, $pixels to a dp',
            );
          }
        }
      }
    },
  );

  testWidgets(
    'a TV\'s card keeps its edge: its last row is as bright as the one above it, and nothing is drawn under it',
    (tester) async {
      await _whitePicture(tester);
      final shot = await _draw(
        tester,
        _slide,
        preset: FormFactorPreset.tv,
        room: const EdgeInsets.only(bottom: 4),
      );
      // At its end, clear of the words, their darkening and the corner.
      final card = tester.getRect(_part('art'));
      final (x, foot) = (card.right.round() - 32, card.bottom.round());
      final last = shot._at(x, foot - 1).r;
      expect(last, greaterThan(.2));
      expect(last, closeTo(shot._at(x, foot - 2).r, .01));
      expect(shot.brightest(foot, foot + 4), 0);
    },
  );

  // Every frame, a phone's with large text and right to left and a TV's right to
  // left.
  for (final (preset, textScale, direction) in const [
    (_phone, 1.0, TextDirection.ltr),
    (_phone, 1.0, TextDirection.rtl),
    (_phone, 2.0, TextDirection.ltr),
    (FormFactorPreset.phoneLandscape, 1.0, TextDirection.ltr),
    (FormFactorPreset.tabletLandscape, 1.0, TextDirection.ltr),
    (FormFactorPreset.tabletPortrait, 1.0, TextDirection.ltr),
    (FormFactorPreset.desktop, 1.0, TextDirection.ltr),
    (FormFactorPreset.tv, 1.0, TextDirection.ltr),
    (FormFactorPreset.tv, 1.0, TextDirection.rtl),
  ]) {
    final name = [
      'nf_hero_over_white',
      preset.name,
      'header',
      direction.name,
      if (textScale != 1) '${(textScale * 100).round()}',
    ].join('.');
    testWidgets(
      'golden: $name',
      (tester) async {
        await _whitePicture(tester);
        final hero = await _pump(
          tester,
          const _Specimen(),
          preset: preset,
          direction: direction,
          textScale: textScale,
        );
        // A TV's card has focus, with its ring round it.
        if (preset == FormFactorPreset.tv) {
          await press(tester, 'D');
          await settle(tester);
          expectFocus('hero.art');
        }
        await expectLater(hero, matchesGoldenFile('goldens/$name.png'));
      },
      tags: 'nf-golden',
      skip: skipGoldens,
    );
  }

  // A desktop's window with the queue, as on Home, and without, as on Explore.
  for (final (width, height, queue) in [
    (1200.0, 800.0, true),
    (1200.0, 800.0, false),
    (1440.0, 900.0, true),
    (1440.0, 900.0, false),
  ]) {
    final name = [
      'nf_hero_desktop',
      '${width.round()}',
      queue ? 'queue' : 'no-queue',
    ].join('.');
    testWidgets(
      'golden: $name',
      (tester) async {
        await _whitePicture(tester);
        final hero = await _pump(
          tester,
          _Specimen(slides: const [_slide, ..._next], queue: queue),
          preset: FormFactorPreset.desktop,
        );
        tester.view.physicalSize = Size(width, height);
        await tester.pump();
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        await expectLater(hero, matchesGoldenFile('goldens/$name.png'));
      },
      tags: 'nf-golden',
      skip: skipGoldens,
    );
  }
}

const FormFactorPreset _phone = FormFactorPreset.phonePortrait;

/// The goldens' specimen: a hero of three slides with everything a slide can
/// have but a logo, under a small and a large line of bare words, which stand in for
/// a page's header. On a TV that is a band above the card.
class _Specimen extends StatelessWidget {
  const _Specimen({
    this.slides = const [
      _slide,
      NfHeroSlide(key: 'b', title: 'Night Tide', backdropUrl: _picture),
      NfHeroSlide(key: 'c', title: 'Low Water', backdropUrl: _picture),
    ],
    this.queue = true,
  });

  final List<NfHeroSlide> slides;
  final bool queue;

  /// Where the bare words lie, down the art, and down a TV's band.
  static const double _top = 24;
  static const double _tvTop = 28;

  /// How high a TV's band is.
  static const double _tvBand = 76;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final large = tokens.typography.titleL.copyWith(
      color: tokens.colors.text1,
      fontWeight: FontWeight.w700,
    );
    final small = tokens.typography.caption.copyWith(
      color: tokens.colors.text1,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final smallFoot = _top + scaledLineHeight(scaler, small);
    final foot = smallFoot + scaledLineHeight(scaler, large);
    // The page: a TV's card leaves room round itself.
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(top: tv ? _tvBand : 0),
            child: NfHero(
              id: 'hero',
              slides: slides,
              positionLabel: _position,
              actionsFor: (_) => [
                NfHeroAction(
                  id: 'play',
                  label: 'Play',
                  icon: NfIcons.play,
                  kind: NfHeroActionKind.primary,
                  onPressed: () {},
                ),
                NfHeroAction(
                  id: 'info',
                  label: 'More info',
                  icon: NfIcons.info,
                  onPressed: () {},
                ),
                NfHeroAction(
                  id: 'bookmark',
                  label: 'Bookmark',
                  icon: NfIcons.bookmark,
                  kind: NfHeroActionKind.icon,
                  onPressed: () {},
                ),
              ],
              queueLabel: queue ? 'Up Next' : null,
              pauseLabel: 'Pause slideshow',
              playLabel: 'Play slideshow',
              previousLabel: 'Previous slide',
              nextLabel: 'Next slide',
              contentTopInset: tv ? 0 : foot,
              wordsAboveFoot: tv ? 0 : foot,
              smallWordsAboveFoot: tv ? 0 : smallFoot,
            ),
          ),
          PositionedDirectional(
            start: tokens.spacing.gutter,
            top: tv ? _tvTop : _top,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!tv) Text('A small line', maxLines: 1, style: small),
                Text('Nightfall', maxLines: 1, style: large),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
