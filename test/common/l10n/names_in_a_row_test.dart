// The comma between names on a page: each language's own.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  const names = ['Alpha', 'Beta', 'Gamma'];

  test('names have the comma of the language between them', () {
    final others = <String>{};
    for (final locale in AppLocalizations.supportedLocales) {
      final row = namesInARow(lookupAppLocalizations(locale), names);
      switch (locale.languageCode) {
        case 'zh' || 'ja':
          expect(row, 'Alpha、Beta、Gamma', reason: '$locale');
        case 'ar' || 'ur':
          expect(row, 'Alpha، Beta، Gamma', reason: '$locale');
        default:
          expect(row, 'Alpha, Beta, Gamma', reason: '$locale');
          others.add(locale.languageCode);
      }
    }
    // Hebrew goes from right to left, and writes the comma that English does.
    expect(others, containsAll(['en', 'he', 'hi', 'kn', 'ko']));
  });

  test('the parts of a sentence have the same one, but in Chinese', () {
    const parts = ['one', 'two'];
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      expect(
        partsInARow(l10n, parts),
        locale.languageCode == 'zh' ? 'one，two' : namesInARow(l10n, parts),
        reason: '$locale',
      );
    }
  });

  test('one name stands alone, and none is empty', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      expect(namesInARow(l10n, const ['Alpha']), 'Alpha', reason: '$locale');
      expect(namesInARow(l10n, const []), isEmpty, reason: '$locale');
    }
  });
}
