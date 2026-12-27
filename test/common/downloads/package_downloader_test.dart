// What stands between the package background_downloader and iOS's executor (plan
// 5B, R21): what is kept of its parts, and what its news are taken for. That the
// package does what is said of it here is seen on the real system
// (`integration_test/library/ios_downloads_test.dart`).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/services.dart' show PlatformException, Uint8List;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/downloads/package_downloader.dart';
import 'package:skystream/common/downloads/package_executor.dart';

void main() {
  DownloadTask task(String id, {String group = 'skystream-v3'}) => DownloadTask(
    taskId: id,
    url: 'http://127.0.0.1/$id',
    filename: '$id.part',
    group: group,
    metaData: '7',
  );

  group('what is kept', () {
    late Directory container;
    late Directory support;
    late KeptParts kept;

    setUp(() async {
      container = await Directory.systemTemp.createTemp('kept_parts_');
      support = Directory(
        p.join(container.path, 'Library', 'Application Support'),
      );
      await support.create(recursive: true);
      kept = KeptParts(support);
    });
    tearDown(() => container.delete(recursive: true));

    /// What iOS gives for a part: a list of its own, with the name of the file.
    ResumeData resume(String id, String file) => ResumeData(
      task(id),
      base64Encode(
        latin1.encode(
          'bplist00 NSURLSessionResumeInfoTempFileName\u00ff $file',
        ),
      ),
    );

    File arrived(String folder, String name, int bytes) =>
        File(p.join(container.path, folder, name))
          ..createSync(recursive: true)
          ..writeAsBytesSync(List.filled(bytes, 1));

    test('outlives the package, which forgets a part with every end', () async {
      await kept.storeResumeData(resume('1', 'CFNetworkDownload_aB3.tmp'));
      await kept.removeResumeData('1');
      await kept.removeResumeData(null);
      expect((await kept.retrieveResumeData('1'))?.taskId, '1');
      expect(await kept.retrieveAllResumeData(), hasLength(1));
      await kept.release('1');
      expect(await kept.retrieveResumeData('1'), isNull);
    });

    test('is on the disk before the package goes on, which waits for no '
        'write', () async {
      final part = resume('1', 'CFNetworkDownload_x.tmp');
      kept.storeResumeData(part).ignore();
      kept.storePausedTask(task('1')).ignore();
      File at(String folder) => File(p.join(support.path, folder, '1'));
      expect(at(KeptParts.folders.first).existsSync(), isTrue);
      expect(at(KeptParts.folders.last).existsSync(), isTrue);
      kept.removePausedTask('1').ignore();
      expect(at(KeptParts.folders.last).existsSync(), isFalse);
      // Killed now, before anybody has asked for it: the next start has it.
      final next = KeptParts(support);
      expect((await next.retrieveResumeData('1'))?.data, part.data);
    });

    test('that one is paused goes when it runs again', () async {
      await kept.storePausedTask(task('1'));
      await kept.storePausedTask(task('2'));
      await kept.removePausedTask('1');
      expect(
        [for (final it in await kept.retrieveAllPausedTasks()) it.taskId],
        ['2'],
      );
      await kept.removePausedTask(null);
      expect(await kept.retrieveAllPausedTasks(), isEmpty);
    });

    test('is found where iOS keeps it, and deleted with it', () async {
      const caches = 'Library/Caches/com.apple.nsurlsessiond/Downloads';
      for (final (id, folder) in [
        ('1', 'tmp'),
        ('2', caches),
        ('3', '$caches/com.example.app'),
      ]) {
        final name = 'CFNetworkDownload_x$id.tmp';
        final file = arrived(folder, name, 30);
        final others = arrived(folder, 'CFNetworkDownload_other$id.tmp', 5);
        final it = resume(id, name);
        await kept.storeResumeData(it);
        expect(await kept.bytesOf(it), 30, reason: folder);
        await kept.release(id);
        expect(file.existsSync(), isFalse, reason: folder);
        expect(others.existsSync(), isTrue);
      }
    });

    test('is forgotten when it was handed over, and its file is the '
        "system's; what has come since stays", () async {
      final file = arrived('tmp', 'CFNetworkDownload_x.tmp', 30);
      final handed = resume('1', 'CFNetworkDownload_x.tmp');
      await kept.storeResumeData(handed);
      await kept.forgetHanded(handed);
      expect(await kept.retrieveResumeData('1'), isNull);
      expect(file.existsSync(), isTrue);

      await kept.storeResumeData(resume('1', 'CFNetworkDownload_y.tmp'));
      await kept.forgetHanded(handed);
      expect(await kept.retrieveResumeData('1'), isNotNull);
    });

    test('gets the request of an order, or is of no use for it', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Object? asked;
      Future<void> answer(Object? Function() with_) async =>
          messenger.setMockMethodCallHandler(keptDownloadChannel, (call) async {
            asked = call.arguments;
            return with_();
          });
      addTearDown(
        () => messenger.setMockMethodCallHandler(keptDownloadChannel, null),
      );
      const order = SystemOrder(
        id: '1',
        number: 7,
        linkMark: 'mark',
        address: 'https://films.example/now',
        headers: {'Referer': 'https://films.example/'},
        file: '/films/1.part',
      );
      final part = ResumeData(task('1'), base64Encode([1, 2]), 0, '"a"');

      await answer(() => Uint8List.fromList([3]));
      final now = (await askingFor(order, part))!;
      expect(asked, {
        'kept': [1, 2],
        'address': order.address,
        'headers': order.headers,
      });
      expect(now.task, part.task);
      expect((now.data, now.eTag), (base64Encode([3]), '"a"'));

      await answer(() => null);
      expect(await askingFor(order, part), isNull);
      await answer(() => throw PlatformException(code: 'made up'));
      expect(await askingFor(order, part), isNull);
      messenger.setMockMethodCallHandler(keptDownloadChannel, null);
      expect(await askingFor(order, part), isNull);
      expect(await askingFor(order, ResumeData(task('1'), 'no!')), isNull);
    });

    test('nobody knows how much it is when its file is not found', () async {
      expect(await kept.bytesOf(resume('1', 'CFNetworkDownload_x.tmp')), null);
      expect(await kept.bytesOf(ResumeData(task('1'), 'no base64!')), null);
      expect(
        await kept.bytesOf(resume('1', '../../../CFNetworkDownload_/x.tmp')),
        null,
      );
    });

    test("one file that isn't its own hides no other", () async {
      await kept.storeResumeData(resume('1', 'CFNetworkDownload_x.tmp'));
      await kept.storePausedTask(task('1'));
      for (final folder in [
        LocalStorePersistentStorage.resumeDataPath,
        LocalStorePersistentStorage.pausedTasksPath,
      ]) {
        File(p.join(support.path, folder, 'half')).writeAsStringSync('{"task');
        File(p.join(support.path, folder, 'list')).writeAsStringSync('[]');
      }
      expect(await kept.retrieveAllResumeData(), hasLength(1));
      expect(await kept.retrieveAllPausedTasks(), hasLength(1));
      expect(await kept.retrieveResumeData('half'), isNull);
    });

    test("reads what v2's storage has written", () async {
      final it = resume('1700000000123', 'CFNetworkDownload_x.tmp');
      // As its storage names and writes them.
      File(p.join(support.path, 'backgroundDownloaderResumeData', it.taskId))
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(it.toJson()));
      final read = await kept.retrieveResumeData(it.taskId);
      expect(read?.task.url, it.task.url);
      expect(read?.data, it.data);
    });
  });

  group('what nobody has heard yet', () {
    late StreamController<TaskUpdate> package;
    late PackageNews said;
    final endedRetries = <String>[];
    var listeners = 0;
    setUp(() {
      listeners = 0;
      endedRetries.clear();
      package = StreamController(sync: true);
      said = PackageNews(() {
        listeners++;
        return package.stream;
      }, endRetry: (id) async => endedRetries.add(id));
    });
    tearDown(() => package.close());

    void say(String id, TaskStatus status) =>
        package.add(TaskStatusUpdate(task(id), status));
    List<String> into(List<TaskUpdate> heard) => [
      for (final it in heard)
        '${it.task.taskId} ${it is TaskStatusUpdate ? it.status.name : '%'}',
    ];

    test('is how each has ended, and is told once', () {
      said
        ..listen()
        ..listen();
      say('1', TaskStatus.running);
      package.add(TaskProgressUpdate(task('1'), 0.5, 100));
      say('1', TaskStatus.complete);
      say('2', TaskStatus.paused);
      say('2', TaskStatus.running);
      say('3', TaskStatus.failed);
      final heard = <TaskUpdate>[];
      said.tell(heard.add);
      expect(into(heard), ['1 complete', '3 failed']);
      package.add(TaskProgressUpdate(task('2'), 0.5, 100));
      expect(into(heard).last, '2 %');
      expect(listeners, 1);
    });

    test("reaches the new side after the app's own Restart", () {
      final before = <TaskUpdate>[];
      void old(TaskUpdate update) => before.add(update);
      said.tell(old);
      say('1', TaskStatus.running);
      said.leave(old);
      say('1', TaskStatus.complete);
      final after = <TaskUpdate>[];
      void now(TaskUpdate update) => after.add(update);
      said.tell(now);
      // The old side closes late.
      said.leave(old);
      say('2', TaskStatus.failed);
      expect(into(before), ['1 running']);
      expect(into(after), ['1 complete', '2 failed']);
      expect(listeners, 1);
    });

    test(
      "is not kept of v2's, which the disk tells, and the package tries none "
      'of them again',
      () {
        said.listen();
        void sayV2(TaskStatus status) =>
            package.add(TaskStatusUpdate(task('9', group: 'default'), status));
        sayV2(TaskStatus.waitingToRetry);
        sayV2(TaskStatus.canceled);
        final heard = <TaskUpdate>[];
        said.tell(heard.add);
        expect(heard, isEmpty);
        sayV2(TaskStatus.waitingToRetry);
        expect(heard, isEmpty);
        expect(endedRetries, ['9', '9']);
      },
    );

    test('is nothing any more once all was erased', () {
      said.listen();
      say('1', TaskStatus.complete);
      said.forget();
      final heard = <TaskUpdate>[];
      said.tell(heard.add);
      expect(heard, isEmpty);
    });
  });

  group('what the package says', () {
    SystemNews? news(TaskUpdate update) =>
        PackageDownloader.newsOf(update, number: 7);
    SystemNews? ofStatus(TaskStatus status, [TaskException? exception]) =>
        news(TaskStatusUpdate(task('1'), status, exception));

    test('begins with which hand-over it is, and of which link', () {
      DownloadTask noted(String note, {String group = 'skystream-v3'}) =>
          DownloadTask(url: 'http://127.0.0.1/1', group: group, metaData: note);
      expect(PackageDownloader.noteOf(noted('7 0a1b')), (
        number: 7,
        linkMark: '0a1b',
      ));
      expect(PackageDownloader.noteOf(noted('7')), (number: 7, linkMark: null));
      expect(PackageDownloader.noteOf(noted('7 0a1b', group: 'v2')), (
        number: null,
        linkMark: null,
      ));
    });

    test('is an end or a beginning', () {
      expect(ofStatus(TaskStatus.enqueued), isNull);
      expect(ofStatus(TaskStatus.running), isA<SystemRuns>());
      expect(ofStatus(TaskStatus.complete), isA<SystemArrived>());
      expect(ofStatus(TaskStatus.canceled), isA<SystemCancelled>());
      expect(ofStatus(TaskStatus.paused), isA<SystemPaused>());
      expect(ofStatus(TaskStatus.complete)?.number, 7);
    });

    test('of an error is only what kind it is', () {
      const page = '<html>http://127.0.0.1/a-link</html>';
      for (final (status, exception, wanted) in [
        (TaskStatus.notFound, null, 404),
        (TaskStatus.failed, TaskHttpException(page, 403), 403),
        (TaskStatus.failed, TaskHttpException(page, -1), null),
        (TaskStatus.failed, TaskConnectionException(page), null),
        (TaskStatus.failed, TaskFileSystemException(page), null),
        (TaskStatus.failed, null, null),
      ]) {
        final it = ofStatus(status, exception);
        expect(
          it,
          isA<SystemFailed>().having((it) => it.status, 'status', wanted),
        );
        expect('$it', isNot(contains('http')));
      }
    });

    test('of how far it is counts only when it is a number', () {
      SystemNews? at(double progress, [int size = 1000]) =>
          news(TaskProgressUpdate(task('1'), progress, size));
      expect(
        at(0.25),
        isA<SystemRuns>()
            .having((it) => it.bytes, 'bytes', 250)
            .having((it) => it.total, 'total', 1000),
      );
      // The end, and what stands for an error, a pause and a cancel.
      for (final no in [1.0, -1.0, -2.0, -3.0, -4.0, -5.0]) {
        expect(at(no), isNull, reason: '$no');
      }
      expect(at(0.25, -1), isNull);
    });
  });
}
