// What a new download is called and where it goes (plan 5B, R14, task 5B-1).
import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        DubStatus,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        downloadKeyOf;
import 'package:sky_data/sky_data.dart' show DownloadFile, DownloadRow;
import 'package:skystream/common/downloads/download_places.dart';

MultimediaItem _film(String title, {int? year, String? url}) => MultimediaItem(
  title: title,
  url: url ?? 'https://films.example/$title',
  posterUrl: '',
  year: year,
);

MultimediaItem _show(String title, List<Episode> episodes, {int? year}) =>
    MultimediaItem(
      title: title,
      url: 'https://films.example/$title',
      posterUrl: '',
      year: year,
      contentType: MultimediaContentType.series,
      episodes: episodes,
    );

Episode _episode(
  int season,
  int number, {
  String name = '',
  DubStatus dub = DubStatus.none,
}) => Episode(
  name: name,
  url: 'https://films.example/$season/$number/${dub.name}',
  posterUrl: '',
  season: season,
  episode: number,
  dubStatus: dub,
);

/// The place in `/films` of the film [title], or of [episode] of [item], beside
/// [taken] and with [there] on the disk.
String? _placeOf({
  String title = 'Glass Harbor',
  int? year,
  MultimediaItem? item,
  Episode? episode,
  List<TakenPlace> taken = const [],
  Set<String> there = const {},
}) => downloadPlaceFor(
  DownloadName.of(item ?? _film(title, year: year), episode, isShort: false),
  folder: '/films',
  taken: taken,
  isFree: (path) => !there.contains(path.toLowerCase()),
  context: p.posix,
);

/// Whether a FAT card, and Windows, take [name] for a file.
bool _isFineOnFat(String name) =>
    name.isNotEmpty &&
    name.length <= 255 &&
    !RegExp(r'[\x00-\x1F\x7F\\/:*?"<>|]').hasMatch(name) &&
    !name.startsWith(' ') &&
    !name.endsWith(' ') &&
    !name.startsWith('.') &&
    !name.endsWith('.') &&
    !RegExp(
      r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\..*)?$',
      caseSensitive: false,
    ).hasMatch(name);

/// Names in pairs, and each pair is one file on a disk of an iPhone, of a Mac or
/// of an Android device.
const _sameNames = [
  ('Caf\u00E9', 'CAFE\u0301'),
  ('\u095Bमीन', 'ज\u093Cमीन'),
  ('\u30ACラス', 'カ\u3099ラス'),
  ('ΟΔΟΣ', 'οδος'),
  ('οδοσ', 'οδος'),
  ('Straße', 'STRASSE'),
  ('می\u200Cخواهم', 'میخواهم'),
  ('ДОМ', 'дом'),
];

void main() {
  group('a name', () {
    for (final (title, name) in [
      ('काँच का बंदरगाह 2', 'काँच का बंदरगाह 2'),
      ('ガラスの港', 'ガラスの港'),
      ('ميناء الزجاج', 'ميناء الزجاج'),
      ('می‌خواهم', 'می‌خواهم'),
      ('Harbor 🏴‍☠️ 👩‍👩‍👧', 'Harbor 🏴‍☠️ 👩‍👩‍👧'),
      ('Harbor: The Return', 'Harbor The Return'),
      ('Now / Then', 'Now Then'),
      ('What?', 'What'),
      ('  Two\n lines\t', 'Two lines'),
      ('...and Then', 'and Then'),
      ('Mr. Harbor Jr.', 'Mr. Harbor Jr'),
      ('../..', 'Video'),
      ('???', 'Video'),
      ('', 'Video'),
      ('CON', 'CON_'),
      ('Aux.', 'Aux_'),
      ('nul.the film', 'nul_.the film'),
      ('Com1', 'Com1_'),
      ('Conan', 'Conan'),
      ('Harbor \u202Egpj.exe', 'Harbor gpj.exe'),
      ('Half \uD83C', 'Half'),
      ('Cafe\u0301', 'Caf\u00E9'),
      ('\u095Bमीन', 'ज\u093Cमीन'),
      ('カ\u3099ラス', '\u30ACラス'),
    ]) {
      test('"${title.replaceAll(RegExp(r'[\n\t\uD83C\u202E]'), '¤')}" is '
          '"$name"', () {
        expect(DownloadName.safe(title), name);
        expect(DownloadName.safe(title, isShort: true), name);
      });
    }

    test('is cut to 200 bytes, or 80 characters on Windows, between two '
        'characters', () {
      for (final character in [
        'a',
        'é',
        'क\u093Cि',
        'ガ',
        '👩‍👩‍👧',
        'x\u0301',
      ]) {
        final long = character * 300;
        for (final isShort in [false, true]) {
          final name = DownloadName.safe(long, isShort: isShort);
          final size = isShort ? name.length : utf8.encode(name).length;
          expect(size, lessThanOrEqualTo(isShort ? 80 : 200));
          expect(name.length % character.length, 0, reason: character);
          expect(size, greaterThan(isShort ? 60 : 170));
        }
      }
    });

    test('that is cut at a space or a dot has none at its end', () {
      expect(DownloadName.safe('${'a' * 199} bcd'), 'a' * 199);
      expect(DownloadName.safe('${'a' * 199}...bcd'), 'a' * 199);
    });

    test('stays whole behind what tells it apart', () {
      final name = DownloadName.of(
        _film('a' * 300, year: 2024),
        null,
        isShort: false,
      );
      final folders = name.folders.take(3).toList();
      expect(folders.map((name) => utf8.encode(name).length), [200, 200, 200]);
      expect(folders[1], endsWith('a (2024)'));
      expect(folders[2], endsWith('a (2)'));
    });

    test('is one that a FAT card takes, whatever the title', () {
      final titles = [
        for (var code = 0; code < 0x300; code++)
          'x${String.fromCharCode(code)}y',
        for (var code = 0; code < 0x100; code++) String.fromCharCode(code),
        'LPT9.txt', 'con .x', '. . .', ' .con', 'a' * 500, '🏴‍☠️' * 100, //
      ];
      for (final title in titles) {
        final name = DownloadName.of(_film(title, year: 2024), null);
        for (final it in [...name.folders.take(3), ...name.files.take(3)]) {
          expect(_isFineOnFat(it), isTrue, reason: 'of ${title.codeUnits}');
        }
      }
    });
  });

  group('the place', () {
    test('of a film', () {
      expect(_placeOf(), '/films/Skystream/Glass Harbor/Glass Harbor');
    });

    test("of a film whose source lists it as its one entry is the film's", () {
      final entry = _episode(1, 1, name: 'Full film');
      final film = MultimediaItem(
        title: 'Glass Harbor',
        url: 'https://films.example/1',
        posterUrl: '',
        episodes: [entry],
      );
      expect(
        _placeOf(item: film, episode: entry),
        '/films/Skystream/Glass Harbor/Glass Harbor',
      );
    });

    test('of an episode says its number and its name', () {
      final first = _episode(1, 2, name: 'Low / Tide?');
      expect(
        _placeOf(item: _show('Harbor', [first]), episode: first),
        '/films/Skystream/Harbor/S1-E2 Low Tide',
      );
      final nameless = _episode(1, 3);
      expect(
        _placeOf(item: _show('Harbor', [nameless]), episode: nameless),
        '/films/Skystream/Harbor/S1-E3',
      );
    });

    test('has a folder for the season when there is more than one', () {
      final special = _episode(0, 1, name: 'Special');
      final second = _episode(2, 1, name: 'Again');
      final show = _show('Harbor', [special, _episode(1, 1), second]);
      expect(
        _placeOf(item: show, episode: second),
        '/films/Skystream/Harbor/Season 2/S2-E1 Again',
      );
      expect(
        _placeOf(item: show, episode: special),
        '/films/Skystream/Harbor/Season 0/S0-E1 Special',
      );
    });

    test('of an entry without a number is its name alone', () {
      final extra = _episode(0, 0, name: 'Trailer');
      final nothing = _episode(0, 0);
      final show = _show('Harbor', [extra, nothing]);
      expect(
        _placeOf(item: show, episode: extra),
        '/films/Skystream/Harbor/Trailer',
      );
      expect(
        _placeOf(item: show, episode: nothing),
        '/films/Skystream/Harbor/S0-E0',
      );
    });

    test('says dub and sub only when there are both', () {
      final dub = _episode(1, 1, name: 'Tide', dub: DubStatus.dubbed);
      final sub = _episode(1, 1, name: 'Tide', dub: DubStatus.subbed);
      const folder = '/films/Skystream/Harbor';
      final both = _show('Harbor', [dub, sub]);
      expect(_placeOf(item: both, episode: dub), '$folder/S1-E1 Tide Dub');
      expect(_placeOf(item: both, episode: sub), '$folder/S1-E1 Tide Sub');
      expect(
        _placeOf(item: _show('Harbor', [dub]), episode: dub),
        '$folder/S1-E1 Tide',
      );
    });
  });

  group("the title's folder", () {
    const other = (path: '/films/Skystream/Glass Harbor/a.mp4', isOwn: false);

    test('of another title with the name gets the year, else a number', () {
      expect(
        _placeOf(year: 2024, taken: [other]),
        '/films/Skystream/Glass Harbor (2024)/Glass Harbor',
      );
      expect(
        _placeOf(taken: [other]),
        '/films/Skystream/Glass Harbor (2)/Glass Harbor',
      );
      expect(
        _placeOf(
          year: 2024,
          taken: [
            other,
            (path: '/films/Skystream/glass harbor (2024)/a.mp4', isOwn: false),
            (path: '/films/Skystream/Glass Harbor (2)/a.mp4', isOwn: false),
          ],
        ),
        '/films/Skystream/Glass Harbor (3)/Glass Harbor',
        reason: 'whatever the case of its letters',
      );
    });

    test('isn\'t given the year twice', () {
      expect(
        _placeOf(
          title: 'Harbor (2024)',
          year: 2024,
          taken: [(path: '/films/Skystream/Harbor (2024)/a.mp4', isOwn: false)],
        ),
        '/films/Skystream/Harbor (2024) (2)/Harbor (2024)',
      );
    });

    test('is the one its downloads are in, v2\'s too', () {
      // v2 kept only what is ASCII of "काँच 2".
      expect(
        _placeOf(
          title: 'काँच 2',
          taken: [(path: '/films/Skystream/2/2.mp4', isOwn: true)],
        ),
        '/films/Skystream/2/काँच 2',
      );
    });

    test('isn\'t one that another title has too', () {
      expect(
        _placeOf(
          title: 'काँच 2',
          taken: [
            (path: '/films/Skystream/2/S1-E1 .mp4', isOwn: true),
            (path: '/films/Skystream/2/S1-E2 .mp4', isOwn: false),
          ],
        ),
        '/films/Skystream/काँच 2/काँच 2',
      );
    });

    test('isn\'t Skystream itself, where v2 put titles without a name', () {
      expect(
        _placeOf(
          title: 'काँच',
          taken: [(path: '/films/Skystream/S1-E1 .mp4', isOwn: true)],
        ),
        '/films/Skystream/काँच/काँच',
      );
    });

    test('in another place than the one chosen now doesn\'t count', () {
      expect(
        _placeOf(
          taken: [
            (path: '/card/Skystream/Old Name/a.mp4', isOwn: true),
            (path: '/card/Skystream/Glass Harbor/a.mp4', isOwn: false),
          ],
        ),
        '/films/Skystream/Glass Harbor/Glass Harbor',
      );
    });

    test('that is there without a download is used', () {
      expect(
        _placeOf(there: {'/films/skystream/glass harbor/old.mp4'}),
        '/films/Skystream/Glass Harbor/Glass Harbor',
      );
    });
  });

  group('a file', () {
    const folder = '/films/Skystream/Glass Harbor';

    test('has a name that no download has, whatever its ending and its '
        'letters', () {
      for (final path in [
        '$folder/Glass Harbor.mp4',
        '$folder/glass harbor.MKV',
        '$folder/Glass Harbor',
        '$folder/Glass Harbor.rm',
        '$folder/Glass Harbor.OGM',
      ]) {
        expect(
          _placeOf(taken: [(path: path, isOwn: true)]),
          '$folder/Glass Harbor (2)',
          reason: path,
        );
      }
    });

    test('has a name that no download has in another way of writing it', () {
      for (final (one, other) in _sameNames) {
        expect(
          _placeOf(
            title: other,
            taken: [(path: '/films/Skystream/$one/$one', isOwn: true)],
          ),
          endsWith(' (2)'),
          reason: '${one.runes} ${other.runes}',
        );
      }
    });

    test('isn\'t kept from its name by a longer one', () {
      expect(
        _placeOf(
          title: 'Mr',
          taken: [
            (path: '/films/Skystream/Mr/Mr. Harbor.mp4', isOwn: true),
            (path: '/films/Skystream/Mr/Mr 2.mp4', isOwn: true),
          ],
        ),
        '/films/Skystream/Mr/Mr',
      );
    });

    test('leaves alone what is there already, also with another ending', () {
      expect(
        _placeOf(
          there: {
            '$folder/glass harbor.webm'.toLowerCase(),
            '$folder/glass harbor (2).ts'.toLowerCase(),
          },
        ),
        '$folder/Glass Harbor (3)',
      );
    });

    test('has a place beside a hundred of its name', () {
      expect(
        _placeOf(
          taken: [
            (path: '$folder/Glass Harbor.mp4', isOwn: true),
            for (var i = 2; i < 100; i++)
              (path: '$folder/Glass Harbor ($i).mp4', isOwn: true),
          ],
        ),
        '$folder/Glass Harbor (100)',
      );
    });

    test('has no place where nothing may be looked at', () {
      var asked = 0;
      expect(
        downloadPlaceFor(
          DownloadName.of(_film('Harbor'), null),
          folder: '/films',
          taken: const [],
          isFree: (_) {
            asked++;
            return false;
          },
        ),
        isNull,
      );
      expect(asked, lessThan(100));
    });
  });

  group('on a real disk', () {
    late Directory films;
    setUp(() {
      films = Directory.systemTemp.createTempSync('download_places_');
      addTearDown(() => films.deleteSync(recursive: true));
    });

    test('a path is free when nothing is there, and only then', () {
      final path = p.join(films.path, 'a.mp4');
      expect(isPathFree(path), isTrue);
      expect(isPathFree(p.join(films.path, 'no folder', 'a.mp4')), isTrue);
      File(path).createSync();
      expect(isPathFree(path), isFalse);
      expect(isPathFree(films.path), isFalse, reason: 'a folder');
      expect(
        isPathFree(p.join(path, 'b.mp4')),
        isFalse,
        reason: 'below a file',
      );
    });

    test('a path that may not be looked at is taken', () {
      final locked = Directory(p.join(films.path, 'locked'))..createSync();
      Process.runSync('chmod', ['000', locked.path]);
      addTearDown(() => Process.runSync('chmod', ['700', locked.path]));
      expect(isPathFree(p.join(locked.path, 'a.mp4')), isFalse);
    }, testOn: 'mac-os || linux');

    /// Starts a download of [title] and gives its place.
    Future<String?> start(
      DownloadPlaces places,
      List<DownloadRow> rows,
      String title, {
      String? url,
      Future<void>? writing,
    }) {
      final film = _film(title, url: url);
      final key = downloadKeyOf(film);
      return places.choose(
        item: film,
        key: key,
        folder: films.path,
        rows: () async => [...rows],
        pathOf: (file) => file.fullPath(),
        use: (place) async {
          await writing;
          if (place != null) {
            rows.add(
              DownloadRow(
                taskId: '${rows.length}',
                key: key,
                titleUrl: film.url,
                title: title,
                posterUrl: '',
                contentType: MultimediaContentType.movie,
                phase: DownloadPhase.queued,
                file: DownloadFile(place),
                createdAtMs: rows.length,
              ),
            );
          }
          return place;
        },
      );
    }

    test('two that begin at once get two names, and a third title a folder of '
        'its own', () async {
      final places = DownloadPlaces();
      final rows = <DownloadRow>[];
      final writing = Completer<void>();
      final first = start(places, rows, 'Harbor', writing: writing.future);
      final second = start(places, rows, 'Harbor');
      final third = start(places, rows, 'harbor', url: 'https://other.example');
      await pumpEventQueue();
      writing.complete();
      final top = p.join(films.path, kDownloadsFolder);
      expect(await first, p.join(top, 'Harbor', 'Harbor'));
      expect(await second, p.join(top, 'Harbor', 'Harbor (2)'));
      expect(await third, p.join(top, 'harbor (2)', 'harbor'));
    });

    test('two titles in the same letters, written in two ways, have two '
        'folders', () async {
      for (final (one, other) in _sameNames) {
        final places = DownloadPlaces();
        final rows = <DownloadRow>[];
        final first = await start(places, rows, one, url: 'https://a.example');
        final second = await start(
          places,
          rows,
          other,
          url: 'https://b.example',
        );
        // The first one's film comes once the second has begun.
        File('$first.mp4')
          ..createSync(recursive: true)
          ..writeAsStringSync('of the first');
        expect(File('$second.mp4').existsSync(), isFalse, reason: one);
        expect(p.basename(p.dirname(second!)), endsWith(' (2)'), reason: one);
      }
    });

    test('one that fails holds up nobody', () async {
      final places = DownloadPlaces();
      final film = _film('Harbor');
      final failing = places.choose<void>(
        item: film,
        key: downloadKeyOf(film),
        folder: films.path,
        rows: () async => throw StateError('made up'),
        pathOf: (file) => file.path,
        use: (_) async {},
      );
      await expectLater(failing, throwsStateError);
      expect(await start(places, [], 'Harbor'), isNotNull);
    });

    test(
      'a drive that says nothing gives no place, and holds up nobody',
      () async {
        final hangs = DownloadPlaces(
          limit: const Duration(milliseconds: 50),
          runInWorker: <R>(_) => Completer<R>().future,
        );
        expect(await start(hangs, [], 'Harbor'), isNull);
        expect(await start(hangs, [], 'Other'), isNull);
      },
    );
  });
}
