import 'dart:convert' show utf8;
import 'dart:io' show WebSocket;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/seal.dart'
    show SealBroken, SealKey, partyIdOf, partySalt, slowKey;
import 'package:sky_net/sky_net.dart'
    show LiveSocketRefused, ServerAddress, openLiveSocket;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider;
import 'package:skystream/common/sync/server_in_use.dart'
    show serverInUseProvider;
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_server.dart';

part 'own_party_server.g.dart';

/// The way to the servers that parties are on.
///
/// It stays the same whichever server this device uses: a party that runs, and the
/// player that shows it, don't notice when that changes.
@Riverpod(keepAlive: true)
PartyServer partyServer(Ref ref) => OwnPartyServer(ref);

/// The rooms of our own server, or of one that somebody runs themselves
/// (`server/README.md`).
final class OwnPartyServer implements PartyServer {
  const OwnPartyServer(this._ref);

  final Ref _ref;

  @override
  Future<PartyDoor> doorOf(String code, {ServerAddress? at}) async {
    final server = at ?? _ref.read(serverInUseProvider);
    if (server == null) throw StateError('There is no server');
    final key = await slowKey(code, salt: partySalt);
    // Neither the code nor its key is told: the room's id leads back to neither.
    final room = server.at('/v1/party/${key.idFor('room')}', isSocket: true);
    return PartyDoor(
      seal: KeySeal(key.derive('party')),
      connect: (headers) async {
        try {
          return SocketWire(
            await openLiveSocket(
              room,
              headers: headers,
              doh: _ref.read(dohResolverProvider),
            ),
          );
        } on LiveSocketRefused catch (no) {
          throw PartyRefused(no.status);
        }
      },
    );
  }
}

/// Seals with a party's key, each piece for its purpose.
final class KeySeal implements PartySeal {
  const KeySeal(this._key);

  final SealKey _key;

  static String _of(PartySealed what, Object of) => 'party ${what.name} $of';

  @override
  String idOf(String secret) => partyIdOf(secret);

  @override
  String seal(String text, PartySealed what, Object of) =>
      _key.seal(utf8.encode(text), of: _of(what, of));

  @override
  String? open(String sealed, PartySealed what, Object of) {
    try {
      return utf8.decode(_key.open(sealed, of: _of(what, of)));
    } on SealBroken {
      return null;
    } on FormatException {
      return null;
    }
  }
}

/// One connection to a room, over [WebSocket].
@visibleForTesting
final class SocketWire implements PartyWire {
  SocketWire(this._socket);

  final WebSocket _socket;

  /// Whether this side has closed it.
  bool _isClosed = false;

  /// The longest thing that the room says are its last messages, all at once: well
  /// under this. A server that sends more isn't ours.
  static const int _longest = 300000;

  @override
  Stream<Object?> get heard => _socket.map((said) {
    if (said is String && said.length <= _longest) return said;
    close();
    return null;
  });

  @override
  int? get closeCode => _socket.closeCode;

  /// Says [text], or nothing on a connection that is gone: whoever listens hears of
  /// its end by themselves, and a goodbye must not fail on it.
  @override
  void say(String text) {
    if (_isClosed || _socket.readyState != WebSocket.open) return;
    _socket.add(text);
  }

  @override
  void close() {
    _isClosed = true;
    // Its timer runs on else.
    _socket.pingInterval = null;
    _socket.close().ignore();
  }
}
