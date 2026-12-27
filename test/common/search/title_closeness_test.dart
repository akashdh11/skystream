import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/search/title_closeness.dart';

const _film = true, _show = false;

/// What a site calls it, its year there, the title's name, its year, film or
/// show, and whether the two are the same.
const _hits = <(String, int?, String, int?, bool, bool)>[
  // Written the same way, or another one.
  ('Dune', null, 'Dune', 2021, _film, true),
  ('dune', 2021, 'Dune', 2021, _film, true),
  ('Spider-Man', null, 'Spiderman', null, _film, true),
  ('Spiderman', null, 'Spider-Man', null, _film, true),
  ('WALL-E', 2008, 'WALL·E', 2008, _film, true),
  ('Walle', 2008, 'WALL·E', 2008, _film, true),
  ('Pokemon', null, 'Pokémon', null, _show, true),
  ('Greys Anatomy', null, "Grey's Anatomy", null, _show, true),
  ('Fast and Furious', 2009, 'Fast & Furious', 2009, _film, true),
  ('Fast Furious', 2009, 'Fast & Furious', 2009, _film, true),
  ('911 S01', null, '9-1-1', null, _show, true),
  ('Se7en', 1995, 'Se7en', 1995, _film, true),
  ('Seven', 1995, 'Se7en', 1995, _film, false),
  // What a release says of itself.
  ('Dune Hindi Dubbed', null, 'Dune', 2021, _film, true),
  (
    'Dune (2021) Dual Audio {Hindi-English} BluRay 480p [450MB] | 720p [1.2GB]',
    null,
    'Dune',
    2021,
    _film,
    true,
  ),
  (
    'Dune.2021.1080p.WEB-DL.DDP5.1.H.265-GLASS',
    null,
    'Dune',
    2021,
    _film,
    true,
  ),
  ('Dune DDP5.1 Harbor', null, 'Dune', 2021, _film, true),
  ('Watch Dune Online Free', null, 'Dune', 2021, _film, true),
  ('Dune Full Movie Hindi', null, 'Dune', 2021, _film, true),
  ('Dune Extended Cut', null, 'Dune', 2021, _film, true),
  ('Kalki 2898 AD (2024) 1080p', null, 'Kalki 2898 AD', 2024, _film, true),
  ('RRR Hindi ORG', 2022, 'RRR', 2022, _film, true),
  ('F1 The Movie', 2025, 'F1', 2025, _film, true),
  ('Scary Movie', 2000, 'Scary', 2000, _film, false),
  ('One Piece Movie', null, 'One Piece', null, _show, false),
  // Words of a release that are a title's own.
  ('Full House', null, 'House', null, _show, false),
  ('House Full', null, 'House', null, _film, false),
  ('French Kiss', 1995, 'Kiss', 1995, _film, false),
  ('Full House', null, 'Full House', null, _show, true),
  ('The Thin Red', null, 'The Thin Red Line', 1998, _film, false),
  ('Cam (2018) HDCAM', null, 'Cam', 2018, _film, true),
  ('Dual', 2022, 'Dual', 2022, _film, true),
  ('Dual Survival', null, 'Dual', 2022, _film, false),
  // Years.
  ('Dune', 1984, 'Dune', 2021, _film, false),
  ('Dune (1984)', null, 'Dune', 2021, _film, false),
  ('Dune', 2022, 'Dune', 2021, _film, true),
  ('Dune', 1984, 'Dune', null, _film, true),
  ('Battlestar Galactica', 1978, 'Battlestar Galactica', 2004, _show, true),
  ('1917 (2019)', null, '1917', 2019, _film, true),
  ('2012 Hindi', 2009, '2012', 2009, _film, true),
  ('Blade Runner 2049', 2017, 'Blade Runner 2049', 2017, _film, true),
  ('Blade Runner', null, 'Blade Runner 2049', 2017, _film, false),
  ('Blade Runner 2049', null, 'Blade Runner', 1982, _film, false),
  ('Fruits Basket', null, 'Fruits Basket (2019)', null, _show, true),
  // Numbers of the name, and parts.
  ('Toy Story 3', 2010, 'Toy Story', 2010, _film, false),
  ('Toy Story', null, 'Toy Story 3', 2010, _film, false),
  ('M3GAN 2.0 (2025)', null, 'M3GAN 2.0', 2025, _film, true),
  ('M3GAN 2.0', null, 'M3GAN', 2022, _film, false),
  ('Dune: Part One', 2021, 'Dune', 2021, _film, true),
  ('Dune: Part Two', null, 'Dune', 2021, _film, false),
  ('Dune Part One', null, 'Dune: Part Two', 2024, _film, false),
  ('Dune 2', 2024, 'Dune: Part Two', 2024, _film, true),
  ('Dune Part II', 2024, 'Dune: Part Two', 2024, _film, true),
  ('Kill Bill Volume 2', 2004, 'Kill Bill: Vol. 2', 2004, _film, true),
  ('Kill Bill Volume 1', 2003, 'Kill Bill: Vol. 2', 2004, _film, false),
  // Seasons and episodes.
  ('Attack on Titan Season 2', null, 'Attack on Titan', null, _show, true),
  ('Attack on Titan 2nd Season', null, 'Attack on Titan', null, _show, true),
  ('Attack on Titan S01E05 720p', null, 'Attack on Titan', null, _show, true),
  (
    'Attack on Titan Season 1-4 Complete',
    null,
    'Attack on Titan',
    null,
    _show,
    true,
  ),
  (
    'Attack on Titan Season 3 Part 2 Episode 11',
    null,
    'Attack on Titan',
    null,
    _show,
    true,
  ),
  ('Attack on Titan Final Season', null, 'Attack on Titan', null, _show, true),
  (
    'Attack on Titan: The Final Season Part 2',
    null,
    'Attack on Titan',
    null,
    _show,
    true,
  ),
  ('The Final Season', null, 'The Season', null, _show, false),
  ('The Final Season (2023)', null, 'The Final Season', null, _show, true),
  (
    'Fruits Basket The Final Season 1',
    null,
    'Fruits Basket: The Final',
    null,
    _show,
    true,
  ),
  ('Dune VF', null, 'Dune', 2021, _film, true),
  ('Attack on Titan', null, 'Attack on Titan Season 2', null, _show, true),
  ('Dune S01 Hindi', null, 'Dune', 2021, _film, false),
  ('The 100 Season 3', null, 'The 100', null, _show, true),
  ('9-1-1 Lone Star', null, '9-1-1', null, _show, false),
  // Others that share words.
  ('The Place Good', null, 'The Good Place', null, _show, false),
  ('Dune Drifter', null, 'Dune', 2021, _film, false),
  (
    'Money Heist (La Casa de Papel) S01 Hindi Dubbed',
    null,
    'Money Heist',
    null,
    _show,
    false,
  ),
  (
    'Demon Slayer: Kimetsu no Yaiba – Swordsmith Village Arc',
    null,
    'Demon Slayer: Kimetsu no Yaiba',
    null,
    _show,
    false,
  ),
  // Another script, and nothing at all.
  ('Дюна', null, 'Dune', 2021, _film, false),
  ('', null, 'Dune', 2021, _film, false),
  ('1080p', null, 'Dune', 2021, _film, false),
  ('Dune (2021) - Trailer 1 [4K UHD]', null, 'Dune', 2021, _film, false),
  ('Dune (2021) [4K UHD] Trailer 2', null, 'Dune', 2021, _film, false),
  ('Dune 2021 1080p Soundtrack', null, 'Dune', 2021, _film, false),
  ('Severance S02 1080p Teaser', null, 'Severance', 2022, _show, false),
  ('Trailer Park Boys 1080p', null, 'Trailer Park Boys', 2001, _show, true),
  ('Dune', null, '', null, _film, false),
];

/// What a site calls something of the name of "Dune", of 2021, and whether a press
/// may play it unseen.
const _surely = [
  ('Dune', null, true),
  ('Dune', 2021, true),
  ('Dune (2021)', null, true),
  ('Dune (2021)', 2021, true),
  ('Watch Dune Online Free', null, true),
  ('Dune 2021 Hindi Dubbed 1080p WEB-DL', null, true),
  ('Dune 1080p WEB-DL DDP5.1 H.264 2.1 GB', null, true),
  ('Dune [4K UHD] (2021)', null, true),
  ('Dune Part One 1080p', null, true),
  ('Dune 1080p [400MB]', null, true),
  ('Dune 1080p 2.5GB', null, true),
  ('Dune 1080p WEB-DL 10.5 GB', null, true),
  ('Dune 720p 1,4 GB', null, true),
  ('Dune 480p 700 MB 5.1', null, true),
  ('Dune 2.1 GB', null, true),
  ('Dune (2021) 1080p Blu-Ray Hindi Dubbed Full Movie', null, true),
  ('Dune 2160p AMZN WEB-DL Dolby Vision HDR', null, true),
  ('Dune HDTS 720p', null, true),
  ('Dune Extended Cut 1080p', null, true),
  ('Dune Free Download', null, true),
  ('Dune (2021) WEB 1080p', null, true),
  ('Dune (2021) Free Online', null, true),
  ('Dune.2021.1080p.BluRay.x264.700MB', null, true),
  // Close to it, and something else, or nobody knows what.
  ('Dune [4K UHD] Part Two', null, false),
  ('Dune 1080p Part 2', null, false),
  ('Dune 1080p 2', null, false),
  ('Dune 1080p Part 2 700MB', null, false),
  ('Dune [4K] Part Two 15GB', null, false),
  ('Dune 1080p Part 2 1.4GB', null, false),
  ('Dune 1080p Part Two 1.4 GB 5.1', null, false),
  ('Dune 720p 2 1.4GB', null, false),
  ('Dune 2 700 MB', null, false),
  ('Dune 2.700MB', null, false),
  ('Dune.1080p.Part.2.1.4GB', null, false),
  ('Dune_1080p_Part_2_1.4GB', null, false),
  // Nobody can tell this "2" from a second part either.
  ('Dune.2021.1080p.2.1GB', null, false),
  // A name goes on with these.
  ('Dune Line', null, false),
  ('Dune Watch 1080p', null, false),
  ('Dune Cut', null, false),
  ('Dune Free', null, false),
  ('Dune Web 1080p', null, false),
  ('Dune 1080p Season 1', null, false),
  ('Dune 1080p S01E01', null, false),
  ('Dune [4K] Behind the Scenes', null, false),
  ('Dune 1080p Making Of', null, false),
  ('Dune 1080p Sample', null, false),
  ('Dune 1080p Bande Annonce', null, false),
  ('Dune [4K UHD] Trailer 2', null, false),
  // Of another year, wherever that stands.
  ('Dune', 1984, false),
  ('Dune', 2020, false),
  ('Dune (2022)', null, false),
  ('Dune (1984)', 2021, false),
  ('Dune 1080p (1984)', null, false),
  ('Dune 1984.700MB', null, false),
  ('Dune 2021 1080p (1984)', null, false),
  ('Dune: Part Two', null, false),
  ('Arrakis', 2021, false),
];

void main() {
  group('a press may play it unseen, or not', () {
    const dune = TitleNames('Dune', others: ['Dune: Part One'], isFilm: true);

    for (final (title, hitYear, isIt) in _surely) {
      test('"$title"${hitYear == null ? '' : ', $hitYear'}', () {
        expect(
          surelyTheFilm(
            [(title: title, year: hitYear, from: 'a')],
            dune,
            year: 2021,
          ),
          isIt ? 0 : null,
        );
      });
    }

    test('one of its year before one that says none, else the first', () {
      int? of(
        List<({String title, int? year, String from})> hits, {
        int? year = 2021,
      }) => surelyTheFilm(hits, dune, year: year);
      const other = (title: 'Dune', year: 2020, from: 'a');
      const plain = (title: 'Dune', year: null, from: 'a');
      const elsewhere = (title: 'Dune', year: null, from: 'b');
      const its = (title: 'Dune', year: 2021, from: 'c');
      expect(of([other, plain, elsewhere, its]), 3);
      expect(
        of([other, plain, (title: 'Dune (2021) 1080p', year: null, from: 'a')]),
        2,
      );
      expect(of([other, plain, elsewhere]), 1);
      expect(of([other]), isNull);
      expect(of(const []), isNull);
      // A page that has no year takes the first of the name.
      expect(of([other, plain], year: null), 0);
      // One site with two of the name: which is it?
      expect(of([plain, plain]), isNull);
      expect(of([plain, (title: 'DUNE!', year: null, from: 'a')]), isNull);
      expect(of([plain, plain, elsewhere]), 2);
      expect(of([plain, plain, its]), 2);
      const hindi = (title: 'Dune Hindi', year: null, from: 'a');
      expect(of([plain, plain, hindi]), isNull);
      expect(
        of([plain, (title: 'Dune 1080p', year: null, from: 'a')]),
        0,
        reason: 'two copies of one',
      );
      const dated = (title: 'Dune (2021)', year: null, from: 'a');
      expect(of([dated, dated]), 0);
    });
  });

  group('a hit is the title, or another one', () {
    for (final (hit, hitYear, name, year, isFilm, isClose) in _hits) {
      test(
        '"$hit"${hitYear == null ? '' : ', $hitYear'} ${isClose ? 'is' : "isn't"} '
        '"$name"${year == null ? '' : ', $year'}',
        () {
          expect(
            isCloseTitle(
              hit,
              hitYear: hitYear,
              names: TitleNames(name, isFilm: isFilm),
              year: year,
            ),
            isClose,
          );
        },
      );
    }

    test(
      "its other name stands alone, or beside it, whichever comes first",
      () {
        const names = TitleNames(
          'Money Heist',
          others: ['La casa de papel'],
          isFilm: false,
        );
        for (final hit in [
          'La Casa de Papel',
          'Money Heist (La Casa de Papel) S01 Hindi Dubbed',
          'La Casa de Papel (Money Heist) Season 2',
        ]) {
          expect(isCloseTitle(hit, names: names), isTrue, reason: hit);
        }
        expect(isCloseTitle('Money Heist: Korea', names: names), isFalse);
      },
    );
  });

  group('a search keeps', () {
    const attack = TitleNames('Attack on Titan', isFilm: false);

    test('what Search keeps, the close ones first, in the order they came', () {
      expect(
        closeTitlesFirst('Attack on Titan', [
          'Attack on Titan Final Season',
          'Attack on Titan Season 2',
          'Titanic',
          'Attack on Titan: Junior High',
          'Attack on Titan',
        ], attack),
        [0, 1, 4, 3],
      );
    });

    test('an entry of an anime first: its name and its season', () {
      const second = TitleNames(
        'Attack on Titan',
        entry: 'Attack on Titan Season 2',
        isFilm: false,
      );
      const last = TitleNames(
        'Attack on Titan',
        entry: 'Attack on Titan: The Final Season',
        isFilm: false,
      );
      const titles = [
        'Attack on Titan',
        'Attack on Titan Season 3',
        'Attack on Titan 2nd Season Hindi Dubbed',
        'Attack on Titan The Final Season',
      ];
      expect(closeTitlesFirst('Attack on Titan', titles, second), [2, 0, 1, 3]);
      expect(closeTitlesFirst('Attack on Titan', titles, last), [3, 0, 1, 2]);
    });

    test("a close one that is a provider's thirtieth, and twenty in all", () {
      final titles = [
        for (var i = 1; i < 30; i++) 'Attack on Titan Movie Night $i',
        'Attack on Titan',
      ];
      final kept = closeTitlesFirst('Attack on Titan', titles, attack);
      expect(kept, [29, for (var i = 0; i < 19; i++) i]);
    });

    test('the close ones alone for a name of one word', () {
      const it = TitleNames('It', isFilm: true);
      expect(
        closeTitlesFirst('It', [
          'It Ends with Us',
          'It (2017)',
          'Italian Job',
          'It Follows',
          'It Hindi',
        ], it),
        [1, 4],
      );
      const spider = TitleNames('Spider-Man', isFilm: true);
      expect(
        closeTitlesFirst('Spider-Man', ['Spider-Man 2', 'Spider-Man'], spider),
        [1, 0],
      );
    });

    test('an answer in another script as it came', () {
      const dune = TitleNames('Dune', isFilm: true);
      expect(closeTitlesFirst('Dune', ['Дюна', 'Дюна 2'], dune), [0, 1]);
      expect(
        closeTitlesFirst('Dune', [
          for (var i = 0; i < 30; i++) 'Дюна $i',
        ], dune),
        hasLength(20),
      );
    });

    test('a long answer is judged by a worker, a short one here', () async {
      var works = 0;
      Future<List<int>> worker(List<int> Function() work) async {
        works++;
        return work();
      }

      expect(
        await closeTitlesFirstOf(
          'Attack on Titan',
          ['Attack on Titan'],
          attack,
          runInWorker: worker,
        ),
        [0],
      );
      expect(works, 0);
      final long = [for (var i = 0; i < 30; i++) 'Attack on Titan $i'];
      expect(
        await closeTitlesFirstOf(
          'Attack on Titan',
          long,
          attack,
          runInWorker: worker,
        ),
        hasLength(20),
      );
      expect(works, 1);
      // A real one: what is sent there can be sent.
      expect(
        await closeTitlesFirstOf('Attack on Titan', long, attack),
        hasLength(20),
      );
    });
  });

  group('the bare name of a title', () {
    for (final (title, isFilm, name) in <(String, bool, String)>[
      (
        'The Ghillie Dhu (2024) Hindi Dubbed 720p WEB-DL x264 ESubs',
        true,
        'The Ghillie Dhu',
      ),
      ('Dune 2021', true, 'Dune'),
      ('Dune: Part Two 2024 1080p', true, 'Dune: Part Two'),
      ('Spider-Man: No Way Home [Dual Audio]', true, 'Spider-Man: No Way Home'),
      ('Watch House Full Movie Online', true, 'House'),
      ('Severance S02E03 1080p', false, 'severance'),
      ('Attack on Titan Season 3', false, 'attack on titan'),
      ('Money Heist (La Casa de Papel) S01', false, 'money heist'),
      // Words of a release that are the name, or a part of it.
      ('Cam', true, 'Cam'),
      ('Dual', true, 'Dual'),
      ('1917', true, '1917'),
      ('2012 (2009) BluRay', true, '2012'),
      ('Blade Runner 2049', true, 'Blade Runner 2049'),
      ('Blade Runner 2049 2017', true, 'Blade Runner 2049'),
      ('The English', false, 'The English'),
      ('(500) Days of Summer (2009)', true, '(500) Days of Summer'),
      ('Scary Movie', true, 'Scary Movie'),
      ('[REC]', true, '[REC]'),
      ('दंगल (2016) Hindi', true, 'दंगल'),
      // No name at all.
      ('720p WEB-DL x264', true, ''),
      ('', true, ''),
    ]) {
      test('"$title" is "$name"', () {
        expect(bareNameOf(title, isFilm: isFilm), name);
      });
    }
  });

  test('the season a site wrote into a name', () {
    expect(seasonIn('Attack on Titan Season 3 Part 2'), (season: 3, part: 2));
    expect(seasonIn('Mushoku Tensei 2nd Season'), (season: 2, part: null));
    expect(seasonIn('Severance S02'), (season: 2, part: null));
    expect(
      seasonIn('Attack on Titan The Final Season')!.season,
      isNegative,
      reason: 'its number is not said',
    );
    expect(seasonIn('Attack on Titan'), isNull);
    expect(seasonIn('Area 51'), isNull);
  });
}
