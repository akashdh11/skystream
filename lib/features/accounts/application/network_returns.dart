import 'package:connectivity_plus/connectivity_plus.dart'
    show Connectivity, ConnectivityResult;

/// Says when the device has a network again, or another one, from what
/// connectivity_plus reports ([results], its own by default). Asked for anew by
/// each listener.
///
/// The first report after a listen says how things stand and is no change, and
/// Android repeats the last one often: neither is passed on.
///
/// No generator: one that waits for the next report doesn't notice that nobody
/// listens any more, and would keep the system's watch on the network open.
Stream<void> networkReturns([Stream<List<ConnectivityResult>>? results]) {
  Set<ConnectivityResult>? before;
  return (results ?? Connectivity().onConnectivityChanged).where((result) {
    final now = result.toSet()..remove(ConnectivityResult.none);
    final last = before;
    before = now;
    return now.isNotEmpty &&
        last != null &&
        (now.length != last.length || !now.containsAll(last));
  });
}
