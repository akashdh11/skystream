// Whose a subtitle file is, by the title in its name.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/subtitle_title.dart';

void main() {
  void check(
    String asked,
    Map<FileTitle, List<String>> files, {
    bool? isFilm = false,
  }) {
    final title = AskedTitle(asked, isFilm: isFilm);
    for (final MapEntry(key: whose, value: names) in files.entries) {
      for (final name in names) {
        test('"$name" for "$asked": ${whose.name}', () {
          expect(title.of(name), whose);
        });
      }
    }
  }

  group('an episode and a season', () {
    check('Lantern Vale', {
      FileTitle.asked: [
        'Lantern.Vale.S01E03.720p.WEB-DL.x264-GRP',
        // The episode's own name, whatever it is.
        'Lantern.Vale.S01E03.The.Green.Door.1080p.BluRay',
        'Lantern Vale - 1x03 - The Green Door',
        'lantern_vale_s01_e03',
        'Lantern.Vale.S01E03E04.HDTV',
        'Lantern.Vale.S01E03-E04.HDTV',
        'Lantern Vale Season 1 Episode 3',
        'Lantern.Vale.S01.COMPLETE.1080p.WEB-DL',
        'Lantern.Vale.2024.S01E03.1080p',
        'Lantern Vale (2024) - S01E03',
        'Lantern.Vale.1080p.WEB-DL',
        // Shows of one name are told apart so.
        'Lantern.Vale.US.S01E03.720p',
        // As anime is named.
        '[Group] Lantern Vale - 03 [1080p]',
        '[Group] Lantern Vale - 03v2 (1080p) [ABCD1234].ass',
        'Lantern Vale.srt',
        'Lantern.Vale.English.SRT',
      ],
      FileTitle.unsaid: [
        '',
        'No release info',
        'lycan-grlek',
        'S01E03.720p.WEB-DL',
        '1080p.BluRay.x264-GRP',
        '03. English',
        // What a source calls a file without a name of its own.
        'Lantern Vale',
        // One of the names holds the other: nobody can tell.
        'The.Lantern.Vale.S01E03',
        'Someones.Lantern.Vale.S01E03',
        'Lantern.Vale.Stories.S01E03',
        'Lantern.2011.1080p',
        // It is said in other letters.
        'Зелёная.долина.S01E03.1080p',
      ],
      FileTitle.other: [
        'Green.Lantern.Emerald.Knights.2011.DVDRip.XviD-ViP3R and DVDRip.XviD',
        'Green.Lantern.The.Animated.Series.S01E03.720p',
        'Green Lantern (2011)',
        '[Group] Green Lantern - 03 [1080p]',
      ],
    });
  });

  group('a film', () {
    check('Dune', isFilm: true, {
      FileTitle.asked: [
        'Dune.2021.1080p.WEB-DL.x264-GRP',
        'Dune.Part.One.2021.2160p.HDR',
        'Dune (2021)',
        // What stands behind the year is of the file.
        'Dune.1984.The.Alternative.Edition.720p',
      ],
      FileTitle.unsaid: ['Dune.Part.Two.2024.1080p', 'Dune.Drifter.2020.720p'],
      FileTitle.other: ['Blade.Runner.2049.2017.1080p.BluRay'],
    });
    check('Blade Runner 2049', isFilm: true, {
      FileTitle.asked: ['Blade.Runner.2049.2017.1080p.BluRay'],
      FileTitle.unsaid: ['Blade.Runner.1982.The.Final.Cut.1080p'],
    });
    check('1917', isFilm: true, {
      FileTitle.asked: ['1917.2019.1080p.BluRay'],
      FileTitle.other: ['Dune.2021.1080p.WEB-DL'],
    });
  });

  group('names of numbers and signs', () {
    check('24', {
      FileTitle.asked: ['24.S02E05.720p.BluRay', '24 - 2x05'],
      FileTitle.other: ['Green.Lantern.S02E05.720p'],
    });
    check('9-1-1', {
      FileTitle.asked: ['9-1-1.S02E05.720p.WEB'],
      FileTitle.unsaid: ['9-1-1.Lone.Star.S02E05.720p.WEB'],
    });
    check("Grey's Anatomy", {
      FileTitle.asked: [
        'Greys.Anatomy.S02E05.720p',
        "Grey's Anatomy - 2x05 - Bring the Pain",
      ],
    });
    check('Law & Order', {
      FileTitle.asked: ['Law.and.Order.S02E05.720p'],
      FileTitle.unsaid: ['Law.and.Order.UK.Specials.S02E05.720p'],
    });
  });

  group('what a file itself is called stands for its title', () {
    check('Lantern.Vale.S01E03.1080p.WEB-DL.x264-GRP.mkv', {
      FileTitle.asked: ['Lantern.Vale.S01E03.720p.HDTV-OTHER'],
      FileTitle.other: ['Green.Lantern.S01E03.720p'],
    });
    check('Lantern.Vale.2011.mkv', isFilm: null, {
      FileTitle.asked: ['Lantern.Vale.1080p.BluRay', 'Lantern.Vale.2011.srt'],
      FileTitle.other: ['Green.Lantern.2011.DVDRip.XviD'],
    });
    check('Lantern.Vale.2011.1080p.BluRay.x264-GRP', isFilm: null, {
      FileTitle.asked: ['Lantern.Vale.2011.DVDRip.XviD'],
      FileTitle.other: ['Green.Lantern.2011.DVDRip.XviD'],
    });
  });

  group('without a kind the file says it', () {
    check('Dune', isFilm: null, {
      FileTitle.asked: ['Dune.2021.1080p', 'Dune.S01E03.720p'],
      FileTitle.unsaid: ['Dune.Part.Two.2024.1080p'],
    });
  });

  group('words in other letters', () {
    check('長い谷', {
      FileTitle.asked: ['長い谷 S01E03 1080p'],
      FileTitle.unsaid: ['Lantern.Vale.S01E03.720p'],
    });
  });
}
