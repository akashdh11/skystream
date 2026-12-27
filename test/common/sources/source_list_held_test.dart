// Plan 4A (Task 4A-6; an addition to contract 1): which row the person holds,
// as `SourceList.onHeld` tells it. Who sorts the links keeps that one where it
// is (4A-R6), so it is told once, and only of a row the person went to.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show expectFocus, press;

import '../../support/app_golden.dart';
import 'source_list_support.dart';

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('nobody is held as long as the person has not moved', (
    tester,
  ) async {
    final page = await pumpPage(tester, const ListPage(waiting: true));
    for (final order in [
      [5],
      [7, 5],
      [5],
      [9, 5],
    ]) {
      await change(tester, page, () => page.sections = links(order));
      expectLit(tester, order.first);
    }
    await tester.pump();
    expect(page.held, isEmpty);
  });

  testWidgets('nor is the row that has the focus when the list opens', (
    tester,
  ) async {
    final page = await pumpPage(tester, ListPage(sections: links([5, 6])));
    expectLit(tester, 5);
    await tester.pump();
    expect(page.held, isEmpty);
  });

  testWidgets('a row is told of once, when the focus has come to it', (
    tester,
  ) async {
    final page = await pumpPage(tester, ListPage(sections: links([5, 6, 7])));
    await press(tester, 'D');
    expect(page.held, [6]);
    await press(tester, 'D');
    expect(page.held, [6, 7]);
    // A key that has nowhere to go changes nothing.
    await press(tester, 'D L');
    expect(page.held, [6, 7]);
  });

  testWidgets('a key with nowhere to go holds the row the focus is on', (
    tester,
  ) async {
    final page = await pumpPage(tester, ListPage(sections: links([5, 6])));
    await press(tester, 'L');
    expect(page.held, [5]);
    // From here on the focus stays with it, whatever comes over it.
    await change(tester, page, () => page.sections = links([7, 5, 6]));
    expectLit(tester, 5);
    await change(tester, page, () => page.sections = links([7, 6, 5]));
    await tester.pump();
    expect(page.held, [5]);
  });

  testWidgets('none is when the focus leaves the rows: for what is over the '
      'list, and for the line of a section', (tester) async {
    final page = await pumpPage(
      tester,
      ListPage(sections: links([5, 6], down: [3], open: true)),
    );
    await press(tester, 'U');
    expectFocus('header');
    expect(page.held, isEmpty);
    await press(tester, 'D');
    expect(page.held, [5]);
    await press(tester, 'U');
    expect(page.held, [5, null]);
    await press(tester, 'D D');
    expect(page.held, [5, null, 5, 6]);
    await press(tester, 'D');
    expectFocus('links.unavailable');
    expect(page.held, [5, null, 5, 6, null]);
    await press(tester, 'D');
    expect(page.held, [5, null, 5, 6, null, 3]);
  });

  testWidgets('the button at its end is the row too', (tester) async {
    final page = await pumpPage(
      tester,
      ListPage(
        sections: panel([
          link(5, download: SourceDownload.offered),
          link(6, download: SourceDownload.offered),
        ]),
      ),
    );
    await press(tester, 'D R');
    expectFocus('links.6.download');
    expect(page.held, [6]);
  });

  testWidgets('when that row goes, the one that has the focus then is held: '
      'the person has moved, and nothing takes it from them', (tester) async {
    final page = await pumpPage(tester, ListPage(sections: links([5, 6, 7])));
    await press(tester, 'D');
    await change(tester, page, () => page.sections = links([5, 7]));
    expectLit(tester, 7);
    await tester.pump();
    expect(page.held, [6, 7]);
    await change(tester, page, () => page.sections = links([8, 5, 7]));
    expectLit(tester, 7);
    await press(tester, 'L');
    expect(page.held, [6, 7]);
  });

  testWidgets('after a key on the still card it is the first link that comes, '
      'and stays that when a better one does', (tester) async {
    final page = await pumpPage(tester, const ListPage(waiting: true));
    await press(tester, 'D');
    expectFocus('links.waiting');
    expect(page.held, isEmpty);
    await change(tester, page, () => page.sections = links([5]));
    expectLit(tester, 5);
    await tester.pump();
    expect(page.held, [5]);
    await change(tester, page, () => page.sections = links([9, 5]));
    expectLit(tester, 5);
    await tester.pump();
    expect(page.held, [5]);
  });

  testWidgets('none is when the last row goes, or the list starts over', (
    tester,
  ) async {
    final page = await pumpPage(tester, ListPage(sections: links([5])));
    await press(tester, 'L');
    await change(tester, page, () => page.sections = links([]));
    await tester.pump();
    expect(page.held, [5, null]);

    await change(tester, page, () => page.sections = links([5, 6]));
    await press(tester, 'D D');
    expect(page.held, [5, null, 5, 6]);
    await change(tester, page, () {
      page.sections = links([]);
      page.waiting = true;
    });
    expectFocus('links.waiting');
    await tester.pump();
    expect(page.held, [5, null, 5, 6, null]);
    // The focus is the list's own again.
    await change(tester, page, () => page.sections = links([6, 5]));
    expectLit(tester, 6);
    await tester.pump();
    expect(page.held, [5, null, 5, 6, null]);
  });

  testWidgets('a touch hides the focus and ends it; the key that shows it '
      'again tells where it has come to, and nothing before', (tester) async {
    final page = await pumpPage(tester, ListPage(sections: links([5, 6, 7])));
    await press(tester, 'D');
    await tester.tapAt(tester.getCenter(find.text('TOP PICK')));
    await tester.pump();
    expect(page.held, [6, null]);
    await press(tester, 'D');
    expectLit(tester, 7);
    expect(page.held, [6, null, 7]);
  });
}
