// What a title's page says of who made it, when, where, and what it cost (plan
// 4D, Task 4D-6).
import 'package:flutter/foundation.dart' show Unicode;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_kind.dart' show TitleKind;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/title/presentation/title_detail_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _hi = lookupAppLocalizations(const Locale('hi'));
final _ar = lookupAppLocalizations(const Locale('ar'));

MultimediaItem _item({int? year, String? imdbId}) => MultimediaItem(
  title: 'Paper Kingdoms',
  url: 'tt0000001',
  posterUrl: '',
  year: year,
  imdbId: imdbId,
);

/// "Status: Released", a line for each detail.
List<String> _rows(
  TitleFacts facts, {
  AppLocalizations? l10n,
  TitleKind kind = TitleKind.film,
  MultimediaItem? item,
}) => [
  for (final TitleDetail(:label, :value) in titleDetailsOf(
    facts,
    item ?? _item(),
    l10n ?? _en,
    kind: kind,
    languageName: languageNameOf,
  ))
    '$label: $value',
];

String? _status(
  String? word, {
  FactsSource source = const TmdbSource(),
  AppLocalizations? l10n,
}) => statusTextOf(word, source, l10n ?? _en);

void main() {
  setUpAll(initializeDateFormatting);

  group('the details', () {
    final film = TitleFacts(
      source: const TmdbSource(),
      status: 'Released',
      releaseDate: DateTime.utc(2026, 3, 6),
      originalLanguage: 'en',
      countries: const ['GB', 'US'],
      budget: 48000000,
      revenue: 212000000,
    );

    test('of a film from TMDB, in the order of the board', () {
      expect(_rows(film), [
        'Status: Released',
        '${_en.releaseDate}: Mar 6, 2026',
        '${_en.originalLanguage}: English',
        '${_en.originCountry}: United Kingdom, United States',
        r'Budget: $48,000,000',
        r'Revenue: $212,000,000',
      ]);
      expect(detailsHeadingOf(TitleKind.film, _en), _en.movieDetails);
    });

    test('of a series: when it first aired', () {
      expect(
        _rows(
          TitleFacts(
            source: const TmdbSource(),
            status: 'Returning Series',
            releaseDate: DateTime.utc(2025, 9, 12),
          ),
          kind: TitleKind.series,
        ),
        ['Status: Returning series', '${_en.firstAirDate}: Sep 12, 2025'],
      );
      expect(detailsHeadingOf(TitleKind.series, _en), _en.showDetails);
    });

    test('of a live channel, which is no film', () {
      expect(detailsHeadingOf(TitleKind.live, _en), _en.titleChannelDetails);
      expect(detailsHeadingOf(TitleKind.live, _hi), 'चैनल विवरण');
    });

    test('of an anime, in words and not in codes', () {
      expect(
        _rows(
          TitleFacts(
            source: const AniListSource(),
            status: 'RELEASING',
            releaseDate: DateTime.utc(2026, 4, 4),
            originalLanguage: 'ja',
            countries: const ['JP'],
          ),
          kind: TitleKind.series,
        ),
        [
          'Status: Ongoing',
          '${_en.firstAirDate}: Apr 4, 2026',
          '${_en.originalLanguage}: Japanese',
          '${_en.originCountry}: Japan',
        ],
      );
    });

    test('of an add-on: what it sends that is said nowhere else', () {
      const facts = TitleFacts(
        source: AddonSource('Cinemeta'),
        releaseText: '2024–2025',
        countries: ['United Kingdom'],
        awards: '2 wins & 5 nominations',
        directors: ['Jane Roe'],
        writers: ['John Doe'],
      );
      expect(_rows(facts, item: _item(year: 2024, imdbId: 'tt9876543')), [
        'Released: 2024–2025',
        '${_en.originCountry}: United Kingdom',
        'Awards: 2 wins & 5 nominations',
        'Add-on: Cinemeta',
        'IMDb ID: tt9876543',
      ]);
      // The year alone stands under the title.
      const plain = TitleFacts(
        source: AddonSource('Cinemeta'),
        releaseText: '2024',
      );
      expect(_rows(plain, item: _item(year: 2024)), ['Add-on: Cinemeta']);
    });

    test('that nobody sent have no row, and money at 0 has none', () {
      expect(
        _rows(
          const TitleFacts(
            source: TmdbSource(),
            status: ' ',
            originalLanguage: 'xx',
            budget: 0,
            revenue: 0,
            awards: '',
          ),
          item: _item(imdbId: 'tt9876543'),
        ),
        isEmpty,
      );
    });

    test('in Hindi: the date, and money with its groups', () {
      expect(_rows(film, l10n: _hi), [
        'स्थिति: रिलीज़ हो चुकी है',
        'रिलीज़ की तारीख: 6 मार्च 2026',
        'मूल भाषा: English',
        'मूल देश: United Kingdom, United States',
        r'बजट: $4,80,00,000',
        r'राजस्व: $21,20,00,000',
      ]);
    });

    test('a language or a country without a name here keeps its code', () {
      expect(
        _rows(
          const TitleFacts(
            source: TmdbSource(),
            originalLanguage: 'qq',
            countries: ['ZZ'],
          ),
        ),
        ['${_en.originalLanguage}: QQ', '${_en.originCountry}: ZZ'],
      );
      expect(
        _rows(const TitleFacts(source: TmdbSource(), originalLanguage: 'cn')),
        ['${_en.originalLanguage}: Cantonese'],
      );
    });
  });

  group('where it stands', () {
    test('has a text for every word of TMDB', () {
      expect(
        {
          for (final word in [
            'Rumored',
            'Planned',
            'In Production',
            'Post Production',
            'Released',
            'Canceled',
            'Returning Series',
            'Ended',
            'Pilot',
          ])
            word: _status(word, l10n: _hi),
        },
        {
          'Rumored': 'अफ़वाह',
          'Planned': 'योजना में',
          'In Production': 'निर्माणाधीन',
          'Post Production': 'पोस्ट-प्रोडक्शन',
          'Released': 'रिलीज़ हो चुकी है',
          'Canceled': 'रद्द',
          'Returning Series': 'सीरीज़ जारी है',
          'Ended': 'समाप्त',
          'Pilot': 'पायलट',
        },
      );
    });

    test('has a text for every word of AniList', () {
      expect(
        [
          for (final word in [
            'FINISHED',
            'RELEASING',
            'NOT_YET_RELEASED',
            'CANCELLED',
            'HIATUS',
          ])
            _status(word, source: const AniListSource()),
        ],
        ['Completed', 'Ongoing', 'Not out yet', 'Canceled', 'On hiatus'],
      );
    });

    test('shows a word that nobody knows yet, but not in capitals', () {
      expect(_status('IN_LIMBO'), 'In limbo');
      expect(_status('paused'), 'Paused');
      expect(_status(null), isNull);
    });
  });

  group('the credits', () {
    List<String> credits(
      TitleFacts facts, {
      TitleKind kind = TitleKind.film,
      AppLocalizations? l10n,
    }) => [
      for (final credit in creditsOf(facts, l10n ?? _en, kind: kind))
        credit.lineOn(l10n ?? _en),
    ];

    test('name a film\'s director and a series\' creator', () {
      const facts = TitleFacts(
        source: TmdbSource(),
        directors: ['Jane Roe'],
        creators: ['John Doe', 'Ann Poe'],
        writers: ['Max Moe'],
      );
      expect(credits(facts), ['Director: Jane Roe']);
      expect(credits(facts, kind: TitleKind.series), [
        'Creator: John Doe, Ann Poe',
      ]);
    });

    test('name an add-on\'s director and writer', () {
      expect(
        credits(
          const TitleFacts(
            source: AddonSource('Cinemeta'),
            directors: ['Jane Roe'],
            writers: ['Max Moe'],
          ),
          kind: TitleKind.series,
        ),
        ['Director: Jane Roe', 'Writer: Max Moe'],
      );
    });

    test('are the first of the details where they have no line', () {
      const facts = TitleFacts(
        source: AddonSource('Cinemeta'),
        directors: ['Jane Roe'],
        writers: ['Max Moe'],
      );
      expect(
        [
          for (final detail in titleDetailsOf(
            facts,
            _item(),
            _en,
            kind: TitleKind.film,
            languageName: languageNameOf,
            credits: creditsOf(facts, _en, kind: TitleKind.film),
          ))
            '${detail.label}: ${detail.value}',
        ],
        ['Director: Jane Roe', 'Writer: Max Moe', 'Add-on: Cinemeta'],
      );
    });

    test('count the others from the fourth name on, each name once', () {
      List<String> of(List<String> names) =>
          credits(TitleFacts(source: const TmdbSource(), directors: names));
      expect(of(['A', 'B', ' B ', 'C', '']), ['Director: A, B, C']);
      expect(of(['A', 'B', 'C', 'D']), ['Director: A, B and 2 others']);
      expect(of(['', ' ']), isEmpty);
    });

    test('and the countries have the comma of the language between them', () {
      final zh = lookupAppLocalizations(const Locale('zh'));
      const facts = TitleFacts(
        source: TmdbSource(),
        directors: ['A', 'B', 'C', 'D'],
        countries: ['US', 'XX'],
      );
      expect(credits(facts, l10n: zh).single, contains('A、B'));
      expect(
        titleDetailsOf(
          facts,
          _item(),
          zh,
          kind: TitleKind.film,
          languageName: languageNameOf,
        ).singleWhere((it) => it.kind == DetailKind.country).value,
        allOf(contains('、'), isNot(contains(','))),
      );
    });

    test('keep a name\'s own direction in Arabic', () {
      final line = credits(
        const TitleFacts(source: TmdbSource(), directors: ['Jane Roe']),
        l10n: _ar,
      ).single;
      expect(line, contains('${Unicode.FSI}Jane Roe${Unicode.PDI}'));
    });
  });
}
