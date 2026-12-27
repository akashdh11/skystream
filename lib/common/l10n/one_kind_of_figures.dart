import 'package:intl/intl.dart' show DateFormat;
import 'package:intl/number_symbols.dart' show NumberSymbols;
import 'package:intl/number_symbols_data.dart' show numberFormatSymbols;

/// The app's languages whose numbers and dates package:intl writes in figures
/// of their own: Assamese, Bengali and Marathi. A test compares them with
/// intl's own list.
const List<String> _languagesWithOwnFigures = ['as', 'bn', 'mr'];

/// Writes every number and date of the app in the figures 0 to 9.
///
/// Most of the app's figures are those in any language: a player's clock,
/// 1080p, S1 E4, and every count that stands in a text as it is. In three
/// languages the dates, sizes and percentages came in other figures beside
/// them, two kinds in one line. The people who translated version 2 wrote 0 to
/// 9 in all three.
///
/// Only the figures change: the names of the months, the groups of a long
/// number and its signs stay the language's own. Called once, before the first
/// text.
void useOneKindOfFigures() {
  for (final language in _languagesWithOwnFigures) {
    DateFormat.useNativeDigitsByDefaultFor(language, false);
    final own = numberFormatSymbols[language]!;
    numberFormatSymbols[language] = NumberSymbols(
      NAME: own.NAME,
      DECIMAL_SEP: own.DECIMAL_SEP,
      GROUP_SEP: own.GROUP_SEP,
      PERCENT: own.PERCENT,
      ZERO_DIGIT: '0',
      PLUS_SIGN: own.PLUS_SIGN,
      MINUS_SIGN: own.MINUS_SIGN,
      EXP_SYMBOL: own.EXP_SYMBOL,
      PERMILL: own.PERMILL,
      INFINITY: own.INFINITY,
      NAN: own.NAN,
      DECIMAL_PATTERN: own.DECIMAL_PATTERN,
      SCIENTIFIC_PATTERN: own.SCIENTIFIC_PATTERN,
      PERCENT_PATTERN: own.PERCENT_PATTERN,
      CURRENCY_PATTERN: own.CURRENCY_PATTERN,
      DEF_CURRENCY_CODE: own.DEF_CURRENCY_CODE,
    );
  }
}
