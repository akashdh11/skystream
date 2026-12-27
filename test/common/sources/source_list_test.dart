// Plan 4A (Task 4A-2b; contract 1): a list of links as cards: what it shows of
// the sections it is given, how a remote and a keyboard walk it, and what a
// press on it does. Where the focus and the cards go as links arrive is in
// `source_list_focus_test.dart` and `source_list_place_test.dart`.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        TestStop,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        stopNode;

import '../../support/app_golden.dart';
import 'source_list_support.dart';

void main() {
  setUpAll(loadAppTestFonts);

  group('what it shows', () {
    testWidgets('its sections in the order it is given, each heading over its '
        'rows; it never sorts', (tester) async {
      await pumpPage(tester, ListPage(sections: links([9, 2, 7], down: [4])));
      expect(builtCards(tester), [9, 2, 7]);
      double y(Finder finder) => tester.getTopLeft(finder).dy;
      final order = [
        y(find.text('TOP PICK')),
        y(cardOf(9)),
        y(find.text('Ready to play (2)')),
        y(cardOf(2)),
        y(cardOf(7)),
        y(find.text('1 unavailable')),
      ];
      expect(order, [...order]..sort());
    });

    testWidgets('three still cards while it waits for the first link', (
      tester,
    ) async {
      final page = await pumpPage(tester, const ListPage(waiting: true));
      expect(find.byType(SourceGhostCard), findsNWidgets(3));
      page.show(() => page.sections = links([1]));
      await tester.pump();
      expect(find.byType(SourceGhostCard), findsNothing);
      expect(builtCards(tester), [1]);
    });

    testWidgets('and only a TV has one of them take the focus', (tester) async {
      await pumpPage(tester, const ListPage(waiting: true));
      expectFocus('links.waiting');
      await pumpPage(
        tester,
        const ListPage(waiting: true),
        preset: FormFactorPreset.desktop,
      );
      expect(find.byType(SourceGhostCard), findsNWidgets(3));
      expect(findStop('links.waiting'), findsNothing);
    });

    testWidgets('with no row and nothing to wait for, only its leading', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([1]), leading: const [Text('A note')]),
      );
      page.show(() => page.sections = links([]));
      await tester.pump();
      expect(find.text('A note'), findsOneWidget);
      expect(find.byType(SourceCard), findsNothing);
      expect(find.byType(SourceGhostCard), findsNothing);
      final texts = find.descendant(
        of: find.byType(SourceList),
        matching: find.byType(Text),
      );
      expect(tester.widgetList<Text>(texts).map((text) => text.data), [
        'A note',
      ]);
    });

    testWidgets('the leading scrolls with the links', (tester) async {
      await pumpPage(
        tester,
        ListPage(
          sections: links([for (var i = 0; i < 20; i++) i]),
          leading: const [Text('A note')],
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.drag(find.byType(SourceList), const Offset(0, -300));
      await tester.pump();
      expect(
        tester.getBottomLeft(find.text('A note', skipOffstage: false)).dy,
        lessThan(viewOf(tester).top),
      );
    });

    testWidgets('builds only what is near the view', (tester) async {
      await pumpPage(
        tester,
        ListPage(sections: links([for (var i = 0; i < 300; i++) i])),
      );
      expect(builtCards(tester).length, inInclusiveRange(4, 12));
    });

    testWidgets('keeps the padding it is given, at its end too', (
      tester,
    ) async {
      await pumpPage(
        tester,
        ListPage(
          sections: links([for (var i = 0; i < 20; i++) i]),
          padding: const EdgeInsetsDirectional.fromSTEB(30, 12, 10, 40),
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      final view = viewOf(tester);
      final card = tester.getRect(cardOf(0));
      // Its words keep it, and the ground of a row reaches past them.
      expect(card.left - view.left, 30 - 10);
      expect(view.right - card.right, 0);
      expect(tester.getTopLeft(find.text('Link 0')).dx - view.left, 30);
      expect(
        tester.getTopLeft(find.byType(SourceHeadingText).first).dy,
        12 + view.top,
      );
      final scroll = scrollOf(tester);
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pump();
      expect(
        view.bottom - tester.getBottomLeft(cardOf(19)).dy,
        greaterThanOrEqualTo(40),
      );
    });
  });

  group('the keys on a TV', () {
    testWidgets('Down and Up go from card to card, and Up from the first one '
        'leaves the list', (tester) async {
      await pumpPage(tester, ListPage(sections: links([9, 2, 7])));
      expectFocus('links.9');
      await press(tester, 'D');
      expectFocus('links.2');
      await press(tester, 'D');
      expectFocus('links.7');
      await press(tester, 'U U U');
      expectFocus('header');
      await press(tester, 'D');
      expect(focusedStopId(), startsWith('links.'));
    });

    testWidgets('Up from the first card reaches the stops of the leading, '
        'one row of them at a time', (tester) async {
      await pumpPage(
        tester,
        ListPage(
          sections: links([1, 2]),
          leading: const [
            Row(
              children: [
                TestStop('chip-a', size: Size(100, 30)),
                TestStop('chip-b', size: Size(100, 30)),
              ],
            ),
            TestStop('verify', size: Size(100, 30)),
          ],
        ),
      );
      expectFocus('links.1');
      await press(tester, 'U');
      expectFocus('verify');
      // The line is as wide as the list, so its middle is over the second chip.
      await press(tester, 'U');
      expectFocus('chip-b');
      await press(tester, 'L');
      expectFocus('chip-a');
      await press(tester, 'U');
      expectFocus('header');
      await press(tester, 'D D D');
      expectFocus('links.1');
    });

    for (final locale in const [Locale('en'), Locale('ar')]) {
      final (toEnd, toStart) = locale.languageCode == 'ar'
          ? ('L', 'R')
          : ('R', 'L');
      testWidgets('End goes on to Download where it is offered and Start comes '
          'back; Up and Down go to the next card itself ($locale)', (
        tester,
      ) async {
        final page = await pumpPage(
          tester,
          ListPage(
            sections: panel([
              link(1, download: SourceDownload.offered),
              link(2, download: SourceDownload.offered),
              link(3),
              link(4, download: const SourceDownload.off('A live stream')),
            ]),
          ),
          locale: locale,
        );
        await press(tester, toEnd);
        expectFocus('links.1.download');
        await press(tester, toStart);
        expectFocus('links.1');
        await press(tester, '$toEnd D');
        expectFocus('links.2');
        await press(tester, '$toEnd O');
        expectFocus('links.2.download');
        expect(
          [page.saved, page.picks],
          [
            [2],
            isEmpty,
          ],
        );
        await press(tester, 'U');
        expectFocus('links.1');
        await press(tester, 'D D $toEnd');
        expectFocus('links.3');
        await press(tester, 'D $toEnd');
        expectFocus('links.4');
      });
    }

    testWidgets('OK picks the card', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([9, 2])));
      await press(tester, 'O');
      expect(page.picks, [9]);
      await press(tester, 'D O');
      expect(page.picks, [9, 2]);
    });
  });

  testWidgets(
    'the Play drawn on the best link is no stop: a keyboard goes from '
    'the card to Download, and to the next card',
    (tester) async {
      await pumpPage(
        tester,
        ListPage(
          sections: panel([
            link(9, download: SourceDownload.offered),
            link(2, download: SourceDownload.offered),
          ]),
        ),
        preset: FormFactorPreset.desktop,
      );
      for (final key in [
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.arrowRight,
      ]) {
        stopNode('links.9')!.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(key);
        await tester.pump();
        expectFocus('links.9.download');
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expectFocus('links.2');
    },
  );

  group('a press', () {
    testWidgets('anywhere on a card picks it, on the Play drawn on it too', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([9, 2])),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.tapAt(tester.getCenter(find.text('Play')));
      await tester.pump();
      expect(page.picks, [9]);
      await tester.tapAt(tester.getTopLeft(cardOf(2)) + const Offset(4, 40));
      await tester.pump();
      expect(page.picks, [9, 2]);
    });

    testWidgets('of Enter picks the card a keyboard is on', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([9, 2])),
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expectFocus('links.2');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(page.picks, [2]);
    });

    testWidgets('on Download saves the link and plays nothing', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(
          sections: panel([
            link(1, download: SourceDownload.offered),
            link(2, download: SourceDownload.offered),
          ]),
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.tap(findStop('links.1.download'));
      await tester.tap(findStop('links.2.download'));
      await tester.pump();
      expect(
        [page.saved, page.picks],
        [
          [1, 2],
          isEmpty,
        ],
      );
    });

    testWidgets('while a pick is being worked on does nothing, by any hand, '
        'and the focus stays', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(
          sections: panel(
            [
              link(1, download: SourceDownload.offered),
              link(2, download: SourceDownload.offered),
            ],
            down: [link(3)],
          ),
        ),
      );
      await press(tester, 'O');
      expect(page.picks, [1]);
      page.show(() => page.busy = true);
      await tester.pump();
      expectFocus('links.1');
      await press(tester, 'O R O');
      expectFocus('links.1.download');
      await press(tester, 'D O D O');
      expectFocus('links.unavailable');
      await tester.tap(cardOf(2));
      await tester.tap(findStop('links.2.download'));
      await tester.tapAt(tester.getCenter(find.text('1 unavailable')));
      await tester.pump();
      expect(
        [page.picks, page.saved, page.toggled],
        [
          [1],
          isEmpty,
          isEmpty,
        ],
      );
      page.show(() => page.busy = false);
      await tester.pump();
      await tester.tap(cardOf(2));
      await tester.pump();
      expect(page.picks, [1, 2]);
    });
  });

  group('a section that opens', () {
    testWidgets('is one line to press while it is closed, and builds no row', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([1], down: [5, 6])),
      );
      expect(builtCards(tester), [1]);
      await press(tester, 'D');
      expectFocus('links.unavailable');
      await press(tester, 'O');
      await tester.pump();
      expect(page.toggled, ['unavailable']);
      expect(builtCards(tester), [1, 5, 6]);
      // The focus stays on the line, and Down goes on into the rows.
      expectFocus('links.unavailable');
      await press(tester, 'D');
      expectFocus('links.5');
      await press(tester, 'U O');
      expect(builtCards(tester), [1]);
      expectFocus('links.unavailable');
    });

    testWidgets('a plain heading is no stop', (tester) async {
      await pumpPage(tester, ListPage(sections: links([1, 2])));
      await press(tester, 'D');
      expectFocus('links.2');
    });
  });
}
