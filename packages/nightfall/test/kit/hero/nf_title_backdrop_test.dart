import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/drawn_contrast.dart';
import 'package:sky_test/over_art.dart' show drawFine;
import 'package:sky_test/sky_test.dart';

import '../../support/contrast.dart';
import '../../support/kit_harness.dart';

// Plan 4B, Task 4B-7: the picture behind a wide page. Where it lies, that it
// goes with the scroll and builds nothing for it, how dark it is where, and that
// words as they are read over a plain white one, read off what is drawn.

const _art = ValueKey<String>('art');

/// A page 800 by 600 with a white picture behind it, and 2000 dp to scroll.
class _Page extends StatefulWidget {
  const _Page({required this.backdrop, this.onBuild, this.words = const []});

  final NfTitleBackdrop Function(Widget art, ScrollController scroll) backdrop;

  /// Told of every build of the picture.
  final VoidCallback? onBuild;

  /// What stands on it: each a text and its place.
  final List<Widget> words;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  final scroll = ScrollController();
  ScrollController? _given;

  NfTitleBackdrop Function(Widget art, ScrollController scroll)? _laid;

  /// Lays the picture as [backdrop] says from now on.
  void lay(NfTitleBackdrop Function(Widget, ScrollController) backdrop) =>
      setState(() => _laid = backdrop);

  /// Has the picture follow [other] from now on.
  void follow(ScrollController other) => setState(() => _given = other);

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.nf.colors.base,
    child: Stack(
      children: [
        Positioned.fill(
          child: (_laid ?? widget.backdrop)(
            Builder(
              builder: (context) {
                widget.onBuild?.call();
                return const ColoredBox(key: _art, color: Color(0xFFFFFFFF));
              },
            ),
            _given ?? scroll,
          ),
        ),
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

NfTitleBackdrop _under(Widget art, ScrollController scroll) =>
    NfTitleBackdrop.under(
      art: art,
      size: const Size(500, 560),
      scroll: scroll,
      nameTop: 300,
      factsTop: 360,
    );

NfTitleBackdrop _beside(Widget art, ScrollController scroll) =>
    NfTitleBackdrop.beside(
      art: art,
      size: const Size(800, 480),
      scroll: scroll,
      nameTop: 160,
      factsTop: 220,
      wordsEnd: 508,
    );

/// [_under] and [_beside] with a system's bar over them.
NfTitleBackdrop Function(Widget, ScrollController) _underBar(double bar) =>
    (art, scroll) => NfTitleBackdrop.under(
      art: art,
      size: const Size(500, 560),
      scroll: scroll,
      nameTop: 300,
      factsTop: 360,
      bar: bar,
    );
NfTitleBackdrop Function(Widget, ScrollController) _besideBar(double bar) =>
    (art, scroll) => NfTitleBackdrop.beside(
      art: art,
      size: const Size(800, 480),
      scroll: scroll,
      nameTop: 160,
      factsTop: 220,
      wordsEnd: 508,
      bar: bar,
    );

/// The same as [_beside], 300 dp into the page.
NfTitleBackdrop _besideInside(Widget art, ScrollController scroll) =>
    NfTitleBackdrop.beside(
      art: art,
      size: const Size(500, 480),
      scroll: scroll,
      nameTop: 160,
      factsTop: 220,
      wordsEnd: 508,
      start: 300,
    );

/// How much of the white picture the shade takes at [x] and [y]: 0 none, 1 all.
double _shadeAt(DrawnPixels pixels, int x, int y, Color base) =>
    (1 - pixels.at(x, y).r) / (1 - base.r);

/// A small line in the quiet ink, or a large one, [start] from the start edge and
/// [top] down the page.
Widget _line(String text, {double start = 40, required double top}) =>
    PositionedDirectional(
      start: start,
      top: top,
      child: Builder(
        builder: (context) => Text(
          text,
          style: text == _large
              ? context.nf.typography.display.copyWith(
                  color: context.nf.colors.text1,
                )
              : context.nf.typography.label.copyWith(color: NfOverArt.quiet),
        ),
      ),
    );

const _large = 'Hollow Peak';

Future<Finder> _pump(
  WidgetTester tester,
  NfTitleBackdrop Function(Widget art, ScrollController scroll) backdrop, {
  TextDirection direction = TextDirection.ltr,
  VoidCallback? onBuild,
  List<Widget> words = const [],
}) async {
  final shot = GlobalKey();
  await pumpKit(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        key: shot,
        child: SizedBox(
          width: 800,
          height: 600,
          child: _Page(backdrop: backdrop, onBuild: onBuild, words: words),
        ),
      ),
    ),
    preset: FormFactorPreset.desktop,
    direction: direction,
  );
  return find.byKey(shot);
}

Rect _artIn(WidgetTester tester, Finder page) =>
    tester.getRect(find.byKey(_art)).shift(-tester.getTopLeft(page));

ScrollController _scrollOf(WidgetTester tester) =>
    tester.state<_PageState>(find.byType(_Page)).scroll;

void main() {
  testWidgets('it lies at the top of the page, from the start edge or as far '
      'inside as it is told', (tester) async {
    for (final (backdrop, start, size) in [
      (_under, 0.0, const Size(500, 560)),
      (_beside, 0.0, const Size(800, 480)),
      (_besideInside, 300.0, const Size(500, 480)),
    ]) {
      var page = await _pump(tester, backdrop);
      expect(_artIn(tester, page), Offset(start, 0) & size);
      page = await _pump(tester, backdrop, direction: TextDirection.rtl);
      expect(_artIn(tester, page), Offset(800 - start - size.width, 0) & size);
    }
  });

  testWidgets('one that begins a little inside the page is hardly darker there '
      'than one that fills it', (tester) async {
    for (final (start, at) in [(0.0, 3), (2.0, 5), (40.0, 43)]) {
      final page = await _pump(
        tester,
        (art, scroll) => NfTitleBackdrop.beside(
          art: art,
          size: Size(800 - start, 480),
          scroll: scroll,
          nameTop: 160,
          factsTop: 220,
          wordsEnd: 508,
          start: start,
        ),
      );
      final pixels = await DrawnPixels.of(tester, page);
      final base = tester.element(page).nf.colors.base;
      // A little darker than the words need, as it is all along the start edge.
      final asEver = inInclusiveRange(
        NfOverArt.shade + .02,
        NfOverArt.shade + .09,
      );
      if (start < 40) {
        expect(_shadeAt(pixels, at, 300, base), asEver, reason: '$start');
      } else {
        // It comes out of the black over as much of it as that is wide.
        expect(_shadeAt(pixels, at, 300, base), greaterThan(.9));
        expect(_shadeAt(pixels, 84, 300, base), asEver);
      }
    }
  });

  testWidgets('it goes with the scroll and builds nothing for it, and fills '
      'what a page pulled down opens over it', (tester) async {
    var builds = 0;
    final page = await _pump(tester, _under, onBuild: () => builds++);
    expect(builds, 1);
    final scroll = _scrollOf(tester);

    scroll.jumpTo(200);
    await tester.pump();
    expect(_artIn(tester, page).top, -200);
    // Its foot, black, stands 200 higher, and over the name it is still light.
    var pixels = await DrawnPixels.of(tester, page);
    final base = tester.element(page).nf.colors.base;
    expect(pixels.at(100, 361), base);
    expect(pixels.at(100, 20).computeLuminance(), greaterThan(.3));

    scroll.jumpTo(700);
    await tester.pump();
    pixels = await DrawnPixels.of(tester, page);
    for (final y in [0, 100, 599]) {
      expect(pixels.at(100, y), base);
    }

    scroll.jumpTo(-80);
    await tester.pump();
    // Its top stays, its foot goes down with the words, and it grows to both
    // sides as much as it does down.
    expect(
      _artIn(tester, page),
      rectMoreOrLessEquals(
        Rect.fromCenter(
          center: const Offset(250, 320),
          width: 500 * 640 / 560,
          height: 640,
        ),
      ),
    );
    expect(builds, 1);
    await tester.pumpAndSettle();
    expect(_artIn(tester, page), Offset.zero & const Size(500, 560));
  });

  for (final direction in TextDirection.values) {
    testWidgets('pulled down it keeps to its own part of the page, is at least '
        'as dark behind the words as ever, and nothing dark on it begins with an '
        'edge: ${direction.name}', (tester) async {
      int across(double start) =>
          (direction == TextDirection.ltr ? start : 799 - start).round();
      const pull = 80;
      for (final (name, backdrop, foot, words) in [
        ('under', _under, 560, 150.0),
        ('beside', _beside, 480, 150.0),
        ('inside', _besideInside, 480, 420.0),
        ('under a bar', _underBar(24), 560, 150.0),
        ('beside a bar', _besideBar(24), 480, 150.0),
      ]) {
        final page = await _pump(tester, backdrop, direction: direction);
        final base = tester.element(page).nf.colors.base;
        final before = await DrawnPixels.of(tester, page);
        _scrollOf(tester).jumpTo(-pull.toDouble());
        await tester.pump();
        final pixels = await DrawnPixels.of(tester, page);
        double shade(double x, int y) => _shadeAt(pixels, across(x), y, base);
        for (var y = 160; y < math.min(foot, 600 - pull); y += 20) {
          expect(
            shade(words, y + pull),
            greaterThanOrEqualTo(
              _shadeAt(before, across(words), y, base) - .01,
            ),
            reason: '$name, $y',
          );
        }
        for (final x in [words, 480.0]) {
          for (var y = 1; y < 600; y++) {
            expect(
              (shade(x, y) - shade(x, y - 1)).abs(),
              lessThan(.03),
              reason: '$name, $x, $y',
            );
          }
        }
        if (foot + pull < 600) {
          expect(pixels.at(across(words), foot + pull), base, reason: name);
        }
        // What lies beside it is the page's own black still, as at rest.
        final beside = switch (name) {
          'under' || 'under a bar' => [500.0, 520.0, 560.0],
          'inside' => [299.0, 280.0, 240.0],
          _ => const <double>[],
        };
        for (final x in beside) {
          for (final y in [10, 200, 400]) {
            expect(pixels.at(across(x), y), base, reason: '$name, $x, $y');
          }
        }
        _scrollOf(tester).jumpTo(0);
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('a poster beside the words stays where it is as the page is '
      'pulled down', (tester) async {
    final page = await _pump(
      tester,
      (art, scroll) => NfTitleBackdrop.aside(
        art: art,
        size: const Size(200, 300),
        start: 40,
        top: 100,
        scroll: scroll,
      ),
    );
    final before = _artIn(tester, page);
    _scrollOf(tester).jumpTo(-80);
    await tester.pump();
    expect(_artIn(tester, page), before);
    await tester.pumpAndSettle();
  });

  testWidgets('its shade follows the words when they move', (tester) async {
    final page = await _pump(tester, _under);
    final before = tester.renderObject(find.byType(NfTitleBackdrop));
    tester
        .state<_PageState>(find.byType(_Page))
        .lay(
          (art, scroll) => NfTitleBackdrop.under(
            art: art,
            size: const Size(500, 560),
            scroll: scroll,
            nameTop: 200,
            factsTop: 420,
          ),
        );
    await tester.pump();
    expect(tester.renderObject(find.byType(NfTitleBackdrop)), same(before));
    final pixels = await DrawnPixels.of(tester, page);
    final base = tester.element(page).nf.colors.base;
    expect(
      _shadeAt(pixels, 150, 198, base),
      moreOrLessEquals(.45, epsilon: .02),
    );
    expect(
      _shadeAt(pixels, 150, 418, base),
      moreOrLessEquals(.6, epsilon: .02),
    );
  });

  testWidgets('another scroll takes the place of the one before', (
    tester,
  ) async {
    final other = ScrollController();
    addTearDown(other.dispose);
    final page = await _pump(tester, _under);
    tester.state<_PageState>(find.byType(_Page)).follow(other);
    await tester.pump();
    _scrollOf(tester).jumpTo(200);
    await tester.pump();
    expect(_artIn(tester, page).top, 0);
  });

  for (final direction in TextDirection.values) {
    // How far from the start edge, on the screen.
    int across(double start) =>
        (direction == TextDirection.ltr ? start : 799 - start).round();

    testWidgets(
      'under the words it is seen as it is over them, only as dark as '
      'they need behind them, and black at its foot and where the episodes '
      'begin: ${direction.name}',
      (tester) async {
        final page = await _pump(tester, _under, direction: direction);
        final pixels = await DrawnPixels.of(tester, page);
        final base = tester.element(page).nf.colors.base;
        double shade(double x, int y) => _shadeAt(pixels, across(x), y, base);
        for (final y in [4, 80, 158]) {
          expect(
            shade(150, y),
            moreOrLessEquals(0, epsilon: .01),
            reason: '$y',
          );
        }
        for (final (y, wanted) in [
          (298, .45),
          (358, NfOverArt.shade),
          (520, .72),
        ]) {
          expect(
            shade(150, y),
            moreOrLessEquals(wanted, epsilon: .015),
            reason: '$y',
          );
        }
        for (final y in [10, 200, 400]) {
          expect(pixels.at(across(500), y), base);
        }
        expect(pixels.at(across(150), 560), base);
      },
    );

    for (final (name, backdrop) in [
      ('from the start edge', _beside),
      ('from inside the page', _besideInside),
    ]) {
      testWidgets('beside the subject it is only as dark as the words need, '
          'where they are, comes slowly over them, and is as it is behind them, '
          '$name: ${direction.name}', (tester) async {
        final page = await _pump(tester, backdrop, direction: direction);
        final pixels = await DrawnPixels.of(tester, page);
        final base = tester.element(page).nf.colors.base;
        double shade(double x, int y) => _shadeAt(pixels, across(x), y, base);
        // It has not run out at the picture's top yet, where the name stands so
        // high.
        for (final (y, wanted) in [
          (2, .04),
          (58, .165),
          (160, .45),
          (220, .6),
          (390, .645),
        ]) {
          expect(
            shade(508, y),
            // A picture from inside the page comes out of its black here still.
            backdrop == _besideInside
                ? inInclusiveRange(wanted, wanted + .06)
                : moreOrLessEquals(wanted, epsilon: .025),
            reason: '$y',
          );
          expect(shade(780, y), moreOrLessEquals(0, epsilon: .02));
        }
        for (final start in [0.0, 400.0, 780.0]) {
          expect(pixels.at(across(start), 480), base);
        }
        if (backdrop == _besideInside) {
          // Its very edge may be a hair lighter than the page.
          expect(shade(300, 140), greaterThan(.98));
          // Black, shade and picture are one, and only grow lighter.
          for (var x = 301.0; x < 780; x++) {
            expect(
              shade(x, 300),
              lessThanOrEqualTo(shade(x - 1, 300) + .005),
              reason: '$x',
            );
          }
        } else {
          // At the start edge a little darker, and never darker further on.
          expect(shade(20, 220), moreOrLessEquals(.63, epsilon: .02));
          for (var x = 1.0; x < 780; x++) {
            expect(
              shade(x, 300),
              lessThanOrEqualTo(shade(x - 1, 300) + .005),
              reason: '$x',
            );
          }
        }
      });
    }
  }

  testWidgets(
    'it is seen down to where what follows begins, and is black there '
    'already, scrolled too',
    (tester) async {
      final page = await _pump(
        tester,
        (art, scroll) => NfTitleBackdrop.beside(
          art: art,
          size: const Size(800, 480),
          scroll: scroll,
          nameTop: 40,
          factsTop: 100,
          wordsEnd: 300,
          foot: 330,
        ),
      );
      expect(_artIn(tester, page), Offset.zero & const Size(800, 480));
      final base = tester.element(page).nf.colors.base;
      for (final scrolled in [0, 60]) {
        _scrollOf(tester).jumpTo(scrolled.toDouble());
        await tester.pump();
        final pixels = await DrawnPixels.of(tester, page);
        for (final x in [20, 780]) {
          for (final y in [330, 400, 470]) {
            expect(pixels.at(x, y - scrolled), base, reason: '$x, $y');
          }
        }
        expect(_shadeAt(pixels, 780, 260 - scrolled, base), lessThan(.02));
        expect(_shadeAt(pixels, 780, 318 - scrolled, base), greaterThan(.8));
      }
    },
  );

  testWidgets('from over the name to its foot it grows darker all the way, and '
      'nowhere stays as it is', (tester) async {
    for (final (backdrop, x, top) in [
      (_under, 150, 176),
      (_beside, 150, 4),
      (_besideInside, 500, 4),
    ]) {
      final page = await _pump(tester, backdrop);
      final pixels = await DrawnPixels.of(tester, page);
      final base = tester.element(page).nf.colors.base;
      final foot = backdrop == _under ? 540 : 460;
      // Far enough apart for more than one of a gradient's 256 steps.
      for (var y = top + 40; y < foot; y += 8) {
        expect(
          _shadeAt(pixels, x, y, base),
          greaterThan(_shadeAt(pixels, x, y - 40, base)),
          reason: '$y',
        );
      }
    }
  });

  testWidgets('nothing dark on it begins with an edge', (tester) async {
    for (final backdrop in [
      _under,
      _beside,
      _besideInside,
      for (final bar in [20.0, 24.0, 47.0, 62.0]) ...[
        _underBar(bar),
        _besideBar(bar),
      ],
    ]) {
      final page = await _pump(tester, backdrop);
      final pixels = await DrawnPixels.of(tester, page);
      final base = tester.element(page).nf.colors.base;
      for (final x in [330, 420, 700]) {
        for (var y = 1; y < 600; y++) {
          final step =
              _shadeAt(pixels, x, y, base) - _shadeAt(pixels, x, y - 1, base);
          // Beside the picture under the words there is nothing.
          expect(step.abs(), lessThan(.03), reason: '$x, $y');
        }
      }
      final end =
          tester.getSize(find.byKey(_art)).width == 500 &&
              backdrop != _besideInside
          ? 499
          : 799;
      for (var x = backdrop == _besideInside ? 301 : 1; x <= end; x++) {
        final step =
            _shadeAt(pixels, x, 300, base) - _shadeAt(pixels, x - 1, 300, base);
        expect(step.abs(), lessThan(.03), reason: '$x');
      }
    }
  });

  testWidgets(
    "the system's signs over its top have a light shade of their own, "
    'which has run out softly soon under them',
    (tester) async {
      for (final (backdrop, x) in [
        (
          (Widget art, ScrollController scroll) => NfTitleBackdrop.under(
            art: art,
            size: const Size(500, 560),
            scroll: scroll,
            nameTop: 300,
            factsTop: 360,
            bar: 24,
          ),
          150,
        ),
        (
          (Widget art, ScrollController scroll) => NfTitleBackdrop.beside(
            art: art,
            size: const Size(800, 480),
            scroll: scroll,
            nameTop: 300,
            factsTop: 360,
            wordsEnd: 508,
            bar: 24,
          ),
          780,
        ),
      ]) {
        final page = await _pump(tester, backdrop);
        final pixels = await DrawnPixels.of(tester, page);
        final base = tester.element(page).nf.colors.base;
        // Over the words no more of it than beside them.
        for (final x in [20, x]) {
          for (final y in [0, 17]) {
            expect(_shadeAt(pixels, x, y, base), inInclusiveRange(.44, .52));
          }
          // As far down as an Android's signs go.
          expect(_shadeAt(pixels, x, 20, base), greaterThan(.41));
          expect(_shadeAt(pixels, x, 70, base), lessThan(.02));
        }
      }
    },
  );

  testWidgets('words read on it as they are, wherever they may stand', (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      for (final (backdrop, words) in [
        (
          _under,
          [
            _line(_large, top: 300),
            for (final top in [360.0, 420.0, 480.0, 530.0])
              _line('2026, a small line at $top', top: top),
          ],
        ),
        (
          _beside,
          [
            _line(_large, top: 160),
            for (final top in [220.0, 300.0, 420.0]) ...[
              _line('2026, a small line at $top', top: top),
              _line('2026, at its end, $top', start: 380, top: top),
            ],
          ],
        ),
      ]) {
        await _pump(tester, backdrop, direction: direction, words: words);
        await drawFine(tester);
        final drawn = await DrawnWindow.of(tester);
        for (final (text, place) in drawnPieces(tester, find.byType(_Page))) {
          expect(
            drawn.contrastIn(place),
            greaterThanOrEqualTo(text == _large ? 3 : 4.5),
            reason: '"$text", ${direction.name}',
          );
        }
      }
    }
  });

  testWidgets('a picture aside lies where it is told, as it is, and goes with '
      'the scroll', (tester) async {
    for (final direction in TextDirection.values) {
      final page = await _pump(
        tester,
        (art, scroll) => NfTitleBackdrop.aside(
          art: art,
          size: const Size(200, 300),
          scroll: scroll,
          start: 550,
          top: 60,
        ),
        direction: direction,
      );
      final left = direction == TextDirection.ltr ? 550.0 : 50.0;
      expect(_artIn(tester, page), Rect.fromLTWH(left, 60, 200, 300));
      final pixels = await DrawnPixels.of(tester, page);
      final x = left.round() + 100;
      for (final y in [62, 200, 357]) {
        expect(pixels.at(x, y), const Color(0xFFFFFFFF));
      }
      _scrollOf(tester).jumpTo(100);
      await tester.pump();
      expect(_artIn(tester, page).top, -40);
    }
  });

  testWidgets('it lets a press through and says nothing', (tester) async {
    var pressed = 0;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pumpKit(
      tester,
      Stack(
        children: [
          Center(
            child: NfButton(label: 'Play', onPressed: () => pressed++),
          ),
          Positioned.fill(
            child: _under(
              Semantics(label: 'A picture', child: const SizedBox.expand()),
              scroll,
            ),
          ),
        ],
      ),
    );
    await tester.tap(find.text('Play'));
    expect(pressed, 1);
    expect(find.bySemanticsLabel('A picture'), findsNothing);
  });

  kitGolden(
    'nf_title_backdrop',
    () => const _Specimen(),
    presets: const [FormFactorPreset.desktop],
  );
}

/// Both forms over a white picture, side by side.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(width: 600, height: 600, child: _Page(backdrop: _under)),
      SizedBox(width: 800, height: 600, child: _Page(backdrop: _beside)),
    ],
  );
}
