// Contract 1 (Task 4A-2b): what a list of links costs, which lies over a
// playing video while links arrive: the cards a change builds, the clock behind
// the rings, and what is drawn again.
import 'package:flutter/rendering.dart' show RenderObject, debugOnProfilePaint;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press;

import '../../support/app_golden.dart';
import 'source_list_support.dart';

/// What is built while [act] runs, one widget for each time.
Future<List<Widget>> _buildsOf(Future<void> Function() act) async {
  final built = <Widget>[];
  debugOnRebuildDirtyWidget = (element, _) => built.add(element.widget);
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

/// The links whose cards are built while [act] runs.
Future<List<int>> _cardsBuilt(Future<void> Function() act) async => [
  for (final widget in await _buildsOf(act))
    if (widget is SourceCard) widget.row.id,
];

/// The layers that are drawn again while [act] runs.
Future<List<RenderObject>> _layersDrawn(Future<void> Function() act) async {
  final drawn = <RenderObject>[];
  debugOnProfilePaint = drawn.add;
  try {
    await act();
  } finally {
    debugOnProfilePaint = null;
  }
  return drawn;
}

/// The links 1 to [count], those of [checking] with a check on its way.
List<SourceRow> _checked(int count, {Set<int> checking = const {}}) => [
  for (var id = 1; id <= count; id++)
    link(
      id,
      reach: checking.contains(id)
          ? SourceReach.checking
          : SourceReach.reachable,
    ),
];

/// Counts how often it is drawn, and is drawn again when [repaint] says so.
class _Counted extends CustomPainter {
  _Counted(this.onPaint, {super.repaint});

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_Counted oldDelegate) => false;
}

void main() {
  setUpAll(loadAppTestFonts);

  group('a change builds', () {
    testWidgets('the card that changed and no other', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 2, 3])));
      final built = await _cardsBuilt(
        () => change(
          tester,
          page,
          () => page.sections = panel([
            link(1),
            link(2, reach: SourceReach.reachable, system: 'Stremio'),
            link(3),
          ]),
        ),
      );
      expect(built, [2]);
    });

    testWidgets('no card that only moves', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([1, 2, 3, 4])),
      );
      expect(
        await _cardsBuilt(
          () => change(tester, page, () => page.sections = links([1, 4, 3, 2])),
        ),
        isEmpty,
      );
      expect(
        await _cardsBuilt(
          () => change(
            tester,
            page,
            () => page.sections = links([1, 4, 9, 3, 2]),
          ),
        ),
        [9],
      );
      expect(
        await _cardsBuilt(
          () => change(tester, page, () => page.leading = [const Text('A')]),
        ),
        isEmpty,
      );
    });

    testWidgets('the new best link, and the one that was it', (tester) async {
      final page = await pumpPage(tester, ListPage(sections: links([1, 2, 3])));
      final built = await _cardsBuilt(
        () => change(tester, page, () => page.sections = links([9, 1, 2, 3])),
      );
      expect(built, unorderedEquals([9, 1]));
      expectLit(tester, 9);
    });
  });

  testWidgets('of many links only those near the screen are built, each once '
      'on its way in', (tester) async {
    await pumpPage(
      tester,
      ListPage(sections: links([for (var id = 1; id <= 300; id++) id])),
      preset: FormFactorPreset.phonePortrait,
    );
    expect(builtCards(tester).length, lessThan(15));
    final built = await _cardsBuilt(() async {
      for (var i = 0; i < 20; i++) {
        scrollOf(tester).jumpTo(scrollOf(tester).pixels + 100);
        await tester.pump();
      }
    });
    expect(built, isNotEmpty);
    expect(built, hasLength(built.toSet().length));
    scrollOf(tester).jumpTo(scrollOf(tester).maxScrollExtent / 2);
    await tester.pump();
    expect(builtCards(tester).length, lessThan(20));
  });

  testWidgets('while servers are checked nothing turns, and no row is built or '
      'drawn again', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      await pumpPage(
        tester,
        ListPage(sections: panel(_checked(5, checking: {1, 2, 3, 4, 5}))),
        preset: preset,
      );
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      late List<Widget> built;
      final drawn = await _layersDrawn(() async {
        built = await _buildsOf(
          () => tester.pump(const Duration(milliseconds: 16)),
        );
      });
      expect(built, isEmpty, reason: preset.name);
      expect(drawn, isEmpty, reason: preset.name);
    }
  });

  testWidgets('the video behind it does not draw it again, nor it the video', (
    tester,
  ) async {
    final frame = ValueNotifier(0);
    addTearDown(frame.dispose);
    var behind = 0, inside = 0;
    Widget page(List<SourceSection> sections) => Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _Counted(() => behind++, repaint: frame)),
        SourceList(
          id: 'links',
          sections: sections,
          onPick: (_) {},
          leading: [
            CustomPaint(
              painter: _Counted(() => inside++),
              size: const Size(10, 10),
            ),
          ],
        ),
      ],
    );
    final sections = ValueNotifier(links([1, 2]));
    addTearDown(sections.dispose);
    await pumpAppScreen(
      tester,
      ValueListenableBuilder(
        valueListenable: sections,
        builder: (context, value, _) => page(value),
      ),
      preset: FormFactorPreset.phonePortrait,
    );
    await tester.pumpAndSettle();

    behind = inside = 0;
    frame.value++;
    await tester.pump();
    expect((behind, inside), (1, 0));

    // Nor does anything round its rows, as a scrollbar: the whole list is a
    // layer of its own.
    final list = tester.renderObject(find.byType(SourceList));
    expect(list.isRepaintBoundary, isTrue);

    // The page builds the painter behind anew with it, and draws nothing.
    sections.value = links([1, 2, 3]);
    await tester.pump();
    expect((behind, inside), (1, 1));
  });

  // The times are printed, for a test on a busy Mac can't judge them. What is
  // checked is that a change builds no more in a long list than in a short one.
  testWidgets('a change of one link costs nearly the same in every list', (
    tester,
  ) async {
    /// The middle of the times that thirty changes take, in milliseconds.
    Future<double> frameOf(int count) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: panel(_checked(count, checking: {4}))),
      );
      await press(tester, 'D D');
      await tester.pumpAndSettle();
      final times = <int>[];
      for (var i = 0; i < 30; i++) {
        final checking = i.isEven ? const <int>{} : const {4};
        page.show(
          () => page.sections = panel(_checked(count, checking: checking)),
        );
        final built = await _cardsBuilt(() async {
          final watch = Stopwatch()..start();
          await tester.pump(const Duration(milliseconds: 33));
          times.add(watch.elapsedMicroseconds);
        });
        expect(built, [4]);
      }
      return (times..sort())[times.length ~/ 2] / 1000;
    }

    // Once for the compiler, which is slow with what it sees first.
    await frameOf(300);
    const few = 300, many = 30000;
    final short = await frameOf(few), long = await frameOf(many);
    final walks = (long - short) / (many - few) * few;
    debugPrint(
      'SourceList: a change of one of $few links takes '
      '${short.toStringAsFixed(2)} ms for its whole frame, '
      '${walks.toStringAsFixed(3)} ms of it for all that walks the links '
      '(debug build; with $many links ${long.toStringAsFixed(2)} ms)',
    );
  }, semanticsEnabled: false);
}
