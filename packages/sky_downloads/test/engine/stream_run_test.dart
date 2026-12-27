// A stream becomes one file (plan 5D, 5D-4: R1, R8 to R10, R14), on a disk that
// forgets and against a site that misbehaves.
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/src/engine/ahead_room.dart';
import 'package:sky_downloads/src/engine/stream_run.dart' show LinesGiven;
import 'package:sky_downloads/src/hls/ts_packets.dart';
import 'package:sky_downloads/src/testing/small_media.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/aes_lock.dart';
import '../support/examples.dart';
import '../support/film_bench.dart';

const _name = FilmBench.target;
final _key = Uint8List.fromList([for (var i = 0; i < 16; i++) i * 7 + 1]);

/// Everything small, and no pause worth waiting for.
const _limits = EngineLimits(
  syncBytes: 3000,
  stretchBytes: 1000,
  cutPause: Duration(milliseconds: 5),
  renameWithin: Duration(milliseconds: 40),
);

void main() {
  late FilmBench bench;

  setUp(() async => bench = await FilmBench.start(limits: _limits));
  tearDown(() => bench.close());

  Recipe recipe({
    String at = '/s',
    bool justChosen = false,
    bool isStream = true,
    Map<String, String> headers = const {},
    SiteRules? rules,
  }) => _recipe(
    '${bench.server.address('$at/main.m3u8')}',
    justChosen: justChosen,
    isStream: isStream,
    headers: headers,
    rules: rules,
  );

  Future<FilmEnd> run({
    Recipe? order,
    int connections = 1,
    AheadRoom? room,
    bool Function()? isInCompany,
  }) async => (await bench.prepareStream(
    order ?? recipe(),
    connections: connections,
    room: room,
    isInCompany: isInCompany,
  )).run();

  /// That [stream] is there, whole and in one file.
  void expectDone(FilmEnd end, SmallStream stream) {
    expect(end, isA<FilmDone>());
    final path = '$_name.${stream.ending}';
    expect((end as FilmDone).path, path);
    final file = bench.files.contentOf(path)!;
    expect(file.length, stream.joined.length);
    expect(_firstDifference(file, stream.joined), isNull);
    expect(end.size, file.length);
    expect(bench.journal.phase, JournalPhase.done);
    expect(bench.files.contentOf(bench.part), isNull);
  }

  int asked(String path) => bench.server.requestsAt('/s/$path').length;

  final kinds = {
    'a transport stream': () => SmallStream(),
    'one with its sound apart': () => SmallStream(hasSoundApart: true),
    'one that is locked': () => SmallStream(lock: aesLock(_key)),
    'one with a break': () => SmallStream(breaksAt: {2, 4}),
    'one in stretches of a file': () => SmallStream(inOneFile: true),
    'an mp4': () => SmallStream(isMp4: true),
    'an mp4 with its sound apart': () =>
        SmallStream(isMp4: true, hasSoundApart: true),
    'an mp4 that is locked, header and all': () =>
        SmallStream(isMp4: true, lock: aesLock(_key), hasSoundApart: true),
    'an mp4 with a break, in stretches of a file': () =>
        SmallStream(isMp4: true, inOneFile: true, breaksAt: {3}),
  };

  for (final MapEntry(key: name, value: make) in kinds.entries) {
    group(name, () {
      test('becomes one file, with one line and with several', () async {
        final stream = make()..serve(bench.server);
        for (final lines in [1, 4, 8]) {
          bench.disk = null;
          expectDone(await run(connections: lines), stream);
        }
      });

      test('goes on behind each part, and asks for no list again', () async {
        final stream = make()..serve(bench.server);
        for (var parts = 1; parts < stream.count; parts++) {
          // Each time the site breaks down behind so many parts.
          _breakDownBehind(bench.server, stream, parts);
          final end = await run(connections: 2);
          expect(end, isA<FilmCut>(), reason: 'behind part $parts');
          expect((end as FilmCut).ranges, isTrue);
          expect(bench.journal.stream!.parts, parts);
        }
        stream.serve(bench.server);
        final lists = asked('main.m3u8') + asked('picture.m3u8');
        expect(lists, 2);
        expectDone(await run(), stream);
        expect(asked('main.m3u8') + asked('picture.m3u8'), lists);
      });
    });
  }

  test(
    'several lines are open at once, and never more than there may be',
    () async {
      final stream = SmallStream(count: 12)..serve(bench.server);
      final valve = Valve();
      for (var k = 0; k < stream.count; k++) {
        bench.server.at('/s/p$k.ts', [
          sendBytes(stream.sent(k), valve: valve.next),
        ]);
      }
      final run = await bench.prepareStream(recipe(), connections: 4);
      final ended = run.run();
      while (valve.waiting < 4) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(run.connections, 4);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(valve.waiting, 4);
      valve.open();
      expectDone(await ended, stream);
    },
  );

  test(
    'parts that come in the wrong order are written in the right one',
    () async {
      final stream = SmallStream(hasSoundApart: true)..serve(bench.server);
      final first = Valve();
      bench.server.at('/s/p0.ts', [
        sendBytes(stream.sent(0), valve: first.next),
      ]);
      final run = await bench.prepareStream(recipe(), connections: 4);
      final ended = run.run();
      while (asked('p5.ts') == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(run.bytes, greaterThan(stream.sent(1).length));
      expect(bench.files.contentOf(bench.part) ?? const [], isEmpty);
      first.open();
      expectDone(await ended, stream);
    },
  );

  test('streams share one room, and none stops another', () async {
    final stream = SmallStream(count: 10)..serve(bench.server);
    final most = stream.sent(0).length * 2;
    final room = AheadRoom(() => most);
    var held = 0;
    final benches = [
      bench,
      for (var k = 0; k < 2; k++) await FilmBench.start(limits: _limits),
    ];
    final runs = [
      for (final it in benches)
        await it.prepareStream(
          recipe(),
          connections: 4,
          room: room,
          onStep: (_) {},
        ),
    ];
    var isOver = false;
    final ends = Future.wait([for (final run in runs) run.run()])
      ..whenComplete(() => isOver = true).ignore();
    while (!isOver) {
      if (room.held > held) held = room.held;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    for (final end in await ends) {
      expect(end, isA<FilmDone>());
    }
    // Beside the room there is the part of each whose turn it is, and what was
    // on its way when the room got full.
    expect(held, lessThan(most + stream.sent(0).length * 12));
    expect(room.held, 0);
    for (final it in benches.skip(1)) {
      await it.close();
    }
  });

  group('the size', () {
    test('is a guess by the playing time until the end is there', () async {
      final stream = SmallStream()..serve(bench.server);
      _breakDownBehind(bench.server, stream, 3);
      final run = await bench.prepareStream(recipe());
      await run.run();
      expect(run.isSizeGuess, isTrue);
      // Half of the film is there.
      expect(run.total, closeTo(run.bytes * 2, 2));
      expect(bench.journal.size, isNull);
      expect(bench.journal.stream!.total, run.total);
      stream.serve(bench.server);
      final last = await bench.prepareStream(recipe());
      await last.run();
      expect(last.isSizeGuess, isFalse);
      expect(last.total, stream.joined.length);
    });

    test('is what the list says before the first part has come', () async {
      SmallStream().serve(bench.server);
      bench.server.at('/s/p0.ts', [const SaysNothing()]);
      final run = await bench.prepareStream(recipe());
      final ended = run.run();
      while (asked('p0.ts') == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      // 400,000 bits a second, for 2.4 seconds.
      expect(run.total, 120000);
      expect(run.isSizeGuess, isTrue);
      expect(await run.stop(), isA<FilmPaused>());
      expect(await ended, isA<FilmPaused>());
    });
  });

  group('a part that is refused', () {
    test('is there under the address that a new list gives', () async {
      final stream = SmallStream()..serve(bench.server);
      _breakDownBehind(bench.server, stream, 3);
      await run();
      // The addresses have died meanwhile, and the list names others.
      for (var k = 0; k < stream.count; k++) {
        bench.server
          ..at('/s/p$k.ts', [const SendStatus(403)])
          ..at('/s/new/p$k.ts', [sendBytes(stream.sent(k))]);
      }
      bench.server.at('/s/picture.m3u8', [
        SendText(stream.list(before: 'new/')),
      ]);
      final id = bench.journal.stream!.list;
      expectDone(await run(connections: 3), stream);
      expect(bench.journal.stream!.list, id);
      // Only the last one that was there is fetched once more.
      expect(bench.server.requestsAt('/s/new/p0.ts'), isEmpty);
      expect(bench.server.requestsAt('/s/new/p2.ts'), hasLength(1));
    });

    test('and by the new list too: the link is dead', () async {
      final stream = SmallStream()..serve(bench.server);
      _breakDownBehind(bench.server, stream, 3);
      await run();
      final there = bench.journal.have;
      bench.server.at('/s/p3.ts', [const SendStatus(410)]);
      final lists = asked('main.m3u8');
      expect(_reasonOf(await run()), StopReason.refused);
      expect(asked('main.m3u8'), lists + 1);
      expect(bench.journal.have, there);
    });

    test('of a list that was just read: no list is read once more', () async {
      SmallStream().serve(bench.server);
      bench.server.at('/s/p0.ts', [const SendStatus(404)]);
      expect(_reasonOf(await run()), StopReason.refused);
      expect(asked('main.m3u8'), 1);
    });

    test('since only one line is allowed: it goes on with that one', () async {
      final stream = SmallStream(count: 8)..serve(bench.server);
      for (var k = 0; k < stream.count; k++) {
        bench.server.at('/s/p$k.ts', [
          const SendStatus(503, when: Asked.withAnotherFilm),
          // Long enough for the next one to come meanwhile, and to be tried
          // three times.
          sendBytes(
            stream.sent(k),
            valve: () => Future.delayed(const Duration(milliseconds: 100)),
          ),
        ]);
      }
      final run = await bench.prepareStream(recipe(), connections: 4);
      expectDone(await run.run(), stream);
      expect(run.wantsOne, isTrue);
      expect(asked('main.m3u8'), 1);
    });

    test('beside another film is no verdict', () async {
      SmallStream().serve(bench.server);
      bench.server.at('/s/p0.ts', [const SendStatus(403)]);
      expect(await run(isInCompany: () => true), isA<FilmRefusedInCompany>());
    });

    test('by a host that we kept the sign-in from: such a stream can not be '
        'saved', () async {
      final stream = SmallStream()..serve(bench.server);
      final elsewhere = bench.server.address('/s/', onAnotherHost: true);
      bench.server
        ..at('/s/picture.m3u8', [SendText(stream.list(before: '$elsewhere'))])
        ..at('/s/p0.ts', [
          SendStatus(401, when: Asked.without('authorization', 'Bearer')),
          sendBytes(stream.sent(0)),
        ]);
      final order = recipe(headers: const {'Authorization': 'Bearer made-up'});
      expect(_reasonOf(await run(order: order)), StopReason.playlist);
      expect(
        bench.server
            .requestsAt('/s/p0.ts')
            .every((it) => !it.headers.containsKey('authorization')),
        isTrue,
      );
    });
  });

  group('a part that is damaged', () {
    test('is fetched again', () async {
      final stream = SmallStream()..serve(bench.server);
      bench.server.at('/s/p2.ts', [
        sendBytes(Uint8List(3000)..fillRange(0, 3000, 1), when: Asked.first(2)),
        sendBytes(stream.sent(2)),
      ]);
      expectDone(await run(), stream);
      expect(asked('p2.ts'), 3);
    });

    test('ends it at the third time, and what is there stays', () async {
      SmallStream().serve(bench.server);
      bench.server.at('/s/p2.ts', [
        sendBytes(Uint8List(3000)..fillRange(0, 3000, 1)),
      ]);
      expect(_reasonOf(await run(connections: 2)), StopReason.other);
      // And once more, to see whether it is a clip that comes for the next one
      // as well.
      expect(asked('p2.ts'), 4);
      expect(bench.journal.stream!.parts, 2);
    });

    test('by a wrong key: the key is fetched again as well', () async {
      final stream = SmallStream(lock: aesLock(_key))..serve(bench.server);
      bench.server.at('/s/key', [
        sendBytes(Uint8List(16)..[0] = 1, when: Asked.first()),
        sendBytes(_key),
      ]);
      expectDone(await run(), stream);
    });
  });

  test('a key that begins as something packed does is a key', () async {
    final key = Uint8List.fromList([0x1f, 0x8b, 8, 0, ..._key.skip(4)]);
    final stream = SmallStream(lock: aesLock(key))..serve(bench.server);
    expectDone(await run(), stream);
  });

  test(
    'a key that the site has packed is unpacked, and nothing else than a key '
    'comes of it',
    () async {
      final stream = SmallStream(lock: aesLock(_key))..serve(bench.server);
      for (final wrong in [
        gzip.encode(Uint8List(17)),
        gzip.encode(_key).sublist(0, 20),
        // Much more than a key can be.
        gzip.encode(Uint8List(500000)),
      ]) {
        bench.server.at('/s/key', [sendBytes(Uint8List.fromList(wrong))]);
        expect(_reasonOf(await run()), StopReason.refused);
      }
      bench.server.at('/s/key', [
        sendBytes(Uint8List.fromList(gzip.encode(_key))),
      ]);
      expectDone(await run(), stream);
    },
  );

  group('a transport stream whose tables stand in a header', () {
    /// Puts the header of [stream], its first two packets, at a place of its own,
    /// and so of its sound.
    void serve(SmallStream stream) {
      stream.serve(bench.server);
      const tables = 2 * tsPacketLength;
      for (final isSound in [false, true]) {
        final name = isSound ? 'a' : 'p';
        final part = isSound ? stream.sound : stream.picture;
        bench.server
          ..at('/s/${isSound ? 'sound' : 'picture'}.m3u8', [
            SendText(
              stream
                  .list(isSound: isSound)
                  .replaceFirst(
                    '#EXTINF',
                    '#EXT-X-MAP:URI="${name}head.ts"\n#EXTINF',
                  ),
            ),
          ])
          ..at('/s/${name}head.ts', [
            sendBytes(Uint8List.sublistView(part(0), 0, tables)),
          ]);
        for (var k = 0; k < stream.count; k++) {
          bench.server.at('/s/$name$k.ts', [
            sendBytes(Uint8List.sublistView(part(k), tables)),
          ]);
        }
      }
    }

    test(
      'becomes the same file, also when it stops behind each part',
      () async {
        for (final stream in [
          SmallStream(breaksAt: {3}),
          SmallStream(hasSoundApart: true),
        ]) {
          bench.disk = null;
          serve(stream);
          expectDone(await run(connections: 3), stream);
          bench.disk = null;
          for (var parts = 1; parts < stream.count; parts++) {
            serve(stream);
            bench.server.at('/s/p$parts.ts', [const SendStatus(500)]);
            expect(await run(), isA<FilmCut>());
            expect(bench.journal.stream!.parts, parts);
          }
          serve(stream);
          expectDone(await run(), stream);
        }
      },
    );

    test('and its sound in an mp4 can not be saved', () async {
      serve(SmallStream(hasSoundApart: true));
      bench.server.at('/s/ahead.ts', [
        sendBytes(SmallStream(isMp4: true, hasSoundApart: true).soundHead),
      ]);
      expect(_reasonOf(await run()), StopReason.playlist);
    });
  });

  test('a page in the place of a key is as good as a refusal', () async {
    SmallStream(lock: aesLock(_key)).serve(bench.server);
    bench.server.at('/s/key', [const SendText.page()]);
    expect(_reasonOf(await run()), StopReason.refused);
    expect(asked('p0.ts'), 0);
  });

  test('a line that is cut in the middle of a part goes on there', () async {
    final stream = SmallStream()..serve(bench.server);
    bench.server
      ..at('/s/p1.ts', [sendBytes(stream.sent(1), cutAfter: 2000)])
      ..at('/s/p2.ts', [
        sendBytes(stream.sent(2), cutAfter: 2000, when: Asked.first()),
        sendBytes(stream.sent(2), ranges: false),
      ]);
    expectDone(await run(), stream);
    expect(
      [for (final it in bench.server.requestsAt('/s/p1.ts')) it.from],
      [null, 2000, 4000, 6000],
    );
  });

  test('a part without a length is taken when it ends twice in the same '
      'place', () async {
    final stream = SmallStream()..serve(bench.server);
    bench.server
      ..at('/s/p1.ts', [sendBytes(stream.sent(1), saysSize: false)])
      ..at('/s/p2.ts', [sendBytes(stream.sent(2), inChunks: true)])
      ..at('/s/p3.ts', [
        sendBytes(
          stream.sent(3),
          saysSize: false,
          cutAfter: 1000,
          when: Asked.first(),
        ),
        sendBytes(stream.sent(3), saysSize: false),
      ]);
    expectDone(await run(), stream);
    expect(asked('p2.ts'), 1);
  });

  for (final (name, step) in [
    ('is busy', const SendStatus(503, when: _second)),
    ('has had enough of us', const SendStatus(429, when: _second)),
    ('refuses', const SendStatus(403, when: _second)),
    ('sends a page', const SendText.page(when: _second)),
    ('sends nothing', const SendText('', when: _second)),
  ]) {
    test('a part without a length was cut, and the site $name when it is asked '
        'for the rest: no hole', () async {
      final stream = SmallStream()..serve(bench.server);
      bench.server.at('/s/p3.ts', [
        sendBytes(
          stream.sent(3),
          saysSize: false,
          cutAfter: 7 * 188,
          when: Asked.first(),
        ),
        step,
        sendBytes(stream.sent(3), saysSize: false),
      ]);
      var end = await run();
      if (end is! FilmDone) end = await run();
      expectDone(end, stream);
    });
  }

  test('a list without a length that was cut is read again', () async {
    final stream = SmallStream()..serve(bench.server);
    // So that its last line isn't missed.
    final list = stream.list().replaceFirst(
      '#EXTM3U',
      '#EXTM3U\n#EXT-X-PLAYLIST-TYPE:VOD',
    );
    ServerStep sent(int? cutAfter, {When? when}) => sendBytes(
      utf8.encode(list),
      saysSize: false,
      cutAfter: cutAfter,
      when: when,
    );
    bench.server.at('/s/picture.m3u8', [
      sent(list.indexOf('p3.ts') - 14, when: Asked.first()),
      sent(null),
    ]);
    expectDone(await run(), stream);
    // The whole one has its last line, and isn't read a third time.
    expect(asked('picture.m3u8'), 2);
  });

  test(
    'a list of lists without a length is read until it has come twice in the '
    'same length',
    () async {
      final stream = SmallStream(hasSoundApart: true)..serve(bench.server);
      final list = utf8.encode(stream.main);
      bench.server.at('/s/main.m3u8', [
        sendBytes(list, saysSize: false, cutAfter: 60, when: Asked.first()),
        sendBytes(list, saysSize: false),
      ]);
      expectDone(await run(), stream);
      expect(asked('main.m3u8'), 3);
    },
  );

  group('several lines, and a part that', () {
    /// How many parts the site is giving at this moment, and for each part how
    /// many others it gave beside it.
    var open = 0;
    final beside = <int, int>{};
    setUp(() {
      open = 0;
      beside.clear();
    });

    /// The part [k], which takes a moment, so that others are asked for beside
    /// it.
    ServerStep slowly(SmallStream stream, int k) => sendBytes(
      stream.sent(k),
      valve: () async {
        beside[k] = open++;
        await Future<void>.delayed(const Duration(milliseconds: 15));
        open--;
      },
    );

    /// [count] parts, for each of which come the steps that [first] gives.
    SmallStream serve(int count, List<ServerStep> Function(int k) first) {
      final stream = SmallStream(count: count)..serve(bench.server);
      for (var k = 0; k < count; k++) {
        bench.server.at('/s/p$k.ts', [...first(k), slowly(stream, k)]);
      }
      return stream;
    }

    /// The most that came beside one of the parts from [from] to [to].
    int besideMost(int from, int to) =>
        [for (var k = from; k <= to; k++) beside[k]!]
            .fold(0, (a, b) => a > b ? a : b);

    for (final (name, fault) in [
      // An asker asks once more by itself.
      ('is cut before its answer', HangsUp(when: Asked.first(2))),
      ('is met by a 503', SendStatus(503, when: Asked.first())),
      ('is met by a 500 twice', SendStatus(500, when: Asked.first(2))),
    ]) {
      test('$name comes beside the others, and they stay', () async {
        final stream = serve(40, (k) => [if (k == 6) fault]);
        final run = await bench.prepareStream(recipe(), connections: 4);
        expectDone(await run.run(), stream);
        expect(run.wantsOne, isFalse);
        expect(besideMost(12, 24), greaterThan(1));
        expect(asked('main.m3u8'), 1);
      });
    }

    test('is refused beside others and comes alone leaves half of the lines, '
        'until twenty have come', () async {
      final stream = serve(
        60,
        (k) => [if (k == 6) SendStatus(403, when: Asked.first())],
      );
      final run = await bench.prepareStream(recipe(), connections: 8);
      expectDone(await run.run(), stream);
      expect(asked('p6.ts'), 2);
      expect(besideMost(12, 25), inInclusiveRange(1, 3));
      expect(besideMost(32, 59), greaterThan(1));
      expect(run.wantsOne, isFalse);
    });

    test('is refused: half of what was tried is given, and twice as many are '
        'tried again behind more and more parts', () {
      final lines = LinesGiven();
      void come(int parts) {
        for (var k = 0; k < parts; k++) {
          lines.came();
        }
      }

      expect(lines.of(8), 8);
      for (final left in [4, 2, 1, 1]) {
        lines.fell(8);
        expect(lines.of(8), left);
      }
      expect(lines.isOne, isTrue);
      for (final enough in [20, 40, 80]) {
        come(enough - 1);
        expect(lines.of(8), 1);
        come(1);
        expect(lines.of(8), 2);
        lines.fell(8);
        expect(lines.of(8), 1);
      }
      // Where only three may be open, no more were tried.
      final few = LinesGiven()..fell(3);
      expect(few.of(3), 1);
    });

    test('is refused again and again beside others: two are tried ever more '
        'seldom', () async {
      final refused = <int>[];
      final stream = serve(
        100,
        (k) => [
          SendStatus(
            429,
            when: (_) {
              if (open > 0) refused.add(k);
              return open > 0;
            },
          ),
        ],
      );
      final run = await bench.prepareStream(recipe(), connections: 2);
      expectDone(await run.run(), stream);
      expect(run.wantsOne, isTrue);
      // Behind 20 parts, and then behind 40. The next time would be behind 80.
      expect(refused, hasLength(3));
      final [first, second, third] = refused;
      expect(second - first, inInclusiveRange(18, 24));
      expect(third - second, inInclusiveRange(38, 44));
    });

    test('is refused alone as well says nothing of the lines', () async {
      // The addresses in the list have died.
      final stream = serve(40, (k) => [if (k >= 6) const SendStatus(403)]);
      for (var k = 0; k < stream.count; k++) {
        bench.server.at('/s/new/p$k.ts', [slowly(stream, k)]);
      }
      final old = stream.list(), fresh = stream.list(before: 'new/');
      bench.server.at('/s/picture.m3u8', [
        SendText(old, when: Asked.first()),
        SendText(fresh),
      ]);
      final run = await bench.prepareStream(recipe(), connections: 4);
      expectDone(await run.run(), stream);
      expect(run.wantsOne, isFalse);
      expect(besideMost(10, 24), greaterThan(1));
    });
  });

  group('the same clip in the place of each part', () {
    /// What a site sends in place of a part whose link has died: of the parts
    /// from [from] on, or up to [to].
    void expire(
      SmallStream stream,
      int from, {
      int? to,
      bool isSound = false,
      bool? isMp4,
      String at = '/s',
    }) {
      final clip = SmallStream(film: 7, isMp4: isMp4 ?? stream.isMp4);
      final apart = SmallStream(
        film: 7,
        isMp4: isMp4 ?? stream.isMp4,
        hasSoundApart: true,
      );
      bench.server.at('$at/expired', [
        sendBytes(
          isSound
              ? apart.sound(0)
              : (stream.hasSoundApart ? apart : clip).picture(0),
        ),
      ]);
      final name = isSound ? 'a' : 'p';
      for (var k = from; k <= (to ?? stream.count - 1); k++) {
        bench.server.at('$at/$name$k.${stream.ending}', [
          SendElsewhere('$at/expired'),
        ]);
      }
    }

    void expectDead(FilmEnd end, {required int parts}) {
      expect(_reasonOf(end), StopReason.refused);
      expect(bench.journal.stream?.parts ?? 0, parts);
      // The list is read anew, as for any part that is refused, and not more.
      expect(asked('main.m3u8'), lessThanOrEqualTo(3));
    }

    final streams = {
      'a transport stream': () => SmallStream(count: 9),
      'one with its sound apart': () =>
          SmallStream(count: 9, hasSoundApart: true),
      'an mp4': () => SmallStream(count: 9, isMp4: true),
      'an mp4 with its sound apart': () =>
          SmallStream(count: 9, isMp4: true, hasSoundApart: true),
    };
    for (final MapEntry(key: name, value: make) in streams.entries) {
      for (final from in [0, 1, 4, 7]) {
        test('$name, from part $from on: the link is dead, and another one '
            'goes on before the first clip', () async {
          final stream = make()..serve(bench.server);
          expire(stream, from);
          expectDead(await run(connections: from == 4 ? 3 : 1), parts: from);
          stream.serve(bench.server, at: '/other');
          expectDone(await run(order: recipe(at: '/other')), stream);
          if (from > 1) {
            expect(
              bench.server.requestsAt('/other/p0.${stream.ending}'),
              isEmpty,
            );
          }
        });
      }

      test('$name, and the power goes behind every step', () async {
        final stream = make()..serve(bench.server);
        expire(stream, 7);
        final first = 'p0.${stream.ending}';
        for (final survives in [Survivors.nothing, Survivors.everything]) {
          for (var steps = 1; ; steps++) {
            final disk = bench.disk = LossyDisk(folders: ['/app', films])
              ..powerFailsAfter = steps;
            FilmEnd? end;
            try {
              end = await run();
            } on PowerFailure {
              // Behind that step.
            }
            disk
              ..powerFailsAfter = null
              ..powerCut(survives);
            final parts =
                bench.files.contentOf(journalPath(FilmBench.id)) == null
                ? 0
                : bench.journal.stream?.parts ?? 0;
            final before = asked(first);
            final again = await run();
            expect(_reasonOf(again), StopReason.refused, reason: '$steps');
            expect(bench.journal.stream!.parts, 7, reason: '$steps');
            if (parts > 1) {
              // What the journal has counted is there.
              expect(asked(first), before, reason: '$steps');
            }
            if (end != null) break;
          }
          // Also when nothing has gone wrong.
          stream.serve(bench.server, at: '/other');
          final before = bench.server.requestsAt('/other/$first').length;
          expectDone(await run(order: recipe(at: '/other')), stream);
          expect(bench.server.requestsAt('/other/$first'), hasLength(before));
        }
      });

      test('$name, and a stop comes between the first two', () async {
        final stream = make()..serve(bench.server);
        expire(stream, 4);
        bench.server.at('/s/p5.${stream.ending}', [
          SendStatus(500, when: _once()),
          const SendElsewhere('/s/expired'),
        ]);
        expect(await run(), isA<FilmCut>());
        // Nobody can tell yet.
        expect(bench.journal.stream!.parts, 5);
        expectDead(await run(), parts: 4);
        stream.serve(bench.server, at: '/other');
        expectDone(await run(order: recipe(at: '/other')), stream);
        expect(bench.server.requestsAt('/other/p0.${stream.ending}'), isEmpty);
      });
    }

    for (final isMp4 in [false, true]) {
      final kind = isMp4 ? 'an mp4' : 'a transport stream';
      for (final from in [0, 1, 4, 7]) {
        test('of the sound of $kind, from part $from on', () async {
          final stream = SmallStream(
            count: 9,
            isMp4: isMp4,
            hasSoundApart: true,
          )..serve(bench.server);
          expire(stream, from, isSound: true);
          expectDead(await run(connections: from == 4 ? 3 : 1), parts: from);
          stream.serve(bench.server, at: '/other');
          expectDone(await run(order: recipe(at: '/other')), stream);
        });
      }

      /// The sound of [stream] from its part [k] on, as long as three parts of
      /// the picture.
      Uint8List longSound(SmallStream stream, int k) => Uint8List.fromList([
        for (var i = k; i < k + 3; i++) ...stream.sound(i),
      ]);

      /// The list of such parts, at the addresses below [before].
      SendText longSounds(
        SmallStream stream, {
        String before = '',
        When? when,
      }) => SendText(
        [
          '#EXTM3U',
          if (isMp4) '#EXT-X-MAP:URI="${before}ahead.mp4"',
          for (var k = 0; k < stream.count; k += 3) ...[
            '#EXTINF:1.2,',
            '${before}l$k',
          ],
          '#EXT-X-ENDLIST',
        ].join('\n'),
        when: when,
      );

      void serveLong(SmallStream stream, String at) {
        stream.serve(bench.server, at: at);
        bench.server.at('$at/sound.m3u8', [longSounds(stream)]);
        for (var k = 0; k < stream.count; k += 3) {
          bench.server.at('$at/l$k', [sendBytes(longSound(stream, k))]);
        }
      }

      test('of the sound of $kind, whose parts are longer than those of the '
          'picture, and a stop comes behind each', () async {
        final stream = SmallStream(
          count: 12,
          isMp4: isMp4,
          hasSoundApart: true,
        );
        final (:ending, :count) = (ending: stream.ending, count: stream.count);
        void serve(String at) => serveLong(stream, at);

        serve('/s');
        expect(await run(), isA<FilmDone>());
        final right = bench.files.contentOf('$_name.$ending')!;

        for (var stop = 3; stop < 6; stop++) {
          bench.disk = null;
          serve('/s');
          // The second part of the sound is a clip, and so are those behind it.
          final clip = SmallStream(film: 7, isMp4: isMp4, hasSoundApart: true);
          bench.server.at('/s/expired', [sendBytes(longSound(clip, 3))]);
          for (var k = 3; k < count; k += 3) {
            bench.server.at('/s/l$k', [const SendElsewhere('/s/expired')]);
          }
          bench.server.at('/s/p$stop.$ending', [
            SendStatus(500, when: _once()),
            sendBytes(stream.sent(stop)),
          ]);
          expect(await run(), isA<FilmCut>());
          expect(bench.journal.stream!.parts, stop);
          expect(_reasonOf(await run()), StopReason.refused);
          expect(bench.journal.stream!.parts, 3, reason: 'a stop at $stop');
          serve('/other');
          final end = await run(order: recipe(at: '/other'));
          expect(end, isA<FilmDone>());
          final file = bench.files.contentOf('$_name.$ending')!;
          expect(file.length, right.length);
          expect(_firstDifference(file, right), isNull);
        }
      });

      for (final isFirst in [false, true]) {
        test('once in the sound of $kind, ${isFirst ? 'before' : 'behind'} a '
            'stop: nothing of it stays', () async {
          final stream = SmallStream(
            count: 12,
            isMp4: isMp4,
            hasSoundApart: true,
          );
          final ending = stream.ending;
          serveLong(stream, '/s');
          expect(await run(), isA<FilmDone>());
          final right = bench.files.contentOf('$_name.$ending')!;

          bench.disk = null;
          final clip = SmallStream(film: 7, isMp4: isMp4, hasSoundApart: true);
          final rightSound = longSound(stream, 3),
              clipSound = longSound(clip, 3);
          serveLong(stream, '/s');
          serveLong(stream, '/s/new');
          bench.server
            // The same part of the sound is needed before the stop and behind it.
            ..at('/s/l3', [
              sendBytes(isFirst ? clipSound : rightSound, when: _once()),
              sendBytes(isFirst ? rightSound : clipSound),
            ])
            ..at('/s/p4.$ending', [
              SendStatus(500, when: _once()),
              sendBytes(stream.sent(4)),
            ])
            // Then the addresses are dead, and the list has others.
            ..at('/s/l6', [const SendStatus(403)])
            ..at('/s/picture.m3u8', [
              SendText(stream.list(), when: _once()),
              SendText(stream.list(before: 'new/')),
            ])
            ..at('/s/sound.m3u8', [
              longSounds(stream, when: _once()),
              longSounds(stream, before: 'new/'),
            ]);
          expect(await run(), isA<FilmCut>());
          expect(bench.journal.stream!.parts, 4);
          expect(await run(), isA<FilmDone>());
          final file = bench.files.contentOf('$_name.$ending')!;
          expect(file.length, right.length);
          expect(_firstDifference(file, right), isNull);
          expect(bench.journal.restarts, 0);
        });
      }
    }

    for (final isMp4 in [false, true]) {
      test('once in the sound of ${isMp4 ? 'an mp4' : 'a transport stream'}, '
          'fetched a moment before a stop and not written yet: the film goes '
          'on', () async {
        final stream = SmallStream(
          count: 20,
          isMp4: isMp4,
          hasSoundApart: true,
        );
        final ending = stream.ending;

        /// As AAC is cut: each second part of the sound begins a moment before
        /// the picture's does.
        String sounds({String before = ''}) {
          var isShort = false;
          return stream
              .list(isSound: true, before: before)
              .replaceAllMapped(
                '#EXTINF:0.4,',
                (_) => '#EXTINF:${(isShort = !isShort) ? 0.39 : 0.41},',
              );
        }

        final clip = SmallStream(film: 7, isMp4: isMp4, hasSoundApart: true);
        stream
          ..serve(bench.server)
          ..serve(bench.server, at: '/s/new');
        bench.server
          ..at('/s/picture.m3u8', [
            SendText(stream.list(), when: _once()),
            SendText(stream.list(before: 'new/')),
          ])
          ..at('/s/sound.m3u8', [
            SendText(sounds(), when: _once()),
            SendText(sounds(before: 'new/')),
          ])
          ..at('/s/a7.$ending', [
            sendBytes(clip.sound(7), when: _once()),
            sendBytes(stream.sound(7)),
          ])
          ..at('/s/p7.$ending', [
            SendStatus(500, when: _once()),
            sendBytes(stream.sent(7)),
          ]);
        for (var k = 8; k < stream.count; k++) {
          bench.server.at('/s/p$k.$ending', [const SendStatus(403)]);
        }
        expect(await run(), isA<FilmCut>());
        expect(bench.server.requestsAt('/s/a7.$ending'), hasLength(1));
        expect(bench.journal.stream!.parts, 7);
        expectDone(await run(), stream);
        expect(bench.server.requestsAt('/s/a7.$ending'), hasLength(2));
        expect(bench.journal.restarts, 0);
      });
    }

    for (final isMp4 in [false, true]) {
      final kind = isMp4 ? 'an mp4' : 'a transport stream';
      final ending = isMp4 ? 'mp4' : 'ts';

      /// The lists lead to other addresses when they are read again.
      void renew(SmallStream stream) {
        stream.serve(bench.server, at: '/s/new');
        for (final isSound in [false, true]) {
          bench.server.at('/s/${isSound ? 'sound' : 'picture'}.m3u8', [
            SendText(stream.list(isSound: isSound), when: Asked.first()),
            SendText(stream.list(isSound: isSound, before: 'new/')),
          ]);
        }
      }

      for (final isSound in [false, true]) {
        final what = isSound ? 'the sound' : 'the picture';
        for (final isApart in [if (!isSound) false, true]) {
          final name =
              'once, and then a refusal, in $what of $kind'
              '${isApart && !isSound ? ' with its sound apart' : ''}';
          SmallStream make() {
            final stream = SmallStream(
              count: 12,
              isMp4: isMp4,
              hasSoundApart: isApart,
            )..serve(bench.server);
            expire(stream, 7, to: 7, isSound: isSound);
            bench.server.at('/s/${isSound ? 'a' : 'p'}8.$ending', [
              const SendStatus(403),
            ]);
            return stream;
          }

          test('$name: a list with new addresses goes on before it', () async {
            final stream = make();
            renew(stream);
            expectDone(await run(), stream);
            expect(bench.journal.restarts, 0);
            expect(bench.server.requestsAt('/s/new/p0.$ending'), isEmpty);
          });

          test('$name: a new link goes on before it', () async {
            final stream = make();
            expect(_reasonOf(await run()), StopReason.refused);
            expect(bench.journal.stream!.parts, greaterThanOrEqualTo(7));
            stream.serve(bench.server, at: '/other');
            expectDone(await run(order: recipe(at: '/other')), stream);
            expect(bench.journal.restarts, 0);
            expect(bench.server.requestsAt('/other/p0.$ending'), isEmpty);
          });
        }
      }

      for (final (name, from, breaksAt) in [
        (
          'in the place of all, and the second one stands behind a break',
          0,
          {1},
        ),
        ('in the place of all but the first', 1, <int>{}),
        ('in the place of all but a first one before a break', 1, {1}),
        ('in the place of all from the last one on that is there', 6, <int>{}),
      ]) {
        test('$name: what is there of $kind stays', () async {
          final stream = SmallStream(
            count: 12,
            isMp4: isMp4,
            breaksAt: breaksAt,
          )..serve(bench.server);
          _breakDownBehind(bench.server, stream, 7);
          await run();
          final there = bench.journal.have;
          expect(bench.journal.stream!.parts, 7);
          // The same link, and another one that is as dead.
          stream.serve(bench.server);
          expire(stream, from);
          stream.serve(bench.server, at: '/dead');
          expire(stream, from, at: '/dead');
          for (final at in ['/s', '/dead', '/s']) {
            final end = await run(order: recipe(at: at));
            expect(_reasonOf(end), StopReason.refused, reason: at);
            expect(bench.journal.stream!.parts, 7, reason: at);
            expect(bench.journal.have, there, reason: at);
          }
          expect(bench.journal.restarts, 0);
          stream.serve(bench.server, at: '/other');
          expectDone(await run(order: recipe(at: '/other')), stream);
          expect(bench.server.requestsAt('/other/p0.$ending'), isEmpty);
        });
      }

      test(
        'in the sound of a new link: what is there of $kind stays',
        () async {
          final stream = SmallStream(
            count: 12,
            isMp4: isMp4,
            hasSoundApart: true,
          )..serve(bench.server);
          _breakDownBehind(bench.server, stream, 7);
          await run();
          for (final from in [0, 6]) {
            stream.serve(bench.server, at: '/dead');
            expire(stream, from, isSound: true, at: '/dead');
            final end = await run(order: recipe(at: '/dead'));
            expect(_reasonOf(end), StopReason.refused);
            expect(bench.journal.stream!.parts, 7);
          }
          stream.serve(bench.server, at: '/other');
          expectDone(await run(order: recipe(at: '/other')), stream);
          expect(bench.server.requestsAt('/other/p0.$ending'), isEmpty);
        },
      );

      for (final isBeside in [true, false]) {
        test('as the last part, and the new link dies while it is compared, '
            '${isBeside ? 'with a clip in the place of all' : 'part by part'}: '
            'what is there of $kind stays', () async {
          final stream = SmallStream(
            count: 12,
            isMp4: isMp4,
            hasSoundApart: true,
          )..serve(bench.server);
          final clip = SmallStream(film: 7, isMp4: isMp4, hasSoundApart: true);
          bench.server
            ..at('/s/p7.$ending', [sendBytes(clip.picture(7))])
            ..at('/s/p8.$ending', [const SendStatus(500)]);
          expect(await run(), isA<FilmCut>());
          final there = bench.journal.have;
          expect(bench.journal.stream!.parts, 8);

          // It is alive as long as the last part is looked at.
          stream
            ..serve(bench.server, at: '/dying')
            ..serve(bench.server, at: '/dying/new');
          bench.server
            ..at('/dying/p7.$ending', [
              sendBytes(stream.sent(7), when: isBeside ? Asked.first(2) : null),
              sendBytes(clip.picture(0)),
            ])
            ..at('/dying/p6.$ending', [sendBytes(clip.picture(0))])
            ..at('/dying/p0.$ending', [const SendStatus(403)]);
          for (final isSound in [false, true]) {
            final name = isSound ? 'sound' : 'picture';
            bench.server.at('/dying/$name.m3u8', [
              SendText(stream.list(isSound: isSound), when: Asked.first()),
              SendText(stream.list(isSound: isSound, before: 'new/')),
            ]);
          }
          expect(
            _reasonOf(await run(order: recipe(at: '/dying'))),
            StopReason.refused,
          );
          expect(bench.journal.have, there);
          expect(bench.journal.stream!.parts, 8);
          expect(bench.journal.restarts, 0);

          stream.serve(bench.server, at: '/other');
          expectDone(await run(order: recipe(at: '/other')), stream);
          expect(bench.server.requestsAt('/other/p0.$ending'), isEmpty);
        });
      }

      for (final from in [0, 4]) {
        for (final (name, lock) in [
          ('of another kind', null),
          ('without the lock that the parts have', aesLock(_key)),
        ]) {
          test(
            '$name, in $kind from part $from on: the link is dead',
            () async {
              final stream = SmallStream(count: 9, isMp4: isMp4, lock: lock)
                ..serve(bench.server);
              expire(stream, from, isMp4: lock == null ? !isMp4 : isMp4);
              expectDead(await run(connections: 2), parts: from);
              // And another link that is as dead, from its beginning on.
              stream.serve(bench.server, at: '/dead');
              expire(
                stream,
                0,
                isMp4: lock == null ? !isMp4 : isMp4,
                at: '/dead',
              );
              final end = await run(order: recipe(at: '/dead'));
              expect(_reasonOf(end), StopReason.refused);
              expect(bench.journal.stream?.parts ?? 0, from);
              stream.serve(bench.server, at: '/other');
              expectDone(await run(order: recipe(at: '/other')), stream);
              expect(
                bench.server.requestsAt('/other/p0.$ending'),
                hasLength(from == 0 ? 1 : 0),
              );
            },
          );
        }
      }
    }

    test('is not joined to a film in whose place it comes', () async {
      final stream = SmallStream(count: 9)..serve(bench.server);
      _breakDownBehind(bench.server, stream, 5);
      await run();
      final there = bench.journal.have;
      // Another link: its list is that of a film, and each part a clip.
      for (final count in [9, 11]) {
        final other = SmallStream(count: count)
          ..serve(bench.server, at: '/dead');
        bench.server.at('/dead/expired', [
          sendBytes(SmallStream(film: 7).picture(0)),
        ]);
        for (var k = 0; k < other.count; k++) {
          bench.server.at('/dead/p$k.ts', [
            const SendElsewhere('/dead/expired'),
          ]);
        }
        final end = await run(
          order: recipe(at: '/dead'),
          connections: count == 9 ? 1 : 3,
        );
        expect(_reasonOf(end), StopReason.refused, reason: '$count');
        expect(bench.journal.have, there);
        expect(bench.journal.stream!.parts, 5);
      }
      stream.serve(bench.server);
      expectDone(await run(), stream);
      expect(bench.journal.restarts, 0);
    });

    test('is found out when the site gives good parts to a new list', () async {
      // The addresses of the first list lead to the clip after a while.
      final stream = SmallStream(count: 9)..serve(bench.server);
      expire(stream, 4);
      for (var k = 0; k < stream.count; k++) {
        bench.server.at('/s/new/p$k.ts', [sendBytes(stream.sent(k))]);
      }
      bench.server.at('/s/picture.m3u8', [
        SendText(stream.list(), when: Asked.first()),
        SendText(stream.list(before: 'new/')),
      ]);
      expectDone(await run(), stream);
      expect(asked('main.m3u8'), 2);
    });

    test('is none where the list names one part twice, or has a break before '
        'it', () async {
      final slate = SmallStream(film: 7).picture(0);
      SmallStream().serve(bench.server);
      bench.server
        ..at('/s/slate.ts', [sendBytes(slate)])
        ..at('/s/again.ts', [sendBytes(slate)]);
      for (final list in [
        ['p0.ts', 'slate.ts', 'slate.ts'],
        ['p0.ts', '#', 'slate.ts', '#', 'again.ts', '#', 'p1.ts'],
      ]) {
        bench
          ..disk = null
          ..server.at('/s/picture.m3u8', [
            SendText(
              [
                '#EXTM3U',
                for (final it in list)
                  if (it == '#')
                    '#EXT-X-DISCONTINUITY'
                  else ...[
                    '#EXTINF:0.4,',
                    it,
                  ],
                '#EXT-X-ENDLIST',
              ].join('\n'),
            ),
          ]);
        expect(await run(), isA<FilmDone>(), reason: '$list');
      }
    });

    test('is none of parts without a picture or a sound in them, or of silence '
        'that says no time', () async {
      final stream = SmallStream(count: 6, hasSoundApart: true)
        ..serve(bench.server);
      final nothing = smallTs([const SmallTrack(0x100, [])]);
      bench.server
        ..at('/s/p2.ts', [sendBytes(nothing)])
        ..at('/s/p3.ts', [sendBytes(nothing)]);
      // Frames of AAC, all the same, as an encoder makes them of silence.
      final silence = Uint8List.fromList([
        for (var k = 0; k < 19; k++) ...[
          ...[0xFF, 0xF1, 0x4C, 0x80, 0x02, 0x1F, 0xFC],
          ...List.filled(9, 0x21),
        ],
      ]);
      for (var k = 0; k < stream.count; k++) {
        bench.server.at('/s/a$k.ts', [sendBytes(silence)]);
      }
      expect(await run(), isA<FilmDone>());
    });
  });

  test('the lists are read one after the other', () async {
    final stream = SmallStream(hasSoundApart: true)..serve(bench.server);
    for (final name in ['picture', 'sound']) {
      bench.server.at('/s/$name.m3u8', [
        const SendStatus(403, when: Asked.withAnotherFilm),
        sendBytes(
          utf8.encode(stream.list(isSound: name == 'sound')),
          valve: () => Future.delayed(const Duration(milliseconds: 30)),
        ),
      ]);
    }
    expectDone(await run(), stream);
  });

  test('beside a part that failed no other one is begun', () async {
    final stream = SmallStream()..serve(bench.server);
    bench.server
      ..at('/s/p0.ts', [
        sendBytes(
          stream.sent(0),
          valve: () => Future.delayed(const Duration(milliseconds: 60)),
        ),
      ])
      ..at('/s/p1.ts', [const SendStatus(429)]);
    expect(await run(connections: 2), isA<FilmCut>());
    expect(asked('p2.ts'), 0);
  });

  test('beside another film of the site dead addresses are looked up in the '
      'list too', () async {
    final stream = SmallStream()..serve(bench.server);
    stream.serve(bench.server, at: '/new');
    bench.server.at('/s/picture.m3u8', [
      SendText(stream.list(), when: Asked.first()),
      SendText(stream.list(before: '/new/')),
    ]);
    for (var k = 3; k < stream.count; k++) {
      bench.server.at('/s/p$k.ts', [const SendStatus(403)]);
    }
    expectDone(await run(isInCompany: () => true), stream);
  });

  test('a part that never ends is too large, whatever it says', () async {
    bench.limits = const EngineLimits(
      partBytesMost: 20000,
      cutPause: Duration(milliseconds: 5),
    );
    SmallStream().serve(bench.server);
    bench.server.at('/s/p1.ts', [
      SendFilm(SeedFilm(1, 1 << 40), saysSize: false),
    ]);
    expect(_reasonOf(await run()), StopReason.playlist);
  });

  group('another list', () {
    test('of the same film goes on with the old file', () async {
      final stream = SmallStream()..serve(bench.server);
      _breakDownBehind(bench.server, stream, 4);
      await run();
      stream.serve(bench.server, at: '/other');
      expectDone(await run(order: recipe(at: '/other')), stream);
      expect(bench.server.requestsAt('/other/p0.ts'), isEmpty);
    });

    test('of another film begins anew, but not before that has come', () async {
      final stream = SmallStream()..serve(bench.server);
      _breakDownBehind(bench.server, stream, 4);
      await run();
      final there = bench.journal.have;
      final other = SmallStream(film: 1)..serve(bench.server, at: '/other');
      bench.server.at('/other/p0.ts', [const SendStatus(503)]);
      expect(await run(order: recipe(at: '/other')), isA<FilmCut>());
      expect(bench.journal.have, there);
      expect(bench.journal.stream!.parts, 4);

      // So the old link could still go on with it.
      stream.serve(bench.server);
      bench.server.at('/s/p4.ts', [const SendStatus(503)]);
      expect(await run(), isA<FilmCut>());
      expect(bench.journal.stream!.parts, 4);

      other.serve(bench.server, at: '/other');
      expectDone(await run(order: recipe(at: '/other')), other);
      expect(bench.journal.restarts, 1);
    });

    test('of a film that is cut otherwise begins anew', () async {
      final stream = SmallStream()..serve(bench.server);
      _breakDownBehind(bench.server, stream, 4);
      await run();
      final other = SmallStream(count: 9)..serve(bench.server, at: '/other');
      final order = recipe(at: '/other', justChosen: true);
      expectDone(await run(order: order), other);
      expect(bench.journal.restarts, 0);
      // Nobody had to look whether the last part is the same, only whether it is
      // a clip.
      expect(bench.server.requestsAt('/other/p3.ts'), hasLength(2));
    });

    group('of a mere clip', () {
      late SmallStream film, clip;

      setUp(() async {
        film = SmallStream(count: 12)..serve(bench.server);
        clip = SmallStream(count: 5, film: 7)..serve(bench.server, at: '/clip');
        _breakDownBehind(bench.server, film, 9);
        await run();
        expect(bench.journal.stream!.parts, 9);
      });

      test('is as good as a refusal, and what is there stays', () async {
        final there = bench.journal.have;
        void expectStays(FilmEnd end) {
          expect(_reasonOf(end), StopReason.refused);
          expect(bench.journal.have, there);
          expect(bench.journal.stream!.parts, 9);
        }

        // At the same link, whose parts are dead.
        for (var k = 9; k < film.count; k++) {
          bench.server.at('/s/p$k.ts', [const SendStatus(403)]);
        }
        bench.server.at('/s/picture.m3u8', [
          SendText(clip.list(before: '/clip/')),
        ]);
        expectStays(await run());
        // And at another one that nobody has chosen.
        expectStays(await run(order: recipe(at: '/clip')));
        final end = await run(
          order: recipe(at: '/clip'),
          isInCompany: () => true,
        );
        expect(end, isA<FilmRefusedInCompany>());
        expect(bench.journal.have, there);

        film.serve(bench.server);
        expectDone(await run(), film);
      });

      test('is taken when somebody has just chosen it', () async {
        final order = recipe(at: '/clip', justChosen: true);
        expectDone(await run(order: order), clip);
      });
    });

    test('with the sound in another language begins anew', () async {
      final stream = SmallStream(hasSoundApart: true)..serve(bench.server);
      _breakDownBehind(bench.server, stream, 4);
      await run();
      stream.serve(bench.server, at: '/other');
      bench.server.at('/other/main.m3u8', [
        SendText(stream.main.replaceFirst('"en"', '"hi"')),
      ]);
      expect(await run(order: recipe(at: '/other')), isA<FilmDone>());
      expect(bench.server.requestsAt('/other/a0.ts'), hasLength(1));
      expect(bench.journal.restarts, 1);
    });

    group('of the same film, with its sound in another format', () {
      /// The film at [at], whose sound is AC-3 from its part [from] on.
      void serveOther(
        SmallStream stream, {
        required int from,
        String at = '/s',
      }) {
        stream.serve(bench.server, at: at);
        for (var k = from; k < stream.count; k++) {
          final [track] = readTs(stream.sound(k)).tracks.values.toList();
          bench.server.at('$at/a$k.ts', [
            sendBytes(smallTs([SmallTrack(0x200, track, type: 0x81)])),
          ]);
        }
      }

      test('begins anew, once', () async {
        final stream = SmallStream(count: 8, hasSoundApart: true)
          ..serve(bench.server);
        _breakDownBehind(bench.server, stream, 4);
        await run();
        serveOther(stream, from: 0, at: '/other');
        expect(await run(order: recipe(at: '/other')), isA<FilmDone>());
        expect(bench.journal.restarts, 1);
        final it = readTs(bench.files.contentOf('$_name.ts')!);
        final sound = it.program.tracks.last;
        expect(sound.type, 0x81);
        expect([
          for (final frame in it.tracks[0x100]!) frame.number,
        ], List.generate(80, (k) => k));
        expect(it.tracks[sound.pid], hasLength(80));
      });

      test('and mixes two of them itself: then it can not be saved', () async {
        final stream = SmallStream(count: 8, hasSoundApart: true)
          ..serve(bench.server);
        _breakDownBehind(bench.server, stream, 4);
        await run();
        serveOther(stream, from: 6, at: '/other');
        final end = await run(order: recipe(at: '/other'));
        expect(_reasonOf(end), StopReason.playlist);
        // Once from the old file, and once from its own beginning.
        expect(bench.server.requestsAt('/other/p0.ts'), hasLength(1));
        expect(bench.journal.restarts, 1);
      });

      test('and the power goes behind every step', () async {
        final stream = SmallStream(count: 5, hasSoundApart: true);
        serveOther(stream, from: 0, at: '/other');
        expect(await run(order: recipe(at: '/other')), isA<FilmDone>());
        final right = bench.files.contentOf('$_name.ts')!;
        for (var steps = 1; ; steps++) {
          final disk = bench.disk = LossyDisk(folders: ['/app', films]);
          _breakDownBehind(bench.server, stream..serve(bench.server), 3);
          await run();
          disk.powerFailsAfter = steps;
          FilmEnd? end;
          try {
            end = await run(order: recipe(at: '/other'));
          } on PowerFailure {
            // Behind that step.
          }
          disk
            ..powerFailsAfter = null
            ..powerCut(Survivors.everything);
          expect(await run(order: recipe(at: '/other')), isA<FilmDone>());
          final file = bench.files.contentOf('$_name.ts')!;
          expect(_firstDifference(file, right), isNull, reason: '$steps');
          if (end is FilmDone) break;
        }
      });
    });

    test('with its breaks elsewhere begins anew', () async {
      final stream = SmallStream(hasSoundApart: true, breaksAt: {2})
        ..serve(bench.server);
      _breakDownBehind(bench.server, stream, 4);
      await run();
      // The same parts, and their clocks go on by themselves.
      final other = SmallStream(hasSoundApart: true)
        ..serve(bench.server, at: '/other');
      expectDone(await run(order: recipe(at: '/other')), other);
      expect(bench.server.requestsAt('/other/a0.ts'), hasLength(1));
    });

    test('too often: it stops, and what is there stays', () async {
      final stream = SmallStream()..serve(bench.server);
      // Not further than the others: the last part that is there is compared.
      _breakDownBehind(bench.server, stream, 2);
      await run();
      for (var film = 1; film < 5; film++) {
        final other = SmallStream(film: film)
          ..serve(bench.server, at: '/$film');
        _breakDownBehind(bench.server, other, 2, at: '/$film');
        // It is no clip: the next part is another one.
        bench.server.at('/$film/p2.ts', [
          sendBytes(other.sent(2), when: Asked.first(2)),
          const SendStatus(500),
        ]);
        final end = await run(order: recipe(at: '/$film'));
        if (film < _limits.startsOverMost) {
          expect(end, isA<FilmCut>(), reason: '$film');
        } else {
          expect(_reasonOf(end), StopReason.other, reason: '$film');
          expect(bench.journal.stream!.parts, 2);
        }
      }
    });
  });

  group('sound that a list names', () {
    String main(String media, String picture) =>
        '#EXTM3U\n'
        '#EXT-X-MEDIA:TYPE=AUDIO,${media}NAME="One",LANGUAGE="en",'
        'DEFAULT=YES,URI="sound.m3u8"\n'
        '#EXT-X-STREAM-INF:BANDWIDTH=400000,RESOLUTION=1280x720$picture\n'
        'picture.m3u8';

    for (final (name, media, picture) in [
      ('but not at the picture', 'GROUP-ID="a",', ''),
      ('by another name at the picture', 'GROUP-ID="A",', ',AUDIO="a"'),
      ('without its group', '', ',AUDIO="a"'),
    ]) {
      for (final isMp4 in [false, true]) {
        test('$name is in the file${isMp4 ? ', an mp4' : ''}', () async {
          final stream = SmallStream(isMp4: isMp4, hasSoundApart: true)
            ..serve(bench.server);
          bench.server.at('/s/main.m3u8', [SendText(main(media, picture))]);
          expectDone(await run(), stream);
        });
      }
    }

    test(
      'stands beside that of the parts, as when the picture names it',
      () async {
        // Its parts have sound of their own, whatever the list says.
        SmallStream().serve(bench.server);
        final files = <Uint8List>[];
        for (final picture in [',AUDIO="a"', '']) {
          bench
            ..disk = null
            ..server.at('/s/main.m3u8', [
              SendText(main('GROUP-ID="a",', picture)),
            ]);
          expect(await run(), isA<FilmDone>());
          files.add(bench.files.contentOf('$_name.ts')!);
        }
        expect(_firstDifference(files[0], files[1]), isNull);
        final tracks = readTs(files[1]).tracks;
        expect([for (final it in tracks.values) it.length], [60, 60, 60]);
      },
    );
  });

  for (final isMp4 in [false, true]) {
    test('a silent beginning and then a film with sound can not be one '
        '${isMp4 ? 'mp4' : 'transport stream'}', () async {
      final silent = SmallStream(isMp4: isMp4, hasSoundApart: true);
      final film = SmallStream(isMp4: isMp4, film: 1)..serve(bench.server);
      final ending = film.ending;
      bench.server.at('/s/silent.mp4', [sendBytes(silent.head)]);
      for (var k = 0; k < 2; k++) {
        bench.server.at('/s/s$k.$ending', [sendBytes(silent.picture(k))]);
      }
      bench.server.at('/s/main.m3u8', [
        SendText(
          [
            '#EXTM3U',
            if (isMp4) '#EXT-X-MAP:URI="silent.mp4"',
            for (var k = 0; k < 2; k++) ...['#EXTINF:0.4,', 's$k.$ending'],
            '#EXT-X-DISCONTINUITY',
            if (isMp4) '#EXT-X-MAP:URI="phead.mp4"',
            for (var k = 0; k < film.count; k++) ...[
              '#EXTINF:0.4,',
              'p$k.$ending',
            ],
            '#EXT-X-ENDLIST',
          ].join('\n'),
        ),
      ]);
      expect(_reasonOf(await run()), StopReason.playlist);
    });
  }

  test('a film where a list was is as good as a refusal', () async {
    bench.server.at('/s/main.m3u8', [SendFilm(SeedFilm(1, 5000))]);
    expect(_reasonOf(await run()), StopReason.refused);
  });

  for (final isMp4 in [false, true]) {
    test('${isMp4 ? 'an mp4' : 'a transport stream'} that would go on in '
        'silence is no film', () async {
      // 36 seconds, and from the fifth part on the sound counts from elsewhere.
      SmallStream at(int clock) => SmallStream(
        count: 90,
        isMp4: isMp4,
        hasSoundApart: true,
        clock: clock,
      );
      final stream = at(0)..serve(bench.server);
      for (var k = 5; k < stream.count; k++) {
        bench.server.at('/s/a$k.${stream.ending}', [
          sendBytes(at(100).sound(k)),
        ]);
      }
      expect(_reasonOf(await run()), StopReason.playlist);
    });
  }

  test('a list with one part that is a whole film leads to that', () async {
    bench.server
      ..at('/s/main.m3u8', [
        const SendText('#EXTM3U\n#EXTINF:3600,\nfilm.mp4\n#EXT-X-ENDLIST'),
      ])
      ..at('/s/film.mp4', [SendFilm(SeedFilm(1, 5000))]);
    final end = await run();
    expect(end, isA<FilmIsWhole>());
    expect(
      (end as FilmIsWhole).link.address,
      '${bench.server.address('/s/film.mp4')}',
    );
  });

  test('a live stream and a protected one say so before a part is '
      'fetched', () async {
    final stream = SmallStream()..serve(bench.server);
    for (final list in [
      stream.list().replaceFirst('\n#EXT-X-ENDLIST', ''),
      stream.list().replaceFirst(
        '#EXTINF',
        '#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://a"\n#EXTINF',
      ),
    ]) {
      bench.server.at('/s/picture.m3u8', [SendText(list)]);
      expect(_reasonOf(await run()), StopReason.playlist);
    }
    expect(asked('p0.ts'), 0);
  });

  test('a list that says it is busy is asked again later', () async {
    SmallStream().serve(bench.server);
    bench.server.at('/s/picture.m3u8', [
      const SendStatus(429, retryAfter: '7'),
    ]);
    final end = await run();
    expect((end as FilmCut).why.after, const Duration(seconds: 7));
  });

  test('a list that an extension has written comes from the disk', () async {
    final stream = SmallStream()..serve(bench.server);
    final order = _recipe('${bench.server.address('/s/p0.ts')}');
    final folder = EngineFolder(bench.files, engine);
    await folder.take();
    await folder.writeMadeUpList(
      order.id,
      stream.list(before: '${bench.server.address('/s/')}'),
      link: order.linkMark,
    );
    await folder.letGo();
    expectDone(await run(order: order), stream);
  });

  test('a part that somebody has deleted: it begins anew', () async {
    final stream = SmallStream()..serve(bench.server);
    bench.server.at('/s/p4.ts', [
      sendBytes(
        stream.sent(4),
        valve: () => bench.files.delete(bench.part),
        when: Asked.first(),
      ),
      sendBytes(stream.sent(4)),
    ]);
    expectDone(await run(), stream);
  });

  test('a film whose index is lost begins anew, also when the addresses of its '
      'list are dead', () async {
    final stream = SmallStream(count: 9, isMp4: true)..serve(bench.server);
    _breakDownBehind(bench.server, stream, 5);
    await run();
    expect(bench.journal.stream!.parts, 5);
    final disk = bench.files;
    final index = disk.paths.singleWhere((it) => it.endsWith('/places'));
    await disk.delete(index);
    stream.serve(bench.server, at: '/s/new');
    bench.server
      ..at('/s/picture.m3u8', [SendText(stream.list(before: 'new/'))])
      ..at('/s/p0.mp4', [const SendStatus(403)]);
    expectDone(await run(), stream);
  });

  test('a full disk stops it, and it goes on when there is room', () async {
    final stream = SmallStream(count: 20, isMp4: true)..serve(bench.server);
    bench.files.room = stream.joined.length ~/ 2;
    expect(_reasonOf(await run()), StopReason.noSpace);
    final parts = bench.journal.stream?.parts ?? 0;
    expect(parts, inInclusiveRange(1, 12));
    bench.files.room = 1 << 20;
    expectDone(await run(), stream);
    expect(asked('p0.mp4'), 1);
  });

  for (final isMp4 in [true, false]) {
    test('a disk that is full just when the journal is written: '
        '${isMp4 ? 'an mp4' : 'a transport stream'} says so too, and goes on '
        'where it stood', () async {
      final kind = isMp4 ? 'mp4' : 'ts';
      // From the first sync on that has something of the film.
      for (var syncs = 2; syncs <= 5; syncs++) {
        await bench.close();
        bench = await FilmBench.start(limits: _limits);
        final stream = SmallStream(count: 20, isMp4: isMp4)
          ..serve(bench.server);
        var left = syncs;
        bench.files.onStep = (step, path) async {
          if (step == DiskStep.sync && path == bench.part && --left == 0) {
            bench.files.room = 0;
          }
        };
        expect(_reasonOf(await run()), StopReason.noSpace);
        bench.files.onStep = null;
        expect(bench.journal.stoppedBy, StopReason.noSpace);
        final stand = bench.journal.stream!;
        expect(stand.isIn(bench.journal.have), isTrue);
        bench.files.room = 1 << 20;
        expectDone(await run(), stream);
        expect(asked('p0.$kind'), 1, reason: 'full at sync $syncs');
      }
    });
  }

  for (final MapEntry(key: name, value: make) in {
    'a transport stream': () => SmallStream(count: 4, hasSoundApart: true),
    'an mp4': () => SmallStream(count: 4, isMp4: true, hasSoundApart: true),
  }.entries) {
    test('$name, and the power goes behind every step', () async {
      final stream = make()..serve(bench.server);
      for (final survives in [
        Survivors.nothing,
        Survivors.everything,
        Survivors.names,
        Survivors.contents,
        Survivors.everyOther(),
        Survivors.everyOther(first: false),
        Survivors.byChance(7),
      ]) {
        for (var steps = 1; ; steps++) {
          final disk = bench.disk = LossyDisk(folders: ['/app', films])
            ..powerFailsAfter = steps;
          FilmEnd? end;
          try {
            end = await run(connections: 2);
          } on PowerFailure {
            // Behind that step.
          }
          disk
            ..powerFailsAfter = null
            ..powerCut(survives);
          expectDone(await run(connections: 2), stream);
          if (end is FilmDone) break;
        }
      }
    });
  }
}

/// The second request for an address.
bool _second(ServedRequest request) => request.number == 1;

/// Says yes once, whatever was asked for before.
When _once() {
  var isOver = false;
  return (_) => !isOver && (isOver = true);
}

StopReason _reasonOf(FilmEnd end) {
  expect(end, isA<FilmStopped>());
  return (end as FilmStopped).reason;
}

int? _firstDifference(Uint8List a, Uint8List b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return i;
  }
  return null;
}

/// Lets the first [parts] of [stream] through, and is busy for all behind them.
void _breakDownBehind(
  FilmServer server,
  SmallStream stream,
  int parts, {
  String at = '/s',
}) {
  if (stream.inOneFile) {
    final all = Uint8List.fromList([
      for (var k = 0; k < stream.count; k++) ...stream.sent(k),
    ]);
    final from = [for (var k = 0; k < parts; k++) stream.sent(k).length]
        .fold(0, (a, b) => a + b);
    server.at('$at/all.${stream.ending}', [
      SendStatus(500, when: (request) => (request.from ?? 0) >= from),
      sendBytes(all),
    ]);
    return;
  }
  for (var k = 0; k < stream.count; k++) {
    server.at('$at/p$k.${stream.ending}', [
      if (k >= parts) const SendStatus(500),
      sendBytes(stream.sent(k)),
    ]);
  }
}

/// The recipe of the bench's one download, for a stream.
Recipe _recipe(
  String address, {
  bool justChosen = false,
  bool isStream = true,
  Map<String, String> headers = const {},
  SiteRules? rules,
}) => Recipe(
  id: FilmBench.id,
  added: DateTime.utc(2026, 12, 23),
  address: address,
  site: '127.0.0.1',
  headers: headers,
  justChosen: justChosen,
  isStream: isStream,
  rules: rules,
  target: FilmBench.target,
  part: partPath((folder: films, installation: installation, id: FilmBench.id)),
);
