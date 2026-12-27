// Plan 5B, 5B-R19: the site says what a film begins with, so that the part that
// v2 has left of it is found.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_downloads/sky_downloads.dart' show Asker, EngineLimits;
import 'package:sky_downloads/testing.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/film_head.dart';

import 'support/download_bench.dart' show BenchSites;

void main() {
  late FilmServer server;
  late BenchSites sites;
  late FilmHeads heads;
  final film = SeedFilm(1, 300000);

  setUp(() async {
    server = await FilmServer.start();
    sites = BenchSites();
    final asker = Asker(
      HttpClient()..autoUncompress = false,
      limits: const EngineLimits(connectWithin: Duration(seconds: 5)),
    );
    addTearDown(asker.close);
    heads = FilmHeads(asker: asker, sites: sites);
  });
  tearDown(() => server.close());

  SavedLink linkTo(Object address, {int? size, bool isJustChosen = false}) =>
      SavedLink.of(
        StreamResult(url: '$address', source: '', providerName: ''),
        siteOf: sites.siteOf,
        bytes: size,
      )!.copyWith(isJustChosen: isJustChosen);

  Future<FilmHead> says(
    List<ServerStep> steps, {
    int count = 1000,
    int? size,
    bool isJustChosen = false,
  }) {
    server.at('/film', steps);
    final link = linkTo(
      server.address('/film'),
      size: size,
      isJustChosen: isJustChosen,
    );
    return heads.of(link, count: count);
  }

  Matcher begins(int bytes) =>
      isA<HeadIs>().having((it) => it.bytes, 'bytes', film.bytes(0, bytes));

  test('exactly as many bytes as are wanted, of any site', () async {
    expect(await says([SendFilm(film)]), begins(1000));
    final asked = server.requestsAt('/film').single;
    expect((asked.method, asked.from), ('GET', 0));
    // One that knows no ranges sends all of it, and isn't listened to for long.
    expect(await says([SendFilm(film, ranges: false)]), begins(1000));
    expect(await says([SendFilm(film)], count: 900000), begins(300000));
  });

  test('a site that refuses gives none, and one that is busy or silent may '
      'later', () async {
    expect(await says(const [SendStatus(403)]), isA<HeadRefused>());
    Matcher later({required bool isBusy}) =>
        isA<HeadLater>().having((it) => it.isBusy, 'isBusy', isBusy);
    // Without https it may be a hotel's page that wants a sign-in.
    expect(await says(const [SendText.page()]), later(isBusy: false));
    expect(await says(const [SendStatus(503)]), later(isBusy: true));
    expect(await says(const [HangsUp()]), later(isBusy: false));
    await server.close();
    expect(
      await heads.of(linkTo('http://127.0.0.1:1/film'), count: 10),
      later(isBusy: false),
    );
  });

  test('a short clip in the place of a film that is gone says nothing of the '
      'film', () async {
    expect(await says([SendFilm(film)], size: 700000), isA<HeadRefused>());
    expect(await says([SendFilm(film)], size: 500000), begins(1000));
    // What the person has just chosen may be another film.
    expect(
      await says([SendFilm(film)], size: 700000, isJustChosen: true),
      begins(1000),
    );
  });

  test('a bot check is solved once', () async {
    expect(await says([SendText.botCheck()]), isA<HeadRefused>());
    expect(sites.solved, hasLength(1));
    sites.onSolve = (_) async => {'cf_clearance': 'passed'};
    expect(await says([SendText.botCheck(), SendFilm(film)]), begins(1000));
    sites
      ..cookies.clear()
      ..onSolve = (_) async => throw StateError('no browser');
    expect(await says([SendText.botCheck()]), isA<HeadLater>());
  });

  test('one film at a time at one site', () async {
    final gate = Valve();
    server
      ..at('/first', [SendFilm(film, valve: gate.next)])
      ..at('/second', [SendFilm(film)]);
    final first = heads.of(linkTo(server.address('/first')), count: 1000);
    final second = heads.of(linkTo(server.address('/second')), count: 1000);
    while (server.requestsAt('/first').isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.requestsAt('/second'), isEmpty);
    gate.open();
    expect(await first, begins(1000));
    expect(await second, begins(1000));
  });
}
