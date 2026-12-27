// One film over several connections (plan 5B, 5B-6). Several are an extra:
// nobody's film may fail that would have come whole over one, and "all is there"
// is what the list says, never the length of the part.
import 'dart:async';
import 'dart:math' as math;

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/examples.dart';
import '../support/film_bench.dart';

const _path = '${FilmBench.target}.mp4';

/// Holds each stretch up for a moment, as any line does. Without it the server
/// has answered one request before the next one comes, and none has company.
Future<void> _aMoment() =>
    Future<void>.delayed(const Duration(milliseconds: 2));

void main() {
  late FilmBench bench;
  // Eleven pieces, the last one short.
  final film = SeedFilm(1, 20700);

  setUp(() async => bench = await FilmBench.start(limits: severalLimits));
  tearDown(() => bench.close());

  void serve(List<ServerStep> steps) => bench.server.at('/film', steps);

  List<ServedRequest> requests() => bench.server.requestsAt('/film');

  /// How many requests were answered at the same time, at the most.
  int most() => requests()
      .map((it) => it.alongside + 1)
      .fold(0, (a, b) => math.max(a, b));

  void expectDone(FilmEnd end, SeedFilm film) {
    expect(end, isA<FilmDone>());
    final there = bench.files.contentOf(_path)!;
    expect(film.firstWrong(0, there), isNull);
    expect(there.length, film.size);
    expect(bench.files.contentOf(bench.part), isNull);
    expect(bench.journal.phase, JournalPhase.done);
  }

  Future<void> until(bool Function() isSo) async {
    while (!isSo()) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// Lets one stretch after the other through, until [isSo].
  Future<void> letUntil(Valve valve, bool Function() isSo) async {
    while (!isSo()) {
      valve.let();
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  group('the next piece', () {
    ByteRanges have(List<(int, int)> all) =>
        all.fold(ByteRanges.none, (sum, it) => sum.add(it.$1, it.$2));
    ByteRange? next(
      List<(int, int)> there, [
      List<(int, int)> underWay = const [],
    ]) => nextPiece(
      have(there),
      [for (final (from, to) in underWay) (from: from, to: to)],
      size: 95,
      pieceBytes: 10,
    );

    test('is the first that is missing and that nobody loads', () {
      expect(next([]), (from: 0, to: 10));
      expect(next([], [(0, 10), (10, 20)]), (from: 20, to: 30));
      expect(next([(0, 20)], [(30, 40)]), (from: 20, to: 30));
      // One further back has ended first.
      expect(next([(0, 20), (30, 40)], [(20, 30)]), (from: 40, to: 50));
    });

    test('goes up to the next border, and to no byte that is there', () {
      expect(next([(0, 13)]), (from: 13, to: 20));
      expect(next([(0, 13), (17, 50)]), (from: 13, to: 17));
      expect(next([(0, 13), (17, 50)], [(13, 17)]), (from: 50, to: 60));
    });

    test('at the end is short, and then there is none', () {
      expect(next([(0, 90)]), (from: 90, to: 95));
      expect(next([(0, 90)], [(90, 95)]), isNull);
      expect(next([(0, 95)]), isNull);
    });
  });

  group('a film', () {
    for (final count in [2, 4, 8]) {
      test('comes over $count connections, each byte once', () async {
        final valve = Valve();
        serve([SendFilm(film, stretch: 500, valve: valve.next)]);
        final run = await bench.prepare(mayOpen: () => count);
        final end = run.run();
        valve.let(4);
        // One that has ended can still wait at the valve, so that alone would
        // say too early that all are there.
        await until(() => valve.waiting >= count && most() >= count);
        expect(run.isArriving, isTrue);
        valve.open();
        expectDone(await end, film);
        // The site may not have seen yet that the first one is gone.
        expect(most(), inInclusiveRange(count, count + 1));
        expect(run.wantsOne, isFalse);
        // The first one goes until the film is known, and the others ask for
        // what is missing alone.
        final others = requests().skip(1).toList();
        expect(requests().first.to, isNull);
        final from = [for (final it in others) it.from!]..sort();
        expect(from.toSet(), hasLength(from.length));
        for (final it in others) {
          expect(it.to! - it.from!, lessThanOrEqualTo(2000));
        }
        expect(
          others.fold(0, (sum, it) => sum + it.to! - it.from!),
          lessThan(film.size),
        );
      });
    }

    test('comes once also when the disk takes its time over a sync', () async {
      serve([SendFilm(film, stretch: 300)]);
      var syncs = 0;
      bench.files.onStep = (step, path) async {
        if (step != DiskStep.sync || path != bench.part) return;
        syncs++;
        await _aMoment();
      };
      expectDone(await bench.run(connections: 4), film);
      // What arrives during one sync goes with the next, so a calm computer
      // needs fewer than a busy one. It only has to be more than the last one.
      expect(syncs, greaterThan(1));
      final from = [for (final it in requests().skip(1)) it.from!];
      expect(from.toSet(), hasLength(from.length));
    });

    test('that is small, or of a site without ranges, has one', () async {
      final small = SeedFilm(1, 7900);
      serve([SendFilm(small)]);
      expectDone(await bench.run(connections: 8), small);
      expect(bench.asked(), [0]);

      bench.disk = null;
      serve([SendFilm(film, ranges: false)]);
      expectDone(await bench.run(connections: 8), film);
      expect(most(), 1);
      expect(requests(), hasLength(2));
    });

    test('of which one piece is missing has one', () async {
      serve([SendFilm(film, cutAt: 19000)]);
      await bench.run();
      serve([SendFilm(film)]);
      expectDone(await bench.run(connections: 8), film);
      expect(bench.asked(), [0, 18500]);
    });

    test('has no hole that is longer than the pieces under way', () async {
      const count = 4;
      serve([SendFilm(film, stretch: 300)]);
      final run = await bench.prepare(mayOpen: () => count);
      var holes = 0;
      bench.files.onStep = (step, path) async {
        if (step != DiskStep.write || path != bench.part) return;
        holes = math.max(
          holes,
          bench.files.contentOf(path)!.length - run.bytes,
        );
      };
      expectDone(await run.run(), film);
      // One stretch is written and not counted yet, in each of them.
      expect(holes, lessThanOrEqualTo(count * (2000 + 1000)));
    });

    test('has as many as it may have at each moment', () async {
      final valve = Valve();
      serve([SendFilm(film, stretch: 500, valve: valve.next)]);
      var may = 2;
      final run = await bench.prepare(mayOpen: () => may);
      final end = run.run();
      valve.let(4);
      await until(() => valve.waiting >= 2);
      may = 5;
      while (valve.waiting < 5 || most() < 5) {
        valve.let();
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      may = 1;
      while (bench.files.contentOf(_path) == null && valve.waiting != 1) {
        valve.let();
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      final asked = requests().length;
      valve.open();
      expectDone(await end, film);
      expect(most(), inInclusiveRange(5, 6));
      expect(
        requests().skip(asked).map((it) => it.alongside),
        everyElement(lessThanOrEqualTo(1)),
      );
    });
  });

  group('its end there first, and the middle not', () {
    /// Holds up what is asked for from the place [from] on, until all the rest
    /// is there.
    Future<FilmRun> allBut(int from, int to) async {
      final valve = Valve();
      serve([
        SendFilm(film, when: (it) => it.from == from, valve: valve.next),
        SendFilm(film),
      ]);
      final run = await bench.prepare(mayOpen: () => 3);
      run.run().ignore();
      await until(() => run.bytes >= film.size - (to - from));
      return run;
    }

    test('is not whole, although the part is as long as the film', () async {
      final run = await allBut(4000, 6000);
      expect(bench.files.contentOf(bench.part), hasLength(film.size));
      expect(bench.files.contentOf(_path), isNull);
      expect(await run.stop(), isA<FilmPaused>());
      expect(bench.journal.phase, JournalPhase.paused);
      expect(bench.journal.have.firstGap(film.size), (from: 4000, to: 6000));
      expect(bench.files.contentOf(_path), isNull);

      // And what is missing comes with what stands on both sides of it.
      final asked = requests().length;
      serve([SendFilm(film)]);
      expectDone(await bench.run(), film);
      final last = requests().skip(asked).single;
      expect((last.from, last.to), (3500, 6500));
    });

    test('is not whole after a kill, or a power cut, either', () async {
      for (final isKill in [true, false]) {
        bench.disk = null;
        final run = await allBut(4000, 6000);
        bench.files.powerFailsAfter = 0;
        await expectLater(run.stop(), throwsA(isA<PowerFailure>()));
        isKill ? bench.files.kill() : bench.files.powerCut(Survivors.lengths);
        expect(bench.files.contentOf(_path), isNull);
        serve([SendFilm(film)]);
        expectDone(await bench.run(connections: 3), film);
      }
    });
  });

  group('one that gets anything else ends them all, and one alone goes on', () {
    for (final (name, step) in <(String, ServerStep)>[
      ('a 403', const SendStatus(403, when: Asked.inCompany)),
      ('a 429', const SendStatus(429, when: Asked.inCompany)),
      ('a 503', const SendStatus(503, when: Asked.inCompany)),
      ('a page', const SendText.page(when: Asked.inCompany)),
      ('a line cut at once', const HangsUp(when: Asked.inCompany)),
      ('a cut', SendFilm(film, cutAfter: 700, when: Asked.inCompany)),
      ('nothing', SendFilm(film, cutAfter: 0, when: Asked.inCompany)),
      ('the whole film', SendFilm(film, ranges: false, when: Asked.inCompany)),
      ('another place', SendFilm(film, shift: 100, when: Asked.inCompany)),
      ('another size', SendFilm(SeedFilm(1, 20900), when: Asked.inCompany)),
    ]) {
      test('$name in company', () async {
        serve([step, SendFilm(film, stretch: 300, valve: _aMoment)]);
        final run = await bench.prepare(mayOpen: () => 8);
        expectDone(await run.run(), film);
        expect(run.wantsOne, isTrue);
        final inCompany = requests().where((it) => it.alongside > 0);
        expect(inCompany.length, inInclusiveRange(1, 24));
        expect(requests().last.alongside, 0);
      });
    }

    test('and a refusal right after it is no verdict yet', () async {
      serve([
        SendFilm(film, stretch: 300, when: Asked.first(3)),
        const SendStatus(403),
      ]);
      final run = await bench.prepare(mayOpen: () => 4);
      expect(await run.run(), isA<FilmRefusedInCompany>());
      expect(run.wantsOne, isTrue);
      expect(bench.journal.have.bytes, greaterThan(0));
      // The next run is alone from its start, and hears one.
      final end = await bench.run();
      expect((end as FilmStopped).reason, StopReason.refused);
      serve([SendFilm(film)]);
      expectDone(await bench.run(connections: 4), film);
    });

    test('but a lost line says nothing about their number', () async {
      serve([
        SendFilm(film, stretch: 300, when: Asked.first(3)),
        const HangsUp(),
      ]);
      final run = await bench.prepare(mayOpen: () => 4);
      expect(await run.run(), isA<FilmCut>());
      expect(run.wantsOne, isFalse);
    });

    test('and it can be stopped in the moment that it waits', () async {
      bench.limits = const EngineLimits(
        stretchBytes: 1000,
        compareBytes: 500,
        pieceBytes: 2000,
        severalFromBytes: 8000,
        cutPause: Duration(hours: 1),
      );
      serve([
        const SendStatus(403, when: Asked.inCompany),
        SendFilm(film, stretch: 300, valve: _aMoment),
      ]);
      final run = await bench.prepare(mayOpen: () => 4);
      final end = run.run();
      await until(() => requests().any((it) => it.alongside > 0));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await run.stop();
      expect(await end, isA<FilmPaused>());
    });
  });

  group('stopped', () {
    test('after each write, it goes on with another number', () async {
      final counts = [1, 2, 4, 8, 3];
      for (var writes = 1; writes < 24; writes += 2) {
        bench.disk = null;
        serve([SendFilm(film, stretch: 400)]);
        final run = await bench.prepare(
          mayOpen: () => counts[writes % counts.length],
        );
        var left = writes;
        Future<FilmEnd>? stopping;
        bench.files.onStep = (step, path) async {
          if (step == DiskStep.write && path == bench.part && --left == 0) {
            stopping = run.stop();
          }
        };
        final end = await run.run();
        await stopping;
        bench.files.onStep = null;
        expect(end, anyOf(isA<FilmPaused>(), isA<FilmDone>()));
        for (final range in bench.journal.have.all) {
          final part = bench.files.contentOf(bench.part);
          if (part == null) break;
          expect(
            film.firstWrong(range.from, part.sublist(range.from, range.to)),
            isNull,
          );
        }
        expectDone(
          await bench.run(connections: counts[(writes + 2) % counts.length]),
          film,
        );
      }
    });
  });

  group('never two films in one', () {
    /// Loads every other piece from 4,000 on: 6,000 to 8,000, 10,000 to 12,000
    /// and 14,000 to 16,000 are there, and what stands before 4,000.
    Future<void> withHoles() async {
      bench.disk = null;
      const held = {4000, 8000, 12000, 16000, 18000, 20000};
      final valve = Valve();
      serve([
        SendFilm(film, when: (it) => held.contains(it.from), valve: valve.next),
        SendFilm(film),
      ]);
      final run = await bench.prepare(mayOpen: () => 8);
      final end = run.run();
      await until(() => run.bytes >= 10000 && valve.waiting >= 5);
      run.stop().ignore();
      await end;
      expect(
        [for (final it in bench.journal.have.all) (it.from, it.to)],
        [(0, 4000), (6000, 8000), (10000, 12000), (14000, 16000)],
      );
    }

    for (final (name, from, to) in [
      ('from a place in the first stretch on', 3000, null),
      ('from a place in the second stretch on', 7000, null),
      ('from the start of the third stretch on', 10000, null),
      ('from a place in a hole on', 8600, null),
      ('from the last stretch on', 15900, null),
      ('at the end of the second stretch', 7800, 8000),
      ('at the beginning of the third', 10000, 10200),
    ]) {
      for (final count in [1, 4]) {
        test('$name, with $count', () async {
          await withHoles();
          final other = film.differing(from, to);
          serve([SendFilm(other)]);
          expectDone(await bench.run(connections: count), other);
        });
      }
    }

    test('quite another one', () async {
      for (final other in [SeedFilm(9, film.size), SeedFilm(9, 30000)]) {
        await withHoles();
        serve([SendFilm(other)]);
        expectDone(await bench.run(connections: 4), other);
      }
    });
  });

  group('the drive', () {
    test('is full: all of them stop, and it goes on later', () async {
      serve([SendFilm(film, stretch: 300)]);
      final run = await bench.prepare(mayOpen: () => 4);
      bench.files.room = 9000;
      final end = await run.run();
      expect((end as FilmStopped).reason, StopReason.noSpace);
      expect(bench.journal.stoppedBy, StopReason.noSpace);
      expect(bench.journal.have.bytes, greaterThan(2000));
      bench.files.room = 100000;
      expectDone(await bench.run(connections: 4), film);
    });

    test('goes while they load', () async {
      final valve = Valve();
      serve([SendFilm(film, stretch: 300, valve: valve.next)]);
      final run = await bench.prepare(mayOpen: () => 4);
      final end = run.run();
      await letUntil(valve, () => run.bytes > 4000);
      bench.files.takeAway(films);
      valve.open();
      expect(((await end) as FilmStopped).reason, StopReason.noAccess);
      bench.files.bringBack(films);
      expectDone(await bench.run(connections: 4), film);
    });

    test('loses the part, or a piece of it, while they load', () async {
      for (final cutTo in [null, 3000]) {
        bench.disk = null;
        final valve = Valve();
        serve([SendFilm(film, stretch: 300, valve: valve.next)]);
        final run = await bench.prepare(mayOpen: () => 4);
        final end = run.run();
        await letUntil(valve, () => run.bytes > 5000);
        if (cutTo == null) {
          await bench.files.delete(bench.part);
        } else {
          final file = await bench.files.open(bench.part, create: false);
          await file.cutTo(cutTo);
          await file.close();
        }
        valve.open();
        expectDone(await end, film);
      }
    });
  });
}
