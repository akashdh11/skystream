import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/drawn_contrast.dart';
import 'package:sky_test/over_art.dart' show drawFine;
import 'package:sky_test/sky_test.dart';

import '../../support/contrast.dart';
import '../../support/kit_harness.dart';

// Plan 4B, Task 4B-4: the top of a title's page with one column. Where its parts
// lie, and that its words as they are read over a plain white picture, which is
// seen as it is over them, read off what is drawn.

const _art = ValueKey<String>('art');
const _poster = ValueKey<String>('poster');
const _name = ValueKey<String>('name');
const _facts = ValueKey<String>('facts');
const _story = ValueKey<String>('story');

/// A hero over a white picture, 330 high beside a poster and 500 without one.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.hasPoster,
    this.name = 'Hollow Peak',
    this.hasFacts = true,
    this.hasArt = true,
    this.artHeight,
    this.clearTop = 0,
    this.factsRoom = 0,
    this.bar = 0,
    this.storyHeight = 200,
    this.factsTop,
    this.wordsWidth = double.infinity,
  });

  final bool hasPoster;
  final String name;
  final bool hasFacts;
  final bool hasArt;
  final double? artHeight;
  final double clearTop;
  final double factsRoom;

  final double bar;
  final double storyHeight;
  final double? factsTop;
  final double wordsWidth;

  @override
  Widget build(BuildContext context) {
    final type = context.nf.typography;
    return NfTitleHero(
      art: hasArt
          ? const ColoredBox(key: _art, color: Color(0xFFFFFFFF))
          : null,
      artHeight: artHeight ?? (hasPoster ? 330 : 500),
      poster: hasPoster
          ? const SizedBox(key: _poster, width: 100, height: 150)
          : null,
      name: Text(
        name,
        key: _name,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: (hasPoster ? type.titleL : type.display).copyWith(
          color: context.nf.colors.text1,
        ),
      ),
      facts: hasFacts
          ? const NfFactsRow(
              key: _facts,
              children: [NfFact('2026'), NfFact('48m')],
            )
          : null,
      factsRoom: factsRoom,
      story: SizedBox(key: _story, height: storyHeight),
      gutter: const EdgeInsetsDirectional.symmetric(horizontal: 20),
      clearTop: clearTop,
      factsTop: factsTop,
      wordsWidth: wordsWidth,
      bar: bar,
    );
  }
}

Future<Finder> _pump(
  WidgetTester tester,
  Widget hero, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
}) async {
  final shot = GlobalKey();
  await pumpKit(
    tester,
    Align(
      alignment: Alignment.topCenter,
      // Without a Material a bare Text has the debug style's yellow lines.
      child: RepaintBoundary(
        key: shot,
        child: Material(type: MaterialType.transparency, child: hero),
      ),
    ),
    preset: preset,
    direction: direction,
    textScale: textScale,
  );
  return find.byKey(shot);
}

Rect _of(WidgetTester tester, Key key) => tester.getRect(find.byKey(key));

void main() {
  testWidgets('beside a poster the words hang from its top, and the story '
      'follows under it', (tester) async {
    await _pump(tester, const _Hero(hasPoster: true));
    final width = tester.getSize(find.byType(NfTitleHero)).width;
    final name = _of(tester, _name);
    expect(_of(tester, _art), Rect.fromLTWH(0, 0, width, 330));
    expect(
      _of(tester, _poster),
      rectMoreOrLessEquals(const Rect.fromLTWH(20, 330 * .48, 100, 150)),
    );
    expect(name.left, 136);
    expect(name.right, width - 20);
    expect(name.top, moreOrLessEquals(330 * .48));
    expect(_of(tester, _facts).topLeft, Offset(136, name.bottom + 8));
    // The poster is higher than both.
    expect(_of(tester, _story).top, moreOrLessEquals(330 * .48 + 150 + 24));
    expect(
      tester.getSize(find.byType(NfTitleHero)).height,
      moreOrLessEquals(330 * .48 + 150 + 24 + 200),
    );
  });

  testWidgets('without one the name stands on the facts, and grows upwards', (
    tester,
  ) async {
    final tops = <double>[];
    for (final name in ['Hollow Peak', 'Hollow Peak ' * 6]) {
      await _pump(
        tester,
        _Hero(hasPoster: false, name: name, storyHeight: 10),
        preset: FormFactorPreset.tabletPortrait,
      );
      expect(_of(tester, _facts).top, 500 * .64);
      expect(_of(tester, _name).bottom, moreOrLessEquals(500 * .64 - 12));
      expect(_of(tester, _story).top, _of(tester, _facts).bottom + 24);
      // As high as its art, when what stands on it is less.
      expect(tester.getSize(find.byType(NfTitleHero)).height, 500);
      tops.add(_of(tester, _name).top);
    }
    expect(tops.last, lessThan(tops.first));
  });

  testWidgets('facts that take no more than factsRoom push nothing', (
    tester,
  ) async {
    for (final hasPoster in [true, false]) {
      await _pump(tester, _Hero(hasPoster: hasPoster, factsRoom: 200));
      final top = _of(tester, _facts).top;
      expect(_of(tester, _story).top, moreOrLessEquals(top + 200 + 24));
    }
  });

  testWidgets('nothing but the art comes above clearTop', (tester) async {
    for (final hasPoster in [true, false]) {
      await _pump(tester, _Hero(hasPoster: hasPoster, clearTop: 400));
      expect(_of(tester, _name).top, moreOrLessEquals(400));
      if (hasPoster) expect(_of(tester, _poster).top, 400);
      expect(_of(tester, _art).top, 0);
    }
  });

  testWidgets('from right to left it is the mirror image', (tester) async {
    for (final hasPoster in [true, false]) {
      final parts = [if (hasPoster) _poster, _name, _facts, _story];
      await _pump(tester, _Hero(hasPoster: hasPoster));
      final width = tester.getSize(find.byType(NfTitleHero)).width;
      final before = [for (final part in parts) _of(tester, part)];
      await _pump(
        tester,
        _Hero(hasPoster: hasPoster),
        direction: TextDirection.rtl,
      );
      for (final (i, part) in parts.indexed) {
        final now = _of(tester, part);
        expect(now.left, moreOrLessEquals(width - before[i].right));
        expect(now.top, before[i].top);
      }
    }
  });

  testWidgets('without facts and without a picture it lies the same', (
    tester,
  ) async {
    await _pump(tester, const _Hero(hasPoster: true));
    final story = _of(tester, _story);
    final name = _of(tester, _name);
    await _pump(
      tester,
      const _Hero(hasPoster: true, hasFacts: false, hasArt: false),
    );
    expect(_of(tester, _story), story);
    expect(_of(tester, _name), name);
  });

  testWidgets(
    'in a wide window its words and its story keep to a column at the '
    'start edge, and the facts begin where the page says',
    (tester) async {
      for (final direction in TextDirection.values) {
        await _pump(
          tester,
          const _Hero(
            hasPoster: false,
            hasArt: false,
            name: 'Hollow Peak and the Long Way Down to the Other Valley',
            factsTop: 400,
            wordsWidth: 460,
          ),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        final width = tester.getSize(find.byType(NfTitleHero)).width;
        final (name, facts, story) = (
          _of(tester, _name),
          _of(tester, _facts),
          _of(tester, _story),
        );
        expect(facts.top, 400);
        expect(name.bottom, 400 - 12);
        expect(name.width, lessThanOrEqualTo(460));
        expect(story.top, facts.bottom + 24);
        expect(story.width, 460 + 2 * 20);
        if (direction == TextDirection.ltr) {
          expect((name.left, facts.left, story.left), (20, 20, 0));
        } else {
          expect(
            (name.right, facts.right, story.right),
            (width - 20, width - 20, width),
          );
        }
      }
    },
  );

  testWidgets('beside a poster the words are no wider than they may be', (
    tester,
  ) async {
    await _pump(
      tester,
      const _Hero(
        hasPoster: true,
        name: 'Hollow Peak and the Long Way Down',
        wordsWidth: 200,
      ),
      preset: FormFactorPreset.phoneLandscape,
    );
    expect(_of(tester, _name).width, lessThanOrEqualTo(200));
    expect(_of(tester, _name).left, _of(tester, _poster).right + 16);
  });

  testWidgets('what lies on the art is pressed there', (tester) async {
    var pressed = 0;
    await pumpKit(
      tester,
      NfTitleHero(
        art: const ColoredBox(color: Color(0xFFFFFFFF)),
        artHeight: 500,
        name: const Text('Hollow Peak'),
        story: NfButton(label: 'Play', onPressed: () => pressed++),
        gutter: EdgeInsetsDirectional.zero,
      ),
    );
    await tester.tap(find.text('Play'));
    expect(pressed, 1);
  });

  for (final (hasPoster, preset) in [
    (true, FormFactorPreset.phonePortrait),
    (false, FormFactorPreset.tabletPortrait),
  ]) {
    for (final (name, textScale) in [
      ('Hollow Peak', 1.0),
      ('Hollow Peak and the Long Way Down', 1.0),
      ('Hollow Peak', 2.0),
    ]) {
      testWidgets('the words read over a white picture: ${preset.name}, '
          '"$name", text x$textScale', (tester) async {
        await _pump(
          tester,
          _Hero(hasPoster: hasPoster, name: name),
          preset: preset,
          textScale: textScale,
        );
        await drawFine(tester);
        final drawn = await DrawnWindow.of(tester);
        double worst(Key part) => drawnPieces(
          tester,
          find.byKey(part),
        ).map((piece) => drawn.contrastIn(piece.$2)).reduce(math.min);
        expect(drawn.contrastIn(_of(tester, _name)), greaterThanOrEqualTo(3));
        expect(worst(_facts), greaterThanOrEqualTo(4.5));
      });
    }

    testWidgets('over the words the picture is seen as it is, but for a light '
        "shade under the system's signs: ${preset.name}", (tester) async {
      final shot = await _pump(
        tester,
        _Hero(hasPoster: hasPoster, bar: 24),
        preset: preset,
      );
      final pixels = await DrawnPixels.of(tester, shot);
      final base = tester.element(shot).nf.colors.base;
      double shade(double y) =>
          (1 - pixels.at(200, y.round()).r) / (1 - base.r);
      final art = _of(tester, _art).height;
      // Beside the poster and the words, which are lower than its middle.
      expect(shade(10), inInclusiveRange(.44, .52));
      for (final y in [70.0, art * .25]) {
        expect(shade(y), lessThan(.05), reason: '$y');
      }
      expect(shade(art + 1), 1);
    });
  }

  testWidgets("under an iPhone's bar and over the words some of the picture is "
      'still seen as it is', (tester) async {
    for (final bar in [40.0, 47.0, 62.0]) {
      // As high as on a phone 390 wide.
      final shot = await _pump(
        tester,
        _Hero(hasPoster: true, artHeight: 359, bar: bar),
      );
      final pixels = await DrawnPixels.of(tester, shot);
      final base = tester.element(shot).nf.colors.base;
      double shade(num y) => (1 - pixels.at(200, y.round()).r) / (1 - base.r);
      // The clock's foot, at the lowest.
      expect(shade(bar * .74), greaterThan(.42), reason: '$bar');
      final name = _of(tester, _name).top;
      final clear = [
        for (var y = 0; y < name; y++)
          if (shade(y) < .05) y,
      ];
      expect(clear.length, greaterThan(20), reason: '$bar');
      final mean = [for (var y = 0; y < name; y++) shade(y)]
          .reduce((a, b) => a + b);
      expect(mean / name, lessThan(.3), reason: '$bar');
    }
  });

  testWidgets('a picture of no height, or none, has no shade', (tester) async {
    for (final hasArt in [true, false]) {
      final shot = await _pump(
        tester,
        _Hero(hasPoster: false, hasArt: hasArt, artHeight: 0, factsTop: 400),
      );
      expect(tester.takeException(), isNull);
      final pixels = await DrawnPixels.of(tester, shot);
      expect(pixels.at(200, 0).r, tester.element(shot).nf.colors.base.r);
      expect(_of(tester, _facts).top, 400);
    }
  });

  testWidgets('a low picture that ends over the words is seen as it is but at '
      'its foot', (tester) async {
    for (final artHeight in [60.0, 100.0]) {
      final shot = await _pump(
        tester,
        _Hero(hasPoster: true, artHeight: artHeight, clearTop: 200),
      );
      final pixels = await DrawnPixels.of(tester, shot);
      for (final part in [.02, .5, .8]) {
        final seen = pixels.at(200, (artHeight * part).round()).r;
        expect(seen, greaterThan(.95), reason: '$artHeight, $part');
      }
    }
  });

  kitGolden(
    'nf_title_hero',
    () => const _Specimen(),
    presets: const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
    ],
  );
}

/// The form of the window, over a white picture.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) =>
      _Hero(hasPoster: context.nf.device == DeviceClass.phone, storyHeight: 60);
}
