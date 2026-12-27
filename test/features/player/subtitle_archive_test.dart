import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/subtitle_archive.dart';

ArchiveEntry _file(String name, [int size = 40000]) => (name: name, size: size);

void main() {
  group('pickSubtitleEntry', () {
    test('passes over the uploader\'s note for a real subtitle', () {
      // SubDL's first result for Breaking Bad S01E01, as it arrived.
      final entries = [
        _file('00 Breaking Bad, SEASON 1 1080p x265 [23.976 FPS].srt', 296),
        _file('01 Pilot.en.srt'),
        _file('02 Cat\'s in the Bag....en.srt'),
      ];

      expect(
        pickSubtitleEntry(entries, season: 1, episode: 1),
        '01 Pilot.en.srt',
      );
    });

    test('takes the episode being watched from a season pack, not the first '
        'file', () {
      final entries = [
        _file('Breaking Bad  S01E06  Crazy Handful of Nothin`.srt'),
        _file('Breaking Bad  S01E01  Pilot.srt'),
        _file('Breaking Bad  S01E02  Cat\'s in the Bag.srt'),
      ];

      expect(
        pickSubtitleEntry(entries, season: 1, episode: 2),
        'Breaking Bad  S01E02  Cat\'s in the Bag.srt',
      );
    });

    test('reads every way packs number their episodes', () {
      String? pick(String name, {int season = 1, int episode = 7}) =>
          pickSubtitleEntry(
            [_file(name), _file('Other.S01E03.srt')],
            season: season,
            episode: episode,
          );

      expect(pick('show.s01e07.720p.srt'), 'show.s01e07.720p.srt');
      expect(
        pick('--Breaking Bad S1 EP07--.srt'),
        '--Breaking Bad S1 EP07--.srt',
      );
      expect(pick('Show 1x07 Title.srt'), 'Show 1x07 Title.srt');
      expect(pick('Show - Episode 7.srt'), 'Show - Episode 7.srt');
      expect(
        pick('Show Season 1 Episode 07.srt'),
        'Show Season 1 Episode 07.srt',
      );
      expect(pick('07 Title.en.srt'), '07 Title.en.srt');
    });

    test('never hands over another season\'s episode', () {
      final entries = [
        _file('Show.S01E05.srt'),
        _file('Show.S02E05.srt'),
        _file('Show.S03E05.srt'),
      ];

      expect(
        pickSubtitleEntry(entries, season: 2, episode: 5),
        'Show.S02E05.srt',
      );
    });

    test('says so of a pack without the episode', () {
      final entries = [_file('Show.S01E01.srt'), _file('Show.S01E02.srt')];

      expect(
        () => pickSubtitleEntry(entries, season: 1, episode: 9),
        throwsA(isA<EpisodeNotInArchive>()),
      );
      expect(pickSubtitleEntry(const [], season: 1, episode: 9), isNull);
    });

    test('a file timed in frames is taken where there is no other subtitle, '
        'and a note never', () {
      const inFrames = {'Film.sub', 'Film.S01E02.txt', 'Film.S01E03.txt'};
      String? pick(List<String> names, {int? episode}) => pickSubtitleEntry(
        [for (final name in names) _file(name)],
        isInFrames: inFrames.contains,
        season: episode == null ? null : 1,
        episode: episode,
      );

      expect(pick(['read me.txt', 'Film.sub']), 'Film.sub');
      expect(pick(['Film.sub', 'Film.srt']), 'Film.srt');
      expect(pick(['read me.txt', 'Pictures.sub', 'Film.idx']), isNull);
      expect(
        pick(['Film.S01E02.txt', 'Film.S01E03.txt'], episode: 3),
        'Film.S01E03.txt',
      );
    });

    test('a file of two episodes is for both, and one of its own is taken '
        'before it', () {
      for (final both in [
        'Show.S01E01-E02.srt',
        'Show.S01E01E02.720p.srt',
        'Show.S01E01-02.srt',
        'Show.S01E01 - S01E02.srt',
        'Show 1x01-1x02.srt',
        '01-02 Title.srt',
      ]) {
        final entries = [_file(both), _file('Show.S01E04.srt')];
        for (final episode in [1, 2]) {
          expect(
            pickSubtitleEntry(entries, season: 1, episode: episode),
            both,
            reason: '$episode',
          );
        }
        expect(
          () => pickSubtitleEntry(entries, season: 1, episode: 3),
          throwsA(isA<EpisodeNotInArchive>()),
          reason: both,
        );
        expect(
          pickSubtitleEntry(
            [...entries, _file('Show.S01E02.srt', 9000)],
            season: 1,
            episode: 2,
          ),
          'Show.S01E02.srt',
        );
      }
      // Other numbers after an episode's.
      for (final one in [
        'Show.S01E01-1080p.srt',
        'Show.S01E01.02.srt',
        'Show.S01E01-10bit.srt',
        'Show.S01E01-24.srt',
      ]) {
        expect(
          () => pickSubtitleEntry([_file(one)], season: 1, episode: 2),
          throwsA(isA<EpisodeNotInArchive>()),
          reason: one,
        );
      }
    });

    test("the episode's own file is taken however small it is, and in whatever "
        'format it is alone', () {
      final others = [_file('Show.S01E01.srt'), _file('Show.S01E03.srt')];
      String? pick(List<ArchiveEntry> files) => pickSubtitleEntry(
        [...others, ...files],
        isInFrames: (name) => name.endsWith('.sub'),
        season: 1,
        episode: 2,
      );
      expect(pick([_file('Show.S01E02.srt', 700)]), 'Show.S01E02.srt');
      expect(pick([_file('Show.S01E02.sub')]), 'Show.S01E02.sub');
      for (final other in ['Show.S01E02.txt', 'Extras.sub']) {
        expect(
          () => pick([_file(other)]),
          throwsA(isA<EpisodeNotInArchive>()),
          reason: other,
        );
      }
    });

    test('a note is no reason to leave out a film timed in frames', () {
      String? pick(int size, {int? episode}) => pickSubtitleEntry(
        [_file('DELETE THIS.srt', 296), _file('Film.sub', size)],
        isInFrames: (_) => true,
        season: episode == null ? null : 1,
        episode: episode,
      );
      expect(pick(40000), 'Film.sub');
      expect(pick(40000, episode: 2), 'Film.sub');
      // Neither is more than a note: the name decides.
      expect(pick(200), 'DELETE THIS.srt');
    });

    test('a file is looked into only where the names give none', () {
      final asked = <String>[];
      pickSubtitleEntry(
        [_file('Film.srt'), _file('Film.sub')],
        isInFrames: (name) {
          asked.add(name);
          return true;
        },
      );
      expect(asked, isEmpty);
    });

    test('keeps a lone untagged file for an episode', () {
      expect(
        pickSubtitleEntry([_file('English.srt')], season: 1, episode: 4),
        'English.srt',
      );
    });

    test('prefers the language asked for, spelled any way', () {
      final entries = [
        _file('Movie.2010.fr.srt', 90000),
        _file('Movie.2010.English.srt', 60000),
        _file('Movie.2010.spa.srt', 70000),
      ];

      expect(
        pickSubtitleEntry(entries, language: 'en'),
        'Movie.2010.English.srt',
      );
      expect(
        pickSubtitleEntry(entries, language: 'Spanish'),
        'Movie.2010.spa.srt',
      );
    });

    test('finds a language a hyphen joins to the word beside it', () {
      // English-SDH, en-US, Movie-English: the hyphen that keeps pt-br whole
      // glued every other language to its neighbour, and the largest file -
      // here the wrong language - won instead.
      expect(
        pickSubtitleEntry([
          _file('Show.S01E01.French.srt', 90000),
          _file('Show.S01E01.English-SDH.srt', 60000),
        ], language: 'en'),
        'Show.S01E01.English-SDH.srt',
      );
      expect(
        pickSubtitleEntry([
          _file('Movie.fr-FR.srt', 90000),
          _file('Movie.en-US.srt', 60000),
        ], language: 'English'),
        'Movie.en-US.srt',
      );
      expect(
        pickSubtitleEntry([
          _file('Movie-French.srt', 90000),
          _file('Movie-English.srt', 60000),
        ], language: 'eng'),
        'Movie-English.srt',
      );
      expect(
        pickSubtitleEntry([
          _file('Movie.en.srt', 90000),
          _file('Movie.pt-BR.srt', 60000),
        ], language: 'pt-br'),
        'Movie.pt-BR.srt',
        reason: 'and pt-br still reads as one',
      );
    });

    test('takes the largest of what is left: a full track over a forced '
        'one', () {
      final entries = [
        _file('Movie.forced.srt', 3000),
        _file('Movie.srt', 70000),
      ];

      expect(pickSubtitleEntry(entries), 'Movie.srt');
    });

    test('reads extensions in any case, and SubStation Alpha\'s older one', () {
      expect(pickSubtitleEntry([_file('MOVIE.SRT')]), 'MOVIE.SRT');
      expect(pickSubtitleEntry([_file('movie.ssa')]), 'movie.ssa');
    });

    test('skips what is not a subtitle, and gives nothing when that is all '
        'there is', () {
      expect(
        pickSubtitleEntry([
          _file('Readme.txt'),
          _file('cover.jpg'),
          _file('sub/Movie.srt'),
        ]),
        'sub/Movie.srt',
      );
      expect(
        pickSubtitleEntry([_file('Readme.txt'), _file('movie.idx')]),
        isNull,
      );
    });

    test('falls back to a small file when it is the only subtitle', () {
      expect(pickSubtitleEntry([_file('Short.srt', 400)]), 'Short.srt');
    });
  });

  // A season of an anime names no season in its files, and has no E either: the
  // largest was shown for every episode.
  test('finds an episode that only a number behind a dash names', () {
    final files = [
      _file('[Group] The Show - 01 [1080p].ass', 90000),
      _file('[Group] The Show - 07v2 [1080p].ass', 70000),
      _file('[Group] The Show - 07.5 [1080p].ass', 80000),
    ];
    expect(
      pickSubtitleEntry(files, season: 1, episode: 7),
      '[Group] The Show - 07v2 [1080p].ass',
    );
    // Two numbers can be sizes or tracks, three are a season's episodes.
    String? eight(List<ArchiveEntry> files) =>
        pickSubtitleEntry(files, season: 1, episode: 8);
    expect(eight(files), files.first.name);
    expect(
      () => eight([...files, _file('[Group] The Show - 09 [1080p].ass')]),
      throwsA(isA<EpisodeNotInArchive>()),
    );
    expect(
      pickSubtitleEntry(
        [
          _file('The Show S1 - 07.ass', 90000),
          _file('The Show S2 - 01.ass', 80000),
          _file('The Show S2 - 07.ass'),
        ],
        season: 2,
        episode: 7,
      ),
      'The Show S2 - 07.ass',
    );
  });

  test(
    'a number behind a dash is no episode where it can be another thing',
    () {
      String? seven(List<ArchiveEntry> files) =>
          pickSubtitleEntry(files, season: 2, episode: 7);
      // One file alone may be numbered in another way, or have its film's year.
      for (final name in [
        'The Show - 107 - Name.srt',
        'The Show - 2010.srt',
        '[Group] The Show S2 - 32.ass',
        'The Show Season 2 - 23.976fps.srt',
      ]) {
        expect(seven([_file(name)]), name);
      }
      for (final (one, other) in [
        ('Name - 23.976.srt', 'Name - 25.srt'),
        ('Name - 720.srt', 'Name - 1080.srt'),
        ('Name - 02 English.srt', 'Name - 03 Spanish.srt'),
      ]) {
        expect(seven([_file(one, 50000), _file(other)]), one);
      }
      // A name that says it in a surer way comes first.
      expect(
        seven([
          _file('The.Show.S02E07.srt'),
          _file('The Show - 07 Commentary.srt', 90000),
          _file('The Show - 08 Commentary.srt', 90000),
        ]),
        'The.Show.S02E07.srt',
      );
    },
  );

  test('finds an episode past the thousandth', () {
    final files = [
      _file('The.Show.S01E1089.srt', 90000),
      _file('The.Show.S01E1090.srt'),
    ];
    expect(
      pickSubtitleEntry(files, season: 1, episode: 1090),
      'The.Show.S01E1090.srt',
    );
    for (final both in ['S01E1089-E1090', 'S01E1089E1090', 'S01E1089-1090']) {
      expect(
        pickSubtitleEntry(
          [_file('The.Show.$both.srt'), _file('The.Show.S01E1091.srt', 90000)],
          season: 1,
          episode: 1090,
        ),
        'The.Show.$both.srt',
      );
    }
  });

  // The forms are those of some 700 files that SubSource has for seven seasons
  // (2026-12-27), with another show's name.
  group('releaseFor', () {
    String? read(
      List<String> names, {
      int? season = 2,
      int episode = 5,
      bool isOfSeason = false,
    }) => switch (releaseFor(
      names,
      season: season,
      episode: episode,
      isOfSeason: isOfSeason,
    )) {
      null => null,
      (:final name, :final isPack) => '${isPack ? 'pack' : 'own'} $name',
    };

    test('reads every way a release names its episode', () {
      for (final name in [
        'the.show.s02e05.720p.brrip.x264',
        'The.Show.Season.2.S02.Episode 05',
        'The Show Season 2 Episode 5',
        'The Show - 2x05 - Name',
        'The.Show.S02E04E05.1080p',
        'The.Show.S02E04-05.1080p',
        'The.Show.S02.E05',
        'The Show S2 Ep5 720p',
        'The.Show.S02EP05.720p',
        'The.Show.S02xE05.720p',
        'The.Show.S02E05-2012.WEB',
        '[Group] The Show S2 - 05 (30) [1080p]',
        '[Group] The Show S2 - 05 [E4DCAD7C]',
        'The Show 2 Season 2 Eps. 05',
        'The Show Season 2 (2013) E05',
      ]) {
        expect(read([name]), 'own $name', reason: name);
      }
      for (final name in [
        'The.Show.S02E15.1080p',
        'The.Show.S02E50',
        'The.Show.S02E051',
        'The.Show.S02E0506',
        'The.Show.S02E1105',
        'The.Show.1x05',
        'The.Show.S01E05',
        'The.Show.S02E06.1280x05',
        'The.Show.S02E06.DDP5.1',
        '[Group] The Show S2 - 05.5 [1080p]',
        '[Group] The Show S2 - 04 [E5DCAD7C]',
        'The Show 205',
      ]) {
        expect(read([name]), isNull, reason: name);
      }
      expect(read(['The.Show.S02E04.Episode.5']), isNull);
      for (final (name, number) in [
        ('The Show Season 2 - 23.976fps', 23),
        ('The Show Season 2 - 25 fps', 25),
        ('The Show Season 2 - 13 Episodes', 13),
      ]) {
        expect(read([name], episode: number), isNull, reason: name);
      }
      expect(
        read(['The.Show.S01E1120.WEB'], season: 1, episode: 1120),
        'own The.Show.S01E1120.WEB',
      );
      expect(read(['The.Show.S01E1120.WEB'], season: 1, episode: 11), isNull);
      expect(read(['24.S02.WEB', 'x'], episode: 24), 'pack 24.S02.WEB');
    });

    test('counts a name without a season only in a list of the season', () {
      for (final name in [
        'The Show (2013) Second Season Eps.05 - Name',
        'The.Show.E05.720p',
        '[Group] The Show - 05 [1080p]',
      ]) {
        expect(read([name]), isNull, reason: name);
        expect(read([name], isOfSeason: true), 'own $name', reason: name);
        expect(read([name], season: null), 'own $name', reason: name);
      }
      expect(read(['The.Show.S03E05'], isOfSeason: true), isNull);
      expect(
        read(['The Show - 3.SEZON'], isOfSeason: true, episode: 3),
        isNull,
      );
    });

    test('knows a pack by its names, and what is none', () {
      for (final name in [
        'The.Show.S02.720p.Bluray.x264-CLUE',
        'The.Show.S02.1080p.WEB-DL.DD5.1.H.264-GRP',
        'The.Show.S02.DD5.1x264-GRP',
        'The.Show.S02.WEB.H.264-GRP',
        'The Show S02 - Season 2 - English - 720p',
        'The Show - Season 2 (complete)',
        'The Show Season (2) Bluray 720p',
        'The Show S2 1-12 (26-37) complete',
        'The Show Season2 | 01-12',
        'The.Show.S02E01-08.WEB-DL/WEBRip',
        'The.Show.s02e01-24.DVDRip',
        'The Show Season 2 BluRay E01-E10 COMPLETED',
        'The.Show.S02E01.to.S02E13.WEB',
        'The Show S02 - 01 to 13',
        '[Group] The Show S2 - 01 ~ 13 [1080p]',
        'The Show Season 2 - 2012',
      ]) {
        expect(read([name]), 'pack $name', reason: name);
      }
      for (final name in [
        // One episode, whatever else the name says.
        'The Show Season 2 - 2x06',
        'The.Show.S02.Ep.06',
        'The Show S02 07',
        'The Show S02 Folge 7',
        'The Show S02 [07]',
        'The Show Season 2 Episode #7',
        'The Show Season 2 Episode 0712pm-1pm',
        'The.Show.S0207',
        // A run without the episode.
        'The.Show.S02E06-24.DVDRip',
        'The.Show.S01.720p',
        'The.Show.Extras',
        'The.Show.S02.EXTRAS.DVDRip',
      ]) {
        expect(read([name]), isNull, reason: name);
      }
      expect(read(['Extras.S02.DVDRip']), 'pack Extras.S02.DVDRip');
      expect(read(['alt', 'The.Show.S02.WEB']), 'pack The.Show.S02.WEB');
      // What names another episode as well is that one's.
      expect(read(['The.Show.S02E06.WEB', 'The.Show.S02.WEB']), isNull);
      // Not so where it is a run, counted straight through.
      expect(
        read([
          'The.Show.S02.WEB',
          'The Show Episode.25.to.37',
        ], isOfSeason: true),
        'pack The.Show.S02.WEB',
      );
      expect(read(['The.Show.S02.WEB'], season: null), isNull);
    });
  });

  group('episodeTagOf', () {
    test('reads the season with the episode where the name has both', () {
      expect(episodeTagOf('The.Show.S02E05.1080p'), (season: 2, episode: 5));
      expect(episodeTagOf('show 3x12'), (season: 3, episode: 12));
      expect(episodeTagOf('Show.S01E1089.mkv'), (season: 1, episode: 1089));
    });

    test('reads the episode alone where that is all there is', () {
      expect(episodeTagOf('The.Show.E05.720p'), (season: null, episode: 5));
      expect(episodeTagOf('03 Title.srt'), (season: null, episode: 3));
    });

    test('does not mistake resolutions, codecs or years for episodes', () {
      expect(episodeTagOf('Movie.2010.1920x1080.x265-GRP'), isNull);
      expect(episodeTagOf('Movie.2008.BluRay.1080p.DTS.AC3.x264-3Li'), isNull);
      expect(episodeTagOf('Movie.2008.1080p.DD5.1x264-GRP'), isNull);
      expect(episodeTagOf('MOV-E.2008.1080p.mkv'), isNull);
      expect(episodeTagOf('Show.S02.EP.1080p.mkv'), isNull);
      expect(episodeTagOf('[Group] Show [E4DCAD7C].mkv'), isNull);
    });

    // What a release may write is a title in a file's name: a torrent would play
    // another episode.
    test('takes no title for a number', () {
      for (final (name, episode) in [
        ('03 - eps1.2_name.mkv', 3),
        ('05. Show S2 - 10 Things.mkv', 5),
        ('05 - Episode #1.5.mkv', 5),
        ('Sense8 E05.mkv', 5),
        ('[Group] Show S2 - 26 (E01).mkv', 1),
      ]) {
        expect(episodeTagOf(name), (season: null, episode: episode));
      }
      expect(episodeTagOf('Breaking Bad - Season 1 (WEBRip)'), isNull);
    });
  });
}
