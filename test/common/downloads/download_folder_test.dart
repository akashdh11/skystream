import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart' show DiskTrouble;
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/free_space.dart' show storageChannel;

/// The system's question, answered by the test.
class _Leave implements StorageLeave {
  _Leave({
    this.opens = true,
    this.given = false,
    FutureOr<LeaveAnswer> Function()? answer,
  }) : _answer = answer ?? (() => LeaveAnswer.given);

  final bool opens;
  bool given;
  final FutureOr<LeaveAnswer> Function() _answer;
  int questions = 0;
  final sawFolder = <bool>[];

  @override
  bool get systemAsks => false;

  @override
  Future<bool> canOpen(String folder, {required bool isThere}) async {
    sawFolder.add(isThere);
    return opens;
  }

  @override
  Future<bool> isGiven() async => given;

  @override
  Future<LeaveAnswer> ask() async {
    questions++;
    final answer = await _answer();
    given = answer == LeaveAnswer.given;
    return answer;
  }
}

Future<R> _here<R>(FutureOr<R> Function() work) async => work();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('download_folder'));
  tearDown(() => root.deleteSync(recursive: true));

  /// Everything below [root], as paths from there.
  List<String> inRoot() => [
    for (final entry in root.listSync(recursive: true))
      p.relative(entry.path, from: root.path),
  ]..sort();

  group('trying a folder on this computer', () {
    test('that can be written: its Skystream is there, and nothing else', () {
      expect(tryFolder(root.path, isUsual: false, stays: true), isNull);
      expect(inRoot(), ['Skystream']);
    });

    test('for the settings leaves nothing behind', () {
      expect(tryFolder(root.path, isUsual: false, stays: false), isNull);
      expect(inRoot(), isEmpty);
    });

    test('for the settings leaves a Skystream that was there', () {
      final film = File(p.join(root.path, 'Skystream', 'A film.mp4'))
        ..createSync(recursive: true);
      expect(tryFolder(root.path, isUsual: false, stays: false), isNull);
      expect(film.existsSync(), isTrue);
      expect(inRoot(), ['Skystream', p.join('Skystream', 'A film.mp4')]);
    });

    test('that is missing: the usual one is made, a chosen one is not', () {
      final folder = p.join(root.path, 'Downloads');
      expect(tryFolder(folder, isUsual: false, stays: true), DiskTrouble.gone);
      expect(inRoot(), isEmpty);

      expect(tryFolder(folder, isUsual: true, stays: true), isNull);
      expect(inRoot(), ['Downloads', p.join('Downloads', 'Skystream')]);
    });

    test('that has a file where Skystream should be', () {
      File(p.join(root.path, 'Skystream')).writeAsStringSync('mine');
      expect(tryFolder(root.path, isUsual: false, stays: true), isNotNull);
      expect(File(p.join(root.path, 'Skystream')).readAsStringSync(), 'mine');
    });

    test('that may not be written', () {
      Process.runSync('chmod', ['555', root.path]);
      addTearDown(() => Process.runSync('chmod', ['755', root.path]));
      expect(
        tryFolder(root.path, isUsual: false, stays: true),
        DiskTrouble.refused,
      );
    }, skip: Platform.isWindows ? 'Windows has no such rights' : null);

    test('takes away what a kill has left of an earlier one', () {
      final films = Directory(p.join(root.path, 'Skystream'))..createSync();
      for (final name in ['.try-12-345', '.try-mine', 'A film.mp4']) {
        File(p.join(films.path, name)).createSync();
      }
      expect(tryFolder(root.path, isUsual: false, stays: true), isNull);
      expect(inRoot(), [
        'Skystream',
        p.join('Skystream', '.try-mine'),
        p.join('Skystream', 'A film.mp4'),
      ]);
    });

    test('goes through a worker', () async {
      final folder = DownloadFolder(leave: const NoStorageLeave());
      expect(
        await folder.prepare(root.path, isUsual: false),
        FolderAnswer.ready,
      );
      expect(inRoot(), ['Skystream']);
    });

    test('goes on when somebody else holds the file for a moment, and says so '
        'when they never let go', () async {
      for (final (held, answer, tries) in [
        (2, FolderAnswer.ready, 3),
        (1000, FolderAnswer.unwritable, 7),
      ]) {
        var tried = 0;
        final folder = DownloadFolder(
          leave: const NoStorageLeave(),
          heldUpPause: Duration.zero,
          runInWorker: _here,
          attempt: (_, {required isUsual, required stays}) =>
              ++tried <= held ? DiskTrouble.heldUp : null,
        );
        expect(await folder.tryOut(root.path), answer);
        expect(tried, tries);
      }
    });

    test('for a download makes no folder that the person chose: its drive is '
        'out', () async {
      final folder = DownloadFolder(leave: const NoStorageLeave());
      final stick = p.join(root.path, 'stick');
      expect(await folder.prepare(stick, isUsual: false), FolderAnswer.gone);
      expect(inRoot(), isEmpty);

      expect(await folder.prepare(stick, isUsual: true), FolderAnswer.ready);
      expect(inRoot(), ['stick', p.join('stick', 'Skystream')]);
    });

    test('that the person is choosing leaves nothing there', () async {
      final folder = DownloadFolder(leave: const NoStorageLeave());
      expect(await folder.tryOut(root.path), FolderAnswer.ready);
      expect(inRoot(), isEmpty);
    });
  });

  group('the answer', () {
    /// A folder that shows [troubles] one after the other, and then none.
    DownloadFolder folder(
      List<DiskTrouble?> troubles, {
      StorageLeave leave = const NoStorageLeave(),
    }) {
      final left = [...troubles];
      return DownloadFolder(
        leave: leave,
        heldUpPause: Duration.zero,
        runInWorker: <R>(work, {debugName}) async => await work(),
        attempt: (_, {required isUsual, required stays}) =>
            left.isEmpty ? null : left.removeAt(0),
      );
    }

    Future<FolderAnswer> prepared(DownloadFolder folder) =>
        folder.prepare('/films', isUsual: false);

    test('says in its own words what stood in the way', () async {
      const meant = {
        DiskTrouble.noSpace: FolderAnswer.full,
        DiskTrouble.gone: FolderAnswer.gone,
        DiskTrouble.missing: FolderAnswer.gone,
        DiskTrouble.refused: FolderAnswer.unwritable,
        DiskTrouble.heldUp: FolderAnswer.unwritable,
        DiskTrouble.tooLarge: FolderAnswer.unwritable,
        DiskTrouble.other: FolderAnswer.unwritable,
      };
      expect(meant.keys, unorderedEquals(DiskTrouble.values));
      for (final MapEntry(key: trouble, value: answer) in meant.entries) {
        expect(
          // One that is held up is tried more than once.
          await prepared(folder(List.filled(7, trouble))),
          answer,
          reason: '$trouble',
        );
      }
    });

    test('asks nobody when the folder can be written', () async {
      final leave = _Leave();
      expect(await prepared(folder([], leave: leave)), FolderAnswer.ready);
      expect(leave.questions, 0);
    });

    test('asks nobody when the drive is full', () async {
      final leave = _Leave();
      expect(
        await prepared(folder([DiskTrouble.noSpace], leave: leave)),
        FolderAnswer.full,
      );
      expect(leave.questions, 0);
    });

    test('asks once, and tries again after a yes', () async {
      final leave = _Leave();
      expect(
        await prepared(folder([DiskTrouble.missing], leave: leave)),
        FolderAnswer.ready,
      );
      expect(leave.questions, 1);
    });

    test('says what is in the way when a yes was not enough', () async {
      final leave = _Leave();
      expect(
        await prepared(
          folder([DiskTrouble.refused, DiskTrouble.refused], leave: leave),
        ),
        FolderAnswer.unwritable,
      );
      expect(leave.questions, 1);
    });

    test('is the person\'s no after a no, now or for good', () async {
      final leave = _Leave(answer: () => LeaveAnswer.refused);
      final refused = folder([
        DiskTrouble.refused,
        DiskTrouble.refused,
      ], leave: leave);
      expect(await prepared(refused), FolderAnswer.notAllowed);
      expect(await prepared(refused), FolderAnswer.notAllowed);
      expect(leave.questions, 2, reason: 'once for each time');
    });

    test('is another folder where the system cannot ask', () async {
      final leave = _Leave(answer: () => LeaveAnswer.cannotAsk);
      expect(
        await prepared(folder([DiskTrouble.refused], leave: leave)),
        FolderAnswer.unwritable,
      );
    });

    test('is another folder where no leave would help', () async {
      final card = _Leave(opens: false);
      expect(
        await prepared(folder([DiskTrouble.refused], leave: card)),
        FolderAnswer.unwritable,
      );
      final given = _Leave(given: true);
      expect(
        await prepared(folder([DiskTrouble.refused], leave: given)),
        FolderAnswer.unwritable,
      );
      expect(card.questions + given.questions, 0);
    });

    test('is the person\'s no where the system asks by itself', () async {
      const mac = NoStorageLeave(systemAsks: true);
      expect(
        await prepared(folder([DiskTrouble.refused], leave: mac)),
        FolderAnswer.notAllowed,
      );
      expect(
        await prepared(folder([DiskTrouble.gone], leave: mac)),
        FolderAnswer.gone,
      );
    });

    test('tells the leave whether the folder was seen', () async {
      final leave = _Leave(opens: false);
      await prepared(folder([DiskTrouble.gone], leave: leave));
      await prepared(folder([DiskTrouble.missing], leave: leave));
      expect(leave.sawFolder, [false, true]);
    });

    test('of several at once needs one question', () async {
      final person = Completer<LeaveAnswer>();
      final leave = _Leave(answer: () => person.future);
      final asking = folder([
        DiskTrouble.refused,
        DiskTrouble.refused,
        DiskTrouble.refused,
      ], leave: leave);
      final answers = Future.wait([
        prepared(asking),
        prepared(asking),
        asking.tryOut('/others'),
      ]);
      await pumpEventQueue();
      person.complete(LeaveAnswer.given);
      expect(await answers, everyElement(FolderAnswer.ready));
      expect(leave.questions, 1);
    });

    for (final (answer, expected) in [
      (LeaveAnswer.refused, FolderAnswer.notAllowed),
      (LeaveAnswer.given, FolderAnswer.ready),
    ]) {
      test('of one order needs one question, also for a folder that comes '
          'after its answer (${answer.name})', () async {
        final leave = _Leave(answer: () => answer);
        final question = LeaveQuestion();
        for (var n = 0; n < 2; n++) {
          expect(
            await folder([
              DiskTrouble.refused,
            ], leave: leave).prepare('/a', isUsual: false, question: question),
            expected,
          );
        }
        expect(leave.questions, 1);
      });
    }

    test('comes when a drive never says anything', () async {
      final silent = DownloadFolder(
        leave: const NoStorageLeave(),
        limit: const Duration(milliseconds: 20),
        runInWorker: <R>(work, {debugName}) => Completer<R>().future,
      );
      expect(await prepared(silent), FolderAnswer.gone);
    });
  });

  group("Android's leave", () {
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    const storage = 15;
    const allFiles = 22;
    const own = '/storage/emulated/0';
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final asked = <Object?>[];

    /// Every permission has [status]: 0 denied, 1 granted, 4 denied for good.
    void phone({required int status, bool hasScreen = true}) {
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'checkPermissionStatus') return status;
        if (call.method != 'requestPermissions') return null;
        if (!hasScreen) throw PlatformException(code: 'error');
        final names = (call.arguments as List).cast<int>();
        asked.addAll(names);
        return {for (final name in names) name: status};
      });
    }

    AndroidStorageLeave leaveOf(int sdk) =>
        AndroidStorageLeave(sdk: () async => sdk, ownFolder: () async => own);

    setUp(asked.clear);
    tearDown(() => messenger.setMockMethodCallHandler(permissions, null));

    for (final (sdk, permission) in [
      (26, storage),
      (28, storage),
      (29, storage),
      (30, allFiles),
      (36, allFiles),
    ]) {
      test('on SDK $sdk is permission $permission', () async {
        final leave = leaveOf(sdk);
        phone(status: 1);
        expect(await leave.ask(), LeaveAnswer.given);
        expect(await leave.isGiven(), isTrue);
        expect(asked, [permission]);

        phone(status: 0);
        expect(await leave.ask(), LeaveAnswer.refused);
        expect(await leave.isGiven(), isFalse);

        phone(status: 4);
        expect(await leave.ask(), LeaveAnswer.refused);
      });
    }

    test('can have no screen to ask on, as on some TVs', () async {
      phone(status: 0, hasScreen: false);
      expect(await leaveOf(34).ask(), LeaveAnswer.cannotAsk);
    });

    test('is refused while the plugin asks for something else', () async {
      messenger.setMockMethodCallHandler(permissions, (call) async {
        throw PlatformException(code: 'PermissionHandler.PermissionManager');
      });
      expect(await leaveOf(34).ask(), LeaveAnswer.refused);
    });

    group('whose question gets no answer', () {
      late int status;
      setUp(() {
        status = 0;
        messenger.setMockMethodCallHandler(
          permissions,
          (call) => call.method == 'requestPermissions'
              ? Completer<Object?>().future
              : Future.value(status),
        );
      });

      void app(AppLifecycleState state) => TestWidgetsFlutterBinding.instance
          .handleAppLifecycleStateChanged(state);
      tearDown(() => app(AppLifecycleState.resumed));

      AndroidStorageLeave leave({
        Duration answers = const Duration(milliseconds: 20),
        Duration opens = const Duration(milliseconds: 20),
      }) => AndroidStorageLeave(
        sdk: () async => 34,
        answersWithin: answers,
        opensWithin: opens,
      );

      test('because it never opened: what is allowed is the answer', () async {
        expect(await leave().ask(), LeaveAnswer.refused);
        status = 1;
        expect(await leave().ask(), LeaveAnswer.given);
      });

      test('has one soon after the app is in front again, and none as long as '
          'the person reads it', () async {
        LeaveAnswer? answer;
        final asked = leave(opens: const Duration(milliseconds: 100))
            .ask()
            .then((it) => answer = it);
        await pumpEventQueue();
        app(AppLifecycleState.inactive);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(answer, isNull);

        // They have allowed it, and come back.
        status = 1;
        app(AppLifecycleState.resumed);
        await asked;
        expect(answer, LeaveAnswer.given);
      });
    });

    test('up to Android 10 opens the own storage and no card', () async {
      final leave = leaveOf(29);
      for (final isThere in [true, false]) {
        expect(await leave.canOpen(own, isThere: isThere), isTrue);
        expect(await leave.canOpen('$own/Download', isThere: isThere), isTrue);
        expect(
          await leave.canOpen('/storage/1A2B-3C4D/Films', isThere: isThere),
          isFalse,
        );
        expect(
          await leave.canOpen('/storage/emulated/01', isThere: isThere),
          isFalse,
        );
      }
    });

    test(
      'from Android 11 on opens a card, but no drive that has gone',
      () async {
        final leave = leaveOf(30);
        expect(
          await leave.canOpen('/storage/1A2B-3C4D/Films', isThere: true),
          isTrue,
        );
        expect(
          await leave.canOpen('/storage/1A2B-3C4D/Films', isThere: false),
          isFalse,
        );
      },
    );

    test('asks the system for the own folder, or takes the first', () async {
      messenger.setMockMethodCallHandler(
        storageChannel,
        (call) async =>
            call.method == 'ownFolder' ? '/storage/emulated/10' : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(storageChannel, null),
      );
      expect(await androidOwnFolder(), '/storage/emulated/10');

      messenger.setMockMethodCallHandler(storageChannel, (_) async => null);
      expect(await androidOwnFolder(), own);

      messenger.setMockMethodCallHandler(storageChannel, null);
      expect(await androidOwnFolder(), own);
    });
  });
}
