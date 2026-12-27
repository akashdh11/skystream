import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;

/// connectivity_plus as a test drives it, under a real `ConnectivityCostProbe`
/// (its `check` and `results`).
///
/// It behaves as the plugin does on every platform (the W1 re-review's N1):
///
/// - [check] answers the connection types as they stand;
/// - [results] is a broadcast stream that sends the types the moment it is
///   listened to, as Android's `ConnectivityBroadcastReceiver.onListen`,
///   Darwin's `onListen`, Windows' `OnListenInternal` and Linux's
///   `_startListenConnectivity` all do, and again at each [set];
/// - [repeat] sends the same types again, as Android's network callback does
///   after each change (`onAvailable`, then `onCapabilitiesChanged`).
///
/// `FakeNetworkCostProbe` stands in for the whole probe instead, and sends
/// nothing on subscribe, as the app's probe now passes on nothing then.
class FakeConnectivity {
  /// A connection of [types], Wi-Fi alone unless given.
  FakeConnectivity([this._types = const [ConnectivityResult.wifi]]);

  List<ConnectivityResult> _types;

  /// How many times something started listening to [results].
  int listens = 0;

  late final StreamController<List<ConnectivityResult>> _results =
      StreamController<List<ConnectivityResult>>.broadcast(
        sync: true,
        onListen: () {
          listens++;
          _results.add(_types);
        },
      );

  /// The connection types as they stand.
  Future<List<ConnectivityResult>> check() async => _types;

  /// The connection types, sent on listen and at each change.
  Stream<List<ConnectivityResult>> results() => _results.stream;

  /// Whether anything listens to [results] now.
  bool get listening => _results.hasListener;

  /// Changes the connection to [types], and sends them.
  void set(List<ConnectivityResult> types) {
    _types = types;
    _results.add(types);
  }

  /// Sends the types as they stand once more, with no change.
  void repeat() => _results.add(_types);
}
