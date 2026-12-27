// The facts of a title: which, in what order, and what a screen reader hears
// (plan 4B, 4B-R12).
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFact;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/title_facts.dart'
    show AddonSource, FactsSource, SeasonFacts, TitleFacts, TmdbSource;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/title_facts.dart'
    show titleFactsOf;
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/sources_fakes.dart';
import 'support/title_fakes.dart' show episodesOf;

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  /// What each says: the score in stars, and what is quieter than the rest in brackets.
  List<String> said(List<NfFact> facts) => [
    for (final NfFact(:text, :strong, :aside) in facts)
      strong
          ? '*$text*'
          : aside
          ? '[$text]'
          : text,
  ];

  BrowseItem card({MultimediaContentType? type, int? year, double? score}) =>
      BrowseItem(
        title: 'Hollow Peak',
        target: targetOf(skyLoaded()).target,
        type: type,
        year: year,
        score: score,
      );

  LoadedTitle loaded({
    MultimediaContentType type = MultimediaContentType.series,
    int? year = 2026,
    ShowStatus status = ShowStatus.ongoing,
    int? minutes = 48,
    double? score = 7.8,
    String? rating = 'TV-14',
    String? policy = 'VPN Recommended',
    bool isAdult = true,
  }) => LoadedTitle(
    MultimediaItem(
      title: 'Hollow Peak',
      url: 'https://site.test/title',
      posterUrl: '',
      contentType: type,
      year: year,
      status: status,
      duration: minutes,
      score: score,
      contentRating: rating,
      playbackPolicy: policy,
      isAdult: isAdult,
    ),
    skyLoaded().origin,
  );

  List<String> of({
    String? source = 'Nimbus',
    BrowseItem? card,
    LoadedTitle? title,
  }) => said(titleFactsOf(l10n, source: source, card: card, title: title));

  const all = [
    '2026',
    'Ongoing',
    '48 min',
    'TV-14',
    'VPN Recommended',
    '18+',
    '*7.8*',
    '[Nimbus]',
  ];

  test('all of them, in their order', () {
    expect(of(title: loaded()), all);
  });

  test("an add-on's score is IMDb's, and says so", () {
    List<String> from(FactsSource source) {
      final LoadedTitle(:item, :origin) = loaded();
      return of(
        title: LoadedTitle(item, origin, facts: TitleFacts(source: source)),
      );
    }

    expect(from(const AddonSource('Cinemeta')), contains('*7.8 IMDb*'));
    expect(from(const TmdbSource()), contains('*7.8*'));
  });

  test(
    'what the card knew comes first, and the title adds the rest after, where '
    'it comes from last of all',
    () {
      final knew = card(
        type: MultimediaContentType.series,
        year: 2026,
        score: 7.8,
      );
      // Where it comes from waits for what may still stand before it.
      expect(of(source: null, card: knew), all.take(1));
      expect(of(card: knew, title: loaded()), all);
      // The title has another year: what shows stays.
      expect(of(card: knew, title: loaded(year: 2025)), all);
    },
  );

  test('that it is live, and no other type', () {
    LoadedTitle with3(MultimediaContentType type) => LoadedTitle(
      loaded(type: type).item.copyWith(episodes: episodesOf(3)),
      loaded().origin,
    );
    final (movie, series, live) = (
      MultimediaContentType.movie,
      MultimediaContentType.series,
      MultimediaContentType.livestream,
    );
    // What the card said, what the title says of itself, and what comes first.
    for (final (knew, says, first) in [
      (live, null, 'Live'),
      (live, live, 'Live'),
      (movie, live, 'Live'),
      (null, live, 'Live'),
      // The title shows the card to be wrong.
      (live, series, '2026'),
      (series, null, '2026'),
      (series, series, '2026'),
      (null, movie, '2026'),
    ]) {
      expect(
        of(
          card: card(type: knew, year: 2026),
          title: says == null ? null : with3(says),
        ).first,
        first,
        reason: '$knew, $says',
      );
    }
  });

  test('the card\'s score shows with the title, when that has none', () {
    expect(of(card: card(score: 6.4)), ['[Nimbus]']);
    expect(
      of(card: card(score: 6.4), title: loaded(score: null)),
      contains('*6.4*'),
    );
  });

  test('none of what was not sent, or makes no sense', () {
    for (final rating in [null, '', '  ']) {
      expect(
        of(
          source: null,
          title: loaded(
            type: MultimediaContentType.other,
            year: 0,
            status: ShowStatus.unknown,
            minutes: 0,
            score: 0,
            rating: rating,
            policy: rating ?? 'none',
            isAdult: false,
          ),
        ),
        isEmpty,
      );
    }
    expect(of(title: loaded(policy: 'None')), isNot(contains('None')));
  });

  test(
    'a run status for a series and an anime alone, and never "upcoming"',
    () {
      for (final (type, status, shows) in [
        (MultimediaContentType.anime, ShowStatus.completed, 'Completed'),
        (MultimediaContentType.movie, ShowStatus.completed, null),
        (MultimediaContentType.series, ShowStatus.upcoming, null),
      ]) {
        expect(
          of(
            title: loaded(
              type: type,
              status: status,
              rating: null,
              policy: null,
              isAdult: false,
            ),
          ),
          ['2026', ?shows, '48 min', '*7.8*', '[Nimbus]'],
        );
      }
    },
  );

  test('a runtime, and a screen reader hears it in full', () {
    expect(
      [
        for (final minutes in [48, 60, 134]) runtimeTextOf(minutes, l10n),
      ],
      ['48 min', '1 h', '2 h 14 min'],
    );
    final facts = titleFactsOf(l10n, source: null, card: null, title: loaded());
    expect(
      [for (final fact in facts) ?fact.semanticLabel],
      ['48 minutes', 'Rated 7.8'],
    );
  });

  group('how many episodes it has (DET-04)', () {
    Episode episode(int number, {int season = 1, DubStatus? dub}) => Episode(
      name: 'Episode $number',
      url: 'https://site.test/$season/$number/${dub?.name}',
      season: season,
      episode: number,
      dubStatus: dub ?? DubStatus.none,
    );
    LoadedTitle series(List<Episode> episodes) =>
        skyLoaded(type: MultimediaContentType.series, episodes: episodes);
    String? count(LoadedTitle title) => said(
      titleFactsOf(
        l10n,
        source: null,
        card: null,
        title: title,
        hasCount: true,
      ),
    ).where((fact) => fact.contains('Episode')).firstOrNull;

    test('all of its seasons; one in Sub and in Dub once', () {
      expect(
        count(
          series([
            for (var number = 1; number <= 12; number++) ...[
              episode(number, dub: DubStatus.subbed),
              if (number <= 6) episode(number, dub: DubStatus.dubbed),
            ],
            for (var number = 1; number <= 12; number++)
              episode(number, season: 2),
          ]),
        ),
        '24 Episodes',
      );
    });

    test("a TMDB series' are TMDB's, without the Specials", () {
      final loaded = tmdbLoaded(kind: TmdbKind.tv, seasons: const [1, 2, 0]);
      expect(count(loaded), isNull);
      expect(
        count(
          LoadedTitle(
            loaded.item,
            loaded.origin,
            facts: const TitleFacts(
              source: TmdbSource(),
              seasons: [
                SeasonFacts(1, episodeCount: 10),
                SeasonFacts(2, episodeCount: 8),
                SeasonFacts(0, episodeCount: 3),
              ],
            ),
          ),
        ),
        '18 Episodes',
      );
    });

    test('none of a film, and none unless it is asked for', () {
      expect(count(skyLoaded()), isNull);
      expect(
        of(title: series([episode(1), episode(2)])),
        isNot(contains(contains('Episodes'))),
      );
    });
  });
}
