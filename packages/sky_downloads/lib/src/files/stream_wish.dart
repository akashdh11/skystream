import 'dart:math' as math;

import '../plain.dart';

/// What to choose where a site offers a film in several sizes and languages
/// (plan 5D, R3 and R4). It is needed only when the link turns out to be a
/// stream.
final class StreamWish with Plain {
  const StreamWish({
    this.named,
    this.atMost,
    this.room,
    this.languages = const [],
    this.showsAtMost = const {},
  });

  factory StreamWish.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return StreamWish(
      named: from.maybeCount('named'),
      atMost: from.maybeCount('atMost'),
      room: from.maybeCount('room'),
      languages: from.names('languages').toList(),
      showsAtMost: from.maybeCounts('showsAtMost'),
    );
  }

  /// The lines that the link names: 1080 for example.
  final int? named;

  /// The most lines that the person wants, when the link names none.
  final int? atMost;

  /// The bytes that there is room for, when the link names no height. Where the
  /// best picture is larger than that, the next one that isn't is taken.
  final int? room;

  /// The person's languages for sound, the first one first.
  final List<String> languages;

  /// The most lines that this device shows of a picture whose format begins so:
  /// `{'hvc1': 1080, 'av01': 0}`, where 0 is never. The longest beginning counts,
  /// so `hvc1.2` can say more than `hvc1`. What isn't named here is shown.
  final Map<String, int> showsAtMost;

  /// The most lines that this device shows of any format, or null when nobody
  /// knows: for a picture that doesn't say its own.
  int? get mostShown => mostShownOf(showsAtMost);

  /// The same with [room].
  StreamWish within(int? room) => StreamWish(
    named: named,
    atMost: atMost,
    room: room,
    languages: languages,
    showsAtMost: showsAtMost,
  );

  @override
  Map<String, Object?> toPlain() => {
    'named': ?named,
    'atMost': ?atMost,
    'room': ?room,
    'languages': languages,
    if (showsAtMost.isNotEmpty) 'showsAtMost': showsAtMost,
  };

  @override
  String toString() => 'StreamWish($named, $atMost)';
}

/// The highest of [showsAtMost]. Without H.264, which every device shows, among
/// them it isn't known.
int? mostShownOf(Map<String, int> showsAtMost) =>
    showsAtMost.containsKey('avc1')
    ? showsAtMost.values.reduce(math.max)
    : null;
