// When an episode airs, in the time of this device (plans 4B and 4C).
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/features/title/domain/air_date.dart';

final _now = DateTime(2026, 12, 22, 12);

Episode _ep({String? airDate, DateTime? airs}) =>
    Episode(name: '', url: '', airDate: airDate, airedAt: airs);

void main() {
  test('at the start of its day here, when only the day is known', () {
    final day = DateTime(2026, 10, 16);
    expect(airsAt(_ep(airs: DateTime.utc(2026, 10, 16))), day);
    expect(airsAt(_ep(airDate: '2026-10-16')), day);
    expect(airsAt(_ep(airDate: ' 2026-10-16T00:00:00.000Z ')), day);
  });

  test('at its time, turned into this device\'s', () {
    final at = DateTime.utc(2026, 10, 16, 21, 30);
    expect(airsAt(_ep(airs: at)), at.toLocal());
  });

  test('at no time anybody knows, and then it is out', () {
    for (final text in [null, '', 'soon', 'Oct 16']) {
      expect(airsAt(_ep(airDate: text)), isNull);
      expect(hasAired(_ep(airDate: text), _now), isTrue);
    }
  });
}
