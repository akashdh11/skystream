import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:intl/intl.dart' show DateFormat;
import 'package:skystream/common/l10n/clock_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  setUpAll(initializeDateFormatting);

  final morning = DateTime(2026, 12, 28, 7, 30);
  final evening = DateTime(2026, 12, 28, 19, 30);

  test('no language writes half a day as a single Latin letter', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final name = '$locale';
      for (final at in [morning, evening]) {
        final text = clockTextOf(at, name);
        expect(
          text,
          isNot(matches(RegExp(r'(^|[^A-Za-z.])[ap]($|[^A-Za-z.])'))),
          reason: '$name: $text',
        );
      }
    }
  });

  test('the languages with words of their own here still need them', () {
    for (final language in kDayHalves.keys) {
      expect(DateFormat.jm(language).dateSymbols.AMPMS, [
        'a',
        'p',
      ], reason: '$language: intl has words now, so take it off the list');
    }
  });

  test('Kannada has a word for each half, and English is as it was', () {
    expect(clockTextOf(morning, 'kn'), '7:30 ಪೂರ್ವಾಹ್ನ');
    expect(clockTextOf(evening, 'kn'), '7:30 ಅಪರಾಹ್ನ');
    expect(clockTextOf(DateTime(2026, 12, 28), 'kn'), '12:00 ಪೂರ್ವಾಹ್ನ');
    expect(clockTextOf(DateTime(2026, 12, 28, 12), 'kn'), '12:00 ಅಪರಾಹ್ನ');
    expect(clockTextOf(evening, 'en'), '7:30\u202fPM');
  });

  test('a language that counts to 24 keeps to it, and so does a device', () {
    expect(clockTextOf(evening, 'pl'), '19:30');
    for (final language in ['en', 'kn', 'ur']) {
      expect(clockTextOf(evening, language, use24Hours: true), '19:30');
    }
  });
}
