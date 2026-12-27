import 'dart:async' show FutureOr, Timer, unawaited;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:skystream/common/net/device_network.dart';
import 'package:skystream/common/net/offline_probe.dart';

/// [DeviceNetwork] as connectivity_plus tells it.
///
/// There is no network where [OfflineProbe] says so: when it names "none" and
/// nothing beside it, and on Windows only without an address too. Without an
/// answer there is one: a missing plugin, an error, an empty answer, a second
/// gone by. On Linux without NetworkManager the check fails, and to listen
/// there throws into the zone: so who has asked [isUp] first never listens
/// ([DeviceNetwork.changes] is for a page that says there is none).
final class ConnectivityNetwork implements DeviceNetwork {
  /// Over [probe], and [results], which stands in for connectivity_plus's
  /// `onConnectivityChanged`.
  ConnectivityNetwork({
    OfflineProbe? probe,
    Stream<List<ConnectivityResult>> Function() results = _platformResults,
  }) : _probe = probe ?? OfflineProbe(),
       _results = results;

  static Stream<List<ConnectivityResult>> _platformResults() =>
      Connectivity().onConnectivityChanged;

  static const _betweenAsks = Duration(seconds: 3);

  final OfflineProbe _probe;
  final Stream<List<ConnectivityResult>> Function() _results;

  @override
  Future<bool> isUp() async => !await _probe.isOffline();

  /// connectivity_plus shares one stream, which tells the state as it is only to
  /// whoever listens first, and start-up does. On iOS it is silent while the
  /// app is out of sight. So the device is asked too: as somebody begins to
  /// listen, and as the app comes back; and every three seconds where a "none"
  /// may stay while the connection comes back ([OfflineProbe.asksForAddress]).
  @override
  Stream<bool> get changes {
    final Stream<List<ConnectivityResult>> results;
    try {
      results = _results();
    } on Object {
      return const Stream.empty();
    }
    return Stream<bool>.multi((listener) {
      // The newest word, until its answer is told: an older one's is dropped.
      Object? asked;
      void hear(FutureOr<bool> isNone) {
        final own = asked = Object();
        switch (isNone) {
          case final bool none:
            listener.add(!none);
          case final Future<bool> answer:
            unawaited(
              answer.then((none) {
                if (identical(asked, own)) listener.add(!none);
              }),
            );
        }
      }

      final heard = results.listen(
        (it) => hear(_probe.isNone(it)),
        onError: (Object _) {},
      );
      final returns = AppLifecycleListener(
        onResume: () => hear(_probe.isOffline()),
      );
      final again = !_probe.asksForAddress
          ? null
          : Timer.periodic(_betweenAsks, (_) {
              if (!listener.isPaused) hear(_probe.isOffline());
            });
      listener.onCancel = () {
        again?.cancel();
        asked = null;
        returns.dispose();
        return heard.cancel();
      };
      hear(_probe.isOffline());
    }).distinct();
  }
}
