import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

void main() {
  final begin = DateTime.utc(2026);
  DateTime at(int ms) => begin.add(Duration(milliseconds: ms));

  test('is that of the last seconds', () {
    final speed = Speed(over: const Duration(seconds: 5))..saw(100, at(0));
    expect(speed.perSecond, isNull);
    speed.saw(600, at(500));
    expect(speed.perSecond, isNull);
    speed.saw(1100, at(1000));
    expect(speed.perSecond, 1000);
    for (var ms = 1500; ms <= 8000; ms += 500) {
      speed.saw(1100 + (ms - 1000) * 3, at(ms));
    }
    expect(speed.perSecond, 3000);
    // It stands still, and says so.
    for (var ms = 8500; ms <= 13000; ms += 500) {
      speed.saw(22100, at(ms));
    }
    expect(speed.perSecond, 0);
  });

  test('begins anew when bytes were given up, or the clock was changed', () {
    final speed = Speed(over: const Duration(seconds: 5))
      ..saw(5000, at(0))
      ..saw(9000, at(2000))
      ..saw(300, at(3000));
    expect(speed.perSecond, isNull);
    speed.saw(1300, at(4000));
    expect(speed.perSecond, 1000);
    speed.saw(1400, at(-900000));
    expect(speed.perSecond, isNull);
  });
}
