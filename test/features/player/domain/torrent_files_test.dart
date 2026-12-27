import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/features/player/domain/torrent_files.dart';

/// The files at [paths], numbered in their order, all of one size but for those
/// in [sizes].
List<TorrentFile> _files(
  List<String> paths, {
  Map<int, int> sizes = const {},
}) => [
  for (final (index, path) in paths.indexed)
    TorrentFile.of(
      TorrentEntry(index: index, path: path, sizeBytes: sizes[index] ?? 700),
    ),
];

Episode _episode(int season, int number, {int? start, bool place = false}) =>
    Episode(
      name: 'S${season}E$number',
      url: 'nimbus:$season:$number',
      season: season,
      episode: number,
      seasonStart: start,
      numberIsPlace: place,
    );

void main() {
  group('the file that plays without a question', () {
    int? played(
      List<String> paths, {
      Episode? episode,
      Map<int, int> sizes = const {},
    }) => fileToPlay(_files(paths, sizes: sizes), episode: episode)?.index;

    test('is the only one, whatever its name', () {
      expect(played(['Film.mkv']), 0);
      expect(played(['S01E05.mkv'], episode: _episode(1, 7)), 0);
      expect(played([]), isNull);
    });

    test('is the only one beside a sample', () {
      expect(played(['Film/sample.mkv', 'Film/Film.mkv']), 1);
      expect(played(['Film/Film.mkv', 'Film/Sample/film-s.mkv']), 0);
      expect(played(['Film/sample.mkv']), 0, reason: 'there is nothing else');
      expect(played(['The.Samples.mkv', 'Other.mkv']), isNull);
    });

    test('is the one named after the episode', () {
      const pack = ['S/Show.S02E06.mkv', 'S/Show.S02E07.mkv', 'S/Extra.mkv'];
      expect(played(pack, episode: _episode(2, 7)), 1);
      expect(played(pack, episode: _episode(2, 8)), isNull);
      expect(played(pack, episode: _episode(1, 7)), isNull);
      expect(played(pack), isNull, reason: 'nobody knows which episode it is');
    });

    test('is the larger one of an episode in two sizes', () {
      const pack = ['720p/S01E01.mkv', '1080p/S01E01.mkv', 'S01E02.mkv'];
      expect(played(pack, episode: _episode(1, 1), sizes: {1: 2000}), 1);
    });

    for (final (folder, season) in [
      ('Season 2', 2),
      ('Show.S02.1080p.WEB', 2),
      ('Show/Season 02/1080p', 2),
      ('Show S01-S03/Season 2', 2),
    ]) {
      test('is of the season of its folder: $folder', () {
        final pack = ['$folder/05 - Rain.mkv', '$folder/06 - Sun.mkv'];
        expect(played(pack, episode: _episode(season, 6)), 1);
        expect(played(pack, episode: _episode(1, 6)), isNull);
      });
    }

    for (final folder in ['Show S01-S03', 'Show S01+S02', 'Show Seasons 1-3']) {
      test('is of season 1 at most where its folder has several: $folder', () {
        final pack = ['$folder/05.mkv', '$folder/06.mkv'];
        expect(played(pack, episode: _episode(1, 6)), 1);
        // It may be the first season's, so somebody has to say.
        expect(played(pack, episode: _episode(2, 6)), isNull);
        expect(played(pack, episode: _episode(3, 6)), isNull);
      });
    }

    test('is found by the number that anime has after a dash', () {
      const pack = [
        '[Nimbus] Show S2 - 07 [1080p].mkv',
        '[Nimbus] Show S2 - 08v2 (1080p).mkv',
        '[Nimbus] Show S2 - 08.5 [1080p].mkv',
        '[Nimbus] Show S2 - 1089 [1080p].mkv',
      ];
      expect(played(pack, episode: _episode(2, 7)), 0);
      expect(played(pack, episode: _episode(2, 8)), 1);
      expect(played(pack, episode: _episode(2, 1089)), 3);
      expect(played(pack, episode: _episode(1, 7)), isNull);
    });

    test('is found where the source numbers its seasons straight through', () {
      const bySeason = ['Show.S02E01.mkv', 'Show.S02E02.mkv'];
      const through = ['Show - 13.mkv', 'Show - 14.mkv'];
      final second = _episode(2, 14, start: 13);
      expect(played(bySeason, episode: second), 1);
      expect(played(through, episode: second), 1);
    });

    test('is found for a source that has no seasons', () {
      expect(played(['07.mkv', '08.mkv'], episode: _episode(0, 8)), 1);
    });

    test('is no extra that has the number of an episode', () {
      const pack = [
        'S/Show.S02E07.Deleted.Scenes.mkv',
        'S/Extras/07 - Rain.mkv',
        'S/Show.S02E07.mkv',
      ];
      expect(played(pack, episode: _episode(2, 7), sizes: {0: 900}), 2);
    });

    test("isn't found by a number that is only the episode's place", () {
      final placed = _episode(1, 2, place: true);
      expect(played(['S01E01.mkv', 'S01E02.mkv'], episode: placed), isNull);
    });

    test('is the film among its trailers, and none of several films', () {
      const film = ['Trailer.mkv', 'Film.mkv', 'Making of.mkv'];
      expect(played(film, sizes: {0: 100, 1: 9000, 2: 900}), 1);
      expect(played(film, sizes: {0: 4000, 1: 9000, 2: 6000}), isNull);
    });

    test("isn't guessed where the server gave no sizes", () {
      final files = [
        for (final (index, name) in ['A.mkv', 'B.mkv'].indexed)
          TorrentFile(
            index: index,
            name: name,
            sizeBytes: index == 0 ? 9 : null,
          ),
      ];
      expect(fileToPlay(files), isNull);
    });
  });

  group('one film in two sizes', () {
    bool same(String a, String b) {
      final [one, other] = _files([a, b]);
      expect(isSameFilm(other, one), isSameFilm(one, other));
      return isSameFilm(one, other);
    }

    for (final (a, b) in [
      (
        'Harbour.Lights.2024.1080p.WEB-DL.mkv',
        'Harbour Lights (2024) 720p.mp4',
      ),
      ('Harbour Lights 2024 2160p HDR.mkv', 'Harbour.Lights.2024.BluRay.mkv'),
      ('Harbour Lights 4K.mkv', 'Harbour Lights HD.mkv'),
      ('Harbour_Lights_x265.mkv', 'Harbour_Lights_h.264.mkv'),
      ('Harbour Lights.mkv', 'Harbour Lights 480p.avi'),
      ('Маяк 1080p.mkv', 'Маяк 720p.mkv'),
      ('The Trailer 1080p.mkv', 'The Trailer 720p Extended.mkv'),
    ]) {
      test('$a and $b', () => expect(same(a, b), isTrue));
    }
    for (final (a, b) in [
      ('Harbour Lights 1080p.mkv', 'Northern Harbour 1080p.mkv'),
      ('Harbour Lights 1080p.mkv', 'Harbour Lights 2 1080p.mkv'),
      ('Harbour Lights 1080p.mkv', 'Making of Harbour Lights 1080p.mkv'),
      ('Harbour Lights 1080p.mkv', 'Harbour Lights 1080p Making of.mkv'),
      ('Harbour.Lights.1080p.mkv', 'Harbour.Lights.720p.WEB.Interviews.mkv'),
      ('Harbour Lights 1080p.mkv', 'Harbour/Featurettes/Harbour Lights HD.mkv'),
      ('Harbour Lights 1080p.mkv', 'Extra.mkv'),
      ('Маяк 1080p.mkv', 'Порт 1080p.mkv'),
      // Neither says a name at all.
      (' 1080p.mkv', ' 720p.mkv'),
    ]) {
      test('not $a and $b', () => expect(same(a, b), isFalse));
    }
  });

  group('the episode that a file is', () {
    final episodes = [
      for (final season in [1, 2])
        for (final number in [1, 2, 3]) _episode(season, number),
    ];
    String? of(String path, {int season = 1}) =>
        episodeOfFile(_files([path]).single, episodes, season: season)?.name;

    test('is the one its name says', () {
      expect(of('Show.S02E03.mkv'), 'S2E3');
      expect(of('Season 2/03.mkv'), 'S2E3');
    });

    test("is of the season that plays where the name doesn't say one", () {
      expect(of('E03.mkv'), 'S1E3');
      expect(of('E03.mkv', season: 2), 'S2E3');
    });

    test('is none where the name says none, or one that is not there', () {
      expect(of('Making of.mkv'), isNull);
      expect(of('Show.S02E09.mkv'), isNull);
      expect(of('Show.S03E01.mkv'), isNull);
    });

    for (final extra in [
      'Featurettes/01 - Making of.mkv',
      'Show/Featurettes/01 - Harbour.mkv',
      'Show/Season 1 Extras/E01.mkv',
      'Show/Season 1/01 - Interview.mkv',
      'Show.S01E01.Deleted.Scenes.mkv',
      'Show.S01E01.The.Harbour.Behind.the.Scenes.1080p.mkv',
      'Show.S01E01.Trailer.1080p.mkv',
      '[Nimbus] Show - NCOP - 01 [1080p].mkv',
    ]) {
      test('is none for an extra with a number: $extra', () {
        expect(of(extra), isNull);
      });
    }

    for (final episode in [
      'Show.S01E01.The.Interview.1080p.mkv',
      'Show.S01E01.The.Making.of.a.Harbour.mkv',
      'Trailer.Park.S01E01.mkv',
      'Extras/Extras.S01E01.mkv',
      'Interview.with.a.Harbour.S01E01.1080p.mkv',
    ]) {
      test('is there for one that is only called so: $episode', () {
        expect(of(episode), 'S1E1');
      });
    }
  });

  group('what a torrent has to play', () {
    TorrentStatus statusWith(Object? fileStats) => TorrentStatus.fromMap(
      <dynamic, dynamic>{'title': 'Pack', 'file_stats': fileStats},
    );

    test('reads id, leaf name and size', () {
      final files = torrentFilesOf(
        statusWith([
          {'id': 0, 'path': 'Show.S02/Show.S02E01.mkv', 'length': 1500000000},
          {'id': 1, 'path': 'Show.S02/Show.S02E02.mkv', 'length': 1400000000},
        ]),
      );
      expect(files.map((f) => f.index), <int>[0, 1]);
      expect(files.map((f) => f.name), <String>[
        'Show.S02E01.mkv',
        'Show.S02E02.mkv',
      ]);
      expect(files.first.sizeBytes, 1500000000);
    });

    test('keeps the ids the server gave, not list positions', () {
      // getStreamUrlForFileIndex takes the server's own id. Filtering the
      // samples out shifts every position but must not shift an id.
      final files = torrentFilesOf(
        statusWith([
          {'id': 0, 'path': 'pack/readme.nfo'},
          {'id': 1, 'path': 'pack/Sample.txt'},
          {'id': 2, 'path': 'pack/E01.mkv'},
        ]),
      );
      expect(files.single.index, 2);
    });

    test('drops everything that is not a video file', () {
      final files = torrentFilesOf(
        statusWith([
          {'id': 0, 'path': 'pack/E01.mkv'},
          {'id': 1, 'path': 'pack/E01.srt'},
          {'id': 2, 'path': 'pack/cover.jpg'},
          {'id': 3, 'path': 'pack/RARBG.txt'},
          {'id': 4, 'path': 'pack/E02.MP4'},
        ]),
      );
      expect(files.map((f) => f.name), <String>['E01.mkv', 'E02.MP4']);
    });

    test('handles Windows separators and extensionless entries', () {
      final files = torrentFilesOf(
        statusWith([
          {'id': 0, r'path': r'pack\sub\E01.mkv'},
          {'id': 1, 'path': 'pack/DISC_IMAGE'},
        ]),
      );
      expect(files.single.name, 'E01.mkv');
    });

    test('has the first file, which the server gives no id', () {
      // TorrServer counts from 0 and leaves a 0 out of its answer. Without this
      // the first episode of a pack is missing from the Files tab.
      final files = torrentFilesOf(
        statusWith([
          {'path': 'Show.S02/Show.S02E01.mkv', 'length': 15},
          {'id': 1, 'path': 'Show.S02/Show.S02E02.mkv', 'length': 14},
        ]),
      );
      expect(files.map((f) => (f.index, f.name)), [
        (0, 'Show.S02E01.mkv'),
        (1, 'Show.S02E02.mkv'),
      ]);
    });

    test('a torrent with no metadata yet yields nothing', () {
      // Every field can be missing while the magnet is still resolving, and
      // the whole key can be absent. None of that may throw over the video.
      expect(torrentFilesOf(null), isEmpty);
      expect(torrentFilesOf(statusWith(null)), isEmpty);
      expect(torrentFilesOf(statusWith('not a list')), isEmpty);
      expect(
        torrentFilesOf(
          statusWith([
            'junk',
            {'id': 3}, // no path
            {'id': 4, 'path': ''},
          ]),
        ),
        isEmpty,
      );
    });
  });
}
