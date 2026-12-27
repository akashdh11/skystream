import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  test('a client is as its configuration says', () {
    const config = SkyHttpConfig(
      gzip: false,
      idleTimeout: Duration(seconds: 7),
      maxConnectionsPerHost: 3,
    );
    final client = skyHttpClient(config);
    addTearDown(client.close);
    expect(client.autoUncompress, isFalse);
    expect(client.idleTimeout, const Duration(seconds: 7));
    expect(client.maxConnectionsPerHost, 3);
    final usual = skyHttpClient(const SkyHttpConfig());
    addTearDown(usual.close);
    expect(usual.autoUncompress, isTrue);
  });

  test('it lets go of a connection that comes too late', () async {
    // A resolver that isn't ready holds each connection up for the guard's
    // time, which is longer than connecting may take.
    final doh = DohResolver();
    addTearDown(doh.close);
    final client = skyHttpClient(
      const SkyHttpConfig(dohReadyGuard: Duration(seconds: 20)),
      doh: doh,
    )..connectionTimeout = const Duration(milliseconds: 50);
    addTearDown(() => client.close(force: true));
    await expectLater(
      client.getUrl(Uri.parse('http://films.invalid/')),
      throwsA(
        isA<SocketException>().having(
          (error) => error.message,
          'message',
          startsWith('Connection timed out after'),
        ),
      ),
    );
  });
}
