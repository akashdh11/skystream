import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/read_pace.dart';

void main() {
  late ReadPace pace;
  setUp(() => pace = ReadPace());

  /// Looks twice a second while [each] comes, for a second each, in bytes. A
  /// null is a second in which the player has enough.
  void looks(List<int?> each) {
    var half = 0, bytes = 0;
    pace.look(Duration.zero, bytes: 0, waits: false);
    for (final came in each) {
      for (var i = 0; i < 2; i++) {
        bytes += (came ?? 0) ~/ 2;
        pace.look(
          Duration(milliseconds: ++half * 500),
          bytes: bytes,
          waits: came != null,
        );
      }
    }
  }

  test('says how much came in a time, and nothing before that has passed', () {
    expect(pace.over(const Duration(seconds: 1)), isNull);
    looks([100, 100, 400, 400]);
    expect(pace.over(const Duration(seconds: 2)), 400);
    expect(
      pace.over(const Duration(seconds: 2), ago: const Duration(seconds: 2)),
      100,
    );
    expect(pace.over(const Duration(seconds: 4)), 250);
    expect(pace.over(const Duration(seconds: 5)), isNull);
  });

  test('says how much of a time the player waited', () {
    looks([null, null, 100, 100, 100, null]);
    expect(pace.waitedOver(const Duration(seconds: 6)), 0.5);
    expect(pace.waitedOver(const Duration(seconds: 2)), 0.5);
    expect(pace.waitedOver(const Duration(seconds: 7)), isNull);
  });

  test('knows a connection at its start from one that brings the same', () {
    looks([0, 100, 200, 400]);
    expect(pace.growsOver(const Duration(seconds: 2)), isTrue);
    pace.startOver();
    looks([400, 400, 500, 500]);
    expect(pace.growsOver(const Duration(seconds: 2)), isFalse);
    expect(pace.growsOver(const Duration(seconds: 3)), isTrue, reason: 'new');
  });

  test('goes by the time that has passed, and not by the number of looks', () {
    for (final (ms, bytes) in [(0, 0), (500, 50), (3000, 300), (4000, 400)]) {
      pace.look(Duration(milliseconds: ms), bytes: bytes, waits: true);
    }
    expect(pace.over(const Duration(seconds: 2)), 100);
  });

  test('forgets what is older than it was told to remember', () {
    looks(List.filled(100, 10));
    expect(pace.over(const Duration(seconds: 25)), 10);
    expect(pace.over(const Duration(seconds: 26)), isNull);
  });
}
