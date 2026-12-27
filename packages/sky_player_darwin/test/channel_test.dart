// The device tests' own channel (A04): whoever comes without its headers gets
// nothing from it, so what plays has sent them.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../example/integration_test/support/channel.dart';

void main() {
  test('a channel refuses whoever comes without its headers', () async {
    final media = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => media.close(force: true));
    media.listen((it) {
      it.response.write('a segment');
      it.response.close();
    });
    const ticket = {'Cookie': 'own=made-up', 'Referer': 'http://made-up.test/'};
    final channel = await Channel.open(
      (path) => Uri.http('127.0.0.1:${media.port}', path),
      requires: ticket,
    );
    addTearDown(channel.close);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    Future<int> ask(String path, Map<String, String> headers) async {
      final request = await client.getUrl(channel.uri.resolve(path));
      headers.forEach(request.headers.set);
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    const paths = ['master.m3u8', 'picture.m3u8', 'v480/0/seg000.ts'];
    for (final path in paths) {
      expect(await ask(path, ticket), 200, reason: path);
      expect(channel.asked.last.lacks, isEmpty);
      expect(await ask(path, const {}), 403, reason: path);
      expect(channel.asked.last.lacks, {'Cookie', 'Referer'});
      expect(await ask(path, {'Referer': ticket['Referer']!}), 403);
      expect(channel.asked.last.lacks, {'Cookie'});
      // Another one's cookie is no ticket.
      expect(await ask(path, {...ticket, 'Cookie': 'own=other'}), 403);
    }
    // A key would be a path like any other.
    expect(await ask('any.key', const {}), 403);
    expect(
      '${channel.asked}',
      isNot(anyOf(contains('made-up'), contains('other'))),
      reason: 'a test may print what was asked',
    );
  });
}
