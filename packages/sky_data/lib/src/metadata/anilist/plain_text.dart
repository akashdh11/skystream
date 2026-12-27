/// [html], a description as AniList writes one, as plain text (plan 3A, Ruling
/// 3A-22, as Ruling 3A-46 amends it; Review Focus 5):
/// - a `<br>`, a `<p>` or a `</p>`, in any case, with any slash (`<br/>`,
///   `<BR />`, `</br>`) and with or without attributes, becomes a newline, as
///   v2's cleaning made them; any other tag is removed, as is a comment;
/// - then `&amp;`, `&lt;`, `&gt;` and `&quot;`; `&apos;`, `&nbsp;`, `&ndash;`,
///   `&mdash;`, `&hellip;`, `&lsquo;`, `&rsquo;`, `&ldquo;` and `&rdquo;`;
///   and a character by its number, `&#N;` or `&#xH;` (`&#39;` and `&#039;`
///   among them), are decoded once, each name in its own case: what a
///   decoding gives is not read again, so `&amp;lt;` is `&lt;`, and an
///   encoded tag, `&lt;i&gt;`, stays as text;
/// - then the spaces, tabs, carriage returns and no-break spaces beside each
///   newline are removed, and three newlines or more become two, so that no
///   more than one line is blank: `<br><br>` and a newline after it give one
///   blank line. Each run of white space is read once, whole, so a long run
///   costs time in its length alone (Ruling 3A-47);
/// - the result is trimmed.
///
/// Text in any script passes whole. Malformed markup neither throws nor leaves
/// a tag: a `<` that no letter, `/` and letter, `!` or `?` follows is text, as
/// in HTML; a quoted value may hold a `>`; and a tag or a comment the text ends
/// inside is removed. What is no entity this decodes, such as `&eacute;`,
/// `&AMP;` or a number that is no character, stays as it is written.
String plainTextOf(String html) => html
    .replaceAllMapped(
      _markup,
      (markup) => _lineBreak.hasMatch(markup[0]!) ? '\n' : '',
    )
    .replaceAllMapped(_entity, _decoded)
    .replaceAllMapped(_whiteRun, _atBreaks)
    .trim();

/// Markup, in the order tried: a comment, `<!-->` and `<!--->` closing one at
/// once, as HTML reads them; a tag, its quoted values whole; a tag with a
/// quote never closed, to its first `>`; a declaration, such as
/// `<!DOCTYPE html>`, or an instruction. Each may run to the end of the text.
final RegExp _markup = RegExp(
  r'<!--(?:-?>|[\s\S]*?(?:-->|$))'
  r'''|</?[A-Za-z](?:[^>"']|"[^"]*"|'[^']*')*(?:>|$)'''
  r'|</?[A-Za-z][^>]*(?:>|$)'
  r'|<[!?][^>]*(?:>|$)',
);

/// Whether a piece of [_markup] is a line break: a tag named `br` or `p`, in
/// any case, opening or closing. `<pre>` and `<param>` are none.
final RegExp _lineBreak = RegExp(
  r'^</?(?:br|p)(?=[\s/>]|$)',
  caseSensitive: false,
);

/// A run of white space, matched whole so that none is read twice: spaces,
/// tabs, carriage returns, newlines and no-break spaces.
final RegExp _whiteRun = RegExp('[ \t\r\n\u00A0]+');

/// [run] with a newline in it as its newlines alone, two at most; one with
/// none as it is written.
String _atBreaks(Match run) => switch ('\n'.allMatches(run[0]!).length) {
  0 => run[0]!,
  1 => '\n',
  _ => '\n\n',
};

/// An entity this decodes: one of [_named], by its exact name, or a character
/// by its number, `&#N;` or `&#xH;`; each with its semicolon.
final RegExp _entity = RegExp(
  '&(?:(amp|lt|gt|quot|apos|nbsp|ndash|mdash|hellip|lsquo|rsquo|ldquo|rdquo)'
  '|#([0-9]+)|#[xX]([0-9A-Fa-f]+));',
);

/// The entities decoded by name: Ruling 3A-22's four, and the nine
/// typographic ones Ruling 3A-46 adds. v2 decoded every HTML5 entity, through
/// a package this one may not add; a name found in AniList's text later is one
/// more entry here, and the pattern's.
const Map<String, String> _named = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': '\u00A0',
  'ndash': '\u2013',
  'mdash': '\u2014',
  'hellip': '\u2026',
  'lsquo': '\u2018',
  'rsquo': '\u2019',
  'ldquo': '\u201C',
  'rdquo': '\u201D',
};

/// What [entity] stands for, or the entity as it is written when its number
/// is no character's.
String _decoded(Match entity) {
  if (entity[1] case final name?) return _named[name]!;
  final decimal = entity[2];
  final code = decimal != null
      ? int.tryParse(decimal)
      : int.tryParse(entity[3]!, radix: 16);
  return code != null && _isCharacter(code)
      ? String.fromCharCode(code)
      : entity[0]!;
}

/// Whether [code] is a character's: from U+0001 to U+10FFFF, but not half of a
/// surrogate pair.
bool _isCharacter(int code) =>
    code >= 0x1 && code <= 0x10FFFF && (code < 0xD800 || code > 0xDFFF);
