/// How a secret is taken out of a text, whatever wrote it there: what the scrubs
/// of a Nuvio run and of a SkyStream plugin share.
library;

import 'dart:convert';

import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder;

/// Whether [value] is a yes or no, or how a script writes that it has none:
/// taken out of a text, it would only garble that.
bool saysNothing(String value) => const {
  'true', 'false', '1', '0', 'yes', 'no', 'on', 'off', //
  'null', 'undefined',
}.contains(value.toLowerCase());

/// [value] as other texts hold it: as it is, percent-encoded the four ways a
/// script can, as HTML, and as Base64. A form too short to tell from any
/// other text is dropped by the search.
Iterable<String> secretFormsOf(String value) sync* {
  yield value;
  try {
    for (final encoded in {
      Uri.encodeComponent(value),
      Uri.encodeQueryComponent(value),
      Uri.encodeFull(value),
    }) {
      yield encoded;
      yield encoded.replaceAllMapped(_percent, (m) => m[0]!.toLowerCase());
    }
    yield const HtmlEscape().convert(value);
    yield* _base64Of(utf8.encode(value));
  } on Object {
    // Half a surrogate pair, which none of them can write.
  }
}

final RegExp _percent = RegExp('%[0-9A-F]{2}');

/// What Base64 writes of [bytes] whatever stands before and after them: a
/// text's first byte can fall on any of three places, and the characters it
/// shares with its neighbours are left out.
Iterable<String> _base64Of(List<int> bytes) sync* {
  for (var before = 0; before < 3; before++) {
    final whole = base64.encode([for (var i = 0; i < before; i++) 0, ...bytes]);
    final inner = whole.substring(
      (before * 8 + 5) ~/ 6,
      (before + bytes.length) * 8 ~/ 6,
    );
    yield inner;
    yield inner.replaceAll('+', '-').replaceAll('/', '_');
  }
}

/// [text] without the words that hold one of [short].
String withoutShortSecrets(String text, List<String> short) {
  var clean = text;
  for (final secret in short) {
    var at = clean.indexOf(secret);
    if (at < 0) continue;
    final out = StringBuffer();
    var from = 0;
    while (at >= 0) {
      var start = at;
      var end = at + secret.length;
      while (start > from && _isWord(clean.codeUnitAt(start - 1))) {
        start--;
      }
      while (end < clean.length && _isWord(clean.codeUnitAt(end))) {
        end++;
      }
      out
        ..write(clean.substring(from, start))
        ..write(_shortMark);
      from = end;
      at = clean.indexOf(secret, from);
    }
    out.write(clean.substring(from));
    clean = out.toString();
  }
  return clean.replaceAll(_shortMark, kRedactedPlaceholder);
}

/// What stands for a word taken out until the last short one is looked for:
/// a character no text has a use for, so that none is found in it.
const String _shortMark = '\uFFFF';

bool _isWord(int unit) =>
    (unit >= 0x30 && unit <= 0x39) ||
    (unit >= 0x41 && unit <= 0x5A) ||
    (unit >= 0x61 && unit <= 0x7A) ||
    (unit >= 0xAA && unit != 0xFFFF);
