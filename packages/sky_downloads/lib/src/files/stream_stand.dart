import '../plain.dart';
import 'byte_ranges.dart';

/// The last part of a sound that has come, and by what it is known again. Null
/// when none has.
typedef LastSound = ({int part, String? mark});

/// How far a stream's file is, in the journal: which parts are in it, and all
/// that the next one needs to go on behind them (plan 5D, R8).
///
/// It is only true together with the bytes that the journal lists ([isIn]).
final class StreamStand with Plain {
  const StreamStand({
    required this.list,
    required this.parts,
    required this.length,
    required this.joiner,
    this.room = const [],
    this.last,
    this.sounds = const [],
    this.total,
    this.before,
  });

  /// Before the first part of the [list].
  const StreamStand.nothing(this.list)
    : parts = 0,
      length = 0,
      joiner = const {},
      room = const [],
      last = null,
      sounds = const [],
      total = null,
      before = null;

  factory StreamStand.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return StreamStand(
      list: from.read('list'),
      parts: from.maybeCount('parts') ?? (throw const NotReadable()),
      length: from.maybeCount('length') ?? (throw const NotReadable()),
      joiner: from.read<Map<Object?, Object?>>('joiner').cast(),
      room: ByteRanges.fromPlain(from.read<Object>('room')).all,
      last: from.maybe('last'),
      sounds: [
        for (final sound in from.maybe<List<Object?>>('sounds') ?? const [])
          _soundOf(PlainReader(sound)),
      ],
      total: from.maybeCount('total'),
      before: switch (from.maybe<Object>('before')) {
        null => null,
        final before => StreamStand.fromPlain(before),
      },
    );
  }

  static LastSound _soundOf(PlainReader from) => (
    part: from.maybeCount('part') ?? (throw const NotReadable()),
    mark: from.maybe('mark'),
  );

  /// Which list the parts are counted by (`StreamParts.id`).
  final String list;

  /// How many parts of the picture are in the file.
  final int parts;

  /// How long the file is with them. What lies behind it is none of the film's
  /// yet.
  final int length;

  /// How far the joiner is, in its plain form.
  final Map<String, Object?> joiner;

  /// What of the file is only filled in at the end, and isn't there until then.
  final List<ByteRange> room;

  /// By what the last part is known again when another link brings it.
  final String? last;

  /// The same for each sound that comes apart.
  final List<LastSound> sounds;

  /// How large the film will be, as a guess.
  final int? total;

  /// Where the file goes back to when a last part that is in it, of the picture
  /// or of a sound, turns out to be none of the film's. It has no [before]
  /// itself.
  final StreamStand? before;

  /// The same place, with another [before].
  StreamStand withBefore(StreamStand? before) => StreamStand(
    list: list,
    parts: parts,
    length: length,
    joiner: joiner,
    room: room,
    last: last,
    sounds: sounds,
    total: total,
    before: before,
  );

  /// Whether all of it is among [have].
  bool isIn(ByteRanges have) => room
      .fold(have, (sum, range) => sum.add(range.from, range.to))
      .covers(length);

  @override
  Map<String, Object?> toPlain() => {
    'list': list,
    'parts': parts,
    'length': length,
    'joiner': joiner,
    'room': [
      for (final range in room) [range.from, range.to],
    ],
    'last': ?last,
    if (sounds.isNotEmpty)
      'sounds': [
        for (final (:part, :mark) in sounds) {'part': part, 'mark': ?mark},
      ],
    'total': ?total,
    'before': ?before?.toPlain(),
  };

  @override
  String toString() => 'StreamStand($parts parts, $length)';
}
