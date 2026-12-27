// Plan 3B (Ruling 3B-2): a grid page's target, carried in its location's
// query as a title page's is. A provider section writes the table's keys and
// reads them back; a query that names no grid gives null; a blank name is
// left out and unknown keys are ignored; equality covers the kind and every
// field; and `toString` is safe to log, with no address path.
//
// Plan 3G (Task 3G-9; Ruling 3G-11, Ruling 3G-22's location case): a Search
// section's grid, `kind=search`, writes its query, its section and its name
// and reads them back; a missing or blank query or section names no grid;
// it is of a kind of its own; and neither its `toString` nor its location
// holds a planted key or address, each compared as a truth value alone.
//
// Plan 3F (Task 3F-4; Ruling 3F-3): a TMDB list's grid, `kind=tmdb`, and an
// AniList section's, `kind=anilist`, each write their list or section, then
// their filters, their language and their name where given, in that order,
// and read them back equal. A blank list or section, a year or minScore
// that isn't a whole number, or a minRating that isn't finite names no
// grid; a blank optional is left out, written or read. Ruling 3B-35's case
// moves out of the null test, `kind=tmdb` now naming a TMDB list's grid.
// No two kinds are equal, and either's `toString` cuts an address to its
// host.
import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

/// A valid query, which a test spoils one key of.
const _section = <String, String>{
  'kind': 'section',
  'provider': 'p',
  'section': 's',
};

/// A valid Search section's query, which a test spoils one key of.
const _search = <String, String>{
  'kind': 'search',
  'q': 'dune',
  'section': 'nuvio:tmdb',
};

/// [query] as the router carries it: written into a grid page's location and
/// read back.
Map<String, String> _throughALocation(Map<String, String> query) =>
    Uri.parse(Uri(path: '/home/grid', queryParameters: query).toString())
        .queryParameters;

/// [value], known only at run time: an object built from it is a new one, and
/// never the canonical constant.
T _atRunTime<T>(T value) => value;

void main() {
  test('a provider section round-trips through its query', () {
    final cases = <GridTarget, Map<String, String>>{
      const ProviderSectionGrid(
        'skystream:pkg::sub',
        'trending',
        name: 'Trending',
      ): {
        'kind': 'section',
        'provider': 'skystream:pkg::sub',
        'section': 'trending',
        'name': 'Trending',
      },
      // No name: the page's header falls back to its own.
      const ProviderSectionGrid('p', 's'): _section,
      // The characters a query has to escape, spaces and Unicode included.
      const ProviderSectionGrid(
        'cloudstream:Repo/Example::Example Provider',
        'genre=Action&page=2#top?',
        name: 'Tom & Jerry: 100% + more · शीर्ष १० 🔥',
      ): {
        'kind': 'section',
        'provider': 'cloudstream:Repo/Example::Example Provider',
        'section': 'genre=Action&page=2#top?',
        'name': 'Tom & Jerry: 100% + more · शीर्ष १० 🔥',
      },
    };
    for (final MapEntry(key: target, value: query) in cases.entries) {
      expect(target.toQuery(), query, reason: '$target');
      expect(GridTarget.fromQuery(target.toQuery()), target, reason: '$target');
      expect(
        GridTarget.fromQuery(_throughALocation(target.toQuery())),
        target,
        reason: '$target, through a location',
      );
    }
  });

  // The 3B-1 review's M1 (Ruling 3B-35): the provider and the section are
  // opaque here, and the name is as the screen gave it. A padded value is kept
  // as it is, written and read, directly and through a location: a trimmed
  // provider or section would no longer match its source's key.
  test('a padded provider, section and name are kept as given', () {
    const target = ProviderSectionGrid(' p ', '\ts ', name: ' Trending ');
    const query = {
      'kind': 'section',
      'provider': ' p ',
      'section': '\ts ',
      'name': ' Trending ',
    };
    expect(target.toQuery(), query);
    for (final (how, read) in [
      ('directly', GridTarget.fromQuery(query)),
      ('through a location', GridTarget.fromQuery(_throughALocation(query))),
    ]) {
      expect(read, target, reason: how);
      final section = read! as ProviderSectionGrid;
      expect(
        [section.provider, section.section, section.name],
        [' p ', '\ts ', ' Trending '],
        reason: how,
      );
    }
  });

  test('a query that names no grid gives null', () {
    final spoilt = <String, Map<String, String>>{
      'an empty query': {},
      'no provider': {'kind': 'section', 'section': 's'},
      'a blank provider': {'kind': 'section', 'provider': '  ', 'section': 's'},
      'an empty section': {'kind': 'section', 'provider': 'p', 'section': ''},
      // Each of these differs from a valid query in one key.
      'no kind': {..._section}..remove('kind'),
      'kind=nope': {..._section, 'kind': 'nope'},
      'an empty provider': {..._section, 'provider': ''},
      'no section': {..._section}..remove('section'),
      'a blank section': {..._section, 'section': ' '},
    };
    for (final MapEntry(key: what, value: query) in spoilt.entries) {
      expect(GridTarget.fromQuery(query), isNull, reason: what);
    }
    // The valid query they spoil names a grid.
    expect(GridTarget.fromQuery(_section), const ProviderSectionGrid('p', 's'));
  });

  test(
    'a blank name is left out, written or read, and unknown keys are ignored',
    () {
      for (final blank in ['', '   ']) {
        expect(
          ProviderSectionGrid('p', 's', name: blank).toQuery(),
          _section,
          reason: '"$blank"',
        );
      }
      // What rule 2 keeps out of a target, among the keys it ignores.
      final read = GridTarget.fromQuery({
        ..._section,
        'name': ' ',
        'poster': 'https://h.test/p.jpg',
        'headers': 'Referer: https://h.test/',
        'addon': 'https://h.test/k3y/manifest.json',
        'x': '1',
      });
      expect(read, const ProviderSectionGrid('p', 's'));
      expect(read!.toQuery(), _section);
      expect(
        GridTarget.fromQuery({..._section, 'name': '', 'y': '2'}),
        const ProviderSectionGrid('p', 's'),
      );
    },
  );

  test('equality and hashCode cover the kind and every field', () {
    const target = ProviderSectionGrid('p', 's', name: 'n');
    // Built at run time, so equal and not identical.
    final same = ProviderSectionGrid(_atRunTime('p'), 's', name: 'n');
    expect(identical(same, target), isFalse);
    expect(same, target);
    expect(same.hashCode, target.hashCode);
    for (final other in [
      const ProviderSectionGrid('q', 's', name: 'n'),
      const ProviderSectionGrid('p', 't', name: 'n'),
      const ProviderSectionGrid('p', 's', name: 'm'),
      const ProviderSectionGrid('p', 's'),
    ]) {
      expect(other, isNot(target), reason: '$other');
      // A field left out of the hash would let these collide.
      expect(other.hashCode, isNot(target.hashCode), reason: '$other');
    }
    // The kind is hashed with the fields, so another kind with the same
    // fields (the search section's, as a case below pins) does not collide
    // with this one; nor is the fields' hash alone what it is.
    expect(target.hashCode, isNot(Object.hash('p', 's', 'n')));
    expect(<GridTarget>{target, same}, hasLength(1));
  });

  test('toString holds no address path', () {
    const target = ProviderSectionGrid(
      'https://h.test/a/b',
      'trending',
      name: 'Trending',
    );
    final text = '$target';
    expect(text, contains('h.test'));
    expect(text, isNot(contains('/a/b')));
    expect(text, contains('trending'));
    expect(text, contains('Trending'));
    // A section and a name are the provider's to choose, and are cut too.
    expect(
      '${const ProviderSectionGrid('p', 'https://h.test/k3y/s', name: 'https://h.test/k3y/n')}',
      isNot(contains('k3y')),
    );
  });

  test('SearchSectionGrid round-trips its query with kind=search, q, section '
      'and name', () {
    final cases = <GridTarget, Map<String, String>>{
      const SearchSectionGrid('dune', 'skystream:pkg::sub', name: 'Films'): {
        'kind': 'search',
        'q': 'dune',
        'section': 'skystream:pkg::sub',
        'name': 'Films',
      },
      // No name: the grid's source names it by its entry.
      const SearchSectionGrid('dune', 'nuvio:tmdb'): _search,
      // A Stremio add-on's section, by its ref: never the add-on's address.
      const SearchSectionGrid(
        'the matrix',
        'stremio:0123456789abcdef',
        name: 'Add-on',
      ): {
        'kind': 'search',
        'q': 'the matrix',
        'section': 'stremio:0123456789abcdef',
        'name': 'Add-on',
      },
      // The characters a query has to escape, spaces and Unicode included.
      const SearchSectionGrid(
        'Tom & Jerry: 100% + more?#top · शीर्ष १० 🔥',
        'cs3:a1b2c3d4e5/Example/Example Provider',
        name: 'Example Provider',
      ): {
        'kind': 'search',
        'q': 'Tom & Jerry: 100% + more?#top · शीर्ष १० 🔥',
        'section': 'cs3:a1b2c3d4e5/Example/Example Provider',
        'name': 'Example Provider',
      },
    };
    for (final MapEntry(key: target, value: query) in cases.entries) {
      expect(target.toQuery(), query, reason: '$target');
      expect(GridTarget.fromQuery(target.toQuery()), target, reason: '$target');
      expect(
        GridTarget.fromQuery(_throughALocation(target.toQuery())),
        target,
        reason: '$target, through a location',
      );
    }
    final read = GridTarget.fromQuery(_search)! as SearchSectionGrid;
    expect([read.query, read.section, read.name], ['dune', 'nuvio:tmdb', null]);
  });

  test('fromQuery refuses a missing or blank q or section, and ignores a '
      'blank name', () {
    final spoilt = <String, Map<String, String>>{
      // Each of these differs from a valid query in one key.
      'no q': {..._search}..remove('q'),
      'an empty q': {..._search, 'q': ''},
      'a blank q': {..._search, 'q': ' \t '},
      'no section': {..._search}..remove('section'),
      'an empty section': {..._search, 'section': ''},
      'a blank section': {..._search, 'section': '  '},
      // A provider section's keys name no search section.
      'a provider in place of q': {
        'kind': 'search',
        'provider': 'dune',
        'section': 'nuvio:tmdb',
      },
    };
    for (final MapEntry(key: what, value: query) in spoilt.entries) {
      expect(GridTarget.fromQuery(query), isNull, reason: what);
    }
    // The valid query they spoil names the grid.
    expect(
      GridTarget.fromQuery(_search),
      const SearchSectionGrid('dune', 'nuvio:tmdb'),
    );
    // A blank name is left out, written or read, and unknown keys are
    // ignored.
    for (final blank in ['', '   ']) {
      expect(
        SearchSectionGrid('dune', 'nuvio:tmdb', name: blank).toQuery(),
        _search,
        reason: '"$blank"',
      );
      expect(
        GridTarget.fromQuery({..._search, 'name': blank, 'x': '1'}),
        const SearchSectionGrid('dune', 'nuvio:tmdb'),
        reason: '"$blank"',
      );
    }
    expect(
      GridTarget.fromQuery({..._search, 'name': 'TMDB', 'provider': 'p'}),
      const SearchSectionGrid('dune', 'nuvio:tmdb', name: 'TMDB'),
    );
  });

  test('equal by kind and fields, and unequal to a ProviderSectionGrid of the '
      'same section', () {
    const target = SearchSectionGrid('dune', 's', name: 'n');
    // Built at run time, so equal and not identical.
    final same = SearchSectionGrid(_atRunTime('dune'), 's', name: 'n');
    expect(identical(same, target), isFalse);
    expect(same, target);
    expect(same.hashCode, target.hashCode);
    for (final other in [
      const SearchSectionGrid('arrival', 's', name: 'n'),
      const SearchSectionGrid('dune', 't', name: 'n'),
      const SearchSectionGrid('dune', 's', name: 'm'),
      const SearchSectionGrid('dune', 's'),
    ]) {
      expect(other, isNot(target), reason: '$other');
      // A field left out of the hash would let these collide.
      expect(other.hashCode, isNot(target.hashCode), reason: '$other');
    }
    // A provider section of the same fields is of another kind, whichever
    // side asks, and the kind is hashed with the fields.
    const provider = ProviderSectionGrid('dune', 's', name: 'n');
    expect(provider, isNot(target));
    expect(target, isNot(provider));
    expect(provider.hashCode, isNot(target.hashCode));
    expect(<GridTarget>{target, same, provider}, hasLength(2));
  });

  test('its toString holds no query, and its query no key or address', () {
    // Made up, planted where a person or a provider could put them: a query
    // that holds an address with a key in it, and an add-on's address with a
    // token, offered as keys of the location's query.
    const key = 'made-up-3g9-key-4471';
    const token = 'made-up-3g9-token-0632';
    const typed = 'dune https://query.test/$key/x';
    const target = SearchSectionGrid(
      typed,
      'stremio:0123456789abcdef',
      name: 'Add-on',
    );

    // Its section and its query's length, never the query.
    expect(
      '${const SearchSectionGrid('dune', 'nuvio:tmdb', name: 'TMDB')}',
      'SearchSectionGrid(section: nuvio:tmdb, 4 characters)',
    );
    final text = '$target';
    expect(
      text ==
          'SearchSectionGrid(section: stremio:0123456789abcdef, '
              '${typed.length} characters)',
      isTrue,
    );
    for (final planted in [key, 'dune', 'query.test']) {
      expect(text.contains(planted), isFalse);
    }
    // A section id is the provider's to choose, and an address in it is cut
    // to its host.
    expect(
      '${const SearchSectionGrid('dune', 'https://h.test/k3y/s')}'.contains(
        'k3y',
      ),
      isFalse,
    );

    // Its location holds the query as typed and the section's id alone: the
    // add-on's address, its poster and its headers are keys no target reads,
    // and none of them is written back.
    final read = GridTarget.fromQuery({
      ...target.toQuery(),
      'addon': 'https://addon.test/$token/manifest.json',
      'poster': 'https://image.test/$token/p.jpg',
      'headers': 'Authorization: Bearer $token',
    })!;
    expect(read == target, isTrue);
    final location = Uri(
      path: '/search/grid',
      queryParameters: read.toQuery(),
    ).toString();
    expect(location.contains(token), isFalse);
    expect(location.contains('addon.test'), isFalse);
    expect(location.contains('image.test'), isFalse);
    expect(
      read.toQuery().keys.toSet().difference({'kind', 'q', 'section', 'name'}),
      isEmpty,
    );
    expect(read.toQuery()['q'] == typed, isTrue);
  });

  // Plan 3F (Task 3F-4; Ruling 3F-3): a TMDB row's grid and an Anime row's,
  // each with the filters, the language and the name its View all gives.

  test("a TmdbListGrid's query is kind=tmdb, list, then genre, year, "
      'minRating, language and name where given, and reads back equal', () {
    final cases = <TmdbListGrid, List<(String, String)>>{
      // Every key, as a row's View all writes them with every filter set.
      const TmdbListGrid(
        'popularMovies',
        genre: '28',
        year: 2024,
        minRating: 7.5,
        language: 'kn-IN',
        name: 'Popular Movies',
      ): [
        ('kind', 'tmdb'),
        ('list', 'popularMovies'),
        ('genre', '28'),
        ('year', '2024'),
        ('minRating', '7.5'),
        ('language', 'kn-IN'),
        ('name', 'Popular Movies'),
      ],
      // No filter and no name: the list alone.
      const TmdbListGrid('trendingTv'): [
        ('kind', 'tmdb'),
        ('list', 'trendingTv'),
      ],
      // Some given, in the same order, the rest left out; a whole rating is
      // written as Dart writes a double.
      const TmdbListGrid(
        'topRatedTv',
        year: 1999,
        minRating: 7.0,
        name: 'Top',
      ): [
        ('kind', 'tmdb'),
        ('list', 'topRatedTv'),
        ('year', '1999'),
        ('minRating', '7.0'),
        ('name', 'Top'),
      ],
      // The characters a query has to escape, spaces and Unicode included.
      const TmdbListGrid(
        'airingTodayTv',
        genre: '10765',
        language: 'zh-TW',
        name: 'Tom & Jerry: 100% + more?#top · शीर्ष १० 🔥',
      ): [
        ('kind', 'tmdb'),
        ('list', 'airingTodayTv'),
        ('genre', '10765'),
        ('language', 'zh-TW'),
        ('name', 'Tom & Jerry: 100% + more?#top · शीर्ष १० 🔥'),
      ],
    };
    for (final MapEntry(key: target, value: written) in cases.entries) {
      final query = target.toQuery();
      expect(
        [for (final MapEntry(:key, :value) in query.entries) (key, value)],
        written,
        reason: '$target',
      );
      expect(GridTarget.fromQuery(query), target, reason: '$target');
      expect(
        GridTarget.fromQuery(_throughALocation(query)),
        target,
        reason: '$target, through a location',
      );
    }
    final read = GridTarget.fromQuery(cases.keys.first.toQuery())!;
    expect(read, isA<TmdbListGrid>());
    read as TmdbListGrid;
    expect(
      [
        read.list,
        read.genre,
        read.year,
        read.minRating,
        read.language,
        read.name,
      ],
      ['popularMovies', '28', 2024, 7.5, 'kn-IN', 'Popular Movies'],
    );
  });

  test("an AniListSectionGrid's query is kind=anilist, section, then genre, "
      'year, minScore, titleLanguage and name where given, and reads back '
      'equal', () {
    final cases = <AniListSectionGrid, List<(String, String)>>{
      // Every key, as a row's View all writes them with every filter set.
      const AniListSectionGrid(
        'trending',
        genre: 'Slice of Life',
        year: 2025,
        minScore: 70,
        titleLanguage: 'romaji',
        name: 'Trending right now',
      ): [
        ('kind', 'anilist'),
        ('section', 'trending'),
        ('genre', 'Slice of Life'),
        ('year', '2025'),
        ('minScore', '70'),
        ('titleLanguage', 'romaji'),
        ('name', 'Trending right now'),
      ],
      // No filter and no name: the section alone.
      const AniListSectionGrid('comingSoon'): [
        ('kind', 'anilist'),
        ('section', 'comingSoon'),
      ],
      // Some given, in the same order, the rest left out.
      const AniListSectionGrid(
        'movies',
        minScore: 80,
        titleLanguage: 'native',
      ): [
        ('kind', 'anilist'),
        ('section', 'movies'),
        ('minScore', '80'),
        ('titleLanguage', 'native'),
      ],
      // The characters a query has to escape, spaces and Unicode included.
      const AniListSectionGrid(
        'topSeason',
        genre: 'Sci-Fi',
        year: 2026,
        name: 'Tom & Jerry: 100% + more?#top · ಕನ್ನಡ 🔥',
      ): [
        ('kind', 'anilist'),
        ('section', 'topSeason'),
        ('genre', 'Sci-Fi'),
        ('year', '2026'),
        ('name', 'Tom & Jerry: 100% + more?#top · ಕನ್ನಡ 🔥'),
      ],
    };
    for (final MapEntry(key: target, value: written) in cases.entries) {
      final query = target.toQuery();
      expect(
        [for (final MapEntry(:key, :value) in query.entries) (key, value)],
        written,
        reason: '$target',
      );
      expect(GridTarget.fromQuery(query), target, reason: '$target');
      expect(
        GridTarget.fromQuery(_throughALocation(query)),
        target,
        reason: '$target, through a location',
      );
    }
    final read = GridTarget.fromQuery(cases.keys.first.toQuery())!;
    expect(read, isA<AniListSectionGrid>());
    read as AniListSectionGrid;
    expect(
      [
        read.section,
        read.genre,
        read.year,
        read.minScore,
        read.titleLanguage,
        read.name,
      ],
      ['trending', 'Slice of Life', 2025, 70, 'romaji', 'Trending right now'],
    );
  });

  test("a blank list or section, a year or minScore that isn't a whole "
      "number, or a minRating that isn't a finite number names no target", () {
    const tmdb = <String, String>{'kind': 'tmdb', 'list': 'popularMovies'};
    const anilist = <String, String>{'kind': 'anilist', 'section': 'trending'};
    final spoilt = <String, Map<String, String>>{
      'no list': {'kind': 'tmdb'},
      'an empty list': {...tmdb, 'list': ''},
      'a blank list': {...tmdb, 'list': ' \t '},
      'a section in place of a list': {
        'kind': 'tmdb',
        'section': 'popularMovies',
      },
      'no section': {'kind': 'anilist'},
      'an empty section': {...anilist, 'section': ''},
      'a blank section': {...anilist, 'section': '  '},
      'a list in place of a section': {'kind': 'anilist', 'list': 'trending'},
      // Each of these differs from a valid query in one value.
      'a year with a fraction': {...tmdb, 'year': '2024.5'},
      'a year written as a double': {...tmdb, 'year': '2024.0'},
      'a year with an exponent': {...tmdb, 'year': '2e3'},
      'a year in words': {...tmdb, 'year': 'last year'},
      'a year past a 64-bit int': {...tmdb, 'year': '99999999999999999999'},
      "an anime's year with a fraction": {...anilist, 'year': '2025.5'},
      'a minScore with a fraction': {...anilist, 'minScore': '70.5'},
      'a minScore in words': {...anilist, 'minScore': 'high'},
      'a minRating in words': {...tmdb, 'minRating': 'seven'},
      'a minRating of NaN': {...tmdb, 'minRating': 'NaN'},
      'a minRating of Infinity': {...tmdb, 'minRating': 'Infinity'},
      'a minRating of -Infinity': {...tmdb, 'minRating': '-Infinity'},
      'a minRating past a double': {...tmdb, 'minRating': '1e309'},
    };
    for (final MapEntry(key: what, value: query) in spoilt.entries) {
      expect(GridTarget.fromQuery(query), isNull, reason: what);
    }
    // The valid queries they spoil name a grid each, and so do their numbers
    // as int.tryParse and double.tryParse read them.
    expect(GridTarget.fromQuery(tmdb), const TmdbListGrid('popularMovies'));
    expect(GridTarget.fromQuery(anilist), const AniListSectionGrid('trending'));
    expect(
      GridTarget.fromQuery({...tmdb, 'year': '2024', 'minRating': '6.25'}),
      const TmdbListGrid('popularMovies', year: 2024, minRating: 6.25),
    );
    expect(
      GridTarget.fromQuery({...anilist, 'year': '2025', 'minScore': '60'}),
      const AniListSectionGrid('trending', year: 2025, minScore: 60),
    );
  });

  test('a blank optional of either kind is left out, written or read', () {
    const tmdb = <String, String>{'kind': 'tmdb', 'list': 'popularMovies'};
    const anilist = <String, String>{'kind': 'anilist', 'section': 'trending'};
    for (final blank in ['', '   ', ' \t ']) {
      expect(
        TmdbListGrid(
          'popularMovies',
          genre: blank,
          language: blank,
          name: blank,
        ).toQuery(),
        tmdb,
        reason: '"$blank"',
      );
      expect(
        AniListSectionGrid(
          'trending',
          genre: blank,
          titleLanguage: blank,
          name: blank,
        ).toQuery(),
        anilist,
        reason: '"$blank"',
      );
      expect(
        GridTarget.fromQuery({
          ...tmdb,
          'genre': blank,
          'year': blank,
          'minRating': blank,
          'language': blank,
          'name': blank,
        }),
        const TmdbListGrid('popularMovies'),
        reason: '"$blank"',
      );
      expect(
        GridTarget.fromQuery({
          ...anilist,
          'genre': blank,
          'year': blank,
          'minScore': blank,
          'titleLanguage': blank,
          'name': blank,
        }),
        const AniListSectionGrid('trending'),
        reason: '"$blank"',
      );
    }
    // What rule 2 keeps out of a target, among the keys of no kind, and the
    // other kind's keys, are ignored, and none is written back.
    final read = GridTarget.fromQuery({
      ...tmdb,
      'poster': 'https://h.test/p.jpg',
      'headers': 'Referer: https://h.test/',
      'type': 'movie',
      'minScore': '70',
      'titleLanguage': 'romaji',
    });
    expect(read, const TmdbListGrid('popularMovies'));
    expect(read!.toQuery(), tmdb);
    expect(
      GridTarget.fromQuery({
        ...anilist,
        'minRating': '7.5',
        'language': 'kn-IN',
        'x': '1',
      }),
      const AniListSectionGrid('trending'),
    );
  });

  // Ruling 3B-35's carry (OV3:1260): once moved out of the null test, a
  // TMDB list's query names its grid whatever its list. No TmdbList is
  // named `popular`, so its source is unavailable, which the source's test
  // pins (Ruling 3F-4).
  test("{kind: tmdb, list: popular} names TmdbListGrid('popular')", () {
    final read = GridTarget.fromQuery({'kind': 'tmdb', 'list': 'popular'});
    expect(read, const TmdbListGrid('popular'));
    expect(read!.toQuery(), {'kind': 'tmdb', 'list': 'popular'});
  });

  test('targets of two kinds are never equal, even with one section and one '
      'name', () {
    // Within a kind, equal by every field: built at run time, so equal and
    // not identical, and another target, with another hash, when any one
    // field differs.
    const tmdb = TmdbListGrid(
      'trending',
      genre: '16',
      year: 2024,
      minRating: 7.0,
      language: 'ja-JP',
      name: 'Trending',
    );
    final sameTmdb = TmdbListGrid(
      _atRunTime('trending'),
      genre: '16',
      year: 2024,
      minRating: 7.0,
      language: 'ja-JP',
      name: 'Trending',
    );
    expect(identical(sameTmdb, tmdb), isFalse);
    expect(sameTmdb, tmdb);
    expect(sameTmdb.hashCode, tmdb.hashCode);
    for (final other in const [
      TmdbListGrid(
        'popularMovies',
        genre: '16',
        year: 2024,
        minRating: 7.0,
        language: 'ja-JP',
        name: 'Trending',
      ),
      TmdbListGrid(
        'trending',
        genre: '35',
        year: 2024,
        minRating: 7.0,
        language: 'ja-JP',
        name: 'Trending',
      ),
      TmdbListGrid(
        'trending',
        genre: '16',
        year: 2023,
        minRating: 7.0,
        language: 'ja-JP',
        name: 'Trending',
      ),
      TmdbListGrid(
        'trending',
        genre: '16',
        year: 2024,
        minRating: 6.0,
        language: 'ja-JP',
        name: 'Trending',
      ),
      TmdbListGrid(
        'trending',
        genre: '16',
        year: 2024,
        minRating: 7.0,
        language: 'ko-KR',
        name: 'Trending',
      ),
      TmdbListGrid(
        'trending',
        genre: '16',
        year: 2024,
        minRating: 7.0,
        language: 'ja-JP',
        name: 'Top',
      ),
      TmdbListGrid('trending'),
    ]) {
      expect(other, isNot(tmdb), reason: '$other');
      expect(other.hashCode, isNot(tmdb.hashCode), reason: '$other');
    }
    const anilist = AniListSectionGrid(
      'trending',
      genre: 'Action',
      year: 2024,
      minScore: 70,
      titleLanguage: 'romaji',
      name: 'Trending',
    );
    final sameAniList = AniListSectionGrid(
      _atRunTime('trending'),
      genre: 'Action',
      year: 2024,
      minScore: 70,
      titleLanguage: 'romaji',
      name: 'Trending',
    );
    expect(identical(sameAniList, anilist), isFalse);
    expect(sameAniList, anilist);
    expect(sameAniList.hashCode, anilist.hashCode);
    for (final other in const [
      AniListSectionGrid(
        'movies',
        genre: 'Action',
        year: 2024,
        minScore: 70,
        titleLanguage: 'romaji',
        name: 'Trending',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Drama',
        year: 2024,
        minScore: 70,
        titleLanguage: 'romaji',
        name: 'Trending',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        year: 2023,
        minScore: 70,
        titleLanguage: 'romaji',
        name: 'Trending',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        year: 2024,
        minScore: 60,
        titleLanguage: 'romaji',
        name: 'Trending',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        year: 2024,
        minScore: 70,
        titleLanguage: 'native',
        name: 'Trending',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        year: 2024,
        minScore: 70,
        titleLanguage: 'romaji',
        name: 'Top',
      ),
      AniListSectionGrid('trending'),
    ]) {
      expect(other, isNot(anilist), reason: '$other');
      expect(other.hashCode, isNot(anilist.hashCode), reason: '$other');
    }

    // Across kinds: one section and one name, whichever side asks, and the
    // kind hashed with the fields.
    const kinds = <GridTarget>[
      TmdbListGrid('trending', name: 'Trending'),
      AniListSectionGrid('trending', name: 'Trending'),
      ProviderSectionGrid('trending', 'trending', name: 'Trending'),
      SearchSectionGrid('trending', 'trending', name: 'Trending'),
    ];
    for (final one in kinds) {
      for (final other in kinds) {
        if (identical(one, other)) continue;
        expect(one == other, isFalse, reason: '$one, $other');
        expect(one.hashCode, isNot(other.hashCode), reason: '$one, $other');
      }
    }
    expect(<GridTarget>{...kinds}, hasLength(4));
  });

  test("either kind's toString cuts an address in its name to its host", () {
    // Every field, none of which is a secret: a list or section, the
    // filters, a language and the name.
    expect(
      '${const TmdbListGrid('popularMovies', genre: '28', year: 2024, minRating: 7.5, language: 'kn-IN', name: 'Popular Movies')}',
      'TmdbListGrid(popularMovies, genre: 28, year: 2024, minRating: 7.5, '
          'language: kn-IN, name: Popular Movies)',
    );
    expect(
      '${const AniListSectionGrid('trending', genre: 'Action', year: 2025, minScore: 70, titleLanguage: 'romaji', name: 'Trending right now')}',
      'AniListSectionGrid(trending, genre: Action, year: 2025, minScore: 70, '
          'titleLanguage: romaji, name: Trending right now)',
    );
    expect('${const TmdbListGrid('trendingTv')}', 'TmdbListGrid(trendingTv)');
    expect(
      '${const AniListSectionGrid('movies')}',
      'AniListSectionGrid(movies)',
    );

    // An address in the name is cut to its host, the rest kept.
    for (final target in const <GridTarget>[
      TmdbListGrid(
        'popularMovies',
        genre: '28',
        name: 'https://h.test/k3y/n?api=k3y',
      ),
      AniListSectionGrid(
        'trending',
        genre: 'Action',
        name: 'https://h.test/k3y/n?api=k3y',
      ),
    ]) {
      final text = '$target';
      expect(text.contains('h.test'), isTrue);
      expect(text.contains('k3y'), isFalse);
      expect(text.contains('genre: '), isTrue);
    }
    // So is one in a list or a section, which a link names as it likes.
    expect(
      '${const TmdbListGrid('https://h.test/k3y/l')}'.contains('k3y'),
      isFalse,
    );
    expect(
      '${const AniListSectionGrid('https://h.test/k3y/s')}'.contains('k3y'),
      isFalse,
    );
  });
  test('the grid of "For you" is its kind alone', () {
    final read = GridTarget.fromQuery({'kind': 'for-you', 'name': 'x'});
    expect(read, const ForYouGrid());
    expect(read.hashCode, const ForYouGrid().hashCode);
    expect(read!.toQuery(), {'kind': 'for-you'});
    expect(read.name, isNull);
    expect(read, isNot(const TmdbListGrid('for-you')));
  });
}
