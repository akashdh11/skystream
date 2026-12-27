/// The home network as the phone remote sees it: a TV or a computer that can be
/// steered says so there, and a phone hears of it.
library;

import 'package:flutter/foundation.dart';

/// The kind of service that a device which can be steered announces, and a phone
/// looks for (RFC 6763). iOS wants it named in Info.plist too
/// (`NSBonjourServices`).
const String kRemoteService = '_skystream-rc._tcp';

/// The one entry of the service's text record: the id of the device's
/// installation ([NearbyHost.id]).
const String kRemoteServiceId = 'id';

/// A device on the home network that says that it can be steered.
@immutable
final class NearbyHost {
  const NearbyHost({
    required this.id,
    required this.name,
    required this.address,
    required this.port,
  });

  /// Of the installation, made at random: it stays while the name, the address
  /// and the port may change.
  final String id;

  /// What the person calls the device, as the system wrote it: with a number
  /// after it where two have one name.
  final String name;

  /// A numeric address, IPv4 where there is one.
  final String address;
  final int port;

  @override
  bool operator ==(Object other) =>
      other is NearbyHost &&
      other.id == id &&
      other.name == name &&
      other.address == address &&
      other.port == port;

  @override
  int get hashCode => Object.hash(id, name, address, port);
}

/// Why the home network can't be searched or told anything.
enum NearbyFault implements Exception {
  /// The person, or the system for them, said no to the local network.
  denied,

  /// The system has no such service, or it isn't running.
  unavailable,
}

/// The system's own Bonjour: never a multicast socket of the app's, which iOS
/// allows to nobody without Apple's leave.
abstract interface class Nearby {
  /// Says on the home network that this device listens on [port], as [name]
  /// and with [id] in the text record, until [withdraw]. It ends once the
  /// system has taken it; it throws a [NearbyFault] otherwise. A second call
  /// takes the first one's place.
  Future<void> announce({
    required String name,
    required String id,
    required int port,
  });

  /// Takes back what [announce] said. Nothing where nothing was said.
  Future<void> withdraw();

  /// The devices that can be steered, the whole list at each change, first the
  /// empty one; the search lasts while somebody listens. An error is a
  /// [NearbyFault].
  Stream<List<NearbyHost>> find();
}
