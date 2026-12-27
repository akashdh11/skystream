import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

const String _line = 'Press OK to type';
const String _example = 'https://example.com';

/// An entry that keeps what it was asked with and answers [answer].
class _Asked implements TvTextEntry {
  _Asked(this.answer);

  final String? answer;
  final hints = <String?>[];

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async {
    hints.add(hint);
    return answer;
  }
}

/// [field] with a stop below it, as `field` and `below`.
Future<void> _pump(
  WidgetTester tester,
  Widget field, {
  FormFactorPreset preset = FormFactorPreset.tv,
  TextDirection direction = TextDirection.ltr,
  String? line = _line,
  double width = 260,
}) => pumpKit(
  tester,
  Center(
    child: SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [field, const SizedBox(height: 12), const TestStop('below')],
      ),
    ),
  ),
  preset: preset,
  direction: direction,
  around: line == null
      ? null
      : (navigator) => TvFieldPrompt(text: line, child: navigator),
);

NfTextField _field({
  TextEditingController? controller,
  String? label = 'Address',
  String? hint,
  bool search = false,
  bool enabled = true,
  bool tvDirectEdit = false,
  TextInputType? keyboardType,
  TvTextEntry? entry,
}) => NfTextField(
  controller: controller ?? TextEditingController(),
  label: label,
  hint: hint,
  search: search,
  enabled: enabled,
  tvDirectEdit: tvDirectEdit,
  keyboardType: keyboardType,
  tvTextEntry: entry,
  autofocus: true,
  stopId: 'field',
);

/// Whether [text] can be seen: Flutter keeps a hint that is over in the tree, faded.
Matcher _shown(WidgetTester tester) => predicate<Finder>((finder) {
  if (finder.evaluate().isEmpty) return false;
  final fades = tester.widgetList<AnimatedOpacity>(
    find.ancestor(of: finder, matching: find.byType(AnimatedOpacity)),
  );
  return fades.every((fade) => fade.opacity == 1);
}, 'is shown');

void main() {
  testWidgets('a TV\'s empty field says that it waits for OK, while it has the '
      'focus', (tester) async {
    await _pump(tester, _field());
    expectFocus('field');
    expect(find.text(_line), _shown(tester));
    final drawn = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(_line), matching: find.byType(RichText)),
    );
    expect(drawn.text.style!.color, const Color(0xFF5C5C5C));
    expect(drawn.maxLines, 1);

    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('below');
    expect(find.text(_line), findsNothing);
  });

  testWidgets('an example of the form\'s own makes way for it, and is the '
      'keyboard\'s as before', (tester) async {
    final entry = _Asked(null);
    await _pump(tester, _field(hint: _example, entry: entry));
    expect(find.text(_line), _shown(tester));
    expect(find.text(_example), findsNothing);

    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(entry.hints, [_example]);

    await press(tester, 'D');
    await tester.pumpAndSettle();
    expect(find.text(_example), _shown(tester));
    expect(find.text(_line), findsNothing);
  });

  testWidgets('so does the hint of a field without a label', (tester) async {
    await _pump(tester, _field(label: null, hint: _example));
    expect(find.text(_line), _shown(tester));
    expect(find.text(_example), findsNothing);
  });

  testWidgets('a search field keeps its own words', (tester) async {
    await _pump(tester, _field(label: null, hint: 'Search', search: true));
    expectFocus('field');
    expect(find.text('Search'), _shown(tester));
    expect(find.text(_line), findsNothing);
  });

  testWidgets('a search field without any gets the line', (tester) async {
    await _pump(tester, _field(search: true));
    expect(find.text(_line), _shown(tester));
  });

  testWidgets('it goes with the first letter and comes back with the last', (
    tester,
  ) async {
    final text = TextEditingController(text: 'a');
    addTearDown(text.dispose);
    await _pump(tester, _field(controller: text));
    expectFocus('field');
    expect(find.text(_line), findsNothing);
    text.clear();
    await tester.pumpAndSettle();
    expect(find.text(_line), _shown(tester));
    text.text = 'b';
    await tester.pumpAndSettle();
    expect(find.text(_line), isNot(_shown(tester)));
  });

  for (final (name, field) in [
    ('typed in in place', _field(hint: _example, tvDirectEdit: true)),
    ('that can\'t be used', _field(hint: _example, enabled: false)),
  ]) {
    testWidgets('a TV\'s field $name says nothing of it', (tester) async {
      await _pump(tester, field);
      expect(find.text(_line), findsNothing);
      expect(find.text(_example), _shown(tester));
    });
  }

  testWidgets('a field that is switched off under the focus stops saying it', (
    tester,
  ) async {
    final on = ValueNotifier(true);
    final text = TextEditingController();
    addTearDown(on.dispose);
    addTearDown(text.dispose);
    await _pump(
      tester,
      ValueListenableBuilder(
        valueListenable: on,
        builder: (context, enabled, _) =>
            _field(controller: text, enabled: enabled),
      ),
    );
    expect(find.text(_line), _shown(tester));
    on.value = false;
    await tester.pumpAndSettle();
    expect(find.text(_line), findsNothing);
  });

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
  ]) {
    testWidgets('nothing changes off a TV: ${preset.name}', (tester) async {
      await _pump(tester, _field(hint: _example), preset: preset);
      expectFocus('field');
      expect(find.text(_line), findsNothing);
      expect(find.text(_example), _shown(tester));
    });
  }

  testWidgets('without the app\'s words the field is as it was', (
    tester,
  ) async {
    await _pump(tester, _field(hint: _example), line: null);
    expectFocus('field');
    expect(find.text(_example), _shown(tester));
  });

  testWidgets('another language takes its place at once', (tester) async {
    final line = ValueNotifier(_line);
    addTearDown(line.dispose);
    await pumpKit(
      tester,
      Center(child: SizedBox(width: 260, child: _field())),
      preset: FormFactorPreset.tv,
      around: (navigator) => ValueListenableBuilder(
        valueListenable: line,
        child: navigator,
        builder: (context, text, child) =>
            TvFieldPrompt(text: text, child: child!),
      ),
    );
    expect(find.text(_line), _shown(tester));
    line.value = 'Zum Eingeben OK drücken';
    await tester.pumpAndSettle();
    expect(find.text('Zum Eingeben OK drücken'), _shown(tester));
  });

  // Its name, its example, its error: each as it was without the line.
  for (final (name, make) in <(String, NfTextField Function())>[
    ('with a label', _field.call),
    ('with a label and an example', () => _field(hint: _example)),
    ('with an example alone', () => _field(label: null, hint: _example)),
    ('with neither', () => _field(label: null)),
  ]) {
    testWidgets('a screen reader hears nothing new of a field $name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      Future<String> heard({String? line}) async {
        await _pump(tester, make(), line: line);
        await tester.pumpAndSettle();
        final said = <String>[];
        void visit(SemanticsNode node) {
          final data = node.getSemanticsData();
          said.add('${data.label}|${data.hint}|${data.value}|${data.actions}');
          node.visitChildren((child) {
            visit(child);
            return true;
          });
        }

        visit(tester.getSemantics(find.byType(EditableText)));
        return said.join('\n');
      }

      final before = await heard();
      final after = await heard(line: _line);
      expect(find.text(_line), _shown(tester));
      expect(after, before);
      expect(after, isNot(contains(_line)));
      handle.dispose();
    });
  }

  // An address is laid out from left to right in every language; the line is a
  // sentence of the page's.
  testWidgets(
    'from right to left the line begins at the right, in a field for an '
    'address too',
    (tester) async {
      await _pump(
        tester,
        _field(hint: _example, keyboardType: TextInputType.url),
        direction: TextDirection.rtl,
      );
      final drawn = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(_line), matching: find.byType(RichText)),
      );
      expect(drawn.textDirection, TextDirection.rtl);
      final first = drawn.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: _line.length),
      );
      final end = drawn.localToGlobal(Offset(first.single.right, 0)).dx;
      final field = tester.getRect(find.byType(NfTextField));
      expect(end, moreOrLessEquals(field.right - 14, epsilon: 1));
    },
  );

  testWidgets('the box keeps its size and the line its one row', (
    tester,
  ) async {
    await _pump(tester, _field(), line: null, width: 120);
    final before = tester.getSize(find.byType(NfTextField));
    await _pump(tester, _field(), line: '$_line, and again $_line', width: 120);
    expect(tester.getSize(find.byType(NfTextField)), before);
    expect(tester.takeException(), isNull);
  });
}
