import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  group('StremioStreamRequest id candidates', () {
    test('movie: add-on id first, then IMDb, then tmdb', () {
      const request = StremioStreamRequest(
        type: 'movie',
        contentId: 'kitsu:42',
        imdbId: 'tt0111161',
        tmdbId: 278,
      );
      expect(request.idCandidates, ['kitsu:42', 'tt0111161', 'tmdb:278']);
    });

    test("movie: the id of its own video goes before the title's, and after "
        'the ids that everybody knows where that is opaque', () {
      List<String> idsOf(String contentId) => StremioStreamRequest(
        type: 'movie',
        contentId: contentId,
        videoId: 'video-1',
        imdbId: 'tt0111161',
        tmdbId: 278,
      ).idCandidates;
      expect(idsOf('tt0111161'), ['video-1', 'tt0111161', 'tmdb:278']);
      expect(idsOf('cnc:abc'), ['tt0111161', 'tmdb:278', 'video-1', 'cnc:abc']);
    });

    test('episode: the meta video id wins, then base:S:E, then fallbacks', () {
      const request = StremioStreamRequest(
        type: 'series',
        contentId: 'tt0944947',
        videoId: 'tt0944947:1:5',
        season: 1,
        episode: 5,
        tmdbId: 1399,
      );
      expect(request.idCandidates, ['tt0944947:1:5', 'tmdb:1399:1:5']);
    });

    test('non-IMDb series still gets an IMDb episode candidate', () {
      const request = StremioStreamRequest(
        type: 'series',
        contentId: 'kitsu:1376',
        season: 2,
        episode: 3,
        imdbId: 'tt2560140',
      );
      expect(request.idCandidates, ['kitsu:2:3', 'tt2560140:2:3']);
    });

    test('an opaque episode ends with the id of the show', () {
      const request = StremioStreamRequest(
        type: 'series',
        contentId: 'qrs:show',
        videoId: 'qrs:show:1:2',
        season: 1,
        episode: 2,
        imdbId: 'tt1',
        tmdbId: 9,
      );
      expect(request.idCandidates, [
        'tt1:1:2',
        'tmdb:9:1:2',
        'qrs:show:1:2',
        'qrs:show',
      ]);
    });

    test('copyWith keeps what it is not given', () {
      const request = StremioStreamRequest(
        type: 'movie',
        contentId: 'tt1',
        title: 'T',
        year: 2020,
      );
      final copy = request.copyWith(tmdbId: 5);
      expect(copy.tmdbId, 5);
      expect(copy.title, 'T');
      expect(copy.year, 2020);
      expect(copy.isEpisode, isFalse);
    });
  });

  group('StremioStreamRequest id ordering', () {
    test(
      'opaque qrs ids put IMDb first so empty scrapers do not burn the budget',
      () {
        const request = StremioStreamRequest(
          type: 'other',
          contentId: 'qrs:UHJvdmlkZXI6Omh0dHBzOi8vbW92aWVzLmludmFsaWQveC8=',
          imdbId: 'tt30395619',
          title: 'Demon Slayer: Kimetsu no Yaiba -To the Hashira Training',
        );
        expect(request.hasOpaqueContentId, isTrue);
        expect(request.idCandidates.first, 'tt30395619');
        expect(request.idCandidates, contains(request.contentId));
      },
    );

    test('canonical IMDb content ids stay first', () {
      const request = StremioStreamRequest(
        type: 'movie',
        contentId: 'tt0111161',
        imdbId: 'tt0111161',
      );
      expect(request.hasOpaqueContentId, isFalse);
      expect(request.idCandidates.first, 'tt0111161');
    });

    test('an empty id is opaque', () {
      const request = StremioStreamRequest(type: 'movie', contentId: '');
      expect(request.hasOpaqueContentId, isTrue);
    });
  });

  group('pickImdbId', () {
    StremioMetaPreview preview(
      String name,
      String id, {
      String? imdb,
      String? releaseInfo,
      String? yearText,
    }) => StremioMetaPreview(
      id: id,
      type: 'movie',
      name: name,
      imdbIdField: imdb,
      releaseInfo: releaseInfo,
      yearText: yearText,
    );

    test('an exact name beats a containing one', () {
      expect(
        pickImdbId([
          preview('Dune: Part Two', 'tt15239678'),
          preview('Dune', 'tt1160419'),
        ], title: 'dune')?.imdbId,
        'tt1160419',
      );
    });

    test('answers the score, and whether the name was exact', () {
      final exact = pickImdbId([preview('Dune', 'tt1160419')], title: 'dune')!;
      expect(exact.score, 100);
      expect(exact.exact, isTrue);

      final contained = pickImdbId([
        preview('Dune: Part Two', 'tt15239678'),
      ], title: 'dune')!;
      expect(contained.score, 60);
      expect(contained.exact, isFalse);

      final withYear = pickImdbId(
        [preview('Dune', 'tt1160419', releaseInfo: '2021')],
        title: 'dune',
        year: 2021,
      )!;
      expect(withYear.score, 120);
      expect(withYear.exact, isTrue);

      final overlap = pickImdbId([
        preview('Quiet Place Day', 'tt13433812'),
      ], title: 'A Quiet Place')!;
      expect(overlap.score, 50);
      expect(overlap.exact, isFalse);
    });

    test('the year is looked for in the text the add-on wrote', () {
      final offices = [
        preview('The Office', 'tt0290978', yearText: '2001–2003'),
        preview('The Office', 'tt0386676', yearText: '2005–2013'),
      ];
      expect(
        pickImdbId(offices, title: 'The Office', year: 2005)?.imdbId,
        'tt0386676',
      );
      // releaseInfo is looked at first, as v2's `releaseInfo ?? year` was.
      expect(
        pickImdbId(
          [preview('X', 'tt1234567', releaseInfo: '1999', yearText: '2005')],
          title: 'X',
          year: 2005,
        )!.score,
        100,
      );
    });

    test('the year breaks a tie between remakes', () {
      final remakes = [
        preview('Dune', 'tt0087182', releaseInfo: '1984'),
        preview('Dune', 'tt1160419', releaseInfo: '2021'),
      ];
      expect(
        pickImdbId(remakes, title: 'Dune', year: 2021)?.imdbId,
        'tt1160419',
      );
      expect(
        pickImdbId(remakes, title: 'Dune', year: 1984)?.imdbId,
        'tt0087182',
      );
    });

    test(
      'takes the explicit IMDb id over the id, and skips names with no tt id',
      () {
        expect(
          pickImdbId([
            preview('X', 'qrs:1'),
            preview('X', 'qrs:2', imdb: 'TT7654321'),
          ], title: 'X')?.imdbId,
          'tt7654321',
        );
        expect(pickImdbId([preview('X', 'qrs:1')], title: 'X'), isNull);
        expect(pickImdbId([preview('X', 'tt12')], title: 'X'), isNull);
      },
    );

    test(
      'word overlap needs a quarter of the title, words over two letters',
      () {
        expect(
          pickImdbId([
            preview('Quiet Place Day', 'tt13433812'),
          ], title: 'A Quiet Place')?.imdbId,
          'tt13433812',
        );
        expect(
          pickImdbId([
            preview('Other Film', 'tt1234567'),
          ], title: 'A Quiet Place'),
          isNull,
        );
      },
    );

    test('a blank title or no candidates picks nothing', () {
      expect(pickImdbId(const [], title: 'x'), isNull);
      expect(pickImdbId([preview('X', 'tt1234567')], title: '  '), isNull);
    });
  });
}
