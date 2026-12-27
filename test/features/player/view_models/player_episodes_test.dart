// The rules of the options panel's Episodes tab, without a widget.
import 'package:clock/clock.dart' show Clock, withClock;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show EpisodeProgress;
import 'package:skystream/features/player/presentation/view_models/player_episodes.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:skystream/l10n/generated/app_localizations_hi.dart';

final AppLocalizations _en = AppLocalizationsEn();

Episode _episode(
  int season,
  int number, {
  String name = '',
  String? url,
  DubStatus dub = DubStatus.none,
  String? airDate,
  DateTime? airedAt,
  int? runtime,
  String? still,
  bool isPlace = false,
}) => Episode(
  name: name,
  url: url ?? 'https://a.test/$season/$number',
  season: season,
  episode: number,
  dubStatus: dub,
  airDate: airDate,
  airedAt: airedAt,
  runtime: runtime,
  posterUrl: still,
  numberIsPlace: isPlace,
);

PanelContent<PickEpisode> _content(
  List<Episode> episodes, {
  int season = 1,
  bool hasSpecials = false,
  Episode? playing,
  AppLocalizations? l10n,
}) => episodesContent(
  episodes,
  season: season,
  hasSpecials: hasSpecials,
  playing: playing,
  l10n: l10n ?? _en,
);

PanelEpisode<PickEpisode> _row(Episode episode, {AppLocalizations? l10n}) =>
    _content(
          [episode],
          season: seasonOf(episode, hasSpecials: false),
          l10n: l10n,
        ).rows.single
        as PanelEpisode<PickEpisode>;

void main() {
  setUpAll(initializeDateFormatting);

  test('An episode is called as on its title page', () {
    for (final (episode, title) in [
      (_episode(1, 3, name: 'Whiteout'), '3. Whiteout'),
      (_episode(0, 12, name: 'Rainline'), '12. Rainline'),
      (_episode(1, 0, name: 'Lantern Special'), 'Lantern Special'),
      (_episode(0, 0, name: ' Lantern Special '), 'Lantern Special'),
      (_episode(2, 14), 'Episode 14'),
      (_episode(0, 14), 'Episode 14'),
      // A name that says no more than the number is none.
      (_episode(2, 14, name: 'Episode 14'), 'Episode 14'),
      (_episode(0, 0), 'Unknown'),
      (_episode(3, 0), 'Unknown'),
      // The list gave it that number, not its provider.
      (_episode(1, 3, name: 'Whiteout', isPlace: true), 'Whiteout'),
      (_episode(1, 3, isPlace: true), 'Episode 3'),
    ]) {
      expect(episodeRowTitle(episode, _en), title);
    }
  });

  test('Under it stand how long it is, and last the day it aired', () {
    for (final (episode, line) in [
      (
        _episode(1, 1, airDate: '2024-03-14', runtime: 49),
        '49 min · Mar 14, 2024',
      ),
      (
        _episode(
          1,
          1,
          airDate: '2024-03-14',
          runtime: 49,
          dub: DubStatus.dubbed,
        ),
        '49 min · Dub · Mar 14, 2024',
      ),
      // A time is told by this device's clock, and a day alone is that day.
      (
        _episode(1, 1, airedAt: DateTime(2024, 3, 14, 23).toUtc()),
        'Mar 14, 2024',
      ),
      (_episode(1, 1, airedAt: DateTime.utc(2024, 3, 14)), 'Mar 14, 2024'),
      (_episode(1, 1, airDate: 'Spring 2024'), 'Spring 2024'),
      (_episode(1, 1, airDate: ' ', runtime: 0), null),
      (_episode(1, 1, runtime: 51), '51 min'),
      (_episode(1, 1), null),
    ]) {
      expect(_row(episode).quiet()?.text, line);
    }
    expect(
      _row(
        _episode(1, 1, airDate: '2024-03-14'),
        l10n: AppLocalizationsHi(),
      ).quiet()!.text,
      '14 मार्च 2024',
    );
  });

  test(
    'One that is not out yet says first when it airs, as on its title page',
    () {
      final day = _episode(1, 3, airDate: '2027-01-03', runtime: 54);
      final time = _episode(1, 4, airedAt: DateTime(2027, 1, 3, 20).toUtc());
      String? lineAt(DateTime now, Episode episode, [AppLocalizations? l10n]) =>
          withClock(
            Clock.fixed(now),
            () => _row(episode, l10n: l10n).quiet()?.text,
          );
      final eve = DateTime(2027, 1, 2, 23, 59);
      expect(lineAt(eve, day), 'Airs Jan 3, 2027 · 54 min');
      expect(lineAt(eve, time), 'Airs Jan 3, 2027');
      expect(
        lineAt(eve, time, AppLocalizationsHi()),
        AppLocalizationsHi().episodeAirsOn('3 जन॰ 2027'),
      );
      final morning = DateTime(2027, 1, 3, 9);
      expect(lineAt(morning, day), '54 min · Jan 3, 2027');
      expect(lineAt(morning, time), 'Airs Jan 3, 2027');
      expect(lineAt(DateTime(2027, 1, 3, 21), time), 'Jan 3, 2027');
    },
  );

  test('It says which copy it is, and that it plays', () {
    final dubbed = _episode(1, 2, dub: DubStatus.dubbed, still: ' ');
    final subbed = _episode(
      1,
      2,
      dub: DubStatus.subbed,
      url: 'https://a.test/s',
    );
    final plain = _episode(1, 3, still: 'https://a.test/3.jpg');
    final rows = _content([
      dubbed,
      subbed,
      plain,
    ], playing: subbed).rows.cast<PanelEpisode<PickEpisode>>().toList();
    expect(rows.map((row) => row.id), ['1-2', '1-2-2', '1-3']);
    expect(rows.map((row) => row.playing), [false, true, false]);
    expect(rows.map((row) => row.does!.playing), [false, true, false]);
    expect(rows.map((row) => row.still), [null, null, 'https://a.test/3.jpg']);
    expect(rows[0].tags, const [PanelTag('Dub')]);
    expect(rows[1].tags, const [
      PanelTag('Playing', tone: PanelTagTone.now),
      PanelTag('Sub'),
    ]);
    expect(rows[2].tags, isEmpty);
  });

  test('One season is shown, and it opens on the one that plays', () {
    final first = _episode(1, 1),
        second = _episode(2, 1),
        next = _episode(2, 2);
    final all = [first, second, next, _episode(3, 1)];
    int opensOn(List<Episode> episodes, Episode? playing) =>
        seasonToOpen(episodes, playing, hasSpecials: false);
    expect(seasonsOf(all, hasSpecials: false), [1, 2, 3]);
    expect(opensOn(all, next), 2);
    expect(opensOn(all, null), 1);
    expect(opensOn(all, _episode(9, 1)), 1, reason: 'it is none of them');
    expect(opensOn(const [], null), 1);

    final shown = _content(all, season: 2, playing: next);
    expect(shown.rows.map((row) => row.id), ['2-1', '2-2']);
    expect(shown.entryRow!.id, '2-2');
    expect(
      _content(all, season: 3, playing: next).entryRow!.id,
      '3-1',
      reason: 'the playing one is in another season',
    );
  });

  test('Episodes with no season are one, the first', () {
    final all = [_episode(0, 1), _episode(0, 2), _episode(-1, 3)];
    expect(seasonsOf(all, hasSpecials: false), [1]);
    expect(_content(all).rows, hasLength(3));
  });

  test('Specials are a season of their own, behind the others', () {
    final special = _episode(0, 1), first = _episode(1, 1);
    final all = [special, first, _episode(2, 1)];
    expect(seasonsOf(all, hasSpecials: true), [1, 2, 0]);
    expect(seasonToOpen(all, null, hasSpecials: true), 1);
    expect(seasonToOpen(all, special, hasSpecials: true), 0);
    for (final (season, rows) in [
      (0, ['0-1']),
      (1, ['1-1']),
    ]) {
      expect(
        _content(all, season: season, hasSpecials: true).rows.map((r) => r.id),
        rows,
      );
    }
  });

  test('With no episode it says so', () {
    final PanelContent(:sections, :entryRow) = _content(const []);
    expect(sections.single.blank!.text, _en.noEpisodesFound);
    expect(entryRow, isNull);
  });

  test('How far it was seen', () {
    final playing = _episode(1, 1), other = _episode(1, 2);
    final [now, row] = _content([
      playing,
      other,
    ], playing: playing).rows.cast<PanelEpisode<PickEpisode>>().toList();
    const watched = PanelTag('Watched', isOnPicture: true);
    for (final (from, seen, dimmed, bar, tagged) in [
      (row, EpisodeProgress.none, false, null, false),
      (row, const EpisodeProgress(fraction: .4), false, .4, false),
      // From where it is gone on with to where it starts over.
      (row, const EpisodeProgress(fraction: .019), false, null, false),
      (row, const EpisodeProgress(fraction: .02), false, .02, false),
      (row, const EpisodeProgress(fraction: .949), false, .949, false),
      (row, const EpisodeProgress(fraction: .95), false, null, false),
      (row, const EpisodeProgress(watched: true), true, null, true),
      // Marked by hand in the middle: that counts, and not how far it was.
      (
        row,
        const EpisodeProgress(fraction: .4, watched: true),
        true,
        null,
        true,
      ),
      (now, const EpisodeProgress(fraction: .4), false, null, false),
      (now, const EpisodeProgress(watched: true), false, null, true),
    ]) {
      final drawn = seenEpisode(from, seen, _en);
      expect(drawn.watched, dimmed, reason: '$from $seen');
      expect(drawn.progress, bar, reason: '$from $seen');
      expect(drawn.tags.contains(watched), tagged, reason: '$from $seen');
      expect(drawn.does, from.does);
      expect(drawn.id, from.id);
      expect(drawn.playing, from.playing);
    }
    final hindi = seenEpisode(
      row,
      const EpisodeProgress(watched: true),
      AppLocalizationsHi(),
    ).tags.single.text;
    expect(hindi, AppLocalizationsHi().watched);
    expect(hindi, isNot('Watched'));
  });

  test('One that was begun says how much is left, in the place of its length '
      'and its day', () {
    PanelEpisode<PickEpisode> row(int? runtime) =>
        _row(_episode(1, 2, airDate: '2024-03-14', runtime: runtime));
    String? line(int? runtime, EpisodeProgress seen) =>
        seenEpisode(row(runtime), seen, _en).quiet()?.text;
    expect(line(50, EpisodeProgress.none), '50 min · Mar 14, 2024');
    expect(line(50, const EpisodeProgress(fraction: .4)), '30 min left');
    expect(
      line(50, const EpisodeProgress(fraction: .945)),
      '3 min left',
      reason: 'never less than there is',
    );
    expect(
      line(null, const EpisodeProgress(fraction: .4)),
      'Mar 14, 2024',
      reason: 'nobody knows how long it is',
    );
    // A screen reader hears the day all the same.
    expect(
      seenEpisode(row(50), const EpisodeProgress(fraction: .4), _en).aired,
      'Mar 14, 2024',
    );
  });

  test('That it was seen its picture shows, and the line only where there is '
      'none', () {
    final seen = seenEpisode(
      _row(_episode(1, 2, runtime: 50)),
      const EpisodeProgress(watched: true),
      _en,
    );
    expect(seen.quiet()!.text, '50 min');
    expect(seen.quiet(hasPicture: false)!.text, '50 min · Watched');
  });

  test(
    'The one that plays goes by where the film is, not by what is stored',
    () {
      final playing = _episode(1, 1, runtime: 50);
      final now =
          _content([playing], playing: playing).rows.single
              as PanelEpisode<PickEpisode>;
      PanelEpisode<PickEpisode> at(int minutes, {int of = 52}) => seenEpisode(
        now,
        const EpisodeProgress(fraction: .9),
        _en,
        now: (
          position: Duration(minutes: minutes),
          duration: Duration(minutes: of),
        ),
      );
      expect(at(21).progress, closeTo(21 / 52, .001));
      expect(at(21).quiet()!.text, '31 min left');
      expect(at(1).progress, isNull, reason: 'it has just begun');
      expect(at(1).quiet()!.text, '50 min');
      expect(
        at(0, of: 0).progress,
        isNull,
        reason: 'nobody knows how long yet',
      );
      expect(
        seenEpisode(now, const EpisodeProgress(fraction: .9), _en).progress,
        isNull,
      );
    },
  );
}
