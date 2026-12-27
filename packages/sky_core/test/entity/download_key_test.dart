/// What a download is known by where a list doesn't number its entries well
/// (plan 4A, contract 2): a saved copy plays before any link, so a key that
/// stands for two entries would play the wrong one.
///
/// The rest of the rule, with v2's own records, is tested in the app
/// (`test/common/downloads/title_downloads_test.dart`).
library;

import 'dart:math';

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

const _address = 'https://site.test/title/1';

MultimediaItem _series(List<Episode> episodes) => MultimediaItem(
  title: 'Stand-in Title',
  url: _address,
  posterUrl: '',
  contentType: MultimediaContentType.series,
  episodes: episodes,
);

Episode _episode(
  int number,
  String name, {
  int season = 1,
  DubStatus dub = DubStatus.none,
  bool numberIsPlace = false,
}) => Episode(
  name: name,
  url: 'https://site.test/watch/$name',
  season: season,
  episode: number,
  dubStatus: dub,
  numberIsPlace: numberIsPlace,
);

/// The key of each of [episodes] in a series that lists them all, asked for one
/// by one and all at once.
List<String?> _keys(List<Episode> episodes) {
  final item = _series(episodes);
  // The item puts its list in order.
  expect(downloadKeysOf(item), [
    for (final episode in item.episodes!) downloadKeyOf(item, episode),
  ]);
  return [for (final episode in episodes) downloadKeyOf(item, episode).episode];
}

void main() {
  test('two entries of one season, number and dub, as a list with a row for '
      'each language has, are two downloads: their names tell them apart', () {
    final hindi = _episode(1, 'Episode 1 Hindi');
    final english = _episode(1, 'Episode 1 English');
    expect(_keys([hindi, english, _episode(2, 'Episode 2')]), [
      '1:1:none:Episode 1 Hindi',
      '1:1:none:Episode 1 English',
      '1:2:none',
    ]);
    // The same number of another season or another dub is another episode
    // already.
    expect(
      _keys([
        hindi,
        _episode(1, 'Pilot', season: 2),
        _episode(1, 'Episode 1 English', dub: DubStatus.dubbed),
      ]),
      ['1:1:none', '2:1:none', '1:1:dubbed'],
    );
  });

  test('an entry listed twice under one name is one download, asked with the '
      'entry of the list or with a copy of it', () {
    final listed = [_episode(1, 'Pilot'), _episode(1, 'Pilot')];
    expect(_keys(listed), ['1:1:none', '1:1:none']);
    expect(
      downloadKeyOf(_series(listed), _episode(1, 'Pilot')).episode,
      '1:1:none',
    );
  });

  group('an entry whose number is only its place', () {
    test('goes by its address, name and dub, so it is still the same one when '
        'the list has grown above it', () {
      final match = _episode(1, 'Match A', numberIsPlace: true);
      const key = 'https://site.test/watch/Match A:Match A:none';
      expect(downloadKeyOf(_series([match]), match).episode, key);
      final later = _series([
        _episode(1, 'Match C', numberIsPlace: true),
        _episode(2, 'Match B', numberIsPlace: true),
        _episode(3, 'Match A', numberIsPlace: true),
      ]);
      expect(
        [for (final entry in later.episodes!) downloadKeyOf(later, entry)],
        [
          (
            title: _address,
            episode: 'https://site.test/watch/Match C:Match C:none',
          ),
          (
            title: _address,
            episode: 'https://site.test/watch/Match B:Match B:none',
          ),
          (title: _address, episode: key),
        ],
      );
    });

    test('takes no number from an entry that has it from its provider', () {
      expect(
        _keys([
          _episode(2, 'Second'),
          _episode(2, 'Extra', numberIsPlace: true),
        ]),
        ['1:2:none', 'https://site.test/watch/Extra:Extra:none'],
      );
    });
  });

  group("a download of v2's", () {
    Episode ofCloudStream(int number, String name) =>
        Episode(name: name, url: 'cs3data:$name', season: 1, episode: number);

    test('has the name of a numbered CloudStream entry behind the number, '
        'which v2 may have counted', () {
      final special = ofCloudStream(13, 'Making of');
      const key = (title: _address, episode: '1:13:none:Making of');
      final listed = _series([ofCloudStream(12, 'Finale'), special]);
      expect(v2DownloadKeyOf(listed, special), key);
      expect(v2DownloadKeyOf(_series([special])), key, reason: 'none given');
      expect(downloadKeyOf(listed, special).episode, '1:13:none');
    });

    test('has any other key as every download has it', () {
      final entry = ofCloudStream(1, 'Stand-in Film');
      final film = MultimediaItem(
        title: 'Stand-in Film',
        url: _address,
        posterUrl: '',
        episodes: [entry],
      );
      expect(v2DownloadKeyOf(film, entry), (title: _address, episode: null));

      String? key(Episode episode) =>
          v2DownloadKeyOf(_series([episode]), episode).episode;
      expect(key(ofCloudStream(0, 'Extra')), 'cs3data:Extra:Extra:none');
      expect(key(_episode(13, 'Making of')), '1:13:none');
    });
  });

  test('all of a list at once are the same as one by one, for a film too', () {
    final random = Random(7);
    for (var round = 0; round < 200; round++) {
      final listed = [
        for (var left = random.nextInt(8); left > 0; left--)
          _episode(
            random.nextInt(3),
            'Name ${random.nextInt(3)}',
            season: random.nextInt(2),
            dub: DubStatus.values[random.nextInt(DubStatus.values.length)],
            numberIsPlace: random.nextInt(4) == 0,
          ),
      ];
      for (final type in [
        MultimediaContentType.movie,
        MultimediaContentType.series,
      ]) {
        final item = _series(listed).copyWith(contentType: type);
        expect(downloadKeysOf(item), [
          for (final episode in item.episodes!) downloadKeyOf(item, episode),
        ], reason: 'round $round, $type');
      }
    }
    final unread = MultimediaItem(title: 'A', url: _address, posterUrl: '');
    expect(downloadKeysOf(unread), isEmpty);
  });

  test('a title with an address goes by it, also when its TMDB number is '
      "known, as in v2's records of a provider's titles", () {
    final item = MultimediaItem(
      title: 'Stand-in Title',
      url: _address,
      posterUrl: '',
      tmdbId: 7,
    );
    expect(downloadKeyOf(item), (title: _address, episode: null));
  });
}
