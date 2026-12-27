import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:skystream/features/remote/data/remote_opening.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';
import 'package:skystream/features/remote/domain/home_address.dart';

/// How a phone reaches a device: over the home network, or a test's way.
abstract interface class RemoteDial {
  /// A connection to [address], which has to be one of a home network; null
  /// where nobody answers there [within] that time. A device in the same home
  /// answers in a moment, or not at all.
  Future<RemoteWire?> wire(
    String address,
    int port, {
    Duration within = const Duration(seconds: 3),
  });
}

final class HomeDial implements RemoteDial {
  const HomeDial({this.takesOwn = false});

  /// Whether this machine itself counts as well, as in a test. On a phone it
  /// would be another app of the phone's.
  final bool takesOwn;

  @override
  Future<RemoteWire?> wire(
    String address,
    int port, {
    Duration within = const Duration(seconds: 3),
  }) async {
    final at = InternetAddress.tryParse(address);
    if (at == null || !isAtHome(at) || at.isLoopback && !takesOwn) return null;
    Socket? socket;
    try {
      socket = await Socket.connect(at, port, timeout: within);
      return RemoteWire(socket);
    } on Exception {
      // Nobody is there, or whoever was has gone again at once.
      socket?.destroy();
      return null;
    }
  }
}

/// How long a phone waits that comes for the first time: a Mac's firewall asks
/// its person then whether it may.
const kFirstPatience = Duration(seconds: 10);

/// The first of a device's [addresses] that answers, and the connection there;
/// null where none does. All are called at once: some lead only to the
/// device's own virtual machines.
Future<(String, RemoteWire?)> dialFirst(
  RemoteDial dial,
  Set<String> addresses,
  int port,
) {
  final first = Completer<(String, RemoteWire?)>();
  var left = addresses.length;
  for (final address in addresses) {
    unawaited(
      dial.wire(address, port, within: kFirstPatience).then((wire) {
        left--;
        if (first.isCompleted) {
          wire?.close();
        } else if (wire != null || left == 0) {
          first.complete((address, wire));
        }
      }),
    );
  }
  return first.future;
}

/// Opens the line of a phone that is paired; the line, or why not.
Future<(SealedLine?, RemoteRefusal?)> dialPaired(
  RemoteDial dial, {
  required String address,
  required int port,
  required String phoneId,
  required String hostId,
  required Uint8List key,
}) async {
  final wire = await dial.wire(address, port);
  if (wire == null) return (null, RemoteRefusal.unreachable);
  final (line, refusal) = await openAsPhone(
    wire,
    phoneId: phoneId,
    hostId: hostId,
    key: key,
  );
  if (line == null) wire.close();
  return (line, refusal);
}
