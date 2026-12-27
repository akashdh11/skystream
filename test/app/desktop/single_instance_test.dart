// The desktop single-instance claim (task 1G-7, 1G Ruling 18): an exclusive
// lock on instance.lock in the support folder, and a request, written to
// focus.request beside it, that the first instance acts on.
//
// Real file I/O on a temporary folder for each test. One test process cannot
// refuse its own claim: a second claim on a folder answers the claim the
// process holds (plan 2A). So most refusals are tested through the
// `tryLock` seam, and the real function's answers with a stand-in file, one
// platform at a time. One test starts a real second process, to see the real
// refusal and the lock freed by a death. Windows is left to 1G-14 Step 8, which
// launches twice on each desktop.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/app/desktop/single_instance.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' as talker_api show LogLevel;

/// A file that [tryExclusiveLock] can be given: it answers `lock` as [onLock]
/// says, and nothing else.
class _StandInFile implements RandomAccessFile {
  _StandInFile(this.onLock);

  final void Function(FileLock mode) onLock;

  @override
  Future<RandomAccessFile> lock([
    FileLock mode = FileLock.exclusive,
    int start = 0,
    int end = -1,
  ]) async {
    onLock(mode);
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What the holder process runs: it takes the lock, says so, and stays until it
/// is killed. It ends by itself after two minutes, so that a test that dies
/// leaves nothing running for long.
const _holderScript = '''
import 'dart:io';

Future<void> main(List<String> args) async {
  final file = await File(args[0]).open(mode: FileMode.append);
  await file.lock(FileLock.exclusive);
  stdout.writeln('LOCKED');
  await stdout.flush();
  await Future<void>.delayed(const Duration(minutes: 2));
  await file.close();
}
''';

/// The platform these tests run on. `flutter test` makes `defaultTargetPlatform`
/// android (FLUTTER_TEST), so a test that wants the real one says so.
TargetPlatform get _host => switch (Platform.operatingSystem) {
  'macos' => TargetPlatform.macOS,
  'linux' => TargetPlatform.linux,
  'windows' => TargetPlatform.windows,
  final other => throw UnsupportedError('no desktop tests on $other'),
};

/// The Dart that comes with the Flutter that runs the tests.
String _dartExecutable() {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    fail('FLUTTER_ROOT is not set, and flutter test sets it');
  }
  return p.join(root, 'bin', 'cache', 'dart-sdk', 'bin', 'dart');
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('instance_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 250 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
  }

  bool requestIsThere() => File('${dir.path}/focus.request').existsSync();

  test('the first claim on a folder takes its lock', () async {
    final claim = await claimSingleInstance(dir);
    expect(claim, isNotNull);
    expect(File('${dir.path}/instance.lock').existsSync(), isTrue);
    await claim!.release();
  });

  test('releasing a claim closes its lock file', () async {
    late RandomAccessFile lockFile;
    final claim = (await claimSingleInstance(
      dir,
      tryLock: (file) {
        lockFile = file;
        return tryExclusiveLock(file);
      },
    ))!;
    expect(await lockFile.length(), 0);
    await claim.release();
    await expectLater(lockFile.length(), throwsA(isA<FileSystemException>()));
  });

  test('a held claim keeps its locked file in a set until it is released, and '
      'releasing again does nothing', () async {
    // In a release build the lock lasts only as long as something refers to the
    // file, and what refers to it is this set: a field of the claim that only
    // `release` reads is left out of the build, and the app never calls
    // `release`. A debug run cannot show the loss, so the set is pinned here.
    final before = lockedFileCount;

    expect(await claimSingleInstance(dir, tryLock: (_) async => false), isNull);
    expect(lockedFileCount, before, reason: 'a refused claim holds nothing');

    final claim = (await claimSingleInstance(dir))!;
    expect(lockedFileCount, before + 1);

    await claim.release();
    expect(lockedFileCount, before);
    await claim.release();
    expect(lockedFileCount, before);
  });

  /// A lock that counts how often it is asked for.
  ({Future<bool> Function(RandomAccessFile) lock, int Function() asked})
  countingLock() {
    var asked = 0;
    return (
      lock: (file) {
        asked++;
        return tryExclusiveLock(file);
      },
      asked: () => asked,
    );
  }

  test('a second claim on a folder this process holds is the claim it holds, '
      'and asks for no lock', () async {
    // Every QoE row starts the app again with main(). On Windows a lock
    // belongs to a handle, so the second row's claim was refused by this very
    // process, and the app exited as a second instance (plan 2A's Windows
    // round). On Linux and macOS a second descriptor's close would drop the
    // lock the first one holds.
    final before = lockedFileCount;
    final counting = countingLock();
    final first = (await claimSingleInstance(dir, tryLock: counting.lock))!;
    final second = await claimSingleInstance(dir, tryLock: counting.lock);
    // The same folder, written another way.
    final third = await claimSingleInstance(
      Directory(p.join(dir.path, '..', p.basename(dir.path))),
      tryLock: counting.lock,
    );
    expect(second, same(first));
    expect(third, same(first));
    expect(counting.asked(), 1);
    expect(lockedFileCount, before + 1);

    await first.release();
    expect(lockedFileCount, before);
  });

  test('two claims asked for at once on one folder are one claim', () async {
    final counting = countingLock();
    final both = await Future.wait([
      claimSingleInstance(dir, tryLock: counting.lock),
      claimSingleInstance(dir, tryLock: counting.lock),
    ]);
    expect(both.first, isNotNull);
    expect(both.last, same(both.first));
    expect(counting.asked(), 1);
    await both.first!.release();
  });

  test('a released, refused or failed claim leaves the folder to the next '
      'claim, which asks for the lock again', () async {
    final counting = countingLock();
    final first = (await claimSingleInstance(dir, tryLock: counting.lock))!;
    await first.release();
    final again = (await claimSingleInstance(dir, tryLock: counting.lock))!;
    expect(again, isNot(same(first)));
    expect(counting.asked(), 2);
    await again.release();

    expect(await claimSingleInstance(dir, tryLock: (_) async => false), isNull);
    await expectLater(
      claimSingleInstance(dir, tryLock: (_) async => throw StateError('no')),
      throwsStateError,
    );
    final last = (await claimSingleInstance(dir, tryLock: counting.lock))!;
    expect(counting.asked(), 3);
    await last.release();
  });

  test('a claim made while a release is under way waits for it, and then '
      'asks for the lock afresh', () async {
    // Asked while the old handle still held the lock, Windows would refuse
    // this very process; on Linux and macOS the old handle's close would drop
    // the lock the new claim got (the final review's M-5).
    final events = <String>[];
    final first = (await claimSingleInstance(dir))!;
    final releasing = first.release().then((_) => events.add('released'));
    final again = claimSingleInstance(
      dir,
      tryLock: (file) {
        events.add('asked');
        return tryExclusiveLock(file);
      },
    );
    await releasing;
    final second = (await again)!;
    expect(events, ['released', 'asked']);
    expect(second, isNot(same(first)));
    await second.release();
  });

  test('claims on two folders are two claims', () async {
    final other = Directory.systemTemp.createTempSync('instance_other_');
    addTearDown(() => other.deleteSync(recursive: true));
    final a = (await claimSingleInstance(dir))!;
    final b = (await claimSingleInstance(other))!;
    expect(b, isNot(same(a)));
    expect(b.support.path, other.path);
    await a.release();
    await b.release();
  });

  test('a folder whose lock another process holds refuses the claim', () async {
    expect(await claimSingleInstance(dir, tryLock: (_) async => false), isNull);
  });

  test('a claim that does not end up holding the lock closes the file it '
      'opened', () async {
    late RandomAccessFile refused;
    expect(
      await claimSingleInstance(
        dir,
        tryLock: (file) async {
          refused = file;
          return false;
        },
      ),
      isNull,
    );
    // A file that is closed refuses everything.
    await expectLater(refused.length(), throwsA(isA<FileSystemException>()));

    late RandomAccessFile failed;
    await expectLater(
      claimSingleInstance(
        dir,
        tryLock: (file) async {
          failed = file;
          throw StateError('no answer');
        },
      ),
      throwsStateError,
    );
    await expectLater(failed.length(), throwsA(isA<FileSystemException>()));
  });

  test(
    'a lock that another process holds refuses the claim, and its death '
    'frees it',
    () async {
      // A real second process, on the real lock file: the claim goes by the code
      // that this host reports (macOS 35, Linux 11), which no test in this
      // process can make. Killed with SIGKILL, the holder cannot release
      // anything: the operating system takes the lock.
      File('${dir.path}/holder.dart').writeAsStringSync(_holderScript);
      final holder = await Process.start(_dartExecutable(), [
        'run',
        '${dir.path}/holder.dart',
        '${dir.path}/instance.lock',
      ]);
      addTearDown(() => holder.kill(ProcessSignal.sigkill));
      final errors = StringBuffer();
      holder.stderr.transform(utf8.decoder).listen(errors.write);
      final said = await holder.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .firstWhere((line) => line.trim() == 'LOCKED', orElse: () => '')
          .timeout(const Duration(seconds: 90));
      expect(said, 'LOCKED', reason: 'the holder did not lock: $errors');

      // The default lock goes by the host's own platform (backlog g24), so no
      // override of defaultTargetPlatform is needed, or taken.
      expect(await claimSingleInstance(dir), isNull);

      holder.kill(ProcessSignal.sigkill);
      await holder.exitCode;
      final claim = await claimSingleInstance(dir);
      expect(claim, isNotNull);
      await claim!.release();
    },
    skip: Platform.isWindows ? 'Windows has no SIGKILL' : null,
    timeout: const Timeout(Duration(seconds: 120)),
  );

  group('tryExclusiveLock', () {
    /// What the file system reports when it refuses a lock, as dart:io raises it:
    /// a [PathAccessException] on Windows, a [FileSystemException] elsewhere.
    FileSystemException refusal(TargetPlatform platform, int? code) {
      final os = code == null ? null : OSError('os message', code);
      if (platform == TargetPlatform.windows && os != null) {
        return PathAccessException('instance.lock', os, 'lock failed');
      }
      return FileSystemException('lock failed', 'instance.lock', os);
    }

    Future<bool> ask(TargetPlatform platform, Object failure) =>
        tryExclusiveLock(
          _StandInFile((_) => throw failure),
          platform: platform,
        );

    // The code of a lock that another process holds, and codes that are
    // something else. 11 and 35 swap meaning between macOS and Linux: macOS 35
    // is EAGAIN and 11 EDEADLK, Linux 11 is EAGAIN and 35 EDEADLK. 13 (EACCES)
    // is left out so that a security module's refusal is not read as another
    // instance, and 32 (a sharing violation) belongs to opening a file.
    const contention = {
      TargetPlatform.macOS: 35,
      TargetPlatform.linux: 11,
      TargetPlatform.windows: 33,
    };
    const otherCodes = {
      TargetPlatform.macOS: [11, 13, 77], // 77 is ENOLCK
      TargetPlatform.linux: [35, 13, 37], // 37 is ENOLCK
      TargetPlatform.windows: [32, 5], // 5 is access denied
    };
    for (final platform in contention.keys) {
      test('on $platform only code ${contention[platform]} is a lock that '
          'another process holds', () async {
        expect(
          await ask(platform, refusal(platform, contention[platform])),
          isFalse,
        );
        // Every other failure is the caller's to see: taken for another
        // instance, it would end the only instance without a word.
        for (final code in otherCodes[platform]!) {
          final failure = refusal(platform, code);
          await expectLater(
            ask(platform, failure),
            throwsA(same(failure)),
            reason: 'code $code on $platform',
          );
        }
        final unknown = refusal(platform, null);
        await expectLater(
          ask(platform, unknown),
          throwsA(same(unknown)),
          reason: 'no OSError on $platform',
        );
      });
    }

    test(
      'off the desktops no code is a lock that another process holds',
      () async {
        for (final platform in [
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.fuchsia,
        ]) {
          for (final code in [11, 33, 35]) {
            final failure = refusal(platform, code);
            await expectLater(
              ask(platform, failure),
              throwsA(same(failure)),
              reason: 'code $code on $platform',
            );
          }
        }
      },
    );

    test('the lock is asked for without waiting, and one that is given answers '
        'true', () async {
      FileLock? asked;
      expect(
        await tryExclusiveLock(_StandInFile((mode) => asked = mode)),
        isTrue,
      );
      // blockingExclusive would make a second launch wait for the first to quit.
      expect(asked, FileLock.exclusive);
    });

    test('an error that is not a file system error is not caught', () async {
      for (final platform in contention.keys) {
        await expectLater(
          ask(platform, StateError('broken')),
          throwsStateError,
          reason: '$platform',
        );
      }
    });

    // Backlog g24: the default comes from Platform.operatingSystem, not from
    // defaultTargetPlatform, which `flutter test` makes android and a debug
    // override changes.
    test('the platform is the host the app runs on unless a test says '
        'otherwise, whatever defaultTargetPlatform says', () async {
      expect(
        defaultTargetPlatform,
        TargetPlatform.android,
        reason: 'flutter test says android, wherever it runs',
      );
      final heldHere = refusal(_host, contention[_host]);
      expect(
        await tryExclusiveLock(_StandInFile((_) => throw heldHere)),
        isFalse,
      );
      // Another desktop's code is no contention here.
      final other = contention.keys.firstWhere((p) => p != _host);
      final heldThere = refusal(other, contention[other]);
      await expectLater(
        tryExclusiveLock(_StandInFile((_) => throw heldThere)),
        throwsA(same(heldThere)),
      );
      expect(
        await tryExclusiveLock(
          _StandInFile((_) => throw heldThere),
          platform: other,
        ),
        isFalse,
        reason: 'a test still gives its own',
      );
    });
  });

  // Backlog g23: the guard that keeps a watch that cannot start to a warning
  // takes only what comes while the watch starts. An error that work started by
  // a later request leaves unhandled goes on to the app's own zone.
  test('an error that work started by a request leaves unhandled reaches the '
      "app's zone, and is no watch warning", () async {
    talker.cleanHistory();
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() {
      debugPrint = printing;
      talker.cleanHistory();
    });
    final caught = <String>[];
    final done = Completer<void>();
    Future<void> scenario() async {
      final claim = (await claimSingleInstance(dir))!;
      var calls = 0;
      final watch = claim.watchFocusRequests((_) async {
        calls++;
        unawaited(Future<void>.error(StateError('left by request $calls')));
      });
      // An event of the watch, not the look at what is there as it starts.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await requestFocusFromRunningInstance(dir);
      await until(() => calls == 1 && !requestIsThere());
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await watch.cancel();
      await claim.release();
      done.complete();
    }

    runZonedGuarded(
      () => unawaited(scenario()),
      (error, stack) => caught.add('$error'),
    );
    await done.future;
    expect(caught, ['Bad state: left by request 1']);
    expect([
      for (final d in talker.history)
        if (d.logLevel == talker_api.LogLevel.warning) d.message,
    ], isEmpty);
  });

  test("a second instance's request reaches the first, which acts on it and "
      'deletes it', () async {
    final claim = (await claimSingleInstance(dir))!;
    var requests = 0;
    final watch = claim.watchFocusRequests((_) async => requests++);
    await requestFocusFromRunningInstance(dir);
    await until(() => requests == 1 && !requestIsThere());
    await watch.cancel();
    await claim.release();
  });

  test(
    'a request written before the watch began is handled when it begins',
    () async {
      await requestFocusFromRunningInstance(dir);
      final claim = (await claimSingleInstance(dir))!;
      var requests = 0;
      final watch = claim.watchFocusRequests((_) async => requests++);
      await until(() => requests == 1 && !requestIsThere());
      await watch.cancel();
      await claim.release();
    },
  );

  test('a request that is already there is found by looking, with no event '
      'from the folder', () async {
    await requestFocusFromRunningInstance(dir);
    final claim = (await claimSingleInstance(dir))!;
    var requests = 0;
    // macOS reports a file that was made just before the watch began, which is
    // how the test above passes there. With no events at all, only the look at
    // the folder can find it.
    final watch = IOOverrides.runZoned(
      () => claim.watchFocusRequests((_) async => requests++),
      fsWatch: (path, events, recursive) =>
          const Stream<FileSystemEvent>.empty(),
    );
    await until(() => requests == 1 && !requestIsThere());
    await watch.cancel();
    await claim.release();
  });

  test(
    'a request is acted on once, and a later one is acted on again',
    () async {
      final claim = (await claimSingleInstance(dir))!;
      var requests = 0;
      final watch = claim.watchFocusRequests((_) async => requests++);

      await requestFocusFromRunningInstance(dir);
      await until(() => requests == 1 && !requestIsThere());
      // macOS reports a file again, as created and modified, after it was
      // deleted, and every write is reported more than once. None of that is a
      // request: only a launch is.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(requests, 1);

      await requestFocusFromRunningInstance(dir);
      await until(() => requests == 2 && !requestIsThere());
      await watch.cancel();
      await claim.release();
    },
  );

  group('the right to come forward', () {
    /// What the first instance is called with, for the request that [ask] makes.
    Future<List<String?>> tokensOf(Future<void> Function() ask) async {
      final claim = (await claimSingleInstance(dir))!;
      final tokens = <String?>[];
      final watch = claim.watchFocusRequests(
        (token) async => tokens.add(token),
      );
      await ask();
      await until(() => tokens.isNotEmpty && !requestIsThere());
      await watch.cancel();
      await claim.release();
      return tokens;
    }

    test('is passed on before the request is there to be acted on', () async {
      final thereWhenPassed = <bool>[];
      await requestFocusFromRunningInstance(
        dir,
        passForeground: () async => thereWhenPassed.add(requestIsThere()),
      );
      expect(thereWhenPassed, [false]);
      expect(requestIsThere(), isTrue);
    });

    test("comes as the desktop's token with the request, where it gave one", () async {
      for (final (given, comes) in [
        ('gnome-shell-1_TIME4711', 'gnome-shell-1_TIME4711'),
        // GNOME names the app in it while X11 apps can run, as its launcher
        // does: with blanks, and in any script.
        (
          'gnome-shell/SkyStream Preview/4728-3-pc_TIME4711',
          'gnome-shell/SkyStream Preview/4728-3-pc_TIME4711',
        ),
        (
          'gnome-shell/स्काईस्ट्रीम/4728-3-pc_TIME4711',
          'gnome-shell/स्काईस्ट्रीम/4728-3-pc_TIME4711',
        ),
        (null, null),
        ('', null),
        // None of these may reach the desktop: a line of its own would read as
        // the next one of the request, and Wayland ends the connection of an
        // app whose message is too long.
        ('two\nlines', null),
        ('a tab\tin it', null),
        ('x' * 513, null),
        // 171 letters of three bytes each.
        ('स' * 171, null),
      ]) {
        expect(
          await tokensOf(
            () => requestFocusFromRunningInstance(
              dir,
              environment: {'XDG_ACTIVATION_TOKEN': ?given},
            ),
          ),
          everyElement(comes),
          reason: '$given',
        );
      }
    });

    test('is asked for without a token when the request is empty, cannot be '
        'read as text, or holds something else', () async {
      final request = File('${dir.path}/focus.request');
      for (final write in <void Function()>[
        () => request.writeAsStringSync(''),
        () => request.writeAsBytesSync([0xff, 0xfe, 0x0a, 0xff]),
        () => request.writeAsStringSync('time\n${'x' * 5000}'),
      ]) {
        expect(await tokensOf(() async => write()), everyElement(isNull));
      }
    });

    test('a request that is still being written is waited for', () async {
      final request = File('${dir.path}/focus.request');
      expect(
        await tokensOf(() async {
          request.writeAsStringSync('');
          await Future<void>.delayed(const Duration(milliseconds: 10));
          request.writeAsStringSync('time\ntoken-1');
        }),
        contains('token-1'),
      );
    });
  });

  group('what goes wrong is logged, and the watch goes on', () {
    // The log prints outside a release build. The printing is kept out of the
    // run, and the tests read talker's history.
    setUp(() {
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      final originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() => debugPrint = originalDebugPrint);
    });

    List<String?> logged(talker_api.LogLevel level) => [
      for (final data in talker.history)
        if (data.logLevel == level) data.message,
    ];

    test('a request that its handler fails on is deleted and logged, and the '
        'watch serves the next one', () async {
      final claim = (await claimSingleInstance(dir))!;
      var requests = 0;
      final watch = claim.watchFocusRequests((_) async {
        if (++requests == 1) throw StateError('no window');
      });

      await requestFocusFromRunningInstance(dir);
      await until(() => requests == 1 && !requestIsThere());
      expect(logged(talker_api.LogLevel.error), [
        'Single instance: a request to come forward failed',
      ]);

      await requestFocusFromRunningInstance(dir);
      await until(() => requests == 2 && !requestIsThere());
      await watch.cancel();
      await claim.release();
    });

    // Three ways that a watch fails, none of which may reach the zone as an
    // error nobody handles: that would be taken for a crash, when all that is
    // lost is a second launch's way to bring this window forward.
    final watchFailures = <String, Stream<FileSystemEvent> Function()>{
      'reports an error': () => Stream<FileSystemEvent>.error(
        const FileSystemException('watch failed'),
      ),
      'throws when it is asked for': () => throw StateError('no watcher'),
      // As inotify_init1 does on Linux when the limit of instances is reached.
      'throws when it is listened to': () => Stream<FileSystemEvent>.multi(
        (controller) => throw const OSError('Too many open files', 24),
      ),
    };
    for (final failure in watchFailures.entries) {
      test('a watch that ${failure.key} is logged, and a request that is '
          'already there is still served', () async {
        await requestFocusFromRunningInstance(dir);
        final claim = (await claimSingleInstance(dir))!;
        var requests = 0;
        final watch = IOOverrides.runZoned(
          () => claim.watchFocusRequests((_) async => requests++),
          fsWatch: (path, events, recursive) => failure.value(),
        );
        await until(
          () =>
              requests == 1 &&
              !requestIsThere() &&
              logged(talker_api.LogLevel.warning).isNotEmpty,
        );
        expect(
          logged(talker_api.LogLevel.warning).single,
          startsWith('Single instance: the support folder cannot be watched'),
        );
        // What comes back can be cancelled, though nothing is watched.
        await watch.cancel();
        await claim.release();
      });
    }

    test(
      'a request file that cannot be deleted is logged, and the request is '
      'served',
      () async {
        final claim = (await claimSingleInstance(dir))!;
        await requestFocusFromRunningInstance(dir);
        // A folder that cannot be written to: nothing in it can be deleted.
        Process.runSync('chmod', ['555', dir.path]);
        addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
        try {
          File('${dir.path}/probe').writeAsStringSync('x');
          // Permissions do not bind a process that runs as root, as some CI
          // containers do.
          markTestSkipped('permissions do not bind this process');
          await claim.release();
          return;
        } on FileSystemException {
          // Bound, as for any other user.
        }

        var requests = 0;
        final watch = claim.watchFocusRequests((_) async => requests++);
        // macOS reports the file again, and then it is served again: the file
        // is still there to be found.
        await until(
          () => requests >= 1 && logged(talker_api.LogLevel.warning).isNotEmpty,
        );
        expect(
          logged(talker_api.LogLevel.warning).first,
          'Single instance: could not delete the focus request',
        );
        expect(requestIsThere(), isTrue);
        await watch.cancel();
        await claim.release();
      },
      skip: Platform.isWindows
          ? 'a read-only folder is a POSIX permission'
          : null,
    );
  });

  group('an app that has started itself again', () {
    test('waits for the one before it, and takes the folder it leaves', () {
      fakeAsync((async) {
        final claim = _Claim();
        var isFree = false;
        SingleInstance? taken;
        unawaited(
          claimAfterPredecessor(() async => isFree ? claim : null)
              .then((it) => taken = it),
        );
        async.elapse(const Duration(seconds: 6));
        expect(taken, isNull);
        isFree = true;
        async.elapse(const Duration(milliseconds: 100));
        expect(taken, same(claim));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('is refused like any other where the folder stays held', () {
      fakeAsync((async) {
        var asked = 0;
        final answers = <SingleInstance?>[];
        unawaited(
          claimAfterPredecessor(() async {
            asked++;
            return null;
          }).then(answers.add),
        );
        async.elapse(kPredecessorLimit - const Duration(milliseconds: 100));
        expect(answers, isEmpty);
        async.elapse(const Duration(milliseconds: 200));
        expect(answers, [null]);
        expect(async.pendingTimers, isEmpty);
        expect(asked, lessThanOrEqualTo(102), reason: 'ten times a second');
      });
    });

    test('hears of a folder that cannot be claimed at all', () async {
      await expectLater(
        claimAfterPredecessor(
          () async => throw const FileSystemException('no folder'),
        ),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}

class _Claim extends Fake implements SingleInstance {}
