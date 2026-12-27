/// What the app tells of the words a CloudStream plugin or its engine fails
/// with (plan 6D-4a). Not exported.
library;

import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder, redactAndCut;

/// How much of such a text is read: its first 4 KiB. The engine sends a
/// plugin's words at any length, and they are cleaned on the UI's isolate.
const int _window = 4 * 1024;

final RegExp _space = RegExp(r'\s');

/// [text], a plugin's or the engine's own words, as the app may show, keep and
/// log them: its first 4 KiB, never cut inside a surrogate pair, through
/// [scrub], redacted, then cut to [max] characters ([redactAndCut]).
///
/// What stands after the window is told nowhere; nor is the word its end runs
/// through, since half of a secret isn't known for one. With no word before
/// that, only [kRedactedPlaceholder] is told.
String cloudStreamWords(
  String text, {
  int max = 500,
  String Function(String text)? scrub,
}) {
  if (text.length <= _window) return redactAndCut(text, max: max, scrub: scrub);
  final high = (text.codeUnitAt(_window - 1) & 0xFC00) == 0xD800;
  final read = text.substring(0, high ? _window - 1 : _window);
  // Scrubbed as the window ends: the start of a typed text is known there.
  final clean = scrub == null ? read : scrub(read);
  final end = clean.lastIndexOf(_space);
  final words = end < 0 ? '' : clean.substring(0, end).trimRight();
  return words.isEmpty ? kRedactedPlaceholder : redactAndCut(words, max: max);
}
