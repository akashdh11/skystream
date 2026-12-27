import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/load_trend.dart';

void main() {
  late LoadTrend trend;
  setUp(() => trend = LoadTrend(every: const Duration(milliseconds: 500)));

  /// Looks at a film twice a second into which [came] comes, each for a second,
  /// in seconds of film. Gives what each look says.
  List<bool> looks(
    List<double> came, {
    Object asked = 0,
    double from = 0,
    double rate = 1,
  }) {
    var reach = from;
    return [
      for (final second in came)
        for (var half = 0; half < 2; half++)
          trend.staysTooSlow(
            Duration(microseconds: ((reach += second / 2) * 1e6).round()),
            asked: asked,
            rate: rate,
          ),
    ];
  }

  test('says nothing in the first four seconds, and then that too little '
      'comes', () {
    expect(looks([0.4, 0.4, 0.4, 0.4]), everyElement(isFalse));
    expect(looks([0.4, 0.4], from: 1.6), everyElement(isTrue));
  });

  test('a film into which nothing comes stays too slow', () {
    expect(looks([0, 0, 0, 0, 0]).last, isTrue);
  });

  test('one that gets as much as is played is let be', () {
    expect(looks(List.filled(10, 1)), everyElement(isFalse));
  });

  test('played faster it needs more', () {
    expect(looks(List.filled(10, 1.2), rate: 1.5).last, isTrue);
    trend.startOver();
    expect(looks(List.filled(10, 1.5), rate: 1.5), everyElement(isFalse));
  });

  test('at another speed it is judged anew: an engine that has enough took as '
      'much as was played', () {
    looks(List.filled(6, 1));
    final soon = looks([1.2, 1.2, 1.2, 1.2], from: 6, rate: 1.5);
    expect(soon, everyElement(isFalse));
    expect(looks([1.2], from: 10.8, rate: 1.5).last, isTrue);
  });

  test('a slow start is let be: seconds of 0, 0.4, 2, 4.5 and 9.9 MB, for a '
      'film of 2.6 MB a second', () {
    expect(
      looks([
        for (final mb in [0, 0, 0.4, 2, 4.5, 9.9, 13.6, 13.6]) mb / 2.6,
      ]),
      everyElement(isFalse),
    );
  });

  test('so is a start as slow where the film needs four times as much, until '
      'the server gives all it can', () {
    final said = looks([
      for (final mb in [0, 0, 0.4, 2, 4.5, 6, 6, 6, 6]) mb / 10.4,
    ]);
    expect(said.take(12), everyElement(isFalse));
    expect(said.last, isTrue);
  });

  test('an engine that loads in steps of ten seconds is judged between '
      'two', () {
    final said = looks([10, 0, 0, 0, 0, 0, 10, 0, 0, 0, 0, 0]);
    expect(said.take(8), everyElement(isFalse));
    expect(said[9], isTrue);
    expect(said.skip(12).take(4), everyElement(isFalse));
  });

  test(
    'a leap to the place where a film goes on is nothing that has come, there '
    'and back',
    () {
      const slowStart = [0.0, 0.1, 0.2, 0.4, 0.8, 1.6, 3.2];
      for (final (before, after) in [(0.0, 600.0), (1200.0, 30.0)]) {
        trend.startOver();
        looks([0, 0, 0], from: before);
        expect(looks(slowStart, from: after), everyElement(isFalse));
      }
    },
  );

  test('another place, or another start, is judged anew', () {
    expect(looks([0.4, 0.4, 0.4, 0.4, 0.4]).last, isTrue);
    expect(looks([0.4, 0.4, 0.4, 0.4], asked: 1), everyElement(isFalse));
    expect(looks([0.4], asked: 1).last, isTrue);
    trend.startOver();
    expect(looks([0.4, 0.4], asked: 1), everyElement(isFalse));
  });

  group('how long what is ahead lasts', () {
    const ahead = Duration(seconds: 6);

    test('goes by what came in the last two seconds, and by the rate', () {
      looks([1, 1, 1, 0.4, 0.4]);
      expect(trend.lasts(ahead), const Duration(seconds: 10));
      expect(trend.lasts(ahead, rate: 1.6), const Duration(seconds: 5));
    });

    test('is not said before two seconds, nor where about as much comes as is '
        'played', () {
      looks([0.4, 0.4]);
      expect(trend.lasts(ahead), isNull);
      looks([0.8, 0.8], from: 0.8);
      expect(trend.lasts(ahead), isNull);
      looks([0.75, 0.75], from: 2.4);
      expect(trend.lasts(ahead), isNotNull);
    });

    test('nor where nothing came for a second: the engine rests', () {
      for (final came in [
        [0.4, 0.4, 0.4, 0.0],
        [0.4, 0.4, 0.0, 0.4],
        [0.4, 0.4, 0.0, 0.0],
      ]) {
        trend.startOver();
        looks(came);
        expect(trend.lasts(ahead), isNull, reason: '$came');
      }
    });
  });

  group('the line of a film that opens', () {
    /// What is said at the last of these looks, half a second apart.
    bool said(
      List<int?> bytes, {
      int? bits = 21000000,
      int? held,
      double rate = 1,
    }) {
      final trend = LineTrend(every: const Duration(milliseconds: 500));
      var stays = false;
      for (final some in bytes) {
        stays = trend.staysTooLittle(
          bytes: some,
          bits: bits,
          held: held,
          rate: rate,
        );
      }
      return stays;
    }

    test('is too narrow once that has lasted for two seconds', () {
      expect(said([for (var i = 0; i < 4; i++) 400000]), isFalse);
      expect(said([for (var i = 0; i < 5; i++) 400000]), isTrue);
    });

    test('is not where it gets better, or as good as brings the film', () {
      expect(said([400000, 400000, 450000, 500000, 600000]), isFalse);
      // 21 Mbit/s are 2.6 MB/s, four fifths of it 2.1.
      expect(said([for (var i = 0; i < 9; i++) 2200000]), isFalse);
      expect(said([for (var i = 0; i < 9; i++) 2000000]), isTrue);
      expect(said([for (var i = 0; i < 9; i++) 2200000], rate: 2), isTrue);
    });

    test('says nothing of a film that has enough ahead and takes no more', () {
      final quiet = [for (var i = 0; i < 9; i++) 0];
      // Five seconds of 21 Mbit/s are 13.1 MB.
      expect(said(quiet, held: 13200000), isFalse);
      expect(said(quiet, held: 13000000), isTrue);
      expect(said(quiet, held: 13200000, rate: 2), isTrue);
    });

    test('says nothing where the engine can\'t tell one of the two', () {
      expect(said([for (var i = 0; i < 9; i++) null]), isFalse);
      expect(said([for (var i = 0; i < 9; i++) 400000], bits: null), isFalse);
      expect(said([for (var i = 0; i < 9; i++) 400000], bits: 0), isFalse);
      // What was before an ask without an answer is long ago.
      expect(said([400000, 400000, 400000, 400000, null, 400000]), isFalse);
    });
  });
}
