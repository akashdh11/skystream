// The app is plain Flutter, but this test looks at what the engine stands on.
// ignore_for_file: implementation_imports
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/ffi_mpv_client.dart';
import 'package:sky_player_mpv/src/ffi/library_locator.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('the libmpv found is 0.42 or newer', () async {
    final plan = planLibmpv(SkyPlayerMpv.config, MpvHostInfo.current());
    final mpv = await FfiMpvClient.start(
      plan,
      options: {
        ...plan.platformOptions,
        'config': 'no',
        'idle': 'yes',
        'vo': 'null',
        'ao': 'null',
      },
      logLevel: 'warn',
    );
    addTearDown(mpv.destroy);
    // Such as `mpv v0.42.0` or `mpv v0.42.0-123-g0123abc`.
    final version = await mpv.getProperty('mpv-version');
    final number = RegExp(r'v?(\d+)\.(\d+)').firstMatch('$version');
    expect(number, isNotNull, reason: 'it calls itself "$version"');
    final [major, minor] = [
      for (final group in [1, 2]) int.parse(number![group]!),
    ];
    expect(major > 0 || minor >= 42, isTrue, reason: '$version');
  });
}
