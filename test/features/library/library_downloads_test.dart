// Plan 5A, task 5A-9 (5A-R4, 5A-R7 and 5A-R8): what feeds Library's Downloads,
// over the real store, on a database in memory, with made-up answers of the
// disk.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, MultimediaContentType;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/saved_rows.dart';
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/library_downloads.dart';

import '../../support/first_profile.dart';

const _show = 'https://made.test/show';

/// The disk, whose looks are answered by the case, one after the other.
final class _Disk extends Fake implements SavedRows {
  final List<List<String>> asked = [];
  final List<Completer<Map<String, FileLook>>> answers = [];

  @override
  Future<Map<String, FileLook>> look(Iterable<DownloadRow> rows) {
    asked.add([for (final row in rows) row.taskId]);
    answers.add(Completer());
    return answers.last.future;
  }
}

DownloadRecord _record(
  String task, {
  int episode = 1,
  DownloadPhase phase = DownloadPhase.done,
  int created = 0,
  int? finished,
}) => DownloadRecord(
  taskId: task,
  title: DownloadTitle(
    url: _show,
    title: 'A show',
    posterUrl: '',
    contentType: MultimediaContentType.series,
  ),
  episode: DownloadEpisode(name: '', url: '', season: 1, episode: episode),
  createdAtMs: created,
  key: (title: _show, episode: '1:$episode:none'),
  phase: phase,
  totalBytes: 10,
  receivedBytes: 1,
  finishedAtMs: phase == DownloadPhase.done ? finished ?? created : null,
);

final class _Case {
  _Case() {
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
  }

  final db = AppDatabase(NativeDatabase.memory());
  final disk = _Disk();
  late final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      firstProfileOpen,
      dataReadyProvider.overrideWith((ref) => Future<void>.value()),
      savedRowsProvider.overrideWithValue(disk),
    ],
  );

  DownloadRecordStore get store => container.read(downloadRecordStoreProvider);

  /// The list as it is now, null while it isn't there.
  DownloadsList? get list => container.read(downloadsListProvider).value;

  Map<String, FileLook> get looks => {
    for (final MapEntry(key: task, value: (:look, finishedAtMs: _))
        in container.read(downloadLooksProvider).entries)
      task: look,
  };

  /// Watches the list, as a tab that shows does.
  void watchList() => container.listen(downloadsListProvider, (_, _) {});

  /// Watches the disk, as a tab that shows does, until the answer is called.
  void Function() watchDisk() =>
      container.listen(downloadLooksWhileShownProvider, (_, _) {}).close;

  /// Waits until [isSo], and fails after ten seconds.
  Future<void> until(bool Function() isSo, String what) async {
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (!isSo()) {
      if (DateTime.now().isAfter(end)) fail('it never came: $what');
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }
}

FileThere _there(int bytes) =>
    FileThere(path: '/x', bytes: bytes, changedAtMs: 0);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  void go(List<AppLifecycleState> states) =>
      states.forEach(binding.handleAppLifecycleStateChanged);

  /// Sends the app to the background, and brings it back.
  void leaveApp() => go([AppLifecycleState.inactive, AppLifecycleState.hidden]);
  void comeBack() =>
      go([AppLifecycleState.inactive, AppLifecycleState.resumed]);

  tearDown(comeBack);

  test('the list is made again for a change that shows, and not for how much '
      'of a download has arrived, which its row hears', () async {
    final c = _Case();
    await c.store.save(_record('a', phase: DownloadPhase.running));
    c.watchList();
    int? received() =>
        c.container.read(downloadRowsByIdProvider)['a']?.receivedBytes;
    c.container.listen(downloadRowsByIdProvider, (_, _) {});
    await c.until(() => c.list != null, 'the list');
    final before = c.list;
    expect(before!.first, 'task:a');

    await c.store.setSize('a', totalBytes: 20, receivedBytes: 5);
    await c.until(() => received() == 5, 'what has arrived');
    expect(c.list, same(before));

    await c.store.save(_record('b', episode: 2));
    await c.until(() => c.list!.first == 'show:$_show', 'the card');
  });

  test('the disk is looked at once the list is there, never holds it up, and '
      "isn't looked at again for the sizes it wrote", () async {
    final c = _Case()
      ..watchList()
      ..watchDisk();
    await c.until(() => c.list != null, 'the empty list');
    expect(c.disk.asked, isEmpty);
    await c.store.save(_record('a'));
    await c.until(() => !c.list!.isEmpty, 'the row');
    unawaited(c.container.read(downloadLooksProvider.notifier).look());
    expect(c.disk.asked, [
      ['a'],
    ]);
    expect(
      c.list!['head:downloaded'],
      const DownloadedHead(bytes: 10),
      reason: 'what is stored shows meanwhile',
    );

    c.disk.answers.single.complete({'a': _there(12)});
    await c.store.setSize('a', totalBytes: 12, receivedBytes: 12);
    await c.until(
      () => c.list!['head:downloaded'] == const DownloadedHead(bytes: 12),
      'the size on the disk',
    );
    await pumpEventQueue();
    expect(c.disk.asked, hasLength(1));
  });

  test('the disk is looked at when the tab opens and when the app comes back, '
      'and not once the tab is left', () async {
    final c = _Case();
    await c.store.save(_record('a'));
    c.watchList();
    await c.until(() => c.list != null, 'the list');

    final leave = c.watchDisk();
    await c.until(() => c.disk.asked.length == 1, 'the first look');
    c.disk.answers.last.complete(const {'a': FileOutOfReach()});
    await c.until(() => c.looks.isNotEmpty, 'its answer');

    leaveApp();
    await pumpEventQueue();
    expect(c.disk.asked, hasLength(1));
    comeBack();
    await c.until(() => c.disk.asked.length == 2, 'the second look');
    expect(c.looks, const {
      'a': FileOutOfReach(),
    }, reason: 'the last answer stands until the next one');
    c.disk.answers.last.complete({'a': _there(5)});
    await c.until(() => c.looks['a'] == _there(5), 'its answer');

    leave();
    await c.container.pump();
    leaveApp();
    comeBack();
    await pumpEventQueue();
    expect(c.disk.asked, hasLength(2));
    expect(c.looks['a'], _there(5));
  });

  test('looks asked for while one runs are one more after it, and one that '
      'fails changes nothing', () async {
    final c = _Case();
    await c.store.save(_record('a'));
    c.watchList();
    await c.until(() => c.list != null, 'the list');
    final disk = c.container.read(downloadLooksProvider.notifier);
    final all = [disk.look(), disk.look(), disk.look()];
    expect(c.disk.asked, hasLength(1));
    c.disk.answers.last.complete(const {'a': FileGone()});
    await c.until(() => c.disk.asked.length == 2, 'the look after it');
    c.disk.answers.last.completeError(Exception('made up'));
    await Future.wait(all);
    expect(c.disk.asked, hasLength(2));
    expect(c.looks, const {'a': FileGone()});
  });

  test('what Play found is on the row at once', () async {
    final c = _Case();
    await c.store.save(_record('a'));
    c.watchList();
    await c.until(() => c.list != null, 'the list');
    c.container
        .read(downloadLooksProvider.notifier)
        .note('a', const FileOutOfReach());
    expect(
      (c.list!['task:a']! as DownloadEntry).stand,
      DownloadStand.outOfReach,
    );
  });

  test('what Play found while a look ran is newer than its answer, and the '
      'next look is newer again', () async {
    final c = _Case();
    await c.store.save(_record('a'));
    await c.store.save(_record('b', episode: 2));
    c.watchList();
    await c.until(() => c.list?.tasks.length == 2, 'the list');
    final disk = c.container.read(downloadLooksProvider.notifier);
    final first = disk.look();
    disk.note('a', const FileGone());
    c.disk.answers.last.complete({'a': _there(5), 'b': _there(6)});
    await first;
    expect(c.looks, {'a': const FileGone(), 'b': _there(6)});
    final second = disk.look();
    c.disk.answers.last.complete({'a': _there(5), 'b': _there(6)});
    await second;
    expect(c.looks, {'a': _there(5), 'b': _there(6)});
  });

  for (final (what, answered) in [
    ('the disk said it', false),
    ('Play found it', true),
  ]) {
    test('a film that was gone and is saved again is there, also when nobody '
        'watched while it came: $what', () async {
      final c = _Case();
      await c.store.save(_record('a', finished: 5));
      c.watchList();
      await c.until(() => c.list != null, 'the list');
      DownloadStand? stand() => (c.list?['task:a'] as DownloadEntry?)?.stand;
      final disk = c.container.read(downloadLooksProvider.notifier);
      if (answered) {
        disk.note('a', const FileGone());
      } else {
        final look = disk.look();
        c.disk.answers.last.complete(const {'a': FileGone()});
        await look;
      }
      expect(stand(), DownloadStand.gone);

      // The same record in one go, as its row is after a page over Library.
      await c.store.save(_record('a', finished: 9));
      await c.until(
        () => stand() == DownloadStand.completed,
        'the film that came',
      );
      expect(c.list!['head:downloaded'], const DownloadedHead(bytes: 10));

      final next = disk.look();
      c.disk.answers.last.complete(const {'a': FileGone()});
      await next;
      expect(stand(), DownloadStand.gone, reason: 'a new answer counts');
    });
  }

  test('an answer that was asked for before the film came again says nothing '
      'of it', () async {
    final c = _Case();
    await c.store.save(_record('a', finished: 5));
    c.watchList();
    await c.until(() => c.list != null, 'the list');
    final look = c.container.read(downloadLooksProvider.notifier).look();
    await c.store.save(_record('a', finished: 9));
    await c.until(
      () => c.container.read(downloadRowsByIdProvider)['a']?.finishedAtMs == 9,
      'the film that came',
    );
    c.disk.answers.last.complete(const {'a': FileGone()});
    await look;
    expect(
      (c.list!['task:a']! as DownloadEntry).stand,
      DownloadStand.completed,
    );
  });

  test("the answer for one of v2's counts, though the look itself makes it a "
      'finished one', () async {
    final c = _Case();
    await c.store.save(_record('a', phase: DownloadPhase.paused));
    c.watchList();
    await c.until(() => c.list != null, 'the list');
    final look = c.container.read(downloadLooksProvider.notifier).look();
    // What SavedRows writes meanwhile: finished when its file was.
    await c.store.save(_record('a', finished: 7));
    c.disk.answers.last.complete(const {'a': FileOutOfReach()});
    await look;
    await c.until(
      () =>
          (c.list!['task:a'] as DownloadEntry?)?.stand ==
          DownloadStand.outOfReach,
      'the answer',
    );
  });

  test('a show stays open or closed as it was left, with nobody '
      'watching', () async {
    final c = _Case();
    await c.store.save(_record('a'));
    await c.store.save(_record('b', episode: 2));
    c.watchList();
    await c.until(() => c.list != null, 'the list');
    void toggle() => c.container.read(openShowsProvider.notifier).toggle(_show);

    expect(c.list!['task:a'], isNull);
    toggle();
    expect(c.list!['task:a'], isNotNull);
    await c.container.pump();
    expect(c.container.read(openShowsProvider), {_show});
    toggle();
    expect(c.list!['task:a'], isNull);
  });

  test('a list that cannot be read says so, and is asked for again', () async {
    var asked = 0;
    final answers = [
      Stream<List<DownloadRow>>.error(Exception('made up')),
      Stream.value(const <DownloadRow>[]),
    ];
    final c = _Case();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(c.db),
        firstProfileOpen,
        dataReadyProvider.overrideWith((ref) => Future<void>.value()),
        libraryDownloadsProvider.overrideWith((ref) => answers[asked++]),
      ],
    );
    addTearDown(container.dispose);
    container.listen(downloadsListProvider, (_, _) {});
    await c.until(
      () => container.read(downloadsListProvider).hasError,
      'the failure',
    );
    container.invalidate(libraryDownloadsProvider);
    await c.until(
      () => container.read(downloadsListProvider).value?.isEmpty ?? false,
      'the empty list',
    );
    expect(container.read(downloadsListProvider).hasError, isFalse);
  });
}
