import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/app/diagnostics/safe_start.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' as talker_api show LogLevel;

/// Slows the reads and the writes of the code under test, and fails its writes
/// when it is told to. It sees every [File] made while it is installed, and a
/// [SafeStart] makes its file in its constructor, so the instance to watch is
/// the one built inside `runWithIOOverrides`.
base class _FaultyFiles extends IOOverrides {
  _FaultyFiles({
    this.read = Duration.zero,
    this.write = Duration.zero,
    this.failWrites = false,
  });

  /// How long a read waits before it starts.
  final Duration read;

  /// How long a write waits before it starts.
  final Duration write;

  /// Whether every write throws.
  final bool failWrites;

  @override
  File createFile(String path) => _FaultyFile(super.createFile(path), this);
}

/// A [File] that forwards the few members a [SafeStart] and
/// `writeFileAtomically` use, with the faults its [_FaultyFiles] says. Any other
/// member throws, so code that went another way could not slip past it: it
/// would fail its test.
class _FaultyFile implements File {
  _FaultyFile(this._inner, this._faults);

  final File _inner;
  final _FaultyFiles _faults;

  @override
  String get path => _inner.path;

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async {
    if (_faults.read > Duration.zero) await Future<void>.delayed(_faults.read);
    return _inner.readAsString(encoding: encoding);
  }

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    if (_faults.write > Duration.zero) {
      await Future<void>.delayed(_faults.write);
    }
    if (_faults.failWrites) throw const FileSystemException('no write');
    return _inner.writeAsString(
      contents,
      mode: mode,
      encoding: encoding,
      flush: flush,
    );
  }

  @override
  Future<File> rename(String newPath) => _inner.rename(newPath);

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      _inner.delete(recursive: recursive);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('safe_start_'));
  tearDown(() => dir.deleteSync(recursive: true));
  // Safe start logs its failures through talker, which prints them outside a
  // release build. The tests that look read them from talker's history, so the
  // printing is kept out of the run.
  setUp(() {
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = originalDebugPrint);
  });

  /// The file the count is kept in.
  File countFile() => File(p.join(dir.path, 'startup_attempts'));

  List<Object> summary(SafeStartDecision d) => [
    d.skipExtensions,
    d.failedStarts,
  ];

  test('the first launch starts normally', () async {
    expect(summary(await SafeStart(dir).evaluate()), [false, 0]);
  });
  test(
    'two launches in a row that never complete make the third skip extensions',
    () async {
      await SafeStart(dir).evaluate();
      await SafeStart(dir).evaluate();
      expect(summary(await SafeStart(dir).evaluate()), [true, 2]);
    },
  );
  test('a completed start resets the count', () async {
    final first = SafeStart(dir);
    await first.evaluate();
    await first.markStartupComplete();
    await SafeStart(dir).evaluate();
    expect(summary(await SafeStart(dir).evaluate()), [false, 1]);
  });
  test('evaluate twice in one launch counts once', () async {
    final s = SafeStart(dir);
    await s.evaluate();
    await s.evaluate();
    expect((await SafeStart(dir).evaluate()).failedStarts, 1);
  });
  test('an unreadable count starts normally', () async {
    File('${dir.path}/startup_attempts').writeAsStringSync('garbage');
    expect((await SafeStart(dir).evaluate()).skipExtensions, isFalse);
  });

  // Beyond the five above. Each test pins a clause they leave unchecked.
  group('the decision', () {
    test('normal is a start with nothing skipped and nothing failed', () async {
      expect(summary(SafeStartDecision.normal), [false, 0]);
      // And it is what a first launch decides.
      expect(
        summary(await SafeStart(dir).evaluate()),
        summary(SafeStartDecision.normal),
      );
    });
    test(
      'launches that keep failing keep skipping, and keep counting',
      () async {
        for (var i = 0; i < 3; i++) {
          await SafeStart(dir).evaluate();
        }
        expect(summary(await SafeStart(dir).evaluate()), [true, 3]);
        expect(summary(await SafeStart(dir).evaluate()), [true, 4]);
      },
    );
    test(
      'a completed start resets the count after extensions were skipped',
      () async {
        await SafeStart(dir).evaluate();
        await SafeStart(dir).evaluate();
        final skipping = SafeStart(dir);
        expect(summary(await skipping.evaluate()), [true, 2]);
        await skipping.markStartupComplete();
        expect(summary(await SafeStart(dir).evaluate()), [false, 0]);
      },
    );
    test(
      'the threshold is the number of failed starts that makes the next skip',
      () async {
        for (var i = 0; i < 2; i++) {
          await SafeStart(dir, threshold: 3).evaluate();
        }
        expect(summary(await SafeStart(dir, threshold: 3).evaluate()), [
          false,
          2,
        ]);
        expect(summary(await SafeStart(dir, threshold: 3).evaluate()), [
          true,
          3,
        ]);
      },
    );
  });

  group('the count file', () {
    test('is startup_attempts, plain text, with no other file left', () async {
      final s = SafeStart(dir);
      await s.evaluate();
      expect(countFile().readAsStringSync(), '1');
      await s.markStartupComplete();
      expect(countFile().readAsStringSync(), '0');
      expect(dir.listSync().map((e) => p.basename(e.path)), [
        'startup_attempts',
      ]);
    });
    test('reads a count with white space around it', () async {
      countFile().writeAsStringSync(' 2\n');
      expect(summary(await SafeStart(dir).evaluate()), [true, 2]);
    });
    test(
      'reads a count that is not a whole number, or is below 0, as 0',
      () async {
        for (final text in ['', '-3', '1.5', 'two', '2 3']) {
          countFile().writeAsStringSync(text);
          expect(summary(await SafeStart(dir).evaluate()), [
            false,
            0,
          ], reason: '"$text"');
          expect(countFile().readAsStringSync(), '1', reason: '"$text"');
        }
      },
    );
    test('reads a count it cannot decode as UTF-8 as 0', () async {
      countFile().writeAsBytesSync([0xFF, 0xFE, 0x32]);
      expect(summary(await SafeStart(dir).evaluate()), [false, 0]);
    });
    test('reads a directory in its place as 0 and leaves it alone', () async {
      final directory = Directory(countFile().path)..createSync();
      File(p.join(directory.path, 'inside')).writeAsStringSync('kept');
      final s = SafeStart(dir);
      expect(summary(await s.evaluate()), [false, 0]);
      await expectLater(s.markStartupComplete(), completes);
      expect(File(p.join(directory.path, 'inside')).readAsStringSync(), 'kept');
      expect(File('${countFile().path}.tmp').existsSync(), isFalse);
    });
  });

  group('no failure throws', () {
    test('a count that cannot be saved still gives the decision', () async {
      countFile().writeAsStringSync('2');
      final decision = await IOOverrides.runWithIOOverrides(() async {
        final s = SafeStart(dir);
        final decision = await s.evaluate();
        await expectLater(s.markStartupComplete(), completes);
        return decision;
      }, _FaultyFiles(failWrites: true));
      expect(summary(decision), [true, 2]);
      expect(countFile().readAsStringSync(), '2');
    });
    test(
      'a directory that is not there starts normally and stays not there',
      () async {
        final missing = Directory(p.join(dir.path, 'absent'));
        final s = SafeStart(missing);
        expect(summary(await s.evaluate()), [false, 0]);
        await expectLater(s.markStartupComplete(), completes);
        expect(missing.existsSync(), isFalse);
      },
    );
    test('a directory that is a file starts normally', () async {
      final blocker = File(p.join(dir.path, 'blocker'))..writeAsStringSync('x');
      final s = SafeStart(Directory(blocker.path));
      expect(summary(await s.evaluate()), [false, 0]);
      await expectLater(s.markStartupComplete(), completes);
      expect(blocker.readAsStringSync(), 'x');
    });
  });

  group('a failure in the log', () {
    setUp(() {
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
    });

    /// Safe start's warnings in talker's history, oldest first.
    List<String?> safeStartWarnings() => [
      for (final data in talker.history)
        if (data.logLevel == talker_api.LogLevel.warning &&
            (data.message ?? '').startsWith('Safe start'))
          data.message,
    ];

    test('a write that fails is logged once, across both calls', () async {
      await IOOverrides.runWithIOOverrides(() async {
        final s = SafeStart(dir);
        await s.evaluate();
        await s.markStartupComplete();
      }, _FaultyFiles(failWrites: true));
      expect(safeStartWarnings(), [
        'Safe start: could not write startup_attempts',
      ]);
    });

    test('a count that cannot be read is logged', () async {
      countFile().writeAsBytesSync([0xFF, 0xFE, 0x32]);
      final s = SafeStart(dir);
      await s.evaluate();
      await s.markStartupComplete();
      expect(safeStartWarnings(), [
        'Safe start: could not read startup_attempts',
      ]);
    });

    test('a first launch, with no count yet, is no failure', () async {
      final s = SafeStart(dir);
      await s.evaluate();
      await s.markStartupComplete();
      countFile().writeAsStringSync('no number');
      await SafeStart(dir).evaluate();
      expect(safeStartWarnings(), isEmpty);
    });
  });

  group('the calls', () {
    test('evaluate answers once the new count is on the disk', () async {
      // Made here, outside the overrides, so that the test reads it as it is.
      final file = countFile();
      await IOOverrides.runWithIOOverrides(() async {
        await SafeStart(dir).evaluate();
        expect(file.readAsStringSync(), '1');
      }, _FaultyFiles(write: const Duration(milliseconds: 100)));
    });
    test('a reset made right after evaluate lands after its count', () async {
      // A slow read lets a reset that overtakes evaluate land first, and then
      // evaluate's count overwrites it.
      await IOOverrides.runWithIOOverrides(() async {
        final s = SafeStart(dir);
        final evaluated = s.evaluate();
        final completed = s.markStartupComplete();
        await Future.wait<Object?>([evaluated, completed]);
      }, _FaultyFiles(read: const Duration(milliseconds: 100)));
      expect(countFile().readAsStringSync(), '0');
      expect(summary(await SafeStart(dir).evaluate()), [false, 0]);
    });
    test('a slow write is not overtaken by the reset made after it', () async {
      await IOOverrides.runWithIOOverrides(() async {
        final s = SafeStart(dir);
        unawaited(s.evaluate());
        await s.markStartupComplete();
      }, _FaultyFiles(write: const Duration(milliseconds: 100)));
      expect(countFile().readAsStringSync(), '0');
    });
    test(
      'a second evaluate returns the first future and its decision',
      () async {
        countFile().writeAsStringSync('2');
        final s = SafeStart(dir);
        final first = s.evaluate();
        expect(s.evaluate(), same(first));
        final decision = await first;
        await s.markStartupComplete();
        // Not decided again from the count that is in the file now.
        expect(await s.evaluate(), same(decision));
        expect(summary(decision), [true, 2]);
        expect(countFile().readAsStringSync(), '0');
      },
    );
    test(
      'a second markStartupComplete is the first one and writes nothing',
      () async {
        final s = SafeStart(dir);
        final first = s.markStartupComplete();
        expect(s.markStartupComplete(), same(first));
        await first;
        countFile().writeAsStringSync('5');
        await s.markStartupComplete();
        expect(countFile().readAsStringSync(), '5');
      },
    );
  });

  group('an app that ended itself on purpose', () {
    test('is no failed start, however far it had come', () async {
      // It was still starting.
      await SafeStart(dir).evaluate();
      final second = SafeStart(dir);
      unawaited(second.excuseLastRun());
      expect(summary(await second.evaluate()), [false, 0]);
      // It had started.
      await second.markStartupComplete();
      final third = SafeStart(dir);
      unawaited(third.excuseLastRun());
      expect(summary(await third.evaluate()), [false, 0]);
      expect(countFile().readAsStringSync(), '1');
    });

    test('takes no failure from those before it', () async {
      countFile().writeAsStringSync('2');
      await SafeStart(dir).evaluate();
      final next = SafeStart(dir);
      unawaited(next.excuseLastRun());
      expect(summary(await next.evaluate()), [true, 2]);
    });

    test(
      'is asked for without an error where nothing can be written',
      () async {
        countFile().writeAsStringSync('2');
        await IOOverrides.runWithIOOverrides(
          () => SafeStart(dir).excuseLastRun(),
          _FaultyFiles(failWrites: true),
        );
        expect(countFile().readAsStringSync(), '2');
      },
    );
  });
}
