// Plan 5D, 5D-3 (R6, R7): a transport stream's parts become one file.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sky_downloads/src/hls/byte_work.dart';
import 'package:sky_downloads/src/hls/joiner.dart';
import 'package:sky_downloads/src/hls/ts_joiner.dart';
import 'package:sky_downloads/src/hls/ts_packets.dart';
import 'package:sky_downloads/src/testing/small_media.dart';
import 'package:test/test.dart';

/// Pictures of 40 ms, by the 90 kHz clock.
const int _step = 3600;

List<Moment> _moments(int from, int count, {int clock = 0, int step = _step}) =>
    [
      for (var k = from; k < from + count; k++)
        moment(k, (clock + (k - from) * step) % tsClock),
    ];

const int _film = 0x100;
const int _tone = 0x101;

Uint8List _part(
  int from, {
  int count = 10,
  int? clock,
  int pid = _film,
  int tables = 0x1000,
  bool hasSound = true,
  bool hasTables = true,
}) => smallTs(
  [
    SmallTrack(pid, _moments(from, count, clock: clock ?? from * _step)),
    if (hasSound)
      SmallTrack(
        pid + 1,
        _moments(5000 + from, count, clock: clock ?? from * _step),
        type: 0x0F,
      ),
  ],
  tables: tables,
  hasTables: hasTables,
);

Uint8List _soundPart(
  int from,
  int count, {
  int? clock,
  int step = 1920,
  int type = 0x0F,
}) => smallTs([
  SmallTrack(
    0x200,
    _moments(from, count, clock: clock ?? (from % 1000) * step, step: step),
    type: type,
  ),
]);

/// Plain AAC: [count] frames of 20 bytes, 48,000 samples a second, with the time
/// [clock] in a tag in front.
Uint8List _plainSound(int count, {int? clock}) {
  final tag = 'com.apple.streaming.transportStreamTimestamp\x00'.codeUnits;
  return Uint8List.fromList([
    if (clock != null) ...[
      ...'ID3'.codeUnits,
      ...[4, 0, 0, 0, 0, 0, tag.length + 8],
      ...tag,
      ...Uint8List(8)..put64(0, clock),
    ],
    for (var k = 0; k < count; k++) ...[
      ...[0xFF, 0xF1, 0x4C, 0x80, 27 >> 3, (27 & 7) << 5 | 0x1F, 0xFC],
      ...List.filled(20, k),
    ],
  ]);
}

/// The descriptor of a language.
List<int> _says(String language) => [0x0A, 4, ...language.codeUnits, 0];

TsJoiner _joiner([List<String?> languages = const []]) =>
    TsJoiner(languages: languages, length: const Duration(minutes: 2));

List<int> _numbers(List<Moment>? moments) => [
  for (final it in moments ?? const <Moment>[]) it.number,
];

List<int> _upTo(int count, [int from = 0]) => [
  for (var k = from; k < from + count; k++) k,
];

/// Whether [moments] stand in a row on one clock, [step] apart.
void _expectOneClock(List<Moment> moments, {int step = _step}) {
  for (var k = 1; k < moments.length; k++) {
    expect(
      tsLater(moments[k].time, moments[k - 1].time),
      step,
      reason: 'between ${moments[k - 1].number} and ${moments[k].number}',
    );
  }
}

void main() {
  test('parts that count anew each time become one stream', () {
    final file = WrittenFile(_joiner());
    for (var k = 0; k < 4; k++) {
      file.picture(_part(k * 10));
    }
    final (:tracks, order: _, :program) = readTs(file.finish());
    expect(tracks.keys, [_film, _tone]);
    expect(_numbers(tracks[_film]), _upTo(40));
    expect(_numbers(tracks[_tone]), _upTo(40, 5000));
    _expectOneClock(tracks[_film]!);
    expect(tracks[_film]!.first.time, 0);
    expect(program.tracks.map((it) => it.type), [0x1B, 0x0F]);
  });

  test('what stands before a part or between its packets goes', () {
    // A picture's header, which has the packets' first byte in it as well.
    final png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 0x47];
    final whole = _part(10);
    const middle = 7 * tsPacketLength;
    final file = WrittenFile(_joiner())
      ..picture(Uint8List.fromList([...png, ..._part(0)]))
      ..picture(
        Uint8List.fromList([
          ...whole.take(middle),
          ...List.filled(77, 0x47),
          ...whole.skip(middle),
        ]),
      );
    final (:tracks, order: _, program: _) = readTs(file.finish());
    expect(_numbers(tracks[_film]), _upTo(20));
  });

  for (final isSaid in [true, false]) {
    test('behind a break ${isSaid ? '' : 'that the list keeps quiet '}the '
        'clock and the numbers are still the first ones', () {
      final file = WrittenFile(_joiner())
        ..picture(_part(0, clock: 90000))
        // Another clock, and the tracks have changed places.
        ..picture(
          _part(10, clock: 90000 * 700, pid: _tone, tables: 0x1100),
          stretch: isSaid ? 1 : 0,
        )
        ..picture(_part(20, clock: 90000), stretch: isSaid ? 2 : 0);
      final (:tracks, order: _, :program) = readTs(file.finish());
      expect(program.pid, 0x1000);
      expect(tracks.keys, unorderedEquals([_film, _tone]));
      expect(_numbers(tracks[_film]), _upTo(30));
      expect(_numbers(tracks[_tone]), _upTo(30, 5000));
      _expectOneClock(tracks[_film]!);
      _expectOneClock(tracks[_tone]!);
      expect(tracks[_film]!.first.time, 90000);
    });
  }

  test('a little gap stays, for something is missing there', () {
    final file = WrittenFile(_joiner())
      ..picture(_part(0))
      ..picture(_part(10, clock: 90000 * 6));
    final (:tracks, order: _, program: _) = readTs(file.finish());
    expect(tracks[_film]![10].time, 90000 * 6);
  });

  test('a clock that would begin anew in the middle begins near 0', () {
    const late = tsClock - 90000 * 60;
    final file = WrittenFile(_joiner())
      ..picture(_part(0, clock: late))
      ..picture(_part(10, clock: late + 10 * _step));
    final (:tracks, order: _, program: _) = readTs(file.finish());
    expect(tracks[_film]!.first.time, 900000);
    _expectOneClock(tracks[_film]!);
    // One that ends before it stays as it is.
    final short = WrittenFile(
      TsJoiner(languages: const [], length: const Duration(seconds: 50)),
    )..picture(_part(0, clock: late));
    expect(readTs(short.finish()).tracks[_film]!.first.time, late);
  });

  group('two sounds inside the picture', () {
    /// Tracks of the picture's own part, each with its first number.
    Uint8List part(int from, List<(int, String, int)> sounds) => smallTs([
      SmallTrack(_film, _moments(from, 10, clock: from * _step)),
      for (final (k, (type, language, first)) in sounds.indexed)
        SmallTrack(
          _tone + k,
          _moments(first + from, 10, clock: from * _step),
          type: type,
          says: _says(language),
        ),
    ]);

    test('keep their languages when they change places at a break', () {
      final file = WrittenFile(_joiner())
        ..picture(part(0, [(0x0F, 'eng', 1000), (0x0F, 'hin', 2000)]))
        ..picture(
          part(10, [(0x0F, 'hin', 2000), (0x0F, 'eng', 1000)]),
          stretch: 1,
        );
      final tracks = readTs(file.finish()).tracks;
      expect(_numbers(tracks[_tone]), _upTo(20, 1000));
      expect(_numbers(tracks[_tone + 1]), _upTo(20, 2000));
    });

    test('and none before is another kind of film: it would be silent', () {
      // A logo without sound, and then the film.
      for (final isSaid in [true, false]) {
        final file = WrittenFile(_joiner())..picture(_part(0, hasSound: false));
        final before = jsonEncode(file.joiner.toPlain());
        expect(
          () => file.picture(
            _part(10, clock: isSaid ? 0 : null),
            stretch: isSaid ? 1 : 0,
          ),
          throwsA(JoinFault.anotherFormat),
        );
        expect(jsonEncode(file.joiner.toPlain()), before);
        // Tables that name sound where there is none are no sound.
        file.picture(
          smallTs([
            SmallTrack(_film, _moments(10, 10, clock: 10 * _step)),
            const SmallTrack(_tone, [], type: 0x0F),
          ]),
        );
        expect(_numbers(readTs(file.finish()).tracks[_film]), _upTo(20));
      }
    });

    test('are no fault when only one of them was there before', () {
      final file = WrittenFile(_joiner())
        ..picture(part(0, [(0x0F, 'eng', 1000)]))
        ..picture(
          part(10, [(0x81, 'eng', 3000), (0x0F, 'eng', 1000)]),
          stretch: 1,
        );
      final tracks = readTs(file.finish()).tracks;
      expect(tracks.keys, unorderedEquals([_film, _tone]));
      expect(_numbers(tracks[_tone]), _upTo(20, 1000));
    });
  });

  test('a later part with nothing to see or hear in it adds nothing', () {
    final file = WrittenFile(_joiner())
      ..picture(_part(0))
      ..picture(smallTs([const SmallTrack(_film, [])]))
      ..picture(_part(10));
    expect(file.places[1], (length: 0, time: 0, isKey: false));
    expect(_numbers(readTs(file.finish()).tracks[_film]), _upTo(20));
  });

  test('a part that nobody can read is not one with nothing in it', () {
    Uint8List part({int pid = _film, bool hasTables = true, int count = 10}) =>
        _part(10, count: count, pid: pid, hasTables: hasTables);
    final gap = tsPacketsOf(0x1FFF, Uint8List(1000));
    for (final (name, bytes, isEmpty) in [
      (
        'other numbers and no tables',
        part(pid: 0x200, hasTables: false),
        false,
      ),
      (
        "one's own tables, and other numbers behind them",
        Uint8List.fromList([
          ...part(count: 0),
          ...part(pid: 0x200, hasTables: false),
        ]),
        false,
      ),
      (
        'nothing that says what it is',
        tsPacketsOf(0x300, Uint8List(1000)),
        false,
      ),
      (
        'sound, and a picture under a number that nobody knows',
        () {
          final it = smallTs([
            SmallTrack(0x300, _moments(10, 10, clock: 10 * _step)),
            SmallTrack(
              _tone,
              _moments(5010, 10, clock: 10 * _step),
              type: 0x0F,
            ),
          ], hasTables: false);
          return it;
        }(),
        false,
      ),
      ('only what fills a gap', gap, true),
      ('its tables alone', part(count: 0), true),
    ]) {
      final file = WrittenFile(_joiner())..picture(_part(0));
      if (isEmpty) {
        file.picture(bytes);
        expect(file.places.last.length, 0, reason: name);
      } else {
        expect(
          () => file.picture(bytes),
          throwsA(JoinFault.broken),
          reason: name,
        );
      }
      file.picture(_part(10));
      expect(_numbers(readTs(file.finish()).tracks[_film]), _upTo(20));
    }
  });

  test('a part without tables has them in its header', () {
    final head = _part(0, count: 0);
    final other = _part(0, count: 0, pid: 0x200, tables: 0x1100);
    final file = WrittenFile(_joiner())
      ..picture(_part(0, hasTables: false), head: head)
      ..picture(_part(10, hasTables: false), head: head)
      // Behind a break with other numbers, and once with its own.
      ..picture(
        _part(20, clock: 0, pid: 0x200, hasTables: false),
        stretch: 1,
        head: other,
      )
      ..picture(
        _part(30, clock: 10 * _step, pid: 0x200, tables: 0x1100),
        stretch: 1,
        head: head,
      );
    final read = readTs(file.finish());
    expect(_numbers(read.tracks[_film]), _upTo(40));
    expect(_numbers(read.tracks[_tone]), _upTo(40, 5000));
    _expectOneClock(read.tracks[_film]!);
    // A page is no part, whatever stands in front of it.
    expect(
      () => file.picture(
        Uint8List.fromList(utf8.encode('<html>${' ' * 500}')),
        head: head,
      ),
      throwsA(JoinFault.broken),
    );
  });

  test('a part without tables is read by the first ones', () {
    final file = WrittenFile(_joiner())
      ..picture(_part(0))
      ..picture(_part(10, hasTables: false));
    expect(_numbers(readTs(file.finish()).tracks[_film]), _upTo(20));
  });

  group('separate sound', () {
    void give(WrittenFile file, int part, {int from = 0}) {
      for (final (track, first) in [(0, 1000), (1, 2000)]) {
        // Twice as long as the picture's parts.
        if (part.isEven) {
          final at = part * 10;
          file.sound(
            track,
            part ~/ 2,
            _soundPart(
              first + part ~/ 2 * 40,
              40,
              clock: at * _step,
              step: 1800,
            ),
          );
        }
      }
      file.picture(_part(part * 10, hasSound: false));
    }

    test('lies beside the picture of its moment, under its language', () {
      final file = WrittenFile(_joiner(['eng', 'hin']));
      for (var k = 0; k < 4; k++) {
        give(file, k);
      }
      final (:tracks, :order, :program) = readTs(file.finish());
      expect(tracks.keys, unorderedEquals([_film, 0x1001, 0x1002]));
      expect(program.tracks.map((it) => it.pid), [_film, 0x1001, 0x1002]);
      expect(
        [
          for (final it in program.tracks.skip(1))
            String.fromCharCodes(it.says),
        ],
        ['\n\x04eng\x00', '\n\x04hin\x00'],
      );
      expect(_numbers(tracks[_film]), _upTo(40));
      expect(_numbers(tracks[0x1001]), [..._upTo(80, 1000)]);
      expect(_numbers(tracks[0x1002]), [..._upTo(80, 2000)]);
      // Nothing comes later than a picture after it.
      final all = <int>[];
      final next = <int, int>{};
      for (final pid in order) {
        final k = next[pid] = (next[pid] ?? -1) + 1;
        all.add(tracks[pid]![k].time);
      }
      for (var k = 1; k < all.length; k++) {
        expect(all[k], greaterThanOrEqualTo(all[k - 1]));
      }
    });

    test('keeps its own kind', () {
      final file = WrittenFile(_joiner([null]))
        ..sound(0, 0, _soundPart(1000, 40, type: 0x81))
        ..picture(_part(0, hasSound: false));
      final (tracks: _, order: _, :program) = readTs(file.finish());
      expect(program.tracks.last.type, 0x81);
      expect(program.tracks.last.says, isEmpty);
    });

    test('as plain frames gets its time from the tag in front', () {
      final file = WrittenFile(_joiner(['eng']))
        ..sound(0, 0, _plainSound(20, clock: 90000))
        ..picture(_part(0, clock: 90000, hasSound: false));
      final read = readTs(file.finish());
      // Three stretches of eight frames.
      expect(
        [for (final it in read.tracks[0x1001]!) it.time],
        [90000, 90000 + 8 * 1920, 90000 + 16 * 1920],
      );
      expect(read.program.tracks.last.type, 0x0F);
    });

    test('as plain frames without a time lies where the list has it', () {
      // Two seconds each, 94 frames of 21.3 ms; the list says what is missing.
      const clock = 90000 * 40;
      const seconds = [0, 2, 4, 10, 12];
      Uint8List join({required bool isKilled}) {
        final file = WrittenFile(_joiner(['eng']));
        void sound(int k) => file.sound(
          0,
          k,
          _plainSound(94),
          at: Duration(seconds: seconds[k]),
          gap: Duration(seconds: k == 3 ? 4 : 0),
        );
        for (final (k, at) in seconds.indexed) {
          sound(k);
          file.picture(
            _part(
              k * 50,
              count: 50,
              clock: clock + at * 90000,
              hasSound: false,
            ),
            at: Duration(seconds: at),
            gap: Duration(seconds: k == 3 ? 4 : 0),
          );
          if (!isKilled) continue;
          file.joiner = TsJoiner.fromPlain(
            jsonDecode(jsonEncode(file.joiner.toPlain())),
            languages: const ['eng'],
            length: const Duration(minutes: 2),
          );
          for (var i = file.joiner.soundFrom(0); i <= k; i++) {
            sound(i);
          }
        }
        return file.finish();
      }

      final whole = join(isKilled: false);
      final times = [
        for (final it in readTs(whole).tracks[0x1001]!) it.time - clock,
      ];
      // Eight frames to a piece.
      expect(times, hasLength(5 * 12));
      for (final (k, time) in times.indexed) {
        final (part, piece) = (k ~/ 12, k % 12);
        expect(
          time,
          // Those that follow one another do so by their frames.
          closeTo(seconds[part] * 90000 + piece * 8 * 1920, 3 * 1920),
          reason: 'piece $piece of part $part',
        );
      }
      expect(join(isKilled: true), whole);
    });

    test('that is cut in the middle of a piece loses nothing', () {
      final whole = _soundPart(1000, 40);
      // Two packets of tables, and two for each piece.
      const cut = (2 + 2 * 20 + 1) * tsPacketLength;
      final pictures = _part(0, count: 30, hasSound: false);
      List<int> bodies(List<Uint8List> parts) {
        final file = WrittenFile(_joiner(['eng']));
        for (final (k, part) in parts.indexed) {
          file.sound(0, k, part);
        }
        file.picture(pictures);
        final bytes = file.finish();
        return [
          for (var at = 0; at < bytes.length; at += tsPacketLength)
            if (TsPacket(bytes, at) case final packet when packet.pid == 0x1001)
              ...packet.body,
        ];
      }

      final cutUp = bodies([
        whole.cut(0, cut),
        Uint8List.fromList([
          ...whole.cut(0, 2 * tsPacketLength),
          ...whole.cut(cut),
        ]),
      ]);
      expect(cutUp, isNotEmpty);
      expect(cutUp, bodies([whole]));
    });

    test('of another kind than before is a fault', () {
      final file = WrittenFile(_joiner(['eng']))
        ..sound(0, 0, _soundPart(1000, 20))
        ..picture(_part(0, hasSound: false));
      for (final stretch in [0, 1]) {
        expect(
          () => file.sound(
            0,
            1,
            _soundPart(1020, 20, type: 0x81),
            stretch: stretch,
          ),
          throwsA(JoinFault.anotherFormat),
        );
      }
    });

    test('as plain frames of AC-3 or MP3 is a kind that has no place in the '
        'file', () {
      final tag = _plainSound(0, clock: 90000);
      for (final head in [
        [0x0B, 0x77],
        [0xFF, 0xFB],
      ]) {
        for (final front in [tag, Uint8List(0)]) {
          final file = WrittenFile(_joiner(['eng']));
          // What follows looks like AAC here and there.
          final part = [...front, ...head, ..._plainSound(20).skip(2)];
          expect(
            () => file.sound(0, 0, Uint8List.fromList(part)),
            throwsA(JoinFault.anotherFormat),
          );
        }
      }
    });

    test('of which too much waits is a fault', () {
      final small = _soundPart(1000, 2);
      final more = small.cut(small.length - tsPacketLength);
      final large = (BytesBuilder(copy: false)..add(small));
      for (var k = 0; k < 120000; k++) {
        large.add(more);
      }
      final part = large.takeBytes();
      final file = WrittenFile(_joiner(['eng']));
      expect(part.length * 3, greaterThan(waitingMost));
      file
        ..sound(0, 0, part)
        ..sound(0, 1, part, stretch: 1);
      expect(
        () => file.sound(0, 2, part, stretch: 2),
        throwsA(JoinFault.lostSound),
      );
    });

    test('stays with its picture over a break in every second part', () {
      final file = WrittenFile(_joiner(['eng']));
      for (var k = 0; k < 6; k++) {
        final stretch = k ~/ 2;
        final clock = 90000 * 1000 * stretch + k % 2 * 10 * _step;
        file
          // One moment more than there is room for.
          ..sound(
            0,
            k,
            _soundPart(1000 + k * 20, 20 + k % 2, clock: clock, step: 1800),
            stretch: stretch,
          )
          ..picture(
            _part(k * 10, clock: clock, hasSound: false),
            stretch: stretch,
          );
      }
      final (:tracks, order: _, program: _) = readTs(file.finish());
      expect(_numbers(tracks[_film]), _upTo(60));
      _expectOneClock(tracks[_film]!);
      final pictures = [
        for (final it in tracks[_film]!) it.time,
        // The last moment of sound stands behind the last picture.
        tracks[_film]!.last.time + _step,
      ];
      expect(_numbers(tracks[0x1001]), _upTo(121, 1000));
      for (final it in tracks[0x1001]!) {
        expect(
          tsLater(it.time, pictures[(it.number - 1000) ~/ 2]),
          (it.number - 1000).isEven ? 0 : 1800,
          reason: 'sound ${it.number}',
        );
      }
    });

    test('that ends before the picture, or half a second after it', () {
      for (final count in [15, 60]) {
        final file = WrittenFile(_joiner(['eng']))
          ..sound(0, 0, _soundPart(1000, count))
          ..picture(_part(0, hasSound: false));
        final (:tracks, order: _, program: _) = readTs(file.finish());
        // 40 ms * 10 of picture and 500 ms are 42 moments of 21.3 ms.
        expect(tracks[0x1001], hasLength(math.min(count, 43)));
      }
    });

    test('goes on after a kill behind each part, to the byte', () {
      Uint8List join({required bool isKilled}) {
        final file = WrittenFile(_joiner(['eng', 'hin']));
        for (var k = 0; k < 6; k++) {
          give(file, k);
          if (!isKilled) continue;
          file.joiner = TsJoiner.fromPlain(
            jsonDecode(jsonEncode(file.joiner.toPlain())),
            languages: const ['eng', 'hin'],
            length: const Duration(minutes: 2),
          );
          // What wasn't used up comes again.
          for (final (track, first) in [(0, 1000), (1, 2000)]) {
            for (var i = file.joiner.soundFrom(track); i <= k ~/ 2; i++) {
              file.sound(
                track,
                i,
                _soundPart(
                  first + i * 40,
                  40,
                  clock: i * 20 * _step,
                  step: 1800,
                ),
              );
            }
          }
        }
        return file.finish();
      }

      final whole = join(isKilled: false);
      expect(readTs(whole).tracks[0x1001], hasLength(120));
      expect(join(isKilled: true), whole);
    });
  });

  group('what is no part changes nothing:', () {
    final page = Uint8List.fromList(
      ('<html><body>Gone for good</body></html>' * 40).codeUnits,
    );
    final other = smallTs([SmallTrack(_film, _moments(10, 10), type: 0x24)]);
    final otherSound = smallTs([
      SmallTrack(_film, _moments(10, 10)),
      SmallTrack(_tone, _moments(10, 10), type: 0x81),
    ]);
    for (final (name, bytes, fault) in [
      ('a page', page, JoinFault.broken),
      ('nothing', Uint8List(0), JoinFault.broken),
      ('another kind of picture', other, JoinFault.anotherFormat),
      ('another kind of sound', otherSound, JoinFault.anotherFormat),
    ]) {
      test(name, () {
        final file = WrittenFile(_joiner())..picture(_part(0));
        final before = jsonEncode(file.joiner.toPlain());
        expect(() => file.picture(bytes), throwsA(fault));
        expect(jsonEncode(file.joiner.toPlain()), before);
        file.picture(_part(10));
        expect(_numbers(readTs(file.finish()).tracks[_film]), _upTo(20));
      });
    }

    test('a first one without a picture', () {
      final file = WrittenFile(_joiner());
      expect(
        () => file.picture(_soundPart(1000, 10)),
        throwsA(JoinFault.noPicture),
      );
      file.picture(_part(0));
      expect(_numbers(readTs(file.finish()).tracks[_film]), _upTo(10));
    });

    test('a page in place of sound', () {
      final file = WrittenFile(_joiner(['eng']));
      expect(() => file.sound(0, 0, page), throwsA(JoinFault.broken));
      expect(() => file.sound(0, 0, Uint8List(0)), throwsA(JoinFault.broken));
    });

    test('sound that claims more than it has', () {
      final watch = Stopwatch()..start();
      // More frames than any film has, and a tag that is longer than its part.
      final frames = Uint8List(7 * (samplesMost + 1));
      for (var at = 0; at < frames.length; at += 7) {
        frames.setAll(at, const [0xFF, 0xF1, 0x4C, 0x80, 0, 0xFF, 0xFC]);
      }
      final tag = Uint8List.fromList([
        ...'ID3'.codeUnits,
        ...const [4, 0, 0, 0x7F, 0x7F, 0x7F, 0x7F],
        ...List.filled(100, 0),
      ]);
      for (final bytes in [frames, tag]) {
        expect(
          () => WrittenFile(_joiner(['eng'])).sound(0, 0, bytes),
          throwsA(JoinFault.broken),
        );
      }
      // One stretch of 8 MB and thousands of small ones behind it: each takes
      // the room that it needs, and not that of the largest.
      final whole = _soundPart(1000, 10);
      final last = whole.cut(whole.length - tsPacketLength);
      final further = Uint8List.fromList(last)..[1] &= 0xBF;
      final long = BytesBuilder(copy: false)..add(whole);
      for (var k = 0; k < 8 * 1024 * 1024 ~/ tsPacketLength; k++) {
        long.add(further);
      }
      for (var k = 0; k < 5000; k++) {
        long.add(last);
      }
      WrittenFile(_joiner(['eng'])).sound(0, 0, long.takeBytes());
      expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    });

    test('bytes that look like packets all over take no time', () {
      // Each of them begins like a packet, and none is followed by another.
      final bytes = Uint8List(12 * 1024 * 1024);
      for (var at = 0; at < bytes.length; at += tsPacketLength + 1) {
        bytes[at] = 0x47;
      }
      final watch = Stopwatch()..start();
      final file = WrittenFile(_joiner())..picture(_part(0));
      expect(() => file.picture(bytes), throwsA(JoinFault.broken));
      expect(
        () => file.picture(Uint8List.fromList([..._part(10), ...bytes])),
        returnsNormally,
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('any bytes at all', () {
      final random = math.Random(5);
      for (var k = 0; k < 300; k++) {
        final whole = _part(0);
        final bytes = Uint8List.fromList(whole);
        for (var i = 0; i < 1 + random.nextInt(40); i++) {
          bytes[random.nextInt(bytes.length)] = random.nextInt(256);
        }
        final file = WrittenFile(_joiner(['eng']));
        for (final part in [bytes, bytes.cut(random.nextInt(bytes.length))]) {
          try {
            file.sound(0, 0, part);
          } on JoinFault {
            // That is what it is for.
          }
          try {
            file.picture(part);
          } on JoinFault {
            // The same.
          }
        }
        file.finish();
      }
    });
  });
}
