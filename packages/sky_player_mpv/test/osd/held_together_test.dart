// A title that its page didn't write is held together by marks for its direction
// (FSI or LRI before it, PDI behind it). mpv gets every line as a text of its own,
// so each of them needs both.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd/scene.dart';
import 'package:sky_player_mpv/src/osd/text_measurer.dart';

const _lri = '\u2066', _rli = '\u2067', _fsi = '\u2068', _pdi = '\u2069';
const _rtl = TextDirection.rtl;

/// The lines of [text] as they are drawn, 10 pixels a character.
List<String> _lines(
  String text, {
  required double width,
  int maxLines = 1,
  List<OsdSpan> more = const [],
  TextDirection direction = _rtl,
}) => [
  for (final line in linesOf(
    OsdText(
      text,
      more: more,
      at: Offset.zero,
      size: 20,
      color: const Color(0xFFFFFFFF),
      width: width,
      maxLines: maxLines,
      direction: direction,
    ),
    const _Seen(),
  ))
    line.map((run) => run.text).join(),
];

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
  }) => super.width(_bare(text), size, weight);
}

String _bare(String line) => line.replaceAll(RegExp('[$_lri-$_pdi]'), '');

/// Whether every mark that opens something in [line] is closed there again.
bool _isClosed(String line) {
  var open = 0;
  for (final letter in line.split('')) {
    if ('$_lri$_rli$_fsi'.contains(letter)) open++;
    if (letter == _pdi && --open < 0) return false;
  }
  return open == 0;
}

void main() {
  test('a line that is cut closes what holds it together', () {
    final line = _lines('${_fsi}Harbour Lights (2)$_pdi', width: 100).single;
    expect(_bare(line), 'Harbour L…');
    expect(_isClosed(line), isTrue, reason: line.runes.toList().toString());
  });

  test('a line that goes on is held together again, the same way', () {
    // The second line begins with a figure and a bracket, which say nothing of
    // the way it runs: only the first one does.
    final lines = _lines(
      '${_fsi}Harbour Lights (2) [1080p]$_pdi',
      width: 140,
      maxLines: 3,
    );
    expect(lines.map(_bare), ['Harbour Lights', '(2) [1080p]']);
    expect(lines.every(_isClosed), isTrue);
    expect(lines.last, startsWith(_lri));
  });

  test('one from right to left in a page from left to right, too', () {
    final lines = _lines(
      '$_fsiשלום עולם (2) [1080p]$_pdi',
      width: 100,
      maxLines: 3,
      direction: TextDirection.ltr,
    );
    expect(lines.map(_bare), ['שלום עולם', '(2)', '[1080p]']);
    expect(lines.every(_isClosed), isTrue);
    expect(lines.skip(1), everyElement(startsWith(_rli)));
  });

  test('what is behind a title is not held with it', () {
    final lines = _lines(
      '${_fsi}Harbour$_pdi',
      more: const [OsdSpan(' · ${_fsi}The long way home$_pdi')],
      width: 400,
    );
    expect(lines, ['${_fsi}Harbour$_pdi · ${_fsi}The long way home$_pdi']);
  });

  test('a text without marks stays as it is', () {
    expect(_lines('Harbour Lights (2)', width: 140, maxLines: 2), [
      'Harbour Lights',
      '(2)',
    ]);
  });
}
