// DNS over HTTPS in the CloudStream engine, the app's side (plan NP-05, Task
// 15A): what a new engine is told before any call, a change told to the
// running one, and the engine's questions for a name's address answered with
// what the app's resolver gives. Each test runs the client's real worker
// isolate, with the engine played by the rig (cloudstream_rig.dart) and the
// app's resolver by [_Resolver].
//
// No line may hold a host, an address or the service that is asked: every host
// and service here holds [_secret], and every test's log lines and reports are
// checked for it, and for an IPv4 address, after the test.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/cloudstream/cloudstream_dns_link.dart';
import 'package:sky_net/sky_net.dart'
    show DohProvider, DohResolver, DohSettings;

import 'cloudstream_rig.dart';

/// What every host and service of these tests holds.
const _secret = 'secret';

/// An IPv4 address in a line.
final _address = RegExp(r'\d+\.\d+\.\d+\.\d+');

/// The host [name] a question is about.
String _host(String name) => '$_secret-$name.test';

/// The app's resolver as a test plays it: it asks no service.
final class _Resolver extends DohResolver {
  /// One with DNS over HTTPS [on], or off. One whose saved settings are not
  /// [loaded] waits for [load].
  _Resolver({this.on = false, bool loaded = true}) {
    if (loaded) _loaded.complete();
    addTearDown(close);
  }

  bool on;
  final _loaded = Completer<void>();
  final _changes = StreamController<DohSettings>.broadcast();

  /// The hosts it was asked for, in order.
  final asked = <String>[];

  /// What it gives for a host.
  Future<String?> Function(String host) answer = (_) async => null;

  /// Whether anything listens to its changes.
  bool get listened => _changes.hasListener;

  /// The person switches it on or off, or chooses another [service].
  void choose({required bool on, String service = 'one'}) {
    this.on = on;
    _changes.add(
      DohSettings(
        enabled: on,
        provider: DohProvider.custom,
        customUrl: 'https://$_secret-$service.test/dns-query',
      ),
    );
  }

  /// The saved settings are read, in the order the app's resolver tells it:
  /// the change, when they differ from its first ones, then that it's ready.
  void load({required bool on}) {
    if (on) choose(on: true);
    _loaded.complete();
  }

  @override
  bool get enabled => on;

  @override
  Future<void> get ready => _loaded.future;

  @override
  Stream<DohSettings> get settingsChanges => _changes.stream;

  @override
  Future<String?> resolve(String host) {
    asked.add(host);
    return answer(host);
  }
}

/// A rig whose runtime has [resolver] as the app's (none when null), on a lane
/// of 3. Its lines are checked after the rig has closed.
CloudStreamRig _rig(
  DohResolver? resolver, {
  Duration fakeFrom = FakeTime.long,
}) {
  late final CloudStreamRig rig;
  addTearDown(() => _expectNoNames([...rig.logs, ...rig.reports]));
  rig = cloudStreamRig(lane: 3, doh: resolver, fakeFrom: fakeFrom);
  return rig;
}

void _expectNoNames(Iterable<String> lines) {
  for (final line in lines) {
    expect(line.toLowerCase(), isNot(contains(_secret)), reason: line);
    expect(line, isNot(matches(_address)), reason: line);
  }
}

/// [rig]'s engine asks the app for the address of [host].
void _ask(CloudStreamRig rig, int rid, String host) =>
    rig.engine.emit({'event': 'dnsRequest', 'rid': rid, 'host': host});

/// What [rig]'s engines were told of DNS over HTTPS, in order.
List<Object?> _told(CloudStreamRig rig) => [
  for (final request in rig.requestsOf('setDns')) request.params['on'],
];

/// What [rig]'s engines were answered, in order.
List<Map<String, dynamic>> _answers(CloudStreamRig rig) => [
  for (final request in rig.requestsOf('dnsReply')) request.params,
];

/// The lines [rig] logged about DNS over HTTPS.
List<String> _lines(CloudStreamRig rig) => [
  for (final line in rig.logs)
    if (line.contains('DNS over HTTPS')) line,
];

/// The method of each request [engine] was sent, `hello` left out.
List<String> _methods(FakeEngine engine) => [
  for (final request in engine.requests)
    if (request.method != 'hello') request.method,
];

/// Ends [rig]'s engine as a desktop's `java` exits, and waits until the
/// runtime has heard it.
Future<void> _die(CloudStreamRig rig) async {
  final reported = rig.reports.length;
  rig.engine.die('engine exited with code 1');
  await rig.eventually(() => rig.reports.length > reported);
}

void main() {
  group('what a new engine is told', () {
    for (final on in [true, false]) {
      test('before its first call, that DNS over HTTPS is '
          '${on ? 'on' : 'off'}: a call that comes meanwhile waits', () async {
        final rig = _rig(_Resolver(on: on));
        await rig.run(() async {
          final a = rig.register('A');
          rig.held.add('setDns');
          final call = rig.search(a);
          final told = await rig.next('setDns');
          expect(told.params, {'on': on});
          await rig.settle();
          expect(rig.loads, isEmpty, reason: 'no call goes before it');
          told.answer({'on': on});
          (await rig.next('search')).answer({'items': <Object?>[]});
          await call;
          expect(_methods(rig.engine), ['setDns', 'loadPlugin', 'search']);
        });
      });
    }

    test('every engine: one started after the first died is told how it is '
        'then, once, whatever the first was still being told', () async {
      final resolver = _Resolver(on: true);
      final rig = _rig(resolver);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        expect(_told(rig), [true]);
        rig.held.add('setDns');
        resolver
          ..choose(on: true, service: 'two')
          ..choose(on: false);
        await rig.eventually(() => _told(rig).length == 2);
        await _die(rig);
        rig.held.clear();
        await rig.loadThroughCall(a);
        await rig.settle();
        expect(rig.engines, hasLength(2));
        expect(_methods(rig.engine), ['setDns', 'loadPlugin', 'search']);
        expect(rig.engine.requests[1].params, {'on': false});
        expect(_lines(rig), isEmpty, reason: 'nothing went wrong');
      });
    });

    test("saved settings that aren't read yet hold the start up for 1 s at "
        'most; what they turn out to be is told then', () async {
      final resolver = _Resolver(loaded: false);
      final rig = _rig(resolver, fakeFrom: const Duration(seconds: 1));
      await rig.run(() async {
        final a = rig.register('A');
        final call = rig.search(a);
        await rig.eventually(
          () => rig.time.pending.contains(const Duration(seconds: 1)),
        );
        await rig.time.advance(const Duration(milliseconds: 999));
        await rig.settle();
        expect(_methods(rig.engine), isEmpty);
        await rig.time.advance(const Duration(milliseconds: 1));
        (await rig.next('search')).answer({'items': <Object?>[]});
        await call;
        expect(_told(rig), [false]);
        resolver.load(on: true);
        await rig.eventually(() => _told(rig).length > 1);
        await rig.settle();
        expect(_told(rig), [false, true]);
      });
    });

    test('saved settings that are read while it waits for them are told at '
        'once, and once', () async {
      final resolver = _Resolver(loaded: false);
      final rig = _rig(resolver, fakeFrom: const Duration(seconds: 1));
      await rig.run(() async {
        final a = rig.register('A');
        final call = rig.search(a);
        await rig.eventually(
          () => rig.time.pending.contains(const Duration(seconds: 1)),
        );
        resolver.load(on: true);
        (await rig.next('search')).answer({'items': <Object?>[]});
        await call;
        await rig.settle();
        expect(_told(rig), [true]);
      });
    });

    test('an engine that fails it, or says nothing to it for 10 s, starts all '
        'the same, and a line says so', () async {
      final rig = _rig(_Resolver(on: true));
      await rig.run(() async {
        final a = rig.register('A');
        rig.failing['setDns'] = (
          'java.lang.IllegalStateException',
          'no ${_host('a')} at 203.0.113.7',
        );
        await rig.loadThroughCall(a);
        expect(_lines(rig), [contains('java.lang.IllegalStateException')]);
        await _die(rig);
        rig.failing.clear();
        rig.held.add('setDns');
        final call = rig.search(a);
        await rig.eventually(() => _told(rig).length == 2);
        await rig.time.advance(const Duration(seconds: 9));
        await rig.settle();
        expect(rig.loads, hasLength(1), reason: 'still within its 10 s');
        await rig.time.advance(const Duration(seconds: 1));
        (await rig.next('search')).answer({'items': <Object?>[]});
        await call;
        expect(_lines(rig), hasLength(2));
        expect(_lines(rig).last, contains('TimeoutException'));
      });
    });
  });

  group('a change', () {
    test('is told to the running engine once: off to on, from one service to '
        'another, and off again', () async {
      final resolver = _Resolver();
      final rig = _rig(resolver);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final told = [false];
        for (final (on, service) in [
          (true, 'one'),
          (true, 'two'),
          (false, 'two'),
        ]) {
          resolver.choose(on: on, service: service);
          told.add(on);
          await rig.eventually(() => _told(rig).length == told.length);
          await rig.settle();
          expect(_told(rig), told);
        }
      });
    });

    test('of several in a row only the first and the last go out, one at a '
        'time', () async {
      final resolver = _Resolver();
      final rig = _rig(resolver);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.held.add('setDns');
        // The last is on, as the first: another service.
        resolver
          ..choose(on: true)
          ..choose(on: false)
          ..choose(on: true, service: 'two');
        await rig.eventually(() => _told(rig).length > 1);
        await rig.settle();
        expect(_told(rig), [false, true], reason: 'one at a time');
        rig.requestsOf('setDns').last.answer({'on': true});
        await rig.eventually(() => _told(rig).length > 2);
        rig.requestsOf('setDns').last.answer({'on': true});
        await rig.settle();
        expect(_told(rig), [false, true, true]);
      });
    });

    test('that the engine says nothing to for 10 s holds the next no '
        'longer', () async {
      final resolver = _Resolver();
      final rig = _rig(resolver);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.held.add('setDns');
        resolver.choose(on: true);
        await rig.eventually(() => _told(rig).length == 2);
        resolver.choose(on: false);
        await rig.time.advance(const Duration(seconds: 9));
        await rig.settle();
        expect(_told(rig), [false, true]);
        await rig.time.advance(const Duration(seconds: 1));
        await rig.eventually(() => _told(rig).length == 3);
        expect(_told(rig).last, isFalse);
        expect(_lines(rig), [contains('TimeoutException')]);
      });
    });

    test('while no engine runs is told to nobody, and starts none', () async {
      final resolver = _Resolver();
      final rig = _rig(resolver);
      await rig.run(() async {
        final a = rig.register('A');
        resolver.choose(on: true);
        await rig.settle();
        expect(rig.starts, 0);
        await rig.loadThroughCall(a);
        expect(_told(rig), [true]);
        await _die(rig);
        resolver.choose(on: false);
        await rig.settle();
        expect(rig.starts, 1);
        expect(_told(rig), [true]);
      });
    });

    test('is no longer heard once the runtime has closed', () async {
      final resolver = _Resolver(on: true);
      final rig = _rig(resolver);
      await rig.run(() async {
        await rig.loadThroughCall(rig.register('A'));
        expect(resolver.listened, isTrue);
        await rig.runtime.close();
        expect(resolver.listened, isFalse);
      });
    });
  });

  group('a question', () {
    test("is answered with what the app's resolver gives: an address, a "
        "block's 0.0.0.0, or nothing", () async {
      final addresses = {
        _host('found'): '203.0.113.7',
        _host('blocked'): '0.0.0.0',
      };
      final resolver = _Resolver(on: true)
        ..answer = (host) async => addresses[host];
      final rig = _rig(resolver);
      await rig.run(() async {
        await rig.loadThroughCall(rig.register('A'));
        _ask(rig, 1, _host('found'));
        expect((await rig.next('dnsReply')).params, {
          'rid': 1,
          'address': '203.0.113.7',
        });
        _ask(rig, 2, _host('blocked'));
        expect((await rig.next('dnsReply')).params, {
          'rid': 2,
          'address': '0.0.0.0',
        });
        _ask(rig, 3, _host('unknown'));
        expect((await rig.next('dnsReply')).params, {'rid': 3});
        expect(resolver.asked, [
          _host('found'),
          _host('blocked'),
          _host('unknown'),
        ]);
        expect(_lines(rig), isEmpty);
      });
    });

    test('is answered when its own address is there: a slow one holds no '
        'other', () async {
      final slow = Completer<String?>();
      final resolver = _Resolver(on: true)
        ..answer = (host) =>
            host == _host('slow') ? slow.future : Future.value('203.0.113.9');
      final rig = _rig(resolver);
      await rig.run(() async {
        await rig.loadThroughCall(rig.register('A'));
        _ask(rig, 1, _host('slow'));
        _ask(rig, 2, _host('fast'));
        expect((await rig.next('dnsReply')).params, {
          'rid': 2,
          'address': '203.0.113.9',
        });
        slow.complete('203.0.113.8');
        expect((await rig.next('dnsReply')).params, {
          'rid': 1,
          'address': '203.0.113.8',
        });
      });
    });

    test('is answered without an address when the resolver throws, or its '
        'answer fails, and a line says so', () async {
      final resolver = _Resolver(on: true)
        ..answer = (host) => throw StateError('no $host at 203.0.113.7');
      final rig = _rig(resolver);
      await rig.run(() async {
        await rig.loadThroughCall(rig.register('A'));
        _ask(rig, 1, _host('a'));
        expect((await rig.next('dnsReply')).params, {'rid': 1});
        resolver.answer = (host) =>
            Future.error(FormatException('no $host at 203.0.113.7'));
        _ask(rig, 2, _host('b'));
        expect((await rig.next('dnsReply')).params, {'rid': 2});
        expect(_lines(rig), [
          contains('StateError'),
          contains('FormatException'),
        ]);
      });
    });

    test('that cannot be read is answered without an address, or passed over '
        'when it has no number to answer; the next is answered', () async {
      final resolver = _Resolver(on: true)..answer = (_) async => '203.0.113.7';
      final rig = _rig(resolver);
      await rig.run(() async {
        await rig.loadThroughCall(rig.register('A'));
        rig.engine
          ..emit({'event': 'dnsRequest', 'rid': 1})
          ..emit({'event': 'dnsRequest', 'rid': 2, 'host': 7})
          ..emit({'event': 'dnsRequest', 'rid': 3, 'host': ''})
          ..emit({'event': 'dnsRequest', 'host': _host('a')})
          ..emit({'event': 'dnsRequest', 'rid': '4', 'host': _host('a')});
        _ask(rig, 5, _host('a'));
        await rig.eventually(() => _answers(rig).length > 3);
        await rig.settle();
        expect(
          _answers(rig),
          unorderedEquals([
            {'rid': 1},
            {'rid': 2},
            {'rid': 3},
            {'rid': 5, 'address': '203.0.113.7'},
          ]),
        );
        expect(resolver.asked, [_host('a')]);
        expect(_lines(rig), hasLength(5), reason: 'each has its line');
      });
    });

    test('whose engine died while the app looked is answered to nobody, the '
        'next engine included', () async {
      final looked = Completer<String?>();
      final resolver = _Resolver(on: true)..answer = (_) => looked.future;
      final rig = _rig(resolver);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        _ask(rig, 1, _host('a'));
        await rig.eventually(() => resolver.asked.isNotEmpty);
        await _die(rig);
        await rig.loadThroughCall(a);
        expect(rig.engines, hasLength(2));
        looked.complete('203.0.113.7');
        await rig.settle();
        expect(_answers(rig), isEmpty);
        expect(_lines(rig), isEmpty, reason: 'nothing went wrong');
      });
    });

    test('whose answer the engine fails has its line', () async {
      final resolver = _Resolver(on: true)..answer = (_) async => '203.0.113.7';
      final rig = _rig(resolver);
      await rig.run(() async {
        await rig.loadThroughCall(rig.register('A'));
        rig.failing['dnsReply'] = (
          'java.lang.IllegalStateException',
          'no ${_host('a')} at 203.0.113.7',
        );
        _ask(rig, 1, _host('a'));
        await rig.eventually(() => _lines(rig).isNotEmpty);
        expect(_lines(rig), [contains('java.lang.IllegalStateException')]);
      });
    });
  });

  group('a closed link, though its engine still runs,', () {
    test('answers nothing and tells nothing, not even what was under '
        'way', () async {
      // The rig plays the engine; its own runtime, with no resolver, stays
      // idle.
      final looked = Completer<String?>();
      final resolver = _Resolver(on: true)..answer = (_) => looked.future;
      final rig = _rig(null);
      await rig.run(() async {
        final client = await Cs3Client.start(dataDir: '/data/cs3/link');
        addTearDown(client.close);
        final link = CloudStreamDnsLink(resolver);
        await link.engineStarted(client);
        link.onEvent(client, {
          'event': 'dnsRequest',
          'rid': 1,
          'host': _host('a'),
        });
        expect(resolver.asked, hasLength(1));
        rig.held.add('setDns');
        resolver
          ..choose(on: false)
          ..choose(on: true);
        await rig.eventually(() => _told(rig).length == 2);
        await link.close();
        expect(client.isRunning, isTrue);
        rig.requestsOf('setDns').last.answer({'on': false});
        looked.complete('203.0.113.7');
        resolver.choose(on: false);
        link.onEvent(client, {
          'event': 'dnsRequest',
          'rid': 2,
          'host': _host('b'),
        });
        await link.engineStarted(client);
        await rig.settle();
        expect(_methods(rig.engine), ['setDns', 'setDns']);
        expect(resolver.asked, hasLength(1));
      });
    });

    test('tells nothing after waiting for the saved settings', () async {
      final resolver = _Resolver(loaded: false);
      final rig = _rig(null);
      await rig.run(() async {
        final client = await Cs3Client.start(dataDir: '/data/cs3/link');
        addTearDown(client.close);
        final link = CloudStreamDnsLink(resolver);
        final started = link.engineStarted(client);
        await link.close();
        resolver.load(on: true);
        await started;
        await rig.settle();
        expect(_methods(rig.engine), isEmpty);
      });
    });
  });

  test('without a resolver the engine is told nothing, and a question is '
      'answered without an address', () async {
    final rig = _rig(null);
    await rig.run(() async {
      await rig.loadThroughCall(rig.register('A'));
      expect(_methods(rig.engine), ['loadPlugin', 'search']);
      _ask(rig, 1, _host('a'));
      expect((await rig.next('dnsReply')).params, {'rid': 1});
      expect(_lines(rig), isEmpty);
    });
  });
}
