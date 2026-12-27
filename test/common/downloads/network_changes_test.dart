import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/downloads/own_engine.dart';
import 'package:skystream/common/net/offline_probe.dart';

/// Whether downloads go on or wait, by what the system says of the network.
void main() {
  const none = [ConnectivityResult.none];
  const wifi = [ConnectivityResult.wifi];

  Future<List<bool>> heard(
    List<List<ConnectivityResult>> said, {
    Future<bool> Function()? hasAddress,
  }) => networkChanges(
    said: Stream.fromIterable(said),
    probe: OfflineProbe(hasAddress: hasAddress),
  ).toList();

  test('each word of the system is told, also the same one twice', () async {
    final told = await heard([
      wifi,
      none,
      none,
      wifi,
      wifi,
    ], hasAddress: () async => false);
    expect(told, [true, false, false, true, true]);
  });

  test('Windows says that there is none behind a VPN: an address of the device '
      'counts more', () async {
    var hasAddress = true;
    Future<bool> asked() async => hasAddress;
    expect(await heard([none, wifi], hasAddress: asked), [true, true]);
    hasAddress = false;
    expect(await heard([none, wifi], hasAddress: asked), [false, true]);
  });
}
