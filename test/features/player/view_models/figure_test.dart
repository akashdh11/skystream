// A figure with a sign or a unit, in the languages that are read from right to
// left. How it is drawn there is in the tests of what draws it.
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/figure.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  test('is itself in a language that is read from left to right', () {
    for (final locale in ['en', 'hi', 'kn', 'ja']) {
      final l10n = lookupAppLocalizations(Locale(locale));
      expect(figure('+15s (31:19)', l10n), '+15s (31:19)');
    }
  });

  test('is one piece in every other, and nothing else is added to it', () {
    for (final locale in AppLocalizations.supportedLocales.where(
      (locale) => const ['ar', 'he', 'fa', 'ur'].contains(locale.languageCode),
    )) {
      final held = figure('+15s (31:19)', lookupAppLocalizations(locale));
      expect(held.runes.first, 0x2066, reason: '$locale');
      expect(held.runes.last, 0x2069, reason: '$locale');
      expect(held.substring(1, held.length - 1), '+15s (31:19)');
    }
  });
}
