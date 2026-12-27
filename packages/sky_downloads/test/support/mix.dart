// Everything at once and by chance: two to five films of one site, one to six
// lines, cuts, refusals, dead links and a slow disk, and at any moment orders,
// other settings, a lost network, kills, power cuts and a new start. Whatever
// happened, each film that is wanted in the end has to arrive whole, no order may
// hang, and nothing else may stay on the disk.
//
// What it can't notice: a line that stalls for more than a second before it is
// cut. Its longest pause is 3 ms. Nor does it look at what stays on the disk after
// a power cut, or at parts that stay when one of the links was dead.
import 'dart:async';
import 'dart:math' as math;

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';

import 'engine_stage.dart';

const _limits = EngineLimits(
  syncEvery: Duration(milliseconds: 60),
  syncBytes: 20000,
  stretchBytes: 4000,
  roomBytes: 4000,
  compareBytes: 2000,
  compareFurther: [20000],
  pieceBytes: 8000,
  severalFromBytes: 40000,
  cutPause: Duration(milliseconds: 5),
  cutPauseMost: Duration(milliseconds: 20),
  companyLingers: Duration(milliseconds: 60),
  noNetworkAgain: Duration(milliseconds: 40),
  noInternetWaits: [Duration(milliseconds: 40)],
  otherNetworkQuiet: Duration(milliseconds: 150),
  noInternetMost: Duration(milliseconds: 600),
  busyWaits: [
    Duration(milliseconds: 20),
    Duration(milliseconds: 40),
    Duration(milliseconds: 60),
  ],
  renameWithin: Duration(milliseconds: 40),
);

Future<void> _ms(int milliseconds) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

/// Plays [seed], and gives what went wrong. What happened stands in [log].
Future<List<String>> playMix(int seed, List<String> log) async {
  final random = math.Random(seed);
  int some(int from, int to) => from + random.nextInt(to - from + 1);
  bool chance(int percent) => random.nextInt(100) < percent;
  final wrong = <String>[];
  final since = Stopwatch()..start();
  void note(String what) => log.add('${since.elapsedMilliseconds} $what');
  final stage = await EngineStage.open(limits: _limits);
  final films = [
    for (var i = 1; i <= some(2, 5); i++)
      CaseFilm(stage, i, size: some(30000, 400000)),
  ];
  final isOneFilmOnly = chance(20);
  final isFullBeside = !isOneFilmOnly && chance(20);
  final busyOne = chance(20) ? some(1, films.length) : 0;
  final dead = {
    for (final film in films)
      if (chance(12)) film,
  };
  for (final film in films) {
    final isOneLine = chance(30);
    final hasRanges = !chance(8);
    final stretch = some(700, 9000);
    final most = some(0, 3);
    Future<void> valve() =>
        most == 0 ? Future.value() : _ms(random.nextInt(most + 1));
    stage.server.at(film.path, [
      if (isOneFilmOnly) const SendStatus(403, when: Asked.withAnotherFilm),
      if (isFullBeside) const SendStatus(503, when: Asked.withAnotherFilm),
      if (film.number == busyOne) SendStatus(429, when: Asked.first(2)),
      if (dead.contains(film)) const SendStatus(404),
      if (isOneLine) const SendStatus(403, when: Asked.inCompany),
      if (chance(40))
        SendFilm(
          film.film,
          stretch: stretch,
          valve: valve,
          ranges: hasRanges,
          cutAfter: some(4000, 60000),
          when: Asked.first(some(1, 6)),
        ),
      SendFilm(film.film, stretch: stretch, valve: valve, ranges: hasRanges),
    ]);
  }
  final slow = some(0, 3);
  stage.disk.onStep = (step, path) async {
    final name = path.contains('v3-2') || path.contains('title 2');
    if (name && step.changes && step != DiskStep.write) {
      note('  ${step.name} ${path.split('/').reversed.take(2).join(' < ')}');
    }
    final most = switch (step) {
      DiskStep.sync => 12 * slow,
      DiskStep.write => slow,
      DiskStep.rename || DiskStep.make || DiskStep.cut => 2 * slow,
      _ => 0,
    };
    if (most > 0) await _ms(random.nextInt(most + 1));
  };
  ExecutorSettings settings() =>
      caseSettings(filmsAtOnce: some(1, 3), connections: some(1, 6));

  var lives = 0;
  var hadPowerCut = false;
  final orders = <Future<void>>[];
  void order(String what, Future<void> Function() give) {
    final life = lives;
    note('ORDER $what');
    orders.add(
      Future.sync(give)
          .then((_) => note('ENDED $what'))
          .catchError((Object error) {
            note('FAILED $what $error');
            if (life == lives) wrong.add('$what: ${error.runtimeType}');
          }),
    );
  }

  var played = await PlayedExecutor.on(stage, settings: settings());
  for (final film in films) {
    order('add ${film.id}', () => played.executor.add(film.order));
  }
  for (var i = some(0, 16); i > 0; i--) {
    await _ms(random.nextInt(90));
    final film = films[random.nextInt(films.length)];
    final executor = played.executor;
    switch (random.nextInt(12)) {
      case 0 || 1:
        order('pause ${film.id}', () => executor.pause(film.id));
      case 2 || 3 || 4:
        order('pause ${film.id}', () => executor.pause(film.id));
        if (chance(50)) await _ms(random.nextInt(8));
        order('add ${film.id}', () => executor.add(film.order));
      case 5 || 6:
        order('remove ${film.id}', () => executor.remove(film.id));
        if (chance(70)) order('add ${film.id}', () => executor.add(film.order));
      case 7 || 8:
        executor.configure(settings());
      case 9:
        executor.network(isThere: false);
        await _ms(random.nextInt(30));
        executor.network(isThere: true);
      case 10:
        lives++;
        note('KILL');
        await stage.kill();
        note('KILLED');
        if (chance(60)) {
          hadPowerCut = true;
          stage.disk.powerCut(Survivors.byChance(random.nextInt(1 << 30)));
        }
        played = await PlayedExecutor.on(stage, settings: settings());
      case 11:
        // The app ends as it should, and starts again.
        lives++;
        note('CLOSE');
        await played.executor.close();
        played = await PlayedExecutor.on(stage, settings: settings());
    }
  }
  await orders.wait.timeout(
    const Duration(seconds: 30),
    onTimeout: () {
      wrong.add('an order never ended');
      return const [];
    },
  );

  final goes = {
    for (final film in films)
      if (chance(20)) film,
  };
  for (final film in films) {
    note('LAST WORD ${film.id} ${goes.contains(film) ? 'remove' : 'add'}');
    await (goes.contains(film)
        ? played.executor.remove(film.id)
        : played.executor.add(film.order));
  }
  for (final film in films) {
    if (goes.contains(film)) continue;
    try {
      await played.waitUntil(
        () => switch (played.states[film.id]) {
          StateDone() || StateStopped() => true,
          _ => false,
        },
        'film ${film.number}',
        within: const Duration(seconds: 25),
      );
    } on Object {
      wrong.add('film ${film.number} never ends: ${played.states[film.id]}');
      continue;
    }
    switch (played.states[film.id]) {
      case StateDone(:final path):
        final bytes = await stage.read(path);
        final at = bytes == null ? null : film.film.firstWrong(0, bytes);
        if (bytes?.length != film.film.size || at != null) {
          wrong.add(
            'film ${film.number} IS NOT WHOLE: '
            '${bytes?.length} of ${film.film.size}, wrong at $at',
          );
        }
      case StateStopped(reason: StopReason.refused) when dead.contains(film):
        break;
      case StateStopped(:final reason, :final bytes):
        wrong.add(
          'film ${film.number} stopped: ${reason.name}, '
          '$bytes of ${film.film.size}, asked ${film.asked}',
        );
      case final state:
        wrong.add('film ${film.number} is $state');
    }
  }
  if (!hadPowerCut) {
    for (final path in await stage.list()) {
      final bytes = await stage.read(path);
      final film = films
          .where((film) => path.contains('/${film.title}/'))
          .firstOrNull;
      if (film == null) {
        if (dead.isEmpty) wrong.add('a part stays');
      } else if (bytes!.length != film.film.size ||
          film.film.firstWrong(0, bytes) != null) {
        wrong.add('a broken file stays: ${bytes.length} bytes');
      }
    }
  }
  await stage.close();
  return wrong;
}
