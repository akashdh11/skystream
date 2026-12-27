// Plan 4A (Task 4A-2b; contract 1, 4A-R6): who has the focus in a list of links
// while links arrive, go and are ranked again. Every check is on the first
// frame after the change: there is no moment without a focus, and none that
// lights a card OK would not pick.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        stopNode;

import '../../support/app_golden.dart';
import 'source_list_support.dart';

void main() {
  setUpAll(loadAppTestFonts);

  group('until the person moves, the focus is on the first place', () {
    testWidgets("from the still card to the first link, and to every better "
        'one that takes the place; OK plays the best so far', (tester) async {
      final page = await pumpPage(tester, const ListPage(waiting: true));
      expectFocus('links.waiting');
      await press(tester, 'O');
      expect(page.picks, isEmpty);
      final top = tester.getTopLeft(find.byType(SourceGhostCard).first).dy;

      await change(tester, page, () => page.sections = links([5]));
      expectLit(tester, 5);
      await change(tester, page, () => page.sections = links([7, 5]));
      expectLit(tester, 7);
      await change(tester, page, () => page.sections = links([9, 7, 5]));
      expectLit(tester, 9);
      // The list hasn't scrolled: the first place is where it was, but for the
      // heading that came over it.
      expect(scrollOf(tester).pixels, 0);
      expect(topOf(tester, 9), greaterThan(top - viewOf(tester).top));

      await tester.pump(const Duration(milliseconds: 500));
      await press(tester, 'O');
      expect(page.picks, [9]);
    });

    testWidgets('and when that link goes, on the next first one', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([9, 7, 5])));
      await change(tester, page, () => page.sections = links([7, 5]));
      expectLit(tester, 7);
      await change(tester, page, () => page.sections = links([8, 7, 5]));
      expectLit(tester, 8);
    });

    testWidgets('and on the line of a closed section when that is first', (
      tester,
    ) async {
      final page = await pumpPage(tester, const ListPage(waiting: true));
      await change(tester, page, () => page.sections = links([], down: [3]));
      expectFocus('links.unavailable');
      await change(tester, page, () => page.sections = links([4], down: [3]));
      expectLit(tester, 4);
    });

    testWidgets('an arrow key ends it, also one that has nowhere to go', (
      tester,
    ) async {
      final page = await pumpPage(tester, const ListPage(waiting: true));
      await press(tester, 'D');
      expectFocus('links.waiting');
      await change(tester, page, () => page.sections = links([5]));
      expectLit(tester, 5);
      await change(tester, page, () => page.sections = links([7, 5]));
      expectLit(tester, 5);
    });

    testWidgets('so does going up to the header and coming back', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([5])));
      await press(tester, 'U');
      expectFocus('header');
      await press(tester, 'D');
      expectLit(tester, 5);
      await change(tester, page, () => page.sections = links([7, 5]));
      expectLit(tester, 5);
    });

    testWidgets('and coming to it from outside, on the first place too', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([5]), autofocus: false),
      );
      stopNode('header')!.requestFocus();
      await tester.pump();
      await press(tester, 'D');
      expectLit(tester, 5);
      await change(tester, page, () => page.sections = links([7, 5]));
      expectLit(tester, 5);
    });

    testWidgets('and a focus that comes to another row with no key', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([5, 6])));
      stopNode('links.6')!.requestFocus();
      await tester.pumpAndSettle();
      expectLit(tester, 6);
      // That row is the first one by now, and a better one takes only its place.
      await change(tester, page, () => page.sections = links([6]));
      await change(tester, page, () => page.sections = links([7, 6]));
      expectLit(tester, 6);
    });

    testWidgets('a focus that a touch has hidden follows nothing', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([5])));
      await tester.tapAt(tester.getCenter(find.text('TOP PICK')));
      await tester.pump();
      await change(tester, page, () => page.sections = links([7, 5]));
      expectFocus('links.5');
      // The next key shows it where it was left, and moves it on from there.
      await press(tester, 'U');
      expectLit(tester, 7);
    });

    testWidgets('a list that starts over, as after a refresh, starts it over', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([5, 6, 7])));
      await press(tester, 'D');
      expectLit(tester, 6);
      await change(tester, page, () {
        page.sections = links([]);
        page.waiting = true;
      });
      expectFocus('links.waiting');
      await change(tester, page, () => page.sections = links([1]));
      expectLit(tester, 1);
      await change(tester, page, () => page.sections = links([2, 1]));
      expectLit(tester, 2);
    });
  });

  group('with an entry', () {
    testWidgets('it has the focus once, and then it never moves by itself', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([1, 2, 3]), entry: 2),
      );
      expectLit(tester, 2);
      await change(tester, page, () => page.sections = links([9, 1, 2, 3]));
      expectLit(tester, 2);
      // Another source starts to play.
      await change(tester, page, () => page.entry = 3);
      expectLit(tester, 2);
    });

    testWidgets('it takes the focus from the still card, and from a link that '
        'came before it', (tester) async {
      final page = await pumpPage(
        tester,
        const ListPage(waiting: true, entry: 2),
      );
      await change(tester, page, () => page.sections = links([1]));
      expectLit(tester, 1);
      await change(tester, page, () => page.sections = links([1, 2, 3]));
      expectLit(tester, 2);
      await change(tester, page, () => page.sections = links([1, 4, 2, 3]));
      expectLit(tester, 2);
    });

    testWidgets('opens on it wherever it is, with no focus asked for', (
      tester,
    ) async {
      await pumpPage(
        tester,
        ListPage(
          sections: links([for (var i = 0; i < 60; i++) i]),
          entry: 40,
          autofocus: false,
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
      final view = viewOf(tester);
      expect(topOf(tester, 40), greaterThan(0));
      expect(tester.getBottomLeft(cardOf(40)).dy, lessThan(view.bottom));
    });
  });

  group('once the person has moved, the focus stays with its row', () {
    testWidgets('while links arrive over it, go and are ranked again', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 2, 3])));
      await press(tester, 'D');
      for (final order in [
        [4, 1, 2, 3],
        [4, 5, 6, 1, 2],
        [2, 4, 5, 1],
        [4, 5, 1, 2],
        [2],
        [3, 2, 1],
      ]) {
        await change(tester, page, () => page.sections = links(order));
        expectLit(tester, 2);
      }
    });

    testWidgets('and when that goes, with the next one, else the one before', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([1, 2, 3, 4])),
      );
      await press(tester, 'D');
      await change(tester, page, () => page.sections = links([1, 3, 4]));
      expectLit(tester, 3);
      // Two go at once, the focus's own and the next.
      await change(tester, page, () => page.sections = links([5, 1]));
      expectLit(tester, 1);
      // The arrows go on from there.
      await press(tester, 'U');
      expectLit(tester, 5);
      await press(tester, 'D');
      expectLit(tester, 1);
      await change(tester, page, () => page.sections = links([5]));
      expectLit(tester, 5);
    });

    testWidgets('the next one is the line of a closed section where that comes '
        'next, and a row that goes in there has gone', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([1, 2], down: [3])),
      );
      await press(tester, 'D');
      await change(
        tester,
        page,
        () => page.sections = links([1], down: [3, 2]),
      );
      expectFocus('links.unavailable');
      await press(tester, 'U');
      expectLit(tester, 1);
    });

    testWidgets('with nothing left, on whatever takes a key next', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([1])));
      await change(tester, page, () => page.sections = links([]));
      await tester.pump();
      expectFocus('header');
    });

    testWidgets('a row the focus was handed to is the one it comes back to', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 2])));
      await change(tester, page, () => page.sections = links([7, 1, 2]));
      expectLit(tester, 7);
      await press(tester, 'U');
      expectFocus('header');
      await press(tester, 'D');
      expectLit(tester, 7);
    });
  });

  group('the button at a row that has the focus', () {
    List<SourceSection> saving(List<int> ids, {Set<int> but = const {}}) =>
        panel([
          for (final id in ids)
            link(
              id,
              download: but.contains(id)
                  ? SourceDownload.hidden
                  : SourceDownload.offered,
            ),
        ]);

    testWidgets('hands it to its row when it goes', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: saving([1, 2])));
      await press(tester, 'D R');
      expectFocus('links.2.download');
      await change(
        tester,
        page,
        () => page.sections = saving([1, 2], but: {2}),
      );
      expectLit(tester, 2);
      await change(
        tester,
        page,
        () => page.sections = panel([
          link(1, download: SourceDownload.offered),
          link(2, download: SourceDownload.offered),
        ]),
      );
      expectLit(tester, 2);
      await press(tester, 'R');
      expectFocus('links.2.download');
    });

    testWidgets('keeps it while its row stays, and hands it to the next row '
        'when that goes', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: saving([1, 2, 3])),
      );
      await press(tester, 'D R');
      await change(tester, page, () => page.sections = saving([4, 1, 2, 3]));
      expectFocus('links.2.download');
      await change(tester, page, () => page.sections = saving([4, 1, 3]));
      expectLit(tester, 3);
    });

    testWidgets('is left for its row by who goes up and comes back', (
      tester,
    ) async {
      await pumpPage(tester, ListPage(sections: saving([1, 2])));
      await press(tester, 'R');
      expectFocus('links.1.download');
      await press(tester, 'U');
      expectFocus('header');
      await press(tester, 'D');
      expectLit(tester, 1);
    });
  });

  testWidgets('a row that is scrolled away keeps the focus, and the arrows go '
      'on from it', (tester) async {
    await pumpPage(
      tester,
      ListPage(sections: links([for (var i = 0; i < 80; i++) i])),
      preset: FormFactorPreset.desktop,
    );
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('links.1');

    Future<void> wheel() async {
      final mouse = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(viewOf(tester).center);
      for (var i = 0; i < 6; i++) {
        await tester.sendEventToBinding(mouse.scroll(const Offset(0, 600)));
        await tester.pump();
      }
    }

    Future<void> finger() =>
        tester.fling(find.byType(SourceList), const Offset(0, -700), 9000);

    var on = 1;
    for (final (away, key, step) in [
      (wheel, 'D', 1),
      (wheel, 'U', -1),
      (finger, 'D', 1),
      (finger, 'U', -1),
    ]) {
      await away();
      await tester.pumpAndSettle();
      expect(cardOf(on).hitTestable(), findsNothing);
      expectFocus('links.$on');
      on += step;
      await press(tester, key);
      await tester.pumpAndSettle();
      expectFocus('links.$on');
      expect(cardOf(on).hitTestable(), findsOneWidget);
    }
  });

  for (final (name, key) in [
    ('Right', LogicalKeyboardKey.arrowRight),
    ('Tab', LogicalKeyboardKey.tab),
  ]) {
    testWidgets('$name goes to the button of a row that was scrolled away '
        'before two links came in over it', (tester) async {
      List<SourceSection> offered(Iterable<int> ids) => panel([
        for (final id in ids) link(id, download: SourceDownload.offered),
      ]);
      final ids = [for (var i = 0; i < 60; i++) i];
      final page = await pumpPage(
        tester,
        ListPage(sections: offered(ids)),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'D D');
      await tester.pumpAndSettle();
      expectFocus('links.2');
      scrollOf(tester).jumpTo(3000);
      await tester.pumpAndSettle();
      expect(cardOf(2).hitTestable(), findsNothing);
      await change(
        tester,
        page,
        () => page.sections = offered([90, 91, ...ids]),
      );
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expectFocus('links.2.download');
      expect(findStop('links.2.download').hitTestable(), findsOneWidget);
      expect(topOf(tester, 2), greaterThanOrEqualTo(0));
      expect(bottomOf(tester, 2), lessThanOrEqualTo(viewOf(tester).height));
    });
  }

  testWidgets('presses that come faster than frames go from row to row, and '
      'never out of the list past the rows that are built', (tester) async {
    await pumpPage(
      tester,
      ListPage(sections: links([for (var i = 0; i < 80; i++) i], down: [99])),
    );
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.pump();
    await tester.pump();
    final reached = int.parse(focusedStopId()!.split('.').last);
    expect(reached, inInclusiveRange(4, 12));
    expectLit(tester, reached);
    await press(tester, 'D');
    expectLit(tester, reached + 1);
  });
}
