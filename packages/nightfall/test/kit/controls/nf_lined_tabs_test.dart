// The tabs of a panel over a film: words with a line under the chosen one, and
// their measures, which a window without widgets draws the same tabs by.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const Color _text1 = Color(0xFFF5F5F5);
const Color _text2 = Color(0xFFABABAB);

const List<NfTab> _tabs = [
  NfTab(id: 'a', label: 'Sources'),
  NfTab(id: 'b', label: 'Audio'),
  NfTab(id: 'c', label: 'Subtitles'),
];

Finder _stop(String tab) => find.byWidgetPredicate(
  (widget) => widget is FocusStop && widget.id == 'panel.$tab',
);

Color? _lineOf(WidgetTester tester, String tab) =>
    (tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: _stop(tab),
                    matching: find.byKey(const ValueKey('nf.tab.line')),
                  ),
                )
                .decoration
            as BoxDecoration)
        .color;

TextStyle _styleOf(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style!;

void main() {
  final chosen = ValueNotifier('a');

  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    TextDirection direction = TextDirection.ltr,
    double width = 390,
  }) {
    chosen.value = 'a';
    return pumpKit(
      tester,
      Center(
        child: SizedBox(
          width: width,
          child: ValueListenableBuilder(
            valueListenable: chosen,
            builder: (context, tab, _) => NfTabs(
              id: 'panel',
              tabs: _tabs,
              selected: tab,
              onSelected: (tab) => chosen.value = tab,
              style: NfTabsStyle.lined,
              scrolls: true,
              tightens: true,
            ),
          ),
        ),
      ),
      preset: preset,
      direction: direction,
    );
  }

  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets('${preset.name}: the chosen one is bright over a line, and '
        'none lies on a capsule', (tester) async {
      await pump(tester, preset: preset);
      final device = preset.device;
      for (final (tab, label, line, color, weight) in [
        ('a', 'Sources', _text1, _text1, FontWeight.w600),
        ('b', 'Audio', null, _text2, FontWeight.w500),
        ('c', 'Subtitles', null, _text2, FontWeight.w500),
      ]) {
        expect(_lineOf(tester, tab), line, reason: tab);
        final style = _styleOf(tester, label);
        expect((style.color, style.fontWeight), (color, weight), reason: tab);
        expect(surfaceColor(tester, _stop(tab)), isNull, reason: tab);
        expect(
          tester.getSize(_stop(tab)).height,
          // A finger's has a little more round it.
          device == DeviceClass.tv ? NfLinedTabs.heightOn(device) : 48,
          reason: tab,
        );
      }
      expect(
        tester.getTopLeft(find.text('Audio')).dx -
            tester.getTopLeft(_stop('b')).dx,
        moreOrLessEquals(NfLinedTabs.reachOn(device), epsilon: 1),
      );
    });
  }

  testWidgets("a TV's focus is white, and the line isn't drawn on it", (
    tester,
  ) async {
    await pump(tester, preset: FormFactorPreset.tv);
    stopNode('panel.a')!.requestFocus();
    await tester.pumpAndSettle();
    expect(_lineOf(tester, 'a'), isNull);
    expect(_styleOf(tester, 'Sources').color, const Color(0xFF000000));
  });

  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    for (final direction in TextDirection.values) {
      testWidgets('${preset.name}, ${direction.name}: they stand closer where '
          'that lets all of them be seen, and the first word stays', (
        tester,
      ) async {
        final isLtr = direction == TextDirection.ltr;
        double startOf(String label) {
          final word = tester.getRect(find.text(label));
          final box = tester.getRect(find.byType(NfTabs));
          return isLtr ? word.left - box.left : box.right - word.right;
        }

        await pump(tester, preset: preset, direction: direction);
        final first = startOf('Sources');
        final last = tester.getRect(_stop('c'));
        final box = tester.getRect(find.byType(NfTabs));
        final needed = isLtr ? last.right - box.left : box.right - last.left;

        await pump(
          tester,
          preset: preset,
          direction: direction,
          width: needed - 10,
        );
        expect(startOf('Sources'), moreOrLessEquals(first, epsilon: .5));
        for (final tab in ['a', 'b', 'c']) {
          final all = tester.getRect(find.byType(NfTabs)).inflate(.01);
          final one = tester.getRect(_stop(tab));
          expect(all.contains(one.topLeft), isTrue, reason: tab);
          expect(all.contains(one.bottomRight), isTrue, reason: tab);
        }
      });
    }
  }

  group('Tabs that go on past their box', () {
    const ground = Color(0xFF101010);
    late List<NfTab> tabs;
    setUp(() => tabs = _tabs);
    const reach = 10.0;

    Future<void> pumpFading(
      WidgetTester tester, {
      double width = 260,
      double text = 2,
      TextScaler? scaler,
      TextDirection direction = TextDirection.ltr,
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
    }) {
      chosen.value = 'a';
      return pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: width,
            child: ValueListenableBuilder(
              valueListenable: chosen,
              builder: (context, tab, _) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: scaler ?? TextScaler.linear(text)),
                child: NfTabs(
                  id: 'panel',
                  tabs: tabs,
                  selected: tab,
                  onSelected: (tab) => chosen.value = tab,
                  style: NfTabsStyle.lined,
                  scrolls: true,
                  tightens: true,
                  fadesInto: ground,
                ),
              ),
            ),
          ),
        ),
        preset: preset,
        direction: direction,
      );
    }

    /// Where the ground is painted over the row, in the window, from the left.
    List<Rect> fades(WidgetTester tester) {
      final box = tester.getRect(find.byType(NfTabs));
      final painter = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(NfTabs),
              matching: find.byType(CustomPaint),
            ),
          )
          .first
          .foregroundPainter!;
      final canvas = TestRecordingCanvas();
      painter.paint(canvas, box.size);
      return [
        for (final RecordedInvocation(:invocation) in canvas.invocations)
          if (invocation.memberName == #drawRect)
            (invocation.positionalArguments.first as Rect).shift(box.topLeft),
      ]..sort((a, b) => a.left.compareTo(b.left));
    }

    void expectWhole(WidgetTester tester, String label) {
      final word = tester.getRect(find.text(label));
      final box = tester.getRect(find.byType(NfTabs));
      expect(word.left, greaterThanOrEqualTo(box.left - .01), reason: label);
      expect(word.right, lessThanOrEqualTo(box.right + .01), reason: label);
      for (final fade in fades(tester)) {
        expect(fade.overlaps(word.deflate(.01)), isFalse, reason: label);
      }
    }

    for (final (preset, width) in [
      (FormFactorPreset.phonePortrait, 260.0),
      (FormFactorPreset.phonePortrait, 200.0),
      (FormFactorPreset.tv, 200.0),
    ]) {
      for (final direction in TextDirection.values) {
        testWidgets('fade out there, and the chosen one stands whole '
            '(${preset.name}, $width, ${direction.name})', (tester) async {
          await pumpFading(
            tester,
            preset: preset,
            width: width,
            direction: direction,
          );
          final box = tester.getRect(find.byType(NfTabs));
          final isLtr = direction == TextDirection.ltr;
          bool isAtStart(Rect fade) =>
              isLtr ? fade.left == box.left : fade.right == box.right;
          bool isAtEnd(Rect fade) =>
              isLtr ? fade.right == box.right : fade.left == box.left;

          expect(fades(tester).single, predicate(isAtEnd));
          expectWhole(tester, 'Sources');

          chosen.value = 'b';
          await tester.pumpAndSettle();
          expect(fades(tester), hasLength(2));
          expectWhole(tester, 'Audio');

          chosen.value = 'c';
          await tester.pumpAndSettle();
          expect(fades(tester).single, predicate(isAtStart));
          expectWhole(tester, 'Subtitles');
        });
      }
    }

    for (final (name, scaler) in const [
      ('twice the size', TextScaler.linear(2)),
      ('larger the smaller it is', _UnevenScaler()),
    ]) {
      testWidgets('are all smaller for one that would fill it, down to where '
          'the next one is seen ($name)', (tester) async {
        tabs = const [
          NfTab(id: 'a', label: 'Before'),
          NfTab(id: 'b', label: 'A very long word'),
          NfTab(id: 'c', label: 'Behind'),
        ];
        await pumpFading(tester, width: 276, scaler: scaler);
        chosen.value = 'b';
        await tester.pumpAndSettle();
        expectWhole(tester, 'A very long word');
        final box = tester.getRect(find.byType(NfTabs));
        final word = tester.getRect(find.text('A very long word'));
        expect(
          tester.getRect(find.text('Before')).right - box.left,
          moreOrLessEquals(24, epsilon: 6),
        );
        expect(
          box.right - tester.getRect(find.text('Behind')).left,
          moreOrLessEquals(24, epsilon: 6),
        );
        // No smaller than it takes, and all alike.
        expect(word.width, greaterThan(180));
        final sizes = {
          for (final NfTab(:label) in tabs)
            tester.widget<Text>(find.text(label)).style!.fontSize,
        };
        expect(sizes.single, inExclusiveRange(7.5, 15));
      });
    }

    testWidgets('have nothing over them where all of them fit', (tester) async {
      await pumpFading(tester, width: 390, text: 1);
      expect(fades(tester), isEmpty);
    });

    testWidgets('are pressed where they fade, too', (tester) async {
      await pumpFading(tester);
      await tester.tapAt(fades(tester).single.center);
      await tester.pumpAndSettle();
      expect(chosen.value, isNot('a'));
    });

    testWidgets('bring the one that a keyboard comes to clear of it', (
      tester,
    ) async {
      await pumpFading(tester, preset: FormFactorPreset.desktop, width: 200);
      stopNode('panel.a')!.requestFocus();
      await tester.pumpAndSettle();
      for (final (key, label) in [('R', 'Audio'), ('R', 'Subtitles')]) {
        await press(tester, key);
        await tester.pumpAndSettle();
        expect(chosen.value, 'a', reason: 'focus alone chooses none');
        final word = tester.getRect(find.text(label));
        final box = tester.getRect(find.byType(NfTabs));
        expect(word.left, greaterThanOrEqualTo(box.left - .01), reason: label);
        expect(word.right, lessThanOrEqualTo(box.right + .01), reason: label);
      }
    });

    test('are covered whole as soon as a letter is cut, and not at all at the '
        'end of the row', () {
      ({double wide, double cover}) fade(
        double hidden, {
        double chosen = 60,
        double room = 300,
        DeviceClass device = DeviceClass.phone,
      }) => NfLinedTabs.fadeIn(
        room,
        device: device,
        hidden: hidden,
        chosen: chosen,
        reach: reach,
      );
      expect(fade(0).cover, 0);
      expect(fade(5).cover, .5);
      expect(fade(10), (wide: 40.0, cover: 1.0));
      expect(fade(500), (wide: 40.0, cover: 1.0));
      // As little as leaves the chosen one's word alone.
      expect(fade(500, chosen: 260).wide, 20);
      expect(fade(500, chosen: 320).wide, 0);
      expect(fade(500, device: DeviceClass.tv).wide, tvPx(72));
      // The list bounces past its end.
      expect(fade(-20).cover, 0);
    });
  });

  group('How the words are set in their room', () {
    ({double size, double reach}) setIn(
      double room,
      List<double> words, {
      double leastWide = 0,
      double least = 15,
    }) => NfLinedTabs.setIn(
      room,
      device: DeviceClass.phone,
      size: 15,
      least: least,
      wordsAt: (size) => [for (final word in words) word * size / 15],
      leastWide: leastWide,
    );

    double reach(
      double room, {
      List<double> words = const [50, 40, 60],
      double leastWide = 0,
    }) => setIn(room, words, leastWide: leastWide).reach;

    test('they lie as far from the ends of their tabs as usual where there is '
        'room', () {
      expect(reach(500), 10);
      // 150 of words, and 10 on both sides of each.
      expect(reach(210), 10);
    });

    test('they lie closer where that is enough, half a dp at a time', () {
      expect(reach(209), 9.5);
      expect(reach(185), 5);
    });

    test('they lie as usual again where they have to scroll all the same', () {
      expect(reach(184), 10);
    });

    test('they lie closer there too where the room would end between two words, '
        'or just within one', () {
      const words = [50.0, 40.0, 60.0, 80.0];
      // The word of 80 stands 220 from the start, and would show 20 of itself.
      expect(reach(244, words: words), 10);
      expect(reach(240, words: words), 9);
      expect(reach(214, words: words), 5);
      // Closer ones wouldn't bring it in.
      expect(reach(213, words: words), 10);
    });

    test('they lie closer round one that takes most of the room, so that the '
        'next one is seen beside it', () {
      const words = [100.0, 200.0, 100.0];
      expect(reach(288, words: words), 10);
      expect(reach(280, words: words), 8);
      expect(reach(268, words: words), 5);
    });

    test('all are smaller where even that hides the next one', () {
      const words = [100.0, 200.0, 100.0];
      expect(setIn(268, words, least: 7.5), (size: 15.0, reach: 5.0));
      // Room for a word of 190, and of 100.
      expect(setIn(258, words, least: 7.5), (size: 14.0, reach: 5.5));
      expect(setIn(168, words, least: 7.5), (size: 7.5, reach: 5.0));
      // No smaller than at 100 %, where the text isn't large at all.
      expect(setIn(100, words, least: 7.5).size, 7.5);
      expect(setIn(100, words).size, 15);
      // Those that fit all are as large as they are.
      expect(setIn(440, words, least: 7.5).size, 15);
      expect(setIn(270, const [250], least: 7.5).size, 15);
    });

    test('each tab counts as wide as it is at the least', () {
      // The word of 40 has a tab of 60 also with 5 on its sides.
      expect(reach(185, leastWide: 60), 10);
      expect(reach(195, leastWide: 60), 5);
    });
  });
}

/// A device's own scaler makes small text larger by more than large text.
class _UnevenScaler extends TextScaler {
  const _UnevenScaler();

  @override
  double scale(double fontSize) => 15 + fontSize;

  @override
  double get textScaleFactor => 2;
}
