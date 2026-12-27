import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/app/diagnostics/run_session.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' as talker_api show LogLevel;

/// Counts the stats the code under test makes, and fails them when it is given
/// a failure. It sees every stat made while it is installed.
base class _StatSpy extends IOOverrides {
  _StatSpy({this.failure});

  /// What every stat throws, or null to let it through.
  final Object? failure;

  /// How many times a path was stat-ed.
  int stats = 0;

  @override
  Future<FileStat> stat(String path) async {
    stats++;
    final failure = this.failure;
    if (failure != null) throw failure;
    return super.stat(path);
  }
}

/// Makes the writes and the deletes of a marker slow, to see whether a call
/// made later overtakes one made earlier. It sees every [File] made while it is
/// installed, and the marker makes its file in its constructor, so the marker to
/// watch is the one built inside `runWithIOOverrides`.
base class _SlowFiles extends IOOverrides {
  _SlowFiles({this.write = Duration.zero, this.delete = Duration.zero});

  /// How long a write waits before it starts.
  final Duration write;

  /// How long a delete waits before it starts.
  final Duration delete;

  @override
  File createFile(String path) => _SlowFile(super.createFile(path), this);
}

/// A [File] that forwards the few members a marker uses, holding back its
/// writes and deletes as its [_SlowFiles] says. Any other member throws, so
/// code that went another way could not slip past it: it would fail its test.
class _SlowFile implements File {
  _SlowFile(this._inner, this._slow);

  final File _inner;
  final _SlowFiles _slow;

  @override
  String get path => _inner.path;

  @override
  Future<FileStat> stat() => _inner.stat();

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    if (_slow.write > Duration.zero) await Future<void>.delayed(_slow.write);
    return _inner.writeAsString(
      contents,
      mode: mode,
      encoding: encoding,
      flush: flush,
    );
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    if (_slow.delete > Duration.zero) await Future<void>.delayed(_slow.delete);
    return _inner.delete(recursive: recursive);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('unclean_exit_'));
  tearDown(() => dir.deleteSync(recursive: true));
  // A marker logs its failures through talker, which prints them outside a
  // release build. The tests that look read them from talker's history, so the
  // printing is kept out of the run.
  setUp(() {
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = originalDebugPrint);
  });

  test('a marker left armed by the last run reads as unclean', () async {
    await UncleanExitMarker(dir).arm();
    expect(await UncleanExitMarker(dir).wasLeftArmed(), isTrue);
  });
  test('a marker disarmed on the way out reads as clean', () async {
    final last = UncleanExitMarker(dir);
    await last.arm();
    await last.disarm();
    expect(await UncleanExitMarker(dir).wasLeftArmed(), isFalse);
  });
  test('the first answer sticks while this run arms its own marker', () async {
    final marker = UncleanExitMarker(dir);
    expect(await marker.wasLeftArmed(), isFalse);
    await marker.arm();
    expect(await marker.wasLeftArmed(), isFalse);
  });
  test(
    'a directory that cannot be used reads as clean and never throws',
    () async {
      final blocker = File('${dir.path}/blocker')..writeAsStringSync('x');
      final marker = UncleanExitMarker(Directory(blocker.path));
      await expectLater(marker.arm(), completes);
      expect(await marker.wasLeftArmed(), isFalse);
    },
  );
  test(
    'arming before asking still answers for the last run, with its time',
    () async {
      final first = UncleanExitMarker(dir);
      await first.arm();
      expect(
        [await first.wasLeftArmed(), await first.leftArmedAt()],
        [isFalse, isNull],
      );
      final armedAt = DateTime.utc(2026, 10, 19, 22);
      first.file.setLastModifiedSync(armedAt);
      // The last run was killed while armed.
      final next = UncleanExitMarker(dir);
      await next.arm();
      expect(
        [await next.wasLeftArmed(), await next.leftArmedAt()],
        [isTrue, armedAt],
      );
    },
  );

  test('calls finish in the order they were made', () async {
    final marker = UncleanExitMarker(dir);
    unawaited(marker.arm());
    unawaited(marker.disarm());
    await marker.arm();
    expect(marker.file.existsSync(), isTrue);
    unawaited(marker.arm());
    await marker.disarm();
    expect(marker.file.existsSync(), isFalse);
  });
  test('a directory in the marker\'s place reads as clean', () async {
    Directory('${dir.path}/unclean_exit.marker').createSync();
    final marker = UncleanExitMarker(dir);
    expect(await marker.wasLeftArmed(), isFalse);
    await expectLater(marker.arm(), completes);
  });

  // Beyond the seven above. Each test pins a clause they leave unchecked.
  test('the file is unclean_exit.marker in the directory it is given', () {
    final file = UncleanExitMarker(dir).file;
    expect(
      [p.dirname(file.path), p.basename(file.path)],
      [dir.path, 'unclean_exit.marker'],
    );
  });
  test('arming writes the current time, as a UTC instant', () async {
    final marker = UncleanExitMarker(dir);
    // Given as local time: the text has to say UTC all the same.
    final now = DateTime.utc(2026, 10, 20, 9, 30, 15, 250).toLocal();
    await withClock(Clock.fixed(now), marker.arm);
    expect(marker.file.readAsStringSync(), '2026-10-20T09:30:15.250Z');
  });
  test('arming again moves the time the marker was last armed', () async {
    final marker = UncleanExitMarker(dir);
    await marker.arm();
    // Long before any clock a test runs on, whatever it says.
    final stale = DateTime.utc(2020);
    marker.file.setLastModifiedSync(stale);
    await marker.arm();
    expect(marker.file.lastModifiedSync().isAfter(stale), isTrue);
  });
  test(
    'disarming first deletes the file but still answers for the last run',
    () async {
      await UncleanExitMarker(dir).arm(); // the last run was killed while armed
      final marker = UncleanExitMarker(dir);
      await marker.disarm();
      expect(marker.file.existsSync(), isFalse);
      expect(await marker.wasLeftArmed(), isTrue);
    },
  );
  test('disarming a marker that is not there is not an error', () async {
    await expectLater(UncleanExitMarker(dir).disarm(), completes);
  });
  test('no call throws on a directory that cannot be used', () async {
    final blocker = File('${dir.path}/blocker')..writeAsStringSync('x');
    final marker = UncleanExitMarker(Directory(blocker.path));
    await expectLater(marker.disarm(), completes);
    expect(await marker.leftArmedAt(), isNull);
    await expectLater(marker.arm(), completes);
    expect(await marker.wasLeftArmed(), isFalse);
  });
  test('the first look is one stat, shared by every call', () async {
    final spy = _StatSpy();
    await IOOverrides.runWithIOOverrides(() async {
      final marker = UncleanExitMarker(dir);
      // Together, before the first stat has finished.
      await Future.wait<Object?>([
        marker.wasLeftArmed(),
        marker.leftArmedAt(),
        marker.arm(),
      ]);
      // And one after another.
      await marker.disarm();
      await marker.arm();
      await marker.wasLeftArmed();
      await marker.leftArmedAt();
    }, spy);
    expect(spy.stats, 1);
  });
  test('a stat that fails reads as clean, and no call throws', () async {
    final spy = _StatSpy(failure: const FileSystemException('no stat'));
    await IOOverrides.runWithIOOverrides(() async {
      final marker = UncleanExitMarker(dir);
      expect(
        [await marker.wasLeftArmed(), await marker.leftArmedAt()],
        [isFalse, isNull],
      );
      await expectLater(marker.arm(), completes);
      await expectLater(marker.disarm(), completes);
    }, spy);
    expect(spy.stats, 1);
  });
  test('a directory in the place of the marker is left alone', () async {
    final directory = Directory('${dir.path}/unclean_exit.marker')
      ..createSync();
    File('${directory.path}/inside').writeAsStringSync('kept');
    final marker = UncleanExitMarker(dir);
    await expectLater(marker.arm(), completes);
    await expectLater(marker.disarm(), completes);
    expect(await marker.leftArmedAt(), isNull);
    expect(File('${directory.path}/inside').readAsStringSync(), 'kept');
  });
  // The three tests below slow one file operation down, so that the order of
  // the calls shows in how they end every time. With real files the specified
  // order test above depends on how the system happens to schedule them.
  test('a slow arm is not overtaken by a disarm made after it', () async {
    await IOOverrides.runWithIOOverrides(() async {
      final marker = UncleanExitMarker(dir);
      final armed = marker.arm();
      final disarmed = marker.disarm();
      await Future.wait<void>([armed, disarmed]);
    }, _SlowFiles(write: const Duration(milliseconds: 100)));
    expect(File('${dir.path}/unclean_exit.marker').existsSync(), isFalse);
  });
  test('a slow disarm is not overtaken by an arm made after it', () async {
    await UncleanExitMarker(dir).arm(); // the last run was killed while armed
    await IOOverrides.runWithIOOverrides(() async {
      final marker = UncleanExitMarker(dir);
      final disarmed = marker.disarm();
      final armed = marker.arm();
      await Future.wait<void>([disarmed, armed]);
    }, _SlowFiles(delete: const Duration(milliseconds: 100)));
    expect(File('${dir.path}/unclean_exit.marker').existsSync(), isTrue);
  });
  test('the questions are answered in turn with the other calls', () async {
    final finished = <String>[];
    Future<T> noted<T>(String call, Future<T> result) =>
        result.whenComplete(() => finished.add(call));
    await IOOverrides.runWithIOOverrides(() async {
      final marker = UncleanExitMarker(dir);
      await Future.wait<Object?>([
        noted('arm', marker.arm()),
        noted('wasLeftArmed', marker.wasLeftArmed()),
        noted('leftArmedAt', marker.leftArmedAt()),
        noted('disarm', marker.disarm()),
      ]);
    }, _SlowFiles(write: const Duration(milliseconds: 100)));
    expect(finished, ['arm', 'wasLeftArmed', 'leftArmedAt', 'disarm']);
  });

  group('where the run took place', () {
    const here = RunSession(boot: 'a', login: '3', installation: '1');

    UncleanExitMarker markerIn(RunSession? session) =>
        UncleanExitMarker(dir, session: () async => session);

    test('the same ones: the run ended by itself', () async {
      await markerIn(here).arm();
      final next = markerIn(here);
      expect(await next.wasLeftArmed(), isTrue);
      expect(await next.wasLeftInThisSession(), isTrue);
    });
    test(
      'another boot, login or installation: something else ended it',
      () async {
        for (final now in const [
          RunSession(boot: 'b', login: '3', installation: '1'),
          RunSession(boot: 'a', login: '4', installation: '1'),
          RunSession(boot: 'a', login: '3', installation: '2'),
        ]) {
          await markerIn(here).arm();
          final next = markerIn(now);
          expect(await next.wasLeftArmed(), isTrue);
          expect(await next.wasLeftInThisSession(), isFalse);
        }
      },
    );
    test(
      'the answer is the last run\'s, also after this one has armed',
      () async {
        await markerIn(here).arm();
        final next = markerIn(const RunSession(boot: 'b'));
        await next.arm();
        await next.disarm();
        expect(await next.wasLeftInThisSession(), isFalse);
        await next.arm();
        expect(
          await markerIn(const RunSession(boot: 'b')).wasLeftInThisSession(),
          isTrue,
        );
      },
    );
    test('where nobody can tell, the run counts as ended by itself', () async {
      // A version before this one armed it.
      File('${dir.path}/unclean_exit.marker')
          .writeAsStringSync('2026-10-20T09:30:15.250Z');
      expect(await markerIn(here).wasLeftInThisSession(), isTrue);
      // The system said nothing then, or says nothing now, or fails.
      await markerIn(null).arm();
      expect(await markerIn(here).wasLeftInThisSession(), isTrue);
      await markerIn(here).arm();
      expect(await markerIn(null).wasLeftInThisSession(), isTrue);
      final failing = UncleanExitMarker(
        dir,
        session: () => Future.error(StateError('no answer')),
      );
      expect(await failing.wasLeftInThisSession(), isTrue);
      // Its second line is no session.
      File('${dir.path}/unclean_exit.marker')
          .writeAsStringSync('2026-10-20T09:30:15.250Z\n[1');
      expect(await markerIn(here).wasLeftInThisSession(), isTrue);
    });
    test('the marker is armed before the system has answered', () async {
      final answer = Completer<RunSession?>();
      final marker = UncleanExitMarker(dir, session: () => answer.future);
      final armed = marker.arm();
      while (!marker.file.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      answer.complete(here);
      await armed;
      expect(marker.file.readAsLinesSync(), hasLength(2));
      expect(await markerIn(here).wasLeftInThisSession(), isTrue);
    });
    test('an answer that takes long is written when it comes, but not into a '
        'marker that is disarmed by then', () async {
      for (final isDisarmed in [false, true]) {
        final answer = Completer<RunSession?>();
        final marker = UncleanExitMarker(dir, session: () => answer.future);
        await marker.arm();
        if (isDisarmed) await marker.disarm();
        answer.complete(here);
        await pumpEventQueue();
        // Behind whatever the answer has begun.
        await marker.wasLeftArmed();
        if (isDisarmed) {
          expect(marker.file.existsSync(), isFalse);
        } else {
          expect(marker.file.readAsLinesSync().last, here.encode());
        }
      }
    });
    test(
      'it asks once, and a system that never answers is left alone',
      () async {
        var asked = 0;
        final marker = UncleanExitMarker(
          dir,
          session: () {
            asked++;
            return Completer<RunSession?>().future;
          },
        );
        await marker.arm();
        await marker.disarm();
        await marker.arm();
        expect(asked, 1);
        expect(marker.file.existsSync(), isTrue);
      },
    );
  });

  group('a failure in the log', () {
    setUp(() {
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
    });

    /// The marker's warnings in talker's history, oldest first.
    List<String?> markerWarnings() => [
      for (final data in talker.history)
        if (data.logLevel == talker_api.LogLevel.warning &&
            (data.message ?? '').startsWith('Unclean-exit marker'))
          data.message,
    ];

    test('a write that fails is logged once, however often it fails', () async {
      final blocker = File('${dir.path}/blocker')..writeAsStringSync('x');
      final marker = UncleanExitMarker(Directory(blocker.path));
      for (var i = 0; i < 3; i++) {
        await marker.arm();
      }
      expect(markerWarnings(), [
        'Unclean-exit marker: could not write unclean_exit.marker',
      ]);
    });

    test('each kind of failure is logged once on a marker', () async {
      // A directory in its place, which the marker can neither write nor
      // delete, and a stat that fails.
      Directory('${dir.path}/unclean_exit.marker').createSync();
      await IOOverrides.runWithIOOverrides(() async {
        final marker = UncleanExitMarker(dir);
        for (var i = 0; i < 3; i++) {
          await marker.wasLeftArmed();
          await marker.arm();
          await marker.disarm();
        }
      }, _StatSpy(failure: const FileSystemException('no stat')));
      expect(markerWarnings(), [
        'Unclean-exit marker: could not read unclean_exit.marker',
        'Unclean-exit marker: could not write unclean_exit.marker',
        'Unclean-exit marker: could not delete unclean_exit.marker',
      ]);
    });

    test('a marker that is simply not there is no failure', () async {
      final marker = UncleanExitMarker(dir);
      expect(await marker.wasLeftArmed(), isFalse);
      await marker.disarm();
      await marker.arm();
      await marker.disarm();
      await marker.disarm();
      expect(markerWarnings(), isEmpty);
    });

    test('a run that ended on purpose is no failure without a marker, and one '
        'where it cannot be deleted', () async {
      await UncleanExitMarker(dir).excuseLastRun();
      expect(markerWarnings(), isEmpty);
      Directory('${dir.path}/unclean_exit.marker').createSync();
      await UncleanExitMarker(dir).excuseLastRun();
      expect(markerWarnings(), [
        'Unclean-exit marker: could not delete unclean_exit.marker',
      ]);
    });
  });

  group('a run that ended on purpose', () {
    test('has left nothing, though it could not disarm', () async {
      await UncleanExitMarker(dir).arm();
      final next = UncleanExitMarker(dir);
      unawaited(next.excuseLastRun());
      expect(await next.wasLeftArmed(), isFalse);
      // What this run arms counts as ever.
      await next.arm();
      expect(await UncleanExitMarker(dir).wasLeftArmed(), isTrue);
    });
  });
}
