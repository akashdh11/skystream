import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_tint.dart' show tintOf;
import 'package:nightfall/src/kit/hero/title_shade.dart' show shadeInto;
import 'package:sky_test/drawn_contrast.dart';
import 'package:sky_test/over_art.dart' show drawFine;
import 'package:sky_test/sky_test.dart';

import '../../support/contrast.dart';
import '../../support/kit_harness.dart';

// The soft colour of a title's picture in the page's black under it (the owner, 27
// December 2026), read off what is drawn: where it is and where not, that it goes
// with the scroll, that the picture goes into it without a line, and that words on
// the picture read as well as on one that goes into black.

const _brown = Color(0xFF201406);

/// A page 800 by 600 with [picture] over its ground, and 2000 dp to scroll.
class _Page extends StatefulWidget {
  const _Page({
    required this.color,
    required this.foot,
    this.picture,
    this.words = const [],
  });

  final ValueNotifier<Color> color;
  final double foot;
  final Widget Function(ScrollController scroll)? picture;
  final List<Widget> words;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  final scroll = ScrollController();
  var builds = 0;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    builds++;
    return ColoredBox(
      color: context.nf.colors.base,
      child: Stack(
        children: [
          Positioned.fill(
            child: NfTitleGround(
              color: widget.color,
              foot: widget.foot,
              scroll: scroll,
            ),
          ),
          if (widget.picture case final picture?)
            Positioned.fill(child: picture(scroll)),
          SingleChildScrollView(
            controller: scroll,
            physics: const BouncingScrollPhysics(),
            child: const SizedBox(width: 800, height: 2600),
          ),
          ...widget.words,
        ],
      ),
    );
  }
}

Future<Finder> _pump(
  WidgetTester tester,
  ValueNotifier<Color> color, {
  double foot = 300,
  Widget Function(ScrollController scroll)? picture,
  List<Widget> words = const [],
}) async {
  final shot = GlobalKey();
  addTearDown(color.dispose);
  await pumpKit(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        key: shot,
        child: SizedBox(
          width: 800,
          height: 600,
          child: _Page(
            color: color,
            foot: foot,
            picture: picture,
            words: words,
          ),
        ),
      ),
    ),
    preset: FormFactorPreset.desktop,
  );
  return find.byKey(shot);
}

_PageState _stateOf(WidgetTester tester) => tester.state(find.byType(_Page));

/// How much of [_brown] is there [y] down the page: 1 all, 0 the page's own black.
double _colorAt(DrawnPixels pixels, int y) => pixels.at(400, y).r / _brown.r;

void main() {
  testWidgets('it is whole down to the picture\'s foot, black again a screen '
      'further, and only grows less on the way', (tester) async {
    final page = await _pump(tester, ValueNotifier(_brown), foot: 0);
    final pixels = await DrawnPixels.of(tester, page);
    expect(_colorAt(pixels, 0), closeTo(1, .04));
    expect(_colorAt(pixels, 120), closeTo(.78, .06));
    expect(_colorAt(pixels, 300), closeTo(.4, .06));
    expect(_colorAt(pixels, 598), closeTo(0, .04));
    for (var y = 1; y < 600; y++) {
      expect(
        _colorAt(pixels, y),
        // The gradient is dithered.
        lessThanOrEqualTo(_colorAt(pixels, y - 1) + .04),
        reason: '$y',
      );
    }
  });

  testWidgets('what stays over it is told the colour it has there', (
    tester,
  ) async {
    final page = await _pump(tester, ValueNotifier(_brown), foot: 0);
    final pixels = await DrawnPixels.of(tester, page);
    Color toldAt(double below) => NfTitleGround.colorAt(
      below,
      color: _brown,
      base: Colors.black,
      height: 600,
    );
    for (var y = 0; y < 600; y += 20) {
      expect(toldAt(y + .5).r / _brown.r, closeTo(_colorAt(pixels, y), .04));
    }
    expect(toldAt(-300), _brown);
    for (final below in [600.0, 4000.0]) {
      expect(toldAt(below), Colors.black);
    }
  });

  testWidgets('it hears a scroll only while there is a colour', (tester) async {
    final color = ValueNotifier<Color>(Colors.black);
    await _pump(tester, color);
    final ground = tester.renderObject(find.byType(NfTitleGround));
    final state = _stateOf(tester);
    Future<bool> isDrawnAfter(double to) async {
      state.scroll.jumpTo(to);
      final isDrawn = ground.debugNeedsPaint;
      await tester.pump();
      return isDrawn;
    }

    expect(await isDrawnAfter(100), isFalse);
    color.value = _brown;
    await tester.pump();
    expect(await isDrawnAfter(200), isTrue);
    color.value = Colors.black;
    await tester.pump();
    expect(await isDrawnAfter(300), isFalse);
    // It has gone, and nothing of it still listens.
    color.value = _brown;
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('it goes with the scroll, and is gone with the screen under the '
      'picture', (tester) async {
    final page = await _pump(tester, ValueNotifier(_brown));
    var pixels = await DrawnPixels.of(tester, page);
    for (final y in [0, 150, 299]) {
      expect(pixels.at(400, y), _brown, reason: '$y');
    }
    expect(_colorAt(pixels, 599), closeTo(.4, .06));

    final state = _stateOf(tester);
    state.scroll.jumpTo(300);
    await tester.pump();
    pixels = await DrawnPixels.of(tester, page);
    expect(_colorAt(pixels, 300), closeTo(.4, .06));

    state.scroll.jumpTo(901);
    await tester.pump();
    pixels = await DrawnPixels.of(tester, page);
    for (final y in [0, 300, 599]) {
      expect(pixels.at(400, y), Colors.black, reason: '$y');
    }
    expect(state.builds, 1);
  });

  testWidgets('a page pulled down takes it along, as it does the picture\'s '
      'foot', (tester) async {
    final page = await _pump(tester, ValueNotifier(_brown), foot: 100);
    _stateOf(tester).scroll.jumpTo(-100);
    await tester.pump();
    final pixels = await DrawnPixels.of(tester, page);
    expect(_colorAt(pixels, 0), closeTo(1, .04));
    expect(_colorAt(pixels, 199), closeTo(1, .04));
    _stateOf(tester).scroll.jumpTo(0);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'another colour is drawn without a build, and black draws nothing',
    (tester) async {
      final color = ValueNotifier(Colors.black);
      final page = await _pump(tester, color);
      expect(find.byType(NfTitleGround), paintsNothing);

      color.value = _brown;
      await tester.pump();
      final pixels = await DrawnPixels.of(tester, page);
      expect(pixels.at(400, 200), _brown);
      expect(_stateOf(tester).builds, 1);

      color.value = Colors.black;
      await tester.pump();
      expect(find.byType(NfTitleGround), paintsNothing);
    },
  );

  testWidgets(
    'a wide page\'s picture goes into it at its foot and at the side it '
    'begins at, without a line',
    (tester) async {
      const art = ColoredBox(color: Color(0xFFFFFFFF));
      final color = ValueNotifier(_brown);
      final page = await _pump(
        tester,
        color,
        foot: 330,
        picture: (scroll) => NfTitleBackdrop.beside(
          art: art,
          size: const Size(500, 480),
          scroll: scroll,
          ground: color,
          nameTop: 120,
          factsTop: 180,
          wordsEnd: 508,
          start: 300,
          foot: 330,
        ),
      );
      for (final scrolled in [0, 60]) {
        _stateOf(tester).scroll.jumpTo(scrolled.toDouble());
        await tester.pump();
        final pixels = await DrawnPixels.of(tester, page);
        // Beside it, at its very edge, and at its foot, all along.
        for (final (x, y) in [
          (100, 200),
          (299, 200),
          (301, 200),
          for (var x = 310; x < 800; x += 70) (x, 329 - scrolled),
          for (var x = 310; x < 800; x += 70) (x, 331 - scrolled),
        ]) {
          final it = pixels.at(x, y);
          for (final (is_, wanted) in [
            (it.r, _brown.r),
            (it.g, _brown.g),
            (it.b, _brown.b),
          ]) {
            expect(is_, closeTo(wanted, 3.1 / 255), reason: '$x, $y');
          }
        }
      }
    },
  );

  testWidgets('a phone\'s goes into it at its foot, and another colour lays '
      'nothing out', (tester) async {
    final color = ValueNotifier(Colors.black);
    final page = await _pump(
      tester,
      color,
      foot: 340,
      picture: (scroll) => Align(
        alignment: Alignment.topCenter,
        child: NfTitleHero(
          art: const ColoredBox(color: Color(0xFFFFFFFF)),
          ground: color,
          artHeight: 340,
          name: const SizedBox(height: 40),
          facts: const SizedBox(height: 20),
          story: const SizedBox(height: 60),
          gutter: const EdgeInsetsDirectional.only(start: 20, end: 20),
        ),
      ),
    );
    var pixels = await DrawnPixels.of(tester, page);
    expect(pixels.at(400, 339).r, lessThan(.02));

    color.value = _brown;
    final hero = tester.renderObject(find.byType(NfTitleHero));
    expect(hero.debugNeedsLayout, isFalse);
    expect(hero.debugNeedsPaint, isTrue);
    await tester.pump();
    pixels = await DrawnPixels.of(tester, page);
    for (final y in [338, 339, 341]) {
      expect(pixels.at(400, y).r, closeTo(_brown.r, .02), reason: '$y');
      expect(pixels.at(400, y).b, closeTo(_brown.b, .02), reason: '$y');
    }
  });

  testWidgets(
    'words on a plain white picture read whatever colour it goes into',
    (tester) async {
      await drawFine(tester);
      for (final own in const [
        Color(0xFFFF7A00),
        Color(0xFF00FF00),
        Color(0xFF0000FF),
        Color(0xFFFF0000),
      ]) {
        final tint = tintOf(
          .fromList([
            (own.r * 255).round(),
            (own.g * 255).round(),
            (own.b * 255).round(),
            255,
          ]),
          ground: const Color(0xFF000000),
        );
        for (final isUnder in [true, false]) {
          final color = ValueNotifier(tint);
          await _pump(
            tester,
            color,
            foot: 480,
            picture: (scroll) => isUnder
                ? NfTitleBackdrop.under(
                    art: const ColoredBox(color: Color(0xFFFFFFFF)),
                    size: const Size(800, 480),
                    scroll: scroll,
                    ground: color,
                    nameTop: 200,
                    factsTop: 280,
                  )
                : NfTitleBackdrop.beside(
                    art: const ColoredBox(color: Color(0xFFFFFFFF)),
                    size: const Size(800, 480),
                    scroll: scroll,
                    ground: color,
                    nameTop: 200,
                    factsTop: 280,
                    wordsEnd: 508,
                  ),
            words: const [
              _Line('Hollow Peak', top: 200, isLarge: true),
              _Line('2024 Drama', top: 280),
              _Line('Every winter keeps something', top: 420),
            ],
          );
          final drawn = await DrawnWindow.of(tester);
          for (final (text, least) in [
            ('Hollow Peak', 3.0),
            ('2024 Drama', 4.5),
            ('Every winter keeps something', 4.5),
          ]) {
            expect(
              drawn.contrastIn(tester.getRect(find.text(text))),
              greaterThanOrEqualTo(least),
              reason: '$text, $own, ${isUnder ? 'under' : 'beside'}',
            );
          }
        }
      }
    },
  );

  test('a shade that goes into black stays as it is, and one that goes into a '
      'colour grows a little darker halfway, and nowhere lighter', () {
    final stops = [for (var i = 0; i <= 20; i++) (at: i / 20, alpha: i / 20)];
    expect(shadeInto(Colors.black, stops), same(stops));
    final into = shadeInto(_brown, stops);
    expect([into.first, into.last], [stops.first, stops.last]);
    for (var i = 1; i < 20; i++) {
      expect(into[i].alpha, greaterThan(stops[i].alpha));
      expect(into[i].alpha, lessThan(stops[i].alpha + .06));
      expect(into[i].alpha, greaterThan(into[i - 1].alpha));
    }
  });

  testWidgets('the quietest ink reads on it', (tester) async {
    const colors = NfColors();
    expect(contrastRatio(colors.text3, _brown), greaterThanOrEqualTo(4.5));
    expect(contrastRatio(colors.text2, _brown), greaterThanOrEqualTo(7));
  });
}

/// A line of small words, or of large ones, at the start edge.
class _Line extends StatelessWidget {
  const _Line(this.text, {required this.top, this.isLarge = false});

  final String text;
  final double top;
  final bool isLarge;

  @override
  Widget build(BuildContext context) => PositionedDirectional(
    start: 40,
    top: top,
    child: Text(
      text,
      style: isLarge
          ? context.nf.typography.display.copyWith(
              color: context.nf.colors.text1,
            )
          : context.nf.typography.label.copyWith(color: NfOverArt.quiet),
    ),
  );
}
