// Plan 5A (Task 5A-3; §3, `saved_copies.dart`): which file a film or an episode
// is played from, over real files and a real database.
import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        DubStatus,
        Episode,
        MultimediaContentType,
        MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, DownloadFile, DownloadRecord, DownloadSideFile;
import 'package:skystream/common/downloads/saved_copies.dart';
import 'package:skystream/common/downloads/saved_files.dart';

import 'support/saved_device.dart';

/// Where v2 put [_film], and [_pilot].
const _filmPath = 'Skystream/Sample Film/Sample Film.mp4';
const _pilotPath = 'Skystream/Sample Show/Season 1/S1-E1 Pilot.mp4';

MultimediaItem _titled(String title, {String? url, List<Episode>? episodes}) =>
    MultimediaItem(
      title: title,
      url: url ?? 'https://site.example/${Uri.encodeComponent(title)}',
      posterUrl: 'https://img.example/a.jpg',
      contentType: episodes == null
          ? MultimediaContentType.movie
          : MultimediaContentType.series,
      episodes: episodes,
    );

Episode _entry(
  int season,
  int number,
  String name, {
  DubStatus dub = DubStatus.none,
}) => Episode(
  name: name,
  url: 'https://site.example/show/$season/$number/${dub.name}',
  season: season,
  episode: number,
  dubStatus: dub,
);

final MultimediaItem _film = _titled('Sample Film');
final Episode _pilot = _entry(1, 1, 'Pilot');
final Episode _return = _entry(2, 1, 'Return');
final MultimediaItem _show = _titled(
  'Sample Show',
  episodes: [_pilot, _entry(1, 2, 'Second'), _return],
);

/// The match of [day] in a list whose provider gives no numbers: [place] is
/// counted, and the newest match is always the first.
Episode _match(String day, int place, {bool isCounted = true}) => Episode(
  name: 'Full match',
  url: 'https://site.example/league/$day',
  season: 1,
  episode: place,
  numberIsPlace: isCounted,
);

MultimediaItem _league(List<Episode> matches) =>
    _titled('Sample League', episodes: matches);

/// Where v2 put the match that was the first when it was saved.
const _firstMatchPath = 'Skystream/Sample League/S1-E1 Full match.mp4';

/// What the database is asked.
class _Asked extends QueryInterceptor {
  final statements = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runSelect(executor, statement, args);
  }
}

void main() {
  late SavedDevice device;
  setUp(() => device = SavedDevice());

  SavedCopies copies() => SavedCopies(store: device.store, files: device.files);

  Future<void> save(
    String taskId, {
    MultimediaItem? item,
    Episode? episode,
    int at = 1000,
    DownloadPhase? phase = DownloadPhase.done,
    DownloadFile? file,
    List<DownloadSideFile> sideFiles = const [],
  }) => device.store.save(
    DownloadRecord.of(
      taskId: taskId,
      item: item ?? _film,
      episode: episode,
      createdAtMs: at,
      phase: phase,
      file: file,
      sideFiles: sideFiles,
    ),
  );

  Future<String?> pathOf(MultimediaItem item, [Episode? episode]) async =>
      (await copies().copyOf(item, episode))?.path;

  test('when nothing was ever saved, one question to the database ends it, '
      "even with a file in v2's place", () async {
    final asked = _Asked();
    device = SavedDevice(
      open: () => AppDatabase(NativeDatabase.memory().interceptWith(asked)),
    );
    device.put(_filmPath);
    await device.db.customSelect('SELECT 1').get();
    asked.statements.clear();

    expect(await copies().copyOf(_film), isNull);
    expect(asked.statements, hasLength(1));
    expect(device.foldersAsked, 0);
    expect(device.files.looked, isEmpty);
  });

  group('the rows say', () {
    test('which file a film has, wherever that is', () async {
      final file = device.put('films/sample (2024).mkv');
      await save('t', file: file);
      final copy = await copies().copyOf(_film);
      expect(copy?.path, file.path);
      expect(copy?.subtitles, isEmpty);
    });

    test('which one an episode has, and no other gets it', () async {
      final file = device.put('films/one.mkv');
      await save('t', item: _show, episode: _pilot, file: file);
      expect(await pathOf(_show, _pilot), file.path);
      expect(await pathOf(_show, _return), isNull);
      expect(await pathOf(_film), isNull);
    });

    test('so when its id has changed since: the list got a second '
        'language', () async {
      final file = device.put('films/one.mkv');
      await save('t', item: _show, episode: _pilot, file: file);
      final grown = _show.copyWith(
        episodes: [..._show.episodes!, _entry(1, 1, 'Pilot (Hindi)')],
      );
      expect(await pathOf(grown, _pilot), file.path);
      expect(await pathOf(grown, grown.episodes!.last), isNull);
    });

    test("so when the list moved on: Sunday's match keeps its file, and "
        "Monday's, now the first, doesn't get it", () async {
      final sunday = _match('sunday', 1);
      final file = device.put(_firstMatchPath);
      await save('t', item: _league([sunday]), episode: sunday, file: file);
      final now = _league([_match('monday', 1), _match('sunday', 2)]);
      expect(await pathOf(now, now.episodes!.last), file.path);
      expect(await pathOf(now, now.episodes!.first), isNull);
    });

    test('so for the only episode of a series, asked for without it', () async {
      final short = _titled('Short Show', episodes: [_pilot]);
      final file = device.put('films/one.mkv');
      await save('t', item: short, episode: _pilot, file: file);
      expect(await pathOf(short), file.path);
    });

    test('which subtitles go with it: those that are there', () async {
      await save(
        't',
        file: device.put(_filmPath),
        sideFiles: [
          DownloadSideFile(
            file: device.put('Skystream/Sample Film/Sample Film.hi.srt'),
            label: 'Hindi',
            lang: 'hi',
          ),
          DownloadSideFile(
            file: device.at('Skystream/Sample Film/Sample Film.en.srt'),
            label: 'English',
            lang: 'en',
          ),
        ],
      );
      final [subtitle] = (await copies().copyOf(_film))!.subtitles;
      expect(
        subtitle.url,
        device.at('Skystream/Sample Film/Sample Film.hi.srt').path,
      );
      expect((subtitle.label, subtitle.lang), ('Hindi', 'hi'));
    });

    test(
      'and the add-on whose link it was, which has the next episode',
      () async {
        final file = device.put('films/sample.mkv');
        await save('t', file: file);
        expect((await copies().copyOf(_film))!.streamAddonUrl, isNull);
        const addon = 'https://addon.example/manifest.json';
        final film = _film.copyWith(streamAddonUrl: addon);
        await save('t', item: film, file: file);
        expect((await copies().copyOf(_film))!.streamAddonUrl, addon);
      },
    );

    test('of several the newest whose file is there', () async {
      final old = device.put('films/old.mkv');
      final newer = device.put('films/newer.mkv');
      await save('old', at: 1, file: old);
      await save('newer', at: 2, file: newer);
      expect(await pathOf(_film), newer.path);

      await save('newest', at: 3, file: device.at('films/newest.mkv'));
      expect(await pathOf(_film), newer.path, reason: 'the newest has gone');
      await save('again', at: 4, phase: DownloadPhase.running, file: old);
      expect(await pathOf(_film), newer.path, reason: 'half a film');
      expect(device.files.looked.last, hasLength(3), reason: 'one look');
    });

    test('nothing for one that is not finished, whatever lies in its '
        'place', () async {
      final file = device.put(_filmPath);
      for (final phase in DownloadPhase.values) {
        if (phase == DownloadPhase.done) continue;
        await save('t', phase: phase, file: file);
        expect(await copies().copyOf(_film), isNull, reason: phase.name);
      }
      expect(device.files.looked, isEmpty);
    });

    test('nothing for one whose file has gone, or whose card is out, even '
        "with another file in v2's place", () async {
      await save('film', file: device.at('films/sample.mkv'));
      device.put(_filmPath);
      await save(
        'pilot',
        item: _show,
        episode: _pilot,
        file: device.at(_pilotPath, folder: device.card),
      );
      device.put(_pilotPath);
      expect(await copies().copyOf(_film), isNull);
      expect(await copies().copyOf(_show, _pilot), isNull);

      device.insert();
      final back = device.put(_pilotPath, folder: device.card);
      expect(await pathOf(_show, _pilot), back.path);
    });

    test('and nobody lists the folder of one that has gone: on a Mac the '
        'system would ask the person about it, over the film', () async {
      await save('film', file: device.at(_filmPath));
      expect(await copies().copyOf(_film), isNull);
      expect(device.files.looked, hasLength(1));
      expect(device.listed, isEmpty);
    });
  });

  group("no row knows it, and v2's place", () {
    // Somebody who has saved something: see the first test.
    setUp(() => save('other', item: _titled('Other Film')));

    test(
      'has a film: nobody looks, since a remake has the same place',
      () async {
        device.put(_filmPath);
        expect(await copies().copyOf(_film), isNull);
        expect(device.files.looked, isEmpty);
      },
    );

    test('has its episode, with any ending v2 knew', () async {
      for (final ending in ['mov', 'avi', 'webm', 'mkv', 'mp4']) {
        final file = device.put(p.setExtension(_pilotPath, '.$ending'));
        expect(await pathOf(_show, _pilot), file.path);
      }
    });

    test('is looked at for a short time only: nobody knows of a file '
        'there', () async {
      expect(await copies().copyOf(_show, _pilot), isNull);
      expect(device.files.within, lessThan(const Duration(seconds: 1)));
      await save('film', file: device.put(_filmPath));
      expect(await copies().copyOf(_film), isNotNull);
      expect(device.files.within, isNull, reason: 'a row names it');
    });

    test('is not looked for by listing the folder: on a Mac the system would '
        'ask the person about it, over the film', () async {
      expect(await copies().copyOf(_show, _pilot), isNull);
      expect(device.files.looked, hasLength(1));
      expect(device.listed, isEmpty);
    });

    test('has its episode, also when the title has another row', () async {
      final file = device.put(_pilotPath);
      expect(await pathOf(_show, _pilot), file.path);
      await save(
        'return',
        item: _show,
        episode: _return,
        file: device.at('films/return.mkv'),
      );
      expect(await pathOf(_show, _pilot), file.path);
      expect(await pathOf(_show, _return), isNull);
    });

    test(
      'is in the folder chosen today first, then in the usual one',
      () async {
        device
          ..insert()
          ..chosen = device.card;
        final usual = device.put(_pilotPath);
        expect(await pathOf(_show, _pilot), usual.path);
        final chosen = device.put(_pilotPath, folder: device.card);
        expect(await pathOf(_show, _pilot), chosen.path);
      },
    );

    test('counts for a row from before schema 4, which says nothing '
        'yet', () async {
      final film = device.put(_filmPath);
      final pilot = device.put(_pilotPath);
      await save('film', phase: null);
      await device.age('film');
      await save('pilot', item: _show, episode: _pilot, phase: null);
      expect(await pathOf(_film), film.path);
      expect(await pathOf(_show, _pilot), pilot.path);
    });

    test('is not looked at when a name lost letters on its way '
        'there', () async {
      final numbered = _titled('見本 2');
      device.put('Skystream/2/2.mp4');
      expect(await copies().copyOf(numbered), isNull);
      final part = _entry(1, 2, '第2話');
      final show = _titled('Sample Show', episodes: [_pilot, part]);
      device.put('Skystream/Sample Show/S1-E2 2.mp4');
      expect(await copies().copyOf(show, part), isNull);
      expect(device.files.looked, isEmpty);
    });

    test('is not taken when a dub and a sub share it', () async {
      final dub = _entry(1, 1, 'Pilot', dub: DubStatus.dubbed);
      final sub = _entry(1, 1, 'Pilot', dub: DubStatus.subbed);
      final show = _titled('Sample Show', episodes: [dub, sub]);
      device.put('Skystream/Sample Show/S1-E1 Pilot.mp4');
      expect(await copies().copyOf(show, dub), isNull);
      expect(await copies().copyOf(show, sub), isNull);
      expect(device.files.looked, isEmpty);
    });

    test("is not looked at for an entry that is only counted: Monday's match "
        "would get Sunday's file", () async {
      final file = device.put(_firstMatchPath);
      final counted = [_match('monday', 1), _match('sunday', 2)];
      for (final match in counted) {
        expect(await copies().copyOf(_league(counted), match), isNull);
      }
      expect(device.files.looked, isEmpty);

      // The place is the right one: a number of its own finds it.
      final numbered = _match('monday', 1, isCounted: false);
      expect(await pathOf(_league([numbered]), numbered), file.path);
    });

    test('is not taken when another row names the file', () async {
      final file = device.put(_pilotPath);
      final remake = _titled(
        'Sample Show',
        url: 'https://other.example/9',
        episodes: [_pilot],
      );
      await save('remake', item: remake, episode: _pilot, file: file);
      expect(await copies().copyOf(_show, _pilot), isNull);

      await device.store.markRemoving(['remake']);
      expect(
        await copies().copyOf(_show, _pilot),
        isNull,
        reason: 'it is about to go',
      );
      await device.store.remove('remake');
      expect(await pathOf(_show, _pilot), file.path);
    });

    test('is not taken when another row spells the file with other letters, '
        'where that is one file', () async {
      device.put(_pilotPath);
      final remake = _titled(
        'SAMPLE SHOW',
        url: 'https://other.example/9',
        episodes: [_pilot],
      );
      await save(
        'remake',
        item: remake,
        episode: _pilot,
        file: device.at(_pilotPath.replaceFirst('Sample Show', 'SAMPLE SHOW')),
      );
      expect(await copies().copyOf(_show, _pilot), isNull);
    }, testOn: '!linux');

    test('is empty: nothing', () async {
      expect(await copies().copyOf(_show, _pilot), isNull);
      expect(await copies().copyOf(_show, _return), isNull);
    });
  });

  test('a database that cannot be read is no copy, and no error', () async {
    device.put(_filmPath);
    await device.db.customStatement('DROP TABLE download_records');
    expect(await copies().copyOf(_film), isNull);
  });

  group('a download played from Library', () {
    test('has its record, what the disk says now, and a copy only when its '
        'file is there', () async {
      final subtitle = device.put('Skystream/Sample Film/Sample Film.srt');
      final file = device.put(_filmPath, bytes: 1234);
      await save(
        'there',
        file: file,
        sideFiles: [DownloadSideFile(file: subtitle, label: 'English')],
      );
      await save('gone', file: device.at('Skystream/Other/Other.mp4'));
      await save('card', file: device.at(_filmPath, folder: device.card));
      await save('lost');

      final there = (await copies().download('there'))!;
      expect(there.record, await device.store.record('there'));
      expect(
        there.look,
        isA<FileThere>().having((it) => it.bytes, 'bytes', 1234),
      );
      expect(there.copy?.path, file.path);
      expect(there.copy?.subtitles.single.url, subtitle.path);
      for (final (taskId, look) in const [
        ('gone', FileGone()),
        ('card', FileOutOfReach()),
        ('lost', FileGone()),
      ]) {
        final download = (await copies().download(taskId))!;
        expect(download.look, look);
        expect(download.copy, isNull);
      }
    });

    test('is none when it has gone, or is not finished', () async {
      final file = device.put(_filmPath);
      await save('t', phase: DownloadPhase.paused, file: file);
      expect(await copies().download('t'), isNull);
      expect(await copies().download('nobody'), isNull);
    });
  });
}
