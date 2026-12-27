// Plan 3K (Ruling 3K-3): D2's history keys. `tmdbTitleKey` writes
// `tmdb:<movie|tv>:<id>` and `tmdbEpisodeKey` writes
// `tmdb:tv:<id>:<season>:<episode>`, each refusing what the reader would not
// read; `parseTmdbKey` reads exactly what they write, and null for anything
// else; and `titleKeyOf` gives a target's key when the target alone holds it,
// a TMDB title's among them (Task 3K-2), and none for an AniList title (Task
// 3K-3).
import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

/// What a key names, as `parseTmdbKey` gives it.
typedef _Named = ({TmdbKind kind, int id, int? season, int? episode});

const _sky = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');

void main() {
  test("a TMDB title's key is tmdb:<kind>:<id>", () {
    expect(tmdbTitleKey(TmdbKind.movie, 1), 'tmdb:movie:1');
    expect(tmdbTitleKey(TmdbKind.tv, 1001), 'tmdb:tv:1001');
    // The largest id a key holds: nine digits.
    expect(tmdbTitleKey(TmdbKind.movie, 999999999), 'tmdb:movie:999999999');
  });

  test("a TMDB episode's key is tmdb:tv:<id>:<season>:<episode>", () {
    expect(tmdbEpisodeKey(1001, 1, 2), 'tmdb:tv:1001:1:2');
    // The specials' season, and the smallest episode number.
    expect(tmdbEpisodeKey(1001, 0, 0), 'tmdb:tv:1001:0:0');
    // The largest season and episode a key holds: five digits each.
    expect(tmdbEpisodeKey(1, 99999, 99999), 'tmdb:tv:1:99999:99999');
  });

  test('the writers refuse what parseTmdbKey would not read', () {
    for (final id in [0, -1, 1000000000]) {
      for (final kind in TmdbKind.values) {
        expect(
          () => tmdbTitleKey(kind, id),
          throwsRangeError,
          reason: '${kind.name} $id',
        );
      }
      expect(
        () => tmdbEpisodeKey(id, 1, 2),
        throwsRangeError,
        reason: 'the series $id',
      );
    }
    for (final number in [-1, 100000]) {
      expect(
        () => tmdbEpisodeKey(1001, number, 2),
        throwsRangeError,
        reason: 'season $number',
      );
      expect(
        () => tmdbEpisodeKey(1001, 1, number),
        throwsRangeError,
        reason: 'episode $number',
      );
    }
  });

  test('every key reads back as what it names', () {
    final keys = <String, _Named>{
      tmdbTitleKey(TmdbKind.movie, 1): (
        kind: TmdbKind.movie,
        id: 1,
        season: null,
        episode: null,
      ),
      tmdbTitleKey(TmdbKind.tv, 1001): (
        kind: TmdbKind.tv,
        id: 1001,
        season: null,
        episode: null,
      ),
      tmdbTitleKey(TmdbKind.movie, 999999999): (
        kind: TmdbKind.movie,
        id: 999999999,
        season: null,
        episode: null,
      ),
      tmdbEpisodeKey(1001, 1, 2): (
        kind: TmdbKind.tv,
        id: 1001,
        season: 1,
        episode: 2,
      ),
      tmdbEpisodeKey(1001, 0, 0): (
        kind: TmdbKind.tv,
        id: 1001,
        season: 0,
        episode: 0,
      ),
      tmdbEpisodeKey(1, 99999, 99999): (
        kind: TmdbKind.tv,
        id: 1,
        season: 99999,
        episode: 99999,
      ),
    };
    expect(keys, hasLength(6));
    for (final MapEntry(key: key, value: named) in keys.entries) {
      expect(parseTmdbKey(key), named, reason: key);
    }
    // Every kind a title key is written for is read back, so a kind added to
    // the enum, written by its name, can't be one the reader refuses.
    for (final kind in TmdbKind.values) {
      final key = tmdbTitleKey(kind, 7);
      expect(parseTmdbKey(key), (
        kind: kind,
        id: 7,
        season: null,
        episode: null,
      ), reason: key);
    }
  });

  test('parseTmdbKey refuses what no writer writes', () {
    for (final key in [
      '',
      'tmdb',
      'tmdb:',
      'tmdb:movie',
      'tmdb:movie:',
      'tmdb:movie:0',
      'tmdb:movie:01',
      'tmdb:movie:+1',
      'tmdb:movie:-1',
      'tmdb:movie:1.0',
      'tmdb:movie:1000000000',
      'tmdb:show:1',
      'TMDB:movie:1',
      'tmdb:Movie:1',
      ' tmdb:movie:1',
      'tmdb:movie:1 ',
      // A film's "episode".
      'tmdb:movie:1:1:1',
      'tmdb:tv:1:1',
      'tmdb:tv:1:1:1:1',
      'tmdb:tv:1:01:1',
      'tmdb:tv:1:1:01',
      'tmdb:tv:1::1',
      'tmdb:tv:1:-1:2',
      'tmdb:tv:1:100000:1',
      // An episode key's series id, as a title's is refused (3K-1's review,
      // Minor 1): 0, a leading zero, ten digits.
      'tmdb:tv:0:1:1',
      'tmdb:tv:01:1:1',
      'tmdb:tv:1000000000:1:1',
      // Its episode number, as its season's is refused: past five digits, a
      // sign, none.
      'tmdb:tv:1:1:100000',
      'tmdb:tv:1:1:-1',
      'tmdb:tv:1:1:',
      // Its start and its case.
      ' tmdb:tv:1:1:1',
      'TMDB:tv:1:1:1',
      'tmdb:TV:1:1:1',
      // A key on one line of several, either kind.
      'tmdb:movie:1\n',
      'x\ntmdb:movie:1',
      'x\ntmdb:tv:1:1:1',
      // A provider title's address, and a Stremio title's meta id.
      'https://h.test/title/1',
      'tt0000001',
    ]) {
      expect(parseTmdbKey(key), isNull, reason: "'$key'");
    }
  });

  test(
    "titleKeyOf: a Stremio title's meta id, and none for a provider title",
    () {
      expect(
        titleKeyOf(
          const StremioTitle(
            'series',
            'tt0000002',
            addonRef: '0123456789abcdef',
          ),
        ),
        'tt0000002',
      );
      expect(
        titleKeyOf(const ProviderTitle(_sky, 'https://h.test/title/1')),
        isNull,
      );
    },
  );

  // Plan 3K (Task 3K-2; Ruling 3K-3, amended by M5): a TMDB title's arm.
  test("titleKeyOf: a TMDB title's key, and none for an id outside the keys' "
      'range', () {
    expect(titleKeyOf(const TmdbTitle(TmdbKind.tv, 1001)), 'tmdb:tv:1001');
    // The largest id a key holds, nine digits (3K-2's review, Minor 1).
    expect(
      titleKeyOf(const TmdbTitle(TmdbKind.movie, 999999999)),
      'tmdb:movie:999999999',
    );
    // The name is no part of the key.
    expect(
      titleKeyOf(const TmdbTitle(TmdbKind.movie, 1, name: 'Stand-in Film')),
      'tmdb:movie:1',
    );
    // No key holds these ids, and a String? that threw would surprise
    // every caller: each is null, and nothing throws.
    for (final target in const [
      TmdbTitle(TmdbKind.movie, 0),
      TmdbTitle(TmdbKind.movie, 1000000000),
      TmdbTitle(TmdbKind.tv, -1),
    ]) {
      expect(() => titleKeyOf(target), returnsNormally, reason: '$target');
      expect(titleKeyOf(target), isNull, reason: '$target');
    }
  });

  // Plan 3K (Task 3K-3; Ruling 3K-3): an AniList title's arm. Its key is the
  // TMDB title its load opens, which only the title service's checked load
  // knows (Ruling 3K-9), so the target alone holds none.
  test('titleKeyOf: an AniList title holds no key', () {
    for (final target in const [
      AniListTitle(1),
      AniListTitle(1, name: 'Stand-in Anime 1'),
      AniListTitle(999999999),
      // An id no location holds either: still none, and nothing throws.
      AniListTitle(0),
    ]) {
      expect(() => titleKeyOf(target), returnsNormally, reason: '$target');
      expect(titleKeyOf(target), isNull, reason: '$target');
    }
  });
}
