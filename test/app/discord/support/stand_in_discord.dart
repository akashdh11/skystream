import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:skystream/app/discord/discord_line.dart';

/// One frame as Discord speaks: [kind], how long, and [body] as JSON.
Uint8List frameOf(int kind, Object? body) {
  final json = utf8.encode(jsonEncode(body));
  return Uint8List(8 + json.length)
    ..buffer.asByteData().setUint32(0, kind, Endian.little)
    ..buffer.asByteData().setUint32(4, json.length, Endian.little)
    ..setAll(8, json);
}

typedef Told = ({int kind, Map<String, Object?> body});

/// What Discord does with what an app tells it: it takes frames apart, says that it
/// is ready, and answers each message.
class StandInDiscord {
  StandInDiscord({this.isSilent = false});

  /// Whether it never says that it is ready.
  final bool isSilent;

  /// Every frame, in order.
  final told = <Told>[];

  /// Everything that came, as it came.
  final bytes = BytesBuilder();
  var _begun = <int>[];

  /// What was shown, one after the other. Null where it was taken away.
  List<Map<String, Object?>?> get shown => [
    for (final (:kind, :body) in told)
      if (kind == 1)
        (body['args']! as Map<String, Object?>)['activity']
            as Map<String, Object?>?,
  ];

  void hears(List<int> part, void Function(Uint8List frame) say) {
    bytes.add(part);
    _begun = [..._begun, ...part];
    while (_begun.length >= 8) {
      final head = ByteData.sublistView(Uint8List.fromList(_begun));
      final end = 8 + head.getUint32(4, Endian.little);
      if (_begun.length < end) return;
      final kind = head.getUint32(0, Endian.little);
      final body = jsonDecode(
        utf8.decode(_begun.sublist(8, end)),
      ) as Map<String, Object?>;
      _begun = _begun.sublist(end);
      told.add((kind: kind, body: body));
      if (kind == 0 && !isSilent) {
        say(
          frameOf(1, {
            'cmd': 'DISPATCH',
            'evt': 'READY',
            'data': {
              'v': 1,
              'user': {'id': '1', 'username': 'made.up'},
            },
          }),
        );
      }
      if (kind == 1) {
        say(frameOf(1, {'cmd': body['cmd'], 'nonce': body['nonce']}));
      }
    }
  }
}

/// A [StandInDiscord] at the other end of a pipe that is only in memory.
class PipeToStandIn implements DiscordPipe {
  PipeToStandIn(this.discord);

  final StandInDiscord discord;
  final _said = StreamController<List<int>>();
  bool isClosed = false;

  @override
  Stream<List<int>> get said => _said.stream;

  @override
  void send(Uint8List frame) {
    if (!isClosed) discord.hears(frame, says);
  }

  void says(List<int> bytes) {
    if (!isClosed) _said.add(bytes);
  }

  /// Discord is quit.
  void breaks() => _said.close().ignore();

  @override
  void close() {
    isClosed = true;
    _said.close().ignore();
  }
}

/// A [StandInDiscord] that listens at a socket.
class SocketStandIn {
  SocketStandIn._(this._server, this.discord) {
    _server.listen((socket) {
      sockets.add(socket);
      socket.done.ignore();
      socket.listen(
        (part) => discord.hears(part, socket.add),
        onError: (Object _) {},
        onDone: () {
          left.add(socket);
          socket.destroy();
        },
      );
    });
  }

  static Future<SocketStandIn> at(
    String path, [
    StandInDiscord? discord,
  ]) async => SocketStandIn._(
    await ServerSocket.bind(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
    ),
    discord ?? StandInDiscord(),
  );

  final ServerSocket _server;
  final StandInDiscord discord;
  final sockets = <Socket>[];

  /// Those whose app has gone.
  final left = <Socket>[];

  Future<void> close() async {
    for (final socket in sockets) {
      socket.destroy();
    }
    await _server.close();
  }
}
