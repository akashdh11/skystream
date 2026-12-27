// The device's connection as a test gives it, for whatever asks whether the
// device is offline (`OfflineProbe`).
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:skystream/common/net/offline_probe.dart' show debugConnectivity;

/// A device that is [offline] or on Wi-Fi, or whose answers wait until [land].
final class FakeConnection {
  bool offline = false;

  /// Whether an ask from now on waits until [land].
  bool holds = false;

  /// How often it was asked.
  int asks = 0;

  final _held = <Completer<List<ConnectivityResult>>>[];

  /// Answers every probe of this test that has no check of its own, and puts
  /// back what answered before at the test's end.
  void use() {
    final before = debugConnectivity;
    debugConnectivity = check;
    addTearDown(() => debugConnectivity = before);
  }

  /// The platform's answer (`Connectivity.checkConnectivity`).
  Future<List<ConnectivityResult>> check() {
    asks++;
    if (!holds) return Future.value(_types(offline: offline));
    _held.add(Completer());
    return _held.last.future;
  }

  /// The oldest answer that waits lands.
  void land({required bool offline}) =>
      _held.removeAt(0).complete(_types(offline: offline));

  static List<ConnectivityResult> _types({required bool offline}) => [
    if (offline) ConnectivityResult.none else ConnectivityResult.wifi,
  ];
}
