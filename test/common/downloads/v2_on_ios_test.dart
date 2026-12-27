// Plan 5B, 5B-R19 and R21: what v2 had begun to download on iOS becomes ours
// where the system doesn't run it any more. On the real disk, with the store
// over a database in memory.
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, DownloadProblem, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show
        DownloadFile,
        DownloadLink,
        DownloadRecord,
        DownloadRoot,
        V2DownloadFolders;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/saved_files.dart'
    show DownloadFolders;
import 'package:skystream/common/downloads/v2_on_ios.dart';
import 'package:skystream/common/downloads/v2_tasks.dart' show V2Tasks;

import 'support/download_bench.dart' show BenchSites;
import 'support/saved_device.dart';

final _began = DateTime.utc(2026, 12, 1);

/// An iPhone that v2 was used on.
class _Phone {
  final device = SavedDevice();
  final sites = BenchSites()
    ..cookies['cdn.films.example'] = {'check': 'made-up'};
  final running = <String>{};
  final kept = <String, int>{};
  bool importIsDone = true;

  late final String documents = p.join(device.root.path, 'Documents');
  late final String support = p.join(device.root.path, 'Library', 'Support');

  late final folders = V2DownloadFolders(
    support: support,
    downloads: [documents],
    documents: documents,
    operatingSystem: 'ios',
  );

  /// What the system does while it is asked how much it has kept of one.
  void Function()? meanwhile;
  DateTime? installedAt;

  /// Those that the system was to stop.
  final stopped = <String>[];

  Future<void> take() => v2.take();

  late final v2 = V2OnIos(
    store: device.store,
    importIsDone: () => importIsDone,
    folders: () async => folders,
    saved: () async => DownloadFolders(documents: documents, usual: documents),
    running: () async => running,
    bytesOf: (id) async {
      meanwhile?.call();
      return kept[id];
    },
    pauseThere: (id) async {
      stopped.add(id);
      running.remove(id);
    },
    installedAt: () async => installedAt,
    secondLook: const Duration(milliseconds: 20),
    sites: sites,
  );

  /// The film of [begun]'s title has come.
  void arrives([String title = 'Sample Film']) =>
      File(p.join(documents, 'Skystream', title, '$title.mp4'))
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(300000, 1));

  /// One of v2's downloads, as the import has left it.
  Future<void> begun(
    String id, {
    DownloadPhase phase = DownloadPhase.queued,
    String title = 'Sample Film',
    Object? address,
    String? into,
  }) async {
    // With a folder of the person's own v2 gave a full path, from the root.
    final folder = p.join(into ?? '', 'Skystream', title);
    final task = {
      'taskId': id,
      'url': address ?? 'https://cdn.films.example/$id',
      'headers': {'Cookie': 'login=made-up; check=old'},
      'filename': '$title.mp4',
      'directory': into == null ? folder : p.relative(folder, from: '/'),
      'baseDirectory': into == null ? 0 : 4,
      'creationTime': _began.millisecondsSinceEpoch,
    };
    File(p.join(support, 'backgroundDownloaderTaskRecords', id))
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({...task, 'status': 1}));
    await device.store.save(
      DownloadRecord.of(
        taskId: id,
        item: MultimediaItem(
          title: title,
          url: 'https://films.example/watch/$id',
          posterUrl: '',
        ),
        createdAtMs: _began.millisecondsSinceEpoch,
        phase: phase,
        problem: phase == DownloadPhase.failed ? DownloadProblem.other : null,
        file: into == null
            ? DownloadFile(
                p.join(folder, '$title.mp4'),
                root: DownloadRoot.documents,
              )
            : DownloadFile(p.join(folder, '$title.mp4')),
        link: DownloadLink({
          'v2': {'task': task, 'size': 300000},
        }),
      ),
    );
  }

  /// What the idle app does.
  Future<void> cleanUp({bool isAllRead = true, String system = 'ios'}) =>
      cleanUpV2OnIos(
        tasks: V2Tasks(
          importIsDone: () => importIsDone,
          support: () => Directory(support),
          system: system,
          end: (_) => fail('The system goes on with them.'),
        ),
        store: device.store,
        isAllRead: () async => isAllRead,
      );

  /// The record of [id], or null when there is none.
  Map<String, Object?>? record(String id) {
    final file = File(p.join(support, 'backgroundDownloaderTaskRecords', id));
    if (!file.existsSync()) return null;
    return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  }

  Future<DownloadRecord> row(String id) async =>
      (await device.store.record(id))!;

  Future<List<String>> get waiting async => [
    for (final row in await device.store.waitingForV2()) row.taskId,
  ];
}

void main() {
  late _Phone phone;
  setUp(() => phone = _Phone());

  test('a paused one keeps its id, and has our link and how much there is', () async {
    await phone.begun('71', phase: DownloadPhase.paused);
    phone.kept['71'] = 200000;
    await phone.take();

    final row = await phone.row('71');
    expect(row.phase, DownloadPhase.paused);
    expect((row.totalBytes, row.receivedBytes), (300000, 200000));
    final link = SavedLink.read(row.link)!;
    expect('${link.address}', 'https://cdn.films.example/71');
    expect(link.headers, {'Cookie': 'login=made-up'});
    // Without an ending, as ours: the film gets it when it has come. Below the
    // documents, whose own place changes.
    expect(row.file?.root, DownloadRoot.documents);
    expect(row.file?.path, 'Skystream/Sample Film/Sample Film');
    // The system's part is found by what the package has written down.
    expect(
      File(p.join(phone.support, 'backgroundDownloaderTaskRecords', '71'))
          .existsSync(),
      isTrue,
    );
  });

  test('one that the system runs stays as it is', () async {
    await phone.begun('71');
    await phone.begun('72', title: 'Another Film');
    phone.running.add('71');
    await phone.take();
    expect(await phone.waiting, ['71']);
    // Nobody heard how that one ended, and it goes on.
    expect((await phone.row('72')).phase, DownloadPhase.queued);
  });

  test('two of one name get a place each', () async {
    await phone.begun('71');
    await phone.begun('72');
    await phone.take();
    expect({
      for (final id in ['71', '72']) (await phone.row(id)).file?.path,
    }, hasLength(2));
  });

  for (final (into, now) in [
    ('/storage/emulated/0/Films', 'Skystream'),
    (
      '/private/var/mobile/Containers/Data/Application/A1/Documents/Films',
      'Films/Skystream',
    ),
  ]) {
    test('one that v2 was to save in $into goes to the app\'s own files, with '
        'what the system has of it', () async {
      await phone.begun('71', into: into);
      await phone.begun('72', title: 'Another Film', into: into, address: 5);
      phone.kept['71'] = 200000;
      await phone.take();
      final row = await phone.row('71');
      expect(row.phase, DownloadPhase.queued);
      expect(
        row.file,
        DownloadFile(
          '$now/Sample Film/Sample Film',
          root: DownloadRoot.documents,
        ),
      );
      expect((row.totalBytes, row.receivedBytes), (300000, 200000));
      expect(await phone.waiting, isEmpty);
    });
  }

  test('one that has arrived is done', () async {
    await phone.begun('71');
    phone.arrives();
    await phone.take();
    expect((await phone.row('71')).phase, DownloadPhase.done);
  });

  test('one that ended while the app was dead is waited for: iOS hands it over '
      'a moment later', () async {
    await phone.begun('71');
    // After the first look at the disk.
    phone.meanwhile = phone.arrives;
    await phone.take();
    expect((await phone.row('71')).phase, DownloadPhase.done);
  });

  test('what came with a backup from another phone waits for the '
      'person', () async {
    await phone.begun('71');
    await phone.begun('72', title: 'Another Film', phase: DownloadPhase.failed);
    phone.installedAt = _began.add(const Duration(days: 1));
    await phone.take();
    expect(await phone.waiting, isEmpty);
    expect((await phone.row('71')).phase, DownloadPhase.paused);
    expect((await phone.row('72')).phase, DownloadPhase.failed);
  });

  test('a Pause stops one that still runs, and it is ours then', () async {
    await phone.begun('71', phase: DownloadPhase.running);
    await phone.begun('72', title: 'Another Film');
    phone.running.addAll(['71', '72']);
    phone.kept['71'] = 100000;
    await phone.v2.pause('71');
    expect(phone.stopped, ['71']);
    expect(await phone.waiting, ['72']);
    final row = await phone.row('71');
    expect((row.phase, row.receivedBytes), (DownloadPhase.paused, 100000));

    // Its last bytes came before the order.
    phone.arrives('Another Film');
    await phone.v2.pause('72');
    expect((await phone.row('72')).phase, DownloadPhase.done);
  });

  test('one that nobody can read asks for another link', () async {
    await phone.begun('71', address: 5);
    await phone.take();
    expect(await phone.waiting, isEmpty);
    expect((await phone.row('71')).link, isNull);
  });

  test('nothing is taken before the import is done, or when the system gives '
      'no answer', () async {
    await phone.begun('71');
    phone.importIsDone = false;
    await phone.take();
    expect(await phone.waiting, ['71']);

    await V2OnIos(
      store: phone.device.store,
      importIsDone: () => true,
      folders: () async => phone.folders,
      saved: phone.device.files.folders,
      running: () async => throw StateError('made up'),
      bytesOf: (_) async => null,
    ).take();
    expect(await phone.waiting, ['71']);
  });

  group("v2's records", () {
    /// One that the package has written of a film.
    Future<void> put(String id, {required int status}) async {
      await phone.begun(id, title: 'Film $id');
      File(p.join(phone.support, 'backgroundDownloaderTaskRecords', id))
          .writeAsStringSync(
            jsonEncode({
              ...phone.record(id)!,
              'taskType': 'DownloadTask',
              'status': status,
            }),
          );
    }

    test('lose their links once none of its downloads waits any more: the '
        'finished ones stay, the others go', () async {
      await put('71', status: 1);
      await put('72', status: 1);
      phone.arrives('Film 71');
      // An earlier try for the same film. It isn't in our list.
      File(p.join(phone.support, 'backgroundDownloaderTaskRecords', '73'))
          .writeAsStringSync(
            jsonEncode({...phone.record('71')!, 'taskId': '73', 'status': 2}),
          );
      final before = phone.record('71');
      await phone.cleanUp();
      expect(phone.record('71'), before, reason: 'it says how it stands');

      await phone.take();
      expect(await phone.waiting, isEmpty);
      await phone.cleanUp(isAllRead: false);
      expect(phone.record('71'), before, reason: 'nobody else has read it');
      await phone.cleanUp(system: 'android');
      expect(phone.record('71'), before, reason: 'the take-over does it there');

      await phone.cleanUp();
      final now = phone.record('71')!;
      expect((now['status'], now['progress']), (2, 1.0));
      expect(now['filename'], 'Film 71.mp4');
      expect(
        '$now',
        isNot(anyOf(contains('films.example'), contains('Cookie'))),
      );
      for (final id in ['72', '73']) {
        expect(phone.record(id), isNull);
      }
    });

    test(
      'stay while one is being removed, whose task has to be ended',
      () async {
        await put('71', status: 1);
        await phone.device.store.markRemoving(['71']);
        final before = phone.record('71');
        await phone.cleanUp();
        expect(phone.record('71'), before);
      },
    );
  });
}
