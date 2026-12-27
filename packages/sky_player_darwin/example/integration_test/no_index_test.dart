// A Matroska film without an index. Nothing in it says where something is, so a
// jump reads all that lies before the place, and on a slow line that takes long.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/no_index_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';
import 'support/slow_start.dart';

const _second = Duration(seconds: 1);
const _diagnostics = SkyPlayerDarwinDiagnostics();

void main() {
  startDeviceTests();
  tearDown(() => _diagnostics.sendAllToMpv(false));

  for (final onMpv in [false, true]) {
    final engine = onMpv ? 'mpv' : 'AetherEngine';

    // 4.5 Mbit/s, on a line of 24: a jump to 4:00 has 134 MB before it.
    testWidgets('$engine gets to a place far away on a slow line', (
      tester,
    ) async {
      if (onMpv) expect(await _diagnostics.sendAllToMpv(true), isTrue);
      final server = await SlowStart.open(await Origin.start('no-index'))
        ..steady = 3;
      await server.hideIndex('prog.mkv');
      final rig = Rig();
      await rig.show(tester);
      final opening = Stopwatch()..start();
      await rig.engine.open(
        RemoteSource(
          uri: server.film('prog.mkv'),
          mediaType: MediaType.progressive,
        ),
        budget: deviceBudget,
      );
      await rig.playsOn(seconds: 2, limit: _second * 60);
      debugPrint(
        'NO INDEX $engine: ${rig.now.route}, plays after ${opening.elapsed}, '
        '${server.sent >> 20} MB',
      );

      for (final place in [_second * 240, _second * 60]) {
        final (before, watch) = (server.sent, Stopwatch()..start());
        await rig.engine.seekTo(place);
        await rig.until(
          'it plays at $place',
          () => rig.plays && rig.place >= place - _second,
          limit: _second * 150,
        );
        debugPrint(
          'NO INDEX $engine: ${rig.now.route}, at ${rig.place} after '
          '${watch.elapsed}, '
          '${(server.sent - before) >> 20} MB, ${rig.failures.length} failures, '
          '${server.asked.length} questions',
        );
        expect(rig.place, lessThan(place + _second * 5));
        await rig.playsOn(seconds: 3, limit: _second * 20);
      }
      // Where AetherEngine decodes by itself, as in the simulator, it gives a jump
      // up after 30 s. The film is opened again at the place then.
      expect(rig.failures.where((it) => !it.recoverable), isEmpty);
      if (onMpv || !isSimulator) expect(rig.failures, isEmpty);
    });
  }
}
