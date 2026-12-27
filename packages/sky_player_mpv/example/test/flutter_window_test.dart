import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv_example/flutter_window.dart';

void main() {
  const channel = MethodChannel('window_manager');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late _Plugin plugin;
  setUp(() {
    plugin = _Plugin();
    messenger.setMockMethodCallHandler(channel, plugin.answer);
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  // On X11 under a Wayland desktop a window behind the player's gets one frame a
  // second, and each answer can wait for one.
  test('it is hidden after two answers', () async {
    plugin.isMaximized = true;
    final window = await FlutterWindow.follow();
    plugin.trips = 0;
    final stand = await window.stand();
    await window.hide();
    expect(plugin.trips, 2);
    expect(plugin.isVisible, isFalse);
    expect(stand.maximized, isTrue);
    expect(stand.fullscreen, isFalse);
    expect(stand.frame?.width, 800 * window.scale);
  });

  test('one that is hidden twice still knows what it was', () async {
    plugin.isMaximized = true;
    final window = await FlutterWindow.follow();
    await window.hide();
    await window.hide();
    plugin.asked.clear();
    await window.show((frame: null, fullscreen: false, maximized: true));
    expect(plugin.asked, contains('show'));
    // It is maximized again by itself.
    expect(plugin.asked, isNot(contains('maximize')));
  });

  test('it knows where it goes back to from filling the screen', () async {
    final window = await FlutterWindow.follow();
    plugin
      ..isMaximized = true
      ..width = 1920;
    final stand = await window.stand();
    expect(stand.maximized, isTrue);
    expect(stand.frame?.width, 800 * window.scale);
  });
}

/// A window as the plugin tells of it. The answers to all that was asked at once
/// come together.
final class _Plugin {
  final asked = <String>[];
  var trips = 0;
  var isVisible = true;
  var isMaximized = false;
  var width = 800.0;
  Completer<void>? _trip;

  Future<Object?> answer(MethodCall call) async {
    asked.add(call.method);
    final value = switch (call.method) {
      'isVisible' => isVisible,
      // A hidden one of GTK's says that it is not.
      'isMaximized' => isVisible && isMaximized,
      'isMinimized' || 'isFullScreen' => false,
      'getBounds' => {'x': 0.0, 'y': 0.0, 'width': width, 'height': 500.0},
      'hide' => isVisible = false,
      'show' => isVisible = true,
      _ => null,
    };
    await (_trip ??= _begin()).future;
    return value;
  }

  Completer<void> _begin() {
    final trip = Completer<void>();
    Timer(const Duration(milliseconds: 5), () {
      trips++;
      _trip = null;
      trip.complete();
    });
    return trip;
  }
}
