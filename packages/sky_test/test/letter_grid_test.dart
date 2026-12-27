import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

// Plan 3T, Task 3T-2: the way a test types on the kit's letter grid with the
// D-pad (Ruling 3T-3's layout), which later tasks and the device suite drive.

/// Every key of the grid, by its stop's last part, in the order it is built.
final List<String> _keys = [
  ...'abcdefghijklmnopqrstuvwxyz1234567890'.split(''),
  'space',
  'backspace',
  'clear',
  'keyboard',
  'submit',
];

/// An ArgumentError whose message names [text], in quotes.
Matcher _argumentErrorNaming(String text) => isA<ArgumentError>().having(
  (e) => e.toString(),
  'message',
  contains('"$text"'),
);

/// Pumps a grid with the id `g`, on a TV, in [direction], and returns its
/// controller, which the test disposes. What it tells as it changes goes into
/// [changed].
Future<TextEditingController> _pumpGrid(
  WidgetTester tester, {
  TextDirection direction = TextDirection.ltr,
  List<String>? changed,
}) async {
  final controller = TextEditingController();
  addTearDown(controller.dispose);
  await pumpNf(
    tester,
    Center(
      child: NfLetterGrid(
        id: 'g',
        controller: controller,
        labels: const NfLetterGridLabels(
          space: 'Space',
          backspace: 'Backspace',
          clear: 'Clear',
          keyboard: 'Keyboard',
          submit: 'Search',
        ),
        onSubmit: (_) {},
        onChanged: changed?.add,
        onKeyboard: () {},
      ),
    ),
    preset: FormFactorPreset.tv,
    textDirection: direction,
    theme: NfTheme.build(device: DeviceClass.tv),
  );
  return controller;
}

/// Puts focus on the grid's key [key], as a request does, and draws the frame
/// it lands in.
Future<void> _focus(WidgetTester tester, String key) async {
  stopNode('g.$key')!.requestFocus();
  FocusManager.instance.applyFocusChangesIfNeeded();
  await tester.pump();
}

void main() {
  test('letterGridPath goes Up or Down first, then Left or Right; Space is one Left of Backspace', () {
    for (final (from, to, path) in const [
      ('a', 'a', ''),
      ('a', 'b', 'R'),
      ('a', 'h', 'DR'),
      ('h', 'a', 'UL'),
      ('a', '0', 'DDDDDRRRRR'),
      ('0', 'a', 'UUUUULLLLL'),
      ('f', 'y', 'DDDDLLLLL'),
      ('s', 't', 'R'),
      ('t', 'a', 'UUUL'),
      ('n', 'd', 'UURR'),
      // The action row: Space over three columns, then one key to a column.
      ('backspace', 'space', 'L'),
      ('space', 'backspace', 'R'),
      ('keyboard', 'space', 'LLL'),
      ('space', 'keyboard', 'RRR'),
      ('clear', 'keyboard', 'R'),
      // Down from the first three columns lands on Space, from the others
      // on the key under them.
      ('a', 'space', 'DDDDDD'),
      ('b', 'space', 'DDDDDD'),
      ('c', 'space', 'DDDDDD'),
      ('d', 'space', 'DDDDDDL'),
      ('f', 'space', 'DDDDDDLLL'),
      ('5', 'backspace', 'DR'),
      ('7', 'keyboard', 'DRRR'),
      // Up from Space lands on 6, from the others on the key over them.
      ('space', '6', 'U'),
      ('space', '5', 'UL'),
      ('space', 'a', 'UUUUUUL'),
      ('space', 'f', 'UUUUUURRRR'),
      ('keyboard', 'z', 'UULLLL'),
      ('backspace', '8', 'U'),
      // Search, alone under them: Down from any lands on it, Up from it on
      // Backspace.
      ('a', 'submit', 'DDDDDDD'),
      ('f', 'submit', 'DDDDDDD'),
      ('space', 'submit', 'D'),
      ('keyboard', 'submit', 'D'),
      ('submit', 'backspace', 'U'),
      ('submit', 'space', 'UL'),
      ('submit', 'keyboard', 'URR'),
      ('submit', 'a', 'UUUUUUULLL'),
    ]) {
      expect(letterGridPath(from, to), path, reason: '$from to $to');
    }
    // A name that is no key's is named in the error.
    expect(() => letterGridPath('A', 'b'), throwsA(_argumentErrorNaming('A')));
    expect(() => letterGridPath('a', ' '), throwsA(_argumentErrorNaming(' ')));
    expect(
      () => letterGridPath('a', 'enter'),
      throwsA(_argumentErrorNaming('enter')),
    );
  });

  testWidgets(
    'letterGridPresses types stand from a, and throws on a capital or a symbol',
    (tester) async {
      // Each character's path from the key before it, then OK.
      expect(letterGridPresses('stand'), 'DDDOROUUULODDROUURRO');
      expect(letterGridPresses(''), '');
      expect(letterGridPresses('a'), 'O');
      expect(letterGridPresses('a b'), 'ODDDDDDOUUUUUUO');
      expect(letterGridPresses('a', from: 'submit'), 'UUUUUUULLLO');
      expect(letterGridPresses('0 ', from: 'space'), 'URRRRODLLLO');
      // On the grid itself it types the text, a key at a time.
      for (final direction in TextDirection.values) {
        final changed = <String>[];
        final controller = await _pumpGrid(
          tester,
          direction: direction,
          changed: changed,
        );
        await _focus(tester, 'a');
        await press(tester, letterGridPresses('stand'));
        expect(controller.text, 'stand', reason: direction.name);
        expect(changed, [
          's',
          'st',
          'sta',
          'stan',
          'stand',
        ], reason: direction.name);
        expectFocus('g.d');
        await press(tester, letterGridPresses(' 2001', from: 'd'));
        expect(controller.text, 'stand 2001', reason: direction.name);
      }
      // Any other character throws, before a press, naming it.
      for (final (text, character) in const [
        ('Stand', 'S'),
        ('standS', 'S'),
        ('dune!', '!'),
        ('star-wars', '-'),
        ('née', 'é'),
        ('a\nb', '\n'),
      ]) {
        expect(
          () => letterGridPresses(text),
          throwsA(_argumentErrorNaming(character)),
          reason: text,
        );
      }
      expect(
        () => letterGridPresses('a', from: 'A'),
        throwsA(_argumentErrorNaming('A')),
      );
    },
  );

  testWidgets(
    "every key's path from every key lands on it on the grid itself, in both directions",
    (tester) async {
      // Each of the 41 keys to each, itself included. A press too many
      // toward an edge is lost there, where focus stays, so the paths that
      // end away from the edges are what pin the action row's columns.
      for (final direction in TextDirection.values) {
        await _pumpGrid(tester, direction: direction);
        for (final from in _keys) {
          for (final to in _keys) {
            await _focus(tester, from);
            await press(
              tester,
              letterGridPath(from, to),
              between: Duration.zero,
            );
            expect(
              focusedStopId(),
              'g.$to',
              reason: '${direction.name}: $from to $to',
            );
          }
        }
      }
    },
  );
}
