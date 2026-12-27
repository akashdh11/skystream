// The connection to a room as the app has it: it hands on what a room can say, and
// closes on what none does.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, ServerAddress;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider;
import 'package:skystream/common/sync/server_in_use.dart'
    show skyStreamServerProvider;
import 'package:skystream/features/party/data/own_party_server.dart';
import 'package:skystream/features/party/domain/party_line.dart'
    show PartyRefused;

import '../../support/memory_preferences.dart';

void main() {
  /// A connection to a server that says each of [words] at once.
  Future<SocketWire> talks(List<Object> words) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final there = await WebSocketTransformer.upgrade(request);
      words.forEach(there.add);
      there.listen((_) {});
    });
    return SocketWire(await WebSocket.connect('ws://127.0.0.1:${server.port}'));
  }

  group('the way into a room', () {
    /// A server that keeps the paths it was asked for, and has no room.
    Future<(ServerAddress, List<String>)> hears() async {
      final paths = <String>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) {
        paths.add(request.uri.path);
        request.response
          ..statusCode = 404
          ..close();
      });
      return (ServerAddress.of('http://127.0.0.1:${server.port}')!, paths);
    }

    ProviderContainer over({ServerAddress? ours, ServerAddress? own}) {
      final resolver = DohResolver();
      addTearDown(resolver.close);
      return ProviderContainer.test(
        overrides: [
          preferencesProvider.overrideWithValue(
            MemoryPreferences({'sync_server': ?own?.text}),
          ),
          skyStreamServerProvider.overrideWithValue(ours),
          dohResolverProvider.overrideWithValue(resolver),
        ],
      );
    }

    test('it is at the server that this device uses, or at the one that an '
        'invitation names', () async {
      final (ours, atOurs) = await hears();
      final (own, atOwn) = await hears();
      final (friends, atFriends) = await hears();
      const code = 'M4K7PX2Q';
      final server = over(ours: ours, own: own).read(partyServerProvider);
      for (final at in [null, friends]) {
        final door = await server.doorOf(code, at: at);
        await expectLater(
          door.connect({'x-hello': 'made-up'}),
          throwsA(isA<PartyRefused>()),
        );
      }
      expect(atOurs, isEmpty);
      expect(atOwn, [matches(r'^/v1/party/[0-9a-f]{32}$')]);
      expect(atFriends, atOwn, reason: 'the same code, the same room');
      expect(atOwn.single.toUpperCase(), isNot(contains(code)));
    });

    test('without a server there is none', () async {
      await expectLater(
        over().read(partyServerProvider).doorOf('M4K7PX2Q'),
        throwsStateError,
      );
    });
  });

  test('fifty of the longest messages are heard', () async {
    final all = 'x' * (50 * 2600);
    final wire = await talks([all]);
    expect(await wire.heard.first, all);
    wire.close();
  });

  for (final (what, word) in <(String, Object)>[
    ('something too long', 'x' * 300001),
    ('bytes', <int>[1, 2, 3]),
  ]) {
    test('it closes on $what, and hands it on to nobody', () async {
      final wire = await talks([word]);
      expect(await wire.heard.toList(), everyElement(isNull));
      expect(wire.closeCode, isNotNull);
      // Leaving says goodbye, and mustn't fail on a connection that is gone.
      expect(() => wire.say('bye'), returnsNormally);
    });
  }

  test('what is said after its end goes nowhere', () async {
    final wire = await talks(['hello']);
    expect(await wire.heard.first, 'hello');
    wire.close();
    expect(() => wire.say('bye'), returnsNormally);
    expect(wire.close, returnsNormally);
  });
}
