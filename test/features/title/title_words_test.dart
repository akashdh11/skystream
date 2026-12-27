// What a title page says of its Play and of an episode (plans 4B and 4C).
import 'package:flutter/foundation.dart' show Unicode;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/features/title/domain/episode_shelf.dart';
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/domain/next_airing.dart';
import 'package:skystream/features/title/domain/play_plan.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const _minute = 60 * 1000;
final _now = DateTime(2026, 12, 22, 12);

final _en = lookupAppLocalizations(const Locale('en'));
final _hi = lookupAppLocalizations(const Locale('hi'));
final _kn = lookupAppLocalizations(const Locale('kn'));

Episode _ep(
  int number, {
  String name = '',
  double? rating,
  int? runtime,
  String? airDate,
  DateTime? airs,
}) => Episode(
  name: name,
  url: '$number',
  season: 1,
  episode: number,
  rating: rating,
  runtime: runtime,
  airDate: airDate,
  airedAt: airs,
);

void main() {
  setUpAll(initializeDateFormatting);

  test('Play names the episode, with its season where there are several', () {
    const at = ResumeAt(positionMs: 29 * _minute, durationMs: 52 * _minute);
    String play(PlayThis plan, {int? season, AppLocalizations? l10n}) =>
        playTextOf(plan, l10n ?? _en, season: season);
    expect(play(const PlayThis(null)), 'Play');
    expect(play(const PlayThis(null, resume: at)), 'Resume');
    expect(play(PlayThis(_ep(12))), 'Play E12');
    expect(play(PlayThis(_ep(4), resume: at), season: 2), 'Resume S2 E4');
    expect(play(PlayThis(_ep(0, name: 'OVA')), season: 1), 'Play');
    expect(play(PlayThis(_ep(4)), season: 0), 'Play Special 4');
    expect(play(PlayThis(_ep(4), resume: at), season: 0), 'Resume Special 4');
    expect(play(PlayThis(_ep(4)), season: 0, l10n: _hi), 'चलाएं स्पेशल 4');
    expect(play(PlayThis(_ep(4)), season: 0, l10n: _kn), 'ಪ್ಲೇ ಮಾಡಿ ವಿಶೇಷ 4');
    expect(play(PlayThis(_ep(12)), l10n: _hi), 'चलाएं E12');
    expect(play(PlayThis(_ep(12)), l10n: _kn), 'ಪ್ಲೇ ಮಾಡಿ E12');
  });

  test('what is left is in whole minutes, a part one counted', () {
    String left(int ms) => leftTextOf(
      ResumeAt(positionMs: _minute, durationMs: _minute + ms),
      _en,
    );
    expect(left(23 * _minute), '23 min left');
    expect(left(22 * _minute + 1), '23 min left');
    expect(left(1), '1 min left');
  });

  group('an episode is called', () {
    void isCalled(int number, String name, String title) =>
        expect(episodeTitleOf(_ep(number, name: name), _en), title);

    test('by its number and its name', () {
      isCalled(12, 'The Lighthouse', '12. The Lighthouse');
      isCalled(12, '  The Lighthouse ', '12. The Lighthouse');
    });

    test('by its number once, when its provider has put it in the name', () {
      isCalled(12, 'Episode 12', 'Episode 12');
      isCalled(12, 'EP. 012', 'Episode 12');
      isCalled(12, 'Episode 12.5', '12. Episode 12.5');
      isCalled(1, 'Episode 1-2: Pilot', '1. Episode 1-2: Pilot');
      isCalled(12, '12', 'Episode 12');
      isCalled(12, 'Episode 12 - The Lighthouse', '12. The Lighthouse');
      isCalled(12, 'E12: The Lighthouse', '12. The Lighthouse');
      isCalled(12, '12. The Lighthouse', '12. The Lighthouse');
      isCalled(12, '12 – The Lighthouse', '12. The Lighthouse');
      isCalled(12, 'Folge 12', 'Episode 12');
    });

    test('by all of its name when the number in it is part of it', () {
      isCalled(12, '12 Monkeys', '12. 12 Monkeys');
      isCalled(1, '1.5 Degrees', '1. 1.5 Degrees');
      isCalled(1, '1-2-3', '1. 1-2-3');
      isCalled(3, 'Episode 12', '3. Episode 12');
      isCalled(1, 'Eleven', '1. Eleven');
    });

    test('by what there is of the two', () {
      isCalled(7, '', 'Episode 7');
      isCalled(0, 'Behind the scenes', 'Behind the scenes');
      isCalled(0, ' ', 'Episode');
      expect(episodeTitleOf(_ep(7), _hi), 'एपिसोड 7');
      expect(episodeTitleOf(_ep(7), _kn), 'ಸಂಚಿಕೆ 7');
    });
  });

  group('its facts', () {
    String? facts(Episode episode, [AppLocalizations? l10n]) =>
        episodeFactsOf(episode, l10n ?? _en, now: _now);

    test('are those that were sent', () {
      final all = _ep(1, rating: 8.42, runtime: 52, airDate: '2026-08-07');
      expect(facts(all), '★ 8.4 · 52 min · Aug 7, 2026');
      expect(facts(_ep(1, runtime: 52)), '52 min');
      expect(facts(_ep(1, rating: 0, runtime: 0, airDate: 'soon')), isNull);
      expect(facts(all, _hi), '★ 8.4 · 52 मिनट · 7 अग॰ 2026');
      expect(facts(all, _kn), '★ 8.4 · 52 ನಿಮಿಷ · ಆಗ 7,2026');
    });

    test('hold no day that is still to come', () {
      expect(facts(_ep(1, runtime: 52, airDate: '2026-12-23')), '52 min');
    });

    test('a day without a time is that day, wherever the person is', () {
      expect(facts(_ep(1, airs: DateTime.utc(2026, 8, 7))), 'Aug 7, 2026');
      expect(facts(_ep(1, airDate: '2026-08-07T00:00:00.000Z')), 'Aug 7, 2026');
      final time = DateTime.utc(2026, 8, 7, 23, 30);
      expect(facts(_ep(1, airs: time)), 'Aug ${time.toLocal().day}, 2026');
    });
  });

  test('its status', () {
    String? status(EpisodeStanding standing, [AppLocalizations? l10n]) =>
        statusTextOf(standing, l10n ?? _en);
    const underWay = EpisodeUnderWay(31 * _minute, 52 * _minute);
    expect(status(const EpisodeUntouched()), isNull);
    expect(status(underWay), '21 min left');
    expect(status(const EpisodeWatched()), 'Watched');
    expect(status(const EpisodeLastWatched()), 'Last watched');
    expect(status(EpisodeUpcoming(DateTime(2027, 1, 16))), 'Airs Jan 16, 2027');
    expect(status(underWay, _hi), '21 मिनट बाकी');
    expect(status(underWay, _kn), '21 ನಿಮಿಷ ಬಾಕಿ');
  });

  test(
    'from right to left a part in Latin letters keeps its own direction',
    () {
      final ar = lookupAppLocalizations(const Locale('ar'));
      final facts = episodeFactsOf(_ep(1, runtime: 52), ar, now: _now);
      expect(
        facts,
        anyOf(
          '${Unicode.FSI}52 min${Unicode.PDI}',
          isNot(matches(RegExp('[A-Za-z]'))),
        ),
      );
    },
  );

  test('the button that opens a range', () {
    String button(EpisodeRange range, [AppLocalizations? l10n]) =>
        openRangeTextOf(range, l10n ?? _en);
    const some = EpisodeRange(1, from: 21, to: 40);
    expect(button(some), 'Episodes 21–40');
    expect(button(const EpisodeRange(3, from: 61, to: 61)), 'Episode 61');
    expect(button(some, _hi), 'एपिसोड 21–40');
    expect(button(some, _kn), 'ಸಂಚಿಕೆಗಳು 21–40');
    // Read from right to left it would be 40–21.
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(button(some, ar), contains('${Unicode.FSI}21–40${Unicode.PDI}'));
  });

  group('the next episode', () {
    void says(
      Duration ahead,
      String label,
      String time,
      String date, {
      int? episode = 9,
      int? season,
      AppLocalizations? l10n,
      bool use24Hours = true,
    }) {
      final next = NextEpisode(
        at: _now.add(ahead),
        episode: episode,
        season: season,
      );
      expect(
        airingTextOf(next, l10n ?? _en, now: _now, use24Hours: use24Hours),
        (label: label, time: time, date: date),
      );
    }

    test('airs in days, hours or minutes', () {
      const long = Duration(days: 2, hours: 14, minutes: 6);
      says(long, 'Episode 9 airs in', '2 days 14 h', 'Fri · 02:06');
      says(
        const Duration(days: 1),
        'Episode 9 airs in',
        '1 day',
        'Wed · 12:00',
      );
      const day = Duration(hours: 9, minutes: 5);
      says(day, 'Episode 9 airs in', '9 h 5 min', 'Tue · 21:05');
      says(const Duration(hours: 9), 'Episode 9 airs in', '9 h', 'Tue · 21:00');
      const soon = Duration(minutes: 5);
      says(soon, 'Episode 9 airs in', '5 min', 'Tue · 12:05');
    });

    test('is called by what was sent of it', () {
      const at = Duration(days: 1);
      const date = 'Wed · 12:00';
      says(
        at,
        'Episode 1 of Season 2 airs in',
        '1 day',
        date,
        episode: 1,
        season: 2,
      );
      says(at, 'Next episode airs in', '1 day', date, episode: null, season: 2);
    });

    test('is on, once its time has come', () {
      says(Duration.zero, 'Episode 9', 'Airing now', 'Tue · 12:00');
    });

    test('has its date where a weekday could be either of two', () {
      const label = 'Episode 9 airs in';
      says(
        const Duration(days: 5, hours: 23),
        label,
        '5 days 23 h',
        'Mon · 11:00',
      );
      says(const Duration(days: 6), label, '6 days', 'Dec 28 · 12:00');
    });

    test('keeps to the clock of the device, and to its language', () {
      const at = Duration(hours: 9, minutes: 5);
      says(
        at,
        'Episode 9 airs in',
        '9 h 5 min',
        'Tue · 9:05\u202fPM',
        use24Hours: false,
      );
      says(at, 'एपिसोड 9 आने में', '9 घंटे 5 मिनट', 'मंगल · 21:05', l10n: _hi);
      says(
        at,
        'ಸಂಚಿಕೆ 9 ಪ್ರಸಾರಕ್ಕೆ',
        '9 ಗಂಟೆ 5 ನಿಮಿಷ',
        'ಮಂಗಳ · 21:05',
        l10n: _kn,
      );
      says(
        at,
        'ಸಂಚಿಕೆ 9 ಪ್ರಸಾರಕ್ಕೆ',
        '9 ಗಂಟೆ 5 ನಿಮಿಷ',
        'ಮಂಗಳ · 9:05 ಅಪರಾಹ್ನ',
        l10n: _kn,
        use24Hours: false,
      );
    });
  });
}
