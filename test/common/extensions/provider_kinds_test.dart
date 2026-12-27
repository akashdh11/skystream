// Plan 3I (Task 3I-0): what kinds of titles a provider has, read from what its
// plugin declares: the words of a SkyStream plugin's manifest, and the `TvType`
// names of a CloudStream provider.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/provider_kinds.dart';

const _movies = ProviderKind.movies;
const _series = ProviderKind.series;
const _anime = ProviderKind.anime;
const _live = ProviderKind.live;
const _other = ProviderKind.other;

void main() {
  group("a SkyStream manifest's words", () {
    test('each gives its kind, whatever its case and the spaces round it; any '
        'other word is other', () {
      const words = {
        'movie': _movies,
        'movies': _movies,
        'tv': _series,
        'series': _series,
        'tvseries': _series,
        'tvshow': _series,
        'tvshows': _series,
        'anime': _anime,
        'livetv': _live,
        'iptv': _live,
        'livestream': _live,
        // Near one of them, and none of them, as in v2.
        'live': _other,
        'tv shows': _other,
        'documentary': _other,
      };
      for (final MapEntry(key: word, value: kind) in words.entries) {
        for (final written in [word, word.toUpperCase(), ' $word\n']) {
          expect(
            skyStreamKindsOf({
              'categories': [written],
            }),
            {kind},
            reason: '"$written"',
          );
        }
      }
    });

    test('the first of categories, tvTypes and types that holds a word '
        'counts, and it alone', () {
      // The other way round here: the manifest's own order says nothing.
      const manifest = {
        'types': ['iptv'],
        'tvTypes': ['series'],
        'categories': ['anime'],
      };
      expect(skyStreamKindsOf(manifest), {_anime});
      for (final empty in [
        null,
        '',
        '  ',
        const <Object?>[],
        const ['', ' '],
      ]) {
        expect(skyStreamKindsOf({...manifest, 'categories': empty}), {
          _series,
        }, reason: '$empty');
        expect(
          skyStreamKindsOf({
            ...manifest,
            'categories': empty,
            'tvTypes': empty,
          }),
          {_live},
          reason: '$empty',
        );
      }
    });

    test('one word alone stands for a list of it', () {
      for (final key in ['categories', 'tvTypes', 'types']) {
        expect(skyStreamKindsOf({key: ' LiveTV'}), {_live}, reason: key);
      }
    });

    test('several give each of their kinds', () {
      expect(
        skyStreamKindsOf(const {
          'tvTypes': ['TvSeries', 'Movies', 'movie', 'LiveTV', 'Radio'],
        }),
        {_movies, _series, _live, _other},
      );
    });

    test('what is no text is no word, and nothing throws', () {
      for (final odd in <Object>[
        7,
        true,
        const {'iptv': true},
        const [null],
        const [
          null,
          7,
          {'iptv': true},
          ['iptv'],
        ],
      ]) {
        expect(skyStreamKindsOf({'categories': odd}), {
          _movies,
        }, reason: '$odd: nothing is declared');
        expect(skyStreamKindsOf({'categories': odd, 'types': 'anime'}), {
          _anime,
        }, reason: '$odd: the next one counts');
      }
      expect(
        skyStreamKindsOf(const {
          'categories': [null, 'iptv', 7],
        }),
        {_live},
        reason: 'the word beside them counts, alone',
      );
    });

    test('a manifest that declares none has films', () {
      expect(skyStreamKindsOf(const {}), {_movies});
      expect(skyStreamKindsOf(const {'name': 'Anime', 'version': 1}), {
        _movies,
      });
    });
  });

  group("a CloudStream provider's types", () {
    test('each gives its kind', () {
      const types = {
        'Movie': _movies,
        'AnimeMovie': _movies,
        'Torrent': _movies,
        'NSFW': _movies,
        'TvSeries': _series,
        'Cartoon': _series,
        'AsianDrama': _series,
        'Documentary': _series,
        'Anime': _anime,
        'OVA': _anime,
        'Live': _live,
        'Others': _other,
        'Music': _other,
        'Podcast': _other,
      };
      for (final MapEntry(key: type, value: kind) in types.entries) {
        expect(cloudStreamKindsOf([type]), {kind}, reason: type);
      }
      expect(
        cloudStreamKindsOf(const ['Live', 'Movie', 'AnimeMovie', 'Anime']),
        {_movies, _anime, _live},
      );
    });

    test('one that declares none has films', () {
      expect(cloudStreamKindsOf(const []), {_movies});
    });
  });

  test('no reader can change the kinds it is given', () {
    for (final kinds in [
      skyStreamKindsOf(const {'types': 'anime'}),
      cloudStreamKindsOf(const ['Anime']),
      skyStreamKindsOf(const {}),
      cloudStreamKindsOf(const []),
    ]) {
      expect(() => kinds.add(_live), throwsUnsupportedError);
    }
  });
}
