/// Reading a size out of what an indexer, an add-on or a scraper wrote.
library;

import 'package:meta/meta.dart' show visibleForTesting;

/// A size as indexers, add-ons and scrapers write it: `2.1 GB`, `2,1GiB`,
/// `700 mb`, and `1.4 Go` or `700 Mo` in French. The digits are bounded, so the
/// scan stays linear in the text.
///
/// Never in KB: no film is that small, and a `512kb` in a file's name is its bit
/// rate, as `8 Mb/s` is. `2.1 GB/Seeds 12` and `1.4GB/S:12` are sizes.
final RegExp _size = RegExp(
  r'(?<![\d.,])(\d{1,6}(?:[.,]\d{1,3})?)\s*(?:([mgt])i?b|([gm])o)\b'
  r'(?!\s*/\s*s(?:ec)?\b(?!\s*[:=]))',
  caseSensitive: false,
);

/// A number whose comma parts thousands, `1,234`, unless its unit is large.
final RegExp _thousands = RegExp(r'^[1-9]\d{0,2},\d{3}$');

/// How many texts [bytesOfText] read on this isolate, for tests: a link's size
/// is read when its stream is made, and never after.
@visibleForTesting
int debugSizesRead = 0;

/// The first size [text] names, in bytes, or null when it names none.
///
/// Each unit is 1,024 of the one below it, whether it is written GB or GiB:
/// add-ons and scrapers count so, and the sources list writes sizes so, and a
/// size is then shown as it was written.
///
/// A comma is a decimal's (`2,1 GB`), but `1,234 MB` is 1,234 of them: no film
/// is that small.
int? bytesOfText(String text) => sizeIn(text)?.bytes;

/// [bytesOfText], with where the size stands in [text]: from `start` up to
/// `end`, for whoever takes it out of a name.
({int bytes, int start, int end})? sizeIn(String text) {
  assert(() {
    debugSizesRead++;
    return true;
  }(), 'counts the texts read');
  final match = _size.firstMatch(text);
  if (match == null) return null;
  final number = match[1]!;
  final letter = (match[2] ?? match[3]!).toLowerCase();
  final inThousands = letter == 'm' && _thousands.hasMatch(number);
  final value = double.parse(number.replaceAll(',', inThousands ? '' : '.'));
  final unit = switch (letter) {
    'm' => 1024 * 1024,
    'g' => 1024 * 1024 * 1024,
    _ => 1024 * 1024 * 1024 * 1024,
  };
  final bytes = (value * unit).round();
  return bytes == 0 ? null : (bytes: bytes, start: match.start, end: match.end);
}
