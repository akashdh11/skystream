import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

const String _short = 'Search films';
const String _long = 'Search films, series, anime and channels from everybody';

/// A field with a label over one without. The first has Flutter draw its hint,
/// the second draws it itself, because it is the field's name too.
Widget _page(String hint, TextInputType? keyboard) => Center(
  child: SizedBox(
    width: 260,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final label in ['Name', null])
          NfTextField(
            controller: TextEditingController(),
            label: label,
            hint: hint,
            keyboardType: keyboard,
            stopId: '$label',
          ),
      ],
    ),
  ),
);

/// All that can be seen of the [index]th hint: its letters' style, how it is laid
/// out, and where it stands in its field.
Map<String, Object?> _looks(WidgetTester tester, String hint, int index) {
  final drawn = tester.renderObject<RenderParagraph>(
    find.descendant(
      of: find.text(hint).at(index),
      matching: find.byType(RichText),
    ),
  );
  final style = drawn.text.style!;
  final field = tester.getTopLeft(find.byType(EditableText).at(index));
  return {
    'family': style.fontFamily,
    'size': style.fontSize,
    'weight': style.fontWeight,
    'axes': '${style.fontVariations}',
    'spacing': style.letterSpacing ?? 0,
    'words': style.wordSpacing ?? 0,
    'height': style.height,
    'leading': style.leadingDistribution,
    'baseline': style.textBaseline ?? TextBaseline.alphabetic,
    'color': style.color,
    'line': style.decoration ?? TextDecoration.none,
    'align': drawn.textAlign,
    'direction': drawn.textDirection,
    'overflow': drawn.overflow,
    'lines': drawn.maxLines,
    'scale': drawn.textScaler.scale(10),
    'box': drawn.size,
    'place': drawn.localToGlobal(Offset.zero) - field,
  };
}

/// Plan 7C: a hint that is the field's name looks like any other hint.
void main() {
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final (hint, keyboard, direction) in [
      (_short, null, TextDirection.ltr),
      (_long, null, TextDirection.ltr),
      (_short, null, TextDirection.rtl),
      (_short, TextInputType.url, TextDirection.rtl),
    ]) {
      testWidgets('${preset.name}, ${direction.name}, "$hint"'
          '${keyboard == null ? '' : ', an address'}: a field without a label '
          'draws its hint as one with a label does', (tester) async {
        await pumpKit(
          tester,
          _page(hint, keyboard),
          direction: direction,
          preset: preset,
        );
        final other = _looks(tester, hint, 0);
        expect(_looks(tester, hint, 1), other);
        expect(other['lines'], 1);
      });
    }
  }
}
