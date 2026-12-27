import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/nobody_there.dart';

final _film = Uri.parse('http://film.test/film.mp4');

Future<List<InternetAddress>> _found(String host) async => [
  InternetAddress('203.0.113.7'),
];

void main() {
  test(
    'somebody is where a connection is taken, and is asked nothing',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final said = server.first.then((socket) => socket.expand((part) => part));

      expect(
        await isNobodyThere(
          _film,
          lookup: _found,
          connect: (_, _, {timeout}) =>
              Socket.connect(server.address, server.port),
        ),
        isFalse,
      );
      expect(await (await said).length, 0);
    },
  );

  test('nobody is where none is taken', () async {
    expect(
      await isNobodyThere(
        _film,
        lookup: _found,
        connect: (_, _, {timeout}) =>
            throw const SocketException('Connection refused'),
      ),
      isTrue,
    );
  });

  test('nothing is said where a proxy knows the way', () async {
    final asked = <String>[];
    expect(
      await isNobodyThere(
        _film,
        proxyOf: (server) => HttpClient.findProxyFromEnvironment(
          server,
          environment: {'http_proxy': 'proxy.test:3128'},
        ),
        lookup: (host) {
          asked.add(host);
          return _found(host);
        },
        connect: (_, _, {timeout}) {
          asked.add('connection');
          throw const SocketException('Connection refused');
        },
      ),
      isFalse,
    );
    expect(asked, isEmpty);
  });

  test('nobody is behind a name that there is not', () async {
    expect(
      await isNobodyThere(
        Uri.parse('https://nobody.test/film.mp4'),
        lookup: (host) async =>
            throw SocketException("Failed host lookup: '$host'"),
      ),
      isTrue,
    );
  });

  for (final address in [
    // The device's own network.
    'http://127.0.0.1:1/film.mp4',
    'http://192.168.77.77:1/film.mp4',
    'http://[fd00::7]:1/film.mp4',
    'http://nas:1/film.mp4',
    'http://nas.local:1/film.mp4',
    // Not the web's, whose ports nobody knows here.
    'rtmp://live.test/channel',
    'rtsp://live.test/channel',
    'udp://@239.1.1.1:1234',
  ]) {
    test('nothing is said of $address, and nobody is asked there', () async {
      var asked = 0;
      expect(
        await isNobodyThere(
          Uri.parse(address),
          lookup: (host) async =>
              throw SocketException("Failed host lookup: '$host'"),
          connect: (_, _, {timeout}) {
            asked++;
            throw const SocketException('Connection refused');
          },
        ),
        isFalse,
      );
      expect(asked, 0);
    });
  }

  test('nor of a name that leads into the own network', () async {
    expect(
      await isNobodyThere(
        Uri.parse('http://home.test:1/film.mp4'),
        lookup: (_) async => [InternetAddress('10.0.0.5')],
        connect: (_, _, {timeout}) =>
            throw const SocketException('Connection refused'),
      ),
      isFalse,
    );
  });
}
