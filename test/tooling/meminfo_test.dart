import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/perf/meminfo.dart' show runMeminfo;
import '../../tool/perf/src/meminfo.dart';

String _fixture(String n) =>
    File('test/tooling/fixtures/$n').readAsStringSync();

void main() {
  test('Android 10+ summaries read TOTAL PSS', () {
    final s = parseMeminfo(_fixture('meminfo_api34.txt'));
    expect((s.totalPssKb, s.javaHeapKb, s.graphicsKb), (34805, 6804, 4116));
  });
  test('Android 9 summaries read TOTAL', () {
    final s = parseMeminfo(_fixture('meminfo_api28.txt'));
    expect((s.totalPssKb, s.nativeHeapKb, s.graphicsKb), (98765, 23456, 45678));
  });
  test(
    'no App Summary means the process is not running',
    () => expect(
      () => parseMeminfo('No process found for: dev.akash.skystream.preview'),
      throwsFormatException,
    ),
  );
  test(
    "kills name the tour's pid, and a force-stop is not one",
    () => expect(
      killLinesFor(
        _fixture('lmk_logcat.txt'),
        pid: 12345,
        package: 'dev.akash.skystream.preview',
      ),
      hasLength(2),
    ),
  );
  test(
    'low-memory events are counted apart from kills',
    () => expect(lowMemoryEvents(_fixture('lmk_logcat.txt')), 1),
  );

  group('parseMeminfo', () {
    test('every App Summary row is read, on Android 10+ and on Android 9', () {
      expect(parseMeminfo(_fixture('meminfo_api34.txt')).toJson(), {
        'totalPssKb': 34805,
        'javaHeapKb': 6804,
        'nativeHeapKb': 5504,
        'codeKb': 8948,
        'stackKb': 920,
        'graphicsKb': 4116,
        'privateOtherKb': 3384,
        'systemKb': 5129,
        'swapPssKb': 158,
      });
      // The table above the summary has its own Native Heap row (23400 here),
      // and Android 9 has no Rss column.
      expect(parseMeminfo(_fixture('meminfo_api28.txt')).toJson(), {
        'totalPssKb': 98765,
        'javaHeapKb': 12345,
        'nativeHeapKb': 23456,
        'codeKb': 9876,
        'stackKb': 1234,
        'graphicsKb': 45678,
        'privateOtherKb': 2345,
        'systemKb': 3831,
        'swapPssKb': 12,
      });
    });

    test("swapPssKb is the total line's TOTAL SWAP PSS, and null on a total "
        'line that has none', () {
      expect(parseMeminfo(_fixture('meminfo_api34.txt')).swapPssKb, 158);
      expect(parseMeminfo(_fixture('meminfo_api28.txt')).swapPssKb, 12);
      for (final fixture in ['meminfo_api34.txt', 'meminfo_api28.txt']) {
        final noSwap = _fixture(fixture)
            .replaceAll(RegExp(r'[ \t]*TOTAL SWAP PSS:[ \t]+\d+'), '');
        final sample = parseMeminfo(noSwap);
        expect(sample.swapPssKb, isNull, reason: fixture);
        expect(sample.toJson(), containsPair('swapPssKb', null));
        expect(sample.totalPssKb, parseMeminfo(_fixture(fixture)).totalPssKb);
      }
    });

    test('a swap total on a later line is not this summary\'s', () {
      final sample = parseMeminfo('''
 App Summary
           Java Heap:      100

           TOTAL PSS:      100            TOTAL RSS:      200

      TOTAL SWAP PSS:       99
''');
      expect((sample.totalPssKb, sample.swapPssKb), (100, null));
    });

    test('a row the summary lacks is null in the sample and its JSON', () {
      final sample = parseMeminfo('''
 App Summary
                       Pss(KB)
           Java Heap:      100
            Graphics:      200

               TOTAL:      300
''');
      expect(
        (sample.totalPssKb, sample.javaHeapKb, sample.graphicsKb),
        (300, 100, 200),
      );
      expect(sample.toJson(), {
        'totalPssKb': 300,
        'javaHeapKb': 100,
        'nativeHeapKb': null,
        'codeKb': null,
        'stackKb': null,
        'graphicsKb': 200,
        'privateOtherKb': null,
        'systemKb': null,
        'swapPssKb': null,
      });
    });

    test("a row's value is read from its own line only", () {
      final sample = parseMeminfo('''
 App Summary
               Stack:
                  920
            Graphics:     4116

           TOTAL PSS:     5000
''');
      expect((sample.stackKb, sample.graphicsKb), (null, 4116));
    });

    test("nothing after the summary's total is read", () {
      final sample = parseMeminfo('''
** MEMINFO in pid 12345 [dev.akash.skystream.preview] **
 App Summary
           Java Heap:      100

           TOTAL PSS:      100

** MEMINFO in pid 999 [dev.akash.skystream.preview] **
 App Summary
           Java Heap:       10
                Code:       20

           TOTAL PSS:       30
''');
      expect(
        (sample.totalPssKb, sample.javaHeapKb, sample.codeKb),
        (100, 100, null),
      );
    });

    test('a summary with no total is not a sample', () {
      expect(
        () => parseMeminfo(' App Summary\n           Java Heap:      100\n'),
        throwsFormatException,
      );
    });

    test('the error says what dumpsys printed instead', () {
      expect(
        () =>
            parseMeminfo('No process found for: dev.akash.skystream.preview\n'),
        throwsA(
          isFormatException.having(
            (e) => e.message,
            'message',
            contains('No process found for: dev.akash.skystream.preview'),
          ),
        ),
      );
    });
  });

  group('killLinesFor', () {
    const pkg = 'dev.akash.skystream.preview';
    List<String> kills(String log) =>
        killLinesFor(log, pid: 12345, package: pkg);

    test('each kind of kill line that names the pid counts, in log order', () {
      const lines = [
        '11-06 10:00:41.498   250   250 I lowmemorykiller: '
            "Kill '$pkg' (12345), uid 10123, oom_score_adj 0 to free 123456kB rss, "
            '0kB swap; reason: low watermark is breached',
        '11-06 10:00:41.499   250   250 I killinfo: [12345,10123,0,0,98304,4,1024]',
        '11-06 10:00:41.512  1234  1300 I am_kill : [0,12345,$pkg,945,lmk]',
        '11-06 10:00:41.520  1234  1300 I am_proc_died: [0,12345,$pkg,945,19]',
        // Android 9 logs am_proc_died with three fields.
        '11-06 10:00:41.521  1234  1300 I am_proc_died: [0,12345,$pkg]',
      ];
      expect(
        kills(
          [
            '11-06 10:00:40.000  1234  1300 I am_proc_start: '
                '[0,12345,10123,$pkg,top-activity,{$pkg/dev.akash.skystream.MainActivity}]',
            ...lines,
          ].join('\n'),
        ),
        lines,
      );
    });

    test("lmkd's Killing, its word on Android 9 and 10, names the tour's death "
        'too, and only by its pid and package', () {
      const tour =
          '11-06 10:00:41.498   219   219 I lowmemorykiller: '
          "Killing '$pkg' (12345), uid 10123, adj 0";
      expect(
        kills('''
$tour
11-06 10:00:41.499   219   219 I lowmemorykiller:    to free 123456kB because system is under critical memory pressure oom_adj 0
11-06 10:00:41.500   219   219 I lowmemorykiller: Killing 'com.other.app' (12345), uid 10200, adj 906
11-06 10:00:41.501   219   219 I lowmemorykiller: Killing '$pkg' (123456), uid 10123, adj 0
'''),
        [tour],
      );
    });

    test("another process that reuses the pid is not the tour's", () {
      expect(
        kills('''
11-06 10:00:41.498   250   250 I lowmemorykiller: Kill 'com.other.app' (12345), uid 10200, oom_score_adj 906 to free 45678kB
11-06 10:00:41.512  1234  1300 I am_kill : [0,12345,com.other.app,906,lmk]
11-06 10:00:41.520  1234  1300 I am_proc_died: [0,12345,com.other.app,906,19]
11-06 10:00:41.521  1234  1300 I am_kill : [0,12345,$pkg:remote,906,lmk]
11-06 10:00:41.522  1234  1300 I am_proc_died: [0,12345,${pkg}2,906,19]
11-06 10:00:41.523   250   250 I lowmemorykiller: Kill '${pkg}2' (12345), uid 10201, oom_score_adj 906 to free 45678kB
'''),
        isEmpty,
      );
    });

    test("a pid that only begins or ends like the tour's is another one", () {
      expect(
        kills('''
11-06 10:00:41.498   250   250 I lowmemorykiller: Kill '$pkg' (123456), uid 10123, oom_score_adj 0 to free 123456kB
11-06 10:00:41.499   250   250 I killinfo: [123456,10123,0,0,98304,4,1024]
11-06 10:00:41.500   250   250 I killinfo: [2345,10123,0,0,98304,4,1024]
11-06 10:00:41.512  1234  1300 I am_kill : [0,1234,$pkg,945,lmk]
11-06 10:00:41.520  1234  1300 I am_proc_died: [0,112345,$pkg,945,19]
'''),
        isEmpty,
      );
    });

    test('killinfo names its pid in its first field only', () {
      expect(
        kills('''
11-06 10:00:41.499   250   250 I killinfo: [999,12345,0,0,98304,4,1024]
11-06 10:00:41.500   250   250 I killinfo: [999,10123,12345,0,98304,4,1024]
'''),
        isEmpty,
      );
    });

    test('a force-stop or an install is left out, with or without Rss', () {
      // Android 13 added the process's Rss after the reason.
      expect(
        kills('''
11-06 10:00:41.611  1234  1300 I am_kill : [0,12345,$pkg,0,stop $pkg due to from pid 4321]
11-06 10:00:41.612  1234  1300 I am_kill : [0,12345,$pkg,0,stop $pkg due to installPackageLI,98304]
11-06 10:00:41.613  1234  1300 I am_kill : [0,12345,$pkg,945,lmk,98304]
'''),
        ['11-06 10:00:41.613  1234  1300 I am_kill : [0,12345,$pkg,945,lmk,98304]'],
      );
    });

    test("logcat's brief format is read too", () {
      expect(
        kills('''
I/am_kill ( 1234): [0,12345,$pkg,945,lmk]
I/am_proc_died( 1234): [0,12345,$pkg,945,19]
I/killinfo(  250): [12345,10123,0,0,98304,4,1024]
I/lowmemorykiller(  250): Kill '$pkg' (12345), uid 10123, oom_score_adj 0 to free 123456kB
I/am_kill ( 1234): [0,12345,$pkg,0,stop $pkg due to from pid 4321]
'''),
        hasLength(4),
      );
    });
  });

  group('lowMemoryEvents', () {
    test('each am_low_memory event counts once, whatever its number', () {
      expect(
        lowMemoryEvents('''
11-06 10:00:41.230  1234  1300 I am_low_memory: 7
11-06 10:00:42.230  1234  1300 I am_low_memory: 12
I/am_low_memory( 1234): 3
'''),
        3,
      );
    });

    test('a line that only mentions am_low_memory is not one', () {
      expect(
        lowMemoryEvents(
          '11-06 10:00:41.230 12345 12367 I flutter : no am_low_memory yet\n',
        ),
        0,
      );
    });
  });

  group('pressureKills', () {
    String kill(String at, String name, int pid) =>
        '11-06 $at   219   219 I lowmemorykiller: '
        "Kill '$name' ($pid), uid 10200, oom_score_adj 905 to free 9788kB rss, "
        '52612kB swap; reason: device is low on swap';
    final log = [
      '--------- beginning of main',
      kill('10:00:00.500', 'com.android.tv.settings', 1014),
      kill('10:00:01.000', 'com.google.android.tts', 2517),
      kill('10:00:03.250', 'com.google.android.youtube.tv', 2582),
      kill('10:00:05.000', 'android.process.media', 1458),
      kill('10:00:05.001', 'com.google.android.gms.unstable', 2055),
    ].join('\n');

    test('counts the kills of other processes from the first step to done, '
        'both included', () {
      expect(
        pressureKills(
          log,
          pid: 12345,
          from: '11-06 10:00:01.000',
          to: '11-06 10:00:05.000',
        ),
        3,
      );
    });

    test(
      'a kill before the first step or after done is outside the window',
      () {
        expect(
          pressureKills(
            log,
            pid: 12345,
            from: '11-06 10:00:01.001',
            to: '11-06 10:00:04.999',
          ),
          1,
        );
        expect(
          pressureKills(
            log,
            pid: 12345,
            from: '11-06 10:00:06.000',
            to: '11-06 10:00:09.000',
          ),
          0,
        );
      },
    );

    test("the tour's own kill is not pressure: killLines holds it", () {
      expect(
        pressureKills(
          '${kill('10:00:02.000', 'dev.akash.skystream.preview', 12345)}\n'
          '${kill('10:00:02.100', 'com.other.app', 24680)}\n',
          pid: 12345,
          from: '11-06 10:00:01.000',
          to: '11-06 10:00:05.000',
        ),
        1,
      );
    });

    test("Android 9 and 10's Killing counts too, and only lmkd's main-log "
        'lines count', () {
      const lines = '''
11-06 10:00:02.000   219   219 I lowmemorykiller: Killing 'com.android.calendar' (1924), uid 10029, adj 906
11-06 10:00:02.100   250   250 I killinfo: [2582,10093,905,0,9788,4,1024]
11-06 10:00:02.200  1234  1300 I am_kill : [0,2582,com.google.android.youtube.tv,905,lmk]
11-06 10:00:02.300  1234  1300 I am_proc_died: [0,2582,com.google.android.youtube.tv,905,19]
11-06 10:00:02.400 12345 12367 I flutter : a Kill 'quoted' (77) in an app's own line
''';
      expect(
        pressureKills(
          lines,
          pid: 12345,
          from: '11-06 10:00:01.000',
          to: '11-06 10:00:05.000',
        ),
        1,
      );
    });

    test('with no window, every kill of another process counts', () {
      expect(pressureKills(log, pid: 12345), 5);
    });

    test('a line with no time counts only when there is no window', () {
      const brief =
          "I/lowmemorykiller(  219): Kill 'com.other.app' (24680), uid 10200";
      expect(pressureKills(brief, pid: 12345), 1);
      expect(
        pressureKills(
          brief,
          pid: 12345,
          from: '11-06 10:00:01.000',
          to: '11-06 10:00:05.000',
        ),
        0,
      );
    });
  });

  group('meminfo.dart', () {
    Future<(int, String, String)> run(
      List<String> args, [
      String input = '',
    ]) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runMeminfo(
        args,
        input: () async => input,
        out: out,
        err: err,
      );
      return (code, '$out', '$err');
    }

    test('sample prints the sample as one line of JSON', () async {
      final (code, out, err) = await run([
        'sample',
      ], _fixture('meminfo_api28.txt'));
      expect((code, err), (0, ''));
      expect(
        out,
        '${jsonEncode(parseMeminfo(_fixture('meminfo_api28.txt')).toJson())}\n',
      );
    });

    test('sample fails, saying why, when the process is not running', () async {
      final (code, out, err) = await run([
        'sample',
      ], 'No process found for: dev.akash.skystream.preview\n');
      expect((code, out), (1, ''));
      expect(
        err,
        allOf(
          startsWith('meminfo: '),
          contains('No process found for: dev.akash.skystream.preview'),
        ),
      );
    });

    test('kills prints the kill lines as a JSON array', () async {
      final (code, out, err) = await run([
        'kills',
        'dev.akash.skystream.preview',
        '12345',
      ], _fixture('lmk_logcat.txt'));
      expect((code, err), (0, ''));
      expect(out, endsWith('\n'));
      expect(
        jsonDecode(out),
        killLinesFor(
          _fixture('lmk_logcat.txt'),
          pid: 12345,
          package: 'dev.akash.skystream.preview',
        ),
      );
      expect(jsonDecode(out), hasLength(2));
    });

    test("kills of another pid print that pid's lines, or none", () async {
      final (code, out, _) = await run([
        'kills',
        'dev.akash.skystream.preview',
        '999',
      ], _fixture('lmk_logcat.txt'));
      expect(code, 0);
      expect(jsonDecode(out), [contains('am_proc_died: [0,999,')]);
      final (noneCode, none, _) = await run([
        'kills',
        'dev.akash.skystream.preview',
        '4242',
      ], _fixture('lmk_logcat.txt'));
      expect((noneCode, none), (0, '[]\n'));
    });

    test('lowmem prints the count', () async {
      final (code, out, err) = await run([
        'lowmem',
      ], _fixture('lmk_logcat.txt'));
      expect((code, out, err), (0, '1\n', ''));
    });

    test("pressure prints the count of other processes' kills in the window, "
        'or in the whole log without one', () async {
      // The fixture's main log kills the tour's pid at 10:00:41.498 and
      // com.other.app at 10:00:41.602.
      final (code, out, err) = await run([
        'pressure',
        '12345',
        '11-06 10:00:41.000',
        '11-06 10:00:42.000',
      ], _fixture('lmk_logcat.txt'));
      expect((code, out, err), (0, '1\n', ''));
      final (beforeCode, before, _) = await run([
        'pressure',
        '12345',
        '11-06 10:00:00.000',
        '11-06 10:00:41.600',
      ], _fixture('lmk_logcat.txt'));
      expect((beforeCode, before), (0, '0\n'));
      final (allCode, all, _) = await run([
        'pressure',
        '12345',
      ], _fixture('lmk_logcat.txt'));
      expect((allCode, all), (0, '1\n'));
    });

    test(
      'an unusable command line is a usage error, before stdin is read',
      () async {
        for (final args in [
          <String>[],
          ['lowmem', 'extra'],
          ['kills'],
          ['kills', 'dev.akash.skystream.preview'],
          ['kills', 'dev.akash.skystream.preview', '12345', 'extra'],
          ['kills', '', '12345'],
          ['kills', 'dev.akash.skystream.preview', 'pid'],
          ['kills', 'dev.akash.skystream.preview', '0'],
          ['kills', 'dev.akash.skystream.preview', '-5'],
          ['samples'],
          ['pressure'],
          ['pressure', 'pid'],
          ['pressure', '12345', '11-06 10:00:01.000'],
          ['pressure', '12345', '10:00:01', '11-06 10:00:05.000'],
          ['pressure', '12345', '11-06 10:00:01.000', '11-06 10:00:05'],
          ['pressure', '12345', 'a', 'b', 'c'],
        ]) {
          final out = StringBuffer();
          final err = StringBuffer();
          final code = await runMeminfo(
            args,
            input: () => throw StateError('stdin was read'),
            out: out,
            err: err,
          );
          expect((code, '$out'), (2, ''), reason: '$args');
          expect(
            '$err',
            contains('Usage: dart run tool/perf/meminfo.dart'),
            reason: '$args',
          );
        }
      },
    );

    group('sample with files', () {
      late Directory dir;
      setUp(() {
        dir = Directory.systemTemp.createTempSync('meminfo_cli_');
        addTearDown(() => dir.deleteSync(recursive: true));
      });
      String file(String name, String text) =>
          (File('${dir.path}/$name')..writeAsStringSync(text)).path;
      Future<(int, String, String)> sample(List<String> files) async {
        final out = StringBuffer();
        final err = StringBuffer();
        final code = await runMeminfo(
          ['sample', ...files],
          input: () => throw StateError('stdin was read'),
          out: out,
          err: err,
        );
        return (code, '$out', '$err');
      }

      String json(String fixture) =>
          jsonEncode(parseMeminfo(_fixture(fixture)).toJson());

      test('prints one line per file, in order, and null for a file with no '
          'App Summary, which it names on stderr', () async {
        final none = file(
          'b.txt',
          'No process found for: dev.akash.skystream.preview\n',
        );
        final (code, out, err) = await sample([
          file('a.txt', _fixture('meminfo_api34.txt')),
          none,
          file('c.txt', _fixture('meminfo_api28.txt')),
        ]);
        expect(code, 1);
        expect(
          out,
          '${json('meminfo_api34.txt')}\nnull\n'
          '${json('meminfo_api28.txt')}\n',
        );
        expect(
          err,
          '$none: No App Summary in the dumpsys meminfo output, so the '
          'process is not running: No process found for: '
          'dev.akash.skystream.preview\n',
        );
      });

      test('exits 0 when every file has a summary, and takes bytes that are '
          'not UTF-8', () async {
        final odd = '${dir.path}/b.txt';
        File(odd)
          ..writeAsBytesSync([0xff, 0xfe, 10])
          ..writeAsStringSync(
            _fixture('meminfo_api34.txt'),
            mode: FileMode.append,
          );
        final (code, out, err) = await sample([
          file('a.txt', _fixture('meminfo_api28.txt')),
          odd,
        ]);
        expect((code, err), (0, ''));
        expect(
          out,
          '${json('meminfo_api28.txt')}\n${json('meminfo_api34.txt')}\n',
        );
      });

      test('a file it cannot read is exit 2, and nothing is printed', () async {
        final missing = '${dir.path}/missing.txt';
        final (code, out, err) = await sample([
          file('a.txt', _fixture('meminfo_api34.txt')),
          missing,
        ]);
        expect((code, out), (2, ''));
        expect(err, startsWith('meminfo: cannot read $missing'));
      });
    });

    test('--help prints the usage', () async {
      final (code, out, err) = await run(['--help']);
      expect((code, err), (0, ''));
      expect(out, contains('Usage: dart run tool/perf/meminfo.dart'));
    });
  });
}
