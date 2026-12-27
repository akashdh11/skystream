import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  // A hundred minutes, so that a minute is one per cent.
  const film = Duration(minutes: 100);

  test('a title picks up where it was left, from 2 % until 95 %', () {
    for (final position in const [
      Duration(minutes: 2),
      Duration(minutes: 50),
      Duration(minutes: 87), // finished, with its last minutes to go
      Duration(minutes: 94, seconds: 54), // 94.9 %
    ]) {
      expect(
        resumablePosition(position: position, duration: film),
        position,
        reason: '$position',
      );
    }
  });

  test('one that was only looked into starts over', () {
    for (final position in const [
      Duration.zero,
      Duration(minutes: 1, seconds: 54), // 1.9 %
    ]) {
      expect(
        resumablePosition(position: position, duration: film),
        isNull,
        reason: '$position',
      );
    }
  });

  test('so does one with nothing left to see, past its reported end too', () {
    for (final position in const [
      Duration(minutes: 95),
      film,
      Duration(minutes: 103),
    ]) {
      expect(
        resumablePosition(position: position, duration: film),
        isNull,
        reason: '$position',
      );
    }
  });

  test('so does one shorter than half a minute, or of an unknown length', () {
    const position = Duration(seconds: 15);
    Duration? of(Duration duration) =>
        resumablePosition(position: position, duration: duration);

    expect(of(const Duration(seconds: 30)), position);
    expect(of(const Duration(seconds: 29)), isNull);
    expect(of(Duration.zero), isNull);
  });

  test('a live stream has no place to go back to', () {
    expect(
      resumablePosition(
        position: const Duration(minutes: 50),
        duration: film,
        live: true,
      ),
      isNull,
    );
  });

  group('seen', () {
    bool at(int minute, {List<int> credits = const []}) => isSeenAt(
      Duration(minutes: minute),
      duration: film,
      credits: [for (final start in credits) Duration(minutes: start)],
    );

    test('is a title from 85 % on, whatever is known of its credits', () {
      expect(at(84), isFalse);
      expect(at(85), isTrue);
      expect(at(84, credits: [95]), isFalse);
      expect(at(85, credits: [95]), isTrue);
    });

    test('or from where its closing credits start, at 80 % or later', () {
      expect(at(81, credits: [82]), isFalse);
      expect(at(82, credits: [82]), isTrue);
      expect(at(84, credits: [82]), isTrue, reason: 'past their end too');
      expect(at(80, credits: [80]), isTrue);
      expect(at(84, credits: [79]), isFalse);
      expect(at(83, credits: [10, 82]), isTrue);
    });

    test('says of the credits alone whether they have begun', () {
      bool isIn(int minute, List<int> credits) => isInCredits(
        Duration(minutes: minute),
        duration: film,
        credits: [for (final start in credits) Duration(minutes: start)],
      );
      expect(isIn(92, []), isFalse);
      expect(isIn(92, [93]), isFalse);
      expect(isIn(92, [79]), isFalse);
      expect(isIn(92, [90]), isTrue);
    });

    test('is nothing whose length nobody knows', () {
      expect(
        isSeenAt(
          const Duration(minutes: 5),
          duration: Duration.zero,
          credits: const [Duration.zero],
        ),
        isFalse,
      );
    });

    test('is what its place says from then on', () {
      for (final minute in [80, 84, 96, 100]) {
        final place = placeOnceSeen(Duration(minutes: minute), duration: film);
        expect(place, greaterThanOrEqualTo(Duration(minutes: minute)));
        expect(resumablePosition(position: place, duration: film), isNull);
      }
      // Also of a length whose line is no whole millisecond, once it is stored.
      for (final length in [7200006, 5400013, 1320001]) {
        final duration = Duration(milliseconds: length);
        final stored = placeOnceSeen(duration * 0.82, duration: duration);
        expect(
          resumablePosition(
            position: Duration(milliseconds: stored.inMilliseconds),
            duration: duration,
          ),
          isNull,
          reason: '$length',
        );
      }
    });
  });
}
