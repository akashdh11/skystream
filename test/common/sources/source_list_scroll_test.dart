// Plan 4A (Task 4A-2b; contract 1): where a list of links scrolls as the focus
// moves through it: the card is whole on the screen with an edge of the next
// one, and the way there is one glide, whatever arrives meanwhile.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus, focusedStopId, hold, press;

import '../../support/app_golden.dart';
import 'source_list_support.dart';

/// The numbers from [from] up to [to], which is left out.
List<int> _run(int from, int to) => [for (var i = from; i < to; i++) i];

/// The same place on the screen.
Matcher _at(double place) => moreOrLessEquals(place, epsilon: 0.01);

void main() {
  setUpAll(loadAppTestFonts);

  group('the card that takes the focus shows whole, with an edge of its '
      'neighbours, and the first one with all that is over it', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('on $preset', (tester) async {
        await pumpPage(
          tester,
          ListPage(
            sections: links(_run(0, 14), down: [90]),
            leading: const [Text('A note')],
            height: 430,
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
          ),
          preset: preset,
        );
        final view = viewOf(tester).height;
        Future<void> go(LogicalKeyboardKey key) async {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
        }

        void expectWhole(int id) {
          expectFocus('links.$id');
          expect(topOf(tester, id), greaterThanOrEqualTo(-0.01));
          expect(bottomOf(tester, id), lessThanOrEqualTo(view + 0.01));
        }

        for (var id = 1; id < 14; id++) {
          await go(LogicalKeyboardKey.arrowDown);
          expectWhole(id);
          if (id < 13) expect(topOf(tester, id + 1), lessThan(view - 10));
        }
        await go(LogicalKeyboardKey.arrowDown);
        expectFocus('links.unavailable');
        expect(scrollOf(tester).extentAfter, _at(0));
        for (var id = 13; id >= 0; id--) {
          await go(LogicalKeyboardKey.arrowUp);
          expectWhole(id);
          if (id > 0) expect(bottomOf(tester, id - 1), greaterThan(10));
        }
        expect(scrollOf(tester).pixels, _at(0));
      });
    }
  });

  group('the way to it', () {
    /// Goes down to the card [id], which has to be scrolled to, and gives its
    /// place on the screen in each frame of that. [onFrame] is called before
    /// each.
    Future<List<double>> glide(
      WidgetTester tester,
      int id, {
      Future<void> Function(int frame)? onFrame,
    }) async {
      while (focusedStopId() != 'links.${id - 1}') {
        await press(tester, 'D');
        await tester.pumpAndSettle();
      }
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      final places = <double>[];
      for (var frame = 0; frame < 20; frame++) {
        await onFrame?.call(frame);
        await tester.pump(const Duration(milliseconds: 16));
        places.add(topOf(tester, id));
      }
      expect(tester.binding.transientCallbackCount, 0);
      return places;
    }

    testWidgets('is one glide, which links that arrive on the way neither jerk '
        'nor send elsewhere', (tester) async {
      final ids = _run(0, 30);
      final page = await pumpPage(tester, ListPage(sections: links(ids)));
      final plain = await glide(tester, 12);
      expect(plain.toSet().length, greaterThan(8), reason: 'it glides');
      expect(plain, [...plain]..sort((a, b) => b.compareTo(a)));

      final arriving = await glide(
        tester,
        // The next one that the list has to scroll to.
        16,
        onFrame: (frame) async {
          if (frame.isOdd && frame < 12) {
            page.show(
              () => page.sections = links([..._run(100, 100 + frame), ...ids]),
            );
          }
        },
      );
      expect(arriving, [
        for (final place in plain) moreOrLessEquals(place, epsilon: 0.5),
      ]);
    });

    testWidgets('ends on the card it began for, also when links arrive before '
        'that is in sight', (tester) async {
      const height = 80.0;
      final page = await pumpPage(
        tester,
        ListPage(sections: links([1, 2, 3, 4]), height: height),
      );
      expect(cardOf(2), findsNothing, reason: 'out of sight');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await change(
        tester,
        page,
        () => page.sections = links([1, 10, 11, 12, 2, 3, 4]),
      );
      await tester.pumpAndSettle();
      expectLit(tester, 2);
      expect(topOf(tester, 2), greaterThanOrEqualTo(0));
      expect(bottomOf(tester, 2), lessThanOrEqualTo(height));
    });

    testWidgets('goes on where another arrow comes before it has ended: the '
        'card with the focus is whole in the end', (tester) async {
      for (final leading in [280.0, 320.0, 400.0]) {
        await pumpPage(
          tester,
          ListPage(
            sections: links(_run(1, 30)),
            leading: [SizedBox(height: leading)],
          ),
        );
        await press(tester, 'D D D D');
        await tester.pumpAndSettle();
        // On its way up to the first card, with all that is over it, the list
        // has to turn back.
        await press(tester, 'U U U U D');
        await tester.pumpAndSettle();
        expectLit(tester, 2);
        expect(topOf(tester, 2), greaterThanOrEqualTo(-0.01));
        // With an edge of the next one.
        expect(
          bottomOf(tester, 2),
          lessThan(viewOf(tester).height - 10),
          reason: 'under a leading $leading high',
        );
      }
    });

    testWidgets('ends with the card whole in a view that got lower meanwhile', (
      tester,
    ) async {
      for (final after in [16, 80]) {
        final page = await pumpPage(
          tester,
          ListPage(sections: links(_run(1, 30))),
        );
        await press(tester, List.filled(11, 'D').join(' '));
        await tester.pumpAndSettle();
        await press(tester, 'D', between: Duration(milliseconds: after));
        expect(tester.binding.transientCallbackCount, greaterThan(0));
        await change(tester, page, () => page.height = 300);
        await tester.pumpAndSettle();
        expectFocus('links.13');
        expect(cardOf(13), findsOneWidget, reason: '$after ms after the key');
        expect(topOf(tester, 13), greaterThanOrEqualTo(-0.01));
        expect(bottomOf(tester, 13), lessThan(300 - 10));
      }
    });

    testWidgets('is a jump under Reduce Motion, also up to the first card with '
        'all that is over it', (tester) async {
      await pumpPage(
        tester,
        ListPage(
          sections: links(_run(1, 30)),
          leading: const [SizedBox(height: 320)],
        ),
        reduceMotion: true,
      );
      await press(tester, 'D D D');
      await tester.pumpAndSettle();
      for (var id = 3; id > 0; id--) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
        expectLit(tester, id);
        final place = topOf(tester, id);
        await tester.pump(const Duration(milliseconds: 100));
        expect(topOf(tester, id), place);
        await tester.pumpAndSettle();
        expect(topOf(tester, id), place);
      }
      expect(scrollOf(tester).pixels, 0);
    });

    testWidgets('is a jump under Reduce Motion and in a run of presses', (
      tester,
    ) async {
      final sections = links(_run(0, 40));
      await pumpPage(tester, ListPage(sections: sections), reduceMotion: true);
      for (var id = 1; id < 8; id++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(topOf(tester, id), greaterThanOrEqualTo(0));
        expect(bottomOf(tester, id), lessThanOrEqualTo(viewOf(tester).height));
        await tester.pump(const Duration(milliseconds: 300));
      }

      await pumpPage(tester, ListPage(sections: sections));
      await hold(tester, 'D', repeats: 12);
      await tester.pump();
      final id = tester
          .widgetList<SourceCard>(find.byType(SourceCard))
          .firstWhere((card) => card.handles.node.hasFocus)
          .row
          .id;
      expect(id, greaterThan(9));
      expect(topOf(tester, id), greaterThanOrEqualTo(0));
      expect(bottomOf(tester, id), lessThanOrEqualTo(viewOf(tester).height));
    });
  });

  testWidgets('a view that gets smaller keeps the card with the focus whole, '
      'and an edge of the next one', (tester) async {
    final page = await pumpPage(
      tester,
      ListPage(sections: links(_run(0, 20)), height: 460),
      preset: FormFactorPreset.desktop,
    );
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    await change(tester, page, () => page.height = 240);
    expect(topOf(tester, 2), greaterThanOrEqualTo(0));
    expect(bottomOf(tester, 2), lessThanOrEqualTo(240));
    // With an edge of the next one, as before.
    expect(topOf(tester, 3), lessThan(240 - 10));
  });

  testWidgets('a taller leading leaves the first card whole', (tester) async {
    await pumpPage(
      tester,
      ListPage(
        sections: links(_run(0, 5)),
        leading: const [SizedBox(height: 900), TestStop('verify')],
      ),
    );
    expectLit(tester, 0);
    expect(topOf(tester, 0), greaterThanOrEqualTo(0));
    expect(bottomOf(tester, 0), lessThanOrEqualTo(viewOf(tester).height));
  });
}
