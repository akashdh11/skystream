// Plan 4G (4G-R3, 4G-R4): which of TMDB's titles a provider's title is, by its name,
// its kind and its year. Another title's cast is worse than none, so what isn't
// certain is nothing: names that exist twice, remakes, a film and a series of one
// name, and what sites write round a name.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        TmdbKind;
import 'package:sky_data/sky_data.dart'
    show TmdbListItem, TmdbTitleDetails, TmdbTitlePage;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_match.dart';

const _film = MultimediaContentType.movie;
const _series = MultimediaContentType.series;
const _anime = MultimediaContentType.anime;

MultimediaItem _item(
  String title, {
  int? year,
  MultimediaContentType type = _film,
  int episodes = 1,
}) => MultimediaItem(
  title: title,
  url: 'https://site.test/title',
  posterUrl: '',
  contentType: type,
  year: year,
  episodes: [
    for (var i = 1; i <= episodes; i++)
      Episode(name: 'Episode $i', url: 'e$i', season: 1, episode: i),
  ],
);

LoadedTitle _loaded(MultimediaItem item) => LoadedTitle(
  item,
  const ProviderOrigin(
    plugin: ExtensionId(ExtensionSystem.skystream, 'dev.example.one'),
  ),
);

TmdbListItem _tmdb(
  int id,
  String title,
  int? year, {
  TmdbKind kind = TmdbKind.movie,
  String? original,
}) => TmdbListItem(
  kind: kind,
  id: id,
  title: title,
  originalTitle: original,
  releaseDate: year == null ? null : DateTime.utc(year, 6),
);

/// The number of the one that [item] is among [found], or null.
int? _one(List<TmdbListItem> found, MultimediaItem item, {int? year}) {
  final kind = item.contentType == _film ? TmdbKind.movie : TmdbKind.tv;
  final alike = namedAlike(
    found,
    item,
    kind: kind,
    year: year ?? yearOf(item, kind: kind)!,
  );
  return alike.length == 1 ? alike.single.id : null;
}

void main() {
  group('the one of a name', () {
    test('is the one of the same name, kind and year', () {
      final found = [_tmdb(1, 'Hollow Peak', 2014), _tmdb(2, 'Peak', 2014)];
      expect(_one(found, _item('Hollow Peak', year: 2014)), 1);
      expect(_one(found, _item('hollow  peak!', year: 2014)), 1);
    });

    test('is found by its original name too', () {
      final found = [_tmdb(1, 'The Valley', 2014, original: 'La Vallée')];
      expect(_one(found, _item('La Vallee', year: 2014)), 1);
    });

    test(
      'is the remake for a year of the remake, and the old one for its own',
      () {
        final found = [_tmdb(1, 'Dune', 1984), _tmdb(2, 'Dune', 2021)];
        expect(_one(found, _item('Dune', year: 2021)), 2);
        expect(_one(found, _item('Dune', year: 1984)), 1);
      },
    );

    test('is none for a year between them, not even one apart', () {
      final found = [
        _tmdb(1, 'The Killer', 2023),
        _tmdb(2, 'The Killer', 2024),
      ];
      expect(_one(found, _item('The Killer', year: 2022)), isNull);
      expect(_one(found, _item('The Killer', year: 2025)), isNull);
      expect(_one(found, _item('The Killer', year: 2024)), 2);
    });

    test('is none where two of the name came out in the year', () {
      final found = [
        _tmdb(1, 'Pinocchio', 2022),
        _tmdb(2, 'Pinocchio', 2022),
        _tmdb(3, 'Pinocchio', 1940),
      ];
      expect(_one(found, _item('Pinocchio', year: 2022)), isNull);
      expect(_one(found, _item('Pinocchio', year: 1940)), 3);
    });

    test(
      'is none where one has the name and another has it as its original',
      () {
        final found = [
          _tmdb(1, 'Belle', 2021),
          _tmdb(
            2,
            'The Dragon and the Freckled Princess',
            2021,
            original: 'Belle',
          ),
        ];
        expect(_one(found, _item('Belle', year: 2021)), isNull);
      },
    );

    test('is never of the other kind', () {
      final found = [
        _tmdb(1, 'Fargo', 2014),
        _tmdb(2, 'Fargo', 2014, kind: TmdbKind.tv),
      ];
      expect(_one(found, _item('Fargo', year: 2014)), 1);
      expect(
        _one(found, _item('Fargo', year: 2014, type: _series, episodes: 3)),
        2,
      );
      expect(_one([found.last], _item('Fargo', year: 2014)), isNull);
      expect(
        _one([
          found.first,
        ], _item('Fargo', year: 2014, type: _series, episodes: 3)),
        isNull,
      );
    });

    test('is none that has more in its name, or less', () {
      final found = [
        _tmdb(1, 'Dune: Part Two', 2024),
        _tmdb(2, 'Dune Drifter', 2024),
      ];
      expect(_one(found, _item('Dune', year: 2024)), isNull);
      expect(
        _one([_tmdb(3, 'Dune', 2024)], _item('Dune Part Two', year: 2024)),
        isNull,
      );
    });

    test('is none without a date', () {
      expect(
        _one([_tmdb(1, 'Hollow Peak', null)], _item('Hollow Peak', year: 2014)),
        isNull,
      );
    });

    test('is found through what a site writes behind a name', () {
      final found = [_tmdb(1, 'Hollow Peak', 2014)];
      for (final title in [
        'Hollow Peak (2014)',
        'Hollow Peak (2014) Hindi Dubbed 1080p WEB-DL',
        'Hollow Peak 2014 720p BluRay',
      ]) {
        expect(_one(found, _item(title)), 1, reason: title);
      }
    });

    test('is none where the name says another year than the provider', () {
      final films = [_tmdb(1, 'Dune', 1984), _tmdb(2, 'Dune', 2021)];
      expect(_one(films, _item('Dune (1984)', year: 2021)), isNull);
      final shows = [
        _tmdb(1, 'Battlestar', 1978, kind: TmdbKind.tv),
        _tmdb(2, 'Battlestar', 2004, kind: TmdbKind.tv),
      ];
      expect(
        _one(
          shows,
          _item('Battlestar (1978)', year: 2004, type: _series, episodes: 2),
        ),
        isNull,
      );
    });

    test('is none for a later season, whose year is not the show’s', () {
      final found = [_tmdb(1, 'Harbour', 2019, kind: TmdbKind.tv)];
      MultimediaItem show(String title) =>
          _item(title, year: 2019, type: _series, episodes: 8);
      expect(_one(found, show('Harbour')), 1);
      expect(_one(found, show('Harbour Season 1')), 1);
      expect(_one(found, show('Harbour Season 2')), isNull);
      expect(_one(found, show('Harbour Season 1 Part 2')), isNull);
      expect(_one(found, show('Harbour: The Final Season')), isNull);
    });
  });

  group('the year', () {
    test("is the provider's, or the one in the name", () {
      expect(yearOf(_item('Dune', year: 2021), kind: TmdbKind.movie), 2021);
      expect(yearOf(_item('Dune (2021)'), kind: TmdbKind.movie), 2021);
      expect(yearOf(_item('Dune (2021)', year: 0), kind: TmdbKind.movie), 2021);
      expect(yearOf(_item('Dune'), kind: TmdbKind.movie), isNull);
      expect(yearOf(_item('Dune', year: 0), kind: TmdbKind.movie), isNull);
    });

    test('is none where the number is the name', () {
      expect(yearOf(_item('1917'), kind: TmdbKind.movie), isNull);
      expect(yearOf(_item('1917 (2019)'), kind: TmdbKind.movie), 2019);
    });

    test('is none for a title that is only a file', () {
      expect(yearOf(_item('1080p WEB-DL'), kind: TmdbKind.movie), isNull);
    });
  });

  group("the page of an anime's AniList id", () {
    bool isIt(
      List<String> names, {
      String name = 'Frost Lantern',
      String? original = 'テスト作品',
      String? linked,
      String? own,
      int? year,
      int? began,
      TmdbKind kind = TmdbKind.tv,
    }) => isPageOfAnime(
      TmdbTitlePage(
        details: TmdbTitleDetails(
          kind: kind,
          id: 7,
          title: name,
          imdbId: own,
          releaseDate: began == null ? null : DateTime(began, 4),
        ),
        originalTitle: original,
      ),
      names,
      year: year,
      imdbId: linked,
    );

    test('is settled by the IMDb ids where both are known', () {
      expect(isIt(['Quite Another'], linked: 'tt1', own: 'tt1'), isTrue);
      expect(isIt(['Frost Lantern'], linked: 'tt1', own: 'tt2'), isFalse);
    });

    test('else has one of its names, or is another title', () {
      for (final (linked, own) in [
        (null, null),
        ('tt1', null),
        (null, 'tt1'),
      ]) {
        expect(
          isIt(['Shimo', 'Frost Lantern'], linked: linked, own: own),
          isTrue,
        );
        expect(isIt(['Shimo', 'テスト作品'], linked: linked, own: own), isTrue);
        expect(isIt(['Shimo', 'Frost'], linked: linked, own: own), isFalse);
      }
    });

    test('is not that of the older one that it is a remake of', () {
      bool of(String name, int year, {TmdbKind kind = TmdbKind.tv}) =>
          isIt([name], year: year, began: 2001, kind: kind);
      expect(of('Frost Lantern', 2019), isFalse);
      expect(of('Frost Lantern', 2000), isTrue);
      expect(of('Frost Lantern', 2002), isTrue);
      expect(of('Frost Lantern Season 2', 2019), isTrue);
      expect(of('Frost Lantern Season 2', 1990), isFalse);
      expect(of('Frost Lantern', 2019, kind: TmdbKind.movie), isFalse);
      expect(
        isIt(['Frost Lantern'], year: 2019, began: 2001, linked: 'a', own: 'a'),
        isTrue,
        reason: 'the ids know better',
      );
    });
  });

  group('the kind', () {
    TmdbKind? named(MultimediaContentType type, int episodes) =>
        namedTmdbKindOf(_loaded(_item('One', type: type, episodes: episodes)));
    TmdbKind? numbered(MultimediaContentType type, int episodes) =>
        numberedTmdbKindOf(
          _loaded(_item('One', type: type, episodes: episodes)),
        );

    test('of a name is said only where the title and its episodes agree', () {
      expect(named(_film, 1), TmdbKind.movie);
      expect(named(_film, 0), TmdbKind.movie);
      expect(named(_series, 8), TmdbKind.tv);
      expect(named(_anime, 12), TmdbKind.tv);
      expect(named(_film, 12), isNull, reason: 'a film with twelve episodes');
      expect(named(_series, 1), isNull, reason: 'a series with one');
      expect(
        named(_anime, 1),
        isNull,
        reason: 'an anime film, or a first episode',
      );
    });

    test('of a number is what the provider calls the title', () {
      expect(numbered(_film, 12), TmdbKind.movie);
      expect(numbered(_series, 1), TmdbKind.tv);
      expect(numbered(_anime, 12), TmdbKind.tv);
      expect(numbered(_anime, 1), isNull);
    });

    test('is none for what is live or anything else', () {
      for (final type in [
        MultimediaContentType.livestream,
        MultimediaContentType.other,
      ]) {
        expect((named(type, 1), numbered(type, 1)), (null, null));
      }
    });
  });
}
