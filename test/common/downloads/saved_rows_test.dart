// Plan 5A (Task 5A-3; 5A-R4, and §3 "A row without a phase"): the look at the
// files of a list, and what it keeps, over real files and a real database.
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
import 'package:sky_data/sky_data.dart'
    show
        DownloadFile,
        DownloadLink,
        DownloadRecord,
        DownloadRecordStore,
        DownloadRow,
        DownloadSideFile;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/saved_rows.dart';

import 'support/saved_device.dart';

const _there = TypeMatcher<FileThere>();
const _gone = FileGone();
const _outOfReach = FileOutOfReach();

const _filmPath = 'Skystream/Sample Film/Sample Film.mp4';

MultimediaItem _film({
  String title = 'Sample Film',
  String url = 'https://films.example/film/42',
  String? source,
  int? tmdbId,
}) => MultimediaItem(
  title: title,
  url: url,
  posterUrl: 'https://img.example/film.jpg',
  source: source,
  tmdbId: tmdbId,
);

final MultimediaItem _show = MultimediaItem(
  title: 'Sample Show: Reborn',
  url: 'https://series.example/show/7',
  posterUrl: 'https://img.example/show.jpg',
  contentType: MultimediaContentType.series,
  episodes: [
    for (final (season, number) in [(1, 1), (1, 2), (2, 1)])
      Episode(
        name: 'Part $season.$number',
        url: 'https://series.example/show/7/$season/$number',
        season: season,
        episode: number,
        dubStatus: DubStatus.subbed,
      ),
  ],
);

/// Counts the sizes it is given to keep.
class _Store extends DownloadRecordStore {
  _Store(super.db);

  final sized = <List<String>>[];

  @override
  Future<void> setSizes(Map<String, int> bytes) {
    sized.add([...bytes.keys]);
    return super.setSizes(bytes);
  }
}

void main() {
  late SavedDevice device;
  late _Store store;
  late SavedRows saved;

  setUp(() {
    device = SavedDevice();
    store = _Store(device.db);
    saved = SavedRows(
      store: store,
      files: device.files,
      arrivals: device.arrivals.look,
    );
  });

  Future<List<DownloadRow>> rows() => store.watchList().first;

  /// Looks at the files of the whole list, as Library does.
  Future<Map<String, FileLook>> look() async => saved.look(await rows());

  Future<void> save(
    String taskId, {
    MultimediaItem? item,
    Episode? episode,
    int at = 1000,
    DownloadPhase? phase = DownloadPhase.done,
    DownloadFile? file,
    int? bytes,
  }) => store.save(
    DownloadRecord.of(
      taskId: taskId,
      item: item ?? _film(),
      episode: episode,
      createdAtMs: at,
      phase: phase,
      file: file,
      totalBytes: bytes,
      receivedBytes: bytes,
    ),
  );

  /// Saves a row as one from before schema 4 is.
  Future<void> saveOld(
    String taskId, {
    MultimediaItem? item,
    Episode? episode,
    int at = 1000,
  }) async {
    await save(taskId, item: item, episode: episode, at: at, phase: null);
    await device.age(taskId);
  }

  group('a finished one', () {
    test('is there, gone or out of reach', () async {
      final file = device.put(_filmPath, bytes: 1234);
      await save('there', file: file);
      await save('gone', file: device.at('Skystream/Other/Other.mp4'));
      await save('card', file: device.at(_filmPath, folder: device.card));
      // Another film was written over its own, so it has no file any more.
      await save('lost');

      expect(await look(), {
        'there': _there.having((it) => it.bytes, 'bytes', 1234),
        'gone': _gone,
        'card': _outOfReach,
        'lost': _gone,
      });
      expect(device.files.looked, hasLength(1), reason: 'one look for all');
    });

    test('gets the size its file has, once', () async {
      await save('a', file: device.put(_filmPath, bytes: 1234), bytes: 99);
      await save('b', file: device.put('Skystream/B/B.mp4'), bytes: 3);
      await save('c', file: device.put('Skystream/C/C.mp4', bytes: 7));
      final half = device.put('Skystream/D/D.mp4', bytes: 5);
      await save('d', file: half, bytes: 5);
      await store.setSize('d', totalBytes: 5, receivedBytes: null);
      await save('e', file: device.put('Skystream/E/E.mp4', bytes: 6));
      await store.setSize('e', totalBytes: null, receivedBytes: 6);

      await look();
      expect(
        {
          for (final row in await rows())
            row.taskId: (row.totalBytes, row.receivedBytes),
        },
        {'a': (1234, 1234), 'b': (3, 3), 'c': (7, 7), 'd': (5, 5), 'e': (6, 6)},
      );
      await look();
      expect(
        store.sized.single,
        unorderedEquals(['a', 'c', 'd', 'e']),
        reason: 'one write for all, so the list is read once',
      );
    });

    test('keeps the size it had while its card is out, and when its file has '
        'gone', () async {
      await save(
        'card',
        file: device.at(_filmPath, folder: device.card),
        bytes: 1234,
      );
      await save('gone', file: device.at(_filmPath), bytes: 5678);

      expect(await look(), {'card': _outOfReach, 'gone': _gone});
      expect(
        {for (final row in await rows()) row.taskId: row.totalBytes},
        {'card': 1234, 'gone': 5678},
      );
    });
  });

  test('one that is not finished has no answer, and nobody looks for its '
      'file', () async {
    final file = device.put(_filmPath);
    for (final phase in DownloadPhase.values) {
      if (phase == DownloadPhase.done) continue;
      await save(phase.name, phase: phase, file: file, bytes: 9);
    }
    final before = await rows();

    expect(await look(), isEmpty);
    expect(await rows(), before);
    expect(device.files.looked, isEmpty);
    expect(device.arrivals.foldersAsked, 0, reason: "none of them is v2's");
  });

  group("one of v2's that was not finished", () {
    final started = DateTime(2026, 12, 1);

    /// Saves one as the import does, on its way to [file].
    Future<void> saveOfV2(
      String taskId, {
      DownloadPhase phase = DownloadPhase.queued,
      DownloadFile? file,
      DateTime? at,
    }) {
      final place = file ?? device.at(_filmPath);
      return store.save(
        DownloadRecord.of(
          taskId: taskId,
          item: _film(url: 'https://films.example/$taskId'),
          createdAtMs: 1000,
          phase: phase,
          file: place,
          link: DownloadLink({
            'v2': {
              'task': {
                'taskId': taskId,
                'url': 'https://films.example/$taskId.mp4',
                'filename': p.basename(place.path),
                'directory': p.dirname(place.path).substring(1),
                'baseDirectory': 4,
                'creationTime': (at ?? started).millisecondsSinceEpoch,
              },
            },
          }),
        ),
      );
    }

    Future<(DownloadPhase?, int?)> stateOf(String taskId) async {
      final record = await store.record(taskId);
      return (record?.phase, record?.totalBytes);
    }

    test('is done once its film is there', () async {
      await saveOfV2('a');
      expect(await look(), isEmpty);
      expect(await stateOf('a'), (DownloadPhase.queued, null));

      final arrived = DateTime(2026, 12, 2);
      final file = device.put(_filmPath, bytes: 1234, time: arrived);
      expect(await look(), {
        'a': FileThere(
          path: file.path,
          bytes: 1234,
          changedAtMs: arrived.millisecondsSinceEpoch,
        ),
      });
      final record = (await store.record('a'))!;
      expect(await stateOf('a'), (DownloadPhase.done, 1234));
      expect(record.finishedAtMs, arrived.millisecondsSinceEpoch);
      expect(record.link, isNull);
      expect(await look(), {'a': _there}, reason: 'as any finished one');
    });

    test('is one of many: what the downloader left is read once', () async {
      final files = [
        for (var i = 0; i < 40; i++) device.at('Skystream/F$i/F$i.mp4'),
      ];
      for (final (i, file) in files.indexed) {
        await saveOfV2('$i', file: file);
      }
      device
        ..put('Skystream/F3/F3.mp4')
        ..put('Skystream/F7/F7.mp4');
      expect((await look()).keys, unorderedEquals(['3', '7']));
      expect((device.arrivals.foldersAsked, device.arrivals.runs), (1, 1));
    });

    test('does not take the file of another film that is done, unless it was '
        'written over that one', () async {
      final time = DateTime(2026, 12, 2);
      final file = device.put(_filmPath, bytes: 7, time: time);
      await store.save(
        DownloadRecord.of(
          taskId: 'done',
          item: _film(),
          createdAtMs: 1000,
          phase: DownloadPhase.done,
          file: file,
          totalBytes: 7,
          receivedBytes: 7,
          finishedAtMs: time.millisecondsSinceEpoch,
        ),
      );
      await saveOfV2('a', file: file);
      device.sayFinished(['a']);
      expect(await look(), {'done': _there});
      expect(await stateOf('a'), (DownloadPhase.queued, null));

      device.put(_filmPath, bytes: 9, time: DateTime(2026, 12, 3));
      final both = {'done': _gone, 'a': _there};
      expect(await look(), both);
      expect(await stateOf('a'), (DownloadPhase.done, 9));
      expect(await stateOf('done'), (DownloadPhase.done, 7));
      expect((await store.record('done'))!.file, isNull);
      expect(await look(), both, reason: 'and so it stays');
    });

    test('that is removed during the look stays removed, and one that is '
        'started again goes on', () async {
      for (final id in ['removed', 'going', 'again']) {
        await saveOfV2(id, file: device.put('Skystream/$id/$id.mp4'));
      }
      device.arrivals.meanwhile = () async {
        await store.remove('removed');
        await store.markRemoving(['going']);
        await store.setLink(
          'again',
          DownloadLink(const {'url': 'https://films.example/again.mp4'}),
        );
      };
      await look();
      expect([for (final row in await rows()) row.taskId], ['again']);
      expect((await store.removing()).single.phase, DownloadPhase.queued);
      expect(await stateOf('again'), (DownloadPhase.queued, null));
    });

    test('is found by two looks at once, which share one', () async {
      await saveOfV2('a', file: device.put(_filmPath, bytes: 9));
      final list = await rows();
      final both = await [saved.look(list), saved.look(list)].wait;
      expect(both, [
        {'a': _there},
        {'a': _there},
      ]);
      expect(device.arrivals.runs, 1);
      expect(await stateOf('a'), (DownloadPhase.done, 9));
    });

    test('is asked for by nobody once none is left', () async {
      await saveOfV2('a', file: device.put(_filmPath));
      await look();
      await save('ours', phase: DownloadPhase.queued);
      await look();
      expect((device.arrivals.foldersAsked, device.arrivals.runs), (1, 1));
    });
  });

  group('one from before schema 4', () {
    test('becomes a finished one where v2 put its file', () async {
      final film = _film(title: 'Sample Film: Part 2');
      final time = DateTime(2024, 3, 9, 20, 15);
      final file = device.put(
        'Skystream/Sample Film Part 2/Sample Film Part 2.mkv',
        bytes: 1234,
        time: time,
      );
      await saveOld('t', item: film, at: 1000);
      expect((await rows()).single.key, isNull);

      expect(await look(), {'t': _there});
      final row = (await rows()).single;
      expect(row.key, downloadKeyOf(film));
      expect(row.phase, DownloadPhase.done);
      expect(row.file, file);
      expect((row.totalBytes, row.receivedBytes), (1234, 1234));
      expect(row.createdAtMs, 1000);
      expect(row.finishedAtMs, time.millisecondsSinceEpoch);
      expect(await store.rowsOf(film.url), [row], reason: 'found by its id');
    });

    test('does so with an episode, in the folder of its season', () async {
      final file = device.put(
        'Skystream/Sample Show Reborn/Season 2/S2-E1 Part 21.mp4',
      );
      final entry = _show.episodes!.last;
      await saveOld('t', item: _show, episode: entry);

      expect(await look(), {'t': _there});
      final row = (await rows()).single;
      expect(row.key, downloadKeyOf(_show, entry));
      expect(row.file, file);
      expect(row.episode?.name, 'Part 2.1');
    });

    test('without its file is a finished one all the same, where v2 would '
        'have put it', () async {
      await saveOld('t', at: 1000);

      expect(await look(), {'t': _gone});
      final row = (await rows()).single;
      expect(row.phase, DownloadPhase.done);
      expect(row.file, device.at(_filmPath));
      expect(row.finishedAtMs, 1000, reason: 'when it was added');
      expect(row.totalBytes, isNull);
      expect(await look(), {'t': _gone}, reason: 'as every other from now on');
    });

    test('is found under the name v2 had for it, before `&amp;` became an '
        '`&`', () async {
      final file = device.put('Skystream/Sample amp Film/Sample amp Film.mp4');
      await saveOld('t', item: _film(title: 'Sample & Film'));
      expect(await look(), {'t': _there});
      expect((await rows()).single.file, file);
    });

    test('is looked for in the folder chosen today before the usual one, and '
        'in each that another row names', () async {
      device
        ..insert()
        ..chosen = device.card;
      device.put(_filmPath);
      final onCard = device.put(_filmPath, folder: device.card);
      await saveOld('film');
      final earlier = '${device.root.path}/earlier';
      final there = device.put(
        'Skystream/Third Film/Third Film.mp4',
        folder: earlier,
      );
      await saveOld(
        'third',
        item: _film(title: 'Third Film', url: 'x:3'),
      );
      await save(
        'other',
        item: _film(title: 'Other', url: 'x:2'),
        phase: DownloadPhase.paused,
        file: device.at('Skystream/Other/Other.mp4', folder: earlier),
      );

      expect(await look(), {'film': _there, 'third': _there});
      expect({
        for (final row in await rows()) row.taskId: row.file,
      }, containsPair('film', onCard));
      expect({
        for (final row in await rows()) row.taskId: row.file,
      }, containsPair('third', there));
    });

    test('waits for its card: nothing is kept, and the next look finds '
        'it', () async {
      device.chosen = device.card;
      await saveOld('t');
      final before = await rows();

      expect(await look(), {'t': _outOfReach});
      expect(await rows(), before);

      device.insert();
      final file = device.put(_filmPath, folder: device.card);
      expect(await look(), {'t': _there});
      expect((await rows()).single.file, file);
    });

    test('does not wait for a card that has nothing to do with it', () async {
      final file = device.put(_filmPath);
      device.chosen = device.card;
      await saveOld('t');
      expect(await look(), {'t': _there});
      expect((await rows()).single.file, file);
    });

    test('of a TMDB page says so from then on, and no other does', () async {
      final titles = {
        'tmdb': _film(url: '', tmdbId: 42),
        'anilist': _film(url: '', tmdbId: 43, source: 'anilist'),
        'site': _film(tmdbId: 42),
        'addon': _film(url: 'tmdb:movie:44', source: 'addon'),
        'bare': _film(url: '', title: 'Bare'),
      };
      for (final MapEntry(:key, :value) in titles.entries) {
        await saveOld(key, item: value);
      }

      await look();
      expect(
        {
          for (final row in await rows())
            row.taskId: (row.key?.title, row.source),
        },
        {
          'tmdb': ('tmdb:movie:42', 'tmdb'),
          'anilist': ('Sample Film', 'anilist'),
          'site': ('https://films.example/film/42', null),
          'addon': ('tmdb:movie:44', 'addon'),
          'bare': ('Bare', null),
        },
      );
    });

    test('keeps the subtitles that a row had', () async {
      final subtitle = DownloadSideFile(
        file: device.put('Skystream/Sample Film/Sample Film.srt'),
        label: 'English',
      );
      await store.save(
        DownloadRecord.of(
          taskId: 't',
          item: _film(),
          createdAtMs: 1,
          sideFiles: [subtitle],
        ),
      );
      device.put(_filmPath);
      await look();
      expect((await store.record('t'))?.sideFiles, [subtitle]);
    });

    test('that is removed during the look stays removed', () async {
      device.put(_filmPath);
      await saveOld('t');
      device.files.meanwhile = () => store.remove('t');
      await look();
      expect(await rows(), isEmpty);
    });

    test('that something else happens to during the look keeps that', () async {
      device.put(_filmPath);
      await saveOld('t');
      device.files.meanwhile = () => store.setState('t', DownloadPhase.queued);
      await look();
      expect((await rows()).single.phase, DownloadPhase.queued);
    });

    test('is found by two looks at once', () async {
      device.put(_filmPath);
      await saveOld('t');
      final list = await rows();
      expect(
        await Future.wait([saved.look(list), saved.look(list)]),
        everyElement({'t': _there}),
      );
      expect((await rows()).single.phase, DownloadPhase.done);
    });
  });

  test('a disk that is too full to keep anything still gives the answer, and '
      'the next look keeps it', () async {
    await save('sized', file: device.put('Skystream/B/B.mp4'));
    await saveOld('old', item: _film(title: 'Sample Film'));
    device.put(_filmPath);
    final before = await rows();
    for (final change in ['INSERT', 'UPDATE']) {
      await device.db.customStatement(
        'CREATE TRIGGER full_$change BEFORE $change ON download_records '
        "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
      );
    }

    expect(await look(), {'sized': _there, 'old': _there});
    expect(await rows(), before);

    await device.db.customStatement('DROP TRIGGER full_INSERT');
    await device.db.customStatement('DROP TRIGGER full_UPDATE');
    await look();
    expect(
      {for (final row in await rows()) row.taskId: row.totalBytes},
      {'sized': 3, 'old': 3},
    );
  });

  test('a list with nothing in it asks for nothing', () async {
    expect(await look(), isEmpty);
    expect(device.files.looked, isEmpty);
  });

  test('a file that a dub and a sub share is there for both', () async {
    final file = device.put('Skystream/Sample Show Reborn/S1-E1 Part 11.mp4');
    for (final id in ['dub', 'sub']) {
      await save(id, item: _show, episode: _show.episodes!.first, file: file);
    }
    expect(await look(), {'dub': _there, 'sub': _there});
    expect(device.files.looked.single.toSet(), {file});
    File(file.path).deleteSync();
    expect(await look(), {'dub': _gone, 'sub': _gone});
  });
}
