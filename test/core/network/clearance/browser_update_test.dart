// The channel to Android about updating the browser engine
// (`BrowserUpdate.kt`, which has a test of its own).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/network/clearance/browser_update.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('skystream/browser_update');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('asks whether the store has the engine, and opens its page', () async {
    final asked = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call.method);
      return true;
    });
    expect(await browserUpdateIsPossible(), isTrue);
    expect(await openBrowserUpdate(), isTrue);
    expect(asked, ['isPossible', 'open']);
  });

  test('is not possible where nothing answers, or where the answer is an error '
      'or none', () async {
    expect(await browserUpdateIsPossible(), isFalse);
    expect(await openBrowserUpdate(), isFalse);
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await browserUpdateIsPossible(), isFalse);
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'gone'),
    );
    expect(await openBrowserUpdate(), isFalse);
  });
}
