/// The window manager, answered at its channel: nothing touches a real window.
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:window_manager/window_manager.dart'
    show kWindowEventEnterFullScreen, kWindowEventLeaveFullScreen;

/// A desktop's window, which goes into full screen and out of it at once. What
/// it says of that comes only from [says]: macOS says it as its animation ends,
/// and until then a second change is lost on it, as on AppKit.
class FakeWindow {
  FakeWindow() {
    _messenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'isFullScreen') return stands;
      if (call.method != 'setFullScreen') return null;
      final fullScreen =
          (call.arguments as Map<Object?, Object?>)['isFullScreen']! as bool;
      asked.add(fullScreen);
      if (refuses || _animates) return null;
      _animates =
          defaultTargetPlatform == TargetPlatform.macOS && stands != fullScreen;
      stands = fullScreen;
      return null;
    });
  }

  static const _channel = MethodChannel('window_manager');

  static TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// What it was asked, in order: true for full screen.
  final asked = <bool>[];

  /// Whether it is in full screen. AppKit says so from the start of the
  /// animation.
  bool stands = false;

  /// It takes every call and stays where it is.
  bool refuses = false;

  bool _animates = false;

  /// The window says that it is through with a change.
  Future<void> says({required bool fullScreen}) {
    _animates = false;
    stands = fullScreen;
    return _messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(
        MethodCall('onEvent', {
          'eventName': fullScreen
              ? kWindowEventEnterFullScreen
              : kWindowEventLeaveFullScreen,
        }),
      ),
      (_) {},
    );
  }

  void remove() => _messenger.setMockMethodCallHandler(_channel, null);
}
