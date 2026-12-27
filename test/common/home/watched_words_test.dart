// What a watched title's card, its menu and a screen reader say of an entry
// that has no number: a channel's video, or one that a provider sent without.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show HistoryEntry;
import 'package:skystream/common/home/watched_words.dart';
import 'package:skystream/l10n/generated/app_localizations_ar.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

HistoryEntry _row({
  int? season,
  int? episode,
  String? title,
  String type = 'series',
}) => HistoryEntry(
  titleUrl: 'rig:one',
  title: 'Rig One',
  posterUrl: '',
  contentType: type,
  positionMs: 22 * 60000,
  durationMs: 45 * 60000,
  season: season,
  episode: episode,
  episodeTitle: title,
  updatedAtMs: 5000000,
);

void main() {
  test('an entry without a number goes by its title, or by its time left', () {
    for (final season in [0, null]) {
      final row = _row(season: season, episode: 0, title: 'Third');
      expect(watchedCaption(row, _l10n), 'Third');
      expect(watchedCaption(row, _l10n, timeLeft: true), '23 min left · Third');
      expect(watchedAbout(row, _l10n), 'Third · 23 min left');
      expect(watchedName(row, _l10n), 'Rig One, Third · 23 min left');

      final unnamed = _row(season: season, episode: 0, title: ' ');
      expect(watchedCaption(unnamed, _l10n), '23 min left');
      expect(watchedCaption(unnamed, _l10n, timeLeft: true), '23 min left');
      expect(watchedCaption(unnamed, _l10n, finished: true), isNull);
      expect(watchedAbout(unnamed, _l10n), '23 min left');
    }
  });

  test('a number stays, a special and an episode 0 too', () {
    for (final (season, episode, said) in [
      (1, 4, 'S1 E4'),
      (0, 4, 'S0 E4'),
      (1, 0, 'S1 E0'),
      (null, 4, 'E4'),
    ]) {
      final row = _row(season: season, episode: episode, title: 'Third');
      expect(watchedCaption(row, _l10n), '$said · Third');
      expect(watchedAbout(row, _l10n), '$said · Third · 23 min left');
    }
    // Only an episode has a title to say. The player keeps a film that was
    // played from a listed copy with zeros and that copy's name.
    final film = _row(type: 'movie', season: 0, episode: 0, title: 'Third');
    expect(watchedCaption(film, _l10n), '23 min left');
    expect(watchedAbout(film, _l10n), '23 min left');
  });

  test("the time left is said in the page's language, from right to left too, "
      'and as it is there', () {
    final film = _row(type: 'movie');
    expect(watchedCaption(film, AppLocalizationsAr()), 'بقي 23 د');
  });

  test('from right to left an episode and a provider that end in a sign keep '
      'it at their end', () {
    final row = _row(season: 1, episode: 4, title: 'Third?');
    final said = watchedAbout(row, AppLocalizationsAr(), provider: 'Rig+');
    expect(said, contains(' · \u2068Third?\u2069 · '));
    expect(said, endsWith(' · \u2068Rig+\u2069'));
    expect(
      watchedAbout(row, _l10n, provider: 'Rig+'),
      'S1 E4 · Third? · 23 min left · Rig+',
    );
  });
}
