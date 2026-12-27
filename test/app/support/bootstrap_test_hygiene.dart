// What a test of start-up puts back before its body ends (task 1G-13, 1G Ruling
// 2), and how it lets real file I/O finish under fake time. 1G-14's bootstrap
// tests use both.
import 'dart:async' show unawaited;
import 'dart:ui' show ErrorCallback, PlatformDispatcher;

import 'package:flutter/foundation.dart'
    show DebugPrintCallback, FlutterError, FlutterExceptionHandler, debugPrint;
import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:flutter/widgets.dart' show ErrorWidget, ErrorWidgetBuilder;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogFileSink, TmdbConfig;
import 'package:skystream/app/diagnostics/error_capture.dart'
    show debugResetErrorCapture;
import 'package:skystream/core/logger/app_logger.dart'
    show appLogRing, attachLogFileSink;
import 'package:skystream/core/utils/app_utils.dart' show AppUtils;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;
import 'package:skystream/features/player/domain/qoe_log.dart' show QoeLog;

import 'fake_diagnostics.dart' show QuietLogFileSink;

/// The process-wide state that start-up changes, taken when a test begins and
/// put back when it ends.
///
/// Start-up installs error capture, which is process-global and installs once,
/// hooks `FlutterError.onError` and `PlatformDispatcher.instance.onError`,
/// replaces `ErrorWidget.builder`, attaches a log sink to the ring, sizes the
/// image cache (`configureArtworkMemory`), and sets the TMDB keys, the QoE
/// switch, the player's Full screen mode flag and the restart function, and in
/// release it silences `debugPrint`. None of that is undone by the test
/// binding, so a test that runs start-up calls [restore] **at the end of its
/// body**: flutter_test checks `ErrorWidget.builder` and `debugPrint`, and the
/// timers still pending, right after the body and before the tear-downs run.
final class BootstrapHygiene {
  /// Takes `FlutterError.onError`, `PlatformDispatcher.instance.onError`,
  /// `ErrorWidget.builder`, `debugPrint`, `fullScreenModeActive` and the image
  /// cache's two limits as they are now.
  BootstrapHygiene.capture()
    : _flutterOnError = FlutterError.onError,
      _platformOnError = PlatformDispatcher.instance.onError,
      _errorWidgetBuilder = ErrorWidget.builder,
      _debugPrint = debugPrint,
      _fullScreenMode = fullScreenModeActive.value,
      _imageCacheEntries = PaintingBinding.instance.imageCache.maximumSize,
      _imageCacheBytes = PaintingBinding.instance.imageCache.maximumSizeBytes;

  final FlutterExceptionHandler? _flutterOnError;
  final ErrorCallback? _platformOnError;
  final ErrorWidgetBuilder _errorWidgetBuilder;
  final DebugPrintCallback _debugPrint;
  final bool _fullScreenMode;
  final int _imageCacheEntries;
  final int _imageCacheBytes;

  /// Puts back what [BootstrapHygiene.capture] took, the three hooks,
  /// `debugPrint`, the player's Full screen mode flag and the image cache's
  /// limits (`maximumSize` and `maximumSizeBytes`), and resets what start-up set
  /// for the process:
  ///
  /// - error capture comes down (`debugResetErrorCapture()`), so that the next
  ///   test can install it again;
  /// - [sink], when it is given, is closed in `tester.runAsync`, which cancels
  ///   its timers, the 5 s one and the zero-length one that a flush an error
  ///   asked for waits in, and writes what it holds. A flush that fake time
  ///   started is let finish first ([settleRealIo]): the close waits for it,
  ///   and in a real-time turn its continuations, which wait for a pump, would
  ///   never run. The close is bounded at 10 s of real time, so that such
  ///   a wait fails the test rather than stalls it. Then a [QuietLogFileSink]
  ///   is attached in its place, so that a later `flushAppLog()` does not reach
  ///   the closed sink: a flush that fake time starts on a sink made in real
  ///   time waits for a real-time turn, and a test that only pumps would wait
  ///   for it for ever;
  /// - `appLogRing` is emptied;
  /// - `TmdbConfig` goes back to standard sizes and no saved key, the
  ///   person's or Nuvio's, `QoeLog.writeToAppLog` to false, and AppUtils'
  ///   restart function to one that does nothing (decision 42).
  Future<void> restore(WidgetTester tester, {LogFileSink? sink}) async {
    FlutterError.onError = _flutterOnError;
    PlatformDispatcher.instance.onError = _platformOnError;
    ErrorWidget.builder = _errorWidgetBuilder;
    debugPrint = _debugPrint;
    fullScreenModeActive.value = _fullScreenMode;
    PaintingBinding.instance.imageCache
      ..maximumSize = _imageCacheEntries
      ..maximumSizeBytes = _imageCacheBytes;
    debugResetErrorCapture();
    if (sink != null) {
      var flushed = false;
      unawaited(sink.flushNow().then((_) => flushed = true));
      await settleRealIo(tester, () => flushed);
      // Bounded in real time: a close that waits for fake time can never
      // finish here, and the test then fails at once instead of stalling.
      await tester.runAsync(
        () => sink.close().timeout(const Duration(seconds: 10)),
      );
      attachLogFileSink(QuietLogFileSink());
    }
    appLogRing.clear();
    TmdbConfig.configure(highRes: false);
    TmdbConfig.setUserApiKey(null);
    TmdbConfig.setNuvioApiKey(null);
    QoeLog.writeToAppLog = false;
    AppUtils.setRestartFunction(([_]) {});
  }
}

/// Lets real file I/O that code running in fake time started finish, until
/// [done] says it has: it alternates a real-time turn,
/// `tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)))`,
/// with a `tester.pump()`, and fails after [atMost]. That is long, since a busy
/// machine can take seconds for one small write.
///
/// Both are needed. The operating system does the I/O during the real turn,
/// and each continuation of the code that waits for it runs in a pump: an
/// awaited real write in `testWidgets` never completes otherwise (pre-flight
/// probe P2b). [done] is asked first, so a condition that already holds costs
/// no round.
Future<void> settleRealIo(
  WidgetTester tester,
  bool Function() done, {
  Duration atMost = const Duration(seconds: 20),
}) async {
  final waited = Stopwatch()..start();
  while (!done()) {
    if (waited.elapsed >= atMost) fail('real I/O did not settle in $atMost');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
}
