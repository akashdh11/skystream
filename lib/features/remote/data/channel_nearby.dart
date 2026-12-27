import 'package:flutter/services.dart';
import 'package:skystream/features/remote/domain/nearby.dart';

/// [Nearby] over the app's own native code, on Android (`NsdManager`) and on
/// iPhone, iPad and Mac.
///
/// The method channel `skystream/nearby` takes `announce` with `type`, `name`,
/// `id` and `port`, and `withdraw`. The event channel `skystream/nearby/hosts`
/// searches for the type it is listened to with, while it is listened to, and
/// sends the whole list at each change: maps of `id`, `name`, `address` and
/// `port`. Both fail with the code `denied` or `unavailable`.
final class ChannelNearby implements Nearby {
  const ChannelNearby();

  static const _calls = MethodChannel('skystream/nearby');
  static const _hosts = EventChannel('skystream/nearby/hosts');

  @override
  Future<void> announce({
    required String name,
    required String id,
    required int port,
  }) => _asked('announce', {
    'type': kRemoteService,
    'name': name,
    'id': id,
    'port': port,
  });

  @override
  Future<void> withdraw() => _asked('withdraw');

  Future<void> _asked(String method, [Object? arguments]) async {
    try {
      await _calls.invokeMethod<void>(method, arguments);
    } on PlatformException catch (error) {
      throw _faultOf(error);
    } on MissingPluginException {
      throw NearbyFault.unavailable;
    }
  }

  @override
  Stream<List<NearbyHost>> find() async* {
    yield const [];
    try {
      await for (final event in _hosts.receiveBroadcastStream(kRemoteService)) {
        yield [for (final it in event as List<Object?>) ?_hostOf(it)];
      }
    } on PlatformException catch (error) {
      throw _faultOf(error);
    } on MissingPluginException {
      throw NearbyFault.unavailable;
    }
  }

  static NearbyFault _faultOf(PlatformException error) =>
      error.code == 'denied' ? NearbyFault.denied : NearbyFault.unavailable;

  /// What another device says of itself is not trusted to be whole.
  static NearbyHost? _hostOf(Object? event) => switch (event) {
    {
      'id': final String id,
      'name': final String name,
      'address': final String address,
      'port': final int port,
    }
        when id.isNotEmpty && address.isNotEmpty && port > 0 && port < 65536 =>
      NearbyHost(id: id, name: name, address: address, port: port),
    _ => null,
  };
}
