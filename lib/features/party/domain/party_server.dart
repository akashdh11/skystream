import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/features/party/domain/party_line.dart';

/// The servers that parties are on, as a party reaches one.
abstract interface class PartyServer {
  /// The way into the room that [code] names, for whoever knows the code: [at] the
  /// server that an invitation names, or else at the one that this device uses as it
  /// is asked. Working it out takes a moment, on purpose: so does each guess at a
  /// code.
  Future<PartyDoor> doorOf(String code, {ServerAddress? at});
}

/// One room's door: its connections, and what seals the words said in it.
final class PartyDoor {
  const PartyDoor({required this.seal, required this.connect});

  final PartySeal seal;

  /// [PartyLine.connect].
  final Future<PartyWire> Function(Map<String, String> headers) connect;
}
