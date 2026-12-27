import 'dart:io' show File, Platform;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/input/system_long_press.dart';

void main() {
  test(
    'reads Android\'s long-press time; null when unanswered or off Android',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('skystream/input');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'longPressTimeoutMs' ? 600 : null,
      );
      expect(
        await readSystemLongPressTimeout(isAndroid: true),
        const Duration(milliseconds: 600),
      );
      expect(await readSystemLongPressTimeout(isAndroid: false), isNull);
      messenger.setMockMethodCallHandler(channel, null);
      expect(await readSystemLongPressTimeout(isAndroid: true), isNull);
    },
  );

  // The tests below pin what the brief and the plan state in prose and the
  // test above leaves open.

  // A source guard, as test/app/diagnostics/main_activity_diagnostics_test.dart
  // has for its channel: the reader answers null when the runner does not
  // answer, so a name that drifted would show as a default time and nothing
  // else. A text match is not proof that Kotlin compiled; the preview build is.
  test('the Android runner answers this channel and method', () {
    final kotlin = File(
      'android/app/src/main/kotlin/dev/akash/cloudstream/MainActivity.kt',
    ).readAsStringSync();
    expect(kotlin, contains('private val INPUT_CHANNEL = "skystream/input"'));
    expect(kotlin, contains('MethodChannel(messenger, INPUT_CHANNEL)'));
    expect(kotlin, contains('call.method == "longPressTimeoutMs"'));
    expect(
      kotlin,
      contains('result.success(ViewConfiguration.getLongPressTimeout())'),
    );
  });

  group('with the channel mocked', () {
    const channel = MethodChannel('skystream/input');
    final calls = <String>[];

    void answer(Future<Object?> Function(MethodCall call) handler) {
      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) {
            calls.add(call.method);
            return handler(call);
          });
    }

    setUp(calls.clear);
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    test(
      'asks the channel for longPressTimeoutMs, once, and nothing else',
      () async {
        answer((_) async => 400);
        expect(
          await readSystemLongPressTimeout(isAndroid: true),
          const Duration(milliseconds: 400),
        );
        expect(calls, ['longPressTimeoutMs']);
      },
    );

    test('does not ask at all off Android', () async {
      answer((_) async => 400);
      expect(await readSystemLongPressTimeout(isAndroid: false), isNull);
      expect(calls, isEmpty);
    });

    test('is null when the channel throws', () async {
      answer((_) async => throw PlatformException(code: 'unavailable'));
      expect(await readSystemLongPressTimeout(isAndroid: true), isNull);
    });

    test('is null when the answer is not a number of milliseconds', () async {
      answer((_) async => 'long');
      expect(await readSystemLongPressTimeout(isAndroid: true), isNull);
    });

    test('is null when the channel answers nothing', () async {
      answer((_) async => null);
      expect(await readSystemLongPressTimeout(isAndroid: true), isNull);
    });

    test('answers null for a zero or negative time', () async {
      for (final milliseconds in [0, -1, -400]) {
        answer((_) async => milliseconds);
        expect(
          await readSystemLongPressTimeout(isAndroid: true),
          isNull,
          reason: '$milliseconds ms',
        );
      }
      answer((_) async => 1);
      expect(
        await readSystemLongPressTimeout(isAndroid: true),
        const Duration(milliseconds: 1),
        reason: 'but 1 ms is a time',
      );
    });

    test('goes by the platform it runs on unless told', () async {
      answer((_) async => 600);
      expect(
        await readSystemLongPressTimeout(),
        Platform.isAndroid ? const Duration(milliseconds: 600) : isNull,
      );
    });

    test('asks the channel it is given', () async {
      answer((_) async => 400);
      const other = MethodChannel('skystream/elsewhere');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(other, (_) async => 700);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(other, null),
      );
      expect(
        await readSystemLongPressTimeout(isAndroid: true, channel: other),
        const Duration(milliseconds: 700),
      );
      expect(calls, isEmpty);
    });
  });
}
