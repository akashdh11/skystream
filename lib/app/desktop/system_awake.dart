import 'package:flutter/services.dart' show MethodChannel;

/// Keeps the computer from going to sleep by itself. The screen may go dark, and
/// closing the lid still puts it to sleep.
abstract interface class SystemAwake {
  /// From now on, or still: it is called again now and then, since a system can
  /// forget what it was asked. On a battery with less than [lowestBattery]
  /// percent it lets go instead.
  Future<void> hold();

  Future<void> release();
}

/// Below this, in percent, a computer that isn't plugged in may sleep.
const int lowestBattery = 20;

/// The Mac's, in `MainFlutterWindow.swift`. It also keeps macOS from slowing the
/// app down while its window is covered (App Nap).
final class MacAwake implements SystemAwake {
  const MacAwake();

  static const MethodChannel _channel = MethodChannel('skystream/awake');

  @override
  Future<void> hold() => _channel.invokeMethod<void>('hold', lowestBattery);

  @override
  Future<void> release() => _channel.invokeMethod<void>('release');
}
