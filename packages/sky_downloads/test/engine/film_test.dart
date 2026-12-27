// One film, from its first byte to its place (plan 5B, 5B-5): what R7's table
// says of an answer is done here, on a disk that forgets and against a server
// that misbehaves.
import 'dart:async';
import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/disk_contract.dart';
import '../support/examples.dart';
import '../support/film_bench.dart';

const _path = '${FilmBench.target}.mp4';

void main() {
  late FilmBench bench;
  final film = SeedFilm(1, 20000);

  setUp(() async => bench = await FilmBench.start());
  tearDown(() => bench.close());

  void serve(List<ServerStep> steps, [String path = '/film']) =>
      bench.server.at(path, steps);

  /// What stands at [path] now.
  List<int>? at(String path) => bench.files.contentOf(path);

  /// That the film is there, whole, at [path], and nothing else of it.
  void expectDone(FilmEnd end, SeedFilm film, {String path = _path}) {
    expect(end, isA<FilmDone>());
    expect((end as FilmDone).path, path);
    expect(end.size, film.size);
    expect(film.firstWrong(0, at(path)!), isNull);
    expect(at(path)!.length, film.size);
    expect(at(bench.part), isNull);
    expect(bench.journal.phase, JournalPhase.done);
    expect(bench.journal.file, path);
  }

  FilmCut cut(FilmEnd end) {
    expect(end, isA<FilmCut>());
    return end as FilmCut;
  }

  StopReason stopped(FilmEnd end) {
    expect(end, isA<FilmStopped>());
    return (end as FilmStopped).reason;
  }

  /// Loads the first [bytes] of [film], and leaves the part.
  Future<void> begin(SeedFilm film, int bytes, {bool ranges = true}) async {
    serve([SendFilm(film, ranges: ranges, cutAt: bytes)]);
    final end = cut(await bench.run());
    expect(end.further, bytes);
    expect(bench.journal.have, ByteRanges.none.add(0, bytes));
  }

  group('a film', () {
    test('comes in one go, and has its name for good', () async {
      serve([SendFilm(film)]);
      final run = await bench.prepare();
      expect((run.bytes, run.total, run.isArriving), (0, null, false));
      expectDone(await run.run(), film);
      expect(bench.asked(), [0]);
      bench.files.powerCut();
      expect(film.firstWrong(0, at(_path)!), isNull);
      expect(bench.journal.phase, JournalPhase.done);
    });

    test('that was done already is done again, without a question', () async {
      serve([SendFilm(film)]);
      await bench.run();
      expectDone(await bench.run(), film);
      expect(bench.asked(), [0]);
    });

    test('goes on after a cut, 64 KB before it', () async {
      await begin(film, 7000);
      expect(bench.journal.size, film.size);
      expect(bench.journal.phase, JournalPhase.going);
      serve([SendFilm(film)]);
      expectDone(await bench.run(), film);
      expect(bench.asked(), [0, 6500]);
    });

    test('without ranges is read from its start, and what is there is not '
        'written again', () async {
      await begin(film, 7000, ranges: false);
      serve([SendFilm(film, ranges: false, cutAt: 5000)]);
      final again = cut(await bench.run());
      expect((again.further, again.ranges), (0, false));
      expect(bench.journal.have.bytes, 7000);
      final lengths = <int>[];
      bench.files.onStep = (step, path) async {
        if (step == DiskStep.write && path == bench.part) {
          lengths.add(at(path)!.length);
        }
      };
      serve([SendFilm(film, ranges: false)]);
      expectDone(await bench.run(), film);
      expect(lengths.first, greaterThan(7000));
      expect(lengths, hasLength(lessThan(15)));
    });

    test('of a site that gives a little at a time comes all the same, and '
        'nothing twice', () async {
      serve([_Little(film, 3000)]);
      expectDone(await bench.run(), film);
      expect(bench.asked(), [0, 3000, 6000, 9000, 12000, 15000, 18000]);
    });

    test('says how far it is while it comes', () async {
      final valve = Valve();
      serve([SendFilm(film, stretch: 1000, valve: valve.next)]);
      final run = await bench.prepare();
      final end = run.run();
      valve.let(5);
      while (run.bytes < 4000) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect((run.total, run.isArriving), (film.size, true));
      valve.open();
      await end;
    });
  });

  group('whose size nobody says', () {
    test('ends where a second answer ends too', () async {
      serve([SendFilm(film, saysSize: false)]);
      expectDone(await bench.run(), film);
      expect(bench.asked(), [0, 19500]);
    });

    test('was only cut when the second answer brings more', () async {
      serve([
        SendFilm(
          film,
          saysSize: false,
          ranges: false,
          cutAt: 8000,
          when: Asked.first(),
        ),
        SendFilm(film, saysSize: false, ranges: false),
      ]);
      expectDone(await bench.run(), film);
      expect(bench.asked(), [0, 7500, 19500]);
    });

    test('is not done when the second answer ends before it', () async {
      serve([
        SendFilm(film, saysSize: false, ranges: false, when: Asked.first()),
        SendFilm(film, saysSize: false, ranges: false, cutAt: 9000),
      ]);
      expect(cut(await bench.run()).further, film.size);
      expect(at(_path), isNull);
    });

    test('is longer than was said once: its end is looked for anew', () async {
      await begin(film, 7000);
      expect(bench.journal.size, film.size);
      final longer = SeedFilm(1, 23000);
      serve([SendFilm(longer, saysSize: false, ranges: false)]);
      expectDone(await bench.run(), longer);
    });
  });

  group('another film', () {
    test('that differs only at the end of what is there goes on from the last '
        'place that is the same', () async {
      await begin(film, 9000);
      final other = film.differing(8200);
      serve([SendFilm(other)]);
      expectDone(await bench.run(), other);
      // 500 back it differs too soon, 2,000 back it doesn't.
      expect(bench.asked(), [0, 8500, 7000]);
      expect(bench.journal.restarts, 1);
    });

    test('that differs from the middle on is found further back', () async {
      await begin(film, 9000);
      final other = film.differing(4000);
      serve([SendFilm(other)]);
      expectDone(await bench.run(), other);
      expect(bench.asked(), [0, 8500, 7000, 3000]);
    });

    test('that differs from its start on begins anew', () async {
      await begin(film, 9000);
      final other = SeedFilm(2, film.size);
      serve([SendFilm(other)]);
      expectDone(await bench.run(), other);
      expect(bench.asked(), [0, 8500, 7000, 3000, 0]);
      expect(bench.journal.restarts, 1);
    });

    test(
      'without ranges is written from the first byte that differs',
      () async {
        await begin(film, 9000, ranges: false);
        final other = film.differing(4000);
        serve([SendFilm(other, ranges: false)]);
        expectDone(await bench.run(), other);
        expect(bench.asked(), hasLength(2));
      },
    );

    test(
      'of another size begins anew, a larger one and a smaller one',
      () async {
        for (final other in [SeedFilm(2, 23000), SeedFilm(3, 15000)]) {
          bench.disk = null;
          await begin(film, 9000);
          serve([SendFilm(other)]);
          expectDone(await bench.run(), other);
        }
      },
    );

    test('that is a clip refuses the link, and costs nothing', () async {
      await begin(film, 9000);
      for (final ranges in [true, false]) {
        serve([SendFilm(SeedFilm(4, 2000), ranges: ranges)]);
        expect(stopped(await bench.run()), StopReason.refused);
        expect(bench.journal.have.bytes, 9000);
      }
    });

    test('that is a clip of which nobody says how long it is costs nothing '
        'either, and a link just chosen may bring it', () async {
      await begin(film, 9000);
      final small = SeedFilm(4, 2000);
      final clip = SendFilm(small, ranges: false, saysSize: false);
      serve([clip]);
      expect(stopped(await bench.run()), StopReason.refused);
      expect(bench.journal.have.bytes, 9000);
      // The film itself, from a site that never says its size, goes on.
      serve([SendFilm(film, ranges: false, saysSize: false)]);
      expectDone(await bench.run(), film);

      bench.disk = null;
      await begin(film, 9000);
      serve([clip], '/new');
      expectDone(
        await bench.run(recipe: bench.recipe(path: '/new', justChosen: true)),
        small,
      );
    });

    test('that is a clip is refused with nothing there, when the app knows '
        'how long the film is', () async {
      final small = SeedFilm(4, 2000);
      final known = bench.recipe(size: film.size);
      for (final ranges in [true, false]) {
        serve([SendFilm(small, ranges: ranges)]);
        expect(stopped(await bench.run(recipe: known)), StopReason.refused);
        expect(at(_path), isNull);
      }
      // The person has chosen it, and what is known is of the link before.
      serve([SendFilm(small)], '/new');
      expectDone(
        await bench.run(
          recipe: bench.recipe(path: '/new', justChosen: true, size: film.size),
        ),
        small,
      );
    });

    test('that is a clip is taken from a link just chosen, once', () async {
      await begin(film, 9000);
      final small = SeedFilm(4, 2000);
      serve([SendFilm(small)], '/new');
      final chosen = bench.recipe(path: '/new', justChosen: true);
      expectDone(await bench.run(recipe: chosen), small);

      // Once the link has brought something, it is a link like any other.
      bench.disk = null;
      await begin(film, 9000);
      serve([SendFilm(film, cutAt: 12000)], '/new');
      cut(await bench.run(recipe: chosen));
      serve([SendFilm(small)], '/new');
      expect(stopped(await bench.run(recipe: chosen)), StopReason.refused);
      expect(bench.journal.have.bytes, 12000);
    });

    test('each time ends for good at the third time', () async {
      await begin(film, 9000);
      for (var seed = 2; seed < 4; seed++) {
        serve([SendFilm(SeedFilm(seed, 20000 + seed), cutAt: 9000)]);
        cut(await bench.run());
      }
      serve([SendFilm(SeedFilm(5, 21000))]);
      expect(stopped(await bench.run()), StopReason.other);
      expect(bench.journal.phase, JournalPhase.stopped);
      expect(bench.journal.have.bytes, 9000);
      // A link that the person has just chosen counts from the beginning.
      serve([SendFilm(film)], '/new');
      expectDone(
        await bench.run(recipe: bench.recipe(path: '/new', justChosen: true)),
        film,
      );
      expect(bench.journal.restarts, 0);
    });

    test('from the middle on, each time, ends for good too', () async {
      await begin(film, 9000);
      final films = [film.differing(4000), film];
      for (var time = 1; time < smallLimits.goesBackMost; time++) {
        serve([SendFilm(films[(time - 1) % 2], cutAt: 9000)]);
        cut(await bench.run());
        expect(bench.journal.restarts, time);
      }
      serve([SendFilm(films[(smallLimits.goesBackMost - 1) % 2])]);
      expect(stopped(await bench.run()), StopReason.other);
      expect(bench.journal.have.bytes, 9000);
    });

    test('a new link to the same film goes on', () async {
      await begin(film, 9000);
      serve([SendFilm(film)], '/new');
      expectDone(
        await bench.run(recipe: bench.recipe(path: '/new', justChosen: true)),
        film,
      );
      expect(bench.asked('/new'), [8500]);
    });
  });

  group('an answer', () {
    test(
      'that is no film ends it with the reason, and the part stays',
      () async {
        await begin(film, 9000);
        for (final (step, reason) in <(ServerStep, StopReason)>[
          (const SendStatus(403), StopReason.refused),
          (const SendStatus(404), StopReason.refused),
          // What is there came as a film.
          (const SendText.playlist(), StopReason.refused),
          (SendText.botCheck(), StopReason.botCheck),
        ]) {
          serve([step]);
          expect(stopped(await bench.run()), reason);
          expect(bench.journal.stoppedBy, reason);
          expect(bench.journal.have.bytes, 9000);
        }
      },
    );

    test(
      'that is a playlist is for a stream, when no film was begun',
      () async {
        serve([const SendText.playlist()]);
        expect(await bench.run(), isA<FilmIsStream>());
        expect(bench.journal.phase, JournalPhase.going);

        await begin(film, 9000);
        serve([const SendText.playlist()], '/another');
        expect(
          await bench.run(
            recipe: bench.recipe(path: '/another', justChosen: true),
          ),
          isA<FilmIsStream>(),
        );
        // It is the stream's to throw away, once it has something of its own.
        expect(bench.journal.have.bytes, 9000);
      },
    );

    test('that is a playlist is for a stream, when what is there is a playlist '
        'too', () async {
      // As v2 has left it: it took the list for the film.
      final list = utf8.encode('#EXTM3U\n#EXTINF:5,\na.ts\n');
      await bench.files.makeFolder(p.dirname(bench.part), below: films);
      await bench.put(bench.part, list);
      serve([const SendText.playlist()]);
      expect(
        await bench.run(recipe: bench.recipe(there: list.length)),
        isA<FilmIsStream>(),
      );
    });

    test('that settles nothing asks for another try', () async {
      await begin(film, 9000);
      for (final (step, reason) in <(ServerStep, TryAgainReason)>[
        (const SendStatus(503, retryAfter: '7'), TryAgainReason.busy),
        (const SendText.page(), TryAgainReason.signIn),
        (const HangsUp(), TryAgainReason.cut),
      ]) {
        serve([step]);
        final end = cut(await bench.run());
        expect((end.why.why, end.further), (reason, 0));
        expect(bench.journal.have.bytes, 9000);
      }
      serve([const SendStatus(429, retryAfter: '7')]);
      expect(cut(await bench.run()).why.after, const Duration(seconds: 7));
    });

    test('that refuses in company is no verdict on the link', () async {
      serve([const SendStatus(403)]);
      expect(
        await bench.run(isInCompany: () => true),
        isA<FilmRefusedInCompany>(),
      );
      expect(bench.journal.phase, JournalPhase.going);
    });

    test(
      'that ends before anything new is asked for later, and not for ever',
      () async {
        await begin(film, 9000);
        serve([_Little(film, 9000, end: true)]);
        final end = cut(await bench.run());
        expect((end.why.why, end.further), (TryAgainReason.notUnderstood, 0));
        expect(bench.asked().length, lessThan(5));
      },
    );
  });

  group('stopped', () {
    test('at any place it goes on, and is right to the byte', () async {
      for (final ranges in [true, false]) {
        bench.disk = null;
        var stops = 0;
        FilmEnd end;
        do {
          final valve = Valve();
          serve([
            SendFilm(film, ranges: ranges, stretch: 700, valve: valve.next),
          ]);
          final run = await bench.prepare();
          final ended = run.run();
          // Each run gets a little further than the one before.
          valve.let(++stops * 2);
          await Future<void>.delayed(const Duration(milliseconds: 15));
          final paused = run.stop();
          valve.open();
          end = await paused;
          expect(await ended, same(end));
          if (end is FilmPaused) {
            expect(bench.journal.phase, JournalPhase.paused);
            expect(film.firstWrong(0, at(bench.part)!), isNull);
          }
          expect(stops, lessThan(60));
        } while (end is! FilmDone);
        expectDone(end, film);
        expect(stops, greaterThan(5));
      }
    });

    test('before it has begun, and while the site says nothing', () async {
      serve([const SaysNothing()]);
      final early = await bench.prepare();
      expect(await early.stop(), isA<FilmPaused>());
      expect(bench.asked(), isEmpty);
      final late = await bench.prepare();
      final end = late.run();
      while (bench.asked().isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(await late.stop(), isA<FilmPaused>());
      expect(await end, isA<FilmPaused>());
    });
  });

  group('its place', () {
    test('has the ending that the film itself tells', () async {
      final matroska = SeedFilm(
        6,
        5000,
        head: [
          0x1a,
          0x45,
          0xdf,
          0xa3,
          0x42,
          0x82,
          0x88,
          ...'matroska'.codeUnits,
        ],
      );
      serve([SendFilm(matroska)]);
      expectDone(await bench.run(), matroska, path: '${FilmBench.target}.mkv');
    });

    test('is never the one of another file', () async {
      serve([SendFilm(film)]);
      await bench.files.makeFolder('$films/A title', below: films);
      await bench.put(_path, [1, 2, 3]);
      await bench.put('${FilmBench.target} (2).mp4', const []);
      expectDone(await bench.run(), film, path: '${FilmBench.target} (3).mp4');
      expect(at(_path), [1, 2, 3]);
      expect(at('${FilmBench.target} (2).mp4'), isEmpty);
    });

    test('is found also when its folder was deleted meanwhile', () async {
      await begin(film, 9000);
      expect(await bench.files.hasFolder('$films/A title'), isFalse);
      serve([SendFilm(film)]);
      expectDone(await bench.run(), film);
    });

    test(
      'is never outside the folder of its films, by a link either',
      () async {
        serve([SendFilm(film)]);
        bench.files.leadOut('$films/A title');
        expect(stopped(await bench.run()), StopReason.noAccess);
        expect(at(_path), isNull);
        // Nor is a folder made there.
        expect(await bench.files.hasFolder('$films/A title'), isFalse);
        expect(bench.journal.isWhole, isTrue);

        bench
          ..disk = null
          ..files.leadOut('$films/.parts');
        expect(stopped(await bench.run()), StopReason.noAccess);
        expect(at(bench.part), isNull);
        expect(await bench.files.hasFolder('$films/.parts'), isFalse);
        expect(
          () => recipeOf('v3-a', title: '../../else'),
          throwsArgumentError,
        );
      },
    );

    test('waits for a virus scanner that looks at it right after it got its '
        'name', () async {
      serve([SendFilm(film)]);
      // Opening it is tried ten times by itself, which takes a second.
      bench.limits = const EngineLimits(
        syncBytes: 3000,
        stretchBytes: 1000,
        firstLookBytes: 64,
        renameWithin: Duration(seconds: 3),
      );
      var opened = 0;
      bench.files.onStep = (step, path) async {
        if (step != DiskStep.open || path != _path || ++opened > 14) return;
        throw const DiskException(DiskTrouble.refused, code: 5);
      };
      expectDone(await bench.run(), film);
      expect(opened, greaterThan(14));
      expect(bench.asked(), hasLength(1));
    });

    test('is the next one where a folder has it', () async {
      serve([SendFilm(film)]);
      bench.files.refuseNext(
        DiskStep.length,
        DiskTrouble.other,
        code: 21,
        ending: 'A title.mp4',
      );
      final end = await bench.run();
      expect(end, isA<FilmDone>());
      expect((end as FilmDone).path, '${FilmBench.target} (2).mp4');
    });

    test('waits for a virus scanner, and is refused after a while', () async {
      serve([SendFilm(film)]);
      bench.files.refuseNext(
        DiskStep.rename,
        DiskTrouble.heldUp,
        times: 3,
        ending: _path,
      );
      expectDone(await bench.run(), film);

      bench
        ..disk = null
        ..files.onStep = (step, path) async {
          if (step == DiskStep.rename && path == _path) {
            throw const DiskException(DiskTrouble.heldUp, code: 32);
          }
        };
      expect(stopped(await bench.run()), StopReason.noAccess);
      expect(bench.journal.stoppedBy, StopReason.noAccess);
      expect(at(bench.part), hasLength(film.size));
      final asked = bench.asked().length;
      bench.files
        ..onStep = null
        ..powerCut();
      expectDone(await bench.run(), film);
      expect(bench.asked().length, asked, reason: 'it was whole');
    });

    test('is never reached through a link that leads elsewhere', () async {
      await begin(film, 7000);
      bench.files.leadOut(bench.part);
      serve([SendFilm(film)]);
      expect(stopped(await bench.run()), StopReason.noAccess);
      expect(at(bench.part), hasLength(7000));
    });

    test('is found where a drive lets no open file move', () async {
      bench.disk = LossyDisk(folders: ['/app', films], movesNoOpenFile: true);
      serve([SendFilm(film)]);
      expectDone(await bench.run(), film);
    });
  });

  group('the drive', () {
    test('is full: it stops, and goes on when there is room', () async {
      serve([SendFilm(film)]);
      bench.files.room = 12000;
      expect(stopped(await bench.run()), StopReason.noSpace);
      expect(bench.journal.stoppedBy, StopReason.noSpace);
      expect(bench.journal.have.bytes, greaterThan(5000));
      bench.files.room = 100000;
      expectDone(await bench.run(), film);
    });

    test(
      'is full just when the journal is written: that says so too',
      () async {
        serve([SendFilm(film)]);
        bench.files.onStep = (step, path) async {
          final length = at(bench.part)?.length ?? 0;
          if (step == DiskStep.sync && path == bench.part && length > 8000) {
            bench.files
              ..onStep = null
              ..room = 0;
          }
        };
        expect(stopped(await bench.run()), StopReason.noSpace);
        expect(bench.journal.stoppedBy, StopReason.noSpace);
        expect(bench.journal.have.bytes, greaterThan(5000));
        bench.files.room = 100000;
        expectDone(await bench.run(), film);
      },
    );

    for (final (step, trouble, isIt) in [
      (DiskStep.write, DiskTrouble.gone, true),
      (DiskStep.write, DiskTrouble.refused, true),
      (DiskStep.sync, DiskTrouble.other, true),
      (DiskStep.sync, DiskTrouble.gone, true),
      (DiskStep.sync, DiskTrouble.noSpace, true),
      // Below the limit it is what it says.
      (DiskStep.sync, DiskTrouble.noSpace, false),
    ]) {
      test('that says ${trouble.name} at a ${step.name} '
          '${isIt ? 'behind' : 'before'} the 4 GB', () async {
        await bench.close();
        bench = await FilmBench.start(
          limits: EngineLimits(
            stretchBytes: 1000,
            syncBytes: 3000,
            compareBytes: 500,
            fat32MostBytes: isIt ? 8500 : 15000,
          ),
        );
        serve([SendFilm(film)]);
        bench.files.onStep = (now, path) async {
          final length = at(bench.part)?.length ?? 0;
          if (now == step && path == bench.part && length > 8500) {
            throw DiskException(trouble);
          }
        };
        expect(
          stopped(await bench.run()),
          isIt ? StopReason.tooLarge : StopReason.noSpace,
        );
        expect(bench.journal.have.end, lessThanOrEqualTo(8500));
      });
    }

    test('holds no file so large, whatever it calls that', () async {
      await bench.close();
      bench = await FilmBench.start(
        limits: const EngineLimits(
          stretchBytes: 1000,
          syncBytes: 3000,
          compareBytes: 500,
          fat32MostBytes: 8500,
        ),
      );
      serve([SendFilm(film)]);
      bench.files.onStep = (step, path) async {
        final length = at(bench.part)?.length ?? 0;
        if (step == DiskStep.write && path == bench.part && length > 8500) {
          throw const DiskException(DiskTrouble.noSpace, code: 112);
        }
      };
      expect(stopped(await bench.run()), StopReason.tooLarge);
      bench.disk = LossyDisk(folders: ['/app', films], largestFile: 8500);
      expect(stopped(await bench.run()), StopReason.tooLarge);
    });

    test('is gone: nothing is made on another one, and it goes on when it is '
        'back', () async {
      await begin(film, 9000);
      bench.files.takeAway(films);
      serve([SendFilm(film)]);
      expect(stopped(await bench.run()), StopReason.noAccess);
      expect(bench.journal.stoppedBy, StopReason.noAccess);
      expect(bench.journal.have.bytes, 9000);
      bench.files.bringBack(films);
      expectDone(await bench.run(), film);
    });

    test('goes while the film comes', () async {
      final valve = Valve();
      serve([SendFilm(film, stretch: 1000, valve: valve.next)]);
      final run = await bench.prepare();
      final end = run.run();
      valve.let(8);
      while (run.bytes < 7000) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      bench.files.takeAway(films);
      valve.open();
      expect(stopped(await end), StopReason.noAccess);
      bench.files.bringBack(films);
      expect(bench.journal.have.bytes, greaterThan(2000));
      expectDone(await bench.run(), film);
    });

    test('never answers a write: that ends it, and while it hangs nobody opens '
        'the part again', () async {
      serve([SendFilm(film)]);
      final hanging = Completer<void>();
      var writes = 0;
      bench.files.onStep = (step, path) async {
        if (step == DiskStep.write && path == bench.part && ++writes == 5) {
          await hanging.future;
        }
      };
      final watched = WatchedDisk(
        bench.files,
        within: const Duration(milliseconds: 60),
      );
      expect(stopped(await bench.run(on: watched)), StopReason.noAccess);
      expect(bench.journal.stoppedBy, StopReason.noAccess);
      expect(stopped(await bench.run(on: watched)), StopReason.noAccess);
      expect(writes, 5);
      hanging.complete();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expectDone(await bench.run(on: watched), film);
    });

    test('has a file that a virus scanner holds for a moment', () async {
      serve([SendFilm(film)]);
      var renames = 0;
      bench.files.onStep = (step, path) async {
        if (step == DiskStep.rename &&
            path.endsWith('journal.json') &&
            (++renames).isOdd) {
          throw const DiskException(DiskTrouble.refused, code: 5);
        }
      };
      expectDone(await bench.run(), film);
      expect(renames, greaterThan(4));
    });
  });

  group('the part', () {
    /// Runs until [bytes] are there, does [what], and lets the rest through.
    Future<FilmEnd> meanwhile(int bytes, Future<void> Function() what) async {
      final valve = Valve();
      serve([SendFilm(film, stretch: 1000, valve: valve.next)]);
      final run = await bench.prepare();
      final end = run.run();
      valve.let(bytes ~/ 1000 + 1);
      while (run.bytes < bytes) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await what();
      valve.open();
      return end;
    }

    test('was deleted while it ran: the film begins anew', () async {
      expectDone(
        await meanwhile(8000, () => bench.files.delete(bench.part)),
        film,
      );
      expect(bench.journal.restarts, 1);
    });

    test('was cut short while it ran: what is gone comes again', () async {
      final end = await meanwhile(8000, () async {
        final file = await bench.files.open(bench.part, create: false);
        await file.cutTo(4300);
        await file.close();
      });
      expectDone(end, film);
      expect(bench.asked(), [0, 3800]);
    });

    test('was deleted or cut short between two runs', () async {
      await begin(film, 9000);
      final file = await bench.files.open(bench.part, create: false);
      await file.cutTo(5000);
      await file.close();
      serve([SendFilm(film)]);
      expectDone(await bench.run(), film);
      expect(bench.asked(), [0, 4500]);

      bench.disk = null;
      await begin(film, 9000);
      await bench.files.delete(bench.part);
      serve([SendFilm(film)]);
      expectDone(await bench.run(), film);
    });

    test(
      'that a stick has lost in part, whatever it said, is mended',
      () async {
        await begin(film, 9000);
        final file = await bench.files.open(bench.part, create: false);
        await file.write(8000, bytesOf(List.filled(1000, 0)));
        await file.sync();
        await file.close();
        serve([SendFilm(film)]);
        expectDone(await bench.run(), film);
        expect(bench.asked(), [0, 8500, 7000]);
      },
    );

    test('of a newer app is left alone', () async {
      await bench.prepare();
      final newer = '{"version":99}'.codeUnits;
      await bench.put(journalPath(FilmBench.id), newer);
      serve([SendFilm(film)]);
      expect(stopped(await bench.run()), StopReason.other);
      expect(at(journalPath(FilmBench.id)), newer);
      expect(bench.asked(), isEmpty);
    });
  });

  group('what another downloader has left', () {
    Future<void> left(List<int> bytes) async {
      await bench.files.makeFolder(
        bench.part.substring(0, bench.part.lastIndexOf('/')),
        below: films,
      );
      await bench.put(bench.part, bytes);
    }

    test('goes on, after it was compared', () async {
      await left(film.bytes(0, 9000));
      serve([SendFilm(film)]);
      expectDone(await bench.run(recipe: bench.recipe(there: 9000)), film);
      expect(bench.asked(), [8500]);
    });

    test('is not given up for a clip, whatever is known of its size', () async {
      final small = SeedFilm(4, 2000);
      for (final size in [null, film.size]) {
        for (final (ranges, saysSize) in [
          (true, true),
          (false, true),
          (false, false),
        ]) {
          bench.disk = null;
          await left(film.bytes(0, 9000));
          serve([SendFilm(small, ranges: ranges, saysSize: saysSize)]);
          final recipe = bench.recipe(there: 9000, size: size);
          expect(stopped(await bench.run(recipe: recipe)), StopReason.refused);
          expect(at(bench.part), film.bytes(0, 9000));
          // The film itself goes on from there.
          serve([SendFilm(film)]);
          expectDone(await bench.run(recipe: recipe), film);
        }
      }
    });

    test('is asked for also when it is all there', () async {
      await left(film.bytes(0));
      serve([SendFilm(film)]);
      final recipe = bench.recipe(there: film.size, size: film.size);
      expectDone(await bench.run(recipe: recipe), film);
      expect(bench.asked(), [19500]);

      // Another film of the same size.
      bench.disk = null;
      await left(SeedFilm(7, film.size).bytes(0));
      expectDone(await bench.run(recipe: recipe), film);
    });

    test(
      'counts for no more than there is, and not beside a journal',
      () async {
        await left(film.bytes(0, 4000));
        serve([SendFilm(film, cutAt: 9000)]);
        final recipe = bench.recipe(there: 7000);
        expect(cut(await bench.run(recipe: recipe)).further, 5000);
        await bench.put(journalPath(FilmBench.id), [1, 2, 3]);
        expect(cut(await bench.run(recipe: recipe)).further, 9000);
        expect(bench.asked(), [3500, 0]);
      },
    );

    test('that is longer than the film is cut to it', () async {
      await left([...film.bytes(0), ...List.filled(300, 0)]);
      serve([SendFilm(film)]);
      expectDone(await bench.run(recipe: bench.recipe(there: 20300)), film);
    });

    test('is kept when its drive is away at the first run', () async {
      await left(film.bytes(0, 9000));
      final recipe = bench.recipe(there: 9000);
      bench.files.takeAway(films);
      expect(stopped(await bench.run(recipe: recipe)), StopReason.noAccess);
      bench.files.bringBack(films);
      serve([SendFilm(film)]);
      expectDone(await bench.run(recipe: recipe), film);
      expect(bench.asked(), [8500]);
    });
  });

  test('what nobody has thought of comes out, with the files closed', () async {
    serve([SendFilm(film)]);
    var writes = 0;
    bench.files.onStep = (step, path) async {
      if (step == DiskStep.write && path == bench.part && ++writes == 4) {
        throw StateError('A surprise.');
      }
    };
    await expectLater(bench.run(), throwsStateError);
    bench.files.onStep = null;
    expectDone(await bench.run(), film);
  });

  test('no end shows an address, a path or a title', () async {
    serve([SendFilm(film)]);
    final done = await bench.run();
    serve([const SendStatus(503)], '/busy');
    bench.disk = null;
    final busy = await bench.run(recipe: bench.recipe(path: '/busy'));
    for (final end in [done, busy, const FilmStopped(StopReason.refused)]) {
      expect('$end', isNot(matches('title|127|busy.*/|drive|http')));
    }
  });
}

/// Gives at most [most] bytes with each answer, and says so. With [end] it
/// never gives a byte behind the place [most].
final class _Little extends ServerStep {
  const _Little(this.film, this.most, {this.end = false});

  final SeedFilm film;
  final int most;
  final bool end;

  @override
  Future<void> answer(Answer to) async {
    final from = to.request.from ?? 0;
    final until = end ? most : from + most;
    final stop = until < film.size ? until : film.size;
    to.head(206, {
      'content-range': 'bytes $from-${stop - 1}/${film.size}',
      'content-length': '${stop - from}',
    });
    await to.body(film.bytes(from, stop));
  }
}
