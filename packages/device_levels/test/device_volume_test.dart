import 'package:device_levels/device_levels.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The device's media volume on Android and iOS, through this plugin rather
/// than a volume plugin that reconfigures the app's audio session.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('device_levels');
  const events = EventChannel('device_levels/volume');

  tearDown(() {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockStreamHandler(events, null);
  });

  test('reads the level from the plugin', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return 0.4;
    });
    expect(await DeviceVolume.read(), 0.4);
    expect(calls.single.method, 'getSystemVolume');
  });

  test('sets the level, and says whether the player is on screen', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return call.method == 'setSystemVolume' ? 0.2667 : null;
    });
    // The level that stood: Android's stream rounds to its steps.
    expect(await DeviceVolume.write(0.25), 0.2667);
    await DeviceVolume.setPlayerShown(true);
    expect(calls.map((c) => c.method), ['setSystemVolume', 'setPlayerShown']);
    expect(calls[0].arguments, {'level': 0.25});
    expect(calls[1].arguments, {'shown': true});
  });

  test('says whether the device volume is fixed', () async {
    Object? answer;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call.method);
      return answer;
    });
    answer = true;
    expect(await DeviceVolume.isFixed(), isTrue);
    answer = false;
    expect(await DeviceVolume.isFixed(), isFalse);
    // A platform with no answer has a volume an app can change.
    answer = null;
    expect(await DeviceVolume.isFixed(), isFalse);
    expect(calls.toSet(), {'isSystemVolumeFixed'});
  });

  test('hands on each change of the level', () async {
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (arguments, sink) {
          sink.success(0.3);
          sink.success(0.6);
        },
      ),
    );
    expect(await DeviceVolume.changes.take(2).toList(), [0.3, 0.6]);
  });

  test('tells everybody who listens, also once one of them has gone', () async {
    late MockStreamHandlerEventSink platform;
    var cancelled = 0;
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (arguments, sink) => platform = sink,
        onCancel: (arguments) => cancelled++,
      ),
    );
    final first = <double>[], second = <double>[];
    final one = DeviceVolume.changes.listen(first.add);
    final other = DeviceVolume.changes.listen(second.add);
    await pumpEventQueue();
    platform.success(0.3);
    await pumpEventQueue();
    await one.cancel();
    platform.success(0.6);
    await pumpEventQueue();
    expect(first, [0.3]);
    expect(second, [0.3, 0.6]);
    expect(cancelled, 0);
    await other.cancel();
  });
}
