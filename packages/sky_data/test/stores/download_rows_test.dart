// What schema 4 added to the downloads' store (plan 5A-1): how far a download
// has come, the list of all of them, and their removal. What the store did
// before is in download_record_store_test.dart. Every name and address here is
// made up.
import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, Variable;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

import '../support/held_select.dart';

final MultimediaItem _show = MultimediaItem(
  title: 'Sample Show',
  url: 'https://series.example/show/7',
  posterUrl: 'https://img.example/show.jpg',
  contentType: MultimediaContentType.series,
  provider: 'com.example.series',
  tmdbId: 900007,
  source: 'addon',
  addonUrl: 'https://addon.example/manifest.json',
  addonType: 'series',
  episodes: [
    for (var number = 1; number <= 3; number++)
      Episode(
        name: 'Episode $number',
        url: 'https://series.example/show/7/$number',
        season: 1,
        episode: number,
        posterUrl: 'https://img.example/show/$number.jpg',
        dubStatus: DubStatus.dubbed,
      ),
  ],
);

final MultimediaItem _film = MultimediaItem(
  title: 'Sample Film',
  url: 'https://films.example/film/42',
  posterUrl: 'https://img.example/film.jpg',
  provider: 'com.example.films',
);

const DownloadFile _file = DownloadFile('/d/Skystream/Sample Film/a.mp4');

/// A download of [_film], or of the entry [episode] of [_show].
DownloadRecord _record(
  String taskId, {
  int? episode,
  int at = 1000,
  DownloadPhase? phase,
  DownloadProblem? problem,
  DownloadFile? file,
  List<DownloadSideFile> sideFiles = const [],
  DownloadLink? link,
}) => DownloadRecord.of(
  taskId: taskId,
  item: episode == null ? _film : _show,
  episode: episode == null ? null : _show.episodes![episode - 1],
  createdAtMs: at,
  phase: phase,
  problem: problem,
  file: file,
  sideFiles: sideFiles,
  link: link,
);

/// What the statement of a list has, and that of a write has not.
const String _ofLists = 'poster_url';

/// What the database is asked: each SELECT, with the number of rows it answered.
/// One that [fails] says so throws in place of its answer.
class _Asked extends QueryInterceptor {
  final List<({String sql, int rows})> selects = [];
  bool Function(String sql) fails = (_) => false;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (fails(statement)) throw StateError('no answer');
    final rows = await super.runSelect(executor, statement, args);
    selects.add((sql: statement, rows: rows.length));
    return rows;
  }

  /// The ones that read a list's rows.
  Iterable<({String sql, int rows})> get lists =>
      selects.where((select) => select.sql.contains(_ofLists));
}

/// Waits until [isSo], one turn of the event loop at a time.
Future<void> _until(bool Function() isSo) async {
  while (!isSo()) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _Asked asked;
  late AppDatabase db;
  late DownloadRecordStore store;

  setUp(() {
    asked = _Asked();
    db = AppDatabase(NativeDatabase.memory().interceptWith(asked));
    addTearDown(db.close);
    store = DownloadRecordStore(db);
  });

  /// The lists the store gives from now on, and the errors among them.
  List<Object> listsOf(DownloadRecordStore store) {
    final seen = <Object>[];
    final subscription = store.watchList().listen(seen.add, onError: seen.add);
    addTearDown(subscription.cancel);
    return seen;
  }

  List<String> idsOf(Object list) => [
    for (final row in list as List<DownloadRow>) row.taskId,
  ];

  group('a record', () {
    test(
      'comes back with its state, its file and all that goes with it',
      () async {
        const withProblem = {DownloadPhase.failed, DownloadPhase.waiting};
        final records = [
          for (final phase in [null, ...DownloadPhase.values])
            for (final problem in [
              null,
              if (withProblem.contains(phase)) ...DownloadProblem.values,
            ])
              _record(
                '${phase?.name} ${problem?.name}',
                phase: phase,
                problem: problem,
              ),
          DownloadRecord.of(
            taskId: 'whole',
            item: _show,
            episode: _show.episodes!.first,
            createdAtMs: 1000,
            phase: DownloadPhase.paused,
            file: const DownloadFile(
              'Skystream/Sample Show/S1-E1 Episode 1.mp4',
              root: DownloadRoot.documents,
            ),
            totalBytes: 5000000000,
            receivedBytes: 1200,
            sideFiles: const [
              DownloadSideFile(
                file: DownloadFile('/d/Skystream/a.en.srt'),
                label: 'English',
                lang: 'en',
              ),
              DownloadSideFile(
                file: DownloadFile(
                  'Skystream/a.srt',
                  root: DownloadRoot.documents,
                ),
                label: 'Other',
              ),
            ],
            link: DownloadLink(const {
              'url': 'https://cdn.example/1.mp4',
              'headers': {'Referer': 'https://series.example/'},
            }),
          ),
        ];
        for (final record in records) {
          await store.save(record);
        }
        for (final record in records) {
          expect(await store.record(record.taskId), record);
        }
        expect(await store.all(), unorderedEquals(records));
      },
    );

    test('has the id of the full item it was made from, and keeps it', () async {
      final episode = _show.episodes![1];
      final record = _record('t', episode: 2);
      expect(record.key, downloadKeyOf(_show, episode));
      expect(record.phase, isNull);
      await store.save(record);
      expect((await store.record('t'))!.key, record.key);
      expect((await store.rowsOf(record.key.title)).single.key, record.key);

      // An id that its title and its episode don't give, as one has whose list
      // has changed since: nothing makes it anew.
      const kept = (title: 'v2:task', episode: 'as it was');
      final other = DownloadRecord(
        taskId: 'other',
        title: record.title,
        episode: record.episode,
        createdAtMs: 1,
        key: kept,
      );
      await store.save(other);
      final read = (await store.record('other'))!;
      expect(read.key, kept);
      await store.save(read);
      expect((await store.rowsOf('v2:task')).single.key, kept);
    });

    test('without an id gets the one of its title and its episode', () {
      final record = DownloadRecord(
        taskId: 't',
        title: DownloadTitle.fromItem(_show),
        episode: DownloadEpisode.fromEpisode(_show.episodes![2]),
        createdAtMs: 1,
      );
      expect(record.key, downloadKeyOf(_show, _show.episodes![2]));
      // An entry that is only counted takes no number from another one, so the
      // stored copies have to tell the two apart as well.
      final mixed = _show.copyWith(
        episodes: [
          Episode(name: 'Second', url: 'second', season: 1, episode: 2),
          Episode(
            name: 'Extra',
            url: 'extra',
            season: 1,
            episode: 2,
            numberIsPlace: true,
          ),
        ],
      );
      for (final entry in mixed.episodes!) {
        final record = DownloadRecord(
          taskId: 't',
          title: DownloadTitle.fromItem(mixed),
          episode: DownloadEpisode.fromEpisode(entry),
          createdAtMs: 1,
        );
        expect(record.key, downloadKeyOf(mixed, entry), reason: entry.name);
      }
      final film = DownloadRecord(
        taskId: 't',
        title: DownloadTitle.fromItem(_film),
        createdAtMs: 1,
      );
      expect(film.key, downloadKeyOf(_film));
    });

    test('keeps that the number of its entry was only its place in the list, '
        'so that no other entry gets its file by that number', () async {
      Episode match(
        String day,
        int number, {
        bool numberIsPlace = false,
        String name = 'Full match',
      }) => Episode(
        name: name,
        url: 'cs3data:$day',
        season: 1,
        episode: number,
        numberIsPlace: numberIsPlace,
      );
      final league = _show.copyWith(
        episodes: [
          match('sunday', 1, numberIsPlace: true),
          match('saturday', 7),
          match('friday', 0),
          match('thursday', 4, numberIsPlace: true, name: ''),
        ],
      );
      final records = [
        for (final (index, entry) in league.episodes!.indexed)
          DownloadRecord.of(
            taskId: '$index',
            item: league,
            episode: entry,
            createdAtMs: 9 - index,
          ),
      ];
      for (final record in records) {
        await store.save(record);
      }

      expect(await store.all(), records);
      expect(await store.record('0'), records.first);
      final rows = await store.rowsOf(downloadKeyOf(league).title);
      expect(
        [for (final row in rows) row.episode],
        [for (final record in records) record.episode],
      );
      expect(
        {
          for (final row in rows)
            row.episode!.url: row.episode!.toEpisode().numberIsPlace,
        },
        {
          'cs3data:sunday': true,
          'cs3data:saturday': false,
          'cs3data:friday': false,
          'cs3data:thursday': true,
        },
      );

      // The provider has begun to number its list.
      final monday = match('monday', 1);
      final now = _show.copyWith(episodes: [monday]);
      expect(downloadRowFor(rows, downloadKeyOf(now, monday), monday), isNull);
    });

    test(
      'from before schema 4 has no id and no state until it is saved again',
      () async {
        await store.save(_record('old', episode: 1));
        await db.customStatement(
          'UPDATE download_records SET title_key = NULL, episode_key = NULL',
        );
        final title = downloadKeyOf(_show).title;
        expect(await store.rowsOf(title), isEmpty);
        final [listed] = await store.watchList().first;
        expect((listed.key, listed.phase), (null, null));

        final old = (await store.record('old'))!;
        await store.save(
          DownloadRecord(
            taskId: old.taskId,
            title: old.title,
            episode: old.episode,
            createdAtMs: old.createdAtMs,
            phase: DownloadPhase.done,
            file: _file,
          ),
        );
        final [row] = await store.rowsOf(title);
        expect(row.key, downloadKeyOf(_show, _show.episodes!.first));
        expect((row.phase, row.file), (DownloadPhase.done, _file));
      },
    );

    test('has a problem only when it failed or waits, and a time only when it '
        'is done', () {
      for (final phase in [null, ...DownloadPhase.values]) {
        DownloadRecord make() =>
            _record('t', phase: phase, problem: DownloadProblem.noSpace);
        final can =
            phase == DownloadPhase.failed || phase == DownloadPhase.waiting;
        expect(
          make,
          can ? returnsNormally : throwsArgumentError,
          reason: '$phase',
        );
      }
      DownloadRecord finished(DownloadPhase? phase, int? at) => DownloadRecord(
        taskId: 't',
        title: DownloadTitle.fromItem(_film),
        createdAtMs: 1000,
        phase: phase,
        finishedAtMs: at,
      );
      expect(finished(DownloadPhase.done, 2000).finishedAtMs, 2000);
      expect(
        finished(DownloadPhase.done, null).finishedAtMs,
        1000,
        reason: 'nobody kept its time, so it is the one it was made at',
      );
      expect(finished(DownloadPhase.failed, null).finishedAtMs, isNull);
      expect(() => finished(DownloadPhase.failed, 2000), throwsArgumentError);
      expect(() => finished(null, 2000), throwsArgumentError);
    });

    test('of a damaged row is read without what is damaged', () async {
      Future<DownloadRow> row(String set, [String id = 't']) async {
        await store.save(_record(id, phase: DownloadPhase.failed, file: _file));
        await db.customStatement(
          'UPDATE download_records SET $set WHERE task_id = ?',
          [id],
        );
        final record = (await store.record(id))!;
        final row = (await store.watchList().first).single;
        expect(record.phase, row.phase);
        expect(record.problem, row.problem);
        expect(record.finishedAtMs, row.finishedAtMs);
        expect(record.file, row.file);
        expect(record.sideFiles, isEmpty);
        expect(record.link, isNull);
        return row;
      }

      expect((await row("phase = 'melted'")).phase, isNull);
      expect((await row("problem = 'melted'")).problem, isNull);
      final running = await row(
        "phase = 'running', problem = 'noSpace', finished_at_ms = 7",
      );
      expect(running.phase, DownloadPhase.running);
      expect(running.problem, isNull);
      expect(running.finishedAtMs, isNull);
      expect((await row("phase = 'done'")).finishedAtMs, 1000);
      // Without its root a path would be some other place.
      expect((await row("file_root = 'attic'")).file, isNull);
      for (final text in ['', '{', '[]', '7', 'null', '[{"path":1}]']) {
        await row("side_files_json = '$text', link_json = '$text'");
      }
    });
  });

  group('what happens to a download', () {
    test('its state has the reason it came with, and no older one', () async {
      await store.save(_record('t', phase: DownloadPhase.running));
      await store.save(_record('other', phase: DownloadPhase.running));
      // As the row has them: the store reads no older one out of a row either.
      Future<List<Object?>> state() async {
        final row = await db
            .customSelect(
              'SELECT phase, problem, finished_at_ms FROM download_records '
              "WHERE task_id = 't'",
            )
            .getSingle();
        return row.data.values.toList();
      }

      await store.setState(
        't',
        DownloadPhase.waiting,
        problem: DownloadProblem.noNetwork,
      );
      expect(await state(), ['waiting', 'noNetwork', null]);
      await store.setState('t', DownloadPhase.failed);
      expect(await state(), ['failed', null, null]);
      await store.setState(
        't',
        DownloadPhase.failed,
        problem: DownloadProblem.siteBusy,
      );
      expect(await state(), ['failed', 'siteBusy', null]);
      await store.finish('t', file: _file, atMs: 5000, bytes: 10);
      expect(await state(), ['done', null, 5000]);
      await store.setState('t', DownloadPhase.queued);
      expect(await state(), ['queued', null, null]);
      expect(
        (await store.record('other'))!.phase,
        DownloadPhase.running,
        reason: 'the other one is untouched',
      );
    });

    test('a state that cannot be is refused, and nothing is written', () async {
      final record = _record('t', phase: DownloadPhase.running);
      await store.save(record);
      await expectLater(
        store.setState('t', DownloadPhase.done),
        throwsArgumentError,
      );
      for (final phase in DownloadPhase.values) {
        if (phase == DownloadPhase.failed || phase == DownloadPhase.waiting) {
          continue;
        }
        await expectLater(
          store.setState('t', phase, problem: DownloadProblem.noSpace),
          throwsArgumentError,
          reason: phase.name,
        );
      }
      expect(await store.record('t'), record);
    });

    test('done, it has its file, its size and its time, and neither a reason '
        'nor a link', () async {
      await store.save(
        _record(
          't',
          phase: DownloadPhase.waiting,
          problem: DownloadProblem.siteBusy,
          file: const DownloadFile('/d/part'),
        ),
      );
      await store.setLink(
        't',
        DownloadLink(const {'url': 'https://x.example'}),
      );
      const file = DownloadFile(
        'Skystream/Sample Film/Sample Film.mp4',
        root: DownloadRoot.documents,
      );
      await store.finish('t', file: file, atMs: 9000, bytes: 77);
      expect(
        await store.record('t'),
        DownloadRecord.of(
          taskId: 't',
          item: _film,
          createdAtMs: 1000,
          phase: DownloadPhase.done,
          file: file,
          totalBytes: 77,
          receivedBytes: 77,
          finishedAtMs: 9000,
        ),
      );
    });

    test('its size and its link change alone', () async {
      await store.save(_record('t', phase: DownloadPhase.running, file: _file));
      await store.setSize('t', totalBytes: 900, receivedBytes: 300);
      final link = DownloadLink(const {'url': 'https://x.example', 'part': 3});
      await store.setLink('t', link);
      DownloadRecord record({int? total, int? received, DownloadLink? link}) =>
          DownloadRecord.of(
            taskId: 't',
            item: _film,
            createdAtMs: 1000,
            phase: DownloadPhase.running,
            file: _file,
            totalBytes: total,
            receivedBytes: received,
            link: link,
          );
      expect(
        await store.record('t'),
        record(total: 900, received: 300, link: link),
      );
      await store.setSize('t', totalBytes: null, receivedBytes: 400);
      await store.setLink('t', null);
      expect(await store.record('t'), record(received: 400));
    });

    test('done, it can keep what its missing subtitles need', () async {
      await store.save(_record('t', phase: DownloadPhase.running));
      await store.setLink(
        't',
        DownloadLink(const {'url': 'https://a.example/'}),
      );
      final left = DownloadLink(const {
        'subtitles': [
          {'url': 'https://a.example/1.srt', 'label': 'A'},
        ],
      });
      await store.finish('t', file: _file, atMs: 5000, bytes: 10, left: left);
      final record = (await store.record('t'))!;
      expect(record.phase, DownloadPhase.done);
      expect(record.link, left);
    });

    test('a side file is listed once, and its link changes with it', () async {
      const first = DownloadSideFile(
        file: DownloadFile('/d/a.en.srt'),
        label: 'English',
        lang: 'en',
      );
      const second = DownloadSideFile(
        file: DownloadFile('/d/a.hi.srt'),
        label: 'Hindi',
      );
      await store.save(_record('t', phase: DownloadPhase.running));
      await store.setLink('t', DownloadLink(const {'step': 0}));
      final links = <DownloadLink?>[];
      Future<bool> add(DownloadSideFile file, int step) => store.addSideFile(
        't',
        file,
        link: (link) {
          links.add(link);
          return DownloadLink({'step': step});
        },
      );

      expect(
        await Future.wait([add(first, 1), add(second, 2), add(first, 3)]),
        everyElement(isTrue),
      );
      final record = (await store.record('t'))!;
      expect(record.sideFiles, [second, first]);
      expect(record.link, DownloadLink(const {'step': 3}));
      expect(links, [
        for (var step = 0; step < 3; step++) DownloadLink({'step': step}),
      ]);
    });

    test('a side file is not for one that has gone or is going', () async {
      const file = DownloadSideFile(file: DownloadFile('/d/a.srt'), label: 'A');
      DownloadLink? never(DownloadLink? link) => fail('nobody is there');
      expect(await store.addSideFile('gone', file, link: never), isFalse);

      await store.save(_record('t', phase: DownloadPhase.running));
      await store.markRemoving(['t']);
      expect(await store.addSideFile('t', file, link: never), isFalse);
      expect((await store.removing()).single.sideFiles, isEmpty);
    });

    test('nothing is written for one that is not there', () async {
      await store.setState('gone', DownloadPhase.running);
      await store.finish('gone', file: _file, atMs: 1, bytes: 1);
      await store.setSize('gone', totalBytes: 1, receivedBytes: 1);
      await store.setLink('gone', DownloadLink(const {}));
      await store.markRemoving(['gone']);
      await store.unmark(['gone']);
      expect(await store.all(), isEmpty);
      expect(await store.removing(), isEmpty);
    });
  });

  group('watchList', () {
    test('gives what a list shows of each, newest first', () async {
      const file = DownloadFile(
        'Skystream/a.mp4',
        root: DownloadRoot.documents,
      );
      await store.save(_record('b', at: 2000));
      await store.save(
        DownloadRecord.of(
          taskId: 'c',
          item: _show,
          episode: _show.episodes!.first,
          createdAtMs: 3000,
          phase: DownloadPhase.failed,
          problem: DownloadProblem.linkExpired,
          file: file,
          totalBytes: 900,
          receivedBytes: 300,
        ),
      );
      await store.save(_record('a', at: 2000, phase: DownloadPhase.done));

      final list = await store.watchList().first;
      expect(list, [
        DownloadRow(
          taskId: 'c',
          key: downloadKeyOf(_show, _show.episodes!.first),
          titleUrl: _show.url,
          title: 'Sample Show',
          posterUrl: 'https://img.example/show.jpg',
          contentType: MultimediaContentType.series,
          provider: 'com.example.series',
          tmdbId: 900007,
          source: 'addon',
          addonUrl: 'https://addon.example/manifest.json',
          addonType: 'series',
          episode: const DownloadEpisode(
            name: 'Episode 1',
            url: 'https://series.example/show/7/1',
            season: 1,
            episode: 1,
            posterUrl: 'https://img.example/show/1.jpg',
            dubStatus: DubStatus.dubbed,
          ),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.linkExpired,
          file: file,
          totalBytes: 900,
          receivedBytes: 300,
          hasNoLink: true,
          createdAtMs: 3000,
        ),
        // Made in the same moment: by their task ids.
        for (final (taskId, phase, finishedAtMs) in [
          ('a', DownloadPhase.done, 2000),
          ('b', null, null),
        ])
          DownloadRow(
            taskId: taskId,
            key: downloadKeyOf(_film),
            titleUrl: _film.url,
            title: 'Sample Film',
            posterUrl: 'https://img.example/film.jpg',
            contentType: MultimediaContentType.movie,
            provider: 'com.example.films',
            phase: phase,
            hasNoLink: true,
            createdAtMs: 2000,
            finishedAtMs: finishedAtMs,
          ),
      ]);
      expect(() => list.clear(), throwsUnsupportedError);
    });

    test('has each title as it was when its download was saved, and none whose '
        'title is gone', () async {
      await store.save(_record('film', at: 3));
      await store.save(_record('before', episode: 1, at: 1));
      final renamed = _show.copyWith(title: 'Sample Show (2020)');
      await store.save(
        DownloadRecord.of(
          taskId: 'after',
          item: renamed,
          episode: renamed.episodes![1],
          createdAtMs: 2,
        ),
      );
      Future<List<String>> titles() async => [
        for (final row in await store.watchList().first) row.title,
      ];
      expect(await titles(), [
        'Sample Film',
        'Sample Show (2020)',
        'Sample Show',
      ]);

      // Only a damaged file has a download without its title.
      await db.customStatement(
        "DELETE FROM download_titles WHERE title = 'Sample Show'",
      );
      expect(await titles(), ['Sample Film', 'Sample Show (2020)']);
    });

    test('says of its link only whether it leads to a stream', () async {
      for (final (id, link, isStream) in [
        ('none', null, false),
        ('film', DownloadLink(const {'address': 'https://x.example'}), false),
        ('stream', DownloadLink(const {'stream': true}), true),
        ('odd', DownloadLink(const {'stream': 'yes'}), false),
      ]) {
        await store.save(_record(id));
        await store.setLink(id, link);
        final row = (await store.watchList().first).firstWhere(
          (it) => it.taskId == id,
        );
        expect(row.isSizeGuess, isStream, reason: id);
      }
      await db.customStatement(
        "UPDATE download_records SET link_json = '{' WHERE task_id = 'stream'",
      );
      expect(
        (await store.watchList().first).where((it) => it.isSizeGuess),
        isEmpty,
      );
    });

    test('and whether there is one yet, without a word of it', () async {
      for (final (id, link, hasNone) in [
        ('none', null, true),
        (
          'like',
          DownloadLink(const {
            'like': {'height': 720},
          }),
          true,
        ),
        ('like all', DownloadLink(const {'like': <String, Object?>{}}), true),
        ('film', DownloadLink(const {'address': 'https://x.example'}), false),
      ]) {
        await store.save(_record(id));
        await store.setLink(id, link);
        final row = (await store.watchList().first).firstWhere(
          (it) => it.taskId == id,
        );
        expect(row.hasNoLink, hasNone, reason: id);
      }
      await db.customStatement(
        "UPDATE download_records SET link_json = '{' WHERE task_id = 'like'",
      );
      final damaged = (await store.watchList().first).firstWhere(
        (it) => it.taskId == 'like',
      );
      expect(damaged.hasNoLink, isFalse);
    });

    test('never asks for what can be long', () async {
      await store.save(_record('t', episode: 1));
      asked.selects.clear();
      final seen = listsOf(store);
      await _until(() => seen.isNotEmpty);
      await store.setState('t', DownloadPhase.running);
      await _until(() => seen.length == 2);
      await store.rowsOf(downloadKeyOf(_show).title);

      expect(asked.lists, hasLength(3));
      for (final (:sql, rows: _) in asked.selects) {
        for (final column in [
          'episodes_json',
          'link_json',
          'side_files_json',
          'description',
          '*',
        ]) {
          expect(
            sql
                .replaceAll('COUNT(*)', '')
                // One word of the link, and nothing else of it.
                .replaceAll('json_valid(r.link_json)', '')
                .replaceAll(r"json_extract(r.link_json, '$.stream')", '')
                // Whether there is one, and whether that says only what it is to
                // be like.
                .replaceAll('r.link_json IS NULL', '')
                .replaceAll(r"json_type(r.link_json, '$.like')", ''),
            isNot(contains(column)),
            reason: sql,
          );
        }
      }
    });

    test('gives one new list for one write, and none for a write that changes '
        'nothing in it', () async {
      final record = _record(
        't',
        phase: DownloadPhase.running,
        link: DownloadLink(const {'url': 'https://old.example'}),
      );
      await store.save(record);
      await store.save(_record('other', at: 1));
      final seen = listsOf(store);
      await _until(() => seen.length == 1);

      Future<void> unseen(Future<void> Function() write) async {
        final read = asked.lists.length;
        await write();
        // It has looked, so a list that came of it would be among [seen].
        await _until(() => asked.lists.length > read);
      }

      await unseen(
        () => store.setLink(
          't',
          DownloadLink(const {'url': 'https://x.example'}),
        ),
      );
      await unseen(() => store.setState('t', DownloadPhase.running));
      await unseen(() => store.save(record));
      await store.setState('t', DownloadPhase.paused);
      await _until(() => seen.length > 1);
      expect(seen, hasLength(2));
      expect(
        (seen.last as List<DownloadRow>).first.phase,
        DownloadPhase.paused,
      );

      await store.removeAll(['t', 'other']);
      await _until(() => seen.length > 2);
      expect(seen, hasLength(3));
      expect(seen.last, isEmpty);
    });

    test('keeps the objects of the rows that did not change', () async {
      for (final id in ['a', 'b', 'c']) {
        await store.save(_record(id));
      }
      final seen = listsOf(store);
      await _until(() => seen.length == 1);
      await store.setState('b', DownloadPhase.running);
      await _until(() => seen.length == 2);
      final [before as List<DownloadRow>, after as List<DownloadRow>] = seen;
      expect(
        [for (var i = 0; i < 3; i++) identical(before[i], after[i])],
        [true, false, true],
      );
    });

    test('reads a long list in parts, each row once', () async {
      // The task ids and the times run in different orders.
      final at = {
        for (var i = 0; i < 1100; i++) 'task ${i * 7 % 1100}': i ~/ 2,
      };
      for (final MapEntry(key: id, value: time) in at.entries) {
        await store.save(_record(id, at: time));
      }
      asked.selects.clear();
      final list = await store.watchList().first;
      final want = at.keys.toList()
        ..sort((a, b) {
          final byTime = at[b]!.compareTo(at[a]!);
          return byTime != 0 ? byTime : a.compareTo(b);
        });
      expect(idsOf(list), want);
      expect([for (final select in asked.lists) select.rows], [500, 500, 100]);
    });

    test('reads a list that fills its last part to the end', () async {
      for (var i = 0; i < 500; i++) {
        await store.save(_record('task $i'));
      }
      expect(await store.watchList().first, hasLength(500));
    });

    test('gives one list for the writes that come while it reads', () async {
      final held = HeldSelect(_ofLists);
      final db = AppDatabase(
        NativeDatabase.memory().interceptWith(asked).interceptWith(held),
      );
      addTearDown(db.close);
      final store = DownloadRecordStore(db);
      await store.save(_record('a'));
      held.arm();
      asked.selects.clear();
      final seen = listsOf(store);
      await held.reached;
      for (final id in ['b', 'c', 'd']) {
        await store.save(_record(id));
      }
      held.release();
      await _until(() => seen.length == 2);
      expect(seen.map(idsOf), [
        ['a'],
        ['a', 'b', 'c', 'd'],
      ]);
      expect(asked.lists, hasLength(2));
    });

    test('reads nothing while it is paused, and once afterwards', () async {
      final seen = <List<DownloadRow>>[];
      final subscription = store.watchList().listen(seen.add);
      addTearDown(subscription.cancel);
      await _until(() => seen.length == 1);
      subscription.pause();
      asked.selects.clear();
      for (final id in ['a', 'b', 'c']) {
        await store.save(_record(id));
      }
      expect(asked.lists, isEmpty);
      subscription.resume();
      await _until(() => seen.length == 2);
      expect(idsOf(seen.last), ['a', 'b', 'c']);
      expect(asked.lists, hasLength(1));
    });

    test('reads nothing more for one that left, though it left while the list '
        'was read', () async {
      final held = HeldSelect(_ofLists);
      final db = AppDatabase(
        NativeDatabase.memory().interceptWith(asked).interceptWith(held),
      );
      addTearDown(db.close);
      final store = DownloadRecordStore(db);
      await store.save(_record('a'));
      held.arm();
      final seen = <Object>[];
      final subscription = store.watchList().listen(
        seen.add,
        onError: seen.add,
      );
      await held.reached;
      await subscription.cancel();
      held.release();
      asked.selects.clear();
      for (final id in ['b', 'c']) {
        await store.save(_record(id));
      }
      // Another listener's one read, and none besides.
      expect(await store.watchList().first, hasLength(3));
      expect(asked.lists, hasLength(1));
      expect(seen, isEmpty);
    });

    test(
      'says that it could not read, and gives the list once it can',
      () async {
        await store.save(_record('a'));
        final seen = listsOf(store);
        await _until(() => seen.length == 1);
        asked.fails = (sql) => sql.contains(_ofLists);
        await store.save(_record('b'));
        await _until(() => seen.length == 2);
        expect(seen.last, isA<StateError>());

        // The list is as it was before, and is given all the same: the listener
        // shows an error now.
        await store.remove('b');
        await _until(() => seen.length == 3);
        asked.fails = (_) => false;
        await store.setLink('a', DownloadLink(const {}));
        await _until(() => seen.length == 4);
        expect(idsOf(seen.last), ['a']);
      },
    );

    test('has two rows for two downloads of one id', () async {
      await store.save(_record('dub', episode: 1, at: 2));
      await store.save(_record('again', episode: 1, at: 1));
      final list = await store.watchList().first;
      expect(idsOf(list), ['dub', 'again']);
      expect(list.first.key, list.last.key);
      await store.remove('dub');
      expect(idsOf(await store.watchList().first), ['again']);
    });
  });

  test('rowsOf gives the rows of one title, newest first', () async {
    await store.save(_record('film', at: 9));
    for (final (id, episode, at) in [('a', 1, 1), ('b', 2, 3), ('c', 1, 2)]) {
      await store.save(_record(id, episode: episode, at: at));
    }
    final title = downloadKeyOf(_show).title;
    expect(idsOf(await store.rowsOf(title)), ['b', 'c', 'a']);
    expect(idsOf(await store.rowsOf(downloadKeyOf(_film).title)), ['film']);
    expect(await store.rowsOf('https://series.example/show/8'), isEmpty);
    // The rows a list gives, and the one of an entry among them.
    final all = await store.watchList().first;
    expect(await store.rowsOf(title), all.skip(1));
    final entry = _show.episodes![1];
    final row = downloadRowFor(
      await store.rowsOf(title),
      downloadKeyOf(_show, entry),
      entry,
    );
    expect(row?.taskId, 'b');
  });

  test('isEmpty says whether there is any download, in one short '
      'question', () async {
    expect(await store.isEmpty(), isTrue);
    await store.save(_record('a', episode: 1));
    await store.save(_record('b', at: 2));
    expect(await store.isEmpty(), isFalse);
    // One on its way out counts, and so does one from before schema 4.
    await store.remove('b');
    await store.markRemoving(['a']);
    await db.customStatement(
      'UPDATE download_records SET title_key = NULL, episode_key = NULL',
    );
    asked.selects.clear();
    expect(await store.isEmpty(), isFalse);
    expect(asked.selects.map((select) => select.rows), [1]);
    await store.remove('a');
    expect(await store.isEmpty(), isTrue);
  });

  group('removing', () {
    const subtitles = [
      DownloadSideFile(file: DownloadFile('/d/a.srt'), label: 'English'),
    ];

    test('a marked download is in removing() and nowhere else', () async {
      final marked = _record(
        'marked',
        phase: DownloadPhase.paused,
        file: _file,
        sideFiles: subtitles,
      );
      final other = _record('other', at: 1, file: _file);
      await store.save(marked);
      await store.save(other);
      final lists = listsOf(store);
      final watched = <DownloadRecord?>[];
      final subscription = store.watchRecord('marked').listen(watched.add);
      addTearDown(subscription.cancel);
      await _until(() => lists.isNotEmpty && watched.isNotEmpty);

      await store.markRemoving(['marked']);
      await _until(() => lists.length == 2 && watched.length == 2);
      expect(idsOf(lists.last), ['other']);
      expect(watched, [marked, null]);
      expect(await store.record('marked'), isNull);
      expect(await store.all(), [other]);
      expect(idsOf(await store.rowsOf(marked.key.title)), ['other']);
      expect((await store.othersWith(_file)).map((it) => it.taskId), ['other']);
      final [removal] = await store.removing();
      expect(removal.taskId, 'marked');
      expect(removal.phase, DownloadPhase.paused);
      expect(removal.createdAtMs, marked.createdAtMs);
      expect(removal.finishedAtMs, isNull);
      expect(removal.file, _file);
      expect(removal.sideFiles, subtitles);
      expect(removal.holdsV2Task, isFalse);

      // What the downloader still says of it doesn't bring it back.
      await store.setState('marked', DownloadPhase.failed);
      expect(await store.record('marked'), isNull);
      await store.setState('marked', DownloadPhase.paused);

      await store.unmark(['marked']);
      await _until(() => lists.length == 3 && watched.length == 3);
      expect(idsOf(lists.last), ['marked', 'other']);
      expect(watched.last, marked);
      expect(await store.removing(), isEmpty);
    });

    test("removing() says which of them still have a task of v2's, and until "
        'when the file at its place was another, of which size', () async {
      final links = {
        "v2's": DownloadLink(const {
          'v2': {
            'task': {'taskId': "v2's"},
          },
        }),
        'beside another': DownloadLink(const {
          'v2': {'task': <String, Object?>{}, 'other': 7, 'otherSize': 70},
        }),
        'damaged': DownloadLink(const {
          'v2': {'other': '7', 'otherSize': '70'},
        }),
        'ours': DownloadLink(const {'url': 'https://x.example', 'other': 7}),
        'none': null,
      };
      for (final MapEntry(key: id, value: link) in links.entries) {
        await store.save(_record(id));
        await store.setLink(id, link);
      }
      await store.markRemoving(links.keys);
      expect(
        {
          for (final removal in await store.removing())
            removal.taskId: (
              removal.holdsV2Task,
              removal.foreignUntilMs,
              removal.foreignBytes,
            ),
        },
        {
          "v2's": (true, null, null),
          'beside another': (true, 7, 70),
          'damaged': (true, null, null),
          'ours': (false, null, null),
          'none': (false, null, null),
        },
      );
    });

    test('a change waits for the save before it', () async {
      // A save replaces the whole row, and the text of a title this long is
      // made on another isolate first.
      final long = _show.copyWith(
        episodes: [
          for (var number = 1; number <= 150; number++)
            Episode(name: '$number', url: 'https://x.example/$number'),
        ],
      );
      final record = DownloadRecord.of(
        taskId: 'long',
        item: long,
        episode: long.episodes!.first,
        createdAtMs: 1,
      );
      await Future.wait([
        store.save(record),
        store.setState('long', DownloadPhase.paused),
        store.markRemoving(['long']),
      ]);
      final [removal] = await store.removing();
      expect(removal.phase, DownloadPhase.paused);
    });

    test('a marked one that is saved again is back', () async {
      await store.save(_record('t'));
      await store.markRemoving(['t']);
      final again = _record('t', phase: DownloadPhase.queued);
      await store.save(again);
      expect(await store.record('t'), again);
      expect(await store.removing(), isEmpty);
      // And the end of the removal leaves it, as it leaves any without a mark.
      await store.removeAll(['t'], onlyMarked: true);
      expect(await store.record('t'), again);
      await store.markRemoving(['t']);
      await store.removeAll(['t'], onlyMarked: true);
      expect(await store.isEmpty(), isTrue);
    });

    test('where the files stay, only an unfinished one loses the place of one '
        'that goes', () async {
      const film = DownloadFile('Skystream/On.mp4');
      const elsewhere = DownloadFile(
        'Skystream/On.mp4',
        root: DownloadRoot.documents,
      );
      final rows = {
        'goes': (DownloadPhase.done, film),
        'goes too': (DownloadPhase.failed, const DownloadFile('B.mp4')),
        'done': (DownloadPhase.done, film),
        'failed': (DownloadPhase.failed, film),
        'other letters': (
          DownloadPhase.paused,
          const DownloadFile('skystream/ON.mp4'),
        ),
        'other root': (DownloadPhase.failed, elsewhere),
        'beside the failed one': (
          DownloadPhase.queued,
          const DownloadFile('B.mp4'),
        ),
        'no phase': (null, film),
      };
      for (final MapEntry(key: id, value: (phase, file)) in rows.entries) {
        await store.save(_record(id, phase: phase, file: file));
      }
      Future<List<String>> placed() async => [
        for (final record in await store.all())
          if (record.file != null) record.taskId,
      ]..sort();

      await store.removeAll(['no such one']);
      expect(await placed(), rows.keys.toList()..sort());
      await store.removeAll(['goes', 'goes too'], filesStay: true);
      expect(await store.all(), hasLength(6));
      expect(await placed(), [
        'beside the failed one',
        'done',
        'no phase',
        'other root',
      ]);
      expect((await store.record('failed'))!.phase, DownloadPhase.failed);
    });

    test('many are marked, brought back and removed at once', () async {
      // More of them than one statement takes, of two titles, and one that
      // stays.
      final ids = [for (var i = 0; i < 1100; i++) 'task $i'];
      for (final (i, id) in ids.indexed) {
        await store.save(_record(id, episode: i.isEven ? 1 : null));
      }
      await store.save(_record('film stays'));
      final lists = listsOf(store);
      await _until(() => lists.length == 1);

      await store.markRemoving(ids);
      await _until(() => lists.length == 2);
      expect(idsOf(lists.last), ['film stays']);
      expect(await store.removing(), hasLength(1100));
      await store.unmark(ids);
      await _until(() => lists.length == 3);
      expect(lists.last, hasLength(1101));
      await store.removeAll(ids);
      await _until(() => lists.length == 4);
      expect(idsOf(lists.last), ['film stays']);

      final titles = await db
          .customSelect('SELECT title FROM download_titles')
          .get();
      expect(titles.map((row) => row.read<String>('title')), ['Sample Film']);
    });

    test('clear() leaves neither a download nor a title', () async {
      await store.save(_record('a', episode: 1));
      await store.save(_record('b'));
      await store.markRemoving(['b']);
      final lists = listsOf(store);
      await _until(() => lists.length == 1);
      await store.clear();
      await _until(() => lists.length == 2);
      expect(lists.last, isEmpty);
      expect(await store.removing(), isEmpty);
      for (final table in ['download_records', 'download_titles']) {
        final left = await db.customSelect('SELECT * FROM $table').get();
        expect(left, isEmpty, reason: table);
      }
      // And the store goes on.
      await store.save(_record('a', episode: 1));
      expect((await store.record('a'))!.title.episodes, hasLength(3));
    });
  });

  group('othersWith', () {
    Future<List<String>> others(
      String path, {
      DownloadRoot? root,
      List<String> except = const [],
    }) async => [
      for (final other in await store.othersWith(
        DownloadFile(path, root: root),
        except: except,
      ))
        other.taskId,
    ];

    test('says how far each is, and how its row spells the file', () async {
      const file = DownloadFile('/d/Skystream/A.mp4');
      const spelled = DownloadFile('/d/Skystream/a.MP4');
      await store.save(_record('done', phase: DownloadPhase.done, file: file));
      await store.save(
        _record('failed', phase: DownloadPhase.failed, file: spelled),
      );
      await store.save(_record('old', phase: null, file: file));
      expect(await store.othersWith(file), [
        (taskId: 'done', phase: DownloadPhase.done, file: file),
        (taskId: 'failed', phase: DownloadPhase.failed, file: spelled),
        (taskId: 'old', phase: null, file: file),
      ]);
    });

    test('names every other download with the same file', () async {
      const path = '/d/Skystream/Sample Anime/S1-E1 Episode 1.mp4';
      const file = DownloadFile(path);
      await store.save(_record('dub', file: file));
      await store.save(_record('sub', file: file));
      await store.save(_record('next', file: const DownloadFile('$path.mkv')));
      await store.save(_record('none'));
      await store.save(
        _record(
          'documents',
          file: const DownloadFile(path, root: DownloadRoot.documents),
        ),
      );
      expect(await others(path), ['dub', 'sub']);
      expect(await others(path, except: ['dub']), ['sub']);
      expect(await others(path, except: ['dub', 'sub', 'next']), isEmpty);
      expect(await others(path, root: DownloadRoot.documents), ['documents']);
      expect(await others('/d/other.mp4'), isEmpty);
    });

    test(
      'names those whose path differs in case alone, on every system',
      () async {
        await store.save(
          _record(
            't',
            file: const DownloadFile(r'C:\Films\Skystream\Élan\É.mp4'),
          ),
        );
        const same = r'c:\films\SKYSTREAM\élan\é.MP4';
        expect(await others(same), ['t']);
        expect(await others(same, except: ['t']), isEmpty);
        // Neither another letter nor a sign that means more to the search.
        for (final path in [
          r'c:\films\skystream\àlan\é.mp4',
          r'c:\films\skystream\_lan\_.mp4',
          r'c:\films\%.mp4',
          r'c:\films\skystream\élan\é.mp',
        ]) {
          expect(await others(path), isEmpty, reason: path);
        }
      },
    );

    test('finds a path with the signs of a search in it', () async {
      const path = r'\\nas\100%_Films\Skystream\a_b\🎬 a_b.mp4';
      await store.save(_record('t', file: const DownloadFile(path)));
      await store.save(
        _record('u', file: DownloadFile(path.replaceAll('_', 'x'))),
      );
      expect(await others(path), ['t']);
      expect(await others(path.toUpperCase()), ['t']);
    });
  });

  test(
    'the rows of a title, and those that are not done, have an index',
    () async {
      Future<String> plan(
        String sql, [
        List<Variable> variables = const [],
      ]) async {
        final rows = await db
            .customSelect('EXPLAIN QUERY PLAN $sql', variables: variables)
            .get();
        return rows.map((row) => row.read<String>('detail')).join('\n');
      }

      expect(
        await plan('SELECT task_id FROM download_records WHERE title_key = ?', [
          const Variable('t'),
        ]),
        contains('USING INDEX download_records_key'),
      );
      expect(
        await plan(
          "SELECT task_id FROM download_records WHERE phase <> 'done'",
        ),
        contains('USING INDEX download_records_unfinished'),
      );
      // As DownloadRecordStore.isAnyToGoOn asks at every start of the app.
      expect(
        await plan(
          "SELECT 1 FROM download_records WHERE phase <> 'done' "
          "AND phase IN ('queued', 'starting', 'running', 'waiting') "
          'AND removing = 0 LIMIT 1',
        ),
        contains('USING INDEX download_records_unfinished'),
      );
    },
  );
}
