import 'package:flutter/painting.dart' show TextSelection;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:intl/intl.dart' show Bidi;

/// [parts] of what [paragraph] says, in the order they are drawn, from the
/// right: as somebody meets them who reads from right to left. They are given
/// in the order in which the text has them.
List<String> fromTheRight(RenderParagraph paragraph, List<String> parts) {
  final text = paragraph.text.toPlainText();
  final at = <(double, String)>[];
  var from = 0;
  for (final part in parts) {
    final start = text.indexOf(part, from);
    if (start < 0) throw ArgumentError('"$part" is not in "$text"');
    from = start + part.length;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: from),
    );
    final left = [for (final box in boxes) box.left].reduce(_least);
    final right = [for (final box in boxes) box.right].reduce(_most);
    at.add(((left + right) / 2, part));
  }
  at.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final (_, part) in at) part];
}

/// The figure and the word of a count such as "3 results", as [fromTheRight]
/// gives them on a page from right to left: the figure first where the word is
/// of a language read so, and the word first where it is English still, whose
/// words keep their own order.
List<String> figureAndWord((String, String) count) {
  final (figure, word) = count;
  return Bidi.hasAnyRtl(word) ? [figure, word] : [word, figure];
}

/// The figure before the first space of [count], and the words after it.
(String, String) countParts(String count) {
  final at = count.indexOf(' ');
  if (at < 0 || !count.startsWith(RegExp('[0-9]'))) {
    throw ArgumentError('"$count" does not begin with a figure');
  }
  return (count.substring(0, at), count.substring(at + 1));
}

double _least(double a, double b) => a < b ? a : b;
double _most(double a, double b) => a > b ? a : b;
