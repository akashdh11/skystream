import 'dart:async';
import 'dart:io';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

const _limits = EngineLimits(stretchBytes: 1000, firstLookBytes: 64);

void main() {
  final film = SeedFilm(1, 10500);
  late FilmServer server;
  late HttpClient client;
  late Connection connection;

  setUp(() async {
    server = await FilmServer.start();
    client = HttpClient()..autoUncompress = false;
    connection = Connection(
      Asker(client, limits: _limits),
      SiteLink('${server.address('/film')}', site: 'films.example'),
      limits: _limits,
    );
  });

  tearDown(() async {
    await connection.leave();
    client.close(force: true);
    await server.close();
  });

  Future<Answered> ask(ServerStep step, {int from = 0, int? until}) {
    server.at('/film', [step]);
    return connection.ask(const Standing.nothing(), from: from, until: until);
  }

  /// Every piece up to the end.
  Stream<List<int>> pieces() async* {
    while (true) {
      final piece = await connection.next();
      if (piece == null) return;
      yield piece;
    }
  }

  test('gives a stretch at most, and all of it in the end', () async {
    // What comes in one go is longer than a stretch, and what trickles in is
    // gathered.
    for (final sent in [100000, 90]) {
      final answered = await ask(SendFilm(film, stretch: sent));
      expect(answered.verdict, isA<FilmFollows>());
      final all = await pieces().toList();
      expect([for (final piece in all) ...piece], film.bytes(0));
      expect(
        [for (final piece in all) piece.length],
        [...List.filled(10, 1000), 500],
      );
      expect(connection.isEndSure, isTrue);
      expect(connection.inHand, 0);
    }
  });

  test('gives what came before a cut first, and then the cut', () async {
    await ask(SendFilm(film, cutAt: 2300, stretch: 100));
    final all = <int>[];
    await expectLater(pieces().forEach(all.addAll), throwsA(isA<CutLine>()));
    expect(all, film.bytes(0, 2300));
    // It stays cut.
    await expectLater(connection.next(), throwsA(isA<CutLine>()));
  });

  test('hands over also a little after a while', () async {
    final valve = Valve();
    unawaited(() async {
      for (var i = 0; i < 40; i++) {
        valve.let();
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }());
    await ask(SendFilm(film, stretch: 100, valve: valve.next));
    final piece = await connection.next();
    expect(piece!.length, inInclusiveRange(200, 999));
  });

  test('and does so when nothing more comes, without losing what does '
      'later', () async {
    final valve = Valve()..let(3);
    await ask(SendFilm(film, stretch: 100, valve: valve.next));
    final since = Stopwatch()..start();
    final all = [...?await connection.next()];
    expect(all, film.bytes(0, 300));
    expect(since.elapsed, lessThan(const Duration(seconds: 10)));
    valve.open();
    await pieces().forEach(all.addAll);
    expect(all, film.bytes(0));
  });

  test(
    'cut while nobody waits for more, it says so when it is asked',
    () async {
      final valve = Valve()..let();
      await ask(SendFilm(film, stretch: 200, cutAt: 400, valve: valve.next));
      expect(await connection.next(), film.bytes(0, 200));
      // The next piece comes later than after the time for handing over.
      final late = connection.next();
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      valve.let();
      expect(await late, film.bytes(200, 400));
      valve.open();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await expectLater(connection.next(), throwsA(isA<CutLine>()));
    },
  );

  test('stopped, it ends at once, whatever it waits for', () async {
    final valve = Valve();
    // For the head of an answer.
    server.at('/film', [const SaysNothing()]);
    final asking = connection.ask(const Standing.nothing());
    await Future<void>.delayed(const Duration(milliseconds: 20));
    connection.stop();
    final answered = await asking;
    expect(answered.verdict, isA<TryAgain>());
    expect(connection.isStopped, isTrue);
    await expectLater(connection.next(), throwsA(isA<CutLine>()));
    // One that is stopped asks nobody any more.
    final before = server.requestsAt('/film').length;
    await connection.ask(const Standing.nothing());
    expect(server.requestsAt('/film'), hasLength(before));

    // For the next bytes.
    final other = Connection(
      Asker(client, limits: _limits),
      SiteLink('${server.address('/film')}', site: 'films.example'),
      limits: _limits,
    );
    server.at('/film', [SendFilm(film, stretch: 100, valve: valve.next)]);
    valve.let();
    await other.ask(const Standing.nothing());
    final next = other.next();
    other.stop();
    // What had come is still given.
    await next.then<void>(
      (piece) => expect(piece, isNotEmpty),
      onError: (Object error) => expect(error, isA<CutLine>()),
    );
    await other.leave();
  });

  test('asked again, it leaves what still was to come', () async {
    await ask(SendFilm(film, stretch: 1500));
    expect(await connection.next(), film.bytes(0, 1000));
    server.at('/film', [SendFilm(film)]);
    final answered = await connection.ask(
      Standing.part(size: film.size),
      from: 7000,
      until: 7400,
    );
    expect((answered.verdict as FilmFollows).from, 7000);
    expect(await connection.next(), film.bytes(7000, 7400));
    expect(await connection.next(), isNull);
  });
}
