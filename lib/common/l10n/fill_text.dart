import 'package:intl/intl.dart' show Intl, NumberFormat;

/// A text of a language's file with its [places] filled, in the language that
/// [locale] names.
///
/// [text] is a string, or a list of what stands in it one after another, as
/// tool/src/texts.dart writes it. Amounts, words and numbers go through `intl`
/// as they do in gen-l10n's classes.
String fillText(Object text, List<Object> places, String locale) {
  if (text is String) return text;
  final filled = StringBuffer();
  for (final part in text as List<Object?>) {
    filled.write(switch (part) {
      final String words => words,
      final int place => places[place],
      {'number': final int place} => NumberFormat.decimalPattern(
        locale,
      ).format(places[place]),
      {'plural': final int place, 'other': final Object other} => fillText(
        Intl.pluralLogic<Object>(
          places[place] as num,
          locale: locale,
          zero: part['zero'],
          one: part['one'],
          two: part['two'],
          few: part['few'],
          many: part['many'],
          other: other,
        ),
        places,
        locale,
      ),
      {'select': final int place, 'cases': final Map<String, Object?> cases} =>
        fillText(
          Intl.selectLogic<Object?>(places[place], cases)!,
          places,
          locale,
        ),
      _ => throw StateError('No part of a text: ${part.runtimeType}'),
    });
  }
  return filled.toString();
}
