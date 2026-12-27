import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/app/diagnostics/exit_reason_reader.dart';
import 'package:skystream/app/diagnostics/run_session.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// A marker that was left armed but cannot say when. The real one never is: its
/// time is null exactly when it was not left armed.
class _ArmedWithoutTime extends UncleanExitMarker {
  _ArmedWithoutTime(super.dir);

  @override
  Future<bool> wasLeftArmed() async => true;

  @override
  Future<DateTime?> leftArmedAt() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mock =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final day = DateTime.utc(2026, 10, 20);
  int ms(int s) => day.add(Duration(seconds: s)).millisecondsSinceEpoch;

  late Directory dir;

  /// What the mocked channel answers, and the calls it got.
  Object? answer;
  final calls = <MethodCall>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('exit_reason_reader_');
    answer = null;
    calls.clear();
    mock.setMockMethodCallHandler(diagnosticsChannel, (call) async {
      calls.add(call);
      return answer;
    });
  });
  tearDown(() {
    mock.setMockMethodCallHandler(diagnosticsChannel, null);
    dir.deleteSync(recursive: true);
  });

  ExitReasonReader reader({bool android = true, UncleanExitMarker? marker}) =>
      ExitReasonReader(
        dir: dir,
        marker: marker ?? UncleanExitMarker(dir),
        android: android,
      );

  File checkFile() => File(p.join(dir.path, 'last_exit_check'));

  test(
    'Android reasons map to kinds, newest first, only after the given time',
    () async {
      answer = [
        {
          'reason': 3,
          'importance': 100,
          'timestamp': ms(5),
          'pssKb': 180000,
          'rssKb': 210000,
          'description': 'lmkd',
        },
        {
          'reason': 6,
          'importance': 100,
          'timestamp': ms(4),
          'trace': '"main" prio=5 tid=1 Blocked',
        },
        {'reason': 5, 'importance': 100, 'timestamp': ms(3)},
        {'reason': 4, 'importance': 125, 'timestamp': ms(2)},
        {'reason': 10, 'importance': 100, 'timestamp': ms(1)},
        {'reason': 4, 'importance': 100, 'timestamp': ms(0)},
      ];
      final reasons = await reader().since(day);
      expect(reasons.map((r) => r.kind), [
        ExitReasonKind.lowMemory,
        ExitReasonKind.anr,
        ExitReasonKind.nativeCrash,
        ExitReasonKind.crash,
        ExitReasonKind.other,
      ]);
      expect(
        [reasons.first.pssKb, reasons[1].trace],
        [180000, startsWith('"main"')],
      );
    },
  );
  test('a low-memory kill of a backgrounded process is not abnormal', () async {
    answer = [
      {'reason': 3, 'importance': 400, 'timestamp': ms(5)},
    ];
    final r = (await reader().since(day)).single;
    expect([r.foreground, r.isAbnormal], [false, false]);
  });
  test(
    'below Android 11 the channel answers null and the marker decides',
    () async {
      answer = null;
      final lastRun = UncleanExitMarker(dir);
      await lastRun.arm();
      lastRun.file.setLastModifiedSync(DateTime.utc(2026, 10, 19, 22));
      final r = (await reader().since(day)).single;
      expect(
        [r.kind, r.time],
        [ExitReasonKind.unclean, DateTime.utc(2026, 10, 19, 22)],
      );
    },
  );
  test(
    'what the power, a shutdown or a logout ended is no unclean end, and the '
    'log says once that there was one',
    () async {
      UncleanExitMarker marker(String boot) =>
          UncleanExitMarker(dir, session: () async => RunSession(boot: boot));
      await marker('a').arm();
      final next = reader(marker: marker('b'));
      expect(await next.since(day), isEmpty);
      expect(await next.since(day), isEmpty);
      expect([
        for (final line in talker.history)
          if ('${line.message}'.startsWith('The last run never said')) line,
      ], hasLength(1));
      await marker('a').arm();
      expect(
        (await reader(marker: marker('a')).since(day)).single.kind,
        ExitReasonKind.unclean,
      );
    },
  );
  test('a channel that fails falls back to the marker', () async {
    mock.setMockMethodCallHandler(
      diagnosticsChannel,
      (call) async => throw PlatformException(code: 'ERR'),
    );
    await UncleanExitMarker(dir).arm();
    expect((await reader().since(day)).single.kind, ExitReasonKind.unclean);
  });
  test('other platforms use the marker and never ask the channel', () async {
    var asked = false;
    mock.setMockMethodCallHandler(
      diagnosticsChannel,
      (call) async => asked = true,
    );
    expect(await reader(android: false).since(day), isEmpty);
    expect(asked, isFalse);
  });
  test(
    'with no saved check nothing is reported, and what was seen is saved',
    () async {
      answer = [
        {'reason': 4, 'importance': 100, 'timestamp': ms(5)},
      ];
      final r = reader();
      expect(await r.sinceLastCheck(), isEmpty);
      answer = [
        {
          'reason': 4,
          'importance': 100,
          'timestamp': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 1))
              .millisecondsSinceEpoch,
        },
      ];
      expect((await r.sinceLastCheck()).single.kind, ExitReasonKind.crash);
    },
  );
  test('an exit is reported once, whatever the clocks say', () async {
    final a = {'reason': 4, 'importance': 100, 'timestamp': ms(5)};
    final older = {'reason': 6, 'importance': 100, 'timestamp': ms(1)};
    answer = [a];
    expect(await reader().sinceLastCheck(), isEmpty);
    answer = [a, older];
    expect((await reader().sinceLastCheck()).single.kind, ExitReasonKind.anr);
    expect(await reader().sinceLastCheck(), isEmpty);
  });
  test('a failed Android answer does not forget what was seen', () async {
    answer = [
      {'reason': 4, 'importance': 100, 'timestamp': ms(5)},
    ];
    expect(await reader().sinceLastCheck(), isEmpty);
    mock.setMockMethodCallHandler(
      diagnosticsChannel,
      (call) async => throw PlatformException(code: 'ERR'),
    );
    expect(await reader().sinceLastCheck(), isEmpty);
    mock.setMockMethodCallHandler(diagnosticsChannel, (call) async => answer);
    expect(await reader().sinceLastCheck(), isEmpty);
  });
  test('a marker that could not be cleared is reported once', () async {
    expect(await reader(android: false).sinceLastCheck(), isEmpty);
    final lastRun = UncleanExitMarker(dir);
    await lastRun.arm();
    lastRun.file.setLastModifiedSync(DateTime.utc(2026, 10, 19, 22));
    expect(
      (await reader(android: false).sinceLastCheck()).single.kind,
      ExitReasonKind.unclean,
    );
    expect(await reader(android: false).sinceLastCheck(), isEmpty);
  });

  // Beyond the nine above. Each test pins a clause they leave unchecked.
  group('exitReasonFromChannel', () {
    test('carries every field of an entry', () {
      final reason = exitReasonFromChannel({
        'reason': 3,
        'status': 9,
        'importance': 230,
        'timestamp': ms(5),
        'pssKb': 180000,
        'rssKb': 210000,
        'description': 'lmkd',
        'trace': 'head',
      });
      expect(reason.kind, ExitReasonKind.lowMemory);
      expect(reason.time, DateTime.utc(2026, 10, 20, 0, 0, 5));
      expect(reason.foreground, isTrue);
      expect(
        [reason.pssKb, reason.rssKb, reason.description, reason.trace],
        [180000, 210000, 'lmkd', 'head'],
      );
    });
    test('the time is a UTC instant', () {
      final reason = exitReasonFromChannel({
        'reason': 4,
        'timestamp': ms(5) + 7,
      });
      expect(reason.time.isUtc, isTrue);
      expect(reason.time.millisecondsSinceEpoch, ms(5) + 7);
    });
    test('only the four codes of the table are kinds of their own', () {
      ExitReasonKind kindOf(int code) =>
          exitReasonFromChannel({'reason': code, 'timestamp': ms(0)}).kind;
      expect(
        {
          for (final code in [3, 6, 5, 4]) code: kindOf(code),
        },
        {
          3: ExitReasonKind.lowMemory,
          6: ExitReasonKind.anr,
          5: ExitReasonKind.nativeCrash,
          4: ExitReasonKind.crash,
        },
      );
      // Unknown, exited by itself, signaled and the rest, and codes newer than
      // the table.
      for (final code in [0, 1, 2, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 99]) {
        expect(kindOf(code), ExitReasonKind.other, reason: 'code $code');
      }
    });
    test('a process is in the foreground at importance 230 or lower', () {
      bool foreground(Object? importance) => exitReasonFromChannel({
        'reason': 3,
        'timestamp': ms(0),
        'importance': importance,
      }).foreground;
      expect([100, 125, 200, 230].map(foreground), everyElement(isTrue));
      expect([231, 300, 400, 1000].map(foreground), everyElement(isFalse));
    });
    test('a download that runs on after the app was left is not on screen', () {
      bool onScreen(int importance) => exitReasonFromChannel({
        'reason': 4,
        'timestamp': ms(5),
        'importance': importance,
      }).onScreen;
      expect([onScreen(100), onScreen(125)], [true, false]);
    });
    test('no importance, or one that is no number, counts as background', () {
      expect(
        exitReasonFromChannel({'reason': 3, 'timestamp': ms(0)}).foreground,
        isFalse,
      );
      for (final importance in <Object?>[null, '100', 100.0]) {
        final reason = exitReasonFromChannel({
          'reason': 3,
          'timestamp': ms(0),
          'importance': importance,
        });
        expect(reason.foreground, isFalse, reason: '$importance');
        expect(reason.onScreen, isFalse, reason: '$importance');
        expect(reason.isAbnormal, isFalse, reason: '$importance');
      }
    });
    test('the sizes, the description and the trace are optional', () {
      final reason = exitReasonFromChannel({'reason': 4, 'timestamp': ms(0)});
      expect([
        reason.pssKb,
        reason.rssKb,
        reason.description,
        reason.trace,
      ], everyElement(isNull));
    });
    test('an optional field of the wrong type is left out', () {
      final reason = exitReasonFromChannel({
        'reason': 4,
        'timestamp': ms(0),
        'pssKb': '180000',
        'rssKb': 1.5,
        'description': 7,
        'trace': <Object?>[],
      });
      expect([
        reason.pssKb,
        reason.rssKb,
        reason.description,
        reason.trace,
      ], everyElement(isNull));
    });
    test('a reason or a timestamp that is no int is a FormatException', () {
      for (final raw in <Map<Object?, Object?>>[
        {'timestamp': ms(0)},
        {'reason': 4},
        {'reason': '4', 'timestamp': ms(0)},
        {'reason': 4.0, 'timestamp': ms(0)},
        {'reason': 4, 'timestamp': '${ms(0)}'},
        {'reason': 4, 'timestamp': null},
      ]) {
        expect(
          () => exitReasonFromChannel(raw),
          throwsFormatException,
          reason: '$raw',
        );
      }
    });
  });

  group('since', () {
    test('asks the channel for the ten latest reasons', () async {
      await reader().since(day);
      expect(calls, hasLength(1));
      expect(calls.single.method, 'exitReasons');
      expect(calls.single.arguments, {'max': 10});
    });
    test('only the reasons after the given time are kept', () async {
      answer = [
        {'reason': 4, 'importance': 100, 'timestamp': ms(3) + 1},
        {'reason': 6, 'importance': 100, 'timestamp': ms(3)},
        {'reason': 5, 'importance': 100, 'timestamp': ms(3) - 1},
      ];
      final reasons = await reader().since(day.add(const Duration(seconds: 3)));
      expect(reasons.map((r) => r.kind), [ExitReasonKind.crash]);
    });
    test(
      'the reasons come newest first, in whatever order they are listed',
      () async {
        answer = [
          {'reason': 4, 'importance': 100, 'timestamp': ms(1)},
          {'reason': 5, 'importance': 100, 'timestamp': ms(3)},
          {'reason': 6, 'importance': 100, 'timestamp': ms(2)},
        ];
        final reasons = await reader().since(day);
        expect(reasons.map((r) => r.kind), [
          ExitReasonKind.nativeCrash,
          ExitReasonKind.anr,
          ExitReasonKind.crash,
        ]);
      },
    );
    test('an empty answer is an answer: the marker is not asked', () async {
      await UncleanExitMarker(dir).arm();
      answer = <Object?>[];
      expect(await reader().since(day), isEmpty);
    });
    test(
      'reasons that all came before the given time are no reasons',
      () async {
        await UncleanExitMarker(dir).arm();
        answer = [
          {'reason': 4, 'importance': 100, 'timestamp': ms(0)},
          {'reason': 4, 'importance': 100, 'timestamp': ms(0) - 1},
        ];
        expect(await reader().since(day), isEmpty);
      },
    );
    test('a plugin that is not there falls back to the marker', () async {
      mock.setMockMethodCallHandler(
        diagnosticsChannel,
        (call) async => throw MissingPluginException(),
      );
      await UncleanExitMarker(dir).arm();
      expect((await reader().since(day)).single.kind, ExitReasonKind.unclean);
    });
    test('an answer of the wrong shape falls back to the marker', () async {
      await UncleanExitMarker(dir).arm();
      final wrong = <Object>[
        true,
        7,
        'reasons',
        {'reason': 3, 'timestamp': ms(1)},
      ];
      for (final shape in wrong) {
        answer = shape;
        final reasons = await reader().since(day);
        expect(reasons.map((r) => r.kind), [
          ExitReasonKind.unclean,
        ], reason: '$shape');
      }
    });
    test(
      'an entry that cannot be read is skipped, and the rest are kept',
      () async {
        answer = <Object?>[
          {'reason': 4, 'importance': 100, 'timestamp': ms(5)},
          {'reason': '4', 'importance': 100, 'timestamp': ms(4)},
          'not a map',
          null,
          {'reason': 4, 'importance': 100},
          // An int, but no time: it is beyond what a DateTime can hold.
          {'reason': 4, 'importance': 100, 'timestamp': 1 << 62},
          {'reason': 6, 'importance': 100, 'timestamp': ms(3)},
        ];
        final reasons = await reader().since(day);
        expect(reasons.map((r) => r.kind), [
          ExitReasonKind.crash,
          ExitReasonKind.anr,
        ]);
      },
    );
    test(
      'entries that all cannot be read are no reasons, not the marker',
      () async {
        await UncleanExitMarker(dir).arm();
        answer = <Object?>[
          'not a map',
          {'reason': 4},
        ];
        expect(await reader().since(day), isEmpty);
      },
    );
    test('the marker answers for an unclean exit in its own words', () async {
      await UncleanExitMarker(dir).arm();
      final reason = (await reader(android: false).since(day)).single;
      expect(reason.kind, ExitReasonKind.unclean);
      expect(
        reason.description,
        'The last run ended while the app was in the foreground',
      );
      expect(reason.isAbnormal, isTrue);
      expect(calls, isEmpty);
    });
    test(
      'the marker\'s time is the last run\'s, though this run armed it first',
      () async {
        final armedAt = DateTime.utc(2020, 1, 2, 3);
        final lastRun = UncleanExitMarker(dir);
        await lastRun.arm();
        lastRun.file.setLastModifiedSync(armedAt);
        // This run: start-up arms its marker, and the reader asks it later.
        final marker = UncleanExitMarker(dir);
        await marker.arm();
        expect(marker.file.lastModifiedSync().isAfter(armedAt), isTrue);
        final reasons = await ExitReasonReader(
          dir: dir,
          marker: marker,
          android: false,
        ).since(day);
        expect(reasons.single.time, armedAt);
      },
    );
    test(
      'a marker left armed with no time is taken to have ended now',
      () async {
        final now = DateTime.utc(2026, 10, 20, 9, 30);
        final reasons = await withClock(
          // Given as local time: the reason has to say UTC all the same.
          Clock.fixed(now.toLocal()),
          () => ExitReasonReader(
            dir: dir,
            marker: _ArmedWithoutTime(dir),
            android: false,
          ).since(day),
        );
        expect(reasons.single.time, now);
      },
    );
    test(
      'the platform comes from defaultTargetPlatform unless given',
      () async {
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        await ExitReasonReader(
          dir: dir,
          marker: UncleanExitMarker(dir),
        ).since(day);
        expect(calls, isEmpty);
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        await ExitReasonReader(
          dir: dir,
          marker: UncleanExitMarker(dir),
        ).since(day);
        expect(calls, hasLength(1));
      },
    );
  });

  group('sinceLastCheck', () {
    /// An entry of the system's answer: an exit with the system's code, at
    /// second [s] of the day.
    Map<String, Object> entry(int code, int s) => {
      'reason': code,
      'importance': 100,
      'timestamp': ms(s),
    };
    Map<String, Object> crash(int s) => entry(4, s);
    Map<String, Object> anr(int s) => entry(6, s);
    Map<String, Object> nativeCrash(int s) => entry(5, s);

    /// The identities in the check file.
    List<Object?> saved() =>
        jsonDecode(checkFile().readAsStringSync()) as List<Object?>;

    /// The kinds of the reasons a check of [r] reports, newest first.
    Future<List<ExitReasonKind>> kinds(ExitReasonReader r) async => [
      for (final reason in await r.sinceLastCheck()) reason.kind,
    ];

    test(
      'what the check saw is saved as a JSON list of kind@millisecond',
      () async {
        answer = [
          crash(5),
          anr(4),
          // Seen, though a backgrounded process killed for memory is no crash.
          {'reason': 3, 'importance': 400, 'timestamp': ms(3)},
          nativeCrash(2),
          entry(10, 1),
        ];
        expect(await reader().sinceLastCheck(), isEmpty);
        // The system was asked though nothing could be reported: the next check
        // has to know what was there.
        expect(calls, hasLength(1));
        expect(
          saved(),
          unorderedEquals([
            'crash@${ms(5)}',
            'anr@${ms(4)}',
            'lowMemory@${ms(3)}',
            'nativeCrash@${ms(2)}',
            'other@${ms(1)}',
          ]),
        );
      },
    );
    test(
      'the saved list is replaced by what the check saw, not merged into it',
      () async {
        answer = [crash(5), anr(4)];
        await reader().sinceLastCheck();
        // The ANR has left the system's history, and a native crash is new.
        answer = [crash(5), nativeCrash(6)];
        expect(await kinds(reader()), [ExitReasonKind.nativeCrash]);
        expect(
          saved(),
          unorderedEquals(['crash@${ms(5)}', 'nativeCrash@${ms(6)}']),
        );
      },
    );
    test('as the history moves on, each exit is reported once and none is kept after it leaves', () async {
      final a = crash(5);
      final b = anr(6);
      final c = nativeCrash(8);
      final d = crash(10);
      final e = anr(9);
      Future<List<ExitReasonKind>> check(List<Map<String, Object>> history) {
        answer = history;
        return kinds(reader());
      }

      expect(await check([a]), isEmpty); // the first check
      expect(await check([b, a]), [ExitReasonKind.anr]);
      expect(await check([b]), isEmpty); // a has left the history
      expect(saved(), ['anr@${ms(6)}']); // and is not kept
      expect(await check([c, b]), [ExitReasonKind.nativeCrash]);
      // Two new ones, newest first.
      expect(await check([d, e, c, b]), [
        ExitReasonKind.crash,
        ExitReasonKind.anr,
      ]);
      expect(await check([d, e, c, b]), isEmpty);
    });
    test(
      'an empty saved list is a saved check, and every exit is new',
      () async {
        checkFile().writeAsStringSync('[]');
        answer = [anr(4), crash(5)];
        expect(await kinds(reader()), [
          ExitReasonKind.crash,
          ExitReasonKind.anr,
        ]);
      },
    );
    test(
      'a file that is no list of strings counts as none, and is replaced',
      () async {
        const unreadable = [
          '',
          '\n',
          'not json',
          '{}',
          'null',
          '42',
          '"crash@1"', // a string, not a list
          '[1]',
          '["crash@1", 2]',
          '[["crash@1"]]',
          '2026-10-20T09:00:00.000Z', // a time, not a list
        ];
        for (final content in unreadable) {
          checkFile().writeAsStringSync(content);
          answer = [crash(5)];
          expect(await kinds(reader()), isEmpty, reason: content);
          expect(saved(), ['crash@${ms(5)}'], reason: content);
          // And what was written is a saved check: the next exit is reported.
          answer = [anr(6), crash(5)];
          expect(await kinds(reader()), [ExitReasonKind.anr], reason: content);
        }
      },
    );
    test(
      'a check file that is no text counts as none, and is replaced',
      () async {
        checkFile().writeAsBytesSync([0xff, 0xfe, 0xfd]);
        answer = [crash(5)];
        expect(await kinds(reader()), isEmpty);
        expect(saved(), ['crash@${ms(5)}']);
      },
    );
    test(
      'a check file that cannot be read or written throws nothing',
      () async {
        Directory(checkFile().path).createSync();
        answer = [crash(5)];
        expect(await reader().sinceLastCheck(), isEmpty);
      },
    );
    test('a directory that is not there throws nothing', () async {
      final missing = Directory(p.join(dir.path, 'missing'));
      final lonely = ExitReasonReader(
        dir: missing,
        marker: UncleanExitMarker(missing),
      );
      answer = [crash(5)];
      expect(await lonely.sinceLastCheck(), isEmpty);
      expect(await lonely.sinceLastCheck(), isEmpty);
    });
    test(
      'a write that fails still returns the reasons that were read',
      () async {
        checkFile().writeAsStringSync(jsonEncode(['crash@${ms(5)}']));
        // The name of the temporary file is taken by a directory, so the atomic
        // write cannot even start.
        Directory('${checkFile().path}.tmp').createSync();
        answer = [crash(5), anr(1)];
        expect(await kinds(reader()), [ExitReasonKind.anr]);
        // And the file holds what it held: it is replaced whole or not at all.
        expect(saved(), ['crash@${ms(5)}']);
      },
    );
    test('the kind and the millisecond both tell exits apart', () async {
      checkFile().writeAsStringSync(jsonEncode(['crash@${ms(5)}']));
      answer = [
        // The next millisecond, of the same kind.
        {'reason': 4, 'importance': 100, 'timestamp': ms(5) + 1},
        // The same millisecond, of another kind.
        {'reason': 6, 'importance': 100, 'timestamp': ms(5)},
        // Seen already.
        crash(5),
      ];
      expect(await kinds(reader()), [ExitReasonKind.crash, ExitReasonKind.anr]);
    });
    test(
      'an exit stamped by a wrong clock is reported once like any other',
      () async {
        checkFile().writeAsStringSync('[]');
        answer = [
          // The clock had not been set.
          {'reason': 4, 'importance': 100, 'timestamp': 0},
          // The clock ran ahead.
          {
            'reason': 6,
            'importance': 100,
            'timestamp': DateTime.utc(2100).millisecondsSinceEpoch,
          },
        ];
        expect(await kinds(reader()), [
          ExitReasonKind.anr,
          ExitReasonKind.crash,
        ]);
        expect(await kinds(reader()), isEmpty);
      },
    );
    test('the same reader checked twice reports an exit once', () async {
      final lastRun = UncleanExitMarker(dir);
      await lastRun.arm();
      lastRun.file.setLastModifiedSync(DateTime.utc(2026, 10, 19, 22));
      checkFile().writeAsStringSync('[]');
      final r = reader(android: false);
      expect(await kinds(r), [ExitReasonKind.unclean]);
      expect(await kinds(r), isEmpty);
    });
    test('below Android 11 a check falls back to the marker too', () async {
      answer = null;
      expect(await reader().sinceLastCheck(), isEmpty);
      final lastRun = UncleanExitMarker(dir);
      await lastRun.arm();
      lastRun.file.setLastModifiedSync(DateTime.utc(2026, 10, 19, 22));
      expect(await kinds(reader()), [ExitReasonKind.unclean]);
      expect(await reader().sinceLastCheck(), isEmpty);
      expect(saved(), [
        'unclean@${DateTime.utc(2026, 10, 19, 22).millisecondsSinceEpoch}',
      ]);
    });
    test('when the marker answers for a call that failed, the system\'s identities stay and the unclean one is replaced', () async {
      final armedAt = DateTime.utc(2026, 10, 19, 22);
      final lastRun = UncleanExitMarker(dir);
      await lastRun.arm();
      lastRun.file.setLastModifiedSync(armedAt);
      final unclean = 'unclean@${armedAt.millisecondsSinceEpoch}';
      final failures = <String, Future<Object?> Function(MethodCall)>{
        'a null answer': (call) async => null,
        'a missing plugin': (call) async => throw MissingPluginException(),
        'a platform exception': (call) async =>
            throw PlatformException(code: 'ERR'),
        'an answer that is no list': (call) async => 'not a list',
      };
      for (final MapEntry(key: cause, value: handler) in failures.entries) {
        // The last check saw two of the system's exits, and an unclean one of
        // an earlier run.
        checkFile().writeAsStringSync(
          jsonEncode(['crash@${ms(5)}', 'unclean@1', 'anr@${ms(4)}']),
        );
        mock.setMockMethodCallHandler(diagnosticsChannel, handler);
        expect(await kinds(reader()), [ExitReasonKind.unclean], reason: cause);
        expect(
          saved(),
          unorderedEquals(['crash@${ms(5)}', 'anr@${ms(4)}', unclean]),
          reason: cause,
        );
      }
    });
    test('a failed call with a clean marker leaves the saved identities as they were', () async {
      checkFile().writeAsStringSync(
        jsonEncode(['crash@${ms(5)}', 'anr@${ms(4)}']),
      );
      mock.setMockMethodCallHandler(
        diagnosticsChannel,
        (call) async => throw PlatformException(code: 'ERR'),
      );
      expect(await reader().sinceLastCheck(), isEmpty);
      expect(saved(), ['crash@${ms(5)}', 'anr@${ms(4)}']);
    });
    test(
      'after a failed call the next good one reports only what is new',
      () async {
        answer = [crash(5), anr(4)];
        expect(await kinds(reader()), isEmpty); // the first check
        mock.setMockMethodCallHandler(
          diagnosticsChannel,
          (call) async => throw PlatformException(code: 'ERR'),
        );
        expect(await kinds(reader()), isEmpty);
        mock.setMockMethodCallHandler(
          diagnosticsChannel,
          (call) async => answer,
        );
        answer = [nativeCrash(6), crash(5), anr(4)];
        expect(await kinds(reader()), [ExitReasonKind.nativeCrash]);
      },
    );
    test('the system\'s answer replaces the list as a whole, a stale unclean identity with it', () async {
      checkFile().writeAsStringSync(
        jsonEncode(['unclean@1', 'crash@${ms(5)}']),
      );
      answer = [crash(5), anr(6)];
      expect(await kinds(reader()), [ExitReasonKind.anr]);
      expect(saved(), unorderedEquals(['crash@${ms(5)}', 'anr@${ms(6)}']));
    });
    test('an empty answer from the system empties the list', () async {
      checkFile().writeAsStringSync(
        jsonEncode(['crash@${ms(5)}', 'unclean@1']),
      );
      answer = <Object?>[];
      expect(await reader().sinceLastCheck(), isEmpty);
      expect(saved(), isEmpty);
    });
    test('no clock is read', () async {
      checkFile().writeAsStringSync('[]');
      answer = [crash(5)];
      final lastRun = UncleanExitMarker(dir);
      await lastRun.arm();
      Never unreadable() => throw StateError('the clock was read');
      final fromSystem = await withClock(
        Clock(unreadable),
        reader().sinceLastCheck,
      );
      expect(fromSystem.single.kind, ExitReasonKind.crash);
      checkFile().writeAsStringSync('[]');
      final fromMarker = await withClock(
        Clock(unreadable),
        reader(android: false).sinceLastCheck,
      );
      expect(fromMarker.single.kind, ExitReasonKind.unclean);
    });
  });
}
