import 'dart:convert' show utf8;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show LogEntry, LogFileSink, LogLevel, LogRing;
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show logRingProvider;
import 'package:skystream/common/diagnostics/log_tail.dart';
import 'package:skystream/core/logger/app_logger.dart' show attachLogFileSink;

final DateTime _start = DateTime.utc(2026, 12, 22, 20, 14, 3, 120);

LogEntry _entry(
  int second,
  String message, {
  LogLevel level = LogLevel.info,
  String? error,
  String? stack,
}) => LogEntry(
  time: _start.add(Duration(seconds: second)),
  level: level,
  message: message,
  error: error,
  stack: stack,
);

String _written(List<LogEntry> entries) =>
    [for (final entry in entries) '${entry.format()}\n'].join();

void main() {
  late Directory folder;
  late File older;
  late File newer;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('log_tail');
    older = File(p.join(folder.path, 'app.1.log'));
    newer = File(p.join(folder.path, 'app.log'));
  });
  tearDown(() => folder.deleteSync(recursive: true));

  List<LoggedEntry> read({int most = kLogTailBytes}) =>
      readLogTail([older.path, newer.path], most: most);

  group('the end of the files', () {
    test('is both of them, the newest entry first', () {
      older.writeAsStringSync(_written([_entry(0, 'one'), _entry(1, 'two')]));
      newer.writeAsStringSync(
        _written([
          _entry(2, 'three', level: LogLevel.warning),
          _entry(3, 'four', level: LogLevel.error),
          _entry(4, 'five', level: LogLevel.debug),
        ]),
      );
      final entries = read();
      expect(
        [for (final entry in entries) entry.text],
        ['five', 'four', 'three', 'two', 'one'],
      );
      expect(
        [for (final entry in entries) entry.level],
        [
          LogLevel.debug,
          LogLevel.error,
          LogLevel.warning,
          LogLevel.info,
          LogLevel.info,
        ],
      );
      expect(entries.last.time, _start);
    });

    test('is what there is when one file or both are missing', () {
      expect(read(), isEmpty);
      newer.writeAsStringSync('');
      expect(read(), isEmpty);
      newer.writeAsStringSync(_written([_entry(0, 'one')]));
      expect(read().single.text, 'one');
      newer.deleteSync();
      // Something else in the file's place.
      Directory(newer.path).createSync();
      older.writeAsStringSync(_written([_entry(0, 'older')]));
      expect(read().single.text, 'older');
    });

    test('has an entry of several lines whole', () {
      newer.writeAsStringSync(
        _written([
          _entry(
            0,
            'first\nsecond',
            level: LogLevel.error,
            error: 'FormatException: x\nat 3',
            stack: '#0      f (package:a/b.dart:1:2)\n#1      g (c.dart:3)\n',
          ),
          _entry(1, 'next'),
        ]),
      );
      final entries = read();
      expect(entries, hasLength(2));
      expect(
        entries.last.text,
        'first\nsecond\n  ! FormatException: x\nat 3\n'
        '  #0      f (package:a/b.dart:1:2)\n  #1      g (c.dart:3)',
      );
    });

    test('starts with the first whole entry that fits', () {
      older.writeAsStringSync(
        _written([for (var i = 0; i < 100; i++) _entry(i, 'older $i')]),
      );
      newer.writeAsStringSync(
        _written([for (var i = 100; i < 110; i++) _entry(i, 'newer $i')]),
      );
      final line = utf8.encode(_written([_entry(100, 'newer 100')])).length;
      // The newer file, and four entries and a half of the older one.
      final entries = read(most: newer.lengthSync() + 4 * line + line ~/ 2);
      expect(entries.first.text, 'newer 109');
      expect(entries, hasLength(14));
      expect(entries.last.text, 'older 96');
      // Only the newer one is opened when it is enough.
      expect(read(most: 3 * line).map((entry) => entry.text), [
        'newer 109',
        'newer 108',
        'newer 107',
      ]);
    });

    test('has a letter that is cut in two, and an entry that broke off', () {
      final whole = utf8.encode(_written([_entry(0, 'ಕನ್ನಡ ' * 40)]));
      newer.writeAsBytesSync([
        ...whole.sublist(whole.length - 101),
        ...utf8.encode(_written([_entry(1, 'whole')])),
        // The app died in the middle of a line, and went on after it.
        ...utf8.encode(_entry(2, 'broken o').format()),
        ...utf8.encode(_written([_entry(3, 'after the crash')])),
        // And in the middle of a letter, at the end.
        ...utf8.encode(_entry(4, 'half a letter ಕ').format()).sublist(0, 43),
      ]);
      final texts = [for (final entry in read()) entry.text];
      expect(texts.sublist(1), ['after the crash', 'broken o', 'whole']);
      expect(texts.first, startsWith('half a lette'));
    });

    test('is cleaned once more', () {
      // Lines that a version before this one wrote as they came, in both files.
      for (final file in [older, newer]) {
        file.writeAsStringSync(
          '${_start.toIso8601String()} I open '
          'https://cdn.example.com/a/b/c.m3u8?t=abcdefgh\n'
          '  ! from https://user.example.com/x/y\n'
          '  #0      f (package:a/b.dart:1:2)\n',
        );
      }
      final entries = read();
      expect(entries, hasLength(2));
      for (final LoggedEntry(:text) in entries) {
        expect(text, isNot(contains('abcdefgh')));
        expect(text, contains('cdn.example.com'));
        expect(text, isNot(contains('/x/y')));
        expect(text, contains('#0      f (package:a/b.dart:1:2)'));
      }
    });
  });

  test('100,000 characters that nearly are a head take no time', () {
    for (final text in [
      '2026-12-22T20:14:03.' * 5000,
      '0' * 100000,
      '2026-12-22T20:14:03.120Z ' * 4000,
    ]) {
      final used = threadTime(() => expect(logEntriesIn(text), isEmpty));
      expect(used, lessThan(const Duration(seconds: 1)));
    }
  });

  group('the provider', () {
    late ProviderContainer container;
    late LogRing ring;

    setUp(() {
      ring = LogRing();
      container = ProviderContainer(
        overrides: [logRingProvider.overrideWithValue(ring)],
      );
      addTearDown(container.dispose);
    });

    test('writes what waits first, then reads the files', () async {
      final sink = LogFileSink(dir: folder);
      addTearDown(sink.close);
      attachLogFileSink(sink, ring: ring);
      ring.add(_entry(0, 'just now'));
      await pumpEventQueue();
      final entries = await container.read(logTailProvider.future);
      expect(entries.single.text, 'just now');
      expect(newer.existsSync(), isTrue);
    });

    test('shows what this run logged when there is no file', () async {
      final sink = LogFileSink(
        // A folder that can't be made: a file is in its way.
        dir: Directory(p.join((newer..createSync()).path, 'under')),
      );
      addTearDown(sink.close);
      attachLogFileSink(sink, ring: ring);
      ring
        ..add(_entry(0, 'one'))
        ..add(_entry(1, 'two', level: LogLevel.error, error: 'boom'));
      final entries = await container.read(logTailProvider.future);
      expect(
        [for (final entry in entries) entry.text],
        ['two\n  ! boom', 'one'],
      );
    });

    test('shows what this run logged above the run before, when its own file '
        "can't be written", () async {
      older.writeAsStringSync(_written([_entry(0, 'the run before')]));
      // Something else in the file's place, as on a full disk nothing gets in.
      Directory(newer.path).createSync();
      final sink = LogFileSink(dir: folder);
      addTearDown(sink.close);
      attachLogFileSink(sink, ring: ring);
      ring
        ..add(_entry(5, 'started'))
        ..add(_entry(6, 'save', level: LogLevel.error, error: 'disk full'));
      final entries = await container.read(logTailProvider.future);
      expect(
        [for (final entry in entries) entry.text],
        ['save\n  ! disk full', 'started', 'the run before'],
      );
    });

    test(
      'has nothing twice that the file has and this run remembers',
      () async {
        final sink = LogFileSink(dir: folder);
        addTearDown(sink.close);
        attachLogFileSink(sink, ring: ring);
        for (var i = 0; i < 3; i++) {
          ring.add(
            LogEntry(
              time: _start.add(Duration(microseconds: i)),
              level: LogLevel.info,
              message: 'entry $i',
            ),
          );
        }
        await pumpEventQueue();
        final entries = await container.read(logTailProvider.future);
        expect(
          [for (final entry in entries) entry.text],
          ['entry 2', 'entry 1', 'entry 0'],
        );
      },
    );
  });
}
