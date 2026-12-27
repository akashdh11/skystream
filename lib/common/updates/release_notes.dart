/// A release's notes as plain text with bullets, from GitHub's [markdown] (plan
/// 6F, ruling R15; Appendix B SET-08).
///
/// Headings, stars, code marks and the addresses of links lose their marks and
/// keep their words; pictures, HTML tags and comments go; a list keeps its
/// bullets and its depth. Between two blocks one empty line stays.
///
/// Of very long notes it reads the first [_most] characters. It is no reader of
/// markdown: whatever it doesn't know comes out as it is written, which reads
/// well enough. Each line is read by itself, in one pass for each mark, so a
/// long line costs no more than its length.
String plainReleaseNotes(String markdown) {
  final lines = <String>[];
  var inCode = false;
  final read = markdown.length <= _most
      ? markdown
      : markdown.substring(0, _most);
  final text = _withoutComments(read.replaceAll('\r\n', '\n')).split('\n');
  for (final line in text) {
    if (_fence.hasMatch(line)) {
      inCode = !inCode;
      continue;
    }
    final plain = inCode ? line.trimRight() : _plain(line);
    if (plain.isEmpty && (lines.isEmpty || lines.last.isEmpty)) continue;
    lines.add(plain);
  }
  while (lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }
  return lines.join('\n');
}

/// More than anybody reads in a dialog. GitHub allows 125,000.
const int _most = 20000;

String _withoutComments(String text) {
  var start = text.indexOf('<!--');
  if (start < 0) return text;
  final out = StringBuffer();
  var copied = 0;
  while (start >= 0) {
    out.write(text.substring(copied, start));
    final end = text.indexOf('-->', start + 4);
    if (end < 0) return out.toString();
    copied = end + 3;
    start = text.indexOf('<!--', copied);
  }
  return (out..write(text.substring(copied))).toString();
}

String _plain(String line) {
  if (_rule.hasMatch(line)) return '';
  var text = line.trimRight();
  var start = '';
  if (_bullet.firstMatch(text) case final bullet?) {
    // Two spaces a level, whatever the writer used.
    final depth = bullet[1]!.replaceAll('\t', '  ').length ~/ 2;
    start = '${'  ' * (depth > 4 ? 4 : depth)}• ';
    text = text.substring(bullet.end).replaceFirst(_task, '');
  } else {
    text = text.replaceFirst(_heading, '').replaceFirst(_quote, '');
  }
  text = text
      .replaceAll(_picture, '')
      .replaceAllMapped(_link, (link) => link[1]!)
      .replaceAllMapped(_bareLink, (link) => link[1]!)
      .replaceAll(_tag, '')
      .replaceAll(_stars, '')
      .replaceAllMapped(_underline, (word) => word[1]!)
      .replaceAll('`', '')
      .replaceAllMapped(_escaped, (mark) => mark[1]!)
      .trim();
  for (final MapEntry(key: written, value: means) in _entities.entries) {
    text = text.replaceAll(written, means);
  }
  return text.isEmpty ? '' : '$start$text';
}

final RegExp _fence = RegExp(r'^\s{0,3}(?:```|~~~)');
final RegExp _rule = RegExp(r'^\s{0,3}(?:(?:-\s*){3,}|(?:\*\s*){3,}|=+\s*)$');
final RegExp _bullet = RegExp(r'^([ \t]{0,12})[-*+][ \t]+');
final RegExp _task = RegExp(r'^\[[ xX]\]\s+');
final RegExp _heading = RegExp(r'^\s{0,3}#{1,6}\s+');
final RegExp _quote = RegExp(r'^\s{0,3}(?:>\s?)+');
final RegExp _picture = RegExp(r'!\[[^\]\n]{0,300}\]\([^)\n]{0,2000}\)');
final RegExp _link = RegExp(r'\[([^\]\[\n]{1,500})\]\([^)\n]{0,2000}\)');
final RegExp _bareLink = RegExp(r'<(https?://[^>\s]{1,2000})>');
final RegExp _tag = RegExp(r'</?[A-Za-z][^>\n]{0,300}>');

/// `**word**`, `*word*` and `~~word~~`, but not the star in `2 * 3`.
final RegExp _stars = RegExp(r'\*{1,3}(?=\S)|(?<=\S)\*{1,3}|~~');

/// `_word_` and `__word__`, but not `snake_case`.
final RegExp _underline = RegExp(
  r'(?<![A-Za-z0-9_])_{1,2}([^_\s](?:[^_\n]{0,300}[^_\s])?)_{1,2}(?![A-Za-z0-9_])',
);

final RegExp _escaped = RegExp(r'\\([\\`*_{}\[\]()#+\-.!>~|])');

/// The few entities people write; `&amp;` last, or `&amp;lt;` would come out
/// as `<`.
const Map<String, String> _entities = {
  '&nbsp;': ' ',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&amp;': '&',
};
