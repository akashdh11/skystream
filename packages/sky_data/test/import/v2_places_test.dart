// v2PlacesOf: where v2 put a file. The kinds of title are those of the
// research on v2's library (docs/superpowers/redesign/phase-5/research/
// 5-v2-library.md, section 3.5); every name and address here is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

MultimediaItem _item(
  String title, {
  MultimediaContentType type = MultimediaContentType.series,
  String url = 'https://series.example/show/7',
  List<Episode>? episodes,
}) => MultimediaItem(
  title: title,
  url: url,
  posterUrl: '',
  contentType: type,
  episodes: episodes,
);

MultimediaItem _film(String title, {List<Episode>? episodes}) => _item(
  title,
  type: MultimediaContentType.movie,
  url: 'https://films.example/film/42',
  episodes: episodes,
);

Episode _entry(
  int season,
  int episode,
  String name, {
  DubStatus dub = DubStatus.none,
  bool numberIsPlace = false,
}) => Episode(
  name: name,
  url: 'https://series.example/s${season}e$episode/${dub.name}/$name',
  season: season,
  episode: episode,
  numberIsPlace: numberIsPlace,
  dubStatus: dub,
);

/// The places on a system that writes paths as Linux does.
V2Places _places(
  MultimediaItem item, [
  Episode? episode,
  List<String> folders = const ['/d'],
  ({String title, String? episode})? raw,
]) => v2PlacesOf(item, episode, folders, raw: raw, context: p.posix);

List<String> _paths(V2Places places) => [
  for (final file in places.files) file.path,
];

/// The endings to try, v2's own four first. v2 never looked for `.mov`, which
/// it could save.
List<String> _each(String stem) => [
  for (final ending in ['.mp4', '.mkv', '.webm', '.avi', '.mov'])
    '$stem$ending',
];

void main() {
  group('the places', () {
    test(
      'a film: its folder and its name, whatever entry v2 saved with it',
      () {
        final entry = _entry(1, 1, 'Sample Film');
        final want = _each('/d/Skystream/Sample Film/Sample Film');
        expect(_paths(_places(_film('Sample Film'))), want);
        expect(
          _paths(_places(_film('Sample Film', episodes: [entry]), entry)),
          want,
        );
      },
    );

    test("an episode of a show with two seasons: in its season's folder, then "
        'without it, as one saved before the second season came', () {
      final start = _entry(2, 1, 'The Start');
      final show = _item(
        'Sample Show',
        episodes: [_entry(1, 1, 'Pilot'), start],
      );
      expect(_paths(_places(show, start)), [
        ..._each('/d/Skystream/Sample Show/Season 2/S2-E1 The Start'),
        ..._each('/d/Skystream/Sample Show/S2-E1 The Start'),
      ]);
    });

    test("an episode of a show with one season: without a season's folder, "
        'then in one', () {
      final pilot = _entry(1, 1, 'Pilot');
      final want = [
        ..._each('/d/Skystream/Sample Saga/S1-E1 Pilot'),
        ..._each('/d/Skystream/Sample Saga/Season 1/S1-E1 Pilot'),
      ];
      expect(
        _paths(_places(_item('Sample Saga', episodes: [pilot]), pilot)),
        want,
      );
      // A Stremio show of v2.8 and a show of a TMDB page: saved with no list.
      expect(_paths(_places(_item('Sample Saga'), pilot)), want);
    });

    test('the specials count as a season', () {
      final pilot = _entry(1, 1, 'Pilot');
      final show = _item(
        'Sample Show',
        episodes: [_entry(0, 1, 'Extra'), pilot],
      );
      expect(
        _paths(_places(show, pilot)).first,
        '/d/Skystream/Sample Show/Season 1/S1-E1 Pilot.mp4',
      );
    });

    test('a name keeps its ASCII letters, digits, dashes and spaces', () {
      expect(
        _paths(_places(_film('Amélie: The_Movie - Part 2!'))).first,
        '/d/Skystream/Amlie The_Movie - Part 2/Amlie The_Movie - Part 2.mp4',
      );
      final entry = _entry(1, 3, ' What? Now… ');
      expect(
        _paths(_places(_item('Sample Show'), entry)).first,
        '/d/Skystream/Sample Show/S1-E3 What Now.mp4',
      );
    });

    test('a name with no such letter leaves none, right in Skystream', () {
      for (final title in ['नमूना फ़िल्म', '見本', '']) {
        expect(
          _paths(_places(_film(title))),
          _each('/d/Skystream/'),
          reason: title,
        );
      }
      final entry = _entry(1, 1, '第一話');
      expect(_paths(_places(_item('見本'), entry)), [
        ..._each('/d/Skystream/S1-E1 '),
        ..._each('/d/Skystream/Season 1/S1-E1 '),
      ]);
      expect(_paths(_places(_film('見本 2'))), _each('/d/Skystream/2/2'));
    });

    test('a name of 300 letters is not cut', () {
      final long = 'a' * 300;
      expect(
        _paths(_places(_film(long))).first,
        '/d/Skystream/$long/$long.mp4',
      );
    });

    test('an & may have been &amp; when v2 saved it, unless the names are the '
        'ones v2 had', () {
      final film = _film('Tom & Jane');
      expect(_paths(_places(film)), [
        ..._each('/d/Skystream/Tom  Jane/Tom  Jane'),
        ..._each('/d/Skystream/Tom amp Jane/Tom amp Jane'),
      ]);
      expect(
        _paths(
          _places(film, null, ['/d'], (title: 'Tom &amp; Jane', episode: null)),
        ),
        _each('/d/Skystream/Tom amp Jane/Tom amp Jane'),
      );

      final entry = _entry(1, 1, 'You & Me');
      final show = _item('Tom & Jane', episodes: [entry]);
      expect(_paths(_places(show, entry)), [
        ..._each('/d/Skystream/Tom  Jane/S1-E1 You  Me'),
        ..._each('/d/Skystream/Tom  Jane/Season 1/S1-E1 You  Me'),
        ..._each('/d/Skystream/Tom amp Jane/S1-E1 You amp Me'),
        ..._each('/d/Skystream/Tom amp Jane/Season 1/S1-E1 You amp Me'),
      ]);
      expect(
        _paths(
          _places(
            show,
            entry,
            ['/d'],
            (title: 'Tom &amp; Jane', episode: 'You & Me'),
          ),
        ),
        [
          ..._each('/d/Skystream/Tom amp Jane/S1-E1 You  Me'),
          ..._each('/d/Skystream/Tom amp Jane/Season 1/S1-E1 You  Me'),
        ],
      );
    });

    test('every folder in its order, each once, and none without a folder', () {
      final film = _film('Sample Film');
      expect(
        _paths(
          _places(film, null, [
            '/storage/1A2B-3C4D/Films',
            '/storage/emulated/0/Download',
            '/storage/1A2B-3C4D/Films',
          ]),
        ),
        [
          ..._each(
            '/storage/1A2B-3C4D/Films/Skystream/Sample Film/Sample Film',
          ),
          ..._each(
            '/storage/emulated/0/Download/Skystream/Sample Film/Sample Film',
          ),
        ],
      );
      expect(_places(film, null, const []).files, isEmpty);
    });

    test(
      'on iOS a place in Documents is relative to it, another one is not',
      () {
        const documents =
            '/var/mobile/Containers/Data/Application/A1/Documents';
        final places = v2PlacesOf(
          _film('Sample Film'),
          null,
          const [documents, '/private/var/mobile/Shared/Films'],
          documents: documents,
          context: p.posix,
        );
        expect(places.files, hasLength(10));
        expect(
          places.files.first,
          const DownloadFile(
            'Skystream/Sample Film/Sample Film.mp4',
            root: DownloadRoot.documents,
          ),
        );
        expect(
          places.files[5],
          const DownloadFile(
            '/private/var/mobile/Shared/Films/Skystream/Sample Film/'
            'Sample Film.mp4',
          ),
        );
      },
    );

    test('on Windows a path is written as Windows does', () {
      final pilot = _entry(1, 1, 'Pilot');
      final show = _item(
        'Sample Show',
        episodes: [pilot, _entry(2, 1, 'The Start')],
      );
      final places = v2PlacesOf(show, pilot, const [
        r'C:\Users\sample\Downloads',
      ], context: p.windows);
      expect(
        places.files.first.path,
        r'C:\Users\sample\Downloads\Skystream\Sample Show\Season 1'
        r'\S1-E1 Pilot.mp4',
      );
    });
  });

  group('whether the names came through whole', () {
    bool titleOf(String title) => _places(_film(title)).titleIsWhole;

    test('punctuation, signs and accents may be missing', () {
      for (final title in [
        'Sample Film',
        'Amélie',
        // The same with the accent as a sign of its own.
        'Ame\u0301lie',
        'Straße – Façade',
        'Élite',
        "What's Up, Doc?!",
        'WALL·E',
        'Tom & Jane',
        'Hunter × Hunter',
        'Lucky☆Star',
        '2 + 2',
      ]) {
        expect(titleOf(title), isTrue, reason: title);
      }
    });

    test('but of its letters fewer than a quarter, since two short names can '
        'leave the same', () {
      for (final title in [
        // All that is left of a pair is the same.
        for (final pair in [
          ('Mẹ', 'Má'),
          ('Bố già', 'Bà già'),
          ('Kış', 'Köş'),
        ]) ...[pair.$1, pair.$2],
        'Léon',
        'Đường về',
        // A plain letter whose accent goes counts as well.
        'Ma\u0301',
      ]) {
        expect(titleOf(title), isFalse, reason: title);
      }
      // An episode's file has the number as well.
      final episode = _entry(1, 1, 'Đường về');
      expect(_places(_item('Sample Show'), episode).episodeIsWhole, isTrue);
    });

    test('a letter of another script, or a number, may not', () {
      for (final title in [
        '見本 2',
        'नमूना 2',
        'Образец 2',
        'Δείγμα 2',
        'عينة 2',
        'Naruto ナルト',
        'Alien³',
        '8½',
        'Rocky Ⅱ',
        // Full-width letters and digits are no accented ones.
        'ＳＡＭＰＬＥ 2',
        'Sample ２',
      ]) {
        expect(titleOf(title), isFalse, reason: title);
      }
    });

    test('a name of which nothing is left is not whole', () {
      for (final title in ['', '  ', '!!!', 'É', '見本']) {
        expect(titleOf(title), isFalse, reason: '"$title"');
      }
    });

    test("an episode's name counts for an episode, and never for a film", () {
      final show = _item('Sample Show');
      expect(_places(show, _entry(1, 1, 'Pilot')).episodeIsWhole, isTrue);
      expect(_places(show, _entry(1, 1, '第1話')).episodeIsWhole, isFalse);
      expect(_places(show, _entry(1, 1, '')).episodeIsWhole, isFalse);
      expect(_places(show, _entry(1, 1, '第1話')).titleIsWhole, isTrue);

      final entry = _entry(1, 1, '見本');
      final film = _film('Sample Film', episodes: [entry]);
      expect(_places(film, entry).episodeIsWhole, isTrue);
      expect(_places(film).episodeIsWhole, isTrue);
    });
  });

  group('whether another entry has the same place', () {
    test('a dub and a sub do, and the next episode does not', () {
      final dub = _entry(1, 1, 'Episode 1', dub: DubStatus.dubbed);
      final sub = _entry(1, 1, 'Episode 1', dub: DubStatus.subbed);
      final next = _entry(1, 2, 'Episode 2', dub: DubStatus.subbed);
      final show = _item('Sample Anime', episodes: [dub, sub, next]);
      expect(_paths(_places(show, dub)), _paths(_places(show, sub)));
      expect(_places(show, dub).isShared, isTrue);
      expect(_places(show, sub).isShared, isTrue);
      expect(_places(show, next).isShared, isFalse);
    });

    test('two entries of one number do when their names come out the same', () {
      final hindi = _entry(1, 1, 'Episode 1 हिंदी');
      final tamil = _entry(1, 1, 'Episode 1 தமிழ்');
      final english = _entry(1, 1, 'Episode 1 English');
      final show = _item('Sample Show', episodes: [hindi, tamil, english]);
      expect(_places(show, hindi).isShared, isTrue);
      expect(_places(show, english).isShared, isFalse);

      final twice = _item(
        'Sample Show',
        episodes: [_entry(1, 1, 'Pilot'), _entry(1, 1, 'Pilot')],
      );
      expect(_places(twice, twice.episodes!.first).isShared, isTrue);
    });

    test('two names that differ in the case of their letters alone do, as they '
        'are one file on most systems', () {
      final low = _entry(1, 1, 'Part one');
      final high = _entry(1, 1, 'Part One');
      final show = _item('Sample Show', episodes: [low, high]);
      expect(_places(show, low).isShared, isTrue);
      expect(_places(show, high).isShared, isTrue);
    });

    test('an entry the list no longer has shares with the one that took its '
        'place, and not with itself', () {
      final show = _item(
        'Sample Anime',
        episodes: [_entry(1, 1, 'Episode 1', dub: DubStatus.subbed)],
      );
      final dub = _entry(1, 1, 'Episode 1', dub: DubStatus.dubbed);
      expect(_places(show, dub).isShared, isTrue);
      // The same entry, made anew at another address.
      final again = Episode(
        name: 'Episode 1',
        url: 'https://series.example/moved',
        season: 1,
        episode: 1,
        dubStatus: DubStatus.subbed,
      );
      expect(_places(show, again).isShared, isFalse);
    });

    test('one whose number is only its place in the list may: before the list '
        'grew above it, another one had that number', () {
      final monday = _entry(1, 1, 'Full match', numberIsPlace: true);
      final sunday = _entry(1, 2, 'Full match', numberIsPlace: true);
      final show = _item('Sample League', episodes: [monday, sunday]);
      expect(_places(show, monday).isShared, isTrue);
      expect(_places(show, sunday).isShared, isTrue);
      // The importer still gets the places of what v2 saved.
      expect(
        _paths(_places(show, monday)).first,
        '/d/Skystream/Sample League/S1-E1 Full match.mp4',
      );
      // No number at all never moves: v2 always wrote it as 0.
      final extra = _entry(1, 0, 'Extra');
      final other = _item('Sample Show', episodes: [extra]);
      expect(_places(other, extra).isShared, isFalse);
    });

    test('every entry of a title typed as a film does', () {
      final parts = [_entry(1, 1, 'Part 1'), _entry(1, 2, 'Part 2')];
      final title = _film('Sample Film', episodes: parts);
      expect(
        _paths(_places(title, parts.first)),
        _paths(_places(title, parts.last)),
      );
      expect(_places(title, parts.first).isShared, isTrue);
      expect(
        _places(
          _film('Sample Film', episodes: [parts.first]),
          parts.first,
        ).isShared,
        isFalse,
      );
      expect(_places(_film('Sample Film')).isShared, isFalse);
    });
  });
}
