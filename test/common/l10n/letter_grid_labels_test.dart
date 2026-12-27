// Plan 3T (Task 3T-6; Rulings 3T-4 and 3T-15): the letter grid's labels, what
// a screen reader calls its five action keys. The kit takes no app string, so
// the app builds them, in one place (`letterGridLabels`), for Search's page:
// Space, Backspace and Keyboard from the grid's own keys, Clear from the
// field's × (`searchClearQuery`), and Search from the app's `search`. Each is
// read in English and in Hindi, against its key and against its words, so a
// label read from a neighbour's key fails.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/l10n/letter_grid_labels.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  test("letterGridLabels builds the grid's five labels from letterGridSpace, "
      'letterGridBackspace, searchClearQuery, letterGridKeyboard and '
      'search', () async {
    for (final (locale, words) in [
      (
        'en',
        ['Space', 'Backspace', 'Clear search', 'System keyboard', 'Search'],
      ),
      ('hi', ['स्पेस', 'बैकस्पेस', 'खोज साफ़ करें', 'सिस्टम कीबोर्ड', 'खोजें']),
    ]) {
      final l10n = await AppLocalizations.delegate.load(Locale(locale));
      final labels = letterGridLabels(l10n);
      expect(labels.space, l10n.letterGridSpace, reason: '$locale: Space');
      expect(
        labels.backspace,
        l10n.letterGridBackspace,
        reason: '$locale: Backspace',
      );
      expect(labels.clear, l10n.searchClearQuery, reason: '$locale: Clear');
      expect(
        labels.keyboard,
        l10n.letterGridKeyboard,
        reason: '$locale: Keyboard',
      );
      expect(labels.submit, l10n.search, reason: '$locale: Search');
      // The words themselves, in the keys' order: five labels, no two alike.
      expect(
        [
          labels.space,
          labels.backspace,
          labels.clear,
          labels.keyboard,
          labels.submit,
        ],
        words,
        reason: locale,
      );
    }
  });
}
