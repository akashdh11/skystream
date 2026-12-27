// What an episode's menu offers and what it is called (plan 4E, Task 4E-3;
// 4E-R1). What each pick does is title_episode_menu_test.dart's.
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:nightfall/nightfall.dart' show NfMenuAction;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/downloads/download_look.dart';
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin, TitleOrigin;
import 'package:skystream/features/title/application/title_marks.dart'
    show EpisodesMarked;
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/presentation/episode_menu.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import 'support/download_support.dart';
import 'support/episode_card_support.dart';
import 'support/sources_fakes.dart';

void main() {
  setUpAll(initializeDateFormatting);

  List<NfMenuAction<EpisodeAction>> offered(
    EpisodeStanding standing, {
    TitleOrigin? origin,
    bool? plays,
    bool finds = true,
    bool resumes = false,
    bool hasUnwatchedBefore = false,
  }) => episodeActionsOf(
    lookAt(2, standing: standing),
    en,
    origin: origin ?? skyLoaded().origin,
    plays: plays ?? (origin == null || origin is ProviderOrigin),
    finds: finds,
    resumes: resumes,
    hasUnwatchedBefore: hasUnwatchedBefore,
  );

  /// What [actions] are called, without the last: it is Select in every menu.
  List<String> labels(List<NfMenuAction<EpisodeAction>> actions) {
    expect(actions.last.label, 'Select');
    expect(actions.last.value, EpisodeAction.select);
    return [
      for (final action in actions.take(actions.length - 1)) action.label,
    ];
  }

  const watched = 'Mark as watched', unwatched = 'Mark as unwatched';

  test("a provider's episode plays, and has the one mark that changes it", () {
    for (final (standing, resumes, expected) in [
      (const EpisodeUntouched(), false, ['Play', watched]),
      (EpisodeUpcoming(cardDay), false, ['Play', watched]),
      (underWay, true, ['Resume', watched]),
      (const EpisodeLastWatched(), false, ['Play', watched]),
      (const EpisodeWatched(), false, ['Play', unwatched]),
      // Watched, and then begun once more.
      (const EpisodeWatched(), true, ['Resume', unwatched]),
    ]) {
      final actions = offered(standing, resumes: resumes);
      expect(labels(actions), expected, reason: '$standing');
      expect(actions.first.value, EpisodeAction.press);
      expect(actions.every((it) => it.enabled), isTrue);
      expect(actions.any((it) => it.danger), isFalse);
    }
  });

  test('"up to here" is there while one before it is unwatched', () {
    const upTo = 'Mark as watched up to here';
    expect(
      labels(offered(const EpisodeUntouched(), hasUnwatchedBefore: true)),
      ['Play', watched, upTo],
    );
    // It is watched, and the one before it isn't.
    expect(labels(offered(const EpisodeWatched(), hasUnwatchedBefore: true)), [
      'Play',
      unwatched,
      upTo,
    ]);
  });

  test('where a press opens the sources, the first says so', () {
    for (final (origin, expected) in [
      (stremioLoaded().origin, 'Search Stremio add-ons'),
      (tmdbLoaded().origin, 'Search for sources'),
      (aniListLoaded().origin, 'Search for sources'),
    ]) {
      for (final resumes in [false, true]) {
        final actions = offered(
          const EpisodeUntouched(),
          origin: origin,
          resumes: resumes,
        );
        expect(labels(actions), [expected, watched]);
        expect(actions.first.value, EpisodeAction.press);
      }
    }
  });

  test('where a press on a Stremio episode plays, the links of all add-ons are '
      'next', () {
    for (final (resumes, first) in [(true, 'Resume'), (false, 'Play')]) {
      final actions = offered(
        const EpisodeUntouched(),
        origin: stremioLoaded().origin,
        plays: true,
        resumes: resumes,
      );
      expect(labels(actions), [first, 'Search Stremio add-ons', watched]);
      expect(
        [for (final action in actions.take(2)) action.value],
        [EpisodeAction.press, EpisodeAction.searchAddons],
      );
    }
  });

  test('while nobody finds links, no menu offers to look for them', () {
    for (final (plays, first) in [
      (true, ['Play']),
      (false, const <String>[]),
    ]) {
      final actions = offered(
        const EpisodeUntouched(),
        origin: tmdbLoaded().origin,
        plays: plays,
        finds: false,
      );
      expect(labels(actions), [...first, watched]);
    }
  });

  test("what the card's download control does stands between the marks and "
      'Select, and only where the card has one', () {
    for (final (:state, :icon, ring: _, word: _, :name, spoken: _)
        in downloadCases) {
      final actions = episodeActionsOf(
        lookAt(2, standing: const EpisodeUntouched()),
        en,
        origin: skyLoaded().origin,
        plays: true,
        finds: true,
        resumes: false,
        hasUnwatchedBefore: true,
        download: DownloadShown.of(state),
      );
      expect(labels(actions), [
        'Play',
        watched,
        'Mark as watched up to here',
        name,
      ]);
      final download = actions[3];
      expect((download.value, download.icon), (EpisodeAction.download, icon));
      expect((download.enabled, download.danger), (true, false));
    }
  });

  test('and says how the download goes in each language', () {
    String nameOf(DownloadCase it, String language) =>
        DownloadShown.of(it.state)
            .nameOn(lookupAppLocalizations(Locale(language)));
    for (final (language, names) in const [
      (
        'hi',
        [
          'डाउनलोड करें',
          'डाउनलोड कतार में है',
          'डाउनलोड शुरू हो रहा है',
          'डाउनलोड हो रहा है: 37%',
          'डाउनलोड हो रहा है',
          'डाउनलोड रुका हुआ है',
          'डाउनलोड प्रतीक्षा में है',
          'डाउनलोड विफल रहा',
          'डाउनलोड किया गया',
        ],
      ),
      (
        'kn',
        [
          'ಡೌನ್‌ಲೋಡ್ ಮಾಡಿ',
          'ಡೌನ್‌ಲೋಡ್ ಸರತಿಯಲ್ಲಿದೆ',
          'ಡೌನ್‌ಲೋಡ್ ಪ್ರಾರಂಭವಾಗುತ್ತಿದೆ',
          'ಡೌನ್‌ಲೋಡ್ ಆಗುತ್ತಿದೆ: 37%',
          'ಡೌನ್‌ಲೋಡ್ ಆಗುತ್ತಿದೆ',
          'ಡೌನ್‌ಲೋಡ್ ವಿರಾಮಗೊಂಡಿದೆ',
          'ಡೌನ್‌ಲೋಡ್ ಕಾಯುತ್ತಿದೆ',
          'ಡೌನ್‌ಲೋಡ್ ವಿಫಲವಾಗಿದೆ',
          'ಡೌನ್‌ಲೋಡ್ ಮಾಡಲಾಗಿದೆ',
        ],
      ),
    ]) {
      expect([for (final it in downloadCases) nameOf(it, language)], names);
    }
  });

  test('it is called by its place and its name, or by its name alone', () {
    const url = 'https://site.test/1';
    for (final (episode, season, title, subtitle) in [
      (
        Episode(name: 'The Descent', url: url, season: 2, episode: 4),
        2,
        'S2 E4',
        'The Descent',
      ),
      // A name that is only its number says nothing more.
      (Episode(name: 'Episode 4', url: url, episode: 4), 1, 'S1 E4', null),
      (
        Episode(name: 'Pilot', url: url, season: 1, episode: 0),
        1,
        'Pilot',
        null,
      ),
    ]) {
      final name = episodeMenuNameOf(episode, en, season: season);
      expect((name.title, name.subtitle), (title, subtitle));
    }
  });

  test('what was marked is counted', () {
    for (final (count, isWatched, expected) in [
      (1, true, '1 episode marked as watched'),
      (24, true, '24 episodes marked as watched'),
      (1, false, '1 episode marked as unwatched'),
      (3, false, '3 episodes marked as unwatched'),
    ]) {
      expect(
        markedTextOf(EpisodesMarked(count, watched: isWatched), en),
        expected,
      );
    }
  });
}
