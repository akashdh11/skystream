// The name of a season outside the title's page: the player's Episodes tab says
// what the page's chips say.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show SeasonName;
import 'package:skystream/common/l10n/season_text.dart';
import 'package:skystream/features/title/presentation/title_words.dart'
    show seasonTextsOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// One of every kind that a provider sends.
const _sent = [
  SeasonName(season: 1, name: 'Floodline', displaySeason: 1),
  SeasonName(season: 2, name: ' The Valley '),
  SeasonName(season: 3, displaySeason: 1),
  SeasonName(season: 4, name: 'Season 4', displaySeason: 4),
  SeasonName(season: 5, name: '  ', displaySeason: 2),
  SeasonName(season: 6, name: 'Part 14', displaySeason: 4),
  SeasonName(season: 7, name: 'Part 07', displaySeason: 7),
  SeasonName(season: 8, name: 'Extras', displaySeason: 0),
  SeasonName(season: 9, name: 'Specials', displaySeason: 0),
  // Sent twice: the last one counts.
  SeasonName(season: 10, name: 'First'),
  SeasonName(season: 10, name: 'Second'),
];

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test("a season goes by its provider's name, with the number it gave", () {
    expect(
      [for (var n = 1; n <= 11; n++) seasonTextOf(n, en, sent: _sent)],
      [
        'Season 1: Floodline',
        'The Valley',
        'Season 1',
        'Season 4',
        'Season 2',
        'Season 4: Part 14',
        'Part 07',
        'Extras',
        'Specials',
        'Second',
        'Season 11',
      ],
    );
    expect(seasonTextOf(1, en), 'Season 1');
  });

  // The page has a copy of this rule in its own files, which knows TMDB's names
  // too.
  test("it is what the title's page says, in en, hi and kn", () {
    for (final language in const ['en', 'hi', 'kn']) {
      final l10n = lookupAppLocalizations(Locale(language));
      final numbers = [for (var n = 0; n <= 11; n++) n];
      expect({
        for (final n in numbers) n: seasonTextOf(n, l10n, sent: _sent),
      }, seasonTextsOf(numbers, l10n, sent: _sent));
    }
  });
}
