// Plan 5D, 5D-3 (R6, R7): the parts of an mp4 become one file.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sky_downloads/src/hls/byte_work.dart';
import 'package:sky_downloads/src/hls/joiner.dart';
import 'package:sky_downloads/src/hls/mp4_boxes.dart';
import 'package:sky_downloads/src/hls/mp4_joiner.dart';
import 'package:sky_downloads/src/testing/small_media.dart';
import 'package:test/test.dart';

/// Samples of 40 ms, [count] of them, the first one a key frame.
List<Moment> _moments(int from, int count, {int? clock, bool isKey = true}) => [
  for (var k = 0; k < count; k++)
    moment(from + k, (clock ?? from * 40) + k * 40, isKey: k == 0 && isKey),
];

const _film = SmallMp4Track(1, 'vide');
const _tone = SmallMp4Track(2, 'soun', format: 'mp4a');
final Uint8List _head = smallMp4Head(const [_film, _tone]);
final Uint8List _filmHead = smallMp4Head(const [_film]);
final Uint8List _toneHead = smallMp4Head(const [_tone]);

Uint8List _part(int from, {int count = 10, int? clock, bool isKey = true}) =>
    smallFragment({
      1: _moments(from, count, clock: clock, isKey: isKey),
      2: _moments(5000 + from, count, clock: clock ?? from * 40),
    });

Mp4Joiner _joiner({
  Uint8List? head,
  List<String?> languages = const [],
  int parts = 20,
}) => Mp4Joiner(
  head: head ?? (languages.isEmpty ? _head : _filmHead),
  soundHeads: [for (final _ in languages) _toneHead],
  languages: languages,
  parts: parts,
);

List<int> _numbers(List<Moment>? moments) => [
  for (final it in moments ?? const <Moment>[]) it.number,
];

List<int> _upTo(int count, [int from = 0]) => [
  for (var k = from; k < from + count; k++) k,
];

void _expectOneClock(List<Moment> moments) => expect(
  [for (final it in moments) it.time],
  [for (var k = 0; k < moments.length; k++) moments.first.time + k * 40],
);

void main() {
  test('parts become one film, with its length and an index in front', () {
    final file = WrittenFile(_joiner());
    for (var k = 0; k < 5; k++) {
      file.picture(_part(k * 10), head: _head);
    }
    final read = ReadMp4(file.finish());
    expect(
      [for (final box in read.boxes) box.type],
      [
        ...['ftyp', 'moov', 'sidx', 'free'],
        for (var k = 0; k < 5; k++) ...['moof', 'mdat'],
      ],
    );
    expect(_numbers(read.tracks[1]), _upTo(50));
    expect(_numbers(read.tracks[2]), _upTo(50, 5000));
    _expectOneClock(read.tracks[1]!);
    expect(read.length, 2000);
    final (:scale, :rows) = read.index!;
    expect(scale, 1000);
    final fragments = [
      for (final box in read.boxes)
        if (box.type == 'moof') box.start,
    ];
    expect([for (final row in rows) row.at], fragments);
    expect([for (final row in rows) row.time], [0, 400, 800, 1200, 1600]);
    expect(rows.every((row) => row.isKey), isTrue);
  });

  group('a large part, as of a film in 4K,', () {
    // Pictures of 1 MiB. The sound's clock and moments are its own.
    const tone = SmallMp4Track(2, 'soun', format: 'mp4a', scale: 2000);
    final head = smallMp4Head(const [_film]);
    final toneHead = smallMp4Head(const [tone]);
    Uint8List pictures(int part, {int count = 10}) => smallFragment(
      {1: _moments(part * 10, count, clock: 7000 + part * 400)},
      sizes: {1: 1 << 20},
    );
    // 20 of 40 to each part of 400 thousandths.
    Uint8List tones(int part) => smallFragment({
      2: _moments(5000 + part * 20, 20, clock: 14000 + part * 800),
    });
    WrittenFile written() => WrittenFile(
      Mp4Joiner(
        head: head,
        soundHeads: [toneHead],
        languages: ['eng'],
        parts: 3,
      ),
    );

    /// Which picture lies last in front of each sample of the sound.
    List<int> before(ReadMp4 read) => [
      for (final place in read.placesOf[2]!)
        read.placesOf[1]!.lastIndexWhere((it) => it < place),
    ];

    test('has its sound behind a few pictures each, in one fragment', () {
      final file = written();
      for (var part = 0; part < 3; part++) {
        file
          ..sound(0, part, tones(part), head: toneHead)
          ..picture(pictures(part), head: head);
      }
      final read = ReadMp4(file.finish());
      expect(_numbers(read.tracks[1]), _upTo(30));
      _expectOneClock(read.tracks[1]!);
      expect(_numbers(read.tracks[2]), _upTo(60, 5000));
      _expectOneClock(read.tracks[2]!);
      expect(read.fragments, 3);
      // The sound to four pictures is eight of its moments.
      expect(before(read), [
        for (var part = 0; part < 30; part += 10) ...[
          ...List.filled(8, part + 3),
          ...List.filled(8, part + 7),
          ...List.filled(4, part + 9),
        ],
      ]);
      // A player still finds the parts, and begins each with a key frame.
      expect(read.index!.rows.map((it) => (it.time, it.isKey)), [
        ...[(0, true), (400, true), (800, true)],
      ]);
    });

    test('goes on after a kill, to the byte', () {
      Uint8List join({required bool isKilled}) {
        final file = written();
        for (var part = 0; part < 3; part++) {
          file
            ..sound(0, part, tones(part), head: toneHead)
            ..picture(pictures(part), head: head);
          if (isKilled) {
            file.joiner = Mp4Joiner.fromPlain(
              jsonDecode(jsonEncode(file.joiner.toPlain())),
            );
          }
        }
        return file.finish();
      }

      expect(join(isKilled: true), join(isKilled: false));
    });

    test('has the sound beside its pictures also when these come out of turn '
        'and the sound begins later', () {
      final both = smallMp4Head(const [_film, tone]);
      final file = WrittenFile(_joiner(head: both, parts: 1))
        ..picture(
          smallFragment(
            {
              1: _moments(0, 10, clock: 7000),
              // It begins 130 thousandths after the pictures.
              2: _moments(5000, 14, clock: 14260),
            },
            late: {1: 80},
            sizes: {1: 1 << 20},
          ),
          head: both,
        );
      final read = ReadMp4(file.finish());
      expect(read.tracks[1]!.first.time, 0);
      // A piece begins with the fifth picture, which is due 80 after the first
      // one is shown, and with the ninth, 240 after it.
      expect(
        [for (final tone in read.tracks[2]!) tone.time ~/ 2],
        [0, for (var k = 0; k < 13; k++) 70 + k * 20],
      );
      expect(before(read), [
        ...[3, 3],
        for (var time = 90; time < 240; time += 20) 7,
        for (var time = 250; time < 320; time += 20) 9,
      ]);
    });

    test('has the time of each moment, though only one in a later piece is '
        'longer', () {
      final file = written()
        ..sound(
          0,
          0,
          Uint8List.fromList([
            ...smallFragment({2: _moments(5000, 12, clock: 14000)}),
            ...smallFragment({2: _moments(5012, 7, clock: 14520)}),
          ]),
          head: toneHead,
        )
        ..picture(pictures(0), head: head);
      final read = ReadMp4(file.finish());
      expect(read.fragments, 1);
      expect(before(read), [
        ...List.filled(8, 3),
        ...List.filled(7, 7),
        ...List.filled(4, 9),
      ]);
      expect(
        [for (final tone in read.tracks[2]!) tone.time],
        [
          for (var time = 0; time < 480; time += 40) time,
          for (var time = 520; time < 800; time += 40) time,
        ],
      );
    });

    test('has the sound that is over behind its last pictures', () {
      final file = written()
        ..sound(0, 0, tones(0), head: toneHead)
        ..picture(pictures(0, count: 8), head: head);
      final read = ReadMp4(file.finish());
      expect(read.fragments, 1);
      expect(before(read), [
        for (var k = 0; k < 8; k++) 3,
        for (var k = 0; k < read.tracks[2]!.length - 8; k++) 7,
      ]);
    });

    test('that is small lies as it did: all pictures, then the sound', () {
      final file = written()
        ..sound(0, 0, tones(0), head: toneHead)
        ..picture(pictures(0, count: 4), head: head);
      expect(before(ReadMp4(file.finish())).toSet(), {3});
    });
  });

  test('an index with a row for each part still has the empty box behind '
      'it', () {
    final file = WrittenFile(_joiner(parts: 2))
      ..picture(_part(0), head: _head)
      ..picture(_part(10), head: _head);
    final read = ReadMp4(file.finish());
    expect(read.index!.rows, hasLength(2));
    // Without it FFmpeg would take the index for a list of all fragments.
    expect(read.boxes[3].type, 'free');
    expect(read.index!.rows.first.at, read.boxes[4].start);
  });

  test('a part that begins between two key frames shares the place before '
      'it', () {
    final file = WrittenFile(_joiner())
      ..picture(_part(0), head: _head)
      ..picture(_part(10, isKey: false), head: _head)
      ..picture(_part(20), head: _head);
    final read = ReadMp4(file.finish());
    expect([for (final row in read.index!.rows) row.time], [0, 800]);
    expect(read.length, 1200);
    expect(read.boxes[2].type, 'sidx');
    expect(read.boxes[3].type, 'free');
  });

  test('without a key frame the index has rows all the same, before their time '
      'runs over', () {
    // The fastest clock that is used.
    const scale = 10000000;
    final joiner = _joiner(
      head: smallMp4Head(const [SmallMp4Track(1, 'vide', scale: scale)]),
      parts: 100,
    );
    final (:tail, :fill) = joiner.finish([
      for (var k = 0; k < 100; k++)
        (length: 1000, time: 10 * scale, isKey: k == 0),
    ]);
    expect(tail, isEmpty);
    final index = ByteData.sublistView(fill.first.bytes, 8);
    final count = index.getUint16(30);
    var time = 0, length = 0;
    for (var k = 0; k < count; k++) {
      length += index.getUint32(32 + 12 * k);
      time += index.getUint32(36 + 12 * k);
    }
    // 429 s have room in a row.
    expect((count, length, time), (3, 100000, 1000 * scale));
  });

  test("a part's own index and what hides it go", () {
    final part = Uint8List.fromList([
      ...[0x89, 0x50, 0x4E, 0x47, 0, 0, 0],
      ...mp4Box('styp', [Uint8List(8)]),
      ...mp4Box('sidx', [Uint8List(32)]),
      ..._part(0),
    ]);
    final read = ReadMp4(
      (WrittenFile(_joiner())..picture(part, head: _head)).finish(),
    );
    expect(
      [for (final box in read.boxes) box.type],
      ['ftyp', 'moov', 'sidx', 'free', 'moof', 'mdat'],
    );
  });

  test('a film that begins at one hour, or in 1970, begins at 0', () {
    for (final clock in [3600 * 1000, 1766500000 * 1000]) {
      final file = WrittenFile(_joiner())
        ..picture(_part(0, clock: clock), head: _head)
        ..picture(_part(10, clock: clock + 400), head: _head);
      final read = ReadMp4(file.finish());
      expect(read.tracks[1]!.first.time, 0);
      _expectOneClock(read.tracks[1]!);
    }
  });

  test('its lists of edits go into the times', () {
    final head = smallMp4Head(const [
      // The picture is shown 80 ms late, and the sound's first 40 ms are none.
      SmallMp4Track(1, 'vide', edits: [(80, -1), (0, 0)]),
      SmallMp4Track(2, 'soun', format: 'mp4a', edits: [(0, 40)]),
    ]);
    final file = WrittenFile(_joiner(head: head))
      ..picture(_part(0), head: head);
    final read = ReadMp4(file.finish());
    expect(read.tracks[2]!.first.time, 0);
    expect(read.tracks[1]!.first.time, 120);
    expect(read.head.tracks.map((it) => it.late), [0, 0]);
  });

  test('what is missing between its parts counts for the length and the '
      'index', () {
    // Half a second between two parts of 400 ms each.
    Uint8List join({required bool isKilled}) {
      final file = WrittenFile(_joiner());
      for (var k = 0; k < 5; k++) {
        file.picture(_part(k * 10, clock: 7000 + k * 900), head: _head);
        if (isKilled) {
          file.joiner = Mp4Joiner.fromPlain(
            jsonDecode(jsonEncode(file.joiner.toPlain())),
          );
        }
      }
      return file.finish();
    }

    final whole = join(isKilled: false);
    final read = ReadMp4(whole);
    expect(
      [for (var k = 0; k < 5; k++) read.tracks[1]![k * 10].time],
      [0, 900, 1800, 2700, 3600],
    );
    expect(read.length, 4000);
    // A hole belongs to the row behind it: whoever seeks into it comes to what
    // follows.
    expect(
      [for (final row in read.index!.rows) row.time],
      [0, 400, 1300, 2200, 3100],
    );
    expect(join(isKilled: true), whole);
  });

  // Apple's reader (QuickTime, Files) asks no fragment for its time. It adds up
  // how long the samples stand. [ReadMp4] throws where that is another time.
  group('for a reader that only adds up', () {
    /// The same file, with and without a kill after each part.
    ReadMp4 join(
      void Function(WrittenFile file, void Function() kill) write, {
      Uint8List? head,
      bool mayHaveGaps = false,
    }) {
      Uint8List file({required bool isKilled}) {
        final file = WrittenFile(_joiner(head: head));
        write(file, () {
          if (!isKilled) return;
          file.joiner = Mp4Joiner.fromPlain(
            jsonDecode(jsonEncode(file.joiner.toPlain())),
          );
        });
        return file.finish();
      }

      final whole = file(isKilled: false);
      expect(file(isKilled: true), whole);
      return ReadMp4(whole, mayHaveGaps: mayHaveGaps);
    }

    List<int> times(List<Moment>? moments) => [
      for (final it in moments!) it.time,
    ];

    test('the film begins with what is seen or heard first, not with the time '
        'that is kept free for pictures out of turn', () {
      final read = join((file, kill) {
        file.picture(
          smallFragment(
            {1: _moments(0, 3), 2: _moments(5000, 3, clock: 60)},
            late: {1: 80},
          ),
          head: _head,
        );
        kill();
      });
      expect(times(read.tracks[1]), [20, 60, 100]);
      expect(times(read.tracks[2]), [0, 40, 80]);
    });

    test(
      'a hole in the picture lets its next one be shown when it was, and the '
      'sound go on',
      () {
        final read = join((file, kill) {
          file.picture(_part(0, count: 3), head: _head);
          kill();
          file.picture(
            smallFragment({2: _moments(5003, 50, clock: 120)}),
            at: const Duration(milliseconds: 120),
            head: _head,
          );
          kill();
          file.picture(
            _part(53, count: 3, clock: 2120),
            at: const Duration(milliseconds: 2120),
            head: _head,
          );
        });
        expect(times(read.tracks[1]), [0, 40, 80, 2120, 2160, 2200]);
        _expectOneClock(read.tracks[2]!);
      },
    );

    test('sound that is missing behind a break makes its first moment longer, '
        'and all behind that is in time', () {
      final read = join((file, kill) {
        file.picture(_part(0, count: 3), head: _head);
        kill();
        file.picture(
          smallFragment({
            1: _moments(3, 3, clock: 0),
            2: _moments(5003, 3, clock: 60),
          }),
          stretch: 1,
          head: _head,
        );
      });
      _expectOneClock(read.tracks[1]!);
      // The fourth is heard 60 ms early, instead of all from there on.
      expect(times(read.tracks[2]), [0, 40, 80, 120, 220, 260]);
    });

    test('sound that a break has twice is left out, by whole moments', () {
      final read = join((file, kill) {
        file.picture(
          smallFragment({1: _moments(0, 3), 2: _moments(5000, 5, clock: 0)}),
          head: _head,
        );
        for (var k = 1; k < 4; k++) {
          kill();
          file.picture(
            smallFragment({
              1: _moments(3 * k, 3, clock: 0),
              2: _moments(5000 + 10 * k, 5, clock: 0),
            }),
            stretch: k,
            head: _head,
          );
        }
      });
      _expectOneClock(read.tracks[1]!);
      _expectOneClock(read.tracks[2]!);
      expect(_numbers(read.tracks[2]), [
        ..._upTo(5, 5000),
        for (var k = 1; k < 4; k++) ..._upTo(3, 5002 + 10 * k),
      ]);
    });

    test('a clock that goes back a little holds up only the pictures that '
        'come too late', () {
      final read = join((file, kill) {
        file.picture(_part(0, count: 3), head: _head);
        kill();
        file.picture(_part(3, count: 3, clock: 110), head: _head);
      });
      // Shown at 110 the fourth would come before its turn (120). Then FFmpeg
      // shows every picture of the film as much later.
      expect(times(read.tracks[1]), [0, 40, 80, 120, 150, 190]);
      // Sound isn't cut for less than half a moment.
      _expectOneClock(read.tracks[2]!);
    });

    test('sound that comes before the picture and more of it with the picture '
        'are both there, in their order', () {
      Uint8List part(int k) => Uint8List.fromList([
        ...smallFragment({2: _moments(1000 + 8 * k, 4, clock: 320 * k)}),
        ...smallFragment({
          1: _moments(8 * k, 8),
          2: _moments(1004 + 8 * k, 4, clock: 320 * k + 160),
        }),
      ]);
      final read = join((file, kill) {
        for (var k = 0; k < 3; k++) {
          file.picture(part(k), head: _head);
          kill();
        }
      });
      expect(_numbers(read.tracks[2]), _upTo(24, 1000));
      _expectOneClock(read.tracks[2]!);
    });

    test('sound with the picture and the rest of it behind that are both '
        'there', () {
      final read = join((file, kill) {
        for (var k = 0; k < 3; k++) {
          file.picture(
            Uint8List.fromList([
              ...smallFragment({
                1: _moments(8 * k, 8),
                2: _moments(1000 + 8 * k, 6, clock: 320 * k),
              }),
              ...smallFragment({
                2: _moments(1006 + 8 * k, 2, clock: 320 * k + 240),
              }),
            ]),
            head: _head,
          );
          kill();
        }
      });
      expect(_numbers(read.tracks[2]), _upTo(24, 1000));
      expect(read.fragments, 3);
      _expectOneClock(read.tracks[2]!);
    });

    test('a film that loses more than half a minute of sound to what stands '
        'before a break is none', () {
      WrittenFile film(int longer) => WrittenFile(_joiner())
        ..picture(
          smallFragment({
            1: _moments(0, 3),
            2: _moments(1000, 3 + longer, clock: 0),
          }),
          head: _head,
        )
        ..picture(
          smallFragment({
            1: _moments(3, 800, clock: 0),
            2: _moments(3000, 800, clock: 0),
          }),
          stretch: 1,
          head: _head,
        );
      expect(
        () => film(790).picture(_part(803), head: _head),
        throwsA(JoinFault.lostSound),
      );
      expect(() => film(790).finish(), throwsA(JoinFault.lostSound));
      // Nor is it one after a stop.
      final stopped = film(790);
      stopped.joiner = Mp4Joiner.fromPlain(
        jsonDecode(jsonEncode(stopped.joiner.toPlain())),
      );
      expect(
        () => stopped.picture(_part(803), head: _head),
        throwsA(JoinFault.lostSound),
      );
      // 29 seconds: the rest of that part's sound is there.
      expect(ReadMp4(film(725).finish()).tracks[2], hasLength(803));
    });

    test('a line of text inside the parts stands when it did', () {
      final head = smallMp4Head(const [
        _film,
        SmallMp4Track(3, 'text', format: 'tx3g'),
      ]);
      final read = join(head: head, mayHaveGaps: true, (file, kill) {
        file.picture(
          smallFragment({1: _moments(0, 3), 3: _moments(900, 1, clock: 0)}),
          head: head,
        );
        kill();
        file.picture(
          smallFragment({1: _moments(3, 200)}),
          at: const Duration(milliseconds: 120),
          head: head,
        );
        kill();
        file.picture(
          smallFragment({
            1: _moments(203, 3),
            3: _moments(901, 1, clock: 8160),
          }),
          at: const Duration(milliseconds: 8120),
          head: head,
        );
      });
      expect(times(read.tracks[read.head.tracks.last.id]), [0, 8160]);
    });

    test('two lines of text in one part are both there, each at its time', () {
      final head = smallMp4Head(const [
        _film,
        SmallMp4Track(3, 'text', format: 'tx3g'),
      ]);
      final read = join(head: head, mayHaveGaps: true, (file, kill) {
        file.picture(
          Uint8List.fromList([
            ...smallFragment({
              1: _moments(0, 100),
              3: _moments(900, 1, clock: 0),
            }),
            ...smallFragment({3: _moments(901, 1, clock: 2000)}),
          ]),
          head: head,
        );
        kill();
        file.picture(smallFragment({1: _moments(100, 10)}), head: head);
      });
      expect(times(read.tracks[read.head.tracks.last.id]), [0, 2000]);
    });

    test(
      'a hole too long for the length of one moment stays, and all behind it '
      'is where it was',
      () {
        const later = (1 << 30) + 500;
        final read = join(mayHaveGaps: true, (file, kill) {
          file.picture(_part(0, count: 3), head: _head);
          kill();
          file.picture(
            _part(3, count: 3, clock: later),
            at: const Duration(milliseconds: later),
            head: _head,
          );
        });
        for (final track in [1, 2]) {
          expect(times(read.tracks[track]), [
            0,
            40,
            80,
            later,
            later + 40,
            later + 80,
          ]);
        }
      },
    );

    test('and so it is with sound of a list of its own', () {
      const later = (1 << 30) + 500;
      final file = WrittenFile(_joiner(languages: ['eng']));
      void part(int k, int clock, {required int sound}) {
        final at = Duration(milliseconds: clock);
        file
          ..sound(
            0,
            k,
            smallFragment({2: _moments(1000 + 9 * k, sound, clock: clock)}),
            at: at,
            head: _toneHead,
          )
          ..picture(
            smallFragment({1: _moments(3 * k, 3, clock: clock)}),
            at: at,
            head: _filmHead,
          );
      }

      // Its fourth moment waits for the picture behind the hole.
      part(0, 0, sound: 4);
      part(1, later, sound: 3);
      final read = ReadMp4(file.finish(), mayHaveGaps: true);
      expect(times(read.tracks[2]), [
        0,
        40,
        80,
        120,
        later,
        later + 40,
        later + 80,
      ]);
    });

    test('sound that comes later than the film begins', () {
      final read = join((file, kill) {
        file.picture(smallFragment({1: _moments(0, 3)}), head: _head);
        kill();
        file.picture(_part(3, count: 3), head: _head);
      });
      _expectOneClock(read.tracks[1]!);
      expect(times(read.tracks[2]), [0, 160, 200]);
    });

    test(
      'AAC says that the list of edits is all there is to its beginning',
      () {
        Iterable<String> tables(String format) {
          final head = smallMp4Head([
            _film,
            SmallMp4Track(2, 'soun', format: format),
          ]);
          return ReadMp4(
                (WrittenFile(
                  _joiner(head: head),
                )..picture(_part(0), head: head)).finish(),
              ).head.tracks.last.box
              .at(const ['mdia', 'minf', 'stbl'])
              .inside
              .map((it) => it.type);
        }

        expect(tables('mp4a'), ['stsd', 'sgpd', 'sbgp']);
        expect(tables('ac-3'), ['stsd']);
      },
    );
  });

  test('a small hole inside a part makes the moment before it longer', () {
    final head = smallMp4Head(const [_film]);
    final file = WrittenFile(_joiner(languages: ['eng']))
      ..sound(
        0,
        0,
        Uint8List.fromList([
          ...smallFragment({2: _moments(1000, 3, clock: 0)}),
          ...smallFragment({2: _moments(1003, 5, clock: 200)}),
        ]),
        head: _toneHead,
      )
      ..picture(smallFragment({1: _moments(0, 10)}), head: head);
    final sounds = ReadMp4(file.finish()).tracks[2]!;
    expect(_numbers(sounds), _upTo(8, 1000));
    expect(
      [for (final it in sounds) it.time],
      [0, 40, 80, 200, 240, 280, 320, 360],
    );
  });

  test('sound that waits counts with all of its part, however little of it is '
      'sound', () {
    // Each moment is a view of its part, so all of the part stays in memory.
    Uint8List part(int k) => Uint8List.fromList([
      ...smallFragment({2: _moments(1000 + k * 10, 10, clock: k * 400)}),
      ...mp4Box('free', [Uint8List(waitingMost ~/ 5 * 2)]),
    ]);
    final file = WrittenFile(_joiner(languages: ['eng']));
    void sound(int k) => file.sound(0, k, part(k), head: _toneHead);
    sound(0);
    sound(1);
    expect(() => sound(2), throwsA(JoinFault.lostSound));
    // With the picture the first two are written, and there is room again.
    file.picture(smallFragment({1: _moments(0, 20)}), head: _filmHead);
    sound(2);
    sound(3);
    expect(() => sound(4), throwsA(JoinFault.lostSound));
    file.picture(smallFragment({1: _moments(20, 20)}), head: _filmHead);
    final read = ReadMp4(file.finish());
    expect(_numbers(read.tracks[2]), _upTo(40, 1000));
  });

  test('and many moments without a byte of sound count too', () {
    final sound = smallFragment({2: _moments(0, 1, clock: 0)});
    final file = WrittenFile(_joiner(languages: ['eng']));
    // A run of samples that are said to have no bytes.
    final many = Uint8List.fromList([
      ...mp4Box('moof', [
        mp4Box('traf', [
          mp4Box('tfhd', [
            mp4Numbers(const [0x20018, 2, 1, 0]),
          ]),
          mp4Box('tfdt', [
            mp4Numbers(const [0, 0]),
          ]),
          mp4Box('trun', [
            mp4Numbers(const [0, samplesMost - 1]),
          ]),
        ]),
      ]),
      ...mp4Box('mdat', [sound]),
    ]);
    var came = 0;
    expect(() {
      for (; came < 20; came++) {
        file.sound(0, came, many, stretch: came, head: _toneHead);
      }
    }, throwsA(JoinFault.lostSound));
    expect(came, lessThan(4));
  });

  test('a part that counts its bytes from the beginning of a whole file', () {
    for (final base in [0, 900000]) {
      Uint8List part(int from) => smallFragment({
        1: _moments(from, 10),
        2: _moments(5000 + from, 10, clock: from * 40),
      }, base: base);
      final file = WrittenFile(_joiner())
        ..picture(part(0), head: _head)
        ..picture(part(10), head: _head);
      final read = ReadMp4(file.finish());
      expect(_numbers(read.tracks[1]), _upTo(20));
      expect(_numbers(read.tracks[2]), _upTo(20, 5000), reason: '$base');
    }
  });

  test('much sound beside many fragments of pictures takes no time worth '
      'naming', () {
    final part = Uint8List.fromList([
      ...smallFragment({2: _moments(100000, 40000, clock: 0)}),
      for (var k = 0; k < 8000; k++)
        ...smallFragment({1: _moments(k, 1, clock: k * 40)}),
    ]);
    final watch = Stopwatch()..start();
    final file = WrittenFile(_joiner())..picture(part, head: _head);
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    expect(ReadMp4(file.finish()).tracks[2], hasLength(40000));
  });

  group('behind a break', () {
    test('the clock goes on, and another header is read', () {
      final other = smallMp4Head(const [
        SmallMp4Track(7, 'soun', format: 'mp4a', edits: [(0, 40)]),
        SmallMp4Track(8, 'vide'),
      ]);
      final file = WrittenFile(_joiner())
        ..picture(_part(0), head: _head)
        ..picture(
          smallFragment({
            7: _moments(5010, 10, clock: 70040),
            8: _moments(10, 10, clock: 70000),
          }),
          stretch: 1,
          head: other,
        )
        ..picture(_part(20, clock: 0), stretch: 2, head: _head);
      final read = ReadMp4(file.finish());
      expect(_numbers(read.tracks[1]), _upTo(30));
      expect(_numbers(read.tracks[2]), _upTo(30, 5000));
      _expectOneClock(read.tracks[1]!);
      _expectOneClock(read.tracks[2]!);
      expect(read.length, 1200);
    });

    test('another guess at the bits a second is no other film', () {
      List<SmallMp4Track> tracks(int bits) => [
        SmallMp4Track(1, 'vide', bits: bits),
        SmallMp4Track(2, 'soun', format: 'mp4a', bits: bits, aac: 2),
      ];
      final head = smallMp4Head(tracks(90));
      final file = WrittenFile(_joiner(head: head))
        ..picture(_part(0), head: head)
        ..picture(_part(10), stretch: 1, head: smallMp4Head(tracks(70)));
      final read = ReadMp4(file.finish());
      expect(_numbers(read.tracks[1]), _upTo(20));
      expect(_numbers(read.tracks[2]), _upTo(20, 5000));
    });

    test('another kind of AAC is no part of this film', () {
      Uint8List head(int aac) =>
          smallMp4Head([SmallMp4Track(2, 'soun', format: 'mp4a', aac: aac)]);
      final beside =
          WrittenFile(
            Mp4Joiner(
              head: _filmHead,
              soundHeads: [head(5)],
              languages: const ['eng'],
              parts: 20,
            ),
          )..sound(
            0,
            0,
            smallFragment({2: _moments(1000, 10, clock: 0)}),
            head: head(5),
          );
      expect(
        () => beside.sound(
          0,
          1,
          smallFragment({2: _moments(1010, 10, clock: 400)}),
          stretch: 1,
          head: head(2),
        ),
        throwsA(JoinFault.anotherFormat),
      );
    });

    test('sound where there was none is no part of this film', () {
      final silent = smallMp4Head(const [_film]);
      Uint8List part(int from, {bool hasSound = false}) => smallFragment({
        1: _moments(from, 10, clock: 0),
        if (hasSound) 2: _moments(5000 + from, 10, clock: 0),
      });
      final file = WrittenFile(_joiner(head: silent))
        ..picture(part(0), head: silent);
      final before = jsonEncode(file.joiner.toPlain());
      expect(
        () => file.picture(part(10, hasSound: true), stretch: 1, head: _head),
        throwsA(JoinFault.anotherFormat),
      );
      expect(jsonEncode(file.joiner.toPlain()), before);
      // The other way round the film has its sound, and a silent end.
      final film = WrittenFile(_joiner())
        ..picture(part(0, hasSound: true), head: _head)
        ..picture(part(10), stretch: 1, head: silent);
      final read = ReadMp4(film.finish());
      expect(_numbers(read.tracks[1]), _upTo(20));
      expect(_numbers(read.tracks[2]), _upTo(10, 5000));
    });

    test('two sounds keep their languages when they change places', () {
      Uint8List head(String one, String two) => smallMp4Head([
        _film,
        SmallMp4Track(2, 'soun', format: 'mp4a', language: one),
        SmallMp4Track(3, 'soun', format: 'mp4a', language: two),
      ]);
      Uint8List part(int from, int one, int two) => smallFragment({
        1: _moments(from, 10),
        2: _moments(one + from, 10, clock: from * 40),
        3: _moments(two + from, 10, clock: from * 40),
      });
      final first = head('eng', 'hin');
      final file = WrittenFile(_joiner(head: first))
        ..picture(part(0, 1000, 2000), head: first)
        ..picture(part(10, 2000, 1000), stretch: 1, head: head('hin', 'eng'));
      final tracks = ReadMp4(file.finish()).tracks;
      expect(_numbers(tracks[2]), _upTo(20, 1000));
      expect(_numbers(tracks[3]), _upTo(20, 2000));
    });

    test('another picture, scale or sound is no part of this film', () {
      for (final tracks in const [
        [SmallMp4Track(1, 'vide', what: 2), _tone],
        [SmallMp4Track(1, 'vide', format: 'hvc1'), _tone],
        [SmallMp4Track(1, 'vide', scale: 90000), _tone],
        [_film, SmallMp4Track(2, 'soun', format: 'ac-3')],
        [_film, SmallMp4Track(2, 'soun', format: 'mp4a', scale: 44100)],
      ]) {
        final file = WrittenFile(_joiner())..picture(_part(0), head: _head);
        final before = jsonEncode(file.joiner.toPlain());
        expect(
          () => file.picture(_part(10), stretch: 1, head: smallMp4Head(tracks)),
          throwsA(JoinFault.anotherFormat),
        );
        expect(jsonEncode(file.joiner.toPlain()), before);
        // It is left out, and the film goes on behind it.
        file.picture(_part(10, clock: 0), stretch: 2, head: _head);
        final read = ReadMp4(file.finish());
        expect(_numbers(read.tracks[1]), _upTo(20));
        _expectOneClock(read.tracks[1]!);
      }
    });
  });

  test('a track with fragments of its own goes to its picture', () {
    final part = Uint8List.fromList([
      // Sound first, and one of its fragments reaches into the next picture.
      ...smallFragment({2: _moments(5000, 13, clock: 0)}),
      ...smallFragment({1: _moments(0, 10)}),
      ...smallFragment({1: _moments(10, 10)}),
      ...smallFragment({2: _moments(5013, 9, clock: 520)}),
    ]);
    final file = WrittenFile(_joiner())..picture(part, head: _head);
    final read = ReadMp4(file.finish());
    expect(read.fragments, 2);
    expect(_numbers(read.tracks[1]), _upTo(20));
    expect(_numbers(read.tracks[2]), _upTo(22, 5000));
    _expectOneClock(read.tracks[2]!);
    expect(read.fragmentsOf[2], [...List.filled(10, 1), ...List.filled(12, 2)]);
  });

  group('separate sound', () {
    /// Sound parts of 25 samples for picture parts of 10.
    void give(WrittenFile file, int part, {List<int> next = const [0, 0]}) {
      for (var track = 0; track < 2; track++) {
        while (next[track] < 4 && next[track] * 25 < (part + 1) * 10) {
          final k = next[track]++;
          file.sound(
            track,
            k,
            smallFragment({
              2: _moments((track + 1) * 1000 + k * 25, 25, clock: k * 1000),
            }),
            head: _toneHead,
          );
        }
      }
      file.picture(
        smallFragment({1: _moments(part * 10, 10)}),
        head: _filmHead,
      );
    }

    test('lies in the fragment of its picture, under its language', () {
      final file = WrittenFile(_joiner(languages: ['eng', 'hin']));
      final next = [0, 0];
      for (var k = 0; k < 10; k++) {
        give(file, k, next: next);
      }
      final read = ReadMp4(file.finish());
      expect(read.head.tracks.map((it) => (it.id, it.kind)), [
        ...[(1, 'vide'), (2, 'soun'), (3, 'soun')],
      ]);
      expect(
        [
          for (final it in read.head.tracks.skip(1))
            it.box.at(const ['mdia', 'mdhd']).bytes.u16(20),
        ],
        // e, n, g and h, i, n in five bits each.
        [5 << 10 | 14 << 5 | 7, 8 << 10 | 9 << 5 | 14],
      );
      expect(read.fragments, 10);
      for (final (track, first) in [(2, 1000), (3, 2000)]) {
        expect(_numbers(read.tracks[track]), _upTo(100, first));
        _expectOneClock(read.tracks[track]!);
        expect(read.fragmentsOf[track], read.fragmentsOf[1]);
      }
    });

    test('goes on after a kill behind each part, to the byte', () {
      Uint8List join({required bool isKilled}) {
        final file = WrittenFile(_joiner(languages: ['eng', 'hin']));
        var next = [0, 0];
        for (var k = 0; k < 10; k++) {
          give(file, k, next: next);
          if (!isKilled) continue;
          file.joiner = Mp4Joiner.fromPlain(
            jsonDecode(jsonEncode(file.joiner.toPlain())),
          );
          next = [file.joiner.soundFrom(0), file.joiner.soundFrom(1)];
        }
        return file.finish();
      }

      expect(join(isKilled: true), join(isKilled: false));
    });

    test('stays with its picture over breaks, also when it was cut a little '
        'longer', () {
      final file = WrittenFile(_joiner(languages: ['eng']));
      for (var k = 0; k < 4; k++) {
        file
          ..sound(
            0,
            k,
            smallFragment({2: _moments(1000 + k * 10, 12, clock: 90000 * k)}),
            stretch: k,
            head: _toneHead,
          )
          ..picture(
            smallFragment({1: _moments(k * 10, 10, clock: 90000 * k)}),
            stretch: k,
            head: _filmHead,
          );
      }
      final read = ReadMp4(file.finish());
      expect(_numbers(read.tracks[1]), _upTo(40));
      expect(_numbers(read.tracks[2]), _upTo(40, 1000));
      _expectOneClock(read.tracks[2]!);
    });

    test('that is missing at the end leaves the picture as it is', () {
      final file = WrittenFile(_joiner(languages: ['eng']))
        ..sound(
          0,
          0,
          smallFragment({2: _moments(1000, 5, clock: 0)}),
          head: _toneHead,
        )
        ..picture(smallFragment({1: _moments(0, 10)}), head: _filmHead)
        ..picture(smallFragment({1: _moments(10, 10)}), head: _filmHead);
      final read = ReadMp4(file.finish());
      expect(_numbers(read.tracks[1]), _upTo(20));
      expect(_numbers(read.tracks[2]), _upTo(5, 1000));
    });
  });

  group('what is no part changes nothing:', () {
    final whole = _part(10);
    for (final (name, bytes, fault) in [
      (
        'a page',
        Uint8List.fromList(('<html>Gone for good</html>' * 40).codeUnits),
        JoinFault.broken,
      ),
      ('nothing', Uint8List(0), JoinFault.broken),
      ('one that was cut', whole.cut(0, whole.length - 9), JoinFault.broken),
    ]) {
      test(name, () {
        final file = WrittenFile(_joiner())..picture(_part(0), head: _head);
        final before = jsonEncode(file.joiner.toPlain());
        expect(() => file.picture(bytes, head: _head), throwsA(fault));
        expect(jsonEncode(file.joiner.toPlain()), before);
        file.picture(whole, head: _head);
        expect(_numbers(ReadMp4(file.finish()).tracks[1]), _upTo(20));
      });
    }

    test('a first one without a picture', () {
      final file = WrittenFile(_joiner());
      expect(
        () => file.picture(
          smallFragment({2: _moments(1000, 5, clock: 0)}),
          head: _head,
        ),
        throwsA(JoinFault.noPicture),
      );
      file.picture(_part(0), head: _head);
      expect(_numbers(ReadMp4(file.finish()).tracks[1]), _upTo(10));
    });

    test('a header without a picture, a locked one, and none', () {
      for (final (head, fault) in [
        (_toneHead, JoinFault.noPicture),
        (
          smallMp4Head(const [SmallMp4Track(1, 'vide', format: 'encv')]),
          JoinFault.protected,
        ),
        (_head.cut(0, 100), JoinFault.broken),
        (Uint8List(0), JoinFault.broken),
      ]) {
        expect(() => _joiner(head: head), throwsA(fault));
      }
    });

    test('a header with a thousand tracks', () {
      final head = smallMp4Head([
        for (var k = 1; k <= 1000; k++) SmallMp4Track(k, 'vide'),
      ]);
      expect(() => _joiner(head: head), throwsA(JoinFault.broken));
    });

    test('one that claims more than it has', () {
      Uint8List claiming(List<List<int>> runs) => Uint8List.fromList([
        ...mp4Box('moof', [
          mp4Box('traf', [
            mp4Box('tfhd', [
              mp4Numbers(const [0x20010, 1, 0]),
            ]),
            mp4Box('tfdt', [
              mp4Numbers(const [0, 0]),
            ]),
            for (final run in runs) mp4Box('trun', [mp4Numbers(run)]),
          ]),
        ]),
        ...mp4Box('mdat', [Uint8List(1 << 20)]),
      ]);
      final watch = Stopwatch()..start();
      for (final bytes in [
        // Four billion samples without a byte.
        claiming(const [
          [0, 0xFFFFFFFF],
        ]),
        // The same megabyte twenty thousand times.
        claiming(List.filled(20000, const [0x201, 1, 0, 1 << 20])),
      ]) {
        final file = WrittenFile(_joiner())..picture(_part(0), head: _head);
        expect(
          () => file.picture(bytes, head: _head),
          throwsA(JoinFault.broken),
        );
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('any bytes at all', () {
      final random = math.Random(6);
      Uint8List spoilt(Uint8List whole) {
        final bytes = Uint8List.fromList(whole);
        for (var i = 0; i < 1 + random.nextInt(6); i++) {
          bytes[random.nextInt(bytes.length)] = random.nextInt(256);
        }
        return random.nextBool()
            ? bytes
            : bytes.sublist(0, random.nextInt(bytes.length));
      }

      for (var k = 0; k < 2000; k++) {
        try {
          final head = random.nextInt(3) == 0 ? spoilt(_head) : _head;
          (WrittenFile(_joiner(head: head))
                ..picture(spoilt(_part(0)), head: head)
                ..picture(spoilt(_part(10)), head: head))
              .finish();
        } on JoinFault {
          // That is what it is for.
        }
      }
    });
  });
}
