import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

// What a look at the disk writes, for all the records it was for at once
// (plan 5A, R4), and which of v2's wait for such a look.

void main() {
  late AppDatabase db;
  late DownloadRecordStore store;

  setUp(() {
    db = AppDatabase.memory();
    store = DownloadRecordStore(db);
  });
  tearDown(() => db.close());

  final ofV2 = DownloadLink(const {
    'v2': {
      'task': {'taskId': 'made up', 'url': 'https://films.example/a'},
    },
  });

  Future<void> save(
    String taskId, {
    DownloadPhase? phase = DownloadPhase.done,
    DownloadLink? link,
    int? bytes,
  }) => store.save(
    DownloadRecord.of(
      taskId: taskId,
      item: MultimediaItem(
        title: 'Film $taskId',
        url: 'https://films.example/$taskId',
        posterUrl: '',
      ),
      createdAtMs: 1000,
      phase: phase,
      problem: phase == DownloadPhase.failed ? DownloadProblem.other : null,
      file: DownloadFile('/films/$taskId.mp4'),
      totalBytes: bytes,
      receivedBytes: bytes,
      link: link,
    ),
  );

  Future<Map<String, (int?, int?)>> sizes() async => {
    for (final record in await store.all())
      record.taskId: (record.totalBytes, record.receivedBytes),
  };

  V2Arrival arrivalOf(
    String taskId, {
    int bytes = 300,
    List<String> writtenOver = const [],
  }) => (
    taskId: taskId,
    file: DownloadFile('/films/$taskId.mkv'),
    path: '/films/$taskId.mkv',
    bytes: bytes,
    writtenAtMs: 7000,
    writtenOver: writtenOver,
  );

  test('of the finished ones, those that still have a link are the ones that '
      'miss a subtitle', () async {
    final link = DownloadLink(const {'address': 'https://films.example'});
    await save('misses', link: link);
    await save('misses too', link: link);
    await save('has all');
    await save('runs', phase: DownloadPhase.running, link: link);
    await save('goes', link: link);
    await store.markRemoving(['goes']);
    expect(await store.finishedWithLink(), ['misses', 'misses too']);
    await store.setLink('misses', null);
    expect(await store.finishedWithLink(), ['misses too']);
  });

  test('of those that are to go on it knows the links, and which have '
      'none', () async {
    final link = DownloadLink(const {'address': 'https://films.example'});
    const goesOn = {
      DownloadPhase.queued,
      DownloadPhase.starting,
      DownloadPhase.running,
      DownloadPhase.waiting,
    };
    for (final phase in DownloadPhase.values) {
      await save('$phase', phase: phase, link: link);
      await save('$phase, none', phase: phase);
    }
    await save('goes', phase: DownloadPhase.queued);
    await store.markRemoving(['goes']);
    final links = await store.linksToGoOn();
    expect(
      {for (final MapEntry(:key, :value) in links.entries) key: value?.json},
      {
        for (final phase in goesOn) ...{
          '$phase': link.json,
          '$phase, none': null,
        },
      },
    );
  });

  for (final phase in DownloadPhase.values) {
    final goesOn = switch (phase) {
      DownloadPhase.queued ||
      DownloadPhase.starting ||
      DownloadPhase.running ||
      DownloadPhase.waiting => true,
      DownloadPhase.paused ||
      DownloadPhase.failed ||
      DownloadPhase.done => false,
    };
    test('${goesOn ? 'any' : 'nothing'} is to go on when one is '
        '${phase.name}, and nothing once it is being removed', () async {
      expect(await store.isAnyToGoOn(), isFalse, reason: 'none at all');
      await save('of old', phase: null);
      expect(await store.isAnyToGoOn(), isFalse, reason: 'nobody knows how');
      await save('it', phase: phase);
      expect(await store.isAnyToGoOn(), goesOn);
      await store.markRemoving(['it']);
      expect(await store.isAnyToGoOn(), isFalse);
    });
  }

  test('300 sizes give one new list', () async {
    for (var i = 0; i < 300; i++) {
      await save('$i', bytes: i.isEven ? 1 : null);
    }
    final lists = <List<DownloadRow>>[];
    final subscription = store.watchList().listen(lists.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue(times: 200);
    expect(lists, hasLength(1));

    await store.setSizes({for (var i = 0; i < 300; i++) '$i': 1000 + i});
    await pumpEventQueue(times: 200);
    expect(lists, hasLength(2));
    expect(
      {for (final row in lists.last) row.taskId: row.totalBytes},
      {for (var i = 0; i < 300; i++) '$i': 1000 + i},
    );
    expect((await sizes())['7'], (1007, 1007));
  });

  test('a size is only written for one that is still done', () async {
    await save('done');
    await save('again', bytes: 5);
    await store.setState('again', DownloadPhase.queued);
    await save('going', bytes: 5);
    await store.markRemoving(['going']);

    await store.setSizes({'done': 9, 'again': 9, 'going': 9, 'gone': 9});
    expect(await sizes(), {'done': (9, 9), 'again': (5, 5)});
    await store.unmark(['going']);
    expect((await sizes())['going'], (5, 5));
    await store.setSizes(const {});
  });

  test("v2's that aren't done wait for its downloader, and no other", () async {
    await save('queued', phase: DownloadPhase.queued, link: ofV2);
    await save('failed', phase: DownloadPhase.failed, link: ofV2);
    await save('paused', phase: DownloadPhase.paused, link: ofV2);
    await save('done');
    await save('no link', phase: DownloadPhase.queued);
    await save('without a phase', phase: null);
    await save(
      'ours',
      phase: DownloadPhase.queued,
      link: DownloadLink(const {
        'url': 'https://films.example/?a={"v2":1}',
        'v2': null,
      }),
    );
    await save('going', phase: DownloadPhase.queued, link: ofV2);
    await store.markRemoving(['going']);
    await save('damaged', phase: DownloadPhase.queued, link: ofV2);
    await db.customStatement(
      "UPDATE download_records SET link_json = '{\"v2\":{' "
      "WHERE task_id = 'damaged'",
    );

    final waiting = await store.waitingForV2();
    expect(
      {for (final it in waiting) it.taskId: it.hasFailed},
      {'queued': false, 'failed': true, 'paused': false},
    );
    expect(waiting.first.link, ofV2);
  });

  test('one that has arrived is finished, with its file, its size and its '
      'time, and without its link', () async {
    for (final phase in [DownloadPhase.queued, DownloadPhase.failed]) {
      await save(phase.name, phase: phase, link: ofV2);
    }
    final lists = <List<DownloadRow>>[];
    final subscription = store.watchList().listen(lists.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue(times: 50);

    await store.finishArrived([arrivalOf('queued'), arrivalOf('failed')]);
    await pumpEventQueue(times: 50);
    expect(lists, hasLength(2), reason: 'one new list for both');
    for (final record in await store.all()) {
      expect(
        (
          record.phase,
          record.problem,
          record.file,
          record.totalBytes,
          record.receivedBytes,
          record.finishedAtMs,
          record.link,
        ),
        (
          DownloadPhase.done,
          null,
          DownloadFile('/films/${record.taskId}.mkv'),
          300,
          300,
          7000,
          null,
        ),
      );
    }
    expect(await store.waitingForV2(), isEmpty);
  });

  test('one that something has happened to since the look stays as it is, and '
      'the others are finished', () async {
    await save('waits', phase: DownloadPhase.queued, link: ofV2);
    await save('going', phase: DownloadPhase.queued, link: ofV2);
    await store.markRemoving(['going']);
    await save('done already', bytes: 5);
    await save('gone', phase: DownloadPhase.queued, link: ofV2);
    await store.remove('gone');
    await save('taken over', phase: DownloadPhase.queued, link: ofV2);
    await store.setLink(
      'taken over',
      DownloadLink(const {'url': 'https://films.example/a'}),
    );

    await store.finishArrived([
      for (final id in ['going', 'done already', 'gone', 'taken over', 'waits'])
        arrivalOf(id),
    ]);
    await store.unmark(['going']);
    expect(
      {for (final record in await store.all()) record.taskId: record.phase},
      {
        'waits': DownloadPhase.done,
        'going': DownloadPhase.queued,
        'done already': DownloadPhase.done,
        'taken over': DownloadPhase.queued,
      },
    );
    expect((await sizes())['done already'], (5, 5));
  });

  test("one of v2's that we go on with has our link, its place and how far it "
      'is, and is as it was: queued, failed or paused', () async {
    final link = DownloadLink(const {'address': 'https://films.example/a'});
    Future<bool> take(String id, {bool isPaused = false}) => store.takeOver(
      id,
      link: link,
      file: const DownloadFile('/films/a'),
      totalBytes: 300,
      receivedBytes: 100,
      isPaused: isPaused,
    );
    const phases = [
      DownloadPhase.queued,
      DownloadPhase.failed,
      DownloadPhase.paused,
    ];
    for (final phase in phases) {
      await save(phase.name, phase: phase, link: ofV2);
      expect(await take(phase.name), isTrue);
      final record = (await store.record(phase.name))!;
      expect(
        (record.phase, record.problem, record.link, record.file?.path),
        (
          phase,
          phase == DownloadPhase.failed ? DownloadProblem.other : null,
          link,
          '/films/a',
        ),
      );
      expect((record.totalBytes, record.receivedBytes), (300, 100));
      expect(await take(phase.name), isFalse, reason: 'it is ours by now');
    }
    expect(await store.waitingForV2(), isEmpty);

    await save('of a backup', phase: DownloadPhase.queued, link: ofV2);
    expect(await take('of a backup', isPaused: true), isTrue);
    expect((await store.record('of a backup'))?.phase, DownloadPhase.paused);
  });

  test('one that has come, that is being removed or that is gone is not taken '
      'over', () async {
    await save('done already', bytes: 5);
    await save('going', phase: DownloadPhase.queued, link: ofV2);
    await store.markRemoving(['going']);
    for (final id in ['done already', 'going', 'nowhere']) {
      expect(
        await store.takeOver(
          id,
          link: null,
          file: const DownloadFile('/films/a'),
          totalBytes: null,
          receivedBytes: null,
        ),
        isFalse,
        reason: id,
      );
    }
    expect((await store.record('done already'))?.file?.path, endsWith('.mp4'));
    expect((await store.removing()).single.holdsV2Task, isTrue);
  });

  test('one that was written over another takes its file: that one stays done, '
      'without a file, unless it was fetched anew since', () async {
    await save('a', phase: DownloadPhase.queued, link: ofV2);
    for (final (id, atMs) in [('over', 3000), ('anew', 8000)]) {
      await save(id, phase: DownloadPhase.queued);
      await store.finish(
        id,
        file: const DownloadFile('/films/a.mkv'),
        atMs: atMs,
        bytes: 5,
      );
    }
    await store.finishArrived([
      arrivalOf('a', writtenOver: ['over', 'anew']),
    ]);
    (DownloadPhase?, String?, int?) told(DownloadRecord? record) =>
        (record?.phase, record?.file?.path, record?.totalBytes);
    const done = DownloadPhase.done;
    expect(told(await store.record('a')), (done, '/films/a.mkv', 300));
    expect(told(await store.record('over')), (done, null, 5));
    expect(told(await store.record('anew')), (done, '/films/a.mkv', 5));
  });

  test('the state of one from before schema 4 is written only while it has '
      'none', () async {
    Future<void> settle(String taskId) async => store.saveState(
      DownloadRecord.of(
        taskId: taskId,
        item: MultimediaItem(
          title: 'Film $taskId',
          url: 'https://films.example/$taskId',
          posterUrl: '',
        ),
        createdAtMs: 1000,
        phase: DownloadPhase.done,
        file: const DownloadFile('/films/found.mkv'),
        totalBytes: 9,
      ),
    );
    for (final id in ['old', 'known', 'going', 'gone']) {
      await save(id, phase: null);
    }
    expect(await store.hasOldOf('Film old'), isTrue);
    expect(await store.hasOldOf('Film none'), isFalse);
    await store.setState('known', DownloadPhase.queued);
    await store.markRemoving(['going']);
    await store.remove('gone');
    for (final id in ['old', 'known', 'going', 'gone']) {
      await settle(id);
      expect(await store.hasOldOf('Film $id'), isFalse);
    }
    await store.unmark(['going']);
    expect(
      {for (final record in await store.all()) record.taskId: record.phase},
      {'old': DownloadPhase.done, 'known': DownloadPhase.queued, 'going': null},
    );
    expect(await db.select(db.downloadTitles).get(), hasLength(3));
  });
}
