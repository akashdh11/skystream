// What friends on Discord see of a film, and that nothing else goes along.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, StreamResult;
import 'package:skystream/app/discord/discord_activity.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _at = DateTime.utc(2026, 12, 28, 20);
final _l10n = AppLocalizationsEn();

MultimediaItem _item({String title = 'Harbour Lights', String poster = ''}) =>
    MultimediaItem(title: title, url: 'https://made.up/1', posterUrl: poster);

Map<String, Object?>? _shown({
  MultimediaItem? item,
  Episode? episode,
  Duration length = const Duration(hours: 2),
  bool isLive = false,
  bool plays = true,
  bool? isMoving,
  double rate = 1,
  Duration place = const Duration(minutes: 30),
}) => DiscordActivity.of(
  FilmNow(
    item: item ?? _item(),
    episode: episode,
    length: length,
    isLive: isLive,
  ),
  FilmPace(
    stage: FilmStage.ready,
    plays: plays,
    isMoving: isMoving ?? plays,
    rate: rate,
    place: place,
    readAt: _at,
  ),
  at: _at,
  l10n: _l10n,
)?.toJson();

Episode _episode({int season = 1, int episode = 4, bool isPlace = false}) =>
    Episode(
      name: 'secret.S01E04.mkv',
      url: 'https://made.up/1/4',
      season: season,
      episode: episode,
      numberIsPlace: isPlace,
    );

void main() {
  test('a film that plays: its title and the time that is left', () {
    expect(_shown(), {
      'type': 3,
      'status_display_type': 2,
      'details': 'Harbour Lights',
      'timestamps': {
        'start': _at
            .subtract(const Duration(minutes: 30))
            .millisecondsSinceEpoch,
        'end': _at.add(const Duration(minutes: 90)).millisecondsSinceEpoch,
      },
    });
  });

  test('at another speed it ends at another time', () {
    final times = _shown(rate: 1.5)!['timestamps']! as Map<String, Object?>;
    expect(
      times['end'],
      _at.add(const Duration(minutes: 60)).millisecondsSinceEpoch,
    );
    expect(
      times['start'],
      _at.subtract(const Duration(minutes: 20)).millisecondsSinceEpoch,
    );
  });

  test('without a time: paused, waiting, a channel, and an unknown length', () {
    expect(_shown(plays: false), {
      'type': 3,
      'status_display_type': 2,
      'details': 'Harbour Lights',
      'state': 'Paused',
    });
    for (final shown in [
      _shown(isMoving: false),
      _shown(isLive: true),
      _shown(length: Duration.zero),
      _shown(place: const Duration(hours: 2)),
    ]) {
      expect(shown, {
        'type': 3,
        'status_display_type': 2,
        'details': 'Harbour Lights',
      });
    }
  });

  test('an episode by its numbers, as far as it has them', () {
    for (final (episode, line) in [
      (_episode(), 'S1 E4'),
      (_episode(season: 0), 'E4'),
      (_episode(episode: 0), null),
      (_episode(isPlace: true), null),
      (null, null),
    ]) {
      expect(_shown(episode: episode)!['state'], line);
    }
    expect(
      _shown(episode: _episode(), plays: false)!['state'],
      'S1 E4 · Paused',
    );
  });

  test("a poster only as TMDB's public address", () {
    for (final (address, shown) in [
      (
        'https://image.tmdb.org/t/p/original/aBc12.jpg',
        'https://image.tmdb.org/t/p/w500/aBc12.jpg',
      ),
      ('https://image.tmdb.org/t/p/w342/aBc12.jpg?key=1', null),
      ('https://me:pass@image.tmdb.org/t/p/w342/aBc12.jpg', null),
      ('https://image.tmdb.org.made.up/t/p/w342/aBc12.jpg', null),
      ('https://made.up/https://image.tmdb.org/t/p/w342/aBc12.jpg', null),
      ('http://image.tmdb.org/t/p/w342/aBc12.jpg', null),
      ('https://made.up/poster.jpg', null),
      ('/data/poster.jpg', null),
      ('', null),
    ]) {
      expect(
        _shown(item: _item(poster: address))!['assets'],
        shown == null ? null : {'large_image': shown},
        reason: address,
      );
    }
  });

  test('a title as long as Discord takes it', () {
    String of(String title) =>
        _shown(item: _item(title: title))!['details']! as String;
    expect(of('  Harbour\n\tLights\u0000 '), 'Harbour Lights');
    expect(of('M'), 'M ');
    expect(of('a' * 128), 'a' * 128);
    expect(of('a' * 129), 'a' * 128);
    // Never half of a character.
    expect(of('${'a' * 125}👨‍👩‍👧'), 'a' * 125);
  });

  test('nothing where the title is an address or the name of a file', () {
    for (final title in [
      '',
      ' \n',
      'https://made.up/film?token=1',
      'magnet:?xt=urn:btih:1',
      'Harbour Lights.mkv',
      'Harbour.Lights.2026',
      'Harbour_Lights_2026',
      'Harbour Lights 2026 1080p',
      'Harbour Lights WEB-DL',
      'Harbour Lights x265',
      'Harbour Lights 2026 AMZN DDP5.1 GROUP',
      'A Band - Harbour Lights (2026) [FLAC]',
      'Harbour Lights (2026) - FooStream.to',
      'IMG_2041',
      'a' * 251,
    ]) {
      expect(
        _shown(item: _item(title: title)),
        isNull,
        reason: title,
      );
    }
    for (final title in [
      'S.W.A.T.',
      'R.I.P.D. 2',
      'Mr. Robot',
      'Mr.Robot',
      'Vol. 2. The End',
      '1917',
      '3:10 to Yuma',
      'E.T. the Extra-Terrestrial',
      'ಹಾರ್ಬರ್ ಲೈಟ್ಸ್',
    ]) {
      expect(_shown(item: _item(title: title))!['details'], title);
    }
  });

  test('looks the same while nothing changes but the clock', () {
    DiscordActivity of(DateTime at, Duration place) => DiscordActivity.of(
      FilmNow(item: _item(), length: const Duration(hours: 2)),
      FilmPace(
        stage: FilmStage.ready,
        isMoving: true,
        place: place,
        readAt: at,
      ),
      at: at,
      l10n: _l10n,
    )!;
    const place = Duration(minutes: 30);
    const later = Duration(minutes: 1);
    final first = of(_at, place);
    expect(first.looksLike(of(_at.add(later), place + later)), isTrue);
    expect(first.looksLike(of(_at.add(later), place)), isFalse);
  });

  test('nothing else of the film goes along', () {
    // Each field that isn't shown has the mark in it.
    const mark = 'SECRET';
    final item = MultimediaItem(
      title: 'Harbour Lights',
      url: 'https://$mark.up/1',
      posterUrl: 'https://$mark.up/p.jpg',
      bannerUrl: 'https://$mark.up/b.jpg',
      logoUrl: 'https://$mark.up/l.png',
      description: mark,
      contentType: MultimediaContentType.series,
      provider: mark,
      headers: {'Authorization': mark},
      tags: [mark],
      syncData: {'id': mark},
      source: mark,
      addonUrl: 'https://addon.test/$mark/manifest.json',
      streamAddonUrl: 'https://addon.test/$mark/manifest.json',
      addonType: mark,
      imdbId: mark,
      episodes: [_episode()],
      streams: const [StreamResult(url: 'https://made.up/$mark', source: mark)],
    );
    final episode = Episode(
      name: mark,
      url: 'https://made.up/$mark',
      season: 1,
      episode: 4,
      description: mark,
      posterUrl: 'https://$mark.up/e.jpg',
      headers: {'Cookie': mark},
    );
    final shown = _shown(item: item, episode: episode)!;
    expect(shown.keys, {
      'type',
      'status_display_type',
      'details',
      'state',
      'timestamps',
    });
    expect('$shown'.toUpperCase(), isNot(contains(mark)));
    expect('$shown', isNot(contains('made.up')));
  });
}
