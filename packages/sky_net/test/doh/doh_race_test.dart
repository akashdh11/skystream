/// Which way to a DNS over HTTPS service is taken, and when each starts (plan
/// 6B, Ruling 6B-R15). In fake time, over sockets that do nothing; what goes
/// over a real connection is doh_adapter_test.dart's.
library;

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show DohProvider;
import 'package:sky_net/src/doh/doh_race.dart';

const _name = 'cloudflare-dns.com';
final _service = Uri.parse('https://$_name/dns-query');

/// The ways to it, in the order in which they start.
const _ways = [
  '1.1.1.1',
  _name,
  '2606:4700:4700::1111',
  '1.0.0.1',
  '2606:4700:4700::1001',
];

/// A connection, before its TLS handshake or after it. As in dart:io the
/// handshake gives a new socket, and leaves the one it was given dead.
class _Socket extends Fake implements SecureSocket {
  _Socket(this.way, this._network) {
    _network.open.add(way);
  }

  final String way;
  final _Network _network;
  bool _isGivenAway = false;

  _Socket secured() {
    _isGivenAway = true;
    return _Socket(way, _network);
  }

  @override
  void destroy() {
    if (!_isGivenAway) _network.open.remove(way);
  }

  @override
  bool setOption(SocketOption option, bool enabled) => true;

  @override
  void setRawOption(RawSocketOption option) {}
}

/// How a way behaves.
class _Way {
  const _Way({this.connects, this.handshake = Duration.zero, this.fails});

  /// How long connecting takes; null is for ever.
  final Duration? connects;

  /// How long the TLS handshake takes after that; null is for ever.
  final Duration? handshake;

  /// What connecting ends with instead, if [connects] is null, or else what the
  /// handshake ends with.
  final Exception? fails;
}

const _dead = _Way();
const _refused = _Way(fails: SocketException('refused'));
const _good = _Way(connects: Duration(milliseconds: 40));

/// A network where each way behaves as [ways] says, and any other is dead.
class _Network {
  _Network(this._time, this.ways);

  final FakeAsync _time;
  Map<String, _Way> ways;

  /// What was tried, and when, in milliseconds.
  final List<(String, int)> started = [];

  /// The name that each TLS handshake was for.
  final Set<String?> names = {};

  /// The ways that connected, and those whose connection is still open.
  final List<String> connected = [];
  final Set<String> open = {};

  late final race = DohRace(startConnect: _connect, secure: _secure);

  Future<ConnectionTask<Socket>> _connect(String way, int port) async {
    expect(port, 443);
    started.add((way, _time.elapsed.inMilliseconds));
    final how = ways[way] ?? _dead;
    // It can end before anybody waits for it.
    final done = Completer<Socket>()..future.ignore();
    if (how.connects case final after?) {
      Timer(after, () {
        if (done.isCompleted) return;
        connected.add(way);
        done.complete(_Socket(way, this));
      });
    } else if (how.fails case final error?) {
      done.completeError(error);
    }
    return ConnectionTask.fromSocket(done.future, () {
      if (!done.isCompleted) {
        done.completeError(const SocketException('cancelled'));
      }
    });
  }

  Future<SecureSocket> _secure(
    Socket socket, {
    String? host,
    List<String>? supportedProtocols,
  }) {
    names.add(host);
    final how = ways[(socket as _Socket).way]!;
    final secured = socket.secured();
    final after = how.handshake;
    if (after == null) return Completer<SecureSocket>().future;
    return Future.delayed(after, () {
      if (how.fails case final error?) {
        secured.destroy();
        throw error;
      }
      return secured;
    });
  }
}

/// One race: where it ended.
class _Result {
  _Result(this.task) {
    task.socket.then<void>(
      (socket) => way = (socket as _Socket).way,
      onError: (Object error) {
        failure = error;
      },
    );
  }

  final ConnectionTask<SecureSocket> task;
  String? way;
  Object? failure;
}

void main() {
  void inNetwork(
    Map<String, _Way> ways,
    void Function(
      FakeAsync time,
      _Network network,
      _Result Function([Uri? service]) go,
    )
    body,
  ) => fakeAsync((time) {
    final network = _Network(time, ways);
    body(
      time,
      network,
      ([service]) =>
          _Result(network.race.connect(service ?? _service, protocols: ['h2'])),
    );
    expect(time.pendingTimers, isEmpty, reason: 'nothing runs on');
  });

  void after(FakeAsync time, int milliseconds) =>
      time.elapse(Duration(milliseconds: milliseconds));

  test('the first address starts, the name 300 ms later, and then the other '
      'addresses; when all are dead it times out after 5 s', () {
    inNetwork({}, (time, network, go) {
      final result = go();
      after(time, 4999);
      expect(network.started, [
        for (final (index, way) in _ways.indexed) (way, index * 300),
      ]);
      expect(result.failure, isNull);
      after(time, 1);
      expect(
        result.failure,
        isA<SocketException>().having(
          (error) => error.message,
          'message',
          contains('timed out'),
        ),
      );
    });
  });

  test('an address that answers asks nobody else, for the service\'s name', () {
    inNetwork({'1.1.1.1': _good}, (time, network, go) {
      final result = go();
      after(time, 2000);
      expect(result.way, '1.1.1.1');
      expect(network.started, [('1.1.1.1', 0)]);
      expect(network.names, {_name});
      expect(network.open, {'1.1.1.1'});
    });
  });

  test('a way that fails lets the next one start at once', () {
    inNetwork(
      {
        // No route to IPv4, and a name that the system's DNS doesn't tell.
        '1.1.1.1': _refused,
        _name: _refused,
        '1.0.0.1': _refused,
        _ways[2]: _good,
      },
      (time, network, go) {
        final result = go();
        after(time, 50);
        expect(result.way, _ways[2]);
        expect(
          [for (final (way, at) in network.started) (way, at)],
          [('1.1.1.1', 0), (_name, 0), (_ways[2], 0)],
        );
      },
    );
  });

  test('a name that leads to another server loses like a dead one', () {
    inNetwork(
      {
        _name: const _Way(
          connects: Duration(milliseconds: 10),
          fails: HandshakeException('the certificate is not for this name'),
        ),
        '1.0.0.1': _good,
      },
      (time, network, go) {
        final result = go();
        after(time, 1000);
        expect(result.way, '1.0.0.1');
        // The next address starts as the name fails, 10 ms after it started.
        expect(network.started.take(4), [
          ('1.1.1.1', 0),
          (_name, 300),
          (_ways[2], 310),
          ('1.0.0.1', 610),
        ]);
        expect(network.open, {'1.0.0.1'});
      },
    );
  });

  test('when every address is dead the name works', () {
    inNetwork({_name: _good}, (time, network, go) {
      final result = go();
      after(time, 340);
      expect(result.way, _name);
      expect(network.started, hasLength(2));
    });
  });

  test('when every way fails, it fails at once, with a SocketException', () {
    inNetwork(
      {
        for (final way in _ways) way: _refused,
        '1.1.1.1': const _Way(
          connects: Duration.zero,
          fails: HandshakeException('no'),
        ),
      },
      (time, network, go) {
        final result = go();
        after(time, 1);
        expect(network.started, hasLength(5));
        expect(result.failure, isA<SocketException>());
        expect('${result.failure}', contains('HandshakeException'));
      },
    );
  });

  test('one that is still connecting when another wins is given up, and one '
      'that is in its TLS handshake is closed after that', () {
    inNetwork(
      {
        '1.1.1.1': const _Way(
          connects: Duration(milliseconds: 100),
          handshake: Duration(milliseconds: 700),
        ),
        _name: const _Way(connects: Duration(milliseconds: 1000)),
        _ways[2]: _good,
      },
      (time, network, go) {
        final result = go();
        after(time, 650);
        expect(result.way, _ways[2]);
        expect(network.open, {'1.1.1.1', _ways[2]});
        after(time, 3000);
        expect(network.connected, ['1.1.1.1', _ways[2]]);
        expect(network.open, {_ways[2]});
      },
    );
  });

  test('what won goes first the next time, until it is forgotten', () {
    inNetwork({_name: _good}, (time, network, go) {
      go();
      after(time, 1000);
      network.started.clear();
      network.ways = {'1.0.0.1': _good};
      final next = go();
      after(time, 2000);
      expect(
        [for (final (way, _) in network.started) way],
        [_name, '1.1.1.1', _ways[2], '1.0.0.1'],
      );
      expect(next.way, '1.0.0.1');

      network.started.clear();
      network.race.forget();
      go();
      after(time, 100);
      expect(network.started.single.$1, '1.1.1.1');
      after(time, 6000);
    });
  });

  test('cancelled, it fails at once and leaves nothing open', () {
    inNetwork(
      {
        '1.1.1.1': const _Way(
          connects: Duration(milliseconds: 100),
          handshake: Duration(milliseconds: 500),
        ),
      },
      (time, network, go) {
        final result = go();
        after(time, 400);
        expect(network.started, hasLength(2));
        result.task.cancel();
        time.flushMicrotasks();
        expect(result.failure, isA<SocketException>());
        after(time, 5000);
        expect(network.started, hasLength(2));
        expect(network.open, isEmpty);
      },
    );
  });

  test('any other service has one way, its name or its number', () {
    for (final host in ['dns.example', '192.0.2.1', '2001:db8::1']) {
      inNetwork({}, (time, network, go) {
        go(Uri(scheme: 'https', host: host, path: 'q'));
        after(time, 5000);
        expect(network.started, [(host, 0)]);
      });
    }
  });

  test('each built-in service has two addresses of each kind, in turns', () {
    for (final provider in DohProvider.values) {
      final kinds = [
        for (final address in provider.addresses)
          InternetAddress.tryParse(address)?.type,
      ];
      expect(
        kinds,
        provider == DohProvider.custom || provider == DohProvider.dnsWatch
            ? isEmpty
            : const [
                InternetAddressType.IPv4,
                InternetAddressType.IPv6,
                InternetAddressType.IPv4,
                InternetAddressType.IPv6,
              ],
        reason: provider.name,
      );
      expect(
        DohProvider.addressesOf(Uri.parse(provider.endpoint('')).host),
        provider.addresses,
      );
    }
    expect(DohProvider.addressesOf('dns.example'), isEmpty);
  });
}
