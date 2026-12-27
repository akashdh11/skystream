// Streams as the app sees them (plan 5D, 5D-4): what the engine makes of an
// order whose link leads to lists. How one of them is fetched is tested in
// stream_run_test.dart.
import 'dart:async';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/aes_lock.dart';
import '../support/engine_stage.dart';
import '../support/examples.dart' show journalPath;

void main() {
  late EngineStage stage;
  setUp(() async => stage = await EngineStage.open());
  tearDown(() => stage.close());

  Future<void> aWhile([int milliseconds = 100]) =>
      Future.delayed(Duration(milliseconds: milliseconds));

  Journal journalOf(CaseFilm row) => (Journal.read(
    stage.disk.contentOf(journalPath(row.id)),
  ) as FileFound<Journal>).value;

  /// Where the files of [row] lie on the server.
  String at(CaseFilm row) => '/s${row.number}';

  int asked(CaseFilm row, String file) =>
      stage.server.requestsAt('${at(row)}/$file').length;

  /// An order for [row] whose link leads to the list [to].
  DownloadOrder order(
    CaseFilm row, {
    bool isKnown = true,
    bool justChosen = false,
    String to = 'main.m3u8',
    String? list,
  }) => DownloadOrder(
    row.recipeAt(
      at: '${stage.server.address('${at(row)}/$to')}',
      isStream: isKnown,
      justChosen: justChosen,
    ),
    list: list,
  );

  void expectWhole(CaseFilm row, StateDone state, SmallStream stream) {
    expect(p.extension(state.path), '.${stream.ending}');
    expect(
      p.withoutExtension(state.path),
      p.withoutExtension(row.place),
      reason: 'the place of a film',
    );
    expect(stage.disk.contentOf(state.path), stream.joined);
    expect((state.bytes, state.isSizeGuess), (stream.joined.length, false));
  }

  /// [stream] at [row], with its part [k] held back until the gate opens.
  Valve hold(CaseFilm row, SmallStream stream, int k) {
    stream.serve(stage.server, at: at(row));
    final gate = Valve();
    stage.server.at('${at(row)}/p$k.${stream.ending}', [
      sendBytes(stream.sent(k), valve: gate.next, when: Asked.first()),
      sendBytes(stream.sent(k)),
    ]);
    return gate;
  }

  /// Whether all of [stream] before its part [k] is in the part file of [row].
  bool isWrittenUntil(CaseFilm row, SmallStream stream, int k) =>
      (stage.disk.contentOf(row.recipe.part)?.length ?? 0) >=
      stream.lengthUntil(k);

  /// Orders [stream] at [row], and waits until its part [k] is asked for and all
  /// before it is written.
  Future<PlayedExecutor> begunUntil(
    CaseFilm row,
    SmallStream stream,
    int k,
  ) async {
    hold(row, stream, k);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(order(row));
    await played.waitUntil(
      () =>
          asked(row, 'p$k.${stream.ending}') == 1 &&
          isWrittenUntil(row, stream, k),
      'the part $k is asked for, and all before it written',
    );
    return played;
  }

  for (final isMp4 in [false, true]) {
    test('a link that nobody knew to be a stream becomes one file'
        '${isMp4 ? ', an mp4 too' : ''}', () async {
      final row = CaseFilm(stage, 1);
      final stream = SmallStream(isMp4: isMp4)
        ..serve(stage.server, at: at(row));
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(order(row, isKnown: false));
      expectWhole(row, await played.until<StateDone>(row.id), stream);
      final told = played.toldOf(row.id);
      expect(told.whereType<StateStopped>(), isEmpty);
      expect(told.whereType<StateWaiting>(), isEmpty);
      final running = told.whereType<StateRunning>();
      expect(running, isNotEmpty);
      expect(
        running.every((state) => state.total == null || state.isSizeGuess),
        isTrue,
      );
      // Once as a film, and once as what it is.
      expect(asked(row, 'main.m3u8'), 2);
    });
  }

  test('a known one is not asked for as a film first', () async {
    final row = CaseFilm(stage, 1);
    final stream = SmallStream(hasSoundApart: true)
      ..serve(stage.server, at: at(row));
    final played = await PlayedExecutor.on(
      stage,
      settings: caseSettings(connections: 3),
    );
    await played.executor.add(order(row));
    expectWhole(row, await played.until<StateDone>(row.id), stream);
    expect(asked(row, 'main.m3u8'), 1);
    for (var k = 0; k < stream.count; k++) {
      expect((asked(row, 'p$k.ts'), asked(row, 'a$k.ts')), (1, 1));
    }
  });

  test('goes on after a pause behind the last part, without a list', () async {
    final row = CaseFilm(stage, 1);
    final stream = SmallStream();
    final played = await begunUntil(row, stream, 3);
    await played.executor.pause(row.id);
    final paused = played.states[row.id]! as StatePaused;
    expect(paused.bytes, greaterThan(0));
    expect(paused.isSizeGuess, isTrue);
    await aWhile();
    expect(asked(row, 'p3.ts'), 1);

    await played.executor.add(order(row));
    expectWhole(row, await played.until<StateDone>(row.id), stream);
    expect((asked(row, 'main.m3u8'), asked(row, 'picture.m3u8')), (1, 1));
    expect((asked(row, 'p0.ts'), asked(row, 'p3.ts')), (1, 2));
  });

  test('goes on by itself after a kill', () async {
    final row = CaseFilm(stage, 1);
    final stream = SmallStream();
    await begunUntil(row, stream, 3);
    await stage.kill();
    final again = await PlayedExecutor.on(stage);
    expect(again.found[row.id], isA<StateQueued>());
    expectWhole(row, await again.until<StateDone>(row.id), stream);
  });

  test('what has come and still waits for the disk when the engine closes is '
      'asked for again, and nothing that is written', () async {
    final row = CaseFilm(stage, 1);
    final stream = SmallStream();
    hold(row, stream, 3);
    // A disk with much to do: the file has no beginning yet when the third part
    // has come.
    final slow = Completer<void>();
    stage.disk.onStep = (step, path) async {
      if (!step.changes || !p.basename(path).startsWith('parts.json')) return;
      await slow.future;
    };
    addTearDown(() => slow.isCompleted ? null : slow.complete());
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(order(row));
    await played.waitUntil(() => asked(row, 'p3.ts') == 1, 'the fourth part');
    expect(stage.disk.contentOf(row.recipe.part) ?? const [], isEmpty);
    final closing = played.executor.close();
    await aWhile();
    slow.complete();
    await closing;

    final again = await PlayedExecutor.on(stage);
    expect(again.found[row.id]!.bytes, stream.lengthUntil(1));
    expectWhole(row, await again.until<StateDone>(row.id), stream);
    expect(
      [for (var k = 0; k < stream.count; k++) asked(row, 'p$k.ts')],
      [1, 2, 2, 2, for (var k = 4; k < stream.count; k++) 1],
    );
  });

  test('what its lists have said is read when it goes on, and not at the '
      'start', () async {
    final rows = [for (var i = 1; i <= 5; i++) CaseFilm(stage, i)];
    final streams = [for (final row in rows) SmallStream(film: row.number)];
    for (final (i, row) in rows.indexed) {
      hold(row, streams[i], 2);
    }
    final played = await PlayedExecutor.on(
      stage,
      settings: caseSettings(filmsAtOnce: 5),
    );
    for (final row in rows) {
      await played.executor.add(order(row));
    }
    await played.waitUntil(
      () => rows.indexed.every(
        (it) =>
            asked(it.$2, 'p2.ts') == 1 &&
            isWrittenUntil(it.$2, streams[it.$1], 2),
      ),
      'all have begun',
    );
    for (final row in rows) {
      await played.executor.pause(row.id);
    }
    await stage.kill();

    final opened = <String>[];
    stage.disk.onStep = (_, path) async => opened.add(p.basename(path));
    final again = await PlayedExecutor.on(stage);
    expect(again.found.values, everyElement(isA<StatePaused>()));
    expect([
      for (final row in rows) again.found[row.id]!.bytes,
    ], everyElement(greaterThan(0)));
    expect(opened, contains('journal.json'));
    expect(opened, isNot(contains('parts.json')));
    await again.executor.add(order(rows.first));
    expectWhole(
      rows.first,
      await again.until<StateDone>(rows.first.id),
      streams.first,
    );
    expect(opened, contains('parts.json'));
  });

  test('a list with one part that is a film is fetched as a film', () async {
    final row = CaseFilm(stage, 1, size: 300000);
    stage.server
      ..at('${at(row)}/main.m3u8', [
        const SendText('#EXTM3U\n#EXTINF:3600,\nfilm.mp4\n#EXT-X-ENDLIST'),
      ])
      ..at('${at(row)}/film.mp4', [SendFilm(row.film, stretch: 8000)]);
    final played = await PlayedExecutor.on(
      stage,
      settings: caseSettings(connections: 3),
    );
    for (final isKnown in [false, true]) {
      if (isKnown) {
        // Known as a stream, it isn't one any more.
        final other = CaseFilm(stage, 2);
        stage.server.at('${at(other)}/main.m3u8', [
          const SendText('#EXTM3U\n#EXTINF:3600,\n/2\n#EXT-X-ENDLIST'),
        ]);
        stage.server.at(other.path, [SendFilm(other.film)]);
        await played.executor.add(order(other));
        final end = await played.until<StateStopped>(other.id);
        expect(end.reason, StopReason.refused);
        continue;
      }
      await played.executor.add(order(row, isKnown: false));
      await row.requireWhole(await played.until<StateDone>(row.id));
      final requests = stage.server.requestsAt('${at(row)}/film.mp4');
      expect(requests.length, greaterThan(1));
      expect(
        requests.map((it) => it.from ?? 0).toSet(),
        hasLength(greaterThan(1)),
        reason: 'over several lines',
      );
    }
  });

  for (final (name, isMadeUp) in [
    ('a list with one part', false),
    ('one that an extension has written', true),
  ]) {
    test(
      '$name that is a film: after a cut and after a kill it goes on where it '
      'was',
      () async {
        final row = CaseFilm(stage, 1, size: 300000);
        final film = '${stage.server.address('${at(row)}/film.mp4')}';
        String list(String part) =>
            '#EXTM3U\n#EXTINF:3600,\n$part\n#EXT-X-ENDLIST';
        stage.server
          ..at('${at(row)}/main.m3u8', [SendText(list('film.mp4'))])
          ..at('${at(row)}/film.mp4', [
            SendFilm(row.film, cutAfter: 100000, when: Asked.first()),
            SendFilm(
              row.film,
              stretch: 8000,
              cutAfter: 60000,
              when: (request) => request.number < 6,
            ),
            SendFilm(row.film),
          ]);
        final order = DownloadOrder(
          row.recipeAt(
            at: isMadeUp
                ? film
                : '${stage.server.address('${at(row)}/main.m3u8')}',
            isStream: isMadeUp,
          ),
          list: isMadeUp ? list(film) : null,
        );
        var played = await PlayedExecutor.on(stage);
        await played.executor.add(order);
        await played.waitUntil(
          () => stage.server.requestsAt('${at(row)}/film.mp4').length > 2,
          'it was cut twice',
        );
        await stage.kill();
        played = await PlayedExecutor.on(stage);
        await row.requireWhole(await played.until<StateDone>(row.id));
        expect(
          stage.server
              .requestsAt('${at(row)}/film.mp4')
              .where((request) => (request.from ?? 0) == 0),
          hasLength(1),
          reason: 'nothing is fetched anew',
        );
      },
    );
  }

  test('a stream whose link has a film today is refused, and what is there '
      'stays. Just chosen it makes way', () async {
    final row = CaseFilm(stage, 1);
    final played = await begunUntil(row, SmallStream(), 3);
    await played.executor.pause(row.id);
    final there = journalOf(row).have.bytes;
    stage.server.at(row.path, [SendFilm(row.film)]);

    await played.executor.add(DownloadOrder(row.recipeAt(isStream: true)));
    final end = await played.until<StateStopped>(row.id);
    expect(end.reason, StopReason.refused);
    expect(journalOf(row).have.bytes, there);

    await played.executor.add(DownloadOrder(row.recipeAt(justChosen: true)));
    await row.requireWhole(await played.until<StateDone>(row.id));
  });

  test("a film in a dead stream's place has a size of its own from the first "
      'word on, and no guess', () async {
    final row = CaseFilm(stage, 1);
    final played = await begunUntil(row, SmallStream(), 3);
    await played.executor.pause(row.id);
    stage.server.at(row.path, [SendFilm(row.film)]);
    final before = played.toldOf(row.id).length;
    await played.executor.add(DownloadOrder(row.recipeAt()));
    await row.requireWhole(await played.until<StateDone>(row.id));
    final told = played.toldOf(row.id).skip(before);
    expect(told.where((state) => state.isSizeGuess), isEmpty);
  });

  test('a list that an extension has written is there after a kill, before its '
      'turn had come', () async {
    final [first, second] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    stage.server.at(first.path, [const SaysNothing()]);
    final stream = SmallStream()..serve(stage.server, at: at(second));
    final settings = caseSettings(filmsAtOnce: 1);
    final played = await PlayedExecutor.on(stage, settings: settings);
    await played.executor.add(first.order);
    await played.executor.add(
      order(
        second,
        to: 'p0.ts',
        list: stream.list(before: '${stage.server.address('${at(second)}/')}'),
      ),
    );
    await played.until<StateQueued>(second.id);
    await stage.kill();

    final again = await PlayedExecutor.on(stage, settings: settings);
    await again.executor.remove(first.id);
    expectWhole(second, await again.until<StateDone>(second.id), stream);
  });

  test('leaves nothing when it is removed, and only the film when it is '
      'forgotten', () async {
    final row = CaseFilm(stage, 1);
    final stream = SmallStream();
    final played = await begunUntil(row, stream, 3);
    List<String> ofIt() => [
      for (final path in stage.disk.paths)
        if (path.contains(row.id) || path.contains(row.title)) path,
    ];
    expect(ofIt(), isNotEmpty);
    await played.executor.remove(row.id);
    expect(ofIt(), isEmpty);

    await played.executor.add(
      order(row, list: stream.list(before: '${at(row)}/')),
    );
    final done = await played.until<StateDone>(row.id);
    await played.executor.forget(row.id);
    expect(ofIt(), [done.path]);
  });

  test('a site that gives one part at a time gives the film', () async {
    final row = CaseFilm(stage, 1);
    final stream = SmallStream(count: 8)..serve(stage.server, at: at(row));
    for (var k = 0; k < stream.count; k++) {
      stage.server.at('${at(row)}/p$k.ts', [
        const SendStatus(403, when: Asked.withAnotherFilm),
        sendBytes(stream.sent(k), valve: () => aWhile(5)),
      ]);
    }
    final played = await PlayedExecutor.on(
      stage,
      settings: caseSettings(connections: 4),
    );
    await played.executor.add(order(row));
    expectWhole(row, await played.until<StateDone>(row.id), stream);
  });

  test('a site that had enough for a moment gives one part at a time, also '
      'behind a pause, and several again after twenty', () async {
    final row = CaseFilm(stage, 1);
    final stream = SmallStream(count: 44)..serve(stage.server, at: at(row));
    var open = 0;
    final beside = <int, int>{};
    final gate = Valve();
    var hasRefused = false;
    for (var k = 0; k < stream.count; k++) {
      stage.server.at('${at(row)}/p$k.ts', [
        if (k == 1)
          SendStatus(403, when: (_) => !hasRefused && (hasRefused = true)),
        if (k == 10)
          sendBytes(stream.sent(k), valve: gate.next, when: Asked.first()),
        sendBytes(
          stream.sent(k),
          valve: () async {
            beside[k] = open++;
            await aWhile(15);
            open--;
          },
        ),
      ]);
    }
    final played = await PlayedExecutor.on(
      stage,
      settings: caseSettings(connections: 2),
    );
    await played.executor.add(order(row));
    await played.waitUntil(() => asked(row, 'p10.ts') == 1, 'the part 10');
    // Until then none was asked for beside it.
    await aWhile(30);
    expect(asked(row, 'p11.ts'), 0);
    await played.executor.pause(row.id);
    await played.until<StatePaused>(row.id);
    gate.open();
    await played.executor.add(order(row));
    expectWhole(row, await played.until<StateDone>(row.id), stream);
    int besideMost(int from, int to) =>
        [for (var k = from; k <= to; k++) beside[k]!]
            .fold(0, (a, b) => a > b ? a : b);
    // Eight have come before the pause, so twelve were left.
    expect(besideMost(11, 20), 0);
    expect(besideMost(24, 38), 1);
  });

  test('no event names a link or a key', () async {
    final row = CaseFilm(stage, 1);
    final stream = SmallStream(
      lock: aesLock(Uint8List.fromList(List.filled(16, 7))),
    )..serve(stage.server, at: at(row));
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(order(row));
    expectWhole(row, await played.until<StateDone>(row.id), stream);
    expect(played.told.join(), isNot(contains('m3u8')));
    expect(stage.faults, isEmpty);
  });
}
