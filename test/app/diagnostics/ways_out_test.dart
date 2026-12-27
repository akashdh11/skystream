/// Nothing that signs somebody in, unlocks a film or names a torrent leaves the
/// app, whichever way it comes in and whichever way it goes out (plan 7B,
/// Task 7B-2).
///
/// What is taken out of a line, in all of its shapes, is packages/sky_core's
/// log_cleaning_test's. This one sends a secret of each kind in as a line of the
/// log, an error, a stack and a crash with its context, and looks for it in the
/// files as they lie on the disk, in the report and in each way that hands the
/// report on. How an earlier run ended comes in at start-up, and is
/// app_startup_test's.
///
/// The secrets are made up, and a failure names the kind and the way, never the
/// text.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show CrashKind, DeviceFacts, FileCrashStore, LogFileSink;
import 'package:skystream/app/diagnostics/error_capture.dart';
import 'package:skystream/common/diagnostics/app_report.dart'
    show kCopiedReportChars;
import 'package:skystream/common/diagnostics/log_tail.dart' show readAppLog;
import 'package:skystream/common/diagnostics/report_writer.dart'
    show ReportWriter;
import 'package:skystream/common/diagnostics/send_report.dart' show sendReport;
import 'package:skystream/core/logger/app_logger.dart'
    show appLogRing, attachLogFileSink, talker;

import '../../support/fake_report_outlets.dart';
import '../../support/stack_without_names.dart';

/// What may not leave the app, by its kind: a text that holds it, and the parts
/// of it that nobody may find.
const Map<String, (String, List<String>)> _kinds = {
  'an address with a token': (
    'GET https://a.example/list.m3u8?token=made-up-token answered 403',
    ['made-up-token'],
  ),
  'a device code': (
    '{"device_code":"made-up-device","user_code":"MADE-UPCO","interval":5}',
    ['made-up-device', 'MADE-UPCO'],
  ),
  'a mail address': (
    'no account for made-up-person@mail.example',
    ['made-up-person'],
  ),
  'a magnet': (
    'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=Film',
    ['0123456789abcdef01234567'],
  ),
  'a ClearKey pair': (
    'keys 00112233445566778899aabbccddeeff:ffeeddccbbaa99887766554433221100',
    ['00112233445566778899aabbccddeeff', 'ffeeddccbbaa99887766554433221100'],
  ),
};

/// One of each kind, in a line of its own.
final String _all = [for (final (text, _) in _kinds.values) text].join('\n');

/// The words by which each way in is known again on its way out.
const _asLine = 'came as a line';
const _asError = 'came as an error';
const _asStack = 'came as a stack';
const _asCrash = 'came as a crash';
const _asCrashStack = 'came as the stack of a crash';
const _asContext = 'came as its context';
const _asUncaught = 'came as an uncaught error';
const _fromWorker = 'came from a worker';

/// A stack that quotes [_all] in a message, as a Java trace does.
StackTrace _stack(String way) => StackTrace.fromString(
  '#0      f (package:a/b.dart:1:2)\n'
  'Caused by: a.b.E: $way\n$_all\n'
  '\tat a.b.C.d(C.kt:12)',
);

void _expectNone(String text, String way) {
  for (final MapEntry(key: kind, value: (_, parts)) in _kinds.entries) {
    for (final part in parts) {
      expect(
        text.toLowerCase().contains(part.toLowerCase()),
        isFalse,
        reason: '$kind in $way',
      );
    }
  }
}

void _expectSays(String text, List<String> words, String way) {
  for (final word in words) {
    expect(text.contains(word), isTrue, reason: '"$word" in $way');
  }
}

/// Takes the app's errors and its log in, as its start does, for one test: they
/// go into a new folder.
Future<(Directory, LogFileSink, FileCrashStore)> _capture() async {
  // In a debug build the console gets each error as it was thrown.
  final print = debugPrint;
  final present = FlutterError.presentError;
  final onError = FlutterError.onError;
  final onPlatformError = PlatformDispatcher.instance.onError;
  debugPrint = (_, {wrapWidth}) {};
  FlutterError.presentError = (_) {};
  FlutterError.onError = (_) {};
  addTearDown(() {
    debugResetErrorCapture();
    debugPrint = print;
    FlutterError.presentError = present;
    FlutterError.onError = onError;
    PlatformDispatcher.instance.onError = onPlatformError;
  });

  final dir = await Directory.systemTemp.createTemp('ways_out');
  addTearDown(() => dir.delete(recursive: true));
  final sink = LogFileSink(dir: dir);
  attachLogFileSink(sink);
  addTearDown(sink.close);
  final crashes = FileCrashStore(dir);
  installErrorCapture(ring: appLogRing, store: crashes);
  return (dir, sink, crashes);
}

ReportWriter _writer(FileCrashStore crashes, {String system = 'macOS 27'}) =>
    ReportWriter(
      version: () async => '3.0.0 +50',
      device: const DeviceFacts(
        isTv: false,
        isDesktopOs: true,
        osLowRamFlag: false,
        is32BitUserland: false,
        totalRamMb: 8000,
      ),
      crashes: crashes,
      ring: appLogRing,
      system: () async => system,
    );

void main() {
  test('no secret leaves the app, whichever way it came in', () async {
    final (dir, sink, crashes) = await _capture();

    talker
      ..info('$_asLine\n$_all')
      ..handle(StateError('$_asError\n$_all'), StackTrace.empty)
      ..warning('a warning', null, _stack(_asStack));
    FlutterError.onError!(
      FlutterErrorDetails(
        exception: StateError('$_asCrash\n$_all'),
        stack: _stack(_asCrashStack),
        context: ErrorDescription('$_asContext\n$_all'),
      ),
    );
    PlatformDispatcher.instance.onError!(
      StateError('$_asUncaught\n$_all'),
      StackTrace.empty,
    );
    reportWorkerError('js-1', '$_fromWorker\n$_all', null);

    const inLog = [
      _asLine,
      _asError,
      _asStack,
      _asCrash,
      _asCrashStack,
      _asUncaught,
      _fromWorker,
    ];
    const inCrashes = [
      _asCrash,
      _asCrashStack,
      _asContext,
      _asUncaught,
      _fromWorker,
    ];
    await sink.flushNow();
    expect(
      (await crashes.recent()).map((crash) => crash.kind),
      unorderedEquals([
        CrashKind.flutter,
        CrashKind.platform,
        CrashKind.isolate,
      ]),
    );

    // The disk, whatever lies there. Reading the log and writing a report clean
    // once more, so this comes before both.
    final files = dir.listSync(recursive: true).whereType<File>();
    final written = {
      for (final file in files) p.basename(file.path): file.readAsStringSync(),
    };
    _expectSays(written['app.log']!, inLog, 'app.log');
    _expectSays(
      written[p.basename(crashes.file.path)]!,
      inCrashes,
      "the crashes' file",
    );
    written.forEach((name, text) => _expectNone(text, name));

    // The page of the log, and the ways it has to hand the report on.
    final page = await readAppLog(appLogRing);
    final shown = [for (final entry in page) entry.line].join('\n');
    _expectSays(shown, inLog, "the log's page");
    _expectNone(shown, "the log's page");

    final writer = _writer(crashes, system: 'macOS 27, $_all');
    final outlets = FakeReportOutlets();
    for (final desktop in [true, false]) {
      await sendReport(
        writer: writer,
        outlets: outlets,
        desktop: desktop,
        title: 'Save report',
        from: null,
        log: page,
      );
    }
    final reports = {
      "a TV's saved report": await writer.write(),
      "the page's copy": await writer.write(
        log: page,
        most: kCopiedReportChars,
      ),
      for (final sent in outlets.sent) "the page's ${sent.way}": sent.text,
    };
    expect(reports, hasLength(4));
    reports.forEach((way, text) {
      _expectSays(text, [...inLog, ...inCrashes], way);
      _expectNone(text, way);
    });
  });

  test("a release's stack goes out with its build and its addresses", () async {
    final (dir, sink, crashes) = await _capture();
    final stack = stackWithoutNames([0xa4c1d8, 0xb00010]);
    PlatformDispatcher.instance.onError!(
      StateError(_asCrash),
      StackTrace.fromString(stack),
    );
    await sink.flushNow();
    await crashes.recent();
    final lines = stack.trimRight().split('\n');
    _expectSays(
      File(p.join(dir.path, 'app.log')).readAsStringSync(),
      lines,
      'app.log',
    );
    final report = await _writer(crashes).write();
    final [inCrashes, inLog] = report.split('\nLog\n');
    _expectSays(inCrashes, lines, "the report's crashes");
    _expectSays(inLog, lines, "the report's log");
  });
}
