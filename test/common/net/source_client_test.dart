// The player's own requests, a source's check and a licence's fetch, with DNS
// over HTTPS: a service on loopback, and a site only that service knows. No
// name leaves the Mac.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_net/sky_net.dart'
    show DohProvider, DohResolver, DohSettings;
import 'package:sky_test/sky_test.dart' show TestDohServer;
import 'package:skystream/features/player/domain/clear_key.dart';
import 'package:skystream/features/player/domain/source_client.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';

void main() {
  // Made up: the key ID counts up from 0, the key down from 255.
  String hex(int Function(int i) byte) =>
      [for (var i = 0; i < 16; i++) byte(i).toRadixString(16).padLeft(2, '0')]
          .join();
  final kid = hex((i) => i);
  final key = hex((i) => 255 - i);

  late TestDohServer service;
  late HttpServer site;
  late DohResolver resolver;
  late List<String> asked;

  setUp(() async {
    asked = [];
    service = await TestDohServer.start(zone: {'media.test': '127.0.0.1'});
    site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    site.listen((request) async {
      asked.add('${request.method} ${request.uri.path}');
      if (request.uri.path == '/key') {
        request.response.write(jsonEncode({'kid': kid, 'key': key}));
      } else {
        request.response.headers.contentType = ContentType('video', 'mp4');
        request.response.add(List.filled(64, 0));
      }
      await request.response.close();
    });
    resolver = DohResolver();
    useSourceDns(resolver);
    addTearDown(() async {
      useSourceDns(null);
      await resolver.close();
      await site.close(force: true);
      await service.close();
    });
  });

  void switchOn() => resolver.apply(
    DohSettings(
      enabled: true,
      provider: DohProvider.custom,
      customUrl: '${service.endpoint}',
    ),
  );

  StreamResult film() => StreamResult(
    url: 'http://media.test:${site.port}/film.mp4',
    source: 'Test',
    licenseUrl: 'http://media.test:${site.port}/key',
    drmKid: kid,
  );

  test('the check of a source finds a site only the service knows', () async {
    switchOn();
    // The site ignores byte ranges, so its film plays, but only from the start.
    expect(await probeSource(film()), ProbeOutcome.unseekable);
    expect(asked, ['GET /film.mp4']);
    expect(service.questions.map((question) => question.name).toSet(), {
      'media.test',
    });
  });

  test("and so does the fetch of a licence's key", () async {
    switchOn();
    expect(await fetchClearKeys(film()), {kid: key});
    expect(asked, ['POST /key']);
  });

  test("with the setting off, or no resolver, it is package:http's own "
      'client', () async {
    Future<ProbeOutcome> check() => http.runWithClient(
      () => probeSource(film()),
      () => MockClient((_) async => http.Response('', 206)),
    );
    resolver.apply(const DohSettings());
    expect(await check(), ProbeOutcome.healthy);
    useSourceDns(null);
    expect(await check(), ProbeOutcome.healthy);
    expect(service.questions, isEmpty);
    expect(asked, isEmpty);
  });
}
