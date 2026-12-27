// The engine runs in an isolate of its own and looks names up there as the app
// does. Nothing of the app's resolver can go along: its settings cross over as
// plain values, and it is made again on the other side.

import 'dart:io';
import 'dart:isolate';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart';
import 'package:test/test.dart';

/// What one isolate tells the other: plain values, nothing else.
typedef Asked = ({Object? settings, String address});

/// It stands out here, since a closure in a test would take the test's own
/// things along.
Future<Object> _inAnother(Asked asked) =>
    Isolate.run(() => _firstBytes(asked), debugName: 'the engine');

/// Runs in the second isolate: the first bytes of what is at the address, or
/// the kind of the error.
Future<Object> _firstBytes(Asked asked) async {
  final settings = ExecutorSettings.fromPlain(asked.settings);
  final names = DohResolver()..apply(settings.names);
  final client = skyHttpClient(const SkyHttpConfig(gzip: false), doh: names)
    ..connectionTimeout = const Duration(seconds: 30);
  try {
    final request = await client.getUrl(Uri.parse(asked.address));
    final answer = await request.close();
    return [
      Isolate.current.debugName,
      names.status.name,
      await answer.expand((bytes) => bytes).take(8).toList(),
    ];
  } on SocketException {
    return 'SocketException';
  } finally {
    client.close(force: true);
    await names.close();
  }
}

void main() {
  test('a name that only DNS over HTTPS knows is found in a second isolate, by '
      'settings that came as plain values', () async {
    final film = SeedFilm(1, 5000);
    final server = await FilmServer.start();
    addTearDown(server.close);
    server.at('/film', [SendFilm(film)]);
    final names = await NameServer.start({'films.invalid': '127.0.0.1'});
    addTearDown(names.close);
    final address = '${server.address('/film').replace(host: 'films.invalid')}';

    Future<Object> ask({required bool overHttps}) {
      final settings = ExecutorSettings(
        filmsAtOnce: 1,
        connections: 1,
        connectionsInAll: 1,
        names: DohSettings(
          enabled: overHttps,
          provider: DohProvider.custom,
          customUrl: names.address,
        ),
      ).toPlain();
      return _inAnother((settings: settings, address: address));
    }

    expect(await ask(overHttps: true), [
      'the engine',
      'active',
      film.bytes(0, 8),
    ]);
    expect(names.asked, ['films.invalid']);
    expect(server.requests.single.headers['host'], startsWith('films.invalid'));

    // Nobody else knows it, so it was this one.
    expect(await ask(overHttps: false), 'SocketException');
    expect(names.asked, hasLength(1));
    expect(server.requests, hasLength(1));
  });
}
