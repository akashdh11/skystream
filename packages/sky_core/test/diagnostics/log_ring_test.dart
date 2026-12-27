import 'dart:async';
import 'dart:math';

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

LogEntry e(String message, {LogLevel level = LogLevel.info}) =>
    LogEntry(time: DateTime.utc(2026, 10, 20), level: level, message: message);
void main() {
  test('keeps the newest entries, oldest first, and a snapshot is a copy', () {
    final ring = LogRing(capacity: 3);
    for (var i = 0; i < 5; i++) {
      ring.add(e('m$i'));
    }
    final snap = ring.snapshot();
    ring.add(e('m5'));
    expect(snap.map((x) => x.message), ['m2', 'm3', 'm4']);
  });
  test('cuts a long field and marks the cut', () {
    final ring = LogRing(maxEntryChars: 10)..add(e('x' * 50));
    expect(ring.snapshot().single.message, '${'x' * 10}... [truncated]');
  });
  test('2,000 entries of 4,000 characters stay within the total budget', () {
    final ring = LogRing();
    for (var i = 0; i < 2000; i++) {
      ring.add(e('y' * 4000));
    }
    expect(ring.totalChars, lessThanOrEqualTo(1000000));
    expect(ring.snapshot().last.message, 'y' * 4000);
  });
  test('entries reach listeners synchronously, and a listener that logs does not throw', () {
    final ring = LogRing();
    final seen = <String>[];
    ring.entries.listen((x) {
      seen.add(x.message);
      if (x.message == 'a') ring.add(e('from listener'));
    });
    ring.add(e('a'));
    expect(seen, ['a', 'from listener']);
    expect(ring.snapshot().map((x) => x.message), ['a', 'from listener']);
  });
  test('format() renders time, level letter, message, error and stack', () {
    final line = LogEntry(
      time: DateTime.utc(2026, 10, 20, 13, 4, 5, 123),
      level: LogLevel.warning,
      message: 'm',
      error: 'boom',
      stack: '#0 a\n#1 b',
    ).format();
    expect(line, '2026-10-20T13:04:05.123Z W m\n  ! boom\n  #0 a\n  #1 b');
  });
  // Behaviour the five tests above leave open.
  test('an entry a listener adds is stored at once, delivered after the current one', () {
    final ring = LogRing();
    final events = <String>[];
    List<String> stored() => ring.snapshot().map((x) => x.message).toList();
    ring.entries.listen((x) {
      events.add('delivered ${x.message}');
      if (x.message == 'a') {
        ring.add(e('b'));
        events.add('stored ${stored()}');
      }
    });
    ring.add(e('a'));
    expect(events, ['delivered a', 'stored [a, b]', 'delivered b']);
  });
  test('entries added during delivery arrive in the order they were added', () {
    final ring = LogRing();
    final seen = <String>[];
    ring.entries.listen((x) {
      seen.add(x.message);
      if (x.message == 'a') {
        ring.add(e('b'));
        ring.add(e('c'));
      } else if (x.message == 'b') {
        ring.add(e('d'));
      }
    });
    ring.add(e('a'));
    expect(seen, ['a', 'b', 'c', 'd']);
  });
  test('a listener that throws does not stop later entries from arriving', () {
    final ring = LogRing();
    final seen = <String>[];
    final errors = <Object>[];
    runZonedGuarded(() {
      ring.entries.listen((x) {
        seen.add(x.message);
        if (x.message == 'bad') throw StateError('listener failed');
      });
    }, (error, stack) => errors.add(error));
    ring.add(e('bad'));
    ring.add(e('good'));
    expect(seen, ['bad', 'good']);
    expect(errors, hasLength(1));
  });
  test('drops the oldest entries first when the total budget is exceeded', () {
    final ring = LogRing(maxTotalChars: 10);
    ring.add(e('aaaa'));
    ring.add(e('bbbb'));
    expect(ring.totalChars, 8);
    ring.add(e('cccc'));
    expect(ring.snapshot().map((x) => x.message), ['bbbb', 'cccc']);
    expect(ring.totalChars, 8);
    ring.add(e('dddddddd'));
    expect(ring.snapshot().map((x) => x.message), ['dddddddd']);
    expect(ring.length, 1);
    expect(ring.totalChars, 8);
  });
  test('an entry longer than the whole budget is delivered but not kept', () {
    final seen = <String>[];
    final ring = LogRing(maxTotalChars: 10);
    ring.entries.listen((x) => seen.add(x.message));
    ring.add(e('x' * 11));
    expect(seen, ['x' * 11]);
    expect(ring.length, 0);
    expect(ring.totalChars, 0);
    expect(ring.snapshot(), isEmpty);
  });
  test('length and totalChars count every field as stored, after the cut', () {
    const mark = '... [truncated]';
    final ring = LogRing(maxEntryChars: 4);
    final long = LogEntry(
      time: DateTime.utc(2026),
      level: LogLevel.error,
      message: 'abcdefgh',
      error: 'ab',
      stack: 'xyz',
    );
    expect(long.length, 8 + 2 + 3);
    ring.add(long);
    final stored = ring.snapshot().single;
    expect(stored.length, 4 + mark.length + 2 + 3);
    ring.add(e('abc'));
    expect(ring.totalChars, stored.length + 3);
  });
  test(
    'cuts error and stack too, and leaves a field of exactly the limit alone',
    () {
      final ring = LogRing(maxEntryChars: 5);
      ring.add(
        LogEntry(
          time: DateTime.utc(2026),
          level: LogLevel.error,
          message: 'mmmmm',
          error: 'e' * 9,
          stack: 's' * 6,
        ),
      );
      ring.add(e('plain'));
      final [long, plain] = ring.snapshot();
      expect(long.message, 'mmmmm');
      expect(long.error, 'eeeee... [truncated]');
      expect(long.stack, 'sssss... [truncated]');
      expect(plain.error, isNull);
      expect(plain.stack, isNull);
    },
  );
  test('clear() empties the ring, and it keeps working afterwards', () {
    final ring = LogRing(capacity: 3);
    for (var i = 0; i < 5; i++) {
      ring.add(e('m$i'));
    }
    ring.clear();
    expect(ring.length, 0);
    expect(ring.totalChars, 0);
    expect(ring.snapshot(), isEmpty);
    ring.add(e('n0'));
    ring.add(e('n1'));
    expect(ring.snapshot().map((x) => x.message), ['n0', 'n1']);
    expect(ring.length, 2);
    expect(ring.totalChars, 4);
  });
  test(
    'holds what a plain list would under the same limits, wrapping included',
    () {
      final random = Random(7);
      final ring = LogRing(capacity: 5, maxEntryChars: 12, maxTotalChars: 40);
      final model = <String>[];
      var modelChars = 0;
      for (var i = 0; i < 500; i++) {
        final message = '$i:${'z' * random.nextInt(8)}';
        ring.add(e(message));
        model.add(message);
        modelChars += message.length;
        if (model.length > 5) modelChars -= model.removeAt(0).length;
        while (modelChars > 40) {
          modelChars -= model.removeAt(0).length;
        }
        expect(ring.snapshot().map((x) => x.message), model, reason: 'add $i');
        expect(ring.length, model.length, reason: 'add $i');
        expect(ring.totalChars, modelChars, reason: 'add $i');
      }
    },
  );
  test('format() gives each level its letter and writes the time in UTC', () {
    final local = DateTime.utc(2026, 10, 20, 13, 4, 5, 123).toLocal();
    expect(
      [
        for (final level in LogLevel.values)
          LogEntry(time: local, level: level, message: 'm').format(),
      ],
      [
        '2026-10-20T13:04:05.123Z D m',
        '2026-10-20T13:04:05.123Z I m',
        '2026-10-20T13:04:05.123Z W m',
        '2026-10-20T13:04:05.123Z E m',
      ],
    );
    final withError = LogEntry(
      time: local,
      level: LogLevel.error,
      message: 'm',
      error: 'boom',
    );
    expect(withError.format(), '2026-10-20T13:04:05.123Z E m\n  ! boom');
  });
  test('format() skips empty stack lines, so the newline that ends a StackTrace adds none', () {
    final time = DateTime.utc(2026, 10, 20);
    final entry = LogEntry(
      time: time,
      level: LogLevel.error,
      message: 'm',
      stack: '#0 a\n\n#1 b\n',
    );
    expect(entry.format(), '2026-10-20T00:00:00.000Z E m\n  #0 a\n  #1 b');
    final empty = LogEntry(
      time: time,
      level: LogLevel.error,
      message: 'm',
      stack: '',
    );
    expect(empty.format(), '2026-10-20T00:00:00.000Z E m');
    final real = LogEntry(
      time: time,
      level: LogLevel.error,
      message: 'm',
      error: 'boom',
      stack: StackTrace.current.toString(),
    );
    expect(
      real.format().split('\n'),
      everyElement(
        predicate<String>((line) => line.trim().isNotEmpty, 'is not blank'),
      ),
    );
  });
}
