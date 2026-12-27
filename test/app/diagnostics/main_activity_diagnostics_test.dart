// The Android half of the exit-reason channel, where no widget test can reach
// it.
//
// These are source guards, as test/core/android_platform_config_test.dart's are,
// and they are honest about it: they pin the text of MainActivity, not the
// behaviour of a device. A text match is not proof that Kotlin compiled; the
// preview build is.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _mainActivity =
    'android/app/src/main/kotlin/dev/akash/cloudstream/MainActivity.kt';

void main() {
  test('MainActivity answers exitReasons off the main thread, from Android 11, for its own process', () {
    final src = File(_mainActivity).readAsStringSync();
    expect(src, contains('"skystream/diagnostics"'));
    expect(
      src,
      contains('getHistoricalProcessExitReasons(packageName, 0, max)'),
    );
    expect(src, contains('Build.VERSION.SDK_INT < Build.VERSION_CODES.R'));
    expect(src, contains('processName == packageName'));
    expect(
      src,
      matches(
        RegExp(r'Thread \{\s*val reasons = try \{\s*readExitReasons\(max\)'),
      ),
    );
    expect(src, contains('TRACE_HEAD_BYTES = 8192'));
    expect(src, isNot(contains('readNBytes')));
    expect(src, contains('val read = stream.read(buf, n, buf.size - n)'));
  });

  test('below Android 11 it answers how often the device was started and when '
      'the app was installed last, each or null', () {
    final src = File(_mainActivity).readAsStringSync();
    expect(
      src,
      matches(
        RegExp(
          r'"runSession" -> result\.success\(\s*'
          r'if \(Build\.VERSION\.SDK_INT >= Build\.VERSION_CODES\.R\) null '
          r'else runSession\(\)',
        ),
      ),
    );
    expect(
      src,
      matches(
        RegExp(
          r'Settings\.Global\.BOOT_COUNT\s*\)\s*\} catch \(e: Exception\)',
        ),
      ),
    );
    expect(
      src,
      matches(
        RegExp(
          r'getPackageInfo\(packageName, 0\)\.lastUpdateTime\s*'
          r'\} catch \(e: Exception\)',
        ),
      ),
    );
  });

  // Beyond the one above. Each test pins a clause it leaves unchecked.
  test('the answer goes back to Dart on the main thread', () {
    // A MethodChannel result is a UI-thread call: answering from the worker
    // thread throws, and the reasons are lost.
    final src = File(_mainActivity).readAsStringSync();
    expect(src, contains('runOnUiThread { result.success(reasons) }'));
  });
  test('only an ANR has a trace, read through a stream that is closed', () {
    final src = File(_mainActivity).readAsStringSync();
    expect(src, contains('ApplicationExitInfo.REASON_ANR'));
    expect(src, contains('info.traceInputStream?.use'));
    expect(src, contains('Charsets.UTF_8'));
    // A trace that cannot be read is none, and costs the other reasons nothing.
    expect(src, contains('catch (e: IOException)'));
  });
  // Plan 3E (Ruling 3E-22): the process's age, for Home's cached line, from
  // the same channel's handler, and from no other.
  test("the diagnostics channel answers processAgeMs with the time since "
      'Android started the process, and every other method stays its own', () {
    final src = File(_mainActivity).readAsStringSync();
    final start = src.indexOf(
      'MethodChannel(messenger, DIAGNOSTICS_CHANNEL).setMethodCallHandler',
    );
    expect(start, isNot(-1));
    final end = src.indexOf('MethodChannel(messenger,', start + 1);
    final handler = src.substring(start, end);
    expect(handler, contains('"processAgeMs" ->'));
    expect(
      handler,
      matches(
        RegExp(
          r'SystemClock\.elapsedRealtime\(\)\s*-\s*'
          r'android\.os\.Process\.getStartElapsedRealtime\(\)',
        ),
      ),
      reason: 'the time since the fork, by the clock Android records it on',
    );
    expect(handler, contains('"exitReasons" ->'));
    expect(handler, contains('else -> result.notImplemented()'));
    expect(
      'processAgeMs'.allMatches(src),
      hasLength(1),
      reason: "no other handler answers it",
    );
  });
  test('both readers of the system record are marked for Android 11', () {
    final src = File(_mainActivity).readAsStringSync();
    for (final name in ['readExitReasons', 'traceHead']) {
      final marked = RegExp(
        r'@RequiresApi\(Build\.VERSION_CODES\.R\)\s+private fun '
        '$name',
      );
      expect(marked.hasMatch(src), isTrue, reason: name);
    }
  });
}
