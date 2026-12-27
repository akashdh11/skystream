import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd/scene.dart';
import 'package:sky_player_mpv/src/osd/text_editing.dart';
import 'package:sky_player_mpv/src/osd/text_measurer.dart';

/// [marked] with the caret where its `|` is.
OsdTextEditing _editing(String marked) {
  final caret = marked.indexOf('|');
  return OsdTextEditing(marked.replaceFirst('|', ''), caret);
}

/// The text with a `|` where the caret is.
String _marked(OsdTextEditing editing) =>
    editing.text.replaceRange(editing.caret, editing.caret, '|');

/// A line of [text] as wide as [measure] says, and where its caret is.
double Function(int) _on(
  String text, [
  OsdTextMeasurer measure = const FakeOsdTextMeasurer(),
]) =>
    (caret) => measure.caretX(text, 20, FontWeight.w400, caret);

const _hebrew = FakeOsdTextMeasurer(rightToLeft: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('typing', () {
    String typed(String marked, String text) =>
        _marked(_editing(marked).insert(text));

    test('puts the text at the caret and moves the caret behind it', () {
      expect(typed('|', 'a'), 'a|');
      expect(typed('Holow| Peak', 'x'), 'Holowx| Peak');
      expect(typed('Hol|ow', 'l'), 'Holl|ow');
      expect(typed('नम|', 'स्ते'), 'नमस्ते|');
    });

    test('keeps the spaces of a single line', () {
      expect(typed('Hollow|', ' '), 'Hollow |');
      expect(typed('|', ' a  b '), ' a  b |');
    });

    test('makes one line of several', () {
      expect(typed('|', 'Hollow Peak\n'), 'Hollow Peak|');
      expect(typed('a |', '\r\n  Hollow\r\n\r\n\tPeak \n'), 'a Hollow Peak|');
      expect(typed('a|b', '\n \n'), 'a|b');
    });

    test('leaves out what shows nothing', () {
      expect(typed('a|', '\x00b\x1b\x7f'), 'ab|');
      expect(typed('a|', '\x08'), 'a|');
    });

    test('a book from the clipboard costs no more than its first page', () {
      final book = 'A line of it.\n' * 1000000;
      final clock = Stopwatch()..start();
      final pasted = const OsdTextEditing('', 0).insert(book);
      expect(pasted.text, startsWith('A line of it. A line of it. '));
      expect(pasted.text.characters.length, OsdTextEditing.longest);
      // All of it takes over a second.
      expect(clock.elapsedMilliseconds, lessThan(200));
    });

    test('stops at the longest length, between two characters', () {
      const longest = OsdTextEditing.longest;
      final near = OsdTextEditing('a' * (longest - 2), 1);
      final full = near.insert('b👨‍👩‍👧c');
      expect(full.text, 'ab👨‍👩‍👧${'a' * (longest - 3)}');
      expect(full.text.characters.length, longest);
      expect(_marked(full), startsWith('ab👨‍👩‍👧|a'));
      expect(full.insert('d'), same(full));
      final emoji = OsdTextEditing('👍' * (longest - 1), 0);
      expect(emoji.insert('ab').text, 'a${emoji.text}');
      final long = OsdTextEditing('a' * (longest + 50), 0);
      expect(long.insert('d'), same(long), reason: 'the caller put it there');
    });
  });

  group('erasing', () {
    String backspace(String marked) => _marked(_editing(marked).backspace());
    String delete(String marked) => _marked(_editing(marked).delete());

    test('backspace removes one emoji whole', () {
      expect(backspace('ab|c'), 'a|c');
      expect(backspace('a👨‍👩‍👧|b'), 'a|b');
      expect(backspace('a👍🏽|'), 'a|');
      expect(backspace('🇮🇳🇯🇵|'), '🇮🇳|');
      expect(backspace('cafe\u0301|'), 'caf|');
    });

    test('delete removes the character behind the caret whole', () {
      expect(delete('a|bc'), 'a|c');
      expect(delete('a|👨‍👩‍👧b'), 'a|b');
      expect(delete('|e\u0301a'), '|a');
    });

    test('has nothing to do at the ends', () {
      final start = _editing('|ab');
      final end = _editing('ab|');
      expect(start.backspace(), same(start));
      expect(end.delete(), same(end));
    });
  });

  group('an arrow', () {
    String left(String marked, [OsdTextMeasurer? measure]) {
      final from = _editing(marked);
      final xAt = _on(from.text, measure ?? const FakeOsdTextMeasurer());
      return _marked(from.step(xAt, right: false));
    }

    String right(String marked, [OsdTextMeasurer? measure]) {
      final from = _editing(marked);
      final xAt = _on(from.text, measure ?? const FakeOsdTextMeasurer());
      return _marked(from.step(xAt, right: true));
    }

    test('goes one character, an emoji whole', () {
      expect(right('|abc'), 'a|bc');
      expect(left('ab|c'), 'a|bc');
      expect(right('a|👨‍👩‍👧b'), 'a👨‍👩‍👧|b');
      expect(left('a👨‍👩‍👧|b'), 'a|👨‍👩‍👧b');
      expect(left('cafe\u0301|'), 'caf|e\u0301');
    });

    test('stops at the ends', () {
      expect(left('|abc'), '|abc');
      expect(right('abc|'), 'abc|');
      expect(left('|'), '|');
      expect(right('|'), '|');
      final end = _editing('abc|');
      expect(end.step(_on('abc'), right: true), same(end));
    });

    test('goes the way it points in Hebrew', () {
      expect(left('|אבג', _hebrew), 'א|בג');
      expect(left('אב|ג', _hebrew), 'אבג|');
      expect(left('אבג|', _hebrew), 'אבג|');
      expect(right('אב|ג', _hebrew), 'א|בג');
      expect(right('|אבג', _hebrew), '|אבג');
    });
  });

  group('an arrow with Ctrl', () {
    String word(String marked, {required bool right, bool hebrew = false}) {
      final from = _editing(marked);
      final measure = hebrew ? _hebrew : const FakeOsdTextMeasurer();
      final xAt = _on(from.text, measure);
      return _marked(from.step(xAt, right: right, byWord: true));
    }

    test('goes to the start of a word, and to the ends', () {
      expect(word('|one  two', right: true), 'one  |two');
      expect(word('o|ne two', right: true), 'one |two');
      expect(word('one |two', right: true), 'one two|');
      expect(word('one two|', right: true), 'one two|');
      expect(word('one two|', right: false), 'one |two');
      expect(word('one |two', right: false), '|one two');
      expect(word('one t|wo', right: false), 'one |two');
      expect(word(' |one', right: false), '| one');
    });

    test('goes the way it points in Hebrew', () {
      expect(word('|אבג דהו', right: false, hebrew: true), 'אבג |דהו');
      expect(word('אבג דהו|', right: true, hebrew: true), 'אבג |דהו');
    });
  });

  test('a click puts the caret between the two nearest characters', () {
    String click(double x) =>
        _marked(_editing('ab|cd').nearest(x, _on('abcd')));
    expect(click(-50), '|abcd');
    expect(click(4), '|abcd');
    expect(click(6), 'a|bcd');
    expect(click(29), 'abc|d');
    expect(click(500), 'abcd|');
    final there = _editing('ab|cd');
    expect(there.nearest(21, _on('abcd')), same(there));
    expect(
      _marked(_editing('|a👨‍👩‍👧b').nearest(14, _on('a👨‍👩‍👧b'))),
      'a|👨‍👩‍👧b',
    );
  });

  // Flutter's tests have no letters but those of Instrument Sans: Arabic and
  // Hebrew are boxes here, laid out from right to left as the letters are.
  group('as Flutter lays a text out', () {
    late OsdTextMeasurer fonts;
    setUpAll(() async => fonts = await OsdTextMeasurer.load());

    /// The places the caret comes by from [caret] on, up to where it stays.
    List<int> way(String text, int caret, {required bool right}) {
      final xAt = _on(text, fonts);
      var editing = OsdTextEditing(text, caret);
      final places = <int>[];
      while (places.length < 50) {
        final next = editing.step(xAt, right: right);
        if (identical(next, editing)) return places;
        final moved = xAt(next.caret) - xAt(editing.caret);
        expect(
          right ? moved : -moved,
          greaterThan(-0.01),
          reason: 'from ${editing.caret} to ${next.caret} in $text',
        );
        places.add(next.caret);
        editing = next;
      }
      fail('The caret goes round and round in $text: $places');
    }

    test('an arrow goes through a text from end to end', () {
      expect(way('abc', 0, right: true), [1, 2, 3]);
      expect(way('abc', 3, right: false), [2, 1, 0]);
      expect(way('سلام', 0, right: false), [1, 2, 3, 4]);
      expect(way('سلام', 4, right: true), [3, 2, 1, 0]);
    });

    test('an arrow goes the way it points in mixed text too', () {
      // Shown as "abc " and then the Hebrew word from right to left.
      expect(way('abc אבג', 0, right: true), [1, 2, 3, 4, 6, 5]);
      expect(way('abc אבג', 5, right: false), [6, 7, 3, 2, 1, 0]);
      // Shown from the right: the Hebrew word, then "abc" on its left.
      expect(way('אבג abc', 0, right: false), [1, 2, 3, 4, 6, 5]);
      expect(way('אבג abc', 5, right: true), [6, 7, 3, 2, 1, 0]);
    });

    test('an arrow reaches the end behind a number in Arabic', () {
      // The caret stands at the same spot before the number and behind it.
      expect(way('الموسم 2', 6, right: false), [7, 8]);
      expect(way('الموسم 2', 8, right: true).last, 0);
    });

    test('a click at the far end puts the caret behind everything', () {
      const text = 'الموسم 2';
      final end = -fonts.width(text, 20, FontWeight.w400);
      expect(
        const OsdTextEditing(text, 0).nearest(end - 9, _on(text, fonts)).caret,
        8,
      );
    });
  });

  test('a field shows its text on one line, its caret at the same letter', () {
    OsdTextEditing shown(String text, int caret) => OsdTextEditing.of(
      OsdTextField(
        Rect.zero,
        text: text,
        caret: caret,
        focused: true,
        size: 20,
        color: const Color(0xFFFFFFFF),
      ),
    );
    expect(_marked(shown('Hollow Peak', 6)), 'Hollow| Peak');
    expect(_marked(shown('Hollow\r\nPeak', 8)), 'Hollow |Peak');
    expect(_marked(shown('\x07Hollow', 3)), 'Ho|llow');
    expect(_marked(shown('Hollow', 99)), 'Hollow|');
    expect(_marked(shown('Hollow', -3)), '|Hollow');
  });
}
