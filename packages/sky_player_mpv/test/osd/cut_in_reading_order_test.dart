// A text that has no room is cut in the order it is read: its first letters stay,
// and "…" stands behind the last of them, on the side to which that one is read.
// A name in letters that go the other way than the line would have it before its
// first letter otherwise.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd/scene.dart';
import 'package:sky_player_mpv/src/osd/text_measurer.dart';

const _fsi = '\u2068', _pdi = '\u2069';
const _ltr = TextDirection.ltr, _rtl = TextDirection.rtl;

/// The marks take no room, as in a font.
class _Seen extends FakeOsdTextMeasurer {
  const _Seen();

  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) => super.width(
    text.replaceAll(RegExp('[\u200E\u200F\u2066-\u2069]'), ''),
    size,
    weight,
  );
}

/// What somebody reads from left to right of the last line of [text], or of its
/// [line], which has room for so many [letters].
String _read(
  String text, {
  required int letters,
  required TextDirection page,
  int maxLines = 1,
  int? line,
  List<String> more = const [],
}) {
  final lines = linesOf(
    OsdText(
      text,
      more: [for (final text in more) OsdSpan(text)],
      at: Offset.zero,
      size: 20,
      color: const Color(0xFFFFFFFF),
      width: letters * 10,
      maxLines: maxLines,
      direction: page,
    ),
    const _Seen(),
  );
  final said = lines[line ?? lines.length - 1].map((run) => run.text).join();
  final painter = TextPainter(
    text: TextSpan(text: said, style: const TextStyle(fontSize: 20)),
    textDirection: page,
  )..layout();
  final found = <(double, String)>[];
  for (var i = 0; i < said.length; i++) {
    if (RegExp('[\u200E\u200F\u2066-\u2069]').hasMatch(said[i])) continue;
    final box = painter
        .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
        .first;
    found.add((box.left, said[i]));
  }
  painter.dispose();
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return found.map((it) => it.$2).join();
}

void main() {
  test('a name that goes the other way than its page', () {
    expect(
      _read('${_fsi}Harbour Lights$_pdi', letters: 8, page: _rtl),
      'Harbour…',
    );
    expect(_read('$_fsiשלום עולם$_pdi', letters: 7, page: _ltr), '…ע םולש');
  });

  test('a name with another one behind it', () {
    // The page starts at the right.
    String read(int letters) => _read(
      '${_fsi}Harbour$_pdi',
      more: const [' · $_fsiשלום 4 · The long way$_pdi'],
      letters: letters,
      page: _rtl,
    );
    expect(read(6), 'Harbo…');
    expect(read(15), '…םולש · Harbour');
    expect(read(26), 'The lo… · 4 םולש · Harbour');
  });

  test('a name in a sentence without marks', () {
    expect(
      _read('שלום Harbour Lights', letters: 12, page: _rtl),
      'Harbou… םולש',
    );
    expect(_read('Hello שלום עולם', letters: 12, page: _ltr), 'Hello …םולש');
  });

  test('a figure or a bracket behind the last letter stays before the "…"', () {
    expect(
      _read('${_fsi}Harbour (2024) again$_pdi', letters: 14, page: _rtl),
      'Harbour (2024…',
    );
    expect(
      _read('Harbour (2024) again', letters: 14, page: _rtl),
      'Harbour (2024…',
    );
  });

  test('behind a name that is whole, the page goes on', () {
    expect(
      _read('${_fsi}Harbour$_pdi, שלום', letters: 9, page: _rtl),
      '…,Harbour',
    );
  });

  test('on the last of more lines', () {
    expect(
      _read(
        '${_fsi}Harbour Lights Again$_pdi',
        letters: 8,
        page: _rtl,
        maxLines: 2,
      ),
      'Lights…',
    );
  });

  test('a comma where a line breaks stays behind its word', () {
    String first(String text, TextDirection page) =>
        _read(text, letters: 9, page: page, maxLines: 3, line: 0);
    expect(first('Harbour, lights', _rtl), 'Harbour,');
    expect(first('שלום, עולם גדול', _ltr), ',םולש');
    expect(first('Harbour, lights', _ltr), 'Harbour,');
    // It ends the English there, and the page goes on.
    expect(first('Harbour, שלום עולם', _rtl), ',Harbour');
    // What the text itself breaks is a paragraph of its own.
    expect(first('Harbour,\nlights', _rtl), ',Harbour');
    expect(first('${_fsi}Harbour, lights$_pdi', _rtl), 'Harbour,');
    // A number goes with the letter before it, but for Arabic's own.
    expect(first('Harbour, 51', _rtl), 'Harbour,');
    expect(first('Harbour, ٥١', _rtl), ',Harbour');
    // The next paragraph has no say, and a number that ends there has.
    expect(first('Harbour, (!)\nlights', _rtl), ',Harbour');
    expect(first('Harbour, 5\nשלום', _rtl), 'Harbour,');
    // Nor has one before: "(12)," has no letter in its own.
    expect(
      _read(
        'Harbour\n(12345), lights',
        letters: 9,
        page: _rtl,
        maxLines: 3,
        line: 1,
      ),
      // Its brackets look the other way there: this is "(12345)" from the right.
      ',)12345(',
    );
  });

  test('letters that stand apart have no more room for a mark', () {
    final [plain, held] = [
      for (final text in const ['Harbour', '${_fsi}Harbour$_pdi\u200E'])
        widthOf(
          OsdText(
            text,
            at: Offset.zero,
            size: 20,
            color: const Color(0xFFFFFFFF),
            letterSpacing: 3,
          ),
          const _Seen(),
        ),
    ];
    expect(plain, 70 + 7 * 3);
    expect(held, plain);
  });

  test('nothing is put in where the page and its letters go one way', () {
    for (final (text, page) in const [
      ('Harbour Lights (2)', _ltr),
      ('שלום עולם (2)', _rtl),
    ]) {
      final line = linesOf(
        OsdText(
          text,
          at: Offset.zero,
          size: 20,
          color: const Color(0xFFFFFFFF),
          width: 80,
          direction: page,
        ),
        const _Seen(),
      ).single.single.text;
      expect(line, '${text.substring(0, line.length - 1)}…');
    }
  });
}
