// Where the proxy's server runs, and what the app may ask of it when.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/data/proxy/proxy_isolate.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';

import 'origin.dart';

/// The site of a host, by what an object says of it, as the app's list does.
final class Sites {
  const Sites(this.suffix);

  final String suffix;

  String siteOf(String host) => host.endsWith(suffix) ? suffix : host;
}

/// Reads [address] in an isolate of its own, and leaves the answer's status in
/// the file [done].
Future<void> readElsewhere((String address, String done) of) async {
  final (address, done) = of;
  final got = await fetch(address);
  File('$done.new')
    ..writeAsStringSync('${got.status}')
    ..renameSync(done);
}

/// An app that starts the proxy, says where it listens, and ends when it is
/// told to.
Future<void> shortLivedApp(SendPort test) async {
  final proxy = LocalProxyService();
  await proxy.startServer();
  final end = ReceivePort();
  test.send((proxy.serveM3u8('#EXTM3U\n'), end.sendPort));
  await end.first;
  Isolate.exit();
}

ProxyServer neverMade() {
  while (true) {}
}

/// An app that ends while its proxy starts. [ended] hears when the proxy's
/// isolate has.
Future<void> appThatLeaves((SendPort started, SendPort ended) of) async {
  final (started, ended) = of;
  unawaited(ProxyIsolate(onDown: () {}).start(_slowly(started, ended)));
}

/// Makes a server once the app that wants it has gone.
ProxyServer Function() _slowly(SendPort started, SendPort ended) => () {
  Isolate.current.addOnExitListener(ended);
  started.send(null);
  sleep(const Duration(milliseconds: 500));
  return ProxyServer(token: 't');
};

/// Lets `a.site.test` set a cookie for its whole site in session [id], and
/// gives what goes to [host].
ProxyCall<String> cookieFor(String host, {required String id}) => (server) {
  final jar = server.sessions.find(id)!.jar
    ..store(Uri.parse('https://a.site.test/'), ['a=1; Domain=site.test']);
  return jar.header(Uri.parse('https://$host/'));
};

/// The server finds that [server] takes one request at a time, or that it
/// doesn't.
ProxyCall<void> finds(String server, {required bool isSo}) =>
    (proxy) => proxy.onHabit!(server, ServerHabit.oneAtATime, isSo: isSo);

/// Whether a.test, b.test and c.test get one request at a time.
List<bool> takesOne(ProxyServer server) => [
  for (final host in ['a', 'b', 'c'])
    server.debugSingle.takesOne(Uri.parse('http://$host.test/')),
];

/// Never comes back, and says at [ended] when its isolate has ended.
ProxyCall<void> hangs(SendPort ended) => (_) {
  Isolate.current.addOnExitListener(ended);
  while (true) {}
};

void main() {
  late LocalProxyService proxy;

  setUp(() => proxy = LocalProxyService());
  tearDown(() => proxy.shutdown());

  test('the proxy answers while the calling isolate is blocked', () async {
    final folder = Directory.systemTemp.createTempSync('sky-proxy');
    addTearDown(() => folder.deleteSync(recursive: true));
    final done = File('${folder.path}/done');
    await proxy.startServer();
    final reader = await Isolate.spawn(readElsewhere, (
      proxy.serveM3u8('#EXTM3U\n'),
      done.path,
    ));
    addTearDown(() => reader.kill(priority: Isolate.immediate));
    // From here on nothing else runs on this isolate: no timer, no socket.
    for (var i = 0; i < 400 && !done.existsSync(); i++) {
      sleep(const Duration(milliseconds: 50));
    }
    expect(done.readAsStringSync(), '200');
    expect(await proxy.debugAsk((_) => Isolate.current.debugName), 'sky-proxy');
  });

  test('a cold call never hands out port 0', () async {
    expect(proxy.port, 0);
    expect(() => proxy.getProxyUrl('https://cdn.test/a.ts'), throwsStateError);
    expect(() => proxy.serveM3u8('#EXTM3U\n'), throwsStateError);
    await expectLater(
      proxy.openSession(
        ProxySessionSpec(source: Uri.parse('https://cdn.test/a.ts')),
      ),
      throwsStateError,
    );
    expect(await proxy.stats(), isNull);
    expect(proxy.debugStarts, 0);

    await proxy.startServer();
    expect(proxy.port, isNot(0));
    final address = Uri.parse(proxy.getProxyUrl('https://cdn.test/a.ts'));
    expect(address.port, proxy.port);
  });

  test('all who ask while it starts share the one start', () async {
    await Future.wait([
      for (var i = 0; i < 4; i++) ...[
        proxy.startServer(),
        proxy.ensureStarted(verify: true),
      ],
    ]);
    expect(proxy.port, isNot(0));
    expect(proxy.debugStarts, 1);
  });

  test('what the proxy finds out about a server is heard, and every later one '
      'is told', () async {
    final heard = <(String, ServerHabit, bool)>[];
    proxy.onHabit = (server, habit, {required isSo}) =>
        heard.add((server, habit, isSo));
    await proxy.startServer();
    await proxy.debugAsk(finds('a.test:80', isSo: true));
    await proxy.debugAsk(finds('b.test:80', isSo: true));
    await proxy.debugAsk(finds('b.test:80', isSo: false));
    expect(heard, [
      ('a.test:80', ServerHabit.oneAtATime, true),
      ('b.test:80', ServerHabit.oneAtATime, true),
      ('b.test:80', ServerHabit.oneAtATime, false),
    ]);
    // What was known before counts less than what was seen since.
    proxy.knows({
      for (final host in ['b', 'c'])
        serverKeyOf('$host.test:80'): {ServerHabit.oneAtATime},
    });
    expect(await proxy.debugAsk(takesOne), [true, false, true]);
    await proxy.shutdown();
    await proxy.startServer();
    expect(await proxy.debugAsk(takesOne), [true, false, true]);
  });

  test('an inline playlist is there as soon as its address is', () async {
    await proxy.startServer();
    // All in one moment, and of one length.
    final addresses = [
      for (var i = 0; i < 8; i++) proxy.serveM3u8('#EXTM3U\n#$i\n'),
    ];
    final got = await Future.wait(addresses.map(fetch));
    expect(got.map((g) => g.body), [
      for (var i = 0; i < 8; i++) '#EXTM3U\n#$i\n',
    ]);
  });

  test('a session is opened, found by its address, and ended', () async {
    final origin = await Origin.start((request, _) => answer(request, 'x'));
    addTearDown(origin.close);
    await proxy.startServer();
    final source = Uri.parse(origin.url('/a.ts'));
    final session = await proxy.openSession(
      ProxySessionSpec(source: source, headers: const {'Referer': 'r'}),
    );
    final address = session.of(source);
    expect((await fetch('$address')).body, 'x');
    expect(origin.seen.single.headers['referer'], 'r');

    expect(proxy.sessionIdOf(address), session.sessionId);
    expect(proxy.sessionIdOf(source), isNull);
    final other = LocalProxyService();
    addTearDown(other.shutdown);
    expect(other.sessionIdOf(address), isNull);

    proxy.closeSession(session.sessionId);
    expect((await fetch('$address')).status, 410);
  });

  test('shutdown ends it, and the next start is a new one', () async {
    await proxy.startServer();
    final address = proxy.serveM3u8('#EXTM3U\n');
    await proxy.shutdown();
    expect(proxy.port, 0);
    await expectLater(fetch(address), throwsA(isA<SocketException>()));
    expect(() => proxy.serveM3u8('#EXTM3U\n'), throwsStateError);
    // What nobody hears any more does no harm.
    proxy
      ..closeSession('gone')
      ..configureDns(const DohSettings(enabled: true));

    await proxy.startServer();
    expect(proxy.port, isNot(0));
    expect(proxy.debugStarts, 2);
  });

  test('a shutdown during a start ends that one', () async {
    final starting = proxy.startServer();
    await proxy.shutdown();
    await starting;
    expect(proxy.port, 0);
    expect(() => proxy.serveM3u8('#EXTM3U\n'), throwsStateError);
  });

  test('one that cannot listen stays cold, and only ensureStarted says '
      'so', () async {
    // An address on no interface of this machine (TEST-NET-1, RFC 5737).
    final cold = LocalProxyService(bindAddress: InternetAddress('192.0.2.1'));
    addTearDown(cold.shutdown);
    await cold.startServer();
    expect(cold.port, 0);
    await expectLater(cold.ensureStarted(), throwsStateError);
    await expectLater(cold.ensureStarted(verify: true), throwsStateError);
    expect(cold.debugStarts, 3);
  });

  test('the counters come back', () async {
    await proxy.startServer();
    await fetch(proxy.serveM3u8('#EXTM3U\n'));
    final stats = (await proxy.stats())!;
    expect(stats.port, proxy.port);
    expect(stats.requests, 1);
  });

  group('the settings', () {
    const dns = DohSettings(
      enabled: true,
      provider: DohProvider.custom,
      customUrl: 'http://127.0.0.1:1/dns-query',
    );
    // Asks the settings of the server that runs.
    Future<(DohSettings, String)> asked() async => (
      await proxy.debugAsk((server) => server.debugDns),
      await proxy.debugAsk((server) => server.siteOf('cdn.site.test')),
    );

    test('given before the start are the ones it starts with', () async {
      proxy
        ..configureDns(dns)
        ..configureSites(const Sites('site.test').siteOf);
      expect(proxy.debugStarts, 0);
      await proxy.startServer();
      expect(await asked(), (dns, 'site.test'));
    });

    test('given while it starts get there', () async {
      final starting = proxy.startServer();
      proxy
        ..configureDns(dns)
        ..configureSites(const Sites('site.test').siteOf);
      await starting;
      expect(await asked(), (dns, 'site.test'));
    });

    test('given while it runs get there, and hold for the next one', () async {
      await proxy.startServer();
      expect(await asked(), (const DohSettings(), 'cdn.site.test'));
      proxy
        ..configureDns(dns)
        ..configureSites(const Sites('site.test').siteOf);
      expect(await asked(), (dns, 'site.test'));
      await proxy.shutdown();
      await proxy.startServer();
      expect(await asked(), (dns, 'site.test'));
    });

    test('a list of sites that comes later holds for the sessions there '
        'are', () async {
      await proxy.startServer();
      final session = await proxy.openSession(
        ProxySessionSpec(source: Uri.parse('https://a.site.test/')),
      );
      final id = session.sessionId;
      Future<String> goesTo(String host) =>
          proxy.debugAsk(cookieFor(host, id: id));
      expect(await goesTo('b.site.test'), '');
      proxy.configureSites(const Sites('site.test').siteOf);
      expect(await goesTo('b.site.test'), 'a=1');
      expect(await goesTo('b.other.test'), '');
    });
  });

  group('when something goes wrong', () {
    test('a listener that is lost is found and opened again', () async {
      await proxy.startServer();
      final port = proxy.port;
      final address = proxy.serveM3u8('#EXTM3U\n');
      await proxy.debugAsk((server) => server.debugDropListener());
      await proxy.ensureStarted(verify: true);
      expect(proxy.port, port);
      expect((await fetch(address)).status, 200);
      expect(proxy.debugStarts, 1);
    });

    test('an isolate that dies is replaced at the next start', () async {
      await proxy.startServer();
      final dying = proxy.debugAsk((_) => Isolate.exit());
      await expectLater(dying, throwsStateError);
      expect(proxy.port, 0);
      expect(() => proxy.serveM3u8('#EXTM3U\n'), throwsStateError);
      await proxy.ensureStarted(verify: true);
      expect((await fetch(proxy.serveM3u8('#EXTM3U\n'))).status, 200);
      expect(proxy.debugStarts, 2);
    });

    test('an isolate that is only busy keeps its streams', () async {
      final busy = LocalProxyService(patience: const Duration(seconds: 2));
      addTearDown(busy.shutdown);
      await busy.startServer();
      final address = busy.serveM3u8('#EXTM3U\n');
      busy.debugAsk((_) => sleep(const Duration(seconds: 3))).ignore();
      await busy.ensureStarted(verify: true);
      expect((await fetch(address)).status, 200);
      expect(busy.debugStarts, 1);
    });

    test('an isolate that hangs is ended, and replaced', () async {
      final hung = LocalProxyService(patience: const Duration(seconds: 2));
      addTearDown(hung.shutdown);
      await hung.startServer();
      final ended = ReceivePort();
      addTearDown(ended.close);
      hung.debugAsk(hangs(ended.sendPort)).ignore();
      await hung.ensureStarted(verify: true);
      expect((await fetch(hung.serveM3u8('#EXTM3U\n'))).status, 200);
      expect(hung.debugStarts, 2);
      await ended.first.timeout(const Duration(seconds: 10));
    });

    test('a call that fails says so, by its type alone, and the proxy goes '
        'on', () async {
      await proxy.startServer();
      final failing = proxy.debugAsk<int>(
        (_) => throw const FormatException('https://secret.test/?t=1'),
      );
      await expectLater(
        failing,
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('FormatException'), isNot(contains('secret'))),
          ),
        ),
      );
      // Nobody caught this one.
      await proxy.debugAsk((_) {
        unawaited(Future(() => throw const FormatException()));
      });
      expect((await fetch(proxy.serveM3u8('#EXTM3U\n'))).status, 200);
      expect(proxy.debugStarts, 1);
    });

    test('a slow call holds up none that comes after it', () async {
      await proxy.startServer();
      var slowIsDone = false;
      final slow = proxy
          .debugAsk((_) => Future<void>.delayed(const Duration(seconds: 2)))
          .then((_) => slowIsDone = true);
      expect((await fetch(proxy.serveM3u8('#EXTM3U\n'))).status, 200);
      expect((await proxy.stats())!.requests, 1);
      expect(slowIsDone, isFalse);
      await slow;
    });

    test('a session that is opened too late is closed again', () async {
      await proxy.startServer();
      // Longer than anybody waits for an answer.
      proxy.debugAsk((_) => sleep(const Duration(milliseconds: 5500))).ignore();
      await expectLater(
        proxy.openSession(
          ProxySessionSpec(source: Uri.parse('https://cdn.test/a.ts')),
        ),
        throwsStateError,
      );
      expect((await proxy.stats())!.sessions, 0);
    });

    test('an isolate that never says it is up is given up', () async {
      var downs = 0;
      final silent = ProxyIsolate(
        onDown: () => downs++,
        patience: const Duration(milliseconds: 300),
      );
      expect(await silent.start(neverMade), 0);
      await expectLater(silent.ask((server) => server.port), throwsStateError);
      await silent.stop();
      expect(downs, 0);
    });

    test('one that answers no more is given up', () async {
      final host = ProxyIsolate(
        onDown: () {},
        patience: const Duration(milliseconds: 500),
      );
      addTearDown(host.stop);
      expect(await host.start(() => ProxyServer(token: 't')), isNot(0));
      final never = host.ask((_) => Completer<void>().future);
      await expectLater(never, throwsStateError);
      expect(await host.ask((server) => server.port), isNot(0));
    });
  });

  test("the proxy ends with the app's isolate also while it starts", () async {
    final started = ReceivePort();
    final ended = ReceivePort();
    addTearDown(started.close);
    addTearDown(ended.close);
    final app = await Isolate.spawn(appThatLeaves, (
      started.sendPort,
      ended.sendPort,
    ));
    await started.first;
    app.kill(priority: Isolate.immediate);
    // The test's own limit ends this wait.
    await ended.first;
  });

  test("the proxy ends with the app's isolate", () async {
    final messages = ReceivePort();
    addTearDown(messages.close);
    await Isolate.spawn(shortLivedApp, messages.sendPort);
    final (address, end) = await messages.first as (String, SendPort);
    expect((await fetch(address)).status, 200);
    end.send(null);
    // Until then its port takes connections. The test's own limit ends this.
    var gone = false;
    while (!gone) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      try {
        await fetch(address);
      } on IOException {
        gone = true;
      }
    }
  });

  test(
    'with a client factory the server runs on the calling isolate',
    () async {
      var built = 0;
      final here = LocalProxyService(
        httpClientFactory: () {
          built++;
          return HttpClient();
        },
      );
      addTearDown(here.shutdown);
      final origin = await Origin.start((request, _) => answer(request, 'x'));
      addTearDown(origin.close);
      await here.startServer();
      final got = await fetch(here.getProxyUrl(origin.url('/a.ts')));
      expect(got.body, 'x');
      expect(built, 1);
      expect(
        await here.debugAsk((_) => Isolate.current.debugName),
        Isolate.current.debugName,
      );
    },
  );
}
