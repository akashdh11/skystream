// What a watch party asks of this engine, on each of its routes. The rows and
// what they measure stand in support/party_rows.dart.
//
// Make the films first, and serve the media from the repository's root:
//   packages/sky_player_darwin/tool/party/mkparty.sh tool/qoe/media
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/party_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/eye.dart';
import 'support/films.dart';
import 'support/harness.dart';
import 'support/party_rows.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();

final class _LayerEye implements PartyEye {
  const _LayerEye({required this.hasTheFilmsClock});

  final bool hasTheFilmsClock;

  @override
  Future<int?> number() async => Eye.number();

  @override
  ({Duration place, double rate})? clock() =>
      hasTheFilmsClock ? Eye.clock() : null;
}

void main() {
  startDeviceTests();

  for (final (route, isHls) in [
    (isSimulator ? 'aether.software' : 'aether.loopback', false),
    ('aether.bypass', true),
    ('mpv', false),
  ]) {
    group('on $route,', () {
      late Origin origin;
      setUp(() async => origin = await Origin.start('party'));

      partyRows(
        eye: _LayerEye(hasTheFilmsClock: route != 'mpv'),
        film: (name) => isHls
            ? RemoteSource(
                uri: origin.media('party/$name/index.m3u8'),
                mediaType: MediaType.hls,
              )
            : origin.film('party/$name.mkv'),
        newEngine: (tester) async {
          await _diagnostics.sendAllToMpv(route == 'mpv');
          addTearDown(() => _diagnostics.sendAllToMpv(false));
          final rig = Rig();
          await rig.show(tester);
          return rig.engine;
        },
      );
    });
  }
}
