import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/settings/rows/subtitle_choices.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  test('names an offered colour, and says any other by its number', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(subtitleColorLabel(l10n, 0xFFFFFFFF), 'White');
    expect(subtitleColorLabel(l10n, 0xFFFFEB3B), 'Yellow');
    expect(subtitleColorLabel(l10n, 0xFFFF8800), '#FF8800');
  });
}
