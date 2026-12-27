// Plan 5D, 5D-10: a computer stays awake while it downloads.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/awake.dart';
import 'package:skystream/app/desktop/linux_awake.dart';
import 'package:skystream/app/desktop/system_awake.dart';
import 'package:skystream/app/desktop/windows_awake.dart';

/// A system that writes down what it is told.
final class _System implements SystemAwake {
  final List<String> told = [];

  /// [told], each change once.
  List<String> get changes => [
    for (final (n, order) in told.indexed)
      if (n == 0 || told[n - 1] != order) order,
  ];

  /// Answers the next orders.
  Future<void> Function()? onOrder;

  Future<void> _tell(String order) {
    told.add(order);
    return onOrder?.call() ?? Future.value();
  }

  @override
  Future<void> hold() => _tell('hold');

  @override
  Future<void> release() => _tell('release');
}

void main() {
  late _System system;
  late ValueNotifier<bool> isAtWork, isRunning;

  void inTime(void Function(FakeAsync time, AwakeForDownloads awake) body) =>
      fakeAsync((time) {
        system = _System();
        isAtWork = ValueNotifier(false);
        isRunning = ValueNotifier(false);
        final awake = AwakeForDownloads(
          system,
          isAtWork: isAtWork,
          isRunning: isRunning,
        );
        time.flushMicrotasks();
        body(time, awake);
        awake.close();
        time.flushMicrotasks();
        expect(time.pendingTimers, isEmpty);
      });

  const minute = Duration(minutes: 1);

  test('it is held while a download runs, however long, and let go with the '
      'last one', () {
    inTime((time, _) {
      expect(system.told, isEmpty);
      isAtWork.value = true;
      isRunning.value = true;
      time.elapse(minute);
      expect(system.told, ['hold']);
      // The charger can be pulled out meanwhile.
      time.elapse(minute * 5);
      expect(system.told, ['hold', 'hold', 'hold', 'hold']);
      time.elapse(minute * 600);
      expect(system.changes, ['hold']);
      system.told.clear();
      isRunning.value = false;
      isAtWork.value = false;
      time.flushMicrotasks();
      expect(system.told, ['release']);
      time.elapse(minute * 60);
      expect(system.told, ['release']);
    });
  });

  test('from one film to the next it is never let go', () {
    inTime((time, _) {
      isAtWork.value = isRunning.value = true;
      for (var k = 0; k < 5; k++) {
        time.elapse(minute);
        isRunning.value = false;
        // The search for the next one's link.
        time.elapse(minute * 4);
        isRunning.value = true;
      }
      expect(system.told, isNot(contains('release')));
    });
  });

  test('whoever only waits is waited with for five minutes, and it is held '
      'again when something comes', () {
    inTime((time, _) {
      isAtWork.value = isRunning.value = true;
      time.elapse(minute);
      isRunning.value = false;
      time.elapse(minute * 5 - const Duration(seconds: 1));
      expect(system.changes, ['hold']);
      time.elapse(const Duration(seconds: 1));
      expect(system.changes, ['hold', 'release']);
      final times = system.told.length;
      time.elapse(minute * 60);
      expect(system.told, hasLength(times));
      isRunning.value = true;
      time.flushMicrotasks();
      expect(system.changes, ['hold', 'release', 'hold']);
      // And then it has the whole five minutes again.
      isRunning.value = false;
      time.elapse(minute * 4);
      expect(system.changes, ['hold', 'release', 'hold']);
    });
  });

  test('a system that fails is asked again later, and that goes no '
      'further', () {
    inTime((time, _) {
      system.onOrder = () => Future.error(PlatformException(code: 'no'));
      isAtWork.value = isRunning.value = true;
      time.elapse(minute);
      system.onOrder = null;
      time.elapse(minute);
      expect(system.told, ['hold', 'hold']);
    });
  });

  test('one order waits for the one before', () {
    inTime((time, _) {
      final gate = Completer<void>();
      system.onOrder = () => gate.future;
      isAtWork.value = isRunning.value = true;
      time.flushMicrotasks();
      isAtWork.value = isRunning.value = false;
      time.flushMicrotasks();
      expect(system.told, ['hold']);
      gate.complete();
      time.flushMicrotasks();
      expect(system.told, ['hold', 'release']);
    });
  });

  test('when the app closes it is let go, and nothing is heard any more', () {
    inTime((time, awake) {
      isAtWork.value = isRunning.value = true;
      time.flushMicrotasks();
      awake.close();
      time.flushMicrotasks();
      expect(system.told, ['hold', 'release']);
      isRunning.value = false;
      isRunning.value = true;
      time.flushMicrotasks();
      expect(system.told, ['hold', 'release']);
    });
  });

  test('only a computer has one', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final kinds = <TargetPlatform, Type?>{};
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer();
      kinds[platform] = container.read(systemAwakeProvider)?.runtimeType;
      container.dispose();
    }
    expect(kinds, {
      TargetPlatform.android: null,
      TargetPlatform.fuchsia: null,
      TargetPlatform.iOS: null,
      TargetPlatform.linux: LinuxAwake,
      TargetPlatform.macOS: MacAwake,
      TargetPlatform.windows: WindowsAwake,
    });
  });

  test('the Mac is told how low its battery may be', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('skystream/awake');
    final calls = <(String, Object?)>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (call) async {
            calls.add((call.method, call.arguments));
            return null;
          });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await const MacAwake().hold();
    await const MacAwake().release();
    expect(calls, [('hold', 20), ('release', null)]);
  });
}
