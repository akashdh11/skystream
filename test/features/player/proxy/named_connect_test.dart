// Where the proxy's connections go when a host has IPv6 and nothing comes over
// it. The first group has a network and a time of its own: nothing there waits
// or leaves the Mac. The second has real servers on ::1 and 127.0.0.1.
import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/named_connect.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';
import 'package:skystream/features/player/data/proxy/proxy_session.dart';

import 'fake_connections.dart';
import 'origin.dart' show fetch;
import 'raw_origin.dart';

const _s = Duration(seconds: 1);

void main() {
  group('a host', () {
    /// The IPv4 address of site.test.
    const four = '198.51.100.7';

    late FakeNet net;

    /// The IPv4 addresses that the system knows, and whose it was asked for.
    late Map<String, List<String>> ipv4;
    late List<String> lookedUp;

    late NamedConnections connections;

    setUp(() {
      net = FakeNet()
        ..overIPv6.add('site.test')
        ..reachable.addAll({'site.test': true, four: true});
      ipv4 = {
        'site.test': [four],
      };
      lookedUp = [];
      connections = NamedConnections(
        startConnect: net.startConnect,
        secure: net.secure,
        lookup: (host) async {
          lookedUp.add(host);
          return [
            for (final address
                in ipv4[host] ?? (throw const SocketException('No address')))
              InternetAddress(address),
          ];
        },
      );
    });

    /// Opens a connection for [address], and gives what it ends in after [time]:
    /// the socket, the error, or null while it isn't there yet.
    Object? open(
      FakeAsync async,
      String address, {
      Duration time = Duration.zero,
    }) {
      Object? result;
      unawaited(
        connections
            .open(Uri.parse(address), null, null)
            .then((task) => task.socket)
            .then<void>(
              (socket) => result = socket,
              onError: (Object error) => result = error,
            ),
      );
      async
        ..flushMicrotasks()
        ..elapse(time);
      return result;
    }

    /// The connection for http://site.test/, which its client reads from now on.
    Socket reads(FakeAsync async) =>
        (open(async, 'http://site.test/') as Socket)..listen(null);

    group('whose TLS says nothing over IPv6', () {
      setUp(() => net.handshakes['site.test:443'] = null);

      test(
        'is asked over IPv4 beside it after five seconds, and at once for ten '
        'minutes from then on',
        () {
          fakeAsync((async) {
            expect(
              open(async, 'https://site.test/', time: _s * 5 - _s * 0.001),
              isNull,
            );
            expect(net.started(), ['site.test:443']);
            expect(lookedUp, isEmpty);

            final made =
                open(async, 'https://site.test/', time: _s * 5) as Made;
            expect((made.to, made.secured), ('$four:443', 'site.test'));
            net.started();

            async.elapse(const Duration(minutes: 9));
            open(async, 'https://SITE.test/');
            open(async, 'http://site.test/');
            expect(net.started(), ['$four:443', '$four:80']);

            // Then IPv6 has its turn again.
            async.elapse(const Duration(minutes: 1));
            net.handshakes.clear();
            expect(
              (open(async, 'https://site.test/') as Made).to,
              'site.test:443',
            );
            expect(net.started(), ['site.test:443']);
          });
        },
      );

      test('stays with IPv4 once that was through, however slow it is '
          'there', () {
        fakeAsync((async) {
          // Longer than a client waits.
          net.handshakes['$four:443'] = _s * 8;
          expect(open(async, 'https://site.test/', time: _s * 10), isNull);
          net.started();
          open(async, 'https://site.test/');
          expect(net.started(), ['site.test:443']);
          // Until that one is through over IPv4 too.
          async.elapse(_s * 13);
          net.started();
          for (var i = 0; i < 3; i++) {
            final made = open(async, 'https://site.test/', time: _s * 8);
            expect((made! as Made).to, '$four:443');
            expect(net.started(), ['$four:443']);
          }
        });
      });

      test('gets IPv6 again where IPv4 takes no connection any more', () {
        fakeAsync((async) {
          open(async, 'https://site.test/', time: _s * 5);
          net.started();
          net.reachable[four] = false;
          net.handshakes.clear();
          for (final to in [
            ['$four:443', 'site.test:443'],
            ['site.test:443'],
          ]) {
            expect(open(async, 'https://site.test/'), isA<Made>());
            expect(net.started(), to);
          }
        });
      });

      test(
        'is left as it was without an IPv4 address, or with one that takes no '
        'connection',
        () {
          fakeAsync((async) {
            for (final has in [
              () => ipv4.clear(),
              () => ipv4['site.test'] = [],
              () => net.reachable[four] = false,
              () => net.reachable.remove(four),
            ]) {
              ipv4['site.test'] = [four];
              has();
              net.handshakes['site.test:443'] = _s * 9;
              final made = open(async, 'https://site.test/', time: _s * 9);
              expect((made! as Made).to, 'site.test:443');
              net.started();
              open(async, 'https://site.test/');
              expect(net.started(), ['site.test:443']);
              async.elapse(_s * 20);
              net.started();
            }
          });
        },
      );

      test('is reached at the next address where the first is silent', () {
        fakeAsync((async) {
          ipv4['site.test'] = ['203.0.113.9', four];
          final made = open(
            async,
            'https://site.test/',
            time: const Duration(milliseconds: 6500),
          );
          expect((made! as Made).to, '$four:443');
          expect(net.tries[1].cancelled, isTrue);
        });
      });

      test('gets IPv6 first again where neither gets through', () {
        fakeAsync((async) {
          net.handshakes['$four:443'] = null;
          for (var i = 0; i < 2; i++) {
            expect(open(async, 'https://site.test/', time: _s * 60), isNull);
            expect(net.started(), ['site.test:443', '$four:443']);
          }
        });
      });

      test('has its first error when both fail', () {
        fakeAsync((async) {
          net
            ..handshakes['site.test:443'] = _s * 7
            ..badTls.add('site.test');
          expect(
            open(async, 'https://site.test/', time: _s * 7),
            isA<HandshakeException>(),
          );
          net
            ..badTls.clear()
            ..handshakes.clear()
            ..started();
          open(async, 'https://site.test/');
          expect(net.started(), ['site.test:443']);
        });
      });

      test('is forgotten with the network', () {
        fakeAsync((async) {
          open(async, 'https://site.test/', time: _s * 5);
          net.started();
          connections.forget();
          open(async, 'https://site.test/');
          expect(net.started(), ['site.test:443']);
        });
      });

      test('leaves no connection behind when nobody waits any more', () {
        fakeAsync((async) {
          net.reachable.remove(four);
          Object? result;
          unawaited(
            connections
                .open(Uri.parse('https://site.test/'), null, null)
                .then((task) {
                  Timer(_s * 6, task.cancel);
                  return task.socket;
                })
                .then<void>((_) {}, onError: (Object error) => result = error),
          );
          async.elapse(_s * 6);
          expect(result, isA<SocketException>());
          expect(net.tries.last.to, '$four:443');
          expect(net.tries.last.cancelled, isTrue);
          net.started();

          // Before that nobody is even asked for an address.
          lookedUp.clear();
          unawaited(
            connections
                .open(Uri.parse('https://site.test/'), null, null)
                .then((task) {
                  Timer(_s, task.cancel);
                  return task.socket;
                })
                .then<void>((_) {}, onError: (Object _) {}),
          );
          async.elapse(_s * 20);
          expect(net.started(), ['site.test:443']);
          expect(lookedUp, isEmpty);
        });
      });
    });

    test('that is only slow with TLS over IPv6 is reached there, and stays '
        'there', () {
      fakeAsync((async) {
        net.handshakes.addAll({'site.test:443': _s * 8, '$four:443': _s * 8});
        for (var i = 0; i < 2; i++) {
          final made = open(async, 'https://site.test/', time: _s * 8);
          expect((made! as Made).to, 'site.test:443');
          async.elapse(_s * 8);
          final [_, other] = net.tries;
          expect(other.to, '$four:443');
          expect(other.made!.destroyed, isTrue);
          net.started();
        }

        // What still connects over IPv4 ends at once.
        net.reachable.remove(four);
        net.handshakes['site.test:443'] = _s * 6;
        final made = open(async, 'https://site.test/', time: _s * 6);
        expect((made! as Made).to, 'site.test:443');
        expect(net.tries.last.to, '$four:443');
        expect(net.tries.last.cancelled, isTrue);
        net.started();
        open(async, 'https://site.test/');
        expect(net.started(), ['site.test:443']);
      });
    });

    group('that says nothing over IPv6 without TLS', () {
      test('keeps that connection, and gets the next one over IPv4 after seven '
          'seconds, for ten minutes', () {
        fakeAsync((async) {
          final heard = <int>[];
          (open(async, 'http://site.test/') as Socket).listen(heard.addAll);
          final [silent] = net.tries;
          async.elapse(_s * 7 - _s * 0.001);
          reads(async).destroy();
          expect(net.started(), ['site.test:80', 'site.test:80']);

          async.elapse(_s * 0.001);
          expect(net.started(), isEmpty);
          expect(lookedUp, isEmpty);
          expect(reads(async).remoteAddress.address, four);
          expect(net.started(), ['$four:80']);

          // It was only slow. Nothing of its answer is lost, and the host stays
          // with IPv4 all the same.
          async.elapse(_s * 8);
          silent.made!.says();
          async.flushMicrotasks();
          expect(heard, hasLength(1));
          expect(silent.made!.destroyed, isFalse);
          open(async, 'https://site.test/');
          expect(net.started(), ['$four:443']);

          async.elapse(const Duration(minutes: 10));
          reads(async);
          expect(net.started(), ['site.test:80']);
        });
      });

      test('but after six seconds is only slow', () {
        fakeAsync((async) {
          reads(async);
          final made = net.tries.single.made!;
          async.elapse(_s * 6);
          made.says();
          async.elapse(const Duration(minutes: 1));
          expect(made.destroyed, isFalse);
          reads(async);
          expect(net.started(), ['site.test:80', 'site.test:80']);
        });
      });

      test('has to do so twice where it has spoken before', () {
        fakeAsync((async) {
          reads(async);
          net.tries.single.made!.says();
          async.flushMicrotasks();
          net.started();
          for (final to in ['site.test:80', 'site.test:80', '$four:80']) {
            reads(async);
            expect(net.started(), [to]);
            async.elapse(_s * 7);
          }
        });
      });

      test('gets IPv6 again where IPv4 takes no connection', () {
        fakeAsync((async) {
          for (final has in [false, null]) {
            net.reachable[four] = true;
            connections.forget();
            has == null
                ? net.reachable.remove(four)
                : net.reachable[four] = has;
            reads(async);
            async.elapse(_s * 7);
            net.started();
            expect(
              open(async, 'http://site.test/', time: _s * 3),
              isA<Socket>(),
            );
            expect(net.started(), ['$four:80', 'site.test:80']);
            open(async, 'http://site.test/');
            expect(net.started(), ['site.test:80']);
          }
        });
      });

      test('is none where its client has ended the connection', () {
        fakeAsync((async) {
          reads(async).destroy();
          expect(net.tries.single.made!.destroyed, isTrue);
          async.elapse(const Duration(minutes: 1));
          reads(async);
          expect(net.started(), ['site.test:80', 'site.test:80']);
        });
      });
    });

    test('that is reached over IPv4, or by its number, has nothing else', () {
      fakeAsync((async) {
        net.overIPv6.clear();
        net.reachable.addAll({'::1': true});
        net.handshakes.addAll({'site.test:443': null, '::1:443': null});
        for (final host in ['site.test', '[::1]']) {
          expect(open(async, 'https://$host/', time: _s * 20), isNull);
          (open(async, 'http://$host/') as Socket).listen(null);
          async.elapse(_s * 20);
          expect(net.started(), hasLength(2), reason: host);
        }
        expect(lookedUp, isEmpty);
      });
    });

    test("behind a proxy of the environment is that one's affair", () {
      fakeAsync((async) {
        net
          ..overIPv6.add('proxy.test')
          ..reachable['proxy.test'] = true;
        ipv4['proxy.test'] = [four];
        for (final address in ['https://site.test/', 'http://site.test/']) {
          Socket? socket;
          unawaited(
            connections
                .open(Uri.parse(address), 'proxy.test', 3128)
                .then((task) => task.socket)
                .then((made) => socket = made..listen(null)),
          );
          async.elapse(const Duration(minutes: 1));
          expect((socket! as Made).secured, isNull);
          expect((socket! as Made).destroyed, isFalse);
          expect(net.started(), ['proxy.test:3128']);
        }
        expect(lookedUp, isEmpty);
      });
    });

    test('is remembered with 511 others, the last ones', () {
      fakeAsync((async) {
        for (var i = 0; i <= 512; i++) {
          final host = 'h$i.test';
          net
            ..overIPv6.add(host)
            ..reachable[host] = true
            ..handshakes['$host:443'] = null;
          ipv4[host] = [four];
          open(async, 'https://$host/');
        }
        async.elapse(_s * 5);
        net.started();
        for (final (host, to) in [
          ('h1.test', '$four:443'),
          ('h0.test', 'h0.test:443'),
        ]) {
          open(async, 'https://$host/');
          expect(net.started(), [to]);
        }
      });
    });
  });

  group('a player', () {
    const token = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    const film = 'the film';
    late RawOrigin overIPv6, overIPv4;
    late ProxyServer proxy;

    /// What the server on ::1 does with a request. The other one has the film.
    late void Function(RawRequest request) speaks;

    /// How long a connection may say nothing. No clock runs for it here: a test
    /// says when it is [over].
    const patience = Duration(hours: 1);
    late List<_Held> held;
    void over() {
      for (final timer in held) {
        timer.fires();
      }
    }

    void sends(RawRequest request) => request.answer([
      'HTTP/1.1 200 OK',
      'Content-Length: ${film.length}',
    ], film);

    setUp(() async {
      speaks = sends;
      held = [];
      overIPv4 = await RawOrigin.start(sends);
      addTearDown(overIPv4.close);
      // One host has one port, whichever way it is reached.
      overIPv6 = await RawOrigin.start(
        (request) => speaks(request),
        at: InternetAddress.loopbackIPv6,
        port: overIPv4.port,
      );
      addTearDown(overIPv6.close);
      proxy = ProxyServer(
        token: token,
        byName: NamedConnections(
          startConnect: (host, port) => Socket.startConnect(
            host is InternetAddress ? host : InternetAddress.loopbackIPv6,
            port,
          ),
          lookup: (_) async => [InternetAddress.loopbackIPv4],
          rules: const SilenceRules(answer: patience),
        ),
      );
      addTearDown(proxy.close);
      await runZoned(
        proxy.bind,
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, time, does) {
            if (time != patience) return parent.createTimer(zone, time, does);
            final timer = _Held(does);
            held.add(timer);
            return timer;
          },
        ),
      );
    });

    Future<String> get(String path) async {
      final got = await fetch(
        facadeAddress(
          port: proxy.port,
          token: token,
          target: 'http://film.test:${overIPv4.port}$path',
        ),
      );
      expect(got.status, 200);
      return got.body;
    }

    /// Lets the server on ::1 say nothing until [speaksAt], and tells when it was
    /// asked.
    Future<void> isSlow(Future<void> speaksAt) {
      final asked = Completer<void>();
      speaks = (request) {
        if (!asked.isCompleted) asked.complete();
        unawaited(speaksAt.then((_) => sends(request)));
      };
      return asked.future;
    }

    test('gets IPv4 at once where the app says that nothing came', () async {
      final server = Uri.parse('http://Film.test:${overIPv4.port}/a.mkv');
      proxy.openSession(
        ProxySessionSpec(source: server, overIPv4: true),
        id: 'film',
      );
      final address = sessionAddress(
        port: proxy.port,
        token: token,
        sessionId: 'film',
        upstream: server,
      );
      expect((await fetch(address)).body, film);
      expect(overIPv6.seen, isEmpty);
      expect(overIPv4.seen.single.target, '/a.mkv');
    });

    for (final (what, changes) in <(String, void Function())>[
      (
        'DNS',
        () => proxy.setDns(
          const DohSettings(customUrl: 'https://dns.test/dns-query'),
        ),
      ),
      ('network', () => proxy.changesNetwork()),
    ]) {
      test(
        'gets a film that comes very late, and the next requests go over IPv4, '
        'until the $what changes',
        () async {
          final answers = Completer<void>();
          final asked = isSlow(answers.future);
          final first = get('/a.mkv');
          await asked;
          over();
          expect(await get('/b.mkv'), film);
          expect(await get('/c.mkv'), film);
          answers.complete();
          expect(await first, film);
          // Nothing went out twice.
          expect([for (final asked in overIPv6.seen) asked.target], ['/a.mkv']);
          expect(
            [for (final asked in overIPv4.seen) asked.target],
            ['/b.mkv', '/c.mkv'],
          );
          expect(
            overIPv4.seen.first.named('host').single.toLowerCase(),
            'host: film.test:${overIPv4.port}',
          );

          changes();
          expect(await get('/d.mkv'), film);
          expect(overIPv6.seen.last.target, '/d.mkv');
          expect(overIPv4.seen, hasLength(2));
        },
      );
    }

    test('stays over IPv6 at a server that is only slow, and reads on over the '
        'same connection', () async {
      final answers = Completer<void>();
      final asked = isSlow(answers.future);
      final first = get('/a.mkv');
      await asked;
      expect(held.single.isActive, isTrue);
      answers.complete();
      expect(await first, film);
      expect(held.single.isActive, isFalse);
      expect(await get('/b.mkv'), film);
      expect(overIPv6.seen, hasLength(2));
      expect(overIPv6.connections, 1);
      expect(overIPv4.connections, 0);
    });

    test('gets a body that ends with its connection', () async {
      speaks = (request) => request
        ..answer(['HTTP/1.1 200 OK'], film)
        ..finish();
      expect(await get('/a.mkv'), film);
      expect(overIPv4.connections, 0);
    });
  });
}

/// A timer that goes off when a test says so.
final class _Held implements Timer {
  _Held(this._does);

  final void Function() _does;

  @override
  bool isActive = true;

  @override
  int get tick => 0;

  void fires() {
    if (!isActive) return;
    isActive = false;
    _does();
  }

  @override
  void cancel() => isActive = false;
}
