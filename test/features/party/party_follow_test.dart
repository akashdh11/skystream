// Keeping one film in step with a watch party (batch 1, part 5): what is done at
// which distance, and that a film that lags, runs ahead or loads slowly comes back
// into step without being jumped about.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/party/domain/party_follow.dart';

const _look = Duration(milliseconds: 500);

Duration _s(double seconds) => Duration(microseconds: (seconds * 1e6).round());

/// A film that plays at its rate, and needs [loads] after each jump, beside a party
/// that runs on.
final class _Film {
  _Film({required this.place, this.loads = const Duration(seconds: 1)});

  Duration place;
  Duration loads;
  bool isPlaying = true;
  double rate = 1;

  Duration party = const Duration(minutes: 10);
  bool partyRuns = true;
  Duration now = Duration.zero;
  Duration _loadsUntil = Duration.zero;

  final follow = PartyFollow();
  final jumps = <Duration>[];
  final rates = <double>{};
  int pauses = 0;

  Duration get ahead => place - party;
  bool get isLoading => now < _loadsUntil;

  /// Stops for want of data, for so long.
  void stall(Duration time) => _loadsUntil = now + time;

  void run(Duration time) {
    for (final end = now + time; now < end; now += _look) {
      final step = follow.step(
        PartyFilm(
          place: place,
          isPlaying: isPlaying,
          isLoading: isLoading,
          rate: rate,
        ),
        place: party,
        runs: partyRuns,
        now: now,
      );
      if (step.play case final play?) {
        if (!play) pauses++;
        isPlaying = play;
      }
      if (step.rate case final to?) {
        rate = to;
        rates.add(to);
      }
      if (step.goTo case final to?) {
        jumps.add(to);
        place = to;
        _loadsUntil = now + loads;
      }
      if (partyRuns) party += _look;
      if (isPlaying && !isLoading) place += _look * rate;
    }
  }
}

_Film _at(double ahead, {double loads = 1}) =>
    _Film(place: const Duration(minutes: 10) + _s(ahead), loads: _s(loads));

void main() {
  test('nothing is done to a film that is in step, or nearly', () {
    for (final ahead in [0.0, .19, -.19, .55, -.55]) {
      final film = _at(ahead)..run(const Duration(minutes: 1));
      expect(film.jumps, isEmpty, reason: '$ahead');
      expect(film.rates, isEmpty, reason: '$ahead');
      expect(film.pauses, 0, reason: '$ahead');
    }
  });

  test(
    'a small lag is made up by the rate alone, which then is the usual one',
    () {
      for (final (ahead, rate) in [
        (-.7, PartyFollow.faster),
        (-2.4, PartyFollow.faster),
        (.7, PartyFollow.slower),
        (2.4, PartyFollow.slower),
      ]) {
        final film = _at(ahead)..run(const Duration(seconds: 40));
        expect(film.ahead.abs(), lessThan(_s(.25)), reason: '$ahead');
        expect(film.rates, {rate, 1.0}, reason: '$ahead');
        expect(film.rate, 1, reason: '$ahead');
        expect(film.jumps, isEmpty, reason: '$ahead');
        expect(film.pauses, 0, reason: '$ahead');
      }
    },
  );

  test('one late report changes nothing', () {
    final film = _at(0)..run(const Duration(seconds: 5));
    film.place -= _s(1);
    film.run(_look);
    film.place += _s(1);
    film.run(const Duration(seconds: 10));
    expect(film.rates, isEmpty);
    expect(film.jumps, isEmpty);
  });

  test('far behind it jumps once, and lands in step', () {
    for (final (behind, loads) in [(3.0, 1.0), (300.0, 1.0), (30.0, 3.0)]) {
      final film = _at(-behind, loads: loads)..run(const Duration(minutes: 1));
      expect(film.jumps, hasLength(lessThanOrEqualTo(2)), reason: '$behind');
      expect(film.ahead.abs(), lessThan(_s(.65)), reason: '$behind');
      expect(film.rate, 1, reason: '$behind');
    }
  });

  test('it aims further ahead where jumps take long', () {
    final film = _at(-20, loads: 4)..run(const Duration(minutes: 1));
    film
      ..place -= _s(20)
      ..run(const Duration(seconds: 1));
    final aim = film.jumps.last - film.party;
    expect(aim, greaterThan(_s(1)));
  });

  test('a little too far ahead it waits where it is, with what it has', () {
    for (final ahead in [2.6, 8.0, 11.9]) {
      final film = _at(ahead)..run(const Duration(seconds: 30));
      expect(film.jumps, isEmpty, reason: '$ahead');
      expect(film.pauses, 1, reason: '$ahead');
      expect(film.isPlaying, isTrue, reason: '$ahead');
      expect(film.ahead.abs(), lessThan(_s(.65)), reason: '$ahead');
    }
  });

  test('much too far ahead it jumps back', () {
    final film = _at(60)..run(const Duration(minutes: 1));
    expect(film.jumps, isNotEmpty);
    expect(film.jumps.length, lessThanOrEqualTo(2));
    expect(film.ahead.abs(), lessThan(_s(.65)));
  });

  test(
    'while the party stands all come to the same picture, and start again with '
    'it',
    () {
      final film = _at(-1)..partyRuns = false;
      film.run(const Duration(seconds: 3));
      expect(film.isPlaying, isFalse);
      expect(film.jumps, isEmpty, reason: 'less than a second and a half');
      film
        ..place -= _s(5)
        ..run(const Duration(seconds: 3));
      expect(film.jumps, [film.party]);
      film
        ..partyRuns = true
        ..run(const Duration(seconds: 20));
      expect(film.isPlaying, isTrue);
      expect(film.ahead.abs(), lessThan(_s(.65)));
    },
  );

  test(
    'a film that loads is left alone, at the usual rate, and catches up',
    () {
      final film = _at(-1.5)..run(const Duration(seconds: 3));
      expect(film.rate, PartyFollow.faster);
      film
        ..stall(const Duration(seconds: 10))
        ..run(const Duration(seconds: 9));
      expect(film.rate, 1);
      expect(film.jumps, isEmpty);
      film.run(const Duration(minutes: 1));
      expect(film.jumps, hasLength(1));
      expect(film.ahead.abs(), lessThan(_s(.65)));
    },
  );

  test(
    'one that loads long after each jump is not jumped about, and still comes '
    'into step',
    () {
      for (final (loads, most) in [(8.0, 3), (15.0, 5)]) {
        final film = _at(-60, loads: loads)..run(const Duration(minutes: 5));
        expect(film.jumps.length, lessThanOrEqualTo(most), reason: '$loads');
        expect(film.isLoading, isFalse, reason: '$loads');
      }
      final film = _at(-60, loads: 8)..run(const Duration(minutes: 5));
      expect(film.ahead.abs(), lessThan(_s(.65)));
    },
  );

  test('the end stays the end, and a jump never goes before the beginning', () {
    const ended = PartyFilm(place: Duration(minutes: 90), hasEnded: true);
    expect(
      PartyFollow().step(
        ended,
        place: const Duration(minutes: 80),
        runs: true,
        now: Duration.zero,
      ),
      PartyStep.none,
    );
    final step = PartyFollow().step(
      const PartyFilm(place: Duration(minutes: 1), isPlaying: true),
      place: const Duration(seconds: -1),
      runs: false,
      now: Duration.zero,
    );
    expect(step.goTo, Duration.zero);
    expect(step.play, isFalse);
  });

  test(
    "a viewer's own speed is taken back, and an engine's rounding isn't one",
    () {
      PartyStep at(double rate) => PartyFollow().step(
        PartyFilm(place: Duration.zero, isPlaying: true, rate: rate),
        place: Duration.zero,
        runs: true,
        now: Duration.zero,
      );
      expect(at(1.5), const PartyStep(rate: 1));
      expect(at(1.0000000429), PartyStep.none);
    },
  );
}
