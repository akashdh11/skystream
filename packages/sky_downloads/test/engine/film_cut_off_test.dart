// What costs somebody a film without anybody noticing: two films in one file,
// or one with a hole in it (plan 5B, 5B-5).
//
// A run is cut off behind each of its steps, by a kill or by the power, and of
// what wasn't synced any part is left. Then the part is held against its
// journal, and the film is loaded to its end. It has to be the one that the site
// sends then, to the byte.

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/examples.dart';
import '../support/film_bench.dart';

const _limits = EngineLimits(
  syncBytes: 2000,
  stretchBytes: 1000,
  roomBytes: 1000,
  firstLookBytes: 64,
  pageLookBytes: 64,
  compareBytes: 300,
  compareFurther: [1500],
  pieceBytes: 1000,
  severalFromBytes: 4000,
  cutPause: Duration(milliseconds: 5),
  renameWithin: Duration.zero,
);

const _path = '${FilmBench.target}.mp4';

/// The film that is there in part.
final _film = SeedFilm(1, 8000);

/// The same up to the middle of what is there.
final _changed = _film.differing(2600);

/// Quite another one of the same size, and one that is smaller.
final _other = SeedFilm(2, 8000);
final _smaller = SeedFilm(3, 6100);

typedef _Case = ({
  String name,

  /// What the site sends until 4,600 bytes are there, or null to begin with
  /// nothing.
  SeedFilm? before,

  /// What it sends to the run that is cut off.
  ServerStep then,

  /// The films whose bytes the part may hold after that.
  List<SeedFilm> may,

  /// What it sends in the end, always with ranges.
  SeedFilm last,

  /// How many connections there are.
  int connections,
});

void main() {
  late FilmBench bench;
  setUp(() async => bench = await FilmBench.start(limits: _limits));
  tearDown(() => bench.close());

  /// Loads the first film until 4,600 bytes of it are there.
  Future<void> begin(SeedFilm? film) async {
    bench.disk = null;
    if (film == null) return;
    bench.server.at('/film', [SendFilm(film, cutAt: 4600)]);
    await bench.run();
    bench.files.powerCut();
  }

  /// Every byte that the journal lists is one film's, and all of them are the
  /// same film's.
  void check(List<SeedFilm> films, String when) {
    final bytes = bench.files.contentOf(journalPath(FilmBench.id));
    final read = Journal.read(bytes);
    if (read is FileMissing) return;
    final journal = (read as FileFound<Journal>).value;
    final part =
        bench.files.contentOf(bench.part) ?? bench.files.contentOf(_path);
    if (part == null) {
      // Begun, and the power has taken the part: the next run sees that.
      return;
    }
    final listed = journal.have.cutBackTo(part.length);
    final isOne = films.any(
      (film) => listed.all.every(
        (range) =>
            film.firstWrong(range.from, part.sublist(range.from, range.to)) ==
            null,
      ),
    );
    if (!isOne) fail('$when: $journal lists bytes that are no film');
  }

  /// Whether the journal lists a whole film. Then nobody asks the site for it
  /// any more, wherever its rename was cut off.
  bool isAllThere() {
    final bytes = bench.files.contentOf(journalPath(FilmBench.id));
    final length =
        (bench.files.contentOf(bench.part) ?? bench.files.contentOf(_path))
            ?.length;
    return switch (Journal.read(bytes)) {
      FileFound(value: final journal) =>
        journal.isWhole && journal.size == length,
      _ => false,
    };
  }

  for (final it in <_Case>[
    (
      name: 'a film from its start',
      before: null,
      then: SendFilm(_film),
      may: [_film],
      last: _film,
      connections: 1,
    ),
    (
      name: 'the rest of a film',
      before: _film,
      then: SendFilm(_film),
      may: [_film],
      last: _film,
      connections: 1,
    ),
    (
      name: 'another film from the middle on, without ranges',
      before: _film,
      then: SendFilm(_changed, ranges: false),
      may: [_film, _changed],
      last: _changed,
      connections: 1,
    ),
    (
      name: 'another film from the middle on, with ranges',
      before: _film,
      then: SendFilm(_changed),
      may: [_film, _changed],
      last: _changed,
      connections: 1,
    ),
    (
      name: 'another film of the same size',
      before: _film,
      then: SendFilm(_other, ranges: false),
      may: [_film, _other],
      last: _other,
      connections: 1,
    ),
    (
      name: 'a smaller film, and then the first one again',
      before: _film,
      then: SendFilm(_smaller),
      may: [_film, _smaller],
      last: _film,
      connections: 1,
    ),
    (
      name: 'a film from its start, with three connections',
      before: null,
      then: SendFilm(_film),
      may: [_film],
      last: _film,
      connections: 3,
    ),
    (
      name: 'another film from the middle on, with three connections',
      before: _film,
      then: SendFilm(_changed),
      may: [_film, _changed],
      last: _changed,
      connections: 3,
    ),
  ]) {
    test('${it.name}: cut off behind every step', () async {
      var steps = 0;
      var isWhole = false;
      while (!isWhole) {
        for (final isKill in [true, false]) {
          final when = '${isKill ? 'killed' : 'cut'} after $steps steps';
          await begin(it.before);
          bench.server.at('/film', [it.then]);
          final run = await bench.prepare(mayOpen: () => it.connections);
          bench.files.powerFailsAfter = steps;
          try {
            isWhole = await run.run() is FilmDone;
          } on PowerFailure {
            // As it should be.
          }
          if (isKill) {
            bench.files.kill();
          } else {
            bench.files.powerCut(switch (steps % 4) {
              0 => Survivors.nothing,
              1 => Survivors.names,
              2 => Survivors.byChance(steps),
              _ => Survivors.lengths,
            });
          }
          check(it.may, when);
          final film = isWhole || isAllThere()
              ? (it.then as SendFilm).film
              : null;

          bench.server.at('/film', [SendFilm(it.last)]);
          final end = await bench.run(connections: it.connections);
          expect(end, isA<FilmDone>(), reason: when);
          bench.files.powerCut();
          final there = bench.files.contentOf(_path)!;
          // One that was whole already stays what it was.
          final right = [it.last, ?film].any(
            (film) =>
                there.length == film.size && film.firstWrong(0, there) == null,
          );
          expect(right, isTrue, reason: when);
          expect(
            [
              for (final path in bench.files.paths)
                if (path.startsWith(films)) path,
            ],
            [_path],
            reason: when,
          );
        }
        steps++;
      }
      // Else nothing of it was cut off.
      expect(steps, greaterThan(25));
    });
  }
}
