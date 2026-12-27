import 'package:sky_core/src/platform/disk_trouble.dart';
import 'package:test/test.dart';

void main() {
  group('an error number says what the trouble is', () {
    // The numbers are the systems' own, from their headers.
    const cases = <(String, DiskTrouble, List<int>)>[
      ('linux', DiskTrouble.noSpace, [28, 122]),
      ('android', DiskTrouble.noSpace, [28, 122]),
      ('macos', DiskTrouble.noSpace, [28, 69]),
      ('ios', DiskTrouble.noSpace, [28, 69]),
      ('windows', DiskTrouble.noSpace, [112, 39, 1295]),
      ('android', DiskTrouble.tooLarge, [27]),
      ('macos', DiskTrouble.tooLarge, [27]),
      ('windows', DiskTrouble.tooLarge, [223]),
      ('android', DiskTrouble.refused, [1, 13, 30]),
      ('macos', DiskTrouble.refused, [1, 13, 30]),
      ('windows', DiskTrouble.refused, [5, 19]),
      ('android', DiskTrouble.missing, [2, 20]),
      ('windows', DiskTrouble.missing, [2, 3]),
      // A stick that was pulled out, Android's drive without its program, a
      // network folder without its server.
      ('android', DiskTrouble.gone, [5, 19, 107, 103]),
      ('linux', DiskTrouble.gone, [5, 116, 112, 110]),
      ('macos', DiskTrouble.gone, [5, 6, 57, 60, 70]),
      ('windows', DiskTrouble.gone, [21, 53, 64, 67, 1117, 1167]),
      ('windows', DiskTrouble.heldUp, [32, 33]),
      ('android', DiskTrouble.other, [22, 36]),
      ('windows', DiskTrouble.other, [123]),
    ];
    for (final (system, trouble, codes) in cases) {
      test('$system: ${trouble.name}', () {
        for (final code in codes) {
          expect(diskTroubleOf(code, system: system), trouble, reason: '$code');
        }
        expect(diskTroubleOf(null, system: system), DiskTrouble.other);
      });
    }
  });

  test("a number is one system's: a full disk of Windows is no other's", () {
    for (final system in ['android', 'linux', 'macos', 'ios']) {
      expect(isDiskFull(39, system: system), isFalse);
      expect(isDiskFull(28, system: system), isTrue);
      expect(isDiskFull(null, system: system), isFalse);
    }
    expect(isDiskFull(28, system: 'windows'), isFalse);
    expect(isDiskFull(112, system: 'windows'), isTrue);
  });
}
