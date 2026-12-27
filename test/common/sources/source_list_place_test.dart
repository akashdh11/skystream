// Plan 4A (Task 4A-2b; contract 1, 4A-R6): where the cards of a list of links
// are on the screen while links arrive, go and are ranked again. Where the list
// scrolls as the focus moves is in `source_list_scroll_test.dart`.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus, findStop, press;

import '../../support/app_golden.dart';
import 'source_list_support.dart';

/// The numbers from [from] up to [to], which is left out.
List<int> _run(int from, int to) => [for (var i = from; i < to; i++) i];

/// The same place on the screen.
Matcher _at(double place) => moreOrLessEquals(place, epsilon: 0.01);

void main() {
  setUpAll(loadAppTestFonts);

  group('a card with the focus stays where it is on the screen', () {
    testWidgets('as thirty links arrive over it, one by one and all at once', (
      tester,
    ) async {
      var ids = _run(0, 20);
      final page = await pumpPage(tester, ListPage(sections: links(ids)));
      await press(tester, 'D D');
      await tester.pumpAndSettle();
      final place = topOf(tester, 2);
      for (var i = 0; i < 30; i++) {
        ids = [100 + i, ...ids];
        await change(tester, page, () => page.sections = links(ids));
        expect(topOf(tester, 2), _at(place));
      }
      ids = [..._run(200, 230), ...ids];
      await change(tester, page, () => page.sections = links(ids));
      expect(topOf(tester, 2), _at(place));
      expectLit(tester, 2);
      // Its neighbours are the ones it has now, right beside it.
      expect(topOf(tester, 3) - topOf(tester, 2), _at(53 + 2));
      expect(topOf(tester, 2) - topOf(tester, 1), _at(53 + 2));
    });

    testWidgets('as the list is ranked again, also with nothing to scroll; '
        'the next move of the focus takes the blank room back', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 2, 3])));
      final first = topOf(tester, 1);
      await press(tester, 'D');
      final place = topOf(tester, 2);
      expect(scrollOf(tester).pixels, 0);
      for (final order in [
        [2, 1, 3],
        [1, 3, 2],
        [2],
        [3, 2, 1],
      ]) {
        await change(tester, page, () => page.sections = links(order));
        expect(topOf(tester, 2), _at(place), reason: '$order');
      }
      await change(tester, page, () => page.sections = links([2, 1, 3]));
      expect(topOf(tester, 2), _at(place));
      await tester.pump(const Duration(milliseconds: 200));
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectLit(tester, 1);
      expect(topOf(tester, 2), _at(first));
    });

    testWidgets('as what scrolls over it grows and shrinks', (tester) async {
      Widget note(double height) => SizedBox(height: height);
      final page = await pumpPage(tester, ListPage(sections: links([1, 2, 3])));
      await press(tester, 'D U');
      expectLit(tester, 1);
      final place = topOf(tester, 1);
      for (final height in [40.0, 12.0, 0.0]) {
        await change(tester, page, () => page.leading = [note(height)]);
        expect(topOf(tester, 1), _at(place), reason: '$height');
      }
    });

    testWidgets('as what scrolls over it grows by itself, until a touch hides '
        'the focus', (tester) async {
      final height = ValueNotifier(20.0);
      addTearDown(height.dispose);
      await pumpPage(
        tester,
        ListPage(
          sections: links([1, 2, 3]),
          leading: [
            ValueListenableBuilder(
              valueListenable: height,
              builder: (context, value, _) => SizedBox(height: value),
            ),
          ],
        ),
      );
      await press(tester, 'D U');
      final place = topOf(tester, 1);
      height.value = 50;
      await tester.pump();
      expect(topOf(tester, 1), _at(place));
      height.value = 20;
      await tester.pump();
      expect(topOf(tester, 1), _at(place));
      expect(scrollOf(tester).pixels, _at(0));

      await tester.tapAt(tester.getCenter(find.text('TOP PICK')));
      await tester.pump();
      height.value = 50;
      await tester.pump();
      expect(scrollOf(tester).pixels, 0);
      expect(topOf(tester, 1), _at(place + 30));
    });

    testWidgets('and as it goes, the next one comes to where it was; the one '
        'before stays where it is', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 2, 3])));
      await press(tester, 'D');
      final place = topOf(tester, 2), before = topOf(tester, 1);
      await change(tester, page, () => page.sections = links([1, 3]));
      expectLit(tester, 3);
      expect(topOf(tester, 3), _at(place));
      await change(tester, page, () => page.sections = links([1]));
      expectLit(tester, 1);
      expect(topOf(tester, 1), _at(before));
    });

    testWidgets("whole, also when it grows into the best one of a keyboard's "
        'list', (tester) async {
      // High enough for the second card and the edge of the third.
      const height = 235.0;
      final page = await pumpPage(
        tester,
        ListPage(sections: links(_run(0, 20)), height: height),
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expectFocus('links.1');
      expect(scrollOf(tester).pixels, 0);
      expect(topOf(tester, 1) + 96, greaterThan(height));
      await change(
        tester,
        page,
        () => page.sections = links([1, 0, ..._run(2, 20)]),
      );
      expect(tester.getSize(cardOf(1)).height, 96);
      expect(bottomOf(tester, 1), _at(height));
    });

    testWidgets('but not when it has been scrolled out of sight', (
      tester,
    ) async {
      final ids = _run(0, 40);
      final page = await pumpPage(
        tester,
        ListPage(sections: links(ids)),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('links.1');
      scrollOf(tester).jumpTo(1500);
      await tester.pump();
      final first = ids.firstWhere(
        (id) => cardOf(id).hitTestable().evaluate().isNotEmpty,
      );
      expect(first, greaterThan(5));
      final place = topOf(tester, first);
      await change(
        tester,
        page,
        () => page.sections = links([0, 1, 100, 101, ..._run(2, 40)]),
      );
      expect(topOf(tester, first), _at(place));
    });
  });

  group(
    'until the person moves, the first card gives way to what comes in over '
    'it',
    () {
      testWidgets(
        'chips and a check line show at once, and from the first arrow '
        'key on the card keeps its place',
        (tester) async {
          const chips = TestStop('chips', size: Size(80, 28));
          const verify = TestStop('verify', size: Size(80, 30));
          double under(String stop) =>
              tester.getBottomLeft(findStop(stop)).dy - viewOf(tester).top;

          final page = await pumpPage(
            tester,
            const ListPage(
              waiting: true,
              padding: EdgeInsets.fromLTRB(24, 12, 24, 0),
            ),
          );
          await change(tester, page, () => page.sections = links(_run(1, 9)));
          final first = topOf(tester, 1);
          await change(tester, page, () => page.leading = const [chips]);
          expect(under('chips'), _at(12 + 28));
          expect(topOf(tester, 1), _at(first + 28));
          await change(
            tester,
            page,
            () => page.leading = const [chips, verify],
          );
          expect(under('chips'), _at(12 + 28));
          expect(under('verify'), _at(12 + 28 + 30));
          expect(topOf(tester, 1), _at(first + 28 + 30));
          expectLit(tester, 1);
          // So does a better link, on top.
          await change(tester, page, () => page.sections = links(_run(0, 9)));
          expectLit(tester, 0);
          expect(topOf(tester, 0), _at(first + 28 + 30));

          await press(tester, 'D U');
          await change(
            tester,
            page,
            () => page.leading = const [chips, verify, SizedBox(height: 40)],
          );
          expect(topOf(tester, 0), _at(first + 28 + 30));
        },
      );

      testWidgets('and it still shows whole under more than fits over it', (
        tester,
      ) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: links([1, 2, 3])),
        );
        await change(
          tester,
          page,
          () => page.leading = const [SizedBox(height: 900)],
        );
        expectLit(tester, 1);
        expect(topOf(tester, 1), greaterThanOrEqualTo(0));
        expect(bottomOf(tester, 1), lessThanOrEqualTo(viewOf(tester).height));
      });
    },
  );

  group('blank room', () {
    testWidgets('goes as it is scrolled out of view', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links(_run(0, 30))),
        preset: FormFactorPreset.desktop,
      );
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 300));
      }
      final place = topOf(tester, 4);
      await change(
        tester,
        page,
        () => page.sections = links([4, ..._run(0, 4), ..._run(5, 30)]),
      );
      expect(topOf(tester, 4), _at(place));
      expect(scrollOf(tester).pixels, 0);
      // Down by more than all of it, and back up to the very top.
      scrollOf(tester).jumpTo(place + 100);
      await tester.pump();
      scrollOf(tester).jumpTo(0);
      await tester.pump();
      final heading = tester.getTopLeft(find.byType(SourceHeadingText).first);
      expect(heading.dy - viewOf(tester).top, _at(0));
    });

    testWidgets('moves nothing when a touch hides the focus', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 2, 3])));
      await press(tester, 'D');
      final place = topOf(tester, 2);
      await change(tester, page, () => page.sections = links([2, 1, 3]));
      await tester.tapAt(viewOf(tester).topLeft + const Offset(4, 4));
      await tester.pump();
      await change(tester, page, () => page.sections = links([2, 1, 3, 4]));
      expect(topOf(tester, 2), _at(place));
    });
  });

  group('with no focus to follow', () {
    testWidgets('a list at its very top stays there', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links(_run(1, 20)), leading: const [Text('A note')]),
        preset: FormFactorPreset.phonePortrait,
      );
      final place = topOf(tester, 1);
      await change(
        tester,
        page,
        () => page.sections = links([90, 80, ..._run(1, 20)]),
      );
      expect(scrollOf(tester).pixels, 0);
      expect(topOf(tester, 90), _at(place));
      await change(
        tester,
        page,
        () => page.leading = const [Text('A note'), SizedBox(height: 40)],
      );
      expect(scrollOf(tester).pixels, 0);
      expect(topOf(tester, 90), _at(place + 40));
    });

    testWidgets('a scrolled one keeps the first card on the screen where it '
        'is, and the next one when that goes', (tester) async {
      var ids = _run(0, 40);
      final page = await pumpPage(
        tester,
        ListPage(sections: links(ids)),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.drag(find.byType(SourceList), const Offset(0, -700));
      await tester.pumpAndSettle();
      final first = ids.firstWhere(
        (id) => cardOf(id).evaluate().isNotEmpty && bottomOf(tester, id) > 0,
      );
      expect(first, inInclusiveRange(9, 11));
      final place = topOf(tester, first), next = topOf(tester, first + 1);

      Future<void> now(List<int> order) async {
        ids = order;
        await change(tester, page, () => page.sections = links(ids));
      }

      await now([..._run(100, 130), ...ids]);
      expect(topOf(tester, first), _at(place));
      await now(ids.reversed.toList());
      expect(topOf(tester, first), _at(place));
      await now([..._run(100, 130), ..._run(0, 40)]);
      expect(topOf(tester, first), _at(place));
      await now([...ids]..remove(first));
      expect(topOf(tester, first + 1), _at(next));
    });

    testWidgets('a scrolled one also keeps it as what scrolls over it grows', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links(_run(0, 40))),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.drag(find.byType(SourceList), const Offset(0, -60));
      await tester.pumpAndSettle();
      final place = topOf(tester, 1);
      await change(
        tester,
        page,
        () => page.leading = const [SizedBox(height: 50)],
      );
      expect(topOf(tester, 1), _at(place));
    });

    testWidgets("a scrolled one also keeps it as the system's text grows, and "
        'the cards with it', (tester) async {
      await pumpPage(
        tester,
        ListPage(sections: links(_run(0, 40))),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.drag(find.byType(SourceList), const Offset(0, -700));
      await tester.pumpAndSettle();
      final first = _run(0, 40).firstWhere(
        (id) => cardOf(id).evaluate().isNotEmpty && bottomOf(tester, id) > 0,
      );
      final place = topOf(tester, first);
      final height = bottomOf(tester, first) - place;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(topOf(tester, first), _at(place));
      expect(bottomOf(tester, first) - place, greaterThan(height));
      expect(tester.takeException(), isNull);
    });

    testWidgets('one scrolled by a little keeps what is still in view of the '
        'chips and the search field where it is', (tester) async {
      const leading = [
        SizedBox(height: 60, child: Text('Chips')),
        SizedBox(height: 48, child: Text('Search')),
      ];
      for (final offset in [1.0, 40.0, 100.0]) {
        // As high as a phone leaves it over its keyboard.
        final page = await pumpPage(
          tester,
          ListPage(sections: links([7, 9]), height: 330, leading: leading),
          preset: FormFactorPreset.phonePortrait,
        );
        await change(tester, page, () => page.sections = links(_run(6, 30)));
        scrollOf(tester).jumpTo(offset);
        await tester.pump();
        // Another chip was pressed, and then better links come in.
        for (final from in [3, 2, 1]) {
          await change(
            tester,
            page,
            () => page.sections = links(_run(from, 30)),
          );
          expect(
            tester.getTopLeft(find.text('Search')).dy - viewOf(tester).top,
            _at(60 - offset),
            reason: 'scrolled by $offset',
          );
        }
      }
    });

    testWidgets('and its cards where they are when that goes', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(
          sections: links(_run(0, 20)),
          leading: const [SizedBox(height: 60), SizedBox(height: 48)],
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      scrollOf(tester).jumpTo(100);
      await tester.pump();
      final place = topOf(tester, 0);
      await change(
        tester,
        page,
        () => page.leading = const [SizedBox(height: 60)],
      );
      expect(topOf(tester, 0), _at(place));
    });

    testWidgets(
      'one that gets shorter ends where its last card does, at once',
      (tester) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: links(_run(0, 40))),
          preset: FormFactorPreset.phonePortrait,
        );
        scrollOf(tester).jumpTo(scrollOf(tester).maxScrollExtent);
        await tester.pump();
        final first = builtCards(tester)
            .firstWhere((id) => bottomOf(tester, id) > 0);
        await change(
          tester,
          page,
          () => page.sections = links([..._run(0, 20), first]),
        );
        expect(scrollOf(tester).extentAfter, _at(0));
        expect(
          bottomOf(tester, first),
          _at(viewOf(tester).height - 2),
          reason: 'its last card, over the gap',
        );
        await change(tester, page, () => page.sections = links([first]));
        expect(scrollOf(tester).pixels, _at(0));
      },
    );

    testWidgets('one with the focus over its rows leaves that where it is', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(
          sections: links(_run(0, 20)),
          leading: const [
            SizedBox(height: 600),
            TestStop('verify', size: Size(100, 30)),
            SizedBox(height: 120),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('verify');
      expect(scrollOf(tester).pixels, greaterThan(0));
      final place = tester.getTopLeft(findStop('verify')).dy;
      await change(
        tester,
        page,
        () => page.sections = links([100, 101, ..._run(0, 20)]),
      );
      expect(tester.getTopLeft(findStop('verify')).dy, _at(place));
      expectFocus('verify');
    });

    testWidgets('one that a finger pulls past its top stays in its hand, and '
        'comes back without a jerk', (tester) async {
      var ids = _run(0, 20);
      final page = await pumpPage(
        tester,
        ListPage(sections: links(ids)),
        preset: FormFactorPreset.phonePortrait,
      );
      Future<void> arrive(int id) =>
          change(tester, page, () => page.sections = links(ids = [id, ...ids]));
      final finger = await tester.startGesture(viewOf(tester).center);
      await finger.moveBy(const Offset(0, 40));
      await finger.moveBy(const Offset(0, 120));
      await tester.pump();
      final pulled = scrollOf(tester).pixels;
      expect(pulled, lessThan(-20));
      await arrive(100);
      expect(scrollOf(tester).pixels, _at(pulled));

      await finger.up();
      final way = <double>[];
      for (var i = 0; i < 20; i++) {
        await arrive(200 + i);
        way.add(scrollOf(tester).pixels);
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(way, [...way]..sort());
      await tester.pumpAndSettle();
      expect(scrollOf(tester).pixels, _at(0));
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
