import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' as core show isDiskFull;
import 'package:sky_downloads/sky_downloads.dart'
    as downloads
    show DiskTrouble, diskTroubleOf;

// The systems' numbers for a full disk are written down twice: in `sky_core`
// for an import from v2 and in `sky_downloads` for a download, which can't see
// each other.
void main() {
  for (final system in ['android', 'ios', 'linux', 'macos', 'windows']) {
    test('both tables say the same of a full disk on $system', () {
      final full = <int?>[
        for (final code in [null, for (var i = -1; i < 20000; i++) i])
          if (downloads.diskTroubleOf(code, system: system) ==
              downloads.DiskTrouble.noSpace)
            code,
      ];
      expect(full, isNotEmpty);
      expect([
        for (final code in [null, for (var i = -1; i < 20000; i++) i])
          if (core.isDiskFull(code, system: system)) code,
      ], full);
    });
  }
}
