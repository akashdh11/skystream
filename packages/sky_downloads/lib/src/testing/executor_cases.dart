import 'dart:async';

import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_net/sky_net.dart' show DohSettings;

import '../files/part_place.dart';
import '../files/recipe.dart';
import '../limits.dart';
import '../port.dart';
import 'film_server.dart';
import 'seed_film.dart';
import 'valve.dart';

/// What a case plays on: an executor that can end and begin again, a server,
/// and a drive.
///
/// Whoever runs the cases brings one, new for each case: this package's tests
/// with the engine in the test's isolate and in its own, a device's test with
/// whatever that device has.
abstract interface class ExecutorStage {
  FilmServer get server;

  /// The folder on the drive that the films go to.
  String get films;

  /// Starts an executor on what is there, and attaches nobody to it.
  Future<DownloadExecutor> start(ExecutorSettings settings);

  /// Ends it as the system does when it kills the app.
  Future<void> kill();

  /// What stands in the file at [path]. Null when there is none.
  Future<Uint8List?> read(String path);

  /// All files below [films].
  Future<List<String>> list();
}

/// Something that every executor has to do, whoever wrote it.
final class ExecutorCase {
  const ExecutorCase(this.name, this.run, {this.isOfTheQueue = false});

  final String name;

  /// Plays it. Throws a [CaseFailed] when the executor does something else.
  final Future<void> Function(ExecutorStage stage) run;

  /// Whether it is about which film is next and how many run. A system that
  /// downloads for the app decides that itself.
  final bool isOfTheQueue;
}

/// That an executor did something else than the case says.
final class CaseFailed implements Exception {
  const CaseFailed(this.what);

  final String what;

  @override
  String toString() => 'CaseFailed: $what';
}

/// Fails with [what] unless [isSo].
void require(bool isSo, String what) {
  if (!isSo) throw CaseFailed(what);
}

/// Fails unless [found] is [wanted].
void requireSame(Object? found, Object? wanted, String what) =>
    require('$found' == '$wanted', '$what: $found instead of $wanted');

/// Settings for the cases: names are looked up by the system.
ExecutorSettings caseSettings({
  int filmsAtOnce = 3,
  int connections = 1,
  int connectionsInAll = 16,
}) => ExecutorSettings(
  filmsAtOnce: filmsAtOnce,
  connections: connections,
  connectionsInAll: connectionsInAll,
  names: const DohSettings(),
);

/// A started executor, with everything that it has told.
final class PlayedExecutor {
  PlayedExecutor._(this.executor) {
    executor.events.listen((event) {
      told.add(event);
      states[event.id] = event.state;
      _news.add(event);
    });
  }

  /// Starts one on the [stage] and attaches to it.
  static Future<PlayedExecutor> on(
    ExecutorStage stage, {
    ExecutorSettings? settings,
  }) async {
    final played = PlayedExecutor._(
      await stage.start(settings ?? caseSettings()),
    );
    played.found.addAll(await played.executor.attach());
    // What was told first is newer than the answer.
    for (final MapEntry(key: id, value: state) in played.found.entries) {
      played.states.putIfAbsent(id, () => state);
    }
    return played;
  }

  final DownloadExecutor executor;

  /// What it knew when somebody attached to it.
  final Map<String, ExecutorState> found = {};

  /// All that it told, in order.
  final List<ExecutorEvent> told = [];

  /// How each download stands, as far as it was told.
  final Map<String, ExecutorState> states = {};

  final StreamController<ExecutorEvent> _news = StreamController.broadcast();

  /// What was told of [id], without the ticks.
  List<ExecutorState> toldOf(String id) => [
    for (final event in told)
      if (event.id == id && !event.isTick) event.state,
  ];

  /// Waits until the download [id] is an [S], and gives that.
  Future<S> until<S extends ExecutorState>(
    String id, {
    Duration within = const Duration(seconds: 40),
  }) async {
    await waitUntil(
      () => states[id] is S,
      'v3 $id as $S, last ${states[id]}',
      within: within,
    );
    return states[id]! as S;
  }

  /// Waits until [isSo], and looks whenever something is told, and now and then.
  Future<void> waitUntil(
    bool Function() isSo,
    String what, {
    Duration within = const Duration(seconds: 40),
  }) async {
    final end = DateTime.now().add(within);
    while (!isSo()) {
      if (DateTime.now().isAfter(end)) {
        throw CaseFailed('Waited in vain: $what. All: $states');
      }
      await Future.any([
        _news.stream.first.then((_) {}, onError: (Object _) {}),
        Future<void>.delayed(const Duration(milliseconds: 20)),
      ]);
    }
  }
}

/// The film number [number] of a case, at `/number` of the server.
final class CaseFilm {
  CaseFilm(this.stage, this.number, {int size = 60000})
    : film = SeedFilm(number, size);

  final ExecutorStage stage;
  final int number;
  final SeedFilm film;

  String get id => 'v3-$number';
  String get path => '/$number';
  String get title => 'A title $number';

  /// Where it stands when it is whole.
  String get place => p.join(stage.films, title, '$title.mp4');

  late final Recipe recipe = recipeAt();

  /// Its recipe with the address [at], and its [size] when that is known before.
  Recipe recipeAt({
    String? at,
    int? size,
    bool justChosen = false,
    bool isStream = false,
  }) => Recipe(
    id: id,
    added: DateTime.utc(2026, 12, 22, 12, number),
    address: at ?? '${stage.server.address(path)}?token=$_secret',
    site: 'films.example',
    headers: const {'Cookie': 'session=$_secret'},
    justChosen: justChosen,
    size: size,
    isStream: isStream,
    target: p.join(stage.films, title, title),
    part: partPath((
      folder: stage.films,
      installation: 'com.example.app-0123456789ab',
      id: id,
    )),
  );

  DownloadOrder get order => DownloadOrder(
    recipe,
    words: OrderWords(
      name: title,
      running: 'Downloading',
      finished: 'Downloaded',
      stopped: 'Stopped',
    ),
  );

  /// How often it was asked for.
  int get asked => stage.server.requestsAt(path).length;

  /// Fails unless it stands at its place, to the last byte, as [state] says.
  Future<void> requireWhole(StateDone state) async {
    requireSame(state.path, place, 'the place of film $number');
    requireSame(state.bytes, film.size, 'the size that was told of $number');
    final bytes = await stage.read(place);
    require(bytes != null, 'Film $number is not at its place.');
    requireSame(bytes!.length, film.size, 'the length of film $number');
    requireSame(film.firstWrong(0, bytes), null, 'a wrong byte of $number');
  }
}

/// A word that no event may hold, and no error.
const String _secret = 'do-not-tell';

/// The cases for any executor (plan 5B, 5B-7).
final List<ExecutorCase> executorCases = [
  ExecutorCase('a film arrives whole, and says how it stands', (stage) async {
    final film = CaseFilm(stage, 1);
    stage.server.at(film.path, [SendFilm(film.film)]);
    final played = await PlayedExecutor.on(stage);
    requireSame(played.found, const <String, Object>{}, 'what it knew');
    await played.executor.add(film.order);
    await film.requireWhole(await played.until<StateDone>(film.id));
    final told = played.toldOf(film.id);
    require(told.first is StateQueued, 'First it said ${told.first}.');
    require(told.whereType<StateRunning>().isNotEmpty, 'It never ran.');
    requireSame(told.whereType<StateDone>().length, 1, 'how often it was done');
    require(
      !played.told.any((event) => event.isTick),
      'It ticks without being asked.',
    );
    requireSame(await stage.list(), [film.place], 'what lies on the drive');
  }),

  for (final limit in const [1, 3, 10])
    ExecutorCase(
      '12 films of one site, $limit at once, the oldest first',
      isOfTheQueue: true,
      (stage) async {
        final films = [for (var i = 0; i < 12; i++) CaseFilm(stage, i)];
        final gate = Valve();
        for (final film in films) {
          stage.server.at(film.path, [SendFilm(film.film, valve: gate.next)]);
        }
        final played = await PlayedExecutor.on(
          stage,
          settings: caseSettings(filmsAtOnce: limit),
        );
        // Those that have no place are handed over the wrong way round.
        final order = [
          ...films.take(limit),
          ...films.skip(limit).toList().reversed,
        ];
        for (final film in order) {
          await played.executor.add(film.order);
        }
        await played.waitUntil(
          () => stage.server.requests.length == limit,
          '$limit films at once, not ${stage.server.requests.length}',
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
        requireSame(stage.server.requests.length, limit, 'films at once');
        gate.open();
        for (final film in films) {
          await film.requireWhole(await played.until<StateDone>(film.id));
        }
        for (final (at, request) in stage.server.requests.indexed) {
          require(request.others < limit, 'More than $limit ran at once.');
          final place = int.parse(request.path.substring(1));
          require((place - at).abs() < limit, 'Film $place was number $at.');
        }
      },
    ),

  ExecutorCase(
    'the limit is raised and lowered while they run',
    isOfTheQueue: true,
    (stage) async {
      final films = [for (var i = 0; i < 6; i++) CaseFilm(stage, i)];
      final gates = [for (final _ in films) Valve()];
      for (final (i, film) in films.indexed) {
        stage.server.at(film.path, [SendFilm(film.film, valve: gates[i].next)]);
      }
      int open() => stage.server.requests.where((it) => !it.isOver).length;
      final played = await PlayedExecutor.on(
        stage,
        settings: caseSettings(filmsAtOnce: 1),
      );
      for (final film in films) {
        await played.executor.add(film.order);
      }
      await played.waitUntil(() => open() == 1, 'the first one');
      played.executor.configure(caseSettings());
      await played.waitUntil(() => open() == 3, 'three of them');
      played.executor.configure(caseSettings(filmsAtOnce: 1));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      requireSame(open(), 3, 'still running after the limit went down');
      // Two of the three end, and nothing takes their place.
      gates[0].open();
      gates[1].open();
      await played.until<StateDone>(films[0].id);
      await played.until<StateDone>(films[1].id);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      requireSame(stage.server.requests.length, 3, 'films that began');
      for (final gate in gates) {
        gate.open();
      }
      for (final film in films) {
        await film.requireWhole(await played.until<StateDone>(film.id));
      }
      for (final request in stage.server.requests.skip(4)) {
        requireSame(request.others, 0, 'films beside a later one');
      }
    },
  ),

  ExecutorCase(
    'a site that gives one film at a time, with a dead link among them',
    isOfTheQueue: true,
    (stage) async {
      final films = [for (var i = 0; i < 5; i++) CaseFilm(stage, i)];
      for (final film in films) {
        stage.server.at(film.path, [
          const SendStatus(403, when: Asked.withAnotherFilm),
          if (film.number == 2) const SendStatus(403) else SendFilm(film.film),
        ]);
      }
      final played = await PlayedExecutor.on(stage);
      await [for (final film in films) played.executor.add(film.order)].wait;
      for (final film in films) {
        if (film.number == 2) {
          final end = await played.until<StateStopped>(film.id);
          requireSame(end.reason, StopReason.refused, 'why the dead one ended');
        } else {
          await film.requireWhole(await played.until<StateDone>(film.id));
        }
      }
    },
  ),

  ExecutorCase(
    'a site that gives one at a time goes on when the one it gives is paused',
    isOfTheQueue: true,
    (stage) async {
      final films = [for (var i = 0; i < 3; i++) CaseFilm(stage, i)];
      final gate = Valve()..let(3);
      stage.server.at(films.first.path, [
        SendFilm(films.first.film, stretch: 4000, valve: gate.next),
      ]);
      for (final film in films.skip(1)) {
        stage.server.at(film.path, [
          const SendStatus(403, when: Asked.withAnotherFilm),
          SendFilm(film.film),
        ]);
      }
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(films.first.order);
      await played.until<StateRunning>(films.first.id);
      await played.executor.add(films[1].order);
      await played.until<StateWaiting>(films[1].id);
      // Until the second has been asked for alone, nobody asks for the third.
      await played.executor.add(films[2].order);
      await played.until<StateQueued>(films[2].id);
      await played.executor.pause(films.first.id);
      for (final film in films.skip(1)) {
        await film.requireWhole(await played.until<StateDone>(film.id));
      }
      require(
        played.states[films.first.id] is StatePaused,
        'The paused one went on by itself.',
      );
    },
  ),

  for (final (name, phase) in const [
    ('queued', StateQueued),
    ('starting', StateStarting),
    ('running', StateRunning),
    ('waiting', StateWaiting),
  ]) ...[
    ExecutorCase(
      'one that is $name is paused, and goes on to its end',
      isOfTheQueue: phase == StateQueued || phase == StateWaiting,
      (stage) async {
        final film = CaseFilm(stage, 5, size: 600000);
        final played = await _bringTo(stage, film, phase);
        await played.executor.pause(film.id);
        final paused = played.states[film.id];
        require(
          paused is StatePaused && paused.by == PausedBy.order,
          'After the pause it is $paused.',
        );
        final asked = film.asked;
        await Future<void>.delayed(const Duration(milliseconds: 150));
        requireSame(film.asked, asked, 'asked while it was paused');
        require(played.states[film.id] is StatePaused, 'It went on by itself.');

        stage.server.at(film.path, [SendFilm(film.film)]);
        // The one that has the only place, when it was queued.
        await played.executor.remove('v3-1');
        await played.executor.add(film.order);
        await film.requireWhole(await played.until<StateDone>(film.id));
        final request = stage.server.requestsAt(film.path).last;
        final there = paused!.bytes ?? 0;
        // With less than what is compared it rightly begins at the start.
        if (there == 0 || there > const EngineLimits().compareBytes) {
          requireSame(
            (request.from ?? 0) > 0,
            there > 0,
            'whether it went on where it stood',
          );
        }
      },
    ),
    ExecutorCase(
      'one that is $name is removed, and nothing of it stays',
      isOfTheQueue: phase == StateQueued || phase == StateWaiting,
      (stage) async {
        final film = CaseFilm(stage, 5);
        final played = await _bringTo(stage, film, phase);
        await played.executor.remove(film.id);
        final asked = film.asked;
        final files = await stage.list();
        require(
          !files.any((file) => file.contains(film.id)),
          'Its part is still there.',
        );
        await Future<void>.delayed(const Duration(milliseconds: 150));
        requireSame(film.asked, asked, 'asked for after it was removed');
        final before = played.told.length;
        await played.executor.remove(film.id);
        await played.executor.pause(film.id);
        await played.executor.forget(film.id);
        requireSame(played.told.length, before, 'told of one that is unknown');

        await stage.kill();
        final again = await PlayedExecutor.on(stage);
        require(!again.found.containsKey(film.id), 'It has come back.');
      },
    ),
  ],

  ExecutorCase('one that is done stays done, whatever is ordered', (
    stage,
  ) async {
    final film = CaseFilm(stage, 1);
    stage.server.at(film.path, [SendFilm(film.film)]);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    await played.until<StateDone>(film.id);
    await played.executor.pause(film.id);
    require(played.states[film.id] is StateDone, 'A pause has changed it.');

    await stage.kill();
    final again = await PlayedExecutor.on(stage);
    final found = again.found[film.id];
    require(found is StateDone, 'After a new start it is $found.');
    await film.requireWhole(found! as StateDone);

    // The app has taken it over. The film stays, and the rest goes.
    await again.executor.forget(film.id);
    requireSame(await stage.list(), [film.place], 'what lies on the drive');
    await stage.kill();
    final third = await PlayedExecutor.on(stage);
    requireSame(third.found.keys.toList(), const <String>[], 'what it knows');
  }),

  ExecutorCase('one with an id that no download here can have is removed and '
      'forgotten without a word', (stage) async {
    final played = await PlayedExecutor.on(stage);
    for (final id in ['One of two', '../v3-1', '']) {
      await played.executor.remove(id);
      await played.executor.forget(id);
    }
    requireSame(played.told.length, 0, 'what it told');
  }),

  ExecutorCase('one that is done and is removed says where its film is, and is '
      'only forgotten when the app says so', (stage) async {
    final film = CaseFilm(stage, 1);
    stage.server.at(film.path, [SendFilm(film.film)]);
    var played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    await played.until<StateDone>(film.id);
    // However often the app is killed before it has done its part.
    for (var times = 0; times < 2; times++) {
      final before = played.toldOf(film.id).length;
      await played.executor.remove(film.id);
      final told = played.toldOf(film.id).skip(before).toList();
      requireSame(told.length, 1, 'how often it was told');
      require(told.single is StateDone, 'It said ${told.single}.');
      await film.requireWhole(told.single as StateDone);
      final known = await played.executor.attach();
      require(known[film.id] is StateDone, 'It is ${known[film.id]} now.');
      await stage.kill();
      played = await PlayedExecutor.on(stage);
      final found = played.found[film.id];
      require(found is StateDone, 'After a new start it is $found.');
    }
    await played.executor.forget(film.id);
    final told = played.told.length;
    await played.executor.remove(film.id);
    requireSame(played.told.length, told, 'told of one that is unknown');
    requireSame(
      (await played.executor.attach()).keys.toList(),
      const <String>[],
      'what it knows',
    );
    // The film is the app's.
    requireSame(await stage.list(), [film.place], 'what lies on the drive');
  }),

  ExecutorCase('a new start after a kill finds them all, and goes on', (
    stage,
  ) async {
    final [running, paused, refused] = [
      for (var i = 1; i < 4; i++) CaseFilm(stage, i),
    ];
    // Each has its own: the line of the paused one still stands at its valve
    // after it was cut, and would take what is let through for the other.
    for (final film in [running, paused]) {
      stage.server.at(film.path, [
        SendFilm(film.film, stretch: 4000, valve: (Valve()..let(5)).next),
      ]);
    }
    stage.server.at(refused.path, [const SendStatus(410)]);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(refused.order);
    await played.until<StateStopped>(refused.id);
    await played.executor.add(paused.order);
    await played.until<StateRunning>(paused.id);
    await played.executor.pause(paused.id);
    await played.executor.add(running.order);
    await played.until<StateRunning>(running.id);
    await stage.kill();

    stage.server.at(running.path, [SendFilm(running.film)]);
    final again = await PlayedExecutor.on(stage);
    requireSame(
      (again.found.keys.toList()..sort()).join(' '),
      'v3-1 v3-2 v3-3',
      'what it found',
    );
    final how = again.found[paused.id];
    require(how is StatePaused, 'The paused one is $how.');
    final why = again.found[refused.id];
    require(
      why is StateStopped && why.reason == StopReason.refused,
      'The refused one is $why.',
    );
    await running.requireWhole(await again.until<StateDone>(running.id));
    require(
      again.states[paused.id] is StatePaused,
      'The paused one went on by itself.',
    );
  }),

  ExecutorCase('a film whose folder is not there has no access, and makes '
      'none', (stage) async {
    // Its drive is out. A folder made now would lie on the system's own.
    final away = p.join(p.dirname(stage.films), 'Away', 'Skystream');
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(
      DownloadOrder(
        Recipe(
          id: 'v3-1',
          added: DateTime.utc(2026, 12, 22),
          address: '${stage.server.address('/1')}',
          site: 'films.example',
          target: p.join(away, 'A title', 'A title'),
          part: partPath((
            folder: away,
            installation: 'com.example.app-0123456789ab',
            id: 'v3-1',
          )),
        ),
      ),
    );
    final end = await played.until<StateStopped>('v3-1');
    requireSame(end.reason, StopReason.noAccess, 'why it stopped');
    requireSame(await stage.list(), const <String>[], 'what was made');
  }),

  ExecutorCase('a film of a site that gives no size and just stops in the '
      'middle comes whole', (stage) async {
    final film = CaseFilm(stage, 1);
    stage.server.at(film.path, [
      SendFilm(
        film.film,
        mark: '"a"',
        saysSize: false,
        cutAfter: film.film.size ~/ 2,
        when: Asked.first(),
      ),
      SendFilm(film.film, mark: '"a"', saysSize: false),
    ]);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    await film.requireWhole(await played.until<StateDone>(film.id));
  }),
  ExecutorCase('one that was refused goes on with another link', (stage) async {
    final film = CaseFilm(stage, 1);

    stage.server
      ..at(film.path, [
        SendFilm(film.film, cutAfter: 20000, when: Asked.first()),
        const SendStatus(403),
      ])
      ..at('/another', [SendFilm(film.film)]);

    final played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    final stopped = await played.until<StateStopped>(film.id);
    requireSame(stopped.reason, StopReason.refused, 'why it stopped');
    require((stopped.bytes ?? 0) > 0, 'It does not say how much there is.');
    await played.executor.add(
      DownloadOrder(
        film.recipeAt(
          at: '${stage.server.address('/another')}',
          justChosen: true,
        ),
        words: film.order.words,
      ),
    );
    await film.requireWhole(await played.until<StateDone>(film.id));
  }),

  ExecutorCase('orders that come quicker than they are done', (stage) async {
    final [stays, goes] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    for (final film in [stays, goes]) {
      stage.server.at(film.path, [SendFilm(film.film, stretch: 2000)]);
    }
    final played = await PlayedExecutor.on(stage);
    final executor = played.executor;
    await [
      executor.add(stays.order),
      executor.pause(stays.id),
      executor.add(stays.order),
      executor.add(goes.order),
      executor.pause(stays.id),
      executor.remove(goes.id),
      executor.add(stays.order),
      executor.add(goes.order),
      executor.remove(goes.id),
    ].wait;
    await stays.requireWhole(await played.until<StateDone>(stays.id));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    requireSame(await stage.list(), [stays.place], 'what lies on the drive');
  }),

  ExecutorCase('ticks only while somebody looks, and two a second at most', (
    stage,
  ) async {
    final film = CaseFilm(stage, 1, size: 800000);
    stage.server.at(film.path, [
      SendFilm(
        film.film,
        stretch: 1000,
        valve: () => Future<void>.delayed(const Duration(milliseconds: 5)),
      ),
    ]);
    final played = await PlayedExecutor.on(stage);
    List<ExecutorEvent> ticks() => [
      for (final event in played.told)
        if (event.isTick) event,
    ];
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    requireSame(ticks().length, 0, 'ticks before anybody looks');
    // A busy computer lets the delay take longer than it says.
    final looks = Stopwatch()..start();
    played.executor.ticks(wanted: true);
    await Future<void>.delayed(const Duration(milliseconds: 1250));
    played.executor.ticks(wanted: false);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final (came, took) = (ticks().length, looks.elapsedMilliseconds);
    require(came > 0 && came <= took ~/ 500 + 1, '$came ticks in $took ms.');
    await Future<void>.delayed(const Duration(milliseconds: 600));
    requireSame(ticks().length, came, 'ticks after nobody looks any more');
    await film.requireWhole(await played.until<StateDone>(film.id));
  }),

  ExecutorCase(
    'a film that is being watched needs the line: what arrives leaves it, '
    'nothing starts, and it goes on from where it was',
    isOfTheQueue: true,
    (stage) async {
      final [film, next] = [
        CaseFilm(stage, 1, size: 600000),
        CaseFilm(stage, 2),
      ];
      final gate = Valve()..let(40);
      stage.server
        ..at(film.path, [SendFilm(film.film, stretch: 4000, valve: gate.next)])
        ..at(next.path, [SendFilm(next.film)]);
      final played = await PlayedExecutor.on(stage);
      final executor = played.executor;
      final madeWay = <bool>[];
      executor.madeWay.listen(madeWay.add);
      await executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await played.waitUntil(() => gate.waiting == 1, 'some of it has come');

      executor.makeWay(wanted: true);
      final aside = await played.until<StateQueued>(film.id);
      require(aside.bytes! > 0, 'It says that nothing of it is there.');
      await played.waitUntil(() => madeWay.isNotEmpty, 'it says so');
      gate.let(3);
      await stage.server.requests.single.over;
      await executor.add(next.order);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      requireSame(stage.server.requests.length, 1, 'how often it asked');
      requireSame(played.states[film.id], aside, 'how it stands meanwhile');
      require(played.states[next.id] is StateQueued, 'The next one began.');
      await executor.remove(next.id);

      executor.makeWay(wanted: false);
      gate.open();
      await film.requireWhole(await played.until<StateDone>(film.id));
      requireSame(madeWay, [true, false], 'what it said of the line');
      requireSame(film.asked, 2, 'how often it was asked for');
      require(
        (stage.server.requests.last.from ?? 0) > 0,
        'It began from the start again.',
      );
    },
  ),

  ExecutorCase('no event names a link, a cookie or a title', (stage) async {
    final [whole, refused] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    stage.server
      ..at(whole.path, [SendFilm(whole.film)])
      ..at(refused.path, [const SendText.page(status: 403)]);
    final played = await PlayedExecutor.on(stage);
    played.executor.ticks(wanted: true);
    await played.executor.add(whole.order);
    await played.executor.add(refused.order);
    await played.until<StateDone>(whole.id);
    await played.until<StateStopped>(refused.id);
    for (final event in played.told) {
      final state = event.state;
      final all = '$event ${state is StateDone ? '' : event.toPlain()}';
      for (final word in [_secret, 'http', 'title', stage.films]) {
        require(!all.contains(word), 'An event says too much: ${event.id}.');
      }
    }
  }),
];

/// Brings [film] into a phase: the one that a [StateQueued], [StateStarting],
/// [StateRunning] or [StateWaiting] is told of, and there it stays.
Future<PlayedExecutor> _bringTo(
  ExecutorStage stage,
  CaseFilm film,
  Type phase,
) async {
  final server = stage.server;
  final played = await PlayedExecutor.on(
    stage,
    settings: caseSettings(filmsAtOnce: phase == StateQueued ? 1 : 3),
  );
  switch (phase) {
    case const (StateQueued):
      final first = CaseFilm(stage, 1);
      server.at(first.path, [const SaysNothing()]);
      await played.executor.add(first.order);
      await played.until<StateStarting>(first.id);
      await played.executor.add(film.order);
      await played.until<StateQueued>(film.id);
    case const (StateStarting):
      server.at(film.path, [const SaysNothing()]);
      await played.executor.add(film.order);
      await played.until<StateStarting>(film.id);
      await played.waitUntil(() => film.asked == 1, 'it is asked for');
    case const (StateRunning):
      final gate = Valve()..let(5);
      server.at(film.path, [
        SendFilm(film.film, stretch: film.film.size ~/ 15, valve: gate.next),
      ]);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      // The server has sent all that it was let.
      await played.waitUntil(() => gate.waiting == 1, 'it has sent its part');
    case const (StateWaiting):
      server.at(film.path, [const SendStatus(503, retryAfter: '600')]);
      await played.executor.add(film.order);
      await played.until<StateWaiting>(film.id);
    default:
      throw ArgumentError('There is no way to bring a film there.');
  }
  return played;
}
