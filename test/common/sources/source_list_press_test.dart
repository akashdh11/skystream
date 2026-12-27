// Plan 4A (Task 4A-2b; contract 1): what a press on a list of links picks
// while links arrive. A person aims at what they read, so within half a second
// after the row at a place changed, the one that stood there before is meant.
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent, kSecondaryMouseButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;

import '../../support/app_golden.dart';
import 'source_list_support.dart';

Future<void> _wait(WidgetTester tester, int milliseconds) =>
    tester.pump(Duration(milliseconds: milliseconds));

/// OK, with no time passing.
Future<void> _ok(WidgetTester tester) =>
    press(tester, 'O', between: Duration.zero);

/// Links that can be saved, the best one first.
List<SourceSection> _offered(List<int> ids) =>
    panel([for (final id in ids) link(id, download: SourceDownload.offered)]);

void main() {
  setUpAll(loadAppTestFonts);

  group('OK', () {
    testWidgets('right after a better link took the place picks the one that '
        'stood there, and half a second later the new one', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([1])));
      await _wait(tester, 1000);
      await change(tester, page, () => page.sections = links([2, 1]));
      expectLit(tester, 2);
      await _ok(tester);
      expect(page.picks, [1]);
      await _wait(tester, 499);
      await _ok(tester);
      expect(page.picks, [1, 1]);
      await _wait(tester, 1);
      await _ok(tester);
      expect(page.picks, [1, 1, 2]);
    });

    testWidgets('after several changes picks the one of half a second ago', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([1])));
      await _wait(tester, 1000);
      await change(tester, page, () => page.sections = links([2, 1]));
      await _wait(tester, 200);
      await change(tester, page, () => page.sections = links([3, 2, 1]));
      await _wait(tester, 200);
      await change(tester, page, () => page.sections = links([4, 3, 2, 1]));
      // 400 ms after the first change, then 550, 750 and 950.
      await _ok(tester);
      for (final wait in [150, 200, 200]) {
        await _wait(tester, wait);
        await _ok(tester);
      }
      expect(page.picks, [1, 2, 3, 4]);
    });

    testWidgets('never picks a link that has gone, but the one there now', (
      tester,
    ) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 5, 6])));
      await _wait(tester, 1000);
      await change(tester, page, () => page.sections = links([2, 5, 6]));
      await _ok(tester);
      expect(page.picks, [2]);
      await press(tester, 'D');
      await _wait(tester, 1000);
      await change(tester, page, () => page.sections = links([2, 6]));
      await _ok(tester);
      expect(page.picks, [2, 6]);
    });

    testWidgets('on the first link plays it at once, however new it is', (
      tester,
    ) async {
      final page = await pumpPage(tester, const ListPage(waiting: true));
      await change(tester, page, () => page.sections = links([1]));
      await _ok(tester);
      expect(page.picks, [1]);
    });

    testWidgets('right after an arrow picks the row it came to, however short '
        'a time ago the rows changed', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: _offered([5, 7, 9])),
      );
      await _wait(tester, 1000);
      // 9 takes the first place, and the focus with it.
      await change(tester, page, () => page.sections = _offered([9, 5, 7]));
      expectLit(tester, 9);
      await press(tester, 'D', between: Duration.zero);
      expectLit(tester, 5);
      await _ok(tester);
      expect(page.picks, [5]);
      await press(tester, 'R', between: Duration.zero);
      expectFocus('links.5.download');
      await _ok(tester);
      expect(
        [page.picks, page.saved],
        [
          [5],
          [5],
        ],
      );
    });

    testWidgets('on a row that the focus left and came back to picks what it '
        'came back to', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([5, 7])));
      await _wait(tester, 1000);
      await change(tester, page, () => page.sections = links([9, 5, 7]));
      // To the next row and back, then out of the list and back.
      for (final way in ['D U', 'U D']) {
        await press(tester, way, between: Duration.zero);
        expectFocus('links.9');
        await _ok(tester);
      }
      expect(page.picks, [9, 9]);
    });

    testWidgets('on the row a focus came to by an arrow picks that row, also '
        'while links arrive', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 2, 3])));
      await press(tester, 'D');
      await change(tester, page, () => page.sections = links([9, 1, 2, 3]));
      await _ok(tester);
      await press(tester, 'D');
      await change(tester, page, () => page.sections = links([8, 9, 1, 2, 3]));
      await _ok(tester);
      expect(page.picks, [2, 3]);
    });
  });

  for (final (name, preset, kind) in [
    ('a tap', FormFactorPreset.phonePortrait, PointerDeviceKind.touch),
    ('a click', FormFactorPreset.desktop, PointerDeviceKind.mouse),
  ]) {
    group(name, () {
      Future<void> tapAt(WidgetTester tester, Offset at) async {
        await tester.tapAt(at, kind: kind);
        await tester.pump(Duration.zero);
      }

      testWidgets('right after a change picks the card that stood at the spot, '
          'and half a second later the one there now', (tester) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: links([1, 2, 3])),
          preset: preset,
        );
        await _wait(tester, 1000);
        final aim = tester.getCenter(cardOf(2));
        await change(tester, page, () => page.sections = links([9, 1, 2, 3]));
        expect(tester.getRect(cardOf(1)).contains(aim), isTrue);
        await tapAt(tester, aim);
        expect(page.picks, [2]);
        await _wait(tester, 499);
        await tapAt(tester, aim);
        await _wait(tester, 1);
        await tapAt(tester, aim);
        expect(page.picks, [2, 2, 1]);
      });

      testWidgets('after several changes picks the card of half a second ago, '
          'and never one that has gone', (tester) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: links([1, 2, 3])),
          preset: preset,
        );
        await _wait(tester, 1000);
        final aim = tester.getCenter(cardOf(1));
        await change(tester, page, () => page.sections = links([8, 1, 2, 3]));
        await _wait(tester, 300);
        await change(
          tester,
          page,
          () => page.sections = links([9, 8, 1, 2, 3]),
        );
        await tapAt(tester, aim);
        expect(page.picks, [1]);
        await _wait(tester, 250);
        await tapAt(tester, aim);
        expect(page.picks, [1, 8]);
        await change(tester, page, () => page.sections = links([9, 1, 2, 3]));
        await tapAt(tester, aim);
        expect(page.picks, [1, 8, 9]);
      });

      testWidgets('counts from the moment it goes down', (tester) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: links([1, 2, 3])),
          preset: preset,
        );
        await _wait(tester, 1000);
        final aim = tester.getCenter(cardOf(2));
        var finger = await tester.startGesture(aim, kind: kind);
        await change(tester, page, () => page.sections = links([9, 1, 2, 3]));
        await _wait(tester, 90);
        await finger.up();
        expect(page.picks, [2]);

        // The change was news as the finger went down, and is none any more as
        // it comes up.
        await _wait(tester, 300);
        finger = await tester.startGesture(aim, kind: kind);
        await _wait(tester, 300);
        await finger.up();
        expect(page.picks, [2, 2]);
      });

      testWidgets('held down while better links come in over its card picks '
          'that card, however far it has gone', (tester) async {
        for (final more in [1, 20]) {
          final page = await pumpPage(
            tester,
            ListPage(sections: links([1, 2, 3])),
            preset: preset,
          );
          await _wait(tester, 1000);
          final finger = await tester.startGesture(
            tester.getCenter(cardOf(2)),
            kind: kind,
          );
          await change(
            tester,
            page,
            () => page.sections = links([
              for (var i = 0; i < more; i++) 10 + i,
              ...[1, 2, 3],
            ]),
          );
          await finger.up();
          await tester.pump();
          expect(page.picks, [2], reason: '$more better links');
        }
      });

      testWidgets("held down on the best link's button to save it saves that "
          'one, whichever takes its place', (tester) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: _offered([1, 2, 3])),
          preset: preset,
        );
        await _wait(tester, 1000);
        final finger = await tester.startGesture(
          tester.getCenter(findStop('links.1.download')),
          kind: kind,
        );
        await change(
          tester,
          page,
          () => page.sections = _offered([9, 1, 2, 3]),
        );
        await finger.up();
        await tester.pump();
        expect(
          [page.saved, page.picks],
          [
            [1],
            isEmpty,
          ],
        );
      });

      testWidgets('that goes down where no card is picks none that comes under '
          'it', (tester) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: links([1, 2])),
          preset: preset,
        );
        await _wait(tester, 1000);
        // A row further on.
        final aim =
            tester.getCenter(cardOf(2)) +
            Offset(0, tester.getSize(cardOf(2)).height + 2);
        final finger = await tester.startGesture(aim, kind: kind);
        await change(tester, page, () => page.sections = links([1, 2, 3]));
        expect(tester.getRect(cardOf(3)).contains(aim), isTrue);
        await finger.up();
        await tester.pump();
        expect(page.picks, isEmpty);
        // Who presses once it is there has seen it.
        await tapAt(tester, aim);
        expect(page.picks, [3]);
      });

      testWidgets('held down on a still card picks no link that takes its '
          'place', (tester) async {
        final page = await pumpPage(
          tester,
          const ListPage(waiting: true),
          preset: preset,
        );
        await _wait(tester, 1000);
        final aim = tester.getCenter(find.byType(SourceGhostCard).first);
        final finger = await tester.startGesture(aim, kind: kind);
        await change(tester, page, () => page.sections = links([1, 2]));
        await finger.up();
        await tester.pump();
        expect(page.picks, isEmpty);
        await tapAt(tester, tester.getCenter(cardOf(1)));
        expect(page.picks, [1]);
      });

      testWidgets(
        'whose card goes before it comes up picks the one there now',
        (tester) async {
          final page = await pumpPage(
            tester,
            ListPage(sections: links([1, 2, 3])),
            preset: preset,
          );
          await _wait(tester, 1000);
          final finger = await tester.startGesture(
            tester.getCenter(cardOf(2)),
            kind: kind,
          );
          await change(tester, page, () => page.sections = links([1, 3]));
          await finger.up();
          expect(page.picks, [3]);
        },
      );

      testWidgets('on a card that kept its place in a scrolled list picks it, '
          'whatever arrived over it', (tester) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: links([for (var i = 0; i < 30; i++) i])),
          preset: preset,
        );
        scrollOf(tester).jumpTo(700);
        await _wait(tester, 1000);
        final card = builtCards(tester)
            .firstWhere((id) => topOf(tester, id) > 100);
        final aim = tester.getCenter(cardOf(card));
        await change(
          tester,
          page,
          () => page.sections = links([90, 91, for (var i = 0; i < 30; i++) i]),
        );
        await tapAt(tester, aim);
        expect(page.picks, [card]);
        // A scroll is no change of rows: what comes under the finger by it is
        // what the person sees there.
        await _wait(tester, 1000);
        scrollOf(tester).jumpTo(scrollOf(tester).pixels + 300);
        await tester.pump();
        final now = builtCards(tester)
            .firstWhere((id) => tester.getRect(cardOf(id)).contains(aim));
        expect(now, isNot(card));
        await tapAt(tester, aim);
        expect(page.picks, [card, now]);
      });

      testWidgets('between two cards or on a heading picks nothing', (
        tester,
      ) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: links([1, 2, 3])),
          preset: preset,
        );
        await tapAt(tester, tester.getCenter(find.text('TOP PICK')));
        await tapAt(
          tester,
          tester.getBottomLeft(cardOf(2)) + const Offset(40, 1),
        );
        expect(page.picks, isEmpty);
      });
    });
  }

  testWidgets('a touch that stops a list in motion picks nothing, also right '
      'after a change', (tester) async {
    final ids = [for (var i = 0; i < 60; i++) i];
    final page = await pumpPage(
      tester,
      ListPage(sections: links(ids)),
      preset: FormFactorPreset.phonePortrait,
    );
    Offset aim() => tester.getCenter(
      cardOf(builtCards(tester).firstWhere((id) => topOf(tester, id) > 100)),
    );
    await tester.flingFrom(aim(), const Offset(0, -300), 3000);
    await _wait(tester, 100);
    await change(tester, page, () => page.sections = links([90, ...ids]));
    expect(scrollOf(tester).isScrollingNotifier.value, isTrue);
    await tester.tapAt(aim());
    await tester.pump();
    expect(page.picks, isEmpty);
    expect(scrollOf(tester).isScrollingNotifier.value, isFalse);
    await _wait(tester, 1000);
    await tester.tapAt(aim());
    expect(page.picks, hasLength(1));
  });

  group('before the frame that shows a turn of the wheel', () {
    final ids = [for (var i = 0; i < 30; i++) i];

    Future<ListPageState> pumpLinks(WidgetTester tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links(ids)),
        preset: FormFactorPreset.desktop,
      );
      await _wait(tester, 1000);
      return page;
    }

    Future<void> turnAt(WidgetTester tester, Offset at) =>
        tester.sendEventToBinding(
          PointerScrollEvent(position: at, scrollDelta: const Offset(0, 300)),
        );

    testWidgets('a click right after a change picks the card that stood where '
        'the list still shows', (tester) async {
      final page = await pumpLinks(tester);
      final aim = tester.getCenter(cardOf(2));
      await change(tester, page, () => page.sections = links([90, ...ids]));
      await turnAt(tester, aim);
      await tester.tapAt(aim, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(page.picks, [2]);
      expect(scrollOf(tester).pixels, 300);
    });

    testWidgets('a button that comes up over a card that has gone picks the '
        'one that shows there', (tester) async {
      final page = await pumpLinks(tester);
      final aim = tester.getCenter(cardOf(2));
      final finger = await tester.startGesture(
        aim,
        kind: PointerDeviceKind.mouse,
      );
      await change(
        tester,
        page,
        () => page.sections = links(ids.where((id) => id != 2)),
      );
      await turnAt(tester, aim);
      await finger.up();
      await tester.pump();
      expect(page.picks, [3]);
      expect(scrollOf(tester).pixels, 300);
    });
  });

  testWidgets('a right click picks nothing', (tester) async {
    final page = await pumpPage(
      tester,
      ListPage(sections: links([1, 2])),
      preset: FormFactorPreset.desktop,
    );
    await tester.tapAt(
      tester.getCenter(cardOf(2)),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    expect(page.picks, isEmpty);
  });

  testWidgets("a screen reader's press picks the card it read", (tester) async {
    final page = await pumpPage(
      tester,
      ListPage(sections: links([1, 2])),
      preset: FormFactorPreset.phonePortrait,
    );
    tester.semantics.tap(find.semantics.byLabel(RegExp('^Link 2')));
    await tester.pump();
    expect(page.picks, [2]);
  });

  group('a press on the button that saves a link', () {
    SourceRow offered(int id) => link(id, download: SourceDownload.offered);

    testWidgets(
      'right after a change saves the link that stood there, the best '
      "one's too",
      (tester) async {
        final page = await pumpPage(
          tester,
          ListPage(sections: panel([offered(1), offered(2), offered(3)])),
          preset: FormFactorPreset.phonePortrait,
        );
        await _wait(tester, 1000);
        final best = tester.getCenter(findStop('links.1.download'));
        final second = tester.getCenter(findStop('links.2.download'));
        await change(
          tester,
          page,
          () => page.sections = panel([
            for (final id in [9, 1, 2, 3]) offered(id),
          ]),
        );
        await tester.tapAt(best);
        await tester.tapAt(second);
        await tester.pump();
        expect(
          [page.saved, page.picks],
          [
            [1, 2],
            isEmpty,
          ],
        );
      },
    );

    testWidgets('never plays another link when its own has gone', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: panel([link(1), offered(2), link(3)])),
        preset: FormFactorPreset.phonePortrait,
      );
      await _wait(tester, 1000);
      final aim = tester.getCenter(findStop('links.2.download'));
      await change(
        tester,
        page,
        () => page.sections = panel([link(1), link(3)]),
      );
      await tester.tapAt(aim);
      await tester.pump();
      expect([page.saved, page.picks], [isEmpty, isEmpty]);
    });

    testWidgets('nor does an OK as the focus has just been handed to a row', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: panel([link(1), offered(2), offered(3)])),
      );
      await press(tester, 'D R');
      await _wait(tester, 1000);
      await change(
        tester,
        page,
        () => page.sections = panel([link(1), offered(3)]),
      );
      expectLit(tester, 3);
      await _ok(tester);
      expect([page.saved, page.picks], [isEmpty, isEmpty]);
      await _wait(tester, 500);
      await _ok(tester);
      expect(
        [page.saved, page.picks],
        [
          isEmpty,
          [3],
        ],
      );
    });

    testWidgets('nor when the button itself has gone, until the focus comes '
        'to the row anew', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: _offered([1, 2])));
      await press(tester, 'D R');
      expectFocus('links.2.download');
      await _wait(tester, 1000);
      await change(tester, page, () => page.sections = links([1, 2]));
      expectLit(tester, 2);
      await _ok(tester);
      expect([page.saved, page.picks], [isEmpty, isEmpty]);
      await press(tester, 'U D', between: Duration.zero);
      await _ok(tester);
      expect(page.picks, [2]);
    });

    testWidgets('that is off does nothing', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(
          sections: panel([
            link(1),
            link(2, download: const SourceDownload.off('A live stream')),
          ]),
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.tap(findStop('links.2.download'));
      await tester.pump();
      expect([page.saved, page.picks], [isEmpty, isEmpty]);
    });
  });

  testWidgets('the line of a closed section is pressed where it stood, too', (
    tester,
  ) async {
    final page = await pumpPage(
      tester,
      ListPage(sections: links([1, 2], down: [5])),
      preset: FormFactorPreset.phonePortrait,
    );
    await _wait(tester, 1000);
    final aim = tester.getCenter(find.text('1 unavailable'));
    await change(
      tester,
      page,
      () => page.sections = links([1, 2, 3], down: [5]),
    );
    await tester.tapAt(aim);
    await tester.pump();
    expect(page.toggled, ['unavailable']);
    expect(page.picks, isEmpty);
    expect(builtCards(tester), [1, 2, 3, 5]);
  });

  testWidgets('what scrolls over the rows takes its own presses', (
    tester,
  ) async {
    var checked = 0;
    final page = await pumpPage(
      tester,
      ListPage(
        sections: links([1, 2]),
        leading: [
          GestureDetector(
            onTap: () => checked++,
            child: const SizedBox(height: 60, child: Text('Check')),
          ),
        ],
      ),
      preset: FormFactorPreset.phonePortrait,
    );
    await tester.tap(find.text('Check'));
    await tester.pump();
    expect(checked, 1);
    expect(page.picks, isEmpty);
    expectFocus('links.1');
  });

  testWidgets('a strip over the rows that still scrolls keeps no press from '
      'them, and picks what stood there', (tester) async {
    final page = await pumpPage(
      tester,
      ListPage(
        sections: links([1, 2, 3]),
        leading: [
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (var i = 0; i < 60; i++)
                  SizedBox(width: 100, child: Text('Chip $i')),
              ],
            ),
          ),
        ],
      ),
      preset: FormFactorPreset.phonePortrait,
    );
    await _wait(tester, 1000);
    final aim = tester.getCenter(cardOf(2));
    await tester.fling(find.text('Chip 1'), const Offset(-300, 0), 4000);
    await _wait(tester, 30);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await change(tester, page, () => page.sections = links([9, 1, 2, 3]));
    await tester.tapAt(aim);
    await tester.pump();
    expect(page.picks, [2]);
  });

  testWidgets('what scrolls over the rows is pressed where it shows, also '
      'under blank room', (tester) async {
    var chosen = 0;
    const chip = ValueKey('chip');
    final page = await pumpPage(
      tester,
      ListPage(
        sections: links([2, 3, 1]),
        leading: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => chosen++,
              child: const SizedBox(key: chip, width: 90, height: 24),
            ),
          ),
        ],
      ),
      preset: FormFactorPreset.desktop,
    );
    final place = tester.getRect(find.byKey(chip));
    await press(tester, 'D D');
    await tester.pumpAndSettle();
    expectFocus('links.1');
    // The row with the focus comes first, and stays where it was.
    await change(tester, page, () => page.sections = links([1, 2, 3]));
    final now = tester.getRect(find.byKey(chip));
    expect(now.top, greaterThan(place.bottom));
    await tester.tapAt(place.center, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(chosen, 0);
    await tester.tapAt(now.center, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(chosen, 1);
    expect(page.picks, isEmpty);
  });
}
