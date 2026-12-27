// The proxy's server with DNS over HTTPS: real connections on loopback, a small
// service, and a stand-in for the system's DNS. No name leaves the Mac.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';

import 'origin.dart';

const _token = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

/// What dart:io does without a stand-in.
final class _DartIo extends IOOverrides {}

void main() {
  late Origin origin;
  late HttpServer service;

  /// What the service knows and what the system's DNS knows, and what each was
  /// asked.
  late Map<String, String> serviceKnows, systemKnows;
  late List<String> serviceAsked, systemAsked;

  DohSettings on() => DohSettings(
    enabled: true,
    provider: DohProvider.custom,
    customUrl: 'http://127.0.0.1:${service.port}/dns-query',
  );

  /// A service that speaks JSON alone: the standard form, which is asked first,
  /// gets a 400.
  void tell(HttpRequest request) {
    final name = request.uri.queryParameters['name'];
    if (name == null) {
      request.response.statusCode = HttpStatus.badRequest;
      unawaited(request.response.close());
      return;
    }
    serviceAsked.add(name);
    final address = serviceKnows[name];
    request.response
      ..headers.contentType = ContentType('application', 'dns-json')
      ..write(
        jsonEncode({
          'Status': address == null ? 3 : 0,
          if (address != null)
            'Answer': [
              {'name': name, 'type': 1, 'TTL': 60, 'data': address},
            ],
        }),
      );
    unawaited(request.response.close());
  }

  setUp(() async {
    serviceKnows = {'media.test': '127.0.0.1'};
    systemKnows = {'media.test': '127.0.0.1'};
    serviceAsked = [];
    systemAsked = [];
    origin = await Origin.start((request, _) => answer(request, 'x'));
    service = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen(tell);
    addTearDown(origin.close);
    addTearDown(() => service.close(force: true));
  });

  Future<ConnectionTask<Socket>> connect(
    dynamic host,
    int port, {
    dynamic sourceAddress,
    int sourcePort = 0,
  }) async {
    var to = host is InternetAddress ? host.address : '$host';
    if (InternetAddress.tryParse(to) == null) {
      systemAsked.add(to);
      to = systemKnows[to] ?? (throw const SocketException('unknown host'));
    }
    return _DartIo().socketStartConnect(to, port);
  }

  /// A test with a server of its own, all of whose connections go through
  /// [connect].
  void serverTest(
    String name,
    Future<void> Function(ProxyServer server) body, {
    bool startsOn = false,
  }) => test(
    name,
    () => IOOverrides.runZoned(() async {
      final server = ProxyServer(
        token: _token,
        dns: startsOn ? on() : const DohSettings(),
      );
      addTearDown(server.close);
      await server.bind();
      await body(server);
    }, socketStartConnect: connect),
  );

  Future<int> get(
    ProxyServer server, {
    String host = 'media.test',
    String path = '/a.ts',
  }) async {
    final got = await fetch(
      facadeAddress(
        port: server.port,
        token: _token,
        target: 'http://$host:${origin.port}$path',
      ),
    );
    return got.status;
  }

  serverTest(
    'a host that only the service knows is reached, and asked by its '
    'name',
    startsOn: true,
    (server) async {
      systemKnows.clear();
      expect(await get(server), 200);
      expect(origin.seen.single.headers['host'], 'media.test:${origin.port}');
      expect(serviceAsked, ['media.test']);
      expect(systemAsked, isEmpty);
    },
  );

  serverTest('many connections to a host cost one question', startsOn: true, (
    server,
  ) async {
    for (var i = 0; i < 2; i++) {
      await Future.wait([for (var j = 0; j < 4; j++) get(server)]);
    }
    expect(serviceAsked, ['media.test']);
  });

  serverTest('a change counts from the next request on, also for a host that '
      'has a connection', (server) async {
    expect(await get(server), 200);
    expect(await get(server), 200);
    expect((serviceAsked.length, systemAsked.length), (0, 1));

    server.setDns(on());
    expect(await get(server), 200);
    expect((serviceAsked.length, systemAsked.length), (1, 1));
    // The same once more is no change.
    server.setDns(on());
    expect(await get(server), 200);
    expect((serviceAsked.length, systemAsked.length), (1, 1));

    server.setDns(const DohSettings());
    expect(await get(server), 200);
    expect((serviceAsked.length, systemAsked.length), (1, 2));
    // What the service said before the change is forgotten.
    server.setDns(on());
    expect(await get(server), 200);
    expect((serviceAsked.length, systemAsked.length), (2, 2));
  });

  serverTest('a change does not touch what is under way, a redirect '
      'included', (server) async {
    final asked = Completer<void>();
    final changed = Completer<void>();
    final site = await Origin.start((request, _) async {
      if (request.uri.path == '/film.ts') {
        request.response
          ..bufferOutput = false
          ..contentLength = 2
          ..write('1');
        await changed.future;
        request.response.write('2');
      } else if (request.uri.path == '/there.ts') {
        answer(request, 'there');
      } else {
        asked.complete();
        await changed.future;
        request.response
          ..statusCode = 302
          ..headers.set('location', '/there.ts');
      }
    });
    addTearDown(site.close);
    String at(String path) => facadeAddress(
      port: server.port,
      token: _token,
      target: 'http://media.test:${site.port}$path',
    );
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final film = await (await client.getUrl(Uri.parse(at('/film.ts')))).close();
    final redirected = fetch(at('/here.ts'));
    await asked.future;
    server
      ..setDns(on())
      ..setDns(const DohSettings());
    changed.complete();
    expect(await film.transform(utf8.decoder).join(), '12');
    expect((await redirected).body, 'there');
  });

  serverTest('a service that is down costs no stream', startsOn: true, (
    server,
  ) async {
    await service.close(force: true);
    expect(await get(server), 200);
    expect(systemAsked, ['media.test']);
  });

  serverTest(
    'a blocked host is a 502, and nothing connects to this device in '
    'its place',
    startsOn: true,
    (server) async {
      serviceKnows['media.test'] = '0.0.0.0';
      expect(await get(server), 502);
      expect(systemAsked, isEmpty);
      expect(origin.seen, isEmpty);
    },
  );

  serverTest("TLS names the host at the service's address", startsOn: true, (
    server,
  ) async {
    final hello = Completer<String>();
    final site = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(site.close);
    site.listen((socket) {
      socket.listen((bytes) {
        if (!hello.isCompleted) hello.complete(latin1.decode(bytes));
        socket.destroy();
      }, onError: (Object _) {});
    });
    final got = await fetch(
      facadeAddress(
        port: server.port,
        token: _token,
        target: 'https://media.test:${site.port}/a.ts',
      ),
    );
    expect(got.status, 502);
    expect(await hello.future, contains('media.test'));
    expect(systemAsked, isEmpty);
  });

  serverTest('close lets go of every connection, those from before a change '
      'too', (server) async {
    final site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => site.close(force: true));
    site.listen((request) {
      answer(request, 'x');
      unawaited(request.response.close());
    });
    for (final settings in [const DohSettings(), on()]) {
      server.setDns(settings);
      await fetch(
        facadeAddress(
          port: server.port,
          token: _token,
          target: 'http://media.test:${site.port}/a.ts',
        ),
      );
    }
    expect(site.connectionsInfo().total, 2);
    await server.close();
    final limit = Stopwatch()..start();
    while (site.connectionsInfo().total > 0) {
      expect(limit.elapsed, lessThan(const Duration(seconds: 10)));
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
}
