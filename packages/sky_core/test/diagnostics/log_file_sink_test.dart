import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

LogEntry e(String message, {LogLevel level = LogLevel.info}) =>
    LogEntry(time: DateTime.utc(2026, 10, 20), level: level, message: message);

/// The durations of the timers [body] creates, and of those its timer callbacks
/// go on to create. The list keeps growing after this returns, so a test can
/// wait and then see that nothing else was scheduled. A periodic timer fails
/// the test: it would wake the app up while nothing is logged.
List<Duration> timersCreatedBy(void Function() body) {
  final created = <Duration>[];
  runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer: (_, parent, zone, duration, callback) {
        created.add(duration);
        return parent.createTimer(zone, duration, callback);
      },
      createPeriodicTimer: (_, parent, zone, duration, callback) {
        throw StateError('a periodic timer of $duration');
      },
    ),
  );
  return created;
}

/// The lines of [file], without their newlines.
List<String> linesOf(File file) =>
    LineSplitter.split(file.readAsStringSync()).toList();

/// Waits until [file] holds [text], looking every 10 ms, and fails the test
/// when it does not within 5 s.
Future<void> untilFileHolds(File file, String text) async {
  final waited = Stopwatch()..start();
  while (!(file.existsSync() && file.readAsStringSync().contains(text))) {
    if (waited.elapsed > const Duration(seconds: 5)) {
      fail('${file.path} does not hold "$text" after 5 s');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// A directory that a sink cannot create until the test opens it, so the
/// sink's first flush holds there, before it touches a file. Its path is a
/// real directory's, where the sink writes as usual once it is open.
///
/// A sink asks its directory only for its path and to be created. Any other
/// member is recorded in [unexpected], and then fails as an unimplemented one
/// would, so a test can check that none was used: the sink swallows the
/// failure itself.
class _HeldDirectory implements Directory {
  _HeldDirectory(this._inner);

  final Directory _inner;
  final Completer<void> _gate = Completer<void>();

  /// How many times the sink began to create the directory.
  int creates = 0;

  /// The members used that this double does not forward.
  final List<Symbol> unexpected = [];

  /// Lets the creation that waits, and every later one, go ahead.
  void open() => _gate.complete();

  @override
  String get path => _inner.path;

  @override
  Future<Directory> create({bool recursive = false}) async {
    creates++;
    await _gate.future;
    return _inner.create(recursive: recursive);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    unexpected.add(invocation.memberName);
    return super.noSuchMethod(invocation);
  }
}

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('log_sink'));
  tearDown(() => dir.delete(recursive: true));
  test('flushNow writes the buffered lines to app.log', () async {
    final sink = LogFileSink(dir: dir);
    sink.write(e('hello'));
    await sink.flushNow();
    expect(await sink.currentFile.readAsString(), contains('I hello'));
    expect(sink.debugTimerArmed, isFalse);
    await sink.close();
  });
  test('lines are written on their own after the interval', () async {
    final sink = LogFileSink(
      dir: dir,
      flushInterval: const Duration(milliseconds: 50),
    );
    sink.write(e('later'));
    expect(sink.currentFile.existsSync(), isFalse);
    await untilFileHolds(sink.currentFile, 'later');
    expect(await sink.currentFile.readAsString(), contains('later'));
    await sink.close();
  });
  test('an error line is written without waiting for the interval', () async {
    final sink = LogFileSink(
      dir: dir,
      flushInterval: const Duration(minutes: 5),
    );
    sink.write(e('the run-up'));
    sink.write(e('it broke', level: LogLevel.error));
    await untilFileHolds(sink.currentFile, 'E it broke');
    expect(
      await sink.currentFile.readAsString(),
      allOf(contains('the run-up'), contains('E it broke')),
    );
    await sink.close();
  });
  test('rotates into app.1.log and never keeps more than two files', () async {
    final sink = LogFileSink(dir: dir, maxFileBytes: 1024);
    for (var i = 0; i < 30; i++) {
      sink.write(e('line $i ${'z' * 100}'));
      await sink.flushNow();
    }
    expect(dir.listSync().map((f) => f.uri.pathSegments.last).toSet(), {
      'app.log',
      'app.1.log',
    });
    expect(sink.currentFile.lengthSync(), lessThanOrEqualTo(1024));
    expect(sink.previousFile.lengthSync(), lessThanOrEqualTo(1024));
    expect(sink.currentFile.readAsStringSync(), contains('line 29'));
    await sink.close();
  });
  test('an unwritable directory drops lines and never throws', () async {
    final blocker = File('${dir.path}/not-a-dir')..writeAsStringSync('x');
    final sink = LogFileSink(dir: Directory(blocker.path));
    sink.write(e('lost'));
    await expectLater(sink.flushNow(), completes);
    expect(sink.droppedLines, 1);
    await sink.close();
  });
  test('a burst past the buffer cap drops the excess, and the next flush says how many', () async {
    final sink = LogFileSink(
      dir: dir,
      maxBufferedChars: 200,
      flushInterval: const Duration(minutes: 5),
    );
    for (var i = 0; i < 10; i++) {
      sink.write(e('burst $i ${'b' * 40}'));
    }
    await sink.flushNow();
    final text = await sink.currentFile.readAsString();
    expect(text, allOf(contains('burst 1'), isNot(contains('burst 2'))));
    expect(sink.droppedLines, 8);
    expect(text.trimRight().split('\n').last, '… 8 lines dropped');
    await sink.close();
  });
  // Behaviour the six tests above leave open.
  test('the first line that waits starts the clock, and later lines leave it alone', () async {
    final sink = LogFileSink(dir: dir);
    expect(sink.debugTimerArmed, isFalse);
    final first = timersCreatedBy(() {
      sink.write(e('a'));
      sink.write(e('b', level: LogLevel.warning));
      sink.write(e('c', level: LogLevel.debug));
    });
    expect(first, [const Duration(seconds: 5)]);
    expect(sink.debugTimerArmed, isTrue);
    await sink.flushNow();
    expect(sink.debugTimerArmed, isFalse);
    final next = timersCreatedBy(() => sink.write(e('d')));
    expect(next, [const Duration(seconds: 5)]);
    expect(sink.debugTimerArmed, isTrue);
    await sink.close();
    expect(sink.debugTimerArmed, isFalse);
  });
  test(
    'once the interval has run, nothing is scheduled until the next line',
    () async {
      final sink = LogFileSink(
        dir: dir,
        flushInterval: const Duration(milliseconds: 20),
      );
      final created = timersCreatedBy(() => sink.write(e('once')));
      await untilFileHolds(sink.currentFile, 'once');
      expect(sink.currentFile.readAsStringSync(), contains('once'));
      expect(sink.debugTimerArmed, isFalse);
      expect(created, [const Duration(milliseconds: 20)]);
      await sink.close();
    },
  );
  test('a burst of error lines schedules one flush, and a later burst another', () async {
    // By this clock the later burst comes 300 ms after the first one's
    // flush, past the floor between error flushes, so it is flushed on the
    // next turn too.
    var now = DateTime.utc(2026, 10, 22, 12);
    await withClock(Clock(() => now), () async {
      final sink = LogFileSink(
        dir: dir,
        flushInterval: const Duration(minutes: 5),
      );
      final burst = timersCreatedBy(() {
        for (var i = 0; i < 50; i++) {
          sink.write(e('boom $i', level: LogLevel.error));
        }
      });
      // The interval timer of the first line, and one Timer.run for all fifty.
      expect(
        burst,
        unorderedEquals([const Duration(minutes: 5), Duration.zero]),
      );
      await untilFileHolds(sink.currentFile, 'E boom 49');
      expect(linesOf(sink.currentFile), hasLength(50));
      now = now.add(const Duration(milliseconds: 300));
      final later = timersCreatedBy(
        () => sink.write(e('again', level: LogLevel.error)),
      );
      expect(
        later,
        unorderedEquals([const Duration(minutes: 5), Duration.zero]),
      );
      await sink.close();
    });
  });
  // The phase fix wave: the flush an error asks for waited on a zero-length
  // timer that nothing could take down, and the close's own flush had written
  // the line already.
  test('close takes down the flush that an error asked for, and still writes '
      'the line', () async {
    final errorFlushes = <Timer>[];
    late LogFileSink sink;
    runZoned(
      () {
        sink = LogFileSink(dir: dir, flushInterval: const Duration(minutes: 5));
        sink.write(e('boom', level: LogLevel.error));
      },
      zoneSpecification: ZoneSpecification(
        createTimer: (_, parent, zone, duration, callback) {
          final timer = parent.createTimer(zone, duration, callback);
          if (duration == Duration.zero) errorFlushes.add(timer);
          return timer;
        },
      ),
    );
    final errorFlush = errorFlushes.single;
    final closed = sink.close();
    expect(errorFlush.isActive, isFalse, reason: 'the close takes it down');
    await closed;
    expect(linesOf(sink.currentFile), [contains('E boom')]);
  });
  test('flushNow waits for the flush under way, then writes what came after it began', () async {
    final sink = LogFileSink(
      dir: dir,
      flushInterval: const Duration(minutes: 5),
    );
    sink.write(e('first'));
    final running = sink.flushNow();
    // A turn of the event loop: the flush has taken "first" and is writing it.
    await Future<void>.delayed(Duration.zero);
    sink.write(e('second'));
    await sink.flushNow();
    expect(linesOf(sink.currentFile), [
      contains('I first'),
      contains('I second'),
    ]);
    await running;
    await sink.close();
  });
  test(
    'flushNow with nothing buffered completes and creates nothing',
    () async {
      final logs = Directory('${dir.path}/logs');
      final sink = LogFileSink(dir: logs);
      await sink.flushNow();
      await sink.close();
      expect(logs.existsSync(), isFalse);
    },
  );
  test(
    'close writes what is left, stops the timer, and ignores later entries',
    () async {
      final sink = LogFileSink(
        dir: dir,
        maxBufferedChars: 200,
        flushInterval: const Duration(minutes: 5),
      );
      sink.write(e('last words'));
      await sink.close();
      expect(sink.debugTimerArmed, isFalse);
      final written = sink.currentFile.readAsStringSync();
      expect(written, contains('last words'));
      // Ten lines are more than the buffer holds, and errors would each ask for a flush.
      final later = timersCreatedBy(() {
        for (var i = 0; i < 10; i++) {
          sink.write(e('too late $i ${'x' * 40}', level: LogLevel.error));
        }
      });
      await sink.flushNow();
      await sink.close();
      expect(later, isEmpty);
      expect(sink.debugTimerArmed, isFalse);
      expect(sink.currentFile.readAsStringSync(), written);
      expect(sink.droppedLines, 0);
    },
  );
  test('the cap counts each line with its newline, and a line that exactly fits is kept', () async {
    final size = e('x').format().length + 1;
    Future<List<String>> threeLinesIntoACapOf(int cap) async {
      final sink = LogFileSink(
        dir: Directory('${dir.path}/cap$cap'),
        maxBufferedChars: cap,
        flushInterval: const Duration(minutes: 5),
      );
      for (var i = 0; i < 3; i++) {
        sink.write(e('x'));
      }
      await sink.flushNow();
      await sink.close();
      return linesOf(sink.currentFile);
    }

    // Two lines fit exactly; the third is dropped.
    expect(await threeLinesIntoACapOf(size * 2), [
      contains('I x'),
      contains('I x'),
      '… 1 lines dropped',
    ]);
    // One character short of two lines: the second is dropped as well.
    expect(await threeLinesIntoACapOf(size * 2 - 1), [
      contains('I x'),
      '… 2 lines dropped',
    ]);
  });
  test('a line longer than the whole buffer is dropped, and shorter ones still fit', () async {
    final sink = LogFileSink(
      dir: dir,
      maxBufferedChars: 100,
      flushInterval: const Duration(minutes: 5),
    );
    sink.write(e('big ${'g' * 200}'));
    sink.write(e('small'));
    await sink.flushNow();
    expect(linesOf(sink.currentFile), [
      contains('I small'),
      '… 1 lines dropped',
    ]);
    expect(sink.droppedLines, 1);
    await sink.close();
  });
  test('the cap holds while a flush is under way', () async {
    final sink = LogFileSink(
      dir: dir,
      maxBufferedChars: 200,
      flushInterval: const Duration(minutes: 5),
    );
    sink.write(e('first'));
    final running = sink.flushNow();
    await Future<void>.delayed(Duration.zero);
    for (var i = 0; i < 10; i++) {
      sink.write(e('burst $i ${'b' * 40}'));
    }
    // The flush took its lines, so the buffer began again: two fit, eight do not.
    expect(sink.droppedLines, 8);
    await running;
    await sink.flushNow();
    expect(linesOf(sink.currentFile), [
      contains('I first'),
      contains('burst 0'),
      contains('burst 1'),
      '… 8 lines dropped',
    ]);
    await sink.close();
  });
  test('an error line that the cap drops still asks for a flush', () async {
    final sink = LogFileSink(
      dir: dir,
      maxBufferedChars: 100,
      flushInterval: const Duration(minutes: 5),
    );
    // Two lines of 38 characters, and their newlines, take 78 of the 100.
    final fillers = [e('filler aaaa'), e('filler bbbb')];
    expect(fillers.map((x) => x.format().length), [38, 38]);
    fillers.forEach(sink.write);
    final created = timersCreatedBy(
      () => sink.write(e('an error that does not fit', level: LogLevel.error)),
    );
    expect(created, [Duration.zero]);
    expect(sink.droppedLines, 1);
    await sink.flushNow();
    expect(linesOf(sink.currentFile), [
      contains('I filler aaaa'),
      contains('I filler bbbb'),
      '… 1 lines dropped',
    ]);
    await sink.close();
  });
  test('each drop line counts what was dropped since the one before, and droppedLines counts all', () async {
    final sink = LogFileSink(
      dir: dir,
      maxBufferedChars: 200,
      flushInterval: const Duration(minutes: 5),
    );
    for (final round in ['one', 'two']) {
      for (var i = 0; i < 10; i++) {
        sink.write(e('$round $i ${'b' * 40}'));
      }
      await sink.flushNow();
    }
    final notices = linesOf(sink.currentFile)
        .where((line) => line.endsWith('lines dropped'));
    expect(notices, ['… 8 lines dropped', '… 8 lines dropped']);
    expect(sink.droppedLines, 16);
    await sink.close();
  });
  test('a flush that fails loses its lines, and the next drop line still reports the earlier drops', () async {
    final blocker = File('${dir.path}/blocker')..writeAsStringSync('x');
    final sink = LogFileSink(
      dir: Directory(blocker.path),
      maxBufferedChars: 250,
      flushInterval: const Duration(minutes: 5),
    );
    // An entry with an error and a stack takes four lines of text and counts as one.
    sink.write(
      LogEntry(
        time: DateTime.utc(2026, 10, 20),
        level: LogLevel.warning,
        message: 'with a stack',
        error: 'boom',
        stack: '#0 a\n#1 b',
      ),
    );
    for (var i = 0; i < 10; i++) {
      sink.write(e('burst $i ${'b' * 40}'));
    }
    // Three entries fit the buffer and eight do not.
    expect(sink.droppedLines, 8);
    // The directory cannot be created, so the three are lost with their chunk.
    await sink.flushNow();
    expect(sink.droppedLines, 11);
    blocker.deleteSync();
    // Nothing is buffered, so there is no chunk to end with a drop line.
    await sink.flushNow();
    expect(Directory(blocker.path).existsSync(), isFalse);
    sink.write(e('after'));
    await sink.flushNow();
    // The eight dropped for the cap and the three lost with the chunk. The drop
    // line that was lost with them is not an entry, so it adds nothing.
    expect(linesOf(sink.currentFile), [
      contains('I after'),
      '… 11 lines dropped',
    ]);
    expect(sink.droppedLines, 11);
    sink.write(e('and again'));
    await sink.flushNow();
    expect(linesOf(sink.currentFile).last, contains('I and again'));
    await sink.close();
  });
  group('clear', () {
    late Directory dir;
    late LogFileSink sink;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('log_clear_');
      sink = LogFileSink(dir: dir, maxFileBytes: 100);
      addTearDown(() async {
        await sink.close();
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
    });

    test('deletes both files and what waits for a flush, and the next lines '
        'start a new one', () async {
      for (var i = 0; i < 3; i++) {
        sink.write(e('old $i ${'x' * 60}'));
        await sink.flushNow();
      }
      expect(sink.previousFile.existsSync(), isTrue);
      sink.write(e('old and waiting'));
      await sink.clear();
      expect(dir.listSync(), isEmpty);
      await sink.flushNow();
      expect(dir.listSync(), isEmpty);

      sink.write(e('new'));
      await sink.flushNow();
      expect(linesOf(sink.currentFile), [contains('new')]);
      expect(sink.previousFile.existsSync(), isFalse);
    });

    test(
      'waits for the flush that runs, and is no trouble without files',
      () async {
        await sink.clear();
        sink.write(e('old'));
        unawaited(sink.flushNow());
        await sink.clear();
        expect(dir.listSync(), isEmpty);
      },
    );

    test('throws when a file stays, once both were tried, and the sink works '
        'on', () async {
      // A folder in the older file's place, which a file's delete refuses.
      Directory(sink.previousFile.path).createSync();
      sink.write(e('old'));
      await sink.flushNow();
      await expectLater(sink.clear(), throwsA(isA<FileSystemException>()));
      expect(sink.currentFile.existsSync(), isFalse);
      sink.write(e('new'));
      await sink.flushNow();
      expect(linesOf(sink.currentFile), [contains('new')]);
    });
  });

  test('a directory deleted underneath the sink is created again', () async {
    final logs = Directory('${dir.path}/logs');
    final sink = LogFileSink(dir: logs);
    sink.write(e('one'));
    await sink.flushNow();
    logs.deleteSync(recursive: true);
    sink.write(e('two'));
    await sink.flushNow();
    expect(sink.droppedLines, 1);
    sink.write(e('three'));
    await sink.flushNow();
    expect(linesOf(sink.currentFile), [
      contains('I three'),
      '… 1 lines dropped',
    ]);
    await sink.close();
  });
  test(
    'a size the sink counted on, and that went stale, is read again',
    () async {
      final sink = LogFileSink(dir: dir, maxFileBytes: 1024);
      sink.write(e('a' * 800));
      await sink.flushNow();
      sink.currentFile.deleteSync();
      // The sink still counts on the first line being in app.log, so this chunk
      // needs a rotation, and there is no file to rotate: the chunk is lost.
      sink.write(e('b' * 800));
      await sink.flushNow();
      expect(sink.droppedLines, 1);
      // It has looked again, found no file, and appends without rotating.
      sink.write(e('c' * 800));
      await sink.flushNow();
      expect(linesOf(sink.currentFile), [
        contains('c' * 800),
        '… 1 lines dropped',
      ]);
      expect(sink.droppedLines, 1);
      await sink.close();
    },
  );
  test('creates the directory, parents included, on the first flush', () async {
    final logs = Directory('${dir.path}/a/b/logs');
    final sink = LogFileSink(dir: logs);
    sink.write(e('deep'));
    expect(logs.existsSync(), isFalse);
    await sink.flushNow();
    expect(sink.currentFile.parent.uri, logs.uri);
    expect(sink.currentFile.uri.pathSegments.last, 'app.log');
    expect(sink.previousFile.parent.uri, logs.uri);
    expect(sink.previousFile.uri.pathSegments.last, 'app.1.log');
    expect(sink.currentFile.readAsStringSync(), contains('I deep'));
    await sink.close();
  });
  test(
    'a file may fill to exactly maxFileBytes, and one byte more rotates it',
    () async {
      // One line, "2026-10-20T00:00:00.000Z I x" and its newline, is 29 bytes.
      Future<int?> previousBytesAfterTwoLines(int maxFileBytes) async {
        final sink = LogFileSink(
          dir: Directory('${dir.path}/max$maxFileBytes'),
          maxFileBytes: maxFileBytes,
        );
        for (var i = 0; i < 2; i++) {
          sink.write(e('x'));
          await sink.flushNow();
        }
        await sink.close();
        return sink.previousFile.existsSync()
            ? sink.previousFile.lengthSync()
            : null;
      }

      expect(await previousBytesAfterTwoLines(58), isNull);
      expect(await previousBytesAfterTwoLines(57), 29);
    },
  );
  test(
    'appends to the app.log of an earlier run, and counts its size',
    () async {
      final roomy = Directory('${dir.path}/roomy')..createSync();
      File('${roomy.path}/app.log').writeAsStringSync('old\n' * 10);
      final appending = LogFileSink(dir: roomy, maxFileBytes: 1024);
      appending.write(e('new'));
      await appending.close();
      expect(linesOf(appending.currentFile), [
        ...List.filled(10, 'old'),
        contains('I new'),
      ]);
      expect(appending.previousFile.existsSync(), isFalse);

      final full = Directory('${dir.path}/full')..createSync();
      File('${full.path}/app.log').writeAsStringSync('old\n' * 250);
      final rotating = LogFileSink(dir: full, maxFileBytes: 1024);
      rotating.write(e('new ${'n' * 100}'));
      await rotating.close();
      expect(rotating.previousFile.readAsStringSync(), 'old\n' * 250);
      expect(linesOf(rotating.currentFile), [contains('I new')]);
    },
  );
  test('an empty app.log is not rotated, however large the chunk', () async {
    File('${dir.path}/app.1.log').writeAsStringSync('from an earlier run\n');
    final sink = LogFileSink(dir: dir, maxFileBytes: 100);
    sink.write(e('big ${'g' * 200}'));
    await sink.flushNow();
    expect(sink.previousFile.readAsStringSync(), 'from an earlier run\n');
    expect(sink.currentFile.readAsStringSync(), contains('I big'));
    expect(sink.droppedLines, 0);
    await sink.close();
  });
  test('rotation counts bytes, not characters', () async {
    final sink = LogFileSink(dir: dir, maxFileBytes: 1024);
    // Each chunk is 130 characters and 330 bytes.
    for (var i = 0; i < 12; i++) {
      sink.write(e('${'€' * 100} $i'));
      await sink.flushNow();
    }
    expect(sink.currentFile.lengthSync(), lessThanOrEqualTo(1024));
    expect(sink.previousFile.lengthSync(), lessThanOrEqualTo(1024));
    expect(sink.currentFile.readAsStringSync(), contains('€' * 100));
    await sink.close();
  });
  test(
    'a lone surrogate is written as the replacement character, not lost',
    () async {
      final sink = LogFileSink(dir: dir);
      sink.write(e('half \uD83D of a pair'));
      await sink.flushNow();
      expect(
        sink.currentFile.readAsStringSync(),
        contains('half \u{FFFD} of a pair'),
      );
      expect(sink.droppedLines, 0);
      await sink.close();
    },
  );
  test('with the defaults a full buffer of three-byte characters fits a file after a rotation', () async {
    final sink = LogFileSink(
      dir: dir,
      flushInterval: const Duration(minutes: 5),
    );
    for (var round = 0; round < 8; round++) {
      // 65 lines of 4,028 characters fill the buffer, 781,820 bytes; five more do not fit.
      for (var i = 0; i < 70; i++) {
        sink.write(e('€' * 4000));
      }
      await sink.flushNow();
      expect(sink.currentFile.lengthSync(), lessThanOrEqualTo(2097152));
      // Two chunks, 1.56 MB, still fit; the third passes 2 MiB and rotates.
      expect(sink.previousFile.existsSync(), round >= 2);
    }
    expect(sink.previousFile.lengthSync(), lessThanOrEqualTo(2097152));
    expect(sink.droppedLines, 8 * 5);
    await sink.close();
  });
  test('rotation moves whole chunks, so the two files hold the newest lines in order', () async {
    final sink = LogFileSink(dir: dir, maxFileBytes: 1024);
    for (var i = 0; i < 40; i++) {
      sink.write(e('line $i ${'z' * 100}'));
      await sink.flushNow();
    }
    final kept = [...linesOf(sink.previousFile), ...linesOf(sink.currentFile)];
    final numbers = [
      for (final line in kept)
        int.parse(RegExp(r'line (\d+) ').firstMatch(line)!.group(1)!),
    ];
    expect(numbers.length, greaterThan(7));
    expect(numbers, [for (var n = 39 - numbers.length + 1; n <= 39; n++) n]);
    await sink.close();
  });

  // The flushes an error asks for start at least 250 ms apart. A directory that
  // is never opened holds the first flush, so no file is touched.
  group('the floor between error flushes', () {
    LogFileSink heldSink() => LogFileSink(
      dir: _HeldDirectory(dir),
      flushInterval: const Duration(minutes: 5),
    );

    test('an error 10 ms after an error flush waits for the 250 ms mark, and '
        'the errors until then join it', () {
      fakeAsync((async) {
        final sink = heldSink();
        final first = timersCreatedBy(
          () => sink.write(e('one', level: LogLevel.error)),
        );
        async.elapse(const Duration(milliseconds: 10));
        final second = timersCreatedBy(
          () => sink.write(e('two', level: LogLevel.error)),
        );
        async.elapse(const Duration(milliseconds: 10));
        final third = timersCreatedBy(
          () => sink.write(e('three', level: LogLevel.error)),
        );
        expect(
          first,
          unorderedEquals([const Duration(minutes: 5), Duration.zero]),
        );
        // The first flush took the buffer, so the second line starts the
        // interval again.
        expect(
          second,
          unorderedEquals([
            const Duration(minutes: 5),
            const Duration(milliseconds: 240),
          ]),
        );
        expect(third, isEmpty);
      });
    });

    test('100 errors in one turn give one flush', () {
      fakeAsync((async) {
        final sink = heldSink();
        final created = timersCreatedBy(() {
          for (var i = 0; i < 100; i++) {
            sink.write(e('boom $i', level: LogLevel.error));
          }
        });
        async.elapse(const Duration(seconds: 1));
        expect(
          created,
          unorderedEquals([const Duration(minutes: 5), Duration.zero]),
        );
      });
    });

    test(
      'an error 300 ms after an error flush is flushed on the next turn',
      () {
        fakeAsync((async) {
          final sink = heldSink();
          sink.write(e('one', level: LogLevel.error));
          async.elapse(const Duration(milliseconds: 300));
          final later = timersCreatedBy(
            () => sink.write(e('two', level: LogLevel.error)),
          );
          expect(
            later,
            unorderedEquals([const Duration(minutes: 5), Duration.zero]),
          );
        });
      },
    );

    test('a clock that is set back does not hold an error back', () {
      fakeAsync((async) {
        var now = DateTime.utc(2026, 10, 22, 12);
        withClock(Clock(() => now), () {
          final sink = heldSink();
          sink.write(e('one', level: LogLevel.error));
          async.elapse(Duration.zero); // the error flush runs
          now = now.subtract(const Duration(hours: 1));
          final later = timersCreatedBy(
            () => sink.write(e('two', level: LogLevel.error)),
          );
          expect(
            later,
            unorderedEquals([const Duration(minutes: 5), Duration.zero]),
          );
        });
      });
    });
  });

  test('while a flush is held, errors and flushNow calls queue one flush '
      'between them, which writes all their lines', () async {
    // The clock moves 300 ms before each error, past the floor between error
    // flushes, so each error asks for a flush of its own on the next turn.
    var now = DateTime.utc(2026, 10, 22, 12);
    await withClock(Clock(() => now), () async {
      final held = _HeldDirectory(dir);
      final sink = LogFileSink(
        dir: held,
        flushInterval: const Duration(minutes: 5),
      );
      sink.write(e('first'));
      final running = sink.flushNow();
      // A turn of the event loop: the flush has taken "first" and waits on the
      // directory.
      await Future<void>.delayed(Duration.zero);
      sink.write(e('second'));
      final queued = sink.flushNow();
      for (var i = 0; i < 20; i++) {
        now = now.add(const Duration(milliseconds: 300));
        sink.write(e('error $i', level: LogLevel.error));
        expect(sink.flushNow(), same(queued), reason: 'call $i');
        // The error's own flush runs, and joins the queued one too.
        await Future<void>.delayed(Duration.zero);
      }
      expect(sink.flushNow(), same(queued));
      held.open();
      await queued;
      await running;
      expect(linesOf(sink.currentFile), [
        contains('I first'),
        contains('I second'),
        for (var i = 0; i < 20; i++) contains('E error $i'),
      ]);
      expect(held.creates, 1);
      expect(held.unexpected, isEmpty);
      await sink.close();
    });
  });
}
