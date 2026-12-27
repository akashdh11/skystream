import 'dart:ui' show Locale;

/// [text] in capitals, for what the design sets in caps: an eyebrow, a badge,
/// and the title that stands in for artwork that is not there (Appendix A, §7).
///
/// It is the one place that does it. A widget that wants capitals calls this
/// and never `toUpperCase()`, so that the rule, and a better one for a language
/// that needs it, has a single home (1F Ruling 7). A script that has no case,
/// as Devanagari and Kannada have none, comes back as it was.
///
/// [locale] is the language [text] is in, which a widget that says a text of
/// the app's has from `Localizations.maybeLocaleOf`. In Turkish and
/// Azerbaijani an i keeps its dot (İ), and Greek capitals have no accent. A
/// film's own title is given without one, because nobody says which language it
/// is in: "Titanic" has no dots in Turkish either.
String nfCaps(String text, {Locale? locale}) => switch (locale?.languageCode) {
  'tr' || 'az' => text.replaceAll('i', 'İ').toUpperCase(),
  'el' => _greek(text),
  _ => text.toUpperCase(),
};

const _accented = {
  'Ά': 'Α',
  'Έ': 'Ε',
  'Ή': 'Η',
  'Ί': 'Ι',
  'Ό': 'Ο',
  'Ύ': 'Υ',
  'Ώ': 'Ω',
};

/// Two vowels of which the accent alone said that they are spoken apart: άι.
final _apart = RegExp('([ΆΈΌ])([ΙΥ])');

/// "Ή", the word for "or", which keeps its accent, or it would read as the
/// article; and every other capital with one.
final _marked = RegExp(r'(?<!\p{L})(Ή)(?!\p{L})|[ΆΈΉΊΌΎΏ]', unicode: true);

String _greek(String text) => text
    // Small letters with both signs, whose capital Dart makes of two.
    .replaceAll('ΐ', 'Ϊ')
    .replaceAll('ΰ', 'Ϋ')
    .toUpperCase()
    .replaceAllMapped(
      _apart,
      (vowels) => '${_accented[vowels[1]]}${vowels[2] == 'Ι' ? 'Ϊ' : 'Ϋ'}',
    )
    .replaceAllMapped(_marked, (letter) => letter[1] ?? _accented[letter[0]]!);
