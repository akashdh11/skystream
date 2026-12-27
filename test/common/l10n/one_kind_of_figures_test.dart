// Numbers and dates in the figures 0 to 9 in every language of the app, so
// that no line shows two kinds of figures (plan 7E, task 7E-8).
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:skystream/common/l10n/byte_size.dart';
import 'package:skystream/common/l10n/one_kind_of_figures.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  final day = DateTime(2026, 12, 25, 19, 30);

  /// Every kind of number and date that the app writes, in [language].
  List<String> writtenIn(String language) => [
    NumberFormat.decimalPattern(language).format(1234567),
    NumberFormat.decimalPatternDigits(
      locale: language,
      decimalDigits: 1,
    ).format(1.9),
    NumberFormat.percentPattern(language).format(0.37),
    NumberFormat.simpleCurrency(locale: language, name: 'USD').format(89),
    DateFormat.yMMMMd(language).format(day),
    DateFormat.yMMMd(language).format(day),
    DateFormat.MMMd(language).format(day),
    DateFormat.jm(language).format(day),
    DateFormat.Hm(language).format(day),
  ];

  // Any figure that isn't one of 0 to 9.
  final otherFigure = RegExp(r'(?![0-9])\p{Nd}', unicode: true);

  setUpAll(initializeDateFormatting);

  test('without it, three languages of the app have figures of their own, and '
      'with it none has, in any number or date that the app writes', () {
    final languages = [
      for (final locale in AppLocalizations.supportedLocales) '$locale',
    ];
    List<String> withOwnFigures() => [
      for (final language in languages)
        if (NumberFormat.localeExists(language) &&
            writtenIn(language).any(otherFigure.hasMatch))
          language,
    ];
    expect(withOwnFigures(), ['as', 'bn', 'mr']);

    useOneKindOfFigures();

    expect(withOwnFigures(), isEmpty);
  });

  test("the months, a long number's groups and the texts stay the language's "
      'own', () {
    useOneKindOfFigures();

    expect(NumberFormat.decimalPattern('bn').format(1234567), '12,34,567');
    expect(DateFormat.yMMMMd('bn').format(day), '25 ডিসেম্বর, 2026');
    final bengali = lookupAppLocalizations(const Locale('bn'));
    expect(bengali.byteSize(1900 * 1000 * 1000), contains('1.9'));
  });
}
