// Sub and Dub, one rule for the page's list and for Play (plans 4B and 4C).
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DubStatus, Episode;
import 'package:skystream/features/title/domain/dub_kind.dart';

Episode _ep(DubStatus kind) => Episode(name: '', url: '', dubStatus: kind);

void main() {
  final sub = _ep(DubStatus.subbed);
  final dub = _ep(DubStatus.dubbed);
  final neither = _ep(DubStatus.none);

  test('a season with both shows the one that is wanted, else Sub', () {
    for (final both in [
      [sub, dub],
      [neither, dub, dub, sub],
    ]) {
      expect(kindIn(both, null), DubStatus.subbed);
      expect(kindIn(both, DubStatus.none), DubStatus.subbed);
      expect(kindIn(both, DubStatus.subbed), DubStatus.subbed);
      expect(kindIn(both, DubStatus.dubbed), DubStatus.dubbed);
    }
  });

  test('a season without both is shown whole, whatever is wanted', () {
    for (final one in [
      const <Episode>[],
      [sub, sub],
      [dub, neither],
      [neither],
    ]) {
      for (final wanted in [null, ...DubStatus.values]) {
        expect(kindIn(one, wanted), isNull);
        expect(shownOf(one, wanted), one);
      }
    }
  });

  test('an entry that says neither is shown with either, in its place', () {
    final list = [sub, dub, neither, dub, sub];
    expect(shownOf(list, null), [sub, neither, sub]);
    expect(shownOf(list, DubStatus.dubbed), [dub, neither, dub]);
  });
}
