import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// The owner's feedback of 26 December, point 6: a window dragged to another
// shape, or a device that is turned, loses nobody's place in a grid.

/// Card [i], built in view or beside it.
Finder _card(int i) => find.byWidgetPredicate(
  (it) => it is NfPosterCard && it.title == 'Card $i',
  description: 'card $i',
  skipOffstage: false,
);

/// The page's scroll, and how often it has said that it was scrolled.
typedef _Page = ({ScrollController scroll, List<double> told});

Future<_Page> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.desktop,
  int count = 400,
  double above = 200,
  double under = 0,
  double Function(double width)? aboveIn,
}) async {
  final told = <double>[];
  final scroll = ScrollController();
  scroll.addListener(() => told.add(scroll.offset));
  addTearDown(scroll.dispose);
  await pumpKit(
    tester,
    preset: preset,
    Builder(
      builder: (context) => CustomScrollView(
        controller: scroll,
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: aboveIn?.call(MediaQuery.widthOf(context)) ?? above,
            ),
          ),
          NfPosterGrid(
            id: 'grid',
            itemCount: count,
            generation: 0,
            itemBuilder: (context, i, width) => NfPosterCard(
              width: width,
              artwork: const ColoredBox(color: Color(0xFF223344)),
              title: 'Card $i',
              stopId: 'grid.$i',
              order: i,
              onTap: () {},
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: under)),
        ],
      ),
    ),
  );
  return (scroll: scroll, told: told);
}

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pump();
  expect(tester.takeException(), isNull, reason: '$size');
}

/// The first card that is whole in view, and how far down it starts.
(int, double) _first(WidgetTester tester) {
  final tops = [
    for (final element in find.byType(NfPosterCard).evaluate())
      if (element.widget case NfPosterCard(:final order?))
        (order, tester.getRect(find.byWidget(element.widget)).top),
  ]..sort((a, b) => a.$1 - b.$1);
  return tops.firstWhere((card) => card.$2 >= -.001);
}

const _shapes = [
  Size(1280, 720),
  Size(1920, 1080),
  Size(2560, 1440),
  Size(3840, 2160),
  Size(3440, 1440),
  Size(3840, 1080),
  Size(5120, 1440),
  Size(1080, 1920),
  Size(360, 640),
];

void main() {
  testWidgets(
    'the first whole poster stays where it is in any shape of window, '
    'and a window dragged back ends where it began',
    (tester) async {
      final page = await _pump(tester);
      await _resize(tester, const Size(1280, 720));
      page.scroll.jumpTo(3000);
      await tester.pump();
      page.told.clear();
      final (card, top) = _first(tester);
      expect(card, greaterThan(40));
      for (final shape in [..._shapes, ..._shapes.reversed]) {
        await _resize(tester, shape);
        expect(
          tester.getRect(_card(card)).top,
          moreOrLessEquals(top, epsilon: .01),
          reason: '$shape',
        );
      }
      expect(page.scroll.offset, moreOrLessEquals(3000, epsilon: .01));
      expect(page.told, isEmpty, reason: 'nobody is told of a scroll');
    },
  );

  testWidgets('dragged a dp at a time too', (tester) async {
    final page = await _pump(tester);
    await _resize(tester, const Size(1280, 720));
    page.scroll.jumpTo(3000);
    await tester.pump();
    final (card, top) = _first(tester);
    for (var width = 1281.0; width < 1500; width++) {
      await _resize(tester, Size(width, 720));
      expect(
        tester.getRect(_card(card)).top,
        moreOrLessEquals(top, epsilon: .01),
        reason: '$width',
      );
    }
  });

  testWidgets('a page that has been scrolled since has another first poster', (
    tester,
  ) async {
    final page = await _pump(tester);
    page.scroll.jumpTo(3000);
    await tester.pump();
    await _resize(tester, const Size(2560, 1440));
    page.scroll.jumpTo(page.scroll.offset + 700);
    await tester.pump();
    final (card, top) = _first(tester);
    await _resize(tester, const Size(1080, 1920));
    expect(
      tester.getRect(_card(card)).top,
      moreOrLessEquals(top, epsilon: .01),
    );
  });

  testWidgets('what is above the grid may change its height as well', (
    tester,
  ) async {
    final page = await _pump(tester, aboveIn: (width) => width / 4);
    page.scroll.jumpTo(3000);
    await tester.pump();
    final (card, top) = _first(tester);
    await _resize(tester, const Size(3440, 1440));
    expect(
      tester.getRect(_card(card)).top,
      moreOrLessEquals(top, epsilon: .01),
    );
  });

  testWidgets('a page at its top, or with its head in view, stays there', (
    tester,
  ) async {
    final page = await _pump(tester);
    for (final offset in [0.0, 120.0]) {
      page.scroll.jumpTo(offset);
      for (final shape in _shapes) {
        await _resize(tester, shape);
        expect(page.scroll.offset, offset, reason: '$shape');
      }
    }
  });

  testWidgets(
    'a page never lies past its end, nor above its top, and comes back '
    'from there',
    (tester) async {
      for (final (count, under) in [(400, 0.0), (400, 90.0), (40, 0.0)]) {
        final page = await _pump(tester, count: count, under: under);
        await _resize(tester, const Size(1080, 1000));
        page.scroll.jumpTo(page.scroll.position.maxScrollExtent);
        await tester.pump();
        final before = page.scroll.offset;
        final (card, _) = _first(tester);
        for (final shape in _shapes) {
          await _resize(tester, shape);
          final position = page.scroll.position;
          expect(
            position.pixels,
            inInclusiveRange(0, position.maxScrollExtent + .01),
            reason: '$count, $shape',
          );
          // As near its place as the page goes: in view.
          final box = tester.getRect(_card(card));
          expect(
            box.top,
            inInclusiveRange(-.01, shape.height),
            reason: '$shape',
          );
        }
        await _resize(tester, const Size(1080, 1000));
        expect(page.scroll.offset, moreOrLessEquals(before, epsilon: .01));
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('larger text keeps the place, and so does a turned phone', (
    tester,
  ) async {
    final page = await _pump(tester, preset: FormFactorPreset.phonePortrait);
    page.scroll.jumpTo(3000);
    await tester.pump();
    final (card, top) = _first(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pump();
    expect(
      tester.getRect(_card(card)).top,
      moreOrLessEquals(top, epsilon: .01),
    );
    final Size(:width, :height) =
        tester.view.physicalSize / tester.view.devicePixelRatio;
    await _resize(tester, Size(height, width));
    expect(
      tester.getRect(_card(card)).top,
      moreOrLessEquals(top, epsilon: .01),
    );
  });
}
