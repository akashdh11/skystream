/// A title's synopsis and its tags, made fit to be read (plan 4B, Task 4B-5).
/// Read once, when the title's details land.
library;

/// No more tags than this stand on a page: v2's number.
const int _mostTags = 10;

/// [sent] as plain text, or null when nothing can be read in it.
///
/// A provider takes its synopsis from a web page, and CloudStream shows one
/// with that page's own marks: so a line's end and a paragraph's become a line
/// and a blank one here, and what else a page writes round a text goes. What
/// only looks like a mark ("I <3 you") stays.
String? synopsisOf(String? sent) {
  if (sent == null) return null;
  final text = sent
      .replaceAll(_lineEnd, '\n')
      .replaceAll(_blockEnd, '\n\n')
      .replaceAll(_mark, '')
      .replaceAll(_spaces, ' ')
      .replaceAll(_roundLines, '\n')
      .replaceAll(_blankLines, '\n\n')
      .trim();
  return text.isEmpty ? null : text;
}

/// How much of a synopsis is laid out while it is closed. A source can send
/// twenty thousand characters, and laying them out takes a frame of its own.
const int _closedText = 1200;

/// As much of [text], a synopsis, as is laid out where only its first lines show.
String startOfSynopsis(String text) {
  if (text.length <= _closedText) return text;
  // Never half of a character of two code units.
  final cut = text.codeUnitAt(_closedText - 1) & 0xFC00 == 0xD800
      ? _closedText - 1
      : _closedText;
  return text.substring(0, cut);
}

// Each is linear in the text: a mark is read a bounded way. One with something
// after its name has an attribute there, so "a<b and b>c" is none.
final RegExp _lineEnd = RegExp(
  r'<br\s{0,9}/?\s{0,9}>|</(?:li|tr)>',
  caseSensitive: false,
);
final RegExp _blockEnd = RegExp(
  r'</(?:p|div|h[1-6]|blockquote)>',
  caseSensitive: false,
);
final RegExp _mark = RegExp(
  '</?(?:a|b|i|u|s|p|q|em|h[1-6]|hr|li|ol|td|tr|ul|big|del|div|img|ins|pre|sub'
  '|sup|font|span|cite|code|mark|small|table|tbody|center|strike|strong'
  r'|blockquote)(?:\s[^<>=]{0,60}=[^<>]{0,300}|\s{0,9})/?>',
  caseSensitive: false,
);
final RegExp _spaces = RegExp(r'[ \t\r\u00a0]+');
final RegExp _roundLines = RegExp(r' ?\n ?');
final RegExp _blankLines = RegExp(r'\n{3,}');

/// The tags to show of those [sent]: each once, whatever its case, none empty,
/// ten at the most.
List<String> tagsOf(Iterable<String>? sent) {
  final seen = <String>{};
  final tags = <String>[];
  for (final one in sent ?? const <String>[]) {
    final tag = one.trim().replaceAll(_gaps, ' ');
    if (tag.isEmpty || !seen.add(tag.toLowerCase())) continue;
    tags.add(tag);
    if (tags.length == _mostTags) break;
  }
  return tags;
}

final RegExp _gaps = RegExp(r'\s+');
