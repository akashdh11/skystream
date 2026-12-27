import 'dart:io';

// What was typed, as the port wants it. What is wrong with it is a
// FormatException that says where, but never quotes it: it can be a secret.

/// [text] as an address, or as the path of a file on this computer.
Uri addressOf(String text) {
  final typed = text.trim();
  if (typed.isEmpty) throw const FormatException('There is no address.');
  // `C:` is no scheme. Windows copies a path in quotes.
  if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]+:').hasMatch(typed)) {
    return File(typed.replaceAll('"', '')).absolute.uri;
  }
  return Uri.tryParse(typed) ??
      (throw const FormatException('The address is none.'));
}

/// The pairs in [lines], each `name: value` with a name like [name].
Map<String, String> pairsOf(String field, List<String> lines, RegExp name) {
  final pairs = <String, String>{};
  for (final (index, line) in lines.indexed) {
    if (line.trim().isEmpty) continue;
    final colon = line.indexOf(':');
    final key = colon < 0 ? '' : line.substring(0, colon).trim();
    if (!name.hasMatch(key)) {
      throw FormatException('$field, line ${index + 1}: no `name: value`.');
    }
    pairs[key] = line.substring(colon + 1).trim();
  }
  return pairs;
}

/// Null when nothing was typed.
Duration? secondsOf(String field, String text) {
  if (text.trim().isEmpty) return null;
  final seconds = double.tryParse(text);
  if (seconds == null || seconds < 0 || !seconds.isFinite) {
    throw FormatException('$field: that is no number of seconds.');
  }
  return Duration(milliseconds: (seconds * 1000).round());
}

/// The words of [text], with spaces or commas between them.
List<String> wordsOf(String text) =>
    text.split(RegExp('[ ,]+')).where((it) => it.isNotEmpty).toList();

/// Null when nothing was typed.
String? textOf(String text) => text.trim().isEmpty ? null : text.trim();
