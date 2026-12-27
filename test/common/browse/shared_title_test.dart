// What one device tells another of a title (batch 1, watch party and remote): it
// comes over as it was sent, holds nothing that could be a key, and what another
// device sends is never taken as it stands.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/browse/shared_title.dart';

const _target = ProviderTitle(
  ExtensionId(ExtensionSystem.skystream, 'com.example.films'),
  'https://films.test/two',
  name: 'Glass Harbor',
);

MultimediaItem _series() => MultimediaItem(
  title: 'Glass Harbor',
  url: 'https://films.test/two',
  posterUrl: 'https://img.test/poster.jpg?token=made-up',
  year: 2021,
  tmdbId: 77,
  imdbId: 'tt0000077',
  syncData: const {'anilist': '5'},
  headers: const {'Cookie': 'made-up'},
  addonUrl: 'https://addon.test/made-up/manifest.json',
);

Object? _over(SharedTitle title) => jsonDecode(jsonEncode(title.toJson()));

void main() {
  test('an episode and a film come over as they were sent', () {
    final episode = SharedTitle.of(
      _target,
      _series(),
      originalName: 'Porto de Vidro',
      episode: Episode(
        name: 'The Pier',
        url: 'https://films.test/e4.mp4?token=made-up',
        season: 2,
        episode: 4,
        dubStatus: DubStatus.dubbed,
      ),
    );
    expect(SharedTitle.fromJson(_over(episode)), episode);
    expect((episode.season, episode.episode), (2, 4));
    expect(episode.aniListId, 5);

    final film = SharedTitle.of(_target, _series());
    expect(film.isFilm, isTrue);
    expect(SharedTitle.fromJson(_over(film)), film);
  });

  test('no address goes out, nor anything else that can hold a key', () {
    const address = 'https://films.test/film/made-up/made-up/7?token=made-up';
    final sent = jsonEncode(
      SharedTitle.of(
        const ProviderTitle(
          ExtensionId(ExtensionSystem.skystream, 'com.example.films'),
          address,
          name: 'Glass Harbor',
        ),
        _series(),
        episode: Episode(
          name: 'The Pier',
          url: 'https://films.test/e4.mp4?token=made-up',
          season: 1,
          episode: 1,
          headers: const {'Cookie': 'made-up'},
        ),
      ).toJson(),
    );
    expect(sent, isNot(contains('made-up')));
    expect(sent, isNot(contains('films.test')));
    // The same title is known again by whoever has it in a list.
    expect(sent, contains(SharedTitle.markOf(address)));
    expect(SharedTitle.markOf(address), hasLength(8));
  });

  test('a title of the add-ons goes by its id, unless that is an address', () {
    const known = StremioTitle(
      'movie',
      'tt0000077',
      addonRef: '0123456789abcdef',
    );
    final sent = SharedTitle.of(known, _series());
    expect(sent.stremio, (type: 'movie', id: 'tt0000077'));
    expect(SharedTitle.fromJson(_over(sent)), sent);
    const own = StremioTitle('movie', 'https://files.test/made-up/a.mkv');
    expect(SharedTitle.of(own, _series()).stremio, isNull);
    expect(
      SharedTitle.fromJson({
        ...sent.toJson(),
        'stremio': {'type': 'movie', 'id': 'https://10.0.0.1/a'},
      })!.stremio,
      isNull,
    );
  });

  test('an episode that has only a place in its list goes by its name', () {
    final title = SharedTitle.of(
      _target,
      _series(),
      episode: Episode(
        name: 'Extra',
        url: 'https://films.test/x',
        season: 1,
        episode: 3,
        numberIsPlace: true,
      ),
    );
    expect((title.season, title.episode), (null, null));
    expect(title.episodeName, 'Extra');
    expect(title.isFilm, isFalse);
  });

  test('its page on TMDB is known by its own address, or by an id', () {
    const tmdb = TmdbTitle(TmdbKind.movie, 9, name: 'Glass Harbor');
    expect(SharedTitle.of(tmdb, _series()).onTmdb, tmdb);
    expect(
      SharedTitle.of(_target, _series()).onTmdb,
      const TmdbTitle(TmdbKind.movie, 77, name: 'Glass Harbor'),
    );
    expect(
      SharedTitle.of(const AniListTitle(12, name: 'A'), _series()).aniListId,
      12,
    );
    const plain = SharedTitle(name: 'A', isFilm: true);
    expect(plain.onTmdb, isNull);
  });

  test('what cannot be read is nothing, and never an error', () {
    final good = SharedTitle.of(_target, _series()).toJson();
    for (final bad in <Object?>[
      null,
      'text',
      7,
      const <Object?>[],
      const <String, Object?>{},
      {...good, 'name': 7},
      {...good, 'name': '  \u202E '},
      {...good, 'film': 'yes'},
    ]) {
      expect(SharedTitle.fromJson(bad), isNull, reason: '$bad');
    }
  });

  test('an id that is none stays here, whatever an extension put there', () {
    final sent = SharedTitle.of(
      _target,
      MultimediaItem(
        title: 'Glass Harbor',
        url: 'a',
        posterUrl: '',
        imdbId: 'https://films.test/?key=made-up',
        syncData: const {'anilist': 'https://films.test/?key=made-up'},
      ),
    );
    expect((sent.imdbId, sent.aniListId), (null, null));
    expect(jsonEncode(sent.toJson()), isNot(contains('made-up')));
  });

  test('a name without an end is cut before it goes out', () {
    final long = SharedTitle.of(
      _target,
      MultimediaItem(title: 'Harbor ' * 900, url: 'a', posterUrl: ''),
      originalName: 'Porto ' * 900,
      episode: Episode(name: 'Pier ' * 900, url: 'b', season: 1, episode: 1),
    );
    expect(jsonEncode(long.toJson()).length, lessThan(1500));
    expect(SharedTitle.fromJson(_over(long)), long);
  });

  test('one wrong field costs only itself', () {
    final title = SharedTitle.fromJson({
      ...SharedTitle.of(_target, _series()).toJson(),
      'plugin': {'system': 'other', 'id': 'com.example.films'},
      'year': 'soon',
      'tmdb': -4,
      'imdb': 'javascript:alert(1)',
      'anilist': 1.5,
      'season': -1,
      'episode': 0,
      'dub': 'loud',
      'later': {'a': 1},
    })!;
    expect(title.name, 'Glass Harbor');
    expect(
      [title.year, title.tmdbId, title.imdbId, title.aniListId],
      [null, null, null, null],
    );
    expect((title.season, title.episode), (null, null));
    expect(title.dub, DubStatus.none);
    expect(title.plugin, isNull);
    // An extension's id that isn't one line names none.
    expect(
      SharedTitle.fromJson({
        ...SharedTitle.of(_target, _series()).toJson(),
        'plugin': {'system': 'skystream', 'id': 'com.\u202Eexample'},
      })!.plugin,
      isNull,
    );
  });

  test('a line from another device is one line, and turns nothing around', () {
    expect(lineFromOutside(' a\n\tb\u202Ec\u2067d ', most: 20), 'a b c d');
    expect(lineFromOutside('e${'\u0301' * 40}', most: 20), 'e${'\u0301' * 3}');
    expect(lineFromOutside('कि\u200Dताब', most: 20), 'कि\u200Dताब');
    // Signs that nobody sees are no name, and heap nothing up.
    for (final nothing in ['\u3164', '\u200B', '\u2800', '\u200D', '\u0301']) {
      expect(lineFromOutside(nothing * 9, most: 20), '', reason: nothing);
    }
    expect(lineFromOutside('a\u200Bb\u2060c', most: 20), 'abc');
    expect(
      lineFromOutside('e${'\u0301\u200D' * 40}x', most: 200).length,
      lessThan(9),
    );
    // What writes with them keeps them.
    for (final whole in [
      'क्\u200Dष',
      'ಶ್ರೀ',
      'می\u200Cخواهم',
      '👨\u200D👩\u200D👧',
      '❤\uFE0F',
      '🏴\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}',
    ]) {
      expect(lineFromOutside(whole, most: 40), whole);
    }
    // Nothing is cut through its middle.
    expect(lineFromOutside('ab😀', most: 3), 'ab');
    expect(lineFromOutside('ab😀', most: 4), 'ab😀');
  });

  test('a log says nothing of what is watched', () {
    final said = SharedTitle.of(_target, _series()).toString();
    expect(said, isNot(contains('Glass')));
    expect(said, isNot(contains('films')));
  });
}
