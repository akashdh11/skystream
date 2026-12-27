// What stands for the system's browser in a test: it answers url_launcher's own
// channel, so everything of the app's runs as it is.
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';

/// Keeps what the app asks the system to open, and answers for the system.
///
/// Make it in a test's body; it goes with the test. An address that the app
/// opens inside itself is a failure: the app sends every link out.
final class BrowserProbe {
  BrowserProbe(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, _asked);
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel('plugins.flutter.io/url_launcher');

  /// What it was asked to open, in order.
  final List<Uri> opened = [];

  /// Whether the last one was to be opened by an app that is no browser.
  bool onlyApps = false;

  /// What it answers: whether the address is open. One that throws is a plugin
  /// that fails.
  Future<bool> Function() answer = () async => true;

  Future<bool> _asked(MethodCall call) {
    expect(call.method, 'launch');
    final asked = call.arguments as Map<Object?, Object?>;
    expect(asked['useWebView'], isFalse, reason: 'opened inside the app');
    opened.add(Uri.parse(asked['url']! as String));
    onlyApps = asked['universalLinksOnly']! as bool;
    return answer();
  }
}
