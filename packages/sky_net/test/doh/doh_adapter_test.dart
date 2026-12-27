/// How a DNS over HTTPS service is asked, over real TLS on this machine: HTTP/2
/// on one connection for all questions, HTTP/1.1 where there is nothing else,
/// and a connection that breaks, falls silent or has slept too long (plan 6B,
/// Task 6B-5b). Which way is taken there is doh_race_test.dart's.
library;

import 'dart:async';
import 'dart:convert' show ascii;
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http2/transport.dart';
import 'package:sky_net/sky_net.dart'
    show DohProvider, DohResolver, DohSettings;
import 'package:sky_net/src/doh/doh_adapter.dart';
import 'package:sky_net/src/doh/doh_client.dart';
import 'package:sky_net/src/doh/doh_race.dart';

import 'test_tls.dart';

/// What the server does with a request over HTTP/2.
enum _Does {
  answers,
  nothing,
  breaksOff,
  saysGoodbye,

  /// The head of an answer, and nothing behind it.
  stalls,

  /// An answer without an end.
  floods,

  /// To `/new` with the same question, and a body that never ends.
  redirects,

  /// Nothing until the question is given up, and then the head of an answer:
  /// the two have crossed on the way.
  answersTooLate,

  /// A no with a page, whose empty last frame comes when nobody reads it any
  /// more.
  refusesWithPage,
}

/// Cuts what a client sends over HTTP/2 into frames (RFC 9113, 4.1).
class _Frames {
  _Frames(this._onFrame);

  final void Function(int type, int stream, List<int> payload) _onFrame;
  final List<int> _bytes = [];

  /// The connection begins with 24 bytes that are no frame.
  bool _begun = false;

  void add(List<int> bytes) {
    _bytes.addAll(bytes);
    if (!_begun) {
      if (_bytes.length < 24) return;
      _bytes.removeRange(0, 24);
      _begun = true;
    }
    while (_bytes.length >= 9) {
      final end = 9 + (_bytes[0] << 16 | _bytes[1] << 8 | _bytes[2]);
      if (_bytes.length < end) return;
      _onFrame(
        _bytes[3],
        _bytes[5] << 24 | _bytes[6] << 16 | _bytes[7] << 8 | _bytes[8],
        _bytes.sublist(9, end),
      );
      _bytes.removeRange(0, end);
    }
  }
}

/// A server for both versions of HTTP, as far as [protocols] allows.
class _Server {
  _Server._(this._socket, this._limit) {
    _socket.listen(_serve, onError: (Object _) => refused++);
  }

  static Future<_Server> start({
    SecurityContext? tls,
    List<String> protocols = const ['h2', 'http/1.1'],
    int? limit,
  }) async => _Server._(
    await SecureServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
      // dart:io reads a server's protocols from its context, and not from what
      // `bind` is given.
      (tls ?? serviceTls())..setAlpnProtocols(protocols, true),
    ),
    limit,
  );

  /// How many questions it takes at once on one connection.
  final int? _limit;

  final SecureServerSocket _socket;
  int get port => _socket.port;

  /// The protocol of each connection, in the order they came.
  final List<String?> connections = [];

  /// How many handshakes the client broke off.
  int refused = 0;

  /// The paths that were asked for.
  final List<String> asked = [];

  /// What it does with the next requests, and answers when that is used up.
  final List<_Does> next = [];

  /// How long an answer takes.
  Duration takes = Duration.zero;

  /// How many frames it has sent to questions that were given up.
  int sentTooLate = 0;

  /// Whether it still sends anything on the connections it has.
  bool isSilent = false;

  final List<SecureSocket> _open = [];

  /// Completes as each connection is closed by the client.
  final List<Completer<void>> closed = [];

  void _serve(SecureSocket socket) {
    connections.add(socket.selectedProtocol);
    _open.add(socket);
    final ended = Completer<void>();
    closed.add(ended);
    void end() {
      if (!ended.isCompleted) ended.complete();
    }

    unawaited(socket.done.then((_) {}, onError: (Object _) {}));
    if (socket.selectedProtocol != 'h2') {
      socket.listen(
        (bytes) {
          asked.add(ascii.decode(bytes).split(' ')[1]);
          socket.write('HTTP/1.1 200 OK\r\ncontent-length: 3\r\n\r\nold');
        },
        onDone: end,
        onError: (Object _) => end(),
      );
      return;
    }
    final muted = StreamController<List<int>>();
    muted.stream.listen((bytes) {
      if (!isSilent) socket.add(bytes);
    }, onDone: socket.destroy);
    final incoming = StreamController<List<int>>();
    // What comes for a question once it is given up, by its stream.
    final late = <int, List<int>>{};
    final frames = _Frames((type, stream, payload) {
      if (type == 3) {
        if (late.remove(stream) case final frame?) {
          sentTooLate++;
          socket.add(frame);
        }
      }
      // An update of the window by nothing is a fault (RFC 9113, 6.9), and a
      // real server hangs up over it.
      if (type == 8 && payload.every((byte) => byte == 0)) socket.destroy();
    });
    socket.listen(
      (bytes) {
        incoming.add(bytes);
        frames.add(bytes);
      },
      onDone: () {
        end();
        incoming.close();
      },
      onError: (Object _) {
        end();
        incoming.close();
      },
    );
    final http = ServerTransportConnection.viaStreams(
      incoming.stream,
      muted.sink,
      settings: ServerSettings(concurrentStreamLimit: _limit),
    );
    http.incomingStreams.listen((stream) {
      stream.incomingMessages.listen((message) async {
        if (message is! HeadersStreamMessage) return;
        final path = ascii.decode(
          message.headers
              .firstWhere((h) => ascii.decode(h.name) == ':path')
              .value,
        );
        asked.add(path);
        void answer(int status, [Map<String, String> headers = const {}]) =>
            stream.sendHeaders([
              Header.ascii(':status', '$status'),
              for (final MapEntry(:key, :value) in headers.entries)
                Header.ascii(key, value),
            ]);
        const dns = {'content-type': 'application/dns-message'};
        switch (next.isEmpty ? _Does.answers : next.removeAt(0)) {
          case _Does.nothing:
            break;
          case _Does.breaksOff:
            socket.destroy();
          case _Does.saysGoodbye:
            // The client's first stream is number 1: none of them was seen to.
            socket.add(const [
              ...[0, 0, 8, 7, 0, 0, 0, 0, 0],
              ...[0, 0, 0, 0],
              ...[0, 0, 0, 0],
            ]);
          case _Does.stalls:
            answer(200, dns);
          case _Does.floods:
            answer(200, dns);
            for (var i = 0; i < 20; i++) {
              stream.sendData(List.filled(10000, 0));
            }
          case _Does.answersTooLate:
            // Its last frame, and nothing in it but the status, 200.
            late[stream.id] = [0, 0, 1, 1, 5, 0, 0, 0, stream.id, 0x88];
          case _Does.refusesWithPage:
            late[stream.id] = [0, 0, 0, 0, 1, 0, 0, 0, stream.id];
            // Not 404: that asks again, in the other form.
            answer(403, const {'content-type': 'text/html'});
            stream.sendData(ascii.encode('<p>no</p>'));
          case _Does.redirects:
            answer(302, {'location': path.replaceFirst('/q', '/new')});
            stream.sendData(ascii.encode('moved'));
          case _Does.answers:
            await Future<void>.delayed(takes);
            answer(200, const {'content-type': 'text/plain'});
            stream.sendData(ascii.encode('new'), endStream: true);
        }
      }, onError: (Object _) {});
    }, onError: (Object _) {});
  }

  Future<void> close() async {
    for (final socket in _open) {
      socket.destroy();
    }
    await _socket.close();
  }
}

void main() {
  late _Server server;
  late DohAdapter adapter;
  late Dio dio;

  /// Where each way to a service leads: to a port here, or into the void if it
  /// is null. Any other is refused.
  late Map<String, int?> network;

  /// The ways into the void that were tried, and those that were given up.
  late List<String> tried;
  late List<String> givenUp;

  Future<void> start({
    List<String> protocols = const ['h2', 'http/1.1'],
    Duration? idle,
    Duration? silence,
    int? limit,
  }) async {
    server = await _Server.start(protocols: protocols, limit: limit);
    addTearDown(server.close);
    network = {'dns.example': server.port};
    tried = [];
    givenUp = [];
    adapter = DohAdapter(
      race: DohRace(
        startConnect: (way, _) async {
          if (network[way] case final port?) {
            return Socket.startConnect(InternetAddress.loopbackIPv4, port);
          }
          if (!network.containsKey(way)) {
            throw const SocketException('no way there');
          }
          tried.add(way);
          return ConnectionTask.fromSocket(
            Completer<Socket>().future,
            () => givenUp.add(way),
          );
        },
        secure: (socket, {host, supportedProtocols}) => SecureSocket.secure(
          socket,
          host: host,
          context: trustsBoth,
          supportedProtocols: supportedProtocols,
        ),
      ),
      idle: idle,
      silence: silence,
    );
    dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
        responseType: ResponseType.plain,
      ),
    )..httpClientAdapter = adapter;
    addTearDown(() => dio.close(force: true));
  }

  /// A test that never goes through a proxy that this machine may have.
  void directTest(String description, Future<void> Function() body) => test(
    description,
    () => HttpOverrides.runZoned(
      body,
      findProxyFromEnvironment: (_, _) => 'DIRECT',
    ),
  );

  Future<String> ask([String path = '/q', String host = 'dns.example']) async =>
      (await dio.get<String>('https://$host$path')).data!;

  Future<void> ended(int connection) =>
      server.closed[connection].future.timeout(const Duration(seconds: 3));

  directTest('questions share one HTTP/2 connection: those that start it '
      'together, and those that come soon after', () async {
    await start();
    final answers = await Future.wait([
      for (var i = 0; i < 6; i++) ask('/q?$i'),
    ]);
    expect(answers, everyElement('new'));
    expect(server.asked.toSet(), {for (var i = 0; i < 6; i++) '/q?$i'});
    expect(await ask('/again'), 'new');
    expect(server.connections, ['h2']);
  });

  directTest('a service without HTTP/2 is asked over HTTP/1.1, and not offered '
      'HTTP/2 again until everything is forgotten', () async {
    await start(protocols: const ['http/1.1']);
    expect(await ask(), 'old');
    // The first was closed: it had been opened for HTTP/2.
    expect(server.connections, hasLength(2));
    expect(await ask(), 'old');
    expect(server.connections, hasLength(2), reason: 'and it is kept');
    adapter.forget();
    expect(await ask(), 'old');
    expect(server.connections, hasLength(3));
  });

  directTest('a certificate for another name never passes, whoever signed '
      'it', () async {
    await start();
    final impostor = await _Server.start(tls: impostorTls());
    addTearDown(impostor.close);
    network['dns.example'] = impostor.port;
    await expectLater(
      ask(),
      throwsA(
        isA<DioException>().having(
          (error) => error.type,
          'type',
          DioExceptionType.connectionError,
        ),
      ),
    );
    expect(impostor.asked, isEmpty);

    // The name of a built-in service leads to it, and an address does not.
    network = {'cloudflare-dns.com': impostor.port, '1.0.0.1': server.port};
    expect(await ask('/q', 'cloudflare-dns.com'), 'new');
    expect(impostor.asked, isEmpty);
  });

  directTest('a connection that breaks under a question, or a server that says '
      'goodbye, costs a new connection and no failure', () async {
    await start();
    expect(await ask(), 'new');
    for (final trouble in [_Does.breaksOff, _Does.saysGoodbye]) {
      server.next.add(trouble);
      final before = server.connections.length;
      expect(await ask('/$trouble'), 'new', reason: '$trouble');
      expect(server.asked.where((path) => path == '/$trouble'), hasLength(2));
      expect(server.connections, hasLength(before + 1));
    }
  });

  directTest('it is asked again once, not for ever', () async {
    await start();
    server.next.addAll(List.filled(5, _Does.breaksOff));
    await expectLater(ask(), throwsA(isA<DioException>()));
    expect(server.asked, hasLength(2));
  });

  directTest('a connection that falls silent is replaced under the question '
      'that waits', () async {
    await start(silence: const Duration(milliseconds: 100));
    expect(await ask(), 'new');
    server.isSilent = true;
    final answer = ask('/late');
    await ended(0);
    server.isSilent = false;
    expect(await answer, 'new');
    expect(server.connections, hasLength(2));
  });

  directTest('a service that takes its time is not taken for a silent '
      'one', () async {
    await start(silence: const Duration(milliseconds: 200));
    server.takes = const Duration(milliseconds: 900);
    expect(await ask(), 'new');
    expect(server.asked, hasLength(1));
    expect(server.connections, hasLength(1));
  });

  directTest('a connection closes once nobody has asked for a while', () async {
    await start(idle: const Duration(milliseconds: 100));
    expect(await ask(), 'new');
    await ended(0);
    expect(await ask(), 'new');
    expect(server.connections, hasLength(2));
  });

  directTest('one that was idle for longer by the clock is not used again, '
      'though its timer slept with the device', () async {
    var now = DateTime(2026, 12, 22);
    await withClock(Clock(() => now), () async {
      await start();
      expect(await ask(), 'new');
      now = now.add(const Duration(seconds: 3));
      expect(await ask(), 'new');
      expect(server.connections, hasLength(1));
      now = now.add(const Duration(seconds: 4));
      expect(await ask(), 'new');
      expect(server.connections, hasLength(2));
      await ended(0);
    });
  });

  for (final trouble in [_Does.nothing, _Does.stalls, _Does.floods]) {
    directTest('a question without a full answer (${trouble.name}) keeps no '
        'connection open', () async {
      await start(
        idle: const Duration(milliseconds: 100),
        silence: const Duration(milliseconds: 60),
      );
      server.next.add(trouble);
      final client = DohClient(
        transport: dio,
        timeout: const Duration(milliseconds: 400),
      );
      await expectLater(
        client.ask(Uri.parse('https://dns.example/q'), 'a.example'),
        throwsA(isA<DohFailure>()),
      );
      await ended(0);
    });
  }

  for (final trouble in [_Does.answersTooLate, _Does.refusesWithPage]) {
    directTest('what still comes for a question that was given up '
        '(${trouble.name}) costs nobody the connection', () async {
      // The other question lasts until the grace of the first is over.
      await start(silence: const Duration(milliseconds: 500));
      server
        ..next.add(trouble)
        ..takes = const Duration(milliseconds: 900);
      final givenUp = expectLater(
        DohClient(
          transport: dio,
          timeout: const Duration(milliseconds: 200),
        ).ask(Uri.parse('https://dns.example/q'), 'a.example'),
        throwsA(isA<DohFailure>()),
      );
      while (server.asked.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final other = ask('/other');
      await givenUp;
      expect(await other, 'new');
      expect(server.sentTooLate, 1);
      expect(await ask('/after'), 'new');
      expect(server.connections, hasLength(1));
      expect(server.asked.skip(1), ['/other', '/after']);
    });
  }

  directTest('a redirect is followed with one question, and one that comes to '
      'nothing keeps no connection open', () async {
    await start(idle: const Duration(milliseconds: 100));
    server.next.add(_Does.redirects);
    await expectLater(
      DohClient(transport: dio)
          .ask(Uri.parse('https://dns.example/q?of=me'), 'a.example'),
      throwsA(isA<DohFailure>()),
    );
    final [first, second, ...] = server.asked;
    expect(first, startsWith('/q?of=me&dns='));
    expect(second, first.replaceFirst('/q', '/new'));
    await ended(0);
  });

  directTest('a connection that takes no more questions finishes those it has, '
      'beside a new one', () async {
    await start(limit: 2, idle: const Duration(milliseconds: 100));
    // How many it takes comes with the first answer.
    expect(await ask(), 'new');
    server.takes = const Duration(milliseconds: 200);
    final answers = [ask('/1'), ask('/2')];
    while (server.asked.length < 3) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    answers.add(ask('/3'));
    expect(await Future.wait(answers), everyElement('new'));
    expect(server.asked, ['/q', '/1', '/2', '/3']);
    expect(server.connections, hasLength(2));
    await ended(0);
    await ended(1);
  });

  directTest('an address with a user name in it is asked over HTTP/1.1, which '
      'sends it', () async {
    await start();
    expect(await ask('/q', 'someone@dns.example'), 'old');
    expect(server.connections, ['http/1.1']);
  });

  directTest('other settings let go of the connection to the service that was '
      'in force', () async {
    await start(idle: const Duration(minutes: 1));
    final resolver = DohResolver(transport: dio);
    addTearDown(resolver.close);
    DohSettings asks(String host) => DohSettings(
      enabled: true,
      provider: DohProvider.custom,
      customUrl: 'https://$host/q',
    );
    resolver.apply(asks('dns.example'));
    await resolver.resolve('a.example');
    expect(server.connections, hasLength(1));
    resolver.apply(asks('other.example'));
    await ended(0);
  });

  directTest(
    'closed while it connects, it gives up every way at once',
    () async {
      await start();
      network = {'1.1.1.1': null, 'cloudflare-dns.com': null};
      final waiting = expectLater(
        ask('/q', 'cloudflare-dns.com'),
        throwsA(isA<DioException>()),
      );
      while (tried.length < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(givenUp, isEmpty);
      dio.close(force: true);
      await waiting.timeout(const Duration(seconds: 1));
      expect(givenUp, ['1.1.1.1', 'cloudflare-dns.com']);
    },
  );

  directTest('closed, it leaves no connection open, and asks nothing any '
      'more', () async {
    await start();
    expect(await ask(), 'new');
    server.next.add(_Does.nothing);
    final waiting = expectLater(ask(), throwsA(isA<DioException>()));
    while (server.asked.length < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    dio.close(force: true);
    await waiting;
    await ended(0);
    await expectLater(ask(), throwsA(isA<DioException>()));
    expect(server.connections, hasLength(1));
  });

  directTest('a question that was given up is not asked again', () async {
    await start();
    server.next.add(_Does.nothing);
    final request = CancelToken();
    final waiting = expectLater(
      dio.get<String>('https://dns.example/q', cancelToken: request),
      throwsA(isA<DioException>()),
    );
    while (server.asked.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    request.cancel();
    await waiting;
    adapter.forget();
    await ended(0);
    await pumpEventQueue();
    expect(server.connections, hasLength(1));
  });

  test('with a proxy in the environment it goes through that, over '
      'HTTP/1.1', () async {
    await start();
    final proxied = Completer<String>();
    final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(proxy.close);
    proxy.listen((socket) {
      socket.listen((bytes) {
        proxied.complete(ascii.decode(bytes).split('\r\n').first);
        socket.destroy();
      });
    });
    await HttpOverrides.runZoned(
      () => expectLater(ask(), throwsA(isA<DioException>())),
      findProxyFromEnvironment: (_, _) => 'PROXY 127.0.0.1:${proxy.port}',
    );
    expect(await proxied.future, startsWith('CONNECT dns.example:443'));
    expect(server.connections, isEmpty);
  });
}
