import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/probes.dart';

// Plan 3T, Task 3T-2 (Ruling 3T-3): the kit's in-page letter grid, which
// writes a text controller key by key and moves focus by its keys' geometry.

/// The grid's id in the tests: each key's stop is `g.<key>`.
const String _id = 'g';

/// The grid's labels in the tests. The kit takes no app string, so a caller
/// names the action keys.
const NfLetterGridLabels _labels = NfLetterGridLabels(
  space: 'Space',
  backspace: 'Backspace',
  clear: 'Clear',
  keyboard: 'Keyboard',
  submit: 'Search',
);

/// The letters and the digits, in the order their keys are built.
const String _characters = 'abcdefghijklmnopqrstuvwxyz1234567890';

/// The action row's keys, by their stops' last parts, left to right. Search,
/// `submit`, has the row under it to itself.
const List<String> _actions = ['space', 'backspace', 'clear', 'keyboard'];

/// The stop of the grid's key [key].
Finder _key(String key) => findStop('$_id.$key');

/// The box that paints [key]'s fill, as it is drawn: scaled with the key.
Finder _surfaceOf(String key) => find.descendant(
  of: _key(key),
  matching: find.byKey(const ValueKey<String>('nf.surface')),
);

/// The colour of the letter or digit that [key] draws.
Color? _letterColor(WidgetTester tester, String key) => tester
    .widget<Text>(find.descendant(of: _key(key), matching: find.text(key)))
    .style
    ?.color;

/// The colour of the word [word] that the action key [key] draws.
Color? _wordColor(WidgetTester tester, String key, String word) => tester
    .widget<Text>(find.descendant(of: _key(key), matching: find.text(word)))
    .style
    ?.color;

/// The colour of the glyph [glyph] that the action key [key] draws.
Color? _glyphColor(WidgetTester tester, String key, IconData glyph) => tester
    .widget<Icon>(find.descendant(of: _key(key), matching: find.byIcon(glyph)))
    .color;

/// Pumps a grid with the id `g` in the middle of a page laid out like
/// [preset], in [direction], its controller holding [value], and returns the
/// controller, which the test disposes.
///
/// What the grid tells goes into [told], in order: `changed <text>` for
/// `onChanged`, `submit <text>` for `onSubmit`, and `keyboard` for
/// `onKeyboard`, which it is given unless [keyboard] is false. [around] wraps
/// the grid where it sits, as a screen's group would. [labels] name its action
/// keys.
Future<TextEditingController> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.tv,
  TextDirection direction = TextDirection.ltr,
  bool reduceMotion = false,
  TextEditingValue value = TextEditingValue.empty,
  List<String>? told,
  bool keyboard = true,
  bool Function(TraversalDirection direction)? onEdge,
  Widget Function(Widget grid)? around,
  NfLetterGridLabels labels = _labels,
  double textScale = 1,
}) async {
  final controller = TextEditingController.fromValue(value);
  addTearDown(controller.dispose);
  final Widget grid = Center(
    child: NfLetterGrid(
      id: _id,
      controller: controller,
      labels: labels,
      onSubmit: (text) => told?.add('submit $text'),
      onChanged: (text) => told?.add('changed $text'),
      onKeyboard: keyboard ? () => told?.add('keyboard') : null,
      onEdge: onEdge,
    ),
  );
  await pumpKit(
    tester,
    around?.call(grid) ?? grid,
    preset: preset,
    direction: direction,
    reduceMotion: reduceMotion,
    textScale: textScale,
  );
  return controller;
}

/// Puts focus on the grid's key [key], as a request does, and draws the frame
/// it lands in. A request asks for no frame itself, so the change is applied
/// first: the key's own rebuild then asks for the frame.
Future<void> _focus(WidgetTester tester, String key) async {
  stopNode('$_id.$key')!.requestFocus();
  FocusManager.instance.applyFocusChangesIfNeeded();
  await tester.pump();
}

/// OK going down alone, as a remote sends Select, and the frame after it.
Future<void> _okDown(WidgetTester tester) async {
  await tester.sendKeyDownEvent(
    LogicalKeyboardKey.select,
    platform: 'android',
    physicalKey: PhysicalKeyboardKey.enter,
  );
  await tester.pump();
}

/// OK held to a repeat, then coming up, each with the frame after it.
Future<void> _okRepeatAndUp(WidgetTester tester) async {
  await tester.sendKeyRepeatEvent(
    LogicalKeyboardKey.select,
    platform: 'android',
    physicalKey: PhysicalKeyboardKey.enter,
  );
  await tester.pump();
  await tester.sendKeyUpEvent(
    LogicalKeyboardKey.select,
    platform: 'android',
    physicalKey: PhysicalKeyboardKey.enter,
  );
  await tester.pump();
}

/// The stop above the grid in the edge case, where an `onEdge` that answers
/// true puts focus.
const String _outside = 'outside';

/// Focuses the stop [_outside] through the focus engine, as a screen's
/// `onEdge` moves focus out of the grid, and says whether it did.
bool _focusOutside(WidgetTester tester) {
  final context = tester.element(findStop(_outside));
  return FocusEngine.of(context)
      .focusStop(FocusMemory.routeKeyOf(context), _outside);
}

/// A text with the caret collapsed at [caret].
TextEditingValue _text(String text, {required int caret}) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: caret),
);

/// The caret at the end of [text].
TextSelection _atEnd(String text) =>
    TextSelection.collapsed(offset: text.length);

const int _text1 = 0xFFF5F5F5;
const int _black = 0xFF000000;
const int _surface4 = 0xFF232323;

void main() {
  testWidgets(
    'six rows of six keys, a to z, 1 to 9 and 0, then Space over three columns, Backspace, Clear and Keyboard, then Search as wide as the grid, each key a stop <id>.<key>',
    (tester) async {
      expect(NfLetterGrid.letterRows, [
        'abcdef',
        'ghijkl',
        'mnopqr',
        'stuvwx',
        'yz1234',
        '567890',
      ]);
      for (final direction in TextDirection.values) {
        final why = direction.name;
        await _pump(tester, direction: direction);
        // Each key a stop of the grid, in the order the keys are built, and
        // no other stop.
        final stops = [
          for (final stop in tester.widgetList<FocusStop>(
            find.descendant(
              of: find.byType(NfLetterGrid),
              matching: find.byType(FocusStop),
            ),
          ))
            stop.id,
        ];
        expect(stops, [
          for (final key in [..._characters.split(''), ..._actions, 'submit'])
            '$_id.$key',
        ], reason: why);
        // Six rows of six, in reading order, on a pitch of a key and a gap.
        final origin = tester.getTopLeft(find.byType(NfLetterGrid));
        const pitch = 36 + 12;
        for (var i = 0; i < _characters.length; i++) {
          final key = _characters[i];
          expect(
            tester.getTopLeft(_key(key)) - origin,
            Offset((i % 6) * pitch.toDouble(), (i ~/ 6) * pitch.toDouble()),
            reason: '$why: $key',
          );
          expect(
            find.descendant(of: _key(key), matching: find.text(key)),
            findsOneWidget,
            reason: '$why: $key',
          );
        }
        // Then the action row: Space over the first three columns, then one
        // key to a column. Under it Search, alone, over all six. Space draws
        // its word, Search its glyph and its word, the others a glyph alone.
        for (final (key, row, column, width, glyph, word) in const [
          ('space', 6, 0, 3 * 36 + 2 * 12, null, 'Space'),
          ('backspace', 6, 3, 36, NfIcons.backspace, null),
          ('clear', 6, 4, 36, NfIcons.close, null),
          ('keyboard', 6, 5, 36, NfIcons.keyboard, null),
          ('submit', 7, 0, 6 * 36 + 5 * 12, NfIcons.search, 'Search'),
        ]) {
          expect(
            tester.getRect(_key(key)).shift(-origin),
            Rect.fromLTWH(
              column * pitch.toDouble(),
              row * pitch.toDouble(),
              width.toDouble(),
              36,
            ),
            reason: '$why: $key',
          );
          expect(
            [
              for (final icon in tester.widgetList<Icon>(
                find.descendant(of: _key(key), matching: find.byType(Icon)),
              ))
                icon.icon,
            ],
            [?glyph],
            reason: '$why: $key',
          );
          expect(
            [
              for (final text in tester.widgetList<Text>(
                find.descendant(of: _key(key), matching: find.byType(Text)),
              ))
                text.data,
            ],
            [?word],
            reason: '$why: $key',
          );
        }
      }
    },
  );

  testWidgets(
    'on a TV each key is 36 dp square, 12 dp apart, and the grid 276 by 372 dp; elsewhere the keys are 40 dp, 8 dp apart',
    (tester) async {
      for (final (preset, side, gap) in const [
        (FormFactorPreset.tv, 36.0, 12.0),
        (FormFactorPreset.phonePortrait, 40.0, 8.0),
        (FormFactorPreset.tabletLandscape, 40.0, 8.0),
        (FormFactorPreset.desktop, 40.0, 8.0),
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          await _pump(tester, preset: preset, direction: direction);
          expect(
            tester.getSize(find.byType(NfLetterGrid)),
            Size(6 * side + 5 * gap, 8 * side + 7 * gap),
            reason: why,
          );
          if (preset == FormFactorPreset.tv) {
            expect(
              tester.getSize(find.byType(NfLetterGrid)),
              const Size(276, 372),
              reason: why,
            );
          }
          for (final key in [..._characters.split(''), ..._actions.skip(1)]) {
            expect(
              tester.getSize(_key(key)),
              Size.square(side),
              reason: '$why: $key',
            );
          }
          expect(
            [
              for (final key in ['space', 'submit']) tester.getSize(_key(key)),
            ],
            [Size(3 * side + 2 * gap, side), Size(6 * side + 5 * gap, side)],
            reason: why,
          );
          // The gaps across and down, and in the action row.
          for (final (before, after) in const [
            ('a', 'b'),
            ('e', 'f'),
            ('9', '0'),
            ('space', 'backspace'),
            ('clear', 'keyboard'),
          ]) {
            expect(
              tester.getTopLeft(_key(after)).dx -
                  tester.getTopRight(_key(before)).dx,
              gap,
              reason: '$why: $before to $after',
            );
          }
          for (final (above, below) in const [
            ('a', 'g'),
            ('0', 'keyboard'),
            ('5', 'space'),
            ('space', 'submit'),
          ]) {
            expect(
              tester.getTopLeft(_key(below)).dy -
                  tester.getBottomLeft(_key(above)).dy,
              gap,
              reason: '$why: $above to $below',
            );
          }
        }
      }
    },
  );

  testWidgets(
    "in a right-to-left page the keys still lie a to f left to right, and Left and Right are the screen's sides",
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        await _pump(tester, direction: direction);
        for (final row in [...NfLetterGrid.letterRows]) {
          final lefts = [
            for (final key in row.split('')) tester.getTopLeft(_key(key)).dx,
          ];
          expect(lefts, [...lefts]..sort(), reason: '$why: $row');
          expect(lefts.toSet(), hasLength(6), reason: '$why: $row');
        }
        final actions = [
          for (final key in _actions) tester.getTopLeft(_key(key)).dx,
        ];
        expect(actions, [...actions]..sort(), reason: why);
        // The grid's own direction, whatever the page's, so Backspace's glyph,
        // which mirrors right to left, points left in either.
        expect(NfIcons.backspace.matchTextDirection, isTrue);
        final glyph = find.byIcon(NfIcons.backspace);
        expect(
          Directionality.of(tester.element(glyph)),
          TextDirection.ltr,
          reason: why,
        );
        // Right goes right and Left left, as the screen has them.
        await _focus(tester, 'a');
        await press(tester, 'R');
        expectFocus('$_id.b');
        await press(tester, 'R R');
        expectFocus('$_id.d');
        await press(tester, 'L');
        expectFocus('$_id.c');
        await _focus(tester, 'backspace');
        await press(tester, 'R');
        expectFocus('$_id.clear');
        await press(tester, 'L L');
        expectFocus('$_id.space');
      }
    },
  );

  testWidgets(
    'OK on a letter, a digit or Space appends it, puts the caret at the end and tells onChanged once, as it goes down',
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        // Into an empty text.
        var told = <String>[];
        var controller = await _pump(tester, direction: direction, told: told);
        await _focus(tester, 'd');
        await _okDown(tester);
        expect(controller.value.text, 'd', reason: why);
        expect(controller.value.selection, _atEnd('d'), reason: why);
        expect(told, ['changed d'], reason: why);
        await _okRepeatAndUp(tester);
        expect(told, ['changed d'], reason: '$why: once');
        // Into a full one, its caret at the start: each key appends at the
        // end and puts the caret there, as it goes down, and tells once.
        told = <String>[];
        controller = await _pump(
          tester,
          direction: direction,
          told: told,
          value: _text('du', caret: 0),
        );
        for (final (key, text) in const [
          ('n', 'dun'),
          ('4', 'dun4'),
          ('space', 'dun4 '),
          ('0', 'dun4 0'),
        ]) {
          await _focus(tester, key);
          await _okDown(tester);
          expect(controller.text, text, reason: '$why: $key');
          expect(controller.selection, _atEnd(text), reason: '$why: $key');
          expect(told.last, 'changed $text', reason: '$why: $key');
          await _okRepeatAndUp(tester);
          expect(controller.text, text, reason: '$why: $key, once');
        }
        expect(told, [
          'changed dun',
          'changed dun4',
          'changed dun4 ',
          'changed dun4 0',
        ], reason: why);
      }
    },
  );

  testWidgets(
    'Backspace takes the last extended grapheme cluster: a Hindi conjunct '
    'whole, a Kannada conjunct one cluster per virama',
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        for (final (start, steps) in const [
          // A Latin letter is one cluster of one code unit.
          ('dune', ['dun', 'du']),
          // नमस्ते ends in स्ते, four code units: a conjunct and its vowel
          // sign. हिंदी ends in दी, then हिं: a letter, a vowel sign and a
          // nasal mark.
          ('नमस्ते', ['नम', 'न', '']),
          ('हिंदी', ['हिं', '']),
          // ಬೆಂಗಳೂರು ends in ರು, a letter and its vowel sign, then ಳೂ.
          ('ಬೆಂಗಳೂರು', ['ಬೆಂಗಳೂ', 'ಬೆಂಗ']),
          // ಕನ್ನಡ's conjunct ನ್ನ is two clusters, ನ್ and ನ: Unicode's rule
          // (GB9c) joins a Devanagari conjunct, not a Kannada one.
          ('ಕನ್ನಡ', ['ಕನ್ನ', 'ಕನ್', 'ಕ']),
        ]) {
          final told = <String>[];
          final controller = await _pump(
            tester,
            direction: direction,
            told: told,
            value: _text(start, caret: 0),
          );
          await _focus(tester, 'backspace');
          for (final text in steps) {
            await press(tester, 'O');
            expect(controller.text, text, reason: '$why: $start');
            expect(controller.selection, _atEnd(text), reason: '$why: $start');
          }
          expect(told, [
            for (final text in steps) 'changed $text',
          ], reason: '$why: $start');
        }
      }
    },
  );

  testWidgets(
    'Clear empties the text and tells onChanged with an empty string',
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final told = <String>[];
        final controller = await _pump(
          tester,
          direction: direction,
          told: told,
          value: _text('dune', caret: 2),
        );
        await _focus(tester, 'clear');
        await press(tester, 'O');
        expect(controller.value.text, '', reason: why);
        expect(controller.value.selection, _atEnd(''), reason: why);
        expect(told, ['changed '], reason: why);
      }
    },
  );

  testWidgets('Backspace and Clear on an empty text tell nothing', (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      final why = direction.name;
      final told = <String>[];
      final controller = await _pump(tester, direction: direction, told: told);
      var writes = 0;
      controller.addListener(() => writes++);
      for (final key in ['backspace', 'clear', 'backspace']) {
        await _focus(tester, key);
        await press(tester, 'O');
      }
      expect(told, isEmpty, reason: why);
      expect(writes, 0, reason: '$why: nothing written');
      expect(controller.value, TextEditingValue.empty, reason: why);
      // Emptied by a key, it then tells nothing more.
      await _focus(tester, 'a');
      await press(tester, 'O');
      await _focus(tester, 'backspace');
      await press(tester, 'O O');
      await _focus(tester, 'clear');
      await press(tester, 'O');
      expect(told, ['changed a', 'changed '], reason: why);
    }
  });

  testWidgets(
    'Search calls onSubmit with the text as it stands; the grid never trims',
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        for (final text in const ['  dune ', '   ', '', 'स्ते']) {
          final told = <String>[];
          final value = _text(text, caret: 0);
          final controller = await _pump(
            tester,
            direction: direction,
            told: told,
            value: value,
          );
          await _focus(tester, 'submit');
          await press(tester, 'O');
          expect(told, ['submit $text'], reason: '$why: "$text"');
          // It writes nothing, the caret included.
          expect(controller.value, value, reason: '$why: "$text"');
        }
      }
    },
  );

  testWidgets(
    'Keyboard calls onKeyboard; with none it is disabled and no stop',
    (tester) async {
      final semantics = tester.ensureSemantics();
      for (final direction in TextDirection.values) {
        final why = direction.name;
        var told = <String>[];
        var controller = await _pump(
          tester,
          direction: direction,
          told: told,
          value: _text('dune', caret: 1),
        );
        await _focus(tester, 'keyboard');
        await press(tester, 'O');
        expect(told, ['keyboard'], reason: why);
        expect(controller.value, _text('dune', caret: 1), reason: why);
        // With no onKeyboard: dimmed, disabled, and passed over.
        told = <String>[];
        controller = await _pump(
          tester,
          direction: direction,
          told: told,
          keyboard: false,
        );
        expect(stopNode('$_id.keyboard')!.canRequestFocus, isFalse);
        expect(
          tester.getSemantics(_key('keyboard')),
          isSemantics(
            label: 'Keyboard',
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
          ),
          reason: why,
        );
        expectColor(
          surfaceColor(tester, _key('keyboard'))!,
          0x1FF5F5F5,
          reason: why,
        );
        expectColor(
          _glyphColor(tester, 'keyboard', NfIcons.keyboard)!,
          0x61F5F5F5,
          reason: why,
        );
        await _focus(tester, 'clear');
        await press(tester, 'R');
        expectFocus('$_id.clear');
        // Over it the press goes on, to the key under it.
        await _focus(tester, '0');
        await press(tester, 'D');
        expect(focusedStopId(), isNot('$_id.keyboard'), reason: why);
        await _focus(tester, 'submit');
        await press(tester, 'U');
        expectFocus('$_id.backspace');
        expect(told, isEmpty, reason: why);
      }
      semantics.dispose();
    },
  );

  testWidgets(
    'inside the grid the band and beam rules move: Down from 5, 6 or 7 lands on Space, Up from Space on 6, Right from Space on Backspace, Down from the action row on Search, Up from Search on Backspace',
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        await _pump(tester, direction: direction);
        for (final (from, keys, to) in const [
          ('5', 'D', 'space'),
          ('6', 'D', 'space'),
          ('7', 'D', 'space'),
          ('space', 'U', '6'),
          ('space', 'R', 'backspace'),
          ('backspace', 'L', 'space'),
          ('8', 'D', 'backspace'),
          ('9', 'D', 'clear'),
          ('0', 'D', 'keyboard'),
          ('backspace', 'U', '8'),
          ('keyboard', 'U', '0'),
          ('space', 'D', 'submit'),
          ('backspace', 'D', 'submit'),
          ('clear', 'D', 'submit'),
          ('keyboard', 'D', 'submit'),
          ('submit', 'U', 'backspace'),
          ('a', 'D D D D D D', 'space'),
          ('a', 'D D D D D D D', 'submit'),
          ('f', 'D D D D D D D', 'submit'),
          ('space', 'U U U U U U', 'b'),
          ('submit', 'U L', 'space'),
          ('h', 'U L', 'a'),
        ]) {
          await _focus(tester, from);
          await press(tester, keys);
          expect(focusedStopId(), '$_id.$to', reason: '$why: $from $keys');
        }
      }
    },
  );

  testWidgets(
    "at each edge the grid asks onEdge with the screen's side of the press; when it answers false the groups around are asked",
    (tester) async {
      // Each key on an edge, and the press that meets it.
      const edges = [
        ('a', 'U', TraversalDirection.up),
        ('c', 'U', TraversalDirection.up),
        ('f', 'U', TraversalDirection.up),
        ('a', 'L', TraversalDirection.left),
        ('m', 'L', TraversalDirection.left),
        ('5', 'L', TraversalDirection.left),
        ('space', 'L', TraversalDirection.left),
        ('submit', 'L', TraversalDirection.left),
        ('f', 'R', TraversalDirection.right),
        ('r', 'R', TraversalDirection.right),
        ('0', 'R', TraversalDirection.right),
        ('keyboard', 'R', TraversalDirection.right),
        ('submit', 'R', TraversalDirection.right),
        ('submit', 'D', TraversalDirection.down),
      ];
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final grid = <TraversalDirection>[];
        final around = <TraversalDirection>[];
        var answer = false;
        await _pump(
          tester,
          direction: direction,
          // It answers true only once it has moved focus, as its contract
          // has it: to the stop above the grid.
          onEdge: (side) {
            grid.add(side);
            return answer && _focusOutside(tester);
          },
          around: (child) => FocusGroup(
            id: 'around',
            kind: FocusGroupKind.panel,
            onEdge: (side) {
              around.add(side);
              return false;
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 24,
              children: [
                const TestStop(_outside, size: Size(100, 36)),
                child,
              ],
            ),
          ),
        );
        for (final (key, keys, side) in edges) {
          await _focus(tester, key);
          grid.clear();
          around.clear();
          await press(tester, keys);
          // Nobody moved focus: it stays.
          expectFocus('$_id.$key');
          expect(grid, [side], reason: '$why: $key $keys');
          expect(around, [side], reason: '$why: $key $keys, around');
        }
        // An answer of true ends the press where onEdge put focus.
        answer = true;
        for (final (key, keys, side) in edges) {
          await _focus(tester, key);
          grid.clear();
          around.clear();
          await press(tester, keys);
          expect(focusedStopId(), _outside, reason: '$why: $key $keys');
          expect(grid, [side], reason: '$why: $key $keys');
          expect(around, isEmpty, reason: '$why: $key $keys, around');
        }
        // Once focus has left the grid from h, by b and the top edge, the
        // grid is entered again on its first key, a, and not on the key it
        // was left from (FocusEntry.first): by a press, and by a request to
        // enter it. The stop above lies over c and d, so a nearest entry
        // would not land on a either.
        for (final back in ['a press', 'a request']) {
          await _focus(tester, 'h');
          await press(tester, 'U U');
          expect(focusedStopId(), _outside, reason: '$why: left for $back');
          if (back == 'a press') {
            await press(tester, 'D');
          } else {
            final engine = FocusEngine.of(tester.element(findStop(_outside)));
            expect(engine.requestEntry(_id), isTrue, reason: why);
            await tester.pump();
          }
          expect(focusedStopId(), '$_id.a', reason: '$why: back by $back');
        }
        // A press that moves inside the grid asks nobody.
        grid.clear();
        around.clear();
        await _focus(tester, 'b');
        await press(tester, 'L R D U');
        expect([grid, around], [isEmpty, isEmpty], reason: why);
        // With no onEdge of its own, the groups around are asked.
        await _pump(
          tester,
          direction: direction,
          around: (child) => FocusGroup(
            id: 'around',
            kind: FocusGroupKind.panel,
            onEdge: (side) {
              around.add(side);
              return false;
            },
            child: child,
          ),
        );
        around.clear();
        await _focus(tester, 'a');
        await press(tester, 'L U');
        expect(around, [
          TraversalDirection.left,
          TraversalDirection.up,
        ], reason: why);
      }
    },
  );

  testWidgets(
    'a focused key turns white with black content at ×1.1, with no ring; under Reduce Motion at once',
    (tester) async {
      for (final reduced in [false, true]) {
        if (reduced) controllersAtFullLength();
        for (final direction in TextDirection.values) {
          final why = '${direction.name}${reduced ? ', reduced' : ''}';
          await _pump(tester, direction: direction, reduceMotion: reduced);
          // At rest: the TV control's tonal look, surface-4 under text-1.
          expectColor(surfaceColor(tester, _key('a'))!, _surface4, reason: why);
          expectColor(_letterColor(tester, 'a')!, _text1, reason: why);
          expect(visualScale(tester, _key('a')), 1.0, reason: why);
          await _focus(tester, 'a');
          // The frame that focus lands in: at once under Reduce Motion, and
          // otherwise the ×1.1 only begins.
          expect(
            tester.getRect(_surfaceOf('a')).width,
            reduced ? closeTo(36 * 1.1, 1e-9) : 36,
            reason: why,
          );
          await tester.pumpAndSettle();
          expect(
            tester.getRect(_surfaceOf('a')).width,
            closeTo(36 * 1.1, 1e-9),
            reason: why,
          );
          expectColor(surfaceColor(tester, _key('a'))!, _text1, reason: why);
          expectColor(_letterColor(tester, 'a')!, _black, reason: why);
          expect(visualScale(tester, _key('a')), 1.1, reason: why);
          expect(ringVisible(tester, _key('a')), isFalse, reason: why);
          expect(
            find.descendant(
              of: find.byType(NfLetterGrid),
              matching: find.byType(NfFocusRing),
            ),
            findsNothing,
            reason: why,
          );
          // An action key the same, its glyph black; the key it left at
          // rest again.
          await _focus(tester, 'backspace');
          expect(
            tester.getRect(_surfaceOf('backspace')).width,
            reduced ? closeTo(36 * 1.1, 1e-9) : 36,
            reason: why,
          );
          await tester.pumpAndSettle();
          expectColor(
            surfaceColor(tester, _key('backspace'))!,
            _text1,
            reason: why,
          );
          expectColor(
            _glyphColor(tester, 'backspace', NfIcons.backspace)!,
            _black,
            reason: why,
          );
          expect(visualScale(tester, _key('backspace')), 1.1, reason: why);
          expect(ringVisible(tester, _key('backspace')), isFalse);
          // Search rests as the others do, since white means focus here, and
          // turns white with it, its glyph and its word black.
          for (final (color, ink) in [(_surface4, _text1), (_text1, _black)]) {
            expectColor(
              surfaceColor(tester, _key('submit'))!,
              color,
              reason: why,
            );
            expectColor(
              _glyphColor(tester, 'submit', NfIcons.search)!,
              ink,
              reason: why,
            );
            expectColor(
              _wordColor(tester, 'submit', 'Search')!,
              ink,
              reason: why,
            );
            await _focus(tester, 'submit');
            await tester.pumpAndSettle();
          }
          expectColor(surfaceColor(tester, _key('a'))!, _surface4, reason: why);
          expectColor(_letterColor(tester, 'a')!, _text1, reason: why);
          expect(visualScale(tester, _key('a')), 1.0, reason: why);
          if (reduced) {
            expect(await movingBoxes(tester), isEmpty, reason: why);
          }
        }
      }
    },
  );

  testWidgets(
    'a letter or a digit is heard as itself, an action key by its label',
    (tester) async {
      final semantics = tester.ensureSemantics();
      for (final direction in TextDirection.values) {
        final why = direction.name;
        await _pump(tester, direction: direction);
        for (final key in _characters.split('')) {
          expect(
            tester.getSemantics(_key(key)),
            isSemantics(label: key, isButton: true, isEnabled: true),
            reason: '$why: $key',
          );
        }
        for (final (key, label) in const [
          ('space', 'Space'),
          ('backspace', 'Backspace'),
          ('clear', 'Clear'),
          ('keyboard', 'Keyboard'),
          ('submit', 'Search'),
        ]) {
          expect(
            tester.getSemantics(_key(key)),
            isSemantics(label: label, isButton: true, isEnabled: true),
            reason: '$why: $key',
          );
        }
      }
      semantics.dispose();
    },
  );

  testWidgets(
    "Space and Search draw their labels on one line, in the page's direction, cut inside the key where they are too long, at 200 % text too",
    (tester) async {
      const long = NfLetterGridLabels(
        space: 'A space between two words',
        backspace: 'Backspace',
        clear: 'Clear',
        keyboard: 'Keyboard',
        submit: 'Search every provider and every add-on there is',
      );
      for (final preset in const [
        FormFactorPreset.tv,
        FormFactorPreset.phonePortrait,
      ]) {
        for (final direction in TextDirection.values) {
          for (final scale in const [1.0, 2.0]) {
            final why = '${preset.name} ${direction.name} ×$scale';
            await _pump(
              tester,
              preset: preset,
              direction: direction,
              textScale: scale,
            );
            // The glyph comes first in the page's direction, and what the key
            // draws lies in its middle.
            final key = tester.getRect(_key('submit'));
            final word = tester.getRect(
              find.descendant(
                of: _key('submit'),
                matching: find.text('Search'),
              ),
            );
            final glyph = tester.getRect(find.byIcon(NfIcons.search));
            final ltr = direction == TextDirection.ltr;
            expect(ltr ? word.left - glyph.right : glyph.left - word.right, 8);
            expect(
              word.expandToInclude(glyph).center.dx,
              moreOrLessEquals(key.center.dx),
              reason: why,
            );
            await _pump(
              tester,
              preset: preset,
              direction: direction,
              textScale: scale,
              labels: long,
            );
            expect(tester.takeException(), isNull, reason: why);
            for (final (name, says) in [
              ('space', long.space),
              ('submit', long.submit),
            ]) {
              final box = tester.getRect(_key(name));
              final text = find.descendant(
                of: _key(name),
                matching: find.text(says),
              );
              final drawn = tester.getRect(text);
              expect(
                [
                  drawn.left >= box.left + 8,
                  drawn.right <= box.right - 8,
                  tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
                ],
                [isTrue, isTrue, isTrue],
                reason: '$why: $name at $drawn in $box',
              );
            }
          }
        }
      }
    },
  );

  testWidgets('the grid draws nothing at rest', (tester) async {
    Future<void> expectRest(String why) async {
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10),
      );
      await tester.binding.delayed(const Duration(seconds: 5));
      expect(
        [tester.binding.hasScheduledFrame, tester.takeException()],
        [false, null],
        reason: '$why: [scheduled, exception]',
      );
    }

    for (final preset in const [
      FormFactorPreset.tv,
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      for (final direction in TextDirection.values) {
        final why = '${preset.name} ${direction.name}';
        await _pump(tester, preset: preset, direction: direction);
        await expectRest('$why, unfocused');
        // A press that finds nothing focused lands on the first key, a, and
        // the next moves along.
        await press(tester, 'R');
        await expectRest('$why, on a');
        await press(tester, 'R D');
        expect(focusedStopId(), '$_id.h', reason: why);
        await expectRest('$why, on h');
        await press(tester, 'O');
        await expectRest('$why, after a key');
      }
    }
  });

  kitGolden(
    'nf_letter_grid',
    () => const _Specimen(),
    presets: const [FormFactorPreset.tv],
  ); // the grid, focus on its Search key

  // Beyond the brief: the golden's specimen, which a Mac cannot compare.

  testWidgets(
    "the grid's golden specimen is drawn on a TV in both directions, focus on its Search key, with no overflow, inside the window, and rests",
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final shot = await pumpSpecimen(
          tester,
          const _Specimen(),
          preset: FormFactorPreset.tv,
          direction: direction,
        );
        expect(tester.takeException(), isNull, reason: why);
        expectFocus('golden.submit');
        final search = findStop('golden.submit');
        expectColor(surfaceColor(tester, search)!, _text1, reason: why);
        expect(visualScale(tester, search), 1.1, reason: why);
        // The ×1.1 lies inside the picture.
        expect(
          tester
              .getRect(shot)
              .intersect(
                tester.getRect(
                  find.descendant(
                    of: search,
                    matching: find.byKey(const ValueKey<String>('nf.surface')),
                  ),
                ),
              ),
          tester.getRect(
            find.descendant(
              of: search,
              matching: find.byKey(const ValueKey<String>('nf.surface')),
            ),
          ),
          reason: why,
        );
        final window = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(
          (Offset.zero & window).intersect(tester.getRect(shot)),
          tester.getRect(shot),
          reason: why,
        );
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
      }
    },
  );
}

/// The golden's specimen (plan 3T, Rulings 3T-3 and 3T-20): the grid as a
/// TV draws it, with focus on its Search key, its first frame's focus.
class _Specimen extends StatefulWidget {
  const _Specimen();

  @override
  State<_Specimen> createState() => _SpecimenState();
}

class _SpecimenState extends State<_Specimen> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    // Room for the focused key's ×1.1, which grows past the grid's box.
    padding: const EdgeInsets.all(16),
    child: InitialFocus(
      stopId: 'golden.submit',
      child: NfLetterGrid(
        id: 'golden',
        controller: _text,
        labels: _labels,
        onSubmit: _ignore,
        onKeyboard: _none,
      ),
    ),
  );
}

void _ignore(String text) {}

void _none() {}
