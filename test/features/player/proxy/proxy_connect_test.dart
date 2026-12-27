// Where the proxy's connections go while DNS over HTTPS is on. The network, the
// service and the time are the test's: nothing here waits or leaves the Mac.
import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/named_connect.dart';
import 'package:skystream/features/player/data/proxy/proxy_connect.dart';

import 'fake_connections.dart';

void main() {
  /// What the service was asked, in order.
  late List<String> asked;

  /// Its answers; a name that isn't there has none.
  late Map<String, FutureOr<String?>> answers;

  late FakeNet net;
  late DohConnections connections;

  setUp(() {
    asked = [];
    answers = {};
    net = FakeNet();
    connections = DohConnections(
      (host) async {
        asked.add(host);
        return await answers[host];
      },
      byName: NamedConnections(
        startConnect: net.startConnect,
        secure: net.secure,
        lookup: (host) async => [InternetAddress('198.51.100.7')],
      ),
      startConnect: net.startConnect,
      secure: net.secure,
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

  test('a name is reached at the address that the service gives', () {
    fakeAsync((async) {
      answers['cdn.site.test'] = '203.0.113.5';
      net.reachable['203.0.113.5'] = true;
      final plain = open(async, 'http://cdn.site.test:8080/a.ts') as Made;
      expect(plain.to, '203.0.113.5:8080');
      expect(plain.secured, isNull);
      // It is asked in one spelling, and TLS is for the host as it is written.
      final tls = open(async, 'https://CDN.site.test./a.ts') as Made;
      expect(tls.to, '203.0.113.5:443');
      expect(tls.secured, 'cdn.site.test.');
      expect(asked, ['cdn.site.test', 'cdn.site.test']);
    });
  });

  test('an address by number, and a name that only this network knows, are '
      'asked nobody', () {
    fakeAsync((async) {
      for (final host in [
        '203.0.113.5',
        '[::1]',
        'localhost',
        'nas',
        'app.localhost',
        'printer.local',
        'nas.lan',
        'tv.home.arpa',
        'db.internal',
        'nas.local.',
      ]) {
        final name = host.replaceAll(RegExp(r'[\[\]]'), '');
        net.reachable[name] = true;
        expect(open(async, 'http://$host:81/'), isA<Made>(), reason: host);
        expect(net.started(), ['$name:81'], reason: host);
      }
      expect(asked, isEmpty);

      const names = [
        'local.test',
        'notlocal.test',
        'mylan.com',
        'home.arpa.test',
      ];
      for (final host in names) {
        open(async, 'http://$host/');
      }
      expect(asked, names);
    });
  });

  test("without an answer, or with one that is no address, the system's DNS "
      'finds the host, and the service is asked again', () {
    fakeAsync((async) {
      net.reachable['site.test'] = true;
      final failing = Completer<String?>()
        ..future.ignore()
        ..completeError(StateError('no service'));
      for (final answer in <FutureOr<String?>>[
        null,
        '',
        'other.test',
        '203.0.113',
        '203.0.113.256',
        failing.future,
      ]) {
        answers['site.test'] = answer;
        final made = open(async, 'https://site.test/') as Made;
        expect(made.to, 'site.test:443', reason: '$answer');
        expect(made.secured, 'site.test');
      }
      expect(asked, hasLength(6));
    });
  });

  test("a service that never answers has 5 s, then the system's DNS finds "
      'the host', () {
    fakeAsync((async) {
      answers['site.test'] = Completer<String?>().future;
      net.reachable['site.test'] = true;
      expect(
        open(async, 'http://site.test/', time: const Duration(seconds: 4)),
        isNull,
      );
      expect(net.started(), isEmpty);
      async.elapse(const Duration(seconds: 1));
      expect(net.started(), ['site.test:80']);
    });
  });

  test('a blocked name fails at once, and nobody else is asked', () {
    fakeAsync((async) {
      net.reachable['site.test'] = true;
      for (final block in ['0.0.0.0', '::']) {
        answers['site.test'] = block;
        final error = open(async, 'https://site.test/');
        expect(error, isA<SocketException>(), reason: block);
        expect('$error', isNot(contains('site.test')), reason: block);
      }
      expect(net.started(), isEmpty);
    });
  });

  group(
    "an address that takes no connection gives way to the system's DNS",
    () {
      setUp(() => answers['site.test'] = '203.0.113.5');

      test('at once, and for ten minutes when that finds the host', () {
        fakeAsync((async) {
          net.reachable.addAll({'203.0.113.5': false, 'site.test': true});
          final made = open(async, 'https://site.test/') as Made;
          expect(made.secured, 'site.test');
          expect(net.started(), ['203.0.113.5:443', 'site.test:443']);

          async.elapse(const Duration(minutes: 9, seconds: 59));
          expect(open(async, 'http://SITE.test:81/'), isA<Made>());
          expect(net.started(), ['site.test:81']);
          expect(asked, hasLength(1));
          // Another host is another matter.
          answers['b.test'] = '203.0.113.9';
          open(async, 'http://b.test/');
          expect(net.started(), ['203.0.113.9:80']);

          async.elapse(const Duration(seconds: 1));
          net.reachable['203.0.113.5'] = true;
          expect(
            (open(async, 'http://site.test/') as Made).to,
            '203.0.113.5:80',
          );
        });
      });

      test('after 3 s of silence, and a connection that comes just then is '
          'closed', () {
        fakeAsync((async) {
          net.comesLate = true;
          net.reachable['site.test'] = true;
          expect(
            open(
              async,
              'http://site.test/',
              time: const Duration(milliseconds: 2999),
            ),
            isNull,
          );
          final [silent] = net.tries;
          expect(silent.cancelled, isFalse);
          async.elapse(const Duration(milliseconds: 1));
          expect(silent.cancelled, isTrue);
          expect(silent.made!.destroyed, isTrue);
          expect(net.tries.last.made!.destroyed, isFalse);
          expect(net.started(), ['203.0.113.5:80', 'site.test:80']);
        });
      });

      test('and nothing is remembered when that does not find it either', () {
        fakeAsync((async) {
          for (final fails in [
            () => net.reachable.addAll({
              '203.0.113.5': false,
              'site.test': false,
            }),
            // A page of the provider's in the host's place.
            () {
              net.reachable['site.test'] = true;
              net.badTls.add('site.test');
            },
          ]) {
            fails();
            for (var i = 0; i < 2; i++) {
              expect(open(async, 'https://site.test/'), isA<IOException>());
              expect(net.started(), ['203.0.113.5:443', 'site.test:443']);
            }
          }
        });
      });

      test('and a host left to it that it no longer finds is asked for '
          'again', () {
        fakeAsync((async) {
          net.reachable.addAll({'203.0.113.5': false, 'site.test': true});
          open(async, 'http://site.test/');
          net.started();
          net.reachable['site.test'] = false;
          expect(open(async, 'http://site.test/'), isA<SocketException>());
          expect(net.started(), ['site.test:80']);
          open(async, 'http://site.test/');
          expect(net.started(), ['203.0.113.5:80', 'site.test:80']);
        });
      });

      test('which is remembered of 512 hosts at most, the last ones', () {
        fakeAsync((async) {
          net.reachable['203.0.113.5'] = false;
          for (var i = 0; i <= 512; i++) {
            answers['h$i.test'] = '203.0.113.5';
            net.reachable['h$i.test'] = true;
            open(async, 'http://h$i.test/');
          }
          net.started();
          open(async, 'http://h1.test/');
          expect(net.started(), ['h1.test:80']);
          open(async, 'http://h0.test/');
          expect(net.started(), ['203.0.113.5:80', 'h0.test:80']);
        });
      });
    },
  );

  test(
    "a host left to the system's DNS that is silent over IPv6 is reached over "
    'IPv4',
    () {
      fakeAsync((async) {
        net.overIPv6.add('site.test');
        net.handshakes['site.test:443'] = null;
        net.reachable.addAll({'site.test': true, '198.51.100.7': true});
        final made = open(
          async,
          'https://site.test/',
          time: const Duration(seconds: 5),
        ) as Made;
        expect(made.to, '198.51.100.7:443');
        expect(net.started(), ['site.test:443', '198.51.100.7:443']);
        open(async, 'https://site.test/');
        expect(net.started(), ['198.51.100.7:443']);

        // What the service gives comes before that.
        answers['site.test'] = '203.0.113.5';
        net.reachable['203.0.113.5'] = true;
        open(async, 'https://site.test/');
        expect(net.started(), ['203.0.113.5:443']);
      });
    },
  );

  test('a certificate that does not fit stays an error, and changes '
      'nothing', () {
    fakeAsync((async) {
      answers['site.test'] = '203.0.113.5';
      net.reachable.addAll({'203.0.113.5': true, 'site.test': true});
      net.badTls.add('site.test');
      for (var i = 0; i < 2; i++) {
        expect(open(async, 'https://site.test/'), isA<HandshakeException>());
        expect(net.started(), ['203.0.113.5:443']);
      }
    });
  });

  test('to a proxy of the environment it only connects: the client makes the '
      'rest', () {
    fakeAsync((async) {
      net.reachable['proxy.site.test'] = true;
      Socket? socket;
      unawaited(
        connections
            .open(Uri.parse('https://site.test/'), 'proxy.site.test', 3128)
            .then((task) => task.socket)
            .then((made) => socket = made),
      );
      async.flushMicrotasks();
      expect((socket! as Made).to, 'proxy.site.test:3128');
      expect((socket! as Made).secured, isNull);
      expect(asked, isEmpty);
    });
  });

  group('one that is given up', () {
    /// Starts one for http://site.test/, gives it up a second later, and says
    /// what it ended in.
    Object? giveUp(FakeAsync async) {
      Object? result;
      unawaited(
        connections.open(Uri.parse('http://site.test/'), null, null).then((
          task,
        ) {
          Timer(const Duration(seconds: 1), () {
            expect(result, isNull);
            task.cancel();
          });
          return task.socket.then<void>(
            (socket) => result = socket,
            onError: (Object error) => result = error,
          );
        }),
      );
      async.elapse(const Duration(seconds: 1));
      return result;
    }

    test('during the lookup starts no connection', () {
      fakeAsync((async) {
        final answer = Completer<String?>();
        answers['site.test'] = answer.future;
        expect(giveUp(async), isA<SocketException>());
        answer.complete('203.0.113.5');
        async.elapse(const Duration(minutes: 1));
        expect(net.started(), isEmpty);
      });
    });

    test("while it connects ends that, and the system's DNS is not tried", () {
      fakeAsync((async) {
        answers['site.test'] = '203.0.113.5';
        expect(giveUp(async), isA<SocketException>());
        expect(net.tries.single.cancelled, isTrue);
        async.elapse(const Duration(minutes: 1));
        expect(net.started(), ['203.0.113.5:80']);
      });
    });

    test('leaves no socket behind that comes in the same moment', () {
      fakeAsync((async) {
        net.comesLate = true;
        for (final answer in ['203.0.113.5', null]) {
          answers['site.test'] = answer;
          expect(giveUp(async), isA<SocketException>(), reason: '$answer');
          async.elapse(const Duration(minutes: 1));
          expect(net.tries.single.made!.destroyed, isTrue, reason: '$answer');
          net.started();
        }
      });
    });
  });
}
