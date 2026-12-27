// Plan 5D, 5D-10: Windows stays awake by a request of its own.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/windows_awake.dart';

/// Windows' power, made up.
final class _Power implements WindowsPower {
  final List<String> calls = [];
  ({bool isOnBattery, int? percent}) now = (isOnBattery: false, percent: null);
  bool canSet = true;
  int _last = 0;

  @override
  int request(String reason) {
    calls.add('request $reason');
    return ++_last;
  }

  @override
  void set(int request) {
    if (!canSet) throw const WindowsPowerFailed();
    calls.add('set $request');
  }

  @override
  void close(int request) => calls.add('close $request');

  @override
  ({bool isOnBattery, int? percent}) battery() => now;
}

void main() {
  late _Power power;
  late WindowsAwake awake;
  setUp(() => awake = WindowsAwake(power: () => power = _Power()));

  test('one request at a time: a further hold makes a new one before the old '
      'one goes, and none is left after the release', () async {
    await awake.hold();
    await awake.hold();
    expect(power.calls, [
      ...['request Downloading', 'set 1'],
      ...['request Downloading', 'set 2', 'close 1'],
    ]);
    power.calls.clear();
    await awake.release();
    await awake.release();
    expect(power.calls, ['close 2']);
    await awake.hold();
    expect(power.calls, ['close 2', 'request Downloading', 'set 3']);
  });

  test('on a battery below 20 percent it lets go, and holds again once it is '
      'plugged in', () async {
    await awake.hold();
    for (final (now, calls) in [
      (
        (isOnBattery: true, percent: 20),
        ['request Downloading', 'set 2', 'close 1'],
      ),
      (
        (isOnBattery: true, percent: null),
        ['request Downloading', 'set 3', 'close 2'],
      ),
      ((isOnBattery: true, percent: 19), ['close 3']),
      ((isOnBattery: true, percent: 18), <String>[]),
      ((isOnBattery: false, percent: 18), ['request Downloading', 'set 4']),
    ]) {
      power
        ..now = now
        ..calls.clear();
      await awake.hold();
      expect(power.calls, calls, reason: '$now');
    }
  });

  test('a request that Windows refuses is closed, and the next hold makes '
      'another', () async {
    await awake.hold();
    await awake.release();
    power
      ..canSet = false
      ..calls.clear();
    await expectLater(awake.hold(), throwsA(isA<WindowsPowerFailed>()));
    expect(power.calls, ['request Downloading', 'close 2']);
    power.canSet = true;
    await awake.hold();
    expect(power.calls.last, 'set 3');
  });

  // The calls themselves, which only Windows has.
  test('Windows takes the request and gives it back', () async {
    final real = WindowsAwake();
    await real.hold();
    await real.release();
  }, skip: Platform.isWindows ? false : 'needs Windows');
}
