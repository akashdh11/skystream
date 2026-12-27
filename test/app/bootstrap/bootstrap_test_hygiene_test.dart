// The test hygiene of start-up (task 1G-13, fix round 1): what
// BootstrapHygiene puts back for the tests of start-up and bootstrap, and
// settleRealIo.
import 'dart:async' show unawaited;
import 'dart:io' show Directory;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show FlutterError, debugPrint;
import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:flutter/widgets.dart' show ErrorWidget, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show LogEntry, LogFileSink, LogLevel, TmdbConfig;
import 'package:skystream/core/logger/app_logger.dart'
    show appLogRing, attachLogFileSink, flushAppLog;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;
import 'package:skystream/features/player/domain/qoe_log.dart' show QoeLog;

import '../support/bootstrap_test_hygiene.dart';

void main() {
  testWidgets(
    'restore puts back the hooks, the image cache limits and the process switches that start-up changes',
    (tester) async {
      final images = PaintingBinding.instance.imageCache;
      final before = (
        onError: FlutterError.onError,
        platformOnError: PlatformDispatcher.instance.onError,
        builder: ErrorWidget.builder,
        print: debugPrint,
        entries: images.maximumSize,
        bytes: images.maximumSizeBytes,
      );
      final hygiene = BootstrapHygiene.capture();
      FlutterError.onError = (_) {};
      PlatformDispatcher.instance.onError = (_, _) => true;
      ErrorWidget.builder = (_) => const SizedBox();
      debugPrint = (String? message, {int? wrapWidth}) {};
      fullScreenModeActive.value = true;
      images
        ..maximumSize = 7
        ..maximumSizeBytes = 7 << 20;
      TmdbConfig.configure(highRes: true);
      TmdbConfig.setUserApiKey('k');
      TmdbConfig.setNuvioApiKey('n');
      QoeLog.writeToAppLog = true;
      appLogRing.add(
        LogEntry(time: DateTime.utc(2026), level: LogLevel.info, message: 'x'),
      );
      await hygiene.restore(tester);
      expect(identical(FlutterError.onError, before.onError), isTrue);
      expect(
        identical(PlatformDispatcher.instance.onError, before.platformOnError),
        isTrue,
      );
      expect(identical(ErrorWidget.builder, before.builder), isTrue);
      expect(identical(debugPrint, before.print), isTrue);
      expect(
        [
          fullScreenModeActive.value,
          images.maximumSize,
          images.maximumSizeBytes,
        ],
        [false, before.entries, before.bytes],
      );
      expect(
        [
          TmdbConfig.usingUserApiKey,
          TmdbConfig.posterSizeUrl.endsWith('/w500'),
          QoeLog.writeToAppLog,
          appLogRing.length,
        ],
        [false, true, false, 0],
      );
    },
  );

  testWidgets(
    'restore with a sink lets a flush that fake time started finish, closes the sink, and keeps flushAppLog from reaching it',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final sink = (await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('hygiene_test_');
        final made = LogFileSink(dir: dir);
        attachLogFileSink(made);
        return made;
      }))!;
      appLogRing.add(
        LogEntry(
          time: DateTime.utc(2026),
          level: LogLevel.info,
          message: 'kept',
        ),
      );
      unawaited(flushAppLog()); // started in fake time, and not waited for
      await hygiene.restore(tester, sink: sink);
      expect(sink.currentFile.readAsStringSync(), contains('kept'));
      // The closed sink is detached: this completes with no real-time turn.
      var flushed = false;
      unawaited(flushAppLog().then((_) => flushed = true));
      await tester.pump();
      expect(flushed, isTrue);
      await tester.runAsync(
        () => sink.currentFile.parent.delete(recursive: true),
      );
    },
  );

  testWidgets(
    'restore writes what an error asked a flush for in fake time, and leaves no timer pending',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      // As a start that runs again after Retry does: its sink is made and
      // attached in fake time, and the ring's error reaches it there.
      final dir = Directory.systemTemp.createTempSync('hygiene_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final sink = LogFileSink(dir: dir);
      attachLogFileSink(sink);
      appLogRing.add(
        LogEntry(
          time: DateTime.utc(2026),
          level: LogLevel.error,
          message: 'an error before the sink',
        ),
      );
      await hygiene.restore(tester, sink: sink);
      expect(
        sink.currentFile.readAsStringSync(),
        contains('an error before the sink'),
      );
      // flutter_test fails the test here if the error's flush is still
      // pending: the sink's close takes it down.
    },
  );

  testWidgets('settleRealIo asks first, and fails when its time is up', (
    tester,
  ) async {
    var asked = 0;
    await settleRealIo(tester, () {
      asked++;
      return true;
    });
    expect(asked, 1, reason: 'a condition that holds costs no round');
    asked = 0;
    await expectLater(
      settleRealIo(tester, () {
        asked++;
        return false;
      }, atMost: const Duration(milliseconds: 30)),
      throwsA(isA<TestFailure>()),
    );
    expect(asked, greaterThan(1));
  });
}
