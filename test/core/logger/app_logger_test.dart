import 'dart:io';
import 'dart:isolate';

import 'package:dio/dio.dart' show DioException, RequestOptions, Response;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' as core;
import 'package:sky_test/thread_time.dart';
import 'package:skystream/core/logger/app_logger.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// The log buffer is the app's only shipped diagnostic: `talker.history`
/// cleans each entry on its way to the log ring and the log file behind it,
/// which a bug report attaches. Before this existed the logger was
/// `enabled: kDebugMode`, so a release build recorded nothing at all, and a
/// report a user sent us held no log.
///
/// Three properties have to hold in a *release* build, which is why
/// [createAppTalker] takes `releaseMode` instead of reading `kReleaseMode`
/// (a compile-time `false` anywhere a test can run):
///  * entries are still recorded,
///  * nothing reaches the console,
///  * the buffer cannot grow without bound over a long session.
void main() {
  group('release logging', () {
    test('records to the buffer but writes nothing to the console', () {
      final List<String> console = <String>[];
      final Talker logger = createAppTalker(
        releaseMode: true,
        output: console.add,
      );

      logger.info('playback started');
      logger.handle(StateError('decoder died'), StackTrace.current);

      expect(logger.history, hasLength(2));
      expect(_text(logger), contains('playback started'));
      expect(_text(logger), contains('decoder died'));
      expect(
        console,
        isEmpty,
        reason: 'release must stay silent; main() no-ops debugPrint anyway',
      );
    });

    test('debug builds still write to the console', () {
      final List<String> console = <String>[];
      final Talker logger = createAppTalker(
        releaseMode: false,
        output: console.add,
      );

      logger.info('playback started');

      expect(console, isNotEmpty);
    });

    test('the app-wide logger is enabled regardless of build mode', () {
      expect(talker.settings.enabled, isTrue);
      expect(talker.settings.useHistory, isTrue);
      expect(talker.settings.maxHistoryItems, kAppLogHistoryLimit);
    });
  });

  group('bounded buffer', () {
    test('keeps at most kAppLogHistoryLimit entries', () {
      final Talker logger = createAppTalker(
        releaseMode: true,
        output: (String _) {},
      );

      for (int i = 0; i < kAppLogHistoryLimit + 120; i++) {
        logger.info('entry $i');
      }

      expect(logger.history, hasLength(kAppLogHistoryLimit));
      // A ring buffer, so it is the newest entries that survive.
      expect(_text(logger), contains('entry ${kAppLogHistoryLimit + 119}'));
      expect(_text(logger), isNot(contains('entry 0 ')));
    });

    test('truncates a single oversized entry', () {
      final Talker logger = createAppTalker(
        releaseMode: true,
        output: (String _) {},
      );

      logger.info('x' * (kAppLogMessageLimit * 5));

      final String? stored = logger.history.single.message;
      expect(stored, isNotNull);
      expect(stored!.length, lessThan(kAppLogMessageLimit + 64));
      expect(stored, endsWith('[truncated]'));
    });
  });

  group('redaction', () {
    test('strips an api key out of a logged URL', () {
      final Talker logger = createAppTalker(
        releaseMode: true,
        output: (String _) {},
      );

      logger.debug(
        '[JS HTTP] GET https://api.themoviedb.org/3/movie/550'
        '?api_key=abc123def456secret&language=en-US',
      );

      final String text = _text(logger);
      expect(text, isNot(contains('abc123def456secret')));
      expect(text, contains('https://api.themoviedb.org/…(3)'));
      expect(text, isNot(contains('language')), reason: 'an address is cut');
    });

    test('strips bearer tokens and JWTs', () {
      final Talker logger = createAppTalker(
        releaseMode: true,
        output: (String _) {},
      );

      logger.error(
        'auth failed: Bearer abcdefgh12345678 / '
        'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.QWxhZGRpbg',
      );

      final String text = _text(logger);
      expect(text, isNot(contains('abcdefgh12345678')));
      expect(text, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
      expect(text, contains(kRedactedPlaceholder));
    });

    test(
      'strips a secret carried by the exception rather than the message',
      () {
        final Talker logger = createAppTalker(
          releaseMode: true,
          output: (String _) {},
        );

        logger.handle(
          Exception(
            '403 for https://api.opensubtitles.com/api/v1/subtitles'
            '?apikey=topsecretvalue',
          ),
          StackTrace.current,
          'subtitle search failed',
        );

        final String text = _text(logger);
        expect(text, isNot(contains('topsecretvalue')));
        expect(text, contains('403 for https://api.opensubtitles.com/…(3)'));
      },
    );

    test('the way into the log cleans more than credentials: the message, the '
        'error and the stack (plan 6F, R1)', () {
      final ring = core.LogRing();
      final Talker logger = createAppTalker(releaseMode: true, ring: ring);

      logger.handle(
        Exception('no answer from https://a.example/made-up-key/x.json'),
        StackTrace.fromString(
          'a.b.E: sid=made-up-key\n'
          '#0      f (file:///Users/somebody/a/token_service.dart:12:3)',
        ),
        'open /Users/somebody/a.db for some.body@mail.example',
      );

      final core.LogEntry entry = ring.snapshot().single;
      expect(entry.message, 'open ~/a.db for $kRedactedPlaceholder');
      expect(
        entry.error,
        'Exception: no answer from https://a.example/…(2).json',
      );
      expect(
        entry.stack,
        'a.b.E: sid=$kRedactedPlaceholder\n'
        '#0      f (file://~/a/token_service.dart:12:3)',
      );
    });

    test('a clean entry keeps its text and its kind, but not its error '
        'object (Ruling 3H-31)', () {
      final Talker logger = createAppTalker(
        releaseMode: true,
        output: (String _) {},
      );
      final StateError error = StateError('nothing secret here');

      logger.handle(error, StackTrace.current);

      // A log view files and colours an entry by its key, which the rebuild
      // keeps with its title and its level; the error object goes, its text
      // in its place.
      final TalkerData entry = logger.history.single;
      expect(entry.key, TalkerKey.error);
      expect(entry.logLevel, LogLevel.error);
      expect(entry.exception, '$error');
      expect(entry.error, isNull);
      expect(_text(logger), contains('nothing secret here'));
    });

    test('the app-wide logger redacts too', () {
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);

      talker.info(
        'sync: https://api.trakt.tv/sync?access_token=live-token-xyz',
      );

      final String text = _text(talker);
      expect(text, isNot(contains('live-token-xyz')));
      expect(text, contains('sync: https://api.trakt.tv/…(1)'));
    });
  });

  // Ruling 3H-31: talker's history keeps an entry's cleaned text, never the
  // error object it was handed, so no object holding a request's headers, a
  // bearer token among them, stays in it.
  group('error objects', () {
    test(
      'an entry carrying a DioException keeps its cleaned text, never the '
      "object: no field of talker's history reaches the request's headers",
      () {
        final Talker logger = createAppTalker(
          releaseMode: true,
          output: (String _) {},
        );
        final RequestOptions request = RequestOptions(
          baseUrl: 'https://api.trakt.tv',
          path: '/sync/playback',
          headers: <String, Object?>{
            'Authorization': 'Bearer $_plantedToken',
            'trakt-api-key': _plantedClientId,
          },
        );
        final DioException failure = DioException.badResponse(
          statusCode: 500,
          requestOptions: request,
          response: Response<Object?>(requestOptions: request, statusCode: 500),
        );

        // As v2's TraktService hands it over, and as talker's handler takes
        // it.
        logger.error('TraktService: the list failed', failure);
        logger.handle(failure, StackTrace.current, 'TraktService failed');

        expect(logger.history, hasLength(2));
        for (final (int place, TalkerData entry) in logger.history.indexed) {
          // Text alone where the object was: a string holds no object, so
          // nothing in the entry is the exception or holds it.
          expect(
            identical(entry.exception, failure) ||
                identical(entry.error, failure),
            isFalse,
            reason: 'entry $place is not the exception',
          );
          expect(
            entry.exception,
            isA<String>(),
            reason: 'entry $place keeps text alone in its exception',
          );
          expect(
            entry.error,
            isNull,
            reason: 'entry $place keeps no error object',
          );
          expect(
            entry.exception,
            core.cleanForLog('$failure'),
            reason: "entry $place keeps the exception's cleaned text",
          );
          final List<String> texts = <String>[
            entry.message ?? '',
            entry.title ?? '',
            entry.key ?? '',
            '${entry.exception}',
            '${entry.error}',
            '${entry.stackTrace}',
            entry.generateTextMessage(),
          ];
          for (final (int needle, String value) in _plantedNeedles.indexed) {
            expect(
              texts.any((String text) => text.contains(value)),
              isFalse,
              reason: 'entry $place holds needle $needle',
            );
          }
        }
      },
    );

    test(
      "an entry's key, title, level, time and stack survive the rebuild",
      () {
        final StackTrace stack = StackTrace.current;
        final AnsiPen pen = AnsiPen()..magenta();
        final List<TalkerData> entries = <TalkerData>[
          TalkerLog(
            'a request failed',
            key: 'made-up-key',
            title: 'made-up title',
            logLevel: LogLevel.warning,
            exception: StateError('nothing secret here'),
            stackTrace: stack,
            time: DateTime.utc(2026, 12, 3, 10, 30),
            pen: pen,
          ),
          TalkerError(
            ArgumentError('nothing secret here'),
            stackTrace: stack,
            title: 'made-up error title',
          )..pen = pen,
          TalkerException(
            const FormatException('nothing secret here'),
            message: 'a parse failed',
            stackTrace: stack,
            key: 'made-up-exception-key',
            logLevel: LogLevel.critical,
          )..pen = pen,
        ];

        for (final (int place, TalkerData data) in entries.indexed) {
          final TalkerData rebuilt = sanitizeLogEntry(data);
          expect(
            rebuilt,
            isNot(same(data)),
            reason: 'entry $place, carrying an object, is rebuilt',
          );
          expect(rebuilt.key, data.key, reason: 'entry $place: its key');
          expect(rebuilt.title, data.title, reason: 'entry $place: its title');
          expect(
            rebuilt.logLevel,
            data.logLevel,
            reason: 'entry $place: its level',
          );
          expect(rebuilt.time, data.time, reason: 'entry $place: its time');
          expect(
            rebuilt.stackTrace,
            same(stack),
            reason: 'entry $place: its stack',
          );
          expect(rebuilt.pen, same(pen), reason: 'entry $place: its pen');
          expect(
            rebuilt.message,
            data.message,
            reason: 'entry $place: its message',
          );
          expect(
            rebuilt.exception,
            '${data.exception ?? data.error}',
            reason: "entry $place: its object's text in the object's place",
          );
          expect(
            rebuilt.error,
            isNull,
            reason: 'entry $place: no error object',
          );
        }
      },
    );

    test(
      'an entry with no object and a clean message is returned as it is',
      () {
        final TalkerLog data = TalkerLog(
          'http 200 GET /catalog/1 in 120 ms',
          key: 'made-up-key',
          title: 'made-up title',
          logLevel: LogLevel.debug,
        );

        expect(sanitizeLogEntry(data), same(data));
      },
    );
  });

  group('redactSecrets', () {
    test('is a no-op on ordinary text', () {
      const String plain = 'Bootstrap: loaded 12 extensions in 340 ms';
      expect(redactSecrets(plain), plain);
    });

    test('stays fast on a long line with nothing to redact', () {
      // An unbounded quantifier in front of the keyword alternation backtracks
      // quadratically: measured at 8.3 s for 20,000 characters, on the UI
      // thread. The keyword at the end is what sends the line past the keyword
      // check to the patterns, which a line without one never reaches.
      final String haystack = '${'x' * 20000} token';
      late final String out;
      final Duration used = threadTime(() => out = redactSecrets(haystack));

      expect(out, haystack);
      expect(
        used.inMilliseconds,
        lessThan(1000),
        reason: 'redaction runs on the UI thread for every log entry',
      );
    });

    test('handles every credential shape in one line', () {
      final String out = redactSecrets(
        'GET /x?api_key=AAA&token=BBB "client_secret": "CCC" '
        'Authorization: Bearer DDDDDDDDDD',
      );
      for (final String secret in <String>['AAA', 'BBB', 'CCC', 'DDDDDDDDDD']) {
        expect(out, isNot(contains(secret)), reason: out);
      }
    });
  });

  group('ring and file', () {
    test('every entry reaches the ring once, already redacted', () {
      final ring = core.LogRing();
      final logger = createAppTalker(releaseMode: true, ring: ring);
      logger.info('sync https://api.trakt.tv/sync?access_token=live-token-xyz');
      logger.handle(StateError('decoder died'), StackTrace.current);
      final entries = ring.snapshot();
      expect(entries, hasLength(2));
      expect(entries.first.message, isNot(contains('live-token-xyz')));
      expect(entries.last.level, core.LogLevel.error);
      expect(entries.last.error, contains('decoder died'));
    });
    test('ordinary release entries run no redaction pattern', () {
      core.debugRedactionPasses = 0;
      final logger = createAppTalker(releaseMode: true, ring: core.LogRing());
      for (var i = 0; i < 1000; i++) {
        logger.debug('http 200 GET /catalog/$i in 120 ms');
      }
      expect(core.debugRedactionPasses, 0);
    });
    test('the app-wide logger feeds the app ring', () {
      appLogRing.clear();
      talker.info('hello ring');
      expect(appLogRing.snapshot().last.message, 'hello ring');
    });
    test('a file sink attached late gets what came before it', () async {
      final dir = await Directory.systemTemp.createTemp('app_logger');
      addTearDown(() => dir.delete(recursive: true));
      final ring = core.LogRing()
        ..add(
          core.LogEntry(
            time: DateTime.utc(2026),
            level: core.LogLevel.info,
            message: 'early',
          ),
        );
      final sink = core.LogFileSink(dir: dir);
      attachLogFileSink(sink, ring: ring);
      ring.add(
        core.LogEntry(
          time: DateTime.utc(2026),
          level: core.LogLevel.info,
          message: 'late',
        ),
      );
      await sink.flushNow();
      expect(
        sink.currentFile.readAsStringSync(),
        allOf(contains('early'), contains('late')),
      );
      await sink.close();
    });
  });

  group('ring entries', () {
    test('an entry holding a credential is cleaned once for both', () {
      core.debugRedactionPasses = 0;
      final ring = core.LogRing();
      final logger = createAppTalker(releaseMode: true, ring: ring);

      logger.info('sync refused, access_token=live-token-xyz');

      // One cleaning serves Talker's history and the ring. A second one for the
      // ring would show here as a second pass.
      expect(core.debugRedactionPasses, 1);
      expect(ring.snapshot().single.message, logger.history.single.message);
    });

    test('a credential carried by the exception never reaches the ring', () {
      final ring = core.LogRing();
      final logger = createAppTalker(releaseMode: true, ring: ring);

      logger.handle(
        Exception(
          '403 for https://api.opensubtitles.com/api/v1/subtitles'
          '?apikey=topsecretvalue',
        ),
        StackTrace.current,
        'subtitle search failed',
      );

      final entry = ring.snapshot().single;
      expect(entry.message, 'subtitle search failed');
      expect(entry.error, isNot(contains('topsecretvalue')));
      expect(entry.error, contains('https://api.opensubtitles.com/…(3)'));
      expect(entry.level, core.LogLevel.error);
      expect(entry.stack, isNotEmpty);
    });

    test('a long message is cut once, with a single mark', () {
      final ring = core.LogRing();
      final logger = createAppTalker(releaseMode: true, ring: ring);

      logger.info('x' * (kAppLogMessageLimit * 5));

      expect(
        ring.snapshot().single.message,
        '${'x' * kAppLogMessageLimit}... [truncated]',
      );
    });

    test('a ring puts nothing on the release console', () {
      final console = <String>[];
      final ring = core.LogRing();
      final logger = createAppTalker(
        releaseMode: true,
        output: console.add,
        ring: ring,
      );

      logger.info('playback started');
      logger.handle(StateError('decoder died'), StackTrace.current);

      expect(ring.snapshot(), hasLength(2));
      expect(console, isEmpty);
    });

    test('a logger built without a ring feeds none', () {
      appLogRing.clear();
      final logger = createAppTalker(releaseMode: true, output: (String _) {});

      logger.info('nobody listens');

      expect(appLogRing.snapshot(), isEmpty);
    });
  });

  group('debug console', () {
    test('prints no credential either', () {
      final console = <String>[];
      final logger = createAppTalker(releaseMode: false, output: console.add);

      logger.info('sync https://api.trakt.tv/sync?access_token=live-token-xyz');

      // Talker formats the console line off the raw entry, not the cleaned one
      // the history and the ring get.
      expect(console, isNotEmpty);
      expect(console.join('\n'), isNot(contains('live-token-xyz')));
      expect(console.join('\n'), contains(kRedactedPlaceholder));
    });
  });

  group('logEntryFromTalker', () {
    test('maps talker levels onto the ring levels', () {
      const expected = <LogLevel?, core.LogLevel>{
        LogLevel.critical: core.LogLevel.error,
        LogLevel.error: core.LogLevel.error,
        LogLevel.warning: core.LogLevel.warning,
        LogLevel.info: core.LogLevel.info,
        LogLevel.debug: core.LogLevel.debug,
        LogLevel.verbose: core.LogLevel.debug,
        null: core.LogLevel.debug,
      };
      for (final level in expected.keys) {
        expect(
          logEntryFromTalker(TalkerLog('m', logLevel: level)).level,
          expected[level],
          reason: 'talker level $level',
        );
      }
    });

    test('carries the time, message, error text and stack text', () {
      final at = DateTime.utc(2026, 10, 20, 13, 4, 5);

      final entry = logEntryFromTalker(
        TalkerLog(
          'playback stalled',
          logLevel: LogLevel.warning,
          exception: 'buffer ran dry',
          stackTrace: StackTrace.fromString('#0 a\n#1 b'),
          time: at,
        ),
      );

      expect(entry.time, at);
      expect(entry.level, core.LogLevel.warning);
      expect(entry.message, 'playback stalled');
      expect(entry.error, 'buffer ran dry');
      expect(entry.stack, '#0 a\n#1 b');
    });

    test('an entry with no message gets an empty one', () {
      // Talker's handle() leaves the message null; the ring's is not nullable.
      final entry = logEntryFromTalker(TalkerError(StateError('decoder died')));

      expect(entry.message, '');
      expect(entry.error, 'Bad state: decoder died');
      expect(entry.level, core.LogLevel.error);
      expect(entry.stack, isNull);
    });

    test('an entry with nothing thrown has no error text', () {
      final entry = logEntryFromTalker(TalkerLog('all fine'));

      expect(entry.error, isNull);
      expect(entry.stack, isNull);
    });

    test('an exception is read before an error', () {
      final entry = logEntryFromTalker(
        TalkerLog('m', exception: 'first', error: StateError('second')),
      );

      expect(entry.error, 'first');
    });
  });

  group('one copy of the redaction', () {
    test('app_logger.dart passes on the one in sky_core', () {
      // The credential tests above pass against any copy that matches. This one
      // fails if the file ever declares its own again: the same function, not
      // one that happens to behave alike.
      expect(identical(redactSecrets, core.redactSecrets), isTrue);
    });
  });

  group('log file sink attachment', () {
    test('attached again, the same sink is not written to twice', () async {
      final sink = await _tempSink();
      final ring = core.LogRing()..add(_entry('early'));

      attachLogFileSink(sink, ring: ring);
      attachLogFileSink(sink, ring: ring);
      ring.add(_entry('late'));
      await sink.flushNow();

      final text = sink.currentFile.readAsStringSync();
      expect('early'.allMatches(text), hasLength(1));
      expect('late'.allMatches(text), hasLength(1));
    });

    test('another sink replaces the one attached before', () async {
      final first = await _tempSink();
      final second = await _tempSink();
      final ring = core.LogRing()..add(_entry('early'));

      attachLogFileSink(first, ring: ring);
      ring.add(_entry('middle'));
      attachLogFileSink(second, ring: ring);
      ring.add(_entry('late'));
      await first.flushNow();
      await second.flushNow();

      // The first sink stops at the swap; the second gets the ring's past and
      // everything after.
      expect(
        first.currentFile.readAsStringSync(),
        allOf(contains('early'), contains('middle'), isNot(contains('late'))),
      );
      expect(
        second.currentFile.readAsStringSync(),
        allOf(contains('early'), contains('middle'), contains('late')),
      );
    });

    test('flushAppLog writes what the attached sink holds', () async {
      final sink = await _tempSink();
      final ring = core.LogRing();
      attachLogFileSink(sink, ring: ring);

      ring.add(_entry('waiting'));
      expect(sink.currentFile.existsSync(), isFalse, reason: 'still buffered');
      await flushAppLog();

      expect(sink.currentFile.readAsStringSync(), contains('waiting'));
    });

    test('flushAppLog with no sink attached does nothing', () async {
      // The attached sink is process-wide state and the tests above attach
      // some, so this runs where none has been: in an isolate of its own.
      await Isolate.run(flushAppLog);
    });

    test('without a ring, the sink follows the app ring and only writes', () async {
      final sink = await _tempSink();
      appLogRing.clear();
      attachLogFileSink(sink);

      appLogRing
        ..add(_entry('through the app ring'))
        ..add(_entry('and an error', core.LogLevel.error));
      await sink.flushNow();

      // The listener must write and nothing else. One that logged would add to
      // the ring it listens to, and the ring would deliver for ever, so a
      // regression here hangs this test instead of failing it.
      expect(appLogRing.length, 2);
      expect(
        sink.currentFile.readAsStringSync(),
        allOf(contains('I through the app ring'), contains('E and an error')),
      );
    });

    test('a credential never reaches the file', () async {
      final sink = await _tempSink();
      final ring = core.LogRing();
      attachLogFileSink(sink, ring: ring);
      final logger = createAppTalker(releaseMode: true, ring: ring);

      logger.info('sync https://api.trakt.tv/sync?access_token=live-token-xyz');
      logger.handle(
        Exception(
          '403 for https://api.opensubtitles.com/api/v1/subtitles'
          '?apikey=topsecretvalue',
        ),
        StackTrace.current,
      );
      await sink.flushNow();

      final text = sink.currentFile.readAsStringSync();
      expect(text, isNot(contains('live-token-xyz')));
      expect(text, isNot(contains('topsecretvalue')));
      expect(text, contains('sync https://api.trakt.tv/…(1)'));
      expect(text, contains('https://api.opensubtitles.com/…(3)'));
    });
  });
}

String _text(Talker logger) =>
    logger.history.map((TalkerData e) => e.generateTextMessage()).join('\n');

/// The bearer token and the client id planted in a request's headers: made
/// up, never a real token or id, and never printed.
const String _plantedToken = 'made-up-3h10-trakt-token-0042';
const String _plantedClientId = 'made-up-3h10-trakt-client-0042';

/// Ruling 3H-9's four needles over the planted values: the token, the client
/// id, a bearer and the list's path.
const List<String> _plantedNeedles = <String>[
  _plantedToken,
  _plantedClientId,
  'Bearer ',
  '/sync/playback',
];

/// An entry at a fixed time, an info one unless [level] says otherwise.
core.LogEntry _entry(
  String message, [
  core.LogLevel level = core.LogLevel.info,
]) => core.LogEntry(time: DateTime.utc(2026), level: level, message: message);

/// A file sink on a fresh temporary directory. The test's end closes the sink
/// and deletes the directory, in that order: an open sink would flush its last
/// lines into a directory that was gone, and make it again.
Future<core.LogFileSink> _tempSink() async {
  final dir = await Directory.systemTemp.createTemp('app_logger');
  final sink = core.LogFileSink(dir: dir);
  addTearDown(() async {
    await sink.close();
    await dir.delete(recursive: true);
  });
  return sink;
}
