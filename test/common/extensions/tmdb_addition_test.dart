// Plan 4D (4D-R8; Task 4D-7b): what TMDB adds to a Stremio add-on's title. It
// fills what the add-on left empty, never what it said, and nothing at all when
// what TMDB has is another title.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Actor, TmdbKind;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/metadata/title_ids.dart';

import '../../features/title/support/sources_fakes.dart' show cinema;

LoadedTitle _loaded(StremioMeta meta) => LoadedTitle(
  meta.toMultimediaItem(addonUrl: cinema.manifestUrl, addonName: cinema.name),
  StremioOrigin(meta: meta, addon: cinema),
  facts: stremioFactsOf(meta, addonName: cinema.name),
);

/// A film as Cinemeta sends one: a few names, and little else.
LoadedTitle _film({
  String name = 'Hollow Peak',
  String? imdbId = 'tt0000001',
  List<String> cast = const ['Mara Sol', 'Dev Kapoor'],
  String part = '',
}) => _loaded(
  StremioMeta(
    id: imdbId ?? 'made:1',
    type: 'movie',
    name: name,
    imdbIdField: imdbId,
    yearField: 2014,
    castMembers: [
      for (final name in cast) StremioCastMember(name: name, character: part),
    ],
    moviedbId: 7,
  ),
);

/// The same film with every field its own.
final _full = _loaded(
  const StremioMeta(
    id: 'tt0000001',
    type: 'movie',
    name: 'Hollow Peak',
    imdbIdField: 'tt0000001',
    yearField: 2014,
    castMembers: [
      StremioCastMember(
        name: 'Mara Sol',
        character: 'A pilot',
        photo: 'https://img.test/own.jpg',
      ),
    ],
    trailers: [StremioTrailer(key: 'own', type: 'Trailer', name: 'Trailer')],
    productionCompanies: [StremioCompany(name: 'Own Films')],
    country: 'India',
    moviedbId: 7,
  ),
);

TmdbTitlePage _page({
  TmdbKind kind = TmdbKind.movie,
  String title = 'Hollow Peak',
  String? imdbId = 'tt0000001',
  int year = 2014,
  List<String> cast = const ['Dev Kapoor', 'Mara Sol', 'Rhea Ng'],
  String? language = 'en',
  int seasons = 0,
}) => TmdbTitlePage(
  details: TmdbTitleDetails(
    kind: kind,
    id: 7,
    title: title,
    tagline: 'Higher.',
    releaseDate: DateTime.utc(year),
    imdbId: imdbId,
    seasons: [
      for (var i = 0; i <= seasons; i++)
        if (seasons > 0) TmdbSeasonSummary(number: i, episodeCount: 8),
    ],
  ),
  status: 'Released',
  originalLanguage: language,
  countries: const ['US'],
  budget: 1000,
  revenue: 2000,
  cast: [
    for (final name in cast)
      TmdbCastMember(
        name: name,
        part: 'Part of $name',
        photoUrl: 'https://img.test/$name.jpg',
      ),
  ],
  directors: const ['A Director'],
  companies: const [TmdbCompany(name: 'Their Films')],
  videos: const [TmdbVideo(key: 'theirs', name: 'One', type: 'Trailer')],
);

/// [title] with what [page] adds to it.
LoadedTitle _filled(LoadedTitle title, TmdbTitlePage page) =>
    additionOf(title, page)!.on(title);

List<String> _names(List<Actor>? cast) => [
  for (final actor in cast ?? const <Actor>[]) actor.name,
];

void main() {
  test('what the add-on left empty is filled', () {
    final own = _film();
    final filled = _filled(own, _page());
    final facts = filled.facts!;
    expect(facts.source, AddonSource(cinema.name), reason: 'it stays theirs');
    expect(facts.status, 'Released');
    expect(facts.tagline, 'Higher.');
    expect(facts.companies.single.name, 'Their Films');
    expect(facts.trailers.single.key, 'theirs');
    expect(facts.countries, ['US']);
    expect(facts.originalLanguage, 'en');
    expect((facts.budget, facts.revenue), (1000, 2000));
    expect(facts.directors, isEmpty, reason: 'its line has been read by now');
    expect(filled.origin, own.origin);
    expect(filled.item.url, own.item.url, reason: 'the history goes by it');
  });

  test('what the add-on said stays', () {
    final filled = _filled(_full, _page());
    expect(_names(filled.item.cast), ['Mara Sol']);
    expect(filled.item.cast!.single.image, 'https://img.test/own.jpg');
    expect(filled.facts!.companies.single.name, 'Own Films');
    expect(filled.facts!.trailers.single.key, 'own');
    expect(filled.facts!.countries, ['India']);
    expect(filled.facts!.status, 'Released', reason: 'no add-on sends one');
  });

  group('the cast', () {
    test("keeps the add-on's order, with TMDB's photos and parts, and its "
        'others after them', () {
      final cast = _filled(_film(), _page()).item.cast!;
      expect(_names(cast), ['Mara Sol', 'Dev Kapoor', 'Rhea Ng']);
      expect(cast.first.image, 'https://img.test/Mara Sol.jpg');
      expect(cast.first.role, 'Part of Mara Sol');
    });

    test('is found by a name written another way', () {
      final cast = _filled(
        _film(cast: ['MARA SÓL', 'Dev-Kapoor']),
        _page(),
      ).item.cast!;
      expect(_names(cast), ['MARA SÓL', 'Dev-Kapoor', 'Rhea Ng']);
      expect(cast.first.image, isNotNull);
    });

    test('has one of the part that the add-on gave', () {
      final cast = _filled(
        _film(cast: const ['Mara Sol'], part: 'Its own'),
        _page(),
      ).item.cast!;
      expect(cast.first.role, 'Its own');
      expect(cast.first.image, 'https://img.test/Mara Sol.jpg');
    });

    test("is TMDB's where the add-on sent none", () {
      expect(_names(_filled(_film(cast: const []), _page()).item.cast), [
        'Dev Kapoor',
        'Mara Sol',
        'Rhea Ng',
      ]);
    });

    test('stays as it is when TMDB knows fewer than half of it', () {
      final own = ['Mara Sol', 'Someone Else', 'Another One'];
      final cast = _filled(_film(cast: own), _page()).item.cast!;
      expect(_names(cast), own);
      expect(cast.first.image, isNull);
      // Half is enough.
      expect(
        _names(_filled(_film(cast: own.take(2).toList()), _page()).item.cast),
        ['Mara Sol', 'Someone Else', 'Dev Kapoor', 'Rhea Ng'],
      );
    });

    test('is told by its first ten names: TMDB has no more than thirty', () {
      final own = [
        'Mara Sol',
        'Dev Kapoor',
        for (var i = 0; i < 60; i++) 'X$i',
      ];
      final theirs = [...own.take(8), for (var i = 0; i < 22; i++) 'Y$i'];
      final cast = _filled(_film(cast: own), _page(cast: theirs)).item.cast!;
      expect(cast.first.image, isNotNull);
      expect(cast, hasLength(own.length + 22));
    });
  });

  group("another title's page adds nothing", () {
    test('its IMDb id says so, whatever its name', () {
      expect(additionOf(_film(), _page(imdbId: 'tt0000002')), isNull);
    });

    test('the same IMDb id is the same title in any language', () {
      final added = additionOf(
        _film(),
        _page(title: 'खोखली चोटी', cast: ['कोई और']),
      );
      expect(added, isNotNull);
      expect(_names(added!.on(_film()).item.cast), ['Mara Sol', 'Dev Kapoor']);
    });

    test('without one the name decides, with the year, or else the people', () {
      final film = _film(imdbId: null);
      TmdbAddition? of(TmdbTitlePage page) => additionOf(film, page);
      const others = ['Someone Else'];
      expect(of(_page(cast: others)), isNotNull);
      expect(of(_page(cast: others, year: 2015)), isNotNull);
      expect(of(_page(cast: others, year: 1999)), isNull);
      expect(of(_page(cast: others, title: 'Another Film')), isNull);
      expect(of(_page(title: 'Another Name')), isNotNull);
      expect(
        additionOf(
          _film(imdbId: null, cast: const []),
          _page(title: 'Another Film', cast: const []),
        ),
        isNull,
      );
    });

    test('a remake has the name and other people', () {
      final show = _film(
        imdbId: null,
        cast: const ['A One', 'B Two', 'C Three'],
      );
      TmdbAddition? of(List<String> cast) =>
          additionOf(show, _page(kind: TmdbKind.tv, cast: cast));
      expect(of(const ['D Four', 'E Five', 'F Six']), isNull);
      expect(of(const ['D Four', 'E Five', 'C Three']), isNotNull);
      expect(of(const ['D Four', 'E Five']), isNotNull);
    });
  });

  test('the ids are those TMDB has, and fill what the item lacks', () {
    final film = _film(imdbId: null);
    final added = additionOf(film, _page(imdbId: 'tt0000009'))!;
    expect(added.ids, const TitleIds(tmdbId: 7, imdbId: 'tt0000009'));
    expect(added.on(film).item.imdbId, 'tt0000009');
  });

  test('one AniList entry can stand for a Japanese film, and for a Japanese '
      'series of one season', () {
    final show = _loaded(
      const StremioMeta(
        id: 'tt0000001',
        type: 'series',
        name: 'Hollow Peak',
        imdbIdField: 'tt0000001',
      ),
    );
    bool isOne(String? language, int seasons) => additionOf(
      show,
      _page(kind: TmdbKind.tv, language: language, seasons: seasons),
    )!.isOneAnimeEntry;
    expect(isOne('ja', 1), isTrue);
    expect(isOne('ja', 2), isFalse);
    expect(isOne('en', 1), isFalse);
    bool isFilm(String? language) =>
        additionOf(_film(), _page(language: language))!.isOneAnimeEntry;
    expect(isFilm('ja'), isTrue);
    expect(isFilm('ko'), isFalse);
    expect(isFilm(null), isFalse);
  });
}
