import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show nodesWhere, withSemantics;
import '../../support/probes.dart';

const String _short = 'Takes effect the next time the app starts.';
const String _long =
    'Turning this off stops the app from asking for a new version when it '
    'starts. Donaudampfschifffahrtselektrizitätenhauptbetriebswerkbauunterbeamtengesellschaft '
    'can still be asked by hand.';

/// A page's list with [note] in it.
Widget _page(Widget note) => Align(
  alignment: Alignment.topCenter,
  child: SizedBox(
    width: 358,
    child: ListView(padding: EdgeInsets.zero, children: [note]),
  ),
);

final Finder _note = find.byType(NfInfoNote);
final Finder _glyph = find.descendant(of: _note, matching: find.byType(Icon));

/// The note under a group of settings (plan 6A §4; KC-SETTINGS).
void main() {
  for (final (preset, spec) in const [
    (
      FormFactorPreset.phonePortrait,
      (
        radius: 12.0,
        line: 1.0,
        top: 12.0,
        side: 16.0,
        gap: 12.0,
        glyph: 20.0,
        text: 13.0,
      ),
    ),
    (
      FormFactorPreset.tabletLandscape,
      (
        radius: 12.0,
        line: 1.0,
        top: 12.0,
        side: 16.0,
        gap: 12.0,
        glyph: 20.0,
        text: 14.0,
      ),
    ),
    (
      FormFactorPreset.desktop,
      (
        radius: 12.0,
        line: 1.0,
        top: 12.0,
        side: 16.0,
        gap: 12.0,
        glyph: 20.0,
        text: 14.0,
      ),
    ),
    (
      FormFactorPreset.tv,
      (
        radius: 9.0,
        line: .75,
        top: 10.0,
        side: 14.0,
        gap: 8.0,
        glyph: 15.0,
        text: 11.0,
      ),
    ),
  ]) {
    testWidgets('${preset.name}: its card, its glyph and its text', (
      tester,
    ) async {
      await pumpKit(tester, _page(const NfInfoNote(_long)), preset: preset);
      final box = tester.getRect(_note);
      expect(box.width, 358);
      expectColor(surfaceColor(tester, _note)!, 0xFF141414);
      final border = surfaceBorder(tester, _note)! as Border;
      expect(border.isUniform, isTrue);
      expectColor(border.top.color, 0x14FFFFFF);
      expect(border.top.width, spec.line);
      expect(
        (tester
                    .widget<DecoratedBox>(
                      find.descendant(
                        of: _note,
                        matching: find.byKey(const ValueKey('nf.surface')),
                      ),
                    )
                    .decoration
                as BoxDecoration)
            .borderRadius,
        BorderRadius.circular(spec.radius),
      );

      expect(tester.widget<Icon>(_glyph).icon, NfIcons.info);
      expectColor(tester.widget<Icon>(_glyph).color!, 0xFFABABAB);
      final glyph = tester.getRect(_glyph);
      expect(glyph.size, Size.square(spec.glyph));
      expect(glyph.left, box.left + spec.line + spec.side);

      final text = tester.getRect(find.text(_long));
      final style = tester.widget<Text>(find.text(_long)).style!;
      expect(style.fontSize, spec.text);
      expect(style.fontWeight, FontWeight.w400);
      expect(style.height, 1.45);
      expectColor(style.color!, 0xFFABABAB);
      expect(text.left, glyph.right + spec.gap);
      expect(text.top, greaterThanOrEqualTo(box.top + spec.line + spec.top));
      expect(text.right, lessThanOrEqualTo(box.right - spec.line - spec.side));
      expect(
        box.bottom - text.bottom,
        moreOrLessEquals(spec.line + spec.top, epsilon: .01),
      );
    });
  }

  testWidgets(
    'its glyph stands at the middle of its first line, at every text size and however many lines there are',
    (tester) async {
      for (final (preset, scale) in const [
        (FormFactorPreset.phonePortrait, 1.0),
        (FormFactorPreset.phonePortrait, 1.5),
        (FormFactorPreset.phonePortrait, 2.0),
        (FormFactorPreset.desktop, 1.0),
        (FormFactorPreset.desktop, 2.0),
        (FormFactorPreset.tv, 1.0),
      ]) {
        for (final said in [_short, _long]) {
          await pumpKit(
            tester,
            _page(NfInfoNote(said)),
            preset: preset,
            textScale: scale,
          );
          final text = tester.renderObject<RenderParagraph>(find.text(said));
          final first = text
              .getBoxesForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 1),
              )
              .single
              .toRect()
              .shift(text.localToGlobal(Offset.zero));
          expect(
            tester.getCenter(_glyph).dy,
            moreOrLessEquals(first.center.dy, epsilon: 1),
            reason: '${preset.name} at $scale, "${said.substring(0, 12)}"',
          );
        }
      }
    },
  );

  testWidgets('heightIn is its height with bold text too', (tester) async {
    for (final (preset, scale) in const [
      (FormFactorPreset.phonePortrait, 1.0),
      (FormFactorPreset.phonePortrait, 1.3),
      (FormFactorPreset.phonePortrait, 2.0),
      (FormFactorPreset.tabletPortrait, 1.0),
      (FormFactorPreset.desktop, 1.0),
      (FormFactorPreset.desktop, 2.0),
      (FormFactorPreset.tv, 1.0),
    ]) {
      for (final said in const [_short, _long]) {
        for (final bold in const [false, true]) {
          late double told;
          await pumpKit(
            tester,
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(boldText: bold),
                child: Builder(
                  builder: (context) {
                    told = NfInfoNote(said).heightIn(context, 358);
                    return _page(NfInfoNote(said));
                  },
                ),
              ),
            ),
            preset: preset,
            textScale: scale,
          );
          expect(
            told,
            moreOrLessEquals(tester.getSize(_note).height, epsilon: .01),
            reason:
                '${preset.name} at $scale, bold $bold, '
                '"${said.substring(0, 12)}"',
          );
        }
      }
    }
  });

  testWidgets('the page may give it another glyph', (tester) async {
    await pumpKit(tester, _page(const NfInfoNote(_short, icon: NfIcons.alert)));
    expect(tester.widget<Icon>(_glyph).icon, NfIcons.alert);
  });

  testWidgets('it is read as its text, once, and is no button and no stop', (
    tester,
  ) async {
    await withSemantics(tester, () async {
      await pumpKit(
        tester,
        _page(const NfInfoNote(_short)),
        preset: FormFactorPreset.tv,
      );
      expect(
        tester.getSemantics(find.text(_short)),
        isSemantics(
          label: _short,
          isButton: false,
          isHeader: false,
          hasTapAction: false,
          isFocusable: false,
        ),
      );
      expect(nodesWhere(tester, (label) => label.contains(_short)), 1);
      await press(tester, 'D');
      expect(focusedStopId(), isNull);

      // By itself, in a parent that is one node and joins the texts in it.
      await pumpKit(
        tester,
        Semantics(
          container: true,
          child: const Column(
            children: [NfInfoNote('One.'), NfInfoNote('Two.')],
          ),
        ),
      );
      expect(nodesWhere(tester, (label) => label == 'One.'), 1);
      expect(nodesWhere(tester, (label) => label == 'Two.'), 1);
    });
  });

  testWidgets(
    'at 200 % text it wraps and is never cut, and in right-to-left it is mirrored',
    (tester) async {
      for (final direction in TextDirection.values) {
        await pumpKit(
          tester,
          _page(const NfInfoNote(_long)),
          direction: direction,
          textScale: 2,
        );
        final box = tester.getRect(_note);
        final glyph = tester.getRect(_glyph);
        final text = tester.getRect(find.text(_long));
        expect(
          tester.renderObject<RenderParagraph>(find.text(_long)).maxLines,
          isNull,
        );
        expect(text.expandToInclude(box), box);
        if (direction == TextDirection.ltr) {
          expect(glyph.left, box.left + 17);
          expect(text.left, glyph.right + 12);
        } else {
          expect(glyph.right, box.right - 17);
          expect(text.right, glyph.left - 12);
        }
      }
    },
  );

  testWidgets('says beforehand how high it is, in one line and in many', (
    tester,
  ) async {
    for (final preset in FormFactorPreset.values) {
      for (final textScale in [1.0, 1.3, 2.0]) {
        for (final text in ['Short.', _short, _long]) {
          await pumpKit(
            tester,
            _page(NfInfoNote(text)),
            preset: preset,
            textScale: textScale,
          );
          expect(
            NfInfoNote(text).heightIn(tester.element(_note), 358),
            tester.getSize(_note).height,
            reason: '${preset.name}, text x $textScale: $text',
          );
        }
      }
    }
  });
}
