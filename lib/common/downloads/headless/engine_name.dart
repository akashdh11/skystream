import 'dart:isolate' show SendPort;
import 'dart:ui' show IsolateNameServer;

import 'package:sky_downloads/sky_downloads.dart' show EngineName;

/// The name of the engine without a screen, for all of this process: the app's
/// own Flutter engine looks it up there too (plan 5C, R1).
final class IsolateName implements EngineName {
  const IsolateName([this._name = 'dev.akash.skystream/downloads']);

  final String _name;

  @override
  SendPort? lookUp() => IsolateNameServer.lookupPortByName(_name);

  @override
  bool give(SendPort port) =>
      IsolateNameServer.registerPortWithName(port, _name);

  @override
  void take() => IsolateNameServer.removePortNameMapping(_name);
}
