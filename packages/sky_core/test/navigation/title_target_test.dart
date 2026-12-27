// Plan 2J (Ruling 2J-1): a title page's target, carried in its location's
// query. Each kind writes the table's keys and reads them back; a query that
// does not parse gives null; a malformed add-on ref is dropped and the target
// kept; blank optionals and unknown keys are left out; equality covers every
// field; and `toString` is safe to log, with no address path.
//
// Plan 3K (Task 3K-2; Ruling 3K-2; Review Focus 1): a TMDB title's target,
// keyed kind=tmdb, type, id, then name. Its id is read only in the one
// spelling `toQuery` writes, so a link that mangles one names no title. Task
// 3K-3: an AniList title's, keyed kind=anilist, id, then name, its id read
// the same way.
import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

const _sky = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');
const _cs = ExtensionId(ExtensionSystem.cloudstream, 'Repo/Example');

/// A ref as `stremioAddonRef` makes one: 16 lowercase hex characters.
const _ref = '0123456789abcdef';

/// A valid query of each kind, which a test spoils one key of.
const _provider = <String, String>{
  'kind': 'provider',
  'system': 'skystream',
  'plugin': 'com.example.plugin',
  'address': 'https://h.test/title/1',
};
const _stremio = <String, String>{
  'kind': 'stremio',
  'type': 'movie',
  'id': 'tt1',
};
const _tmdb = <String, String>{'kind': 'tmdb', 'type': 'movie', 'id': '1'};
const _aniList = <String, String>{'kind': 'anilist', 'id': '1'};

/// [query] as the router carries it: written into a location and read back.
Map<String, String> _throughALocation(Map<String, String> query) =>
    Uri.parse(Uri(path: '/title', queryParameters: query).toString())
        .queryParameters;

/// [value], known only at run time: an object built from it is a new one, and
/// never the canonical constant.
T _atRunTime<T>(T value) => value;

void main() {
  test('each kind round-trips through its query', () {
    final cases = <TitleTarget, Map<String, String>>{
      const ProviderTitle(_sky, 'https://h.test/title/1'): _provider,
      // Every optional, with the characters a query has to escape.
      const ProviderTitle(
        _cs,
        '/watch?id=1&ep=2#t',
        provider: 'Example Provider',
        name: 'Tom & Jerry: 100% = fun #1',
      ): {
        'kind': 'provider',
        'system': 'cloudstream',
        'plugin': 'Repo/Example',
        'address': '/watch?id=1&ep=2#t',
        'provider': 'Example Provider',
        'name': 'Tom & Jerry: 100% = fun #1',
      },
      const StremioTitle('movie', 'tt1'): _stremio,
      const StremioTitle(
        'series',
        'kitsu:123',
        addonRef: _ref,
        name: 'Frieren: Beyond Journey’s End',
      ): {
        'kind': 'stremio',
        'type': 'series',
        'id': 'kitsu:123',
        'addon': _ref,
        'name': 'Frieren: Beyond Journey’s End',
      },
    };
    for (final MapEntry(key: target, value: query) in cases.entries) {
      expect(target.toQuery(), query, reason: '$target');
      expect(
        TitleTarget.fromQuery(target.toQuery()),
        target,
        reason: '$target',
      );
      expect(
        TitleTarget.fromQuery(_throughALocation(target.toQuery())),
        target,
        reason: '$target, through a location',
      );
    }
  });

  test('a query that does not parse gives null', () {
    final spoilt = <String, Map<String, String>>{
      'no kind': {..._stremio}..remove('kind'),
      'kind=nope': {..._stremio, 'kind': 'nope'},
      'system=nuvio': {..._provider, 'system': 'nuvio'},
      'system=stremio': {..._provider, 'system': 'stremio'},
      'no system': {..._provider}..remove('system'),
      'no plugin': {..._provider}..remove('plugin'),
      'a blank plugin': {..._provider, 'plugin': ' '},
      'an empty plugin': {..._provider, 'plugin': ''},
      'no address': {..._provider}..remove('address'),
      'an empty address': {..._provider, 'address': ''},
      'no type': {..._stremio}..remove('type'),
      'a blank type': {..._stremio, 'type': ' '},
      'no id': {..._stremio}..remove('id'),
      'a blank id': {..._stremio, 'id': '  '},
      'an empty query': {},
    };
    for (final MapEntry(key: what, value: query) in spoilt.entries) {
      expect(TitleTarget.fromQuery(query), isNull, reason: what);
    }
    // Each spoilt query differs from a valid one in that key alone.
    expect(TitleTarget.fromQuery(_provider), isA<ProviderTitle>());
    expect(TitleTarget.fromQuery(_stremio), isA<StremioTitle>());
  });

  test('a malformed addon is dropped, the target kept', () {
    for (final addon in [
      'ABC',
      '0123456789abcdef0', // 17 hex characters
      '0123456789abcde', // 15
      '0123456789ABCDEF', // 16, not lowercase
    ]) {
      expect(
        TitleTarget.fromQuery({..._stremio, 'addon': addon, 'name': 'Dune'}),
        const StremioTitle('movie', 'tt1', name: 'Dune'),
        reason: addon,
      );
    }
    expect(
      TitleTarget.fromQuery({..._stremio, 'addon': _ref}),
      const StremioTitle('movie', 'tt1', addonRef: _ref),
    );
    // Nor does a target write one: a ref that is no ref never reaches a
    // location, an add-on's address least of all.
    expect(
      const StremioTitle(
        'movie',
        'tt1',
        addonRef: 'https://h.test/k3y/manifest.json',
      ).toQuery(),
      _stremio,
    );
  });

  test('blank optionals and unknown keys are left out', () {
    expect(
      const ProviderTitle(
        _sky,
        'https://h.test/title/1',
        provider: '',
        name: ' ',
      ).toQuery(),
      _provider,
    );
    expect(
      const StremioTitle('movie', 'tt1', addonRef: '', name: '').toQuery(),
      _stremio,
    );
    final read = TitleTarget.fromQuery({
      ..._provider,
      'provider': ' ',
      'name': '',
      'poster': 'https://h.test/p.jpg',
      'x': '1',
    });
    expect(read, const ProviderTitle(_sky, 'https://h.test/title/1'));
    expect(read!.toQuery(), _provider);
    expect(
      TitleTarget.fromQuery({..._stremio, 'name': '  ', 'addon': '', 'y': '2'}),
      const StremioTitle('movie', 'tt1'),
    );
  });

  test('equality and hashCode cover every field', () {
    const provider = ProviderTitle(_sky, 'a', provider: 'p', name: 'n');
    const stremio = StremioTitle('movie', 'tt1', addonRef: _ref, name: 'n');
    // Built at run time, so equal and not identical.
    final sameProvider = ProviderTitle(
      ExtensionId(ExtensionSystem.skystream, _atRunTime('com.example.plugin')),
      'a',
      provider: 'p',
      name: 'n',
    );
    final sameStremio = StremioTitle(
      'movie',
      _atRunTime('tt1'),
      addonRef: _ref,
      name: 'n',
    );
    expect(identical(sameProvider, provider), isFalse);
    expect(sameProvider, provider);
    expect(sameProvider.hashCode, provider.hashCode);
    expect(sameStremio, stremio);
    expect(sameStremio.hashCode, stremio.hashCode);
    for (final other in [
      const ProviderTitle(_cs, 'a', provider: 'p', name: 'n'),
      const ProviderTitle(_sky, 'b', provider: 'p', name: 'n'),
      const ProviderTitle(_sky, 'a', provider: 'q', name: 'n'),
      const ProviderTitle(_sky, 'a', name: 'n'),
      const ProviderTitle(_sky, 'a', provider: 'p', name: 'm'),
      const ProviderTitle(_sky, 'a', provider: 'p'),
    ]) {
      expect(other, isNot(provider), reason: '$other');
      // A field left out of the hash would let these collide.
      expect(other.hashCode, isNot(provider.hashCode), reason: '$other');
    }
    for (final other in [
      const StremioTitle('series', 'tt1', addonRef: _ref, name: 'n'),
      const StremioTitle('movie', 'tt2', addonRef: _ref, name: 'n'),
      const StremioTitle(
        'movie',
        'tt1',
        addonRef: 'fedcba9876543210',
        name: 'n',
      ),
      const StremioTitle('movie', 'tt1', name: 'n'),
      const StremioTitle('movie', 'tt1', addonRef: _ref, name: 'm'),
      const StremioTitle('movie', 'tt1', addonRef: _ref),
    ]) {
      expect(other, isNot(stremio), reason: '$other');
      // A field left out of the hash would let these collide.
      expect(other.hashCode, isNot(stremio.hashCode), reason: '$other');
    }
    expect(provider, isNot(stremio));
    expect(<TitleTarget>{
      provider,
      sameProvider,
      stremio,
      sameStremio,
    }, hasLength(2));
  });

  test('toString holds no address path', () {
    const target = ProviderTitle(
      _sky,
      'https://h.test/k3y/x',
      provider: 'sub',
      name: 'Dune',
    );
    final text = '$target';
    expect(text, isNot(contains('k3y')));
    expect(text, contains('h.test'));
    expect(text, contains(_sky.label));
    expect(text, contains('Dune'));
    expect(
      '${const StremioTitle('movie', 'https://h.test/k3y/meta', addonRef: _ref)}',
      isNot(contains('k3y')),
    );
  });

  test("a TMDB title's query is kind=tmdb, type, id, then name", () {
    const series = TmdbTitle(TmdbKind.tv, 1001, name: 'Stand-in Series 1001');
    expect(series.toQuery(), {
      'kind': 'tmdb',
      'type': 'tv',
      'id': '1001',
      'name': 'Stand-in Series 1001',
    });
    // In that order: a location lists the keys as the query holds them.
    expect(series.toQuery().keys, ['kind', 'type', 'id', 'name']);
    expect(TitleTarget.fromQuery(series.toQuery()), series);
    expect(TitleTarget.fromQuery(_throughALocation(series.toQuery())), series);
    // A film with no name, and the largest id a key holds, nine digits, with
    // a name a query has to escape.
    for (final film in const [
      TmdbTitle(TmdbKind.movie, 1),
      TmdbTitle(TmdbKind.movie, 999999999, name: 'Tom & Jerry: 100% = fun #1'),
    ]) {
      expect(
        TitleTarget.fromQuery(_throughALocation(film.toQuery())),
        film,
        reason: '$film, through a location',
      );
    }
    expect(const TmdbTitle(TmdbKind.movie, 1).toQuery(), _tmdb);
  });

  test('fromQuery refuses a TMDB title of another type, or whose id is no '
      'positive integer', () {
    final spoilt = <String, Map<String, String>>{
      'no type': {..._tmdb}..remove('type'),
      'type=show': {..._tmdb, 'type': 'show'},
      'type=MOVIE': {..._tmdb, 'type': 'MOVIE'},
      'no id': {..._tmdb}..remove('id'),
      for (final id in [
        '',
        '0',
        '01',
        '-1',
        '+1',
        '1.5',
        '1e3',
        ' 1',
        '1000000000',
      ])
        "id='$id'": {..._tmdb, 'id': id},
    };
    for (final MapEntry(key: what, value: query) in spoilt.entries) {
      expect(TitleTarget.fromQuery(query), isNull, reason: what);
    }
    // Each spoilt query differs from a valid one in that key alone.
    expect(TitleTarget.fromQuery(_tmdb), const TmdbTitle(TmdbKind.movie, 1));
    expect(
      TitleTarget.fromQuery({..._tmdb, 'type': 'tv'}),
      const TmdbTitle(TmdbKind.tv, 1),
    );
  });

  test("a TMDB title's blank name is left out, written and read", () {
    for (final name in ['', ' ', '   ']) {
      expect(
        TmdbTitle(TmdbKind.movie, 1, name: name).toQuery(),
        _tmdb,
        reason: "written: '$name'",
      );
      expect(
        TitleTarget.fromQuery({..._tmdb, 'name': name}),
        const TmdbTitle(TmdbKind.movie, 1),
        reason: "read: '$name'",
      );
    }
    // A key that is not the kind's is ignored, a poster's among them.
    expect(
      TitleTarget.fromQuery({
        ..._tmdb,
        'poster': 'https://h.test/p.jpg',
        'addon': _ref,
        'x': '1',
      }),
      const TmdbTitle(TmdbKind.movie, 1),
    );
  });

  test("TMDB titles are equal by kind, id and name, and never to another "
      "kind's", () {
    const film = TmdbTitle(TmdbKind.movie, 1, name: 'n');
    // Built at run time, so equal and not identical.
    final same = TmdbTitle(TmdbKind.movie, _atRunTime(1), name: 'n');
    expect(identical(same, film), isFalse);
    expect(same, film);
    expect(same.hashCode, film.hashCode);
    for (final other in const <TitleTarget>[
      TmdbTitle(TmdbKind.tv, 1, name: 'n'),
      TmdbTitle(TmdbKind.movie, 2, name: 'n'),
      TmdbTitle(TmdbKind.movie, 1, name: 'm'),
      TmdbTitle(TmdbKind.movie, 1),
      StremioTitle('movie', '1', name: 'n'),
    ]) {
      expect(other, isNot(film), reason: '$other');
      // A field left out of the hash would let these collide.
      expect(other.hashCode, isNot(film.hashCode), reason: '$other');
    }
    expect(
      const TmdbTitle(TmdbKind.movie, 1),
      isNot(const TmdbTitle(TmdbKind.tv, 1)),
    );
    expect(
      const TmdbTitle(TmdbKind.movie, 1),
      isNot(const StremioTitle('movie', '1')),
    );
    expect(<TitleTarget>{
      film,
      same,
      const StremioTitle('movie', '1', name: 'n'),
    }, hasLength(2));
  });

  test("a TMDB title's toString is safe to log", () {
    const target = TmdbTitle(TmdbKind.movie, 1, name: 'https://h.test/k3y/x');
    final text = '$target';
    expect(text, isNot(contains('k3y')));
    expect(text, contains('h.test'));
    expect(text, startsWith('TmdbTitle(movie, 1, name: '));
    expect('${const TmdbTitle(TmdbKind.tv, 1001)}', 'TmdbTitle(tv, 1001)');
  });

  test("an AniList title's query is kind=anilist, id, then name", () {
    const anime = AniListTitle(1, name: 'Stand-in Anime 1');
    expect(anime.toQuery(), {
      'kind': 'anilist',
      'id': '1',
      'name': 'Stand-in Anime 1',
    });
    // In that order: a location lists the keys as the query holds them.
    expect(anime.toQuery().keys, ['kind', 'id', 'name']);
    expect(TitleTarget.fromQuery(anime.toQuery()), anime);
    expect(TitleTarget.fromQuery(_throughALocation(anime.toQuery())), anime);
    // No name, and the largest id the kind's query holds, nine digits, with
    // a name a query has to escape.
    for (final title in const [
      AniListTitle(1),
      AniListTitle(999999999, name: 'Tom & Jerry: 100% = fun #1'),
    ]) {
      expect(
        TitleTarget.fromQuery(_throughALocation(title.toQuery())),
        title,
        reason: '$title, through a location',
      );
    }
    expect(const AniListTitle(1).toQuery(), _aniList);
    // A blank name is left out, written and read; a key that is not the
    // kind's is ignored, a TMDB title's type among them.
    expect(const AniListTitle(1, name: ' ').toQuery(), _aniList);
    expect(
      TitleTarget.fromQuery({
        ..._aniList,
        'name': '',
        'type': 'tv',
        'poster': 'https://h.test/p.jpg',
      }),
      const AniListTitle(1),
    );
    // A name holding an address travels whole, and is cut to its host when
    // the target is logged.
    const linked = AniListTitle(1, name: 'https://h.test/k3y/x');
    expect(TitleTarget.fromQuery(_throughALocation(linked.toQuery())), linked);
    expect('$linked', isNot(contains('k3y')));
    expect('$linked', startsWith('AniListTitle(1, name: '));
    expect('${const AniListTitle(21)}', 'AniListTitle(21)');
  });

  test(
    'fromQuery refuses an AniList title whose id is no positive integer',
    () {
      final spoilt = <String, Map<String, String>>{
        'no id': {..._aniList}..remove('id'),
        for (final id in [
          '',
          '0',
          '01',
          '-1',
          '+1',
          '1.5',
          '1e3',
          ' 1',
          '1000000000',
          'x',
        ])
          "id='$id'": {..._aniList, 'id': id},
      };
      for (final MapEntry(key: what, value: query) in spoilt.entries) {
        expect(TitleTarget.fromQuery(query), isNull, reason: what);
      }
      // Each spoilt query differs from a valid one in its id alone.
      expect(TitleTarget.fromQuery(_aniList), const AniListTitle(1));
    },
  );

  test(
    "AniList titles are equal by id and name, and never to another kind's",
    () {
      const anime = AniListTitle(1, name: 'n');
      // Built at run time, so equal and not identical.
      final same = AniListTitle(_atRunTime(1), name: 'n');
      expect(identical(same, anime), isFalse);
      expect(same, anime);
      expect(same.hashCode, anime.hashCode);
      for (final other in const <TitleTarget>[
        AniListTitle(2, name: 'n'),
        AniListTitle(1, name: 'm'),
        AniListTitle(1),
        TmdbTitle(TmdbKind.tv, 1, name: 'n'),
        StremioTitle('anime', '1', name: 'n'),
      ]) {
        expect(other, isNot(anime), reason: '$other');
        // A field left out of the hash would let these collide.
        expect(other.hashCode, isNot(anime.hashCode), reason: '$other');
      }
      expect(const AniListTitle(1), isNot(const TmdbTitle(TmdbKind.tv, 1)));
      expect(const AniListTitle(1), isNot(const TmdbTitle(TmdbKind.movie, 1)));
      expect(<TitleTarget>{
        anime,
        same,
        const TmdbTitle(TmdbKind.tv, 1, name: 'n'),
      }, hasLength(2));
    },
  );
}
