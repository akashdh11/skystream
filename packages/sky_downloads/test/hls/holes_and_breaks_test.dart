// Plan 5D, 5D-3 (R7): what is missing in one list alone, and breaks that two
// lists name at other places, never cost a film its sound. Each film is joined
// twice, once with a kill behind every part, and has to be the same file.
import 'dart:typed_data';

import 'package:sky_downloads/src/hls/joiner.dart';
import 'package:sky_downloads/src/hls/mp4_joiner.dart';
import 'package:sky_downloads/src/hls/ts_joiner.dart';
import 'package:sky_downloads/src/testing/small_media.dart';
import 'package:test/test.dart';

/// How long a part of the picture plays: four pictures, or eight moments of
/// sound.
const double _long = 2;
const double _frame = 0.5;
const double _tone = 0.25;

/// When each picture and each moment of sound comes, in seconds from the first
/// picture on.
typedef _Read = ({Map<int, double> pictures, Map<int, double> sounds});

/// Transport streams, or mp4s: the same films in both.
abstract class _Kind {
  const _Kind();

  /// The pictures from [from] on, by a clock that says [clock] at the first.
  /// With [hasSound] their sound is in the same part, also when [count] is 0.
  Uint8List picture(
    int from,
    double clock, {
    int count = 4,
    bool hasSound = false,
  });

  Uint8List sound(int from, double clock, {int count = 8});

  Joiner make(Object? plain, {required int sounds});

  _Read read(Uint8List file, {required bool isApart});

  Uint8List? head({required bool hasSound}) => null;
  Uint8List? get soundHead => null;

  /// When the file has them heard, of [sounds] that have a hole.
  Map<int, double> heard(Map<int, double> sounds) => sounds;

  /// The film with the picture's parts [picture], and one list of [sound].
  _Read join(List<SmallPart> picture, [List<SmallPart> sound = const []]) {
    final isApart = sound.isNotEmpty;
    final film = SmallFilm(
      picture: picture,
      sounds: [if (isApart) sound],
      head: head(hasSound: !isApart),
      soundHead: soundHead,
    );
    Joiner made(Object? plain) => make(plain, sounds: isApart ? 1 : 0);
    final file = film.join(made);
    expect(film.join(made, isKilled: true), file, reason: 'with kills');
    return read(file, isApart: isApart);
  }
}

final class _Ts extends _Kind {
  const _Ts();

  static List<Moment> _moments(
    int from,
    int count,
    double clock,
    double step,
  ) => [
    for (var k = 0; k < count; k++)
      moment(from + k, ((clock + k * step) * 90000).round()),
  ];

  @override
  Uint8List picture(
    int from,
    double clock, {
    int count = 4,
    bool hasSound = false,
  }) => smallTs([
    SmallTrack(0x100, _moments(from, count, clock, _frame)),
    if (hasSound)
      SmallTrack(
        0x101,
        _moments(1000 + from * 2, count == 0 ? 8 : count * 2, clock, _tone),
        type: 0x0F,
      ),
  ]);

  @override
  Uint8List sound(int from, double clock, {int count = 8}) => smallTs([
    SmallTrack(0x200, _moments(1000 + from, count, clock, _tone), type: 0x0F),
  ]);

  @override
  Joiner make(Object? plain, {required int sounds}) {
    final languages = List.filled(sounds, 'eng');
    const length = Duration(minutes: 5);
    return plain == null
        ? TsJoiner(languages: languages, length: length)
        : TsJoiner.fromPlain(plain, languages: languages, length: length);
  }

  @override
  _Read read(Uint8List file, {required bool isApart}) {
    final tracks = readTs(file).tracks;
    final first = tracks[0x100]!.first.time;
    Map<int, double> of(int pid) => {
      for (final it in tracks[pid] ?? const <Moment>[])
        it.number: (it.time - first) / 90000,
    };
    return (pictures: of(0x100), sounds: of(isApart ? 0x1001 : 0x101));
  }
}

final class _Mp4 extends _Kind {
  const _Mp4();

  // A sample of the small mp4s stands for 40 units.
  static const int _pictureScale = 80;
  static const int _soundScale = 160;

  static const SmallMp4Track _film = SmallMp4Track(
    1,
    'vide',
    scale: _pictureScale,
  );
  static const SmallMp4Track _sound = SmallMp4Track(
    2,
    'soun',
    format: 'mp4a',
    scale: _soundScale,
  );

  static List<Moment> _moments(int from, int count, double clock, int scale) =>
      [
        for (var k = 0; k < count; k++)
          moment(from + k, (clock * scale).round() + k * 40, isKey: k == 0),
      ];

  @override
  Uint8List? head({required bool hasSound}) =>
      smallMp4Head([_film, if (hasSound) _sound]);

  @override
  Uint8List? get soundHead => smallMp4Head(const [_sound]);

  /// The first one behind a hole is heard at its beginning, or a reader that
  /// only adds up how long each stands would have all behind it too early.
  @override
  Map<int, double> heard(Map<int, double> sounds) {
    var due = 0.0;
    return {
      for (final MapEntry(key: number, value: time) in sounds.entries)
        number: () {
          final at = time > due ? due : time;
          due = time + _tone;
          return at;
        }(),
    };
  }

  @override
  Uint8List picture(
    int from,
    double clock, {
    int count = 4,
    bool hasSound = false,
  }) => smallFragment({
    if (count > 0) 1: _moments(from, count, clock, _pictureScale),
    if (hasSound)
      2: _moments(
        1000 + from * 2,
        count == 0 ? 8 : count * 2,
        clock,
        _soundScale,
      ),
  });

  @override
  Uint8List sound(int from, double clock, {int count = 8}) =>
      smallFragment({2: _moments(1000 + from, count, clock, _soundScale)});

  @override
  Joiner make(Object? plain, {required int sounds}) => plain == null
      ? Mp4Joiner(
          head: head(hasSound: sounds == 0)!,
          soundHeads: List.filled(sounds, soundHead!),
          languages: List.filled(sounds, 'eng'),
          parts: 200,
        )
      : Mp4Joiner.fromPlain(plain);

  @override
  _Read read(Uint8List file, {required bool isApart}) {
    final tracks = ReadMp4(file).tracks;
    final first = tracks[1]!.first.time / _pictureScale;
    Map<int, double> of(int id, int scale) => {
      for (final it in tracks[id] ?? const <Moment>[])
        it.number: it.time / scale - first,
    };
    return (pictures: of(1, _pictureScale), sounds: of(2, _soundScale));
  }
}

/// All pictures of [count] parts at their places but for those of the parts
/// [without], and the same for the moments of sound.
Map<int, double> _pictures(int count, {Set<int> without = const {}}) => {
  for (var k = 0; k < count * 4; k++)
    if (!without.contains(k ~/ 4)) k: k * _frame,
};

Map<int, double> _sounds(int count, {Set<int> without = const {}}) => {
  for (var k = 0; k < count * 8; k++)
    if (!without.contains(k ~/ 8)) 1000 + k: k * _tone,
};

/// How a list can speak of a hole: with a mark, or by a part in front of it that
/// is said to be so much longer.
enum _Said { byMark, byLongerPart }

void main() {
  for (final (name, kind) in [
    ('a transport stream', const _Ts()),
    ('an mp4', const _Mp4()),
  ]) {
    group(name, () {
      /// Parts one after another, but for the [hole]: twelve seconds that the
      /// list speaks of as [said].
      List<SmallPart> parts(
        int count,
        Uint8List Function(int k) bytes, {
        Set<int> hole = const {},
        _Said said = _Said.byMark,
      }) => [
        for (var k = 0; k < count; k++)
          if (!hole.contains(k))
            smallPart(
              bytes(k),
              said == _Said.byLongerPart && hole.contains(k + 1)
                  ? _long * (hole.length + 1)
                  : _long,
              missing: said == _Said.byMark && hole.contains(k - 1)
                  ? _long * hole.length
                  : 0,
            ),
      ];
      const hole = {6, 7, 8, 9, 10, 11};
      Uint8List picture(int k) => kind.picture(k * 4, 10 + k * _long);
      Uint8List sound(int k) => kind.sound(k * 8, 10 + k * _long);

      for (final said in _Said.values) {
        final how = said == _Said.byMark ? 'a mark' : 'a longer part';

        test('a hole in the sound alone, by $how', () {
          final (:pictures, :sounds) = kind.join(
            parts(20, picture),
            parts(20, sound, hole: hole, said: said),
          );
          expect(pictures, _pictures(20));
          expect(sounds, kind.heard(_sounds(20, without: hole)));
        });

        test('a hole in the picture alone, by $how', () {
          final (:pictures, :sounds) = kind.join(
            parts(20, picture, hole: hole, said: said),
            parts(20, sound),
          );
          expect(pictures, _pictures(20, without: hole));
          expect(sounds, _sounds(20));
        });

        test('a hole in both, by $how', () {
          final (:pictures, :sounds) = kind.join(
            parts(20, picture, hole: hole, said: said),
            parts(20, sound, hole: hole, said: said),
          );
          expect(pictures, _pictures(20, without: hole));
          expect(sounds, kind.heard(_sounds(20, without: hole)));
        });
      }

      test('sound that jumps although its list says nothing ends the film as a '
          'fault, and not in silence', () {
        // Forty seconds are left at the end; or the film is so long that it
        // stops in the middle.
        for (final count in [30, 100]) {
          expect(
            () => kind.join(parts(count, picture), [
              for (var k = 0; k < count; k++)
                smallPart(
                  kind.sound(k * 8, 10 + k * _long + (k < 10 ? 0 : 30)),
                  _long,
                ),
            ]),
            throwsA(JoinFault.lostSound),
          );
        }
      });

      test('a break over which the clock goes on, which the sound names later '
          'or not at all', () {
        for (final breaksAt in [null, 2]) {
          final (:pictures, :sounds) = kind.join(
            [
              for (var k = 0; k < 20; k++)
                smallPart(picture(k), _long, isAfterBreak: k == 8),
            ],
            [
              // Ten seconds each.
              for (var k = 0; k < 4; k++)
                smallPart(
                  kind.sound(k * 40, 10 + k * 10, count: 40),
                  10,
                  isAfterBreak: k == breaksAt,
                ),
            ],
          );
          expect(pictures, _pictures(20));
          expect(sounds, _sounds(20), reason: 'a break at $breaksAt');
        }
      });

      test('breaks with a clock of their own', () {
        double clockOf(int k) => 100.0 * (k ~/ 5) + k % 5 * _long;
        final (:pictures, :sounds) = kind.join(
          [
            for (var k = 0; k < 20; k++)
              smallPart(
                kind.picture(k * 4, clockOf(k)),
                _long,
                isAfterBreak: k % 5 == 0,
              ),
          ],
          [
            for (var k = 0; k < 20; k++)
              smallPart(
                kind.sound(k * 8, clockOf(k)),
                _long,
                isAfterBreak: k % 5 == 0,
              ),
          ],
        );
        expect(pictures, _pictures(20));
        expect(sounds, _sounds(20));
      });

      test(
        'a break with another clock and a hole behind it keeps its time',
        () {
          final (:pictures, :sounds) = kind.join([
            for (var k = 0; k < 4; k++)
              smallPart(kind.picture(k * 4, k * _long, hasSound: true), _long),
            for (var k = 7; k < 10; k++)
              smallPart(
                kind.picture(k * 4, 500 + k * _long, hasSound: true),
                _long,
                missing: k == 7 ? 3 * _long : 0,
                isAfterBreak: k == 7,
              ),
          ]);
          expect(pictures, _pictures(10, without: {4, 5, 6}));
          expect(sounds, kind.heard(_sounds(10, without: {4, 5, 6})));
        },
      );

      test('a later part that has sound alone', () {
        for (final alone in [4, 7]) {
          final (:pictures, :sounds) = kind.join([
            for (var k = 0; k < 8; k++)
              smallPart(
                kind.picture(
                  k * 4,
                  10 + k * _long,
                  count: k == alone ? 0 : 4,
                  hasSound: true,
                ),
                _long,
              ),
          ]);
          expect(pictures, _pictures(8, without: {alone}));
          expect(sounds, _sounds(8), reason: 'part $alone');
        }
      });
    });
  }
}
