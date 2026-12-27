import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'device_network.g.dart';

/// Whether the device has a network at all.
///
/// For a page that says why something didn't load: an extension's runtime can't
/// tell "no network" from "this site is gone". It says nothing of whether the
/// internet can be reached, and nobody asks it before a request: a request that
/// would work is never held back by it.
abstract interface class DeviceNetwork {
  /// Whether there is a network, as far as is known: true until something says
  /// that there is none. It answers within a second and never throws.
  Future<bool> isUp();

  /// The same at once and after each change, for as long as it is listened to.
  /// It never fails. Who listens keeps the device watching its network, so a
  /// page listens only while it says that there is none.
  Stream<bool> get changes;
}

/// The device's network. Start-up puts the platform's answer here; without it
/// there always is one.
@Riverpod(keepAlive: true)
DeviceNetwork deviceNetwork(Ref ref) => const _Up();

/// What [DeviceNetwork.changes] says. Nothing is heard while nobody that shows
/// watches it.
@riverpod
Stream<bool> networkChanges(Ref ref) =>
    ref.watch(deviceNetworkProvider).changes;

final class _Up implements DeviceNetwork {
  const _Up();

  @override
  Future<bool> isUp() async => true;

  @override
  Stream<bool> get changes => const Stream.empty();
}
