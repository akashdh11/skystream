import 'dart:typed_data';

/// What an answer is that is not what was asked for, told by its own bytes
/// (plan 6C-2): a server's content type says little, for a page is served as
/// JSON and JSON as plain text.
enum ExtensionAnswerShape {
  /// Nothing, or white space alone.
  empty,

  /// A web page: a login, a site's own page, a check.
  page,

  /// It opens as JSON does, with `{` or `[` and what may stand after it, or
  /// is cut there.
  json,

  /// Any other file.
  other,
}

/// The shape of the answer [body], the whole of it or its head.
///
/// Byte-order marks and white space before the first character are passed
/// over. A README may open with a bracket too, a badge's or a link's, and is no
/// JSON. A page opens with one of a page's own tags, or names itself one
/// (`<html`, `<!doctype html`) in its first [_headBytes], past a notice a
/// server wrote above it say; XML that does neither, a feed say, is no page.
ExtensionAnswerShape answerShapeOf(Uint8List body) {
  var at = 0;
  while (at < body.length && _skipped(body[at])) {
    at++;
  }
  if (at == body.length) return ExtensionAnswerShape.empty;
  final head = String.fromCharCodes([
    for (final byte in body.skip(at).take(_headBytes))
      // A text of two bytes a character has a zero in each of these.
      if (byte != 0) byte,
  ]);
  if (_opensJson.hasMatch(head)) return ExtensionAnswerShape.json;
  return _opensPage.hasMatch(head) || _namesPage.hasMatch(head)
      ? ExtensionAnswerShape.page
      : ExtensionAnswerShape.other;
}

/// A list's bracket and then a value or its end, or an object's and then a
/// name or its end; or nothing after it, or a word of JSON's begun, where the
/// file ends or what is looked at of it does.
final RegExp _opensJson = RegExp(
  r'^(?:\[[ \t\r\n]*(?:$|[\]\[{"0-9-]|(?:true|false|null)\b'
  r'|(?:t|tr|tru|f|fa|fal|fals|n|nu|nul)$)'
  r'|\{[ \t\r\n]*(?:$|["}]))',
);

/// The tags the MIME sniffing standard takes for a page's, and more that a page
/// may open with; a comment is one of them there.
final RegExp _opensPage = RegExp(
  r'^<(?:!--|(?:html|head|body|title|meta|link|base|style|script|noscript'
  r'|iframe|h[1-6]|div|span|p|a|b|br|font|center|table|form|img|pre|header'
  r'|main|section)(?=[\s/>]|$))',
  caseSensitive: false,
);

final RegExp _namesPage = RegExp('<html|<!doctype html', caseSensitive: false);

/// How much of an answer is looked at.
const int _headBytes = 4096;

/// White space, a byte of a byte-order mark (UTF-8's or UTF-16's), or the zero
/// beside a character of UTF-16. No text opens with one of these otherwise.
bool _skipped(int byte) =>
    byte == 0x20 ||
    byte >= 0x09 && byte <= 0x0D ||
    byte == 0xEF ||
    byte == 0xBB ||
    byte == 0xBF ||
    byte == 0xFE ||
    byte == 0xFF ||
    byte == 0x00;
